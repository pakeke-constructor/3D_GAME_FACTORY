-- Bench mode (`lovr . --bench[=frames]`, default 300): fixed dt, seeded RNG, then one line per submitted pass + a
-- total, checked against src/bench.lua budgets; over budget exits 1. Required by main.lua only in bench mode. skills/render.md.
local FRAMES, WARMUP, DT = tonumber(client.args.bench) or 300, 30, 1 / 60
local budget = require("bench")
local cpu, gpu, passGpu = {}, {}, {} -- ms: per measured frame (CPU update..submit, GPU all passes), per pass total
local frame, t0 = 0, 0

lovr.math.setRandomSeed(1)
math.randomseed(1)
lovr.graphics.setTimingEnabled(true)

local update = lovr.update
function lovr.update()
  t0 = lovr.timer.getTime()
  update(DT)
end

local function pct(t, q)
  table.sort(t)
  return t[math.ceil(#t * q)]
end

-- passes = renderFrame's return: shadow, scene, post effects but the last, output
local function report(passes)
  local total = 0
  for k, p in ipairs(passes) do
    local s = p:getStats()
    local name = k == 1 and "shadow" or k == 2 and "scene" or k == #passes and "output" or "post" .. (k - 2)
    print(("bench %-7s draws=%d culled=%d cpuMem=%dKB gpu=%.3fms"):format(name, s.draws, s.drawsCulled,
      s.cpuMemoryUsed / 1024, passGpu[k] / FRAMES))
    total = total + s.draws
  end
  local gs = lovr.graphics.getStats()
  local vram = (gs.bufferMemory + gs.textureMemory) / 2 ^ 20
  local cpu99 = pct(cpu, .99)
  print(("bench total   draws=%d/%d vram=%.1f/%dMB cpu p50=%.2f p99=%.2fms gpu p50=%.2f p99=%.2fms"):format(
    total, budget.draws, vram, budget.vramMB, pct(cpu, .5), cpu99, pct(gpu, .5), pct(gpu, .99)))
  local over = total > budget.draws or vram > budget.vramMB or (budget.frameMs and cpu99 > budget.frameMs)
  print(over and "bench OVER BUDGET" or "bench ok")
  lovr.event.quit(over and 1 or 0)
end

local draw = lovr.draw
function lovr.draw(pass)
  local passes = draw(pass)
  frame = frame + 1
  if frame <= WARMUP then return passes end
  local i, ms = frame - WARMUP, 0
  for k, p in ipairs(passes) do
    local t = p:getStats().gpuTime * 1000
    passGpu[k], ms = (passGpu[k] or 0) + t, ms + t
  end
  cpu[i], gpu[i] = (lovr.timer.getTime() - t0) * 1000, ms
  if i == FRAMES then report(passes) end
  return passes
end
