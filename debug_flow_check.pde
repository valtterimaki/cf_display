// Self-check of the screen flow logic (timer, presence, visits). Runs at startup when debug is on.

void flowSelfCheck() {
  // Knob steps: 1 min up to 60 min, 5 min above, max 10 h; always to a whole step
  selfCheck(CoreTimer.stepUp(0) == 60 && CoreTimer.stepUp(60) == 120, "timer steps by 1 min");
  selfCheck(CoreTimer.stepUp(1477) == 1560 && CoreTimer.stepDown(1477) == 1380, "timer leftover seconds: at least a full step");
  selfCheck(CoreTimer.stepUp(3630) == 4200 && CoreTimer.stepDown(37) == 0, "timer leftover seconds above 60 min and near 0");
  selfCheck(CoreTimer.stepUp(3600) == 3900 && CoreTimer.stepDown(3900) == 3600, "timer steps above 60 min");
  selfCheck(CoreTimer.stepDown(3600) == 3540 && CoreTimer.stepDown(60) == 0, "timer steps down");
  selfCheck(CoreTimer.stepDown(3) == 0 && CoreTimer.stepUp(CoreTimer.MAX) == CoreTimer.MAX, "timer limits");

  // Starts 3 s after the last turn; turning while running pauses and adjusts the remaining time
  CoreTimer t = new CoreTimer();
  t.turn(1, 0);
  t.update(2.9, 0);
  selfCheck(t.state() == CoreTimer.State.ADJUSTING, "timer waits for the delay");
  t.update(3, 0.25);   // starts at the next whole second, 0.75 s later
  selfCheck(t.state() == CoreTimer.State.RUNNING && t.remaining(5) == 58.75, "timer runs after the delay, on a whole second");
  t.turn(1, 5);
  selfCheck(t.state() == CoreTimer.State.ADJUSTING && t.remaining(6) == 60, "turning pauses and adjusts");
  t.update(8, 0);
  selfCheck(!t.update(67.9, 0) && t.update(68, 0) && t.isRinging(), "timer rings at zero");
  t.clearAlarm();
  t.turn(1, 20);
  t.turn(-1, 21);
  t.update(30, 0);
  selfCheck(t.state() == CoreTimer.State.IDLE, "turning to zero resets");

  // Days start at 04:00
  CorePresence p = new CorePresence();
  LocalDateTime day = LocalDateTime.of(2026, 11, 9, 0, 0);
  selfCheck(p.wake(day.plusHours(3), 0), "first wake ever");
  selfCheck(p.wake(day.plusHours(5), 10), "04:00 starts a new day");
  selfCheck(!p.wake(day.plusHours(12), 20), "later wake the same day");
  selfCheck(p.presentFor(80) == 60 && p.awayFor(80) == 60, "presence times count from the wake");

  // Bus timetables only from 14:00
  CoreTriggers rules = new CoreTriggers(new DataStore(), new CoreScheduler(), new CorePresence(), new CoreTimer());
  selfCheck(!rules.rotationNow(day.plusHours(13).plusMinutes(59)).contains("bus"), "no bus before 14:00");
  selfCheck(rules.rotationNow(day.plusHours(14)).contains("bus"), "bus from 14:00");

  // Bus headings from movement
  selfCheck(DataBusFoli.heading(1, 0) == 0 && DataBusFoli.heading(0, 1) == 90, "heading north and east");
  selfCheck(DataBusFoli.heading(-1, 0) == 180 && DataBusFoli.heading(0, -1) == 270, "heading south and west");

  // Bus map camera: 1 km × 1.5 km map, 720 px wide, squashed to half height
  CoreMapCamera cam = new CoreMapCamera(60, 22, 1000, 1500, 720, 0.5, 720, 720);
  selfCheck(cam.mapX(60, 22) == 360 && cam.mapY(60, 22) == 540, "map centre is the frame centre");
  selfCheck(abs(cam.mapY(61, 22) - (540 - 111319.5 * 0.72)) < 1, "1° north is 111 km × 0.72 px up");
  cam.zoom = 0.1;
  cam.x = 0;
  cam.clamp();
  // squashed 1080 px tall map is 540 px: zooms in to 4/3 to fill 720, then 540 map px fill the width
  selfCheck(abs(cam.zoom - 4 / 3.0) < 0.001 && abs(cam.screenX(0)) < 0.01 && abs(cam.screenY(0)) < 0.01,
            "camera never shows the map edge");
  ArrayList<CoreMapCamera.Area> two = new ArrayList<CoreMapCamera.Area>();
  two.add(new CoreMapCamera.Area(300, 500, 0, 0, 0, 0));
  two.add(new CoreMapCamera.Area(420, 500, 0, 0, 0, 0));
  cam.fitAreas(two, 0, 8);   // 120 px across fills 720 px: 6×
  selfCheck(abs(cam.zoom - 6) < 0.001 && abs(cam.x - 360) < 0.01 && abs(cam.y - 500) < 0.01, "camera fits two points");
  ArrayList<CoreMapCamera.Area> boxed = new ArrayList<CoreMapCamera.Area>();
  boxed.add(new CoreMapCamera.Area(360, 500, 0, -120, 120, 0));   // a 120 px box up-right of it
  cam.fitAreas(boxed, 0, 8);
  selfCheck(cam.zoom == 8 && abs(cam.screenX(360) + 120 - 720 / 2.0 - 60) < 0.01, "camera fit stops at the max zoom, box centred");
  cam.zoom = 6;
  cam.x = 360;
  boxed.clear();
  boxed.add(new CoreMapCamera.Area(430, 500, 0, 0, 100, 0));   // at 780 px on screen, box to 880
  cam.keepInView(boxed, 0);
  selfCheck(abs(cam.screenX(430) + 100 - 720) < 0.01, "camera keeps a box in view, moving as little as needed");

  // Event alert from 15 min before an event until 10 min after it started; all-day events don't count
  DataStore calendarStore = new DataStore();
  LocalDateTime meeting = day.plusHours(10);
  java.util.List<DataCalendar.Event> events = new ArrayList<DataCalendar.Event>();
  events.add(new DataCalendar.Event("", meeting, meeting.plusHours(1), false, false));
  events.add(new DataCalendar.Event("", day, day.plusDays(1), true, false));
  calendarStore.setCalendar(new DataCalendar(events));
  CoreTriggers alerts = new CoreTriggers(calendarStore, new CoreScheduler(), new CorePresence(), new CoreTimer());
  selfCheck(!alerts.eventAlertDue(meeting.minusMinutes(16)), "no alert 16 min before");
  selfCheck(alerts.eventAlertDue(meeting.minusMinutes(14)), "alert 14 min before");
  selfCheck(alerts.eventAlertDue(meeting.plusMinutes(9)), "alert 9 min after start");
  selfCheck(!alerts.eventAlertDue(meeting.plusMinutes(11)), "no alert 11 min after start");

  println("[flow] self-check ok");
}
