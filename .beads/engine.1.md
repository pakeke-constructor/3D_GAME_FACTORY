# ents: POD entity store, ids, query, lifecycle
status: open
priority: 1
created: 2026-12-03 19:56

Core object system. Ents are POD tables, so syncing, debugging and agent inspection are trivial.

Rules (from the user):
- Server ids count up from 1000.
- Client-only ids are negative.
- Fields are POD only: numbers, strings, bools, and flat tables of those.
- References to other ents are ids, never tables.

User clarification (2026-12-03): "some of the 'global' stuff is worth copying".
- Copy `components.lua` (skullx11 src/components.lua).
- Don't copy def-fields onto instances.
- Keep a global `g` namespace for the cross-cutting API: `g.defineType`, `g.spawn`, `g.kill`, `g.query`, `g.call`, `g.defineEvent`, `g.defineMaterial`, `g.drawModel`. Every function is tagged `-- [server]|[client]|[both]` with a one-line contract.
- `g` only gets functions that are called from many places (skullx11 AGENTS.md rule). Implementation lives in domain files (ents.lua, models.lua, ...) that attach to `g`, not one god-file.

Steal from skullx11:
- Id split: `local nextServerId, nextClientId = 1000, -1000` (src/world/Entity.lua:25-53). Starting at ±1000 keeps id-keyed tables in LuaJIT's hash part.
- Components are plain fields (`ent.model`, `ent.light`), with no component registry. Document them as LuaLS `---@class` in one `components.lua`, which gives typing at zero runtime cost. Convention: a field used by only one type gets a `_` prefix so it can't collide with a future component.
- `query(field)` is a per-frame cached scan over a flat list. It has no membership state, so it can't go stale. The iterator skips ents whose field went nil since the list was built (src/world/ECS.lua:46-67). This is the best idea in the codebase.
- Deferred add/remove, flushed at tick boundaries. `kill` is idempotent via a `dead` flag. "Removed" means `ents[id] == nil`.
- Types: `defineType(name, def)` puts the def into a Registry: `add` errors on duplicates, `get` errors "Unknown X", plus `isValid` and `getList` in definition order (objects/Registry.lua, 74 lines). Behaviour lives in `types[ent.type]` as a lookup. Never copy it onto the ent.
- Content is auto-required from folders (`requireFolder`), so there's no manifest to keep updated.
- Systems are auto-loaded from a folder and declare `side = "server"|"client"|"shared"`. A system method named after an event is that event's handler (World.lua:97-119, 177-186).
- Events: `defineEvent(name, {forwardToClient=true})`, where definition order is the net index. `call(ev, a1, ...)` runs the handlers, then `a1[ev]` if present. With POD ents that becomes `types[a1.type][ev]`.
- Handlers are rebuilt from SSOT each frame instead of registered and unregistered. Only keep this if a modifier system needs it.
- Tick: the server uses fixed 1/60 with tick debt and MAX_TICKS=4. The client uses real dt once per frame, because the user found fixed client ticks felt worse.
- Tag every function with where it runs (`-- [server]`, `-- [client]`, `-- [both]`) plus a one-line contract.

Don't copy:
- Too many per-ent callbacks (onUpdate, onClientUpdate, onPreDraw, draw, onPostDraw, onDrawPixels). One `update` and one `draw(e, pass)` per type, with systems for the rest.
- The `world` back-reference on ents. One game per process means module state is the world.

Sketch:
```lua
ents = {}  -- [id] = {id=, type=, x,y,z, ...}
spawn(type, fields) -> id   -- server: +id, client fx: -id
kill(id)                    -- idempotent, deferred
query(field)                -- per-frame cached scan
types[type] = {update=fn, draw=fn(e, pass), ...}
```
