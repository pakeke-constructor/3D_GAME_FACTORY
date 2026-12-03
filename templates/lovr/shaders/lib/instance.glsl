// Per-instance data for auto-batched draws (engine/client/draw.lua). EVERY material shader starts with:
//   #include "shaders/lib/instance.glsl"
// Both stages can then read `instance.tint` (linear rgba, white by default) and `instance.params` (free vec4, from
// e.params / opts.params; game-defined, e.g. x = hit flash). Never use uniforms for per-ent values.
struct Instance { mat4 transform; vec4 tint; vec4 params; };
layout(std430) readonly buffer Instances { Instance instances[]; };
uniform int InstanceBase;

#ifdef GL_VERTEX_SHADER
layout(location = 9) flat out int InstanceId;
// Places the vertex for this instance: sets PositionWorld + Normal, returns the clip position.
vec4 instancePosition() {
  InstanceId = InstanceBase + InstanceIndex;
  mat4 m = instances[InstanceId].transform * Transform;
  PositionWorld = vec3(m * VertexPosition);
  Normal = transpose(inverse(mat3(m))) * VertexNormal;
  return ViewProjection * vec4(PositionWorld, 1.);
}
#else
layout(location = 9) flat in int InstanceId;
#endif

#define instance instances[InstanceId]
