-- THE event tree. SSOT for game flow: indentation = who fires what. Loaded on both sides.
-- Format: g.defineEvent(name, def?) -- (args): meaning. Fired by: ...
-- Hook in with g.on(name, fn) at module top level. An ent as arg1 also gets g.types[e.type][name](e, ...).
-- {forwardToClient = true}: the server's g.call is re-fired on every client (visual-only handlers there).

---------------------------------------------------------------- engine (don't remove; the engine fires these)
g.defineEvent("load")                -- (args): both sides, once. args = client.args (command line + restart args)
g.defineEvent("tick")                -- (dt): server, fixed 1/60. Runs type update hooks, then flush. engine/server/boot.lua
g.defineEvent("update")              -- (dt): client, once per frame, real dt. main.lua
g.defineEvent("draw")                -- (pass): client, record phase: queue client.drawModel calls. Fired by client.renderFrame
g.defineEvent("drawTransparent")     -- (pass): client, world-space immediate draws (text, bars) after opaque. client.renderFrame
g.defineEvent("drawHud")             -- (pass): client, 2D screen space (pixels, y down) after post. client.renderFrame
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

-- net (see NET.md)
g.defineEvent("peerJoined")          -- (peerId): server. A client passed hello. Spawn its player with owner = peerId
g.defineEvent("peerLeft")            -- (peerId): server. Its ents stay until you kill them
g.defineEvent("input")               -- (peerId, data): server. client.sendInput(data) arrived. data is POD: validate it
g.defineEvent("connected")           -- (peerId): client. The server welcomed us; client.peerId is set
g.defineEvent("disconnected")        -- (reason): client. Lost/rejected; all replicas are gone. Usually client.restart()

---------------------------------------------------------------- game (add yours below, nested by indentation)
