# materials: name -> {shader, render-state keys, shader inputs}
status: closed
priority: 1
created: 2026-12-03 20:05

User: "Do something super simple, and something agents will understand without needing to look anything up". "the game itself should decide what shaders it uses. maybe `material` could actually be entirely a table<string,any>?"
LOVR's built-in Material is a PBR struct (metalness, roughness...), which leads to generic visuals. Skip it. A material is a shader name plus that shader's inputs. Agreed with the user (forward rendering, reserved keys).

```lua
g.defineMaterial("rust",  {shader = "toon", color = 0xaa5533, bands = 3, rim = 0.4})
g.defineMaterial("ghost", {shader = "hologram", blend = "add", shadow = false, color = 0x66ffee, scan = 12})
g.defineMaterial("crate", {shader = "toon", tex = "crate_wood"})  -- string -> texture by basename, lazy
```
- Reserved keys are render state, and the list stays this short:
  - `shader`: name, lazy-loaded from `shaders/` (layout in engine.3).
  - `blend`: e.g. "add" or "alpha". Implies transparent, so the draw is deferred to the transparent pass with depth write off.
  - `shadow`: default true.
  - `cull`: maybe.
- Every other key is sent to the shader by name. Strings resolve to textures. Numbers, hex and `{r,g,b}` are converted.
- Typos fail early. On first use, check each key with `Shader:hasVariable` and raise `material 'rust': shader 'toon' has no variable 'rimm'`. Without this check, `Pass:send` only fails at draw time with "Shader has no variable named".
- Defs are immutable, so the shader and texture caches keyed by name can't go stale.
- Per-ent variation comes from plain ent fields (`ent.tint`, `ent.flash`) sent as extra inputs, so ents stay POD and reference materials by name only.
- With no `ent.material`, the model's own glTF colours and textures are used with the default shader. Modelling agents can bake looks in.

Verify before building: whether `Pass:send` values persist across draws in LOVR 0.19. If ent A sends `tint` and B doesn't, B might inherit A's tint. The stateless fix is to send every variable the shader declares on every draw: the ent field, else the material value, else zero. Read `LOVR_SOURCE` (`git show v0.19.1:src/modules/graphics/graphics.c`, around lovrPassSend line 7323).

## Notes
- 2026-12-03: Done. client.defineMaterial in root materials.lua (client only; server never needs materials, so not g.*). Verified in LOVR source: uniforms persist across draws and shader switches (lovrPassSetShader copies same-name uniforms). Fix: per bucket pass:setShader() then setShader(s) zeroes all uniforms/bindings, so unset vars are 0 (verified: material without `bands` renders the zero-path). Colours are "#rrggbb[aa]" strings (numbers are ambiguous with hex), converted gammaToLinear. Typos error on first use via hasVariable. Files: engine/client/draw.lua, materials.lua, DRAW.md.
