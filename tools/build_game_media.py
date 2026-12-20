#!/usr/bin/env python3
"""Original mobile control glyphs and short, loopable synthesized game sounds."""
from pathlib import Path
import math, random, wave, struct
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
UI = ROOT/"assets/ui"
AUDIO = ROOT/"assets/audio"
UI.mkdir(exist_ok=True)
AUDIO.mkdir(exist_ok=True)
WHITE = (248,249,244,255)

def icon(name, draw_fn, touch=False):
    for pressed in ([False,True] if touch else [False]):
        img = Image.new("RGBA",(108,108),(0,0,0,0))
        d=ImageDraw.Draw(img)
        if touch:
            fill=(39,91,68,237) if pressed else (17,28,27,198)
            d.rounded_rectangle((3,3,104,104),radius=28,fill=fill,outline=(228,239,222,180),width=3)
        draw_fn(d)
        img.save(UI/(name+("_pressed" if pressed else "")+".png"))

def arrow(d, left=False):
    pts=[(64,26),(36,54),(64,82)] if left else [(44,26),(72,54),(44,82)]
    d.line(pts,fill=WHITE,width=11,joint="curve")

def pedal(d):
    d.rounded_rectangle((37,22,71,86),radius=8,outline=WHITE,width=7)
    for y in (38,52,66):d.line((45,y,63,y),fill=WHITE,width=5)

def brake(d):
    d.rounded_rectangle((22,33,86,75),radius=10,outline=WHITE,width=7)
    for x in (36,54,72):d.line((x,41,x,67),fill=WHITE,width=5)

def reverse(d):
    d.arc((27,24,82,81),start=55,end=320,fill=WHITE,width=8)
    d.polygon([(82,29),(83,52),(60,47)],fill=WHITE)

def horn(d):
    d.polygon([(26,44),(44,44),(65,26),(65,82),(44,64),(26,64)],fill=WHITE)
    d.arc((58,32,89,76),-60,60,fill=WHITE,width=5)

def garage(d):
    d.line([(18,48),(54,20),(90,48)],fill=WHITE,width=7,joint="curve")
    d.line([(26,46),(26,86),(82,86),(82,46)],fill=WHITE,width=7)
    d.rectangle((39,56,69,85),outline=WHITE,width=5)
    for y in (65,75):d.line((40,y,68,y),fill=WHITE,width=3)

def settings(d):
    for y,x in [(32,37),(54,68),(76,47)]:
        d.line((24,y,84,y),fill=WHITE,width=6)
        d.ellipse((x-9,y-9,x+9,y+9),fill=WHITE,outline=(17,28,27,255),width=3)

def map_icon(d):
    d.line([(21,29),(42,20),(66,29),(86,20),(86,77),(66,87),(42,78),(21,87),(21,29)],fill=WHITE,width=6,joint="curve")
    d.line((42,20,42,78),fill=WHITE,width=5);d.line((66,29,66,87),fill=WHITE,width=5)

def camera(d):
    d.rounded_rectangle((20,33,88,78),radius=8,outline=WHITE,width=6)
    d.rectangle((39,23,65,35),fill=WHITE);d.ellipse((43,43,65,65),outline=WHITE,width=5)

def person(d):
    d.ellipse((43,19,64,40),fill=WHITE)
    d.rounded_rectangle((35,44,72,66),radius=9,fill=WHITE)
    d.line((46,64,42,88),fill=WHITE,width=8);d.line((61,64,66,88),fill=WHITE,width=8)

def pin(d):
    d.ellipse((27,20,81,74),outline=WHITE,width=7);d.polygon([(33,59),(75,59),(54,89)],fill=WHITE)
    d.ellipse((46,39,62,55),fill=WHITE)

def close(d):
    d.line((34,34,74,74),fill=WHITE,width=8);d.line((74,34,34,74),fill=WHITE,width=8)

def nav(d):d.polygon([(54,13),(86,85),(54,69),(22,85)],fill=WHITE)

for name, fn in [("left",lambda d:arrow(d,True)),("right",arrow),("accelerate",pedal),("brake",brake),("reverse",reverse),("horn",horn)]:
    icon(name,fn,True)
for name,fn in [("garage",garage),("settings",settings),("map",map_icon),("camera",camera),("person",person),("pin",pin),("close",close),("nav",nav)]:
    icon(name,fn)

RATE=22050
def sound(name,duration,fn):
    n=int(duration*RATE)
    with wave.open(str(AUDIO/(name+".wav")),"wb") as w:
        w.setparams((1,2,RATE,0,"NONE","not compressed"))
        w.writeframes(b"".join(struct.pack("<h",int(max(-1,min(1,fn(i/RATE,i,n)))*32767)) for i in range(n)))
rng=random.Random(34)
tau=math.tau
sound("engine",2.0,lambda t,i,n: .22*math.sin(tau*48*t)+.14*math.sin(tau*96*t+.35*math.sin(tau*8*t))+.08*math.sin(tau*144*t)+.035*rng.uniform(-1,1))
sound("electric",2.0,lambda t,i,n: .11*math.sin(tau*88*t)+.055*math.sin(tau*176*t)+.02*math.sin(tau*352*t))
sound("road",2,lambda t,i,n: (.075*rng.uniform(-1,1)+.023*math.sin(tau*37*t))*(.7+.3*math.sin(tau*2*t)**2))
sound("ambience",4,lambda t,i,n: .035*rng.uniform(-1,1)+.026*math.sin(tau*43*t)*(0.5+0.5*math.sin(tau*.5*t)))
sound("horn",.48,lambda t,i,n: min(1,t*50,(.48-t)*24)*(.22*math.sin(tau*392*t)+.14*math.sin(tau*493*t)+.045*math.sin(tau*784*t)))
sound("board",.42,lambda t,i,n: .22*math.sin(tau*(540 if t<.18 else 700)*t)*min(1,t*30,(.42-t)*14))
sound("fare",.60,lambda t,i,n: .2*math.sin(tau*[523,659,784][min(2,int(t/.2))]*t)*min(1,t*40,(.6-t)*10))
sound("brake",.50,lambda t,i,n: (.08*rng.uniform(-1,1)+.08*math.sin(tau*(590*t-180*t*t)))*min(1,t*30,(.5-t)*12))
