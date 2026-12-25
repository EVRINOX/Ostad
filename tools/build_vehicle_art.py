#!/usr/bin/env python3
"""Draw number plates (invented numbers) and the paint of the Dhaka buses. Needs Pillow with raqm.

Company names and the places they serve are real; the paint schemes are this project's own drawing in the
style of Dhaka coach painters, not copies of a company's artwork, and carry no logos.
Sheet 2048x1024: 0..512 side (roof edge to sill), then front 0..384, rear 384..768, flank name and banner.
"""
import math
import random
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
FONT = str(ROOT/'assets/fonts/NotoSansBengali-Regular.ttf')
DIGITS = str.maketrans('0123456789', '০১২৩৪৫৬৭৮৯')


def font(size):
    return ImageFont.truetype(FONT, size, layout_engine=ImageFont.Layout.RAQM)


LATIN = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'


def write(d, at, words, size, ink, bold=1, anchor='mm', stroke=None):
    if words.isascii():
        return d.text(at, words, font=ImageFont.truetype(LATIN, round(size*.86)), fill=ink, anchor=anchor, stroke_width=bold, stroke_fill=stroke or ink)
    d.text(at, words, font=font(size), fill=ink, anchor=anchor, language='bn', stroke_width=bold, stroke_fill=stroke or ink)


def plates():
    im = Image.new('RGB', (512, 640)); d = ImageDraw.Draw(im); r = random.Random(7)
    for i in range(16):
        x, y = i % 2*256, i//2*80
        private = i < 8
        ink = '#111417'
        d.rectangle((x, y, x+255, y+79), fill='#e9e9e4' if private else '#159a63')
        d.rectangle((x+3, y+3, x+252, y+76), outline=ink, width=2)
        write(d, (x+128, y+22), 'ঢাকা মেট্রো - '+r.choice('গঘচ' if private else 'বজ'), 24, ink)
        write(d, (x+128, y+53), ('%02d-%04d' % (r.randint(11, 35), r.randint(1001, 9899))).translate(DIGITS), 34, ink)
    im.save(ROOT/'assets/traffic/plates.png')



# name, words on the flank, route line, base, lower, flash, line, lettering
BUSES = {
    'raida': ('রাইদা', 'রাইদা এন্টারপ্রাইজ', 'দিয়াবাড়ি - উত্তরা - কুড়িল - রামপুরা - সায়েদাবাদ - পোস্তগোলা', '#e9ecee', '#1c58a8', '#2f8fd6', '#d3222a', '#c01a22'),
    'victor': ('ভিক্টর', 'ভিক্টর ক্লাসিক', 'সদরঘাট - গুলিস্তান - রামপুরা - বাড্ডা - কুড়িল - উত্তরা', '#1f7d47', '#0f4a2c', '#e9c22c', '#f2efe2', '#ffe14a'),
    'turag': ('তুরাগ', 'তুরাগ পরিবহন', 'যাত্রাবাড়ী - সায়েদাবাদ - রামপুরা - কুড়িল - উত্তরা - টঙ্গী', '#8f1f2b', '#5b1019', '#e8e2d2', '#e7b429', '#fff0c8'),
    'number6': ('৬ নম্বর', '৬ নম্বর  মতিঝিল বনানী', 'মতিঝিল - শাহবাগ - ফার্মগেট - মহাখালী - বনানী', '#efe9da', '#c3352b', '#e58a25', '#20509a', '#a8181d'),
    'brtc': ('BRTC', 'বিআরটিসি', 'মতিঝিল - শাহবাগ - ফার্মগেট - বিমানবন্দর - উত্তরা', '#c22031', '#a81727', '#157a43', '#157a43', '#f4f1e8'),
    'asmani': ('আসমানী', 'আসমানী পরিবহন', 'ধউর - উত্তরা - কুড়িল - বাড্ডা - রামপুরা - মদনপুর', '#5fb3dc', '#1f6da6', '#f3f6f7', '#e6b52a', '#ffffff'),
    'rajdhani': ('রাজধানী', 'রাজধানী পরিবহন', 'সাভার - গাবতলী - ঢাকা', '#e7a51d', '#1d6b3d', '#c3272b', '#f3efe0', '#7d1016'),
}


