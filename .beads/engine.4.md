# net: server-authoritative POD field-diff sync over ENet
status: closed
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

## Notes
- 2026-12-03: done. Files: engine/shared/net.lua (codec via LuaJIT string.buffer encode/decode + schema validation, Channel host with lua-enet API, content hash), engine/shared/net_packets.lua (packet SSOT, 10 packets), engine/server/net.lua (per-tick shallow diff, ent/sync/set/despawn, forwarded events sent after spawns and before despawns), engine/client/net.lua (replicas, interpolation, owner transform send, connect/disconnect), NET.md. Boots: server polls before tick and sends after flush; client skips local server on `--join`.
  - Simplifications vs plan: no needSpawn (the 1s `sync` packet carries the type, so it creates missing replicas); no ping/pong (ENet has RTT; channel transport is lossless); no sendOnChange; ownership = fixed rule: owner client controls only x/y/z/yaw/pitch/roll (no per-type list, since non-function def values become ent fields).
  - Verified (window-less, /tmp copy): singleplayer replicas + field diffs + field removal + kill propagation + forwarded event; 2-process `--host`/`--join` over ENet (both see ents, owned players move, input arrives, event forwarded, peerLeft on quit); build-mismatch reject.
  - Open: server can't move an owned ent (owner overrides x/y/z; teleport needs a forwarded event the owner applies). Dedicated headless server mode (no local client/window) not built. devLua/devResult packets left to engine.12. Replica interpolation has no extrapolation (holds last sample).
