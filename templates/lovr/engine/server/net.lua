-- Server replication: every ent is shallow-diffed each tick and the changes go to every welcomed peer. No watched-field
-- lists: ents are POD. Self-healing: changed fields repeat for net.REPEAT s, every ent is fully resynced every net.RESYNC s.
local net = require("engine.shared.net")
net.now = function() return server.time end -- datagram headers carry sim time (replicas interpolate on it)

local M = {}
local hosts = {}
local peers = {}                         -- [transport peer] = {id = peerId once welcomed, known = {[entId] = true}}
local nextPeer = 1
local prev, changedAt, lastChange = {}, {}, {} -- [entId] = last seen fields / [k] = time changed / time of last change
local pending = {}                       -- forwarded events this tick, sent after spawns (so their ents exist)
local tickNo = 0
local OWNED = { x = true, y = true, z = true, yaw = true, pitch = true, roll = true }

-- Starts listening: always the in-process channel (local client), plus ENet on args.host (a port) if set.
function M.start(args)
  hosts[1] = net.localServer()
  if args.host then hosts[2] = net.enetServer(args.host) end
end

-- Fields that differ from the type defaults, + default keys the ent has removed.
local function full(e)
  local def, fields, removed = g.types.get(e.type), {}, nil
  for k, v in pairs(e) do
    if k ~= "id" and k ~= "type" and not (net.isDefaultKey(def, k) and net.eq(def[k], v)) then fields[k] = v end
  end
  for k in pairs(def) do
    if net.isDefaultKey(def, k) and e[k] == nil then removed = removed or {}; removed[#removed + 1] = k end
  end
  return fields, removed
end

g.forward = function(def, ...)
  local args = { n = select("#", ...), ... }
  for i = 1, args.n do
    local a = args[i]
    if type(a) == "table" and a.id and a.type then args[i] = { ent = a.id } end
  end
  pending[#pending + 1] = { def.index, args }
end

local current -- state of the peer whose datagram is being handled
local on = {}

function on.hello(t)
  if current.s.id then return end
  if t[2] ~= net.PROTOCOL or t[3] ~= net.contentHash() then
    return net.send(current.peer, "reject", "build mismatch: rebuild both sides from the same commit")
  end
  current.s.id, nextPeer = nextPeer, nextPeer + 1
  net.send(current.peer, "welcome", current.s.id)
  g.call("peerJoined", current.s.id)
end

function on.input(t)
  if current.s.id then g.call("input", current.s.id, t[2]) end
end

function on.own(t)
  local e = g.get(t[2])
  if not (e and current.s.id and e.owner == current.s.id) then return end
  for k, v in pairs(t[3]) do
    if OWNED[k] and type(v) == "number" then e[k] = v end
  end
end

local function handle(ev)
  local s = peers[ev.peer]
  if ev.type == "connect" then
    peers[ev.peer] = { known = {} }
  elseif ev.type == "disconnect" then
    peers[ev.peer] = nil
    if s and s.id then g.call("peerLeft", s.id) end
  elseif s then
    current = { peer = ev.peer, s = s }
    local ok, err = pcall(net.receive, ev.data, "c2s", on) -- a client must never crash the server
    if not ok then print("[net] error handling peer " .. tostring(s.id) .. ": " .. tostring(err)) end
  end
end

-- Handles everything received. Called at the start of each tick.
function M.poll()
  for _, h in ipairs(hosts) do
    local ev = h:service(0)
    while ev do
      handle(ev)
      ev = h:service(0)
    end
  end
end

-- Records which fields changed this tick. Errors on non-POD fields: that's a bug in the code that set them.
local function diff(now)
  for id, e in pairs(g.ents) do
    local p, c, spawned = prev[id], changedAt[id], false
    if not p then p, c, spawned = {}, {}, true; prev[id], changedAt[id] = p, c end -- (the reliable ent packet covers it)
    for k, v in pairs(e) do
      if k ~= "id" and k ~= "type" and not net.eq(p[k], v) then
        if not net.isPod(v) then error(("ent %d (%s): field '%s' is not POD"):format(id, e.type, k)) end
        p[k] = net.copy(v)
        if not spawned then c[k], lastChange[id] = now, now end
      end
    end
    for k in pairs(p) do
      if e[k] == nil then p[k], c[k], lastChange[id] = nil, now, now end
    end
  end
  for id in pairs(prev) do
    if not g.ents[id] then prev[id], changedAt[id], lastChange[id] = nil, nil, nil end
  end
end

-- Sends this tick's state to every welcomed peer: spawns, resyncs and diffs, then events, then despawns.
-- Called at the end of each tick (after g.flush).
function M.send()
  local now = server.time
  tickNo = tickNo + 1
  diff(now)
  local resyncTicks = math.floor(net.RESYNC / server.DT)
  for peer, s in pairs(peers) do
    if s.id then
      for id, e in pairs(g.ents) do
        if not s.known[id] then
          s.known[id] = true
          net.send(peer, "ent", id, e.type, full(e))
        elseif (id + tickNo) % resyncTicks == 0 then
          net.send(peer, "sync", id, e.type, full(e))
        elseif lastChange[id] and lastChange[id] > now - net.REPEAT then
          local fields, removed = {}, nil
          for k, t in pairs(changedAt[id]) do
            if t > now - net.REPEAT then
              if e[k] == nil then removed = removed or {}; removed[#removed + 1] = k else fields[k] = e[k] end
            end
          end
          net.send(peer, "set", id, fields, removed)
        end
      end
      for _, ev in ipairs(pending) do net.send(peer, "event", ev[1], ev[2]) end
      for id in pairs(s.known) do
        if not g.ents[id] then s.known[id] = nil; net.send(peer, "despawn", id) end
      end
    end
  end
  pending = {}
  net.flush()
end

return M
