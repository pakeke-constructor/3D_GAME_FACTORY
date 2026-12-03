-- Engine smoke test (uses the example cube): server thread, replication, components, text, pods, restart round-trip.
-- python tools/sandbox/run.py tools/sandbox/smoke.lua --headless. Asserts only: a restart would drop soft failures.
set_timeout(30)
local second = client.args.smoke == 2

assert(wait_until(function() return client.peerId end, 5), "never connected")
assert(server_eval("return 1 + 1") == 2, "server_eval")
assert(wait_until(function() return g.get(1000) end, 2), "world cube not replicated")
if second then
  local n = 0
  for _ in pairs(g.ents) do n = n + 1 end
  assert(n == 1, "state leaked across restart: " .. n .. " ents")
end

local id = server_eval("return server.spawn('cube', {x = 2, y = 0.5, nametag = 'Bob', health = 3, maxHealth = 10, "
  .. "text = 'hello', textOffset = {0, 1.5, 0}})")
assert(wait_until(function() return g.get(id) end, 2), "spawned cube not replicated")
local yaw = g.get(id).yaw
wait(0.3)
assert(g.get(id).yaw ~= yaw, "yaw not replicating")
server_eval(("g.get(%d).tint = '#ff0000'"):format(id))
assert(wait_until(function() return g.get(id).tint == "#ff0000" end, 2), "field change not replicated")
server_eval(("g.get(%d).tint = nil"):format(id))
assert(wait_until(function() return g.get(id).tint == nil end, 2), "field removal not replicated")
server_eval(("server.kill(%d)"):format(id))
assert(wait_until(function() return g.get(id) == nil end, 2), "kill not replicated")
id = server_eval("return server.spawn('cube', {x = 2, y = 0.5, nametag = 'Bob', health = 3, maxHealth = 10})")

local live = 0
client.definePod("smoke", { model = "cube", scale = 0.1, gravity = 9.8, life = 0.5, maxCount = 50,
  update = function() live = live + 1 end })
for i = 1, 50 do client.spawnPod("smoke", i * 0.06 - 1.5, 2, 0, 0, 3, 0) end
assert(client.spawnPod("smoke", 0, 0, 0) == nil, "pod cap")
live = 0; frame()
assert(live == 50, "pods alive: " .. live)
wait(0.6); live = 0; frame()
assert(live == 0, "pods not expired: " .. live)
for i = 1, 30 do client.spawnPod("smoke", i * 0.1 - 1.5, 2, 1, 0, 3, 0) end

g.on("drawHud", function(pass)
  client.drawText(pass, "{c r=1 g=.2 b=.2}smoke{/c} {wavy}hud{/wavy}", 20, 20, 0, { scale = 24, align = "left", valign = "top" })
end)
client.popup(2, 1.5, 0, "+3")
wait_until(function() return g.get(id) end, 2)
screenshot_fit(".workspace/smoke" .. (second and 2 or 1) .. ".png", { g.get(1000), g.get(id) })

if not second then
  client.restart({ smoke = 2 }) -- the script starts over in the fresh game
  wait(10)
  error("restart did not happen")
end
log("smoke ok")
