#version 300 es
precision highp float;
uniform vec2 uRes;
uniform float uPx;
uniform sampler2D uUnder;
out vec4 o;

// A rounded rectangle's edge with the Mac's continuous corners; under 0 inside.
float edge(vec2 p, vec2 half_, float r) {
  vec2 q = abs(p) - half_ + r;
  vec2 m = max(q, 0.0);
  float corner = pow(pow(m.x, 2.5) + pow(m.y, 2.5), 1.0 / 2.5);
  return min(max(q.x, q.y), 0.0) + corner - r;
}
float box(vec2 p, vec4 r, float radius) { return edge(p - r.xy - r.zw * 0.5, r.zw * 0.5, min(radius, min(r.z, r.w) * 0.5)); }
vec2 outward(vec2 p, vec4 r, float radius) {
  vec2 e = vec2(0.75, 0.0);
  vec2 g = vec2(box(p + e.xy, r, radius) - box(p - e.xy, r, radius), box(p + e.yx, r, radius) - box(p - e.yx, r, radius));
  return g / max(length(g), 1e-4);
}
vec2 uv(vec2 p) { return vec2(p.x / uRes.x, 1.0 - p.y / uRes.y); }
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }

// What's behind, spread over BLUR points.
vec3 soft(vec2 p, float blur) {
  if (blur < 0.5) return textureLod(uUnder, uv(p), 0.0).rgb;
  float lod = max(log2(blur * uPx * 0.42), 0.0);
  vec3 sum = vec3(0.0); float w = 0.0;
  for (int i = 0; i < 18; i++) {
    float f = (float(i) + 0.5) / 18.0, a = float(i) * 2.399963;
    float k = exp(-f * 1.7);
    sum += textureLod(uUnder, uv(p + vec2(cos(a), sin(a)) * sqrt(f) * blur), lod).rgb * k; w += k;
  }
  return sum / w;
}
// How far the glass's rounded edge bends what's seen through it: none in the
// flat middle, more the steeper it curves away.
vec2 bent(vec2 n, float d, float bezel, float bend) {
  float x = clamp(1.0 + d / bezel, 0.0, 1.0);
  return -n * bend * (1.0 - sqrt(max(1.0 - x * x, 0.0)));
}
// Light on the rim: from the upper left, and its answer opposite.
float rim(vec2 n, float d, float width) {
  float l = dot(n, normalize(vec2(-0.55, -0.83)));
  float on = 0.30 + 0.70 * pow(abs(l), 1.6) * (l > 0.0 ? 1.0 : 0.72);
  return on * smoothstep(-width - 0.6, -width * 0.4, d) * (1.0 - smoothstep(-0.5, 0.35, d));
}
float cover(float d) { return clamp(0.5 - d * uPx, 0.0, 1.0); }
