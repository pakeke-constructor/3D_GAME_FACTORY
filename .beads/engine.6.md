# bench: draw-call budgets + frame performance checks
status: closed
priority: 2
deps: engine.3
created: 2026-12-03 20:30

User: "benchmarking (checking we dont do too many draw-calls, checking frames for performance)".
Agents add content and shaders without seeing the cost. A cheap, repeatable check catches regressions, such as a per-ent draw that should be instanced or a material per frame, before they pile up.

LOVR APIs:
- `pass:getStats()`: `draws`, `drawsCulled`, `cpuMemoryUsed`, `submitTime`, `gpuTime`. The timing fields need `lovr.graphics.setTimingEnabled(true)` and lag by a few frames.
- `lovr.graphics.getStats()`: buffer and texture memory, VRAM usage and budget.
- `lovr.timer.getFPS()`.

Shape:
- Benchmark mode (env var, like `SHOT=`): load a scene, run N frames at fixed dt with a seeded RNG, then print one summary line per pass: draws, shader switches, memory, and frame time p50/p99 (CPU and GPU).
- Budgets live in one small file, e.g. `bench.lua` returning `{draws = 500, frameMs = 8}`. Exceed one and it exits non-zero, so the orchestrator can run it like a test.
- Assert on counts, which are deterministic: draws, shader switches, memory. Report timings but don't fail on them by default.
  - Reason: the VPS probably has no GPU. If rendering runs there through software Vulkan (lavapipe, unverified), timings are meaningless but counts still hold.
- Useful extra in the debug overlay: draws per material, to spot what should be instanced.

## Notes
- 2026-12-03 21:45: closed. lovr . --bench[=frames]: fixed dt, seeded RNG, per-pass draws/mem/gpu, budgets in bench.lua (draws, vramMB, optional frameMs), exit 1 over budget. No shader-switch count (no LOVR stat). Commit bdb6b22.
