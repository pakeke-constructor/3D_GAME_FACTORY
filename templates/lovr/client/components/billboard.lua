-- billboard: camera-facing textured quad (models/billboard.obj, shaders/billboard.glsl: unlit texture * e.tint).
-- e.billboard = texture name (textures/), e.scale = size in meters, e.billboardAxis = "y" stays upright (trees, sprites).
-- Alpha-blended, no shadow. One instanced draw per texture, however many billboards.
local mats = setmetatable({}, { __index = function(t, tex)
  t[tex] = "billboard:" .. tex
  client.defineMaterial(t[tex], { shader = "billboard", tex = tex, blend = "alpha", shadow = false })
  return t[tex]
end })
local opts = {}

g.on("draw", function()
  local qs, qy = client.facing(), client.facing("y")
  for e in g.query("billboard") do
    local angle, ax, ay, az = quaternion.toangleaxis(e.billboardAxis == "y" and qy or qs)
    opts.material, opts.tint = mats[e.billboard], e.tint
    client.drawModel("billboard", e.x, e.y, e.z, e.scale, angle, ax, ay, az, opts)
  end
end)
