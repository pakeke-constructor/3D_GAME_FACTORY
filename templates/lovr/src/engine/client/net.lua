-- Client side of replication: connects, applies server state to replicas, interpolates their transforms, sends the
-- transform of ents this client owns (e.owner == client.peerId). Replicas never run init and are overwritten by the
-- server: keep client-only state in your own tables keyed by id.
local net = require("engine.shared.net")
local TRANSFORM = net.TRANSFORM

local host, server           -- transport + the server peer; nil once disconnected
local offset                 -- estimate of (server time - local time)
local rxTime                 -- server time of the datagram being handled
local samples, pool = {}, {} -- [id] = {sample...} server transforms of a replica, oldest first; spare sample tables
local heard, gone = {}, {}   -- [id] = local time of last news / of despawn (ignore stale resyncs for a while)
local lastOwnSend = 0
local owned = {}             -- scratch for the own packet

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
  net.init()
  if args.join then host, server = net.enetClient(args.join) else host, server = net.localClient() end
end

-- Sends POD `data` to the server (reliable, in order): fires input(peerId, data) there. Validate it there.
function client.sendInput(data)
  if client.peerId then net.send(server, "input", data) end
end

-- Sandbox server_eval: runs code on the server; the reply lands in client.devResult (src/sandbox.lua).
function client.devLua(code)
  client.devResult = nil
  net.send(server, "devLua", code)
end

-- Server sim time, as currently displayed for replicas (lags the server by net.INTERP_DELAY).
function client.serverTime() return offset and lovr.timer.getTime() + offset - net.INTERP_DELAY or 0 end

-- Records the replica's server transform at rxTime: `fields` if given, else e's. A key missing from `fields` keeps its
-- last sampled value (e holds the interpolated one), unless e no longer has it.
local function sample(e, fields)
  local s = samples[e.id]
  if not s then s = {}; samples[e.id] = s end
  local last = s[#s]
  local new = last and last.t >= rxTime and last or table.remove(pool) or {}
  if new ~= last then s[#s + 1] = new end
  new.t = rxTime
  for k in pairs(TRANSFORM) do
    local v = e[k]
    if fields and v ~= nil and fields[k] == nil and last then v = last[k] end
    new[k] = v
  end
  if #s > 16 then pool[#pool + 1] = table.remove(s, 1) end
end

-- Server value of e[k], unless it's the transform of our own ent (we're its authority).
local function set(e, k, v)
  if not (TRANSFORM[k] ~= nil and mine(e)) then e[k] = v end
end

-- Full state: makes the replica equal to type defaults + fields - removed (keeps table identity).
local function applyFull(id, typeName, fields, removed)
  if gone[id] or not g.entTypes.has(typeName) then return end
  heard[id] = lovr.timer.getTime()
  local def, e = g.entTypes.get(typeName), g.ents[id]
  if not e or e.dead or e.type ~= typeName then
    e = g._add(id, typeName, fields)
  else
    for k in pairs(e) do
      if k ~= "id" and k ~= "type" and fields[k] == nil and not net.isDefaultKey(def, k) then set(e, k, nil) end
    end
    for k, v in pairs(def) do
      if fields[k] == nil and net.isDefaultKey(def, k) and not net.eq(e[k], v) then set(e, k, net.copy(v)) end
    end
    for k, v in pairs(fields) do set(e, k, v) end
  end
  if removed then for _, k in ipairs(removed) do set(e, k, nil) end end
  if not mine(e) then sample(e) end
end

local on = {}
on.ent, on.sync = applyFull, applyFull

function on.header(time)
  rxTime = time
  local o = time - net.now()
  if not offset or o > offset then offset = o end
end

function on.welcome(peerId)
  client.peerId = peerId
  g.call("connected", peerId)
end

function on.reject(reason)
  server:disconnect()
  drop(reason)
end

function on.set(id, fields, removed)
  local e = g.get(id)
  if not e then return end -- unknown: the next resync creates it
  heard[id] = lovr.timer.getTime()
  for k, v in pairs(fields) do set(e, k, v) end
  if removed then for _, k in ipairs(removed) do set(e, k, nil) end end
  if not mine(e) then sample(e, fields) end
end

function on.devResult(r) client.devResult = r end

function on.despawn(id)
  g._kill(id)
  heard[id], gone[id] = nil, lovr.timer.getTime()
end

function on.event(index, mask, args)
  local def = g.events.list[index]
  if not (def and def.forwardToClient and type(args.n) == "number" and args.n <= 16) then return end
  for i = 1, args.n do
    if bit.band(mask, bit.lshift(1, i - 1)) ~= 0 then args[i] = g.get(args[i]) end
  end
  if args.n > 0 and args[1] == nil then return end -- the subject ent isn't here
  g.call(def.name, unpack(args, 1, args.n))
end

local function lerpAngle(a, b, f) return a + ((b - a + math.pi) % (2 * math.pi) - math.pi) * f end

-- Draws replicas net.INTERP_DELAY behind the server, between the two samples around that time (no extrapolation).
local function interpolate(renderT)
  for id, s in pairs(samples) do
    local e = g.ents[id]
    if not e or mine(e) then
      for i = 1, #s do pool[#pool + 1] = s[i] end
      samples[id] = nil
    else
      while s[3] and s[2].t <= renderT do pool[#pool + 1] = table.remove(s, 1) end
      local a, b = s[1], s[2] or s[1]
      local f = b.t > a.t and math.max(0, math.min(1, (renderT - a.t) / (b.t - a.t))) or 1
      for k, angle in pairs(TRANSFORM) do
        local va, vb = a[k], b[k]
        if va == nil or vb == nil then e[k] = vb
        elseif angle then e[k] = lerpAngle(va, vb, f)
        else e[k] = va + (vb - va) * f end
      end
    end
  end
end

g.on("quit", function()
  if not server then return end
  server:disconnect()
  host:flush()
end)

g.on("update", function(dt)
  while host do
    local ev = host:service(0)
    if not ev then break end
    if ev.type == "connect" then net.send(server, "hello", net.PROTOCOL, net.contentHash())
    elseif ev.type == "disconnect" then drop("lost connection")
    else net.receive(ev.data, "s2c", on) end
  end
  local now = net.now()
  if offset then
    offset = offset - dt * 0.02 -- slow decay; the max over fresh datagrams pulls it back up
    interpolate(now + offset - net.INTERP_DELAY)
  end
  for id, t in pairs(heard) do
    if now - t > net.TIMEOUT then g._kill(id); heard[id] = nil end
  end
  for id, t in pairs(gone) do
    if now - t > net.TIMEOUT then gone[id] = nil end
  end
  if client.peerId and now - lastOwnSend >= 1 / 60 then
    lastOwnSend = now
    for e in g.query("owner") do
      if mine(e) then
        for k in pairs(TRANSFORM) do owned[k] = e[k] end
        net.send(server, "own", e.id, owned)
      end
    end
  end
  if server then net.flush() end
end)
