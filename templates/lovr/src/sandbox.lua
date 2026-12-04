-- Sandbox scripts + live REPL (skills/sandbox.md). Required by main.lua only with --sandbox=<script> or --live.
-- A script (or live chunk) is a coroutine resumed once per frame, in an env of the helpers below over _G.
local A, WS = client.args, ".workspace/"
local FOV, TILE, REC_TILE = 1, 512, 256
local W, H = (A.resolution or "1280x720"):match("(%d+)x(%d+)")
W, H = tonumber(W), tonumber(H)
local vec3, mat4, max, abs = lovr.math.vec3, lovr.math.mat4, math.max, math.abs

local crashReport = require("engine.shared.crash")

local job                    -- {co, name, log, deadline, failed}
local frameNo, time = 0, 0   -- frames and game seconds since boot
local wall0 = os.time()      -- wall clock aligned to the second so multiplayer logs line up
repeat until os.time() ~= wall0
wall0 = os.time() - lovr.timer.getTime()

local function show(v)
  if type(v) ~= "table" then return tostring(v) end
  local t = {}
  for k, x in pairs(v) do t[#t + 1] = tostring(k) .. "=" .. (type(x) == "table" and "{..}" or tostring(x)) end
  table.sort(t)
  return "{" .. table.concat(t, " ") .. "}"
end

local function log(...)
  local t = { ... }
  for i = 1, select("#", ...) do t[i] = show(t[i]) end
  local wall = wall0 + lovr.timer.getTime()
  local line = ("[f%d %.2fs %s.%03d] %s"):format(frameNo, time, os.date("%H:%M:%S", math.floor(wall)),
    math.floor(wall % 1 * 1000), table.concat(t, " "))
  print(line)
  if job then job.log:write(line, "\n"); job.log:flush() end
end

local function fail(msg)
  log((job.failed and "(after failure) " or "") .. msg)
  job.failed = true
end

local function finish()
  log(job.failed and "exit 1" or "exit 0")
  job.log:close()
  local failed = job.failed
  job = nil
  if A.sandbox then lovr.event.quit(failed and 1 or 0) else io.open(WS .. "live.done", "w"):close() end
end

---------------------------------------------------------------- env

local api, lazy = { log = log }, {}

-- First ent this client owns (e.owner == client.peerId), or nil.
function lazy.player()
  for e in g.query("owner") do if e.owner == client.peerId then return e end end
end

local function frame() coroutine.yield() end
api.frame = frame

function api.wait(s)
  local t = time + s
  repeat frame() until time >= t
end

function api.wait_until(fn, timeout)
  local t = time + (timeout or 10)
  while not fn() do
    if time >= t then return false end
    frame()
  end
  return true
end

function api.check(cond, msg)
  if not cond then fail("CHECK FAILED: " .. tostring(msg)) end
  return cond
end

function api.set_timeout(s) job.deadline = time + s end

-- Blocks until every process of the run (--peers) reached `name`. Use each name once per run.
function api.barrier(name, timeout)
  local dir = WS .. "barriers/" .. name .. "."
  io.open(dir .. job.name, "w"):close()
  local function arrived()
    for peer in (A.peers or ""):gmatch("[^,]+") do
      local f = io.open(dir .. peer)
      if not f then return false end
      f:close()
    end
    return true
  end
  log("barrier", name, "waiting")
  assert(api.wait_until(arrived, timeout or 30), "barrier " .. name .. " timed out")
  log("barrier", name, "passed")
end

-- Runs Lua on the server state (expression or statements); returns its values (non-POD ones as strings).
function api.server_eval(code)
  client.devLua(code)
  assert(api.wait_until(function() return client.devResult end), "server_eval: no reply")
  local r = client.devResult
  if not r[1] then error("server_eval: " .. tostring(r[2]), 2) end
  return unpack(r, 2, r.n)
end

---------------------------------------------------------------- views

local game -- the game look, saved while inspecting
-- "inspect": flat grey background, bright white light (geometry reads in any scene). "game": the real look.
function api.set_view(v)
  local s = client.scene
  if v == "inspect" and not game then
    game = { s.ambient, s.sunColor, { lovr.graphics.getBackgroundColor() } }
    s.ambient, s.sunColor = { .55, .55, .55 }, { .6, .6, .6 }
    lovr.graphics.setBackgroundColor(.5, .5, .5)
  elseif v == "game" and game then
    s.ambient, s.sunColor = game[1], game[2]
    lovr.graphics.setBackgroundColor(game[3])
    game = nil
  end
end

---------------------------------------------------------------- images

local targets = {} -- [w * 65536 + h] = {tex, pass}, reused
local function target(w, h)
  local t = targets[w * 65536 + h]
  if not t then
    local tex = lovr.graphics.newTexture(w, h, { mipmaps = false, usage = { "render", "sample", "transfer" } })
    t = { tex = tex, pass = lovr.graphics.newPass(tex) }
    targets[w * 65536 + h] = t
  end
  t.pass:reset()
  return t
end

local function save(img, path)
  local f = assert(io.open(path, "wb"))
  f:write(img:encode():getString())
  f:close()
  log("saved", path)
end

-- Camera fit (Duck Duck Nuke _frame_camera): every corner of box {minx, maxx, miny, maxy, minz, maxz} fits the fov
-- with 10% margin. dir points from the subject toward the camera. Returns position {x, y, z}, center, near.
local function fit(b, dir, aspect)
  local d = vec3(dir[1], dir[2], dir[3]):normalize()
  if abs(d.y) > .999 then d = vec3(d.x, d.y, d.z + d.y * .01):normalize() end -- straight up/down: -Z stays image-up
  local c = vec3(b[1] + b[2], b[3] + b[4], b[5] + b[6]) * .5
  local x = vec3(0, 1, 0):cross(d):normalize()
  local y = d:cross(x)
  local tv = math.tan(FOV / 2)
  local th = tv * aspect
  local dist, close = 0, -math.huge
  for i = 0, 7 do
    local o = vec3(i % 2 < 1 and b[1] or b[2], i % 4 < 2 and b[3] or b[4], i < 4 and b[5] or b[6]) - c
    local p = o:dot(d)
    close = max(close, p)
    dist = max(dist, p + abs(o:dot(x)) * 1.1 / th, p + abs(o:dot(y)) * 1.1 / tv)
  end
  dist = dist + max(vec3(b[2] - b[1], b[4] - b[3], b[6] - b[5]):length() * .05, .01)
  return { (d * dist + c):unpack() }, { c:unpack() }, max((dist - close) * .5, .001)
end

-- The live world from `from` toward `to` through client.renderFrame (HUD and post included) -> Image.
local function world(w, h, from, to, near)
  local cam = client.camera
  local p, t, n, f = cam.position, cam.target, cam.near, cam.fov
  cam.position, cam.target, cam.near, cam.fov = { from[1], from[2], from[3] }, { to[1], to[2], to[3] }, near or n, FOV
  local s = target(w, h)
  client.renderFrame(s.pass)
  cam.position, cam.target, cam.near, cam.fov = p, t, n, f
  return s.tex:getPixels()
end

-- Isolated: only the model (its own colours/textures), inspect lighting, labelled -> Image.
local inspect = lovr.graphics.newShader("unlit", [[
vec4 lovrmain() {
  float d = max(dot(normalize(Normal), normalize(vec3(.4, 1., .3))), 0.);
  return vec4(DefaultColor.rgb * (.45 + .55 * d), DefaultColor.a);
}]])
local function isolated(name, dir, label)
  local model = client.model(name)
  local from, to, near = fit({ model:getBoundingBox() }, dir, 1)
  local s = target(TILE, TILE)
  local p = s.pass
  p:setClear(.5, .5, .5, 1)
  p:setViewPose(1, mat4():target(vec3(unpack(from)), vec3(unpack(to))))
  p:setProjection(1, mat4():perspective(FOV, 1, near, 0))
  p:setShader(inspect)
  p:draw(model)
  p:setShader()
  p:setViewPose(1, mat4())
  p:setProjection(1, mat4():orthographic(0, TILE, TILE, 0, -1, 1))
  p:setDepthTest()
  p:text(label, 8, TILE - 8, 0, 24, 0, 0, 1, 0, 0, "left", "top")
  lovr.graphics.submit(p)
  return s.tex:getPixels()
end

local function grow(b, x, y, z)
  b[1], b[2], b[3], b[4], b[5], b[6] = math.min(b[1], x), max(b[2], x), math.min(b[3], y), max(b[4], y),
    math.min(b[5], z), max(b[6], z)
end

-- World AABB of an ent (its model's box through its transform) or a point {x, y, z}, merged into b.
local function bound(b, t)
  if not t.id then return grow(b, t[1], t[2], t[3]) end
  local x0, x1, y0, y1, z0, z1 = 0, 0, 0, 0, 0, 0
  if t.model then x0, x1, y0, y1, z0, z1 = client.model(t.model):getBoundingBox() end
  local m = mat4():translate(t.x, t.y, t.z):rotate(t.yaw or 0, 0, 1, 0):rotate(t.pitch or 0, 1, 0, 0)
    :rotate(t.roll or 0, 0, 0, -1):scale(t.scale or 1)
  for i = 0, 7 do
    grow(b, m:mul(vec3(i % 2 < 1 and x0 or x1, i % 4 < 2 and y0 or y1, i < 4 and z0 or z1)):unpack())
  end
end

local function fitBox(targets)
  local b = { math.huge, -math.huge, math.huge, -math.huge, math.huge, -math.huge }
  for _, t in ipairs(targets) do bound(b, t) end
  local m = max(vec3(b[2] - b[1], b[4] - b[3], b[6] - b[5]):length() * .1, .5)
  return { b[1] - m, b[2] + m, b[3] - m, b[4] + m, b[5] - m, b[6] + m }
end

local SECTIONS = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 }, { 1, 1, 1 } }
local LABELS = { "+X", "+Y", "+Z", "+X +Y +Z" }
-- Preferred model check: 2x2 sheet of the isolated model from +X, +Y, +Z and the (1,1,1) diagonal.
function api.screenshot_sectional(model, path)
  local sheet = lovr.data.newImage(2 * TILE, 2 * TILE)
  for i, d in ipairs(SECTIONS) do sheet:paste(isolated(model, d, LABELS[i]), (i - 1) % 2 * TILE, i > 2 and TILE or 0) end
  save(sheet, path)
