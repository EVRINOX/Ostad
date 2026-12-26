#!/usr/bin/env python3
"""Rebuild the street/building textures from the bundled CC0 Poly Haven photographs.

Inputs already in the repository (read from git so reruns are repeatable):
  road_albedo/road_normal, paving_albedo, painted_wall, weathered_brick, shop_shutter.
Openings, kerb paint, signs and leaves are drawn here to real-world dimensions.
Usage: python3 tools/build_street_materials.py SOURCE_DIR   (needs numpy, opencv, Pillow+raqm)
"""
import sys
from pathlib import Path
import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/textures"
FONT = str(ROOT / "assets/fonts/NotoSansBengali-Regular.ttf")
rng = np.random.default_rng(71)


def tileable_noise(size, cell, seed):
    r = np.random.default_rng(seed)
    n = size // cell
    g = r.random((n, n)).astype(np.float32)
    g = np.pad(g, 2, mode="wrap")
    big = cv2.resize(g, None, fx=cell, fy=cell, interpolation=cv2.INTER_CUBIC)
    off = 2 * cell
    return big[off:off + size, off:off + size]


def quilt(src, size, patch, count, seed):
    """Tileable scatter of feathered photo patches: keeps real grain, drops unique marks."""
    r = np.random.default_rng(seed)
    acc = np.zeros((size, size, 3), np.float32)
    wgt = np.zeros((size, size, 1), np.float32)
    ramp = np.clip(np.minimum(np.arange(patch), np.arange(patch)[::-1]) / (patch * .3), 0.001, 1)
    mask = np.outer(ramp, ramp)[..., None].astype(np.float32) ** 3
    h, w = src.shape[:2]
    step = patch // 2
    for y in range(0, size, step):
        for x in range(0, size, step):
            sy, sx = r.integers(0, h - patch + 1), r.integers(0, w - patch + 1)
            p = src[sy:sy + patch, sx:sx + patch]
            if r.random() < .5:
                p = p[:, ::-1]
            ys = (np.arange(patch) + y) % size
            xs = (np.arange(patch) + x) % size
            acc[np.ix_(ys, xs)] += p * mask
            wgt[np.ix_(ys, xs)] += mask
    out = acc / wgt
    # Blending lowers contrast; give the original grain back.
    mean = out.mean((0, 1))
    return (out - mean) * (src.std() / max(out.std(), 1e-3)) * .85 + mean


def save(name, img, q=90):
    cv2.imwrite(str(OUT / name), np.clip(img, 0, 255).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, q])


def rect(img, x0, y0, x1, y1, color, alpha=1.0):
    x0, y0, x1, y1 = [int(round(v)) for v in (x0, y0, x1, y1)]
    x0, y0 = max(0, x0), max(0, y0)
    region = img[y0:y1, x0:x1]
    region[:] = region * (1 - alpha) + np.array(color, np.float32) * alpha


def shade(img, x0, y0, x1, y1, top, bottom):
    """Multiply a vertical shadow gradient."""
    x0, y0, x1, y1 = [int(round(v)) for v in (x0, y0, x1, y1)]
    x0, y0 = max(0, x0), max(0, y0)
    part = img[y0:y1, x0:x1]
    if part.size:
        part *= np.linspace(top, bottom, part.shape[0], dtype=np.float32)[:, None, None]


def road(src):
    a = cv2.imread(str(src / "road_albedo.jpg")).astype(np.float32)
    n = cv2.imread(str(src / "road_normal.jpg")).astype(np.float32)
    # Clean photographed aggregate between the two crack systems.
    clean = a[:, 100:300]
    base = quilt(clean, 512, 96, 0, 1)
    grey = base.mean(2, keepdims=True)
    base = grey * np.array([.95, .99, 1.02], np.float32) * 1.28 + 14
    wear = tileable_noise(512, 128, 3) * .6 + tileable_noise(512, 64, 4) * .4
    base *= (.93 + .15 * wear)[..., None]
    save("road_albedo.jpg", base)
    save("road_normal.jpg", quilt(n[:, 100:300], 512, 96, 0, 1))
    # Dhaka street-side ground: compacted dust with the same photographed grit.
    grit = quilt(clean, 512, 96, 0, 9).mean(2)
    grit = (grit - grit.mean()) * 1.1
    tone = .5 + (tileable_noise(512, 64, 21) - .5) * .25 + (tileable_noise(512, 16, 22) - .5) * .5
    lo, hi = np.array([104, 121, 132], np.float32), np.array([130, 147, 158], np.float32)
    soil = lo + (hi - lo) * tone[..., None] + grit[..., None]
    save("ground_dust.jpg", soil)


def kerb(plaster):
    # 2 m of kerb: one white and one black painted metre, joints and chipped paint.
    img = cv2.resize(plaster[:128, :512], (512, 64), interpolation=cv2.INTER_AREA) * .82
    paint = img.copy()
    paint[:, :256] = paint[:, :256] * .25 + np.array([205, 214, 216]) * .75
    paint[:, 256:] = np.array([36, 36, 38]) + (img[:, 256:] - 150) * .25
    chip = (tileable_noise(512, 32, 31)[:64] * .45 + tileable_noise(512, 4, 32)[:64] * .55)
    keep = np.clip((chip - .25) * 7, 0, 1)[..., None]
    out = paint * keep + img * (1 - keep)
    out[:, 254:258] *= .5
    out[:, :2] *= .5
    out[:, 510:] *= .5
    shade(out, 0, 44, 512, 64, 1, .55)
    save("kerb_paint.jpg", out)


PX = 1024 / 6.0  # facade sheets cover 6 m x 6 m: two 3 m bays by two 3 m floors


