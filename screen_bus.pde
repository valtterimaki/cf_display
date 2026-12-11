// Bus timetables (docs/bus.md): a map around the stop with the live buses, labels for
// our stop and the next line 8 departure, and an error box while Föli is down.
//
// The map (one retained PShape from ui_assets.pde), the labels and the camera. Labels:
// our stop, the bus of the next line 8 departure (minutes left), and every other bus on
// screen (its line). Intro: window blinds open from black to the fully zoomed-out map.
// Then the camera zooms in so the stop and the next bus both show, and keeps following
// that bus. Outro: the intro backwards (zoom out, labels fade, blinds close).
//
// Föli sends a new position about every 15 s; each bus glides from where it's drawn
// to its new position, over as long as the last update took, so it moves steadily.
// A bus at our stop (atOurStop()) doesn't glide: it's drawn right where Föli puts it.
// No bus is ever drawn anywhere but its own position.

class ScreenBus extends CoreScreen {

  final float MAIN_LENGTH = 15;           // seconds, counted from when the data is ready
  // Before labels and zoom, MAIN waits on the bare map for data with the other buses
  // (DataBus.othersMillis) at most READY_MAX_AGE old: the visit is planned only as home
  // ends, so that feed often arrives seconds into the screen, and everything jumped.
  // Gives up after READY_TIMEOUT and goes on with what it has. A loader: PLAN.md §5.
  final float READY_MAX_AGE = 20;         // seconds (that feed comes every 15 s)
  final float READY_TIMEOUT = 12;         // seconds into MAIN
  // Stand-in loader while waiting (design to come): a black box with a row of random
  // braille dots, changed every LOADER_INTERVAL, where the error box goes
  final int LOADER_CELLS = 6;
  final float LOADER_INTERVAL = 0.08;     // seconds
  // After the blinds: wait, the other buses' labels in groups, wait, then the zoom
  final float OTHERS_WAIT = 0.1;           // seconds after the blinds before the first group
  final int OTHERS_GROUP = 3;              // buses per group, picked at random
  final float OTHERS_STAGGER = 0.05;       // seconds from one group to the next
  final float ZOOM_WAIT = 0.1;             // seconds after the last group before the zoom
  final float ZOOM_DURATION = 1;
  // Where the zoom ends: fitting the stop and the next bus with their labels at rest,
  // but never closer than MAX_ZOOM (bus at the stop) or further out than MIN_ZOOM (bus
  // far away: then the stop stays on screen and the bus label points at the screen edge).
  final float MAX_ZOOM = 7;
  final float MIN_ZOOM = 2.5;
  final float NO_BUS_ZOOM = 3;       // the next departure has no live bus: zoom on the stop
  final float FIT_MARGIN = 60;       // screen px kept around their labels and points
  final float FIRST_GLIDE = 15;      // seconds, before a bus's update rate is known
  final float CAMERA_FOLLOW = 0.03;  // after the zoom-in: share of the way to the fit per frame
  final float EDGE_INSET = 100;      // screen px from the edge to an off-screen bus's arrow

  // Next bus off screen (Figma "bus label" + "Polygon 1"): no pointer; a triangle beside
  // the box points toward the bus, near the screen edge on the line from the middle.
  final float ARROW_LENGTH = 56, ARROW_WIDTH = 48;
  final float ARROW_GAP = 40;        // px from the box's edge to the arrow's middle, along its line

  // Intro: 60 full-width black blinds, all shrinking to nothing together
  final float BLIND_HEIGHT = 12;           // 60 blinds down 720 px
  final float BLINDS_LENGTH = 0.3;         // seconds

  // Outro, the intro backwards: zoom out to the whole map (buses coming into view get
  // labels), wait, the other buses' labels fade out in random groups, wait, ours fade
  // (LABEL_FADE), then the blinds close. Own numbers, started at the intro's.
  final float OUT_ZOOM_DURATION = 1;       // inOutQuart, like the zoom in
  final float OUT_OTHERS_WAIT = 0.1;       // after the zoom, before the first group
  final float OUT_OTHERS_STAGGER = 0.05;   // seconds from one group to the next
  final float OUT_OTHERS_FADE = 0.1;       // seconds each group takes to fade out
  final float OUT_OURS_WAIT = 0.1;         // after the last group, before ours fade
  final float OUT_BLINDS_LENGTH = 0.3;

  // Labels (Figma "bus ui"): a box, a short stub straight down from its bottom middle,
  // then a line to the point. The box rests up and to the right of its point.
  final float LABEL_PAD = 8;               // text inset from the box's sides
  final float LABEL_ROW = 38;              // every row: one line of text, no padding
  final float LABEL_BASELINE = 30;         // text baseline below a row's top
  final float POINTER_STICK = 1.2;         // another side must face the point this much better to take the pointer
  final float BUS_ROW_PAD = 2;             // bus label: px above the top row's text and below the bottom row's
  final float LABEL_RADIUS = 4;
  final float LABEL_BORDER = 2;
  final float LABEL_STUB = 17;             // box bottom to where the line bends
  final float LABEL_REST_X = 32, LABEL_REST_Y = -32;   // bend relative to the point: equal = 45° line
  final float LABEL_POINT = 8;             // the square on the map point

  final String STOP_LABEL = "B3";          // our stop (DataBus.STOP_LAT/LON)
  final String STOP_ICON = "⟟";            // before STOP_LABEL, on the same row
  final String OUR_LINE = "8", OUR_DESTINATION = "Runosmäki";   // other buses like this: inverted label

