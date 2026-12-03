-- Name-referenced, lazy, idempotent assets. Name = file basename, unique per folder tree (duplicates error at startup).
-- assets/models/ (.glb .gltf .obj), assets/textures/ (any image), assets/shaders/<name>.glsl (+ optional
-- <name>.vert.glsl), assets/post/<name>.glsl. Folders are walked recursively at startup.

local function index(dir, exts, out)
  out = out or {}
  for _, item in ipairs(lovr.filesystem.getDirectoryItems(dir)) do
    local path = dir .. "/" .. item
    local name, ext = item:match("^(.+)%.(%w+)$")
    if lovr.filesystem.isDirectory(path) then index(path, exts, out)
    elseif name and (not exts or exts[ext:lower()]) then
      assert(not out[name], ("Duplicate asset name '%s': %s and %s"):format(name, out[name], path))
      out[name] = path
    end
  end
  return out
end

local modelPaths = index("assets/models", { glb = true, gltf = true, obj = true })
local texturePaths = index("assets/textures")
local shaderPaths = index("assets/shaders", { glsl = true }) -- "<name>.vert" keys are vertex stages
local postPaths = index("assets/post", { glsl = true })

-- Memoizes load(name). Errors from load blame the caller of the returned function.
local function cache(load)
  local loaded = {}
  return function(name)
    local v = loaded[name]
    if not v then v = load(name); loaded[name] = v end
    return v
  end
end

-- True if a model with this name exists (soft check for uncertain names).
function client.isModel(name) return modelPaths[name] ~= nil end

-- LOVR Model by name, loaded on first use. Unknown names error.
client.model = cache(function(name)
  return lovr.graphics.newModel(modelPaths[name] or error("Unknown model: " .. tostring(name), 3))
end)

-- Texture by name, loaded on first use. Unknown names error.
client.texture = cache(function(name)
  return lovr.graphics.newTexture(texturePaths[name] or error("Unknown texture: " .. tostring(name), 3))
end)

-- Material shader by name: fragment <name>.glsl, vertex <name>.vert.glsl or default.vert.glsl.
client.shader = cache(function(name)
  local frag = shaderPaths[name] or error("Unknown shader: " .. tostring(name), 3)
  local s = lovr.graphics.newShader(shaderPaths[name .. ".vert"] or shaderPaths["default.vert"], frag)
  assert(s:hasVariable("Instances"), "shader '" .. name .. "': missing #include \"assets/shaders/lib/instance.glsl\"")
  return s
end)

-- Post effect shader by name (fullscreen fill + assets/post/<name>.glsl).
client.postShader = cache(function(name)
  return lovr.graphics.newShader("fill", postPaths[name] or error("Unknown post effect: " .. tostring(name), 3))
end)
