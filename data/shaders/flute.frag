// Fluted glass: the image seen through vertical strips, each one a small cylindrical lens.
// Inside a strip, x is magnified around the strip's centre (more toward its edges), and
// y is stretched a little toward the edges. See fx_flute.pde.
//
// GLSL ES 1.00 so the same file runs on the Raspberry Pi and the desktop.
// Cost: 1 texture read per pixel.

#ifdef GL_ES
precision highp float;
#endif

#define PROCESSING_TEXTURE_SHADER

uniform sampler2D texture;
uniform vec2  size;     // source image, px
uniform float stripW;   // strip width, px
uniform float zoom;     // 1 = flat glass, < 1 magnifies inside each strip
uniform float bend;     // extra x pull toward the strip edges (the curved hooks)
uniform float vbend;    // y stretch toward the strip edges (the "smile")
uniform float shift;    // px, slides the glass over the image
uniform float edge;     // 0..1, darkening at the strip borders
uniform vec2  rot;      // cos and sin of the strip angle (0 = vertical strips)
uniform float waveAmp;  // px, how far the strips wave sideways (0 = straight)
uniform float waveFreq; // radians per px along the strips
uniform vec3  wavePhase;// three sines' phases, moved by time in fx_flute.pde

varying vec4 vertTexCoord;

void main() {
  // Into strip space: centred on the image, rotated so the strips are vertical
  vec2 c = size * 0.5;
  vec2 d = vertTexCoord.st * size - c;
  vec2 p = vec2(d.x * rot.x + d.y * rot.y, -d.x * rot.y + d.y * rot.x);

  // Irregular waves: three sines at uneven frequencies along the strips, drifting a
  // little across them too, so neighbouring strips don't move in step
  float a = p.y * waveFreq, b = p.x * waveFreq * 0.3;
  float wave = 0.5 * sin(a + b + wavePhase.x)
             + 0.3 * sin(a * 2.13 - b + wavePhase.y)
             + 0.2 * sin(a * 0.53 + b * 1.7 + wavePhase.z);

  float x = p.x + shift + waveAmp * wave;
  float i = floor(x / stripW);                // which strip
  float u = fract(x / stripW) * 2.0 - 1.0;    // -1..1 across the strip

  float sx = (i + 0.5) * stripW - shift + (u * zoom + bend * u * u * u) * stripW * 0.5;
  float sy = p.y * (1.0 + vbend * u * u);

  // And back
  vec2 s = c + vec2(sx * rot.x - sy * rot.y, sx * rot.y + sy * rot.x);
  vec4 col = texture2D(texture, s / size);
  col.rgb *= 1.0 - edge * smoothstep(0.9, 1.0, abs(u));
  gl_FragColor = col;
}
