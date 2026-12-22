#include "environment.h"

#include <algorithm>
#include <cmath>
#include <string>
#include <utility>

#include "common.h"
#include "layout.h"

namespace cbvr {

namespace {

#define CBGL_FRAGMENT_SHADER 0x8B30
#define CBGL_VERTEX_SHADER 0x8B31
#define CBGL_COMPILE_STATUS 0x8B81
#define CBGL_LINK_STATUS 0x8B82
#define CBGL_TEXTURE0 0x84C0
#define CBGL_BGRA 0x80E1
#define CBGL_UNPACK_ROW_LENGTH 0x0CF2
#define CBGL_TEXTURE_MAX_ANISOTROPY 0x84FE

typedef char GLchar;

// One strip per stereo frame, formerly 8 MiB per eye. The decoder overlaps
// the next strip with the upload instead of holding a 512 MiB panorama.
constexpr size_t kUploadBytes = 16u << 20;

constexpr char kVertexShader[] = R"(#version 330
out vec2 vUv;
void main() {
  vec2 p = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2));
  vUv = p;
  gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
}
)";

// The scenes use full panoramas or procedural shapes with real material
// photographs (scene_textures.h), looked up with ray differentials
// so mip levels and anisotropic filtering work in every branch. Distances in
// metres, LOCAL space. Procedural fine detail (stars, seams, grid lines) is
// filtered by the pixel size, gPix, so it does not shimmer in the headset.
constexpr char kFragmentShader[] = R"(
#version 330
in vec2 vUv;
out vec4 fragColor;
uniform mat3 uRot;
uniform vec3 uEye;
uniform vec4 uTan;
uniform int uEnv;
uniform int uPassthrough;  // 1: transparent but for the ray (premultiplied)
uniform float uFloor;
uniform vec3 uScreenC;
uniform vec2 uScreenS;
uniform float uScreenLight;
uniform int uBeam;
uniform vec3 uBeamA;
uniform vec3 uBeamB;
uniform float uTime;
uniform int uEncode;
uniform sampler2D uSky;
uniform int uHasSky;
uniform float uSkyFront;
uniform sampler2D uAlb0;
uniform sampler2D uAlb1;
uniform sampler2D uAlb2;
uniform sampler2D uAlb3;
uniform sampler2D uNor0;
uniform sampler2D uNor1;
uniform sampler2D uNor2;
uniform sampler2D uNor3;

// The view ray's change to the next pixel across and down, and the scene's
// exposure. Set in main().
vec3 gDx = vec3(0.0);
vec3 gDy = vec3(0.0);
float gExposure = 1.0;

// Angle one pixel covers, in radians: lines and dots are filtered with it so
// they do not shimmer in the headset. Set in main().
float gPix = 0.001;

float hash11(float p) {
  p = fract(p * .1031);
  p *= p + 33.33;
  p *= p + p;
  return fract(p);
}
float hash12(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * .1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}
float hash13(vec3 p3) {
  p3 = fract(p3 * .1031);
  p3 += dot(p3, p3.zyx + 31.32);
  return fract((p3.x + p3.y) * p3.z);
}
vec3 hash33(vec3 p3) {
  p3 = fract(p3 * vec3(.1031, .1030, .0973));
  p3 += dot(p3, p3.yxz + 33.33);
  return fract((p3.xxy + p3.yxx) * p3.zyx);
}
float noise2(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash12(i), hash12(i + vec2(1, 0)), u.x),
             mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), u.x), u.y);
}
float fbm2(vec2 p) {
  float v = 0.0, a = 0.5;
  for (int i = 0; i < 4; i++) { v += a * noise2(p); p = p * 2.03 + 17.1; a *= 0.5; }
  return v;
}
float noise3(vec3 p) {
  vec3 i = floor(p), f = fract(p);
  vec3 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), u.x),
                 mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), u.x), u.y),
             mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), u.x),
                 mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), u.x), u.y),
             u.z);
}
float fbm3(vec3 p) {
  float v = 0.0, a = 0.5;
  for (int i = 0; i < 3; i++) { v += a * noise3(p); p = p * 2.02 + 11.7; a *= 0.5; }
  return v * 1.07;  // as bright as with a fourth, barely visible octave
}
vec3 aces(vec3 x) {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

// Width of one pixel, in metres, at distance [t] on a surface the ray meets
// at [cosine] to its normal.
float footprint(float t, float cosine) { return gPix * t / max(abs(cosine), 0.08); }

// 1 near the lines u = whole numbers, [width] wide in u, filtered by [aa]
// (one pixel in u): thin lines fade to their average instead of flickering.
float lines(float u, float width, float aa) {
  float d = abs(fract(u + 0.5) - 0.5);
  float line = 1.0 - smoothstep(width * 0.5, width * 0.5 + aa, d);
  return mix(line, width, smoothstep(0.15, 0.5, aa));
}

// 1 inside the box |p| < extent, edges softened by [aa].
float rectMask(vec2 p, vec2 extent, float aa) {
  vec2 d = abs(p) - extent;
  return 1.0 - smoothstep(-aa, aa, max(d.x, d.y));
}

// From inside a box: distance to the wall the ray leaves through.
float boxExit(vec3 ro, vec3 rd, vec3 bmin, vec3 bmax, out vec3 n) {
  vec3 inv = 1.0 / (rd + vec3(1e-7));
  vec3 tf = max((bmin - ro) * inv, (bmax - ro) * inv);
  float t = min(min(tf.x, tf.y), tf.z);
  if (t == tf.x) n = vec3(-sign(rd.x), 0.0, 0.0);
  else if (t == tf.y) n = vec3(0.0, -sign(rd.y), 0.0);
  else n = vec3(0.0, 0.0, -sign(rd.z));
  return t;
}

// Light from the screen, a rectangle facing +Z, at [p] with normal [n].
vec3 screenLight(vec3 p, vec3 n) {
  vec3 L = uScreenC - p;
  float d2 = dot(L, L);
  L *= inversesqrt(d2);
  float area = uScreenS.x * uScreenS.y;
  float emit = max(-L.z, 0.0);
  // Wrapped: a big soft source still reaches surfaces turned a little away.
  float facing = clamp((dot(n, L) + 0.2) / 1.2, 0.0, 1.0);
  return vec3(0.75, 0.8, 1.0) * area * facing * emit / (d2 + area * 0.6);
}

)"
// MSVC limits one string literal to 16 KB: the shader is split.
R"(
// ---------------------------------------------------------------- textures
// Where a planar surface's texture is looked up: [uv] ([metres] per tile
// along [ua] and [va], the picture's rows running down [va]) and its change
// to the next pixel, from the ray's own (ray differentials).
struct Tex { vec2 uv; vec2 gx; vec2 gy; };
Tex planeTex(vec3 p, vec3 rd, float t, vec3 n, vec3 ua, vec3 va, float metres) {
  float s = 1.0 / metres;
  float dn = dot(rd, n);
  dn = abs(dn) < 1e-4 ? 1e-4 : dn;
  vec3 dx = t * (gDx - rd * dot(gDx, n) / dn);
  vec3 dy = t * (gDy - rd * dot(gDy, n) / dn);
  Tex o;
  o.uv = vec2(dot(p, ua), dot(p, va)) * s;
  o.gx = vec2(dot(dx, ua), dot(dx, va)) * s;
  o.gy = vec2(dot(dy, ua), dot(dy, va)) * s;
  return o;
}
// The same surface with the texture [scale] times bigger and turned.
Tex retile(Tex x, float scale, float angle) {
  mat2 r = mat2(cos(angle), sin(angle), -sin(angle), cos(angle)) / scale;
  x.uv = r * x.uv + vec2(0.37, 0.71);
  x.gx = r * x.gx;
  x.gy = r * x.gy;
  return x;
}
// Colour of material [i] (linear: the maps are sRGB textures).
vec3 alb(int i, Tex x) {
  if (i == 0) return textureGrad(uAlb0, x.uv, x.gx, x.gy).rgb;
  if (i == 1) return textureGrad(uAlb1, x.uv, x.gx, x.gy).rgb;
  if (i == 2) return textureGrad(uAlb2, x.uv, x.gx, x.gy).rgb;
  return textureGrad(uAlb3, x.uv, x.gx, x.gy).rgb;
}
// A big floor: two tilings mixed by a slow noise, so no repeat shows.
vec3 albLarge(int i, Tex x, vec2 at) {
  float w = smoothstep(0.3, 0.7, noise2(at * 0.09));
  if (w <= 0.0) return alb(i, x);
  if (w >= 1.0) return alb(i, retile(x, 2.3, 0.9));
  return mix(alb(i, x), alb(i, retile(x, 2.3, 0.9)), w);
}
// [c]'s brightness against the material's average [avg]: real texture
// detail on a colour of the scene's own.
float detail(vec3 c, vec3 avg) {
  const vec3 w = vec3(0.2126, 0.7152, 0.0722);
  return dot(c, w) / dot(avg, w);
}
// Normal [n] bent by material [i]'s normal map (OpenGL: green is up the
// picture, against [va]); [strength] scales the bumps.
vec3 bump(int i, Tex x, vec3 n, vec3 ua, vec3 va, float strength) {
  vec3 m;
  if (i == 0) m = textureGrad(uNor0, x.uv, x.gx, x.gy).xyz;
  else if (i == 1) m = textureGrad(uNor1, x.uv, x.gx, x.gy).xyz;
  else if (i == 2) m = textureGrad(uNor2, x.uv, x.gx, x.gy).xyz;
  else m = textureGrad(uNor3, x.uv, x.gx, x.gy).xyz;
  m = m * 2.0 - 1.0;
  m.xy *= strength;
  return normalize(ua * m.x - va * m.y + n * max(m.z, 0.05));
}
// Inverse of aces() below 1.
vec3 invAces(vec3 y) {
  vec3 a = 2.43 * y - 2.51;
  vec3 b = 0.59 * y - 0.03;
  vec3 c = 0.14 * y;
  return (-b - sqrt(max(b * b - 4.0 * a * c, 0.0))) / (2.0 * a);
}
// A panorama spans a full turn. Select its mip by the larger of the two
// pixel steps. gPix includes both axes for edge smoothing and would blur
// the image, especially when the viewer tilts their head.
float panoramaLod() {
  float stepRad = max(length(gDx), length(gDy));
  return log2(max(stepRad * float(textureSize(uSky, 0).x) / 6.2831853, 1.0));
}
// Keep fractional mip filtering with a small bias for fine edges. All
// cinema layers have the same angular resolution as the room panorama.
vec3 photoDetail(sampler2D photo, vec2 uv) {
  float lod = max(0.0, panoramaLod() - 0.4);
  vec3 c = textureLod(photo, uv, lod).rgb;
  vec3 coarse = textureLod(photo, uv, lod + 1.0).rgb;
  // Limit local contrast at bright stars and neon signs to prevent halos.
  vec3 limit = min(c, 1.0 - c) * 0.22;
  return c + clamp((c - coarse) * 0.42, -limit, limit);
}

