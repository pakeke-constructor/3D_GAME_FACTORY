// Screen-space ambient occlusion: darkens creases and contact points, from sceneDepth alone. Writes the noisy AO to
// alpha; ssao_blur (next in src/post.lua) smooths it and applies it.
// radius = metres searched around each pixel, strength = darkening (0 = off), bias = ignores occluders this flat (0..1).
uniform texture2D sceneDepth;
uniform mat4 inverseProjection;
uniform float radius;
uniform float strength;
uniform float bias;

const int SAMPLES = 16;
const float TURNS = 7.;

float depthAt(vec2 uv) { return texelFetch(sceneDepth, ivec2(uv * Resolution.xy), 0).r; }

vec3 viewPos(vec2 uv, float d) { // view space, camera at the origin
  vec4 p = inverseProjection * vec4(uv * 2. - 1., d, 1.);
  return p.xyz / p.w;
}

vec3 viewPos(vec2 uv) { return viewPos(uv, depthAt(uv)); }

vec4 lovrmain() {
  vec3 color = getPixel(ColorTexture, UV).rgb;
  float d = depthAt(UV);
  if (d <= 0.) return vec4(color, 1.); // sky: unoccluded
  vec3 p = viewPos(UV, d);

  // normal from the nearer neighbour on each axis (no halos at silhouettes), facing the camera
  vec2 px = 1. / Resolution.xy;
  vec3 r = viewPos(UV + vec2(px.x, 0.)) - p, l = p - viewPos(UV - vec2(px.x, 0.));
  vec3 u = viewPos(UV + vec2(0., px.y)) - p, b = p - viewPos(UV - vec2(0., px.y));
  vec3 n = normalize(cross(dot(r, r) < dot(l, l) ? r : l, dot(u, u) < dot(b, b) ? u : b));
  if (dot(n, p) > 0.) n = -n;

  // spiral of samples in screen space, radius projected at this depth, rotated per pixel
  float radiusUV = radius * abs(1. / inverseProjection[1][1]) * .5 / length(p);
  ivec2 cell = ivec2(gl_FragCoord.xy) & 3; // 16 rotations in a 4x4 tile: ssao_blur's 4x4 average cancels the pattern
  float spin = 6.2831853 * float(cell.x * 4 + ((cell.y * 3 + cell.x) & 3)) / 16.;
  float occlusion = 0.;
  for (int i = 0; i < SAMPLES; i++) {
    float t = (float(i) + .5) / float(SAMPLES);
    float a = t * TURNS * 6.2831853 + spin;
    vec2 uv = UV + t * radiusUV * vec2(cos(a), sin(a)) * vec2(Resolution.y / Resolution.x, 1.);
    float sd = depthAt(clamp(uv, 0., 1.));
    if (sd <= 0.) continue;
    vec3 v = viewPos(uv, sd) - p;
    float vv = dot(v, v);
    occlusion += max(dot(v, n) * inversesqrt(vv + 1e-4) - bias, 0.) * max(1. - vv / (radius * radius), 0.);
  }
  float ao = max(1. - strength * occlusion / float(SAMPLES), 0.);
  return vec4(color, ao);
}
