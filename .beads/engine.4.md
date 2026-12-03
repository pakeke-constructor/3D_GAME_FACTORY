# net: server-authoritative POD field-diff sync over ENet
status: open
priority: 2
deps: engine.1
created: 2026-12-03 19:56

Because ents are POD (engine.1), sync can be generic: shallow-diff each ent against `lastSent[id]`. That replaces skullx11's hand-maintained WATCHED list, which its own code calls a "Stopgap" (src/mm/replication.lua:56).

Steal from skullx11 (src/mm/mm.lua, replication.lua):
- There is always a server. Singleplayer is a server plus a fake host with the same API as lua-enet, so nothing branches on local vs remote. In LOVR, use `lovr.thread` with a Channel, or run in-process.
- All packets live in one file: `definePacket(name, schema, {dir, channel})`, ids are u8 by definition order, and the decoder drops malformed packets and logs them, never errors.
- Two channels: reliable (spawn, despawn, events) and sequenced-unreliable (state). Cap datagrams at 1200 bytes to avoid ENet fragmentation.
- `sendOnChange(peer, name, ...)` dedups repeated sends.
- Spawn sends only the fields that differ from the type def. Replicas never run init.
- Self-healing:
  - Periodic full resync (1s).
  - Changes are repeated for 0.3s on the unreliable channel.
  - A replica with no update for 3s is dropped.
  - An unknown id seen for more than 1s makes the client send `needSpawn`.
- Interpolation: a ring buffer of `{t, pos}` per replica, played back at `serverNow - 0.1..0.15s`. Draw the replica at the interpolated transform directly, with no velocity steering.
- Validate every value that comes from a client (`finite()`, field whitelist). A client must never be able to crash the server.

Ownership: if client authority is needed, make it one rule, an `owner = peerId` field. The owner sends field deltas for that id and the server relays them. The server mints the id, so there's no negative-id remapping. Skip the claimBody/spawnOwned/netOwned/predicted-kill machinery, which is most of the 770 lines.

Entity refs are ids, so there's no metatable ref encoding and no stub tables.