// Ground-project the lower hemisphere of a 360 photo. The two eyes and a
// leaning head sample the same point on the floor. Distant terrain and sky
// stay at infinity. Do not slide the horizon when the viewer sits down.
vec3 landscape(vec3 ro, vec3 rd, out float hitT) {
  vec3 d = rd;
  hitT = 1e6;
  if (rd.y < -0.0005) {
    hitT = max(0.2, ro.y - uFloor) / -rd.y;
    vec3 p = ro + hitT * rd;
    vec3 ground = normalize(vec3(p.x, -1.6, p.z));
    d = normalize(mix(rd, ground, smoothstep(0.025, 0.35, -rd.y)));
  }
  vec2 uv = vec2(uSkyFront + atan(d.x, -d.z) / 6.2831853,
                 acos(clamp(d.y, -1.0, 1.0)) / 3.14159265);
  vec3 c = photoDetail(uSky, uv);
  if (uEnv == 2) {
    // Cool the desert sky, keep the rocky foreground visible and give the
    // brighter star clouds separation from the sky background.
    float sky = smoothstep(-0.04, 0.18, d.y);
    c *= mix(vec3(1.26, 1.52, 2.14), vec3(0.36, 0.56, 1.00), sky);
    c *= 1.0 + 0.82 * sky * smoothstep(0.06, 0.24, c.b);
  } else {
    // Cool open shade. Roll off the sun and its reflections together,
    // leaving detail in the darker rocks, trees and sand.
    float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
    c = c * vec3(0.87, 1.04, 1.19) / (1.0 + 0.84 * luma);
    c += vec3(0.003, 0.008, 0.014) * (1.0 - smoothstep(0.0, 0.30, luma));
    // Bring out blue-green water without tinting sunlit sand or the sky.
    float water = smoothstep(0.0, 0.075, c.b - c.r) *
                  smoothstep(0.0, 0.12, -d.y) * smoothstep(0.03, 0.16, luma);
    c *= mix(vec3(1.0), vec3(0.75, 1.19, 1.06), water);
  }
  return invAces(min(c, vec3(0.99))) / gExposure;
}
// The sky photo in direction [d]: the top half of a panorama, its horizon on
// the bottom row. Comes out of main()'s exposure and tone curve as shot.
vec3 skyPhoto(vec3 d) {
  float u = uSkyFront + atan(d.x, -d.z) / 6.2831853;
  float v = acos(clamp(d.y, 0.0, 1.0)) / 1.5707963;
  vec3 c = textureLod(uSky, vec2(u, v), panoramaLod()).rgb;
  return invAces(min(c, vec3(0.97))) / gExposure;
}

// ---------------------------------------------------------------- 0: black
// Nothing to draw: main() leaves it black.

// ---------------------------------------------------------------- 1: cinema
// A private theatre with one lounge chair, the viewer's own. Its light (soft
// shadows, bounces, the sheen on the leather) is far beyond what fits in a
// frame, so it was computed beforehand, in Blender
// (scripts/vr_cinema/bake_cinema.py), as seen from LOCAL's origin, all round:
//   uSky, uAlb0   the room without the chair, lit by its lamps / by a screen
//   uAlb1, uAlb2  the chair, the half below the horizon, lit likewise
//   uNor0         the chair's kDepthUnit / distance (r), and where it is (g)
// Each ray finds its point in 3D and looks up what the pictures show there, so
// both eyes and a moving head see it all in depth. The floor is where the
// chair puts it, 1.2 m below the eyes, not uFloor.
const float kDepthUnit = 0.25;

vec2 roundUv(vec3 d) {
  return vec2(0.5 + atan(d.x, -d.z) / 6.2831853, acos(clamp(d.y, -1.0, 1.0)) / 3.14159265);
}
vec2 chairUv(vec3 p) {
  vec2 uv = roundUv(normalize(p));
  return vec2(uv.x, clamp(uv.y * 2.0 - 1.0, 0.001, 0.999));
}
// How far [p] is behind the chair's surface as seen from the origin, 9 far
// from it. The surface goes on a little past its edges (bake_cinema.py,
// spread), where its coverage is 0.
float behindChair(vec3 p) {
  vec2 s = textureLod(uNor0, chairUv(p), 0.0).rg;
  return s.r < 0.02 ? 9.0 : length(p) - kDepthUnit / max(s.r, 0.01);
}

vec3 cinema(vec3 ro, vec3 rd, out float hitT) {
  hitT = 1e6;
  if (uHasSky == 0) return vec3(0.0);
  // The pictures lack what is hidden from the origin: lean, not walk.
  vec3 o = ro * min(1.0, 0.6 / max(length(ro), 1e-3));

  // The room: a box, its floor dropping by steps in front of the chair.
  vec3 n;
  float t = boxExit(o, rd, vec3(-7.12, -2.45, -6.5), vec3(7.12, 4.5, 4.32), n);
  float tf = (-1.2 - o.y) / rd.y;
  if (rd.y < -1e-5 && o.z + rd.z * tf > -1.73) t = min(t, tf);
  vec3 p = o + rd * t;
  // Just past the edge the lower floor is hidden from the origin: continue it
  // there as the mirror image of the part that is not.
  float seen = 1.82 * p.y / 1.2;
  if (p.y < -1.21 && p.z > seen) p.z = 2.0 * seen - p.z;
  vec2 uv = roundUv(normalize(p));
  vec3 lamps = photoDetail(uSky, uv);
  vec3 screen = photoDetail(uAlb0, uv);

  // The chair: walk the ray through the box around it to where it goes
  // behind the surface, then close in on that point.
  vec3 inv = 1.0 / (rd + vec3(1e-7));
  vec3 mid = (vec3(0.0, -0.61, -0.06) - o) * inv;
  vec3 ext = abs(inv) * vec3(0.53, 0.61, 0.62);
  float t0 = max(max(max(mid.x - ext.x, mid.y - ext.y), mid.z - ext.z), 0.05);
  float t1 = min(min(min(mid.x + ext.x, mid.y + ext.y), mid.z + ext.z), t);
  if (t0 < t1) {
    const int kSteps = 16;
    float dt = (t1 - t0) / float(kSteps);
    float before = behindChair(o + rd * t0);
    for (int i = 1; i <= kSteps; i++) {
      float b = t0 + dt * float(i);
      float f = behindChair(o + rd * b);
      bool crossed = before <= 0.0 && f > 0.0;
      before = f;
      if (!crossed) continue;
      float a = b - dt;
      for (int k = 0; k < 6; k++) {
        float m = 0.5 * (a + b);
        float fm = behindChair(o + rd * m);
        if (fm > 0.0) { b = m; f = fm; } else a = m;
      }
      // Still well behind: it slips behind an edge there, not into a surface.
      if (f > 0.012) continue;
      vec2 cu = chairUv(o + rd * b);
      float there = smoothstep(0.2, 0.8, textureLod(uNor0, cu, 0.0).g);
      if (there <= 0.0) continue;  // past the edge
      lamps = mix(lamps, photoDetail(uAlb1, cu), there);
      screen = mix(screen, photoDetail(uAlb2, cu), there);
      t = b;
      break;
    }
  }
  hitT = t;
  return (invAces(min(lamps, vec3(0.97))) + invAces(min(screen, vec3(0.97))) * uScreenLight) /
         gExposure;
}

)"
R"(
// Distant relief shared by the lunar basin and the frozen lake. Sample a
// circle, not a strip, so there is no seam behind the viewer. The two slopes
// have different distances and parallax. Below the crest the same noise
// bends down the face, forming gullies lit from one side.
float mountain(vec2 p) {
  return 0.55 * noise2(p) + 0.26 * noise2(p * 2.7 + 5.1) +
         0.13 * noise2(p * 7.1) + 0.06 * noise2(p * 19.3);
}

vec3 ridges(vec3 ro, vec3 rd, vec3 sky, bool snow) {
  if (rd.y > 0.26) return sky;
  vec3 col = sky;
  for (int i = 0; i < 2; ++i) {
    bool far = i == 0;
    float radius = far ? 420.0 : 85.0;
    vec2 dir = normalize(rd.xz + ro.xz / radius);
    vec2 side = vec2(-dir.y, dir.x);
    vec2 p = dir * (far ? 4.8 : 7.3) + (far ? 3.2 : 18.5);
    float y = rd.y + (ro.y - uFloor) / radius;
    float h = mountain(p) * (far ? 0.25 : 0.105);
    h *= 0.42 + 0.72 * noise2(dir * 2.2 + (far ? 7.4 : 2.6));
    h += (noise2(p * 33.0) - 0.5) * 0.009;
    if (!snow) h *= 0.68;
    float depth = h - y;
    if (depth < -gPix) continue;
    vec2 face = p + side * (depth * 2.3) + dir * (depth * 3.0);
    float slope = mountain(face + side * 0.045) - mountain(face - side * 0.045);
    vec2 rockUv = vec2(dot(dir, vec2(0.77, 0.63)), y) * 65.0;
    float grain = noise2(face * 21.0) * 0.5 + noise2(rockUv + 3.0 * slope) * 0.5;
    slope += (grain - 0.5) * 0.32;
    vec2 light = snow ? vec2(-0.55, -0.74) : vec2(0.8, 0.3);
    float sun = smoothstep(-0.08, 0.14, dot(side, light) * slope + 0.11 * (grain - 0.5));
    vec3 rock;
    if (snow) {
      float cap = smoothstep(0.015, 0.08, y + 0.035 * grain - 0.42 * abs(slope));
      rock = mix(vec3(0.007, 0.014, 0.029), vec3(0.10, 0.15, 0.22), cap * sun);
      rock += far ? vec3(0.016, 0.030, 0.055) : vec3(0.003, 0.009, 0.013);
    } else {
      rock = mix(vec3(0.009, 0.012, 0.021), vec3(0.27, 0.25, 0.23), sun * sun);
      rock *= (far ? 0.58 : 0.85) * (0.65 + 0.7 * grain);
    }
    col = mix(col, rock, smoothstep(-gPix, gPix, depth));
  }
  return col;
}

// ---------------------------------------------------------------- 2: space
const vec3 kSpaceSun = vec3(0.8, 0.35, 0.3);

