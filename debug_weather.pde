// Weather debug panel (W key): switch between real and fake weather, and pick the fake
// conditions and temperatures, to see every look of the weather screen. The rows after
// those tune the line-built condition image (ui_condition_lines.pde).
// Like the CRT panel, a dev tool that reads the keyboard directly. Nothing is saved:
// it starts on real data every launch.
//
// Fake data goes into the store as an override (DataStore.setWeatherOverride), so the
// screen needs no special code, and the real source keeps fetching behind it.

boolean weatherPanelOpen = false;
int weatherPanelRow = 0;

boolean weatherFake = false;
int fakeDepartureCondition = DataWeather.Condition.CLOUDY.ordinal();
int fakeDepartureTemperature = -5;
int fakeNowCondition = DataWeather.Condition.CLEAR.ordinal();
int fakeNowTemperature = 19;
int fakeLight = 0;   // 0 = auto (from the sun), then DataWeather.Light values

final String[] WEATHER_PANEL_ROWS = { "data", "departure", "departure °C", "now", "now °C", "light" };
final int FAKE_TEMPERATURE_MIN = -30, FAKE_TEMPERATURE_MAX = 35;

/** From keyPressed(). Returns true if the panel used the key. */
boolean weatherPanelKey(char k, int code) {
  if (k == 'w' || k == 'W') {
    boolean open = !weatherPanelOpen;
    closePanels();
    weatherPanelOpen = open;
    return true;
  }
  if (!weatherPanelOpen) return false;
  if (k == 's' || k == 'S') {
    saveLineSettings();   // a tiny file, only on a key press
    return true;
  }
  if (k != CODED) return false;

  int rows = weatherPanelRowCount();
  if (code == UP) {
    weatherPanelRow = (weatherPanelRow + rows - 1) % rows;
  } else if (code == DOWN) {
    weatherPanelRow = (weatherPanelRow + 1) % rows;
  } else if ((code == LEFT || code == RIGHT) && weatherPanelRow >= WEATHER_PANEL_ROWS.length) {
    changeLineSetting(weatherPanelRow - WEATHER_PANEL_ROWS.length, code == RIGHT ? 1 : -1);
  } else if (code == LEFT || code == RIGHT) {
    changeWeatherPanelRow(code == RIGHT ? 1 : -1);
    applyFakeWeather();
  } else {
    return false;
  }
  return true;
}

int weatherPanelRowCount() {
  return WEATHER_PANEL_ROWS.length + LINE_NAMES.length;
}

void changeWeatherPanelRow(int step) {
  int conditions = DataWeather.Condition.values().length;
  switch (weatherPanelRow) {
    case 0: weatherFake = !weatherFake; break;
    case 1: fakeDepartureCondition = (fakeDepartureCondition + step + conditions) % conditions; break;
    case 2: fakeDepartureTemperature = constrain(fakeDepartureTemperature + step, FAKE_TEMPERATURE_MIN, FAKE_TEMPERATURE_MAX); break;
    case 3: fakeNowCondition = (fakeNowCondition + step + conditions) % conditions; break;
    case 4: fakeNowTemperature = constrain(fakeNowTemperature + step, FAKE_TEMPERATURE_MIN, FAKE_TEMPERATURE_MAX); break;
    case 5: fakeLight = (fakeLight + step + 4) % 4; break;
  }
}

/** Puts the panel's weather into the store, or takes it away when on real data. */
void applyFakeWeather() {
  if (!weatherFake) {
    store.setWeatherOverride(null);
    return;
  }
  DataWeather.Condition[] conditions = DataWeather.Condition.values();
  DataWeather.Hour now = new DataWeather.Hour(CoreClock.now(), fakeNowTemperature, conditions[fakeNowCondition]);

  // Every forecast hour has the departure values, so the departure time always finds them
  java.time.LocalDateTime start = CoreClock.today().atStartOfDay();
  java.util.List<DataWeather.Hour> hours = new ArrayList<DataWeather.Hour>();
  for (int i = 0; i < 48; i++) {
    hours.add(new DataWeather.Hour(start.plusHours(i), fakeDepartureTemperature, conditions[fakeDepartureCondition]));
  }

  DataWeather.Light light = fakeLight == 0 ? null : DataWeather.Light.values()[fakeLight - 1];
  store.setWeatherOverride(new DataWeather(now, hours,
    config.getFloat("weather.latitude", 60.451), config.getFloat("weather.longitude", 22.267), light));
}

void drawWeatherPanel() {
  if (!weatherPanelOpen) return;
  pushStyle();
  textFont(fontDebug);
  textAlign(LEFT, TOP);
  rectMode(CORNER);

  float lineHeight = 18;
  float panelWidth = 330;
  float panelHeight = (weatherPanelRowCount() + 4) * lineHeight + 12;
  float x = width - panelWidth - 12 + 6;   // bottom right, 12 px from the edges
  float y = height - panelHeight - 12 + 6;

  noStroke();
  fill(0, 200);
  rect(x - 6, y - 6, panelWidth, panelHeight, 6);

  fill(120, 255, 140);
  text("WEATHER" + (lineSettingsUnsaved ? "  * lines unsaved" : ""), x, y);
  y += lineHeight * 1.5;

  for (int i = 0; i < weatherPanelRowCount(); i++) {
    boolean isLine = i >= WEATHER_PANEL_ROWS.length;
    int li = i - WEATHER_PANEL_ROWS.length;
    fill(i == weatherPanelRow ? color(255, 255, 140) : color(120, 255, 140));
    text((i == weatherPanelRow ? "> " : "  ") + (isLine ? LINE_NAMES[li] : WEATHER_PANEL_ROWS[i]), x, y);
    String value = !isLine ? weatherPanelValue(i)
                 : li == 11 ? (linesOn() ? "on" : "off")
                 : fmtDecimal(lineValues[li], crtDecimals(LINE_STEP[li]));
    text(value, x + 150, y);
    y += lineHeight;
  }

  fill(200);
  text("Up/Down select  Left/Right change", x, y + lineHeight * 0.5);
  text("S save lines  W close", x, y + lineHeight * 1.5);
  popStyle();
}

