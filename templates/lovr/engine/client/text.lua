-- The ONE text entry point: client.drawText. Plain strings go straight to Pass:text; strings with `{` are richtext:
-- parse (memoized) -> Font:getVertices (LOVR does wrap/kerning/align) -> per-glyph effects -> one mesh draw.
-- Tags and effects: see TEXT.md. Default effects: engine/client/text_effects.lua.

local effects, icons = g.registry("text effect"), g.registry("text icon")

---------------------------------------------------------------- fonts

client.fontLocale = nil -- e.g. "ja": fonts/ja/<name>.ttf is tried before fonts/<name>.ttf (set by loc, engine.11)
local fonts = {}

-- Font by name, lazy-loaded from fonts/<name>.ttf|.otf. "default" (or nil) without a file = LOVR's built-in font.
function client.getFont(name)
  name = name or "default"
  local key = (client.fontLocale or "") .. "/" .. name
  if fonts[key] then return fonts[key] end
  for _, dir in ipairs({ client.fontLocale and ("fonts/" .. client.fontLocale .. "/") or false, "fonts/" }) do
    for _, ext in ipairs({ ".ttf", ".otf" }) do
      if dir and lovr.filesystem.isFile(dir .. name .. ext) then
        fonts[key] = lovr.graphics.newFont(dir .. name .. ext, 48)
        return fonts[key]
      end
    end
  end
  assert(name == "default", "Unknown font: " .. name)
  fonts[key] = lovr.graphics.getDefaultFont()
  return fonts[key]
end

---------------------------------------------------------------- registration (load time)

-- fn(args, gl, i, t): pure. Edit gl.dx, gl.dy (offset in line heights), gl.s (scale), gl.r/g/b/a (0..1).
-- i = char index in the plain string (1-based, spaces count), t = seconds. args = numeric tag args.
function client.defineTextEffect(name, fn) effects.add(name, fn) end

-- `{name}` / `{name scale=2}` draws the texture inline. Path is loaded lazily on first draw.
function client.defineTextIcon(name, path) icons.add(name, { path = path }) end

---------------------------------------------------------------- parse

local NOFX = {}