// The Moon's ground at distance [t], in low sunlight.
vec3 moonGround(vec3 ro, vec3 rd, float t) {
  vec3 sunDir = normalize(kSpaceSun);
  vec3 p = ro + rd * t;
  vec3 up = vec3(0, 1, 0);
  vec3 ua = vec3(1, 0, 0);
  vec3 va = vec3(0, 0, 1);
  Tex tx = planeTex(p, rd, t, up, ua, va, 3.0);
  vec3 ground = albLarge(0, tx, p.xz) * vec3(0.52, 0.56, 0.64);
  ground *= 0.48 + 0.85 * fbm2(p.xz * 0.22);
  vec3 nn = bump(0, tx, up, ua, va, 1.6);
  return ground * (vec3(1.0, 0.95, 0.88) * max(dot(nn, sunDir), 0.0) * 2.2 +
                   vec3(0.010, 0.012, 0.020)) +
         ground * screenLight(p, nn) * uScreenLight * 0.10;
}

vec3 space(vec3 ro, vec3 rd, out float hitT) {
  if (uHasSky == 1) return landscape(ro, rd, hitT);
  // Let the mountains meet the ground before the mathematical horizon.
  float groundT = rd.y < 0.0 ? (uFloor - ro.y) / rd.y : 1e6;
  if (groundT < 85.0) {
    hitT = groundT;
    vec3 ground = moonGround(ro, rd, groundT);
    if (groundT < 48.0) return ground;
    return mix(ground, ridges(ro, rd, ground, false), smoothstep(48.0, 85.0, groundT));
  }
  vec3 col = vec3(0.004, 0.005, 0.010);
  float band = exp(-pow(abs(dot(rd, normalize(vec3(0.35, 0.55, -0.35)))) * 2.0, 2.0));
  if (band > 0.02) {
    col += vec3(0.20, 0.06, 0.30) * pow(fbm3(rd * 2.0), 3.0) * 1.8 * band;
    col += vec3(0.04, 0.12, 0.30) * pow(fbm3(rd * 3.5 + 7.0), 3.5) * 1.8 * band;
  }
  // Two layers of stars, sparse, each a soft dot at least a pixel wide.
  for (int layer = 0; layer < 2; layer++) {
    float scale = layer == 0 ? 90.0 : 220.0;
    vec3 c = floor(rd * scale);
    float h = hash13(c + float(layer) * 13.0);
    float keep = layer == 0 ? 0.985 : 0.988;
    if (h > keep) {
      vec3 sp = normalize((c + hash33(c) * 0.8 + 0.1) / scale);
      float d = length(rd - sp);
      float size = max(gPix * 1.2, (layer == 0 ? 0.0012 : 0.0006));
      float b = (h - keep) / (1.0 - keep);
      vec3 tint = mix(vec3(1.0, 0.82, 0.65), vec3(0.75, 0.85, 1.0), hash13(c + 5.0));
      col += tint * (0.4 + 2.2 * b * b) * exp(-d * d / (size * size)) *
             (layer == 0 ? 1.0 : 0.55);
    }
  }
  vec3 sunDir = normalize(kSpaceSun);
  float s = dot(rd, sunDir);
  col += vec3(1.0, 0.9, 0.75) * (smoothstep(0.9993, 0.9996, s) * 20.0 + pow(max(s, 0.0), 200.0) * 1.2);
  // A ringed planet to the front left.
  // Celestial objects are effectively at infinity for stereo and head motion.
  vec3 pc = ro + vec3(-33.0, 10.0, -62.0);
  float r = 13.0;
  vec3 ringN = normalize(vec3(0.28, 1.0, 0.32));
  vec3 oc = ro - pc;
  float b = dot(oc, rd);
  float disc = b * b - dot(oc, oc) + r * r;
  float planetT = 1e6;
  if (disc > 0.0) {
    float t = -b - sqrt(disc);
    if (t > 0.0) {
      planetT = t;
      vec3 n = normalize(ro + rd * t - pc);
      float lat = dot(n, ringN) + fbm2(n.xz * 3.0) * 0.12;
      vec3 tone = mix(vec3(0.78, 0.60, 0.42), vec3(0.42, 0.52, 0.62), 0.5 + 0.5 * sin(lat * 16.0));
      tone = mix(tone, vec3(0.92, 0.88, 0.80), smoothstep(0.62, 0.9, fbm2(vec2(lat * 8.0, n.x * 2.0))));
      float diff = max(dot(n, sunDir), 0.0);
      float rim = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
      col = tone * (0.01 + diff * 1.0) + vec3(0.3, 0.55, 1.0) * rim * (0.15 + diff * 0.8);
    }
  }
  if (planetT > 1e5 && b < 0.0) {
    col += vec3(0.25, 0.5, 1.0) * exp(-(length(oc - rd * b) - r) / (r * 0.06)) * 0.4;
  }
  // Rings.
  float denom = dot(rd, ringN);
  if (abs(denom) > 1e-4) {
    float tr = dot(pc - ro, ringN) / denom;
    if (tr > 0.0 && tr < planetT) {
      float rr = length(ro + rd * tr - pc) / r;
      if (rr > 1.35 && rr < 2.3) {
        float bands = 0.55 + 0.45 * noise2(vec2(rr * 18.0, 0.5));
        float edge = smoothstep(1.35, 1.45, rr) * (1.0 - smoothstep(2.15, 2.3, rr));
        float gap = 0.2 + 0.8 * smoothstep(0.0, 0.02, abs(rr - 1.85));
        vec3 q = ro + rd * tr - pc;
        float shadow = length(q - sunDir * min(dot(q, sunDir), 0.0)) / r;
        bands *= 0.06 + 0.94 * smoothstep(0.97, 1.03, shadow);
        vec3 ring = vec3(0.85, 0.76, 0.62) * bands * 0.55;
        col = mix(col, ring, edge * gap * 0.75);
      }
    }
  }
  hitT = 1e6;
  return ridges(ro, rd, col, false);
}

)"
// MSVC limits one string literal to 16 KB: the shader is split.
R"(
// Analytic slope of smooth value noise. Use two crossing wave trains with
// different speeds. Fade short waves first as the pixel footprint widens.
vec2 waveSlope(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  float a = hash12(i), b = hash12(i + vec2(1, 0));
  float c = hash12(i + vec2(0, 1)), d = hash12(i + vec2(1, 1));
  return 6.0 * f * (1.0 - f) * vec2(mix(b-a, d-c, u.y), mix(c-a, d-b, u.x));
}

vec3 waterNormal(vec2 p, float pixel, float strength) {
  mat2 turn = mat2(0.8, 0.6, -0.6, 0.8);
  vec2 swell = waveSlope(p * vec2(0.75, 2.2) - vec2(0.06, 0.34) * uTime);
  vec2 ripple = waveSlope(turn * p * vec2(3.0, 8.0) + vec2(0.3, 0.55) * uTime);
  vec2 slope = swell * vec2(0.42, 1.0) / (1.0 + pixel * 1.6) +
               (ripple * turn) * 0.65 / (1.0 + pixel * 6.0);
  return normalize(vec3(strength * slope.x, 1.0, strength * slope.y));
}

// ---------------------------------------------------------------- 3: lake
// Where the sun is in the sky photo (scene_textures.cpp turns it ahead).
const vec3 kDuskSun = vec3(0.125, 0.079, -0.99);

vec3 duskSky(vec3 rd) {
  vec3 sunDir = normalize(kDuskSun);
  float e = max(rd.y, 0.0);
  vec3 col = mix(vec3(1.0, 0.50, 0.22), vec3(0.62, 0.30, 0.42), smoothstep(0.0, 0.16, e));
  col = mix(col, vec3(0.10, 0.12, 0.30), smoothstep(0.12, 0.65, e));
  float s = max(dot(rd, sunDir), 0.0);
  col += vec3(1.0, 0.55, 0.25) * pow(s, 10.0) * 0.55;
  col += vec3(1.0, 0.80, 0.55) * smoothstep(0.9988, 0.9993, s) * 5.0;
  if (rd.y > 0.0) {
    vec2 uv = rd.xz / (rd.y + 0.06);
    float c = fbm2(uv * vec2(0.5, 1.6) + vec2(uTime * 0.008, 0.0));
    float cloud = smoothstep(0.52, 0.78, c) * smoothstep(0.0, 0.08, e) * (1.0 - smoothstep(0.35, 0.7, e));
    vec3 lit = mix(vec3(0.95, 0.50, 0.35), vec3(1.0, 0.75, 0.55), pow(s, 4.0));
    col = mix(col, lit * 0.85, cloud * 0.55);
  }
  return col;
}

// The sky and the hills along the horizon in direction [rd].
vec3 duskView(vec3 rd) {
  vec3 col = duskSky(rd);
  float az = atan(rd.x, -rd.z);
  vec2 ring = vec2(cos(az), sin(az));
  float far = 0.012 + 0.045 * fbm2(ring * 2.2 + 3.0);
  float nearRidge = 0.004 + 0.11 * pow(fbm2(ring * 3.5 + 11.0), 2.0) * (0.35 + 0.65 * abs(sin(az)));
  vec3 haze = duskSky(normalize(vec3(rd.x, 0.0, rd.z)));
  if (rd.y < far) col = mix(vec3(0.20, 0.10, 0.18), haze, 0.55);
  if (rd.y < nearRidge) col = mix(vec3(0.07, 0.035, 0.07), haze, 0.18);
  return col;
}

// The sky photo where there is one, else the drawn sky and hills.
vec3 lakeView(vec3 rd) {
  if (uHasSky == 0) return duskView(rd);
  vec3 sky = skyPhoto(rd);
  float glow = pow(max(dot(rd, normalize(kDuskSun)), 0.0), 4.0);
  return sky * mix(vec3(0.66, 0.52, 0.51), vec3(1.25, 0.62, 0.32), glow);
}

// Four short mooring posts outside the planks, one at each corner.
vec3 dockPosts(vec3 ro, vec3 rd, vec3 col, inout float hitT) {
  const float radius = 0.105;
  float top = uFloor + 0.48;
  float a = dot(rd.xz, rd.xz);
  for (int i = 0; i < 4; ++i) {
    vec2 center = vec2(i < 2 ? 1.32 : -1.32, (i % 2 == 0) ? -3.0 : 4.8);
    vec2 oc = ro.xz - center;
    float b = dot(oc, rd.xz);
    float disc = b*b - a * (dot(oc, oc) - radius*radius);
    if (disc < 0.0 || a < 1e-6) continue;
    float t = (-b - sqrt(disc)) / a;
    if (t <= 0.0 || t >= hitT) continue;
    vec3 p = ro + t * rd;
    if (p.y > top) {
      t = (top - ro.y) / rd.y;
      p = ro + t * rd;
      float r = length(p.xz - center);
      if (r > radius || t <= 0.0 || t >= hitT) continue;
      col = vec3(0.34, 0.18, 0.09) * (0.75 + 0.4 * noise2(vec2(r * 96.0, 0.0)));
    } else {
      vec2 n = (p.xz - center) / radius;
      float grain = noise2(n * 13.0 + p.y);
      float sun = max(dot(n, kDuskSun.xz), 0.0);
      col = vec3(0.16, 0.076, 0.043) * (0.4 + sun) * (0.55 + 0.8 * grain);
      col *= 0.35 + 0.65 * smoothstep(uFloor - 0.25, uFloor + 0.12, p.y);
    }
    hitT = t;
  }
  return col;
}

