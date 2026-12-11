// CRT composite signal: each pixel row is encoded into a PAL (or NTSC) composite
// TV signal and decoded again, so colour bleed, dot crawl and rainbows come out of
// the signal itself. See docs/crt.md.
//
// GLSL ES 1.00 so the same file runs on the Raspberry Pi and the desktop.
// fx_crt.pde adds "#define TAPS n" and "#define PAL n" in front when it compiles this
// (loop bounds must be constants), and sets the uniforms from data/crt.json.
//
// The trick that makes it cheap: the signal is sampled at exactly 4 samples per
// colour subcarrier cycle, so each tap is a quarter cycle on from the one before.
// Only the first tap's phase needs a cos and sin (once per pixel); the others are
// that pair rotated by quarter turns, i.e. swapped and negated. Since the loop is
// unrolled, i mod 4 is known when compiling: each tap is one texture read,
// one dot product and a few multiply-adds.

#ifdef GL_ES
precision highp float;
#endif

#define PROCESSING_TEXTURE_SHADER

#ifndef TAPS
#define TAPS 6
#endif
#ifndef PAL
#define PAL 1
#endif

// Texture reads per pixel
#define N (2 * TAPS + 1)

// Subcarrier phase step in quarter cycles, per scan line and per frame.
//   PAL  283.7516 cycles/line -> 0.75 cycle -> 3
//   NTSC 227.5    cycles/line -> 0.5 cycle  -> 2
#if PAL
  #define LINE_SHIFT  3.0
  #define FRAME_SHIFT 3.0
#else
  #define LINE_SHIFT  2.0
  #define FRAME_SHIFT 2.0
#endif

uniform sampler2D texture;
uniform vec2  resolution;
uniform float phaseFrame;     // frameCount % 4: moves the dot pattern each frame (dot crawl)
uniform float noiseSeed;
uniform float yOffset;        // px, the whole picture moved vertically (bounce, interlace, jumps)
uniform float scaleX;         // 1-2: screen px per signal sample, so the dots are this wide
uniform float lineJitter;     // px, sideways wobble of each scan line (line sync error)
uniform float jitterLines;    // lines: 1 = every line on its own, higher = smooth waves
uniform float glitchChance;   // chance per scan line per frame that it tears sideways
uniform float glitchShift;    // px, the most a torn line shifts

uniform float chromaWeight[N];  // Gaussian colour filter, one weight per tap
uniform float chromaSumEven;    // sum of the even taps' weights (for normalising)
uniform float chromaSumOdd;     // sum of the odd taps' weights
uniform float lumaWeight[N];    // brightness filter: [1,2,2,2,1]/8 subcarrier trap + leak
uniform float chromaDelay;      // samples, colour sits this far right of brightness

uniform float chromaGain;
uniform vec2  hueRotation;      // cos and sin of the hue error
uniform float nonlin;
uniform float clipHi;
uniform float noise;          // brightness snow
uniform float noiseSize;      // px, how long the snow streaks are sideways

varying vec4 vertTexCoord;

float hash(vec3 p) {
  p = fract(p * 0.1031);
  p += dot(p, p.yzx + 33.33);
  return fract((p.x + p.y) * p.z);
}

// Random value -0.5..0.5 along one axis: a new random value every `size` positions,
// blended smoothly in between (band-limited noise). `other` picks the line and frame.
float valueNoise(float pos, float size, vec2 other) {
  float n = pos / size;
  float cell = floor(n);
  float t = smoothstep(0.0, 1.0, n - cell);
  return mix(hash(vec3(cell, other)), hash(vec3(cell + 1.0, other)), t) - 0.5;
}

