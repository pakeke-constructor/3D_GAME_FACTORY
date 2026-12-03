# Template: all Lua under src/
status: closed
priority: 2
created: 2026-12-03 22:02

User: "push the code into a src/** folder. keep the folder structures identical. eg src/content, src/engine etc". "keep main.lua at root, src/** contains all lua". "assets stays same. tools is outside".
So: templates/lovr/{content,engine,systems,*.lua except main.lua+conf.lua (LOVR needs them at root)} -> src/. assets/, localization/, tools/, docs stay at root. Require path must find src/ on both Lua states (client + server thread). Motivation: clean root, code in one place.
Files: main.lua, conf.lua, src/engine/client/boot.lua, src/engine/server/boot.lua, src/engine/shared/g.lua (requireFolder), tools/sandbox/*, all *.md path refs, components.lua/.luarc-style refs.

## Notes
- 2026-12-03 22:10: done. All Lua except main.lua/conf.lua under src/; main.lua sets require path "src/?.lua" (covers server thread too); g.requireFolder reads src/<dir>. assets/ localization/ tools/ docs at root. Smoke/bench/run/loc-dump ok.
