# Bus

The bus timetables screen (`"bus"` in the rotation, from 14:00): a map around the stop,
live line 8 buses on it, and the next departures. Work in progress, see the steps below.

## The stop

Line 8 toward Runosmäki (north) leaves the market square from **Kauppatori B3**:
Föli stop `1913`, 60.45054, 22.26705. (The other direction, toward Harittu, uses C3,
`1923`.) Line 8 is Föli `route_id` 16, `direction_id` 0 = Runosmäki.
Found from Föli's GTFS data (`https://data.foli.fi/gtfs/`) on 2026-12-08.

Kauppatori has 26 stop points (A1–E4), so an "other stops" layer will need to pick a few.

## The map frame

`data/map/map.json` holds the numbers the SVG and the code must agree on:

- `centerLat`, `centerLon`: the middle of the map, the B3 stop.
- `metresAcross`: how many metres the map shows edge to edge (1000 = 500 m each way).
- `sizePx`: the SVG's width and height (720, the screen).

Projection: flat, equirectangular around the centre (x = east, y = south on screen).
At 1 km across the error is far below a pixel. The SVG export and the sketch use the
same formula, so a bus at a given lat/lon lands on the right spot of the map.
All lat/lon → pixel maths lives in one function, so an isometric view can be added later
by changing only that function.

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
  the script fetches those in full.
- One named group per layer. Processing's `PShape.getChild(name)` finds them, Figma
  shows them as layers.
- Loaded once in `loadAssets()` and drawn once into an off-screen image.

### Editing in Figma (later)

- Paste into a 720 × 720 frame. Never move or scale the map content, or it stops
  matching the frame above.
- No effects (blur, shadow), masks or images: Processing's SVG loader doesn't support them.
  Text as outlines, or leave text to the code.
- Keep layer names. Export as SVG back to `data/map/map.svg`.
- Isometric, if wanted, is baked into the SVG; the overlay function then needs the same
  transform (copy the numbers from Figma).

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
4. `ScreenBus` with the map and a stop marker, replacing the placeholder.
5. `DataBus` + `DataBusFake`: departures, vehicle positions and headings.
6. `DataBusFoli`: departures from stop 1913 and live line 8 positions (`sources.bus`).
   Measure how often positions change.
7. Overlays: buses on the map, edge arrows for buses outside it, other stops, the
   departure list.
8. Docs: this file, CLAUDE.md, `config.example.json`, PLAN.md.

Open: map full screen with the list on top, or a separate strip for the list.
