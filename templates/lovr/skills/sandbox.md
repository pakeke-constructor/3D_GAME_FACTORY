---
name: sandbox
description: "Checking your work: sandbox scripts, screenshots, live REPL. Read before verifying anything."
---
# Sandbox
You can't play the game. To check that something works or looks right, boot it from a script, then read the log and
the images. Code: src/sandbox.lua (helpers), tools/sandbox/run.py (runner).

Workflow:
- Write a script in `.workspace/` (gitignored scratch for scripts, logs, images), e.g. `.workspace/jump_test.lua`.
- `python tools/sandbox/run.py .workspace/jump_test.lua [--headless] [--resolution WxH] [--timeout S]`
  `--headless` opens no window; screenshots still work. Use it unless you want to watch.
  Headless updates alone do not render: verify graphics with screenshots or explicit `client.renderFrame(offscreenPass)` calls, then `lovr.graphics.submit(offscreenPass)`. Use `lovr.draw(offscreenPass)` instead to include bench instrumentation; software Vulkan timings are not hardware GPU budgets.
- Read the printed log (also `.workspace/<name>.log`) and the images. The runner exits nonzero on failure.
- Model check, no script: `python tools/sandbox/run.py --model <name> .workspace/rock1.png` (sectional sheet).
- Env `LOVR` = path to the lovr executable if `lovr` isn't on PATH.

```lua
-- .workspace/jump_test.lua: runs as a coroutine, one resume per frame. Globals: the helpers below, then _G.
set_timeout(20)                                       -- in-game deadline, default 60 s
check(wait_until(function() return client.peerId end, 5), "never connected") -- soft: logs, fails, keeps going
local id = server_eval("server.spawn('cube', {x = 2})") -- runs on the server state, returns its values
assert(wait_until(function() return g.get(id) end, 2), "no replica") -- hard: stops the script
log("cube", g.get(id))                                -- tables print as {k=v ...}
for i = 1, 10 do log(g.get(id).yaw); wait(0.1) end    -- log in a loop to watch motion
set_view("inspect")
screenshot_fit(".workspace/cubes1.png", { g.get(1000), g.get(id), { 0, 2, 0 } })
```

Helpers:
- `wait(s)`, `frame()`, `wait_until(fn, timeout = 10) -> bool`, `set_timeout(s)`. Frames are a fixed 1/60 s (capped at 60 fps).
- `log(...)`: lines start `[f123 4.56s 12:00:00.000]` = frame, game time, wall clock (lines up across processes).
- `check(cond, msg) -> cond`: soft fail. `assert`/`error`: hard fail. Failures after the first say "(after failure)".
  Engine errors (client or server thread) fail the run too. Errors come with the error screen's info as text: stack,
  source around each line, locals and upvalues (`lovr .` prints the same to stdout).
- `server_eval(code) -> ...`: Lua (expression or statements) on the server, e.g. to spawn or move ents. Non-POD
  results come back as strings. Only works when the game runs as a sandbox/live session.
- `player`: lazy value, recomputed on every access: the first ent with `e.owner == client.peerId`, or nil.

Images (all block until saved; directions point from the subject toward the camera):
- `screenshot_sectional(model, path)`: PREFERRED for models. Isolated model, 2x2 sheet from +X, +Y, +Z, (1,1,1).
- `screenshot_object(model, path, dir)`: one isolated view.
- `screenshot_fit(path, targets, dir = {1, .6, 1})`: live world framing ents and points `{x, y, z}`.
- `screenshot(path, from, target)`, `screenshot_player(path, ent, thirdPerson)`.
- `record_entity(path, dt, ent, dir)` / `record_region(path, dt, box, dir)`: 16 frames `dt` apart as a 4x4 sheet.
  box = `{minx, maxx, miny, maxy, minz, maxz}`. The ent version re-frames every frame.
- `set_view("inspect" | "game")`: inspect = grey background, bright light, so dark scenes still read. Isolated
  renders always use inspect lighting and the model's own colours (no material). World shots include post + HUD.

Multiplayer: pass several scripts; each gets its own process, the first hosts, the others join.
`python tools/sandbox/run.py .workspace/host.lua .workspace/client.lua --headless`
- `barrier(name, timeout = 30)` blocks until every process reached `name`. Use each name once per run.
- If one fails, the runner kills the others and prints "<name> failed first". All are killed at `--timeout`.
- The host is peer 1. Keep the host alive (end on a barrier) until the clients are done.

Live REPL: `lovr . --live` (any game started that way), then `python tools/sandbox/run.py --live .workspace/x.lua`
runs x.lua inside it with the same helpers and prints its log. The game keeps running after errors.

Tips:
- The image tool caches by file name: use a new name for each render (`shot1.png`, `shot2.png`).
- Inspect view for geometry and layout, game view for mood and lighting.
- Don't call `client.restart` in a script: it restarts the script too.
