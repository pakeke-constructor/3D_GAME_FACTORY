-- The ONE text entry point: client.drawText. Plain strings go straight to Pass:text. Strings with `{` or `}` are
-- richtext: layout (parse + Font:getVertices, cached) -> per-glyph effects -> one mesh draw. Tags and effects: skills/text.md.

local effects, icons = g.registry("text effect"), g.registry("text icon")

-- fn(args, gl, i, t): pure. Edit gl.dx, gl.dy (offset in line heights), gl.s (scale), gl.r/g/b/a (0..1).
-- i = char index in the plain string (1-based, spaces count), t = seconds. args = numeric tag args.
function client.defineTextEffect(name, fn) effects.add(name, fn) end

-- `{name}` / `{name scale=2}` draws the texture (name in assets/textures/) inline.
function client.defineTextIcon(name, texture) icons.add(name, { texture = texture }) end

-- Lazy: assets/fonts/<locale>/<name>, then assets/fonts/<name> (.ttf|.otf). "default" without a file = LOVR's built-in font.
local fonts = {}
local function getFont(name)
  if fonts[name] then return fonts[name] end
  for _, path in ipairs({ "assets/fonts/" .. loc.locale .. "/" .. name, "assets/fonts/" .. name }) do
    for _, ext in ipairs({ ".ttf", ".otf" }) do
      if lovr.filesystem.isFile(path .. ext) then
        fonts[name] = lovr.graphics.newFont(path .. ext, 48)
        return fonts[name]
      end
    end
  end
  assert(name == "default", "Unknown font: " .. name)
  fonts[name] = lovr.graphics.getDefaultFont()
  return fonts[name]
end

