// Set timer (Figma "timer"): opened with the timer button. The knob sets the time; the
// timer starts 3 s after the last turn (CoreTimer). The timer button closes the screen,
// and so does 8 s without input.
//
// The arc is the home clock's timer arc (drawTimerArcShape in screen_home.pde), only
// bigger: same angles, width and style. Under an hour: minute scale, from just past the
// minute hand. From an hour: hour scale (1 h = 30°), from the hour hand, with a stripe
// down its middle. A thin hand runs from half the radius out to the arc's end.
// While setting, the arc glides to each new knob value and snaps when it changes scale;
// while the timer runs it shows exactly what the home clock shows.
//
// Intro and outro morph from and to the home clock: the arc shrinks to the clock's arc,
// the time shrinks to the clock's countdown and turns into its format halfway, the
// labels and the thin hand fade, and the clock face fades in behind. The intro takes
// knob turns right away; the outro ignores input.

class ScreenSetTimer extends CoreScreen {

  final float TIMEOUT = 8;   // seconds since the last input
  final float MORPH = 0.5;   // seconds for the intro and outro (ease-out expo)

  final float ARC_OUTER = 312;   // outer edge of the arc
  final float HAND_WEIGHT = 2;
  final float GLIDE = 0.06;   // seconds for the arc to reach a new value

  final float LABEL_LEFT = 240;    // text column, 240 px wide in the middle
  final float LABEL_RIGHT = 480;
  final float TITLE_BOTTOM = 304;  // bottom of "TIMER"
  final float TIME_CENTER = 360.5;
  final float UNITS_BOTTOM = 455;  // bottom of "HRS" and "MINS"
  final float SECONDS_LEFT = 486;  // small seconds after the minutes
  final float SECONDS_CENTER = 383;
  final float SMALL = 30.0 / 90;   // home countdown font size / this screen's time font size

  float lastInput;
  ArcGlide sweep;   // radians from the hand to the arc's end
  boolean hourScale;
  ScreenHome home = new ScreenHome();   // draws the clock face during the morph, and has its sizes

  void start() {
    lastInput = now();
    float remaining = arcRemaining(CoreClock.now());
    hourScale = remaining >= 3600;
    sweep = new ArcGlide(timerSweep(remaining));
  }

  /** Whole seconds left, like the text. Not rounded up: the start waits for the next
   *  wall-clock second (up to 1 s extra, CoreTimer.run()), so 25:00.4 must stay 25:00. */
  int timeLeft() {
    return (int) timer.remaining(now());
  }

  boolean running() {
    return timer.state() == CoreTimer.State.RUNNING;
  }

  /** The time the arc shows: whole knob steps while setting, the home clock's while running. */
  float arcRemaining(LocalDateTime time) {
    return running() ? timerArcRemaining(time) : timeLeft();
  }

  void drawIntro() {
    drawScene(1 - CoreEase.outExpo(tl.progress(0, MORPH)));
    if (tl.t() >= MORPH) nextPhase();
  }

  void drawMain() {
    drawScene(0);
    if (now() - lastInput >= TIMEOUT) nextPhase();
  }

  void drawOutro() {
    drawScene(CoreEase.outExpo(tl.progress(0, MORPH)));
    // The last frame looks like the home clock, so the cut doesn't show
    if (tl.t() >= MORPH) scheduler.interrupt("home", now());
  }

  /** morph 0 = this screen, 1 = the home clock, in between a mix. */
  void drawScene(float morph) {
    LocalDateTime time = CoreClock.now();
    float fadeOut = 1 - constrain(morph * 2, 0, 1);   // labels and the thin hand: gone halfway

    if (morph > 0) {
      home.drawFace(time);
      noStroke();
      fill(BACKGROUND, 255 * (1 - morph));
      rect(0, 0, width, height);
    } else {
      background(BACKGROUND);
    }

    drawArc(time, morph, fadeOut);
    drawLabels(fadeOut);
    drawTime(morph);
  }

