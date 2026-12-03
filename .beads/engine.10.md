# richtext: inline-tag text effects ({wavy}, {c}, icons) for LOVR
status: closed
priority: 2
created: 2026-12-03 20:24

User: "add another bead-plan for richtext please."
Juicy text (wavy titles, coloured keywords, inline icons) is a big part of stylized games. Agents should get it by writing tags in a string, not by drawing text char by char.

Prior art: skullx11 `src/modules/richtext/` (richtext.lua 625, default_effects.lua 179, exports.lua 248 lines) and `_ex6/_skills/text.md`.
- Keep its syntax, since it works and agents already know it:
  - `{wavy}hello{/wavy}`, short aliases (`{w}`, `{c}`, `{o}`).
  - Numeric args: `{c r=1 g=.2 b=.2}`, `{wavy amp=2 freq=3}`.
  - Images: `{coin scale=2}` (registered names). `{{` escapes a brace.
  - Unknown tags / unclosed closes error with the position.
- Keep the default effect set: color, wavy, bob, rainbow, blink, softblink, swipe. Outline is better done in the font shader; decide while implementing.
- Don't port its layout engine (word splitting, wrapping, line building). It exists because love2d had no per-glyph geometry. LOVR does.

LOVR approach (much smaller than the love2d version):
1. Parse: strip tags → plain string + per-char effect stack. Pure function of the string, so memoize by string (immutable result, cache can't go stale; cap its size).
2. Layout: one `Font:getVertices(plain, wrap, halign, valign)` call. LOVR does wrapping, kerning and alignment correctly.
3. Effects: walk glyph quads, map each to its char index, apply the effect stack. An effect is a pure function `fn(args, glyph, i, t)` that edits glyph offset/scale/colour. No state.
4. Draw: write verts (+ per-vertex colour) into a per-frame buffer and do one draw per text with the font's material.
- Images: reserve space with a placeholder glyph and draw the icon quad at its position. Decide the trick while implementing.

Verify first (LOVR source `C:/_PROGRAMMING/LOVR/LOVR_SOURCE`, around lovrFontGetVertices):
- Verts per glyph (likely 6 or 4) and whether whitespace emits glyphs, so the glyph→char mapping is right (UTF-8 aware).
- Which shader renders font verts (`DefaultShader` 'font', MSDF) and how to add per-vertex colour to it.
- The returned Material can change when the atlas grows, so fetch it every call; never cache it.

Integration: implements `client.drawText` from engine.9, so nametags, popups and HUD all get tags for free. Plain strings with no `{` take a fast path (straight `Pass:text`).

Localization: engine.11. Translated strings keep their tags (the translation tool protects them).

Verify: screenshot of a test string using every effect and an image, plus a wrapped multi-line case with centered align.

Files: `client/richtext.lua` (parse + draw), `client/richtext_effects.lua` (default effects, registered with `client.defineTextEffect(name, fn)`), a short section in template docs listing tags.

## Notes
- 2026-12-03: Done. `client.drawText(pass, str, x, y, z, opts)` in engine/client/text.lua (fonts, parse, draw), default effects in engine/client/text_effects.lua, docs in TEXT.md (+ ENGINE.md "Text" section), fonts/ folder.
  - Verified in LOVR source: getVertices emits 4 verts/glyph, none for ' \t\n\r', so glyph -> char mapping skips those. Font shader is DefaultShader 'font' and takes per-vertex VertexColor (linear).
  - Rich path: memoized parse (cap 1024, cleared when full) -> getVertices (material fetched every call) -> pure effects -> vertices appended to a per-frame Buffer (cursor reset by `client._clearText()` in `client.renderFrame`; it grows by replacing the buffer) -> one pass:mesh per text. Icons: "M" placeholders (ceil(scale) of them) hidden, plus one textured plane per icon.
  - Matches Pass:text for all valigns, wrap, rotation and y-down ortho HUD cameras (same flip check). Verified by screenshots.
  - Effects: c/color, w/wavy, bob, shake, rainbow, blink, softblink, swipe. Outline is not done; it needs a custom font shader. Add it when a game asks for it.
  - Open: effects use lovr.timer.getTime(); the sandbox's fixed dt (engine.12) may want a client clock. A missing glyph (e.g. CJK in the default font) shows nothing. Perf: getVertices allocates one table per vertex each call; cache it by (font, plain, wrap, align) if text-heavy scenes show GC spikes.
