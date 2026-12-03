# game lifecycle: lovr.restart per playthrough
status: closed
priority: 2
created: 2026-12-03 19:56

User: "when starting a new game, call `lovr.restart()` and pass args: A running instance is a single game instance. That means we can store state inline, and no risk of state leaking across playthroughs".

- Call `lovr.event.restart()`. The `lovr.restart()` callback returns a cookie, which can only be nil, a boolean, a number or a string, so JSON-encode the args. It arrives as `arg.restart` in `lovr.load`.
- skullx11 does the same with F5 and the agent's `restart()` (main.lua:103-120). It always lands in the lobby, and nothing is restored except what's in the cookie.
- This removes all world-swap state: no dropWorld, no `world` back-references, no per-world resets.

Live REPL: moved to engine.12 (shares the sandbox's coroutine env).

## Notes
- 2026-12-03: client.restart(args) -> pod-encoded cookie (engine/shared/pod.lua, Lua literal instead of JSON) -> client.args. Server thread stopped in lovr.restart/lovr.quit. Verified restart round trip.
- 2026-12-03: Review: pod now round-trips inf/nan. quit event fires once per instance on restart. Open: restart args REPLACE command-line args (eg `--sandbox=x` is lost after a restart; skullx11 kept them). engine.12 should decide whether to merge them in engine/client/boot.lua.
