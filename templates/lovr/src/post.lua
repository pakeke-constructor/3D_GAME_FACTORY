-- The post chain, in order (client only). Each entry: {"<name>" = assets/post/<name>.glsl, <shader variable> = value, ...}.
-- Values as in src/materials.lua: number, {x,y,z,w}, "#rrggbb[aa]" (colour), other string = texture name.
return {
  { "ssao", radius = 0.8, strength = 6, bias = 0.1 }, { "ssao_blur" }, -- ssao_blur must directly follow ssao
  { "vignette", mask = "vignette", color = "#ffffff", strength = 0.4 },
}
