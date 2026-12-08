#!/usr/bin/env python3
"""Downloads the map data around the bus stop (docs/bus.md, step 2).

Run once from anywhere: python3 scripts/map-download.py
Needs Python 3 and Node (npx). Output goes to map-src/:
  osm.osm               the raw OSM data (XML)
  osm.geojson           the same as GeoJSON, for mapshaper (step 3)
  city_streets.geojson  street areas (carriageway, sidewalk...) from the City of Turku
Map data (c) OpenStreetMap contributors (ODbL) and City of Turku open data.

Uses the main OSM API (Overpass refuses this network). The API's map call only gives
ways that touch the box, so areas made of several ways (the river) come back with
pieces missing. Those are fetched again in full and merged in.
"""
import json
import math
import os
import subprocess
import urllib.request
import xml.etree.ElementTree as ET

API = "https://api.openstreetmap.org/api/0.6"
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "map-src")


def fetch(url):
    print("[map] GET " + url)
    request = urllib.request.Request(url, headers={"User-Agent": "cf_display map script"})
    with urllib.request.urlopen(request, timeout=120) as response:
        return ET.fromstring(response.read())


frame = json.load(open(os.path.join(ROOT, "data", "map", "map.json")))
lat, lon = frame["centerLat"], frame["centerLon"]

# Download 20 % more than the frame, so shapes cut at the edge come from whole data.
# The frame is taller than wide (metresTall): the tilted view squashes it vertically.
dlat = frame["metresTall"] * 1.2 / 2 / 111319.5
dlon = frame["metresAcross"] * 1.2 / 2 / (111319.5 * math.cos(math.radians(lat)))

# The API gives at most 50 000 nodes per call, so the box is fetched in a south and a
# north half. Elements by (type, id), so the merged data has no duplicates.
elements = {}
for south, north in [(lat - dlat, lat), (lat, lat + dlat)]:
    osm = fetch(API + "/map?bbox=%.6f,%.6f,%.6f,%.6f" % (lon - dlon, south, lon + dlon, north))
    for e in osm:
        if e.tag in ("node", "way", "relation"):
            elements[(e.tag, e.get("id"))] = e

# Multipolygons with missing member ways: fetch them in full.
for rel in [e for (tag, _), e in list(elements.items()) if tag == "relation"]:
    tags = {t.get("k"): t.get("v") for t in rel.iter("tag")}
    if tags.get("type") != "multipolygon":
        continue
    members = [m.get("ref") for m in rel.iter("member") if m.get("type") == "way"]
    if all(("way", ref) in elements for ref in members):
        continue
    for e in fetch(API + "/relation/" + rel.get("id") + "/full"):
        if e.tag in ("node", "way", "relation"):
            elements[(e.tag, e.get("id"))] = e

# Write back: nodes, then ways, then relations (the order OSM tools expect).
merged = ET.Element("osm", osm.attrib)
for kind in ("node", "way", "relation"):
    for (tag, _), e in sorted(elements.items(), key=lambda item: int(item[0][1])):
        if tag == kind:
            merged.append(e)

os.makedirs(OUT, exist_ok=True)
osm_path = os.path.join(OUT, "osm.osm")
ET.ElementTree(merged).write(osm_path, encoding="utf-8", xml_declaration=True)
print("[map] %s, %d elements" % (osm_path, len(elements)))

geojson_path = os.path.join(OUT, "osm.geojson")
with open(geojson_path, "w") as f:
    subprocess.run(["npx", "--yes", "osmtogeojson", osm_path], stdout=f, check=True)
print("[map] %s, %.1f MB" % (geojson_path, os.path.getsize(geojson_path) / 1e6))


# City of Turku open map data (WFS), layer Katualueet: the street register as areas,
# split by street part (carriageway, sidewalk, median...), with the surface material.
# Much more complete than OSM's road areas, which only cover a few streets here.
# The WFS gives at most 1000 features per request, so a box that hits the cap is
# split in four and fetched again.
CITY_WFS = "https://turku.asiointi.fi/teklaogcweb/wfs.ashx"
CITY_CAP = 1000
GML = "{http://www.opengis.net/gml}"
GIS = "{http://www.tekla.com/schemas/GIS}"


def ring(element):
    return [[float(v) for v in p.split(",")] for p in element.find(".//" + GML + "coordinates").text.split()]


def city_feature(member):
    """One WFS feature as GeoJSON: its plain fields as properties, polygons or lines as geometry."""
    item = member[0]
    properties = {child.tag.replace(GIS, ""): child.text for child in item
                  if child.tag != GIS + "Geometry" and child.text and child.text.strip()}
    polygons = [[ring(p.find(GML + "outerBoundaryIs"))] + [ring(inner) for inner in p.findall(GML + "innerBoundaryIs")]
                for p in item.iter(GML + "Polygon")]
    if polygons:
        geometry = {"type": "MultiPolygon", "coordinates": polygons}
    else:
        geometry = {"type": "MultiLineString", "coordinates": [ring(line) for line in item.iter(GML + "LineString")]}
    return {"type": "Feature", "properties": properties, "geometry": geometry}


def fetch_city(layer, west, south, east, north, features):
    url = "%s?service=WFS&version=1.0.0&request=GetFeature&typeName=GIS:%s&srsName=EPSG:4326&bbox=%.6f,%.6f,%.6f,%.6f" % (
        CITY_WFS, layer, west, south, east, north)
    members = list(fetch(url).iter(GML + "featureMember"))
    if len(members) >= CITY_CAP:
        mid_x, mid_y = (west + east) / 2, (south + north) / 2
        for box in [(west, south, mid_x, mid_y), (mid_x, south, east, mid_y),
                    (west, mid_y, mid_x, north), (mid_x, mid_y, east, north)]:
            fetch_city(layer, *box, features)
        return
    for member in members:
        feature = city_feature(member)
        # Boxes overlap at their edges, so the same feature can come twice.
        features[json.dumps(feature["geometry"])] = feature


def save_city(layer, name):
    features = {}
    fetch_city(layer, lon - dlon, lat - dlat, lon + dlon, lat + dlat, features)
    path = os.path.join(OUT, name)
    json.dump({"type": "FeatureCollection", "features": list(features.values())}, open(path, "w"))
    print("[map] %s, %d features" % (path, len(features)))


save_city("Katualueet", "city_streets.geojson")
