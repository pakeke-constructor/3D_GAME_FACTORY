-- Pods: thousands of tiny client-only things with logic (gibs, sparks, popups, homing pickups). Not ents: no ids,
-- no table per pod, no GC. One array per field per type, swap-with-last removal. Docs: DRAW.md (Pods).
local pods = g.registry("pod")

-- def: maxCount (500; spawn returns nil at the cap), life (seconds, default forever), gravity (units/s^2 down),
-- scale (1), update(p, dt) after the engine moves p, draw(p, pass) else model + material/tint/params at the pod.
-- p is a reused cursor (x y z vx vy vz rot scale life data), written back after update: never hold it.
-- p.life = seconds left; set it to 0 to remove the pod.
function client.definePod(name, def)
  pods.add(name, { def = def, n = 0, max = def.maxCount or 500, p = {},
    x = {}, y = {}, z = {}, vx = {}, vy = {}, vz = {}, rot = {}, scale = {}, life = {}, data = {} })
end

local function load(P, i)
  local p = P.p
  p.x, p.y, p.z, p.vx, p.vy, p.vz, p.rot, p.scale, p.life, p.data =
    P.x[i], P.y[i], P.z[i], P.vx[i], P.vy[i], P.vz[i], P.rot[i], P.scale[i], P.life[i], P.data[i]
  return p
end

local function set(P, i, x, y, z, vx, vy, vz, rot, scale, life, data)
  P.x[i], P.y[i], P.z[i], P.vx[i], P.vy[i], P.vz[i], P.rot[i], P.scale[i], P.life[i], P.data[i] =
    x, y, z, vx, vy, vz, rot, scale, life, data
end

-- Returns the pod's index (valid until the next update), or nil if the type is at maxCount.
function client.spawnPod(name, x, y, z, vx, vy, vz, data)
  local P = pods.get(name)
  if P.n >= P.max then return nil end
  P.n = P.n + 1
  set(P, P.n, x, y, z, vx or 0, vy or 0, vz or 0, 0, P.def.scale or 1, P.def.life or math.huge, data)
  return P.n
end

g.on("update", function(dt)
  for k = 1, #pods.list do
    local P, i = pods.list[k], 1
    local def = P.def
    local fall = (def.gravity or 0) * dt
    while i <= P.n do
      P.vy[i], P.life[i] = P.vy[i] - fall, P.life[i] - dt
      P.x[i], P.y[i], P.z[i] = P.x[i] + P.vx[i] * dt, P.y[i] + P.vy[i] * dt, P.z[i] + P.vz[i] * dt
      if def.update then
        local p = load(P, i)
        def.update(p, dt)
        set(P, i, p.x, p.y, p.z, p.vx, p.vy, p.vz, p.rot, p.scale, p.life, p.data)
      end
      if P.life[i] > 0 then
        i = i + 1
      else -- swap with last; the moved pod is processed next at i
        local n = P.n
        set(P, i, P.x[n], P.y[n], P.z[n], P.vx[n], P.vy[n], P.vz[n], P.rot[n], P.scale[n], P.life[n], P.data[n])
        P.data[n], P.n = nil, n - 1
      end
    end
  end
end)

-- Records before client.renderFrame uploads the buckets (boot.lua requires this module before draw.lua).
g.on("draw", function(pass)
  for k = 1, #pods.list do
    local P = pods.list[k]
    local def = P.def
    for i = 1, P.n do
      if def.draw then def.draw(load(P, i), pass)
      else client.drawModel(def.model, P.x[i], P.y[i], P.z[i], P.scale[i], P.rot[i], 0, 1, 0, def) end
    end
  end
end)