void main() {
  float x = floor(vertTexCoord.x * resolution.x);

  // Vertical motion: the picture (and the scan line numbering with it, so the dot
  // pattern moves along as on a real set) sits yOffset px further along.
  // Rows that come from outside the picture are black, like a real set's overscan.
  float py = vertTexCoord.y * resolution.y - yOffset;   // position in the picture, px
  float line = floor(py);
  float v = py / resolution.y;

  // Line jitter: the line sync wobbles, so each scan line starts a little early or late.
  // The colour burst moves with it, so the set's decoder stays locked: the samples and
  // the subcarrier phase shift together (both come from px below).
  float px = x - lineJitter * 2.0 * valueNoise(line, jitterLines, vec2(noiseSeed, 7.0));

  // Glitch: now and then a single line tears sideways (VHS-like), new every frame.
  // One hash does both: below glitchChance it tears, and where in 0..glitchChance it
  // landed is the random shift, -1..1 times glitchShift.
  float g = hash(vec3(line, noiseSeed, 13.0));
  px -= glitchShift * step(g, glitchChance) * (2.0 * g / max(glitchChance, 1e-6) - 1.0);

  // Pixels that come from outside the picture are black, like a real set's overscan
  float onPicture = step(0.0, py) * step(py, resolution.y) * step(0.0, px) * step(px, resolution.x);

  // Taps run from `first` to first + 2*TAPS, in signal samples (scaleX px each).
  // The colour taps are centred chromaDelay samples to the left, so colour lands to
  // the right of edges.
  float first = px / scaleX - chromaDelay - float(TAPS);

  // Phase of the first tap in quarter cycles, and the subcarrier's cos (c0) and sin (s0)
  // there. At scaleX 1 it's a whole number of quarters, so (c0, s0) is (1,0), (0,1)...;
  // other scaleX values land in between, which spreads each dot over scaleX px evenly.
  float q = mod(first + LINE_SHIFT * line + FRAME_SHIFT * phaseFrame, 4.0);
  float c0 = cos(q * 1.5707963);
  float s0 = sin(q * 1.5707963);

  // Encoding R'G'B' into the composite signal is a dot product with a vector that
  // depends on the phase. Brightness Y plus colour on the subcarrier:
  //   PAL:  Y + gain * (U sin + sw V cos), sw flips every line
  //   NTSC: Y + gain * (I cos + Q sin)
  vec3 toY = vec3(0.299, 0.587, 0.114);
#if PAL
  float sw = mod(line, 2.0) < 0.5 ? 1.0 : -1.0;
  vec3 onSin = chromaGain * vec3(-0.147141, -0.288869,  0.436010);        // U
  vec3 onCos = chromaGain * sw * vec3(0.614975, -0.514965, -0.100010);    // V
#else
  vec3 onSin = chromaGain * vec3(0.2115, -0.5227,  0.3112);               // Q
  vec3 onCos = chromaGain * vec3(0.5959, -0.2746, -0.3213);               // I
#endif
  // The 4 phases: (cos, sin) = (c0, s0), (-s0, c0), (-c0, -s0), (s0, -c0)
  vec3 p = s0 * onSin + c0 * onCos;
  vec3 r = c0 * onSin - s0 * onCos;
  // Times onPicture: outside the picture the signal is 0 (black, only the snow is left)
  vec3 enc0 = (toY + p) * onPicture;
  vec3 enc1 = (toY + r) * onPicture;
  vec3 enc2 = (toY - p) * onPicture;
  vec3 enc3 = (toY - r) * onPicture;

  // Taps are scaleX px apart, starting from this pixel, so the brightness keeps full
  // resolution. scaleX 1: texel centres. scaleX 2: halfway between two texels, so
  // linear filtering averages both (a 2 px box filter for free; without it 1 px lines
  // would turn into combs). In between: a mix of both.
  float u  = (px + (0.5 - chromaDelay - float(TAPS)) * scaleX) / resolution.x;
  float du = scaleX / resolution.x;

  float y = 0.0;    // brightness
  float ev = 0.0;   // colour from the even taps (phases 0 and 2)
  float od = 0.0;   // colour from the odd taps (phases 1 and 3)

  for (int i = 0; i < N; i++) {
    int m = i - 4 * (i / 4);   // phase of this tap, a constant once unrolled
    vec3 enc = m == 0 ? enc0 : (m == 1 ? enc1 : (m == 2 ? enc2 : enc3));

    vec3 rgb = texture2D(texture, vec2(u + float(i) * du, v)).rgb;
    float c = dot(rgb, enc);
    c = min(c + nonlin * c * c, clipHi);   // amplifier nonlinearity, then clipping

    y += c * lumaWeight[i];
    float cw = c * chromaWeight[i];
    if (m == 0) ev += cw;
    else if (m == 1) od += cw;
    else if (m == 2) ev -= cw;
    else od -= cw;
  }

  // Back from the rotated sums to the two colour components (quadrature demodulation).
  // Each sum is normalised by its own taps' weights.
  float evn = ev / chromaSumEven;
  float odn = od / chromaSumOdd;
  float a = c0 * evn - s0 * odn;   // cos part
  float b = s0 * evn + c0 * odn;   // sin part

  // RF snow: band-limited, so it streaks sideways
  y += noise * valueNoise(x, noiseSize, vec2(line, noiseSeed));

  // Hue error: rotate the colour
  float ra = a * hueRotation.x - b * hueRotation.y;
  float rb = a * hueRotation.y + b * hueRotation.x;

#if PAL
  float U = rb, V = sw * ra;
  vec3 outRgb = vec3(y + 1.140 * V,
                     y - 0.395 * U - 0.581 * V,
                     y + 2.032 * U);
#else
  float I = ra, Q = rb;
  vec3 outRgb = vec3(y + 0.9563 * I + 0.6210 * Q,
                     y - 0.2721 * I - 0.6474 * Q,
                     y - 1.1070 * I + 1.7046 * Q);
#endif

  gl_FragColor = vec4(clamp(outRgb, 0.0, 1.0), 1.0);
}
