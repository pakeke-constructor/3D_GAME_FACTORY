# sandbox: fixed time step 1/60
status: open
priority: 2
created: 2026-12-03 21:51

Sandbox (sandbox.lua) runs with fixed dt 1/60 like engine/client/bench.lua does (wraps lovr.update). Share the mechanism rather than duplicating. Doc: SANDBOX.md.
