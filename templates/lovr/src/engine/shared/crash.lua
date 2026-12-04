-- Text version of LOVR's error screen (message, stack, source, variables), so agents see what a human would.
-- report(msg, level = 1): level counts like debug.traceback (1 = the caller). Needs the live stack, so call it from
-- an xpcall handler or lovr.errhand: xpcall(fn, report) reports from the function that errored.
local MAX_STR, MAX_KEYS, CONTEXT = 200, 8, 3

local function fmt(v, nested)
  local t = type(v)
  if t == "string" then
    if #v > MAX_STR then v = v:sub(1, MAX_STR) .. "..." end
    return ("'%s'"):format(v:gsub("\n", "\\n"))
  elseif t == "function" then
    return "function"
  elseif t ~= "table" then
    return tostring(v)
  elseif nested then
    return "{..}"
  end
  local parts, n = {}, 0
  for k, x in pairs(v) do
    n = n + 1
    if n <= MAX_KEYS then parts[n] = tostring(k) .. "=" .. fmt(x, true) end
  end
  table.sort(parts)
  if n > MAX_KEYS then parts[#parts + 1] = ("...(%d keys)"):format(n) end
  return "{" .. table.concat(parts, " ") .. "}"
end

-- Names C functions the way the screen does: lovr.graphics.newShader, Pass:send.
local function cName(fn)
  for mod, t in pairs(lovr) do
    if type(t) == "table" then
      for name, f in pairs(t) do if f == fn then return ("lovr.%s.%s"):format(mod, name) end end
    end
  end
  for obj, methods in pairs(debug.getregistry()) do
    if type(obj) == "string" and obj:match("^%u") and type(methods) == "table" then
      for name, f in pairs(methods) do if f == fn then return obj .. ":" .. name end end
    end
  end
end

local function readLines(path)
  local s = lovr.filesystem.read(path)
  if not s then
    local f = io.open(path)
    s = f and f:read("*a")
    if f then f:close() end
  end
  local lines = {}
  for line in (s or ""):gmatch("([^\n]*)\n?") do lines[#lines + 1] = line end
  return lines
end

return function(msg, level)
  msg, level = tostring(msg), level or 1
  local out, frames = { msg, "", "Stack:" }, {}
  for l = level + 1, level + 50 do
    local f = debug.getinfo(l, "Snlf")
    if not f then break end
    if f.short_src == "boot.lua" or f.name == "xpcall" then break end -- LOVR's run loop / our harness
    f.level = l
    f.where = f.currentline > 0 and f.short_src .. ":" .. f.currentline or f.short_src
    f.label = (f.what == "C" and cName(f.func)) or f.name or (f.what == "main" and "main chunk") or "<anonymous>"
    frames[#frames + 1] = f
    out[#out + 1] = "  " .. f.label .. "  " .. f.where
  end
  for _, f in ipairs(frames) do
    if f.what ~= "C" then
      out[#out + 1] = ""
      out[#out + 1] = ("[%s] %s"):format(f.label, f.where)
      local path = f.source:match("^@(.+)") or f.source:match("^[%w_/]+%.lua$") -- thread code: no @
      if path and f.currentline > 0 then
        local lines = readLines(path)
        for i = math.max(1, f.currentline - CONTEXT), math.min(#lines, f.currentline + CONTEXT) do
          out[#out + 1] = ("%s%5d  %s"):format(i == f.currentline and ">" or " ", i, lines[i])
        end
      end
      for j = 1, 200 do
        local name, v = debug.getlocal(f.level, j)
        if not name then break end
        if name:sub(1, 1) ~= "(" then out[#out + 1] = "  local " .. name .. " = " .. fmt(v) end
      end
      for j = 1, 200 do
        local name, v = debug.getupvalue(f.func, j)
        if not name then break end
        out[#out + 1] = "  upvalue " .. name .. " = " .. fmt(v)
      end
    end
  end
  return table.concat(out, "\n")
end
