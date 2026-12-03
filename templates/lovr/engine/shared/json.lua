-- Minimal JSON for tool files (localization). Objects, arrays, strings, numbers, bools. null decodes to nil.
local json = {}

local escapes = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

-- Pretty-printed with sorted keys (stable diffs). Tables with t[1] ~= nil are arrays.
function json.encode(v, indent)
  indent = indent or ""
  local t = type(v)
  if t == "string" then return '"' .. v:gsub('[%c"\\]', function(c) return escapes[c] or ("\\u%04x"):format(c:byte()) end) .. '"' end
  if t ~= "table" then return tostring(v) end
  local inner, parts = indent .. "\t", {}
  if v[1] ~= nil then
    for _, x in ipairs(v) do parts[#parts + 1] = inner .. json.encode(x, inner) end
    return #parts == 0 and "[]" or "[\n" .. table.concat(parts, ",\n") .. "\n" .. indent .. "]"
  end
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do parts[#parts + 1] = inner .. json.encode(k) .. ": " .. json.encode(v[k], inner) end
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
  local c = s:sub(i, i)
  if c == "{" or c == "[" then
    local out, close = {}, c == "{" and "}" or "]"
    i = s:find("%S", i + 1)
    if s:sub(i, i) == close then return out, i + 1 end
    while true do
      local k, v
      if close == "}" then
        k, i = decodeAt(s, i)
        i = assert(s:find(":", i, true), "json: expected ':'") + 1
      end
      v, i = decodeAt(s, i)
      if k ~= nil then out[k] = v else out[#out + 1] = v end
      i = s:find("%S", i)
      c = s:sub(i, i)
      if c == close then return out, i + 1 end
      assert(c == ",", "json: expected ',' at " .. i)
      i = i + 1
    end
  elseif c == '"' then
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
  if s:sub(i, i + 3) == "true" then return true, i + 4 end
  if s:sub(i, i + 4) == "false" then return false, i + 5 end
  if s:sub(i, i + 3) == "null" then return nil, i + 4 end
  local num = assert(s:match("^-?[%d.eE+-]+", i), "json: unexpected '" .. c .. "' at " .. i)
  return tonumber(num), i + #num
end

function json.decode(s) return (decodeAt(s, 1)) end

return json
