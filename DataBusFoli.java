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
 * Line 8 from Föli's live stop feed (SIRI stop monitoring, https://data.foli.fi/siri/sm/1913),
 * plus every other bus near the stop from the all-vehicles feed (https://data.foli.fi/siri/vm).
 *
 * The stop feed (about 5 KB, every fetch) has every coming departure from the stop, and
 * for the monitored ones the live position of the bus that will drive it, even if it's
 * still on its way the other direction. The all-vehicles feed is about 1 MB of JSON
 * (176 KB gzipped), so it's fetched only every ALL_EVERY-th time (15 s): Föli updates
 * positions about every 15 s anyway (measured 2026-12-08). Both feeds use the same
 * vehicle ids.
 *
 * Neither feed has headings, so they're worked out from how each bus moved since the
 * last answer.
 */
public class DataBusFoli extends DataSource {

  private static final String URL = "https://data.foli.fi/siri/sm/1913";   // Kauppatori B3
  private static final String URL_ALL = "https://data.foli.fi/siri/vm";
  private static final int ALL_EVERY = 3;            // fetches: 3 × 5 s = 15 s
  private static final double NEAR_METRES = 2000;    // other buses this near the stop are kept
  private static final String LINE = "8";
  private static final Duration TIMEOUT = Duration.ofSeconds(10);
  private static final double MIN_MOVE_METRES = 5;   // less: GPS jitter, keep the old heading

  private final DataStore store;
  private final HttpClient http = HttpClient.newBuilder().connectTimeout(TIMEOUT).build();
  private final Map<String, DataBus.Vehicle> lastSeen = new HashMap<>();   // by vehicle id
  private List<DataBus.Vehicle> nearby = new ArrayList<>();   // from the last all-vehicles fetch
  private int fetches = 0;

  public DataBusFoli(DataStore store) {
    super("bus", 5);
    this.store = store;
  }

  protected void fetch() throws Exception {
    if (fetches++ % ALL_EVERY == 0) nearby = fetchNearby();
    JSONObject answer = get(URL);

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
      // Its destination now: the all-vehicles feed has its current trip. The stop feed's is
      // the trip it will drive past us, which may come only after a turn the other way.
      String destination = r.getString("destinationdisplay", "");
      for (DataBus.Vehicle n : nearby) if (n.id.equals(id)) destination = n.destination;
      vehicles.add(new DataBus.Vehicle(id, LINE, destination, lat, lon, newHeading(lastSeen.get(id), lat, lon), r.getBoolean("vehicleatstop", false)));
    }
    departures.sort(Comparator.comparing(d -> d.time));

    // The other buses, unless the stop feed already had them (its positions are fresher)
    for (DataBus.Vehicle v : nearby) {
      if (vehicles.stream().noneMatch(w -> w.id.equals(v.id))) {
        vehicles.add(new DataBus.Vehicle(v.id, v.line, v.destination, v.lat, v.lon, newHeading(lastSeen.get(v.id), v.lat, v.lon), v.atStop));
      }
    }

    lastSeen.clear();
    for (DataBus.Vehicle v : vehicles) lastSeen.put(v.id, v);
    store.setBus(new DataBus(departures, vehicles));
  }

  /** Every bus with a position within NEAR_METRES of the stop, any line. */
  private List<DataBus.Vehicle> fetchNearby() throws Exception {
    JSONObject all = get(URL_ALL).getJSONObject("result").getJSONObject("vehicles");
    List<DataBus.Vehicle> found = new ArrayList<>();
    for (Object key : all.keys()) {
      JSONObject v = all.getJSONObject((String) key);
      if (!v.hasKey("latitude")) continue;
      double lat = v.getDouble("latitude"), lon = v.getDouble("longitude");
      double north = (lat - DataBus.STOP_LAT) * 111319.5;
      double east = (lon - DataBus.STOP_LON) * 111319.5 * Math.cos(Math.toRadians(lat));
      if (Math.hypot(north, east) > NEAR_METRES) continue;
      String line = v.getString("publishedlinename", v.getString("lineref", "?"));
      found.add(new DataBus.Vehicle(v.getString("vehicleref", (String) key), line, v.getString("destinationname", ""), lat, lon, Float.NaN, v.getBoolean("vehicleatstop", false)));
    }
    return found;
  }

  /** One Föli answer as JSON; throws unless it's HTTP 200 with status OK. */
  private JSONObject get(String url) throws Exception {
    HttpRequest request = HttpRequest.newBuilder(URI.create(url)).timeout(TIMEOUT).GET().build();
    HttpResponse<byte[]> response = http.send(request, HttpResponse.BodyHandlers.ofByteArray());
    if (response.statusCode() != 200) throw new IOException("HTTP " + response.statusCode());

    byte[] body = response.body();
    // Föli sometimes gzips without being asked, and Java doesn't unpack it by itself
    if (response.headers().firstValue("Content-Encoding").orElse("").equals("gzip")) {
      body = new GZIPInputStream(new ByteArrayInputStream(body)).readAllBytes();
    }
    JSONObject answer = JSONObject.parse(new String(body, StandardCharsets.UTF_8));
    if (!answer.getString("status", "").equals("OK")) throw new IOException("Föli status " + answer.getString("status", "?"));
    return answer;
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