String weatherPanelValue(int row) {
  DataWeather.Condition[] conditions = DataWeather.Condition.values();
  switch (row) {
    case 0:  return weatherFake ? "fake" : "real";
    case 1:  return conditions[fakeDepartureCondition].toString().toLowerCase();
    case 2:  return str(fakeDepartureTemperature);
    case 3:  return conditions[fakeNowCondition].toString().toLowerCase();
    case 4:  return str(fakeNowTemperature);
    default: return fakeLight == 0 ? "auto" : DataWeather.Light.values()[fakeLight - 1].toString().toLowerCase();
  }
}

// --- self-check (runs at startup when debug is on) ---

void weatherSelfCheck() {
  selfCheck(DataWeather.fromSymbol(1) == DataWeather.Condition.CLEAR, "symbol 1 is clear");
  selfCheck(DataWeather.fromSymbol(2) == DataWeather.Condition.SOME_CLOUDS, "symbol 2 is some clouds");
  selfCheck(DataWeather.fromSymbol(3) == DataWeather.Condition.CLOUDY, "symbol 3 is cloudy");
  selfCheck(DataWeather.fromSymbol(22) == DataWeather.Condition.RAIN && DataWeather.fromSymbol(82) == DataWeather.Condition.RAIN, "showers and sleet are rain");
  selfCheck(DataWeather.fromSymbol(43) == DataWeather.Condition.SNOW && DataWeather.fromSymbol(51) == DataWeather.Condition.SNOW, "snow");
  selfCheck(DataWeather.fromSymbol(63) == DataWeather.Condition.THUNDER, "thunder");
  selfCheck(DataWeather.fromSymbol(91) == DataWeather.Condition.FOG, "fog");

  // Light: dusk within 30 min of sunrise and sunset
  java.time.LocalDateTime day = java.time.LocalDateTime.of(2026, 11, 26, 0, 0);
  java.time.LocalDateTime rise = day.withHour(8).withMinute(40), set = day.withHour(15).withMinute(20);
  selfCheck(DataWeather.light(day.withHour(8), rise, set) == DataWeather.Light.DARK, "dark before sunrise");
  selfCheck(DataWeather.light(day.withHour(9), rise, set) == DataWeather.Light.DUSK, "dusk after sunrise");
  selfCheck(DataWeather.light(day.withHour(12), rise, set) == DataWeather.Light.DAY, "day at noon");
  selfCheck(DataWeather.light(day.withHour(15).withMinute(45), rise, set) == DataWeather.Light.DUSK, "dusk after sunset");
  selfCheck(DataWeather.light(day.withHour(16).withMinute(30), rise, set) == DataWeather.Light.DARK, "dark at 16:30 in November");

  // Sun in Turku: about 5 h 50 min of daylight at midwinter, about 19 h at midsummer
  java.time.LocalDate winter = java.time.LocalDate.of(2026, 12, 21), summer = java.time.LocalDate.of(2026, 6, 21);
  long winterMinutes = java.time.Duration.between(CoreSun.sunrise(winter, 60.451, 22.267), CoreSun.sunset(winter, 60.451, 22.267)).toMinutes();
  long summerMinutes = java.time.Duration.between(CoreSun.sunrise(summer, 60.451, 22.267), CoreSun.sunset(summer, 60.451, 22.267)).toMinutes();
  selfCheck(winterMinutes > 340 && winterMinutes < 365, "midwinter day length in Turku (" + winterMinutes + " min)");
  selfCheck(summerMinutes > 1120 && summerMinutes < 1160, "midsummer day length in Turku (" + summerMinutes + " min)");
  selfCheck(CoreSun.sunrise(winter, 80, 0).toLocalTime().equals(java.time.LocalTime.NOON), "polar night has no real sunrise");

  // Departure: forecast until the departure time, the weather now after it, forecast again after midnight
  java.time.LocalTime departure = java.time.LocalTime.of(16, 30);
  selfCheck(DataWeather.showsDeparture(day.withHour(8), departure), "08:00 shows the departure");
  selfCheck(!DataWeather.showsDeparture(day.withHour(18).withMinute(42), departure), "18:42 shows now");
  selfCheck(DataWeather.showsDeparture(day.plusDays(1).withMinute(5), departure), "00:05 shows the next departure");

  // Nearest forecast hour, none when the forecast doesn't reach
  java.util.List<DataWeather.Hour> hours = new ArrayList<DataWeather.Hour>();
  hours.add(new DataWeather.Hour(day.withHour(16), -4, DataWeather.Condition.CLEAR));
  hours.add(new DataWeather.Hour(day.withHour(17), -5, DataWeather.Condition.SNOW));
  DataWeather weather = new DataWeather(null, hours, 60.451, 22.267, null);
  selfCheck(weather.hourAt(day.withHour(16).withMinute(20)).temperature == -4, "nearest hour before");
  selfCheck(weather.hourAt(day.withHour(16).withMinute(40)).temperature == -5, "nearest hour after");
  selfCheck(weather.hourAt(day.withHour(20)) == null, "no hour beyond the forecast");

  println("[weather] self-check ok");
}
