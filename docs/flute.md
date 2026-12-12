# Fluted glass

An image seen through vertical lens strips, like reeded glass: inside each strip the
image is magnified around the strip's centre and pulled toward its edges, so one shape
repeats as curved slices. Optional irregular waves bend the strips. Not used by any
screen yet; kept for later.

## Files

- `data/shaders/flute.frag`: the shader (GLSL ES 1.00), 1 texture read per pixel
- `fx_flute.pde`: `drawFluted(img, x, y)`, the panel, load/save
- `data/flute.json`: the settings, written by S in the panel (not there until first save).
  With config `"tuningSaveLocal": true`, S writes the differences to `flute.local.json`
  instead (git-ignored, see `CoreTuning`)

## Usage

`drawFluted(img, x, y)` works like `image(img, x, y)`. Draw (and blur, if wanted) the
image once into a `PGraphics` when its content changes, never each frame. Leave a margin
of background around the shape: the lenses read past the strip and are clamped to the image.

## Tuning

**F** opens the panel. Up/Down select, Left/Right change, R default, S save.
`on` off draws the plain image, for comparing.

| Setting | Effect |
|---|---|
| `strip px` | strip width |
| `zoom` | 1 = flat glass, lower magnifies inside each strip |
| `bend` | pull toward the strip edges (the curved hooks) |
| `vbend` | vertical stretch toward the strip edges (the "smile") |
| `edge` | darker lines between strips |
| `drift px/s` | slides the glass over the image |
| `angle °` | strip rotation, 0 = vertical |
| `wave px` | how far the strips wave sideways, 0 = straight |
| `waveFreq /100px` | waves per 100 px along a strip |
| `waveSpeed` | how fast the waves change |

The waves are three sines at uneven frequencies (no noise texture, no extra reads).
High `wave px` with high `waveFreq` folds the strips over: lower one of them.
Too regular over time → a small noise texture generated with `noise()` once and
scrolled (1 more read per pixel).

## History

Tried twice on the weather condition images (2026-11), also with the animated ones
(redrawn into a buffer each frame): works, but not the look wanted there.
A filled shape looks flat through it; it shines on shapes with dark, blurred edges (rings).
