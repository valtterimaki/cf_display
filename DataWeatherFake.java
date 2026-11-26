import java.time.LocalDateTime;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.Random;

/**
 * Fake weather for working offline. The temperature drifts, the condition changes
 * now and then, and roughly 1 in 10 fetches fails on purpose so error handling gets
 * exercised. To pick exact values, use the weather debug panel (W key) instead.
 */
public class DataWeatherFake extends DataSource {

  private final DataStore store;
  private final double latitude, longitude;
  private final Random random = new Random();

  private float temperature = -3;
  private DataWeather.Condition condition = DataWeather.Condition.CLOUDY;

  public DataWeatherFake(DataStore store, double latitude, double longitude) {
    super("weather", 10);
    this.store = store;
    this.latitude = latitude;
    this.longitude = longitude;
  }

  protected void fetch() throws Exception {
    Thread.sleep(300);  // pretend network delay

    if (random.nextFloat() < 0.1f) {
      throw new Exception("simulated network error");
    }

    temperature += (random.nextFloat() - 0.5f) * 1.6f;
    if (random.nextFloat() < 0.2f) {
      DataWeather.Condition[] all = DataWeather.Condition.values();
      condition = all[random.nextInt(all.length)];
    }

    // 48 hours from the start of this hour, a little warmer each hour
    LocalDateTime start = CoreClock.now().truncatedTo(ChronoUnit.HOURS);
    List<DataWeather.Hour> hours = new ArrayList<>();
    for (int i = 0; i < 48; i++) {
      hours.add(new DataWeather.Hour(start.plusHours(i), temperature + i * 0.2f, condition));
    }
    store.setWeather(new DataWeather(hours.get(0), hours, latitude, longitude, null));
  }
}
