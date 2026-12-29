#!/usr/bin/env python3
"""What polished paint and glass mirror: python3 tools/build_reflections.py ELEVATION.png

ELEVATION.png is an orthographic picture of one side of a street in this game, 96 m by 24 m, magenta where the sky is.
Writes street_day.png (colour, and in alpha where the buildings are), street_night.png (lit windows and shops alone)
and clouds.png, all our own work.
"""
import sys
from pathlib import Path
import cv2
import numpy as np
from scipy import ndimage

OUT = Path(__file__).resolve().parent.parent / "assets/traffic"


def main(path):
    a = cv2.imread(path)[:, :, ::-1].astype(np.float32) / 255
    sky = (a[..., 0] > .55) & (a[..., 2] > .55) & (a[..., 1] < .35)
    sky = ndimage.binary_dilation(sky, iterations=2)
    # Bleed the buildings into the sky so that no magenta reaches the small mip levels.
    near = ndimage.distance_transform_edt(sky, return_distances=False, return_indices=True)
    a = a[tuple(near)]
    mask = (~sky).astype(np.float32)
    mask[:6] = 0
    # Reflections carry more contrast than the flatly lit elevation.
    a = np.clip((a - .5) * 1.18 + .44, .02, 1)
    size = (2048, 512)
    day = cv2.resize(a, size, interpolation=cv2.INTER_AREA)
    alpha = cv2.resize(mask, size, interpolation=cv2.INTER_AREA)
    # The shader runs it back and forth, so the ends meet.
    out = np.dstack([day[..., ::-1], alpha])
    cv2.imwrite(str(OUT / "street_day.png"), (out * 255).round().astype(np.uint8))

    # Night: some of the dark panes of the upper floors, and the shops below.
    grey = a.mean(2)
    pane = (grey < ndimage.uniform_filter(grey, 61) - .10) & ~sky
    pane = ndimage.binary_closing(ndimage.binary_opening(pane, np.ones((5, 5))), np.ones((5, 5)))
    label, n = ndimage.label(pane)
    r = np.random.default_rng(4)
    lit = np.zeros_like(a)
    h, w = grey.shape
    for i, box in enumerate(ndimage.find_objects(label)):
        dy, dx = box[0].stop - box[0].start, box[1].stop - box[1].start
        if not (14 < dy < 90 and 10 < dx < 110) or box[0].stop > h * .84 or r.random() > .42:
            continue
        tone = np.array([(1, .74, .40), (1, .86, .62), (.78, .90, 1)][r.integers(3)]) * r.uniform(.45, 1)
        if (label[box] == i + 1).mean() > .45:
            lit[box] = tone
    x = 0
    while x < w:
        wide = int(r.uniform(120, 260))
        if r.random() < .6:
            y0, y1 = int(h * .875), int(h * .985)
            lit[y0:y1, x + 8:x + wide - 8] = np.array([(1, .82, .55), (.90, .96, 1), (1, .70, .42)][r.integers(3)]) * r.uniform(.6, 1)
        x += wide
    # Street lamps.
    for k in range(5):
        cv2.circle(lit, (int(w * (k + .5) / 5), int(h * .70)), 9, (1, .90, .70), -1)
    glow = cv2.GaussianBlur(lit, (0, 0), 14)
    night = np.clip(lit * .9 + glow * .5, 0, 1)
    cv2.imwrite(str(OUT / "street_night.png"), (cv2.resize(night, (1024, 256), interpolation=cv2.INTER_AREA)[..., ::-1] * 255).astype(np.uint8))

    # Clouds, tileable.
    n = 512
    f = np.zeros((n, n))
    ky, kx = np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n, indexing="ij")
    k = np.hypot(kx, ky)
    k[0, 0] = 1
    f = np.fft.ifft2(np.fft.fft2(np.random.default_rng(9).normal(size=(n, n))) * k ** -1.75 * (k > 1.5)).real
    f = (f - f.mean()) / f.std()
    f = 1 / (1 + np.exp(-(f - .35) * 2.6))
    cv2.imwrite(str(OUT / "clouds.png"), (f * 255).astype(np.uint8))


if __name__ == "__main__":
    main(sys.argv[1])
