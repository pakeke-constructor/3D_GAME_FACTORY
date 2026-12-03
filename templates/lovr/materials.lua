-- Every material, in one place (client only). Ents reference them by name: `e.material = "rust"`. No material = "default".
-- client.defineMaterial(name, {shader = "default", blend = "alpha"|"add"|..., shadow = false, cull = "back",
--   <shader variable> = number | {x,y,z,w} | "#rrggbb[aa]" (colour) | "texture_name"})
-- Every non-reserved key must exist in the shader (typos error on first use). Unset variables are zero.
client.defineMaterial("default", {})
