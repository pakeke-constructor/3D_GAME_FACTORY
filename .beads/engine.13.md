# pods: client-side SoA particles with logic (port skullx11 PodSys)
status: closed
priority: 1
deps: engine.8
created: 2026-12-03 21:07

User: "what about particles? that's the whole point of pods. look at skullx11."
Ents are for synced game objects. Thousands of tiny client-only things (gibs, sparks, damage numbers, homing pickups, grass) must not be ents: no ids, no tables per particle, no GC. Pods are that tier. LOVR has no ParticleSystem, so pods cover plain particles too.

Source: `C:/_PROGRAMMING/_skullx11/src/world/systems/PodSys.lua` (266 lines, header comment = the spec), `g.definePod`/`g.spawnPod` in src/g.lua:2107-2160, users in src/content/entities/effects/{gibs,shockwave,text_popups}.lua.

Port the design:
- Struct-of-arrays: one array per core field (x, y, z, vx, vy, vz, rot, scale, life, data), indexed by pod index. Swap-with-last removal. Zero allocations per pod.
- `client.definePod(name, def)`: `maxCount` (default 500, spawn returns nil at the cap), `update(p, dt)` and/or `draw`, `model`/`material` for the default instanced draw.
- `client.spawnPod(name, x, y, z, vx, vy, vz, data) -> handle|nil`. One `data` payload per pod covers most needs.
- Callbacks get a reused cursor table (loaded before, written back after). Never hold it.
- Default draw goes through engine.8's buckets (`client.drawModel`), so 1000 gibs are one draw per (model, material).

Don't port:
- The per-type custom-field slot machinery (free-lists, localIds, cols). `data` is enough; add it back only on real need.
- `targets` column: use an ent id in `data`.

Keep it small (target: under ~100 lines). Client-only, lives in `engine/client/pods.lua`; short section in DRAW.md or ENGINE.md.
Verify: 2000 gibs with gravity + bounce, draw count = buckets, ~0 KB allocated over warm frames, screenshot.

## Notes
- 2026-12-03 21:45: closed. pods.lua (69 lines): client.definePod/spawnPod, SoA per type, swap-remove, 0 alloc with JIT off. Commit 8c93b8a.
