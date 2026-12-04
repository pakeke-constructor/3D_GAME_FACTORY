// Applies ssao's AO (in alpha): 4x4 average, skipping texels across depth edges so AO doesn't bleed onto other objects.
uniform texture2D sceneDepth;

vec4 lovrmain() {
  ivec2 c = ivec2(gl_FragCoord.xy);
  float d = texelFetch(sceneDepth, c, 0).r;
  float sum = 0., weight = 0.;
  for (int y = -2; y < 2; y++) {
    for (int x = -2; x < 2; x++) {
      ivec2 t = clamp(c + ivec2(x, y), ivec2(0), ivec2(Resolution.xy) - 1);
      float w = abs(texelFetch(sceneDepth, t, 0).r - d) < .05 * d ? 1. : 0.;
      sum += w * texelFetch(ColorTexture, t, 0).a;
      weight += w;
    }
  }
  return vec4(getPixel(ColorTexture, UV).rgb * (weight > 0. ? sum / weight : 1.), 1.);
}
