-- THE event tree. SSOT for game flow: indentation = who fires what. Loaded on both sides.
-- Format: g.defineEvent(name, def?) -- (args): meaning. Fired by: ...
-- Hook in with g.on(name, fn) at module top level. An ent as arg1 also gets g.types[e.type][name](e, ...).
-- {forwardToClient = true}: the server's g.call is re-fired on every client (visual-only handlers there).

---------------------------------------------------------------- engine (don't remove; the engine fires these)
g.defineEvent("load")                -- (args): both sides, once. args = restart/launch args table (engine/*/boot.lua)
g.defineEvent("tick")                -- (dt): server, fixed 1/60. Runs type update hooks, then flush. engine/server/boot.lua
g.defineEvent("update")              -- (dt): client, once per frame, real dt. main.lua
g.defineEvent("draw")                -- (pass): client, once per frame. The render pipeline hooks in here
g.defineEvent("quit")                -- (): both sides, before shutdown
g.defineEvent("keypressed")          -- (key, scancode, repeating): client. main.lua
g.defineEvent("keyreleased")         -- (key, scancode): client
g.defineEvent("mousepressed")        -- (x, y, button): client
g.defineEvent("mousereleased")       -- (x, y, button): client
g.defineEvent("mousemoved")          -- (x, y, dx, dy): client
g.defineEvent("wheelmoved")          -- (dx, dy): client
g.defineEvent("textinput")           -- (text, code): client
g.defineEvent("resize")              -- (w, h): client

g.defineEvent("init")                -- (e): an ent was spawned on this side (not for replicas). Fired by server.spawn/client.spawn

---------------------------------------------------------------- game (add yours below, nested by indentation)