-- -> {plain, fx[glyph] = effect stack, idx[glyph] = char index, hide[glyph], icons = {{def, scale, first, last}}}.
-- Glyph = non-whitespace codepoint, matching Font:getVertices (4 verts per glyph, none for ' \t\n\r').
local function parse(str)
  local out, fx, idx, hide, iconList = {}, {}, {}, {}, {}
  local stack, nChar, nGlyph, pos = {}, 0, 0, 1
  local function fail(msg) error(msg .. " at position " .. pos .. " in: " .. str, 0) end
  local function emit(s, hidden)
    out[#out + 1] = s
    for c in s:gmatch("[^\128-\191][\128-\191]*") do
      nChar = nChar + 1
      if not c:find("^[ \t\n\r]$") then
        nGlyph = nGlyph + 1
        fx[nGlyph], idx[nGlyph], hide[nGlyph] = stack, nChar, hidden
      end
    end
  end
  while pos <= #str do
    local c = str:sub(pos, pos)
    if (c == "{" or c == "}") and str:sub(pos + 1, pos + 1) == c then
      emit(c); pos = pos + 2
    elseif c == "}" then
      fail("Unmatched '}' (use '}}')")
    elseif c == "{" then
      local close = str:find("}", pos, true) or fail("Unclosed '{' (use '{{')")
      local tag = str:sub(pos + 1, close - 1)
      local closing, name, rest = tag:match("^(/?)([%w_]+)(.*)$")
      if not name or (closing == "/" and rest ~= "") then fail("Invalid tag '{" .. tag .. "}'") end
      local args = {}
      if rest:gsub("%s+([%w_]+)=(%S+)", function(k, v) args[k] = tonumber(v) or fail("Bad number '" .. v .. "'") return "" end):find("%S") then
        fail("Invalid tag args '{" .. tag .. "}'")
      end
      stack = { unpack(stack) } -- stacks are shared by glyphs: never mutate one in place
      if closing == "/" then
        local i = #stack
        while i > 0 and stack[i].name ~= name do i = i - 1 end
        if i == 0 then fail("Closing unopened '" .. name .. "'") end
        table.remove(stack, i)
      elseif icons.has(name) then
        local n = math.max(1, math.ceil(args.scale or 1))
        iconList[#iconList + 1] = { def = icons.get(name), scale = args.scale or 1, first = nGlyph + 1, last = nGlyph + n }
        emit(("M"):rep(n), true) -- hidden placeholders reserve the width
      elseif effects.has(name) then
        stack[#stack + 1] = { name = name, fn = effects.get(name), args = args }
      else
        fail("Unknown text effect or icon '" .. name .. "'")
      end
      pos = close + 1
    else
      local stop = (str:find("[{}]", pos) or #str + 1) - 1
      emit(str:sub(pos, stop)); pos = stop + 1
    end
  end
  return { plain = table.concat(out), fx = fx, idx = idx, hide = hide, icons = iconList }
end

local ALIGN = { top = 0, middle = 1, bottom = 2 }
local layouts, nLayouts = {}, 0

-- Everything about a rich string that is the same every frame (units: raw font pixels). The material is kept with the
-- vertices: their UVs belong to its atlas (a grown atlas gets a new material; the old one stays valid while referenced).
local function layout(fontName, font, str, wrap, halign, valign)
  local key = fontName .. "\0" .. wrap .. "\0" .. halign .. "\0" .. valign .. "\0" .. str
  local l = layouts[key]
  if l then return l end
  if nLayouts >= 512 then layouts, nLayouts = {}, 0 end
  l = parse(str)
  local density = font:getPixelDensity()
  l.verts, l.material = font:getVertices(l.plain, wrap * density, halign, valign)
  local lines = wrap > 0 and #font:getLines(l.plain, wrap) or select(2, l.plain:gsub("\n", "")) + 1
  l.em, l.ascent = font:getHeight() * density, font:getAscent() * density
  l.offset = -l.ascent + ALIGN[valign] / 2 * l.em * font:getLineSpacing() * lines -- same as Pass:text
  layouts[key], nLayouts = l, nLayouts + 1
  return l
end

local FORMAT = { { "VertexPosition", "vec2" }, { "VertexUV", "vec2" }, { "VertexColor", "vec4" } }
local QUAD = { 1, 3, 2, 2, 3, 4 } -- a glyph's 4 corners -> 2 triangles
local NOOPTS = {}
local buf, cap, used = nil, 0, 0 -- this frame's vertex space. setData uploads at submit, so a region is written once per frame
local scratch, gl, proj = {}, {}, lovr.math.newMat4() -- scratch: pooled {x, y, u, v, r, g, b, a}

-- Frees this frame's text vertex space. Called once per frame, after the last drawText (client.renderFrame).
function client._clearText() used = 0 end

local function rgba(c)
  if type(c) == "number" then
    return bit.band(bit.rshift(c, 16), 255) / 255, bit.band(bit.rshift(c, 8), 255) / 255, bit.band(c, 255) / 255, 1
  end
  return c[1], c[2], c[3], c[4] or 1
end

-- Sets gl to glyph n's state after its effect stack.
local function applyFx(l, n, t, r, g_, b, a)
  gl.dx, gl.dy, gl.s, gl.r, gl.g, gl.b, gl.a = 0, 0, 1, r, g_, b, a
  local stack, i = l.fx[n], l.idx[n]
  for k = 1, #stack do stack[k].fn(stack[k].args, gl, i, t) end
end

-- Draws text at (x, y, z). str may contain richtext tags (skills/text.md). All opts optional:
--   scale (1 = 1m line height), color (hex or {r,g,b,a}), font (name in assets/fonts/), wrap (meters, before scale),
--   align ("left"|"center"|"right"), valign ("top"|"middle"|"bottom"), orientation (quaternion; billboards pass the camera's)
function client.drawText(pass, str, x, y, z, opts)
  opts = opts or NOOPTS
  local fontName, scale, wrap = opts.font or "default", opts.scale or 1, opts.wrap or 0
  local halign, valign, rot = opts.align or "center", opts.valign or "middle", opts.orientation or quaternion.identity
  local font = getFont(fontName)
  if not str:find("[{}]") then
    pass:push("state")
    pass:setFont(font)
    pass:setColor(opts.color or 0xffffff)
    pass:text(str, x, y, z, scale, rot, wrap, halign, valign)
    return pass:pop("state")
  end

  local l = layout(fontName, font, str, wrap, halign, valign)
  local verts, em, t = l.verts, l.em, lovr.timer.getTime()
  local r, g_, b, a = rgba(opts.color or 0xffffff)
  pass:getProjection(1, proj)
  local flip = select(6, proj:unpack(true)) > 0 and -1 or 1 -- y-down 2D camera (same check as Pass:text)

  local nv = 0
  for n = 1, #verts / 4 do
    if not l.hide[n] then
      applyFx(l, n, t, r, g_, b, a)
      local v1, v4 = verts[n * 4 - 3], verts[n * 4]
      local cx, cy = (v1[1] + v4[1]) / 2, (v1[2] + v4[2]) / 2
      local s, ox, oy = gl.s, gl.dx * em, gl.dy * em
      local lr, lg, lb = lovr.math.gammaToLinear(gl.r, gl.g, gl.b)
      for k = 1, 6 do
        local v = verts[n * 4 - 4 + QUAD[k]]
        nv = nv + 1
        local o = scratch[nv] or {}
        scratch[nv] = o
        o[1], o[2], o[3], o[4] = cx + (v[1] - cx) * s + ox, flip * (cy + (v[2] - cy) * s + oy), v[3], v[4]
        o[5], o[6], o[7], o[8] = lr, lg, lb, gl.a
      end
    end
  end

  pass:push("state")
  pass:push()
  pass:translate(x, y, z)
  pass:rotate(rot)
  pass:scale(scale / font:getPixelDensity())
  pass:translate(0, flip * l.offset, 0)
  pass:setColor(1, 1, 1, 1)
  if nv > 0 then
    if used + nv > cap then
      cap, used = math.max(cap * 2, nv, 4096), 0
      buf = lovr.graphics.newBuffer(FORMAT, cap)
    end
    buf:setData(scratch, used + 1, 1, nv)
    pass:setShader("font")
    pass:setMaterial(l.material)
    pass:mesh(buf, 0, 0, 0, 1, 0, 0, 1, 0, used + 1, nv)
    pass:setShader()
    used = used + nv
  end
  for _, ic in ipairs(l.icons) do
    applyFx(l, ic.first, t, r, g_, b, a)
    local v1, v4 = verts[ic.first * 4 - 3], verts[ic.last * 4]
    local size = l.ascent * ic.scale * gl.s
    pass:setColor(gl.r, gl.g, gl.b, gl.a)
    pass:setMaterial(client.texture(ic.def.texture))
    pass:plane((v1[1] + v4[1]) / 2 + gl.dx * em, flip * ((v1[2] + v4[2]) / 2 + gl.dy * em), 0, size, flip * size)
  end
  pass:pop()
  pass:pop("state")
end

require("engine.client.text_effects")
