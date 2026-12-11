#!/bin/bash
# Runs on the Pi, started last by ~/.xinitrc (so X is already up). See docs/pi.md.
# Keeps the sketch running, and when GitHub has a new commit: stops it, pulls, starts it again.
# Must never exit: when it does, X ends and the screen goes back to the console.
# Edits to this file take effect after the next reboot.

REPO="$HOME/cf_display"
PROCESSING="$HOME/processing/Processing/bin/Processing"
LOG="$HOME/cf_display.log"        # the sketch's console output, overwritten at each start
CHECK_EVERY=60                    # seconds between git fetches

cd "$REPO" || exit 1

# Screen: never blank, never power off
xset s off -dpms s noblank

say() { echo "[run-pi] $(date '+%F %T') $*" >> "$LOG"; }

: > "$LOG"
say "boot"

while true; do
  # Update before starting. No network or a diverged branch is not fatal: run what we have.
  git pull --ff-only -q >> "$LOG" 2>&1 || say "git pull failed, running the old version"
  say "starting sketch at $(git rev-parse --short HEAD)"

  # setsid: own process group, so one kill stops the Processing CLI and its java process
  setsid "$PROCESSING" cli --sketch="$REPO" --run >> "$LOG" 2>&1 &
  SKETCH=$!

  while kill -0 "$SKETCH" 2>/dev/null; do
    sleep "$CHECK_EVERY"
    # Health line to the journal (kept across reboots): journalctl -b -1 -t cf-health
    logger -t cf-health "$(vcgencmd measure_temp) $(vcgencmd get_throttled)" \
      "supply=$(vcgencmd pmic_read_adc EXT5V_V | sed 's/.*=//')" \
      "mem_avail=$(awk '/MemAvailable/ {print int($2/1024)}' /proc/meminfo)MB" \
      "load=$(cut -d' ' -f1 /proc/loadavg)"
    # Pull while running (the sketch already has its code and data loaded) and restart only
    # if the pull moved HEAD. A pull that fails (offline, or local edits such as a
    # data/crt.json saved on the Pi) keeps the running version instead of restarting forever.
    BEFORE=$(git rev-parse HEAD)
    git pull --ff-only -q >/dev/null 2>&1
    if [ "$(git rev-parse HEAD)" != "$BEFORE" ]; then
      say "new commit on GitHub, restarting"
      kill -TERM -- "-$SKETCH" 2>/dev/null
      sleep 5
      kill -KILL -- "-$SKETCH" 2>/dev/null
      break
    fi
  done

  wait "$SKETCH" 2>/dev/null
  say "sketch stopped, restarting in 10 s"
  sleep 10
done
