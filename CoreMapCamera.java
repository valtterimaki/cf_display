/**
 * Where the bus map is on screen: lat/lon → map pixels → screen pixels (docs/bus.md).
 *
 * The map SVG is a flat top-down map, sizePx wide, centred on the stop. The camera
 * shows it zoomed in by `zoom` around the map point (x, y), and squashes it vertically
 * by `squash` (the tilted look). Everything placed on the map (stop, buses, labels)
 * goes through screenX/screenY, so it lands on the same spot as the map drawn with
 * the same numbers.
 */
public class CoreMapCamera {

  private static final double METRES_PER_DEGREE = 111319.5;   // same as scripts/map-build.sh

  private final double centerLat, centerLon;
  private final float pxPerMetre;
  public final float mapWidth, mapHeight;   // the SVG's size in map pixels
  private final float screenWidth, screenHeight;

  public final float squash;   // 1 = flat, 0.71 ≈ seen from 45°
  public float zoom = 1;       // screen pixels per map pixel (before the squash)
  public float x, y;           // the map point at the middle of the screen

  public CoreMapCamera(double centerLat, double centerLon, float metresAcross, float metresTall,
                       float sizePx, float squash, float screenWidth, float screenHeight) {
    this.centerLat = centerLat;
    this.centerLon = centerLon;
    this.pxPerMetre = sizePx / metresAcross;
    this.mapWidth = sizePx;
    this.mapHeight = metresTall * pxPerMetre;
    this.squash = squash;
    this.screenWidth = screenWidth;
    this.screenHeight = screenHeight;
    x = mapWidth / 2;
    y = mapHeight / 2;
  }

  // --- lat/lon → map pixels (flat, equirectangular around the centre; y = south) ---

  public float mapX(double lat, double lon) {
    double metresEast = (lon - centerLon) * METRES_PER_DEGREE * Math.cos(Math.toRadians(centerLat));
    return mapWidth / 2 + (float) metresEast * pxPerMetre;
  }

  public float mapY(double lat, double lon) {
    double metresNorth = (lat - centerLat) * METRES_PER_DEGREE;
    return mapHeight / 2 - (float) metresNorth * pxPerMetre;
  }

  // --- map pixels → screen pixels ---

  public float screenX(float mapX) {
    return screenWidth / 2 + (mapX - x) * zoom;
  }

  public float screenY(float mapY) {
    return screenHeight / 2 + (mapY - y) * zoom * squash;
  }

  /** The smallest zoom that still fills the screen (fully zoomed out). */
  public float minZoom() {
    return Math.max(screenWidth / mapWidth, screenHeight / (mapHeight * squash));
  }

  /**
   * Something that must show: a map point (x, y), with a box around it in screen pixels
   * that doesn't scale with the zoom (e.g. a label). left/top are negative: the box
   * reaches that far left of / above the point.
   */
  public static class Area {
    public final float x, y, left, top, right, bottom;

    public Area(float x, float y, float left, float top, float right, float bottom) {
      this.x = x;
      this.y = y;
      this.left = left;
      this.top = top;
      this.right = right;
      this.bottom = bottom;
    }
  }

  /**
   * The highest zoom (at most maxZoom) where all the areas show, `margin` screen pixels
   * from the edge, centred in the room left over. If they don't fit even fully zoomed
   * out, fully zoomed out and centred between them. Then clamp().
   */
  public void fitAreas(java.util.List<Area> areas, float margin, float maxZoom) {
    float lo = minZoom(), hi = Math.max(maxZoom, lo);
    if (fitsAt(hi, areas, margin)) {
      lo = hi;
    } else {
      // Fitting only gets easier zoomed out: halve the range until it's close enough
      for (int i = 0; i < 30; i++) {
        float mid = (lo + hi) / 2;
        if (fitsAt(mid, areas, margin)) lo = mid; else hi = mid;
      }
    }
    zoom = lo;
    float[] r = room(zoom, areas, margin);
    x = (r[0] + r[1]) / 2;
    y = (r[2] + r[3]) / 2;
    clamp();
  }

  /** Moves the centre (zoom unchanged) as little as needed for the areas to show, if they can. */
  public void keepInView(java.util.List<Area> areas, float margin) {
    float[] r = room(zoom, areas, margin);
    if (r[0] <= r[1]) x = Math.max(r[0], Math.min(r[1], x));
    if (r[2] <= r[3]) y = Math.max(r[2], Math.min(r[3], y));
    clamp();
  }

  private boolean fitsAt(float z, java.util.List<Area> areas, float margin) {
    float[] r = room(z, areas, margin);
    return r[0] <= r[1] && r[2] <= r[3];
  }

  /**
   * At zoom z, the centres (map px) where every area shows: {minX, maxX, minY, maxY}.
   * A min above its max: there's no such centre.
   */
  private float[] room(float z, java.util.List<Area> areas, float margin) {
    float minX = -Float.MAX_VALUE, maxX = Float.MAX_VALUE;
    float minY = -Float.MAX_VALUE, maxY = Float.MAX_VALUE;
    float zy = z * squash;
    for (Area a : areas) {
      // screenX = screenWidth / 2 + (a.x - x) * z, and the box must stay inside the margin
      minX = Math.max(minX, a.x - (screenWidth / 2 - margin - a.right) / z);
      maxX = Math.min(maxX, a.x + (screenWidth / 2 - margin + a.left) / z);
      minY = Math.max(minY, a.y - (screenHeight / 2 - margin - a.bottom) / zy);
      maxY = Math.min(maxY, a.y + (screenHeight / 2 - margin + a.top) / zy);
    }
    return new float[] {minX, maxX, minY, maxY};
  }

  /** Keeps the map's edge off screen: zooms in to minZoom() and moves the centre inside. */
  public void clamp() {
    zoom = Math.max(zoom, minZoom());
    float halfWidth = screenWidth / 2 / zoom;                 // in map pixels
    float halfHeight = screenHeight / 2 / (zoom * squash);
    x = Math.max(halfWidth, Math.min(mapWidth - halfWidth, x));
    y = Math.max(halfHeight, Math.min(mapHeight - halfHeight, y));
  }
}