  // Frame over the map (Figma "Rectangle 549"): black rounded outline, inset from the edge
  final float FRAME_INSET = 32, FRAME_RADIUS = 80, FRAME_STROKE = 4;
  // Scale, fixed bottom left (Figma "Ellipse 22", "Line 61", "Frame 66"): a circle with a
  // radius line, and below it the distance across the screen
  final float SCALE_X = 100, SCALE_Y = 574;   // circle centre
  final float SCALE_RADIUS = 26.5, SCALE_STROKE = 3;
  final float SCALE_BOX_LEFT = 72, SCALE_BOX_TOP = 610;

  // Placing labels: each frame a spring pulls a box toward its rest spot, boxes closer
  // than LABEL_RANGE push each other apart (harder the closer they get), and our stop's
  // and the next bus's boxes stay inside the screen. Per frame, so they follow FRAME_RATE (fixed). Only the boxes
  // avoid each other, not stubs or lines.
  final float LABEL_SPRING = 0.08;         // share of a push undone per frame (back to rest)
  final float LABEL_RANGE = 40;            // px apart where boxes start pushing
  final float LABEL_PUSH = 0.06;           // share of how far inside the range, per frame
  final float LABEL_MARGIN = 8;            // px from the screen edge
  final float LABEL_FADE = 0.3;            // seconds to fade in or out
  final float OTHERS_FADE = 0.1;           // seconds each group takes to fade in
  final float DOCK_RADIUS = 40;            // metres: Föli must also put a bus this near for it to be at our stop
  final float DOCK_GAP = 6;                // px between the docked stop box and the bus box

  // Föli down (Figma "Frame 65"): no bus data for DOWN_AFTER seconds. The camera stays
  // fully zoomed out, no labels, and a black box with two red rows, centred near the top:
  // ERROR_TITLE, then the source's error ("HTTP 503 UNAVAILABLE", "SIRI_NO_DATA"...).
  // Fades like the labels (LABEL_FADE).
  final float DOWN_AFTER = 30;             // seconds without data: a single failed fetch doesn't count
  final String ERROR_TITLE = "⚠ ERROR, NO DATA ⚠";
  final String ERROR_UNKNOWN = "NO ANSWER";   // no error recorded (a fetch still waiting)
  final float ERROR_TOP = 166;

  /**
   * A label's box on screen and the map point it points at. The box moves with its
   * point right away (as the camera zooms or the bus glides); only how far it's been
   * pushed from its rest spot eases back, with the spring.
   */
  class Label {
    String text;
    float left, top, w, h;    // the box, screen px
    float pointX, pointY;     // the point, screen px
    float above = 0;          // px of box above `top` (the docked stop box), also kept clear
    float alpha = 0;          // 0 = hidden, 1 = shown
    float fade = 1;           // times alpha when drawn and when pushing others
    int group = 0;            // other buses: which group fades in (0 = first)
    String line = "";         // big labels: the line in the top row
    String target = "";       // big labels: what it points at (vehicle id, "stop", + " arrow")
    float dock = 0;           // big labels: our stop's box docked above it, 0 = hidden, 1 = shown
    int outGroup = -1;        // other buses, outro: which group fades out (-1 = came too late: hidden)
    boolean ours = false;     // other buses: our line and direction (inverted colours)
    int side = 0;             // the side its pointer leaves from: 0 bottom, 1 right, 2 top, 3 left
    boolean placed = false;   // false until it has a rest spot: then it starts there
    boolean slide = false;    // true: glide over to a new point (the next bus changed)
    float restLeft, restTop;  // last frame's rest spot
    PVector arrow = null;     // off screen: unit direction toward it (the point is then the arrow)

    float shown() { return alpha * fade; }

    /** Fades toward shown or hidden; moves with its point; eases back toward rest. */
    void update(boolean show, float x, float y) {
      alpha = constrain(alpha + (show ? 1 : -1) / (LABEL_FADE * FRAME_RATE), 0, 1);
      pointX = x;
      pointY = y;
      float newLeft = x + LABEL_REST_X - w / 2;
      float newTop = y + LABEL_REST_Y - LABEL_STUB - h;
      if (arrow != null) {
        // The box sits behind its arrow: (x, y) is where the arrow goes
        float reach = arrowReach(this);
        newLeft = x - arrow.x * reach - w / 2;
        newTop = y - arrow.y * reach - h / 2;
      }
      if (!placed || alpha == 0) {
        left = newLeft;   // appears at its rest spot, not flying in from elsewhere
        top = newTop;
        placed = true;
      } else if (!slide) {
        left += newLeft - restLeft;   // carried along with its point
        top += newTop - restTop;
      }
      slide = false;
      restLeft = newLeft;
      restTop = newTop;
      left += (restLeft - left) * LABEL_SPRING;
      top += (restTop - top) * LABEL_SPRING;
    }

    /** Where this label reaches around its point at rest: for the camera's fit. */
    CoreMapCamera.Area area(float mapX, float mapY) {
      return new CoreMapCamera.Area(mapX, mapY,
        min(-LABEL_POINT / 2, LABEL_REST_X - w / 2), LABEL_REST_Y - LABEL_STUB - h - above,
        max(LABEL_POINT / 2, LABEL_REST_X + w / 2), LABEL_POINT / 2);
    }
  }

