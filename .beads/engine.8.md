# batching: single-draw-call instancing baked into the draw API
status: closed
priority: 1
deps: engine.2.1
created: 2026-12-03 20:45

User: "single-draw-call batching and instancing is worth baking into a plan".
Draw calls are the main way agents will tank performance: 500 rocks means 500 draws. The immediate-mode API (engine.2) should batch automatically, so agents write `client.drawModel("rock", ...)` per ent and still get one draw per (model, material).

Pattern (learning_1 `src/projects/4_buffers/4_buffers.lua`: 20k cubes, 1 draw):
```glsl
readonly buffer Transforms { mat4 transforms[]; };
mat4 m = Transform * transforms[InstanceIndex];
```
```lua
pass:send('Transforms', buf)  -- buffers bind by block name
pass:draw(model, mat4(), N)
```

Shape:
- `client.drawModel` doesn't draw. It appends the transform plus per-instance POD (tint, flash...) to a per-frame bucket keyed by (model, material). The frame flush (engine.3, opaque/transparent phases) does one instanced draw per bucket. The buckets are cleared every frame, so nothing retained can go stale.
- Instance data goes through one per-frame Buffer (or a few), written with `buffer:setData` and offset per bucket.
- Every material shader gets the instance lookup from a shared snippet (`shaders/lib/`), so agents write shaders without thinking about instancing. Per-instance inputs (tint) are read from the instance struct, not uniforms. This also settles engine.2.1's question about values leaking between draws.
- Transparent buckets need back-to-front order. Accept per-bucket sorting only (instances sorted within a bucket), or draw transparent instances individually. Decide while implementing.
- Shadow pass: the same buckets, drawn with the depth shader. One draw per model.
- Skinned or animated models can't share one pose across instances. Draw them individually as the documented exception, until it matters.
- Sprites and particles: LOVR array texture with a layer index per instance (see engine.2 AutoAtlas note) uses the same bucket mechanism.

Verify with engine.6: the draw count should equal the number of buckets, not the number of ents.

## Notes
- 2026-12-03: Done. Buckets per (material, model), cleared every frame; one per-flush Buffer (flat vec4 array; struct-format setData rejects flat tables) + InstanceBase uniform; shaders/lib/instance.glsl gives instance.tint/params + instancePosition(). Transparent: instances sorted back-to-front within bucket, buckets by farthest instance. Shadow phase = same buckets with shaders/depth.glsl. Verified: 211 ents in 5 buckets -> pass:getStats().draws == 5. client.renderFrame is the single frame-orchestration function for engine.3 to take over.
