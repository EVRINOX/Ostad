#!/usr/bin/env python3
"""Extract a real regional rectangle from a Geofabrik PBF using osmium-tool.
The conversion retains source identifiers; the importer stores only relevant map tags.
Install osmium-tool on the build machine. Raw source is not bundled in the game.
"""
import argparse, subprocess, tempfile
from pathlib import Path

def extract(source, destination, bbox):
    destination.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory() as work:
        cropped=Path(work)/"region.osm.pbf"
        subprocess.run(["osmium","extract","-b",",".join(map(str,bbox)),"--strategy","simple",str(source),
                        "-o",str(cropped)],check=True)
        subprocess.run(["osmium","cat",str(cropped),"-o",str(destination),"--overwrite"],check=True)

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=Path);p.add_argument("destination",type=Path)
    p.add_argument("--bbox",type=float,nargs=4,default=(90.31,23.68,90.46,23.90))
    a=p.parse_args();extract(a.source,a.destination,a.bbox)
