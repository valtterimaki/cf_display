# Bus

The bus timetables screen (`"bus"` in the rotation, from 14:00): a map around the stop,
live line 8 buses on it, and the next departures. Work in progress, see the steps below.

## Current state (2026-12-11)

On screen: blinds intro, the Figma-styled map with its frame and scale, live buses
gliding with labels (our stop, the next line 8 departure, every other bus), the camera
fitting the stop and the next bus, an edge arrow when that bus is off screen, and the
outro (the intro backwards), and the Föli-down error box. Not yet: the Pi measurement.

Since 2026-12-11: buses only where Föli puts them ("Only real positions" below), MAIN
waits for fresh data with a stand-in loader ("Waiting for data"), and nothing is
fetched unless the bus screen is near (step 7). Designs to come: loader, departure
without a live bus, frozen positions (PLAN.md §5).

Files:

| File | What |
|---|---|
| `screen_bus.pde` | the screen: intro blinds, camera moves, bus glides, drawing |
| `CoreMapCamera.java` | lat/lon → map px → screen px, zoom, squash, `fit()`, `clamp()` |
| `DataBus.java` | the data: departures (with `vehicleId`), vehicles; `STOP_LAT/LON` |
| `DataBusFake.java`, `DataBusFoli.java` | sources, `"sources": {"bus": "fake" / "foli"}` |
| `ui_assets.pde` | `mapFrame` (map.json), `mapShape`; `loadMapShape()`, warm-up draw |
| `data/map/map.json` | frame numbers, `svg` (which file), `squash` |
| `data/map/map_exp.svg` | the Figma export in use; `map.svg` is the script-built base |
| `scripts/map-download.py`, `scripts/map-build.sh` | rebuild `map.svg` from OSM + city data |
| `debug_flow_check.pde` | self-checks: camera clamp and fit, bus headings |

Tuning knobs:

- `squash` in `map.json`: the tilted look. Too low and the 1.5 km tall map no longer
  fills the screen fully zoomed out (the camera then zooms in a bit).
- Everything else: the constants at the top of `screen_bus.pde`, grouped and commented
  (timing, zoom, labels, the off-screen arrow, the frame and the scale). The scale shows
  the map distance across the screen width at the current zoom.
- Map colours and stroke widths: in Figma, then export over `data/map/map_exp.svg`
  (see "Editing in Figma"). Strokes grow with the zoom (8× zoom = 8× wider).
- To look at it: press 4 (bus is the 4th in the rotation), or for a capture set
  `scheduler.setHome("bus")` temporarily (the `look` skill).
- Big labels (`pickDepartures()`, once a frame): one for the next departure; while a
  line 8 to Runosmäki stands at our stop (Föli's `vehicleatstop`, and the all-vehicles
  feed's `next_stoppointref` is B3) two: that bus, as "NOW" even after Föli dropped its departure (a
  late bus still boarding; seen 2026-12-10), and the next departure, or the two at the
  stop. Never more than two. Once a bus moves, waiting at the lights too, it's out:
  Föli drops a departure the moment its bus starts moving. Our stop's box docks on the
  first big label at the stop. The camera fits the stop and every big label's live bus.
- **Waiting for data:** after the blinds, MAIN holds on the bare zoomed-out map until
  the data has the other buses in (`DataBus.othersMillis`, at most `READY_MAX_AGE` old),
  then labels fade in and the zoom starts; `MAIN_LENGTH` counts from then. Without it
  the screen started on the stop feed alone (no other buses, no wrong-bus check, no
  "at B3") and visibly jumped when the all-vehicles feed came in: a visit is planned
  only as home ends, so that feed is rarely fetched ahead. Gives up after
  `READY_TIMEOUT`. Turning `DataStore.setOtherBusesWanted()` on fetches right away
  (`DataSource.fetchNow()`), not at the next 5 s tick. Meanwhile a stand-in loader
  (`drawLoader()`: random braille dots in a black box); the real one is a design to
  come (PLAN.md §5).
