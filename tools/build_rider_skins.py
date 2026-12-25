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
