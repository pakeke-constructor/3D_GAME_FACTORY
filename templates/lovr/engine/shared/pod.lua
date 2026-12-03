-- POD <-> Lua-literal string. For restart cookies, logs and save files. Not for the network (see net).
local pod = {}

local function enc(v, out)
  local t = type(v)
  if t == "table" then
    out[#out + 1] = "{"
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(keys) do
      out[#out + 1] = type(k) == "string" and k:match("^[%a_][%w_]*$") and k or ("[" .. pod.encode(k) .. "]")
      out[#out + 1] = "="
      enc(v[k], out)
      out[#out + 1] = ","
    end
    out[#out + 1] = "}"
  elseif t == "string" then out[#out + 1] = string.format("%q", v)
  elseif t == "number" then
    out[#out + 1] = v ~= v and "0/0" or v == 1/0 and "1/0" or v == -1/0 and "-1/0" or string.format("%.17g", v)
  elseif t == "boolean" or t == "nil" then out[#out + 1] = tostring(v)
  else error("not POD: " .. t) end
end

-- Deterministic (sorted keys), so equal values give equal strings.
function pod.encode(v)
  local out = {}
  enc(v, out)
  return table.concat(out)
end

-- Inverse of encode. Runs with an empty env.
function pod.decode(s)
  local fn = assert(loadstring("return " .. s))
  return setfenv(fn, {})()
end

return pod
