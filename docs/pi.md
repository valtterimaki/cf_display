# Raspberry Pi

Step 8 of [PLAN.md](../PLAN.md). In progress on a **Pi 5**. The 3B was tried first and was
too slow.

Keep "Current state" and "Log" up to date in every session that touches the Pi (rule in
[CLAUDE.md](../CLAUDE.md)). Claude can't see the Pi, so this file is the only record.

## Current state

Last updated 2026-12-12. "?" = not known.

### Hardware

- Raspberry Pi 5, 4 GB, with a cooler (the fan spins briefly at boot, then stays off
  until about 50 °C; 26.8 °C idle). Official 27 W USB-C supply (5 V / 5 A).
- Screen: 720×720 over HDMI0. Its native mode is only 720x720@59.79 (44.0 MHz;
  h 720/100/80/76, v 720/18/4/12). A custom **50 Hz** mode with the same timings and a
  36.80 MHz pixel clock works (tested on the 3B, picture OK) and matches `FRAME_RATE = 50`.
- Naming: the kernel (`kmsprint`) calls the output `HDMI-A-1`; X / `xrandr` calls it
  `HDMI-1`. Use `HDMI-1` in xrandr.
- The 3B numbers that made us move: ~15 fps, draw 39 ms, video decode 10.1 ms,
  blocks 0.0 ms (CRT on, taps 5).

### Encoder

Code ready 2026-12-13 ([HwPi.java](../HwPi.java)); **not wired or set up on the Pi yet**.
No GPIO library: kernel overlays turn the encoder into a Linux input device, and `HwPi`
reads `/dev/input/event*`.

Wiring, all on the outer row of the header, pins 9–17 in a row:

