-- Immediate-mode, auto-instanced model drawing + materials. Docs: DRAW.md.
-- client.drawModel/drawEnt only record; client._flush issues ONE instanced draw per (model, material) bucket.
-- Buckets are emptied every frame, so nothing retained can go stale.

---------------------------------------------------------------- materials

local RESERVED = { shader = true, blend = true, shadow = true, cull = true }
local materials = g.registry("material")
local resolved = {} -- [name] = {shader=Shader, sends={{k, v}...}, def=def}; defs are immutable, so never stale

-- def = {shader = "name" (default "default"), blend = BlendMode? (=> transparent phase), shadow = bool?, cull = CullMode?,
-- any other key = shader variable: number, {x,y,z,w}, "#rrggbb[aa]" colour (-> linear vec4), other string = texture name}.
function client.defineMaterial(name, def)
  materials.add(name, def)
end

local colors = {} -- memo: "#rrggbb[aa]" -> {r, g, b, a} linear
local function color(s)
  local c = colors[s]
  if not c then
    local h = function(i) return tonumber(s:sub(i, i + 1), 16) / 255 end
    local r, gr, b = lovr.math.gammaToLinear(h(2), h(4), h(6))
    c = { r, gr, b, #s == 9 and h(8) or 1 }
    colors[s] = c
  end
  return c
end

local function resolve(name)
  local r = resolved[name]
  if r then return r end
  local def = name and materials.get(name) or {}
  local shaderName = def.shader or "default"
  local shader = client.shader(shaderName)
  local sends = {}
  for k, v in pairs(def) do
    if not RESERVED[k] then
      assert(shader:hasVariable(k), ("material '%s': shader '%s' has no variable '%s'"):format(name, shaderName, k))
      if type(v) == "string" then v = v:sub(1, 1) == "#" and color(v) or client.texture(v) end
      sends[#sends + 1] = { k, v }
    end
  end
  r = { shader = shader, sends = sends, def = def }
  resolved[name or false] = r
  return r
end

---------------------------------------------------------------- scene inputs

-- Per-frame scene inputs: every key is sent to every shader that declares a variable with that name.
client.scene = {
  sunDirection = { 0.4, 1, 0.3 },
  sunColor = { 1, 1, 1 },
  ambient = { 0.25, 0.25, 0.3 },
}

---------------------------------------------------------------- buckets

local STRIDE = 24 -- floats per instance: mat4 transform, vec4 tint, vec4 params
local VEC4S = STRIDE / 4 -- buffer is a flat vec4 array; GLSL reads it as struct Instance (shaders/lib/instance.glsl)
local WHITE, ZERO = { 1, 1, 1, 1 }, { 0, 0, 0, 0 }
local buckets, order = {}, {} -- buckets[material or false][model] = {model, material, n, data}; order = first-use order
local M = lovr.math.newMat4()

local function record(model, material, tint, params)
  client.model(model) -- unknown names error at the call site
  local byModel = buckets[material or false]
  if not byModel then byModel = {}; buckets[material or false] = byModel end
  local b = byModel[model]
  if not b then
    resolve(material)
    b = { model = model, material = material or false, n = 0, data = {} }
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

---------------------------------------------------------------- flush

local function inPhase(b, phase)
  local def = resolve(b.material).def
  if phase == "opaque" then return not def.blend end
  if phase == "transparent" then return def.blend ~= nil end
  return not def.blend and def.shadow ~= false -- "shadow"
end

-- Back-to-front within the bucket (by instance position vs camera).
local function sortInstances(b, cx, cy, cz)
  local d, items = b.data, {}
  for i = 0, b.n - 1 do
    local o = i * STRIDE
    local dx, dy, dz = d[o + 13] - cx, d[o + 14] - cy, d[o + 15] - cz
    items[i + 1] = { dx * dx + dy * dy + dz * dz, { unpack(d, o + 1, o + STRIDE) } }
  end
  table.sort(items, function(p, q) return p[1] > q[1] end)
  for i, it in ipairs(items) do
    for k = 1, STRIDE do d[(i - 1) * STRIDE + k] = it[2][k] end
  end
  return items[1][1]
end

-- Draws this frame's buckets for a phase: "opaque" | "transparent" (blend materials, back-to-front, no depth write) |
-- "shadow" (opaque casters with shadow ~= false, all with shaders/depth.glsl). One instanced draw per bucket.
function client._flush(pass, phase)
  local list, total = {}, 0
  for _, b in ipairs(order) do
    if b.n > 0 and inPhase(b, phase) then list[#list + 1] = b; total = total + b.n end
  end
  if total == 0 then return end
  if phase == "transparent" then
    local cx, cy, cz = pass:getViewPose(1)
    local far = {}
    for _, b in ipairs(list) do far[b] = sortInstances(b, cx, cy, cz) end
    table.sort(list, function(p, q) return far[p] > far[q] end)
  end
  local buf, base = lovr.graphics.newBuffer("vec4", total * VEC4S), 0
  for _, b in ipairs(list) do
    buf:setData(b.data, base * VEC4S + 1, 1, b.n * VEC4S)
    base = base + b.n
  end
  base = 0
  for _, b in ipairs(list) do
    local mat = resolve(b.material)
    local shader = phase == "shadow" and client.shader("depth") or mat.shader
    pass:push("state")
    pass:setShader() -- unbinding first zeroes every uniform: no value can leak from the previous bucket
    pass:setShader(shader)
    for k, v in pairs(client.scene) do
      if shader:hasVariable(k) then pass:send(k, v) end
    end
    for _, kv in ipairs(mat.sends) do pass:send(kv[1], kv[2]) end
    pass:send("Instances", buf)
    pass:send("InstanceBase", base)
    if phase == "transparent" then
      pass:setBlendMode(mat.def.blend, "alphamultiply")
      pass:setDepthWrite(false)
    end
    if mat.def.cull then pass:setCullMode(mat.def.cull) end
    pass:draw(client.model(b.model), 0, 0, 0, 1, 0, 0, 1, 0, b.n)
    pass:pop("state")
    base = base + b.n
  end
end

-- Empties all buckets. Called once per frame after the last flush.
function client._clearBuckets()
  for _, b in ipairs(order) do b.n = 0 end
end

---------------------------------------------------------------- frame (engine.3 takes this over)

-- Minimal camera: position + target. Replaced by the render pipeline's camera.
client.camera = { x = 0, y = 4, z = 8, tx = 0, ty = 0, tz = 0 }

-- The whole frame, in order. The ONE place frame orchestration lives.
function client.renderFrame(pass)
  local c = client.camera
  pass:setViewPose(1, M:target(vector(c.x, c.y, c.z), vector(c.tx, c.ty, c.tz)))
  for e in g.query("type") do
    local draw = g.types.get(e.type).draw
    if draw then draw(e, pass) elseif e.model then client.drawEnt(e) end
  end
  client._flush(pass, "opaque")
  client._flush(pass, "transparent")
  client._clearBuckets()
end

g.on("draw", client.renderFrame)
