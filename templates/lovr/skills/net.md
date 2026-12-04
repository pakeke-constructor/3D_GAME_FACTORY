---
name: net
description: "Networking: server/client Lua states, replication, client input, packets. Read before touching anything that syncs."
---
# Networking
There is ALWAYS a server, in its own Lua state (src/engine/server/boot.lua), even in singleplayer: the local client talks
to it through a thread-Channel transport with the ENet API, so singleplayer and multiplayer run the same code.
`lovr .` = singleplayer. `lovr . --host=7777` = also accept ENet clients. `lovr . --join=1.2.3.4:7777` = no local server.
From game code: `client.restart({host = 7777})` / `client.restart({join = "1.2.3.4:7777"})`.

## What syncs (nothing to write)
- Every server ent (id >= 1000) and every field: values or flat tables of values. Anything else (functions, nested
  tables) errors on the server.
- Spawns/despawns are reliable. Field changes go unreliable, repeated for 0.3 s; every ent is fully resynced every
  1 s; a replica nobody mentions for 3 s is dropped (and comes back with the next resync if it still exists).
  So any lost/corrupted state heals itself within ~1 s.
- Replicas never run `init` and are overwritten by the server. Client-only state: your own table keyed by id, or a
  negative-id ent (`client.spawn`). Client changes to replica fields are lost at the next resync.
- `x y z yaw pitch roll` of replicas are interpolated 0.1 s behind the server (`client.serverTime()`).

## Client -> server
- `client.sendInput(data)`: reliable, ordered. Server: `g.on("input", function(peerId, data) ... end)`. data is
  POD but otherwise untrusted: check every value (types, ranges, cooldowns) before acting on it.
- Ownership: `server.spawn("player", {owner = peerId})`. That client then moves the ent locally (no lag) and its
  `x y z yaw pitch roll` are sent to the server, which relays them. The server keeps authority over all other
  fields. Only for the ent's own transform; everything else goes through input.

## Events
`g.defineEvent("hit", {forwardToClient = true})`: when the SERVER fires it, every client re-fires it after the
same tick's spawns. Use it for juice (sounds, particles); client handlers must be visual-only. Args are POD or ents;
ents arrive as the client's replica (nil if it doesn't have it; a nil subject drops the event).
Session events: `peerJoined/peerLeft/input` (server), `connected/disconnected` (client). See src/events.lua.

## Packets
All packets are in src/engine/shared/net_packets.lua (the protocol doc). You should not need new ones: use fields,
input and forwarded events. Mismatched builds are rejected at connect (hash of packets, events and ent types).