local function pushFx(stack, name, args)
  local s = { unpack(stack) }
  s[#s + 1] = { name = name, fn = effects.get(name), args = args }
  return s
end

local function popFx(stack, name, pos)
  for i = #stack, 1, -1 do
    if stack[i].name == name then
      local s = { unpack(stack) }
      table.remove(s, i)
      return s
    end
  end
  error("Closing unopened effect '" .. name .. "' at position " .. pos, 0)
end

-- -> {plain, fx[glyph] = stack, idx[glyph] = char index, hide[glyph], icons = {{name, scale, first, last}}}.
-- Glyph = non-whitespace codepoint, matching Font:getVertices (it emits 4 verts per glyph, none for ' \t\n\r').
local function parse(str)
  local out, fx, idx, hide, iconList = {}, {}, {}, {}, {}
  local stack, nChar, nGlyph, pos = NOFX, 0, 0, 1
  local function emit(s, hidden)
    out[#out + 1] = s
    for c in s:gmatch("[^\128-\191][\128-\191]*") do
      nChar = nChar + 1
      if not c:match("^[ \t\n\r]$") then
        nGlyph = nGlyph + 1
        fx[nGlyph], idx[nGlyph], hide[nGlyph] = stack, nChar, hidden
      end
    end
  end
  while pos <= #str do
    local c = str:sub(pos, pos)
    if (c == "{" or c == "}") and str:sub(pos + 1, pos + 1) == c then
      emit(c); pos = pos + 2
    elseif c == "{" then
      local close = str:find("}", pos + 1, true) or error("Incomplete tag at position " .. pos, 0)
      local tag = str:sub(pos + 1, close - 1)
      if tag:sub(1, 1) == "/" then
        stack = popFx(stack, tag:sub(2), pos)
      else
        local name, rest = tag:match("^([%w_]+)(.*)$")
        if not name then error("Invalid tag '" .. tag .. "' at position " .. pos, 0) end
        local args = {}
        for k, v in rest:gmatch("([%w_]+)=(%-?[%d%.]+)") do args[k] = tonumber(v) end
        if rest:gsub("[%w_]+=%-?[%d%.]+", ""):match("%S") then error("Invalid tag args '" .. tag .. "' at position " .. pos, 0) end
        if icons.has(name) then
          local scale = args.scale or 1
          iconList[#iconList + 1] = { name = name, scale = scale, first = nGlyph + 1, last = nGlyph + math.max(1, math.ceil(scale)) }
          emit(("M"):rep(math.max(1, math.ceil(scale))), true) -- placeholder reserves the width
        elseif effects.has(name) then
          stack = pushFx(stack, name, args)
        else
          error("Unknown text effect or icon '" .. name .. "' at position " .. pos, 0)
        end
      end
      pos = close + 1
    else
      local stop = (str:find("[{}]", pos) or #str + 1) - 1
      emit(str:sub(pos, stop)); pos = stop + 1
    end
  end
  return { plain = table.concat(out), fx = fx, idx = idx, hide = hide, icons = iconList }
end

local cache, cacheSize = {}, 0
local function parsed(str)
  local p = cache[str]
  if p then return p end
  if cacheSize >= 1024 then cache, cacheSize = {}, 0 end
  p = parse(str)
  cache[str], cacheSize = p, cacheSize + 1
  return p
end

---------------------------------------------------------------- draw

local FORMAT = { { "VertexPosition", "vec2" }, { "VertexUV", "vec2" }, { "VertexColor", "vec4" } }
local buf, cap, used = nil, 0, 0 -- per-frame vertex buffer; regions are never rewritten within a frame
local verts, gl = {}, {} -- verts: pooled {x, y, u, v, r, g, b, a} tables
local proj = lovr.math.newMat4()
local ALIGN = { top = 0, middle = 1, bottom = 2 }
g.on("update", function() used = 0 end)

local function color(c)
  if type(c) == "number" then
    return bit.band(bit.rshift(c, 16), 255) / 255, bit.band(bit.rshift(c, 8), 255) / 255, bit.band(c, 255) / 255, 1
  end
  return c[1], c[2], c[3], c[4] or 1
end

local function icon(def)
  def.texture = def.texture or lovr.graphics.newTexture(def.path)
  return def.texture
end

-- Glyph state after its effect stack, for glyph n.
local function applyFx(p, n, t, r, gg, b, a)
  gl.dx, gl.dy, gl.s, gl.r, gl.g, gl.b, gl.a = 0, 0, 1, r, gg, b, a
  local stack, i = p.fx[n], p.idx[n]
  for k = 1, #stack do stack[k].fn(stack[k].args, gl, i, t) end
  return gl
end

-- Draws text at (x, y, z). str may contain richtext tags (TEXT.md). All opts optional:
--   scale (1 = 1m line height), color (hex or {r,g,b,a}), font (name in fonts/), wrap (meters, before scale),
--   align ("left"|"center"|"right"), valign ("top"|"middle"|"bottom"), orientation (quaternion; billboards pass the camera's)
function client.drawText(pass, str, x, y, z, opts)
  opts = opts or {}
  local font, scale, wrap = client.getFont(opts.font), opts.scale or 1, opts.wrap or 0
  local halign, valign, rot = opts.align or "center", opts.valign or "middle", opts.orientation or quaternion.identity
  pass:push("state")
  pass:setFont(font)
  if not str:find("[{}]") then
    pass:setColor(opts.color or 0xffffff)
    pass:text(str, x, y, z, scale, rot, wrap, halign, valign)
    pass:pop("state")
    return
  end

  local p = parsed(str)
  local density = font:getPixelDensity()
  local raw, material = font:getVertices(p.plain, wrap * density, halign, valign)
  local nGlyph = #raw / 4
  local em = font:getHeight() * density -- line height in raw font units
  local t = lovr.timer.getTime()
  local r, gg, b, a = color(opts.color or 0xffffff)

  pass:getProjection(1, proj)
  local flip = select(6, proj:unpack(true)) > 0 and -1 or 1 -- y-down 2D camera (same check as Pass:text)

  local nv = 0
  for n = 1, nGlyph do
    local q = applyFx(p, n, t, r, gg, b, a)
    local v1, v4 = raw[n * 4 - 3], raw[n * 4]
    local cx, cy = (v1[1] + v4[1]) / 2, (v1[2] + v4[2]) / 2
    local ox, oy, s = q.dx * em, q.dy * em, q.s
    local lr, lg, lb = lovr.math.gammaToLinear(q.r, q.g, q.b)
    local la = p.hide[n] and 0 or q.a
    for _, k in ipairs({ 1, 3, 2, 2, 3, 4 }) do
      local v = raw[n * 4 - 4 + k]
      nv = nv + 1
      local o = verts[nv] or {}
      verts[nv] = o
      o[1], o[2], o[3], o[4] = cx + (v[1] - cx) * s + ox, flip * (cy + (v[2] - cy) * s + oy), v[3], v[4]
      o[5], o[6], o[7], o[8] = lr, lg, lb, la
    end
  end

  local count = nv
  if used + count > cap then
    cap, used = math.max(cap * 2, count, 4096), 0
    buf = lovr.graphics.newBuffer(FORMAT, cap)
  end
  if count > 0 then buf:setData(verts, used + 1, 1, count) end

  local lines = wrap > 0 and #font:getLines(p.plain, wrap) or select(2, p.plain:gsub("\n", "")) + 1
  local offset = flip * (-font:getAscent() * density + ALIGN[valign] / 2 * em * font:getLineSpacing() * lines)
  pass:push()
  pass:translate(x, y, z)
  pass:rotate(rot)
  pass:scale(scale / density)
  pass:translate(0, offset, 0)
  pass:setColor(1, 1, 1, 1)
  if count > 0 then
    pass:setShader("font")
    pass:setMaterial(material) -- fetched every call: it changes when the atlas grows
    pass:mesh(buf, 0, 0, 0, 1, 0, 0, 1, 0, used + 1, count)
    used = used + count
    pass:setShader()
  end
  for _, ic in ipairs(p.icons) do
    local q = applyFx(p, ic.first, t, r, gg, b, a)
    local v1, v4 = raw[ic.first * 4 - 3], raw[ic.last * 4]
    local size = font:getAscent() * density * ic.scale * q.s
    pass:setColor(q.r, q.g, q.b, q.a)
    pass:setMaterial(icon(icons.get(ic.name)))
    pass:plane((v1[1] + v4[1]) / 2 + q.dx * em, flip * ((v1[2] + v4[2]) / 2 + q.dy * em), 0, size, flip * size)
  end
  pass:pop()
  pass:pop("state")
end

require("engine.client.text_effects")