- **Only real positions (owner's rule, 2026-12-11):** a bus is never drawn, and never
  said to be at the stop, anywhere Föli doesn't put it.
  - "At our stop" (`atOurStop()`) needs both: Föli says it stands at stop 1913
    (`vehicleatstop` in the stop feed, `next_stoppointref` in the all-vehicles feed) and
    its position is within `DOCK_RADIUS`. Distance alone failed: C3, the other
    direction's stop, is 38 m away, and a bus there showed as "NOW" (2026-12-11).
  - "NOW" only for a bus at our stop; under a minute otherwise it's "0 MIN".
  - A bus at our stop doesn't glide: it's drawn at its reported spot. Elsewhere buses
    glide (up to one update behind the data).
  - A docked label points at its bus, not at the stop.
  - Positions older than `POSITION_MAX_AGE` (`DataBusFoli`) are dropped: Föli keeps a
    frozen one "valid" for 10 minutes. Interim, design to come (PLAN.md §5).
  - Departures without a live bus get no big label (they used to be drawn on the stop,
    which looked like a bus standing there). Interim, design to come (PLAN.md §5).
- Föli down (Figma "Frame 65", 2026-12-10): once the bus source has had no data for
  `DOWN_AFTER` seconds (one failed fetch doesn't count), the camera stays fully zoomed
  out, no labels show, and a black box near the top says "⚠ ERROR, NO DATA ⚠" and the
  source's last error. `DataBusFoli.get()` keeps those short: Föli's own status
  (`SIRI_NO_DATA`), "HTTP 503 UNAVAILABLE" and the like, "NO CONNECTION", "TIMEOUT",
  "BAD ANSWER". The fake source never stays down that long: to see it, run `"foli"`
  offline.
- With `"foli"` the camera often stays zoomed out: the next bus is usually still
  outside the 1 km map (then an edge arrow shows where it is).

## The screen (agreed design, 2026-12-08)

- **Intro: window blinds.** The screen starts black: 60 full-width black blinds (12 px
  tall each) shrink to nothing together, showing the map. Cheap: the map is drawn once, then
  black rects cover the part of each blind not open yet. (A per-stroke "drawing on"
  intro was considered and dropped: every line redrawn every frame is too heavy for
  the Pi, see below.)
- **Map: strokes only, no fills.** Outlines of the real shapes (street parts,
  buildings, water...). Colours and which layers show are chosen in Figma.
- **Camera: zoom and pan.** Starts fully zoomed out (the whole 1 km map), then zooms in
  so the stop and the nearest line 8 bus both fit. If the bus is outside the map, zoom
  in as far as possible without showing the map's edge (zoom and centre are clamped so
  the edge never shows).
- **Labels:** floating labels (fill + text) pinned to map points, moving with the map.
  They push each other apart so they don't overlap (simple repulsion each frame, with a
  line back to their point). 10–20 labels: cheap; the work is the design, not the maths.
- **Buses:** live positions from Föli, every few seconds. Each bus glides from its old
  position to the new one.
- **Tilted view (decided, 2026-12-08):** the look of a map seen from about 45°, done as
  a plain vertical squash of the flat map. Nothing stands up (no 3D buildings), no
  perspective, no rotation: north stays up, east right. The squash is one number
  (e.g. 0.71 ≈ cos 45°), tuned by eye.
  - Done in code as the last step of the camera transform, not baked into the SVG: the
    SVG stays a flat top-down map (simple Figma editing).
  - Stop, buses and label anchors go through the same lat/lon → screen function as the
    map, squash included, so they land on the right street. Labels themselves stay
    upright (not squashed), drawn at their squashed point.
  - Needs a taller map: squashed, the map's north–south extent shrinks on screen, so
    zooming fully out without showing the edge needs it taller by 1 / squash (about
    1.4 km for 1 km wide). `map.json` gets a separate height; download and rebuild.

### Performance

- Zoom and pan mean the map can't be one pre-drawn image (it blurs when zoomed). Plan:
  load the SVG once into a retained `PShape` (P2D keeps it on the GPU) and draw it with
  the current transform each frame. Must be measured on the Pi in step 4 (debug
  overlay's frame graph). If too slow: simplify harder (strokes only: fills don't
  matter), drop tiny pieces (balconies, skylights), or fall back to a large pre-drawn
  image (2–3× size, blurs past that).
