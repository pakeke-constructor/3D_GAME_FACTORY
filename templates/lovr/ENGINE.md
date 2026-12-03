# Engine map (read this first)
LOVR 0.19 game template. Multiplayer from day one: there is ALWAYS a server, in its own Lua state (a lovr.thread),
even in singleplayer. Primer for LOVR itself: LOVR.md.

## Layout
```
main.lua            forwards LOVR callbacks into events. Never put game code here
events.lua          THE event tree (SSOT for game flow). Read it to follow the game
components.lua      every ent field, documented (LuaLS only)
content/            one file per ent type: g.defineType(...). Loaded on BOTH sides
shared/ server/ client/   game systems. The folder is the side: server/ never loads on the client and vice versa
engine/             template-owned. Read the docs, not the code
```
All folders above are auto-required, recursively, sorted. No manifests.

## Namespaces: what is called where
- `g.*` shared, defining + lookup: `g.defineType`, `g.defineEvent`, `g.on`, `g.call`, `g.query`, `g.get`, `g.ents`, `g.types`.
- `server.*` server only (authoritative sim): `server.spawn`, `server.kill`, `server.time`, `server.DT`.
- `client.*` client only (visuals, input, prediction): `client.spawn`, `client.kill`, `client.restart`, `client.args`.
Calling `client.*` on the server errors (it's nil there), and vice versa.

## Ents
- POD tables: numbers, strings, bools, flat tables of those. Refs to other ents are ids (`e.target = 1004`), use `g.get(id)`.
- Ids: server ents count up from 1000. Client-only ents (fx, popups) are negative.
- `server.spawn(type, fields) -> id`, `server.kill(id)`: kill is idempotent and deferred to the end of the tick.
- Components are plain fields (`e.model = "rock"`). `for e in g.query("model") do ... end` iterates ents with that field.
- Transform: `x, y, z` (meters, Y up, -Z forward), optional `yaw, pitch, roll` (radians), `scale`.

```lua
-- content/rock.lua
g.defineType("rock", {
  model = "rock", hp = 3,                       -- POD values = default fields
  update = function(e, dt) end,                 -- server, every tick
  draw = function(e, pass) end,                 -- client, optional (default: draws e.model)
  entityHit = function(e, amount) end,          -- any event name: called when e is arg1 of g.call
})
```

## Events
- `g.call(name, arg1, ...)`: handlers in registration order, then `g.types.get(arg1.type)[name]` if arg1 is an ent.
- `g.on(name, fn)` at module top level only. Unknown events error.
- Server tick (fixed 1/60): `tick` event, then each type's `update`, then flush. Client: `update` (real dt), `draw`.
- `g.trace = true` prints the indented call tree until set false. Use it to see the real flow.

## Game lifecycle
One process = one game. `client.restart(args)` rebuilds every Lua state (server too); args arrive as `client.args`
and in the `load` event. Module-level state is therefore safe: it can never leak into the next game.
Command line: `lovr . --key=value --flag` gives `client.args = {key = "value", flag = true}`.
