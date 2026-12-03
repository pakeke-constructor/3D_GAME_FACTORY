-- Minimal JSON for localization files: objects and strings only.
local json = {}

local escapes = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

-- Pretty-printed with sorted keys (stable diffs).
function json.encode(v, indent)
  indent = indent or ""
  if type(v) == "string" then return '"' .. v:gsub('[%c"\\]', function(c) return escapes[c] or ("\\u%04x"):format(c:byte()) end) .. '"' end
  local keys, parts = {}, {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do parts[#parts + 1] = indent .. "\t" .. json.encode(k) .. ": " .. json.encode(v[k], indent .. "\t") end
  return #parts == 0 and "{}" or "{\n" .. table.concat(parts, ",\n") .. "\n" .. indent .. "}"
end

local unescapes = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }

local function utf8char(c)
  if c < 0x80 then return string.char(c) end
  if c < 0x800 then return string.char(0xC0 + math.floor(c / 64), 0x80 + c % 64) end
  return string.char(0xE0 + math.floor(c / 4096), 0x80 + math.floor(c / 64) % 64, 0x80 + c % 64)
end

local function decodeAt(s, i)
  i = s:find("%S", i)
  if s:sub(i, i) == '"' then
    local parts, j = {}, i + 1
    while true do
      local q = assert(s:find('["\\]', j), "json: unterminated string")
      parts[#parts + 1] = s:sub(j, q - 1)
      if s:sub(q, q) == '"' then return table.concat(parts), q + 1 end
      local e = s:sub(q + 1, q + 1)
      if e == "u" then
        parts[#parts + 1] = utf8char(tonumber(s:sub(q + 2, q + 5), 16))
        j = q + 6
      else
        parts[#parts + 1] = unescapes[e] or e
        j = q + 2
      end
    end
  end
  assert(s:sub(i, i) == "{", "json: expected '{' or string at " .. i)
  local out = {}
  i = s:find("%S", i + 1)
  if s:sub(i, i) == "}" then return out, i + 1 end
  while true do
    local k, v
    k, i = decodeAt(s, i)
    v, i = decodeAt(s, assert(s:find(":", i, true), "json: expected ':'") + 1)
    out[k] = v
    i = s:find("%S", i)
    if s:sub(i, i) == "}" then return out, i + 1 end
    assert(s:sub(i, i) == ",", "json: expected ',' at " .. i)
    i = i + 1
  end
end

function json.decode(s) return (decodeAt(s, 1)) end

return json
