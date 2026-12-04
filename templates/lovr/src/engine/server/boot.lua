-- Server Lua state entry. ALWAYS a lovr.thread, even in singleplayer, so `client` is nil here and misplaced calls
-- fail immediately. Started by src/engine/client/boot.lua with (args, quit channel). Never loads src/systems/client/.
lovr = {} -- threads start without it
for _, m in ipairs({ "filesystem", "timer", "thread", "data", "math", "physics" }) do lovr[m] = require("lovr." .. m) end
local crashReport = require("engine.shared.crash")

-- Crashes rethrow as a crashReport (built before the stack unwinds) for lovr.threaderror.
local ok, report = xpcall(function(args, quit)
  require("engine.shared.g")

  ---@class server
  server = {}
  server.DT = 1 / 60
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
  g.requireFolder("systems/shared")
  loc.lock() -- src/systems/server/ can't register strings: the server never translates
  g.requireFolder("systems/server")

  net.start(args)
  g.call("load", args)

  local entTypes, DT, MAX_TICKS = g.entTypes, server.DT, 4
  local last, debt = lovr.timer.getTime(), 0
  while not quit:peek() do
    local now = lovr.timer.getTime()
    debt, last = debt + now - last, now
    local n = 0
    while debt >= DT and n < MAX_TICKS do
      server.time = server.time + DT
      net.poll()
      g.call("tick", DT)
      for e in g.query("type") do
        local update = entTypes.get(e.type).update
        if update then update(e, DT) end
      end
      g.flush()
      net.send()
      debt, n = debt - DT, n + 1
    end
    if n == MAX_TICKS then debt = 0 end -- too slow: drop time instead of spiralling
    lovr.timer.sleep(0.001)
  end
  g.call("quit")
end, crashReport, ...)
if not ok then error(report, 0) end