  void drawArc(LocalDateTime time, float morph, float handAlpha) {
    float remaining = arcRemaining(time);
    boolean onHourScale = remaining >= 3600;   // like the home clock: exactly 60 min is on the hour scale
    sweep.aim(timerSweep(remaining), onHourScale != hourScale || running());
    hourScale = onHourScale;

    float hand = timerArcHand(time, remaining);
    float start = timerArcStart(hand, remaining);
    float end = hand + sweep.value();
    if (end - start < 0.001) return;
    float radius = lerp(ARC_OUTER - TIMER_ARC_WIDTH / 2, home.ARC_DIAMETER / 2, morph);   // middle of the arc

    pushMatrix();
    translate(width / 2, height / 2);
    drawTimerArcShape(radius, start, end, hourScale);
    if (handAlpha > 0) {
      float outer = radius + TIMER_ARC_WIDTH / 2;
      float c = cos(end - HALF_PI), s = sin(end - HALF_PI);
      stroke(CLOCK_TIMER, 255 * handAlpha);
      strokeWeight(HAND_WEIGHT);
      line(c * outer / 2, s * outer / 2, c * outer, s * outer);
    }
    popMatrix();
  }

  void drawLabels(float alpha) {
    if (alpha <= 0) return;
    noStroke();
    fill(CLOCK_TIMER, 255 * alpha);
    textFont(fontSetTimerLabel);
    textAlign(LEFT, BOTTOM);
    text("TIMER", LABEL_LEFT, TITLE_BOTTOM);
    text("HRS", LABEL_LEFT, UNITS_BOTTOM);
    textAlign(RIGHT, BOTTOM);
    text("MINS", LABEL_RIGHT, UNITS_BOTTOM);
  }

  /** The time moves and shrinks to the home countdown, and turns into its format halfway. */
  void drawTime(float morph) {
    // The text counts down second by second once the timer runs ("00" while setting)
    int total = timeLeft();
    int h = total / 3600;
    int m = (total / 60) % 60;
    int sec = total % 60;

    // Center of this screen's time → center of the home countdown. textAlign CENTER puts
    // the baseline half an ascent below y, so this lands exactly on the home's baseline.
    textFont(fontHomeTimer);
    float homeCenter = home.COUNTDOWN_BASELINE - textAscent() / 2;
    float x = width / 2;
    float y = lerp(TIME_CENTER, homeCenter, morph);
    float size = lerp(1, SMALL, morph);   // of this screen's time
    float swap = constrain((morph - 0.4) / 0.2, 0, 1);   // 0 = this format, 1 = the home's
    noStroke();

    if (swap < 1) {
      fill(CLOCK_TIMER, 255 * (1 - swap));
      pushMatrix();
      translate(x, y);
      scale(size);
      textFont(fontSetTimer);
      textAlign(CENTER, CENTER);
      text(h + ":" + nf(m, 2), 0, 0);
      textFont(fontSetTimerLabel);
      textAlign(LEFT, CENTER);
      text(nf(sec, 2), SECONDS_LEFT - x, SECONDS_CENTER - TIME_CENTER);
      popMatrix();
    }

    // The home shows a countdown only while the timer runs
    if (swap > 0 && running()) {
      fill(CLOCK_TIMER, 255 * swap);
      pushMatrix();
      translate(x, y);
      scale(size / SMALL);
      textFont(fontHomeTimer);
      textAlign(CENTER, CENTER);
      text(fmtCountdown(timer.remaining(now())), 0, 0);
      popMatrix();
    }
  }

  void onAction(HwAction action) {
    if (phase() == Phase.OUTRO) return;   // closing: too late to change anything
    lastInput = now();
    if (action.type == HwAction.Type.ENCODER_TURN) timer.turn(action.value, now());
    if (action.type == HwAction.Type.TIMER_BUTTON) {
      timer.startNow(now(), CoreClock.secondFraction());
      requestOutro();   // during the intro: right after it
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