- Strokes in a retained shape get thicker as the camera zooms in. Fine or not is a
  style question; constant width would need re-tessellating or a shader.
- Intro effects that work on whole layers or the whole map cost the same however
  detailed the map is. Effects per stroke don't.

## The stop

Line 8 toward Runosmäki (north) leaves the market square from **Kauppatori B3**:
Föli stop `1913`, 60.45054, 22.26705. (The other direction, toward Harittu, uses C3,
`1923`.) Line 8 is Föli `route_id` 16, `direction_id` 0 = Runosmäki.
Found from Föli's GTFS data (`https://data.foli.fi/gtfs/`) on 2026-12-08.

Kauppatori has 26 stop points (A1–E4), so an "other stops" layer will need to pick a few.

## The map frame

`data/map/map.json` holds the numbers the SVG and the code must agree on:

- `centerLat`, `centerLon`: the middle of the map, the B3 stop.
- `metresAcross`: how many metres the map shows east–west (1000 = 500 m each way).
- `metresTall`: the same north–south (1500). Taller than wide, so the squashed map
  still fills the screen when fully zoomed out (needs 1 / squash × 1000 m or more).
- `sizePx`: the SVG's width (720, the screen). Its height follows: 1080.
- `svg`: the map file in `data/map/` the sketch loads (swap for a Figma export).
- `squash`: the tilted view's vertical squash (0.71), used only by the sketch.

Changing the first four means downloading and building again.

Projection: flat, equirectangular around the centre (x = east, y = south on screen).
At 1 km across the error is far below a pixel. The SVG export and the sketch use the
same formula, so a bus at a given lat/lon lands on the right spot of the map.
All lat/lon → pixel maths lives in `CoreMapCamera.java`, together with the camera
(zoom, centre, squash, clamping at the map edge), so map and overlays always agree.
`ScreenBus.drawMap()` applies the same numbers as a transform to the map shape.

## The SVG

Everything is drawn as areas with their real shapes, no road centrelines: the owner wants
the real geometry, not a road map.

- Sources, downloaded once by `scripts/map-download.py` into `map-src/` (git-ignored),
  then clipped and simplified by `scripts/map-build.sh` (mapshaper) into
  `data/map/map.svg`. Both are scripts, so the map can be rebuilt.
  - OpenStreetMap (© OpenStreetMap contributors, ODbL): green, water, squares,
    buildings and building parts. `osm.osm` + `osm.geojson`.
  - City of Turku open data, WFS `https://turku.asiointi.fi/teklaogcweb/wfs.ashx`,
    layer `GIS:Katualueet`: the street register as areas, split by street part
    (`Katuosalaji`: Ajorata, Jalkakäytävä, Välikaista, Odotustila...) with the surface
    material (`Pintamateriaali`). `city_streets.geojson`. WFS 1.0.0 only, GML output,
    at most 1000 features per request (the script splits the box until it fits).
- Why not OSM for streets: OSM's road areas (`area:highway`) only cover a few streets
  here, and the rest is centrelines. The city base map's kerb and sidewalk edges
  (`Kanta_Liikennevayla`, `Kanta_Kevyenliikenteenvayla`) are lines with gaps at every
  driveway and building front, so they can't be closed into areas.
- The OSM download uses the main OSM API, not Overpass: overpass-api.de answered
  "permanently banned" to the Mac's network (2026-12-08) and the mirrors were down. The
  API's map call leaves areas that reach outside the box (the Aura river) incomplete, so
  the script fetches those in full. The call also stops at 50 000 nodes, so the box is
  fetched in a south and a north half.
- One named group per layer. Processing's `PShape.getChild(name)` finds them, Figma
  shows them as layers.
- Loaded once in `loadAssets()` (never on first use in the screen).
- The build still writes filled areas; strokes-only is done in Figma (or the build can
  be switched to strokes when the style is settled).

### Editing in Figma

- Paste into a 720 × 720 frame. Never move or scale the map content, or it stops
  matching the frame above.
