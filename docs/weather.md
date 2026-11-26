# Weather

- Screen: `screen_weather.pde` (Figma "weather", node `187:326`). Before the departure
  time (`weather.departure` in config, e.g. `"16:30"`) the big block is the forecast for
  that time and the top-right corner shows the weather now ("NYT"). After it, the big
  block is the weather now with the current time, and the corner is hidden. From
  midnight it's the next departure again.
- Data: `DataWeatherFmi` (`sources.weather: "fmi"`), FMI open data, no API key, every
  15 minutes. One WFS request for the point `weather.latitude` / `weather.longitude`
  (Aurakatu 8, Turku: 60.451, 22.267):
  `storedquery_id=fmi::forecast::edited::weather::scandinavia::point::simple`,
  `parameters=Temperature,WeatherSymbol3`, `timestep=60`. About 72 hours come back,
  starting at the next full hour. The XML is read with the JDK's own parser.
- "Now" is the forecast hour nearest to now (no station observations). Good enough for
  a glance; a separate observations query could replace it if it feels off.
- Conditions: `DataWeather.fromSymbol()` maps `WeatherSymbol3`: 1 clear, 2 some clouds,
  3 cloudy, 21–23 / 31–33 rain, 71–73 / 81–83 sleet → rain, 41–43 / 51–53 snow,
  61–64 thunder, 91–92 fog.
- Light ("Valoisaa / Hämärää / Pimeää"): sunrise and sunset from `CoreSun` (the standard
  sunrise equation, FMI doesn't give them). Hämärää = within 30 min of either.
  Clear sky shows the moon when it isn't Valoisaa.
- Condition images: drawn in code by `drawConditionImage()` from the Figma component
  "condition image" (448 × 307). Fog and thunder are placeholders until designed. All
  image drawing is in that one function, so animated or video versions can replace it.
- Big temperature: Strelka Ultra has no font file here, so each glyph (0–9, °, minus) is
  an SVG outline exported from Figma (frame `188:110`) in `data/glyphs/strelka/`, drawn by
  `drawBigNumber()`. Each SVG is the glyph's full text box (161 px tall, advance wide), so
  glyphs placed side by side space like the font. Digits and ° start at x 331 and grow
  to the right; the minus has a fixed place (x 181) and only shows below zero.
- Debug panel (W key, `debug_weather.pde`): real or fake data; fake picks the departure
  and now conditions and temperatures, and can force the light. Fake data goes into the
  store as an override, the real source keeps fetching behind it. Not saved.
- `DataWeatherFake` (`sources.weather: "fake"`) is for working offline: drifting values,
  1 in 10 fetches fails on purpose.
