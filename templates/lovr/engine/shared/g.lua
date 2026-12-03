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

-- Requires every .lua under `dir` (eg "content"), recursively, sorted, so load order is deterministic.
function g.requireFolder(dir)
  local fs = lovr.filesystem
  for _, item in ipairs(fs.getDirectoryItems(dir)) do
    local path = dir .. "/" .. item
    if fs.isDirectory(path) then g.requireFolder(path)
    elseif item:match("%.lua$") then require((path:sub(1, -5):gsub("/", "."))) end
  end
end

---------------------------------------------------------------- types

local types = g.registry("type")
g.types = types

-- def: POD values are default fields (copied onto each new ent); functions are hooks, looked up via g.types.get(e.type)
-- and never copied. Hooks: init(e) on the spawning side, update(e, dt) server, draw(e, pass) client, plus any event name.
function g.defineType(name, def)
  def.name = name
  types.add(name, def)
end

---------------------------------------------------------------- ents

g.ents = {} ---@type table<integer, Ent> [id] = ent. Removed means g.ents[id] == nil
local list, dirty = {}, false -- spawn order; compacted on flush
local queries = {} -- [field] = ents having it, rebuilt every flush

local function copy(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = x end
  return t
end

-- Internal: inserts an ent with a given id. Used by server.spawn / client.spawn / net replicas. Visible to g.ents
-- immediately, to g.query from the next flush.
function g._add(id, typeName, fields)
  local def = types.get(typeName)
  local e = {}
  for k, v in pairs(def) do
    if type(v) ~= "function" and k ~= "name" then e[k] = copy(v) end
  end
  for k, v in pairs(fields or {}) do e[k] = v end
  e.id, e.type = id, typeName
  if g.ents[id] then g.ents[id].dead, dirty = true, true end -- re-add (net resync) replaces the old copy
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

-- Applies kills and rebuilds query lists. Called once per tick/frame by the engine.
function g.flush()
  if dirty then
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
  for field in pairs(queries) do queries[field] = nil end
end

-- Iterates live ents that have `field` (e.g. `for e in g.query("model") do`). Cached per flush; skips ents whose field
-- went nil or that died since. Ents spawned this tick show up next tick.
function g.query(field)
  local q = queries[field]
  if not q then
    q = {}
    for i = 1, #list do
      local e = list[i]
      if e[field] ~= nil and not e.dead then q[#q + 1] = e end
    end
    queries[field] = q
  end
  local i = 0
  return function()
    repeat i = i + 1 until not q[i] or (q[i][field] ~= nil and not q[i].dead)
    return q[i]
  end
end

-- Ent by id, or nil if missing/dead. Use this to follow id references.
function g.get(id)
  local e = g.ents[id]
  if e and not e.dead then return e end
end

---------------------------------------------------------------- events

local events = g.registry("event")
g.events = events
local handlers = {} -- [name] = {fn...}
local depth = 0
g.trace = false -- set true for one frame to print the indented g.call tree

-- def.forwardToClient: when the server fires it, clients re-fire it (visual-only handlers). def.index = net id.
function g.defineEvent(name, def)
  def = def or {}
  def.name, def.index = name, #events.list + 1
  events.add(name, def)
  handlers[name] = {}
end

-- Registers a handler at load time (module top level). Order = require order (deterministic).
function g.on(name, fn)
  local hs = handlers[name] or error("Unknown event: " .. tostring(name), 2)
  hs[#hs + 1] = fn
end

-- Fires an event: handlers in registration order, then the hook g.types[arg1.type][name] when arg1 is an ent.
function g.call(name, arg1, ...)
  local hs = handlers[name] or error("Unknown event: " .. tostring(name), 2)
  if g.trace then print(string.rep("  ", depth) .. name, arg1 and (type(arg1) == "table" and arg1.id or arg1) or "") end
  local def = events.get(name)
  if def.forwardToClient and g.forward then g.forward(def, arg1, ...) end
  depth = depth + 1
  for i = 1, #hs do hs[i](arg1, ...) end
  if type(arg1) == "table" and arg1.id and g.ents[arg1.id] == arg1 then
    local hook = types.get(arg1.type)[name]
    if hook then hook(arg1, ...) end
  end
  depth = depth - 1
end

return g
