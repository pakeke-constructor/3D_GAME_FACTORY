-- Name-referenced, lazy, idempotent assets. Name = file basename, unique per folder tree (duplicates error at startup).
-- models/ (.glb .gltf .obj), textures/ (.png .jpg .ktx2 ...), shaders/<name>.glsl (+ optional <name>.vert.glsl).

local function index(dir, pattern, out)
  out = out or {}
  local fs = lovr.filesystem
  for _, item in ipairs(fs.getDirectoryItems(dir)) do
    local path = dir .. "/" .. item
    if fs.isDirectory(path) then index(path, pattern, out)
    else
      local name = item:match(pattern)
      if name then
        assert(not out[name], "Duplicate asset name '" .. name .. "': " .. tostring(out[name]) .. " and " .. path)
        out[name] = path
      end
    end
  end
  return out
end

local modelPaths = index("models", "^(.+)%.[gGoO][lLbB][bBtTjJ][fF]?$")
local texturePaths = index("textures", "^(.+)%.%w+$")
local models, textures, shaders = {}, {}, {}

-- True if a model with this name exists.
function client.isModel(name) return modelPaths[name] ~= nil end

-- Model by name, loaded on first use. Unknown names error.
function client.model(name)
  local m = models[name]
  if not m then
    m = lovr.graphics.newModel(modelPaths[name] or error("Unknown model: " .. tostring(name), 2))
    models[name] = m
  end
  return m
end

-- Texture by name (textures/ basename), loaded on first use. Unknown names error.
function client.texture(name)
  local t = textures[name]
  if not t then
    t = lovr.graphics.newTexture(texturePaths[name] or error("Unknown texture: " .. tostring(name), 2))
    textures[name] = t
  end
  return t
end

-- Shader by name: fragment shaders/<name>.glsl, vertex shaders/<name>.vert.glsl or shaders/default.vert.glsl.
function client.shader(name)
  local s = shaders[name]
  if not s then
    local frag = "shaders/" .. name .. ".glsl"
    assert(lovr.filesystem.isFile(frag), "Unknown shader: " .. tostring(name) .. " (no " .. frag .. ")")
    local vert = "shaders/" .. name .. ".vert.glsl"
    if not lovr.filesystem.isFile(vert) then vert = "shaders/default.vert.glsl" end
    s = lovr.graphics.newShader(vert, frag)
    assert(s:hasVariable("Instances"), "shader '" .. name .. "': missing #include \"shaders/lib/instance.glsl\"")
    shaders[name] = s
  end
  return s
end

-- Local-space AABB of a model: minx, maxx, miny, maxy, minz, maxz.
function client.modelBounds(name) return client.model(name):getBoundingBox() end
