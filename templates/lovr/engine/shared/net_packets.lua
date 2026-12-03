-- EVERY packet, one line each: {name, arg types, direction, channel?}. List order = wire id (both sides load this file).
-- Arg types: int, number (finite), string, bool, pod (table of POD). Suffix `?` = optional. Channel: reliable unless "state".
-- Prefer ent fields (auto-synced) and forwardToClient events (events.lua) over new packets.
return {
  {"hello",   {"int", "int"}, "c2s"},                    -- protocolVersion, contentHash: first packet; answered by welcome or reject
  {"welcome", {"int"}, "s2c"},                           -- peerId: you're in. Your ents have e.owner == client.peerId
  {"reject",  {"string"}, "s2c"},                        -- reason: build mismatch etc. The server disconnects you
  {"ent",     {"int", "string", "pod", "pod?"}, "s2c"},  -- id, type, fields ~= type defaults, removed default keys: FULL state. Spawn (reliable)
  {"sync",    {"int", "string", "pod", "pod?"}, "s2c", "state"}, -- same as ent, unreliable: the periodic self-healing resync
  {"set",     {"int", "pod", "pod?"}, "s2c", "state"},   -- id, changed fields, removed keys: field diff (repeated for net.REPEAT seconds)
  {"despawn", {"int"}, "s2c"},                           -- id: the ent is gone (idempotent)
  {"event",   {"int", "pod"}, "s2c"},                    -- event index, {n=, args...} (ents as {ent=id}): a forwardToClient g.call
  {"input",   {"pod"}, "c2s"},                           -- data: client.sendInput(data) -> server event input(peerId, data)
  {"own",     {"int", "pod"}, "c2s", "state"},           -- id, fields: the owner's values for its ent's def.owned fields
}
