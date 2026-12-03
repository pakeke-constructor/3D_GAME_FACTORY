# net: server-authoritative POD field-diff sync over ENet
status: open
priority: 2
deps: engine.1
created: 2026-12-03 19:56

Because ents are POD (engine.1), sync can be generic: shallow-diff each ent against `lastSent[id]`. That replaces skullx11's hand-maintained WATCHED list, which its own code calls a "Stopgap" (src/mm/replication.lua:56).

Steal from skullx11 (src/mm/mm.lua, replication.lua):
- There is always a server, always in its own Lua state (a `lovr.thread`), even in singleplayer. This is required by engine.1: it's how `client.*`/`server.*` separation is enforced. Singleplayer talks to it through a Channel-backed fake host with the same API as lua-enet, so nothing above the transport branches on local vs remote. The dedicated or VPS server runs the same thread code headless.
- One file every packet goes through (user: "i like the idea of a single file where ALL our packets go through. like `mm.lua`"). Source: `C:/_PROGRAMMING/_skullx11/src/mm/mm.lua:356-440`.
  - `definePacket(name, schema, {dir = "c2s"|"s2c"|"both", channel})`, all defined in THIS file. Both sides load it, so the u8 ids by definition order match.
  - One line per packet, with its args and meaning in a trailing comment. The file doubles as the protocol doc.
  - Schema types: u8/u16/u32/i32, varint, f32, number, string, bool, any (POD). The decoder drops and logs malformed packets and never errors. `dir` is enforced.
  - `hello(protocolVersion, contentHash)` → `welcome`/`reject`, so mismatched builds are refused at connect, not desynced later (mm.lua:377-379, 444).
  - With POD field-diffs, the packet list should stay short: hello/welcome/reject, ping/pong, spawn, despawn, set(id, fields), snaps, needSpawn, event (forwarded g.call, engine.7), input (c2s), and devLua/devResult for the live REPL (engine.12). skullx11 has about 40 packets, most of them ownership special-cases.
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
