-- Example system: replace it. Server-only; spawns the world when the game loads.
g.on("load", function() server.spawn("cube", { x = 0, y = 0.5, z = 0 }) end)
