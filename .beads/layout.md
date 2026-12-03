# Template layout: systems/, assets/, net packet helpers, sandbox dt, nametag bg
status: closed
priority: 2
created: 2026-12-03 21:51

User request (templates/lovr): fixed time step 1/60 for sandbox; minecraft-style nametags with (0,0,0,0.4) background; remove client/ -> systems/[server|client|shared]/*.lua ("systems listen to callbacks, and give behaviour to components"); post/ and shaders/ -> assets/post, assets/shaders ("auto-load them tho by walking directory!"); textures/ and fonts/ -> assets/**; net_packets more concise: {"welcome", {"int"}, "s2c"} -> s2c("welcome", {"int"}).
Motivation: one obvious place for game behaviour (systems/<side>/) and for data files (assets/), less boilerplate for agents.

## Notes
- 2026-12-03 21:59: all subs closed (commits 53bfd2a + next).
