// Weather (Figma "weather"): what it's like when I leave the office.
//
// Before the departure time (config "weather.departure"), the big block shows the
// forecast for that time, and the corner shows the weather now ("NYT").
// After it, the big block shows the weather now with the current time, and the
// corner is hidden. At midnight it's back to the next departure.
//
// No intro or outro yet. The condition images are drawn in drawConditionImage() only,
// so they can later be swapped for animated (or video) versions.

import java.time.LocalTime;

class ScreenWeather extends CoreScreen {

  final float MAIN_LENGTH = 15;

  // Layout from the Figma frame (720 × 720)
  final float IMAGE_X = 0, IMAGE_Y = 181;              // 448 × 307 condition image
  final float IMAGE_W = 448, IMAGE_H = 307;
  // Big temperature: digits and ° grow to the right from x 331; the minus has its own
  // fixed place to the left and only shows below zero
  final float TEMPERATURE_X = 331, MINUS_X = 181, TEMPERATURE_Y = 437;
  // Text baselines: 30 px below the Figma text box top (the font's line gap / 2 + ascent)
  final float LABEL_X = 134, LINES_X = 331, TEXT_Y = 580 + 30, LINE_HEIGHT = 38;
  final float CORNER_TEXT_X = 607, CORNER_TEXT_Y = 40 + 30;
  final float CORNER_ICON_X = 520, CORNER_ICON_Y = 43, CORNER_ICON_SIZE = 70;

  LocalTime departure = LocalTime.parse(config.getString("weather.departure", "16:30"));

  void drawIntro() {
    nextPhase();
  }

  void drawMain() {
    background(BACKGROUND);
    drawWeather(store.weather(), CoreClock.now());
    if (tl.t() >= MAIN_LENGTH) nextPhase();
  }

  void drawOutro() {
    nextPhase();
  }

  void drawWeather(DataWeather weather, LocalDateTime now) {
    boolean showsDeparture = DataWeather.showsDeparture(now, departure);
    LocalDateTime time = showsDeparture ? now.toLocalDate().atTime(departure) : now;

    DataWeather.Hour hour = null;
    if (weather != null) hour = showsDeparture ? weather.hourAt(time) : weather.current;

    pushStyle();
    noStroke();
    if (hour != null) {
      DataWeather.Light light = weather.light(time);
      boolean night = light != DataWeather.Light.DAY;
      if (linesOn()) drawConditionLines(hour.condition, night, IMAGE_X, IMAGE_Y);   // EXPERIMENT
      else drawConditionImage(hour.condition, night, IMAGE_X, IMAGE_Y, 1);
      fill(WHITE);
      int degrees = round(hour.temperature);
      if (degrees < 0) drawBigNumber("-", MINUS_X, TEMPERATURE_Y);
      drawBigNumber(abs(degrees) + "°", TEMPERATURE_X, TEMPERATURE_Y);
    }

    fill(WHITE);
    textFont(fontWeather);
    textAlign(LEFT, BASELINE);
    text("LÄHTÖ", LABEL_X, TEXT_Y);
    text(fmtTime(time), LABEL_X, TEXT_Y + LINE_HEIGHT);
    if (hour != null) {
      text(conditionText(hour.condition), LINES_X, TEXT_Y);
      text(lightText(weather.light(time)), LINES_X, TEXT_Y + LINE_HEIGHT);
    } else {
      text("Ei säätietoja.", LINES_X, TEXT_Y);
    }
    drawBrackets();

    if (showsDeparture && weather != null && weather.current != null) {
      drawCorner(weather.current, weather.light(now) != DataWeather.Light.DAY);
    }
    popStyle();
  }

  /** The thin lines from the labels to the texts: "[" left of LÄHTÖ, "E" left of the lines. */
  void drawBrackets() {
    fill(WHITE);
    rect(75, 598, 43, 1);
    rect(75, 638, 43, 1);
    rect(75, 598, 1, 41);

    rect(272, 562, 43, 1);
    rect(272, 598, 43, 1);
    rect(272, 638, 43, 1);
    rect(272, 562, 1, 77);
  }

  /** "NYT / -4°C" and a small condition image, top right. */
  void drawCorner(DataWeather.Hour current, boolean night) {
    float scale = CORNER_ICON_SIZE / IMAGE_H;
    float centerX = CORNER_ICON_X + CORNER_ICON_SIZE / 2;
    drawConditionImage(current.condition, night, centerX - IMAGE_W * scale / 2, CORNER_ICON_Y, scale);

    fill(CLOUD);
    textFont(fontWeather);
    textAlign(LEFT, BASELINE);
    text("NYT", CORNER_TEXT_X, CORNER_TEXT_Y);
    text(fmtTemperature(current.temperature) + "C", CORNER_TEXT_X, CORNER_TEXT_Y + LINE_HEIGHT);
  }

  String conditionText(DataWeather.Condition condition) {
    switch (condition) {
      case CLEAR:       return "Selkeää.";
      case SOME_CLOUDS: return "Puolipilvistä.";
      case CLOUDY:      return "Pilvistä.";
      case RAIN:        return "Sadetta.";
      case SNOW:        return "Lunta.";
      case FOG:         return "Sumua.";
      default:          return "Ukkosta.";
    }
  }

  String lightText(DataWeather.Light light) {
    switch (light) {
      case DAY:  return "Valoisaa.";
      case DUSK: return "Hämärää.";
      default:   return "Pimeää.";
    }
  }
}

// --- condition images ---
// Shapes from the Figma component "condition image", in its 448 × 307 box.
// Outside the screen class so other screens (and the debug panel) can use them.

