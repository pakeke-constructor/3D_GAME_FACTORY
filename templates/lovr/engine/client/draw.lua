-- Immediate-mode, auto-instanced model drawing + materials. Docs: DRAW.md.
-- drawModel/drawEnt only record into a bucket per (material, model); each bucket is ONE instanced draw.
-- Buckets are emptied every frame, so nothing retained can go stale. Warm frames allocate nothing.

---------------------------------------------------------------- materials

local RESERVED = { shader = true, blend = true, shadow = true, cull = true }
local materials = g.registry("material")
local resolved = {} -- [name] = {shader, sends = {[var] = value}, blend, cull, shadow}; defs are immutable

-- def: reserved keys (see RESERVED and DRAW.md); every other key is a shader variable.
client.defineMaterial = materials.add

local colors = {} -- memo: "#rrggbb[aa]" -> linear {r, g, b, a}
local function color(s)
  local c = colors[s]
  if not c then
    local function h(i) return tonumber(s:sub(i, i + 1), 16) / 255 end
    local r, gr, b = lovr.math.gammaToLinear(h(2), h(4), h(6))
    c = { r, gr, b, #s == 9 and h(8) or 1 }
    colors[s] = c
  end
  return c
end

local function resolve(name)
  local r = resolved[name]
  if r then return r end
  local def = materials.get(name)
  local shader = client.shader(def.shader or "default")
  local sends = {}
  for k, v in pairs(def) do
    if not RESERVED[k] then
      assert(shader:hasVariable(k), ("material '%s': shader has no variable '%s'"):format(name, k))
      sends[k] = type(v) ~= "string" and v or v:sub(1, 1) == "#" and color(v) or client.texture(v)
    end
  end
  r = { shader = shader, sends = sends, blend = def.blend, cull = def.cull or "none", shadow = def.shadow ~= false }
  resolved[name] = r
  return r
end

---------------------------------------------------------------- scene inputs

-- Per-frame scene inputs: every key is sent to every shader that declares a variable with that name.
client.scene = {
  sunDirection = { 0.4, 1, 0.3 },
  sunColor = { 1, 1, 1 },
  ambient = { 0.25, 0.25, 0.3 },
}

---------------------------------------------------------------- record

local STRIDE = 24 -- floats per instance = struct Instance in shaders/lib/instance.glsl (mat4 transform, tint, params)
local WHITE, ZERO = { 1, 1, 1, 1 }, { 0, 0, 0, 0 }
local buckets, order = {}, {} -- buckets[material][modelName] = bucket; order = every bucket, first-use order
local M = lovr.math.newMat4()

-- Appends M as an instance. Unknown model/material names error on first use.
local function record(model, material, tint, params)
  material = material or "default"
  local byModel = buckets[material]
  if not byModel then byModel = {}; buckets[material] = byModel end
  local b = byModel[model]
  if not b then
    b = { model = client.model(model), mat = resolve(material), n = 0, data = {}, base = 0, count = 0, far = 0 }
    byModel[model] = b
    order[#order + 1] = b
  end
  local d, o = b.data, b.n * STRIDE
  d[o + 1], d[o + 2], d[o + 3], d[o + 4], d[o + 5], d[o + 6], d[o + 7], d[o + 8], d[o + 9], d[o + 10], d[o + 11],
    d[o + 12], d[o + 13], d[o + 14], d[o + 15], d[o + 16] = M:unpack(true)
  tint = type(tint) == "string" and color(tint) or tint or WHITE
  params = params or ZERO
  for i = 1, 4 do
    d[o + 16 + i] = tint[i] or 1
    d[o + 20 + i] = params[i] or 0
  end
  b.n = b.n + 1
end

-- Draws a model by name, mirroring Pass:draw. opts (optional) = {material = name, tint = "#hex"|{r,g,b,a}, params = {4}}.
function client.drawModel(name, x, y, z, scale, angle, ax, ay, az, opts)
  M:identity():translate(x or 0, y or 0, z or 0):rotate(angle or 0, ax or 0, ay or 1, az or 0):scale(scale or 1)
  record(name, opts and opts.material, opts and opts.tint, opts and opts.params)
end

-- Draws e.model at the ent's transform with e.material, e.tint, e.params. The default for ents without a draw hook.
function client.drawEnt(e)
  M:identity():translate(e.x or 0, e.y or 0, e.z or 0)
  if e.yaw then M:rotate(e.yaw, 0, 1, 0) end
  if e.pitch then M:rotate(e.pitch, 1, 0, 0) end
  if e.roll then M:rotate(e.roll, 0, 0, -1) end
  M:scale(e.scale or 1)
  record(e.model, e.material, e.tint, e.params)
end

---------------------------------------------------------------- upload + flush

local buffer, capacity = nil, 0 -- every instance of the frame; grows, never shrinks
local opaque, transparent = {}, {} -- this frame's non-empty buckets; transparent sorted far to near
local keys, perm, sorted = {}, {}, {} -- scratch for back-to-front instance sorting

local function fartherInstance(i, j) return keys[i] > keys[j] end
local function fartherBucket(p, q) return p.far > q.far end

-- Returns b.data with its instances reordered back-to-front from (cx, cy, cz) and sets b.far.
local function sortInstances(b, cx, cy, cz)
  local d, n = b.data, b.n
  for i = 1, n do
    local o = (i - 1) * STRIDE
    local dx, dy, dz = d[o + 13] - cx, d[o + 14] - cy, d[o + 15] - cz
    keys[i], perm[i] = dx * dx + dy * dy + dz * dz, i
  end
  for i = n + 1, #perm do perm[i] = nil end
  table.sort(perm, fartherInstance)
  b.far = keys[perm[1]]
  for i = 1, n do
    local src, dst = (perm[i] - 1) * STRIDE, (i - 1) * STRIDE
    for k = 1, STRIDE do sorted[dst + k] = d[src + k] end
  end
  return sorted
end

-- Moves every recorded instance into the GPU buffer (transparent ones sorted back-to-front from pass's camera) and
-- empties the buckets for the next frame. Call once per frame, after recording and before any client._flush.
function client._uploadBuckets(pass)
  local total = 0
  for _, b in ipairs(order) do total = total + b.n end
  if total > capacity then
    capacity = math.max(total, capacity * 2)
    buffer = lovr.graphics.newBuffer("float", capacity * STRIDE)
  end
  local cx, cy, cz = pass:getViewPose(1)
  for i = #opaque, 1, -1 do opaque[i] = nil end
  for i = #transparent, 1, -1 do transparent[i] = nil end
  local base = 0
  for _, b in ipairs(order) do
    if b.n > 0 then
      local list = b.mat.blend and transparent or opaque
      list[#list + 1] = b
      buffer:setData(b.mat.blend and sortInstances(b, cx, cy, cz) or b.data, base * STRIDE + 1, 1, b.n * STRIDE)
      b.base, b.count, b.n = base, b.n, 0
      base = base + b.count
    end
  end
  table.sort(transparent, fartherBucket)
end

-- Draws the uploaded buckets of a phase, one instanced draw each: "opaque" | "transparent" (blend materials,
-- back-to-front, no depth write) | "shadow" (opaque buckets with shadow ~= false, all with shaders/depth.glsl).
function client._flush(pass, phase)
  local shadow = phase == "shadow"
  pass:push("state")
  if phase == "transparent" then pass:setDepthWrite(false) end
  for _, b in ipairs(phase == "transparent" and transparent or opaque) do
    local mat = b.mat
    if not shadow or mat.shadow then
      local shader = shadow and client.shader("depth") or mat.shader
      -- Binding a shader while none is bound zeroes its uniforms and textures (LOVR 0.19 lovrPassSetShader). Switching
      -- directly would keep same-named values and leave the rest undefined, so every bucket starts from zero.
      pass:setShader()
      pass:setShader(shader)
      for k, v in pairs(client.scene) do
        if shader:hasVariable(k) then pass:send(k, v) end
      end
      if not shadow then
        for k, v in pairs(mat.sends) do pass:send(k, v) end
      end
      pass:send("Instances", buffer)
      pass:send("InstanceBase", b.base)
      if phase == "transparent" then pass:setBlendMode(mat.blend, "alphamultiply") end
      pass:setCullMode(mat.cull)
      pass:draw(b.model, 0, 0, 0, 1, 0, 0, 1, 0, b.count)
    end
  end
  pass:pop("state")
end

---------------------------------------------------------------- frame (engine.3 takes this over)

-- Minimal camera. Replaced by the render pipeline's camera.
client.camera = { position = { 0, 4, 8 }, target = { 0, 0, 0 } }

-- The whole frame, in order. The ONE place frame orchestration lives.
function client.renderFrame(pass)
  pass:setViewPose(1, M:target(client.camera.position, client.camera.target))
  for e in g.query("type") do
    local draw = g.types.get(e.type).draw
    if draw then draw(e, pass) elseif e.model then client.drawEnt(e) end
  end
  g.call("draw", pass)
  client._uploadBuckets(pass)
  client._flush(pass, "opaque")
  g.call("drawTransparent", pass)
  client._flush(pass, "transparent")
  client._clearText()
end
