-- Server replication: every ent is shallow-diffed each tick and the changes go to every welcomed peer. No watched-field
-- lists: ents are POD. Self-healing: changed fields repeat for net.REPEAT s, every ent is fully resynced every net.RESYNC s.
local buffer = require("string.buffer")
local net = require("engine.shared.net")
net.now = function() return server.time end

local M = {}
local hosts = {}
local peers = {}                               -- [transport peer] = {id = peerId once welcomed, known = {[entId] = true}}
local nextPeer = 1
local prev, changedAt, lastChange = {}, {}, {} -- [entId] = last seen fields / {[k] = time changed} / time of last change
local events = buffer.new()                    -- this tick's forwarded events, packed; sent after spawns so their ents exist
local state = buffer.new()                     -- one ent's sync/set this tick, packed once, posted to every peer knowing it
local tickNo = 0
local RESYNC_TICKS = math.floor(net.RESYNC / server.DT)
local fields, removed, eventArgs = {}, {}, {}  -- scratch: packets are encoded on send, so these are reused
local dev                                      -- sandbox/live run: devLua is allowed

-- Starts listening: always the in-process channel (local client), plus ENet on args.host (a port) if set.
function M.start(args)
  net.init()
  hosts[1] = net.localServer()
  if args.host then hosts[2] = net.enetServer(args.host) end
  dev = args.sandbox or args.live
end

-- Returns (scratch) the ent's fields that differ from its type defaults, and the default keys it removed (or nil).
local function full(e)
  table.clear(fields)
  table.clear(removed)
  local def = g.entTypes.get(e.type)
  for k, v in pairs(e) do
    if k ~= "id" and k ~= "type" and not (net.isDefaultKey(def, k) and net.eq(def[k], v)) then fields[k] = v end
  end
  for k in pairs(def) do
    if net.isDefaultKey(def, k) and e[k] == nil then removed[#removed + 1] = k end
  end
  return fields, removed[1] and removed or nil
end

-- Returns (scratch) the fields changed in the last net.REPEAT seconds, and the keys removed then (or nil).
local function changes(e, now)
  table.clear(fields)
  table.clear(removed)
  for k, t in pairs(changedAt[e.id]) do
    if t > now - net.REPEAT then
      if e[k] == nil then removed[#removed + 1] = k else fields[k] = e[k] end
    end
  end
  return fields, removed[1] and removed or nil
end

-- Called by g.call for forwardToClient events. Ent args go as ids (flagged in the mask).
g.forward = function(def, ...)
  local n, mask = select("#", ...), 0
  table.clear(eventArgs)
  eventArgs.n = n
  for i = 1, n do
    local a = select(i, ...)
    if type(a) == "table" and a.id and g.ents[a.id] == a then a, mask = a.id, mask + 2 ^ (i - 1) end
    eventArgs[i] = a
  end
  if not net.isPod(eventArgs) then error("event " .. def.name .. ": args must be POD or ents", 3) end
  events:put((net.pack("event", def.index, mask, eventArgs)))
end

local fromPeer, from -- the transport peer and state of the datagram being handled
local on = {}

function on.hello(version, hash)
  if from.id then return end
  if version ~= net.PROTOCOL or hash ~= net.contentHash() then
    return net.send(fromPeer, "reject", "build mismatch: rebuild both sides from the same commit")
  end
  from.id, nextPeer = nextPeer, nextPeer + 1
  net.send(fromPeer, "welcome", from.id)
  g.call("peerJoined", from.id)
end

function on.input(data)
  if from.id then g.call("input", from.id, data) end
end

function on.own(id, transform)
  local e = g.get(id)
  if not (e and from.id and e.owner == from.id) then return end
  for k, v in pairs(transform) do
    if net.TRANSFORM[k] ~= nil and type(v) == "number" then e[k] = v end
  end
end

-- Sandbox server_eval: runs `code` (expression or statements) in _G, replies its results.
function on.devLua(code)
  if not (dev and from.id) then return end
  local fn, err = load("return " .. code, "server_eval")
  if not fn then fn, err = load(code, "server_eval") end
  local r = fn and { pcall(fn) } or { false, err }
  r.n = #r
  for i = 1, r.n do
    if not net.isPod(r[i]) then r[i] = tostring(r[i]) end
  end
  net.send(fromPeer, "devResult", r)
end

local function handle(ev)
  local s = peers[ev.peer]
  if ev.type == "connect" then
    peers[ev.peer] = { known = {} }
  elseif ev.type == "disconnect" then
    peers[ev.peer] = nil
    if s and s.id then g.call("peerLeft", s.id) end
  elseif s then
    fromPeer, from = ev.peer, s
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
    local p, c = prev[id], changedAt[id]
    local spawned = not p -- (the reliable ent packet covers it)
    if spawned then p, c = {}, {}; prev[id], changedAt[id] = p, c end
    for k, v in pairs(e) do
      if k ~= "id" and k ~= "type" and not net.eq(p[k], v) then
        if not net.isPod(v, 1) then error(("ent %d (%s): field '%s' is not POD (or a nested table)"):format(id, e.type, k)) end
        p[k] = net.copy(v, p[k])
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
  for id, e in pairs(g.ents) do
    local resync = (id + tickNo) % RESYNC_TICKS == 0
    local changed = lastChange[id] and lastChange[id] > now - net.REPEAT
    state:reset()
    for peer, s in pairs(peers) do
      if s.id and not s.known[id] then
        s.known[id] = true
        net.send(peer, "ent", id, e.type, full(e))
      elseif s.id and (resync or changed) then
        if #state == 0 then
          if resync then state:put((net.pack("sync", id, e.type, full(e))))
          else state:put((net.pack("set", id, changes(e, now)))) end
        end
        net.post(peer, state, 1)
      end
    end
  end
  for peer, s in pairs(peers) do
    if s.id then
      if #events > 0 then net.post(peer, events, 0) end
      for id in pairs(s.known) do
        if not g.ents[id] then s.known[id] = nil; net.send(peer, "despawn", id) end
      end
    end
  end
  events:reset()
  net.flush()
end

return M
