// Home: analog clock with a timer widget, shown between visits (Figma "Home clock").
// After 3 minutes it's done and a visit starts (see CoreTriggers.planVisit).
//
// Timer widget, only while the timer runs: a bronze arc from a hand to the time the
// timer ends (it shrinks toward the hand), and the countdown in the middle.
// Over an hour left it's on the hour scale from the hour hand, under an hour on the
// minute scale from the minute hand. A missed alarm shows nothing yet (PLAN.md §5).
//
// Minute tics: every 12 minutes from 8:00 to 17:00 (none between 5 and 8 on the dial), only those still ahead.
//
// Event dots: today's calendar events at their start time on the hour scale.
// Filled = still to come, outlined = ended.
//
// Intro and outro not designed yet. The drawing is split into parts (dial, hands,
// timer, time) so they can be animated separately later.

class ScreenHome extends CoreScreen {

  final float MAIN_LENGTH = 180;

  // Distances from the center, from the Figma frame (720 × 720, center 360, 360).
  // Positive = toward the hand's tip, negative = the tail behind the center.
  // Hands are tapered pills: widths are the round ends' diameters.
  final float TIC_FROM = 232, TIC_TO = 264, TIC_WIDTH = 4;   // round ends
  // Minute tics every 12 minutes from 8:00 to 17:00, only for the time still ahead.
  final int MINI_FIRST_HOUR = 8, MINI_LAST_HOUR = 17, MINI_STEP = 12;   // minutes
  final float MINI_FROM = 239, MINI_TO = 247;
  final float HOUR_TIP = 118, HOUR_TAIL = -28, HOUR_TIP_WIDTH = 24, HOUR_TAIL_WIDTH = 25.8;
  final float SLOT_TIP = 70, SLOT_TAIL = -12, SLOT_TIP_WIDTH = 9.25, SLOT_TAIL_WIDTH = 10;  // black slot in the hour hand
  final float MINUTE_TIP = 216, MINUTE_TAIL = -51, MINUTE_TIP_WIDTH = 15.9, MINUTE_TAIL_WIDTH = 21.7;
  final float MINUTE_LINE = 4;   // the minute hand is an outline, drawn inside its shape
  final float SECOND_AT = 248, SECOND_WIDTH = 12, SECOND_LENGTH = 24, SECOND_RADIUS = 2;
  final float ARC_DIAMETER = 409;   // middle of the arc; inner edge at 193, outer at 216 (TIMER_ARC_WIDTH)
  final float EVENT_AT = 176, EVENT_DIAMETER = 21, EVENT_LINE = 3;   // 24 px across with the outline

  final float TIME_BASELINE = 687;        // both texts centered on x
  final float COUNTDOWN_BASELINE = 487;

  void drawIntro() {
    nextPhase();
  }

  void drawMain() {
    LocalDateTime time = CoreClock.now();
    drawFace(time);

    pushMatrix();
    translate(width / 2, height / 2);
    drawTimerArc(time);
    popMatrix();
    drawCountdown();

    if (tl.t() >= MAIN_LENGTH) nextPhase();
  }

  /** Everything but the timer widget. The set timer screen fades it in and out. */
  void drawFace(LocalDateTime time) {
    background(BACKGROUND);
    pushMatrix();
    translate(width / 2, height / 2);
    drawDial();
    drawMiniTics(time);
    drawHands(time);
    drawEvents(time);
    popMatrix();
    drawTime(time);
  }

  void drawOutro() {
    nextPhase();
  }

  // --- parts (drawn around the center, except the texts) ---

  void drawDial() {
    noStroke();
    fill(CLOCK_TIC);
    for (int i = 0; i < 12; i++) {
      drawTic(i * TWO_PI / 12, TIC_FROM, TIC_TO);
    }
  }

  void drawMiniTics(LocalDateTime time) {
    noStroke();
    fill(CLOCK_TIC);
    for (int hour = MINI_FIRST_HOUR; hour < MINI_LAST_HOUR; hour++) {
      for (int minute = MINI_STEP; minute < 60; minute += MINI_STEP) {   // full hours have big tics
        LocalDateTime tic = time.toLocalDate().atTime(hour, minute);
        if (tic.isAfter(time)) drawTic(hourAngle(tic), MINI_FROM, MINI_TO);
      }
    }
  }

