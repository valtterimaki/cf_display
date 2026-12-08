// Bus timetables (docs/bus.md): a map around the stop, later with live line 8 buses
// and the next departures.
//
// The map (one retained PShape from ui_assets.pde), the stop marker and the camera.
// Intro: window blinds open from black to the fully zoomed-out map. Then the camera
// shows itself off: it zooms in on the stop. No outro yet.

class ScreenBus extends CoreScreen {

  final float MAIN_LENGTH = 15;
  final float ZOOM_START = 2, ZOOM_DURATION = 4;   // seconds
  final float STOP_ZOOM = 8;

  // Intro: 60 full-width black blinds, all shrinking to nothing together
  final float BLIND_HEIGHT = 12;           // 60 blinds down 720 px
  final float BLINDS_LENGTH = 0.3;         // seconds

  // Kauppatori B3, line 8 toward Runosmäki (the map's centre)
  final double STOP_LAT = 60.45054, STOP_LON = 22.26705;

  CoreMapCamera camera = new CoreMapCamera(
    mapFrame.getDouble("centerLat"), mapFrame.getDouble("centerLon"),
    mapFrame.getFloat("metresAcross"), mapFrame.getFloat("metresTall"),
    mapFrame.getFloat("sizePx"), mapFrame.getFloat("squash"), width, height);

  void drawIntro() {
    moveCamera();   // the zoom starts in MAIN, so here it's fully zoomed out
    background(BACKGROUND);
    drawMap();
    drawStop();
    drawBlinds();
    if (tl.t() >= BLINDS_LENGTH) nextPhase();
  }

  void drawMain() {
    moveCamera();
    background(BACKGROUND);
    drawMap();
    drawStop();
    if (tl.t() >= MAIN_LENGTH) nextPhase();
  }

  void drawOutro() {
    nextPhase();
  }

  /** Zoomed out on the whole map, then in on the stop. */
  void moveCamera() {
    float stopX = camera.mapX(STOP_LAT, STOP_LON);
    float stopY = camera.mapY(STOP_LAT, STOP_LON);
    float p = CoreEase.inOutCubic(tl.progress(ZOOM_START, ZOOM_DURATION));
    float zoomedOut = camera.minZoom();
    // Zoom changes by the same ratio every frame, so going 1× → 3× feels even
    camera.zoom = zoomedOut * pow(STOP_ZOOM / zoomedOut, p);
    camera.x = lerp(camera.mapWidth / 2, stopX, p);
    camera.y = lerp(camera.mapHeight / 2, stopY, p);
    camera.clamp();
  }

  /** Black over the part of each blind that isn't open yet: the map is drawn only once. */
  void drawBlinds() {
    pushStyle();
    noStroke();
    fill(BACKGROUND);
    float open = tl.progress(0, BLINDS_LENGTH);   // linear while tuning
    for (int i = 0; i * BLIND_HEIGHT < height; i++) {
      if (open < 1) rect(0, i * BLIND_HEIGHT, width, (1 - open) * BLIND_HEIGHT);
    }
    popStyle();
  }

  /** The map with the camera's transform: the same maths as camera.screenX/Y. */
  void drawMap() {
    pushMatrix();
    translate(width / 2, height / 2);
    scale(camera.zoom, camera.zoom * camera.squash);
    translate(-camera.x, -camera.y);
    shape(mapShape);
    popMatrix();
  }

  void drawStop() {
    float x = camera.screenX(camera.mapX(STOP_LAT, STOP_LON));
    float y = camera.screenY(camera.mapY(STOP_LAT, STOP_LON));
    pushStyle();
    noStroke();
    fill(YELLOW);
    circle(x, y, 14);   // drawn upright, at its squashed point
    popStyle();
  }
}
