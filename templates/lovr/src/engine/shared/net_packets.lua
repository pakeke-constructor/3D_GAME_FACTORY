-- EVERY packet, one line each: s2c|c2s(name, arg types, channel?). List order = wire id (both sides load this file).
-- Arg types: int, string, pod (table of POD), pod? (optional). Channel: reliable unless "state" (unreliable).
-- Prefer ent fields (auto-synced) and forwardToClient events (src/events.lua) over new packets.
local function s2c(name, schema, channel) return { name = name, schema = schema, dir = "s2c", channel = channel == "state" and 1 or 0 } end
local function c2s(name, schema, channel) return { name = name, schema = schema, dir = "c2s", channel = channel == "state" and 1 or 0 } end

return {
  c2s("hello",   {"int", "int"}),                     -- protocolVersion, contentHash: first packet; answered by welcome or reject
  s2c("welcome", {"int"}),                            -- peerId: you're in. Your ents have e.owner == client.peerId
  s2c("reject",  {"string"}),                         -- reason: build mismatch etc. The client disconnects
  s2c("ent",     {"int", "string", "pod", "pod?"}),   -- id, type, fields ~= type defaults, removed default keys: FULL state. Spawn
  s2c("sync",    {"int", "string", "pod", "pod?"}, "state"), -- same as ent: the periodic self-healing resync
  s2c("set",     {"int", "pod", "pod?"}, "state"),    -- id, changed fields, removed keys: field diff (repeated for net.REPEAT s)
  s2c("despawn", {"int"}),                            -- id: the ent is gone (idempotent)
  s2c("event",   {"int", "int", "pod"}),              -- event index, entMask (bit i-1: arg i is an ent id), {n=, args...}: forwarded g.call
  c2s("input",   {"pod"}),                            -- data: client.sendInput(data) -> server event input(peerId, data)
  c2s("own",     {"int", "pod"}, "state"),            -- id, transform fields (net.TRANSFORM) of an ent this client owns
  c2s("devLua",  {"string"}),                         -- code: sandbox server_eval. Ignored unless the server runs --sandbox/--live
  s2c("devResult", {"pod"}),                          -- {n=, true, values... | false, error}: its results, non-POD as strings
}
