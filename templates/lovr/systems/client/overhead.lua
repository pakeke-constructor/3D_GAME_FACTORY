-- nametag + health bar above the ent's top (e.height, else its model's bounds), facing the camera, constant on-screen
-- size, faded out beyond RANGE meters. Depth-tested: walls hide them. Tag: minecraft-style, on a translucent black box.
-- e.nametag = "Bob" (shown as-is, names aren't translated). e.health / e.maxHealth: bar, hidden when full, under the tag.
local RANGE, SIZE = 30, 0.03 -- meters; text height as a fraction of the screen height
local tag = { color = { 1, 1, 1, 1 } }
local BACK, FILL, TAGBACK = { 0, 0, 0, 0.6 }, { 0.9, 0.2, 0.2, 1 }, { 0, 0, 0, 0.4 }
local font = lovr.graphics.getDefaultFont() -- the tag's font: widths in line heights

-- -> top x, y, z, size (meters per SIZE of screen), alpha
local function place(e)
  local c, p = client.camera, client.camera.position
  local y = e.y + (e.height or e.model and select(4, client.model(e.model):getBoundingBox()) * (e.scale or 1) or 0)
  local d = math.sqrt((e.x - p[1]) ^ 2 + (y - p[2]) ^ 2 + (e.z - p[3]) ^ 2)
  return e.x, y, e.z, d * SIZE * 2 * math.tan(c.fov / 2), math.min(1, (RANGE - d) / 5)
end

g.on("drawTransparent", function(pass)
  local q = client.facing()
  tag.orientation = q
  for e in g.query("nametag") do
    local x, y, z, s, a = place(e)
    if a > 0 then
      tag.scale, tag.color[4] = s, a
      pass:push()
      pass:translate(x, y + 1.2 * s, z)
      pass:rotate(q)
      pass:scale(s)
      TAGBACK[4] = 0.4 * a
      pass:setColor(TAGBACK)
      pass:plane(0, 0, -0.01, font:getWidth(e.nametag) + 0.3, 1)
      pass:pop()
      client.drawText(pass, e.nametag, x, y + 1.2 * s, z, tag)
    end
  end
  for e in g.query("maxHealth") do
    local f = math.max(0, (e.health or 0) / e.maxHealth)
    local x, y, z, s, a = place(e)
    if f < 1 and a > 0 then
      pass:push()
      pass:translate(x, y + 0.4 * s, z)
      pass:rotate(q)
      pass:scale(s)
      BACK[4], FILL[4] = 0.6 * a, a
      pass:setColor(BACK)
      pass:plane(0, 0, 0, 2, 0.25)
      pass:setColor(FILL)
      pass:plane(f - 1, 0, 0.001, 2 * f, 0.25)
      pass:pop()
    end
  end
  pass:setColor(1, 1, 1, 1)
end)
