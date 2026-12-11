import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.net.http.HttpTimeoutException;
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
 * Nothing is fetched unless the bus screen shows or is coming (DataStore.otherBusesWanted()).
 * Then the stop feed (about 18 KB, every fetch) has every coming departure from the stop,
 * and for the monitored ones the live position of the bus that will drive it, even if
 * it's still on its way the other direction. The all-vehicles feed is about 1.7 MB of
 * JSON (about 300 KB gzipped, measured 2026-12-11), fetched every ALL_EVERY-th time
 * (15 s): Föli updates positions about every 15 s anyway (measured 2026-12-08). Both
 * feeds use the same vehicle ids.
 *
 * Neither feed has headings, so they're worked out from how each bus moved since the
 * last answer.
 */
public class DataBusFoli extends DataSource {

  private static final String STOP_ID = "1913";   // Kauppatori B3
  private static final String URL = "https://data.foli.fi/siri/sm/" + STOP_ID;
  private static final String URL_ALL = "https://data.foli.fi/siri/vm";
  private static final int ALL_EVERY = 3;            // fetches: 3 × 5 s = 15 s
  private static final double NEAR_METRES = 2000;    // other buses this near the stop are kept
  private static final float NEARBY_MAX_AGE = 45;    // seconds: older other-bus positions are dropped
  private static final String LINE = "8";
  private static final Duration TIMEOUT = Duration.ofSeconds(10);
  private static final double MIN_MOVE_METRES = 5;   // less: GPS jitter, keep the old heading
  private static final long POSITION_MAX_AGE = 60;   // seconds: an older position report isn't shown (Föli keeps them "valid" 10 min)

  private final DataStore store;
  private final HttpClient http = HttpClient.newBuilder().connectTimeout(TIMEOUT).build();
  private final Map<String, DataBus.Vehicle> lastSeen = new HashMap<>();   // by vehicle id
  private List<DataBus.Vehicle> nearby = new ArrayList<>();   // from the last all-vehicles fetch
  private Map<String, String> lineBlocks = new HashMap<>();   // line 8 vehicle id -> its blockref, same fetch
  private Map<String, String> nextStops = new HashMap<>();    // vehicle id -> the stop it's at or heading to, same fetch
  private long nearbyMillis = 0;                              // when `nearby` was fetched, 0 = none
  private int fetches = 0;

  public DataBusFoli(DataStore store) {
    super("bus", 5);
    this.store = store;
  }

