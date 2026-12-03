-- Server Lua state entry. ALWAYS a lovr.thread, even in singleplayer, so `client` is nil here and misplaced calls
-- fail immediately. Started by engine/client/boot.lua with (args). Never loads client/.
lovr = lovr or {}
for _, m in ipairs({ "filesystem", "timer", "thread", "data", "math", "physics" }) do
  lovr[m] = lovr[m] or require("lovr." .. m)
end
local args = ...

require("engine.shared.g")

---@class server
server = {}
server.DT, server.MAX_TICKS = 1 / 60, 4
server.time = 0 -- sim seconds since load (advances by DT per tick)

local nextId = 1000

-- Spawns an authoritative ent (ids count up from 1000) and fires init. Returns the id.
function server.spawn(typeName, fields)
  local e = g._add(nextId, typeName, fields)
  nextId = nextId + 1
  g.call("init", e)
  return e.id
end

-- Idempotent, deferred: the ent leaves g.ents at the end of the tick.
function server.kill(id) return g._kill(id) end

require("engine.shared.loc")
require("events")
local net = require("engine.server.net")
g.requireFolder("content")
g.requireFolder("shared")
loc.lock() -- server/ can't register strings: the server never translates
g.requireFolder("server")

g.call("load", args)
net.start(args)

local quit = lovr.thread.getChannel("server.quit")
local last, debt = lovr.timer.getTime(), 0
while not quit:peek() do
  local now = lovr.timer.getTime()
  debt, last = debt + now - last, now
  local n = 0
  while debt >= server.DT and n < server.MAX_TICKS do
    server.time = server.time + server.DT
    net.poll()
    g.call("tick", server.DT)
    for e in g.query("type") do
      local update = g.types.get(e.type).update
      if update then update(e, server.DT) end
    end
    g.flush()
    net.send()
    debt, n = debt - server.DT, n + 1
  end
  if n == server.MAX_TICKS then debt = 0 end -- too slow: drop time instead of spiralling
  lovr.timer.sleep(0.001)
end
g.call("quit")
quit:pop()
