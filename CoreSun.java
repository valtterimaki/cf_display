import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;

/**
 * Sunrise and sunset for a date and place, worked out with the standard sunrise
 * equation (https://en.wikipedia.org/wiki/Sunrise_equation). Accurate to a minute
 * or two, which is plenty for "is it light outside". Pure math, no network.
 * Times are in the computer's time zone, like CoreClock.
 */
public class CoreSun {

  /** Sunrise. If the sun never sets that day: midnight. If it never rises: noon. */
  public static LocalDateTime sunrise(LocalDate date, double latitude, double longitude) {
    return riseOrSet(date, latitude, longitude, -1);
  }

  /** Sunset. If the sun never sets that day: the next midnight. If it never rises: noon. */
  public static LocalDateTime sunset(LocalDate date, double latitude, double longitude) {
    return riseOrSet(date, latitude, longitude, 1);
  }

  /** direction -1 = sunrise, 1 = sunset */
  private static LocalDateTime riseOrSet(LocalDate date, double latitude, double longitude, int direction) {
    // Days since 1.1.2000 12:00 UTC (the J2000 epoch); 10957 = epoch day of 1.1.2000
    double n = date.toEpochDay() - 10957;
    double meanSolarTime = n - longitude / 360;

    double anomaly = Math.toRadians((357.5291 + 0.98560028 * meanSolarTime) % 360);
    double center = 1.9148 * Math.sin(anomaly) + 0.02 * Math.sin(2 * anomaly) + 0.0003 * Math.sin(3 * anomaly);
    double eclipticLongitude = Math.toRadians((Math.toDegrees(anomaly) + center + 180 + 102.9372) % 360);
    double transit = 2451545.0 + meanSolarTime + 0.0053 * Math.sin(anomaly) - 0.0069 * Math.sin(2 * eclipticLongitude);

    double declination = Math.asin(Math.sin(eclipticLongitude) * Math.sin(Math.toRadians(23.4397)));
    double lat = Math.toRadians(latitude);
    // -0.833°: the sun's upper edge touching the horizon, with air refraction
    double cosHourAngle = (Math.sin(Math.toRadians(-0.833)) - Math.sin(lat) * Math.sin(declination))
                        / (Math.cos(lat) * Math.cos(declination));

    // Polar day and polar night (not in Turku, but the answer must still make sense)
    if (cosHourAngle < -1) return direction < 0 ? date.atStartOfDay() : date.plusDays(1).atStartOfDay();
    if (cosHourAngle > 1) return date.atTime(12, 0);

    double hourAngleDays = Math.toDegrees(Math.acos(cosHourAngle)) / 360;
    double julianDay = transit + direction * hourAngleDays;
    long millis = Math.round((julianDay - 2440587.5) * 86400000);   // 2440587.5 = 1.1.1970 in Julian days
    return LocalDateTime.ofInstant(Instant.ofEpochMilli(millis), ZoneId.systemDefault());
  }
}
