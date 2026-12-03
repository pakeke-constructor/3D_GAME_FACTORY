--[[ Localization, gettext-style: the English text IS the key. No ID tables. Global `loc`, loaded on both sides.

Rules:
- Call loc / loc.interp / loc.keyword at MODULE TOP LEVEL (as locals), in content/, shared/ or client/.
  Registering a new string after boot errors, so `lovr . --loc-dump` is guaranteed to see every string.
- The server never translates: it sends English source text + vars, each client translates at draw (loc.tr).
  So server/ can't register strings (errors); text the server sends is defined in content/ or shared/.
- Text is translated at load time. Changing language = loc.setLocale(code) + client.restart().

  local GREETING = loc("Hello!")                               -- string
  local FIRE = loc("Fire", nil, {context = "Verb: shoot a gun"}) -- same text, different meaning -> use context
  local SOLDIERS = loc.interp("You have %{n} soldiers (%{pct:.1f}%)") -- SOLDIERS({n = 5, pct = 12.5}); tostring works
  local PULSE = loc.keyword("pulse", "An action that triggers a reactor module once") -- glossary term
  loc.tr(e.label, {n = 3})                                     -- lookup-only, for replicated English text

`%{name}` or `%{name:.2f}` (string.format spec) interpolate; `%%{x}` escapes to a literal `%{x}`.
Files: localization/strings.json (dump: {keywords = {text: description}, strings = {key: {text, context}}}),
localization/<locale>.json ({keywords = {text: tr}, strings = {key: tr}}). Missing entries -> English + one warning.
]]
local json = require("engine.shared.json")

local entries, keywords = {}, {} -- registered: [key] = {text=, context=}, [keyword] = description
local strings, keywordTr, warned = {}, {}, {}
local locked = false

---@class loc
loc = {}

-- Current locale code ("en", "fr", "zh_CN", ...). Always "en" on the server. Fixed for the whole process.
-- Source: --locale=xx launch arg, else the saved setting, else "en".
loc.locale = client and (client.args.locale or (lovr.filesystem.read("locale") or ""):match("%S+")) or "en"

if loc.locale ~= "en" then
  local data = lovr.filesystem.read("localization/" .. loc.locale .. ".json")
  if data then
    data = json.decode(data)
    strings, keywordTr = data.strings or strings, data.keywords or keywordTr
  else
    print("loc: no localization/" .. loc.locale .. ".json, using English")
  end
end

local function key(text, meta)
  return meta and meta.context and text .. "\t" .. meta.context or text
end

local function late(k, level)
  error(("loc: %q registered after boot. Call loc/interp/keyword at module top level in content/, shared/ or client/ "
    .. "(the server never translates)"):format(k), level)
end

local function register(text, meta)
  local k = key(text, meta)
  if not entries[k] then
    if locked then late(k, 4) end -- (level 4: the caller of loc / loc.interp)
    entries[k] = { text = text, context = meta and meta.context }
  end
  return k
end

local function translate(k, text)
  local tr = strings[k]
  if tr then return tr end
  if loc.locale ~= "en" and not warned[k] then
    warned[k] = true
    print(("loc: missing '%s' translation for %q"):format(loc.locale, k))
  end
  return text
end

local function interpolate(text, vars, defaults)
  if not text:find("%{", 1, true) then return text end
  return (text:gsub("(%%+){([^}]*)}", function(pct, body)
    local keep = ("%"):rep(math.floor(#pct / 2))
    if #pct % 2 == 0 then return keep .. "{" .. body .. "}" end
    local name, fmt = body:match("^([^:]*):?(.*)$")
    local v = vars and vars[name]
    if v == nil and defaults then v = defaults[name] end
    if v == nil then return keep .. "%{" .. body .. "}" end
    return keep .. (fmt == "" and tostring(v) or ("%" .. fmt):format(v))
  end))
end

local Interp = {}
Interp.__index = Interp
function Interp:__call(vars) return interpolate(self.text, vars, self.vars) end
function Interp:__tostring() return interpolate(self.text, nil, self.vars) end

-- loc.interp(text, vars?, meta?) -> interpolator. Call it with vars at runtime: `I({n = 5})`. tostring(I) also works.
function loc.interp(text, vars, meta)
  return setmetatable({ text = translate(register(text, meta), text), vars = vars }, Interp)
end

-- loc.keyword(text, description) -> translated keyword. A game term translated first, as a glossary, so every string
-- uses the same word. Declaring the same term twice merges the descriptions.
function loc.keyword(text, description)
  assert(text ~= "" and description and description ~= "", "loc.keyword needs text and a description")
  local d = keywords[text]
  if not (d and d:find(description, 1, true)) then
    if locked then late(text, 3) end
    keywords[text] = d and d .. " / " .. description or description
  end
  return keywordTr[text] or translate(text, text)
end

-- Lookup-only translation of an already-registered string (eg replicated English text). Never registers or errors.
function loc.tr(text, vars, meta)
  return interpolate(translate(key(text, meta), text), vars)
end

-- Saves the locale for the next game; takes effect on client.restart().
function loc.setLocale(code)
  lovr.filesystem.write("locale", code)
end

-- Called by the engine boot once every module is required. New strings after this error.
function loc.lock() locked = true end

-- Writes localization/strings.json into the project source (for tools/localization/localize.py).
function loc.writeDump()
  local path = lovr.filesystem.getSource() .. "/localization/strings.json"
  local f = assert(io.open(path, "w"))
  f:write(json.encode({ keywords = keywords, strings = entries }), "\n")
  f:close()
  local n = 0
  for _ in pairs(entries) do n = n + 1 end
  print(("loc: wrote %s (%d strings)"):format(path, n))
end

setmetatable(loc, { __call = function(_, text, vars, meta) return interpolate(translate(register(text, meta), text), vars) end })

return loc
