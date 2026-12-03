# loc: gettext-style localization + LLM translation tool (port from Duck Duck Nuke)
status: closed
priority: 2
created: 2026-12-03 20:25

User: "add a bead-plan for localization please. import the localization stuff from the godot project into the lovr project template."
Every factory game should be translatable into ~30 languages for ~free (LLM translation). That only works if text is written the same way everywhere from day one; retrofitting loc into a finished game means hunting every string. So the template ships it, and agents just wrap strings.

Prior art: `C:/_PROGRAMMING/GODOT/PROJECTS/DUCK_DUCK_NUKE` (shipped, works). Read these, don't re-design:
- `src/loc.gd` (~330 lines, big docstring = the spec). Its pseudo-code is already Lua; it was ported to GDScript from skullx11 `src/modules/localization.lua` (192 lines, Lua interpolation via gsub).
- `tools/localization/localization_api.py` (225): project-agnostic two-phase LLM translation (keywords glossary first, then strings with glossary in the system prompt), batching, parallel, reuse of previous output, placeholder/tag protection, `DEFAULT_LANGUAGES`, `suggest_keywords`.
- `tools/localization/localize_duck_duck_nuke.py` (103): per-project CLI + system prompt. Good example of a game prompt.
- `src/localization_scanner.gd`, `tools/dump_localization.gd`: dump by loading every script so all load-time `loc()` calls register.
- `src/keywords.gd`: game-wide keywords declared in one file.
- `.beads/languages.md`: which languages, why, font coverage, Steam checklist.

Port as-is (the design):
- `loc(text, vars?, meta?)` -> string; `loc.interp(text, vars?, meta?)` -> callable/tostring-able interpolator; `loc.keyword(text, description)`.
- gettext-style: the English text IS the key (`text .. "\t" .. context` when `meta.context` set). No ID tables.
- Rule: `loc`/`interp`/`keyword` are called at load-time (module top, as locals). Runtime only evaluates interpolators.
- `%{name}`, `%{name:.2f}`, `%%{` escape.
- Keywords: translated first as a glossary so game terms are consistent. Duplicate declarations merge descriptions.
- Files: `localization/strings.json` (dump: `{keywords, strings}`), `localization/<locale>.json` (same shape, translated). Missing entry -> English + one warning per key.
- Locale fallback: exact file, then `_fallback_locale` (zh_TW/zh_CN, es_419, pt_BR/pt_PT, nb, fil), then English.
- Python tool: reuse `previous` output (cheap, no churn), `--fresh`, `--suggest-keywords`.

LOVR/template changes (where it gets simpler):
- Lazy-load on first `loc()` call stays (modules may call it at require-time before `lovr.load`).
- Changing language = save setting + `lovr.restart()` (engine.5). Godot needed a restart too; here it's the normal path, so load-time translation is free of staleness.
- Locale source: saved setting in the LOVR save dir, else "en". LOVR has no OS-locale API; Steam language can be added when Steam lands.
- Enforce the load-time rule: after `lovr.load` finishes, registering a *new* key errors in dev. This guarantees the dump is complete. (Godot had no such check.)
- Dump: `lovr . --loc-dump` (or env) requires every `.lua` module, writes `localization/strings.json`, quits. No separate scanner; there are no scene/resource files. Check that requiring client modules works without a window; if not, run windowed and quit.
- Multiplayer: replicated POD fields and events carry the English source text + vars, never translated text (each client has its own locale). Clients translate at draw. Duck Duck Nuke did this for task text (`src/g.gd:84`). Decide the API: probably a lookup-only `loc.tr(text, meta?)` for strings already registered at load-time where they were defined.
- Protected pattern in the tool must cover richtext tags (engine.10: `{wavy}`, `{c r=1}`, `{{`) instead of BBCode `[b]`. Update the prompt text accordingly.
- Fonts (engine.9): LOVR `Font` has no glyph-fallback chain, so pick the font per locale instead: font lookup checks a locale override (eg `fonts/ja/`, `fonts/zh_CN/`, `fonts/ko/`, `fonts/th/`) before `fonts/<name>`. Check what `Font:getVertices` does with CJK/Thai wrapping (no spaces); note the gap if it's bad. RTL (Arabic, Hebrew) stays excluded.
- Tool layout: `tools/localization/localization_api.py` (copied) + one generic `localize.py` that reads the game's prompt from `localization/prompt.md` (must contain `{keywords}`). Agents write `prompt.md` per game; template ships a skeleton with the generic rules (placeholders, tags, keep numbers, native localizer tone).

Open question (ask user when implementing): LLM provider. Duck Duck Nuke used OpenRouter (`OPENROUTER_API_KEY`, gemini). The factory has an OpenAI subscription; maybe route through that (eg `codex exec`) or keep an OpenAI-compatible endpoint + model from env.

Out of scope: Steam store-page translation (`tools/localization/storepage/`); port later if a game ships on Steam.

Verify: a test module with `loc`, `interp` (with format spec + escape), context-disambiguated duplicates and a keyword; dump produces the expected json; a hand-written `fr.json` loads and is shown; missing key warns once; registering after load errors; `ja` locale renders with the CJK font (screenshot via engine.3 harness).

Files: `loc.lua` (shared, global-ish like `g`), `keywords.lua`, `localization/{strings.json,prompt.md}`, `tools/localization/{localization_api.py,localize.py}`, a short "Localization" section in template docs (rules + 5-line example).

## Notes
- 2026-12-03: Done. Files: engine/shared/loc.lua (global `loc`), engine/shared/json.lua (LOVR has no JSON lib), shared/keywords.lua, localization/prompt.md, tools/localization/{localization_api.py,localize.py}; require + lock lines in engine/{client,server}/boot.lua; "Localization" section in ENGINE.md.
  - LLM provider: any OpenAI-compatible endpoint. `OpenAI()` reads OPENAI_API_KEY + optional OPENAI_BASE_URL; model from LOC_MODEL.
  - Lookup API for replicated text: `loc.tr(text, vars?, meta?)` (never registers, warns once if missing).
  - Load-time rule enforced by `loc.lock()`: client locks after requiring client/, server locks after shared/ (before server/). So server/ can't register strings at all (the server never translates, its locale is always "en").
  - Dump: `lovr . --loc-dump` runs in the client state (content+shared+client already required at boot), writes localization/strings.json, `os.exit(0)`. Needs a window (graphics init); fine on desktop. strings.json shape simplified to `{key: {text, context}}`.
  - Locale: `--locale=xx` arg, else saved file `locale` in save dir (`loc.setLocale`), else "en". Loaded eagerly at require (boot requires loc before any content), so no lazy load needed.
  - Dropped `_fallback_locale`: LOVR has no OS-locale source, so the locale is always a shipped code. Re-add with Steam language.
  - Fonts: `loc.locale` is exposed for the per-locale font lookup (fonts/<locale>/), owned by engine.9/engine.10.
  - Verified: dump json, context duplicates, interp format spec + `%%{` escape + kept missing placeholder, keyword merge, hand-written fr.json, missing-key warning once, late registration errors (points at the caller), server/ registration errors, tag protection in the Python validator. Not verified: CJK screenshot (needs the font lookup + screenshot harness), live LLM run (no key set here).