| Encoder | Pi pin | GPIO |
|---|---|---|
| GND (common, and the switch's other leg) | 9 | GND |
| CLK / A | 11 | GPIO17 |
| DT / B | 13 | GPIO27 |
| SW (push) | 15 | GPIO22 |
| + (KY-040-type module only) | 17 | 3V3, **never 5 V** (its pull-ups would put 5 V on the GPIOs) |

A bare encoder needs no power pin: the overlays turn on the Pi's internal pull-ups.
The owner's encoder (2026-12-13) has **3 pins, no push button**: middle pin → pin 9 (GND),
outer pins → pins 11 and 13. Leave out the `gpio-key` line below. No screen uses
`ENCODER_PRESS` yet.

At the end of `/boot/firmware/config.txt`, then reboot:

```
dtoverlay=rotary-encoder,pin_a=17,pin_b=27,relative_axis=1,linux_axis=7
dtoverlay=gpio-key,gpio=22,keycode=28,label="knob"   # only with a push button
```

`linux_axis=7` is `REL_DIAL`, `keycode=28` is `KEY_ENTER` (the codes `HwPi` listens for).
Tuning knobs, in `config.txt`:

- Turning goes the wrong way: swap `pin_a` and `pin_b`.
- Two steps per click: add `steps-per-period=2` (or 4); nothing on some clicks: go the
  other way.

Then `data/config.json` `"hardware": "pi"`. With `pi`, the keyboard only reaches the dev
panels (C, W, F, M); the simulated keys (space, numbers, T, D) don't work any more.

Checks on the Pi:

- `pinctrl get 17,27,22`: all `ip pu | hi` at rest (input, pull-up, high).
- `cat /proc/bus/input/devices`: shows the rotary and the gpio-keys device.
- The sketch log has `[hw] reading /dev/input/eventN` lines, and `[input] ENCODER_TURN(1)`
  / `ENCODER_PRESS` when used. `[hw] can't read ...: Permission denied` = user
  `fossa` not in group `input` (`sudo usermod -aG input fossa`, then reboot).

### OS

- Raspberry Pi OS Lite 64-bit, Debian 13 (trixie), kernel 6.18 (`rpi-2712`). Fresh install.
  Hostname `cf-display`, user `fossa`, Wi-Fi, SSH on, time zone Europe/Helsinki
  (all set in Imager).
- Installed with `apt --no-install-recommends`: `xserver-xorg xserver-xorg-legacy xinit
  x11-xserver-utils unclutter git unzip mesa-utils xdotool`
- Libraries Java needs (without them `createFont` fails with "Problem reading font data"):
  `libfontconfig1 fontconfig fonts-dejavu-core libxtst6 libxi6 libxrender1`
- `/etc/X11/Xwrapper.config`: `allowed_users=anybody`, `needs_root_rights=yes`
  (so `startx` works from SSH).
- **Pi 5 only:** `/etc/X11/xorg.conf.d/99-vc4.conf`: an `OutputClass` with
  `MatchDriver "vc4"`, `Driver "modesetting"`, `Option "PrimaryGPU" "true"`. Without it X
  fails with "Cannot run in framebuffer mode".
- Logs: journald is persistent (`Storage=persistent` in
  `/etc/systemd/journald.conf.d/persistent.conf`, set 2026-12-05), so
  `journalctl -b -1` shows the boot before this one. `SyncIntervalSec=15s` in the same
  file (so the last lines before a crash reach the SD card), applied 2026-12-06.

### Processing

- The **linux-aarch64 portable zip**, unpacked to `~/processing`, run as
  `/home/fossa/processing/Processing/bin/Processing` (latest release when installed,
  4.5.8 as far as recorded).
- Not the `.deb`: its bundled JDK can't start child processes, so JOGL fails
  (`UnsatisfiedLinkError JVMUtil.initialize`, processing4 issue #1537). The `.deb` also
  can't be installed or removed on Lite (needs `/etc/xdg/menus` etc.).

### Repo

- `/home/fossa/cf_display`, cloned over SSH with a **read-only deploy key** (ed25519, made
  on the Pi). So `git pull` / `git fetch` work without a password.
- `data/config.json` made from `config.example.json`: `fullscreen` true, `debug` true,
  `hardware` simulated, calendar fake, `sources.bus` `foli` (added 2026-12-10).
- `config.json` has `"tuningSaveLocal": true` (2026-12-12): panel saves go to
  `data/*.local.json`. The Pi's earlier CRT tweaks were dropped (repo `crt.json` used).
- Also `~/sketchbook` exists (unused?).
- `~/.ssh/authorized_keys`: the Mac's `id_rsa` key, for `scripts/preview.sh` without a
  password (instructions given 2026-12-09; not confirmed it was run).
- `data/cf_preview.png` may exist (last design preview, git-ignored).

### How it runs now

Starts on its own at boot (installed 2026-12-05, see below). Files on the Pi:

- Console auto-login on tty1 (`raspi-config nonint do_boot_behaviour B2`)
- `~/.bash_profile`:
  ```sh
  [ -f ~/.profile ] && . ~/.profile
  if [ -z "$DISPLAY" ] && [ "$(tty)" = /dev/tty1 ]; then
    exec startx -- -nocursor
  fi
  ```
- `~/.xinitrc`:
  ```sh
  xrandr --newmode "720x720_50" 36.80  720 820 900 976  720 738 742 754  -hsync +vsync
  xrandr --addmode HDMI-1 "720x720_50"
  xrandr --output HDMI-1 --mode "720x720_50"
  export JAVA_TOOL_OPTIONS="-Djogamp.common.utils.locks.Lock.timeout=60000"
  exec $HOME/cf_display/scripts/run-pi.sh
  ```
- The JOGL lock timeout is a workaround, see the findings below.

### Autostart and auto-update

[scripts/run-pi.sh](../scripts/run-pi.sh) keeps the sketch running and updates it:

- Boot: tty1 logs in by itself → `~/.bash_profile` runs `startx` → `~/.xinitrc` sets the
  screen mode, then runs `run-pi.sh`.
- `run-pi.sh` turns screen blanking off, pulls, and starts the sketch. Every 60 s it runs
  `git pull`. Only when the pull brings a new commit does it stop the sketch and start
  again. A pull blocked by local edits on the Pi just keeps the running version: see
  "Local edits block updates" below. If the sketch crashes, it restarts after 10 s (a commit that doesn't build retries
  every ~10 s until a fix is pushed).
- No network or a failed pull: it runs the version it has.
- If X or the script itself dies, tty1 logs in again and everything starts over.
- Log: `~/cf_display.log` (the sketch's console output plus `[run-pi]` lines), overwritten at
  each boot. Read it over SSH with `tail -f ~/cf_display.log`.
- Health: every 60 s a `cf-health` line goes to the journal (temperature, throttle flags,
  supply voltage, free memory, load). After a reboot: `journalctl -b -1 -t cf-health`.
- Changes to `run-pi.sh` itself take effect after a reboot (or `pkill -f run-pi.sh`).
- Panel tuning on the Pi (C, F, W panels, S to save): with `"tuningSaveLocal": true` in
  the Pi's `config.json`, S writes `data/*.local.json` (git-ignored) instead of the
  tracked `crt.json` etc., so it can't block a pull. To make Pi values the shared
  default: copy them into the tracked file on the dev machine and commit.
- Local edits block updates: when the log shows `Your local changes ... would be
  overwritten` or `you have unmerged files`, the Pi stays on its old commit. Check with
  `git status --short`. Drop the edit: `git checkout HEAD -- <file> && git pull`. Avoid
  `git stash pop` on the Pi: a conflict leaves the file unmerged (`UU`) and blocks every
  pull (2026-12-12).

To install on a fresh Pi (done on this one 2026-12-05):

```bash
cd ~/cf_display && git pull

# 1. Log in on the console (tty1) automatically at boot
sudo raspi-config nonint do_boot_behaviour B2

# 2. Start X on tty1 at login (SSH logins are left alone)
cat > ~/.bash_profile <<'EOF'
[ -f ~/.profile ] && . ~/.profile
if [ -z "$DISPLAY" ] && [ "$(tty)" = /dev/tty1 ]; then
  exec startx -- -nocursor
fi
EOF

# 3. .xinitrc: keep the xrandr and JAVA_TOOL_OPTIONS lines, run the script last
sed -i 's|^exec .*|exec $HOME/cf_display/scripts/run-pi.sh|' ~/.xinitrc
cat ~/.xinitrc

# 4. Keep logs across reboots
sudo mkdir -p /etc/systemd/journald.conf.d
printf '[Journal]\nStorage=persistent\nSyncIntervalSec=15s\n' | sudo tee /etc/systemd/journald.conf.d/persistent.conf

sudo reboot
```

Day to day, over SSH:

- Restart everything (also picks up `run-pi.sh` changes): `pkill -f run-pi.sh`
- Stop it all to work by hand: `sudo systemctl stop getty@tty1`; back on:
  `sudo systemctl start getty@tty1`
- Don't run `startx` by hand while the autostart is running.

### Design preview from Figma

No commit needed:

1. In Figma, name the 720×720 frame `cf-preview` and export it as a 1x PNG (Cmd/Ctrl+Shift+E).
2. On the computer: `scripts/preview.sh ~/Downloads/cf-preview.png`
3. Within a second the sketch shows it full screen, CRT included. Any button leaves; it
   goes home by itself after 5 min.

How: the script copies it over SSH to `~/cf_display/data/cf_preview.png` (git-ignored,
written to `cf_preview.tmp` first, then renamed). `DataPreview` sees the file change,
`CoreTriggers` interrupts to `screen_preview.pde`. Another address:
`PI=user@host scripts/preview.sh file.png`.

- Development as usual afterwards: pushes don't bring the preview back. A
  `cf_preview.png` already there when the sketch starts is ignored, and `git pull` leaves
  it alone. Only a new file sent with `preview.sh` opens the screen.
- Delete it (optional): `ssh fossa@cf-display.local rm cf_display/data/cf_preview.png`
- No password prompt: copy the computer's SSH key to the Pi once,
  `ssh-copy-id -i ~/.ssh/id_rsa.pub fossa@cf-display.local`. A key passphrase is kept
  in the Mac Keychain with `ssh-add --apple-use-keychain ~/.ssh/id_rsa`.

### Findings

- P2D runs on the GPU (on the 3B: VC4 V3D 2.1, GL 2.1).
- `setup()` (`loadAssets`: fonts, char font) took over 5 s on the 3B. That hit JOGL's
  lock timeout ("Waited 5000ms") and the sketch hung idle. The timeout property in
  `.xinitrc` works around it. **Real fix:** load assets in a background thread, then
  drop the property. On the Pi 5 assets load in **824 ms**, so it is probably not needed
  there any more (not tested without it).
- Dev tools over SSH (use `DISPLAY=:0`): `xdotool key c` sends keys to the sketch,
  `scrot` takes a screenshot, `glxinfo -B` shows the GL renderer, `xrandr` shows modes.

### Not confirmed yet

- No Pi 5 fps numbers. `glxinfo` renderer not checked.
- Why the Pi once seemed to go dark / restart (see Log).

## Log

- 2026-12-01 → 12-05 (earlier sessions, written up 12-05): 3B tried and judged too slow;
  Pi 5 installed from scratch as described above.
- 2026-12-05: Owner saw the display go dark and the sketch apparently gone while away;
  unclear if crash, reboot or screen blanking. When the sketch ends, X ends and the
  console shows, so a plain crash would not give a dark screen: blanking or a reboot is
  more likely.
- 2026-12-05: Checked after a boot (`up 0 min`): `throttled=0x0`, 26.8 °C. The throttled
  flags reset on boot, so this doesn't show whether the earlier event was undervoltage.
  Only one boot in the journal, so there are no logs from before.
- 2026-12-05: Wrote `scripts/run-pi.sh` (autostart, blanking off, crash restart, pull and
  restart only on a new commit) and the install steps above.
- 2026-12-05: Installed it (steps 1–6 above, persistent journal included) and rebooted.
  The sketch started on its own: first sketch run confirmed on the Pi 5, assets loaded in
  824 ms, self-checks ok, reached the home screen.
- 2026-12-05: Auto-update confirmed: pushed `32d6609`, the Pi restarted onto it at its next 60 s check
  (stop + restart took 15 s). The pull at boot fails (`git pull failed, running the old
  version`), most likely because Wi-Fi isn't up yet; harmless, the first fetch catches up.
- 2026-12-05/06: Left running. Ran 20:32 → last log line 23:43:23, next boot 23:57:33, the
  owner was handling the device around then. Previous boot's log just stops: no shutdown
  messages, no "Power key", no undervoltage/thermal/OOM lines, so not the power button
  and not a clean reboot: power cut or hard reset. systemd's hardware watchdog (1 min) is
  on. Only one reboot in ~3.5 h. Suspects: touching it (loose USB-C or HDMI, static).
  After boot: `throttled=0x0`, 48.3 °C running.
- 2026-12-06: Wiggling USB-C and HDMI, tapping the case: no reset, so touching probably
  wasn't it. Supply checks fine: `vcgencmd pmic_read_adc EXT5V_V` = 5.13 V;
  `/proc/device-tree/chosen/power/` (read with `od -An -tx1`, `xxd` isn't installed):
  `max_current` 5000 mA and `rpi_power_supply` vendor 0x2e8a = official supply recognised,
  no SD or USB overcurrent, `power_reset` 0 (gives no reason). Next suspect: a freeze
  (GPU/driver) that the 1 min watchdog turns into a reboot.
- 2026-12-06: Added the `cf-health` line to `run-pi.sh` and `SyncIntervalSec=15s` to the
  install steps, to catch the next reboot. Plan: leave it untouched overnight, then read
  `journalctl --list-boots` and `journalctl -b -1 -t cf-health`.
- 2026-12-06 00:14: Applied `SyncIntervalSec=15s`, restarted `run-pi.sh`. Health logging
  works: `temp=47.2'C throttled=0x0 supply=5.12952000V mem_avail=3101MB load=1.45`.
  Overnight test started.
- 2026-12-09: Design preview added (`scripts/preview.sh`, `8cd34c2`). Owner was told to
  run `ssh-copy-id` from the Mac so sending doesn't ask for the password; not confirmed.
- 2026-12-10: Bus showed fake data: the Pi's `config.json` had no `sources.bus` (defaults
  to fake). Owner added `"bus": "foli"`; a config edit needs a sketch restart
  (`pkill -f run-pi.sh`). After the restart the Pi showed real buses.
- 2026-12-12: Pushed `30b7ac3` (set timer arc) to main; the Pi didn't update. `git status`
  showed `UU data/crt.json`, log: `Pulling is not possible because you have unmerged
  files`, stuck on `bf5715d` since 2026-12-11 20:19. Added `CoreTuning` and
  `"tuningSaveLocal"` so Pi panel saves go to git-ignored `*.local.json` files.
- 2026-12-12: Owner ran `git checkout HEAD -- data/crt.json` (conflict gone, Pi CRT
  tweaks dropped), added `"tuningSaveLocal": true` to `config.json` and restarted with
  `pkill -f run-pi.sh`. The Pi pulled `9f04ccc`; owner confirmed it works.

## To do

- [x] Pi `config.json`: `"tuningSaveLocal": true`
- [x] Confirm the sketch runs on the Pi 5
- [ ] Check `glxinfo -B` renderer on the Pi 5
- [ ] Measure FPS per screen with the debug view, with the CRT on; then the CRT taps 2/4/6 ([crt.md](crt.md#pi-3b))
- [ ] Measure video decode time (budget 33 ms at 30 fps) and character block draw time on the Pi 5
- [ ] Load assets in a background thread, then drop the JOGL lock timeout from `.xinitrc`
- [x] Install the autostart and auto-update on the Pi, with the persistent journal
- [x] Confirm a push shows up on the screen within ~1–2 min
- [ ] Write `scripts/pi-setup.md` (step-by-step install notes, from the state above)
- [ ] Pi `data/config.json`: `"hardware": "pi"`, `"fullscreen": true`, `"debug": false`, `"fakeTime": ""`, real calendar links
- [ ] Check how long the first calendar parse takes (about 0.6 s on the Mac)
- [ ] Wire the encoder and add its overlays ([Encoder](#encoder)), confirm turn and press in the log
- [ ] Timer button: another `gpio-key` overlay with its own keycode, read in `HwPi` the same way
- [ ] LEDs and light sensor (ADC or I²C) for `HwPi`: no overlay does these, so they need
  a gpiod-based way (the Pi 5's RP1 chip rules out the old libraries)
- [ ] If commits are ever made on the Pi: `scripts/check.sh` needs `PROCESSING=<path>` there