end

function api.screenshot_object(model, path, dir)
  save(isolated(model, dir, model), path)
end

-- Live world framing every target: ents and points {x, y, z}, e.g. {gun, hitPos}. dir default {1, .6, 1}.
function api.screenshot_fit(path, targets, dir)
  local from, to, near = fit(fitBox(targets), dir or { 1, .6, 1 }, W / H)
  save(world(W, H, from, to, near), path)
end

function api.screenshot(path, from, to) save(world(W, H, from, to), path) end

-- From the ent's eyes (1.6 m up, facing its yaw), or from behind and above.
function api.screenshot_player(path, p, thirdPerson)
  local fx, fz = -math.sin(p.yaw or 0), -math.cos(p.yaw or 0)
  local eye = { p.x, p.y + 1.6, p.z }
  if thirdPerson then
    api.screenshot(path, { eye[1] - fx * 4, eye[2] + 1.5, eye[3] - fz * 4 }, eye)
  else
    api.screenshot(path, eye, { eye[1] + fx, eye[2], eye[3] + fz })
  end
end

-- 16 frames, dt apart, as a 4x4 contact sheet. boxOf() -> box, re-evaluated per frame.
local function record(path, dt, boxOf, dir)
  local sheet = lovr.data.newImage(4 * REC_TILE, 4 * REC_TILE)
  for i = 0, 15 do
    local from, to, near = fit(boxOf(), dir, 1)
    sheet:paste(world(REC_TILE, REC_TILE, from, to, near), i % 4 * REC_TILE, math.floor(i / 4) * REC_TILE)
    if i < 15 then api.wait(dt) end
  end
  save(sheet, path)
