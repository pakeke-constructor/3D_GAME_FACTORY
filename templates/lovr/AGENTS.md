# Game project (LOVR 0.19 template)
Multiplayer 3D game on LOVR 0.19 (LuaJIT) + ENet. There is ALWAYS a server thread, even in singleplayer.
Docs are short. Read the one for your task before you read code. src/engine/ is template-owned: read the docs, not the engine code.

## Docs
- ENGINE.md: Layout, namespaces (g/server/client), ents, events, lifecycle, localization
- LOVR.md: LOVR 0.19 gotchas (math, shaders, physics, APIs that don't exist). For the rest, use lovr_docs
- NET.md: replication, client->server, packets
- DRAW.md: assets by name, drawing ents, materials, instancing, pods
- RENDER.md: frame order, scene inputs, shaders, post, bench budgets
- TEXT.md: client.drawText, rich text tags, fonts
- SANDBOX.md: how to check your work (scripts, screenshots, live REPL)
- localization/prompt.md: translator prompt (game tone, keywords)

## Where things go
- Game flow: src/events.lua (SSOT event tree)
- Ent fields: src/components.lua
- Ent types: src/content/<type>.lua. Glossary: src/content/keywords.lua
- Behaviour: src/systems/{shared,server,client}/ (the folder decides the side)
- Look: src/materials.lua, src/post.lua, assets/shaders/, assets/post/
- Packets: src/engine/shared/net_packets.lua
- Perf budgets: src/bench.lua
- Assets: assets/{models,textures,shaders,post,fonts}/ (referenced by file basename)

## Commands
- `lovr .`: singleplayer. `--host=7777`: host. `--join=ip:port`: join
- `python tools/sandbox/run.py .workspace/<script.lua> [--headless]`: sandbox scripts (SANDBOX.md)
- `python tools/sandbox/run.py --model <name> out.png`: model sheet
- `python tools/sandbox/run.py tools/sandbox/smoke.lua --headless`: engine smoke test
- `lovr . --bench`: perf budgets (RENDER.md)
- `lovr . --loc-dump`, then `python tools/localization/localize.py`: translate text

## Memory
SCRATCH_MEMORY.md holds lessons learned on this project. Add gotchas and decisions there, not here.
