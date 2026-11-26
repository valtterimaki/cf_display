import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.TreeMap;
import javax.xml.parsers.DocumentBuilderFactory;
import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.NodeList;

/**
 * Weather from FMI (Ilmatieteen laitos) open data: the hourly point forecast, no API key.
 * See docs/weather.md. "Now" is the forecast hour nearest to now.
 */
public class DataWeatherFmi extends DataSource {

  private static final Duration TIMEOUT = Duration.ofSeconds(20);
  private static final String URL = "https://opendata.fmi.fi/wfs?service=WFS&version=2.0.0&request=getFeature"
    + "&storedquery_id=fmi::forecast::edited::weather::scandinavia::point::simple"
    + "&parameters=Temperature,WeatherSymbol3&timestep=60&latlon=%.4f,%.4f";

  private final DataStore store;
  private final double latitude, longitude;
  private final HttpClient http = HttpClient.newBuilder().connectTimeout(TIMEOUT).build();

  public DataWeatherFmi(DataStore store, double latitude, double longitude) {
    super("weather", 900);   // every 15 minutes
    this.store = store;
    this.latitude = latitude;
    this.longitude = longitude;
  }

  protected void fetch() throws Exception {
    String url = String.format(Locale.ROOT, URL, latitude, longitude);
    HttpRequest request = HttpRequest.newBuilder(URI.create(url)).timeout(TIMEOUT).GET().build();
    HttpResponse<byte[]> response = http.send(request, HttpResponse.BodyHandlers.ofByteArray());
    if (response.statusCode() != 200) throw new IOException("HTTP " + response.statusCode());

    List<DataWeather.Hour> hours = parse(response.body());
    if (hours.isEmpty()) throw new IOException("no forecast hours in the answer");

    DataWeather weather = new DataWeather(null, hours, latitude, longitude, null);
    DataWeather.Hour current = weather.hourAt(CoreClock.now());
    if (current == null) current = hours.get(0);
    store.setWeather(new DataWeather(current, hours, latitude, longitude, null));
  }

  /**
   * The answer has one element per hour and parameter:
   *   <BsWfs:Time>2026-11-26T16:00:00Z</BsWfs:Time>
   *   <BsWfs:ParameterName>Temperature</BsWfs:ParameterName>
   *   <BsWfs:ParameterValue>-4.15</BsWfs:ParameterValue>
   * Hours with a missing value ("NaN") are left out.
   */
  private List<DataWeather.Hour> parse(byte[] xml) throws Exception {
    DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
    factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);   // no tricks from outside data
    Document document = factory.newDocumentBuilder().parse(new ByteArrayInputStream(xml));

    Map<Instant, Float> temperatures = new TreeMap<>();
    Map<Instant, Float> symbols = new TreeMap<>();
    NodeList elements = document.getElementsByTagName("BsWfs:BsWfsElement");
    for (int i = 0; i < elements.getLength(); i++) {
      Element element = (Element) elements.item(i);
      Instant time = Instant.parse(text(element, "BsWfs:Time"));
      float value = Float.parseFloat(text(element, "BsWfs:ParameterValue"));
      if (Float.isNaN(value)) continue;
      String name = text(element, "BsWfs:ParameterName");
      if (name.equals("Temperature")) temperatures.put(time, value);
      if (name.equals("WeatherSymbol3")) symbols.put(time, value);
    }

    List<DataWeather.Hour> hours = new ArrayList<>();
    for (Map.Entry<Instant, Float> entry : temperatures.entrySet()) {
      Float symbol = symbols.get(entry.getKey());
      if (symbol == null) continue;
      LocalDateTime time = LocalDateTime.ofInstant(entry.getKey(), ZoneId.systemDefault());
      hours.add(new DataWeather.Hour(time, entry.getValue(), DataWeather.fromSymbol(Math.round(symbol))));
    }
    return hours;
  }

  private static String text(Element parent, String tag) {
    return parent.getElementsByTagName(tag).item(0).getTextContent().trim();
  }
}
