# Game (LOVR 0.19 template)
Multiplayer 3D game: LOVR 0.19 (LuaJIT) + ENet. There is ALWAYS a server, in its own Lua state (a lovr.thread), even in singleplayer.
Read the doc for your task before the code.

## Docs
- LOVR.md: 0.19 gotchas (math, shaders, physics, missing APIs). Everything else: `lovr_docs`
- NET.md: replication, client input, packets
- DRAW.md: assets, drawing ents, materials, pods, visual components
- RENDER.md: frame order, scene, shaders, post, bench
- TEXT.md: drawText, rich text tags, fonts
- SANDBOX.md: checking your work (scripts, screenshots, live REPL)
- SCRATCH_MEMORY.md: this project's lessons. Gotchas and decisions go there, not here

## Layout
```
main.lua                    forwards LOVR callbacks into events. No game code
conf.lua                    window, identity
src/events.lua              THE event tree (SSOT for game flow)
src/components.lua          every ent field, documented (LuaLS + net key dict)
src/content/<type>.lua      one file per ent type (g.defineEntType). Both sides
src/content/keywords.lua    localization glossary
src/systems/<side>/         shared/ server/ client/. Folder = side
src/materials.lua           materials (client)
src/post.lua                post chain (client)
src/bench.lua               perf budgets
src/engine/                 template-owned: read docs, not this code
src/engine/shared/net_packets.lua   every packet
assets/                     models/ textures/ shaders/ post/ fonts/, by file basename. Client only
localization/prompt.md      translator prompt
```
- src/content/ and src/systems/ are auto-required (recursive, sorted). No manifests.
- Ent types, events and packets must match on both sides (else "build mismatch"): define ent types in src/content/ only.
- Example (replace): src/content/cube.lua, src/systems/server/world.lua, tools/sandbox/smoke.lua.

## Namespaces
- `g.*` shared: `defineEntType defineEvent on call query get ents entTypes`
- `server.*` server only: `spawn kill time DT`
- `client.*` client only: `spawn kill restart args`
On the wrong side the namespace is nil, so calls error.

## Ents
- Entities are POD tables. (numbers, strings, bool values only.). Refs are ids (`e.target = 1004`): `g.get(id)`.
- Ids: server ents from 1000 up; client-only ents negative.
- `server.spawn(type, fields) -> id`. `server.kill(id)`: idempotent, deferred to end of tick.
- Components are plain fields (`e.model = "rock"`). `for e in g.query("model") do`: live ents with that field.
- (Ents spawned this tick may show up next tick. Spawning while iterating is safe.)
- `init` runs on the spawning side only; replicas never run it.
- Transform: `x y z` (meters, +Y up, -Z forward), `yaw pitch roll` (radians), `scale`.

```lua
-- src/content/rock.lua
g.defineEntType("rock", {
  model = "rock", hp = 3,                -- POD values = default fields
  update = function(e, dt) end,          -- server, every tick
  draw = function(e, pass) end,          -- client, optional (default: draws e.model)
  entityHit = function(e, amount) end,   -- any event by g.defineEvent: (when e is arg1 of g.call)
})
```

## Events
- `g.defineEvent(name, {forwardToClient=bool})`: defines an event. called on client and server.
- `g.call(name, arg1, ...)`: handlers in registration order, then arg1's type hook if arg1 is an ent.
- `g.on(name, fn)`: module top level only. Unknown events error.
- Server tick (fixed 1/60): `tick`, each type's `update`, flush. Client: `update` (real dt), `draw`.
- `g.trace = true`: prints the call tree.

## Lifecycle
- One process = one game. `client.restart(args)` rebuilds every Lua state (server too): module-level state is safe.
- `client.args` (also passed to `load`): `--key=value --flag` -> `{key = "value", flag = true}`. Restart args override (`false` clears).

## Localization
Every player-visible string goes through `loc`. English text is the key. Details: src/engine/shared/loc.lua.
- `loc("Start game")`, `loc.interp("%{n} coins")`, `loc.keyword("pulse", "meaning")`: module top level only, in
  src/content/, src/systems/shared/ or src/systems/client/. `{context = ...}` for ambiguous text.
- Server never translates: replicate English + vars, client shows `loc.tr(text, vars)`.
- Switch: `loc.setLocale("fr")` + `client.restart()`. Test: `lovr . --locale=fr`.

## Text, drawing, multiplayer
- Text: all of it (3D and HUD) via `client.drawText(pass, str, x, y, z, opts)`. TEXT.md.
- Drawing: set `e.model` (+ `e.material`, `e.tint`), or call `client.drawModel(...)` in a `draw` hook. Immediate mode,
  auto-instanced: one draw call per (model, material). DRAW.md, RENDER.md.
- Multiplayer: server-authoritative; every server ent field replicates. Clients send intent with `client.sendInput(data)`
  (server event `input(peerId, data)`). `e.owner = peerId` lets that client move the ent. NET.md.

## Commands
- `lovr .` singleplayer. `--host=7777` host. `--join=ip:7777` join.
- `python tools/sandbox/run.py .workspace/<script>.lua [--headless]`: sandbox script
- `python tools/sandbox/run.py --model <name> out.png`: model sheet
- `python tools/sandbox/run.py tools/sandbox/smoke.lua --headless`: engine smoke test
- `lovr . --bench`: perf budgets
- `lovr . --loc-dump`, then `python tools/localization/localize.py [locale ...]`: translate (env OPENAI_API_KEY, LOC_MODEL)
