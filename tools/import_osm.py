#!/usr/bin/env python3
"""Convert a regional OSM XML extract to OSTAD road chunks (stdlib only)."""
import argparse
import json
import math
from collections import defaultdict
from pathlib import Path
from xml.etree.ElementTree import iterparse

EARTH_M = 6371008.8
DRIVABLE = {"motorway", "trunk", "primary", "secondary", "tertiary", "unclassified",
            "residential", "service", "living_street", "motorway_link", "trunk_link",
            "primary_link", "secondary_link", "tertiary_link"}
WIDTH = {"motorway": 12.0, "trunk": 10.0, "primary": 9.0, "secondary": 7.0,
         "tertiary": 6.0, "residential": 5.0, "service": 3.5}


def project(lat, lon, origin_lat, origin_lon):
    # Regional tangent-plane approximation, not a survey-grade national projection.
    return (EARTH_M * math.radians(lon-origin_lon) * math.cos(math.radians(origin_lat)),
            -EARTH_M * math.radians(lat-origin_lat))


def pieces(a, b, size):
    """Split at tile boundaries so every road segment is rendered once."""
    cuts = {0.0, 1.0}
    for start, end in zip(a, b):
        if start == end:
            continue
        lo, hi = sorted((start, end))
        for grid in range(math.floor(lo / size) + 1, math.ceil(hi / size)):
            t = (grid * size - start) / (end - start)
            if 0.0 < t < 1.0:
                cuts.add(t)
    cuts = sorted(cuts)
    for t0, t1 in zip(cuts, cuts[1:]):
        p = tuple(x+(y-x)*t0 for x,y in zip(a,b))
        q = tuple(x+(y-x)*t1 for x,y in zip(a,b))
        if math.dist(p,q) < 0.001:
            continue
        tile = tuple(math.floor((x+y)/2/size) for x,y in zip(p,q))
        yield tile, [round(p[i]-tile[i]*size,3) for i in range(2)], [round(q[i]-tile[i]*size,3) for i in range(2)]


def import_roads(source, out, lat, lon, size=500, synthetic=False):
    if not (math.isfinite(lat) and math.isfinite(lon) and -90 < lat < 90 and -180 <= lon <= 180):
        raise ValueError("Invalid region origin")
    if not 100 <= size <= 2000:
        raise ValueError("Chunk edge must be 100–2000 m")
    if out.exists() and any(out.iterdir()):
        raise ValueError("Output must be empty; use a fresh directory")
    out.mkdir(parents=True, exist_ok=True)
    points = {}
    chunks = defaultdict(list)
    context = iterparse(source, events=("start", "end"))
    _, root = next(context)
    for event, element in context:
        if event != "end" or element.tag not in {"node", "way", "relation"}:
            continue
        if element.tag == "node":
            points[element.attrib["id"]] = project(float(element.attrib["lat"]), float(element.attrib["lon"]), lat, lon)
        elif element.tag == "way":
            tags = {tag.attrib["k"]:tag.attrib["v"] for tag in element.findall("tag")}
            highway = tags.get("highway")
            if highway in DRIVABLE and tags.get("access") not in {"no", "private"} and tags.get("motor_vehicle") != "no":
                refs = [nd.attrib["ref"] for nd in element.findall("nd")]
                for left, right in zip(refs, refs[1:]):
                    if left not in points or right not in points:
                        continue
                    for tile, a, b in pieces(points[left], points[right], size):
                        chunks[tile].append({"way":element.attrib["id"], "a":a,"b":b,
                                             "width":WIDTH.get(highway,5.0),"class":highway,
                                             "oneway":tags.get("oneway","unknown")})
        element.clear()
        root.clear()
    if not chunks:
        raise ValueError("Extract contains no usable drivable roads")
    names = []
    spawn = None
    for (x,z), roads in sorted(chunks.items()):
        name = f"{x}_{z}.json"
        names.append(name)
        for road in roads:
            a, b = road["a"], road["b"]
            mid = [(a[0]+b[0])/2+x*size, (a[1]+b[1])/2+z*size]
            candidate = (math.hypot(*mid), mid, math.atan2(a[0]-b[0],a[1]-b[1]))
            if spawn is None or candidate[0] < spawn[0]:
                spawn = candidate
        (out/name).write_text(json.dumps({"tile":[x,z],"roads":roads}, separators=(",",":")))
    manifest = {"version":1,"origin":[lat,lon],"chunk_m":size,"tiles":names,"spawn":{"xz":spawn[1],"yaw":spawn[2]},
                "source":"synthetic test fixture" if synthetic else "OpenStreetMap contributors",
                "attribution":"" if synthetic else "© OpenStreetMap contributors · ODbL 1.0 · https://www.openstreetmap.org/copyright"}
    (out/"manifest.json").write_text(json.dumps(manifest,indent=2))
    return manifest


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--lat", type=float, required=True)
    parser.add_argument("--lon", type=float, required=True)
    parser.add_argument("--chunk-m", type=int, default=500)
    parser.add_argument("--synthetic", action="store_true", help="Label a fabricated test extract")
    args = parser.parse_args()
    result = import_roads(args.input,args.output,args.lat,args.lon,args.chunk_m,args.synthetic)
    print(f"Wrote {len(result['tiles'])} tiles: {result['source']}")
