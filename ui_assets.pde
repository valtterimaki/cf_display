import processing.opengl.PGraphicsOpenGL;
import processing.opengl.PShapeOpenGL;


// Fonts (and later images, shaders...) shared by all screens.
//
// Everything is loaded once in setup() by loadAssets(), before any screen starts.
// Loading on first use would freeze the sketch in the middle of an animation:
// the first font looked up by name took over 2 s on the Mac.
//
// Add new assets here, never load them inside a screen's draw methods.

// Processing's own default font, copied into data/ (license file next to it).
// Placeholder until real fonts are chosen: put .ttf/.otf files in data/ and change this.
final String FONT_FILE = "ProcessingSansPro-Regular.ttf";

// One font per size: text is drawn from glyph images made at the font's own
// size, so it looks sharpest at exactly that size.
PFont fontHuge;    // 96 px — the clock
PFont fontLarge;   // 64 px — big numbers
PFont fontTitle;   // 40 px — screen titles
PFont fontBody;    // 24 px — normal text
PFont fontSmall;   // 18 px — secondary text
PFont fontDebug;   // 14 px — debug overlay (monospaced)

// Character blocks (char_block.pde). A custom Iosevka build with "Term" spacing:
// every glyph is exactly one cell wide.
final String CHAR_FONT_FILE = "fonts/IosevkaCustom-Regular.ttf";
CharFont fontChar;   // 30 px — character blocks

// Home clock texts (screen_home.pde)
final String CLOCK_FONT_FILE = "fonts/IosevkaCustom-SemiExtended.ttf";
PFont fontHomeTime;    // 45 px — digital time
PFont fontHomeTimer;   // 30 px — timer countdown
PFont fontWeather;     // 30 px — weather screen texts (same font)
PFont fontMapLabel;    // 30 px — bus map labels (same font)
PFont fontSetTimer;      // 90 px — set timer screen's time (same font)
PFont fontSetTimerLabel; // 30 px — its labels (same font)

// Big numbers in Strelka Ultra (weather temperature). There's no font file, so each
// glyph is an SVG outline exported from Figma (data/glyphs/strelka/), drawn by
// drawBigNumber() in ui_helpers.pde. Each SVG is the glyph's whole 161 px tall text
// box, so its width is the advance and glyphs placed side by side space like the font.
HashMap<Character, PShape> bigGlyphs = new HashMap<Character, PShape>();

// Colors from the Figma designs. Plain color(r, g, b) values work everywhere too.
final color BACKGROUND = #000000;   // what screens clear to; inverted Cells cut out in this
final color GREEN      = #549680;
final color YELLOW     = #DCD356;
final color RED        = #E33F5F;
final color WHITE      = #FFFFFF;
final color GRAY       = #B2B2B2;   // things that are over, e.g. ended events
final color CLOCK_TIC    = #666666;   // home clock dial marks
final color CLOCK_HOUR   = #F26047;   // home clock hour and second hands
final color CLOCK_EVENT  = #4B93EB;   // home clock event dots
final color CLOCK_TIMER  = #C99654;   // home clock timer arc and countdown
final color SUN   = #F26047;   // weather images
final color MOON  = #C99654;
final color CLOUD = #BBBBBB;   // also the "NYT" texts
final color RAIN  = #4B93EB;
final color CLOUD_BLUE   = #A7B4C4;   // middle of the cloudy front cloud's gradient
final color BOLT         = #FFEB9B;   // thunder
final color THUNDER_BACK = #444444;   // thunder clouds
final color THUNDER_FRONT = #666666;
final color MAP_YELLOW   = #FF8C1A;   // bus map labels (and the map's strokes)
final color CLOUD_DARK   = #777777;   // clouds in the all-grey corner image (my guess, not in Figma)

CoreVideo videoRooster;   // 538×130 logo animation, plays once