def truck():
    """Load bed of a Dhaka truck: bordered panels with painted flowers, and the words every truck carries."""
    from build_two_wheelers import leaf, petals
    im = Image.new('RGB', (1024, 512), '#1f5fa6'); d = ImageDraw.Draw(im)
    # Side 0..1024 x 0..256 in six panels; tailgate 0..512 x 256..512; cab board 512..1024 x 256..384.
    for k in range(6):
        x = k*170+2
        d.rectangle((x, 4, x+166, 252), fill='#e2a81e' if k % 2 else '#1f5fa6', outline='#f4ecd2', width=6)
        petals(d, x+83, 128, 48, 8, '#c22a30' if k % 2 else '#f0d9a0', '#f7efd0' if k % 2 else '#c22a30', k*.3)
        for a in (.78, 2.36, 3.92, 5.5):
            leaf(d, x+83+math.cos(a)*50, 128+math.sin(a)*50, 34, a, '#2d8a4c')
        for a in (28, 228):
            d.line((x+18, a, x+148, a), fill='#c22a30' if k % 2 else '#e2a81e', width=5)
    d.rectangle((0, 256, 511, 511), fill='#e2a81e', outline='#7d1016', width=12)
    write(d, (256, 312), 'সমগ্র বাংলাদেশ', 58, '#7d1016', 2)
    write(d, (256, 384), '৫ টন', 62, '#143f73', 2)
    write(d, (256, 462), 'ধন্যবাদ  আবার দেখা হবে', 34, '#1b1e24', 1)
    d.rectangle((512, 256, 1023, 383), fill='#c22a30', outline='#f4ecd2', width=8)
    write(d, (768, 318), 'মায়ের দোয়া পরিবহন', 50, '#ffe27a', 2)
    d.rectangle((512, 384, 1023, 511), fill='#e2a81e')
    im.save(ROOT/'assets/traffic/buses/truck.jpg', quality=90)


def swoosh(d, w, h, y0, y1, y2, y3, fill, start=.30, end=.62):
    """The band that dives from the window line to the sill, a Dhaka painter's favourite."""
    top, low = [], []
    for i in range(65):
        x = i/64; t = min(1, max(0, (x-start)/(end-start))); t = t*t*(3-2*t)
        top.append((x*w, y0+(y1-y0)*t)); low.append((x*w, y2+(y3-y2)*t))
    d.polygon(top+low[::-1], fill=fill)


