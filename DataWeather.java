import java.time.Duration;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.util.List;

/**
 * Weather now and an hourly forecast. Immutable: sources create a new one on every update.
 * Sunrise and sunset aren't in the forecast; light() works them out (CoreSun).
 */
public class DataWeather {

  public enum Condition { CLEAR, SOME_CLOUDS, CLOUDY, RAIN, SNOW, FOG, THUNDER }

  /** How light it is outside. DUSK = within 30 min of sunrise or sunset. */
  public enum Light { DAY, DUSK, DARK }

  public static final long DUSK_MINUTES = 30;

  /** One forecast hour. */
  public static class Hour {
    public final LocalDateTime time;
    public final float temperature;   // °C
    public final Condition condition;

    public Hour(LocalDateTime time, float temperature, Condition condition) {
      this.time = time;
      this.temperature = temperature;
      this.condition = condition;
    }
  }

  public final Hour current;
  public final List<Hour> hours;      // sorted by time
  public final double latitude, longitude;
  public final Light forcedLight;     // null = from the sun; set by the debug panel

  public DataWeather(Hour current, List<Hour> hours, double latitude, double longitude, Light forcedLight) {
    this.current = current;
    this.hours = List.copyOf(hours);
    this.latitude = latitude;
    this.longitude = longitude;
    this.forcedLight = forcedLight;
  }

  /** The forecast hour nearest to `time`, or null if none is within 90 minutes. */
  public Hour hourAt(LocalDateTime time) {
    Hour nearest = null;
    long nearestMinutes = 90;
    for (Hour hour : hours) {
      long minutes = Math.abs(Duration.between(hour.time, time).toMinutes());
      if (minutes <= nearestMinutes) {
        nearest = hour;
        nearestMinutes = minutes;
      }
    }
    return nearest;
  }

  public Light light(LocalDateTime time) {
    if (forcedLight != null) return forcedLight;
    return light(time, CoreSun.sunrise(time.toLocalDate(), latitude, longitude),
                       CoreSun.sunset(time.toLocalDate(), latitude, longitude));
  }

  public static Light light(LocalDateTime time, LocalDateTime sunrise, LocalDateTime sunset) {
    if (Math.abs(Duration.between(sunrise, time).toMinutes()) <= DUSK_MINUTES) return Light.DUSK;
    if (Math.abs(Duration.between(sunset, time).toMinutes()) <= DUSK_MINUTES) return Light.DUSK;
    return time.isAfter(sunrise) && time.isBefore(sunset) ? Light.DAY : Light.DARK;
  }

  /** Before the departure time the screen shows the departure forecast, after it the weather now. */
  public static boolean showsDeparture(LocalDateTime now, LocalTime departure) {
    return now.toLocalTime().isBefore(departure);
  }

  /** FMI's WeatherSymbol3 code → condition. Sleet counts as rain. */
  public static Condition fromSymbol(int code) {
    if (code == 1) return Condition.CLEAR;
    if (code == 2) return Condition.SOME_CLOUDS;
    if (code >= 21 && code <= 33) return Condition.RAIN;    // 21–23 showers, 31–33 rain
    if (code >= 41 && code <= 53) return Condition.SNOW;    // 41–43 snow showers, 51–53 snow
    if (code >= 61 && code <= 64) return Condition.THUNDER;
    if (code >= 71 && code <= 83) return Condition.RAIN;    // 71–73 sleet showers, 81–83 sleet
    if (code >= 91 && code <= 92) return Condition.FOG;
    return Condition.CLOUDY;                                // 3, and anything unknown
  }
}
