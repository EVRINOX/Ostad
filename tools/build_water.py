#!/usr/bin/env python3
"""Clip mapped OSM river multipolygons and rasterize at terrain-grid resolution."""
import argparse
import json
import statistics
from pathlib import Path
from xml.etree import ElementTree as ET

from import_osm import project


def build(region, sources, clipped):
    from shapely.geometry import LineString, Point, box, mapping, shape
    from shapely.ops import polygonize, unary_union
    manifest = json.loads((region/"manifest.json").read_text())
    elevation = json.loads((region/"elevation.json").read_text())
    lat, lon = manifest["origin"]
    extent = box(*manifest["bounds_m"])
    features = []
    for source in sources:
        root = ET.parse(source).getroot()
        nodes = {n.get("id"): project(float(n.get("lat")),float(n.get("lon")),lat,lon)
                 for n in root.findall("node")}
        ways = {w.get("id"): LineString([nodes[n.get("ref")] for n in w.findall("nd")])
                for w in root.findall("way")}
        for rel in root.findall("relation"):
            tags = {t.get("k"):t.get("v") for t in rel.findall("tag")}
            if tags.get("natural") != "water" or tags.get("type") != "multipolygon":
                continue
            outer, inner = [], []
            for m in rel.findall("member"):
                if m.get("type") == "way":
                    (inner if m.get("role") == "inner" else outer).append(ways[m.get("ref")])
            polygon = unary_union(list(polygonize(outer))).difference(
                unary_union(list(polygonize(inner)))).intersection(extent)
            if not polygon.is_empty:
                features.append({"type":"Feature","properties":{"osm_relation":rel.get("id")},
                                 "geometry":mapping(polygon)})
    if not features:
        raise ValueError("No complete water multipolygons intersect the region")
    clipped.write_text(json.dumps({"type":"FeatureCollection","coordinate_system":"regional meters x/z",
                                   "features":features}, separators=(",",":")))
    polygon = unary_union([shape(f["geometry"]) for f in features])
    x0,z0=elevation["origin_xz"]
    step=elevation["step_m"]
    rows=[]
    wet=[]
    for z in range(elevation["depth"]-1):
        row=[]
        for x in range(elevation["width"]-1):
            water=polygon.covers(Point(x0+(x+0.5)*step,z0+(z+0.5)*step))
            row.append("1" if water else "0")
            if water: wet.append(elevation["rows"][z][x])
        rows.append("".join(row))
    if not wet:
        raise ValueError("Water is smaller than terrain grid")
    (region/"water.json").write_text(json.dumps({"version":1,"rows":rows,
        "level_m":round(statistics.median(wet),2),"source":"OpenStreetMap water multipolygons",
        "relations":[f["properties"]["osm_relation"] for f in features]},separators=(",",":")))
    print("Mapped water cells:",len(wet),"estimated water level:",statistics.median(wet))


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("region",type=Path)
    parser.add_argument("clipped",type=Path)
    parser.add_argument("sources",type=Path,nargs="+")
    args=parser.parse_args()
    build(args.region,args.sources,args.clipped)
