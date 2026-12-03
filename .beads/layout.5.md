# nametag: minecraft-style (0,0,0,0.4) background
status: closed
priority: 2
deps: layout.1
created: 2026-12-03 21:51

Overhead nametag (systems/client/overhead.lua after layout.1): minecraft-style, a (0,0,0,0.4) background quad behind the text sized to the text. Doc: DRAW.md if needed.

## Notes
- 2026-12-03 21:59: done. overhead.lua draws (0,0,0,0.4*fade) plane behind tag, width via default font getWidth. If games add a custom default font, add client.textWidth to text.lua.