  /** A thin pill along a clock angle, from one distance to another. */
  void drawTic(float angle, float from, float to) {
    pushMatrix();
    rotate(angle);
    rectMode(CORNERS);
    rect(-TIC_WIDTH / 2, -to, TIC_WIDTH / 2, -from, TIC_WIDTH / 2);
    rectMode(CORNER);
    popMatrix();
  }

  void drawHands(LocalDateTime time) {
    noStroke();

    fill(CLOCK_HOUR);
    pushMatrix();
    rotate(secondAngle(time.getSecond(), time.getNano() / 1e9));
    rectMode(CENTER);
    rect(0, -SECOND_AT, SECOND_WIDTH, SECOND_LENGTH, SECOND_RADIUS);
    rectMode(CORNER);
    popMatrix();

    float minute = minuteAngle(time);
    fill(WHITE);
    drawHand(minute, MINUTE_TIP, MINUTE_TAIL, MINUTE_TIP_WIDTH, MINUTE_TAIL_WIDTH);
    fill(BACKGROUND);
    float in = MINUTE_LINE;
    drawHand(minute, MINUTE_TIP - in, MINUTE_TAIL + in, MINUTE_TIP_WIDTH - 2 * in, MINUTE_TAIL_WIDTH - 2 * in);

    float hour = hourAngle(time);
    fill(CLOCK_HOUR);
    drawHand(hour, HOUR_TIP, HOUR_TAIL, HOUR_TIP_WIDTH, HOUR_TAIL_WIDTH);
    fill(BACKGROUND);
    drawHand(hour, SLOT_TIP, SLOT_TAIL, SLOT_TIP_WIDTH, SLOT_TAIL_WIDTH);
  }

  void drawEvents(LocalDateTime time) {
    DataCalendar calendar = store.calendar();
    if (calendar == null) return;
    strokeWeight(EVENT_LINE);
    stroke(CLOCK_EVENT);
    for (DataCalendar.Event e : calendar.today(time)) {
      if (e.end.isAfter(time)) fill(CLOCK_EVENT);
      else noFill();
      pushMatrix();
      rotate(hourAngle(e.start));
      ellipse(0, -EVENT_AT, EVENT_DIAMETER, EVENT_DIAMETER);
      popMatrix();
    }
  }

  void drawTimerArc(LocalDateTime time) {
    if (timer.state() != CoreTimer.State.RUNNING) return;
    float remaining = timerArcRemaining(time);
    float hand = timerArcHand(time, remaining);
    drawTimerArcShape(ARC_DIAMETER / 2, timerArcStart(hand, remaining), hand + timerSweep(remaining), remaining >= 3600);
  }

  void drawTime(LocalDateTime time) {
    noStroke();
    fill(WHITE);
    textFont(fontHomeTime);
    textAlign(CENTER, BASELINE);
    text(fmtTime(time), width / 2, TIME_BASELINE);
  }

  void drawCountdown() {
    if (timer.state() != CoreTimer.State.RUNNING) return;
    noStroke();
    fill(CLOCK_TIMER);
    textFont(fontHomeTimer);
    textAlign(CENTER, BASELINE);
    text(fmtCountdown(timer.remaining(now())), width / 2, COUNTDOWN_BASELINE);
  }

  /** A tapered pill along a clock angle, from its tail through the center to its tip. */
  void drawHand(float angle, float tip, float tail, float tipWidth, float tailWidth) {
    float tipY = -(tip - tipWidth / 2);     // centers of the round ends
    float tailY = -(tail + tailWidth / 2);
    pushMatrix();
    rotate(angle);
    ellipse(0, tipY, tipWidth, tipWidth);
    ellipse(0, tailY, tailWidth, tailWidth);
    quad(-tipWidth / 2, tipY, tipWidth / 2, tipY, tailWidth / 2, tailY, -tailWidth / 2, tailY);
    popMatrix();
  }
}

// Clock angles: radians clockwise from 12 o'clock. Plain functions so the self-check can use them.

// Second hand: jumps at each full second, overshoots a little and settles
final float SECOND_TICK_LENGTH = 0.15;   // seconds

// Hour and minute hands (and the timer arc's start) move once per second.
float hourAngle(LocalDateTime time) {
  return (time.getHour() % 12 + minutes(time) / 60) * TWO_PI / 12;
}

