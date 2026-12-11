import java.time.LocalDateTime;
import java.util.List;

/**
 * Line 8 at the stop: the next departures, and where the buses near it are now, line 8
 * and every other line (docs/bus.md).
 * Immutable: sources create a new one on every update.
 */
public class DataBus {

  /** Kauppatori B3 (Föli stop 1913): line 8 toward Runosmäki leaves from here. */
  public static final double STOP_LAT = 60.45054, STOP_LON = 22.26705;

  /** One departure from the stop. */
  public static class Departure {
    public final String line;          // "8"
    public final String destination;   // "Runosmäki"
    public final LocalDateTime time;   // expected (live) time if known, else timetable
    public final String vehicleId;     // the bus that will drive it (a Vehicle's id), null if not known

    public Departure(String line, String destination, LocalDateTime time, String vehicleId) {
      this.line = line;
      this.destination = destination;
      this.time = time;
      this.vehicleId = vehicleId;
    }
  }

  /** One bus on the move. */
  public static class Vehicle {
    public final String id;          // the same bus keeps its id between updates
    public final String line;
    public final String destination; // "Runosmäki", "" if not known
    public final double lat, lon;
    public final float heading;      // degrees: 0 = north, 90 = east; NaN = not known yet
    public final boolean atStop;     // standing at our stop (by Föli's stop id, not distance)

    public Vehicle(String id, String line, String destination, double lat, double lon, float heading, boolean atStop) {
      this.atStop = atStop;
      this.id = id;
      this.line = line;
      this.destination = destination;
      this.lat = lat;
      this.lon = lon;
      this.heading = heading;
    }
  }

  public final List<Departure> departures;   // sorted by time
  public final List<Vehicle> vehicles;       // line 8's (any distance) and others near the stop
  public final long othersMillis;            // when the other buses in this were fetched (epoch ms), 0 = none

  public DataBus(List<Departure> departures, List<Vehicle> vehicles, long othersMillis) {
    this.departures = List.copyOf(departures);
    this.vehicles = List.copyOf(vehicles);
    this.othersMillis = othersMillis;
  }
}