- Frame "Clip content" off (otherwise the export gets a `clipPath`).
- No effects (blur, shadow), masks or images: Processing's SVG loader doesn't support them.
  Text as outlines, or leave text to the code.
- Export as SVG with **"Include 'id' attribute"** on, or the layer groups are lost
  (all shapes end up in one flat list). Layer groups are needed for per-layer effects.
- Round-trip test (2026-12-08, `data/map/map_exp.svg`, exported without ids): positions
  and colours identical, same number of shapes. Lost the layer groups, gained a
  `clipPath`, holes written as `fill-rule="evenodd"` (check in Processing that holes
  stay holes), and a 0.2 px stroke `#FFC85B` on every shape left from a test.
- The sketch should take the SVG file name from `map.json`, so `map.svg` and a Figma
  export can be swapped.
- Keep the map flat (top-down) in Figma: the tilted view is done in code.
- Figma writes `fill="none"` on the root `<svg>`, and Processing then draws nothing at
  all (not even strokes). `loadMapShape()` in `ui_assets.pde` removes it when loading.
- Strokes under about 1 px hardly show when fully zoomed out (P2D can't draw thinner
  than a pixel); zoomed in they grow with the zoom.
- In use since 2026-12-08: `map_exp.svg` (720 × 1080, black fills, 0.6 px `#FF8C1A`
  strokes, no layer ids).

## Steps

1. Map frame: stop and `data/map/map.json`. ✅
2. Download the data (`scripts/map-download.py`). ✅ OSM: 15 000 features, the river
   complete. City: 1229 street areas.
3. Make `data/map/map.svg` (`scripts/map-build.sh`). ✅ 780 KB. Layers, bottom up:
   `background`, `green`, `water`, `squares` (OSM), then the city's street parts
   `street_other`, `medians`, `sidewalks`, `paths` (shared walk/cycle), `driveways`,
   `carriageway`, `cycle_lanes`, `bus_stops` (waiting areas), `steps`, `bridges`, then
   `buildings` and `building_parts` (OSM). Big buildings are an outline (`building`)
   plus parts (`building:part`: towers, wings, roofs); the KOP-kolmio's triangle is a
   part. Water sits above green because the park "Aurajokiranta" covers the river.
   Colours are placeholder greys. Paths inside parks aren't street register areas, so
   the parks have no paths. The stop lands on Aurakatu at the market square corner.
4. `ScreenBus` with the map (retained `PShape`, SVG name from `map.json`), a stop marker,
   and a camera with zoom, pan and the vertical squash. **Measure on the Pi** before building more on top.
   Also check `map_exp.svg` loads (clipPath ignored, evenodd holes right).
   🔶 Built (2026-12-08): map taller (1 × 1.5 km, SVG 720 × 1080, 1.1 MB, OSM 68 000
   elements, city 1764 street areas), `CoreMapCamera.java`, `screen_bus.pde`: 2 s fully
   zoomed out, then 4 s zoom to 3× on the stop. Camera self-check in
   `debug_flow_check.pde`. `map_exp.svg` loads ("Ignoring <clipPath> tag", 2 layers:
   no ids). Since then re-exported at 720 × 1080 and in use (see "Editing in Figma").
   Left: the frame rate on the Pi, squash and zoom by eye.
5. Intro: window blinds (60 horizontal, from black). 🔶 Built (2026-12-08):
   60 full-width black blinds, 12 px tall, all shrinking to 0 height together (top
   edge stays), 0.3 s linear, on the fully zoomed-out map. Timing and easing to be tuned.
6. `DataBus` + `DataBusFake`: departures, vehicle positions and headings. 🔶 Built
   (2026-12-08): `store.bus()` holds the next departures (line, destination, time) and
   the vehicles (id, line, lat/lon, heading). The stop's lat/lon is `DataBus.STOP_LAT/LON`.
   The fake (`"sources": {"bus": "fake"}`, the default) fetches every 3 s: departures
   every 12 min, and two buses driving a straight 3 km line through the stop at 8 m/s,
   heading 330°, so they're outside the map part of the time.
