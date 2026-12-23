// The ⌘T field, over the page: it bends the site under it.
uniform vec4 uPane;
uniform float uShow;
void main() {
  vec2 p = vec2(gl_FragCoord.x, uRes.y * uPx - gl_FragCoord.y) / uPx;
  vec3 c = textureLod(uUnder, uv(p), 0.0).rgb;
  float d = box(p, uPane, 20.0);
  if (uShow > 0.0 && d < 90.0) {
    float below = max(box(p - vec2(0, 14), uPane, 20.0), 0.0);
    c *= 1.0 - uShow * 0.38 * exp(-below * below / 900.0) * step(0.0, d);
    float in_ = cover(d) * uShow;
    if (in_ > 0.0) {
      vec2 n = outward(p, uPane, 20.0), b = bent(n, d, 24.0, 52.0);
      vec3 g = vec3(soft(p + b * 0.94, 13.0).r, soft(p + b, 13.0).g, soft(p + b * 1.06, 13.0).b);
      float grey = dot(g, vec3(0.2126, 0.7152, 0.0722));
      g = mix(vec3(grey), g, 1.4);
      g = mix(g, vec3(0.105), 0.70);
      g = mix(g, vec3(1.0), rim(n, d, 1.1) * 0.5);
      c = mix(c, g, in_);
    }
  }
  o = vec4(c, 1.0);
}
