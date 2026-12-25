from PIL import Image, ImageDraw
from pathlib import Path
S=3
out=Path('assets/ui')
def icon(name,pressed):
    im=Image.new('RGBA',(108*S,108*S)); d=ImageDraw.Draw(im)
    def polygon(points,color): d.polygon([(int(x*S),int(y*S)) for x,y in points],fill=color)
    def ellipse(box,fill,outline=None,width=1):d.ellipse(tuple(int(v*S) for v in box),fill=fill,outline=outline,width=width*S)
    def rect(box,r,fill,outline=None,width=1):d.rounded_rectangle(tuple(int(v*S) for v in box),radius=r*S,fill=fill,outline=outline,width=width*S)
    bg=(24,33,36,195 if pressed else 100); fg=(245,247,245,255); rim=(225,235,230,170 if pressed else 95)
    ellipse((4,4,104,104),bg,rim,2)
    if name in ['left','right']:
        pts=[(29,54),(68,29),(68,79)]
        if name=='right':pts=[(108-x,y) for x,y in pts]
        polygon(pts,fg)
    elif name in ['accelerate','brake']:
        box=(35,12,73,96) if name=='accelerate' else (22,34,86,76)
        rect(box,8,(235,238,236,235),fg,1)
        x1,y1,x2,y2=box
        for y in range(y1+13,y2-5,14):
            rect((x1+7,y-3,x2-7,y+3),2,(44,53,55,210))
    elif name=='reverse':
        polygon([(29,46),(51,23),(51,38),(78,38),(78,52),(51,52),(51,68)],fg)
        rect((61,51,79,80),5,fg)
    elif name=='horn':
        polygon([(27,47),(48,47),(75,29),(75,79),(48,61),(27,61)],fg)
        rect((41,61,50,78),3,fg)
    elif name.startswith('signal'):
        lit=name.endswith('_on'); tone=(255,181,46,255) if lit else (206,170,104,255)
        pts=[(24,54),(50,31),(50,45),(84,45),(84,63),(50,63),(50,77)]
        if 'right' in name: pts=[(108-x,y) for x,y in pts]
        polygon(pts,tone)
        if lit: ellipse((4,4,104,104),None,(255,181,46,235),3)
    elif name in ['lights','lights_on']:
        # Headlamp in section with its beams, as on a real switch.
        lit=name=='lights_on'; tone=(255,226,130,255) if lit else (176,186,182,255)
        d.pieslice(tuple(v*S for v in (42,31,92,77)),-90,90,fill=tone); rect((60,31,68,77),1,tone)
        for y in (37,54,71):
            d.line([(20*S,(y+5)*S),(50*S,(y-1)*S)],fill=tone,width=5*S)
        if lit: ellipse((4,4,104,104),None,(255,226,130,230),3)
    im.resize((108,108),Image.Resampling.LANCZOS).save(out/(name+('_pressed' if pressed else '')+'.png'))
for name in ['left','right','accelerate','brake','reverse','horn','lights','lights_on','signal_left','signal_right','signal_left_on','signal_right_on']:
    for state in [False,True]: icon(name,state)