7. `DataBusFoli`: departures from stop 1913 and live line 8 positions (`sources.bus`).
   Measure how often positions change. 🔶 Built (2026-12-08), `"sources": {"bus": "foli"}`:
   - Nothing is fetched unless the bus screen shows, comes later in the visit, or is
     being browsed to (`DataStore.otherBusesWanted()`, set by `CoreTriggers`); then the
     bus data is cleared. The stop feed ran every 5 s around the clock before: 18 KB,
     not gzipped, about 300 MB a day (measured 2026-12-11).
   - The stop feed, `https://data.foli.fi/siri/sm/1913` (JSON, about 18 KB): each
     coming departure (`expecteddeparturetime`, epoch seconds), and for monitored ones
     the live lat/lon and `vehicleref` of the bus that will drive it, even while it's
     still driving the other way before turning. Unmonitored departures leave those
     keys out. Fetched every 5 s.
   - The all-vehicles feed `/siri/vm` (1–1.7 MB of JSON per call, 176–300 KB gzipped,
     sent gzipped even unasked) only every `ALL_EVERY`-th fetch, for the other buses
     near the stop. If it fails, line 8 carries on: the last other buses are kept and it's tried
     again next fetch, until they're older than `NEARBY_MAX_AGE` (then dropped).
   - The stop feed sometimes keeps a stale departure with the wrong bus on it (seen
     2026-12-10: "in 3 min" with a bus 1.6 km north driving away, its real departure
     an hour later). A departure loses its bus when the all-vehicles feed puts that bus
     on another `blockref`. Only checked while that feed is fetched.
   - No headings in either feed (`bearing` is missing for every vehicle): worked out
     from how a bus moved since the last fetch; NaN until it has moved 5 m.
   - Positions change about every 15 s (`recordedattime` steps of 15 s, measured
     2026-12-08). The screen glides between them (step 8).
8. Overlays: buses gliding between positions, camera fit to stop + nearest bus (clamped
   at the map edge), edge arrows for buses outside the map, other stops, labels with
   packing, the departure list.
   🔶 Part 1 built (2026-12-08): buses as white dots with a heading line, gliding to
   each new position over as long as the last update took (15 s for the first).
   The camera fits the stop and the bus of the next departure (`Departure.vehicleId`,
   80 px margin, at most 8×) and keeps following it as it glides; a bus outside the
   map gives the fully zoomed-out view. Fit self-check in `debug_flow_check.pde`.
   Edge arrows: a bus outside the view is a white triangle 24 px inside the screen
   edge, on the line from the screen's middle toward the bus.
   Left: other stops, labels, the departure list.
9. Docs: this file, CLAUDE.md, `config.example.json`, PLAN.md.

Decided (2026-12-10):
- No departure list: the next-bus label is all.
- Only our stop on the map, no other Kauppatori stops.
- The camera keeps following the next bus after the zoom-in.
- Outro: the intro backwards. Zoom out to the whole map (buses coming into view get
  labels), the other labels fade out in random groups, then ours, then the blinds close.
- Crowded labels with real data: look on the real screen first, fix only if needed.

Open:
- Crowded labels, if they turn out to be a problem (see above).
- Zoom range (max 8× now; zooming out past the map needs a bigger download:
  `metresAcross` / `metresTall` in `map.json`, then rebuild).
- The camera keeps following the bus for now; or only move at the start.
- Stroke width when zoomed (thickens now, or constant).
- Squash amount for the tilted view (0.71, tune by eye).
- Frame rate on the Pi (the map is 3400 paths, 1.2 MB; first draw ~1 s on the Mac,
  done at startup).
- Less data, if it ever matters (reviewed 2026-12-11, not done): turn the all-vehicles
  feed on only when the bus screen is next, not for the whole visit (about half; the
  loader shows a bit more often). Or swap it for Föli's GTFS-RT feed
  (`https://data.foli.fi/gtfs-rt`, about 30 KB instead of 300 KB, same positions and
  age, trip id with the block, next `stop_id`, no at-stop flag): needs a protobuf
  decoder and the GTFS route table (route id 16 = line 8).