end

function api.record_entity(path, dt, e, dir) record(path, dt, function() return fitBox({ e }) end, dir) end
function api.record_region(path, dt, box, dir) record(path, dt, function() return box end, dir) end

---------------------------------------------------------------- run

local function start(path, name)
  local fn, err = loadfile(path)
  job = { name = name, log = assert(io.open(WS .. name .. ".log", "w")), deadline = time + 60 }
  if not fn then
    fail("ERROR: " .. err)
    return finish()
  end
  setfenv(fn, setmetatable({}, { __index = function(_, k)
    if lazy[k] then return lazy[k]() end
    local v = api[k]
    if v == nil then return _G[k] end
    return v
  end }))
  job.co = coroutine.create(function()
    local ok, report = xpcall(fn, crashReport)
    if not ok then error(report, 0) end
  end)
end

if A.sandbox then
  start(A.sandbox, A.sandbox:match("([^/\\]+)%.lua$"))
  -- Any engine error (main or server thread) fails the run with a nonzero exit code instead of the error screen.
  function lovr.errhand(msg)
    if job then fail("ENGINE ERROR: " .. crashReport(msg, 4)); finish() end
    return function() return 1 end
  end
  function lovr.threaderror(_, msg)
    if job then fail("SERVER ERROR: " .. msg); finish() end
  end
end

-- Fixed dt 1/60, paced to 60 fps: repeatable runs whose game time keeps up with the server's real-time ticks.
local DT, nextFrame, update = 1 / 60, 0, lovr.update
function lovr.update()
  local now = lovr.timer.getTime()
  nextFrame = max(now, nextFrame + DT)
  lovr.timer.sleep(nextFrame - now)
  update(DT)
end

local nextPoll = 0
g.on("update", function(dt)
  frameNo, time = frameNo + 1, time + dt
  if A.live and not job and time >= nextPoll then -- run.py --live drops .workspace/live.lua
    nextPoll = time + .25
    local f = io.open(WS .. "live.lua")
    if f then
      f:close()
      start(WS .. "live.lua", "live")
      os.remove(WS .. "live.lua")
    end
  end
  if not job then return end
  if time > job.deadline then
    fail("TIMEOUT (set_timeout)")
    return finish()
  end
  local ok, err = coroutine.resume(job.co)
  if not ok then fail("ERROR: " .. err) end
  if not ok or coroutine.status(job.co) == "dead" then finish() end
end)
