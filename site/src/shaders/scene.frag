#version 300 es
// The icon's landscape: a sun and dunes cut in steps, each step's edge lit.
precision highp float;
uniform vec2 uRes;      // in CSS pixels
uniform float uPx;      // screen pixels to one of those
uniform vec4 uSun;      // x, y, radius, step
uniform float uHorizon, uSpan, uShift, uTime;
uniform vec3 cTop, cLow, cSunA, cSunB, cFar, cNear, cRim, cTree;
out vec4 o;

float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }

float ridge(float x, float i) {
  float s = i * 2.7 + 0.6;
  return sin(x * 0.0031 + s) * 0.52 + sin(x * 0.0069 + s * 2.1) * 0.31 + sin(x * 0.0163 + s * 3.7) * 0.13;
}
float cellOf(float i) { return 8.0 + i * 1.5; }
float top(float column, float i) {
  float c = cellOf(i), k = i / 4.0;
  float x = (column + 0.5) * c + floor(uShift * (0.25 + k) / c) * c;
  return floor((uHorizon + uSpan * pow(k, 1.15) - ridge(x, i) * uSpan * mix(0.17, 0.12, k)) / c) * c;
}

// A flat-topped acacia, in steps from its foot, y up.
bool tree(vec2 q) {
  if (q.y < 0.0) return false;
  if (q.y < 13.0 && abs(q.x - floor(q.y * 0.16)) < 1.1) return true;
  if (q.y >= 7.0 && q.y < 14.0 && abs(q.x + (q.y - 7.0) * 1.1) < 1.0) return true;
  if (q.y >= 8.0 && q.y < 15.0 && abs(q.x - 2.0 - (q.y - 8.0) * 1.2) < 1.0) return true;
  vec2 a = (q - vec2(0.5, 16.5)) / vec2(17.0, 2.6), b = (q - vec2(4.0, 19.0)) / vec2(10.5, 2.4), c = (q - vec2(-8.0, 14.5)) / vec2(8.0, 2.0);
  return dot(a, a) < 1.0 || dot(b, b) < 1.0 || dot(c, c) < 1.0;
}
void plant(inout vec3 c, vec2 p, vec2 foot, float cell) {
  vec2 r = vec2(p.x - foot.x, foot.y - p.y) / cell, q = floor(r);
  if (abs(q.x) > 20.0 || q.y > 24.0 || !tree(q)) return;
  c = mix(cTree, cRim, 0.10 * q.y / 20.0);
  if (!tree(q + vec2(0, 1)) && (1.0 - fract(r.y)) * cell < 1.6) c = mix(c, cRim, 0.75);
}

void main() {
  vec2 p = vec2(gl_FragCoord.x, uRes.y * uPx - gl_FragCoord.y) / uPx;
  float v = clamp(p.y / uHorizon, 0.0, 1.0);
  vec3 c = mix(cTop, cLow, pow(v, 1.25));
  float away = length(p - uSun.xy);
  c += (cRim - c) * exp(-away / (uSun.z * 1.5)) * 0.42;

  // Long flat clouds, moving a step at a time.
  for (int j = 0; j < 4; j++) {
    float i = float(j), cell = 15.0, wide = uRes.x + 700.0;
    vec2 at = vec2(mod(i * 0.29 * wide + uTime * (4.0 + i * 1.7), wide) - 350.0, uHorizon * (j == 3 ? 0.64 : 0.05 + 0.125 * i));
    vec2 q = floor((p - at) / cell);
    float half_ = q.y == 0.0 ? 3.0 : q.y == 1.0 ? 7.0 : q.y == 2.0 ? 12.0 : q.y == 3.0 ? 9.0 : -1.0;
    float lean = q.y == 0.0 ? 2.0 : q.y == 1.0 ? 1.0 : q.y == 3.0 ? -3.0 : 0.0;
    if (abs(q.x - lean) <= half_) c = mix(c, cRim, 0.34);
  }

  // The sun, a disc of squares.
  vec2 r = (p - uSun.xy) / uSun.w, g = floor(r) + 0.5;
  float n = uSun.z / uSun.w;
  if (length(g) < n) {
    float k = clamp((p.y - uSun.y) / uSun.z * 0.5 + 0.5, 0.0, 1.0);
    c = mix(cSunA, cSunB, k);
    vec2 f = fract(r);
    float edge = 9.0;
    if (length(g + vec2(-1, 0)) >= n) edge = min(edge, f.x);
    if (length(g + vec2(1, 0)) >= n) edge = min(edge, 1.0 - f.x);
    float lit = edge;
    if (length(g + vec2(0, -1)) >= n) lit = min(lit, f.y);
    if (length(g + vec2(0, 1)) >= n) edge = min(edge, 1.0 - f.y);
    c = mix(c, cRim, 0.85 * (1.0 - smoothstep(1.4, 2.0, lit * uSun.w)));
    c = mix(c, cSunB, 0.5 * (1.0 - smoothstep(1.4, 2.0, edge * uSun.w)) * step(2.0, lit * uSun.w));
  }

  // Birds, on their way somewhere.
  for (int j = 0; j < 6; j++) {
    float i = float(j), wide = uRes.x + 900.0;
    vec2 at = vec2(mod(uTime * 26.0 + 180.0 + i * 38.0 + 11.0 * sin(i * 5.0), wide) - 200.0, uHorizon * 0.60 + abs(i - 2.0) * 15.0 + 5.0 * sin(uTime * 0.7 + i));
    vec2 q = floor((p - at) / 3.0);
    float beat = floor(mod(uTime * 5.0 + i * 1.3, 4.0)), w = abs(q.x);
    float y = beat == 0.0 ? -w : beat == 2.0 ? w - 1.0 : -floor(w * 0.5);
    if (w < 4.0 && q.y == y) c = cTree;
  }

  for (int j = 0; j < 5; j++) {
    float i = float(j), k = i / 4.0, cell = cellOf(i);
    float at = floor(p.x / cell), y = top(at, i);
    if (j == 1) { float x = floor(uRes.x * 0.042 / cell); plant(c, p, vec2((x + 0.5) * cell, top(x, i) + 6.0), 4.0); }
    if (j == 3) { float x = floor(uRes.x * 0.945 / cell); plant(c, p, vec2((x + 0.5) * cell, top(x, i) + 6.0), 6.0); }
    if (p.y < y) continue;
    float deep = p.y - y;
    vec3 d = mix(cFar, cNear, pow(k, 0.8));
    d = mix(d, cSunB, 0.30 * exp(-deep / 90.0) * (1.0 - k));
    d = mix(d, cRim, 0.16 * exp(-deep / 26.0));
    float line = 1.0 - smoothstep(1.4, 2.0, deep), f = p.x - at * cell;
    if (top(at - 1.0, i) > p.y) line = max(line, 0.75 * (1.0 - smoothstep(1.4, 2.0, f)));
    if (top(at + 1.0, i) > p.y) line = max(line, 0.5 * (1.0 - smoothstep(1.4, 2.0, cell - f)));
    c = mix(d, cRim, line * mix(0.85, 0.15, k));
  }
  // The nearest dune is the page's own ground, so one runs into the other.
  c = mix(c, cNear, smoothstep(uRes.y - 90.0, uRes.y - 4.0, p.y));
  o = vec4(c, 1.0);
}