def glass(img, x0, y0, x1, y1, seed, curtain):
    r = np.random.default_rng(seed)
    x0, y0, x1, y1 = map(int, (x0, y0, x1, y1))
    h, w = y1 - y0, x1 - x0
    grad = np.linspace(62, 30, h, dtype=np.float32)[:, None, None] * np.array([1.12, 1.0, .88], np.float32)
    pane = np.repeat(grad, w, 1)
    if curtain is not None:
        cw = int(w * r.uniform(.28, .5))
        folds = (.78 + .22 * np.sin(np.arange(cw) / 5.0 + r.random() * 6))[None, :, None]
        side = slice(0, cw) if r.random() < .5 else slice(w - cw, w)
        pane[:, side] = np.array(curtain, np.float32) * folds * .62
    img[y0:y1, x0:x1] = pane


def window(img, cx, floor_y, seed, width=1.55, sill=.9, height=1.35, grille=(66, 70, 74), curtain=None):
    """floor_y is the image row of the floor slab (y grows downward)."""
    s = PX
    x0, x1 = cx - width / 2 * s, cx + width / 2 * s
    y1, y0 = floor_y - sill * s, floor_y - (sill + height) * s
    rect(img, x0 - 7, y0 - 7, x1 + 7, y1 + 7, (150, 156, 158), .55)
    glass(img, x0, y0, x1, y1, seed, curtain)
    shade(img, x0, y0, x1, y0 + .42 * s, .35, 1)
    frame = (176, 182, 184)
    for x in (x0, (x0 + x1) / 2 - 3, x1 - 6):
        rect(img, x, y0, x + 6, y1, frame, .95)
    for y in (y0, y1 - 6):
        rect(img, x0, y, x1, y + 6, frame, .95)
    # Welded flat-bar security grille.
    for x in np.arange(x0 + 14, x1 - 8, 19):
        rect(img, x, y0 + 5, x + 2.4, y1 - 5, grille, .9)
    for f in (.2, .5, .8):
        y = y0 + (y1 - y0) * f
        rect(img, x0 + 5, y, x1 - 5, y + 3, grille, .9)
    # Concrete sill, and the rain streaks below its two ends.
    rect(img, x0 - 14, y1 + 4, x1 + 14, y1 + 15, (168, 175, 178), .95)
    shade(img, x0 - 14, y1 + 15, x1 + 14, y1 + 27, .62, 1)
    for x in (x0 - 12, x1 + 2):
        shade(img, x, y1 + 26, x + 10, y1 + .75 * s, .84, 1)


def slab(img, y, color, depth=.2):
    s = PX
    rect(img, 0, y - depth * s, 1024, y, color, .8)
    shade(img, 0, y, 1024, y + .16 * s, .62, 1)


def air_conditioner(img, cx, floor_y):
    s = PX
    x0, y0, x1, y1 = cx - .4 * s, floor_y - .72 * s, cx + .4 * s, floor_y - .16 * s
    shade(img, x0 + 8, y1, x1 + 8, y1 + 14, .55, 1)
    rect(img, x0, y0, x1, y1, (196, 202, 203))
    c = (int(x0 + (x1 - x0) * .38), int((y0 + y1) / 2))
    cv2.circle(img, c, int(.22 * s), (92, 96, 97), -1, cv2.LINE_AA)
    for r in range(6, int(.22 * s), 7):
        cv2.circle(img, c, r, (150, 155, 156), 1, cv2.LINE_AA)
    rect(img, x0, y1 - 4, x1, y1, (120, 124, 126))


def pipe(img, x, tone=(120, 128, 132)):
    rect(img, x + 9, 0, x + 15, 1024, (0, 0, 0), .18)
    rect(img, x, 0, x + 9, 1024, tone)
    rect(img, x + 2, 0, x + 4, 1024, (190, 196, 198), .7)
    for y in range(90, 1024, 256):
        rect(img, x - 3, y, x + 12, y + 7, (90, 95, 98))


def weather(img, seed, amount=.2):
    # Vertical monsoon staining, strongest under each slab.
    r = np.random.default_rng(seed)
    column = cv2.GaussianBlur(np.pad(r.random((1, 1024)).astype(np.float32), ((0, 0), (32, 32)), mode="wrap"), (0, 0), 7)[:, 32:-32]
    column = (column - column.min()) / (column.max() - column.min())
    fall = np.concatenate([np.linspace(1, .1, 512), np.linspace(1, .1, 512)]).astype(np.float32)[:, None]
    img *= (1 - amount * np.clip(column * 1.8 - .8, 0, 1) * fall)[..., None]
    img *= (1 - amount * .45 * tileable_noise(1024, 128, seed + 5))[..., None]


