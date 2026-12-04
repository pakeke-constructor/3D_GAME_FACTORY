-- Net plumbing shared by both sides: packet codec, transports, content hash. Replication lives in src/engine/{server,client}/net.lua.
-- Transports are "hosts" with the lua-enet API (host:service() -> {type, peer, data}, peer:send(data, ch, mode)).
-- Singleplayer uses a thread-Channel host with the same API, so nothing above here branches on local vs remote.
local buffer = require("string.buffer")
local enet = require("enet")
require("table.clear")

local net = {}
net.PROTOCOL = 1
net.MAX_DATAGRAM = 1200 -- bytes. Bigger unreliable datagrams would fragment (and fragments stall)
net.REPEAT = 0.3        -- seconds a changed field keeps being re-sent on the unreliable channel
net.RESYNC = 1          -- seconds between full resyncs of each ent
net.TIMEOUT = 3         -- seconds without news before a replica is dropped (> RESYNC)
net.INTERP_DELAY = 0.1  -- seconds replicas are drawn behind the server
net.TRANSFORM = { x = false, y = false, z = false, yaw = true, pitch = true, roll = true } -- [field] = is angle

-- This side's clock, stamped on every datagram. The server replaces it with sim time (replicas interpolate on it).
net.now = lovr.timer.getTime

---------------------------------------------------------------- validation

