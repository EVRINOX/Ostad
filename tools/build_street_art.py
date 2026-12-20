#!/usr/bin/env python3
"""Original weathered Bengali storefront tile and vehicle contact shadow."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import random, math
ROOT=Path(__file__).resolve().parents[1]/"assets/textures"
rng=random.Random(18)
im=Image.new("RGB",(512,256),(168,161,142))
d=ImageDraw.Draw(im)
# Painted plaster, columns, beam, corrugated shutters and generic Bangla signs.
d.rectangle((0,0,511,42),fill=(113,119,107))
d.rectangle((13,9,249,36),fill=(39,82,66))
d.rectangle((261,9,498,36),fill=(124,62,40))
font_path="/usr/share/fonts/truetype/noto/NotoSansBengali-Bold.ttf"
font=ImageFont.truetype(font_path,22)
d.text((88,6),"চায়ের দোকান",font=font,fill=(238,232,198),anchor="mt")
d.text((380,8),"মুদির দোকান",font=font,fill=(242,231,193),anchor="mt")
for a,b,c in [(18,245,(117,126,122)),(267,494,(115,121,109))]:
 d.rectangle((a,47,b,226),fill=(62,66,60))
 for y in range(53,222,7):
  d.rectangle((a+5,y,b-5,y+5),fill=tuple(v+rng.randint(-5,5) for v in c))
  d.line((a+5,y+5,b-5,y+5),fill=(72,77,70),width=1)
 d.rectangle((a,45,b,53),fill=(84,90,82))
 d.rectangle((a,222,b,232),fill=(109,113,101))
 d.rectangle(((a+b)//2-2,152,(a+b)//2+5,188),fill=(66,63,52))
d.rectangle((0,234,511,255),fill=(119,115,101))
d.line((0,238,511,238),fill=(74,73,66),width=2)
pix=im.load()
for y in range(256):
 for x in range(512):
  r,g,b=pix[x,y]
  dirt=4*math.sin(x/13)*math.sin(y/19)+rng.gauss(0,3)+(y/256)**5*-13
  pix[x,y]=tuple(max(0,min(255,round(v+dirt))) for v in (r,g,b))
im.save(ROOT/"shopfront.png")
# Unshaded contact shadow texture, transparent outside ellipse.
shadow=Image.new("RGBA",(128,128))
for y in range(128):
 for x in range(128):
  dist=math.hypot((x-63.5)/62,(y-63.5)/62)
  alpha=round(90*max(0,1-dist)**1.6)
  shadow.putpixel((x,y),(20,24,21,alpha))
shadow.save(ROOT/"contact_shadow.png")