// Bus map (docs/bus.md): the frame numbers shared with the map scripts, and the SVG
// named there. Loaded into a retained shape: P2D keeps it on the GPU, so zooming
// redraws it sharp without re-tessellating.
JSONObject mapFrame;
PShape mapShape;

void loadAssets() {
  int startMillis = millis();

  fontHuge  = createFont(FONT_FILE, 96);
  fontLarge = createFont(FONT_FILE, 64);
  fontTitle = createFont(FONT_FILE, 40);
  fontBody  = createFont(FONT_FILE, 24);
  fontSmall = createFont(FONT_FILE, 18);

  // A font name instead of a file: Java's built-in monospaced font.
  // This is the slow one on the Mac (it scans all installed fonts), but here that
  // only makes startup a couple of seconds longer.
  fontDebug = createFont("Monospaced", 14);

  fontChar = loadCharFont(CHAR_FONT_FILE, 30);
  fontHomeTime  = createFont(CLOCK_FONT_FILE, 45);
  fontHomeTimer = createFont(CLOCK_FONT_FILE, 30);
  fontWeather   = createFont(CLOCK_FONT_FILE, 30);
  fontMapLabel  = createFont(CLOCK_FONT_FILE, 30);
  fontSetTimer      = createFont(CLOCK_FONT_FILE, 90);
  fontSetTimerLabel = createFont(CLOCK_FONT_FILE, 30);

  for (char c = '0'; c <= '9'; c++) loadBigGlyph(c, str(c));
  loadBigGlyph('°', "deg");
  loadBigGlyph('-', "minus");

  videoRooster = loadVideo("rooster", 50, false);
  mapFrame = loadJSONObject("map/map.json");
  mapShape = loadMapShape("map/" + mapFrame.getString("svg"));
  // P2D turns the shape into GPU triangles the first time it's drawn: hundreds of ms for
  // the map. Done here, so the bus intro doesn't stall and skip its first part.
  int warmStart = millis();
  shape(mapShape);
  background(BACKGROUND);
  println("[assets] map first draw " + (millis() - warmStart) + " ms");
  println("[assets] map " + mapFrame.getString("svg") + ": " + mapShape.getChildCount() + " layers");
  makeGradientClouds();   // weather "some clouds" and "cloudy" images (screen_weather.pde)

  loadCrt();   // CRT effect settings and shader source (fx_crt.pde)
  loadFlute(); // fluted glass test shader (fx_flute.pde)
  loadMask();  // physical display mask overlay (debug_mask.pde)
  loadLineSettings();   // line-built weather images (ui_condition_lines.pde)

  println("[assets] loaded in " + (millis() - startMillis) + " ms");
}

// Figma's SVG export puts fill="none" on the root <svg>, and Processing then draws
// none of the shapes, not even their strokes. So the file is read as text, that one
// attribute removed, and the result made into a retained P2D shape like loadShape() does.
PShape loadMapShape(String file) {
  String text = join(loadStrings(file), "\n").replaceFirst("(<svg[^>]*?) fill=\"none\"", "$1");
  return PShapeOpenGL.createShape((PGraphicsOpenGL) g, new PShapeSVG(parseXML(text)));
}

void loadBigGlyph(char c, String file) {
  PShape glyph = loadShape("glyphs/strelka/" + file + ".svg");
  glyph.disableStyle();   // colour comes from fill() when drawn
  bigGlyphs.put(c, glyph);
}

// Videos are frame sequences in data/video/<folder>/, named <name>_<5-digit frame>,
// e.g. rooster_00000.png (.jpg, or .png for transparency/flat graphics).
// Load them in loadAssets() like the fonts. See CoreVideo.java for how screens play them.

// Every loaded video, so the debug view can show whether decoding keeps up.
ArrayList<CoreVideo> videos = new ArrayList<CoreVideo>();

CoreVideo loadVideo(String folder, float fps, boolean loop) {
  CoreVideo video = new CoreVideo(new File(dataPath("video/" + folder)), fps, loop, FRAME_RATE);
  videos.add(video);
  return video;
}
