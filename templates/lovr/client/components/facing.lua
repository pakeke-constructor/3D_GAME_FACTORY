-- The ONE camera-facing helper (billboards, world text, bars), from client.camera. Returns a quaternion whose +Z points
-- back at the camera; axis "y" = rotated about +Y only, so it stays upright (trees, sprites that shouldn't tilt).
-- Reused tables (no garbage): rewritten by the next call with the same axis, so never keep one across frames.
local sphere, upright = quaternion(), quaternion()

function client.facing(axis)
  local p, t = client.camera.position, client.camera.target
  local dx, dy, dz = t[1] - p[1], t[2] - p[2], t[3] - p[3]
  local yaw, pitch = math.atan2(-dx, -dz) / 2, axis == "y" and 0 or math.atan2(dy, math.sqrt(dx * dx + dz * dz)) / 2
  local q = axis == "y" and upright or sphere -- yaw about +Y, then pitch about +X
  local cy, sy, cp, sp = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch)
  q.x, q.y, q.z, q.w = cy * sp, sy * cp, -sy * sp, cy * cp
  return q
end
