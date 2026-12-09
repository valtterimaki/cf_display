// Design preview: data/cf_preview.png full screen, sent from Figma with scripts/preview.sh.
// Shows up as soon as the file arrives (DataPreview → CoreTriggers). Any button leaves.

class ScreenPreview extends CoreScreen {

  final float MAIN_LENGTH = 5 * 60;   // then home, in case nobody presses anything

  PImage design;

  void start() {
    design = requestImage("cf_preview.png");   // loads in the background
  }

  void drawIntro() {
    nextPhase();
  }

  void drawMain() {
    background(BACKGROUND);
    // width is 0 while loading, -1 if loading failed
    if (design.width > 0) image(design, 0, 0, width, height);
    if (tl.t() >= MAIN_LENGTH) nextPhase();
  }

  void drawOutro() {
    nextPhase();
  }
}
