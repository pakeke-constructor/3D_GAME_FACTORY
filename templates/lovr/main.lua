-- Only forwards LOVR callbacks into events (see src/events.lua). Game code never goes here. All other Lua is in src/.
lovr.filesystem.setRequirePath("src/?.lua")
require("engine.client.boot")

function lovr.load() g.call("load", client.args) end
function lovr.update(dt) g.call("update", dt); g.flush() end
function lovr.draw(pass) return client.renderFrame(pass) end
function lovr.keypressed(...) g.call("keypressed", ...) end
function lovr.keyreleased(...) g.call("keyreleased", ...) end
function lovr.mousepressed(...) g.call("mousepressed", ...) end
function lovr.mousereleased(...) g.call("mousereleased", ...) end
function lovr.mousemoved(...) g.call("mousemoved", ...) end
function lovr.wheelmoved(...) g.call("wheelmoved", ...) end
function lovr.textinput(...) g.call("textinput", ...) end
function lovr.resize(...) g.call("resize", ...) end
if client.args.bench then require("engine.client.bench") end
if client.args.sandbox or client.args.live then require("sandbox") end
