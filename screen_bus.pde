// Bus timetables (docs/bus.md): a map around the stop, later with live line 8 buses
// and the next departures.
//
// Step 4: the map (one retained PShape from ui_assets.pde), the stop marker and the
// camera. For now the camera only shows itself off: fully zoomed out, then it zooms
// in on the stop. No intro or outro yet.

class ScreenBus extends CoreScreen {

  final float MAIN_LENGTH = 15;
  final float ZOOM_START = 2, ZOOM_DURATION = 4;   // seconds
  final float STOP_ZOOM = 8;

  // Kauppatori B3, line 8 toward Runosmäki (the map's centre)
  final double STOP_LAT = 60.45054, STOP_LON = 22.26705;

  CoreMapCamera camera = new CoreMapCamera(
    mapFrame.getDouble("centerLat"), mapFrame.getDouble("centerLon"),
    mapFrame.getFloat("metresAcross"), mapFrame.getFloat("metresTall"),
    mapFrame.getFloat("sizePx"), mapFrame.getFloat("squash"), width, height);

  void drawIntro() {
    nextPhase();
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
