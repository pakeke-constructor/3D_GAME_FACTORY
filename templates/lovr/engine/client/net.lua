-- Client side of replication: connects, applies server state to replicas, interpolates their transforms, sends the
-- transform of ents this client owns (e.owner == client.peerId). Replicas never run init and are overwritten by the
-- server: keep client-only state in your own tables keyed by id.
local net = require("engine.shared.net")

local host, server        -- transport + the server peer; nil once disconnected
local offset              -- estimate of (server time - local time)
local samples = {}        -- [id] = {{t=, x=, y=, ...}, ...} transform history of replicas, oldest first
local heard, gone = {}, {} -- [id] = local time of last news / of despawn (ignore stale resyncs for a while)
local lastOwnSend = 0
local LERP = { x = false, y = false, z = false, yaw = true, pitch = true, roll = true } -- [field] = is angle

client.peerId = nil -- set once the server welcomed us. Your ents have e.owner == client.peerId

local function mine(e) return e.owner ~= nil and e.owner == client.peerId end

local function drop(reason)
  if not host then return end
  host, server, client.peerId = nil, nil, nil
  for id in pairs(g.ents) do if id > 0 then g._kill(id) end end
  samples, heard = {}, {}
  g.call("disconnected", reason)
end

-- Connects to args.join ("host:port") over ENet, else to the in-process server thread. Called once by boot.
function client.connect(args)
  if args.join then host, server = net.enetClient(args.join) else host, server = net.localClient() end
end

-- Sends POD `data` to the server (reliable, in order): fires input(peerId, data) there. Validate it there.
function client.sendInput(data)
  if client.peerId then net.send(server, "input", data) end
end

-- Server sim time, as currently displayed for replicas (lags the server by net.INTERP_DELAY).
function client.serverTime() return offset and lovr.timer.getTime() + offset - net.INTERP_DELAY or 0 end

local function sample(e, t, fields)
  local s = samples[e.id] or {}
  samples[e.id] = s
  local last = s[#s]
  local new = { t = t }
  for k in pairs(LERP) do
    if fields == nil then new[k] = e[k] elseif fields[k] ~= nil then new[k] = fields[k] elseif last then new[k] = last[k] end
  end
  if last and last.t >= t then s[#s] = new else s[#s + 1] = new end
  if #s > 32 then table.remove(s, 1) end
end

-- Full state: reset the replica to type defaults + fields (keeps table identity, and our owned transform).
local function applyFull(t, time)
  local id, typeName, fields, removed = t[2], t[3], t[4], t[5] or {}
  if gone[id] or not g.types.has(typeName) then return end
  heard[id] = lovr.timer.getTime()
  local e = g.ents[id]
  if not e or e.dead or e.type ~= typeName then
    e = g._add(id, typeName, fields)
  else
    local keep = mine(e)
    for k in pairs(e) do
      if k ~= "id" and k ~= "type" and not (keep and LERP[k] ~= nil) then e[k] = nil end
    end
    local def = g.types.get(typeName)
    for k, v in pairs(def) do
      if net.isDefaultKey(def, k) and not (keep and LERP[k] ~= nil) then
        e[k] = net.copy(v)
      end
    end
    for k, v in pairs(fields) do if not (keep and LERP[k] ~= nil) then e[k] = v end end
  end
  for _, k in ipairs(removed) do e[k] = nil end
  if not mine(e) then sample(e, time) end
end

local on = {}
on.ent, on.sync = applyFull, applyFull

function on.header(time)
  local sample = time - net.now()
  if not offset or sample > offset then offset = sample end
end

function on.welcome(t)
  client.peerId = t[2]
  g.call("connected", client.peerId)
end

function on.reject(t)
  server:disconnect()
  drop(t[2])
end

function on.set(t, time)
  local e = g.get(t[2])
  if not e then return end -- unknown: the next resync creates it
  heard[e.id] = lovr.timer.getTime()
  local keep = mine(e)
  for k, v in pairs(t[3]) do if not (keep and LERP[k] ~= nil) then e[k] = v end end
  for _, k in ipairs(t[4] or {}) do e[k] = nil end
  if not keep then sample(e, time, t[3]) end
end

function on.despawn(t)
  g._kill(t[2])
  heard[t[2]], samples[t[2]], gone[t[2]] = nil, nil, lovr.timer.getTime()
end

function on.event(t)
  local def, args = g.events.list[t[2]], t[3]
  if not (def and def.forwardToClient and type(args.n) == "number" and args.n <= 16) then return end
  for i = 1, args.n do
    if type(args[i]) == "table" and args[i].ent then args[i] = g.get(args[i].ent) end
  end
  if args.n > 0 and args[1] == nil then return end -- the subject ent isn't here
  g.call(def.name, unpack(args, 1, args.n))
end

local function lerpAngle(a, b, f) return a + ((b - a + math.pi) % (2 * math.pi) - math.pi) * f end

-- Draws replicas net.INTERP_DELAY behind the server, between the two samples around that time (no extrapolation).
local function interpolate(renderT)
  for id, s in pairs(samples) do
    local e = g.ents[id]
    if not e then samples[id] = nil else
      while s[3] and s[2].t <= renderT do table.remove(s, 1) end
      local a, b = s[1], s[2] or s[1]
      local f = b.t > a.t and math.max(0, math.min(1, (renderT - a.t) / (b.t - a.t))) or 1
      for k, angle in pairs(LERP) do
        local va, vb = a[k], b[k]
        if va == nil or vb == nil then e[k] = vb
        elseif angle then e[k] = lerpAngle(va, vb, f)
        else e[k] = va + (vb - va) * f end
      end
    end
  end
end

local function receive(ev)
  if ev.type == "connect" then
    net.send(server, "hello", net.PROTOCOL, net.contentHash())
  elseif ev.type == "disconnect" then
    drop("lost connection")
  else
    net.receive(ev.data, "s2c", on)
  end
end

g.on("quit", function()
  if not server then return end
  server:disconnect()
  host:flush()
end)

g.on("update", function(dt)
  local now = net.now()
  while host do
    local ev = host:service(0)
    if not ev then break end
    receive(ev)
  end
  if offset then offset = offset - dt * 0.02 end -- slow decay; the max over fresh samples pulls it back up
  for id, t in pairs(heard) do
    if now - t > net.TIMEOUT then g._kill(id); heard[id], samples[id] = nil, nil end
  end
  for id, t in pairs(gone) do if now - t > net.TIMEOUT then gone[id] = nil end end
  if offset then interpolate(now + offset - net.INTERP_DELAY) end
  if client.peerId and now - lastOwnSend >= 1 / 60 then
    lastOwnSend = now
    for e in g.query("owner") do
      if mine(e) and e.id > 0 then
        local fields = {}
        for k in pairs(LERP) do fields[k] = e[k] end
        net.send(server, "own", e.id, fields)
      end
    end
  end
  if server then net.flush() end
end)
