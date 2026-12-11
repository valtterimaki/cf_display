import java.time.LocalDateTime;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.Random;

/**
 * Fake line 8 for working offline. Departures every 12 minutes. Two buses drive a
 * straight 3 km line through the stop toward the north-north-west, so part of the
 * time they're outside the 1 km map. OTHERS buses of other lines drive back and forth
 * on short straight stretches: NEAR of them mostly near Kauppatori (up to SPREAD
 * from the stop), SCATTERED more spread evenly over the whole map. Positions follow the clock (CoreClock, so "fakeTime" works);
 * the other buses are the same every run (fixed seed). Roughly 1 in 10 fetches fails
 * on purpose.
 */
public class DataBusFake extends DataSource {

  private static final double METRES_PER_DEGREE = 111319.5;
  private static final float HEADING = 330;           // degrees, toward Runosmäki-ish
  private static final float ROUTE_LENGTH = 3000;     // metres, the stop in the middle
  private static final float SPEED = 8;               // metres per second (about 30 km/h)
  private static final int DEPARTURE_EVERY = 12;      // minutes

  private static final int NEAR = 20;                 // other-line buses bunched near the stop
  private static final int SCATTERED = 10;            // other-line buses spread evenly over the map
  private static final int OTHERS = NEAR + SCATTERED;
  private static final float MAP_EAST = 450, MAP_NORTH = 700;  // metres, half the map (1000 × 1500) less a margin
  private static final float SPREAD = 900;            // metres from the stop, at most
  private static final float STRETCH = 300;           // metres each drives back and forth
  private static final float OTHER_SPEED = 6;         // metres per second
  private static final String[] OTHER_LINES = {"1", "2", "3", "4", "5A", "6", "7", "9", "12",
      "13", "15", "18", "20", "25", "32", "42", "50", "51", "61", "99"};

  // The other buses: where each stretch's middle is (metres from the stop), its
  // heading, and how far along it the bus was at midnight
  private final float[] otherNorth = new float[OTHERS], otherEast = new float[OTHERS];
  private final float[] otherHeading = new float[OTHERS], otherPhase = new float[OTHERS];

  private final DataStore store;
  private final Random random = new Random();

  public DataBusFake(DataStore store) {
    super("bus", 3);   // positions every few seconds, like the real feed
    this.store = store;
    Random seeded = new Random(8);
    for (int i = 0; i < NEAR; i++) {
      // Squaring the random distance bunches most of them near the stop
      float u = seeded.nextFloat();
      float distance = SPREAD * u * u;
      double angle = seeded.nextFloat() * 2 * Math.PI;
      otherNorth[i] = (float) (distance * Math.cos(angle));
      otherEast[i] = (float) (distance * Math.sin(angle));
      otherHeading[i] = seeded.nextFloat() * 360;
      otherPhase[i] = seeded.nextFloat() * 2 * STRETCH;
    }
    for (int i = NEAR; i < OTHERS; i++) {
      otherNorth[i] = (seeded.nextFloat() * 2 - 1) * MAP_NORTH;
      otherEast[i] = (seeded.nextFloat() * 2 - 1) * MAP_EAST;
      otherHeading[i] = seeded.nextFloat() * 360;
      otherPhase[i] = seeded.nextFloat() * 2 * STRETCH;
    }
  }

  protected void fetch() throws Exception {
    Thread.sleep(200);  // pretend network delay
    if (random.nextFloat() < 0.1f) throw new Exception("simulated network error");

    LocalDateTime now = CoreClock.now();

    // Line 8: two buses half the route apart, each starting again at the far end.
    // The one still before the stop (along < 0) drives the next departure.
    float seconds = now.toLocalTime().toSecondOfDay();
    List<DataBus.Vehicle> vehicles = new ArrayList<>();
    String next = null;
    for (int i = 0; i < 2; i++) {
      float along = (seconds * SPEED + i * ROUTE_LENGTH / 2) % ROUTE_LENGTH - ROUTE_LENGTH / 2;
      if (along < 0) next = "fake" + i;
      double north = along * Math.cos(Math.toRadians(HEADING));
      double east = along * Math.sin(Math.toRadians(HEADING));
      // "At the stop" for its first 20 m past it: its departure is already dropped then,
      // like Föli does while a late bus still stands there
      vehicles.add(vehicle("fake" + i, "8", "Runosmäki", north, east, HEADING, along >= 0 && along < 20));
    }

    // The others: back and forth along their stretch (0 → 2 × STRETCH is there and back)
    for (int i = 0; i < OTHERS; i++) {
      float trip = (seconds * OTHER_SPEED + otherPhase[i]) % (2 * STRETCH);
      boolean back = trip > STRETCH;
      float along = (back ? 2 * STRETCH - trip : trip) - STRETCH / 2;
      double north = otherNorth[i] + along * Math.cos(Math.toRadians(otherHeading[i]));
      double east = otherEast[i] + along * Math.sin(Math.toRadians(otherHeading[i]));
      float heading = back ? (otherHeading[i] + 180) % 360 : otherHeading[i];
      vehicles.add(vehicle("other" + i, OTHER_LINES[i % OTHER_LINES.length], "", north, east, heading, false));
    }

    // The next five departures, on the minutes 2, 14, 26... past the hour
    List<DataBus.Departure> departures = new ArrayList<>();
    LocalDateTime time = now.truncatedTo(ChronoUnit.HOURS).plusMinutes(2);
    while (departures.size() < 5) {
      if (time.isAfter(now)) departures.add(new DataBus.Departure("8", "Runosmäki", time, departures.isEmpty() ? next : null));
      time = time.plusMinutes(DEPARTURE_EVERY);
    }

    store.setBus(new DataBus(departures, vehicles, System.currentTimeMillis()));
  }

  /** A bus at (north, east) metres from the stop. */
  private static DataBus.Vehicle vehicle(String id, String line, String destination, double north, double east, float heading, boolean atStop) {
    double lat = DataBus.STOP_LAT + north / METRES_PER_DEGREE;
    double lon = DataBus.STOP_LON + east / (METRES_PER_DEGREE * Math.cos(Math.toRadians(DataBus.STOP_LAT)));
    return new DataBus.Vehicle(id, line, destination, lat, lon, heading, atStop);
  }
}
