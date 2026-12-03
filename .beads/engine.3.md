# render: structure for shaders/post/screenshots (unopinionated on look)
status: closed
priority: 1
created: 2026-12-03 19:56

User: "lets just make it more unopinionated. the REF-AGENTS will do shaders and take good screenshots; we want to empower them; but they shouldn't need to think about where to put stuff. we need to give them a good structure". Also: "we will thrive on stylized gfx. not generic".
The template fixes the frame order and file layout, not the look. Every visual choice (lighting model, outlines, palette) lives in game-owned shader files that ref-agents (.plans/ref.md) rewrite freely. Agents never need to edit pipeline code to add a look.

Fixed frame order (forward rendering, agreed with user). Games plug in; they don't reorder.
1. Shadow: all casters with `shadow ~= false`, drawn with one depth shader.
2. Opaque: ents with models, grouped by material. Per draw: set the shader, send the inputs, draw.
3. Transparent: materials with `blend`, sorted back to front, depth write off.
4. Post chain: fullscreen passes in list order.
5. UI/HUD (later).

Layout (sketch; finalise while implementing). One obvious place per kind of thing:
- `shaders/<name>.glsl`: material shaders, fragment stage. An optional `shaders/<name>.vert.glsl` adds a vertex stage, otherwise LOVR's default is used. Referenced by `material.shader`.
- `shaders/lib/*.glsl`: shared snippets (lighting, noise, palette). Check whether LOVR 0.19 supports `#include`; if not, prepend snippets on load.
- `post/<name>.glsl`: post effects. `post.lua` is an ordered list with params, e.g. `{ {"outline", width = 1}, {"grade"}, {"grain", amount = .05} }`. The chain ping-pongs between two render targets that rebuild lazily on resize (FSCanvas pattern). Each effect gets the scene color and depth plus time and resolution. Decide whether a normal target is needed (outlines usually want one).
- Per-frame scene inputs (sun direction and colour, ambient, fog, time, point lights from `light` components) are one plain table, sent automatically to every shader that declares them (`hasVariable`), so shaders opt in by declaring a uniform.
- `RENDER.md` in the template: a 30-line map of the above. This is what agents read.

Screenshot harness (blocks ref-agent verification, see .plans/ref.md "Blockers"):
- The screenshot API itself lives in engine.12 (sandbox). This issue only makes sure the pipeline can render into an arbitrary texture/camera so the sandbox can use it.
- Deterministic: seeded RNG and fixed dt while the sandbox runs.
- Material/effect preview in isolation on a neutral scene = engine.12's `screenshot_object` on a preview mesh with that material.

Import skullx11's vignette (user: "vignette should be imported over") as `post/vignette.glsl`:
- Source: `C:/_PROGRAMMING/_skullx11/src/modules/vignette/vignette.{lua,png}`. It multiplies the png over the screen, with `color` and `strength`.
- Port it as a post effect that samples `vignette.png` directly, with `color` and `strength` as params. Drop the cached canvas, the dirty flag and the resize hook; they exist only because love2d needed a canvas.
- Note: skullx11's `setColor` never stores the colour, so it's a no-op bug. Don't port that.

Prior art for shaders to port as starting points: learning_1 10_world `shaders/post_composite.glsl` (ink edges, grading, grain), 7_shadow_mapping (sun shadow: ortho light camera, `lequal`, clear depth 1, compare sampler; main camera is reverse-Z).

## Notes
- 2026-12-03 21:45: closed. renderFrame phases (record, sun shadow, opaque, transparent+drawTransparent, post chain, drawHud), post.lua + post/vignette, shaders/lib/shadow.glsl, RENDER.md. Returns submitted passes. Commit 7e60672.
