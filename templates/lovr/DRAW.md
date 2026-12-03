# Drawing: models, materials, shaders
Everything is immediate mode: nothing is retained between frames, so nothing can go stale.

## Assets (by name, lazy, idempotent)
- `models/**/<name>.glb|.gltf|.obj`, `textures/**/<name>.png|...`: the name is the file basename, unique per folder
  (duplicates error at startup). Loaded on first use: `client.model(name)` (LOVR Model), `client.texture(name)`,
  `client.shader(name)`. Unknown names error; `client.isModel(name)` is the soft check.

## Drawing ents
- Ent with `model` and no `draw` hook: drawn automatically at its transform (`x y z yaw pitch roll scale`) with
  `material`, `tint`, `params` (see components.lua).
- Custom: the type's `draw = function(e, pass) ... end` runs every frame; call `client.drawModel` / `client.drawEnt(e)` in it.
  Visual-only motion (bob, spin) is computed from time + `e.id` here; never written back to the ent.
- `client.drawModel(name, x, y, z, scale, angle, ax, ay, az, opts)`, opts = `{material=, tint=, params=}`.
- These only RECORD. The frame issues one instanced draw per (model, material) bucket, so 500 rocks = 1 draw.
  Draw raw `pass:` geometry only for debug; it bypasses materials and batching.

## Pods (engine/client/pods.lua): zero-allocation client-only entities with logic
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

## Materials (materials.lua, client only)
```lua
client.defineMaterial("rust",  { shader = "toon", color = "#aa5533", bands = 3 })
client.defineMaterial("ghost", { shader = "hologram", blend = "add", shadow = false, scan = 12 })
client.defineMaterial("crate", { shader = "toon", tex = "crate_wood" })      -- string = texture name
```
- Reserved keys: `shader` (default "default"), `blend` (BlendMode: "alpha", "add", ... => transparent phase, sorted
  back-to-front, no depth write), `shadow` (default true), `cull` ("back"/"front").
- Every other key is sent to the shader by name: number, `{x,y,z,w}`, `"#rrggbb[aa]"` (colour, linear vec4), other
  string = texture. A key the shader doesn't declare errors on first use. Variables a material doesn't set are ZERO.
- No `material` = material "default" (materials.lua, shaders/default.glsl): the model's own glTF colours/textures,
  tinted, simple sun.

## Shaders (game-owned: rewrite freely for the look)
- `shaders/<name>.glsl`: fragment stage, `vec4 lovrmain()`. Optional `shaders/<name>.vert.glsl`, else
  `shaders/default.vert.glsl`. `shaders/depth.glsl` draws shadow casters. Snippets in `shaders/lib/`, via `#include`.
- EVERY material shader (both stages) starts with `#include "shaders/lib/instance.glsl"`. It gives `instance.tint`
  and `instance.params` (per-ent values: never use uniforms for those). Custom vertex stages call `instancePosition()`.
- Scene inputs: every key of `client.scene` (sunDirection, sunColor, ambient, ...) is sent to every shader that
  declares a uniform of that name. Opt in by declaring it.

## Frame (engine/client/draw.lua: client.renderFrame)
`client.camera` (position, target) -> type draw hooks record -> `client._uploadBuckets(pass)` (one buffer write per
frame; empties buckets) -> `client._flush(pass, "opaque")` -> `client._flush(pass, "transparent")`.
`client._flush(otherPass, "shadow")` draws the same uploaded buckets with the depth shader. `pass:getStats().draws` ==
bucket count.
Animated/skinned models can't share a pose across instances: not supported yet.
