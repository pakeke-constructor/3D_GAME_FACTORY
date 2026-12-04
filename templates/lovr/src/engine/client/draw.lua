-- Immediate-mode, auto-instanced model drawing + materials. Docs: skills/draw.md.
-- drawModel only records into a bucket per (material, model); each bucket is ONE instanced draw.
-- Buckets are emptied every frame, so nothing retained can go stale. Warm frames allocate nothing.

---------------------------------------------------------------- materials

local RESERVED = { shader = true, blend = true, shadow = true, cull = true }
local materials = g.registry("material")
local resolved = {} -- [name] = {shader, sends = {[var] = value}, blend, cull, shadow}; defs are immutable

-- def: reserved keys (see RESERVED and skills/draw.md); every other key is a shader variable.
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

-- def's shader variables (string keys except RESERVED) -> {[var] = value}; "#hex" = colour, other string = texture.
local function sendsOf(label, def, shader)
  local sends = {}
  for k, v in pairs(def) do
    if type(k) == "string" and not RESERVED[k] then
      assert(shader:hasVariable(k), ("%s: shader has no variable '%s'"):format(label, k))
      sends[k] = type(v) ~= "string" and v or v:sub(1, 1) == "#" and color(v) or client.texture(v)
    end
  end
  return sends
end

local function resolve(name)
  local r = resolved[name]
  if r then return r end
  local def = materials.get(name)
  local shader = client.shader(def.shader or "default")
  r = { shader = shader, sends = sendsOf("material '" .. name .. "'", def, shader), blend = def.blend,
    cull = def.cull or "none", shadow = def.shadow ~= false }
  resolved[name] = r
  return r
end

---------------------------------------------------------------- scene inputs

-- Per-frame scene inputs: every key is sent to every material and post shader that declares a variable with that name.
-- The engine also sets time, shadowMap, shadowSampler, lightViewProj (skills/render.md).
client.scene = {
  sunDirection = { 0.4, 1, 0.3 }, -- towards the sun
  sunColor = { 1, 1, 1 },
  ambient = { 0.25, 0.25, 0.3 },
}

local function sendScene(pass, shader)
  for k, v in pairs(client.scene) do
    if shader:hasVariable(k) then pass:send(k, v) end
  end
end

---------------------------------------------------------------- record

local STRIDE = 24 -- floats per instance = struct Instance in assets/shaders/lib/instance.glsl (mat4 transform, tint, params)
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

local E = lovr.math.newMat4() -- space drawModel draws in: the ent's while its draw hook runs (drawEnt), else world

-- Draws a model by name, mirroring Pass:draw. opts (optional) = {material = name, tint = "#hex"|{r,g,b,a}, params = {4}}.
function client.drawModel(name, x, y, z, scale, angle, ax, ay, az, opts)
  M:set(E):translate(x or 0, y or 0, z or 0):rotate(angle or 0, ax or 0, ay or 1, az or 0):scale(scale or 1)
  record(name, opts and opts.material, opts and opts.tint, opts and opts.params)
end

-- Enters e's space (x y z yaw pitch roll scale), then runs its type's draw hook, else draws e.model there with e's
-- material, tint, params.
local function drawEnt(e, pass)
  local draw = g.entTypes.get(e.type).draw
  if not (draw or e.model) then return end
  E:identity():translate(e.x or 0, e.y or 0, e.z or 0)
  if e.yaw then E:rotate(e.yaw, 0, 1, 0) end
  if e.pitch then E:rotate(e.pitch, 1, 0, 0) end
  if e.roll then E:rotate(e.roll, 0, 0, -1) end
  E:scale(e.scale or 1)
  if draw then draw(e, pass) else client.drawModel(e.model, 0, 0, 0, 1, 0, 0, 1, 0, e) end
  E:identity()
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
-- empties the buckets for the next frame. Once per frame, after recording and before any flush.
local function upload(pass)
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
-- back-to-front, no depth write) | "shadow" (opaque buckets with shadow ~= false, all with shader "depth").
local function flush(pass, phase)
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
      sendScene(pass, shader)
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


---------------------------------------------------------------- frame

-- Camera of the next client.renderFrame (fov: vertical, radians). The sandbox repoints it for screenshots.
client.camera = { position = { 0, 4, 8 }, target = { 0, 0, 0 }, fov = 1, near = 0.1 }

local SHADOW_SIZE, SHADOW_RADIUS = 2048, 20 -- shadow map texels; metres around camera.target that get sun shadows
local shadowMap = lovr.graphics.newTexture(SHADOW_SIZE, SHADOW_SIZE,
  { format = "d32f", mipmaps = false, usage = { "render", "sample" } })
