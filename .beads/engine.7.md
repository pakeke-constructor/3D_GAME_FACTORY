# events: g.defineEvent / g.call / g.on, game flow as an event tree
status: closed
priority: 1
created: 2026-12-03 20:45

User: "import the event system from skullx11. g.defineEvent, g.call, and g.on. our game flow should be a tree of events; makes stuff cleaner."
Agents follow the game flow by reading one file of event definitions, not by tracing calls across modules. Systems and content hook in with `g.on`. Nothing calls into another module's internals.

Source: `C:/_PROGRAMMING/_skullx11/src/g.lua:2391-2468`, defs in `src/ev_q_defs.lua`.
- `g.defineEvent(name, def)`: Registry-backed, with a duplicate error. `def.index` is the definition order, which doubles as the net id.
- `g.call(ev, arg1, ...)`: runs the handlers, then dispatches to arg1. Unknown events error.
- `{forwardToClient = true}`: when the server fires the event, clients re-fire it, and client handlers do visuals only (see engine.4).
- Port it, with these changes:
  - skullx11 has no `g.on`. It rebuilds handlers every frame in `g.pollHandlers` because worlds and relics swap within one process. Here there's one game per process (engine.5), so `g.on(ev, fn)` registers statically at load time. Registration order is require order, and folders are required sorted, so it's deterministic. Unknown events error. There's no `off` and no rebuild.
  - If dynamic sources later need handlers (upgrades owned at runtime), bring back the poll-rebuild pattern then.
  - Ents are POD, so `arg1[ev]` dispatch becomes `g.types[arg1.type][ev]` when arg1 is an ent. Events take ids or POD ents, which keeps forwarding trivial.

"Tree of events":
- `main.lua` only forwards LOVR callbacks into events (`lovr.load` → `g.call("load", args)`, `lovr.update` → `"update"`, `lovr.draw` → `"draw"`, ...). It's about 20 lines.
- Handlers fire sub-events, e.g. update → tick → entityHit → entityDeath.
- `events.lua` is the SSOT. It lists events nested by indentation, with args and who fires them in a comment, so the file reads as the flow tree. It follows skullx11's ev_q_defs.lua comment style, e.g. `-- (e, amount, attacker?): JUICE for a hit...`.
- Cheap debug aid, worth considering: `g.call` keeps a depth counter, and a trace flag prints the indented call tree for one frame. That lets agents see the actual tree.

Files: new `events.lua` and the event part of `g`, in the template (engine.1 decides the layout).

## Notes
- 2026-12-03: g.defineEvent/g.on/g.call + g.trace in engine/shared/g.lua; events.lua is the tree (engine events on top). g.forward hook reserved for engine.4 forwardToClient.
- 2026-12-03: Review: g.trace depth is not reset if a handler errors (trace only, errors are fatal anyway). Server-thread errors reach errhand but lovr exits 0 with window=nil, so the sandbox runner (engine.12) must detect failure from the log, not the exit code.
