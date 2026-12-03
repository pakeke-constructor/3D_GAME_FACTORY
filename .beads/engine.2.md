# models: name-referenced lazy models, immediate-mode draw
status: closed
priority: 1
created: 2026-12-03 19:56

User: "everything should be immediate-mode and as stateless as possible", "model-loading should be idempotent. reference by string-name, lazy-auto-load. ergonomics is important".

Steal from skullx11 (src/g.lua:531-622):
- The name is the file basename (`path:match("([^/]+)%.%w+$")`). Duplicate basenames error.
- Draw accepts a name or a resolved handle. Unknown names fail loudly. A soft `isModel(name)` check covers the uncertain cases.
- Change for LOVR: load lazily instead of eagerly. Build the name→path index by walking the assets folder at startup (cheap, catches duplicates early). Then `models[name] = models[name] or lovr.graphics.newModel(path[name])`, which is idempotent by construction.
- No `HEADLESS` hack is needed, since nothing loads until a draw happens. If the sim needs bounds, keep a tiny name→AABB sidecar.
- meshfx (src/modules/meshfx.lua) is the best immediate-mode pattern there. Effects are pure functions of `(time, placement, config)`, the config is never mutated, `render*` pushes geometry and `flush()` issues one draw. Callers keep only `t`.

Shape:
- `client.drawModel("sword", x, y, z, scale, angle, ax, ay, az)`, mirroring `Pass:draw` (batched, see engine.8).
- Ents carry `model = "sword"`. A default draw path renders `ent.model` at the ent transform. A type's `draw` hook is optional.
- Animation is stateless: pose from `(name, anim, t)` each frame.

AutoAtlas (skullx11 lib/AutoAtlas, 360 lines): not imported, decided 2026-12-03.
- It's love2d-specific (Canvas, SpriteBatch, Quads), so it would be a rewrite, not an import, and nothing in 3D consumes it yet.
- If sprites, billboards or particles later need one-draw batching, first try a LOVR array texture: same-size layers, a layer index per instance, no bin-packing.
- Only port `binpack.lua` (pure Lua) if mixed sizes become a real need.

Particles: LOVR has no ParticleSystem. Do SoA POD particles with fixed columns, swap-remove, a per-type cap, and one instanced draw. Skip skullx11's pods custom-field machinery (PodSys.lua:5-110).

## Notes
- 2026-12-03: Done. engine/client/assets.lua: models/ textures/ indexed by basename at startup (dup error), lazy client.model/texture/shader, client.isModel, client.modelBounds. client.drawModel(name, x,y,z, scale, angle,ax,ay,az, opts) + client.drawEnt(e); ents with e.model and no draw hook draw automatically. Test asset models/cube.obj, textures/checker.png. Left open: stateless skeletal animation (can't batch; Model:animate is per-model state), server-side AABB sidecar, particles/sprites.