vec3 lake(vec3 ro, vec3 rd, out float hitT) {
  hitT = 1e6;
  vec3 sunDir = normalize(kDuskSun);
  if (rd.y > -0.0005) return lakeView(rd);
  // A wooden jetty under the viewer.
  float tDeck = (uFloor - ro.y) / rd.y;
  vec3 pd = ro + rd * tDeck;
  if (abs(pd.x) < 1.25 && pd.z > -3.2 && pd.z < 5.0) {
    hitT = tDeck;
    vec3 up = vec3(0, 1, 0);
    Tex tx = planeTex(pd, rd, tDeck, up, vec3(1, 0, 0), vec3(0, 0, 1), 1.6);
    vec3 wood = alb(0, tx) * 1.95;
    vec3 nn = bump(0, tx, up, vec3(1, 0, 0), vec3(0, 0, 1), 1.0);
    float edge = (1.0 - smoothstep(1.18, 1.25, abs(pd.x))) * smoothstep(-3.2, -3.1, pd.z);
    // The low sun picks out the grain.
    float grazing = clamp(1.0 + 4.0 * (dot(nn, sunDir) - dot(up, sunDir)), 0.4, 1.8);
    vec3 light = vec3(0.30, 0.22, 0.30) + vec3(1.0, 0.62, 0.38) * 0.75 * grazing;
    float shadow = abs(abs(pd.x - (pd.z + 3.0) * sunDir.x / sunDir.z) - 1.32);
    light *= 1.0 - 0.62 * (1.0 - smoothstep(0.08, 0.15, shadow)) * smoothstep(-3.1, -2.9, pd.z);
    return dockPosts(ro, rd, wood * light * mix(0.5, 1.0, edge), hitT);
  }
  // Water a little below the jetty.
  float t = (uFloor - 0.35 - ro.y) / rd.y;
  hitT = t;
  vec3 p = ro + rd * t;
  vec3 nrm = waterNormal(p.xz, footprint(t, rd.y), 0.065);
  vec3 refl = reflect(rd, nrm);
  refl.y = max(refl.y, 0.001);
  float fres = 0.04 + 0.96 * pow(1.0 - max(dot(-rd, nrm), 0.0), 5.0);
  vec3 col = mix(vec3(0.03, 0.025, 0.05), lakeView(normalize(refl)), 0.25 + 0.75 * fres);
  float spec = pow(max(dot(normalize(refl), sunDir), 0.0), 550.0);
  col += vec3(1.0, 0.54, 0.23) * spec * 3.5;
  vec2 delta = vec2(abs(p.x) - 1.32, min(abs(p.z + 3.0), abs(p.z - 4.8)));
  col *= 1.0 - 0.7 * exp(-dot(delta, delta) * 4.0);
  vec3 horizon = lakeView(normalize(vec3(rd.x, 0.0005, rd.z)));
  col = mix(col, horizon, 1.0 - exp(-t * 0.006));
  return dockPosts(ro, rd, col, hitT);
}

// ---------------------------------------------------------------- 4: loft
vec3 loftOutside(vec3 ro, vec3 rd) {
  if (uHasSky == 1) {
    if (rd.y >= -0.0005) return skyPhoto(rd);
    float t = (uFloor - 3.0 - ro.y) / rd.y;
    vec2 water = ro.xz + rd.xz * t;
    vec3 reflected = reflect(rd, waterNormal(water, footprint(t, rd.y), 0.13));
    reflected.y = abs(reflected.y);
    float depth = smoothstep(0.0, 0.23, -rd.y);
    return mix(skyPhoto(reflected), vec3(0.013, 0.095, 0.12), 0.78 * depth);
  }
  float e = rd.y;
  vec3 col = mix(vec3(0.95, 0.88, 0.78), vec3(0.45, 0.65, 0.95), smoothstep(-0.05, 0.6, e));
  float az = atan(rd.z, -rd.x);
  float skyline = 0.02 + 0.07 * step(0.4, hash11(floor(az * 30.0))) * hash11(floor(az * 30.0) + 3.0);
  if (e < skyline) col = mix(col, vec3(0.62, 0.66, 0.74), 0.7);
  if (e < -0.02) col = vec3(0.55, 0.6, 0.55);
  return col;
}

// The same window aperture drives the view, direct sun and the softened
// reflection on the varnished floor.
float loftWindow(vec2 w, vec2 halfSize, float aa) {
  float mull = max(lines(w.x / 1.3, 0.05, aa / 1.3),
                   lines(w.y / 1.2 + 0.5, 0.05, aa / 1.2));
  return rectMask(w, halfSize, aa) * (1.0 - mull);
}

vec3 loft(vec3 ro, vec3 rd, out float hitT) {
  float front = min(uScreenC.z - 1.0, -5.0);
  float back = 5.0;
  float halfW = max(5.0, uScreenS.x * 0.7 + 2.5);
  float top = uFloor + 3.6;
  vec3 n;
  float t = boxExit(ro, rd, vec3(-halfW, uFloor, front), vec3(halfW, top, back), n);
  hitT = t;
  vec3 p = ro + rd * t;
  float aa = footprint(t, dot(rd, n));
  // The window: most of the left wall.
  vec2 winC = vec2(-0.5, uFloor + 1.75);
  vec2 winH = vec2(2.6, 1.2);
  vec3 sunL = normalize(vec3(-1.0, 0.48, 0.42));  // towards the window
  vec3 albedo;
  vec3 emit = vec3(0.0);
  vec3 lamp = vec3(0.0);
  // Ambient occlusion from the nearest edges of the room.
  float dx = halfW - abs(p.x);
  float dyF = p.y - uFloor;
  float dyC = top - p.y;
  float dzF = p.z - front;
  float dzB = back - p.z;
  float ao;
  int mat = 1;
  vec3 ua = vec3(1, 0, 0);
  vec3 va = vec3(0, -1, 0);
  float metres = 2.5;
  float bumps = 0.6;
  if (n.y > 0.5) va = vec3(0, 0, 1);
  else if (n.y < -0.5) va = vec3(0, 0, 1);
  else if (abs(n.x) > 0.5) ua = vec3(0, 0, 1);
  if (n.y > 0.5) {
    mat = 0;
    metres = 2.0;
    bumps = 1.0;
    albedo = alb(0, planeTex(p, rd, t, n, ua, va, metres)) * 0.86;
    // A rug in front of the viewer.
    vec2 rugP = vec2(p.x, p.z + 0.9);
    float rug = rectMask(rugP, vec2(1.7, 1.9), 0.02 + aa);
    float border = 1.0 - rectMask(rugP, vec2(1.60, 1.80), aa);
    vec3 weave = alb(3, planeTex(p, rd, t, n, ua, va, 0.7)) * vec3(0.19, 0.31, 0.39);
    albedo = mix(albedo, weave * mix(vec3(1.0), vec3(2.25, 1.6, 1.2), border), rug);
    if (rug > 0.5) mat = 3;
    ao = 0.22 + 0.78 * smoothstep(0.0, 0.55, min(min(dx, dzF), dzB));
    ao *= 1.0 - 0.42 * rectMask(rugP, vec2(1.73, 1.93), 0.035 + aa) * (1.0 - rug);
    if (rd.x < -0.05) {
      vec3 reflection = reflect(rd, n);
      vec3 q = p + reflection * ((-halfW - p.x) / reflection.x);
      emit += vec3(0.10, 0.13, 0.16) * loftWindow(q.zy - winC, winH, 0.36) *
              (1.0 - rug) * (1.0 + rd.y);
    }
  } else if (n.y < -0.5) {
    Tex ceiling = planeTex(p, rd, t, n, ua, va, metres);
    albedo = vec3(0.86, 0.84, 0.80) * detail(alb(1, ceiling), vec3(0.494, 0.446, 0.367));
    // Wooden beams across the room.
    float beam = rectMask(vec2(fract(p.z / 1.4 + 0.5) - 0.5, 0.0), vec2(0.08, 1.0), aa / 1.4 + 0.01);
    albedo = mix(albedo, alb(0, planeTex(p, rd, t, n, va, ua, 2.0)) * 0.8, beam);
    ao = smoothstep(0.0, 0.8, min(min(dx, dzF), dzB)) * 0.45 + 0.55;
  } else {
    albedo = vec3(0.80, 0.76, 0.70) *
             detail(alb(1, planeTex(p, rd, t, n, ua, va, metres)), vec3(0.494, 0.446, 0.367));
    if (dyF < 0.12) albedo = vec3(0.13, 0.082, 0.052);  // skirting
    float corner = abs(n.x) > 0.5 ? min(dzF, dzB) : dx;
    ao = (0.42 + 0.58 * smoothstep(0.0, 0.85, min(dyF, dyC))) *
         (0.38 + 0.62 * smoothstep(0.0, 0.72, corner));
    if (n.x > 0.5) {
      vec2 w = vec2(p.z, p.y) - winC;
      float glass = rectMask(w, winH, 0.01 + aa);
      if (glass > 0.0) {
        float pane = loftWindow(w, winH, 0.01 + aa);
        emit += loftOutside(ro, rd) * 1.8 * pane;
        albedo = mix(albedo, vec3(0.065, 0.052, 0.048), glass) * (1.0 - pane);
      }
    } else if (n.z > 0.5) {
      // Recessed brick flanked by vertical oak slats and warm up/down lights.
      if (dyF >= 0.12) {
        mat = 2;
        metres = 2.0;
        bumps = 1.0;
        albedo = alb(2, planeTex(p, rd, t, n, ua, va, metres)) * vec3(0.68, 0.55, 0.48);
        float edge = halfW * 0.64 - abs(p.x);
        ao *= 1.0 - 0.65 * exp(-abs(edge) * 8.0);
        if (edge < 0.0) {
          mat = 0;
          float gap = lines(edge / 0.095, 0.18, aa / 0.095);
          albedo = alb(0, planeTex(p, rd, t, n, ua, va, metres)) *
                   vec3(0.40, 0.33, 0.28) * (1.0 - 0.94 * gap);
          vec2 q = vec2(abs(p.x) - halfW * 0.81, dyF - 1.83);
          float housing = rectMask(q, vec2(0.10, 0.20), aa);
          float height = abs(q.y) - 0.20;
          float spread = max(0.0, height);
          float cone = 1.0 - smoothstep(0.04 + spread * 0.22, 0.13 + spread * 0.50, abs(q.x));
          vec3 warm = vec3(1.0, 0.52, 0.21);
          lamp = warm * cone * smoothstep(-aa, aa, height) * 7.0 / (1.0 + 2.8 * height * height);
          albedo = mix(albedo, vec3(0.022, 0.018, 0.015), housing);
          emit += warm * rectMask(vec2(q.x, height), vec2(0.087, 0.012), aa) * 1.8;
        }
      }
    } else if (n.x < -0.5) {
      // Two framed prints on the right wall.
      for (int i = 0; i < 2; i++) {
        vec2 c = vec2(-1.6 + float(i) * 2.2, uFloor + 1.75);
        vec2 q = vec2(p.z, p.y) - c;
        float frame = rectMask(q, vec2(0.55, 0.4), 0.01 + aa);
        float art = rectMask(q, vec2(0.48, 0.33), 0.01 + aa);
        vec3 paint = i == 0 ? mix(vec3(0.75, 0.45, 0.30), vec3(0.25, 0.40, 0.50), smoothstep(-0.2, 0.2, q.y + 0.1 * sin(q.x * 6.0)))
                            : mix(vec3(0.85, 0.80, 0.65), vec3(0.30, 0.45, 0.35), smoothstep(0.1, -0.1, length(q - vec2(0.1, 0.05)) - 0.18));
        albedo = mix(albedo, vec3(0.12, 0.09, 0.07), frame);
        albedo = mix(albedo, paint, art);
      }
    }
  }
  bool windowWall = n.x > 0.5;
  n = bump(mat, planeTex(p, rd, t, n, ua, va, mat == 3 ? 0.7 : metres), n, ua, va, bumps);
  vec3 light = vec3(0.18, 0.145, 0.115) * ao + lamp;
  if (!windowWall) {
    float s = (-halfW - p.x) / sunL.x;
    vec3 q = p + sunL * s;
    float sun = loftWindow(q.zy - winC, winH, aa + 0.007 * s) * max(dot(n, sunL), 0.0);
    light += vec3(1.0, 0.76, 0.47) * sun * 3.0;
    vec3 toWindow = vec3(-halfW, winC.y, winC.x) - p;
    float sky = max(dot(n, normalize(toWindow)), 0.0) / (1.0 + 0.045 * dot(toWindow, toWindow));
    light += vec3(0.46, 0.62, 0.85) * sky * ao;
  }
  light += screenLight(p, n) * uScreenLight * 0.25;
  return albedo * light + emit;
}

)"
R"(
// ---------------------------------------------------------------- 5: aurora
vec3 auroraSky(vec3 rd, bool reflected) {
  float e = rd.y;
  vec3 col = mix(vec3(0.020, 0.040, 0.075), vec3(0.003, 0.006, 0.018), smoothstep(0.0, 0.6, e));
  // Sparse stars.
  vec3 c = floor(rd * 120.0);
  float h = hash13(c);
  if (!reflected && h > 0.982 && e > 0.03) {
    vec3 sp = normalize((c + hash33(c) * 0.8 + 0.1) / 120.0);
    float d = length(rd - sp);
    float size = max(gPix * 1.1, 0.0007);
    col += vec3(0.85, 0.9, 1.0) * (0.25 + 1.2 * (h - 0.982) / 0.018) * exp(-d * d / (size * size));
  }
  vec3 moon = normalize(vec3(-0.55, 0.38, -0.74));
  float m = dot(rd, moon);
  col += vec3(0.9, 0.92, 1.0) * (smoothstep(0.99955, 0.99975, m) * 3.0 + pow(max(m, 0.0), 60.0) * 0.08);
  float fade = smoothstep(0.03, 0.16, e) * (1.0 - smoothstep(0.6, 0.98, e));
  if (fade > 0.0) {
    vec3 acc = vec3(0.0);
    float rays = 0.35 + 0.65 * noise2(vec2(rd.x * 52.0 + uTime * 0.12, rd.z * 18.0));
    for (int i = 0; i < 11; i++) {
      float layer = float(i) / 10.0;
      float h = 1.0 + layer * 0.9;
      vec2 q = rd.xz / (e + 0.04) * h;
      // A thin ribbon that winds across the sky, streaked by vertical rays.
      float drift = q.x + uTime * 0.045;
      float wind = q.y + 1.15 * sin(drift * 1.1) + 0.9 * noise2(vec2(drift * 1.7, 3.0));
      vec2 bands = (wind + vec2(3.6, 6.7)) / vec2(0.42, 0.68);
      float ribbon = dot(exp(-bands * bands), vec2(1.0, 0.55));
      if (ribbon < 0.01) continue;
      float band = ribbon * rays * (1.0 - layer);
      vec3 tint = mix(vec3(0.08, 1.0, 0.51), vec3(0.56, 0.22, 1.0), smoothstep(0.12, 0.85, layer));
      acc += tint * band;
    }
    col += acc * fade * 0.16;
  }
  return col;
}

