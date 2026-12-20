#!/usr/bin/env python3
"""Keep only map geometry and game-relevant tags, never OSM contributor data."""
import argparse
import gzip
from pathlib import Path
from xml.etree import ElementTree as ET

WAY_TAGS = {"highway", "access", "motor_vehicle", "oneway", "lanes", "width",
            "surface", "bridge", "layer", "bridge:name:en", "tunnel", "name", "name:en", "building",
            "building:levels", "height", "roof:shape"}

def sanitize(source, destination):
    raw = ET.parse(source).getroot()
    clean = ET.Element("osm", {"version": "0.6", "generator": "OSTAD sanitized extract",
                              "copyright":"OpenStreetMap and contributors",
                              "license":"https://opendatacommons.org/licenses/odbl/1-0/"})
    bounds = raw.find("bounds")
    if bounds is not None:
        ET.SubElement(clean, "bounds", dict(bounds.attrib))
    ways, refs = [], set()
    for way in raw.findall("way"):
        tags = {t.attrib["k"]:t.attrib["v"] for t in way.findall("tag")}
        if not ("highway" in tags or "building" in tags):
            continue
        ways.append((way, tags))
        refs.update(nd.attrib["ref"] for nd in way.findall("nd"))
    for node in raw.findall("node"):
        if node.attrib["id"] in refs:
            ET.SubElement(clean, "node", {k:node.attrib[k] for k in ("id","lat","lon")})
    for way,tags in ways:
        item=ET.SubElement(clean,"way",{"id":way.attrib["id"]})
        for nd in way.findall("nd"):
            ET.SubElement(item,"nd",{"ref":nd.attrib["ref"]})
        for key in sorted(tags.keys() & WAY_TAGS):
            ET.SubElement(item,"tag",{"k":key,"v":tags[key]})
    data=ET.tostring(clean, encoding="utf-8", xml_declaration=True)
    destination.write_bytes(gzip.compress(data, mtime=0) if destination.suffix==".gz" else data)
    return len(refs),len(ways)

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=Path)
    p.add_argument("destination",type=Path)
    a=p.parse_args()
    print("Sanitized nodes, ways:",sanitize(a.source,a.destination))
