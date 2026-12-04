-- The shared `g` namespace: defining and lookup only. Loaded in BOTH Lua states (client main thread, server thread).
-- Each state has its own g.ents: the server's are authoritative, the client's are replicas + negative-id locals.

---@class g
g = {}

---------------------------------------------------------------- registry

-- Named defs in definition order. add errors on duplicates, get errors on unknown names.
function g.registry(kind)
  local byName, list = {}, {}
  return {
    add = function(name, def)
      assert(type(name) == "string", kind .. " name must be a string")
      assert(not byName[name], "Duplicate " .. kind .. ": " .. name)
      byName[name], list[#list + 1] = def, def
      return def
    end,
    get = function(name) return byName[name] or error("Unknown " .. kind .. ": " .. tostring(name), 2) end,
    has = function(name) return byName[name] ~= nil end,
    list = list,
  }
end

-- Requires every .lua under src/`dir` (eg "content"), recursively, sorted, so load order is deterministic.
function g.requireFolder(dir)
  local fs = lovr.filesystem
  for _, item in ipairs(fs.getDirectoryItems("src/" .. dir)) do
    local path = dir .. "/" .. item
    if fs.isDirectory("src/" .. path) then g.requireFolder(path)
    elseif item:match("%.lua$") then require((path:sub(1, -5):gsub("/", "."))) end
  end
end

---------------------------------------------------------------- ent types

local entTypes = g.registry("ent type")
g.entTypes = entTypes

-- def: POD values are default fields (copied onto each new ent); functions are hooks, looked up via g.entTypes.get(e.type)
-- and never copied. Hooks: init(e) on the spawning side, update(e, dt) server, draw(e, pass) client, plus any event name.
function g.defineEntType(name, def)
  def.name, def.x, def.y, def.z = name, def.x or 0, def.y or 0, def.z or 0 -- every ent has a position
  entTypes.add(name, def)
end

---------------------------------------------------------------- ents

g.ents = {} ---@type table<integer, Ent> [id] = ent. Removed means g.ents[id] == nil
local list, dirty = {}, false -- spawn order; compacted on flush
local queries, flushes = {}, 0 -- [field] = {field =, flushes =, [q] = first ent, [ent] = next ent}: linked list, reused

-- Internal: inserts an ent with a given id. Used by server.spawn / client.spawn / net replicas. Visible to g.ents
-- immediately, to g.query from the next flush. Re-adding an id (net resync) replaces the old copy.
function g._add(id, typeName, fields)
  local def = entTypes.get(typeName)
  local e = {}
  for k, v in pairs(def) do
    if type(v) == "table" then
      local t = {}
      for i, x in pairs(v) do t[i] = x end
      e[k] = t
    elseif type(v) ~= "function" and k ~= "name" then e[k] = v end
  end
  if fields then for k, v in pairs(fields) do e[k] = v end end
  e.id, e.type = id, typeName
  if g.ents[id] then g.ents[id].dead, dirty = true, true end
  g.ents[id] = e
  list[#list + 1] = e
  return e
end

-- Internal: idempotent, deferred removal (the ent is flagged dead and leaves g.ents on the next flush).
function g._kill(id)
  local e = g.ents[id]
  if not e or e.dead then return false end
  e.dead, dirty = true, true
  return true
end

-- Applies kills and invalidates queries. Called once per tick/frame by the engine.
function g.flush()
  flushes = flushes + 1
  if not dirty then return end
  local n = 0
  for i = 1, #list do
    local e = list[i]
    list[i] = nil
    if e.dead then
      if g.ents[e.id] == e then g.ents[e.id] = nil end
    else n = n + 1; list[n] = e end
  end
  dirty = false
end

local function step(q, e)
  e = q[e]
  while e and (e[q.field] == nil or e.dead) do e = q[e] end
  return e
end

-- Iterates live ents that have `field` (e.g. `for e in g.query("model") do`), in spawn order. Allocation-free. Cached
-- per flush: skips ents whose field went nil or that died since; ents spawned this tick show up next tick.
function g.query(field)
  local q = queries[field]
  if not q then q = { field = field }; queries[field] = q end
  if q.flushes ~= flushes then
    local e = q[q]
    while e do
      local nxt = q[e]
      q[e] = nil; e = nxt
    end
    local prev = q
    for i = 1, #list do
      e = list[i]
      if e[field] ~= nil and not e.dead then q[prev] = e; prev = e end
    end
    q.flushes = flushes
  end
  return step, q, q
end

-- Ent by id, or nil if missing/dead. Use this to follow id references.
function g.get(id)
  local e = g.ents[id]
  if e and not e.dead then return e end
end

---------------------------------------------------------------- events

local events = g.registry("event")
g.events = events
local handlers, forwarded = {}, {} -- [name] = {fn...} / [name] = def, if def.forwardToClient
g.trace = false -- set true for one frame to print the indented g.call tree

-- def.forwardToClient: when the server fires it, clients re-fire it (visual-only handlers). def.index = net id.
function g.defineEvent(name, def)
  def = def or {}
  def.name, def.index = name, #events.list + 1
  events.add(name, def)
  handlers[name] = {}
  if def.forwardToClient then forwarded[name] = def end
end

-- Registers a handler at load time (module top level). Order = require order (deterministic).
function g.on(name, fn)
  local hs = handlers[name] or error("Unknown event: " .. tostring(name), 2)
  hs[#hs + 1] = fn
end

-- Trace indent = g.call frames on the stack. Computed, not counted, so an error can't leave it wrong.
local function traceDepth(level, depth)
  local info = debug.getinfo(level, "f")
  if not info then return depth end
  return traceDepth(level + 1, info.func == g.call and depth + 1 or depth)
end

-- Fires an event: handlers in registration order, then the hook g.entTypes.get(arg1.type)[name] when arg1 is an ent.
function g.call(name, arg1, ...)
  local hs = handlers[name] or error("Unknown event: " .. tostring(name), 2)
  if g.trace then print(string.rep("  ", traceDepth(3, 0)) .. name, type(arg1) == "table" and arg1.id or arg1) end
  if forwarded[name] and g.forward then g.forward(forwarded[name], arg1, ...) end
  for i = 1, #hs do hs[i](arg1, ...) end
  if type(arg1) == "table" and arg1.id and g.ents[arg1.id] == arg1 then
    local hook = entTypes.get(arg1.type)[name]
    if hook then hook(arg1, ...) end
  end
end

return g