vec3 aurora(vec3 ro, vec3 rd, out float hitT) {
  hitT = 1e6;
  float bank = rd.y + (ro.y - uFloor) / 85.0;
  if (bank >= 0.0) {
    vec3 col = ridges(ro, rd, auroraSky(rd, false), true);
    if (bank > 0.075) return col;
    // Conifers at the waterline.
    vec2 dir = normalize(rd.xz + ro.xz / 85.0);
    float grove = noise2(dir * 14.0);
    float tree = atan(dir.x, dir.y) * (704.0 / 6.2831853);
    float h = 0.006 + grove * (0.018 + 0.048 * hash11(floor(tree)));
    float tip = h * (1.0 - 1.6 * abs(fract(tree) - 0.5)) + 0.009 * noise2(dir * 110.0);
    return mix(col, vec3(0.003, 0.009, 0.014), smoothstep(-gPix, gPix, tip - bank));
  }
  float t = (uFloor - ro.y) / rd.y;
  hitT = t;
  vec3 p = ro + rd * t;
  vec3 up = vec3(0, 1, 0);
  Tex tx = planeTex(p, rd, t, up, vec3(1, 0, 0), vec3(0, 0, 1), 2.5);
  vec3 nrm = bump(0, tx, up, vec3(1, 0, 0), vec3(0, 0, 1), 1.2);
  vec3 moon = normalize(vec3(-0.55, 0.38, -0.74));
  vec3 snow = vec3(0.60, 0.68, 0.82) * detail(albLarge(0, tx, p.xz), vec3(0.378, 0.377, 0.386));
  vec3 light = vec3(0.018, 0.028, 0.045) + vec3(0.10, 0.11, 0.14) * max(dot(nrm, moon), 0.0) +
               vec3(0.007, 0.035, 0.02);  // green glow from the sky
  vec3 col = snow * light + screenLight(p, nrm) * uScreenLight * 0.05;
  // Snow blown off the smoother lake ice in patches. Filter the shoreline
  // and normal detail as they become subpixel at grazing angles.
  if (length(p.xz) < 3.0) return col;
  float coast = 4.8 + 3.5 * fbm2(p.xz * 0.35);
  float ice = smoothstep(coast - 1.5, coast + 0.5, length(p.xz));
  vec3 reflection = reflect(rd, normalize(mix(up, nrm, 0.12 * exp(-t * 0.025))));
  vec3 lake = vec3(0.008, 0.018, 0.032) + 0.42 * auroraSky(reflection, true);
  lake += vec3(0.013, 0.024, 0.034) * noise2(p.xz * vec2(0.5, 1.7)) * exp(-t * 0.055);
  return mix(col, lake, ice) * (1.0 - 0.7 * smoothstep(54.0, 85.0, t));
}

)"
// MSVC limits one string literal to 16 KB: the shader is split.
R"(// ---------------------------------------------------------------- 6: city
// [moonlight] 0 leaves the moon out (its reflection in the terrace would
// look like a stain).
vec3 citySky(vec3 rd, float moonlight) {
  float e = rd.y;
  vec3 col = mix(vec3(0.20, 0.10, 0.09), vec3(0.06, 0.05, 0.10), smoothstep(0.0, 0.15, e));
  col = mix(col, vec3(0.010, 0.014, 0.035), smoothstep(0.1, 0.7, e));
  vec3 moon = normalize(vec3(0.5, 0.42, -0.75));
  float m = dot(rd, moon);
  col += vec3(1.0, 0.95, 0.85) * moonlight *
         (smoothstep(0.99950, 0.99972, m) * 3.0 + pow(max(m, 0.0), 80.0) * 0.06);
  return col;
}

// Buildings of one band of the skyline: [cell] radians per building.
vec3 skyline(vec3 rd, float cell, float minH, float maxH, float shade, inout bool hit) {
  float az = atan(rd.x, -rd.z) + 3.14159265;
  float id = floor(az / cell);
  float h = hash11(id * 1.37 + cell * 91.0);
  if (h < 0.12) return vec3(0.0);
  float height = mix(minH, maxH, pow(hash11(id * 4.11 + cell * 17.0), 1.6));
  float within = fract(az / cell);
  // Gaps between buildings.
  if (within < 0.06 || within > 0.94) return vec3(0.0);
  if (rd.y > height) return vec3(0.0);
  hit = true;
  vec3 body = vec3(0.012, 0.014, 0.022) * shade;
  // Windows: lit at random, warm or cool, as a soft average when tiny.
  float cols = 7.0;
  float rows = floor(height / (cell * 0.55)) + 4.0;
  vec2 wuv = vec2(within * cols, rd.y / height * rows);
  vec2 wid = floor(wuv);
  float lit = step(0.52, hash12(wid + id * 13.0));
  vec3 warm = mix(vec3(1.0, 0.70, 0.38), vec3(0.65, 0.80, 1.0), step(0.75, hash12(wid + id * 7.0)));
  float pixels = (cell / cols) / gPix;
  vec2 f = fract(wuv) - 0.5;
  float pane = rectMask(f, vec2(0.30, 0.28), 0.5 / max(pixels, 0.5));
  float detail = smoothstep(2.0, 5.0, pixels);
  float glow = mix(0.20, pane * lit, detail);
  return body + warm * glow * 0.9 * shade;
}

