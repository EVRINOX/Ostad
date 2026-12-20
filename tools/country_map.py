#!/usr/bin/env python3
"""Index a national OSM PBF or extract one bounded, sanitized playing region."""
import argparse
from collections import Counter
import json
import math
from pathlib import Path
from xml.etree import ElementTree as ET

from import_osm import DRIVABLE
from sanitize_osm import WAY_TAGS

GRID = 0.25


def cells(bounds):
    west, south, east, north = bounds
    return ((x, y) for x in range(math.floor(west / GRID), math.floor(east / GRID) + 1)
            for y in range(math.floor(south / GRID), math.floor(north / GRID) + 1))


def overlaps(a, b):
    return a[0] <= b[2] and a[2] >= b[0] and a[1] <= b[3] and a[3] >= b[1]


def scan(source, output, region=None):
    import osmium  # optional offline dependency, not required by the game
    if output.exists():
        raise FileExistsError(output)
    counts = Counter()
    nodes = {}
    ways = []
    for way in osmium.FileProcessor(source).with_locations("flex_mem").with_filter(
            osmium.filter.EntityFilter(osmium.osm.WAY)):
        tags = dict(way.tags)
        road = (tags.get("highway") in DRIVABLE and tags.get("access") not in {"no", "private"}
                and tags.get("motor_vehicle") != "no" and tags.get("tunnel") != "yes")
        if not road and (region is None or tags.get("building") in {None, "no"}):
            continue
        points = [(n.ref, n.lon, n.lat) for n in way.nodes if n.location.valid()]
        if len(points) != len(way.nodes) or len(points) < 2:
            continue
        xs, ys = [p[1] for p in points], [p[2] for p in points]
        bounds = min(xs), min(ys), max(xs), max(ys)
        if region is None:
            counts.update(cells(bounds))
        elif overlaps(bounds, region):
            nodes.update((str(ref), (lon, lat)) for ref, lon, lat in points)
            ways.append((str(way.id), [str(p[0]) for p in points],
                         {k: v for k, v in tags.items() if k in WAY_TAGS}))
    output.parent.mkdir(parents=True, exist_ok=True)
    if region is None:
        result = {"version": 1, "source": source.name, "grid_degrees": GRID,
                  "attribution": "© OpenStreetMap contributors, ODbL 1.0",
                  "cells": [{"id": f"{x}_{y}", "bbox": [x*GRID, y*GRID, (x+1)*GRID, (y+1)*GRID],
                             "intersecting_way_bounds": n} for (x, y), n in sorted(counts.items())]}
        output.write_text(json.dumps(result, ensure_ascii=False, indent=2))
        return len(counts)
    root = ET.Element("osm", {"version": "0.6", "generator": "OSTAD country extract"})
    ET.SubElement(root, "bounds", dict(zip(("minlon", "minlat", "maxlon", "maxlat"), map(str, region))))
    for ref, (lon, lat) in sorted(nodes.items()):
        ET.SubElement(root, "node", id=ref, lat=str(lat), lon=str(lon))
    for ref, refs, tags in ways:
        item = ET.SubElement(root, "way", id=ref)
        for node in refs:
            ET.SubElement(item, "nd", ref=node)
        for key, value in sorted(tags.items()):
            ET.SubElement(item, "tag", k=key, v=value)
    ET.ElementTree(root).write(output, encoding="utf-8", xml_declaration=True)
    return len(ways)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--bbox", nargs=4, type=float, metavar=("W", "S", "E", "N"))
    args = parser.parse_args()
    if args.bbox and not ( -180 <= args.bbox[0] < args.bbox[2] <= 180 and
                          -90 <= args.bbox[1] < args.bbox[3] <= 90 and
                          args.bbox[2]-args.bbox[0] <= GRID and args.bbox[3]-args.bbox[1] <= GRID):
        parser.error("Choose a valid bounding box no larger than 0.25° per side")
    print("Indexed cells / extracted ways:", scan(args.input, args.output, args.bbox))
