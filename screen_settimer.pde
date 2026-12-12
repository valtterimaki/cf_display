// Set timer (Figma "timer"): opened with the timer button. The knob sets the time; the
// timer starts 3 s after the last turn (CoreTimer). The timer button closes the screen,
// and so does 8 s without input; both cut straight to home, without the transition.
//
// The arc follows the home clock's timer arc (ScreenHome.drawTimerArc), so the two line up
// and a transition can later shrink one into the other: it starts at a hand of the real
// clock and ends where that hand will be when the timer ends.
// Under an hour: minute scale, from just past the minute hand.
// From an hour: hour scale (1 h = 30°), from the hour hand, with a stripe down its middle.
// It follows the time to the second: whole knob steps while setting, every second while
// the countdown runs. A thin hand runs from half the radius out to the arc's end.
// The arc glides to each new knob value and snaps when it changes scale.

class ScreenSetTimer extends CoreScreen {

  final float TIMEOUT = 8;   // seconds since the last input

  final float ARC_RADIUS = 312;   // outer edge of the arc
  final float ARC_WEIGHT = 12.5;
  final float STRIPE_WEIGHT = ARC_WEIGHT / 3;   // hour scale: open at the hand, closed at the end
  final float HAND_WEIGHT = 2;
  final float GLIDE = 0.06;   // seconds for an arc to reach a new value

  final float LABEL_LEFT = 240;    // text column, 240 px wide in the middle
  final float LABEL_RIGHT = 480;
  final float TITLE_BOTTOM = 304;  // bottom of "TIMER"
  final float TIME_CENTER = 360.5;
  final float UNITS_BOTTOM = 455;  // bottom of "HRS" and "MINS"
  final float SECONDS_LEFT = 486;  // small seconds after the minutes
  final float SECONDS_CENTER = 383;

  float lastInput;
  ArcGlide sweep;   // radians from the hand to the arc's end
  boolean hourScale;

  void start() {
    lastInput = now();
    hourScale = timeLeft() >= 3600;
    sweep = new ArcGlide(timerSweep(timeLeft()));
  }

  /** Whole seconds left, like the text. Not rounded up: the start waits for the next
   *  wall-clock second (up to 1 s extra, CoreTimer.run()), so 25:00.4 must stay 25:00. */
  int timeLeft() {
    return (int) timer.remaining(now());
  }

  void drawIntro() {
    nextPhase();
  }

  void drawMain() {
    background(BACKGROUND);

    // The text counts down second by second once the timer runs ("00" while setting)
    int total = timeLeft();
    int h = total / 3600;
    int m = (total / 60) % 60;
    int sec = total % 60;

    // Same scale rule as the home clock: exactly 60 min is already on the hour scale
    boolean onHourScale = total >= 3600;
    sweep.aim(timerSweep(total), onHourScale != hourScale);
    hourScale = onHourScale;
    LocalDateTime time = CoreClock.now();
    float hand = hourScale ? hourAngle(time) : minuteAngle(time);
    float start = hourScale ? hand : hand + TIMER_ARC_GAP;
    drawTimerArc(start, hand + sweep.value());

    noStroke();
    fill(CLOCK_TIMER);
    textFont(fontSetTimerLabel);
    textAlign(LEFT, BOTTOM);
    text("TIMER", LABEL_LEFT, TITLE_BOTTOM);
    text("HRS", LABEL_LEFT, UNITS_BOTTOM);
    textAlign(RIGHT, BOTTOM);
    text("MINS", LABEL_RIGHT, UNITS_BOTTOM);

    textFont(fontSetTimer);
    textAlign(CENTER, CENTER);
    text(h + ":" + nf(m, 2), width / 2, TIME_CENTER);

    textFont(fontSetTimerLabel);
    textAlign(LEFT, CENTER);
    text(nf(sec, 2), SECONDS_LEFT, SECONDS_CENTER);

    if (now() - lastInput >= TIMEOUT) scheduler.interrupt("home", now());
  }

  /** The arc between two clock angles, with the thin hand at its end, and on the hour
   *  scale the stripe down its middle. */
  void drawTimerArc(float start, float end) {
    if (end - start < 0.001) return;   // P2D prints an error for a zero-sweep arc
    float d = 2 * ARC_RADIUS - ARC_WEIGHT;
    float cx = width / 2, cy = height / 2;

    pushStyle();
    noFill();
    stroke(CLOCK_TIMER);
    strokeCap(SQUARE);
    strokeWeight(ARC_WEIGHT);
    // arc() counts from 3 o'clock, clock angles from 12
    arc(cx, cy, d, d, start - HALF_PI, end - HALF_PI);

    strokeWeight(HAND_WEIGHT);
    float c = cos(end - HALF_PI), s = sin(end - HALF_PI);
    line(cx + c * ARC_RADIUS / 2, cy + s * ARC_RADIUS / 2,
         cx + c * ARC_RADIUS, cy + s * ARC_RADIUS);

    if (hourScale) {
      // The stripe stops one wall's width (also a third) before the arc's end
      float stripeEnd = end - STRIPE_WEIGHT / (d / 2);
      if (stripeEnd - start >= 0.001) {
        stroke(BACKGROUND);
        strokeWeight(STRIPE_WEIGHT);
        arc(cx, cy, d, d, start - HALF_PI, stripeEnd - HALF_PI);
      }
    }
    popStyle();
  }

  void drawOutro() {
    nextPhase();
  }

  void onAction(HwAction action) {
    lastInput = now();
    if (action.type == HwAction.Type.ENCODER_TURN) timer.turn(action.value, now());
    if (action.type == HwAction.Type.TIMER_BUTTON) {
      timer.startNow(now(), CoreClock.secondFraction());
      scheduler.interrupt("home", now());
    }
  }

  /** A value that eases to each new target in GLIDE seconds. */
  class ArcGlide {
    float from, to, startedAt;

    ArcGlide(float value) {
      from = to = value;
    }

    void aim(float target, boolean snap) {
      if (target == to) return;
      from = snap ? target : value();
      to = target;
      startedAt = now();
    }

    float value() {
      float t = constrain((now() - startedAt) / GLIDE, 0, 1);
      return lerp(from, to, CoreEase.outCubic(t));
    }
  }
}