  float fitZoom = 0;           // the fit before MIN_ZOOM/MAX_ZOOM

  int othersMade = 0;          // other-bus labels made so far: sets each new one's group
  float readyAt = -1;          // seconds into MAIN when the data was ready, -1 = waiting
  float zoomStart = -1;        // seconds into MAIN, fixed once ready

  // Outro state, seconds into OUTRO
  boolean outro = false;
  float outZoom, outX, outY;   // the camera when the outro began
  boolean othersOut = false;   // true once the groups for fading out are picked
  float oursOut = -1;          // when our labels start fading
  float blindsClose = -1;      // when the blinds start closing

  boolean down = false;        // Föli down this frame, see busDown()
  float errorAlpha = 0;        // the error box: 0 = hidden, 1 = shown
  float loaderAlpha = 0;       // the loader: 0 = hidden, 1 = shown
  String loaderText = "";
  float loaderNext = 0;        // now() when its dots change next

  Label stopLabel = new Label();
  Label[] busLabels = {new Label(), new Label()};   // the big labels, see pickDepartures()
  ArrayList<DataBus.Departure> departures = new ArrayList<DataBus.Departure>();   // what they show, this frame
  HashMap<String, Label> otherLabels = new HashMap<String, Label>();   // by vehicle id

  CoreMapCamera camera = new CoreMapCamera(
    mapFrame.getDouble("centerLat"), mapFrame.getDouble("centerLon"),
    mapFrame.getFloat("metresAcross"), mapFrame.getFloat("metresTall"),
    mapFrame.getFloat("sizePx"), mapFrame.getFloat("squash"), width, height);

  /** One bus on the map, moving from (fromX, fromY) to (toX, toY) in map pixels. */
  class Glide {
    float fromX, fromY, toX, toY;
    float start, duration;   // seconds (now())
    boolean moved = false;   // false until its first new position
    String line;
    String destination;

    float x() { return lerp(fromX, toX, progress()); }
    float y() { return lerp(fromY, toY, progress()); }
    float progress() { return duration <= 0 ? 1 : constrain((now() - start) / duration, 0, 1); }
  }

  HashMap<String, Glide> glides = new HashMap<String, Glide>();   // by vehicle id
  DataBus glidesFrom = null;   // the data the glides were last updated from

  void drawIntro() {
    updateGlides();
    down = busDown();
    pickDepartures();
    moveCamera();   // the zoom starts in MAIN, so here it's fully zoomed out
    background(BACKGROUND);
    drawMap();
    drawLabels(false);
    drawOverlay();
    drawBlinds(tl.progress(0, BLINDS_LENGTH));   // linear while tuning
    if (tl.t() >= BLINDS_LENGTH) nextPhase();
  }

  void drawMain() {
    if (readyAt < 0 && (dataReady() || tl.t() >= READY_TIMEOUT)) {
      readyAt = tl.t();
      println("[bus] data " + (dataReady() ? "ready" : "not ready, going on") + " " + nf(readyAt, 0, 1) + " s into MAIN");
      int groups = (othersMade + OTHERS_GROUP - 1) / OTHERS_GROUP;
      zoomStart = readyAt + OTHERS_WAIT + max(0, groups - 1) * OTHERS_STAGGER + OTHERS_FADE + ZOOM_WAIT;
    }
    updateGlides();
    down = busDown();
    pickDepartures();
    moveCamera();
    background(BACKGROUND);
    drawMap();
    drawLabels(true);
    drawOverlay();
    if (readyAt >= 0 && tl.t() >= readyAt + MAIN_LENGTH) nextPhase();
  }

  void drawOutro() {
    if (!outro) {
      outro = true;
      outZoom = camera.zoom;
      outX = camera.x;
      outY = camera.y;
    }
    updateGlides();
    down = busDown();
    pickDepartures();
    moveCamera();
    background(BACKGROUND);
    drawMap();
    drawLabels(true);
    drawOverlay();
    if (blindsClose >= 0) {
      drawBlinds(1 - tl.progress(blindsClose, OUT_BLINDS_LENGTH));
      if (tl.t() >= blindsClose + OUT_BLINDS_LENGTH) nextPhase();
    }
  }

  /**
   * Outro: once zoomed out, picks random groups of the other buses' labels shown now
   * and works out when ours fade and the blinds close (the count sets how long it takes).
   */
  void planOutroFades() {
    float start = OUT_ZOOM_DURATION + OUT_OTHERS_WAIT;
    if (othersOut || tl.t() < start) return;
    othersOut = true;
    ArrayList<Label> shown = new ArrayList<Label>();
    for (Label l : otherLabels.values()) if (l.shown() > 0) shown.add(l);
    java.util.Collections.shuffle(shown);
    for (int i = 0; i < shown.size(); i++) shown.get(i).outGroup = i / OTHERS_GROUP;
    int groups = (shown.size() + OTHERS_GROUP - 1) / OTHERS_GROUP;
    oursOut = start + max(0, groups - 1) * OUT_OTHERS_STAGGER + OUT_OTHERS_FADE + OUT_OURS_WAIT;
    blindsClose = oursOut + LABEL_FADE;
  }