vec3 city(vec3 ro, vec3 rd, out float hitT) {
  hitT = 1e6;
  // The photo of a real skyline, where there is one.
  if (uHasSky == 1 && rd.y > -0.0005) {
    // Sharpen only the skyline. The moving reflections below need the
    // standard filter to avoid flickering as the water normal changes.
    vec2 uv = vec2(uSkyFront + atan(rd.x, -rd.z) / 6.2831853,
                   acos(clamp(rd.y, 0.0, 1.0)) / 1.5707963);
    return invAces(min(photoDetail(uSky, uv), vec3(0.99))) / gExposure;
  }
  vec3 sky = citySky(rd, 1.0);
  if (rd.y > -0.0005) {
    bool hit = false;
    vec3 nearB = skyline(rd, 0.055, 0.03, 0.20, 1.0, hit);
    if (hit) return nearB + sky * 0.12;
    vec3 farB = skyline(rd, 0.022, 0.01, 0.07, 0.6, hit);
    if (hit) return mix(farB, sky, 0.45);
    return sky;
  }
  // The terrace, then the river below its glass railing.
  float t = (uFloor - ro.y) / rd.y;
  vec3 p = ro + rd * t;
  float r = length(p.xz);
  const float kEdge = 6.0;
  if (r < kEdge) {
    hitT = t;
    float aa = footprint(t, rd.y);
    vec3 up = vec3(0, 1, 0);
    Tex tx = planeTex(p, rd, t, up, vec3(1, 0, 0), vec3(0, 0, 1), 2.0);
    vec3 col = alb(0, tx) * vec3(0.075, 0.085, 0.13);
    // Polished stone: the city mirrored, a little blurred by the bumps.
    vec3 refl = reflect(rd, bump(0, tx, up, vec3(1, 0, 0), vec3(0, 0, 1), 0.25));
    bool hit = false;
    vec3 mirrored;
    if (uHasSky == 1) {
      mirrored = skyPhoto(normalize(vec3(refl.x, max(refl.y, 0.001), refl.z)));
    } else {
      mirrored = skyline(refl, 0.055, 0.03, 0.20, 1.0, hit);
      if (!hit) mirrored = citySky(refl, 0.0);
    }
    float fres = 0.05 + 0.6 * pow(1.0 - max(-rd.y, 0.0), 5.0);
    col += mirrored * fres * 0.85;
    col += screenLight(p, up) * uScreenLight * 0.065;
    // A warm light strip along the foot of the railing.
    float strip = abs(r - (kEdge - 0.1));
    col += vec3(1.0, 0.57, 0.25) * (0.055 * exp(-strip * 4.0) +
           0.75 * (1.0 - smoothstep(0.012, 0.012 + aa, strip)));
    return col;
  }
  // Vertical streaks of light on the river come from the same skyline.
  float waterT = (uFloor - 4.0 - ro.y) / rd.y;
  vec2 water = ro.xz + rd.xz * waterT;
  vec3 normal = waterNormal(water * 0.45, footprint(waterT, rd.y) * 0.45, 0.12);
  vec3 mirror = reflect(rd, normal);
  mirror.y = abs(mirror.y);
  bool building = false;
  vec3 lights = uHasSky == 1 ? skyPhoto(mirror) :
                skyline(mirror, 0.055, 0.03, 0.20, 1.0, building) + sky * 0.2;
  vec3 below = vec3(0.003, 0.007, 0.016) + lights * (0.16 + 0.62 * exp(rd.y * 21.0));

  // Intersect the circular balustrade in world space so the cap and the
  // joints between panes move consistently as the viewer leans.
  vec2 dir = normalize(rd.xz);
  float b = dot(ro.xz, dir);
  float tr = (sqrt(max(0.0, b*b + kEdge*kEdge - dot(ro.xz, ro.xz))) - b) / length(rd.xz);
  vec3 rail = ro + rd * tr;
  float y = rail.y - uFloor;
  float aa = gPix * tr;
  if (y > 1.07 + aa) return below;
  float panel = atan(rail.x, -rail.z) * (20.0 / 6.2831853);
  float joint = 1.0 - smoothstep(0.004, 0.004 + aa * 0.53, abs(fract(panel) - 0.5));
  float cap = 1.0 - smoothstep(0.02, 0.02 + aa, abs(y - 1.05));
  vec3 metal = vec3(0.008, 0.011, 0.019) + vec3(0.13, 0.16, 0.23) *
               smoothstep(1.05, 1.07, y);
  vec3 glass = below * vec3(0.72, 0.86, 0.92) + vec3(0.004, 0.009, 0.014);
  glass += vec3(0.15, 0.07, 0.025) * exp(-y * 9.0);
  return mix(mix(below, glass, 1.0 - smoothstep(1.05, 1.07, y)), metal, max(cap, joint));
}

// ---------------------------------------------------------------- 7: beach
// Where the sun is in the sky photo (behind, to the left).
const vec3 kDaySun = vec3(-0.436, 0.438, 0.786);

vec3 daySky(vec3 rd) {
  vec3 sunDir = normalize(kDaySun);
  float e = max(rd.y, 0.0);
  vec3 col = mix(vec3(0.60, 0.76, 0.92), vec3(0.12, 0.36, 0.82), smoothstep(0.0, 0.45, e));
  float s = max(dot(rd, sunDir), 0.0);
  col += vec3(1.0, 0.95, 0.85) * (pow(s, 8.0) * 0.35 + smoothstep(0.9993, 0.9996, s) * 8.0);
  if (rd.y > 0.0) {
    vec2 uv = rd.xz / (rd.y + 0.1);
    float c = fbm2(uv * 0.7 + vec2(uTime * 0.01, 0.0));
    float cloud = smoothstep(0.5, 0.75, c) * smoothstep(0.0, 0.12, e);
    vec3 cl = mix(vec3(0.78, 0.80, 0.86), vec3(1.0), smoothstep(0.5, 0.8, c) * 0.6 + pow(s, 3.0) * 0.4);
    col = mix(col, cl, cloud * 0.85);
  }
  return col;
}

vec3 beach(vec3 ro, vec3 rd, out float hitT) {
  if (uHasSky == 1) return landscape(ro, rd, hitT);
  // Fallback for installations with just the original sand materials.
  hitT = 1e6;
  vec3 sunDir = normalize(kDaySun);
  if (rd.y > -0.0005) return daySky(rd);
  float t = (uFloor - ro.y) / rd.y;
  hitT = t;
  vec3 p = ro + rd * t;
  float shore = -6.3 + 1.3 * sin(p.x * 0.20) + 0.65 * sin(p.x * 0.47 + 1.0);
  float pixel = footprint(t, rd.y);
  float tide = 0.64 * sin(uTime * 0.64 + p.x * 0.21) + 0.38 * noise2(p.xz * 0.6);
  float depth = shore + tide - p.z;
  vec3 horizon = daySky(normalize(vec3(rd.x, 0.0005, rd.z)));
  vec3 col = vec3(0.0);
  float edge = 0.18 + min(pixel, 0.45);
  if (depth < edge) {
    // Sand, darker where it is wet.
    vec3 up = vec3(0, 1, 0);
    Tex tx = planeTex(p, rd, t, up, vec3(1, 0, 0), vec3(0, 0, 1), 1.5);
    float wet = 1.0 - smoothstep(0.55, 2.25, p.z - shore + 0.65 * noise2(p.xz * 0.95));
    vec3 nrm = bump(wet > 0.5 ? 1 : 0, tx, up, vec3(1, 0, 0), vec3(0, 0, 1), 1.0);
    vec3 sand = albLarge(0, tx, p.xz) * vec3(1.43, 1.29, 1.22);
    sand = mix(sand, alb(1, tx) * 1.3, wet);
    vec3 light = vec3(0.35, 0.42, 0.55) + vec3(1.0, 0.92, 0.80) * max(dot(nrm, sunDir), 0.0) * 1.1;
    vec3 refl = reflect(rd, normalize(mix(vec3(0, 1, 0), nrm, 0.12)));
    col = mix(sand * light, daySky(refl), 0.55 * wet * wet * pow(1.0 + rd.y, 3.0));
  }
  if (depth > -edge) {
    vec3 nrm = waterNormal(p.xz, pixel, 0.16);
    vec3 refl = reflect(rd, nrm);
    refl.y = abs(refl.y);
    float fres = 0.025 + 0.8 * pow(1.0 - clamp(dot(-rd, nrm), 0.0, 1.0), 5.0);
    vec3 water = mix(vec3(0.055, 0.32, 0.30), vec3(0.006, 0.065, 0.15), smoothstep(0.0, 14.0, depth));
    vec3 sea = mix(water * (0.55 + max(dot(nrm, sunDir), 0.0)), daySky(refl), fres);
    sea += vec3(1.0, 0.95, 0.85) * pow(max(dot(refl, sunDir), 0.0), 210.0) * 3.0;
    col = mix(col, sea, smoothstep(-edge, edge, depth));
  }
  if (depth > -0.5 && depth < 9.0) {
    // Broken wave crests and foam carried back off the beach.
    float wash = fbm2(p.xz * vec2(1.4, 2.6) - vec2(0.0, uTime * 0.45));
    float crest = sin(depth * 1.7 + uTime * 1.1 + wash * 3.0 + p.x * 0.28);
    float foam = 1.0 - smoothstep(0.02, 0.5, abs(depth + wash * 0.5 - 0.34));
    foam += smoothstep(0.62, 1.0, crest) * (1.0 - smoothstep(2.0, 8.0, depth)) *
            smoothstep(-0.15, 0.75, depth);
    col = mix(col, vec3(1.12, 1.21, 1.22), min(foam, 1.0) * smoothstep(0.24, 0.72, wash));
  }
  return mix(col, horizon, 1.0 - exp(-t * 0.004));
}

// ---------------------------------------------------------------- 8: light
vec3 lightScene(vec3 ro, vec3 rd, out float hitT) {
  hitT = 1e6;
  vec3 sky = mix(vec3(1.12, 1.12, 1.14), vec3(0.64, 0.81, 1.08), smoothstep(0.0, 0.8, rd.y));
  if (rd.y > -0.002) return sky;
  float t = (uFloor - ro.y) / rd.y;
  hitT = t;
  vec3 p = ro + rd * t;
  float aa = footprint(t, rd.y);
  float r = length(p.xz);
  Tex tx = planeTex(p, rd, t, vec3(0, 1, 0), vec3(1, 0, 0), vec3(0, 0, 1), 1.6);
  vec3 normal = bump(0, tx, vec3(0, 1, 0), vec3(1, 0, 0), vec3(0, 0, 1), 0.45);
  vec3 col = vec3(0.80, 0.80, 0.82) * detail(alb(0, tx), vec3(0.442, 0.337, 0.193));
  vec3 window = normalize(vec3(-0.9, 0.48, -0.45));
  float sheen = pow(max(dot(reflect(rd, normal), window), 0.0), 12.0);
  col += vec3(0.82, 0.72, 0.56) * sheen + screenLight(p, normal) * uScreenLight * 0.45;
  // Soft shadow under the screen and around the viewer.
  vec2 s = (p.xz - vec2(uScreenC.x, uScreenC.z)) / vec2(uScreenS.x * 0.6 + 0.3, 0.6);
  col *= 1.0 - 0.38 * exp(-dot(s, s));
  col *= 1.0 - 0.12 * exp(-r * r / 0.4);
  float rings = 1.0 - smoothstep(0.01, 0.01 + aa, abs(r - 2.2));
  col = mix(col, vec3(0.70, 0.72, 0.76), rings * 0.6);
  return mix(sky, col, exp(-t * 0.02));
}

