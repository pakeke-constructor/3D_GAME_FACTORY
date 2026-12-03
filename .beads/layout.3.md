# assets/: move models textures fonts shaders post, directory-walk autoload
status: open
priority: 2
deps: layout.1
created: 2026-12-03 21:51

Move models/ textures/ fonts/ shaders/ post/ under assets/. Shaders and post shaders resolved by walking the directory (basename index like models), not hardcoded paths. Files: engine/client/assets.lua, draw.lua, text.lua, post.lua, materials.lua, shader #includes, DRAW.md RENDER.md TEXT.md ENGINE.md.
