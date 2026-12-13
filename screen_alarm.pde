// Timer alarm (Figma "timer", node 253:27179): interrupts any screen when the timer
// reaches zero, or comes right after the welcome if it went off during sleep.
// A filled circle the size of the set timer's arc, "0:00" blinking with the clock's
// seconds, and how long the timer ran. Any button clears it (handleActions sends input
// here). Unanswered after a minute, it closes and home shows a note.
//
// Intro and outro morph from and to the home clock like the set timer screen: the circle
// grows from the clock's timer arc, the time from the clock's countdown, the labels fade.

class ScreenAlarm extends CoreScreen {

  final float MAIN_LENGTH = 60;
  final float CLOSE_FADE = 0.1;   // seconds for the circle and texts to fade out when closing

  final float TITLE_BOTTOM = 303;    // bottom of "VALMIS"; "AJASTIN" is a LINE above
  final float TIME_CENTER = 359.5;
  final float LENGTH_BOTTOM = 491;   // bottom of the run length; "KESTO" is a LINE above
  final float LINE = 37.5;           // line height of the 30 px labels

  ScreenSetTimer set = new ScreenSetTimer();   // its arc size, morph length and time scale
  ScreenHome home = set.home;

  void drawIntro() {
    drawScene(1 - CoreEase.outExpo(tl.progress(0, set.MORPH)), true, 1);
    if (tl.t() >= set.MORPH) nextPhase();
  }

  void drawMain() {
    drawScene(0, CoreClock.secondFraction() < 0.5, 1);   // on for the first half of each second
    if (tl.t() >= MAIN_LENGTH) {
      timer.alarmUnanswered();
      nextPhase();
    }
  }

  void drawOutro() {
    // Moves and shrinks like the set timer's outro, but fades out much sooner
    drawScene(CoreEase.outExpo(tl.progress(0, set.MORPH)), true, 1 - tl.progress(0, CLOSE_FADE));
    // The last frame looks like the home clock, so the cut doesn't show
    if (tl.t() >= set.MORPH) scheduler.interrupt("home", now());
  }

  /** morph 0 = this screen, 1 = the home clock, in between a mix. alpha: of the circle and texts. */
  void drawScene(float morph, boolean timeVisible, float alpha) {
    if (morph > 0) {
      home.drawFace(CoreClock.now());
      noStroke();
      fill(BACKGROUND, 255 * (1 - morph));
      rect(0, 0, width, height);
    } else {
      background(BACKGROUND);
    }

    // The circle: outer edge of the set timer's arc → outer edge of the home clock's
    float radius = lerp(set.ARC_OUTER, (home.ARC_DIAMETER + TIMER_ARC_WIDTH) / 2, morph);
    noStroke();
    if (alpha <= 0) return;
    fill(CLOCK_TIMER, 255 * alpha);
    circle(width / 2, height / 2, radius * 2);

    // Text column: left edge of the centered time
    textFont(fontSetTimer);
    float left = width / 2 + 0.5 - textWidth("0:00") / 2;

    float labels = alpha * (1 - constrain(morph * 2, 0, 1));   // gone halfway
    if (labels > 0) {
      int total = (int) timer.length();
      String length = nf(total / 3600, 2) + ":" + nf((total / 60) % 60, 2) + "'" + nf(total % 60, 2);
      fill(BACKGROUND, 255 * labels);
      textFont(fontSetTimerLabel);
      textAlign(LEFT, BOTTOM);
      text("AJASTIN", left, TITLE_BOTTOM - LINE);
      text("VALMIS", left, TITLE_BOTTOM);
      text("KESTO", left, LENGTH_BOTTOM - LINE);
      text(length, left, LENGTH_BOTTOM);
    }

    if (timeVisible) {
      // Shrinks to the home countdown's size and place (home shows none while ringing)
      textFont(fontHomeTimer);
      float homeCenter = home.COUNTDOWN_BASELINE - textAscent() / 2;
      fill(BACKGROUND, 255 * alpha);
      pushMatrix();
      translate(width / 2, lerp(TIME_CENTER, homeCenter, morph));
      scale(lerp(1, set.SMALL, morph));
      textFont(fontSetTimer);
      textAlign(CENTER, CENTER);
      text("0:00", 0, 0);
      popMatrix();
    }
  }

  void onAction(HwAction action) {
    if (phase() == Phase.OUTRO) return;   // already closing
    timer.clearAlarm();
    requestOutro();   // during the intro: right after it
  }
}