vec3 beam(vec3 ro, vec3 rd, float sceneT) {
  vec3 ab = uBeamB - uBeamA;
  vec3 w0 = ro - uBeamA;
  float b = dot(rd, ab), c = dot(ab, ab), d = dot(rd, w0), e = dot(ab, w0);
  float den = c - b * b;
  if (den < 1e-8) return vec3(0.0);
  float s = clamp((e - b * d) / den, 0.0, 1.0);
  vec3 q = uBeamA + ab * s;
  float t = max(dot(q - ro, rd), 0.0);
  if (t > sceneT) return vec3(0.0);
  float dist = length(ro + rd * t - q);
  // At least a pixel wide, or it flickers at the reduced scene resolution.
  float r = max(0.002 + t * 0.0006, gPix * t);
  float core = smoothstep(r, r * 0.3, dist);
  float glow = exp(-dist / (r * 3.0)) * 0.3;
  return vec3(0.45, 0.75, 1.0) * (core * 1.5 + glow) * mix(1.0, 0.3, s);
}

// Linear light to sRGB, for a target that does not encode it itself.
vec3 encode(vec3 c) {
  if (uEncode == 0) return c;
  return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

void main() {
  vec3 rd = normalize(uRot * vec3(mix(uTan.x, uTan.y, vUv.x), mix(uTan.z, uTan.w, vUv.y), -1.0));
  gPix = max(length(fwidth(rd)), 1e-5);
  gDx = dFdx(rd);
  gDy = dFdy(rd);
  vec3 ro = uEye;
  float t = 1e6;
  if (uEnv < 1 || uEnv > 8) {
    // Black: nothing but the ray, and no dither (it would show as grey).
    vec3 ray = uBeam == 1 ? aces(beam(ro, rd, t) * 0.9) : vec3(0.0);
    float alpha = uPassthrough == 1 ? clamp(max(ray.r, max(ray.g, ray.b)), 0.0, 1.0) : 1.0;
    fragColor = vec4(encode(ray), alpha);
    return;
  }
  const float kExposure[9] = float[9](0.9, 1.5, 1.0, 1.05, 0.95, 1.3, 1.35, 0.8, 0.40);
  gExposure = kExposure[uEnv];
  vec3 col;
  if (uEnv == 1) col = cinema(ro, rd, t);
  else if (uEnv == 2) col = space(ro, rd, t);
  else if (uEnv == 3) col = lake(ro, rd, t);
  else if (uEnv == 4) col = loft(ro, rd, t);
  else if (uEnv == 5) col = aurora(ro, rd, t);
  else if (uEnv == 6) col = city(ro, rd, t);
  else if (uEnv == 7) col = beach(ro, rd, t);
  else col = lightScene(ro, rd, t);
  if (uBeam == 1) col += beam(ro, rd, t);
  col = aces(col * gExposure);
  col += (hash12(gl_FragCoord.xy + fract(uTime) * 61.0) - 0.5) / 255.0;
  fragColor = vec4(encode(max(col, 0.0)), 1.0);
}
)";

}  // namespace

struct EnvironmentRenderer::Functions {
  // Uniform locations and texture units stay fixed for this linked program.
  struct Uniforms {
    GLint rot, eye, tan, env, passthrough, floor, screenC, screenS, screenLight;
    GLint beam, beamA, beamB, time, encode, hasSky, skyFront;
  } uniforms{};

  GLuint(APIENTRY* CreateShader)(GLenum) = nullptr;
  void(APIENTRY* ShaderSource)(GLuint, GLsizei, const GLchar* const*, const GLint*) = nullptr;
  void(APIENTRY* CompileShader)(GLuint) = nullptr;
  void(APIENTRY* GetShaderiv)(GLuint, GLenum, GLint*) = nullptr;
  void(APIENTRY* GetShaderInfoLog)(GLuint, GLsizei, GLsizei*, GLchar*) = nullptr;
  void(APIENTRY* DeleteShader)(GLuint) = nullptr;
  GLuint(APIENTRY* CreateProgram)() = nullptr;
  void(APIENTRY* AttachShader)(GLuint, GLuint) = nullptr;
  void(APIENTRY* LinkProgram)(GLuint) = nullptr;
  void(APIENTRY* GetProgramiv)(GLuint, GLenum, GLint*) = nullptr;
  void(APIENTRY* GetProgramInfoLog)(GLuint, GLsizei, GLsizei*, GLchar*) = nullptr;
  void(APIENTRY* DeleteProgram)(GLuint) = nullptr;
  void(APIENTRY* UseProgram)(GLuint) = nullptr;
  GLint(APIENTRY* GetUniformLocation)(GLuint, const GLchar*) = nullptr;
  void(APIENTRY* Uniform1i)(GLint, GLint) = nullptr;
  void(APIENTRY* Uniform1f)(GLint, GLfloat) = nullptr;
  void(APIENTRY* Uniform2f)(GLint, GLfloat, GLfloat) = nullptr;
  void(APIENTRY* Uniform3fv)(GLint, GLsizei, const GLfloat*) = nullptr;
  void(APIENTRY* Uniform4f)(GLint, GLfloat, GLfloat, GLfloat, GLfloat) = nullptr;
  void(APIENTRY* UniformMatrix3fv)(GLint, GLsizei, GLboolean, const GLfloat*) = nullptr;
  void(APIENTRY* GenVertexArrays)(GLsizei, GLuint*) = nullptr;
  void(APIENTRY* BindVertexArray)(GLuint) = nullptr;
  void(APIENTRY* DeleteVertexArrays)(GLsizei, const GLuint*) = nullptr;
  void(APIENTRY* ActiveTexture)(GLenum) = nullptr;
  void(APIENTRY* GenerateMipmap)(GLenum) = nullptr;

  template <typename T>
  bool Load(T* out, const char* name) {
    *out = reinterpret_cast<T>(GlContext::GetProcAddress(nullptr, name));
    return *out != nullptr;
  }

  bool LoadAll() {
    return Load(&CreateShader, "glCreateShader") && Load(&ShaderSource, "glShaderSource") &&
           Load(&CompileShader, "glCompileShader") && Load(&GetShaderiv, "glGetShaderiv") &&
           Load(&GetShaderInfoLog, "glGetShaderInfoLog") &&
           Load(&DeleteShader, "glDeleteShader") && Load(&CreateProgram, "glCreateProgram") &&
           Load(&AttachShader, "glAttachShader") && Load(&LinkProgram, "glLinkProgram") &&
           Load(&GetProgramiv, "glGetProgramiv") &&
           Load(&GetProgramInfoLog, "glGetProgramInfoLog") &&
           Load(&DeleteProgram, "glDeleteProgram") && Load(&UseProgram, "glUseProgram") &&
           Load(&GetUniformLocation, "glGetUniformLocation") &&
           Load(&Uniform1i, "glUniform1i") && Load(&Uniform1f, "glUniform1f") &&
           Load(&Uniform2f, "glUniform2f") && Load(&Uniform3fv, "glUniform3fv") &&
           Load(&Uniform4f, "glUniform4f") && Load(&UniformMatrix3fv, "glUniformMatrix3fv") &&
           Load(&GenVertexArrays, "glGenVertexArrays") &&
           Load(&BindVertexArray, "glBindVertexArray") &&
           Load(&DeleteVertexArrays, "glDeleteVertexArrays") &&
           Load(&ActiveTexture, "glActiveTexture") &&
           Load(&GenerateMipmap, "glGenerateMipmap");
  }
};

EnvironmentRenderer::~EnvironmentRenderer() {
  if (worker_.joinable()) {
    {
      std::lock_guard<std::mutex> lock(mutex_);
      cancelled_ = true;
    }
    changed_.notify_one();
    worker_.join();
  }
  DropTextures(textures_);
  DropTextures(upload_);
  if (fallback_colour_ != 0) glDeleteTextures(1, &fallback_colour_);
  if (fallback_normal_ != 0) glDeleteTextures(1, &fallback_normal_);
  if (f_ != nullptr) {
    if (program_ != 0) f_->DeleteProgram(program_);
    if (vertex_array_ != 0) f_->DeleteVertexArrays(1, &vertex_array_);
    delete f_;
  }
}

bool EnvironmentRenderer::Init(const std::string& fragment_source) {
  if (program_ != 0) return true;
  if (f_ == nullptr) f_ = new Functions();
  if (!f_->LoadAll()) {
    Log("environment: OpenGL 3.3 functions missing");
    return false;
  }
  auto compile = [&](GLenum type, const char* source) -> GLuint {
    const GLuint shader = f_->CreateShader(type);
    f_->ShaderSource(shader, 1, &source, nullptr);
    f_->CompileShader(shader);
    GLint ok = 0;
    f_->GetShaderiv(shader, CBGL_COMPILE_STATUS, &ok);
    if (!ok) {
      char info[2048] = {};
      f_->GetShaderInfoLog(shader, sizeof(info) - 1, nullptr, info);
      Log("environment: shader error: %s", info);
      f_->DeleteShader(shader);
      return 0;
    }
    return shader;
  };
  const GLuint vs = compile(CBGL_VERTEX_SHADER, kVertexShader);
  const GLuint fs = compile(CBGL_FRAGMENT_SHADER, fragment_source.empty()
                                                      ? kFragmentShader
                                                      : fragment_source.c_str());
  if (vs == 0 || fs == 0) {
    if (vs != 0) f_->DeleteShader(vs);
    if (fs != 0) f_->DeleteShader(fs);
    return false;
  }
  const GLuint program = f_->CreateProgram();
  f_->AttachShader(program, vs);
  f_->AttachShader(program, fs);
  f_->LinkProgram(program);
  f_->DeleteShader(vs);
  f_->DeleteShader(fs);
  GLint ok = 0;
  f_->GetProgramiv(program, CBGL_LINK_STATUS, &ok);
  if (!ok) {
    char info[2048] = {};
    f_->GetProgramInfoLog(program, sizeof(info) - 1, nullptr, info);
    Log("environment: link error: %s", info);
    f_->DeleteProgram(program);
    return false;
  }
  program_ = program;
  auto at = [&](const char* name) { return f_->GetUniformLocation(program_, name); };
  auto& u = f_->uniforms;
  u.rot = at("uRot");
  u.eye = at("uEye");
  u.tan = at("uTan");
  u.env = at("uEnv");
  u.passthrough = at("uPassthrough");
  u.floor = at("uFloor");
  u.screenC = at("uScreenC");
  u.screenS = at("uScreenS");
  u.screenLight = at("uScreenLight");
  u.beam = at("uBeam");
  u.beamA = at("uBeamA");
  u.beamB = at("uBeamB");
  u.time = at("uTime");
  u.encode = at("uEncode");
  u.hasSky = at("uHasSky");
  u.skyFront = at("uSkyFront");
  static const char* const kSamplers[kTextureSlots] = {
      "uSky", "uAlb0", "uAlb1", "uAlb2", "uAlb3", "uNor0", "uNor1", "uNor2", "uNor3"};
  f_->UseProgram(program_);
  for (int i = 0; i < kTextureSlots; i++) f_->Uniform1i(at(kSamplers[i]), i);
  f_->UseProgram(0);
  f_->GenVertexArrays(1, &vertex_array_);
  MakeFallbacks();
  Log("environment: ready");
  return true;
}

