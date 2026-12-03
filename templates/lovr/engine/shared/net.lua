-- Net plumbing shared by both sides: packet codec, transports, content hash. Replication lives in engine/{server,client}/net.lua.
-- Transports are "hosts" with the lua-enet API (host:service() -> {type, peer, data, channel}, peer:send(data, ch, mode)).
-- Singleplayer uses a thread-Channel host with the same API, so nothing above here branches on local vs remote.
local buffer = require("string.buffer")
local enet = require("enet")

local net = {}
net.PROTOCOL = 1
net.MAX_DATAGRAM = 1200 -- bytes. Bigger unreliable datagrams would fragment (and fragments stall)
net.REPEAT = 0.3        -- seconds a changed field keeps being re-sent on the unreliable channel
net.RESYNC = 1          -- seconds between full resyncs of each ent
net.TIMEOUT = 3         -- seconds without news before a replica is dropped
net.INTERP_DELAY = 0.1  -- seconds replicas are drawn behind the server

local packets, byName = require("engine.shared.net_packets"), {}
for i, p in ipairs(packets) do
  p.id, p.name, p.schema, p.dir, p.channel = i, p[1], p[2], p[3], p[4] == "state" and 1 or 0
  byName[p.name] = p
end

---------------------------------------------------------------- validation

