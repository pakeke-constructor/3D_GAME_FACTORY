# Post-crash inspection tools for agents
status: open
priority: 3
created: 2026-12-04 14:23

User idea: "could it be possible to give agents tools to use to inspect the crash-env post crash?"

Motivation: agents can't click through LOVR's error screen. They already get it as text (src/engine/shared/crash.lua:
stack, source context, locals/upvalues one level deep). Post-crash inspection would let them dig further (deep tables,
wider game/server state) after crashes that are hard to reproduce. Weigh the value against its size before building.

Observations (not decisions):
- Only the call stack is lost on a crash; the rest of the Lua state (g.ents, modules, globals) survives.
- lovr.errhand runs before the stack unwinds, so it could keep references to frame locals/upvalues.
- The function errhand returns keeps running (LOVR's screen loop), so something like the `--live` REPL could keep
  serving scripts after a crash.
- Server thread currently dies on crash (xpcall -> error -> lovr.threaderror). Inspecting it would mean keeping it alive.
- Possible scopes: client only, client + server, or nothing if the text report turns out to be enough.

Relevant files:
- templates/lovr/src/engine/shared/crash.lua
- templates/lovr/src/engine/client/boot.lua (errhand wrapper)
- templates/lovr/src/engine/server/boot.lua (xpcall around the server body)
- templates/lovr/src/sandbox.lua, templates/lovr/SANDBOX.md (--live REPL, server_eval)
