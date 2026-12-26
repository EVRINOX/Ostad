#!/usr/bin/env python3
"""Recolour the credited pedestrian textures for the seated riders (complexion, faded cotton shirt)."""
from pathlib import Path
import colorsys
import numpy as np
from PIL import Image
ROOT = Path(__file__).resolve().parent.parent
SRC, OUT = ROOT / 'assets/people', ROOT / 'assets/traffic/riders'


def recolour(who, number, out, cloth=None):
    a = np.asarray(Image.open(SRC / f'{who}_Material_{number}_baseColor.jpg').convert('RGB').resize((512, 512), Image.LANCZOS), float) / 255
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    sat = (a.max(2) - a.min(2)) / np.maximum(a.max(2), 1e-3)
    skin = np.clip((sat - .22) * 7, 0, 1) * np.clip((r - b) * 9, 0, 1) * np.clip((r - .22) * 6, 0, 1)
    tan = a ** 1.12 * np.array([.70, .60, .54])
    result = a * (1 - skin[..., None]) + tan * skin[..., None]
    if cloth:
        grey = np.clip(1 - sat * 5, 0, 1) * np.clip((a.mean(2) - .27) * 9, 0, 1)
        dyed = a.mean(2)[..., None] * np.array(cloth) * 1.35
        result = result * (1 - grey[..., None]) + dyed * grey[..., None]
    Image.fromarray((result.clip(0, 1) * 255).astype('uint8')).save(OUT / out, quality=88)


recolour('walker_01', 2, 'puller.jpg', (.40, .58, .66))
recolour('walker_01', 2, 'fare_01.jpg', (.86, .90, .95))
recolour('walker_07', 8, 'fare_07.jpg')
recolour('walker_04', 4, 'biker_04.jpg', (.45, .55, .75))


def woven(name, base, bands, size=512, seed=1):
    """Yarn-dyed checks: the same stripes run in warp and weft and mix where they cross."""
    r = np.random.default_rng(seed)
    x = np.arange(size) / size
    strip = np.tile(np.array(base, float), (size, 1))
    for start, width, tone in bands:
        strip[(x >= start) & (x < start + width)] = tone
    # Uneven dye along each yarn, then an over-under weave two pixels wide.
    warp = strip[None] * r.uniform(.9, 1.06, (1, size, 1))
    weft = strip[:, None] * r.uniform(.9, 1.06, (size, 1, 1))
    over = ((np.arange(size)[:, None] // 2 + np.arange(size)[None] // 2) % 2)[..., None]
    cloth = np.where(over, warp * .72 + weft * .28, weft * .72 + warp * .28)
    soft = np.asarray(Image.fromarray((r.random((16, 16)) * 255).astype('uint8')).resize((size, size), Image.BICUBIC), float)[..., None] / 255
    cloth = cloth * (.9 + .14 * soft)
    grey = cloth.mean(2, keepdims=True)
    return cloth * .86 + grey * .14 + .02


def lungi(name, base, bands, seed):
    Image.fromarray((woven(name, base, bands, seed=seed).clip(0, 1) * 255).astype('uint8')).save(OUT / name, quality=92)


def gamcha():
    # Red check with a broad striped end and a knotted fringe on alpha; v runs along the cloth.
    red, white, green, yellow = (.66, .10, .11), (.88, .85, .78), (.12, .36, .22), (.86, .66, .20)
    body = woven('gamcha', red, [(k / 8 + .02, .035, white) for k in range(8)] + [(k / 8 + .085, .010, green) for k in range(8)], seed=5)
    tall = np.concatenate([body, body, body, body])[:, :, :]
    out = np.asarray(Image.fromarray((tall.clip(0, 1) * 255).astype('uint8')).resize((256, 1024), Image.LANCZOS), float) / 255
    r = np.random.default_rng(3)
    alpha = np.ones((1024, 256))
    for end in (0, 1):
        for row, tone in ((34, yellow), (44, green), (54, green), (66, white), (78, white), (90, yellow)):
            a, b = (row, row + 8) if end == 0 else (1024 - row - 8, 1024 - row)
            out[a:b] = out[a:b] * .25 + np.array(tone) * .75
        for x in range(0, 256, 8):
            length = int(r.uniform(16, 28))
            rows = slice(0, 28) if end == 0 else slice(996, 1024)
            alpha[rows, x + 4:x + 8] = 0
            if end == 0:
                alpha[0:28 - length, x:x + 4] = 0
            else:
                alpha[996 + length:1024, x:x + 4] = 0
    Image.fromarray((np.dstack([out, alpha]).clip(0, 1) * 255).astype('uint8')).save(OUT / 'gamcha.png')


lungi('lungi_blue.jpg', (.14, .22, .42), [(.00, .10, (.10, .15, .30)), (.16, .015, (.86, .86, .82)), (.20, .015, (.86, .86, .82)), (.34, .16, (.20, .34, .52)), (.56, .01, (.72, .20, .18)), (.66, .10, (.10, .15, .30)), (.82, .015, (.86, .86, .82)), (.90, .01, (.72, .20, .18))], 11)
lungi('lungi_green.jpg', (.16, .34, .26), [(.00, .12, (.09, .20, .17)), (.18, .012, (.88, .80, .42)), (.24, .10, (.30, .46, .34)), (.40, .012, (.86, .86, .82)), (.50, .12, (.09, .20, .17)), (.68, .012, (.88, .80, .42)), (.76, .10, (.30, .46, .34)), (.92, .012, (.86, .86, .82))], 12)
lungi('lungi_maroon.jpg', (.40, .12, .16), [(.00, .10, (.22, .07, .12)), (.15, .02, (.84, .78, .70)), (.30, .14, (.52, .24, .22)), (.50, .012, (.16, .20, .40)), (.54, .012, (.16, .20, .40)), (.64, .10, (.22, .07, .12)), (.80, .02, (.84, .78, .70)), (.90, .012, (.16, .20, .40))], 13)
gamcha()
# Neutral cotton shirt: the game tints it per rider.
recolour('walker_01', 2, 'puller.jpg', (.92, .90, .86))
skin = np.asarray(Image.open(OUT / 'biker_04.jpg').convert('RGB'), float)
region = skin[300:500, 40:190].reshape(-1, 3)
warm = region[(region[:, 0] > region[:, 2] * 1.35) & (region[:, 0] > 90)]
print('complexion', np.median(warm, 0))
