// Fallback material (ents without `material`): the model's own colours/textures, tinted. Unlit (no N.L shading: SSAO gives the form),
// sunColor where lit, ambient in sun shadow.
// Scene inputs (sunDirection, ...) come from client.scene: declare a uniform with the same name to receive it.
#include "assets/shaders/lib/instance.glsl"
#include "assets/shaders/lib/shadow.glsl"

uniform vec3 sunColor;
uniform vec3 ambient;

vec4 lovrmain() {
  vec4 base = DefaultColor * instance.tint;
  return vec4(base.rgb * mix(ambient, sunColor, sunShadow(PositionWorld)), base.a);
}
