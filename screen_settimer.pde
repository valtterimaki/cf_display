// Set timer (Figma "timer"): opened with the timer button. The knob sets the time; the
// timer starts 3 s after the last turn (CoreTimer). The timer button closes the screen,
// and so does 15 s without input; both cut straight to home, without the transition.
//
// The outer arc shows the minutes on a clock's minute scale, from 12 o'clock clockwise.
// Past a full hour, an inner arc shows the hours on the hour scale (1 h = 30°).
// The minute arc has a thin hand from half its radius out to its end.

class ScreenSetTimer extends CoreScreen {

  final float TIMEOUT = 15;   // seconds since the last input

  final float MINUTE_RADIUS = 312;   // outer edges of the arcs
  final float HOUR_RADIUS = 284;
  final float ARC_WEIGHT = 12.5;
  final float HAND_WEIGHT = 2;

  final float LABEL_LEFT = 240;    // text column, 240 px wide in the middle
  final float LABEL_RIGHT = 480;
  final float TITLE_BOTTOM = 304;  // bottom of "TIMER"
  final float TIME_CENTER = 360.5;
  final float UNITS_BOTTOM = 455;  // bottom of "HRS" and "MINS"

  float lastInput;

  void start() {
    lastInput = now();
  }

  void drawIntro() {
    nextPhase();
  }

  void drawMain() {
    background(BACKGROUND);

    // Whole minutes, rounded up: a running timer shows the minute it's in
    int minutes = ceil(timer.remaining(now()) / 60);
    int h = minutes / 60;
    int m = minutes % 60;

    // The arcs roll over only after a full hour: 60 min is a full minute circle and no
    // hour arc yet; 61 min is one minute plus one hour.
    int arcHours = max(0, minutes - 1) / 60;
    drawTimerArc(MINUTE_RADIUS, (minutes - arcHours * 60) / 60.0, true);
    drawTimerArc(HOUR_RADIUS, arcHours / 12.0, false);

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

    if (now() - lastInput >= TIMEOUT) scheduler.interrupt("home", now());
  }

  /** An arc from 12 o'clock clockwise, `turns` of a full circle, optionally with a hand. */
  void drawTimerArc(float outerRadius, float turns, boolean hand) {
    if (turns <= 0) return;   // P2D prints an error for a zero-sweep arc
    float end = turns * TWO_PI - HALF_PI;   // arc() counts from 3 o'clock
    float d = 2 * outerRadius - ARC_WEIGHT;

    pushStyle();
    noFill();
    stroke(CLOCK_TIMER);
    strokeCap(SQUARE);
    strokeWeight(ARC_WEIGHT);
    arc(width / 2, height / 2, d, d, -HALF_PI, end);

    if (hand) {
      strokeWeight(HAND_WEIGHT);
      float c = cos(end), s = sin(end);
      line(width / 2 + c * outerRadius / 2, height / 2 + s * outerRadius / 2,
           width / 2 + c * outerRadius, height / 2 + s * outerRadius);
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
}
