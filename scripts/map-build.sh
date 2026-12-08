#!/bin/bash
# Builds data/map/map.svg from map-src/ (docs/bus.md, step 3).
# Run after scripts/map-download.py; needs jq and Node (npx).
# The frame (centre, metres across and tall, pixel width) comes from data/map/map.json, the same
# numbers the sketch uses to place buses on the map.
#
# Everything is drawn as areas with their real shapes, no centrelines:
#   OpenStreetMap      green, water, squares, buildings, building parts
#   City of Turku      street areas: carriageway, sidewalks, medians, bus stops...
set -e
cd "$(dirname "$0")/.."

FRAME=data/map/map.json
LAT=$(jq .centerLat $FRAME)
LON=$(jq .centerLon $FRAME)
HALF_X=$(jq '.metresAcross / 2' $FRAME)
HALF_Y=$(jq '.metresTall / 2' $FRAME)   # taller than wide: the tilted view squashes it
SIZE=$(jq .sizePx $FRAME)

# Flat map in metres around the centre: x = east, y = north. R is the WGS84 radius,
# 111319.5 m per degree; the sketch uses the same formula.
PROJ="+proj=eqc +lat_ts=$LAT +lat_0=$LAT +lon_0=$LON +R=6378137 +units=m"
BOX="-$HALF_X,-$HALF_Y,$HALF_X,$HALF_Y"

# OSM tag tests. Tags are read through this.properties: a bare name that's missing from
# every record is an error, and names with ":" need the ['...'] form anyway.
P="this.properties"
GREEN="['grass','flowerbed','meadow','grassland','forest','park','village_green'].includes($P.landuse) || ['park','garden','playground','pitch'].includes($P.leisure) || ['wood','scrub','grassland'].includes($P.natural)"
# Water is drawn above green: the riverside park "Aurajokiranta" covers the river too.
WATER="$P.natural == 'water' || $P.waterway == 'riverbank'"
SQUARES="$P.place == 'square' || $P.highway == 'pedestrian' || $P.amenity == 'marketplace'"
BUILDINGS="$P.building != null && $P.building != 'no'"
# Parts are sections of a building (towers, wings, roofs), drawn inside its outline.
# The KOP-kolmio triangle is one: without this layer the outline is empty.
PARTS="$P['building:part'] != null && $P['building:part'] != 'no'"

# City street parts (field Katuosalaji).
part() { echo "[$1].includes($P.Katuosalaji)"; }
STREET_OTHER=$(part "'Muu','Muu liikennealue','Ei tietoa','Alikulkukäytävä'")
MEDIANS=$(part "'Välikaista'")
SIDEWALKS=$(part "'Jalkakäytävä'")
PATHS=$(part "'Yhdistetty kevyen liikenteen väylä','Pyörätie'")
DRIVEWAYS=$(part "'Tonttiliittymä'")
CARRIAGEWAY=$(part "'Ajorata'")
CYCLE_LANES=$(part "'Pyöräkaista'")
BUS_STOPS=$(part "'Odotustila'")
STEPS=$(part "'Portaat'")
BRIDGES=$(part "'Silta'")

npx --yes mapshaper \
  -i map-src/osm.geojson map-src/city_streets.geojson combine-files \
  -rename-layers lines,areas,points,streets \
  -drop target=lines,points \
  -proj "$PROJ" target=areas,streets \
  -simplify interval=0.5 target=areas,streets \
  -clip bbox=$BOX target=areas,streets \
  -rectangle bbox=$BOX name=background \
  -style fill='#0e0e0e' \
  -filter "$GREEN" target=areas + name=green \
  -style fill='#18241a' \
  -filter "$WATER" target=areas + name=water \
  -style fill='#14222e' \
  -filter "$SQUARES" target=areas + name=squares \
  -style fill='#1c1c1c' \
  -filter "$STREET_OTHER" target=streets + name=street_other \
  -style fill='#1c1c1c' \
  -filter "$MEDIANS" target=streets + name=medians \
  -style fill='#1a261c' \
  -filter "$SIDEWALKS" target=streets + name=sidewalks \
  -style fill='#242424' \
  -filter "$PATHS" target=streets + name=paths \
  -style fill='#242424' \
  -filter "$DRIVEWAYS" target=streets + name=driveways \
  -style fill='#1f1f1f' \
  -filter "$CARRIAGEWAY" target=streets + name=carriageway \
  -style fill='#171717' \
  -filter "$CYCLE_LANES" target=streets + name=cycle_lanes \
  -style fill='#2a1c1c' \
  -filter "$BUS_STOPS" target=streets + name=bus_stops \
  -style fill='#3a3a3a' \
  -filter "$STEPS" target=streets + name=steps \
  -style fill='#2c2c2c' \
  -filter "$BRIDGES" target=streets + name=bridges \
  -style fill='#1c1c1c' \
  -filter "$BUILDINGS" target=areas + name=buildings \
  -style fill='#2e2e2e' \
  -filter "$PARTS" target=areas + name=building_parts \
  -style fill='#363636' stroke='#0e0e0e' stroke-width=0.5 \
  -o data/map/map.svg target=background,green,water,squares,street_other,medians,sidewalks,paths,driveways,carriageway,cycle_lanes,bus_stops,steps,bridges,buildings,building_parts width=$SIZE margin=0

echo "[map] data/map/map.svg $(du -h data/map/map.svg | cut -f1)"
