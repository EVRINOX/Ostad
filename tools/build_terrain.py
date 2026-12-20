#!/usr/bin/env python3
"""Sample Mapzen/AWS Terrarium elevation into a region-aligned meter grid."""
import argparse
import json
import math
from pathlib import Path
import subprocess

from import_osm import EARTH_M


def world_pixel(lat, lon, zoom):
    n = 256 * 2**zoom
    return (lon+180)/360*n, (1-math.asinh(math.tan(math.radians(lat)))/math.pi)/2*n


def build(region, cache, step=25, zoom=13):
    from PIL import Image
    manifest = json.loads((region/"manifest.json").read_text())
    lat, lon = manifest["origin"]
    chunk = manifest["chunk_m"]
    west, north, east, south = manifest["bounds_m"]
    west, north = (math.floor(v/chunk)*chunk for v in (west,north))
    east, south = (math.ceil(v/chunk)*chunk for v in (east,south))
    nx, nz = math.ceil((east-west)/step)+1, math.ceil((south-north)/step)+1
    if nx*nz > 500000:
        raise ValueError("Extract a smaller region before sampling terrain")
    cache.mkdir(parents=True,exist_ok=True)
    images = {}
    def sample(x,z):
        latitude = lat-math.degrees(z/EARTH_M)
        longitude = lon+math.degrees(x/(EARTH_M*math.cos(math.radians(lat))))
        px,py = world_pixel(latitude,longitude,zoom)
        tx,ty = int(px)//256,int(py)//256
        if (tx,ty) not in images:
            tile = cache/f"{zoom}_{tx}_{ty}.png"
            if not tile.exists():
                url = f"https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{zoom}/{tx}/{ty}.png"
                temp = tile.with_suffix(".tmp")
                subprocess.run(["curl","-fsSL","--retry","2","--max-time","60",url,"-o",str(temp)],check=True)
                temp.replace(tile)
            images[tx,ty] = Image.open(tile).convert("RGB")
        r,g,b = images[tx,ty].getpixel((int(px)%256,int(py)%256))
        return round(r*256+g+b/256-32768,2)
    rows = [[sample(west+x*step,north+z*step) for x in range(nx)] for z in range(nz)]
    data = {"version":1,"origin_xz":[west,north],"step_m":step,"width":nx,"depth":nz,
            "source":"Mapzen / AWS Terrain Tiles (Terrarium; SRTM and other open elevation sources)",
            "url":"https://www.mapzen.com/blog/terrain-tile-service/","zoom":zoom,
            "tiles":[f"{zoom}/{x}/{y}" for x,y in sorted(images)],"rows":rows}
    (region/"elevation.json").write_text(json.dumps(data,separators=(",",":")))
    print(region, nx,nz,"samples; range",min(map(min,rows)),max(map(max,rows)))


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("region",type=Path)
    p.add_argument("--cache",type=Path,default=Path("world/generated/elevation_cache"))
    a = p.parse_args()
    build(a.region,a.cache)
