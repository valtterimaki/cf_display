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
  // the corner image is the 448 × 307 box scaled to 60.304 px tall
  final float CORNER_ICON_X = 511, CORNER_ICON_Y = 48, CORNER_ICON_HEIGHT = 60.304;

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
    drawConditionImage(current.condition, night, CORNER_ICON_X, CORNER_ICON_Y, CORNER_ICON_HEIGHT / IMAGE_H, true);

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
// Shapes from the Figma component "condition image alt" (195:111), in its 448 × 307 box.
// Outside the screen class so other screens (and the debug panel) can use them.

/** One condition image with its box's top left at x, y, scaled (1 = Figma size). */
void drawConditionImage(DataWeather.Condition condition, boolean night, float x, float y, float scale) {
  drawConditionImage(condition, night, x, y, scale, false);
}

/** grey = the all-grey version of the top right "NYT" corner. */
void drawConditionImage(DataWeather.Condition condition, boolean night, float x, float y, float scale, boolean grey) {
  pushMatrix();
  pushStyle();
  translate(x, y);
  scale(scale);
  noStroke();

  switch (condition) {
    case CLEAR:
      if (night) {
        fill(grey ? CLOUD : MOON);
        drawCrescent();
      } else {
        fill(grey ? CLOUD : SUN);
        circle(183.5, 153.5, 307);
      }
      break;
    case SOME_CLOUDS:
      // a cloud whose top turns into the sun's colour
      fill(grey ? CLOUD : (night ? MOON : SUN));
      if (night) drawCloudMoon();
      else circle(164.5, 144.5, 249);
      if (grey) {
        fill(CLOUD_DARK);
        drawPill(96, 139, 352, 130);
      } else {
        image(night ? someCloudsNight : someCloudsDay, 96, 139);
      }
      break;
    case CLOUDY:
      // two clouds whose tops turn blue
      if (grey) {
        fill(CLOUD_DARK);
        drawPill(32, 43, 262, 130);
        fill(CLOUD);
        drawPill(96, 139, 352, 130);
      } else {
        image(cloudyBack, 32, 43);
        image(cloudyFront, 96, 139);
      }
      break;
    case RAIN:
      fill(grey ? CLOUD : RAIN);
      drawDrop(43, 162);
      drawDrop(129, 62);
      drawDrop(215, 162);
      drawDrop(301, 62);
      break;
    case SNOW:
      fill(grey ? CLOUD : WHITE);
      circle(90, 226, 94);
      circle(176, 126, 94);
      circle(262, 226, 94);
      circle(348, 126, 94);
      break;
    case FOG:
      fill(CLOUD);
      drawPill(99, 199, 189, 32);
      drawPill(55, 158, 338, 32);
      drawPill(55, 117, 256, 32);
      drawPill(203, 76, 151, 32);
      break;
    case THUNDER:
      fill(THUNDER_BACK);
      drawPill(32, 0, 262, 130);
      image(thunderFront, 96, 76);
      // the bolt is two quads (Figma "Rectangle 542" at 173, 206 and "543" at 173, 183)
      fill(grey ? CLOUD : BOLT);
      beginShape();
      vertex(173 + 34.2209, 206);
      vertex(173 + 109, 206);
      vertex(173, 206 + 97);
      endShape(CLOSE);
      beginShape();
      vertex(173 + 19.1283, 183);
      vertex(173 + 82, 183);
      vertex(173 + 60.3213, 183 + 56);
      vertex(173, 183 + 56);
      endShape(CLOSE);
      break;
  }

  popStyle();
  popMatrix();
}

/** The moon, opening upwards. Path from Figma "Subtract" (203:115), turned 180° in its box at (30, 7.26): Figma point (px, py) lands at (337 - px, 307 - py). */
void drawCrescent() {
  beginShape();
  vertex(183.5, 307);
  bezierVertex(98.72, 307, 30, 238.28, 30, 153.5);
  bezierVertex(30, 152.65, 30.01, 151.79, 30.02, 150.94);
  bezierVertex(50.33, 163.38, 74.21, 170.55, 99.77, 170.55);
  bezierVertex(173.65, 170.55, 233.55, 110.65, 233.55, 36.77);
  bezierVertex(233.55, 26.63, 232.42, 16.75, 230.28, 7.26);
  bezierVertex(292.18, 27.04, 337, 85.04, 337, 153.5);
  bezierVertex(337, 238.28, 268.28, 307, 183.5, 307);
  endShape(CLOSE);
}

/** The small moon behind the night's some clouds. Path from Figma "Subtract" (203:111), turned 180° in its box at (40, 24.89): Figma point (px, py) lands at (289 - px, 269.004 - py). */
void drawCloudMoon() {
  beginShape();
  vertex(164.5, 269);
  bezierVertex(95.74, 269, 40, 213.26, 40, 144.5);
  bezierVertex(40, 141.66, 40.1, 138.84, 40.29, 136.04);
  bezierVertex(55.6, 144.31, 73.13, 149.01, 91.76, 149.01);
  bezierVertex(151.68, 149.01, 200.26, 100.43, 200.26, 40.51);
  bezierVertex(200.26, 35.2, 199.88, 29.99, 199.14, 24.89);
  bezierVertex(251.05, 39.9, 289, 87.77, 289, 144.5);
  bezierVertex(289, 213.26, 233.26, 269, 164.5, 269);
  endShape(CLOSE);
}

// Gradient clouds from Figma "condition image alt": pills that fade between colours.
// Made once in loadAssets(): Processing has no gradient fill, so each pixel is
// computed in makeGradientPill().
PImage someCloudsDay, someCloudsNight;   // some clouds: into the sun's or moon's colour
PImage cloudyBack, cloudyFront;          // cloudy: into blue
PImage thunderFront;                     // thunder: the front cloud, light to dark grey

void makeGradientClouds() {
  someCloudsDay   = makeGradientPill(352, 130, -10.508214, new float[] {0.40314, 0.89267}, new color[] {CLOUD, SUN});
  someCloudsNight = makeGradientPill(352, 130, -10.508214, new float[] {0.40314, 0.89267}, new color[] {CLOUD, MOON});
  cloudyBack      = makeGradientPill(262, 130, 44.776702, new float[] {0.10373, 0.60307}, new color[] {CLOUD, RAIN});
  cloudyFront     = makeGradientPill(352, 130, -6.391113, new float[] {0.1385, 0.4222, 0.92529}, new color[] {CLOUD, CLOUD_BLUE, RAIN});
  thunderFront    = makeGradientPill(352, 130, 10.404588, new float[] {0.13443, 0.83958}, new color[] {THUNDER_FRONT, THUNDER_BACK});
}

/** A w × h pill filled like Figma/CSS linear-gradient(angle, colors[0] at[0], colors[1] at[1], ...). */
PImage makeGradientPill(int w, int h, float angleDegrees, float[] at, color[] colors) {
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
      color c = gradientColor(t, at, colors);
      img.pixels[y * w + x] = (c & 0xFFFFFF) | (round(255 * coverage) << 24);
    }
  }
  img.updatePixels();
  return img;
}

/** The colour at position t: the first colour before at[0], the last after the last stop. */
color gradientColor(float t, float[] at, color[] colors) {
  if (t <= at[0]) return colors[0];
  for (int i = 1; i < at.length; i++) {
    if (t <= at[i]) return lerpColor(colors[i - 1], colors[i], map(t, at[i - 1], at[i], 0, 1));
  }
  return colors[colors.length - 1];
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
