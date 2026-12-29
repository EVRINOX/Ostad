#!/usr/bin/env python3
"""Draw the lane textures: poured concrete, drain slabs, wall posters. python3 tools/build_lane_art.py

Everything here is drawn from noise and the bundled fonts. The posters are invented; no real
person, number or business appears on them."""
import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from build_street_materials import FONT, OUT, rect, save, tileable_noise


def fbm(size, seed, cells=(128, 64, 32, 8, 2)):
    total = sum(tileable_noise(size, c, seed + i) * w for i, (c, w) in enumerate(zip(cells, (.3, .25, .2, .13, .12))))
    return (total - total.mean()) / total.std()


def concrete():
    # 4 m square: two poured bays with a tar joint, broom marks, worn aggregate, cracks and a patch.
    S = 1024
    n, fine, broad = fbm(S, 3), fbm(S, 40, (16, 8, 4, 4, 2)), fbm(S, 80, (256, 256, 128, 64, 32))
    img = np.repeat((138 + broad * 9 + n * 7 + fine * 6)[..., None], 3, 2) * np.array([.94, .985, 1.02])
    r = np.random.default_rng(8)
    broom = np.pad(r.normal(0, 1, (S, S)).astype(np.float32), 90, mode="wrap")
    broom = cv2.GaussianBlur(broom, (0, 0), sigmaX=22, sigmaY=.8)[90:-90, 90:-90]
    img += (broom / broom.std() * 3)[..., None]
    grit = r.random((S, S)) * np.clip(broad + .4, 0, 1.4)
    img[grit > 1.18] += 26
    img[(grit > 1.02) & (grit < 1.05)] -= 38
    layer = np.zeros((S, S), np.float32)
    for k in range(6):
        p = np.array([r.uniform(0, S), r.uniform(0, S)])
        way = r.uniform(0, 6.28)
        for i in range(60):
            way += r.normal(0, .2)
            q = p + np.array([np.cos(way), np.sin(way)]) * r.uniform(7, 16)
            for dx in (-S, 0, S):
                for dy in (-S, 0, S):
                    a, b = p + (dx, dy), q + (dx, dy)
                    cv2.line(layer, tuple(int(v) for v in a), tuple(int(v) for v in b), float(r.uniform(.4, .9)), 2, cv2.LINE_AA)
            p = q
    img *= 1 - .55 * cv2.GaussianBlur(layer, (0, 0), .8)[..., None]
    rect(img, 610, 250, 850, 470, (140, 146, 149), .35)
    for y in (0, 512):
        rect(img, 0, y, S, y + 7, (46, 48, 50), .75)
    rect(img, 0, 0, 6, S, (52, 54, 56), .6)
    save("lane_concrete.jpg", cv2.resize(img.astype(np.float32), (512, 512), interpolation=cv2.INTER_AREA), 90)


def drain():
    # 2 m of a covered drain, 0.6 m wide: four cast slabs, lifting slots, one cracked, black gaps.
    W, H = 1024, 306
    n = fbm(1024, 21)[:H]
    img = np.repeat((118 + n * 9)[..., None], 3, 2) * np.array([.93, .98, 1.0])
    r = np.random.default_rng(4)
    for i in range(4):
        x = i * 256
        rect(img, x + 9, 18, x + 247, H - 18, (255, 255, 255), .05 + .07 * r.random())
        rect(img, x + 9, 18, x + 247, 24, (210, 212, 214), .25)
        for y in (100, 190):
            rect(img, x + 108, y, x + 150, y + 13, (24, 25, 26), .92)
        rect(img, x - 5, 0, x + 8, H, (20, 21, 22), .9)
    rect(img, W - 5, 0, W, H, (20, 21, 22), .9)
    cv2.line(img, (556, 18), (596, 130), (40, 41, 42), 4, cv2.LINE_AA)
    cv2.line(img, (596, 130), (578, 288), (40, 41, 42), 4, cv2.LINE_AA)
    rect(img, 0, 0, W, 14, (34, 37, 38), .8)
    rect(img, 0, H - 14, W, H, (52, 56, 58), .7)
    save("drain.jpg", cv2.resize(img.astype(np.float32), (512, 128), interpolation=cv2.INTER_AREA), 90)