local shadowPass = lovr.graphics.newPass({ depth = shadowMap, samples = 1 })
local SHADOW_CLEAR = { depth = 1 } -- the light's ortho projection is regular Z (near 0, far 1), the camera's reverse Z
local R = SHADOW_RADIUS
local lightView, lightProj = lovr.math.newMat4(), lovr.math.newMat4():orthographic(-R, R, -R, R, 0, 4 * R)
local sunPos = {}
client.scene.shadowMap = shadowMap
client.scene.shadowSampler = lovr.graphics.newSampler({ filter = "linear", wrap = "clamp", compare = "lequal" })
client.scene.lightViewProj = lovr.math.newMat4()
client.scene.inverseProjection = lovr.math.newMat4() -- camera's, this frame: view-space positions from sceneDepth

local function renderShadow(target)
  local d = client.scene.sunDirection
  local k = 2 * R / math.sqrt(d[1] * d[1] + d[2] * d[2] + d[3] * d[3])
  sunPos[1], sunPos[2], sunPos[3] = target[1] + d[1] * k, target[2] + d[2] * k, target[3] + d[3] * k
  lightView:lookAt(sunPos, target)
  client.scene.lightViewProj:set(lightProj):mul(lightView)
  shadowPass:reset()
  shadowPass:setClear(SHADOW_CLEAR)
  shadowPass:setViewPose(1, lightView, true)
  shadowPass:setProjection(1, lightProj)
  shadowPass:setDepthTest("lequal")
  shadowPass:setDepthOffset(1, 2)
  flush(shadowPass, "shadow")
end

local chain = {} -- src/post.lua resolved: {shader, sends}
for i, def in ipairs(require("post")) do
  local shader = client.postShader(def[1])
  chain[i] = { shader = shader, sends = sendsOf("post '" .. def[1] .. "'", def, shader) }
end

-- Per output pass, rebuilt when its size changes: colour ping-pong t[1], t[2] + depth, the scene pass, one pass per
-- post effect but the last (which draws straight into the output), and the frame's submit list.
local targets = {}
local function newTarget(out, w, h)
  local function tex(format)
    return lovr.graphics.newTexture(w, h, { format = format, mipmaps = false, usage = { "render", "sample" } })
  end
  local t = { w = w, h = h, tex("rgba16f"), tex("rgba16f"), depth = tex("d32f") }
  t.scene = lovr.graphics.newPass({ t[1], depth = t.depth })
  t.submit = { shadowPass, t.scene }
  for i = 1, #chain - 1 do
    t.submit[i + 2] = lovr.graphics.newPass({ t[i % 2 + 1], depth = false, samples = 1 })
  end
  t.submit[#t.submit + 1] = out
  return t
end

local V, P = lovr.math.newMat4(), lovr.math.newMat4()

-- The whole frame, in this fixed order (skills/render.md), rendered from client.camera into `out` (the window pass, or any
-- texture pass: reuse it, its targets are cached per pass), then submitted. Returns the submitted passes (shadow,
-- scene, post..., out). The ONE place frame orchestration lives.
function client.renderFrame(out)
  local w, h = out:getDimensions()
  local t = targets[out]
  if not t or t.w ~= w or t.h ~= h then t = newTarget(out, w, h); targets[out] = t end
  local cam, s = client.camera, t.scene
  client.scene.time = lovr.timer.getTime()
  s:reset()
  s:setClear(lovr.graphics.getBackgroundColor())
  s:setViewPose(1, V:target(cam.position, cam.target))
  s:setProjection(1, P:perspective(cam.fov, w / h, cam.near, 0))
  client.scene.inverseProjection:set(P):invert()
  -- record: every ent (draw hook in ent space, else e.model), then the draw event (world space)
  for e in g.query("type") do drawEnt(e, s) end
  g.call("draw", s)
  upload(s)
  -- 1. shadow, 2. opaque, 3. transparent + immediate world-space draws
  renderShadow(cam.target)
  flush(s, "opaque")
  flush(s, "transparent")
  s:setDepthWrite(false)
  g.call("drawTransparent", s)
  -- 4. post chain: each effect reads the previous colour (ColorTexture, alpha = data for it) + sceneDepth
  local src = t[1]
  for i, fx in ipairs(chain) do
    local p = i < #chain and t.submit[i + 2] or out
    if p ~= out then p:reset(); p:setBlendMode() end -- unblended: alpha passes data to the next effect
    p:setShader(fx.shader)
    sendScene(p, fx.shader)
    for k, v in pairs(fx.sends) do p:send(k, v) end
    if fx.shader:hasVariable("sceneDepth") then p:send("sceneDepth", t.depth) end
    p:fill(src)
    p:setShader()
    src = t[i % 2 + 1]
  end
  if #chain == 0 then out:fill(src) end
  -- 5. HUD: pixels, y down, no depth
  out:setViewPose(1, V:identity())
  out:setProjection(1, P:orthographic(0, w, 0, h, -1, 1))
  out:setDepthTest()
  g.call("drawHud", out)
  lovr.graphics.submit(t.submit)
  client._clearText()
  return t.submit
end