  /** An other bus's label: fading in by group after the blinds, out by group in the outro. */
  float othersFade(Label l, boolean blindsDone) {
    if (!blindsDone || readyAt < 0) return 0;
    if (!outro) return tl.progress(readyAt + OTHERS_WAIT + l.group * OTHERS_STAGGER, OTHERS_FADE);
    if (!othersOut) return 1;
    if (l.outGroup < 0) return 0;
    return 1 - tl.progress(OUT_ZOOM_DURATION + OUT_OTHERS_WAIT + l.outGroup * OUT_OTHERS_STAGGER, OUT_OTHERS_FADE);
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
      } else if (atOurStop(v)) {
        // At our stop: exactly where Föli says, no lagging glide
        g.fromX = g.toX = x;
        g.fromY = g.toY = y;
        g.start = now();
        g.duration = 0;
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
      g.line = v.line;
      g.destination = v.destination;
      updated.put(v.id, g);
    }
    glides = updated;   // buses gone from the data are dropped
  }

  /**
   * What the big labels show, at most two. A line 8 to Runosmäki that Föli flags as
   * standing at our stop counts first, as "NOW", even after Föli has dropped its
   * departure (a late bus can still be boarding); once it moves, waiting at the lights
   * too, it's out. With a bus at the stop: two labels, that bus and the next departure
   * (or the two at the stop). Without: one, the next departure. Once a frame.
   * Departures without a live bus are left out until they have a design (PLAN.md §5):
   * drawn on the stop, they looked like a bus standing there.
   */
  void pickDepartures() {
    departures.clear();
    DataBus bus = store.bus();
    if (bus == null || down) return;
    boolean anyAtStop = false;
    for (DataBus.Vehicle v : bus.vehicles) {
      if (!atOurStop(v)) continue;
      anyAtStop = true;
      if (!hasDeparture(bus, v.id)) departures.add(new DataBus.Departure(v.line, v.destination, CoreClock.now(), v.id));
    }
    for (DataBus.Departure d : bus.departures) {
      if (vehicleOf(bus, d.vehicleId) == null) continue;
      if (d.vehicleId != null && bus.vehicles.stream().anyMatch(v -> v.id.equals(d.vehicleId) && atOurStop(v))) anyAtStop = true;
      departures.add(d);
    }
    int keep = anyAtStop ? busLabels.length : 1;
    while (departures.size() > keep) departures.remove(departures.size() - 1);
  }

  /** Fresh data with the other buses in, or Föli down (nothing to wait for). */
  boolean dataReady() {
    if (down) return true;
    DataBus bus = store.bus();
    return bus != null && bus.othersMillis > 0
      && System.currentTimeMillis() - bus.othersMillis <= READY_MAX_AGE * 1000;
  }

  /** The bus source: true once it has had no data for DOWN_AFTER seconds, or never had any after an error. */
  boolean busDown() {
    DataSource s = busSource();
    if (s == null || s.status() == DataSource.Status.WAITING) return false;
    float age = s.secondsSinceUpdate();
    return age < 0 || age > DOWN_AFTER;
  }

  DataSource busSource() {
    for (DataSource s : store.sources()) if (s.name().equals("bus")) return s;
    return null;
  }

  /**
   * A line 8 to Runosmäki standing at our stop: Föli says so (its stop id, DataBusFoli)
   * and its reported position is within DOCK_RADIUS. Both, never one alone.
   */
  boolean atOurStop(DataBus.Vehicle v) {
    return v != null && v.atStop && v.line.equals(OUR_LINE) && v.destination.equals(OUR_DESTINATION)
      && metresFromStop(v.lat, v.lon) <= DOCK_RADIUS;
  }

  DataBus.Vehicle vehicleOf(DataBus bus, String id) {
    if (bus == null || id == null) return null;
    for (DataBus.Vehicle v : bus.vehicles) if (v.id.equals(id)) return v;
    return null;
  }

  /** Straight-line metres from our stop, by the data's position (not where it's drawn). */
  float metresFromStop(double lat, double lon) {
    float px = dist(camera.mapX(lat, lon), camera.mapY(lat, lon),
      camera.mapX(DataBus.STOP_LAT, DataBus.STOP_LON), camera.mapY(DataBus.STOP_LAT, DataBus.STOP_LON));
    return px * mapFrame.getFloat("metresAcross") / mapFrame.getFloat("sizePx");
  }

  boolean hasDeparture(DataBus bus, String vehicleId) {
    for (DataBus.Departure d : bus.departures) if (vehicleId.equals(d.vehicleId)) return true;
    return false;
  }

  /** The glide of the bus driving a departure, or null if it has no live bus. */
  Glide busOf(DataBus.Departure d) {
    return d.vehicleId == null ? null : glides.get(d.vehicleId);
  }

  /**
   * Zoomed out on the whole map, then in to the stop and the big labels' buses, following them.
   * The fit is kept between MIN_ZOOM and MAX_ZOOM; with no live bus, NO_BUS_ZOOM on the stop.
   */
  void moveCamera() {
    if (outro) {
      // Back out to the whole map, from wherever the camera was
      float q = CoreEase.inOutQuart(tl.progress(0, OUT_ZOOM_DURATION));
      camera.zoom = outZoom * pow(camera.minZoom() / outZoom, q);
      camera.x = lerp(outX, camera.mapWidth / 2, q);
      camera.y = lerp(outY, camera.mapHeight / 2, q);
      camera.clamp();
      return;
    }
    float lastZoom = camera.zoom, lastX = camera.x, lastY = camera.y;
    float stopX = camera.mapX(DataBus.STOP_LAT, DataBus.STOP_LON);
    float stopY = camera.mapY(DataBus.STOP_LAT, DataBus.STOP_LON);

    // Where the camera is heading: the stop and the live buses, with their labels at rest
    // (sizes from the last frame), worked out by the camera itself
    ArrayList<CoreMapCamera.Area> stopOnly = new ArrayList<CoreMapCamera.Area>();
    stopOnly.add(stopLabel.area(stopX, stopY));
    ArrayList<CoreMapCamera.Area> both = new ArrayList<CoreMapCamera.Area>(stopOnly);
    for (int i = 0; i < departures.size(); i++) {
      Glide g = busOf(departures.get(i));
      if (g != null) both.add(busLabels[i].area(g.x(), g.y()));
    }
    if (down) {
      camera.zoom = camera.minZoom();   // Föli down: the whole map
      camera.x = camera.mapWidth / 2;
      camera.y = camera.mapHeight / 2;
    } else if (both.size() > 1) {
      camera.fitAreas(both, FIT_MARGIN, 1000);
      fitZoom = camera.zoom;
      if (fitZoom > MAX_ZOOM) camera.fitAreas(both, FIT_MARGIN, MAX_ZOOM);
      if (fitZoom < MIN_ZOOM) {
        // Closer than the fit: the bus may leave the screen, the stop mustn't
        camera.zoom = MIN_ZOOM;
        camera.keepInView(stopOnly, FIT_MARGIN);
      }
    } else {
      camera.fitAreas(stopOnly, FIT_MARGIN, NO_BUS_ZOOM);
      fitZoom = camera.zoom;
    }
    float toZoom = camera.zoom, fitX = camera.x, fitY = camera.y;

    float p = zoomStart < 0 ? 0 : CoreEase.inOutQuart(tl.progress(zoomStart, ZOOM_DURATION));
    if (p < 1) {
      float zoomedOut = camera.minZoom();
      // Zoom changes by the same ratio every frame, so going 1× → 3× feels even
      camera.zoom = zoomedOut * pow(toZoom / zoomedOut, p);
      camera.x = lerp(camera.mapWidth / 2, fitX, p);
      camera.y = lerp(camera.mapHeight / 2, fitY, p);
    } else {
      // Then follow softly, so a jump in the fit (a bus entering the map) doesn't snap
      camera.zoom = lastZoom * pow(toZoom / lastZoom, CAMERA_FOLLOW);
      camera.x = lerp(lastX, fitX, CAMERA_FOLLOW);
      camera.y = lerp(lastY, fitY, CAMERA_FOLLOW);
    }
    camera.clamp();
  }

  /** The black frame and the scale, on top of the map and the labels. */
  void drawOverlay() {
    pushStyle();
    noFill();
    stroke(BACKGROUND);
    strokeWeight(FRAME_STROKE);
    strokeJoin(ROUND);
    float inset = FRAME_INSET + FRAME_STROKE / 2;   // Figma's border is inside the box
    rect(inset, inset, width - 2 * inset, height - 2 * inset, FRAME_RADIUS - FRAME_STROKE / 2);

    stroke(MAP_YELLOW);
    strokeWeight(SCALE_STROKE);
    circle(SCALE_X, SCALE_Y, 2 * SCALE_RADIUS);
    line(SCALE_X, SCALE_Y, SCALE_X + SCALE_RADIUS - 0.5, SCALE_Y);

    textFont(fontMapLabel);
    String text = distanceText(width / camera.zoom * mapFrame.getFloat("metresAcross") / mapFrame.getFloat("sizePx"));
    noStroke();
    fill(BACKGROUND);
    rect(SCALE_BOX_LEFT, SCALE_BOX_TOP, textWidth(text) + 2 * LABEL_PAD, LABEL_ROW, LABEL_RADIUS);
    fill(MAP_YELLOW);
    textAlign(LEFT, BASELINE);
    text(text, SCALE_BOX_LEFT + LABEL_PAD, SCALE_BOX_TOP + LABEL_BASELINE);
    popStyle();
  }

  /** "2.3 KM" from 1 km up, "650 M" below (to 10 m). Not String.format: that would use a comma in Finnish. */
  String distanceText(float metres) {
    if (metres < 1000) return round(metres / 10) * 10 + " M";
    int tenths = round(metres / 100);
    return tenths / 10 + "." + tenths % 10 + " KM";
  }

  /** Black over the part of each blind that isn't open yet: the map is drawn only once. */
  void drawBlinds(float open) {
    pushStyle();
    noStroke();
    fill(BACKGROUND);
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

  /**
   * Places the labels (see Label and the LABEL_ numbers), then draws them: all stubs,
   * lines and points first, then the other buses, our stop, the next bus last (on top).
   */
  void drawLabels(boolean blindsDone) {
    pushStyle();
    textFont(fontMapLabel);
    if (outro) planOutroFades();
    boolean oursShown = oursOut < 0 || tl.t() < oursOut;   // the outro fades ours last

    // A big label is docked (carries our stop's box) while its bus stands at our stop
    // (atOurStop()). It still points at the bus itself, never at the stop.
    float stopX = camera.mapX(DataBus.STOP_LAT, DataBus.STOP_LON);
    float stopY = camera.mapY(DataBus.STOP_LAT, DataBus.STOP_LON);
    boolean[] docked = new boolean[busLabels.length];
    int boxOn = -1;   // which big label carries the stop box
    for (int i = 0; i < departures.size(); i++) {
      docked[i] = atOurStop(vehicleOf(store.bus(), departures.get(i).vehicleId));
      if (docked[i] && boxOn < 0) boxOn = i;
    }

    // Our stop: shown while on screen, except while docked on a big label
    float sx = camera.screenX(stopX), sy = camera.screenY(stopY);
    stopLabel.text = STOP_ICON + " " + STOP_LABEL;
    stopLabel.w = textWidth(stopLabel.text) + 2 * LABEL_PAD;
    stopLabel.h = LABEL_ROW;
    boolean ready = blindsDone && readyAt >= 0;   // no labels before the data is in
    stopLabel.update(ready && onScreen(sx, sy) && boxOn < 0 && oursShown && !down, sx, sy);

    // Every other bus on screen: its line number. After the blinds they fade in by group;
    // shuffled, so each label made gets a random group.
    ArrayList<String> ids = new ArrayList<String>(glides.keySet());
    java.util.Collections.shuffle(ids);
    for (String id : ids) {
      Glide o = glides.get(id);
      float x = camera.screenX(o.x()), y = camera.screenY(o.y());
      boolean show = !down && onScreen(x, y) && departures.stream().noneMatch(d -> id.equals(d.vehicleId));
      Label l = otherLabels.get(id);
      if (l == null) {
        if (!show) continue;
        l = new Label();
        l.group = othersMade++ / OTHERS_GROUP;
        otherLabels.put(id, l);
      }
      l.text = o.line;
      l.ours = o.line.equals(OUR_LINE) && o.destination.equals(OUR_DESTINATION);
      l.w = textWidth(l.text) + 2 * LABEL_PAD;
      l.h = LABEL_ROW;
      l.fade = othersFade(l, blindsDone);
      l.update(show, x, y);
    }
    // Faded out, or the bus is gone from the data: dropped
    otherLabels.entrySet().removeIf(e -> e.getValue().alpha == 0 || !glides.containsKey(e.getKey()));

    // The big labels (their squares are the only mark of their buses), or our stop when
    // docked. Off screen, an arrow near the screen edge points toward the bus instead.
    for (int i = 0; i < busLabels.length; i++) {
      Label b = busLabels[i];
      b.dock = constrain(b.dock + (i == boxOn ? 1 : -1) / (LABEL_FADE * FRAME_RATE), 0, 1);
      if (i >= departures.size()) {
        b.update(false, b.pointX, b.pointY);
        continue;
      }
      DataBus.Departure d = departures.get(i);
      Glide g = busOf(d);
      if (g == null) {   // data newer than the glides: none this frame
        b.update(false, b.pointX, b.pointY);
        continue;
      }
      float x = camera.screenX(g.x()), y = camera.screenY(g.y());
      PVector p = towardEdge(x, y);
      b.arrow = onScreen(x, y) ? null : new PVector(x - width / 2, y - height / 2).normalize();
      b.text = minutesText(d);
      b.line = d.line;
      b.w = textWidth(b.text) + 2 * LABEL_PAD;
      b.h = 2 * (LABEL_ROW + BUS_ROW_PAD);
      b.above = i == boxOn ? stopLabel.h + DOCK_GAP : 0;
      // A new bus (or docking): the label glides over instead of jumping
      String target = (docked[i] ? "stop" : d.vehicleId) + (b.arrow != null ? " arrow" : "");
      if (!target.equals(b.target)) b.slide = true;
      b.target = target;
      b.update(ready && oursShown, p.x, p.y);
    }

    ArrayList<Label> all = new ArrayList<Label>();
    for (Label l : otherLabels.values()) if (l.shown() > 0) all.add(l);
    if (stopLabel.alpha > 0) all.add(stopLabel);
    for (Label b : busLabels) if (b.alpha > 0) all.add(b);
    pushApart(all);
    // Only ours stay inside the screen; other buses' labels may hang over the edge
    keepOnScreen(stopLabel);
    for (Label b : busLabels) keepOnScreen(b);

    strokeJoin(ROUND);   // no spike where a rounded rect's outline closes
    for (Label l : all) if (l.arrow == null) drawPointer(l, l.shown());
    for (Label l : otherLabels.values()) if (l.shown() > 0) drawOtherBox(l, l.shown());
    if (stopLabel.alpha > 0) drawStopBox(stopLabel.left, stopLabel.top, stopLabel, stopLabel.alpha);
    for (int i = busLabels.length - 1; i >= 0; i--) {   // the first on top
      Label b = busLabels[i];
      if (b.alpha == 0) continue;
      drawBusBox(b);
      if (b.arrow != null) drawArrow(b);
      // Docked: our stop's box above the big label, left edges lined up
      if (b.dock > 0) drawStopBox(b.left, b.top - DOCK_GAP - stopLabel.h, stopLabel, min(b.alpha, b.dock));
    }

    errorAlpha = constrain(errorAlpha + (down && blindsDone && oursShown ? 1 : -1) / (LABEL_FADE * FRAME_RATE), 0, 1);
    if (errorAlpha > 0) drawErrorBox(errorAlpha);
    loaderAlpha = constrain(loaderAlpha + (blindsDone && readyAt < 0 && !down && !outro ? 1 : -1) / (LABEL_FADE * FRAME_RATE), 0, 1);
    if (loaderAlpha > 0) drawLoader(loaderAlpha);
    popStyle();
  }

  /** Waiting for data: black box, centred where the error box goes, random braille dots in yellow. */
  void drawLoader(float alpha) {
    if (now() >= loaderNext) {
      loaderText = "";
      for (int i = 0; i < LOADER_CELLS; i++) loaderText += (char) (0x2800 + int(random(1, 256)));   // U+2801–28FF: 1 to 8 dots
      loaderNext = now() + LOADER_INTERVAL;
    }
    textFont(fontChar.pfont);   // has the braille range made up front (ui_assets.pde)
    float w = textWidth(loaderText) + 2 * LABEL_PAD;
    float a = alpha * 255;
    noStroke();
    fill(BACKGROUND, a);
    rect((width - w) / 2, ERROR_TOP, w, LABEL_ROW, LABEL_RADIUS);
    fill(MAP_YELLOW, a);
    textAlign(CENTER, BASELINE);
    text(loaderText, width / 2, ERROR_TOP + LABEL_BASELINE);
    textFont(fontMapLabel);
  }

  /** Föli down: black box, centred, two red rows (ERROR_TITLE, then the error). */
  void drawErrorBox(float alpha) {
    DataSource s = busSource();
    String message = s == null || s.lastError() == null ? ERROR_UNKNOWN : s.lastError().toUpperCase();
    float w = max(textWidth(ERROR_TITLE), textWidth(message)) + 2 * LABEL_PAD;
    float a = alpha * 255;
    noStroke();
    fill(BACKGROUND, a);
    rect((width - w) / 2, ERROR_TOP, w, 2 * LABEL_ROW, LABEL_RADIUS);
    fill(RED, a);
    textAlign(CENTER, BASELINE);
    text(ERROR_TITLE, width / 2, ERROR_TOP + LABEL_BASELINE);
    text(message, width / 2, ERROR_TOP + LABEL_ROW + LABEL_BASELINE);
  }

  /**
   * (x, y) itself if it's on screen, else where the line from the screen's middle to
   * it crosses the edge, EDGE_INSET inside.
   */
  PVector towardEdge(float x, float y) {
    if (onScreen(x, y)) return new PVector(x, y);
    float dx = x - width / 2, dy = y - height / 2;
    float t = min((width / 2 - EDGE_INSET) / abs(dx), (height / 2 - EDGE_INSET) / abs(dy));
    return new PVector(width / 2 + dx * t, height / 2 + dy * t);
  }

  boolean onScreen(float x, float y) {
    return x >= 0 && x <= width && y >= 0 && y <= height;
  }

  /**
   * Boxes closer than LABEL_RANGE push apart, gently at first and harder the deeper
   * they get: the push grows from 0 at LABEL_RANGE apart, so boxes ease away from each
   * other before they touch instead of bouncing off. Direction: from one centre to the
   * other, relative to the boxes' sizes, so boxes side by side move sideways and
   * stacked ones up and down.
   */
  void pushApart(ArrayList<Label> labels) {
    for (int i = 0; i < labels.size(); i++) {
      for (int j = i + 1; j < labels.size(); j++) {
        Label a = labels.get(i), b = labels.get(j);
        float aTop = a.top - a.above, aH = a.h + a.above;   // whole box, docked stop included
        float bTop = b.top - b.above, bH = b.h + b.above;
        // How far inside each other's range, across and down (> 0 on both: pushing)
        float inX = min(a.left + a.w, b.left + b.w) - max(a.left, b.left) + LABEL_RANGE;
        float inY = min(aTop + aH, bTop + bH) - max(aTop, bTop) + LABEL_RANGE;
        if (inX <= 0 || inY <= 0) continue;
        float dx = (b.left + b.w / 2 - a.left - a.w / 2) / (a.w + b.w);
        float dy = (bTop + bH / 2 - aTop - aH / 2) / (aH + bH);
        float d = mag(dx, dy);
        if (d == 0) { dx = 1; d = 1; }   // exactly on top of each other: pick a side
        // A label still fading in pushes only as hard as it shows
        float move = min(inX, inY) * LABEL_PUSH / 2 * min(a.shown(), b.shown());
        a.left -= dx / d * move;
        a.top -= dy / d * move;
        b.left += dx / d * move;
        b.top += dy / d * move;
      }
    }
  }

  /** The box and its stub stay inside the screen, LABEL_MARGIN from the edge. */
  void keepOnScreen(Label l) {
    l.left = constrain(l.left, LABEL_MARGIN, width - LABEL_MARGIN - l.w);
    l.top = constrain(l.top, LABEL_MARGIN + l.above, height - LABEL_MARGIN - LABEL_STUB - l.h);
  }

  /** "6 MIN"; "NOW" only while its bus stands at our stop (atOurStop()), else "0 MIN" under a minute. */
  String minutesText(DataBus.Departure d) {
    if (atOurStop(vehicleOf(store.bus(), d.vehicleId))) return "NOW";
    long minutes = java.time.Duration.between(CoreClock.now(), d.time).toMinutes();
    return Math.max(0, minutes) + " MIN";   // Math.max keeps the long: Processing's max() turns it into a float ("5.0")
  }

  /** Our stop: yellow box, black text, "⟟ B3" on one row; at (left, top), on its own or docked. */
  void drawStopBox(float left, float top, Label l, float alpha) {
    float a = alpha * 255;
    fill(MAP_YELLOW, a);
    drawLabelBox(left, top, l.w, l.h, a);
    fill(BACKGROUND, a);
    textAlign(LEFT, BASELINE);
    text(l.text, left + LABEL_PAD, top + LABEL_BASELINE);
  }

  /** Another bus: black box, no border, yellow line number; our line and direction inverted. */
  void drawOtherBox(Label l, float alpha) {
    float a = alpha * 255;
    noStroke();
    fill(l.ours ? MAP_YELLOW : BACKGROUND, a);
    rect(l.left, l.top, l.w, l.h, LABEL_RADIUS);
    fill(l.ours ? BACKGROUND : MAP_YELLOW, a);
    textAlign(LEFT, BASELINE);
    text(l.text, l.left + LABEL_PAD, l.top + LABEL_BASELINE);
  }

  /** Two rows: "⇄  8" black on yellow, then the minutes (l.text) yellow on black, white when "NOW" (at our stop). */
  void drawBusBox(Label l) {
    float a = l.alpha * 255;
    fill(BACKGROUND, a);
    drawLabelBox(l.left, l.top, l.w, l.h, a);
    noStroke();
    fill(MAP_YELLOW, a);
    float row = LABEL_ROW + BUS_ROW_PAD;   // each half of the box
    rect(l.left, l.top, l.w, row, LABEL_RADIUS, LABEL_RADIUS, 0, 0);
    fill(BACKGROUND, a);
    textAlign(LEFT, BASELINE);
    text("⇄", l.left + LABEL_PAD, l.top + BUS_ROW_PAD + LABEL_BASELINE);
    textAlign(RIGHT, BASELINE);
    text(l.line, l.left + l.w - LABEL_PAD, l.top + BUS_ROW_PAD + LABEL_BASELINE);
    fill(l.text.equals("NOW") ? WHITE : MAP_YELLOW, a);   // white only while it stands at our stop
    textAlign(LEFT, BASELINE);
    text(l.text, l.left + LABEL_PAD, l.top + row + LABEL_BASELINE);
  }

  /** A rounded box in the current fill, with the yellow border inside its edge. */
  void drawLabelBox(float left, float top, float w, float h, float a) {
    stroke(MAP_YELLOW, a);
    strokeWeight(LABEL_BORDER);
    float inset = LABEL_BORDER / 2;   // Figma's border is inside the box
    rect(left + inset, top + inset, w - LABEL_BORDER, h - LABEL_BORDER, LABEL_RADIUS - inset);
  }

  /**
   * From a box's middle along its arrow's direction: how far to the arrow's middle
   * (where that line leaves the box, plus ARROW_GAP).
   */
  float arrowReach(Label l) {
    float tx = l.arrow.x == 0 ? Float.MAX_VALUE : (l.w / 2) / abs(l.arrow.x);
    float ty = l.arrow.y == 0 ? Float.MAX_VALUE : (l.h / 2) / abs(l.arrow.y);
    return min(tx, ty) + ARROW_GAP;
  }

  /** The off-screen arrow beside the box (wherever pushing moved it), pointing out. */
  void drawArrow(Label l) {
    float reach = arrowReach(l);
    pushMatrix();
    translate(l.left + l.w / 2 + l.arrow.x * reach, l.top + l.h / 2 + l.arrow.y * reach);
    rotate(atan2(l.arrow.y, l.arrow.x));
    noStroke();
    fill(MAP_YELLOW, l.alpha * 255);
    // Tip along +x, centred on its middle
    triangle(ARROW_LENGTH / 2, 0, -ARROW_LENGTH / 2, -ARROW_WIDTH / 2, -ARROW_LENGTH / 2, ARROW_WIDTH / 2);
    popMatrix();
  }

  /**
   * A stub straight out from the middle of the box's side facing the point, then a
   * line to the point, then the square. The side only changes once another one faces
   * the point clearly better (POINTER_STICK), so it doesn't flicker near a corner.
   * A point closer than the stub's length: no stub, the line goes from the side.
   */
  void drawPointer(Label l, float alpha) {
    float top = l.top - l.above;   // the docked stop box counts as part of the box
    float h = l.h + l.above;
    float cx = l.left + l.w / 2, cy = top + h / 2;
    // The point's direction from the middle, in half box sizes: the corners are the diagonals
    float dx = (l.pointX - cx) / (l.w / 2), dy = (l.pointY - cy) / (h / 2);
    float[] facing = {dy, dx, -dy, -dx};   // how much each side faces the point
    int best = 0;
    for (int i = 1; i < 4; i++) if (facing[i] > facing[best]) best = i;
    if (facing[best] > facing[l.side] * POINTER_STICK) l.side = best;

    float[] nx = {0, 1, 0, -1}, ny = {1, 0, -1, 0};   // each side's outward direction
    float sx = cx + nx[l.side] * l.w / 2, sy = cy + ny[l.side] * h / 2;
    float out = (l.pointX - sx) * nx[l.side] + (l.pointY - sy) * ny[l.side];   // point's distance out from the side
    float stub = out > LABEL_STUB ? LABEL_STUB : 0;
    float a = alpha * 255;
    stroke(MAP_YELLOW, a);
    strokeWeight(2);
    if (stub > 0) line(sx, sy, sx + nx[l.side] * stub, sy + ny[l.side] * stub);
    line(sx + nx[l.side] * stub, sy + ny[l.side] * stub, l.pointX, l.pointY);
    noStroke();
    fill(MAP_YELLOW, a);
    rect(l.pointX - LABEL_POINT / 2, l.pointY - LABEL_POINT / 2, LABEL_POINT, LABEL_POINT);
  }
}