local function finite(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end

-- True if v is POD: finite numbers, strings, bools, tables of those up to `depth` levels (default 3), max 256 keys each.
function net.isPod(v, depth)
  local t = type(v)
  if t == "number" then return finite(v) end
  if t == "string" or t == "boolean" then return true end
  depth = depth or 3
  if t ~= "table" or depth == 0 then return false end
  local n = 0
  for k, x in pairs(v) do
    n = n + 1
    if n > 256 or not (type(k) == "string" or finite(k)) or not net.isPod(x, depth - 1) then return false end
  end
  return true
end

local check = {
  int = function(v) return finite(v) and v % 1 == 0 end,
  string = function(v) return type(v) == "string" end,
  pod = function(v) return type(v) == "table" and net.isPod(v) end,
  ["pod?"] = function(v) return v == nil or type(v) == "table" and net.isPod(v) end,
}

local packets, byName = require("engine.shared.net_packets"), {}
for i, p in ipairs(packets) do
  p.tag, p.checks = string.char(i), {}
  for j, ty in ipairs(p.schema) do p.checks[j] = check[ty] or error("Unknown arg type " .. ty .. " in packet " .. p.name) end
  byName[p.name] = p
end

---------------------------------------------------------------- codec
-- Datagram = encoded header (sender's net.now()) followed by packets, each = id byte then one encoded value per arg.
-- Field names in the key dictionary go on the wire as small ints; numbers stay native doubles.

local packed, reader, dict -- codec buffers sharing the key dictionary; made by net.init
local outbox = setmetatable({}, { __mode = "k" }) -- [peer] = {[channel] = buffer}, sent on net.flush

-- Builds the key dictionary: every field documented in src/components.lua plus every ent type default key, sorted. Both
-- sides build it from the same files (the content hash covers it). Called once content is loaded, before any packet.
function net.init()
  local seen = {}
  dict = {}
  local function add(k)
    if not seen[k] then seen[k] = true; dict[#dict + 1] = k end
  end
  for k in lovr.filesystem.read("src/components.lua"):gmatch("%-%-%-@field ([%w_]+)") do add(k) end
  for _, def in ipairs(g.entTypes.list) do
    for k in pairs(def) do if type(k) == "string" and net.isDefaultKey(def, k) then add(k) end end
  end
  table.sort(dict)
  packed, reader = buffer.new({ dict = dict }), buffer.new({ dict = dict })
end

-- Encodes one packet. Returns a scratch buffer (valid until the next pack) and the packet's channel.
function net.pack(name, ...)
  local p = byName[name] or error("Unknown packet: " .. tostring(name))
  packed:reset():put(p.tag)
  for i = 1, #p.schema do packed:encode((select(i, ...))) end
  return packed, p.channel
end

-- Queues packed packets for `peer`. Unreliable datagrams are cut at MAX_DATAGRAM.
function net.post(peer, data, channel)
  local boxes = outbox[peer]
  if not boxes then boxes = { [0] = buffer.new(), buffer.new() }; outbox[peer] = boxes end
  local buf = boxes[channel]
  if channel == 1 and #buf > 0 and #buf + #data > net.MAX_DATAGRAM then
    peer:send(buf:tostring(), 1, "unreliable")
    buf:reset()
  end
  if #buf == 0 then buf:encode(net.now()) end
  buf:put(data)
end

function net.send(peer, name, ...) net.post(peer, net.pack(name, ...)) end

-- Sends everything queued.
function net.flush()
  for peer, boxes in pairs(outbox) do
    for ch = 0, 1 do
      local buf = boxes[ch]
      if #buf > 0 then peer:send(buf:tostring(), ch, ch == 0 and "reliable" or "unreliable"); buf:reset() end
    end
  end
end

local args = {}

local function decodePacket()
  local p = packets[reader:get(1):byte()]
  if p then for i = 1, #p.schema do args[i] = reader:decode() end end
  return p
end

-- Decodes a datagram from `dir` ("c2s"/"s2c"): on.header(time) once, then on[name](args...) per packet.
-- Malformed or wrong-direction packets are dropped and logged; never errors on bad data.
function net.receive(data, dir, on)
  reader:set(data)
  local ok, time = pcall(reader.decode, reader)
  if not ok or not finite(time) then return print("[net] dropped bad datagram") end
  if on.header then on.header(time) end
  while #reader > 0 do
    local ok2, p = pcall(decodePacket)
    if not (ok2 and p and p.dir == dir) then return print("[net] dropped bad packet") end
    for i, valid in ipairs(p.checks) do
      if not valid(args[i]) then return print("[net] dropped bad packet " .. p.name) end
    end
    on[p.name](unpack(args, 1, #p.schema))
  end
end

---------------------------------------------------------------- transports

-- Thread-Channel host imitating lua-enet, for the in-process client. One peer, lossless and ordered, so the ENet
-- channel is dropped. Messages: true = connect, false = disconnect, string = data.
local function channelHost(inName, outName)
  local inCh, outCh = lovr.thread.getChannel(inName), lovr.thread.getChannel(outName)
  local peer = {
    send = function(_, data) outCh:push(data) end,
    disconnect = function() outCh:push(false) end,
  }
  local ev = { peer = peer } -- reused: callers don't keep events
  return {
    peer = peer,
    service = function()
      local m = inCh:pop()
      if m == nil then return nil end
      ev.type = m == true and "connect" or m == false and "disconnect" or "receive"
      ev.data = m
      return ev
    end,
    flush = function() end,
  }
end

-- Server side of the local connection.
function net.localServer() return channelHost("net.c2s", "net.s2c") end

-- Client side of the local connection. Returns host, peer (the server). Clears the channels first: they outlive
-- lovr.restart, and the previous server thread is gone by now.
function net.localClient()
  local c2s, s2c = lovr.thread.getChannel("net.c2s"), lovr.thread.getChannel("net.s2c")
  c2s:clear()
  s2c:clear()
  c2s:push(true)
  s2c:push(true)
  local h = channelHost("net.s2c", "net.c2s")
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

-- Hash over packets, events, ent types (definition order) and the key dictionary: mismatched builds are rejected at hello, not desynced later.
function net.contentHash()
  local b = buffer.new()
  for _, p in ipairs(packets) do b:put(p.name, p.dir, p.channel, table.concat(p.schema, ","), ";") end
  for _, e in ipairs(g.events.list) do b:put(e.name, ";") end
  for _, t in ipairs(g.entTypes.list) do b:put(t.name, ";") end
  b:put(table.concat(dict, ","))
  local s, h = b:tostring(), 5381
  for i = 1, #s do h = bit.band(h * 33 + s:byte(i), 0x7fffffff) end
  return h
end

---------------------------------------------------------------- POD fields

-- True if def[k] is a default field (what g._add copies onto new ents).
function net.isDefaultKey(def, k) return k ~= "name" and def[k] ~= nil and type(def[k]) ~= "function" end

-- Shallow equality, one level into tables (fields are values or flat tables).
function net.eq(a, b)
  if a == b then return true end
  if type(a) ~= "table" or type(b) ~= "table" then return false end
  for k, v in pairs(a) do if b[k] ~= v then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

-- Returns a copy of v, reusing `into` when both are tables.
function net.copy(v, into)
  if type(v) ~= "table" then return v end
  if type(into) == "table" then table.clear(into) else into = {} end
  for k, x in pairs(v) do into[k] = x end
  return into
end

return net