local function finite(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end

-- True if v is POD: finite numbers, strings, bools, tables of those (max depth 3, max 256 keys per table).
function net.isPod(v, depth)
  local t = type(v)
  if t == "number" then return finite(v) end
  if t == "string" or t == "boolean" then return true end
  if t ~= "table" or (depth or 0) >= 3 then return false end
  local n = 0
  for k, x in pairs(v) do
    n = n + 1
    if n > 256 or not (type(k) == "string" or finite(k)) or not net.isPod(x, (depth or 0) + 1) then return false end
  end
  return true
end

local check = {
  int = function(v) return finite(v) and v % 1 == 0 end,
  number = finite,
  string = function(v) return type(v) == "string" end,
  bool = function(v) return type(v) == "boolean" end,
  pod = function(v) return type(v) == "table" and net.isPod(v) end,
}

local function valid(p, t)
  for i, ty in ipairs(p.schema) do
    local opt = ty:sub(-1) == "?"
    if not (opt and t[i + 1] == nil) and not check[opt and ty:sub(1, -2) or ty](t[i + 1]) then return false end
  end
  return true
end

---------------------------------------------------------------- codec
-- Datagram = encoded header {serverTime} followed by encoded packets {id, args...}.

-- Batches packets per (peer, channel); each datagram stays under MAX_DATAGRAM (unreliable) and goes out on net.flush.
local outbox = {} -- [peer] = {[channel] = {buffer...}}
local scratch = buffer.new()

function net.send(peer, name, ...)
  local p = byName[name] or error("Unknown packet: " .. tostring(name), 2)
  scratch:reset():encode({ p.id, ... })
  local boxes = outbox[peer] or {}
  outbox[peer] = boxes
  local list = boxes[p.channel] or {}
  boxes[p.channel] = list
  local buf = list[#list]
  if not buf or (p.channel == 1 and #buf + #scratch > net.MAX_DATAGRAM) then
    buf = buffer.new():encode(net.now())
    list[#list + 1] = buf
  end
  buf:put(scratch)
end

-- Sends everything batched by net.send.
function net.flush()
  for peer, boxes in pairs(outbox) do
    for ch, list in pairs(boxes) do
      for _, buf in ipairs(list) do peer:send(buf:tostring(), ch, ch == 0 and "reliable" or "unreliable") end
    end
    outbox[peer] = nil
  end
end

-- Decodes a datagram from `dir` ("c2s"/"s2c") and calls on[name](t, time) per packet with t = {id, args...} (args at t[2..]).
-- Malformed or wrong-direction packets are dropped and logged; never errors on bad data.
function net.receive(data, dir, on)
  local r = buffer.new():set(data)
  local ok, time = pcall(r.decode, r)
  if not ok or not finite(time) then return print("[net] dropped bad datagram") end
  if on.header then on.header(time) end
  while #r > 0 do
    local ok2, t = pcall(r.decode, r)
    local p = ok2 and type(t) == "table" and packets[t[1]]
    if not p or p.dir ~= dir or not valid(p, t) then return print("[net] dropped bad packet " .. tostring(p and p.name)) end
    on[p.name](t, time)
  end
end

---------------------------------------------------------------- transports

-- This side's clock. The server's clock is what goes in datagram headers.
net.now = lovr.timer.getTime

-- Thread-Channel host imitating lua-enet, for the in-process (singleplayer/host) client. One local peer.
-- Messages: first byte = kind ("c" connect, "d" disconnect, "0"/"1" data on that channel).
local function channelHost(inbox, outboxName)
  local inCh, outCh = lovr.thread.getChannel(inbox), lovr.thread.getChannel(outboxName)
  local peer = {
    send = function(_, data, ch) outCh:push((ch == 1 and "1" or "0") .. data) end,
    disconnect = function() outCh:push("d") end,
  }
  return {
    peer = peer,
    service = function()
      local m = inCh:pop()
      if not m then return nil end
      local kind = m:sub(1, 1)
      if kind == "c" then return { type = "connect", peer = peer } end
      if kind == "d" then return { type = "disconnect", peer = peer } end
      return { type = "receive", peer = peer, data = m:sub(2), channel = tonumber(kind) }
    end,
    flush = function() end,
  }
end

-- Clears the local channels: they outlive lovr.restart, so stale messages must not leak into the next game.
function net.resetLocal()
  lovr.thread.getChannel("net.c2s"):clear()
  lovr.thread.getChannel("net.s2c"):clear()
end

-- Server side of the local connection.
function net.localServer() return channelHost("net.c2s", "net.s2c") end

-- Client side of the local connection. Returns host, peer (the server).
function net.localClient()
  local h = channelHost("net.s2c", "net.c2s")
  lovr.thread.getChannel("net.c2s"):push("c")
  lovr.thread.getChannel("net.s2c"):push("c")
  return h, h.peer
end

-- Real ENet server host listening on `port` (all interfaces).
function net.enetServer(port) return assert(enet.host_create("*:" .. port, 64, 2), "can't listen on port " .. port) end

-- Real ENet client host connecting to "host:port". Returns host, peer.
function net.enetClient(address)
  local h = enet.host_create(nil, 1, 2)
  return h, h:connect(address, 2)
end

---------------------------------------------------------------- content hash

-- Hash over packets, events and type names: mismatched builds are rejected at hello instead of desyncing later.
function net.contentHash()
  local parts = {}
  for _, p in ipairs(packets) do parts[#parts + 1] = p.name .. table.concat(p.schema, ",") .. p.dir .. p.channel end
  for _, e in ipairs(g.events.list) do parts[#parts + 1] = e.name end
  local typeNames = {}
  for _, t in ipairs(g.types.list) do typeNames[#typeNames + 1] = t.name end
  table.sort(typeNames)
  local s, h = table.concat(parts, ";") .. table.concat(typeNames, ";"), 5381
  for i = 1, #s do h = bit.band(h * 33 + s:byte(i), 0x7fffffff) end
  return h
end

-- POD default fields of a type (what g._add copies), for diffing spawns against.
function net.isDefaultKey(def, k) return k ~= "name" and type(def[k]) ~= "function" and def[k] ~= nil end

function net.copy(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = x end
  return t
end

-- Shallow equality, one level into tables (fields are POD: values or flat tables).
function net.eq(a, b)
  if a == b then return true end
  if type(a) ~= "table" or type(b) ~= "table" then return false end
  for k, v in pairs(a) do if b[k] ~= v then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

return net
