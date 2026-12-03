// Billboard component material (src/systems/client/billboard.lua): unlit texture * instance.tint.
#include "assets/shaders/lib/instance.glsl"

uniform texture2D tex;

vec4 lovrmain() { return getPixel(tex, UV) * instance.tint; }
