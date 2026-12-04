-- Example type: replace it. One file per ent type, loaded on both sides; hooks run on their own side only.
g.defineEntType("cube", {
  model = "cube", yaw = 0,                       -- POD defaults, copied onto each new cube
  update = function(e, dt) e.yaw = e.yaw + dt end, -- server; the change replicates to clients by itself
})
