// Fallback material (ents without `material`): the model's own colours/textures, tinted, sun with shadows + ambient.
// Scene inputs (sunDirection, ...) come from client.scene: declare a uniform with the same name to receive it.
#include "assets/shaders/lib/instance.glsl"
#include "assets/shaders/lib/shadow.glsl"

uniform vec3 sunDirection; // towards the sun
uniform vec3 sunColor;
uniform vec3 ambient;

vec4 lovrmain() {
  vec4 base = DefaultColor * instance.tint;
  float diffuse = max(dot(normalize(Normal), normalize(sunDirection)), 0.) * sunShadow(PositionWorld);
  return vec4(base.rgb * (ambient + sunColor * diffuse), base.a);
}
