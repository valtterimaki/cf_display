// EXPERIMENT: the weather condition images built from short horizontal lines.
//
// Columns of lines, "column gap" px apart. Down each column the gap to the next line
// comes from Perlin noise (gap min–max, "noise scale"). The still image
// (drawConditionImage) is drawn once per condition into a mask; a line is drawn where
// the mask has a shape under its centre, in that shape's colour. Noise and random values
// use fixed seeds, so the pattern stays put.
// Tuned with the rows at the end of the weather panel (W), S saves to data/condition_lines.json.

// Name, key in condition_lines.json, default, min, max, step
final String[] LINE_NAMES = { "line w", "line h", "gap min", "gap max", "rotation °", "x jitter px",
                              "wobble px", "wobble speed", "column gap", "noise scale", "wobble scale", "lines" };
final String[] LINE_KEYS = { "lineW", "lineH", "gapMin", "gapMax", "rotation", "xJitter",
                             "wobbleAmp", "wobbleHz", "columnGap", "noiseScale", "wobbleScale", "on" };
final float[] LINE_DEFAULTS = { 10, 2, 1, 10, 0, 0, 0, 0.5, 4, 0.05, 0.05, 1 };
float[] lineValues = LINE_DEFAULTS.clone();
final float[] LINE_MIN  = { 1, 1, 0, 0, -90, 0, 0, 0, 0, 0.005, 0, 0 };
final float[] LINE_MAX  = { 40, 10, 40, 60, 90, 20, 40, 5, 40, 0.3, 0.5, 1 };
final float[] LINE_STEP = { 1, 1, 1, 1, 5, 1, 1, 0.1, 1, 0.005, 0.005, 1 };

// Rest positions per condition and layout settings, LINE_STRIDE values per line: x, y, colour
final int LINE_STRIDE = 3;
HashMap<String, float[]> conditionLineCache = new HashMap<String, float[]>();
PGraphics conditionMask;

boolean lineSettingsUnsaved = false;

void changeLineSetting(int i, int step) {
  lineValues[i] = constrain(lineValues[i] + step * LINE_STEP[i], LINE_MIN[i], LINE_MAX[i]);
  lineSettingsUnsaved = true;
}

/** In loadAssets(). */
void loadLineSettings() {
  File file = new File(dataPath("condition_lines.json"));
  if (!file.exists()) return;
  JSONObject json = loadJSONObject(file);
  for (int i = 0; i < LINE_KEYS.length; i++) {
    lineValues[i] = constrain(json.getFloat(LINE_KEYS[i], LINE_DEFAULTS[i]), LINE_MIN[i], LINE_MAX[i]);
  }
  println("[weather] Loaded " + file);
}

void saveLineSettings() {
  JSONObject json = new JSONObject();
  for (int i = 0; i < LINE_KEYS.length; i++) json.setFloat(LINE_KEYS[i], lineValues[i]);
  saveJSONObject(json, dataPath("condition_lines.json"));
  lineSettingsUnsaved = false;
}

/** "lines" row: off = the plain image. */
boolean linesOn() {
  return lineValues[11] > 0.5;
}

/** Like drawConditionImage() at scale 1, made of lines. */
void drawConditionLines(DataWeather.Condition condition, boolean night, float x, float y) {
  float w = lineValues[0], h = lineValues[1];
  // Settings that move the lines' rest positions rebuild them (a few ms)
  String key = condition + " " + night + " " + w + " " + lineValues[2] + " " + lineValues[3] + " " + lineValues[5] + " " + lineValues[8] + " " + lineValues[9];
  float[] lines = conditionLineCache.get(key);
  if (lines == null) {
    lines = buildConditionLines(condition, night);
    conditionLineCache.put(key, lines);
  }

  float rotation = radians(lineValues[4]);
  float amp = lineValues[6];
  // Wobble: Perlin noise over the lines' positions and time. Small "wobble scale" =
  // neighbours move together (waves), 0 = all in step, large = each line on its own.
  float time = now() * lineValues[7];
  float scale = lineValues[10];

  pushStyle();
  noStroke();
  rectMode(CENTER);
  for (int i = 0; i < lines.length; i += LINE_STRIDE) {
    float cx = x + lines[i] + w / 2;
    float cy = y + lines[i + 1] + h / 2 + amp * wobbleNoise(lines[i] * scale, lines[i + 1] * scale, time);
    fill((int) lines[i + 2]);
    if (rotation == 0) {
      rect(cx, cy, w, h);
    } else {
      pushMatrix();
      translate(cx, cy);
      rotate(rotation);
      rect(0, 0, w, h);
      popMatrix();
    }
  }
  popStyle();
}

float[] buildConditionLines(DataWeather.Condition condition, boolean night) {
  PGraphics mask = drawConditionMask(condition, night);
  float w = lineValues[0], h = lineValues[1], jitter = lineValues[5];
  int gapMin = round(lineValues[2]), gapMax = max(gapMin, round(lineValues[3]));
  java.util.Random random = new java.util.Random(7);   // same pattern every time
  noiseSeed(7);
  FloatList lines = new FloatList();
  for (float column = 0; column + w <= mask.width; column += w + lineValues[8]) {
    for (float ly = 0; ly + h <= mask.height; ly += h + lineGap(column, ly, gapMin, gapMax)) {
      float lx = column + (random.nextFloat() * 2 - 1) * jitter;
      int px = constrain(int(lx + w / 2), 0, mask.width - 1), py = constrain(int(ly + h / 2), 0, mask.height - 1);
      color c = mask.pixels[py * mask.width + px] | 0xFF000000;
      if (c == (BACKGROUND | 0xFF000000)) continue;
      lines.append(lx);
      lines.append(ly);
      lines.append(c);
    }
  }
  return lines.array();
}

/** Smooth noise in -1..1. */
float wobbleNoise(float x, float y, float time) {
  // noise() stays mostly within 0.25..0.75: stretch that to the whole range
  return constrain(map(noise(x, y, time), 0.25, 0.75, -1, 1), -1, 1);
}

/** Gap below the line at x, y: Perlin noise between min and max. Small "noise scale" =
 *  neighbouring lines and columns get similar gaps (smooth waves), large = grainy. */
float lineGap(float x, float y, int gapMin, int gapMax) {
  float scale = lineValues[9];
  // noise() stays mostly within 0.25..0.75: stretch that to the whole range
  float n = constrain(map(noise(x * scale, y * scale), 0.25, 0.75, 0, 1), 0, 1);
  return round(lerp(gapMin, gapMax, n));
}

/** The still image in a 448 × 307 buffer, pixels loaded. */
PGraphics drawConditionMask(DataWeather.Condition condition, boolean night) {
  if (conditionMask == null) {
    conditionMask = createGraphics(448, 307, P2D);
    conditionMask.noSmooth();   // exact colours only, no blended edge pixels
  }
  conditionMask.beginDraw();
  conditionMask.background(BACKGROUND);
  // ponytail: drawConditionImage() draws with the sketch's own fill()/circle(), so point
  // the sketch at the mask for a moment. Give it a PGraphics parameter if this stays.
  PGraphics screen = g;
  g = conditionMask;
  drawConditionImage(condition, night, 0, 0, 1);
  g = screen;
  conditionMask.endDraw();
  conditionMask.loadPixels();
  return conditionMask;
}