void EnvironmentRenderer::MakeFallbacks() {
  // BGRA: mid grey; a normal straight out of the surface.
  const uint8_t grey[4] = {150, 150, 150, 255};
  const uint8_t flat[4] = {255, 128, 128, 255};
  const uint8_t* pixels[2] = {grey, flat};
  GLuint* textures[2] = {&fallback_colour_, &fallback_normal_};
  for (int i = 0; i < 2; i++) {
    glGenTextures(1, textures[i]);
    glBindTexture(GL_TEXTURE_2D, *textures[i]);
    glTexImage2D(GL_TEXTURE_2D, 0, i == 0 ? CBGL_SRGB8_ALPHA8 : CBGL_RGBA8, 1, 1, 0, CBGL_BGRA,
                 GL_UNSIGNED_BYTE, pixels[i]);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
  }
  glBindTexture(GL_TEXTURE_2D, 0);
}

void EnvironmentRenderer::DropTextures(GLuint* textures) {
  for (int i = 0; i < kTextureSlots; i++) {
    if (textures[i] != 0) glDeleteTextures(1, &textures[i]);
    textures[i] = 0;
  }
}

void EnvironmentRenderer::StartDecode(int environment) {
  files_ = SceneImageFiles(environment);
  if (files_.empty()) return;
  decoding_ = environment;
  cancelled_ = decoded_ = decode_ok_ = false;
  GLint max_texture = 0;
  glGetIntegerv(GL_MAX_TEXTURE_SIZE, &max_texture);
  if (max_texture > 0) {
    for (auto& file : files_) file.max_width = std::min(file.max_width, max_texture);
  }
  worker_ = std::thread([this] {
    SceneImage image;
    bool ok = true;
    for (size_t i = 0; i < files_.size() && ok; i++) {
      ok = DecodeSceneImage(files_[i].path, files_[i].max_width, kUploadBytes, image, [&] {
        std::unique_lock<std::mutex> lock(mutex_);
        changed_.wait(lock, [this] { return cancelled_ || pending_.rows == 0; });
        if (cancelled_) return false;
        pending_file_ = i;
        std::swap(image, pending_);
        changed_.notify_one();
        return true;
      });
    }
    std::lock_guard<std::mutex> lock(mutex_);
    decode_ok_ = ok;
    decoded_ = true;
    changed_.notify_one();
  });
}

void EnvironmentRenderer::Upload(const SceneImageFile& file, const SceneImage& image) {
  glPixelStorei(CBGL_UNPACK_ROW_LENGTH, 0);
  glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
  GLuint& texture = upload_[file.slot];
  if (image.row == 0) {
    glGenTextures(1, &texture);
    glBindTexture(GL_TEXTURE_2D, texture);
    glTexImage2D(GL_TEXTURE_2D, 0, file.srgb ? CBGL_SRGB8_ALPHA8 : CBGL_RGBA8, image.width,
                 image.height, 0, CBGL_BGRA, GL_UNSIGNED_BYTE, nullptr);
    if (file.slot == kSkySlot) {
      Log("surroundings %d: panorama %dx%d", decoding_, image.width, image.height);
    }
  } else {
    glBindTexture(GL_TEXTURE_2D, texture);
  }
  glTexSubImage2D(GL_TEXTURE_2D, 0, 0, image.row, image.width, image.rows, CBGL_BGRA,
                  GL_UNSIGNED_BYTE, image.pixels.data());
  if (image.row + image.rows == image.height) {
    f_->GenerateMipmap(GL_TEXTURE_2D);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_REPEAT);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T,
                    file.slot == kSkySlot ? CBGL_CLAMP_TO_EDGE : GL_REPEAT);
    glTexParameterf(GL_TEXTURE_2D, CBGL_TEXTURE_MAX_ANISOTROPY, 8.0f);
    while (glGetError() != GL_NO_ERROR) {
    }
  }
  glBindTexture(GL_TEXTURE_2D, 0);
}

void EnvironmentRenderer::Update(int environment) {
  if (!ready() || textures_for_ == environment) return;
  if (textures_for_ >= 0) {
    DropTextures(textures_);
    textures_for_ = -1;
  }
  if (decoding_ >= 0) {
    std::unique_lock<std::mutex> lock(mutex_);
    if (decoding_ != environment) cancelled_ = true;
    if (pending_.rows != 0) {
      if (!cancelled_) Upload(files_[pending_file_], pending_);
      pending_.rows = 0;
      changed_.notify_one();
    }
    if (!decoded_) return;
    lock.unlock();
    worker_.join();
    pending_ = {};
    const int done = std::exchange(decoding_, -1);
    if (!cancelled_ && decode_ok_) {
      for (int i = 0; i < kTextureSlots; i++) textures_[i] = std::exchange(upload_[i], 0);
      textures_for_ = done;
      Log("surroundings %d: pictures shown", done);
      return;
    }
    DropTextures(upload_);
    if (!cancelled_) {
      Log("surroundings %d: pictures missing, drawn without them", done);
      failed_ = done;
    }
  }
  if (environment > kEnvNone && environment < kEnvPassthrough && environment != failed_) {
    StartDecode(environment);
  }
}

void EnvironmentRenderer::Preload(int environment) {
  Update(environment);
  while (decoding_ >= 0) {
    std::unique_lock<std::mutex> lock(mutex_);
    changed_.wait(lock, [this] { return pending_.rows != 0 || decoded_; });
    lock.unlock();
    Update(environment);
  }
}

void EnvironmentRenderer::Render(int width, int height, const EyeView& eye,
                                 const SceneInfo& scene, bool srgb_target) {
  if (program_ == 0) return;
  // Still loading a scene's pictures: black (they arrive within a second).
  const bool loading = decoding_ >= 0;
  glViewport(0, 0, width, height);
  glDisable(GL_SCISSOR_TEST);
  glDisable(GL_DEPTH_TEST);
  glDisable(GL_BLEND);
  f_->UseProgram(program_);
  f_->BindVertexArray(vertex_array_);
  const auto& u = f_->uniforms;
  const bool have = textures_for_ == scene.environment;
  for (int i = 0; i < kTextureSlots; i++) {
    GLuint texture = have ? textures_[i] : 0;
    if (texture == 0) texture = i >= NormalSlot(0) ? fallback_normal_ : fallback_colour_;
    f_->ActiveTexture(CBGL_TEXTURE0 + i);
    glBindTexture(GL_TEXTURE_2D, texture);
  }
  f_->UniformMatrix3fv(u.rot, 1, GL_FALSE, eye.rotation);
  f_->Uniform3fv(u.eye, 1, eye.position);
  f_->Uniform4f(u.tan, eye.tan_left, eye.tan_right, eye.tan_down, eye.tan_up);
  f_->Uniform1i(u.env, loading ? 0 : scene.environment);
  f_->Uniform1i(u.passthrough, scene.passthrough ? 1 : 0);
  f_->Uniform1f(u.floor, scene.floor_y);
  f_->Uniform3fv(u.screenC, 1, scene.screen_center);
  f_->Uniform2f(u.screenS, scene.screen_size[0], scene.screen_size[1]);
  f_->Uniform1f(u.screenLight, scene.screen_light);
  f_->Uniform1i(u.beam, scene.beam ? 1 : 0);
  f_->Uniform3fv(u.beamA, 1, scene.beam_from);
  f_->Uniform3fv(u.beamB, 1, scene.beam_to);
  f_->Uniform1f(u.time, scene.time);
  f_->Uniform1i(u.encode, srgb_target ? 0 : 1);
  f_->Uniform1i(u.hasSky, have && textures_[kSkySlot] != 0 ? 1 : 0);
  f_->Uniform1f(u.skyFront, SkyFront(scene.environment));
  glDrawArrays(GL_TRIANGLES, 0, 3);
  for (int i = kTextureSlots - 1; i >= 0; i--) {
    f_->ActiveTexture(CBGL_TEXTURE0 + i);
    glBindTexture(GL_TEXTURE_2D, 0);
  }
  f_->BindVertexArray(0);
  f_->UseProgram(0);
}

void EyeFromPose(const float q[4], const float position[3], float angle_left,
                 float angle_right, float angle_down, float angle_up, EyeView* eye) {
  const float x = q[0], y = q[1], z = q[2], w = q[3];
  // Column-major rotation matrix of the quaternion.
  float* m = eye->rotation;
  m[0] = 1 - 2 * (y * y + z * z);
  m[1] = 2 * (x * y + z * w);
  m[2] = 2 * (x * z - y * w);
  m[3] = 2 * (x * y - z * w);
  m[4] = 1 - 2 * (x * x + z * z);
  m[5] = 2 * (y * z + x * w);
  m[6] = 2 * (x * z + y * w);
  m[7] = 2 * (y * z - x * w);
  m[8] = 1 - 2 * (x * x + y * y);
  for (int i = 0; i < 3; i++) eye->position[i] = position[i];
  eye->tan_left = std::tan(angle_left);
  eye->tan_right = std::tan(angle_right);
  eye->tan_down = std::tan(angle_down);
  eye->tan_up = std::tan(angle_up);
}

}  // namespace cbvr