  protected void fetch() throws Exception {
    // Nothing at all unless the bus screen shows or is coming (store.otherBusesWanted()):
    // the stop feed alone was 17 KB every 5 s around the clock, about 300 MB a day
    // (measured 2026-12-11). The old data is cleared, so the screen never starts from
    // stale positions; it waits for fresh data anyway (ScreenBus.dataReady()).
    if (!store.otherBusesWanted()) {
      nearby = new ArrayList<>();
      lineBlocks = new HashMap<>();
      nextStops = new HashMap<>();
      nearbyMillis = 0;
      fetches = 0;
      lastSeen.clear();
      store.setBus(null);
      return;
    }
    // The other buses: every ALL_EVERY-th fetch, starting right away. Their feed failing
    // mustn't stop line 8: keep the last ones and try again on the next fetch, but drop
    // them once too old (frozen buses would look like they're standing still).
    if (fetches % ALL_EVERY == 0) {
      try {
        Map<String, String> blocks = new HashMap<>(), stops = new HashMap<>();
        nearby = fetchNearby(blocks, stops);
        lineBlocks = blocks;
        nextStops = stops;
        nearbyMillis = System.currentTimeMillis();
      } catch (Exception e) {
        System.out.println("[data] bus all-vehicles fetch failed: " + e.getMessage());
        fetches--;   // try again next time
        if (System.currentTimeMillis() - nearbyMillis > NEARBY_MAX_AGE * 1000) {
          nearby = new ArrayList<>();
          lineBlocks = new HashMap<>();
          nextStops = new HashMap<>();
          nearbyMillis = 0;
        }
      }
    }
    fetches++;
    JSONObject answer = get(URL);

    List<DataBus.Departure> departures = new ArrayList<>();
    List<DataBus.Vehicle> vehicles = new ArrayList<>();
    JSONArray results = answer.getJSONArray("result");
    for (int i = 0; i < results.size(); i++) {
      JSONObject r = results.getJSONObject(i);
      if (!r.getString("lineref", "").equals(LINE)) continue;

      long seconds = r.getLong("expecteddeparturetime", r.getLong("aimeddeparturetime", 0));
      if (seconds == 0) continue;   // no time at all: would be 1970, first in line as "NOW"
      LocalDateTime time = LocalDateTime.ofInstant(Instant.ofEpochSecond(seconds), ZoneId.systemDefault());
      // Monitored departures carry their bus and its position; the others leave the keys out
      // A frozen position (GPS off) counts as no live bus: never drawn where it no longer is
      String liveId = r.hasKey("latitude") && fresh(r) ? r.getString("vehicleref", null) : null;
      // The stop feed sometimes keeps a stale departure with the wrong bus on it (seen
      // 2026-12-10: "in 3 min" with a bus 1.6 km north, driving away). A bus drives one
      // block (blockref), so if the all-vehicles feed says it's on another block, it isn't
      // this departure's bus. Without that feed (bus screen not showing): no check.
      String block = liveId == null ? null : lineBlocks.get(liveId);
      String id = block != null && !block.equals(r.getString("blockref", block)) ? null : liveId;
      departures.add(new DataBus.Departure(LINE, r.getString("destinationdisplay", ""), time, id));
      if (id == null) continue;
      if (vehicles.stream().anyMatch(v -> v.id.equals(id))) continue;
      double lat = r.getDouble("latitude"), lon = r.getDouble("longitude");
      // Its destination now: the all-vehicles feed has its current trip. The stop feed's is
      // the trip it will drive past us, which may come only after a turn the other way.
      String destination = r.getString("destinationdisplay", "");
      for (DataBus.Vehicle n : nearby) if (n.id.equals(id)) destination = n.destination;
      // Standing at a stop (stop feed, fresh) and that stop is ours (all-vehicles feed): by
      // distance alone a bus at C3, the other direction's stop 38 m away, passed as ours
      // (seen 2026-12-11: "NOW" with no bus at B3). No all-vehicles feed: never at ours.
      boolean atOurs = r.getBoolean("vehicleatstop", false) && STOP_ID.equals(nextStops.get(id));
      vehicles.add(new DataBus.Vehicle(id, LINE, destination, lat, lon, newHeading(lastSeen.get(id), lat, lon), atOurs));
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
    store.setBus(new DataBus(departures, vehicles, nearbyMillis));
  }

  /**
   * Every bus with a position within NEAR_METRES of the stop, any line. Fills `blocks` with
   * every line 8 bus's blockref, and `stops` with each bus's next stop (the one it stands
   * at while vehicleatstop).
   */
  private List<DataBus.Vehicle> fetchNearby(Map<String, String> blocks, Map<String, String> stops) throws Exception {
    JSONObject all = get(URL_ALL).getJSONObject("result").getJSONObject("vehicles");
    List<DataBus.Vehicle> found = new ArrayList<>();
    for (Object key : all.keys()) {
      JSONObject v = all.getJSONObject((String) key);
      if (v.getString("lineref", "").equals(LINE) && v.hasKey("blockref")) blocks.put(v.getString("vehicleref", (String) key), v.getString("blockref"));
      String nextStop = v.getString("next_stoppointref", "");
      stops.put(v.getString("vehicleref", (String) key), nextStop);
      if (!v.hasKey("latitude") || !fresh(v)) continue;
      double lat = v.getDouble("latitude"), lon = v.getDouble("longitude");
      double north = (lat - DataBus.STOP_LAT) * 111319.5;
      double east = (lon - DataBus.STOP_LON) * 111319.5 * Math.cos(Math.toRadians(lat));
      if (Math.hypot(north, east) > NEAR_METRES) continue;
      String line = v.getString("publishedlinename", v.getString("lineref", "?"));
      found.add(new DataBus.Vehicle(v.getString("vehicleref", (String) key), line, v.getString("destinationname", ""), lat, lon, Float.NaN,
        v.getBoolean("vehicleatstop", false) && nextStop.equals(STOP_ID)));
    }
    return found;
  }

  /**
   * One Föli answer as JSON; throws unless it's HTTP 200 with status OK. The error
   * messages are short, for the bus screen's error box: "HTTP 503 UNAVAILABLE",
   * Föli's own status ("SIRI_NO_DATA", seen 2026-12-09), "NO CONNECTION", "TIMEOUT",
   * "BAD ANSWER".
   */
  private JSONObject get(String url) throws Exception {
    HttpRequest request = HttpRequest.newBuilder(URI.create(url)).timeout(TIMEOUT).GET().build();
    HttpResponse<byte[]> response;
    try {
      response = http.send(request, HttpResponse.BodyHandlers.ofByteArray());
    } catch (HttpTimeoutException e) {
      throw new IOException("TIMEOUT");
    } catch (IOException e) {
      throw new IOException("NO CONNECTION");   // offline, DNS, refused (Java's own message is often empty)
    }
    if (response.statusCode() != 200) throw new IOException(httpText(response.statusCode()));

    JSONObject answer;
    try {
      byte[] body = response.body();
      // Föli sometimes gzips without being asked, and Java doesn't unpack it by itself
      if (response.headers().firstValue("Content-Encoding").orElse("").equals("gzip")) {
        body = new GZIPInputStream(new ByteArrayInputStream(body)).readAllBytes();
      }
      answer = JSONObject.parse(new String(body, StandardCharsets.UTF_8));
    } catch (Exception e) {
      throw new IOException("BAD ANSWER");   // not gzip or not JSON
    }
    if (answer == null) throw new IOException("BAD ANSWER");
    String status = answer.getString("status", "?");
    if (!status.equals("OK")) throw new IOException(status);
    return answer;
  }

  /** "HTTP 503 UNAVAILABLE": the code, and a word for the ones a server is likely to send. */
  private static String httpText(int code) {
    switch (code) {
      case 404: return "HTTP 404 NOT FOUND";
      case 429: return "HTTP 429 TOO MANY CALLS";
      case 500: return "HTTP 500 SERVER ERROR";
      case 502: return "HTTP 502 BAD GATEWAY";
      case 503: return "HTTP 503 UNAVAILABLE";
      case 504: return "HTTP 504 GATEWAY TIMEOUT";
      default:  return "HTTP " + code;
    }
  }

  /** The position report (recordedattime, epoch seconds) is at most POSITION_MAX_AGE old. */
  private static boolean fresh(JSONObject r) {
    return System.currentTimeMillis() / 1000 - r.getLong("recordedattime", 0) <= POSITION_MAX_AGE;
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
