// Bus timetables (docs/bus.md): a map around the stop, later with live line 8 buses
// and the next departures.
//
// The map (one retained PShape from ui_assets.pde), the stop, the line 8 buses and the
// camera. Intro: window blinds open from black to the fully zoomed-out map. Then the
// camera zooms in so the stop and the bus of the next departure both show, and keeps
// following that bus. No outro yet.
//
// Föli sends a new position about every 15 s; each bus glides from where it's drawn
// to its new position, over as long as the last update took, so it moves steadily.

class ScreenBus extends CoreScreen {

  final float MAIN_LENGTH = 15;
  final float ZOOM_START = 2, ZOOM_DURATION = 4;   // seconds
  final float MAX_ZOOM = 8;          // with no bus, or a bus right at the stop
  final float FIT_MARGIN = 80;       // screen px kept around the stop and the bus
  final float FIRST_GLIDE = 15;      // seconds, before a bus's update rate is known
  final float ARROW_INSET = 24;      // screen px from the edge to an off-screen bus's arrow

  // Intro: 60 full-width black blinds, all shrinking to nothing together
  final float BLIND_HEIGHT = 12;           // 60 blinds down 720 px
  final float BLINDS_LENGTH = 0.3;         // seconds

  CoreMapCamera camera = new CoreMapCamera(
    mapFrame.getDouble("centerLat"), mapFrame.getDouble("centerLon"),
    mapFrame.getFloat("metresAcross"), mapFrame.getFloat("metresTall"),
    mapFrame.getFloat("sizePx"), mapFrame.getFloat("squash"), width, height);

  /** One bus on the map, moving from (fromX, fromY) to (toX, toY) in map pixels. */
  class Glide {
    float fromX, fromY, toX, toY;
    float start, duration;   // seconds (now())
    float heading;           // degrees, NaN = not known
    boolean moved = false;   // false until its first new position

    float x() { return lerp(fromX, toX, progress()); }
    float y() { return lerp(fromY, toY, progress()); }
    float progress() { return duration <= 0 ? 1 : constrain((now() - start) / duration, 0, 1); }
  }

  HashMap<String, Glide> glides = new HashMap<String, Glide>();   // by vehicle id
  DataBus glidesFrom = null;   // the data the glides were last updated from

  void drawIntro() {
    updateGlides();
    moveCamera();   // the zoom starts in MAIN, so here it's fully zoomed out
    background(BACKGROUND);
    drawMap();
    drawStop();
    drawBuses();
    drawBlinds();
    if (tl.t() >= BLINDS_LENGTH) nextPhase();
  }

  void drawMain() {
    updateGlides();
    moveCamera();
    background(BACKGROUND);
    drawMap();
    drawStop();
    drawBuses();
    if (tl.t() >= MAIN_LENGTH) nextPhase();
  }

  void drawOutro() {
    nextPhase();
  }

  /** New data from the store: each bus glides on from where it's drawn now. */
  void updateGlides() {
    DataBus bus = store.bus();
    if (bus == null || bus == glidesFrom) return;
    glidesFrom = bus;

    HashMap<String, Glide> updated = new HashMap<String, Glide>();
    for (DataBus.Vehicle v : bus.vehicles) {
      float x = camera.mapX(v.lat, v.lon);
      float y = camera.mapY(v.lat, v.lon);
      Glide g = glides.get(v.id);
      if (g == null) {
        // New on screen: appears right where it is
        g = new Glide();
        g.fromX = g.toX = x;
        g.fromY = g.toY = y;
        g.start = now();
      } else if (x != g.toX || y != g.toY) {
        // Glide as long as the last update took, so the speed stays even
        float sinceLast = now() - g.start;
        g.fromX = g.x();
        g.fromY = g.y();
        g.toX = x;
        g.toY = y;
        g.duration = g.moved ? constrain(sinceLast, 1, 20) : FIRST_GLIDE;
        g.start = now();
        g.moved = true;
      }
      g.heading = v.heading;
      updated.put(v.id, g);
    }
    glides = updated;   // buses gone from the data are dropped
  }

  /** The glide of the bus driving the next departure, or null if none is known. */
  Glide nextBus() {
    DataBus bus = store.bus();
    if (bus == null) return null;
    for (DataBus.Departure d : bus.departures) {
      if (d.vehicleId != null && glides.containsKey(d.vehicleId)) return glides.get(d.vehicleId);
    }
    return null;
  }

  /** Zoomed out on the whole map, then in to the stop and the next bus, following it. */
  void moveCamera() {
    float stopX = camera.mapX(DataBus.STOP_LAT, DataBus.STOP_LON);
    float stopY = camera.mapY(DataBus.STOP_LAT, DataBus.STOP_LON);
    Glide next = nextBus();
    float busX = next != null ? next.x() : stopX;
    float busY = next != null ? next.y() : stopY;

    // Where the camera is heading: the fit, worked out by the camera itself
    camera.fit(stopX, stopY, busX, busY, FIT_MARGIN, MAX_ZOOM);
    float fitZoom = camera.zoom, fitX = camera.x, fitY = camera.y;

    float p = CoreEase.inOutCubic(tl.progress(ZOOM_START, ZOOM_DURATION));
    float zoomedOut = camera.minZoom();
    // Zoom changes by the same ratio every frame, so going 1× → 3× feels even
    camera.zoom = zoomedOut * pow(fitZoom / zoomedOut, p);
    camera.x = lerp(camera.mapWidth / 2, fitX, p);
    camera.y = lerp(camera.mapHeight / 2, fitY, p);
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
    float x = camera.screenX(camera.mapX(DataBus.STOP_LAT, DataBus.STOP_LON));
    float y = camera.screenY(camera.mapY(DataBus.STOP_LAT, DataBus.STOP_LON));
    pushStyle();
    noStroke();
    fill(YELLOW);
    circle(x, y, 14);   // drawn upright, at its squashed point
    popStyle();
  }

  /**
   * Each bus: a dot, with a short line toward where it's heading once that's known.
   * A bus outside the view is an arrow at the edge instead, pointing at it.
   */
  void drawBuses() {
    pushStyle();
    for (Glide g : glides.values()) {
      float x = camera.screenX(g.x());
      float y = camera.screenY(g.y());
      if (x < 0 || x > width || y < 0 || y > height) {
        drawEdgeArrow(x, y);
        continue;
      }
      if (!Float.isNaN(g.heading)) {
        // Heading on the squashed map: north is up, so y shrinks by the squash too
        float dx = sin(radians(g.heading));
        float dy = -cos(radians(g.heading)) * camera.squash;
        float length = 18 / mag(dx, dy);
        stroke(WHITE);
        strokeWeight(3);
        line(x, y, x + dx * length, y + dy * length);
      }
      noStroke();
      fill(WHITE);
      circle(x, y, 12);
    }
    popStyle();
  }

  /** An arrow just inside the screen edge, on the line from the middle to (x, y). */
  void drawEdgeArrow(float x, float y) {
    float dx = x - width / 2, dy = y - height / 2;
    // Shrink the line until it ends on the inset rectangle (whichever side it hits first)
    float t = min((width / 2 - ARROW_INSET) / abs(dx), (height / 2 - ARROW_INSET) / abs(dy));
    pushMatrix();
    translate(width / 2 + dx * t, height / 2 + dy * t);
    rotate(atan2(dy, dx));
    noStroke();
    fill(WHITE);
    triangle(12, 0, -8, -9, -8, 9);   // points along +x, rotated toward the bus
    popMatrix();
  }
}
