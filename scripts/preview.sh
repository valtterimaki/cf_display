#!/bin/bash
# Sends a PNG to the Pi, which shows it right away (screen_preview.pde).
# Figma: select the 720×720 frame, export as PNG at 1x (Cmd/Ctrl+Shift+E).
# Usage: scripts/preview.sh design.png
# Another Pi or user: PI=user@host scripts/preview.sh design.png

PI="${PI:-fossa@cf-display.local}"

if [ ! -f "$1" ]; then
  echo "usage: scripts/preview.sh file.png"
  exit 1
fi

# Write to a temporary name, then rename: the sketch never sees a half-written file
ssh "$PI" 'cat > cf_display/data/cf_preview.tmp && mv cf_display/data/cf_preview.tmp cf_display/data/cf_preview.png' < "$1" \
  && echo "[preview] sent $1"
