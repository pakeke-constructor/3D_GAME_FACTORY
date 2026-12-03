# LOVR template: rendering pipeline + entity system
status: closed
priority: 1
created: 2026-12-03 19:56

User: "create a full rendering pipeline and object-system for lovr."
Goes into `templates/lovr/` so every factory project starts with an opinionated, pre-decided structure. Agents must not have to invent ECS, rendering or sync, and must not trip over them.

User's concepts (these take precedence):
- Ents have ids that always go up, starting at 1000.
- Ents with negative ids are clientside only.
- Ents contain only plain-old-data, so syncing is easy.
- 3D models: everything immediate-mode and as stateless as possible.
- Model loading is idempotent. Models are referenced by string name and lazy-auto-loaded. "ergonomics is important".
- **IMPORTANT:** Starting a new game calls `lovr.restart()` with args. A running instance is a single game instance, so state can live inline in modules with no risk of leaking across playthroughs.

Prior art (read via subagents; findings are in the sub-issues):
- `C:/_PROGRAMMING/_skullx11`: love2d multiplayer roguelike. Key files: src/world/{ECS,Entity,World}.lua, src/g.lua, src/mm/{mm,replication}.lua, src/modules/objects/Registry.lua, src/modules/live.lua, src/modules/meshfx.lua, src/modules/fscanvas/fscanvas.lua, src/components.lua.
- `C:/_PROGRAMMING/LOVR/learning_1/src/projects/`: LOVR 0.19 experiments. 10_world has a deferred pipeline (G-buffer, shadow, SSAO/GI, post; `SHOT=out.png` screenshot env). 7_shadow_mapping has a minimal sun shadow.
- LOVR 0.19 binary: `C:/_PROGRAMMING/LOVR/LOVR/lovr.exe`. Source: `C:/_PROGRAMMING/LOVR/LOVR_SOURCE`. Primer: `templates/lovr/LOVR.md`.

Global "don't copy" list from skullx11:
- The 2600-line `g.lua` god-module. Keep the global `g` namespace and its conventions (see engine.1), but split the implementation by domain from day one.
- Def fields (including functions) copied onto instances. This is what made ents non-POD and caused SKIP_FIELDS, ref encoding and stubs.
- The 417-line typecheck DSL. Asserts in `define*` are enough.
- The ownership zoo (netOwned, claimBody, spawnOwned, clientHealth prediction).
- Scattered post-fx modules.

To close: whole-template smoke test (server thread, replication, text, pods, restart round-trip); ENGINE.md is the one map for agents and says a type defined on only one side gets the client rejected ("build mismatch").

## Notes
- 2026-12-03 21:45: closed. All subs done. tools/sandbox/smoke.lua = whole-template smoke test (server thread, replication, text, pods, restart) passes headless; fixed missing-position crash (defineType defaults x/y/z=0). ENGINE.md states build-mismatch rule.
