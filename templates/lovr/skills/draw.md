---
name: draw
description: "Drawing: assets, drawing ents, materials, pods (particles), visual components."
---
# Drawing: models, materials, shaders
Everything is immediate mode: nothing is retained between frames, so nothing can go stale.

## Assets (by name, lazy, idempotent)
- Everything in `assets/`: `models/**/<name>.glb|.gltf|.obj`, `textures/**/<name>.png|...`, `shaders/**/<name>.glsl`,
  `post/**/<name>.glsl`. Folders are walked at startup: the name is the file basename, unique per folder (duplicates
  error). Loaded on first use: `client.model(name)` (LOVR Model), `client.texture(name)`, `client.shader(name)`. Unknown names error; `client.isModel(name)` is the soft check.

## Drawing ents
- Ent with `model` and no `draw` hook: drawn automatically at its transform (`x y z yaw pitch roll scale`) with
  `material`, `tint`, `params` (see src/components.lua).
- Custom: the type's `draw = function(e, pass) ... end` runs every frame IN THE ENT'S SPACE: `client.drawModel` coords
  are relative to the ent (origin = its feet, -Z = its forward, scaled by `e.scale`). Limbs/parts = several drawModel
  calls: `client.drawModel("arm", 0.3, 1.4, 0, 1, swing, 1, 0, 0)`. Its own model: `client.drawModel(e.model, 0, 0, 0, 1, 0, 0, 1, 0, e)`.
  Outside hooks (the `draw` event, pods) drawModel is world space.
  Visual-only motion (bob, spin) is computed from time + `e.id` here; never written back to the ent.
- `client.drawModel(name, x, y, z, scale, angle, ax, ay, az, opts)`, opts = `{material=, tint=, params=}`.
- These only RECORD. The frame issues one instanced draw per (model, material) bucket, so 500 rocks = 1 draw.
  Draw raw `pass:` geometry only for debug; it bypasses materials and batching.

## Components (src/systems/client/): set a field, it draws. Fields: src/components.lua
- `text` (+ `textColor`, `textScale`, `textOffset`): world text facing the camera; English source, shown via `loc.tr`.
- `nametag`, and `health`/`maxHealth` (bar, hidden when full): above the ent's top (`height`, else model bounds),
  constant screen size, fade past 30 m, depth-tested.
- `billboard = "smoke"` (texture name), size `scale`, `tint`, `billboardAxis = "y"` for upright. One draw per texture.
- `client.popup(x, y, z, str, {r,g,b}?, scale?)`: floating damage numbers / "+3". Pass translated text.
- Camera-facing: always `client.facing(axis?)` (one reused quaternion), never your own maths.
- One stateless file per component: `g.query(field)` in the `draw` (models) or `drawTransparent` (text, bars) event.
  New ones go next to them; keep each under ~60 lines.

## Pods (src/engine/client/pods.lua): zero-allocation client-only entities with logic
Gibs, sparks, popups, homing pickups, grass: thousands of tiny client-only things. Never ents (no ids, no GC).
```lua
client.definePod("gib", { model = "gib", material = "rust", gravity = 9.8, life = 2, maxCount = 500,
  update = function(p, dt) if p.y < 0 then p.y, p.vy = 0, -p.vy * 0.5 end end })
client.spawnPod("gib", x, y, z, vx, vy, vz, data) -- nil at maxCount
```
- `p` fields: `x y z vx vy vz rot scale life data`. The engine moves `p` by its velocity, then calls `update`.
  `life` = seconds left; set it to 0 to remove. `data` = one payload per pod (eg an ent id, a string).
- Default draw: `model` at the pod (`scale`, `rot` about +Y) with the def's `material`/`tint`/`params`: one
  instanced draw for all of them. Or `draw = function(p, pass)` calling `client.drawModel`.
- `p` is one reused cursor table: never keep it, never store anything else on it.

## Materials (src/materials.lua, client only)
```lua
client.defineMaterial("rust",  { shader = "toon", color = "#aa5533", bands = 3 })
client.defineMaterial("ghost", { shader = "hologram", blend = "add", shadow = false, scan = 12 })
client.defineMaterial("crate", { shader = "toon", tex = "crate_wood" })      -- string = texture name
```
- Reserved keys: `shader` (default "default"), `blend` (BlendMode: "alpha", "add", ... => transparent phase, sorted
  back-to-front, no depth write), `shadow` (default true), `cull` ("back"/"front").
- Every other key is sent to the shader by name: number, `{x,y,z,w}`, `"#rrggbb[aa]"` (colour, linear vec4), other
  string = texture. A key the shader doesn't declare errors on first use. Variables a material doesn't set are ZERO.
- No `material` = material "default" (src/materials.lua, assets/shaders/default.glsl): the model's own glTF colours/textures,
  tinted, unlit (shape comes from SSAO, skills/render.md):
  `sunColor` where lit, `ambient` in sun shadow.

## Shaders (game-owned: rewrite freely for the look)
- `assets/shaders/<name>.glsl`: fragment stage, `vec4 lovrmain()`. Optional `<name>.vert.glsl`, else
  `default.vert.glsl`. `depth.glsl` draws shadow casters. Snippets in `assets/shaders/lib/`, via `#include`.
- EVERY material shader (both stages) starts with `#include "assets/shaders/lib/instance.glsl"`. It gives `instance.tint`
  and `instance.params` (per-ent values: never use uniforms for those). Custom vertex stages call `instancePosition()`.
- Scene inputs: every key of `client.scene` (sunDirection, sunColor, ambient, ...) is sent to every shader that
  declares a uniform of that name. Opt in by declaring it.

## Frame
Order, shadows, post, HUD: skills/render.md. `pass:getStats().draws` == bucket count.
Animated/skinned models can't share a pose across instances: not supported yet.