def facades(src):
    wall = cv2.imread(str(src / "painted_wall.jpg")).astype(np.float32)
    plaster = quilt(cv2.resize(wall[92:246], None, fx=1.4, fy=1.4), 1024, 160, 0, 11)
    grain = plaster - cv2.GaussianBlur(plaster, (0, 0), 40)
    white = np.array([206, 212, 214], np.float32) + grain * 1.1
    curtains = [(150, 170, 205), (178, 160, 120), (120, 150, 120), (160, 190, 205)]

    # Painted plaster flats.
    img = white.copy()
    weather(img, 41, .26)
    for f, y in enumerate((512, 1024)):
        slab(img, y, (188, 194, 197))
        window(img, 256, y, 50 + f, curtain=curtains[f])
        window(img, 768, y, 60 + f, curtain=None if f else curtains[2], width=1.3 if f else 1.55)
    pipe(img, 1000)
    save("facade_plaster.jpg", img, 88)
    save("wall_plaster.jpg", cv2.resize(white, (512, 512), interpolation=cv2.INTER_AREA), 88)

    # Concrete frame with fair-faced brick infill.
    brick = cv2.imread(str(src / "weathered_brick.jpg")).astype(np.float32)
    small = cv2.resize(brick, (204, 204), interpolation=cv2.INTER_AREA)
    tiled = np.tile(small, (6, 6, 1))[:1024, :1024]
    tiled = np.tile(cv2.resize(brick, (256, 256), interpolation=cv2.INTER_AREA), (4, 4, 1))
    lum = tiled.mean(2) - cv2.GaussianBlur(tiled.mean(2), (0, 0), 30)
    img = np.array([72, 92, 150], np.float32) + lum[..., None] * np.array([.62, .68, .8], np.float32)
    concrete = np.array([146, 153, 156], np.float32) + grain
    weather(img, 43, .22)
    for y in (512, 1024):
        img[y - 46:y] = concrete[y - 46:y]
        shade(img, 0, y, 1024, y + 26, .6, 1)
    for x in (0, 512):
        img[:, x:x + 44] = concrete[:, x:x + 44]
        shade_col = np.linspace(.7, 1, 14, dtype=np.float32)[None, :, None]
        img[:, x + 44:x + 58] *= shade_col
    for f, y in enumerate((512, 1024)):
        window(img, 278, y - 10, 70 + f, width=1.45, grille=(48, 58, 84), curtain=curtains[3 - f])
        window(img, 790, y - 10, 80 + f, width=1.45, grille=(48, 58, 84), curtain=curtains[1] if f else None)
    save("facade_brick.jpg", img, 88)

    # Office / commercial floors: tinted sliding glazing between painted spandrels.
    img = white.copy() * .96
    weather(img, 47, .2)
    for f, y in enumerate((512, 1024)):
        y0, y1 = y - 2.35 * PX, y - .85 * PX
        glass(img, 0, y0, 1024, y1, 90 + f, None)
        sky = np.linspace(1.75, .9, int(y1) - int(y0), dtype=np.float32)[:, None, None]
        img[int(y0):int(y1)] *= sky * np.array([1.12, 1.0, .82], np.float32)
        r = np.random.default_rng(95 + f)
        for k in range(8):
            x = k * 128
            img[int(y0):int(y1), x:x + 128] *= r.uniform(.72, 1.2)
            rect(img, x, y0, x + 6, y1, (150, 156, 158))
        rect(img, 0, (y0 + y1) / 2 - 40, 1024, (y0 + y1) / 2 - 35, (150, 156, 158))
        shade(img, 0, y0, 1024, y0 + 50, .4, 1)
        rect(img, 0, y1, 1024, y1 + 10, (176, 182, 184))
        shade(img, 0, y1 + 10, 1024, y1 + 24, .7, 1)
        slab(img, y, (170, 176, 179), .14)
    save("facade_office.jpg", img, 88)
    return plaster


