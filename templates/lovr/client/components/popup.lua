-- popup: floating text (damage numbers, "+3"). client.popup(x, y, z, str, color, scale): pops in with an overshoot,
-- rises while slowing down, fades out, gone after LIFE seconds. Client-only fire-and-forget: pass already-translated
-- text. Not ents: a ring of the newest MAX (no GC). color = {r,g,b} (default white), scale = line height (0.4 m).
local MAX, LIFE, RISE = 64, 1, 0.8
local px, py, pz, ps, pc, pk, pt = {}, {}, {}, {}, {}, {}, {}
local head, WHITE, opts = 0, { 1, 1, 1 }, { color = { 1, 1, 1, 1 } }

function client.popup(x, y, z, str, color, scale)
  head = head % MAX + 1
  px[head], py[head], pz[head], ps[head], pc[head], pk[head] = x, y, z, str, color or WHITE, scale or 0.4
  pt[head] = lovr.timer.getTime()
end

g.on("drawTransparent", function(pass)
  local now, c = lovr.timer.getTime(), opts.color
  opts.orientation = client.facing()
  for i = 1, MAX do
    local t = pt[i] and (now - pt[i]) / LIFE
    if t and t < 1 then
      local u = math.min(t / 0.2, 1) - 1 -- ease-out-back over the first 0.2: 0 -> ~1.1 -> 1
      c[1], c[2], c[3], c[4] = pc[i][1], pc[i][2], pc[i][3], math.min(1, (1 - t) / 0.4)
      opts.scale = pk[i] * (1 + 2.70158 * u ^ 3 + 1.70158 * u ^ 2)
      client.drawText(pass, ps[i], px[i], py[i] + RISE * (1 - (1 - t) ^ 3), pz[i], opts)
    end
  end
end)
