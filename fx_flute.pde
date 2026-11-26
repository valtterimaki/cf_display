// Fluted glass: an image seen through lens strips (data/shaders/flute.frag), with
// optional irregular waves. Not used by any screen yet: kept for later.
//
// Usage, from a screen:
//   drawFluted(img, x, y);   // like image(img, x, y), through the glass
// The glass is clamped to the image, so give it a margin of background around the shape.
// Blur or draw the image once into a PGraphics (only when it changes), not every frame:
// each frame only the shader runs, 1 texture read per pixel.
//
// F opens the panel to tune it, S saves to data/flute.json. "on" off = plain image(),
// for comparing.

PShader fluteShader;

boolean flutePanelOpen = false;
int flutePanelRow = 0;
boolean fluteUnsaved = false;

// Name (its first word is the key in flute.json), default, min, max, step
final String[] FLUTE_NAMES = { "on", "strip px", "zoom", "bend", "vbend", "edge", "drift px/s", "angle °", "wave px", "waveFreq /100px", "waveSpeed" };
final float[] FLUTE_DEFAULTS = { 1, 48, 0.5, 0.35, 0.25, 0.6, 8, 0, 0, 0.5, 0.5 };
float[] fluteValues = FLUTE_DEFAULTS.clone();
final float[] FLUTE_MIN  = { 0, 8, -1, -1, -1, 0, -60, -90, 0, 0.1, 0 };
final float[] FLUTE_MAX  = { 1, 160, 2, 2, 2, 1, 60, 90, 80, 3, 3 };
final float[] FLUTE_STEP = { 1, 4, 0.05, 0.05, 0.05, 0.1, 2, 5, 2, 0.1, 0.1 };

/** In loadAssets(). */
void loadFlute() {
  fluteShader = loadShader("shaders/flute.frag");
  File file = new File(dataPath("flute.json"));
  if (!file.exists()) return;
  JSONObject json = loadJSONObject(file);
  for (int i = 0; i < FLUTE_NAMES.length; i++) {
    fluteValues[i] = constrain(json.getFloat(fluteKey(i), FLUTE_DEFAULTS[i]), FLUTE_MIN[i], FLUTE_MAX[i]);
  }
  println("[flute] Loaded " + file);
}

void saveFlute() {
  JSONObject json = new JSONObject();
  for (int i = 0; i < FLUTE_NAMES.length; i++) json.setFloat(fluteKey(i), fluteValues[i]);
  saveJSONObject(json, dataPath("flute.json"));   // a tiny file, only on a key press
  fluteUnsaved = false;
}

/** "drift px/s" → "drift" */
String fluteKey(int i) {
  return FLUTE_NAMES[i].split(" ")[0];
}

boolean fluteOn() {
  return fluteValues[0] > 0.5;
}

/** Draws img with its top left at x, y, through the fluted glass. */
void drawFluted(PImage img, float x, float y) {
  if (!fluteOn()) {
    image(img, x, y);
    return;
  }
  fluteShader.set("size", (float) img.width, (float) img.height);
  fluteShader.set("stripW", fluteValues[1]);
  fluteShader.set("zoom", fluteValues[2]);
  fluteShader.set("bend", fluteValues[3]);
  fluteShader.set("vbend", fluteValues[4]);
  fluteShader.set("edge", fluteValues[5]);
  fluteShader.set("shift", (fluteValues[6] * now()) % 10000);
  fluteShader.set("rot", cos(radians(fluteValues[7])), sin(radians(fluteValues[7])));
  fluteShader.set("waveAmp", fluteValues[8]);
  fluteShader.set("waveFreq", fluteValues[9] * TWO_PI / 100);
  // Each sine's phase wraps on its own, so the waves never jump
  float t = now() * fluteValues[10];
  fluteShader.set("wavePhase", t % TWO_PI, (t * 1.37) % TWO_PI, (t * -0.71) % TWO_PI);

  shader(fluteShader);
  image(img, x, y);
  resetShader();
}

// --- panel ---

/** From keyPressed(). Returns true if the panel used the key. */
boolean flutePanelKey(char k, int code) {
  if (k == 'f' || k == 'F') {
    boolean open = !flutePanelOpen;
    closePanels();
    flutePanelOpen = open;
    return true;
  }
  if (!flutePanelOpen) return false;

  int rows = FLUTE_NAMES.length;
  int i = flutePanelRow;
  if (k == CODED && code == UP) {
    flutePanelRow = (flutePanelRow + rows - 1) % rows;
  } else if (k == CODED && code == DOWN) {
    flutePanelRow = (flutePanelRow + 1) % rows;
  } else if (k == CODED && (code == LEFT || code == RIGHT)) {
    fluteValues[i] = constrain(fluteValues[i] + (code == RIGHT ? 1 : -1) * FLUTE_STEP[i], FLUTE_MIN[i], FLUTE_MAX[i]);
    fluteUnsaved = true;
  } else if (k == 'r' || k == 'R') {
    fluteValues[i] = FLUTE_DEFAULTS[i];
    fluteUnsaved = true;
  } else if (k == 's' || k == 'S') {
    saveFlute();
  } else {
    return false;
  }
  return true;
}

void drawFlutePanel() {
  if (!flutePanelOpen) return;
  pushStyle();
  textFont(fontDebug);
  textAlign(LEFT, TOP);
  rectMode(CORNER);

  float lineHeight = 18;
  float x = 400;
  float y = 18;

  noStroke();
  fill(0, 200);
  rect(x - 6, y - 6, 300, (FLUTE_NAMES.length + 4) * lineHeight + 12, 6);

  fill(120, 255, 140);
  text("FLUTED GLASS" + (fluteUnsaved ? "  * unsaved" : ""), x, y);
  y += lineHeight * 1.5;

  for (int i = 0; i < FLUTE_NAMES.length; i++) {
    fill(i == flutePanelRow ? color(255, 255, 140) : color(120, 255, 140));
    text((i == flutePanelRow ? "> " : "  ") + FLUTE_NAMES[i], x, y);
    text(i == 0 ? (fluteOn() ? "on" : "off") : fmtDecimal(fluteValues[i], FLUTE_STEP[i] < 1 ? 2 : 0), x + 150, y);
    y += lineHeight;
  }

  fill(200);
  text("Up/Down select  Left/Right change", x, y + lineHeight * 0.5);
  text("R default  S save  F close", x, y + lineHeight * 1.5);
  popStyle();
}
