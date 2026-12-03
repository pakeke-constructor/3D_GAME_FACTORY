# Engine map (read this first)
LOVR 0.19 game template. Multiplayer from day one: there is ALWAYS a server, in its own Lua state (a lovr.thread),
even in singleplayer. Primer for LOVR itself: LOVR.md.

## Layout
```
main.lua                forwards LOVR callbacks into events. Never put game code here
conf.lua                window/identity. All other Lua is in src/ (the require root: require("engine.shared.g"))
src/events.lua          THE event tree (SSOT for game flow). Read it to follow the game
src/components.lua      every ent field, documented (LuaLS only)
src/content/            one file per ent type: g.defineType(...), + keywords.lua (loc glossary). Loaded on BOTH sides
src/systems/<side>/     shared/ server/ client/: systems listen to events (g.on) and give components (ent fields)
                        behaviour. The folder is the side: src/systems/server/ never loads on the client and vice versa
src/engine/             template-owned. Read the docs, not the code
assets/                 models/ textures/ shaders/ post/ fonts/, referenced by file basename (DRAW.md). Client only
```
src/content/cube.lua and src/systems/server/world.lua are a minimal example (a spinning cube), tools/sandbox/smoke.lua tests the
engine with it: replace all three. src/content/ and src/systems/ are auto-required, recursively, sorted. No manifests.
Types, events and packets must match on both sides: define types in src/content/ only. A type defined on one side gets
the client rejected ("build mismatch").
Check your work by running it: scripted tests, screenshots, model sheets, live REPL: SANDBOX.md.

## Namespaces: what is called where
- `g.*` shared, defining + lookup: `g.defineType`, `g.defineEvent`, `g.on`, `g.call`, `g.query`, `g.get`, `g.ents`, `g.types`.
- `server.*` server only (authoritative sim): `server.spawn`, `server.kill`, `server.time`, `server.DT`.
- `client.*` client only (visuals, input, prediction): `client.spawn`, `client.kill`, `client.restart`, `client.args`.
Calling `client.*` on the server errors (it's nil there), and vice versa.

## Ents
- POD tables: numbers, strings, bools, flat tables of those. Refs to other ents are ids (`e.target = 1004`), use `g.get(id)`.
- Ids: server ents count up from 1000. Client-only ents (fx, popups) are negative.
- `server.spawn(type, fields) -> id`, `server.kill(id)`: kill is idempotent and deferred to the end of the tick.
- Components are plain fields (`e.model = "rock"`). `for e in g.query("model") do ... end` iterates live ents with that
  field. Cached until the next flush: it skips ents killed or stripped of the field since, but ents spawned mid-tick
  may only show up next tick. Spawning while iterating is safe.
- `init` hook/event runs on the spawning side only; replicas never run it.
- Transform: `x, y, z` (meters, Y up, -Z forward), optional `yaw, pitch, roll` (radians), `scale`.

```lua
-- src/content/rock.lua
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
One process = one game. `client.restart(args)` rebuilds every Lua state (server too). Module-level state is therefore
safe: it can never leak into the next game. `client.args` (also passed to `load` on both sides) = the command line
(`lovr . --key=value --flag` gives `{key = "value", flag = true}`), overridden by the restart args (POD; `false` clears).

## Localization
gettext-style, the English text is the key. Every player-visible string goes through `loc` (details: src/engine/shared/loc.lua).
- `local TITLE = loc("Start game")` / `loc.interp("%{n} coins")` / `loc.keyword("pulse", "what it means")` at MODULE TOP
  LEVEL only, in src/content/, src/systems/shared/ or src/systems/client/. Registering later errors. Use `{context = ...}` for ambiguous text.
- The server never translates: replicate English source text + vars, clients show it with `loc.tr(text, vars)`.
- Language: `loc.setLocale("fr")` + `client.restart()`. `lovr . --locale=fr` to test. `loc.locale` = current code.
- Translate: `lovr . --loc-dump`, then `python tools/localization/localize.py [locale ...]` (env OPENAI_API_KEY,
  LOC_MODEL, optional OPENAI_BASE_URL). Per-game translator prompt: localization/prompt.md. Glossary: src/content/keywords.lua.

## Text
All text goes through `client.drawText(pass, str, x, y, z, opts)` (3D and 2D HUD). Rich tags (`{c r=1}red{/c}`,
`{wavy}`, `{coin}` icons), fonts from `assets/fonts/`, custom effects: TEXT.md.

## Drawing
Immediate mode, auto-instanced: set `e.model = "rock"` (and optionally `e.material`, `e.tint`) and it draws; or call
`client.drawModel(name, x, y, z, scale, angle, ax, ay, az, opts)` from a type's `draw` hook every frame. One draw call
per (model, material), however many ents. Assets by basename, from assets/ (models/, textures/, shaders/, post/, fonts/). Materials: src/materials.lua.
Details and shader rules: DRAW.md. Frame order, post, budgets (`lovr . --bench`): RENDER.md.
Ready-made visual components (text, nametag, health bar, billboard, popup): set the field, DRAW.md (Components).

## Multiplayer
Server-authoritative and automatic: every server ent field replicates to clients (field diffs, self-healing resync).
Clients send intent with `client.sendInput(data)` (server event `input(peerId, data)`); `e.owner = peerId` lets that
client move the ent itself. `lovr . --host=7777` / `lovr . --join=ip:7777`. Details and rules: NET.md.
