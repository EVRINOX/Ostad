#!/usr/bin/env python3
"""Build an original generic window module on a CC0 concrete photograph.

Usage: python3 tools/build_facade.py /path/to/concrete_diff_1k.jpg
Requires Pillow. The input is Poly Haven "Concrete" (Rob Tuytel, CC0).
The included result is a generic illustration, not a surveyed facade.
"""
from pathlib import Path
import sys
from PIL import Image, ImageDraw, ImageOps
import math

src = Image.open(sys.argv[1]).convert("L").resize((256,256), Image.Resampling.LANCZOS)
src = ImageOps.autocontrast(src, cutoff=2)
im = Image.new("RGB", (256,256))
for y in range(256):
    for x in range(256):
        grain = (src.getpixel((x,y))-128)*0.19
        damp = 7*math.sin(x/9)*math.sin(y/23)+10*(y/256)**4
        im.putpixel((x,y), tuple(round(c+grain-damp) for c in (190,185,170)))
d = ImageDraw.Draw(im)
# The pilasters, floor slab and setback cast baked local shading at mobile cost.
d.rectangle((0,0,255,9), fill=(149,145,135))
d.rectangle((0,10,255,15), fill=(176,171,158))
d.rectangle((0,242,255,255), fill=(171,164,150))
d.rectangle((33,58,224,212), fill=(122,119,109))
d.rectangle((39,62,218,205), fill=(84,88,83))
d.rectangle((44,66,214,199), fill=(186,185,173))
for y in range(72,194):
    for x in range(50,208):
        glint = 18*(1-(y-72)/122) + 4*math.sin(x/11+y/38)
        shade = 8 if x < 102 else 0
        im.putpixel((x,y), (round(40+glint+shade), round(56+glint+shade), round(64+glint+shade)))
d = ImageDraw.Draw(im)
for x in (49,101,156,207):
    d.line((x,70,x,197),fill=(153,155,146),width=4)
d.line((50,121,208,121), fill=(147,150,142),width=3)
d.rectangle((31,204,226,211), fill=(210,205,192))
d.rectangle((34,212,223,215), fill=(110,108,99))
for x in (60,78,118,139,181,202):
    d.line((x,132,x,193), fill=(86,94,90), width=1)
im.save(Path(__file__).resolve().parents[1]/"assets/textures/facade.png")
