#!/usr/bin/env python3
"""Deterministic original seamless 256px material tiles; stdlib PNG writer."""
import math
import random
import struct
import zlib
from pathlib import Path

SIZE=256
OUT=Path(__file__).resolve().parents[1]/"assets/textures"

def png_chunk(kind,data):
    return struct.pack(">I",len(data))+kind+data+struct.pack(">I",zlib.crc32(kind+data)&0xffffffff)

def write(name,pixel):
    rng=random.Random(42)
    rows=bytearray()
    for y in range(SIZE):
        rows.append(0)
        for x in range(SIZE):
            noise=rng.gauss(0,2.5)
            rows.extend(max(0,min(255,round(v))) for v in pixel(x,y,noise))
    header=struct.pack(">IIBBBBB",SIZE,SIZE,8,2,0,0,0)
    (OUT/f"{name}.png").write_bytes(b"\x89PNG\r\n\x1a\n"+png_chunk(b"IHDR",header)+png_chunk(b"IDAT",zlib.compress(rows,9))+png_chunk(b"IEND",b""))

def periodic(x,y):
    return math.sin(2*math.pi*x/SIZE)*math.cos(2*math.pi*y/SIZE)+.5*math.sin(6*math.pi*x/SIZE+4*math.pi*y/SIZE)

def asphalt(x,y,n):
    v=54+8*periodic(x,y)+n*2
    return v+2,v+1,v

def facade(x,y,n):
    weather=4*periodic(x,y)+n
    # One full storey module, with recessed glazing, sill, frames and lintel.
    if 43<=x<=213 and 65<=y<=198:
        edge=min(x-43,213-x,y-65,198-y)
        if edge<4:return (111+weather,107+weather,99+weather)
        if edge<10 or abs(x-128)<3:return (150+weather,151+weather,141+weather)
        glint=13*(1-y/SIZE)+4*math.sin(2*math.pi*x/SIZE)
        return 42+glint,62+glint,66+glint
    if 37<=x<=219 and 198<=y<=208:return (133+weather,129+weather,120+weather)
    if y>=246 or y<7:return (156+weather,150+weather,135+weather)
    return 182+weather,176+weather,159+weather

def concrete(x,y,n):
    weather=8*periodic(x,y)+n
    seam=11 if x<2 or y<2 else 0
    return 135+weather-seam,133+weather-seam,123+weather-seam

def ground(x,y,n):
    v=periodic(x,y)
    return 113+9*v+n,120+14*v+n,86+7*v+n

if __name__=="__main__":
    OUT.mkdir(parents=True,exist_ok=True)
    for name,fn in [("asphalt",asphalt),("facade",facade),("concrete",concrete),("ground",ground)]:
        write(name,fn)
