-- The post chain, in order (client only). Each entry: {"<name>" = assets/post/<name>.glsl, <shader variable> = value, ...}.
-- Values as in src/materials.lua: number, {x,y,z,w}, "#rrggbb[aa]" (colour), other string = texture name.
return {
  { "vignette", mask = "vignette", color = "#ffffff", strength = 0.4 },
}
