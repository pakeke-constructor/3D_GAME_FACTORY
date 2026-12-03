# components: simple reusable components (text, nametags, billboards, ...)
status: closed
priority: 2
deps: engine.1 engine.2
created: 2026-12-03 20:24

User: "defines a bunch of simple, useful components for us to use. like, nametags above entities, billboards maybe, other general 'useful' stuff, like text."
Every game needs the same handful of visuals. If the template doesn't ship them, each agent re-invents nametags with a different camera-facing bug. Ship them so agents set a field and they work.

Rules (follow engine.1):
- A component is a plain POD field on the ent (`ent.nametag = "Bob"`), documented in `components.lua`. No registry, no per-ent component state.
- Each component is one small client system file (`client/components/<name>.lua`) that does `g.query(field)` and draws. Stateless: everything is derived from ent fields + time each frame. Phase offsets come from `ent.id`, not stored randoms.
- Because fields are POD, components the server sets replicate for free (engine.4). Client-only visuals use negative-id ents (`client.spawn`).
- Keep each one tiny. If a component needs more than ~60 lines, it's probably two components or a game-specific thing.

Set (initial; cut any that turn out useless):
- `text`: world-space text at the ent. `ent.text = "hi"`, optional `textColor`, `textScale`, `textOffset` ({x,y,z}). Billboarded (faces camera) by default.
- `nametag`: like `text` but sits above the ent's top (model bounds via engine.2's AABB sidecar, or `ent.height` override). Constant screen size (scale by camera distance) so it stays readable, fades out past a max distance.
- `bar`: health-style bar above the ent from `ent.health / ent.maxHealth`. Hidden when full. Stacks under the nametag if both exist.
- `billboard`: camera-facing textured quad. `ent.billboard = "smoke"` (texture by basename, lazy, like models). `billboardAxis = "y"` gives cylindrical billboards (trees, sprites that shouldn't tilt); default spherical. Batched via engine.8 (array texture + layer index), not one draw each.
- `popup`: floating text (damage numbers, "+3"). `client.popup(x, y, z, "+3", opts)` spawns a negative-id ent with `text` + `life`. Port skullx11's feel (src/content/entities/effects/text_popups.lua: pop-in overshoot, rise and slow down, fade out), computed purely from age.
- `spin` / `bob`: idle visual motion for pickups etc. `ent.spin = radPerSec`, `ent.bob = amplitude`. Pure function of time + id phase; applied as a draw-time offset only, never written back to the ent's sim transform.

Shared plumbing:
- `client.drawText(str, x, y, z, opts)`: the one text entry point, used by `text`, `nametag`, `popup` and HUD. Starts as a thin wrapper over `Pass:text` with camera orientation. engine.10 (richtext) later swaps the implementation behind it; call sites don't change.
- Fonts: name-referenced and lazy-loaded from `fonts/`, same pattern as models (engine.2). Default font when unset.
- Camera-facing orientation comes from one helper (camera quaternion, or yaw-only for axis "y"), so there's exactly one place to get billboarding right.
- In-world text, bars and billboards draw in the transparent phase (engine.3): depth test on, depth write off. Nametags may want depth test off (always visible); decide while implementing.

Out of scope here: `light` (engine.3 owns it), `tint`/`flash` (material inputs, engine.2.1), particles (engine.2 note).

Verify: a screenshot (engine.3 harness) of a test scene with each component, viewed from a couple of angles, to confirm facing and placement. Check draw counts with engine.6: 100 billboards should not be 100 draws.

Files: `client/components/*.lua`, `components.lua` field docs, `fonts/`, template docs (one short section listing the components and their fields).

## Notes
- 2026-12-03 21:45: closed. client/components/: text, overhead (nametag+health bar), billboard, popup (ring of 64, not ents: client-only types = build mismatch), facing helper. spin/bob cut. Commit bdb6b22.
