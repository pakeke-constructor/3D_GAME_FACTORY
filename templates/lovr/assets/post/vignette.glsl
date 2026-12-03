// Multiplies the screen by a vignette mask (white centre, dark edges) tinted by `color`, faded by `strength`.
uniform texture2D mask;
uniform vec4 color;
uniform float strength;

vec4 lovrmain() {
  vec3 v = getPixel(mask, UV).rgb * color.rgb;
  return vec4(getPixel(ColorTexture, UV).rgb * mix(vec3(1.), v, strength), 1.);
}
