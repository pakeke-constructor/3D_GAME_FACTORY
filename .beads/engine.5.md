# game lifecycle: lovr.restart per playthrough, live REPL
status: open
priority: 2
created: 2026-12-03 19:56

User: "when starting a new game, call `lovr.restart()` and pass args: A running instance is a single game instance. That means we can store state inline, and no risk of state leaking across playthroughs".

- Call `lovr.event.restart()`. The `lovr.restart()` callback returns a cookie, which can only be nil, a boolean, a number or a string, so JSON-encode the args. It arrives as `arg.restart` in `lovr.load`.
- skullx11 does the same with F5 and the agent's `restart()` (main.lua:103-120). It always lands in the lobby, and nothing is restored except what's in the cookie.
- This removes all world-swap state: no dropWorld, no `world` back-references, no per-world resets.

Live REPL for agents (skullx11 src/modules/live.lua):
- The env uses LAZY values (`player`, `world`, ...) that are computed on every access and never stored, so they can't go stale.
- The chunk runs as a coroutine resumed once per frame, with `wait`/`frame`/screenshot helpers.
- This is high value for agents debugging rendering. It pairs with learning_1's `SHOT=out.png` screenshot env.
