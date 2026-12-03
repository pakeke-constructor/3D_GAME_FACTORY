-- Name-referenced, lazy, idempotent assets. Name = file basename, unique per folder tree (duplicates error at startup).
-- models/ (.glb .gltf .obj), textures/ (any image), shaders/<name>.glsl (+ optional <name>.vert.glsl).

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

local modelPaths = index("models", { glb = true, gltf = true, obj = true })
local texturePaths = index("textures")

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

-- Shader by name: fragment shaders/<name>.glsl, vertex shaders/<name>.vert.glsl or shaders/default.vert.glsl.
client.shader = cache(function(name)
  local frag, vert = "shaders/" .. name .. ".glsl", "shaders/" .. name .. ".vert.glsl"
  if not lovr.filesystem.isFile(frag) then error("Unknown shader: " .. name .. " (no " .. frag .. ")", 3) end
  local s = lovr.graphics.newShader(lovr.filesystem.isFile(vert) and vert or "shaders/default.vert.glsl", frag)
  assert(s:hasVariable("Instances"), "shader '" .. name .. "': missing #include \"shaders/lib/instance.glsl\"")
  return s
end)
