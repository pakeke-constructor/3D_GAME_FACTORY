-- EVERY packet, one line each: {name, arg types, direction, channel?}. List order = wire id (both sides load this file).
-- Arg types: int, string, pod (table of POD), pod? (optional). Channel: reliable unless "state" (unreliable).
-- Prefer ent fields (auto-synced) and forwardToClient events (events.lua) over new packets.
return {
  {"hello",   {"int", "int"}, "c2s"},                    -- protocolVersion, contentHash: first packet; answered by welcome or reject
  {"welcome", {"int"}, "s2c"},                           -- peerId: you're in. Your ents have e.owner == client.peerId
  {"reject",  {"string"}, "s2c"},                        -- reason: build mismatch etc. The client disconnects
  {"ent",     {"int", "string", "pod", "pod?"}, "s2c"},  -- id, type, fields ~= type defaults, removed default keys: FULL state. Spawn
  {"sync",    {"int", "string", "pod", "pod?"}, "s2c", "state"}, -- same as ent: the periodic self-healing resync
  {"set",     {"int", "pod", "pod?"}, "s2c", "state"},   -- id, changed fields, removed keys: field diff (repeated for net.REPEAT s)
  {"despawn", {"int"}, "s2c"},                           -- id: the ent is gone (idempotent)
  {"event",   {"int", "int", "pod"}, "s2c"},             -- event index, entMask (bit i-1: arg i is an ent id), {n=, args...}: forwarded g.call
  {"input",   {"pod"}, "c2s"},                           -- data: client.sendInput(data) -> server event input(peerId, data)
  {"own",     {"int", "pod"}, "c2s", "state"},           -- id, transform fields (net.TRANSFORM) of an ent this client owns
  {"devLua",  {"string"}, "c2s"},                        -- code: sandbox server_eval. Ignored unless the server runs --sandbox/--live
  {"devResult", {"pod"}, "s2c"},                         -- {n=, true, values... | false, error}: its results, non-POD as strings
}