def landmarks(plaster):
    grain = plaster - cv2.GaussianBlur(plaster, (0, 0), 40)
    white = np.array([206, 212, 214], np.float32) + grain * 1.1
    s = PX

    # Apartment tower: every bay pairs a recessed verandah with a bedroom window.
    img = white.copy()
    weather(img, 141, .2)
    for f, y in enumerate((512, 1024)):
        for k, x in enumerate((0, 512)):
            x0, x1 = x + .18 * s, x + 1.62 * s
            y0, y1 = y - 2.62 * s, y - .14 * s
            rect(img, x0, y0, x1, y1, (84, 92, 98))
            shade(img, x0, y0, x1, y1, .45, .95)
            rect(img, x0 + 16, y - 2.2 * s, x0 + 112, y1, (46, 62, 84))
            glass(img, x0 + 130, y - 2.2 * s, x1 - 16, y1 - 20, 150 + f * 2 + k, None)
            if (f + k) % 2 == 0:  # washing on a line
                line = y - 2.0 * s
                rect(img, x0, line, x1, line + 2, (160, 166, 168))
                for q, tone in enumerate([(150, 110, 80), (190, 196, 198), (84, 84, 160), (112, 150, 176)]):
                    rect(img, x0 + 18 + q * 52, line, x0 + 54 + q * 52, line + 70 + 14 * (q % 3), tone)
            top = y - 1.05 * s
            img[int(top):int(y), int(x0 - 8):int(x1 + 8)] = white[int(top):int(y), int(x0 - 8):int(x1 + 8)] * .97
            rect(img, x0 - 10, top - 4, x1 + 10, top + 9, (176, 182, 184))
            for g in np.arange(x0 + 20, x1 - 26, 34):
                rect(img, g, top + 40, g + 12, y - 52, (58, 64, 68))
                shade(img, g, top + 40, g + 12, top + 60, .5, 1)
            window(img, x + 2.32 * s, y, 160 + f * 2 + k, width=1.05, sill=.95, height=1.3, curtain=[(150, 170, 205), None, (178, 160, 120), (120, 150, 120)][f * 2 + k])
        slab(img, y, (182, 188, 191), .13)
    save("facade_apartment.jpg", img, 88)

    # School / college: open corridor behind columns, classroom doors and louvred windows.
    img = white.copy()
    weather(img, 143, .22)
    for f, y in enumerate((512, 1024)):
        rect(img, 0, y - 2.55 * s, 1024, y - .1 * s, (96, 112, 118))
        shade(img, 0, y - 2.55 * s, 1024, y - .1 * s, .5, 1.05)
        for k, x in enumerate((0, 512)):
            rect(img, x + 90, y - 2.15 * s, x + 220, y - .1 * s, (74, 98, 44))
            rect(img, x + 153, y - 2.15 * s, x + 157, y - .1 * s, (40, 56, 24))
            for q in range(6):
                rect(img, x + 270, y - 2.05 * s + q * 30, x + 440, y - 2.05 * s + q * 30 + 22, (66, 90, 50))
            shade(img, x + 80, y - 2.55 * s, x + 450, y - 1.9 * s, .7, 1)
        rail = y - 1.0 * s
        rect(img, 0, rail, 1024, rail + 12, (190, 196, 198))
        for g in range(6, 1024, 26):
            rect(img, g, rail, g + 9, y - .1 * s, (170, 176, 178))
        for x in (0, 512):
            rect(img, x, y - 3 * s, x + 46, y, (188, 194, 197))
            shade_w = np.linspace(.65, 1, 20, dtype=np.float32)[None, :, None]
            img[int(y - 2.55 * s):int(y - .1 * s), x + 46:x + 66] *= shade_w
        slab(img, y, (176, 182, 185), .18)
    save("facade_school.jpg", img, 88)

    # Mosque: pointed arches with green glazing between white piers.
    img = white.copy() * 1.03
    weather(img, 147, .12)
    for f, y in enumerate((512, 1024)):
        for k, x in enumerate((0, 512)):
            cx, half, spring, foot = x + 256, 118, y - 1.55 * s, y - .5 * s
            def arch(grow):
                h2 = half + grow
                t = np.linspace(0, 1, 24)
                left = [(cx - h2 * (1 - u ** 1.7), spring - (150 + grow) * u ** .62) for u in t]
                right = [(2 * cx - px_, py) for px_, py in left[::-1]]
                return np.int32(np.array([(cx - h2, foot + grow)] + left + right + [(cx + h2, foot + grow)]) * 16)
            cv2.fillPoly(img, [arch(26)], (150, 160, 160), cv2.LINE_AA, 4)
            cv2.fillPoly(img, [arch(16)], (96, 132, 70), cv2.LINE_AA, 4)
            cv2.fillPoly(img, [arch(0)], (44, 56, 34), cv2.LINE_AA, 4)
            for g in np.arange(cx - half + 22, cx + half - 6, 34):
                rect(img, g, spring - 30, g + 5, foot, (146, 160, 150))
            for q in np.arange(spring, foot, 46):
                rect(img, cx - half, q, cx + half, q + 5, (146, 160, 150))
        rect(img, 0, y - 34, 1024, y - 14, (92, 128, 66))
        slab(img, y, (196, 202, 204), .08)
    save("facade_mosque.jpg", img, 88)

    names = [("জামে মসজিদ", (60, 96, 28)), ("প্রাথমিক বিদ্যালয়", (120, 72, 30)), ("উচ্চ বিদ্যালয়", (40, 44, 122)), ("ডিগ্রি কলেজ", (92, 48, 24)),
             ("সুপার মার্কেট", (32, 36, 150)), ("কাঁচাবাজার", (40, 96, 40)), ("আবাসিক ভবন", (70, 74, 78)), ("ভাড়া হবে", (36, 110, 190)),
             ("চার্জিং স্টেশন", (112, 84, 18)), ("জেনারেল হাসপাতাল", (58, 118, 34)), ("জরুরি বিভাগ", (36, 36, 176)), ("অটো চার্জ", (40, 104, 40))]
    sheet = np.zeros((768, 1024, 3), np.float32)
    for i, (name, tone) in enumerate(names):
        cell = np.repeat(np.linspace(1.1, .9, 128, dtype=np.float32)[:, None, None], 512, 1) * np.array(tone, np.float32)
        pil = Image.new("L", (512, 128), 0)
        d = ImageDraw.Draw(pil)
        font = ImageFont.truetype(FONT, 72, layout_engine=ImageFont.Layout.RAQM)
        box = d.textbbox((0, 0), name, font=font)
        while box[2] - box[0] > 440:
            font = ImageFont.truetype(FONT, font.size - 4, layout_engine=ImageFont.Layout.RAQM)
            box = d.textbbox((0, 0), name, font=font)
        d.text(((512 - box[2] - box[0]) / 2, (128 - box[3] - box[1]) / 2), name, font=font, fill=255, stroke_width=2, stroke_fill=255)
        m = (np.asarray(pil, np.float32) / 255)[..., None]
        cell = cell * (1 - m) + np.array([210, 234, 240], np.float32) * m
        for a in ((0, 0, 512, 6), (0, 122, 512, 128), (0, 0, 6, 128), (506, 0, 512, 128)):
            rect(cell, *a, (196, 206, 210))
        sheet[(i // 2) * 128:(i // 2 + 1) * 128, (i % 2) * 512:(i % 2 + 1) * 512] = cell
    save("landmark_signs.jpg", sheet, 90)


TRADES = [("মুদি দোকান", (52, 74, 30), "open"), ("ফার্মেসি", (62, 108, 24), "open"), ("চায়ের দোকান", (36, 52, 142), "open"),
          ("হার্ডওয়্যার", (120, 66, 24), "shut"), ("ফটোকপি", (40, 128, 176), "open"), ("টেইলার্স", (104, 34, 92), "open"),
          ("মোবাইল সার্ভিসিং", (146, 84, 20), "shut"), ("লাইব্রেরি", (44, 44, 128), "open"), ("কনফেকশনারি", (34, 96, 184), "open"),
          ("ইলেকট্রনিক্স", (92, 40, 20), "shut"), (None, None, "gate"), (None, None, "shut")]


def box_px(cell, x0, y0, x1, y1, tone):
    rect(cell, x0, y0, x1, y1, tone)
    rect(cell, x0, y0, x1, y0 + 2, np.array(tone, np.float32) * 1.25)
    rect(cell, x1 - 2, y0, x1, y1, np.array(tone, np.float32) * .6)


def shelf_row(cell, x0, x1, base, r, tones, wide, tall, gap=(1, 4)):
    x = x0
    while x < x1 - wide[1]:
        # Stock is stacked in runs of the same product, as on a real shelf.
        w, h = int(r.integers(*wide)), int(r.integers(*tall))
        tone = np.array(tones[r.integers(len(tones))], np.float32) * r.uniform(.8, 1.1)
        for _ in range(int(r.integers(2, 6))):
            if x + w > x1:
                break
            box_px(cell, x, base - h, x + w, base, tone)
            x += w + 1
        x += int(r.integers(*gap))
    rect(cell, x0 - 4, base, x1 + 4, base + 4, (88, 104, 116))
    shade(cell, x0 - 4, base + 4, x1 + 4, base + 14, .55, 1)


def counter(cell, x0, y0, x1, y1, tone, glazed, r):
    box_px(cell, x0, y0, x1, y1, tone)
    rect(cell, x0 - 5, y0 - 6, x1 + 5, y0, (178, 186, 190))
    if glazed:
        rect(cell, x0 + 6, y0 + 6, x1 - 6, y0 + 56, (62, 66, 62))
        shelf_row(cell, x0 + 12, x1 - 12, y0 + 52, r, [(120, 150, 190), (90, 90, 160), (170, 180, 185)], (8, 16), (8, 22))
        rect(cell, x0 + 6, y0 + 6, x1 - 6, y0 + 56, (170, 176, 172), .16)


def interior(cell, x0, y0, x1, y1, index, r):
    """Each trade gets its own stock and furniture."""
    trade = {0: "grocery", 1: "pharmacy", 2: "tea", 4: "copy", 5: "tailor", 7: "books", 8: "grocery"}[index]
    light = 1.5 if trade in ("pharmacy", "copy") else 1.0
    cell[y0:y1, x0:x1] = np.linspace(40, 66, y1 - y0, dtype=np.float32)[:, None, None] * np.array([.8, .96, 1.06], np.float32) * light
    floor = y1 - 26
    rect(cell, x0, floor, x1, y1, (72, 82, 90))
    muted = [(70, 92, 150), (92, 130, 160), (120, 110, 84), (88, 120, 92), (150, 156, 160), (60, 70, 118)]
    if trade == "grocery":
        for row in range(3):
            shelf_row(cell, x0 + 10, x1 - 10, y0 + 66 + row * 50, r, muted, (10, 20), (22, 38))
        for x in range(x0 + 26, x1 - 20, 46):  # hanging snack strips
            for y in range(y0 + 26, y0 + 26 + 17 * int(r.integers(3, 7)), 17):
                box_px(cell, x, y, x + 13, y + 15, np.array(muted[(x // 46) % 3], np.float32) * 1.15)
        counter(cell, x0 + 20, y1 - 118, x1 - 110, y1 - 4, (96, 112, 128), index == 8, r)
        for x in range(x1 - 100, x1 - 16, 42):  # open sacks
            cv2.ellipse(cell, (x + 18, y1 - 8), (21, 42), 0, 180, 360, (112, 146, 164), -1, cv2.LINE_AA)
            cv2.ellipse(cell, (x + 18, y1 - 44), (16, 7), 0, 0, 360, (150, 190, 206), -1, cv2.LINE_AA)
    elif trade == "pharmacy":
        for row in range(4):
            shelf_row(cell, x0 + 10, x1 - 10, y0 + 52 + row * 40, r, [(196, 200, 200), (186, 176, 160), (170, 188, 176), (150, 160, 196)], (9, 17), (12, 26))
        counter(cell, x0 + 20, y1 - 112, x1 - 60, y1 - 4, (182, 186, 184), True, r)
    elif trade == "tea":
        shelf_row(cell, x0 + 20, x1 - 150, y0 + 78, r, muted[:3], (12, 20), (20, 34))
        counter(cell, x0 + 24, y1 - 120, x0 + 280, y1 - 4, (58, 78, 104), False, r)
        for k in range(5):  # biscuit jars
            x = x0 + 34 + k * 34
            rect(cell, x, y1 - 164, x + 27, y1 - 126, (96, 142, 176))
            rect(cell, x, y1 - 170, x + 27, y1 - 162, (44, 52, 150))
            rect(cell, x + 4, y1 - 160, x + 7, y1 - 130, (200, 214, 220), .7)
        cv2.ellipse(cell, (x0 + 240, y1 - 142), (24, 18), 0, 0, 360, (150, 156, 158), -1, cv2.LINE_AA)
        cv2.line(cell, (x0 + 262, y1 - 146), (x0 + 282, y1 - 162), (150, 156, 158), 6, cv2.LINE_AA)
        rect(cell, x0 + 306, y1 - 58, x1 - 12, y1 - 48, (62, 92, 122))
        for x in (x0 + 316, x1 - 28):
            rect(cell, x, y1 - 48, x + 8, y1 - 4, (46, 70, 94))
    elif trade == "copy":
        for k, w in enumerate((150, 120)):
            x = x0 + 26 + k * 176
            box_px(cell, x, y1 - 142, x + w, y1 - 6, (176, 180, 178))
            rect(cell, x + 8, y1 - 156, x + w - 8, y1 - 142, (74, 76, 76))
            for q in range(3):
                rect(cell, x + 12, y1 - 92 + q * 27, x + w - 12, y1 - 90 + q * 27, (112, 116, 116))
            rect(cell, x + w - 40, y1 - 132, x + w - 12, y1 - 118, (130, 96, 40))
        shelf_row(cell, x0 + 14, x1 - 14, y0 + 62, r, [(200, 206, 206), (188, 196, 200), (150, 120, 80)], (22, 34), (10, 26))
    elif trade == "tailor":
        rect(cell, x0 + 10, y0 + 40, x1 - 10, y0 + 44, (150, 156, 158))
        for k, x in enumerate(range(x0 + 18, x1 - 40, 34)):
            tone = np.array([(120, 96, 70), (74, 70, 128), (164, 168, 170), (84, 112, 84), (96, 130, 170)][int(r.integers(5))], np.float32)
            drop = int(r.integers(84, 128))
            pts = np.array([[x + 13, y0 + 46], [x + 30, y0 + 60], [x + 28, y0 + 46 + drop], [x, y0 + 46 + drop], [x - 3, y0 + 60]])
            cv2.fillPoly(cell, [pts], tuple(float(v) for v in tone), cv2.LINE_AA)
            rect(cell, x + 12, y0 + 60, x + 14, y0 + 44 + drop, tone * .65)
        counter(cell, x0 + 60, y1 - 92, x1 - 130, y1 - 4, (70, 98, 128), False, r)
        rect(cell, x0 + 150, y1 - 124, x0 + 214, y1 - 98, (40, 42, 44))
        rect(cell, x0 + 196, y1 - 150, x0 + 214, y1 - 120, (40, 42, 44))
    else:
        for row in range(4):
            shelf_row(cell, x0 + 10, x1 - 10, y0 + 56 + row * 44, r, muted, (4, 9), (26, 35), (0, 2))
        counter(cell, x0 + 30, y1 - 88, x1 - 90, y1 - 4, (80, 104, 132), False, r)


def shops(src, plaster):
    # 4 x 3 atlas; every cell is a 3.5 m wide, 3.0 m high ground-floor bay. Trades are generic, never named businesses.
    W, H = 512, 440
    sheet = np.zeros((H * 3, W * 4, 3), np.float32)
    metal = cv2.imread(str(src / "shop_shutter.jpg")).astype(np.float32)
    metal = np.repeat(metal.mean(2, keepdims=True), 3, 2) * np.array([1.12, 1.1, 1.04])
    s = W / 3.5
    for i, (name, color, kind) in enumerate(TRADES):
        r = np.random.default_rng(200 + i)
        cell = cv2.resize(plaster[:880, :1024], (W, H), interpolation=cv2.INTER_AREA) * 1.08
        top = int(.78 * s) if name else int(.45 * s)
        x0, x1, y0, y1 = int(.2 * s), W - int(.2 * s), top, H - int(.16 * s)
        if kind == "open":
            interior(cell, x0, y0, x1, y1, i, r)
            shade(cell, x0, y0, x1, y0 + 60, .35, 1)
            roll = cv2.resize(metal[:120], (x1 - x0, 20)) * .8
            cell[y0:y0 + 20, x0:x1] = roll
        elif kind == "shut":
            door = cv2.resize(metal, (x1 - x0, y1 - y0), interpolation=cv2.INTER_AREA)
            tone = [np.array([.98, .92, .8]), np.array([.86, .95, .84]), np.array([1, 1, 1]), np.array([.8, .88, 1.0])][i % 4]
            cell[y0:y1, x0:x1] = door * tone
            shade(cell, x0, y0, x1, y0 + 34, .45, 1)
            shade(cell, x0, y1 - 90, x1, y1, 1, .7)
            for x in (x0 + 36, x1 - 56):
                rect(cell, x, y1 - 26, x + 20, y1 - 12, (44, 48, 50))
        else:
            rect(cell, x0, y0, x1, y1, (30, 32, 34))
            for x in range(x0 + 6, x1, 17):
                rect(cell, x, y0, x + 6, y1, (64, 92, 52))
                rect(cell, x, y0, x + 2, y1, (96, 126, 84))
            for y in (y0 + 6, (y0 + y1) // 2, y1 - 14):
                rect(cell, x0, y, x1, y + 9, (58, 84, 48))
        for x in (x0 - 8, x1):
            rect(cell, x, y0, x + 8, y1, (120, 126, 130))
        rect(cell, 0, y1, W, H, (126, 134, 138), .8)
        if name:
            h = top - 12
            board = np.repeat(np.linspace(1.12, .88, h, dtype=np.float32)[:, None, None], W, 1) * np.array(color, np.float32)
            cell[4:4 + h] = board
            pil = Image.new("L", (W, h), 0)
            d = ImageDraw.Draw(pil)
            size = 74
            while True:
                font = ImageFont.truetype(FONT, size, layout_engine=ImageFont.Layout.RAQM)
                box = d.textbbox((0, 0), name, font=font)
                if box[2] - box[0] < W - 70 and box[3] - box[1] < h - 20:
                    break
                size -= 2
            d.text(((W - box[2] - box[0]) / 2, (h - box[3] - box[1]) / 2), name, font=font, fill=255, stroke_width=2, stroke_fill=255)
            m = (np.asarray(pil, np.float32) / 255)[..., None]
            cell[4:4 + h] = cell[4:4 + h] * (1 - m) + np.array([205, 232, 240], np.float32) * m
            for y in (4, h):
                rect(cell, 0, y, W, y + 4, (190, 200, 204))
            cell *= (.93 + .1 * cv2.resize(tileable_noise(512, 64, 300 + i), (W, H)))[..., None]
        cy, cx = i // 4, i % 4
        sheet[cy * H:(cy + 1) * H, cx * W:(cx + 1) * W] = cell
    save("shop_bays.jpg", cv2.resize(sheet, (2048, 1024), interpolation=cv2.INTER_AREA), 88)


def hospital(plaster):
    grain = plaster - cv2.GaussianBlur(plaster, (0, 0), 40)
    img = np.array([204, 214, 210], np.float32) + grain * .9
    weather(img, 171, .14)
    s = PX
    for f, y in enumerate((512, 1024)):
        for k, x in enumerate((0, 512)):
            x0, x1 = x + .35 * s, x + 2.65 * s
            y0, y1 = y - 2.35 * s, y - .85 * s
            rect(img, x0 - 10, y0 - 10, x1 + 10, y1 + 10, (176, 184, 184))
            glass(img, x0, y0, x1, y1, 180 + 2 * f + k, [(200, 206, 196), (196, 204, 188), None, (204, 208, 200)][2 * f + k])
            img[int(y0):int(y1), int(x0):int(x1)] *= np.array([1.25, 1.2, 1.05], np.float32)
            for q in range(1, 4):
                rect(img, x0 + (x1 - x0) * q / 4 - 3, y0, x0 + (x1 - x0) * q / 4 + 3, y1, (178, 186, 186))
            shade(img, x0, y0, x1, y0 + 44, .45, 1)
        rect(img, 0, y - .62 * s, 1024, y - .34 * s, (126, 142, 70))
        slab(img, y, (184, 192, 190), .1)
    save("facade_hospital.jpg", img, 88)


def litter():
    """Street litter on alpha: crushed packets, paper, polythene, cups and leaves, four 1 m patches."""
    S = 1024
    rgb = np.full((S, S, 3), (92, 104, 112), np.uint8)
    a = np.zeros((S, S), np.uint8)
    r = np.random.default_rng(8)
    tones = [(206, 212, 214), (190, 196, 200), (150, 170, 184), (60, 60, 150), (150, 90, 40), (60, 120, 70), (50, 140, 190), (70, 84, 98), (40, 48, 54)]
    for qy in range(2):
        for qx in range(2):
            for _ in range(20 + 16 * (qx + 2 * qy)):
                cx, cy = (qx + r.uniform(.12, .88)) * S / 2, (qy + r.uniform(.12, .88)) * S / 2
                size = r.uniform(9, 34)
                n = int(r.integers(5, 10))
                ang = np.sort(r.uniform(0, 2 * np.pi, n))
                stretch = r.uniform(.45, 1)
                spin = r.uniform(0, np.pi)
                rad = size * r.uniform(.55, 1.05, n)
                pts = np.stack([np.cos(ang) * rad, np.sin(ang) * rad * stretch], 1) @ np.array([[np.cos(spin), np.sin(spin)], [-np.sin(spin), np.cos(spin)]]) + [cx, cy]
                tone = np.array(tones[int(r.integers(len(tones)))]) * r.uniform(.75, 1.05)
                cv2.fillPoly(rgb, [np.int32((pts + 3) * 16)], (44, 48, 50), cv2.LINE_AA, 4)
                cv2.fillPoly(a, [np.int32((pts + 3) * 16)], 255, cv2.LINE_AA, 4)
                cv2.fillPoly(rgb, [np.int32(pts * 16)], tuple(float(v) for v in tone), cv2.LINE_AA, 4)
                cv2.fillPoly(a, [np.int32(pts * 16)], 255, cv2.LINE_AA, 4)
                for _c in range(3):  # creases
                    i, j = r.integers(0, n, 2)
                    cv2.line(rgb, tuple(int(v) for v in pts[i]), tuple(int(v) for v in (pts[j] + [cx, cy]) / 2), tuple(float(v) * float(r.choice([.72, 1.18])) for v in tone), 1, cv2.LINE_AA)
    # Sun-bleached and dusty: only traces of the print colours survive.
    worn = rgb.astype(np.float32)
    worn = worn * .42 + worn.mean(2, keepdims=True) * .3 + np.array([104, 122, 134], np.float32) * .28
    out = cv2.resize(np.dstack([worn.astype(np.uint8), a]), (512, 512), interpolation=cv2.INTER_AREA)
    cv2.imwrite(str(OUT / "litter.png"), out)
    # Opaque tangle for heaps, from the same pieces.
    heap = np.full((512, 512, 3), (70, 82, 90), np.float32)
    for k in range(9):
        patch = np.roll(out, (int(r.integers(512)), int(r.integers(512))), (0, 1))
        patch = np.rot90(patch, k % 4)
        m = patch[..., 3:].astype(np.float32) / 255
        heap = heap * .93 * (1 - m) + patch[..., :3] * m
    save("litter_heap.jpg", heap, 86)


def bus_boards():
    """Hand-painted looking route boards for local buses: areas only, no real operators."""
    routes = [("মিরপুর - ফার্মগেট - মতিঝিল", (30, 60, 190)), ("উত্তরা - মহাখালী - গুলিস্তান", (150, 70, 24)),
              ("মোহাম্মদপুর - শাহবাগ - সায়েদাবাদ", (44, 110, 40)), ("গাবতলী - নীলক্ষেত - যাত্রাবাড়ী", (36, 130, 200))]
    sheet = np.zeros((512, 1024, 3), np.float32)
    for i, (text, tone) in enumerate(routes):
        cell = np.full((128, 1024, 3), tone, np.float32)
        pil = Image.new("L", (1024, 128), 0)
        d = ImageDraw.Draw(pil)
        size = 78
        while True:
            font = ImageFont.truetype(FONT, size, layout_engine=ImageFont.Layout.RAQM)
            box = d.textbbox((0, 0), text, font=font)
            if box[2] - box[0] < 960:
                break
            size -= 3
        d.text(((1024 - box[2] - box[0]) / 2, (128 - box[3] - box[1]) / 2), text, font=font, fill=255, stroke_width=2, stroke_fill=255)
        m = (np.asarray(pil, np.float32) / 255)[..., None]
        cell = cell * (1 - m) + np.array([200, 232, 240], np.float32) * m
        rub = cv2.resize(tileable_noise(512, 16, 400 + i), (1024, 1024))[:128]
        keep = np.clip((rub - .16) * 6, .35, 1)[..., None]
        cell = cell * keep + np.array([110, 122, 130], np.float32) * (1 - keep)
        for e in ((0, 0, 1024, 5), (0, 123, 1024, 128)):
            rect(cell, *e, (190, 200, 206))
        sheet[i * 128:(i + 1) * 128] = cell
    save("bus_boards.jpg", sheet, 90)


def leaves():
    # A leafy spray on alpha; lit colour comes from the per-card vertex tint.
    S = 1024
    rgb = np.full((S, S, 3), (40, 74, 58), np.uint8)
    a = np.zeros((S, S), np.uint8)
    r = np.random.default_rng(5)
    for k in range(1250):
        ang = r.random() * 2 * np.pi
        rad = S * .43 * r.random() ** .62
        cx, cy = S / 2 + np.cos(ang) * rad, S / 2 + np.sin(ang) * rad
        t = ang + r.normal(0, .7)
        length, wide = r.uniform(34, 58), r.uniform(10, 17)
        u = np.linspace(0, 1, 9)
        half = np.sin(np.pi * u ** .8) * wide
        ax, nx = np.array([np.cos(t), np.sin(t)]), np.array([-np.sin(t), np.cos(t)])
        c0 = np.array([cx, cy])
        up = [c0 + ax * length * p + nx * w for p, w in zip(u, half)]
        dn = [c0 + ax * length * p - nx * w for p, w in zip(u, half)][::-1]
        g = .55 + .45 * k / 1250 + r.normal(0, .07)
        col = tuple(int(np.clip(v * g, 0, 255)) for v in (74 + r.integers(-8, 8), 148 + r.integers(-12, 12), 118 + r.integers(-22, 18)))
        for pts, f in ((up + dn, 1.0), (up + [c0 + ax * length, c0], 1.14)):
            poly = np.int32(np.array(pts) * 16)
            cv2.fillPoly(rgb, [poly], tuple(min(255, int(v * f)) for v in col), cv2.LINE_AA, 4)
            cv2.fillPoly(a, [poly], 255, cv2.LINE_AA, 4)
    out = cv2.resize(np.dstack([rgb, a]), (512, 512), interpolation=cv2.INTER_AREA)
    cv2.imwrite(str(OUT / "leaves.png"), out)


def relief_maps():
    """R: recess depth (1 = 0.9 m), G: glazing, B: rooms that light up at night. Same layout as the facades."""
    s = PX
    def sheet(draw, name, size=512):
        m = np.zeros((1024, 1024, 3), np.float32)
        draw(m)
        small = cv2.resize(m, (size, size), interpolation=cv2.INTER_AREA)
        cv2.imwrite(str(OUT / f"{name}_relief.png"), np.clip(small[..., ::-1] * 255, 0, 255).astype(np.uint8))
    def fill(m, x0, y0, x1, y1, deep, glass_, lit):
        m[max(0, int(y0)):int(y1), max(0, int(x0)):int(x1)] = (deep, glass_, lit)
    def pane(m, cx, floor_y, width=1.55, sill=.9, height=1.35):
        x0, x1, y0, y1 = cx - width / 2 * s, cx + width / 2 * s, floor_y - (sill + height) * s, floor_y - sill * s
        fill(m, x0, y0, x1, y1, .24, 1, 1)
        for x in (x0, (x0 + x1) / 2 - 3, x1 - 6):
            fill(m, x, y0, x + 6, y1, .18, 0, .3)
    def plaster_(m):
        for f, y in enumerate((512, 1024)):
            pane(m, 256, y); pane(m, 768, y, 1.3 if f else 1.55)
    def brick_(m):
        for y in (512, 1024):
            m[y - 512:y - 46] = (.07, 0, 0)
            for x in (0, 512):
                m[y - 512:y, x:x + 44] = 0
            pane(m, 278, y - 10, 1.45); pane(m, 790, y - 10, 1.45)
    def office_(m):
        for y in (512, 1024):
            fill(m, 0, y - 2.35 * s, 1024, y - .85 * s, .2, 1, 1)
            for k in range(8):
                fill(m, k * 128, y - 2.35 * s, k * 128 + 6, y - .85 * s, .1, 0, 0)
    def apartment_(m):
        for y in (512, 1024):
            for x in (0, 512):
                fill(m, x + .18 * s, y - 2.62 * s, x + 1.62 * s, y - 1.05 * s, 1, 0, .8)
                fill(m, x + .18 * s + 130, y - 2.2 * s, x + 1.62 * s - 16, y - 1.05 * s, 1, .7, 1)
                pane(m, x + 2.32 * s, y, 1.05, .95, 1.3)
    def school_(m):
        for y in (512, 1024):
            for x in (0, 512):
                fill(m, x + 46, y - 2.55 * s, x + 512, y - 1.0 * s, 1, 0, .5)
    def hospital_(m):
        for y in (512, 1024):
            for x in (0, 512):
                fill(m, x + .35 * s, y - 2.35 * s, x + 2.65 * s, y - .85 * s, .2, 1, 1)
    def mosque_(m):
        for y in (512, 1024):
            for x in (0, 512):
                cx, spring, foot = x + 256, y - 1.55 * s, y - .5 * s
                t = np.linspace(0, 1, 24)
                left = [(cx - 118 * (1 - u ** 1.7), spring - 150 * u ** .62) for u in t]
                pts = [(cx - 118, foot)] + left + [(2 * cx - a, b) for a, b in left[::-1]] + [(cx + 118, foot)]
                cv2.fillPoly(m, [np.int32(pts)], (.35, .6, 1.0))
    for draw, name in ((plaster_, "facade_plaster"), (brick_, "facade_brick"), (office_, "facade_office"), (apartment_, "facade_apartment"),
                       (school_, "facade_school"), (hospital_, "facade_hospital"), (mosque_, "facade_mosque")):
        sheet(draw, name)
    # Shop atlas: open bays are rooms, signboards glow after dark, shutters stay flat.
    W, H = 512, 440
    m = np.zeros((H * 3, W * 4, 3), np.float32)
    k = W / 3.5
    for i, (name, _color, kind) in enumerate(TRADES):
        cy, cx = i // 4 * H, i % 4 * W
        top = int(.78 * k)
        if kind == "open":
            m[cy + top + 20:cy + H - int(.16 * k), cx + int(.2 * k):cx + W - int(.2 * k)] = (.6, 0, 1)
        elif kind == "shut":
            m[cy + (top if name else int(.45 * k)):cy + H - int(.16 * k), cx + int(.2 * k):cx + W - int(.2 * k)] = (.12, 0, 0)
        if name:
            m[cy + 4:cy + top - 8, cx:cx + W] = (0, 0, .8)
    cv2.imwrite(str(OUT / "shop_bays_relief.png"), np.clip(cv2.resize(m, (1024, 512), interpolation=cv2.INTER_AREA)[..., ::-1] * 255, 0, 255).astype(np.uint8))
    # Balcony railing on alpha: 1 m of turned steel bars, one ring per bay.
    r = np.zeros((256, 256, 4), np.uint8)
    steel, lit = (58, 62, 66, 255), (120, 126, 130, 255)
    for y0, y1 in ((6, 22), (226, 240)):
        r[y0:y1] = steel; r[y0:y0 + 4] = lit
    for x in range(8, 256, 32):
        r[14:236, x:x + 8] = steel; r[14:236, x:x + 3] = lit
        c = (x + 20, 74)
        cv2.circle(r, c, 11, steel, 5, cv2.LINE_AA)
    cv2.imwrite(str(OUT / "balcony_rail.png"), r)


if __name__ == "__main__":
    source = Path(sys.argv[1])
    road(source)
    plaster = facades(source)
    kerb(plaster)
    shops(source, plaster)
    landmarks(plaster)
    hospital(plaster)
    litter()
    bus_boards()
    leaves()
