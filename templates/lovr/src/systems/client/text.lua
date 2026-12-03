-- text: world-space text at the ent, facing the camera. e.text (English source: shown via loc.tr), e.textColor
-- (0xrrggbb or {r,g,b,a}), e.textScale (line height, meters, default 0.3), e.textOffset ({x,y,z}).
local tr = setmetatable({}, { __index = function(t, s) t[s] = loc.tr(s); return t[s] end }) -- locale is fixed per game
local opts = {}

g.on("drawTransparent", function(pass)
  opts.orientation = client.facing()
  for e in g.query("text") do
    local o = e.textOffset
    opts.scale, opts.color = e.textScale or 0.3, e.textColor
    client.drawText(pass, tr[e.text], e.x + (o and o[1] or 0), e.y + (o and o[2] or 0), e.z + (o and o[3] or 0), opts)
  end
end)
