// Vertex stage for every material shader without its own shaders/<name>.vert.glsl.
#include "shaders/lib/instance.glsl"

vec4 lovrmain() { return instancePosition(); }
