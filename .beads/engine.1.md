# ents: POD entity store, ids, query, lifecycle, server/client/g namespaces
status: closed
priority: 1
created: 2026-12-03 19:56

Core object system. Ents are POD tables, so syncing, debugging and agent inspection are trivial.

Rules (from the user):
- Server ids count up from 1000.
- Client-only ids are negative.
- Fields are POD only: numbers, strings, bools, and flat tables of those.
- References to other ents are ids, never tables.

Namespaces: what is called where (user: "make it explicit what is called where. server.* namespace, client.* namespace, g.* shared across both").
- `g.*`: shared. Defining and lookup only: `g.defineType`, `g.defineEvent`, `g.call`, `g.on`, `g.query`, `g.defineMaterial`, `g.ents`.
- `server.*`: server only. Authoritative sim: `server.spawn` (+ids from 1000), `server.kill`, ...
- `client.*`: client only. Visuals, input, prediction: `client.spawn` (-ids, client-only fx), `client.drawModel`, camera, ...
- Enforced, not just documented:
  - The server always runs in its own Lua state (a lovr.thread), even in singleplayer, so `client` is nil there and a misplaced call errors immediately.
  - The client state never loads `server/`.
  - This replaces skullx11's `-- [server]|[client]|[both]` comment tags.
- Folders mirror the namespaces: `server/`, `client/`, `shared/` (systems included). A system's side is the folder it lives in, which replaces skullx11's `Sys.side` field.
- Each Lua state has its own `g.ents`: the server's are authoritative, the client's are replicas plus negative-id locals.
- Content files stay one file per type and may define both sides' hooks (`update` for the server, `draw` for the client). Each side only calls its own. No file split is needed.

User clarification (2026-12-03): "some of the 'global' stuff is worth copying".
- Copy `components.lua` (skullx11 src/components.lua).
- Don't copy def-fields onto instances.
- Namespaces only get functions that are called from many places (skullx11 AGENTS.md rule). Implementation lives in domain files that attach to the namespace, not one god-file.
- Each function gets a one-line contract comment.

Steal from skullx11:
- Id split: `local nextServerId, nextClientId = 1000, -1000` (src/world/Entity.lua:25-53). Starting at ±1000 keeps id-keyed tables in LuaJIT's hash part.
- Components are plain fields (`ent.model`, `ent.light`), with no component registry. Document them as LuaLS `---@class` in one `components.lua`, which gives typing at zero runtime cost. Convention: a field used by only one type gets a `_` prefix so it can't collide with a future component.
- `g.query(field)` is a per-frame cached scan over a flat list. It has no membership state, so it can't go stale. The iterator skips ents whose field went nil since the list was built (src/world/ECS.lua:46-67). This is the best idea in the codebase.
- Deferred add/remove, flushed at tick boundaries. `kill` is idempotent via a `dead` flag. "Removed" means `g.ents[id] == nil`.
- Types: `g.defineType(name, def)` puts the def into a Registry: `add` errors on duplicates, `get` errors "Unknown X", plus `isValid` and `getList` in definition order (objects/Registry.lua, 74 lines). Behaviour lives in `types[ent.type]` as a lookup. Never copy it onto the ent.
- Content is auto-required from folders (`requireFolder`), so there's no manifest to keep updated.
- Tick: the server uses fixed 1/60 with tick debt and MAX_TICKS=4. The client uses real dt once per frame, because the user found fixed client ticks felt worse.
- Events (g.defineEvent/g.call/g.on): see engine.7.

Don't copy:
- Too many per-ent callbacks (onUpdate, onClientUpdate, onPreDraw, draw, onPostDraw, onDrawPixels). One `update` (server) and one `draw(e, pass)` (client) per type, with systems for the rest.
- The `world` back-reference on ents. One game per process means module state is the world.

Sketch:
```lua
g.ents = {}                        -- [id] = {id=, type=, x,y,z, ...}; per Lua state
server.spawn(type, fields) -> id   -- +id;  client.spawn -> -id (client-only)
server.kill(id) / client.kill(id)  -- idempotent, deferred
g.query(field)                     -- per-frame cached scan
g.defineType(type, {update=fn, draw=fn(e, pass), ...})
```

## Notes
- 2026-12-03: Spine landed: engine/shared/g.lua (registry, ents, query, defineType), engine/server/boot.lua (server.spawn/kill, fixed tick loop in its own thread), engine/client/boot.lua (client.spawn/kill), components.lua, ENGINE.md. Type defaults = POD values in def, copied on spawn; hooks stay on the def.
- 2026-12-03: Review: tested defaults not aliased, idempotent/deferred kill, spawn during query, field-nil skip, missing content/shared/server folders (empty dirs are not in git; requireFolder copes). Fixed: g._add with an existing id (net resync) now replaces the old copy instead of duplicating it in the list; g.call only dispatches type hooks when arg1 is a registered ent (a POD table with a `type` field used to error).