/** One condition image with its box's top left at x, y, scaled (1 = Figma size). */
void drawConditionImage(DataWeather.Condition condition, boolean night, float x, float y, float scale) {
  pushMatrix();
  pushStyle();
  translate(x, y);
  scale(scale);
  noStroke();

  switch (condition) {
    case CLEAR:
      if (night) {
        // ponytail: the bite out of the moon is a background-coloured circle, so it
        // only works on a plain background. Make a real crescent shape if that changes.
        fill(MOON);
        circle(183.5, 153.5, 307);
        fill(BACKGROUND);
        circle(85.5, 153.5, 275);
      } else {
        fill(SUN);
        circle(183.5, 153.5, 307);
      }
      break;
    case SOME_CLOUDS:
      // Figma "condition image alt" (195:124): a cloud whose top turns into the sun's colour
      fill(night ? MOON : SUN);
      circle(164.5, 144.5, 249);
      image(night ? someCloudsNight : someCloudsDay, 96, 139);
      break;
    case CLOUDY:
      // Figma "condition image alt" (195:120): two clouds whose tops turn blue
      image(cloudyBack, 32, 43);
      image(cloudyFront, 96, 139);
      break;
    case RAIN:
      fill(RAIN);
      drawDrop(43, 162);
      drawDrop(129, 62);
      drawDrop(215, 162);
      drawDrop(301, 62);
      break;
    case SNOW:
      fill(WHITE);
      circle(90, 226, 94);
      circle(176, 126, 94);
      circle(262, 226, 94);
      circle(348, 126, 94);
      break;
    case FOG:
      // Placeholder until designed: thin layers of mist
      fill(CLOUD);
      drawPill(60, 90, 300, 44);
      drawPill(130, 160, 300, 44);
      drawPill(30, 230, 300, 44);
      break;
    case THUNDER:
      // Placeholder until designed: a bolt from under the clouds, which sit 40 px higher
      fill(YELLOW);
      beginShape();
      vertex(196, 190);
      vertex(276, 190);
      vertex(244, 240);
      vertex(290, 240);
      vertex(190, 307);
      vertex(216, 258);
      vertex(170, 258);
      endShape(CLOSE);
      translate(0, -40);
      drawClouds();
      break;
  }

  popStyle();
  popMatrix();
}

/** The two grey cloud pills, in Figma's layer order. */
void drawClouds() {
  fill(CLOUD);
  drawPill(22, 176, 299, 84);
  drawPill(143, 100, 299, 84);
}

// Gradient clouds from Figma "condition image alt": pills whose top turns from grey into
// another colour. Made once in loadAssets(): Processing has no gradient fill, so each
// pixel is computed in makeGradientPill().
PImage someCloudsDay, someCloudsNight;   // some clouds: into the sun's or moon's colour
PImage cloudyBack, cloudyFront;          // cloudy: into blue

void makeGradientClouds() {
  someCloudsDay   = makeGradientPill(352, 130, -10.508214, SUN);
  someCloudsNight = makeGradientPill(352, 130, -10.508214, MOON);
  cloudyBack      = makeGradientPill(262, 130, -13.993330, RAIN);
  cloudyFront     = makeGradientPill(352, 130, -10.508214, RAIN);
}

/** A w × h pill filled like Figma/CSS linear-gradient(angle, CLOUD 40.314%, top 89.267%). */
PImage makeGradientPill(int w, int h, float angleDegrees, color top) {
  float r = h / 2.0;
  // CSS angles: 0 = towards the top, clockwise; y points down here.
  float angle = radians(angleDegrees);
  float dx = sin(angle), dy = -cos(angle);
  float length = abs(w * dx) + abs(h * dy);   // CSS gradient line length
  PImage img = createImage(w, h, ARGB);
  img.loadPixels();
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      float px = x + 0.5, py = y + 0.5;
      // Pill edge: distance to the line between the two end circles' centres, minus r
      float edge = dist(px, py, constrain(px, r, w - r), r) - r;
      float coverage = constrain(0.5 - edge, 0, 1);   // 1 px soft edge
      float t = ((px - w / 2.0) * dx + (py - h / 2.0) * dy) / length + 0.5;
      color c = lerpColor(CLOUD, top, constrain(map(t, 0.40314, 0.89267, 0, 1), 0, 1));
      img.pixels[y * w + x] = (c & 0xFFFFFF) | (round(255 * coverage) << 24);
    }
  }
  img.updatePixels();
  return img;
}

/** A pill: box top left at x, y, ends that are true half circles. (A rounded rect()
 *  isn't: Processing builds its corners from quadratic curves, which are parabolic.) */
void drawPill(float x, float y, float w, float h) {
  float r = h / 2;
  int steps = 24;   // per half circle
  beginShape();
  for (int i = 0; i <= steps; i++) {   // right end, top to bottom
    float a = -HALF_PI + PI * i / steps;
    vertex(x + w - r + r * cos(a), y + r + r * sin(a));
  }
  for (int i = 0; i <= steps; i++) {   // left end, bottom to top
    float a = HALF_PI + PI * i / steps;
    vertex(x + r + r * cos(a), y + r + r * sin(a));
  }
  endShape(CLOSE);
}

/** One rain drop, its 94 × 111 box's top left at x, y. Path from Figma. */
void drawDrop(float x, float y) {
  pushMatrix();
  translate(x, y);
  beginShape();
  vertex(13.54, 97.53);
  bezierVertex(-4.95, 79.58, -4.95, 50.47, 16.28, 29.85);
  vertex(47, 0);
  vertex(77.72, 29.85);
  bezierVertex(98.95, 50.47, 98.95, 79.58, 80.46, 97.53);
  bezierVertex(61.98, 115.49, 32.02, 115.49, 13.54, 97.53);
  endShape(CLOSE);
  popMatrix();
}
