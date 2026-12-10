// Bus timetables (docs/bus.md): a map around the stop, later with live line 8 buses
// and the next departures.
//
// The map (one retained PShape from ui_assets.pde), the labels and the camera. Labels:
// our stop, the bus of the next line 8 departure (minutes left), and every other bus on
// screen (its line). Intro: window blinds open from black to the fully zoomed-out map.
// Then the camera zooms in so the stop and the next bus both show, and keeps following
// that bus. No outro yet.
//
// Föli sends a new position about every 15 s; each bus glides from where it's drawn
// to its new position, over as long as the last update took, so it moves steadily.

class ScreenBus extends CoreScreen {

  final float MAIN_LENGTH = 15;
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

  final String STOP_LABEL = "B3";
  final String STOP_ICON = "⟟";            // on its own row above STOP_LABEL
  final String OUR_LINE = "8", OUR_DESTINATION = "Runosmäki";   // other buses like this: inverted label

  // Frame over the map (Figma "Rectangle 549"): black rounded outline, inset from the edge
  final float FRAME_INSET = 32, FRAME_RADIUS = 80, FRAME_STROKE = 4;
  // Scale, fixed bottom left (Figma "Ellipse 22", "Line 61", "Frame 66"): a circle with a
  // radius line, and below it the distance across the screen
  final float SCALE_X = 100, SCALE_Y = 574;   // circle centre
  final float SCALE_RADIUS = 26.5, SCALE_STROKE = 3;
  final float SCALE_BOX_LEFT = 72, SCALE_BOX_TOP = 610;          // our stop (DataBus.STOP_LAT/LON)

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
  final float DOCK_RADIUS = 40;            // metres: a bus this near the stop is at the stop
  final float DOCK_GAP = 6;                // px between the docked stop box and the bus box
  final float LEAVE_RADIUS = 80;           // metres: a bus Föli dropped stays "NOW" until drawn this far from the stop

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
  String busTarget = "";       // what the bus label points at: a vehicle id, or "stop"

  int othersMade = 0;          // other-bus labels made so far: sets each new one's group
  float zoomStart = -1;        // seconds into MAIN, fixed on its first frame

