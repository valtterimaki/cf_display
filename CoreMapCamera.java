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
   * Zoom and centre so the map points (x1, y1) and (x2, y2) both show, with `margin`
   * screen pixels around them, zoomed in at most `maxZoom`. Then clamp(): if they're
   * too far apart, the map's edge still never shows.
   */
  public void fit(float x1, float y1, float x2, float y2, float margin, float maxZoom) {
    float across = Math.max(Math.abs(x2 - x1), 0.001f);            // in map pixels
    float down = Math.max(Math.abs(y2 - y1) * squash, 0.001f);     // squashed, as on screen
    zoom = Math.min(maxZoom, Math.min((screenWidth - 2 * margin) / across, (screenHeight - 2 * margin) / down));
    x = (x1 + x2) / 2;
    y = (y1 + y2) / 2;
    clamp();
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