def bus(key):
    short, title, route, base, lower, flash, line, ink = BUSES[key]
    im = Image.new('RGB', (2048, 1024), base); d = ImageDraw.Draw(im)
    # Side: v runs 2.55 m over 512 px; windows cover roughly 96..288.
    m = 512/2.55
    y = lambda metres: (2.95-metres)*m
    d.rectangle((0, 0, 2048, y(2.80)), fill=lower)
    if key == 'brtc':
        for a, b in ((1.44, 1.30), (1.20, 1.10)):
            d.rectangle((0, y(a), 2048, y(b)), fill=flash)
        d.rectangle((0, y(.72), 2048, 512), fill='#7d1220')
        d.rectangle((0, y(2.80), 2048, y(2.72)), fill='#e9e6dc')
    elif key == 'number6':
        d.rectangle((0, y(1.10), 2048, 512), fill=lower)
        d.rectangle((0, y(1.10), 2048, y(1.04)), fill=line)
        d.rectangle((0, y(2.78), 2048, y(2.66)), fill=flash)
    else:
        swoosh(d, 2048, 512, y(.95), y(1.50), 512, 512, lower, .66, .92)
        swoosh(d, 2048, 512, y(.86), y(1.62), y(.66), y(1.30), flash, .60, .90)
        swoosh(d, 2048, 512, y(.64), y(1.27), y(.59), y(1.20), line, .60, .90)
        d.rectangle((0, y(.60), 1000, 512), fill=lower)
        for k in range(3):  # feathered strokes on the tail
            x = 1800+k*58
            d.polygon([(x, y(1.36)), (x+26, y(1.36)), (x+120, y(.66)), (x+104, y(.66))], fill=line if k == 1 else flash)
    # Front and rear, 384 wide each.
    v = lambda metres: 517+(2.95-metres)/2.55*497
    for x0 in (0, 384):
        d.rectangle((x0, 512, x0+383, 1023), fill=base)
        d.rectangle((x0, 512, x0+383, v(2.78)), fill=lower)
        d.rectangle((x0, v(.80), x0+383, 1023), fill=lower)
        d.rectangle((x0, v(.80), x0+383, v(.76)), fill=line)
    if key not in ('brtc', 'number6'):
        for s in (-1, 1):
            d.polygon([(192+s*8, v(1.18)), (192+s*192, v(1.40)), (192+s*192, v(1.26)), (192+s*8, v(1.13))], fill=flash)
    else:
        d.rectangle((0, v(1.38), 383, v(1.22)), fill=flash)
        d.rectangle((384, v(1.50), 767, v(1.34)), fill=flash)
    dark = '#20242a'
    write(d, (192, v(1.30)), short, 44, ink if key != 'number6' else '#ffffff', 2, stroke=dark)
    write(d, (576, v(1.44)), short, 52, ink if key != 'number6' else '#ffffff', 2, stroke=dark)
    write(d, (576, v(1.20)), 'নিরাপদ দূরত্ব বজায় রাখুন', 21, '#f4f1e6', 0)
    # Flank name on the flank's own colour, and the banner in the windscreen.
    under = im.getpixel((900, int(y(1.32))))
    d.rectangle((768, 512, 2047, 767), fill=under)
    if key == 'brtc':
        d.rectangle((768, 512, 2047, 767), fill=base)
        d.rectangle((768, 540, 2047, 612), fill=flash)
    elif key == 'number6':
        d.rectangle((768, 512, 2047, 767), fill=base)
    write(d, (1408, 606), title, 128, ink, 4, stroke=dark if key not in ('number6', 'raida') else '#ffffff')
    write(d, (1408, 724), route, 40, '#f7f4ea' if sum(under) < 420 else '#1b1e24', 1)
    d.rectangle((768, 768, 2047, 1023), fill='#f3f1ea')
    d.rectangle((768, 768, 2047, 786), fill=lower); d.rectangle((768, 1006, 2047, 1023), fill=lower)
    write(d, (1408, 866), title, 118, lower if key != 'brtc' else '#a81727', 3)
    write(d, (1408, 966), route, 42, '#14171c', 1)
    # Brushed enamel: slight unevenness, a little dust along the sill. Clean, not derelict.
    a = np.asarray(im, float)
    r = np.random.default_rng(len(key))
    soft = np.asarray(Image.fromarray((r.random((24, 48))*255).astype('uint8')).resize((2048, 1024), Image.BICUBIC), float)/255
    a *= (.965+.05*soft)[..., None]
    dust = np.zeros((1024, 2048)); dust[430:512] = np.linspace(0, .16, 82)[:, None]
    a = a*(1-dust[..., None])+np.array([150, 138, 118])*dust[..., None]
    out = ROOT/'assets/traffic/buses'; out.mkdir(parents=True, exist_ok=True)
    Image.fromarray(a.clip(0, 255).astype('uint8')).save(out/f'{key}.jpg', quality=90)


if __name__ == '__main__':
    plates()
    truck()
    for key in BUSES:
        bus(key)
