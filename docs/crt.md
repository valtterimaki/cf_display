# CRT effect

Every finished frame is encoded into an analogue PAL (or NTSC) composite TV signal and
decoded again, one pixel row per scan line. Colour bleed, colour shifted right of
edges, dot crawl and rainbow cross-colour come out of the signal itself; nothing is
drawn on top (no scanlines, masks, curvature or glow). The whole picture can also move
vertically (bounce, interlace, hum, sync jumps), as on a real set.

## Files

- `data/shaders/crt.frag`: the shader (GLSL ES 1.00, runs on the Pi and the desktop)
- `fx_crt.pde`: compiles it, sets its values, runs it with `filter()`, draws the panel
- `CoreCrt.java`: the settings, their limits, load/save, filter weights
- `data/crt.json`: the settings. Committed, so a look tuned on one machine reaches the others

In `draw()`: screens → `drawCrt()` → debug overlay → CRT panel. The debug texts and the
panel stay sharp; captures include the effect.

## Tuning

**C** opens the panel (any hardware, so a USB keyboard works on the Pi too).
Up/Down select, Left/Right change, R back to default, S save to `data/crt.json`.
Other keys keep working, e.g. number keys to look at other screens.
Over SSH: edit `data/crt.json`, restart the sketch. `"enabled": 0` turns it off (costs nothing then).

| Setting | Effect |
|---|---|
| `enabled` | on/off |
| `pal` | 1 = PAL (fine dots), 0 = NTSC (coarse checkerboard) |
| `taps` | filter width. **Texture reads per pixel = 2 × taps + 1: the speed knob** |
| `scaleX` | screen px per signal sample, 1 or 2. 2 = dots twice as wide, blur and delay reach twice as far, same cost |
| `chromaBlur` | colour bleed width, samples (at most taps / 2). Screen px = value × scaleX |
| `chromaDelay` | colour shifted right of edges, samples (at most taps − 2). Screen px = value × scaleX |
| `leak` | dot crawl strength; higher is also sharper |
| `chromaGain` | saturation |
| `hue` | tint, degrees |
| `nonlin` | brightness-dependent hue/saturation error |
| `noise` | RF snow |
| `clipHi` | limits bright saturated yellow/cyan |
| `bounce` | px: the picture jitters up and down, a new random offset every frame |
| `interlace` | 0–1: the picture moves ±¼ line every other frame (25 Hz fields at 50 fps) |
| `hum` | px: slow sine drift up and down (mains hum) |
| `humSpeed` | Hz: speed of the hum drift |
| `jump` | per minute, on average: the picture jumps 1–2 lines and settles over 6 frames |

`taps` and `pal` recompile the shader (they are loop bounds and `#if`s in GLSL ES 1.00);
the rest are uniforms. Limits that depend on `taps` show as "(max …)" in the panel.

All of these are 0 (or 1 for `scaleX`) by default: the picture is then pixel-identical
to the effect before they existed.

## Vertical motion

`CoreCrt.yOffset()` adds the four motion parts into one offset in px, once per frame;
the shader gets it as one uniform. The shader moves both the picture and the scan line
numbering (whole lines), so the dot pattern moves with the picture instead of staying
on the screen's rows. Rows that come from outside the picture are black (overscan), with
the snow still on them.

The random parts come from the frame number, not `random()`, so capture runs repeat.
`interlace` is symmetric (±¼ line, not 0 and +½): with linear filtering 0/+½ would make
every other frame soft and the picture would pulse.

Timing effects (bounce, interlace, dot crawl) can't be judged on a 60 Hz monitor at
50 fps: tune them on the Pi's display at 50 Hz.

## scaleX

The taps sit `scaleX` px apart, and each `scaleX`-px cell of a row shares one subcarrier
phase. Encoding and decoding use the same phase labels, so the 4fsc trick (below) still
holds. The taps start from the pixel itself, not its cell, so brightness keeps full
resolution, but everything the filters do reaches `scaleX` times further: the picture is
softer and the colour smears further. Retune `leak` and `chromaBlur` after switching.

Aliasing: with taps 2 px apart a pixel would only see every second source pixel, and
1 px lines would turn into combs. So at `scaleX` 2 each tap reads halfway between two
texels and linear filtering averages them: a 2 px box filter with no extra reads. (This
also shifts the picture ½ px right.) 3 or more would need more reads or a smaller source.

**Texture filtering:** `filter()` copies the screen into its own texture, which samples
linearly. Processing's own screen texture is set to nearest, but the copy is made from
the wrapper's default (linear) settings. Measured: an interlace offset of ¼ px changes
pixels; with nearest filtering it would round to the same row and change nothing. The
fractional motion and the scaleX 2 box filter depend on this.

## How it stays cheap

The signal is sampled at exactly 4 samples per subcarrier cycle (the "4fsc" trick), so the
subcarrier's cos/sin are only 1, 0 or −1: no trig. The tap loop is unrolled, so each tap's
phase is known when compiling, and each tap is 1 texture read + 1 dot product + a few
multiply-adds. The filter weights come from Java as uniform arrays (no `exp()` per pixel).
Colour and brightness filters share the same reads. At `taps` 6 that's 13 reads per pixel;
the original prototype read 18 for the same, pixel-identical, picture.

The 4fsc trick makes the subcarrier 3.42 MHz instead of PAL's 4.43 (dot pitch differs a
bit from a real set; nothing else changes).

## Pi 3B

Not measured yet. The GPU budget at 720×720 × 50 fps is roughly 10–14 reads per pixel,
so expect `taps` 4–6 to be the range to try. Steps when the Pi runs:

1. Debug view (D) fps with `enabled` 0, then `taps` 2, 4, 6. Two readings give the fixed
   cost and the cost per tap.
2. Not enough even at low taps → options, best first: 25 fps (`FRAME_RATE`, but the videos
   are 50 fps), or turn it off.
3. `filter()` copies the screen to a texture once per frame. If that copy shows up as a
   big fixed cost, screens could draw into an offscreen buffer instead.

## Gotchas

- The Mac runs at `pixelDensity(1)` (set in `settings()`): at Processing 4.5's default 2
  the effect would run at 1440 px, with half-size dots and 4× the cost.
- Shader compile errors in Processing can leave a hung window. `sample` is a reserved
  word in desktop GLSL: don't name functions that.
- Thin text smears (1 px strokes carry detail beyond the signal's bandwidth). That's the
  look. Text that must stay readable: thicker strokes, lower `chromaBlur`, higher `leak`.
- Single colour on black barely bleeds sideways (little colour to smear); coloured edges do.

## Later

Ideas for a dirtier, bigger look, not built yet:

- Batch 2: `lineJitter` (horizontal timebase jitter per line, no extra reads; also needs
  black left/right edges, now the edge pixel repeats), `ringing` (negative lobes in the
  brightness weights from Java, no shader cost), coarser/streakier noise (`noiseSize`,
  mostly on the colour).
- `scaleY` with a beam profile: undecided, it adds a scanline look this effect leaves out
  on purpose. Plain repeated rows look like a low-res LCD and lose thin horizontal
  strokes, so only with a beam profile and 2-row averaging.
- Real ghosting: +1 read (echoes 10–50 px away don't fit in the tap weights).
- Noise before decoding: one hash per tap, ~11 per pixel.
- `scaleX` 3 or more: needs more reads or a downscaled source.
- A `reception` slider: must multiply the individual sliders, not overwrite them.
- Skipped: phosphor persistence and bloom (an extra pass or buffer).
