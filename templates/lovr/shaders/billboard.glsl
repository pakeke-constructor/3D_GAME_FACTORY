// Billboard component material (systems/client/billboard.lua): unlit texture * instance.tint.
#include "shaders/lib/instance.glsl"

uniform texture2D tex;

vec4 lovrmain() { return getPixel(tex, UV) * instance.tint; }
