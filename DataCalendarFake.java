import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;

/**
 * Fake calendar for development. Events are placed relative to program start.
 * The first one starts 5.5 minutes after launch, so the "event coming up" trigger
 * (5 minutes ahead) fires about 30 seconds after starting.
 * Two events have already ended, to show past ones.
 * "Design review" has a call and overlaps "Lunch", to show both on the calendar.
 */
public class DataCalendarFake extends DataSource {

  private final DataStore store;
  private final List<DataCalendar.Event> events = new ArrayList<>();

  public DataCalendarFake(DataStore store) {
    super("calendar", 30);
    this.store = store;

    LocalDateTime start = CoreClock.now().withNano(0);
    addEvent("Breakfast",       start.minusMinutes(150), 30, false);   // already ended
    addEvent("Email",           start.minusMinutes(60),  20, false);   // already ended
    addEvent("Stand-up",        start.plusSeconds(330), 15,  false);
    addEvent("Design review",   start.plusMinutes(45),  90,  true);
    addEvent("Lunch",           start.plusMinutes(120), 45,  false);
    addEvent("1:1",             start.plusMinutes(240), 30,  true);
    addEvent("Friday beers",    start.plusMinutes(420), 120, false);
  }

  protected void fetch() throws Exception {
    Thread.sleep(200);  // pretend network delay
    store.setCalendar(new DataCalendar(events));
  }

  private void addEvent(String title, LocalDateTime startTime, int minutes, boolean hasCall) {
    events.add(new DataCalendar.Event(title, startTime, startTime.plusMinutes(minutes), false, hasCall));
  }
}
