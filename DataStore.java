import java.util.List;
import java.util.concurrent.CopyOnWriteArrayList;

/**
 * The latest data from all sources, in one place.
 *
 * Sources write here from background threads; screens read from here while drawing.
 * Each piece of data is an immutable object that gets replaced whole, so a screen
 * never sees a half-updated value.
 *
 * A value is null until its source has fetched successfully once — screens
 * should handle that (e.g. show "--").
 */
public class DataStore {

  private volatile DataWeather weather = null;
  private volatile DataCalendar calendar = null;
  private volatile DataBus bus = null;

  private final List<DataSource> sources = new CopyOnWriteArrayList<>();

  // --- sources ---

  /** Add a source and start it fetching. */
  public void addSource(DataSource source) {
    sources.add(source);
    source.start();
    System.out.println("[data] started source: " + source.name() + " (" + source.getClass().getSimpleName() + ")");
  }

  public List<DataSource> sources() {
    return sources;
  }

  // --- data ---

  private volatile DataWeather weatherOverride = null;

  /** The debug panel's fake weather if it's on, otherwise the source's. */
  public DataWeather weather() {
    return weatherOverride != null ? weatherOverride : weather;
  }

  /** From the weather debug panel. null = back to the real data. */
  public void setWeatherOverride(DataWeather weather) {
    this.weatherOverride = weather;
  }

  public void setWeather(DataWeather weather) {
    this.weather = weather;
  }

  public DataCalendar calendar() {
    return calendar;
  }

  public void setCalendar(DataCalendar calendar) {
    this.calendar = calendar;
  }

  public DataBus bus() {
    return bus;
  }

  public void setBus(DataBus bus) {
    this.bus = bus;
  }

  /**
   * True while the bus screen shows or is coming soon (CoreTriggers decides): only then
   * does DataBusFoli fetch anything (the stop feed and the 1.7 MB all-vehicles feed).
   */
  private volatile boolean otherBusesWanted = false;

  public boolean otherBusesWanted() {
    return otherBusesWanted;
  }

  /** Turning it on fetches right away, not at the next tick: the bus screen waits for it. */
  public void setOtherBusesWanted(boolean wanted) {
    boolean turnedOn = wanted && !otherBusesWanted;
    this.otherBusesWanted = wanted;
    if (turnedOn) for (DataSource s : sources) if (s.name().equals("bus")) s.fetchNow();
  }

  // --- design preview (DataPreview) ---

  private volatile int previewCount = 0;

  /** How many new previews have arrived since startup. */
  public int previewCount() {
    return previewCount;
  }

  public void newPreview() {
    previewCount++;   // only the DataPreview thread writes it
  }
}
