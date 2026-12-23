#!/usr/bin/env python3
"""Convert a regional OSM XML extract to OSTAD road chunks (stdlib only)."""
import argparse
import json
import gzip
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


def clip_segment(a, b, bounds):
    """Liang-Barsky clip; preserve real positions at region edges."""
    if bounds is None:
        return a,b
    x1,z1,x2,z2=bounds
    dx,dz=b[0]-a[0],b[1]-a[1]
    lo,hi=0.0,1.0
    for p,q in ((-dx,a[0]-x1),(dx,x2-a[0]),(-dz,a[1]-z1),(dz,z2-a[1])):
        if p==0:
            if q<0: return None
        elif p<0:
            lo=max(lo,q/p)
        else:
            hi=min(hi,q/p)
        if lo>hi: return None
    return (a[0]+dx*lo,a[1]+dz*lo),(a[0]+dx*hi,a[1]+dz*hi)


def number(value, default, lo, hi):
    try:
        result=float(str(value).strip().removesuffix("m").strip())
        return min(hi,max(lo,result)) if math.isfinite(result) else default
    except ValueError:
        return default


def import_roads(source, out, lat, lon, size=500, synthetic=False, region_name=None, rich=False, bbox=None):
    if not (math.isfinite(lat) and math.isfinite(lon) and -90 < lat < 90 and -180 <= lon <= 180):
        raise ValueError("Invalid region origin")
    if not 100 <= size <= 2000:
        raise ValueError("Chunk edge must be 100–2000 m")
    if out.exists() and any(out.iterdir()):
        raise ValueError("Output must be empty; use a fresh directory")
    out.mkdir(parents=True, exist_ok=True)
    points = {}
    chunks = defaultdict(lambda: {"roads": [],"buildings": []})
    bounds = None
    if bbox:
        west,south,east,north=bbox
        if not west<east or not south<north:
            raise ValueError("Invalid region bounding rectangle")
        bounds=(*project(north,west,lat,lon),*project(south,east,lat,lon))
    def add_poi(point, tags, osm_id):
        kind = ("station" if tags.get("railway") in {"station","halt"} or tags.get("station") == "subway"
                else "tree" if tags.get("natural")=="tree" else "shop" if tags.get("shop")
                else tags.get("amenity",""))
        if not kind or bounds is not None and not (bounds[0]<=point[0]<=bounds[2] and bounds[1]<=point[1]<=bounds[3]): return
        name=tags.get("name:en") or tags.get("name") or tags.get("name:bn") or ""
        if kind!="tree" and not name: return
        tile=tuple(math.floor(v/size) for v in point)
        chunks[tile].setdefault("pois",[]).append({"id":osm_id,"kind":kind,
            "name":name[:120],"bn":tags.get("name:bn","")[:120],
            "p":[round(point[i]-tile[i]*size,2) for i in range(2)]})
    with (gzip.open(source, "rb") if str(source).endswith(".gz") else open(source, "rb")) as handle:
        context = iterparse(handle, events=("start", "end"))
        _, root = next(context)
        for event, element in context:
            if event != "end":
                continue
            if element.tag == "bounds":
                if bbox: continue
                t=element.attrib
                west,north=project(float(t["maxlat"]),float(t["minlon"]),lat,lon)
                east,south=project(float(t["minlat"]),float(t["maxlon"]),lat,lon)
                bounds=(west,north,east,south)
                continue
            if element.tag not in {"node", "way", "relation"}:
                continue
            if element.tag == "node":
                point=project(float(element.attrib["lat"]), float(element.attrib["lon"]), lat, lon)
                points[element.attrib["id"]] = point
                if rich:
                    tags={tag.attrib["k"]:tag.attrib["v"] for tag in element.findall("tag")}
                    add_poi(point,tags,"n"+element.attrib["id"])
            elif element.tag == "way":
                tags = {tag.attrib["k"]:tag.attrib["v"] for tag in element.findall("tag")}
                refs = [nd.attrib["ref"] for nd in element.findall("nd")]
                highway = tags.get("highway")
                if highway in DRIVABLE and tags.get("access") not in {"no", "private"} and tags.get("motor_vehicle") != "no" and tags.get("tunnel") != "yes":
                    default_width=WIDTH.get(highway,5.0)
                    if rich:
                        lanes=number(tags.get("lanes"),None,1.0,8.0)
                        if lanes is not None: default_width=max(3.0,lanes*3.1)
                    road_width=number(tags.get("width"),default_width,2.5,30.0)
                    bridge = tags.get("bridge") not in {None,"no"}
                    points_along = [points.get(ref) for ref in refs]
                    lengths = [math.dist(a,b) if a is not None and b is not None else 0.0
                               for a,b in zip(points_along,points_along[1:])]
                    total = sum(lengths)
                    traveled = 0.0
                    for i, (left, right) in enumerate(zip(refs, refs[1:])):
                        previous = traveled
                        traveled += lengths[i]
                        if left not in points or right not in points:
                            continue
                        clipped=clip_segment(points[left],points[right],bounds)
                        if clipped is None: continue
                        for tile, a, b in pieces(*clipped,size):
                            road = {"way":element.attrib["id"], "a":a,"b":b,
                                                 "width":road_width,"class":highway,
                                                 "oneway":tags.get("oneway","unknown"),"name":tags.get("name","")}
                            if rich:
                                road["name"]=tags.get("name:en") or tags.get("name") or ""
                                road["lane_count"]=int(number(tags.get("lanes"),max(1,round(road_width/3.1)),1,8))
                            if bridge:
                                # Estimated clearance, not surveyed deck elevation. Interpolate
                                # the original way before clipping so adjacent tiles join.
                                clearance = max(4.0, number(tags.get("layer"),1.0,1.0,4.0)*5.0)
                                def ramp(p):
                                    global_point = (p[0]+tile[0]*size,p[1]+tile[1]*size)
                                    along = previous + math.dist(points[left],global_point)
                                    return round(clearance*min(1.0,along/60.0,max(0,total-along)/60.0),3)
                                road.update(bridge=True,deck_offset=[ramp(a),ramp(b)],
                                            bridge_name=tags.get("bridge:name:en",""))
                            chunks[tile]["roads"].append(road)
                if rich and tags.get("railway") in {"subway","light_rail","rail"} and tags.get("tunnel") not in {"yes","building_passage"}:
                    elevated=tags.get("bridge") not in {None,"no"} or number(tags.get("layer"),0,-5,5)>0
                    if elevated:
                        for left,right in zip(refs,refs[1:]):
                            if left not in points or right not in points: continue
                            clipped=clip_segment(points[left],points[right],bounds)
                            if clipped is None: continue
                            for tile,a,b in pieces(*clipped,size):
                                chunks[tile].setdefault("rails",[]).append({"way":element.attrib["id"],"a":a,"b":b,
                                    "class":tags["railway"],"height":max(6.0,number(tags.get("layer"),1,1,4)*5.0+3.0)})
                if rich and refs and all(ref in points for ref in refs):
                    if ("shop" in tags or tags.get("amenity") or tags.get("railway") in {"station","halt"} or tags.get("station")=="subway"):
                        center=tuple(sum(points[r][i] for r in refs)/len(refs) for i in range(2))
                        add_poi(center,tags,"w"+element.attrib["id"])
                    if len(refs)>=4 and refs[0]==refs[-1] and (tags.get("natural")=="water" or tags.get("waterway")=="riverbank" or tags.get("landuse")=="reservoir"):
                        polygon=list(dict.fromkeys(points[r] for r in refs[:-1]))
                        if len(polygon)>=3:
                            center=tuple(sum(p[i] for p in polygon)/len(polygon) for i in range(2))
                            tile=tuple(math.floor(v/size) for v in center)
                            chunks[tile].setdefault("water",[]).append({"way":element.attrib["id"],"footprint":[[round(p[i]-tile[i]*size,2) for i in range(2)] for p in polygon]})
                if tags.get("building") not in {None,"no"} and len(refs)>=4 and refs[0]==refs[-1] and all(ref in points for ref in refs):
                    footprint=list(dict.fromkeys(points[ref] for ref in refs[:-1]))
                    if len(footprint)<3: continue
                    center=tuple(sum(p[i] for p in footprint)/len(footprint) for i in range(2))
                    if bounds is not None and not (bounds[0]<=center[0]<=bounds[2] and bounds[1]<=center[1]<=bounds[3]):
                        continue
                    tile=tuple(math.floor(v/size) for v in center)
                    tagged_height=number(tags.get("height"),None,2.5,100.0)
                    levels=number(tags.get("building:levels"),None,1.0,30.0)
                    height=tagged_height if tagged_height is not None else (levels*3.0 if levels is not None else 5.5)
                    chunks[tile]["buildings"].append({"way":element.attrib["id"],"footprint":[[round(p[i]-tile[i]*size,3) for i in range(2)] for p in footprint],
                        "height":height,"height_source":"height" if tagged_height is not None else ("levels estimate" if levels is not None else "default estimate")})
                    if rich:
                        current=chunks[tile]["buildings"][-1]
                        current["type"]=tags.get("building","yes")
                        current["name"]=tags.get("name:en") or tags.get("name") or ""
                        if tags.get("shop"): current["shop"]=tags["shop"]
                        if tagged_height is None and levels is None:
                            # Typical floor-count priors only, not measured elevations.
                            current["height"]= {"commercial":9.0,"apartments":12.0,"retail":6.0,"house":6.0,
                                "school":6.0,"university":9.0,"train_station":10.0,"shed":3.2,"garage":3.2}.get(current["type"],5.5)
            element.clear()
            root.clear()
    if not any(chunk["roads"] for chunk in chunks.values()):
        raise ValueError("Extract contains no usable drivable roads")
    names = []
    spawn = None
    for (x,z), data in sorted(chunks.items()):
        name = f"{x}_{z}.json"
        names.append(name)
        for road in data["roads"]:
            a, b = road["a"], road["b"]
            mid = [(a[0]+b[0])/2+x*size, (a[1]+b[1])/2+z*size]
            candidate = (math.hypot(*mid), mid, math.atan2(a[0]-b[0],a[1]-b[1]))
            # Prefer public through roads for the initial spawn over small service lanes.
            score=candidate[0]+(200.0 if road["class"]=="service" else 0.0)
            if spawn is None or score < spawn[0]:
                spawn = (score,*candidate[1:])
        (out/name).write_text(json.dumps({"tile":[x,z],**data},separators=(",",":"),ensure_ascii=False))
    manifest = {"version":1,"origin":[lat,lon],"chunk_m":size,"tiles":names,"spawn":{"xz":spawn[1],"yaw":spawn[2]},
                "source":"synthetic test fixture" if synthetic else "OpenStreetMap contributors",
                "region":region_name or ("Synthetic fixture" if synthetic else "OSM region"),
                "road_segments":sum(len(c["roads"]) for c in chunks.values()),"buildings":sum(len(c["buildings"]) for c in chunks.values()),
                "bounds_m":bounds,"attribution":"" if synthetic else "© OpenStreetMap contributors · ODbL 1.0 · https://www.openstreetmap.org/copyright"}
    if rich:
        manifest.update(rail_segments=sum(len(c.get("rails",[])) for c in chunks.values()),
                        mapped_pois=sum(len(c.get("pois",[])) for c in chunks.values()),
                        water_polygons=sum(len(c.get("water",[])) for c in chunks.values()))
    (out/"manifest.json").write_text(json.dumps(manifest,indent=2))
    return manifest


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--lat", type=float, required=True)
    parser.add_argument("--lon", type=float, required=True)
    parser.add_argument("--chunk-m", type=int, default=500)
    parser.add_argument("--region-name", default=None)
    parser.add_argument("--synthetic", action="store_true", help="Label a fabricated test extract")
    parser.add_argument("--rich",action="store_true",help="Retain named POIs, elevated railway, and building attributes")
    parser.add_argument("--bbox",type=float,nargs=4,help="Explicit west south east north for PBF-derived XML without a bounds header")
    args = parser.parse_args()
    result = import_roads(args.input,args.output,args.lat,args.lon,args.chunk_m,args.synthetic,args.region_name,args.rich,args.bbox)
    print(f"Wrote {len(result['tiles'])} tiles: {result['source']}")
