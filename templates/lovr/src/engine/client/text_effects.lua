-- Default richtext effects. fn(args, gl, i, t): pure; edits gl.dx/dy (line heights), gl.s, gl.r/g/b/a.
-- Add game effects the same way from src/systems/client/ (client.defineTextEffect).
local def = client.defineTextEffect
local sin, pi, floor = math.sin, math.pi, math.floor

local function lerp(a, b, t) return a + (b - a) * t end

-- {c r=1 g=.2 b=.2 a=1}: set colour (a multiplies)
local function color(args, gl)
  gl.r, gl.g, gl.b, gl.a = args.r or 1, args.g or 1, args.b or 1, gl.a * (args.a or 1)
end
def("color", color)
def("c", color)

-- {wavy amp=.08 freq=1 k=1}: per-char sine wave. k = phase step per char (0 = all in sync)
local function wavy(args, gl, i, t)
  gl.dy = gl.dy + sin(2 * pi * (args.freq or 1) * t + i * (args.k or 1)) * (args.amp or 0.08)
end
def("wavy", wavy)
def("w", wavy)

-- {bob amp=.08 freq=.5}: whole run bobs together
def("bob", function(args, gl, _, t)
  gl.dy = gl.dy + sin(2 * pi * (args.freq or 0.5) * t) * (args.amp or 0.08)
end)

-- {shake amp=.03 freq=20}: jitter, deterministic per char
def("shake", function(args, gl, i, t)
  local f, amp = args.freq or 20, args.amp or 0.03
  gl.dx = gl.dx + sin(t * f * 1.3 + i * 7.1) * amp
  gl.dy = gl.dy + sin(t * f + i * 3.7) * amp
end)

local RAINBOW = {
  { 0.85, 0.15, 0.15 }, { 0.90, 0.55, 0.20 }, { 0.90, 0.90, 0.30 }, { 0.20, 0.80, 0.20 },
  { 0.20, 0.60, 0.80 }, { 0.25, 0.25, 0.80 }, { 0.60, 0.20, 0.80 },
}
-- {rainbow}: colour bands scrolling across chars
def("rainbow", function(_, gl, i, t)
  local c = RAINBOW[floor(i / 3 - t * 2) % #RAINBOW + 1]
  gl.r, gl.g, gl.b = c[1], c[2], c[3]
end)

-- {blink f=1}: hidden half of each period
def("blink", function(args, gl, _, t)
  if (t * (args.f or 1)) % 1 > 0.5 then gl.a = 0 end
end)

-- {softblink r=1 g=1 b=1 f=1}: pulses towards a colour
def("softblink", function(args, gl, _, t)
  local k = sin(2 * pi * (args.f or 1) * t) ^ 2
  gl.r, gl.g, gl.b = lerp(args.r or 1, gl.r, k), lerp(args.g or 1, gl.g, k), lerp(args.b or 1, gl.b, k)
end)

-- {swipe r=1 g=1 b=1 dir=1 t=1 d=10 subcol=.2}: a colour highlight sweeping across chars every t seconds
def("swipe", function(args, gl, i, t)
  local dir = (args.dir or 1) >= 0 and 1 or -1
  local step = floor(t * dir / (args.t or 1))
  local k = math.min(math.max((step - i) % floor(args.d or 10) * (args.subcol or 0.2), 0), 1)
  gl.r, gl.g, gl.b = lerp(args.r or 1, gl.r, k), lerp(args.g or 1, gl.g, k), lerp(args.b or 1, gl.b, k)
end)
