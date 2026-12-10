// The physical mask on top of the display (rounded corners, Figma "mask"), drawn over
// the picture so designs can be fitted inside it on the desktop. The real mask does
// this on the Pi, so it starts from config "mask" (default off) and M toggles it.

PImage maskImage;
boolean maskVisible;

void loadMask() {
  maskImage = loadImage("mask.png");   // 720×720, black outside, transparent inside
  maskVisible = config.getBoolean("mask", false);
}

void drawMask() {
  if (!maskVisible) return;
  pushStyle();   // a tint or image mode left by a screen would change the mask
  noTint();
  imageMode(CORNER);
  image(maskImage, 0, 0, width, height);
  popStyle();
}

boolean maskKey(char k) {
  if (k != 'm' && k != 'M') return false;
  maskVisible = !maskVisible;
  return true;
}