  Label stopLabel = new Label();
  Label busLabel = new Label();
  HashMap<String, Label> otherLabels = new HashMap<String, Label>();   // by vehicle id
  float dockAlpha = 0;         // the stop box docked on the bus label: 0 = hidden, 1 = shown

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
    updateLeaving();
    moveCamera();   // the zoom starts in MAIN, so here it's fully zoomed out
    background(BACKGROUND);
    drawMap();
    drawLabels(false);
    drawOverlay();
    drawBlinds();
    if (tl.t() >= BLINDS_LENGTH) nextPhase();
  }

  void drawMain() {
    if (zoomStart < 0) {
      int groups = (othersMade + OTHERS_GROUP - 1) / OTHERS_GROUP;
      zoomStart = OTHERS_WAIT + max(0, groups - 1) * OTHERS_STAGGER + OTHERS_FADE + ZOOM_WAIT;
    }
    updateGlides();
    updateLeaving();
    moveCamera();
    background(BACKGROUND);
    drawMap();
    drawLabels(true);
    drawOverlay();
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
      g.line = v.line;
      g.destination = v.destination;
      updated.put(v.id, g);
    }
    glides = updated;   // buses gone from the data are dropped
  }

  /**
   * The next departure, or null. Föli drops a departure as the bus pulls away, but we
   * draw positions up to ~30 s late: so while that bus is still drawn near the stop it
   * stays the next departure, "NOW" (see updateLeaving()).
   */
  DataBus.Departure nextDeparture() {
    if (leaving != null) return leaving;
    DataBus bus = store.bus();
    return bus == null || bus.departures.isEmpty() ? null : bus.departures.get(0);
  }

  DataBus.Departure lastNext = null;   // Föli's next departure last frame
  DataBus.Departure leaving = null;    // one Föli dropped while its bus was still near the stop

  /**
   * Once a frame: if Föli just dropped the next departure and its bus is drawn near the
   * stop, keep it as `leaving` until the bus is drawn LEAVE_RADIUS away (or gone). Found
   * by vehicle id, so a line 8 at the stop going the other way is never picked up.
   */
  void updateLeaving() {
    DataBus bus = store.bus();
    DataBus.Departure next = bus == null || bus.departures.isEmpty() ? null : bus.departures.get(0);
    if (lastNext != null && lastNext.vehicleId != null && !hasDeparture(bus, lastNext.vehicleId)
        && nearStop(lastNext.vehicleId, LEAVE_RADIUS)) {
      leaving = new DataBus.Departure(lastNext.line, lastNext.destination, CoreClock.now(), lastNext.vehicleId);
      println("[bus] " + leaving.vehicleId + " dropped by Föli but still at the stop: NOW until it leaves");
    }
    lastNext = next;
    if (leaving != null && !nearStop(leaving.vehicleId, LEAVE_RADIUS)) {
      println("[bus] " + leaving.vehicleId + " has left the stop");
      leaving = null;
    }
  }

  boolean hasDeparture(DataBus bus, String vehicleId) {
    if (bus != null) for (DataBus.Departure d : bus.departures) if (vehicleId.equals(d.vehicleId)) return true;
    return false;
  }

  /** Is this bus drawn within `metres` of our stop? False if it's not in the data. */
  boolean nearStop(String vehicleId, float metres) {
    Glide g = glides.get(vehicleId);
    if (g == null) return false;
    float stopX = camera.mapX(DataBus.STOP_LAT, DataBus.STOP_LON);
    float stopY = camera.mapY(DataBus.STOP_LAT, DataBus.STOP_LON);
    return dist(g.x(), g.y(), stopX, stopY) <= metres * mapFrame.getFloat("sizePx") / mapFrame.getFloat("metresAcross");
  }

  /** The glide of the bus driving the next departure, or null if it has no live bus. */
  Glide nextBus() {
    DataBus.Departure d = nextDeparture();
    return d == null || d.vehicleId == null ? null : glides.get(d.vehicleId);
  }

  /**
   * Zoomed out on the whole map, then in to the stop and the next bus, following it.
   * The fit is kept between MIN_ZOOM and MAX_ZOOM; with no live bus, NO_BUS_ZOOM on the stop.
   */
  void moveCamera() {
    float lastZoom = camera.zoom, lastX = camera.x, lastY = camera.y;
    float stopX = camera.mapX(DataBus.STOP_LAT, DataBus.STOP_LON);
    float stopY = camera.mapY(DataBus.STOP_LAT, DataBus.STOP_LON);
    Glide next = nextBus();

    // Where the camera is heading: the stop and the bus, with their labels at rest
    // (sizes from the last frame), worked out by the camera itself
    ArrayList<CoreMapCamera.Area> stopOnly = new ArrayList<CoreMapCamera.Area>();
    stopOnly.add(stopLabel.area(stopX, stopY));
    if (next != null) {
      ArrayList<CoreMapCamera.Area> both = new ArrayList<CoreMapCamera.Area>(stopOnly);
      both.add(busLabel.area(next.x(), next.y()));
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

  /**
   * Places the labels (see Label and the LABEL_ numbers), then draws them: all stubs,
   * lines and points first, then the other buses, our stop, the next bus last (on top).
   */
  void drawLabels(boolean blindsDone) {
    pushStyle();
    textFont(fontMapLabel);

    // The next bus is docked on our stop while it's there, or when it has no live bus
    DataBus.Departure next = nextDeparture();
    Glide g = nextBus();
    float stopX = camera.mapX(DataBus.STOP_LAT, DataBus.STOP_LON);
    float stopY = camera.mapY(DataBus.STOP_LAT, DataBus.STOP_LON);
    float dockPx = DOCK_RADIUS * mapFrame.getFloat("sizePx") / mapFrame.getFloat("metresAcross");
    boolean docked = next != null && (g == null || dist(g.x(), g.y(), stopX, stopY) <= dockPx);
    dockAlpha = constrain(dockAlpha + (docked ? 1 : -1) / (LABEL_FADE * FRAME_RATE), 0, 1);

    // Our stop: shown while on screen, except while docked on the bus label
    float sx = camera.screenX(stopX), sy = camera.screenY(stopY);
    stopLabel.text = STOP_LABEL;
    stopLabel.w = max(textWidth(STOP_ICON), textWidth(STOP_LABEL)) + 2 * LABEL_PAD;
    stopLabel.h = 2 * LABEL_ROW;
    stopLabel.update(onScreen(sx, sy) && !docked, sx, sy);

    // Every other bus on screen: its line number. After the blinds they fade in by group;
    // shuffled, so each label made gets a random group.
    ArrayList<String> ids = new ArrayList<String>(glides.keySet());
    java.util.Collections.shuffle(ids);
    for (String id : ids) {
      Glide o = glides.get(id);
      float x = camera.screenX(o.x()), y = camera.screenY(o.y());
      boolean show = onScreen(x, y) && !(next != null && id.equals(next.vehicleId));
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
      l.fade = blindsDone ? tl.progress(OTHERS_WAIT + l.group * OTHERS_STAGGER, OTHERS_FADE) : 0;
      l.update(show, x, y);
    }
    // Faded out, or the bus is gone from the data: dropped
    otherLabels.entrySet().removeIf(e -> e.getValue().alpha == 0 || !glides.containsKey(e.getKey()));

    // The next bus (its label's square is the only mark of it), or our stop when docked.
    // Off screen, an arrow near the screen edge points toward it instead.
    if (next != null) {
      float x = camera.screenX(docked ? stopX : g.x()), y = camera.screenY(docked ? stopY : g.y());
      PVector p = towardEdge(x, y);
      busLabel.arrow = onScreen(x, y) ? null : new PVector(x - width / 2, y - height / 2).normalize();
      busLabel.text = minutesText(next);
      busLabel.w = textWidth(busLabel.text) + 2 * LABEL_PAD;
      busLabel.h = 2 * (LABEL_ROW + BUS_ROW_PAD);
      busLabel.above = docked ? stopLabel.h + DOCK_GAP : 0;
      // A new bus (or docking): the label glides over instead of jumping
      String target = (docked ? "stop" : next.vehicleId) + (busLabel.arrow != null ? " arrow" : "");
      if (!target.equals(busTarget)) busLabel.slide = true;
      busTarget = target;
      busLabel.update(true, p.x, p.y);
    } else {
      busLabel.update(false, busLabel.pointX, busLabel.pointY);
    }
    String line = next != null ? next.line : "8";

    ArrayList<Label> all = new ArrayList<Label>();
    for (Label l : otherLabels.values()) if (l.shown() > 0) all.add(l);
    if (stopLabel.alpha > 0) all.add(stopLabel);
    if (busLabel.alpha > 0) all.add(busLabel);
    pushApart(all);
    // Only ours stay inside the screen; other buses' labels may hang over the edge
    keepOnScreen(stopLabel);
    keepOnScreen(busLabel);

    strokeJoin(ROUND);   // no spike where a rounded rect's outline closes
    for (Label l : all) if (l.arrow == null) drawPointer(l, l.shown());
    for (Label l : otherLabels.values()) drawOtherBox(l, l.shown());
    if (stopLabel.alpha > 0) drawStopBox(stopLabel.left, stopLabel.top, stopLabel, stopLabel.alpha);
    if (busLabel.alpha > 0) drawBusBox(busLabel, line);
    if (busLabel.alpha > 0 && busLabel.arrow != null) drawArrow(busLabel);
    if (busLabel.alpha > 0 && dockAlpha > 0) {
      // Docked: our stop's box above the bus label, left edges lined up
      drawStopBox(busLabel.left, busLabel.top - DOCK_GAP - stopLabel.h, stopLabel, min(busLabel.alpha, dockAlpha));
    }
    popStyle();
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

  /** "6 MIN", or "NOW" under a minute. */
  String minutesText(DataBus.Departure d) {
    long minutes = java.time.Duration.between(CoreClock.now(), d.time).toMinutes();
    return minutes < 1 ? "NOW" : minutes + " MIN";
  }

  /** Our stop: yellow box, black text, the icon above the stop code; at (left, top), on its own or docked. */
  void drawStopBox(float left, float top, Label l, float alpha) {
    float a = alpha * 255;
    fill(MAP_YELLOW, a);
    drawLabelBox(left, top, l.w, l.h, a);
    fill(BACKGROUND, a);
    textAlign(LEFT, BASELINE);
    text(STOP_ICON, left + LABEL_PAD, top + LABEL_BASELINE);
    text(l.text, left + LABEL_PAD, top + LABEL_ROW + LABEL_BASELINE);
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

  /** Two rows: "⇄  8" black on yellow, then the minutes (l.text) white on black. */
  void drawBusBox(Label l, String line) {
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
    text(line, l.left + l.w - LABEL_PAD, l.top + BUS_ROW_PAD + LABEL_BASELINE);
    fill(WHITE, a);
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
