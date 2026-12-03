# sandbox: fixed time step 1/60
status: closed
priority: 2
created: 2026-12-03 21:51

Sandbox (sandbox.lua) runs with fixed dt 1/60 like engine/client/bench.lua does (wraps lovr.update). Share the mechanism rather than duplicating. Doc: SANDBOX.md.

## Notes
- 2026-12-03 21:59: done. sandbox.lua wraps lovr.update: fixed dt 1/60, paced to 60 fps (windowed too). sandbox require moved boot.lua -> main.lua (after lovr.update exists). bench.lua kept separate (needs uncapped frames).
