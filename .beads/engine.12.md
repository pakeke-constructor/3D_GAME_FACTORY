# sandbox + live REPL: scripted test runner, model/world screenshots (port from Duck Duck Nuke)
status: closed
priority: 1
deps: engine.2
created: 2026-12-03 20:25

User: "now add the sandbox-like tools from Duck-duck-nuke. especially interested in the model-screenshot stuff."
Agents can't play the game. Their only way to check if something works or looks right is to boot it from a script, then read logs and images. Model agents in particular "MUST have an easy way of visualizing the model once done" (runtime/agents.py). In Duck Duck Nuke this was the most-used agent tool, so ship it in the template from day one.

Prior art: `C:/_PROGRAMMING/GODOT/PROJECTS/DUCK_DUCK_NUKE`
- `_skills/SANDBOX.md`: the agent-facing doc (workflow, API tour, check vs assert, tips). Port its structure as the template's `SANDBOX.md`.
- `src/sandbox/sandbox.gd` (821 lines; screenshot part is lines ~256-650): API + screenshots.
- `tools/sandbox/run.py` (139): process runner.
- Not porting: interact/press/_approach/find_module/gett/sett (game-specific), class-cache rebuild and the exit-crash note (Godot-only), `run_gx.py` (variant of run.py), `assets/steam/screenshots/` (store shots; later, per game).

Workflow (keep):
- Agent writes `.workspace/<name>.lua` (gitignored scratch for scripts, logs, images), runs `python tools/sandbox/run.py .workspace/a.lua [b.lua ...] [--headless] [--resolution WxH] [--timeout S]`.
- The script is a coroutine run once per frame. Helpers: `wait(s)`, `frame()`, `wait_until(fn, timeout) -> bool`, `log(...)`, `check(cond, msg)` (soft fail, keep going), `assert` (hard fail), `set_timeout(s)`.
- Log to `.workspace/<name>.log`, lines prefixed `[f123 4.56s 12:00:00.000]` (frame, game time, wall clock, so multiplayer logs line up). Errors after the first are tagged "(after failure)". Engine errors fail the run. Runner prints each log and exits nonzero on failure.
- Multiplayer: one process per script, first one hosts. `barrier(name)` via files in `.workspace/barriers/`. If one fails, runner kills the rest and prints "<name> failed first". Every process is killed at `--timeout`.
- `setup_world(...)`, `host_server()`, `join_server()`, `player()`: map onto engine.5 (restart args), engine.4 (net) and engine.1 (`g.query`) instead of Godot scenes.

Live REPL (merged in from engine.5; skullx11 src/modules/live.lua):
- Agents send Lua chunks to a running game. A sandbox script is the same thing read from a file: one coroutine env, one set of helpers, one implementation.
- The env uses LAZY values (`player`, `world`, ...) that are computed on every access and never stored, so they can't go stale.
- The chunk runs as a coroutine resumed once per frame, so `wait`/`frame`/screenshot helpers work in both.
- Transport to the server state is engine.4's devLua/devResult packets.

Screenshots (the main point; port the API and the framing math as-is):
- `screenshot_sectional(model, path)`: the preferred model-inspection tool. Isolated model, 2x2 labelled sheet from +X, +Y, +Z and the (1,1,1) diagonal, 512px tiles.
- `screenshot_object(model, path, dir)`: one isolated view from a given direction.
- `screenshot_fit(path, targets, dir?)`: live world, framing a mix of ents and points (eg `{gun, hit.pos}`), bounds grown 10% (min 0.5).
- `screenshot(path, from, target)`, `screenshot_player(path, p, third_person?)`.
- `record_entity(path, dt, ent, dir)` / `record_region(path, dt, aabb, dir)`: 16 frames, `dt` apart, as a 4x4 contact sheet. The ent version re-fits each frame.
- `_frame_camera` (sandbox.gd ~283-307): fits the camera distance so every AABB corner fits the fov with 10% margin, up-vector swap when looking straight up/down, tight near/far. Port this math directly.
- `set_view("inspect" | "game")`: inspect = flat grey background, white ambient + shadowless sun, so dark scenes are still readable. Isolated renders always use inspect lighting.
- Directions point from subject toward camera. All screenshot calls block (yield) until saved.

LOVR makes this simpler:
- Isolated renders need no SubViewport, own world or script stripping. Immediate mode: render to a texture with a fresh Pass that draws only that model (by name, engine.2) under inspect lighting. Model bounds come from the model (or engine.2's AABB sidecar).
- A 2x2 sheet can be one texture and one pass with `Pass:setViewport` per tile. Labels are `Pass:text`. Check what's simplest for the 4x4 recordings (tiles rendered on different frames).
- `t.window = nil` in conf gives no window, but graphics still work. So "headless" can still take screenshots; Godot had to skip them. Keep a real no-graphics mode only if needed for the server/VPS (check whether the VPS has Vulkan, eg lavapipe).
- Readback: `Texture:getPixels():encode()` (learning_1 10_world `SHOT=` path, already referenced in engine.3).

One-shot CLI for model agents, no script needed: `python tools/sandbox/run.py --model <name> out.png` writes the sectional sheet. Model agents should only ever need this one command.

Tips to keep in SANDBOX.md: the image tool caches by filename, so use a new name each render; use inspect view for geometry and game view for mood; log in a loop to watch motion.

Verify: sectional sheet of a template model and a primitive; screenshot_fit of two ents; a 4x4 record of a spinning ent; a 2-process host/client run with a barrier; a failing check gives nonzero exit and the "failed first" message; windowless run still saves images.

Files: `sandbox.lua` (API, loaded only when the sandbox arg is set), `tools/sandbox/run.py`, `SANDBOX.md`, `.gitignore` entry for `.workspace/`.

Loose ends (owned here):
- Server-thread errors leave the exit code at 0. Detect failure from the log or set the exit code yourself.
- devLua/devResult packets (engine/shared/net_packets.lua) are yours to add.
- Text effects use lovr.timer.getTime(). Under fixed dt, add a client clock so they're deterministic.
- `--loc-dump` opens a window; make it windowless like the sandbox's headless mode.
- The server can't teleport an owned ent, and there's no headless dedicated server. Fix only if the sandbox needs it (setup_world, player placement).

## Notes
- 2026-12-03 21:45: closed. sandbox.lua + tools/sandbox/run.py + SANDBOX.md; devLua/devResult gated by --sandbox/--live; --model one-shot sheet. No fixed dt / no host_server helpers (runner passes --host/--join). Commit bdb6b22.
