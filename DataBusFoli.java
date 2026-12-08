import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.zip.GZIPInputStream;
import processing.data.JSONArray;
import processing.data.JSONObject;

/**
 * Line 8 from Föli's live stop feed (SIRI stop monitoring, https://data.foli.fi/siri/sm/1913).
 *
 * One small answer (about 5 KB) has every coming departure from the stop, and for the
 * monitored ones the live position of the bus that will drive it, even if it's still
 * on its way the other direction. That's all the screen needs. The all-vehicles feed
 * (/siri/vm) is 1 MB per call: too much for the Pi every few seconds.
 *
 * Neither feed has headings, so they're worked out from how each bus moved since the
 * last answer. Föli updates positions about every 15 s (measured 2026-12-08).
 */
public class DataBusFoli extends DataSource {

  private static final String URL = "https://data.foli.fi/siri/sm/1913";   // Kauppatori B3
  private static final String LINE = "8";
  private static final Duration TIMEOUT = Duration.ofSeconds(10);
  private static final double MIN_MOVE_METRES = 5;   // less: GPS jitter, keep the old heading

  private final DataStore store;
  private final HttpClient http = HttpClient.newBuilder().connectTimeout(TIMEOUT).build();
  private final Map<String, DataBus.Vehicle> lastSeen = new HashMap<>();   // by vehicle id

  public DataBusFoli(DataStore store) {
    super("bus", 5);
    this.store = store;
  }

  protected void fetch() throws Exception {
    HttpRequest request = HttpRequest.newBuilder(URI.create(URL)).timeout(TIMEOUT).GET().build();
    HttpResponse<byte[]> response = http.send(request, HttpResponse.BodyHandlers.ofByteArray());
    if (response.statusCode() != 200) throw new IOException("HTTP " + response.statusCode());

    byte[] body = response.body();
    // Föli sometimes gzips without being asked, and Java doesn't unpack it by itself
    if (response.headers().firstValue("Content-Encoding").orElse("").equals("gzip")) {
      body = new GZIPInputStream(new ByteArrayInputStream(body)).readAllBytes();
    }
    JSONObject answer = JSONObject.parse(new String(body, StandardCharsets.UTF_8));
    if (!answer.getString("status", "").equals("OK")) throw new IOException("Föli status " + answer.getString("status", "?"));

    List<DataBus.Departure> departures = new ArrayList<>();
    List<DataBus.Vehicle> vehicles = new ArrayList<>();
    JSONArray results = answer.getJSONArray("result");
    for (int i = 0; i < results.size(); i++) {
      JSONObject r = results.getJSONObject(i);
      if (!r.getString("lineref", "").equals(LINE)) continue;

      long seconds = r.getLong("expecteddeparturetime", r.getLong("aimeddeparturetime", 0));
      LocalDateTime time = LocalDateTime.ofInstant(Instant.ofEpochSecond(seconds), ZoneId.systemDefault());
      // Monitored departures carry their bus and its position; the others leave the keys out
      String id = r.hasKey("latitude") ? r.getString("vehicleref", null) : null;
      departures.add(new DataBus.Departure(LINE, r.getString("destinationdisplay", ""), time, id));
      if (id == null) continue;
      if (vehicles.stream().anyMatch(v -> v.id.equals(id))) continue;
      double lat = r.getDouble("latitude"), lon = r.getDouble("longitude");
      vehicles.add(new DataBus.Vehicle(id, LINE, lat, lon, newHeading(lastSeen.get(id), lat, lon)));
    }
    departures.sort(Comparator.comparing(d -> d.time));

    lastSeen.clear();
    for (DataBus.Vehicle v : vehicles) lastSeen.put(v.id, v);
    store.setBus(new DataBus(departures, vehicles));
  }

  /** Heading from the bus's last position to the new one; the old heading if it barely moved. */
  private static float newHeading(DataBus.Vehicle last, double lat, double lon) {
    if (last == null) return Float.NaN;
    double north = (lat - last.lat) * 111319.5;
    double east = (lon - last.lon) * 111319.5 * Math.cos(Math.toRadians(lat));
    if (Math.hypot(north, east) < MIN_MOVE_METRES) return last.heading;
    return heading(north, east);
  }

  /** Compass heading of a move: 0 = north, 90 = east, 0..360. */
  public static float heading(double north, double east) {
    float degrees = (float) Math.toDegrees(Math.atan2(east, north));
    return degrees < 0 ? degrees + 360 : degrees;
  }
}
