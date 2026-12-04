---
name: text
description: "Text: client.drawText, rich text tags, fonts."
---
# Text
ALL text (world labels, nametags, popups, HUD) goes through one call:
```lua
client.drawText(pass, str, x, y, z, opts) -- opts all optional:
-- scale (1 = 1 m line height; in a 2D pixel camera use e.g. 32), color (0xff8800 or {r,g,b,a}),
-- font (name in assets/fonts/), wrap (line width in meters BEFORE scale, 0 = none),
-- align "left"|"center"|"right", valign "top"|"middle"|"bottom", orientation (quaternion; billboards pass the camera's)
```
Strings without `{` or `}` take the fast path (one `Pass:text`). Works in 3D and in y-down 2D cameras.

## Rich text tags
`"{c r=1 g=.2 b=.2}red{/c} {wavy}hello{/wavy} {coin scale=2} {{literal braces}}"`
- `{name args}` opens, `{/name}` closes (unclosed tags run to the end). Args are numbers only: `k=1.5`.
- `{{` and `}}` are literal braces; a lone `{` or `}` errors. So do unknown tags, bad args and closing an unopened tag.
- Rich layouts are cached per (string, font, wrap, align). A rich string that changes every frame (timer, counter)
  re-lays out each change: draw the changing part with its own plain call.

| tag | args (defaults) | |
|---|---|---|
| `c`, `color` | r g b (1) a (1) | colour |
| `w`, `wavy` | amp=.08 freq=1 k=1 | per-char sine wave (amp in line heights; k=0 = in sync) |
| `bob` | amp=.08 freq=.5 | whole run bobs |
| `shake` | amp=.03 freq=20 | jitter |
| `rainbow` | | scrolling colour bands |
| `blink` | f=1 | on/off |
| `softblink` | r g b f=1 | pulses towards colour |
| `swipe` | r g b dir=1 t=1 d=10 subcol=.2 | highlight sweeping across chars |

Icons: `client.defineTextIcon("coin", "coin")` (texture name) at load time, then `{coin}` / `{coin scale=2}` inline
(scale>1 reserves ceil(scale) glyph widths).

Custom effects (src/systems/client/, load time): `client.defineTextEffect(name, function(args, gl, i, t) ... end)`.
Pure function: edit `gl.dx, gl.dy` (offset, line heights), `gl.s` (scale), `gl.r, gl.g, gl.b, gl.a`.
`i` = char index (spaces count), `t` = seconds. No state: derive everything from `i` and `t`.

## Fonts
`assets/fonts/<name>.ttf|.otf`, referenced by name (`opts.font = "title"`), lazy-loaded. No font / "default" = LOVR's built-in.
`assets/fonts/<loc.locale>/<name>.ttf` wins over `assets/fonts/<name>.ttf` (e.g. `assets/fonts/ja/` for CJK coverage).
The built-in font is Latin-only (no CJK, no €).

Implementation: src/engine/client/text.lua, src/engine/client/text_effects.lua.
