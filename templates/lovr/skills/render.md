---
name: render
description: "Rendering: frame order, scene/lighting, shaders, post-processing, HUD, perf bench."
---
# Rendering: frame order, shaders, post, HUD
The engine fixes the frame order and file layout, never the look. Every visual choice lives in game-owned files you
rewrite freely: `assets/shaders/`, `assets/post/`, `src/post.lua`, `src/materials.lua`, `client.scene`. Pipeline code: src/engine/client/draw.lua.

## Frame (client.renderFrame, fixed order; plug in, don't reorder)
0. Record: every ent's type `draw(e, pass)` hook in ent space (else `e.model` draws itself), then the `draw` event
   (world space). Only `client.drawModel` here (skills/draw.md); it queues instanced draws.
1. Shadow: casters (`shadow ~= false`) into the sun's shadow map with `assets/shaders/depth.glsl`.
2. Opaque: one instanced draw per (material, model).
3. Transparent: `blend` materials back to front, then the `drawTransparent(pass)` event: immediate world-space draws
   (`client.drawText`, bars), depth test on, depth write off.
4. Post: each `src/post.lua` entry is one fullscreen pass, in order.
5. HUD: `drawHud(pass)` event, screen pixels (0,0 = top left, y down), no depth. `client.drawText(pass, s, x, y, 0, {scale = 32})`.

`client.camera = {position, target, fov (vertical radians), near}`. `client.renderFrame(pass)` renders into any pass
(window, or a texture pass for screenshots: reuse it) and submits it.

## Scene inputs (client.scene)
Every key is sent to every material and post shader that declares a uniform of that name: declare it to opt in.
Game-set: `sunDirection` (towards the sun), `sunColor`, `ambient`; add your own (fog, palette, ...).
Engine-set every frame: `time`, `inverseProjection` (camera clip -> view space, for depth-based post), and the sun shadow: `shadowMap`, `shadowSampler`, `lightViewProj`. Use them via
`#include "assets/shaders/lib/shadow.glsl"`: `sunShadow(PositionWorld)` = 1 lit, 0 shadowed. The map covers 20 m around
`camera.target`.

## Shaders
- Material shaders: `assets/shaders/<name>.glsl` (+ optional `.vert.glsl`); rules in skills/draw.md. Snippets:
  `assets/shaders/lib/`, `#include "assets/shaders/lib/x.glsl"` (path from the project root).
- Post effects: `assets/post/<name>.glsl`, fragment `vec4 lovrmain()` on a fullscreen triangle. Input colour (scene, or the
  previous effect) = `getPixel(ColorTexture, UV)`, HDR linear (rgba16f). Optional `uniform texture2D sceneDepth;`
  (reverse Z: 1 near, 0 = sky). `Resolution` is built in. Params come from the `src/post.lua` entry, sent like material
  values: `{ "vignette", mask = "vignette", color = "#ffffff", strength = 0.4 }`.
- Need a normal or extra buffer for an effect? Reconstruct from `sceneDepth` (e.g. ink edges from depth jumps).
- Post passes don't blend: an effect may write data in alpha for the next one (`ssao` writes AO, `ssao_blur` applies it).
- SSAO (on by default, the main shading of the look): `{ "ssao", radius = m, strength = k, bias = 0..1 }, { "ssao_blur" }`
  in src/post.lua. Remove both to turn it off.
- Shader errors only show when the game runs: run it after every edit.

## Bench (budgets)
`lovr . --bench[=frames]` (default 300, after 30 warmup): fixed dt 1/60, seeded RNG, then one line per pass (shadow,
scene, post, output: draws, culled, CPU memory, mean GPU ms) and a total checked against `src/bench.lua` budgets. Over budget
exits 1: run it like a test after adding content or shaders. Counts (draws, VRAM) are deterministic and fail the run;
timings are only reported unless `frameMs` is set (meaningless on a GPU-less VPS). Draws jump? Something isn't instanced.
