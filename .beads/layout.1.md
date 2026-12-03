# systems/[server|client|shared] replace client/ server/ shared/
status: closed
priority: 2
created: 2026-12-03 21:51

Remove top-level client/ server/ shared/ game folders; replace with systems/server, systems/client, systems/shared (auto-required, folder = side). "systems listen to callbacks, and give behaviour to components." client/components/*.lua become systems/client/*.lua. server/world.lua -> systems/server/world.lua. shared/keywords.lua is a loc glossary, not a system: move where it fits (e.g. content/).
Files: engine/client/boot.lua, engine/server/boot.lua, client/, server/, shared/, ENGINE.md, DRAW.md, components.lua, tools/ refs, any doc mentioning these paths.

## Notes
- 2026-12-03 21:55: done. client/components -> systems/client, server/world -> systems/server, systems/shared (empty, .gitkeep), shared/keywords -> content/keywords. Boots load systems/shared + systems/<side>. Smoke/bench/run ok.