float minuteAngle(LocalDateTime time) {
  return minutes(time) * TWO_PI / 60;
}

/** Minutes into the hour, in whole seconds. */
float minutes(LocalDateTime time) {
  return time.getMinute() + time.getSecond() / 60.0;
}

/** Stays on the previous second until the tick, then jumps there with a small overshoot. */
float secondAngle(int second, float fraction) {
  float tick = CoreEase.outBack(min(fraction / SECOND_TICK_LENGTH, 1));
  return (second - 1 + tick) * TWO_PI / 60;
}

// --- The timer arc, shared with the set timer screen so the two line up and can morph
// into each other. Under an hour: minute scale from just past the minute hand. From an
// hour: hour scale from the hour hand, with a stripe down its middle.

final float TIMER_ARC_WIDTH = 23;
final float TIMER_ARC_GAP = radians(4.6);   // under an hour the arc starts this far past the minute hand
// Over an hour the arc gets a black stripe down its middle, a third of its width, like
// the hour hand's slot: open at the hand's end, closed at the far end.
final float TIMER_STRIPE_WIDTH = TIMER_ARC_WIDTH / 3;

/** Seconds left while the timer runs. The hands show the last whole second: measure from
 *  there too, or the arc's end would creep back during a second and jump when the hand moves. */
float timerArcRemaining(LocalDateTime time) {
  return timer.remaining(now()) + time.getNano() / 1e9;
}

/** The hand the arc starts from: the hour hand from an hour, else the minute hand. */
float timerArcHand(LocalDateTime time, float remaining) {
  return remaining >= 3600 ? hourAngle(time) : minuteAngle(time);
}

float timerArcStart(float hand, float remaining) {
  return remaining >= 3600 ? hand : hand + TIMER_ARC_GAP;
}

/** The arc between two clock angles around (0, 0). radius = the middle of its width. */
void drawTimerArcShape(float radius, float start, float end, boolean hourScale) {
  if (end - start < 0.001) return;   // P2D prints an error for a zero-sweep arc
  float d = 2 * radius;
  pushStyle();
  noFill();
  strokeCap(SQUARE);
  stroke(CLOCK_TIMER);
  strokeWeight(TIMER_ARC_WIDTH);
  // arc() counts from 3 o'clock, clock angles from 12
  arc(0, 0, d, d, start - HALF_PI, end - HALF_PI);

  if (hourScale) {
    // The stripe stops one wall's width (also a third) before the arc's end
    float stripeEnd = end - TIMER_STRIPE_WIDTH / radius;
    if (stripeEnd - start >= 0.001) {
      stroke(BACKGROUND);
      strokeWeight(TIMER_STRIPE_WIDTH);
      arc(0, 0, d, d, start - HALF_PI, stripeEnd - HALF_PI);
    }
  }
  popStyle();
}

/** How far the timer arc reaches: under an hour on the minute scale, else on the hour scale. */
float timerSweep(float remainingSeconds) {
  float hours = remainingSeconds / 3600;
  return hours < 1 ? hours * TWO_PI : hours * TWO_PI / 12;
}

/** Runs at startup when debug is on. */
void homeSelfCheck() {
  LocalDateTime t = LocalDateTime.of(2026, 11, 9, 13, 27, 0);
  selfCheck(abs(degrees(hourAngle(t)) - 43.5) < 0.01, "hour hand at 13:27");
  selfCheck(abs(degrees(minuteAngle(t)) - 162) < 0.01, "minute hand at 13:27");
  selfCheck(abs(degrees(secondAngle(17, 0)) - 96) < 0.01, "second hand waits for the tick");
  selfCheck(abs(degrees(secondAngle(17, 0.5)) - 102) < 0.01, "second hand settled after the tick");
  selfCheck(abs(degrees(secondAngle(0, 0.5))) < 0.01, "second hand at 12");
  selfCheck(abs(degrees(timerSweep(2 * 3600 + 13 * 60 + 27)) - 66.7) < 0.1, "2:13'27 left on the hour scale");
  selfCheck(abs(degrees(timerSweep(13 * 60 + 27)) - 80.7) < 0.1, "13'27 left on the minute scale");
  println("[home] self-check ok");
}