def posters():
    # 4 x 2 cells of 256 px, each 1 m of wall.
    sheet = Image.new("RGB", (1024, 512), (214, 210, 200))
    d = ImageDraw.Draw(sheet)
    def text(cx, cy, words, size, tone, wide=200, stroke=0):
        while True:
            f = ImageFont.truetype(FONT, size, layout_engine=ImageFont.Layout.RAQM)
            b = d.textbbox((0, 0), words, font=f, stroke_width=stroke)
            if b[2] - b[0] <= wide:
                break
            size -= 2
        d.text((cx - (b[0] + b[2]) / 2, cy - (b[1] + b[3]) / 2), words, font=f, fill=tone, stroke_width=stroke, stroke_fill=tone)
    def cell(i, back, edge=None):
        x, y = (i % 4) * 256, (i // 4) * 256
        d.rectangle((x, y, x + 255, y + 255), fill=back)
        if edge:
            d.rectangle((x + 8, y + 8, x + 247, y + 247), outline=edge, width=6)
        return x + 128, y
    x, y = cell(0, (240, 238, 228), (30, 32, 36))
    text(x, y + 62, "টু-লেট", 78, (184, 26, 26), 210, 2); text(x, y + 132, "ফ্যামিলি বাসা", 40, (24, 26, 30)); text(x, y + 178, "২ বেড, ২ বাথ", 32, (24, 26, 30)); text(x, y + 220, "ভেতরে যোগাযোগ", 28, (24, 26, 30))
    x, y = cell(1, (252, 214, 44))
    d.rectangle((x - 128, y, x + 127, y + 84), fill=(28, 60, 150)); text(x, y + 42, "কোচিং", 62, (255, 255, 255), 200, 2)
    text(x, y + 122, "৬ষ্ঠ - ১০ম শ্রেণি", 36, (150, 20, 24), 220, 1); text(x, y + 168, "গণিত, ইংরেজি", 36, (24, 26, 30), 220); text(x, y + 216, "ভর্তি চলছে", 40, (150, 20, 24), 220, 1)
    x, y = cell(2, (247, 247, 243))
    text(x, y + 48, "পড়াতে চাই", 52, (16, 18, 22), 220, 1); text(x, y + 104, "বাসায় গিয়ে যত্ন সহকারে", 30, (30, 32, 36), 226)
    for k in range(9):
        d.line((x - 128 + k * 32, y + 156, x - 128 + k * 32, y + 255), fill=(150, 150, 146), width=2)
    d.line((x - 128, y + 156, x + 127, y + 156), fill=(150, 150, 146), width=2)
    x, y = cell(3, (30, 112, 70))
    text(x, y + 58, "সাবলেট", 64, (255, 236, 120), 210, 2); text(x, y + 122, "ছাত্র / চাকরিজীবী", 34, (255, 255, 255), 220); text(x, y + 200, "আজই দেখুন", 42, (255, 255, 255), 220, 1)
    x, y = cell(4, (206, 200, 186))
    text(x, y + 88, "এখানে পোস্টার", 42, (160, 28, 30), 230, 1); text(x, y + 156, "লাগানো নিষেধ", 42, (160, 28, 30), 230, 1)
    x, y = cell(5, (236, 232, 222))
    d.rectangle((x - 128, y, x + 127, y + 52), fill=(176, 30, 40)); text(x, y + 26, "নাট্য উৎসব", 36, (255, 255, 255), 220, 1)
    d.ellipse((x - 74, y + 70, x + 74, y + 218), fill=(238, 150, 30)); d.pieslice((x - 74, y + 70, x + 74, y + 218), 90, 270, fill=(44, 54, 116))
    text(x, y + 236, "সন্ধ্যা ৭টা", 26, (24, 26, 30), 220)
    x, y = cell(6, (196, 198, 194))
    for k in range(6):  # electricity meters on a board
        cx, cy = x - 78 + (k % 3) * 78, y + 72 + (k // 3) * 108
        d.rounded_rectangle((cx - 30, cy - 42, cx + 30, cy + 42), 6, fill=(88, 92, 94), outline=(40, 42, 44), width=3)
        d.rectangle((cx - 20, cy - 32, cx + 20, cy - 4), fill=(220, 224, 214)); d.rectangle((cx - 15, cy - 24, cx + 15, cy - 14), fill=(30, 32, 34))
        d.line((cx, cy + 42, cx, cy + 66), fill=(24, 24, 26), width=5)
    x, y = cell(7, (244, 240, 230))
    d.rectangle((x - 128, y + 170, x + 127, y + 255), fill=(26, 96, 150)); text(x, y + 60, "মেস", 74, (26, 96, 150), 210, 2); text(x, y + 128, "সিট খালি আছে", 40, (24, 26, 30), 220); text(x, y + 212, "নিরিবিলি পরিবেশ", 34, (255, 255, 255), 220)
    img = np.asarray(sheet, np.float32)[..., ::-1].copy()
    # Sun, rain and torn corners.
    n = np.concatenate([fbm(512, 61), fbm(512, 91)], 1)
    img = img * (.90 + .06 * n[..., None]) + 10
    torn = np.concatenate([fbm(512, 11, (64, 32, 16, 8, 4)), fbm(512, 15, (64, 32, 16, 8, 4))], 1) > 1.75
    for i in (0, 1, 2, 3, 5, 7):
        cx, cy = (i % 4) * 256, (i // 4) * 256
        part = torn[cy:cy + 256, cx:cx + 256]
        img[cy:cy + 256, cx:cx + 256][part] = (176, 184, 188)
    save("posters.jpg", img, 90)


if __name__ == "__main__":
    concrete(); drain(); posters()
