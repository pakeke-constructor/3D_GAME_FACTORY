// Sun shadow from the engine's shadow map (client.scene: shadowMap, shadowSampler, lightViewProj; skills/render.md).
// sunShadow(PositionWorld): 1 = lit, 0 = shadowed, soft at the edges. Outside the shadow map = lit.
uniform texture2D shadowMap;
uniform sampler shadowSampler;
uniform mat4 lightViewProj;

float sunShadow(vec3 world) {
  vec3 clip = (lightViewProj * vec4(world, 1.)).xyz; // ortho: w = 1
  vec2 uv = clip.xy * .5 + .5;
  if (any(lessThan(uv, vec2(0.))) || any(greaterThan(uv, vec2(1.))) || clip.z > 1.) return 1.;
  return texture(sampler2DShadow(shadowMap, shadowSampler), vec3(uv, clip.z));
}
