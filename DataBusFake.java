import java.time.LocalDateTime;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.Random;

/**
 * Fake line 8 for working offline. Departures every 12 minutes. Two buses drive a
 * straight 3 km line through the stop toward the north-north-west, so part of the
 * time they're outside the 1 km map. Their positions follow the clock (CoreClock, so
 * "fakeTime" works). Roughly 1 in 10 fetches fails on purpose.
 */
public class DataBusFake extends DataSource {

  private static final double METRES_PER_DEGREE = 111319.5;
  private static final float HEADING = 330;           // degrees, toward Runosmäki-ish
  private static final float ROUTE_LENGTH = 3000;     // metres, the stop in the middle
  private static final float SPEED = 8;               // metres per second (about 30 km/h)
  private static final int DEPARTURE_EVERY = 12;      // minutes

  private final DataStore store;
  private final Random random = new Random();

  public DataBusFake(DataStore store) {
    super("bus", 3);   // positions every few seconds, like the real feed
    this.store = store;
  }

  protected void fetch() throws Exception {
    Thread.sleep(200);  // pretend network delay
    if (random.nextFloat() < 0.1f) throw new Exception("simulated network error");

    LocalDateTime now = CoreClock.now();

    // Two buses half the route apart, each starting again at the far end.
    // The one still before the stop (along < 0) drives the next departure.
    float seconds = now.toLocalTime().toSecondOfDay();
    List<DataBus.Vehicle> vehicles = new ArrayList<>();
    String next = null;
    for (int i = 0; i < 2; i++) {
      float along = (seconds * SPEED + i * ROUTE_LENGTH / 2) % ROUTE_LENGTH - ROUTE_LENGTH / 2;
      if (along < 0) next = "fake" + i;
      double north = along * Math.cos(Math.toRadians(HEADING));
      double east = along * Math.sin(Math.toRadians(HEADING));
      double lat = DataBus.STOP_LAT + north / METRES_PER_DEGREE;
      double lon = DataBus.STOP_LON + east / (METRES_PER_DEGREE * Math.cos(Math.toRadians(DataBus.STOP_LAT)));
      vehicles.add(new DataBus.Vehicle("fake" + i, "8", lat, lon, HEADING));
    }

    // The next five departures, on the minutes 2, 14, 26... past the hour
    List<DataBus.Departure> departures = new ArrayList<>();
    LocalDateTime time = now.truncatedTo(ChronoUnit.HOURS).plusMinutes(2);
    while (departures.size() < 5) {
      if (time.isAfter(now)) departures.add(new DataBus.Departure("8", "Runosmäki", time, departures.isEmpty() ? next : null));
      time = time.plusMinutes(DEPARTURE_EVERY);
    }

    store.setBus(new DataBus(departures, vehicles));
  }
}
