uniform vec4 uWin, uCard[2], uBit[6], uLit;
uniform int uCards, uBits;
uniform float uRadius, uScroll[2];
uniform vec2 uPage[2];       // each page's own size, over its width
uniform vec3 uCardGround;
uniform sampler2D uPageA, uPageB;

// Smoky: what's behind the window, blurred until only its light and colour
// are left, through dark smoke.
vec3 body(vec2 p) {
  vec3 c = soft(p, 110.0);
  float grey = dot(c, vec3(0.2126, 0.7152, 0.0722));
  return mix(mix(vec3(grey), c, 0.66), vec3(0.075, 0.072, 0.082), 0.745);
}

// The address and the pins are Liquid Glass: lighter than the sidebar, with
// light caught along the top and bottom edges.
void press(inout vec3 g, vec2 p, vec4 r) {
  float e = box(p, r, 12.0);
  if (e > 8.0) return;
  g *= 1.0 - 0.10 * exp(-max(e, 0.0) / 2.0) * step(0.0, e);
  float in_ = cover(e);
  if (in_ <= 0.0) return;
  vec2 n = outward(p, r, 12.0);
  float up = n.y * n.y;
  vec3 b = g + 0.066 + 0.040 * exp(e / 3.2) * up;
  b += rim(vec2(0.0, -1.0), e, 0.8) * mix(0.05, 0.26, up);
  g = mix(g, b, in_);
}
// The tab you're on: a pale pill with a soft glow round it.
void tab(inout vec3 g, vec2 p, vec4 r) {
  float e = box(p, r, 12.0);
  if (e > 40.0) return;
  g += 0.075 * exp(-max(e, 0.0) / 8.0) * (1.0 - cover(e));
  g += mix(0.115, 0.180, clamp((p.x - r.x) / r.z, 0.0, 1.0)) * cover(e);
  g += 0.090 * rim(outward(p, r, 12.0), e, 0.8);
}

void page(inout vec3 c, vec2 p, vec4 r, sampler2D t, vec2 size, float scroll) {
  float in_ = cover(box(p, r, uRadius - 5.0));
  if (in_ <= 0.0) return;
  vec2 q = (p - r.xy) / r.z;
  vec2 at = vec2(q.x, q.y + scroll / r.z) / vec2(1.0, max(size.y, 1e-3));
  vec3 page = size.y > 0.0 && at.y < 1.0 ? textureLod(t, at, max(log2(float(textureSize(t, 0).x) / (r.z * uPx)), 0.0)).rgb : uCardGround;
  c = mix(c, page, in_);
}

void main() {
  vec2 p = vec2(gl_FragCoord.x, uRes.y * uPx - gl_FragCoord.y) / uPx;
  vec3 c = textureLod(uUnder, uv(p), 0.0).rgb;
  float d = box(p, uWin, uRadius);
  if (d < 90.0) {
    float below = max(box(p - vec2(0, 20), uWin, uRadius), 0.0), close_ = max(box(p - vec2(0, 2), uWin, uRadius), 0.0);
    c *= 1.0 - 0.27 * exp(-below * below / 1700.0) * step(0.0, d) - 0.18 * exp(-close_ / 5.0) * step(0.0, d);
  }
  float in_ = cover(d);
  if (in_ > 0.0) {
    vec3 g = body(p);
    for (int i = 0; i < uBits; i++) press(g, p, uBit[i]);
    tab(g, p, uLit);
    g += (hash(floor(p * uPx)) - 0.5) * 0.010;
    page(g, p, uCard[0], uPageA, uPage[0], uScroll[0]);
    if (uCards > 1) page(g, p, uCard[1], uPageB, uPage[1], uScroll[1]);
    g = mix(g, vec3(1.0), rim(outward(p, uWin, uRadius), d, 1.0) * 0.26);
    c = mix(c, g, in_);
  }
  o = vec4(c, 1.0);
}
