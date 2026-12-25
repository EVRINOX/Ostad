#!/usr/bin/env python3
"""Model the cycle rickshaw and the 125 cc commuter motorcycle used in traffic.

Original geometry, modelled here part by part to measured sizes (metres, ground at y=0, forward -Z).
The rickshaw painting is drawn here too. Usage: python3 tools/build_two_wheelers.py
Needs numpy, trimesh, Pillow (raqm).
"""
from pathlib import Path
import math
import numpy as np
import trimesh
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from trimesh.visual import TextureVisuals
from trimesh.visual.material import PBRMaterial

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'assets/traffic'
FONT = str(ROOT / 'assets/fonts/NotoSansBengali-Regular.ttf')
V = lambda *a: np.array(a, float)


class Part:
    """Vertices, normals, uvs and faces of one moving part."""
    def __init__(self):
        self.v, self.n, self.t, self.f, self.count = [], [], [], [], 0

    def grid(self, pts, uv, close=False, flip=False):
        # pts: rows x columns x 3; normals from the surface itself.
        pts = np.asarray(pts, float)
        r, c = pts.shape[:2]
        if close:
            du = np.roll(pts, -1, 1) - np.roll(pts, 1, 1)
        else:
            du = np.gradient(pts, axis=1)
        dv = np.gradient(pts, axis=0) if r > 1 else np.zeros_like(pts)
        n = np.cross(du, dv)
        size = np.linalg.norm(n, axis=2, keepdims=True)
        n = n / np.maximum(size, 1e-9) * (-1 if flip else 1)
        self.v.append(pts.reshape(-1, 3)); self.n.append(n.reshape(-1, 3)); self.t.append(np.asarray(uv, float).reshape(-1, 2))
        for i in range(r - 1):
            for j in range(c if close else c - 1):
                a, b = self.count + i * c + j, self.count + i * c + (j + 1) % c
                d, e = a + c, b + c
                tri = [(a, b, d), (b, e, d)]
                self.f += [t[::-1] for t in tri] if flip else tri
        self.count += r * c

    def tube(self, path, radius, tone, sides=6, caps=True):
        path = [np.asarray(p, float) for p in path]
        radii = radius if hasattr(radius, '__len__') else [radius] * len(path)
        rows = []
        ref = None
        for i, p in enumerate(path):
            d = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
            d /= np.linalg.norm(d)
            if ref is None:
                ref = np.cross(d, V(0, 1, 0) if abs(d[1]) < .9 else V(1, 0, 0))
            a = ref - d * ref.dot(d); a /= np.linalg.norm(a); ref = a
            b = np.cross(d, a)
            rows.append([p + (a * math.cos(k * math.tau / sides) + b * math.sin(k * math.tau / sides)) * radii[i] for k in range(sides)])
        uv = np.broadcast_to(np.array(tone), (len(path), sides, 2))
        self.grid(rows, uv, close=True)
        if caps:
            for row, p, s in ((rows[0], path[0], True), (rows[-1], path[-1], False)):
                self.disc(p, row, tone, s)

    def disc(self, centre, rim, tone, flip):
        rim = np.asarray(rim, float)
        n = np.cross(rim[0] - centre, rim[1] - centre); n /= max(np.linalg.norm(n), 1e-9)
        n = -n if flip else n
        self.v.append(np.vstack([centre, rim])); self.n.append(np.tile(n, (len(rim) + 1, 1))); self.t.append(np.tile(tone, (len(rim) + 1, 1)))
        for k in range(len(rim)):
            a, b = self.count + 1 + k, self.count + 1 + (k + 1) % len(rim)
            self.f.append((self.count, b, a) if flip else (self.count, a, b))
        self.count += len(rim) + 1

    def loft(self, sections, tone, sides=12, power=2.4, uv=None):
        # sections: (centre, half width, half height) along Z; rounded-box cross-sections.
        rows = []
        for c, w, h in sections:
            row = []
            for k in range(sides):
                a = -k * math.tau / sides
                x, y = math.cos(a), math.sin(a)
                row.append(np.asarray(c, float) + V(math.copysign(abs(x) ** (2 / power), x) * w, math.copysign(abs(y) ** (2 / power), y) * h, 0))
            rows.append(row)
        self.grid(rows, np.broadcast_to(np.array(tone), (len(rows), sides, 2)), close=True, flip=True)
        self.disc(np.asarray(sections[0][0], float), rows[0], tone, False)
        self.disc(np.asarray(sections[-1][0], float), rows[-1], tone, True)

    def quad(self, a, b, c, d, uv, both=False):
        # a-b bottom, c-d top, seen from the front; uv = (u0, v0, u1, v1) with v down the picture.
        a, b, c, d = [np.asarray(p, float) for p in (a, b, c, d)]
        n = np.cross(b - a, c - a); n /= np.linalg.norm(n)
        u0, v0, u1, v1 = uv
        for s in ((1, -1) if both else (1,)):
            self.v.append(np.vstack([a, b, c, d]) + n * .003 * s); self.n.append(np.tile(n * s, (4, 1)))
            self.t.append(np.array([(u0, v1), (u1, v1), (u0, v0), (u1, v0)]))
            k = self.count
            self.f += [(k, k + 1, k + 2), (k + 1, k + 3, k + 2)] if s > 0 else [(k, k + 2, k + 1), (k + 1, k + 2, k + 3)]
            self.count += 4

    def box(self, centre, half, tone):
        c, h = np.asarray(centre, float), np.asarray(half, float)
        for axis in range(3):
            for s in (1, -1):
                e, f = (axis + 1) % 3, (axis + 2) % 3
                p = []
                for x, y in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
                    q = c.copy(); q[axis] += s * h[axis]; q[e] += x * s * h[e]; q[f] += y * h[f]; p.append(q)
                self.quad(*p, (tone[0], tone[1], tone[0], tone[1]))

    def torus(self, centre, radius, tube, tone, ring=20, sides=6, squash=1.0):
        rows = []
        for k in range(ring + 1):
            a = k * math.tau / ring
            row = []
            for j in range(sides):
                b = j * math.tau / sides
                r = radius + math.cos(b) * tube
                row.append(np.asarray(centre) + V(math.sin(b) * tube * squash, math.cos(a) * r, math.sin(a) * r))
            rows.append(row)
        self.grid(rows, np.broadcast_to(np.array(tone), (ring + 1, sides, 2)), close=True)

    def mesh(self, material):
        t = np.vstack(self.t).copy()
        t[:, 1] = 1 - t[:, 1]
        m = trimesh.Trimesh(np.vstack(self.v), np.array(self.f), vertex_normals=np.vstack(self.n), process=False)
        # Outward winding: agree with the supplied normals.
        flip = np.einsum('ij,ij->i', m.face_normals, m.vertex_normals[m.faces].mean(1)) < 0
        faces = m.faces.copy(); faces[flip] = faces[flip][:, ::-1]
        m = trimesh.Trimesh(np.vstack(self.v), faces, vertex_normals=np.vstack(self.n), process=False)
        m.visual = TextureVisuals(uv=t, material=material)
        return m


# ---- painted sheet -------------------------------------------------------------------------
SIZE = 1024
SWATCH = {n: i for i, n in enumerate(['black', 'rubber', 'chrome', 'steel', 'red', 'green', 'yellow', 'blue', 'pink', 'wood', 'seat', 'white', 'lamp', 'tail', 'engine', 'darkred'])}
COLORS = ['#17181a', '#232323', '#c9ced2', '#7f878c', '#c3232b', '#1f7a43', '#e8b524', '#2257a6', '#d8377f', '#8a5a33', '#a3172b', '#ece9df', '#f4f2dc', '#d12a1e', '#565b60', '#5e1218']


def tone(name):
    i = SWATCH[name]
    return ((i % 8 + .5) * 64 / SIZE, (SIZE - 128 + (i // 8 + .5) * 64) / SIZE)


def petals(d, x, y, r, n, fill, core, turn=0.0):
    for k in range(n):
        a = turn + k * math.tau / n
        cx, cy = x + math.cos(a) * r * .62, y + math.sin(a) * r * .62
        pts = []
        for j in range(16):
            b = j * math.tau / 16
            u, v = math.cos(b) * r * .46, math.sin(b) * r * .27
            pts.append((cx + u * math.cos(a) - v * math.sin(a), cy + u * math.sin(a) + v * math.cos(a)))
        d.polygon(pts, fill=fill, outline='#5a1030')
    d.ellipse((x - r * .27, y - r * .27, x + r * .27, y + r * .27), fill=core, outline='#5a1030')


def leaf(d, x, y, r, a, fill):
    pts = [(x + math.cos(a + s * .5 * math.sin(t * math.pi)) * r * t, y + math.sin(a + s * .5 * math.sin(t * math.pi)) * r * t) for s, rng in ((1, range(9)), (-1, range(8, -1, -1))) for t in [q / 8 for q in rng]]
    d.polygon(pts, fill=fill, outline='#0d3d22')


def text(d, xy, words, size, fill, stroke='#3a0710'):
    font = ImageFont.truetype(FONT, size, layout_engine=ImageFont.Layout.RAQM)
    d.text(xy, words, font=font, fill=fill, anchor='mm', stroke_width=max(1, size // 14), stroke_fill=stroke, language='bn')


def sheet():
    img = Image.new('RGB', (SIZE, SIZE), '#c3232b')
    d = ImageDraw.Draw(img)
    # Hood cloth 0,0..1024x384: bright panels with appliqué flowers between the ribs.
    panels = ['#d8377f', '#1d6fb8', '#e9a51f', '#1f8a4c', '#c3232b', '#6b3fa0', '#e9a51f', '#1d6fb8']
    for i, c in enumerate(panels):
        x = i * 128
        d.rectangle((x, 0, x + 127, 383), fill=c)
        for y in range(48, 384, 96):
            petals(d, x + 64, y, 34, 8, '#fbe7ee' if i % 2 else '#ffd84a', '#c3232b' if i % 2 else '#ffffff', i * .3)
            for a in (.8, 2.4, 3.9, 5.5):
                leaf(d, x + 64 + math.cos(a) * 34, y + math.sin(a) * 34, 20, a, '#bfe08a')
        d.rectangle((x, 0, x + 5, 383), fill='#f3dc7a')
        for y in range(0, 384, 24):
            d.polygon([(x + 6, y), (x + 16, y + 12), (x + 6, y + 24)], fill='#fff3b0')
    # Back panel 0,384..640x896: a river scene with the owner's blessing on top.
    x0, y0, x1, y1 = 0, 384, 640, 896
    for y in range(y0, y1):
        t = (y - y0) / (y1 - y0)
        c = (np.array([250, 176, 60]) * (1 - t) + np.array([238, 92, 74]) * t) if t < .5 else (np.array([64, 150, 190]) * (1 - (t - .5) * 2) + np.array([24, 78, 134]) * (t - .5) * 2)
        d.line((x0, y, x1, y), fill=tuple(int(v) for v in c))
    d.ellipse((270, 470, 370, 570), fill='#fff1a8')
    d.polygon([(0, 640), (0, 590), (90, 560), (190, 600), (300, 575), (430, 610), (540, 565), (640, 595), (640, 640)], fill='#216b3a')
    for bx in (70, 560):  # palms
        d.line((bx, 640, bx + 10, 505), fill='#4a2d18', width=9)
        for a in np.linspace(math.pi * 1.02, math.pi * 1.98, 8):
            leaf(d, bx + 10, 508, 62, a, '#1a5c30')
    d.polygon([(214, 690), (426, 690), (470, 655), (400, 712), (250, 712), (172, 655)], fill='#5e2a14', outline='#2a0f05')  # nouka
    d.pieslice((250, 632, 380, 748), 180, 360, fill='#c98b3a', outline='#2a0f05')
    d.polygon([(330, 640), (330, 520), (430, 632)], fill='#f6efe0', outline='#8d2a2a')
    for y in range(735, 880, 26):
        for x in range((y * 7) % 60, 640, 96):
            d.arc((x, y, x + 46, y + 14), 180, 340, fill='#bfe3f2', width=3)
    for x in (92, 548):
        petals(d, x, 806, 62, 10, '#f49ac0', '#ffe15a', .2)
        for a in (.5, 2.6):
            leaf(d, x + math.cos(a) * 50, 806 + math.sin(a) * 50, 50, a, '#2f8f4a')
    d.rectangle((0, 384, 640, 446), fill='#8d1020')
    text(d, (320, 412), 'মায়ের দোয়া', 40, '#ffe15a')
    d.rectangle((3, 387, 636, 892), outline='#ffe15a', width=8)
    # Seat back / side board 640,384..1024x640: scrolls; apron 640,640..1024x896.
    d.rectangle((640, 384, 1024, 640), fill='#0f5c8c')
    petals(d, 832, 512, 74, 12, '#ffd84a', '#d8377f')
    for s in (-1, 1):
        petals(d, 832 + s * 128, 512, 42, 8, '#ff8fb8', '#fff3b0', .2)
        for a in (.7, -.7):
            leaf(d, 832 + s * 74, 512, 60, a if s > 0 else math.pi - a, '#58b368')
    d.rectangle((643, 387, 1020, 636), outline='#f3dc7a', width=7)
    d.rectangle((640, 640, 1024, 896), fill='#b51d5e')
    for k in range(6):
        petals(d, 672 + k * 64, 700, 24, 6, '#ffd84a', '#1d6fb8', k)
    text(d, (832, 796), 'ঢাকা', 74, '#ffffff', '#0f3d6b')
    d.rectangle((643, 643, 1020, 892), outline='#9fd8ff', width=7)
    # Flat colours.
    for name, i in SWATCH.items():
        x, y = i % 8 * 64, SIZE - 128 + i // 8 * 64
        d.rectangle((x, y, x + 63, y + 63), fill=COLORS[i])
    grime = np.random.default_rng(5).random((64, 64)) * 38 + 217
    dirt = Image.fromarray(grime.astype('uint8')).resize((SIZE, SIZE), Image.BICUBIC)
    a = np.asarray(img.filter(ImageFilter.GaussianBlur(.5)), float) * (np.asarray(dirt, float) / 255)[..., None]
    a[SIZE - 128:] = np.asarray(img, float)[SIZE - 128:]
    return Image.fromarray(a.clip(0, 255).astype('uint8'))


def wheel(part, r, tyre, rim, spokes, hub, sides=6, ring=22):
    part.torus((0, 0, 0), r - tyre, tyre, tone('rubber'), ring, sides)
    part.torus((0, 0, 0), r - tyre * 2.1, rim, tone('chrome'), ring, 4, 1.6)
    part.tube([(-hub[0], 0, 0), (hub[0], 0, 0)], hub[1], tone('steel'), 8)
    for k in range(spokes):
        a = k * math.tau / spokes
        s = hub[0] * .7 * (1 if k % 2 else -1)
        part.tube([(s, math.cos(a + .35) * hub[1], math.sin(a + .35) * hub[1]), (0, math.cos(a) * (r - tyre * 2.2), math.sin(a) * (r - tyre * 2.2))], .0045, tone('chrome'), 3, False)


def rickshaw(material):
    R = .355
    b = Part()
    frame, chrome, black = tone('green'), tone('chrome'), tone('black')
    head_top, head_low = V(0, .93, -.74), V(0, .76, -.795)
    crank, saddle = V(0, .31, -.42), V(0, .86, -.24)
    axle = V(0, R, .52)
    # Cycle frame: double top tube, down tube, seat tube, fork, long chain stays to the rear axle.
    b.tube([head_top + V(0, -.03, 0), saddle + V(0, -.05, .02)], .016, frame)
    b.tube([head_top + V(0, -.1, -.02), saddle + V(0, -.15, .0)], .013, frame)
    b.tube([head_low, crank], .017, frame)
    b.tube([saddle, crank], .016, frame)
    b.tube([head_top, head_low + V(0, -.05, -.012)], .023, frame, 8)
    for s in (-1, 1):
        b.tube([head_low + V(s * .02, -.04, -.01), V(s * .055, .60, -.85), V(s * .055, R, -.93)], .012, chrome)
        b.tube([crank + V(s * .03, 0, 0), V(s * .05, .33, .1), V(s * .05, R, .5)], .013, frame)
        b.tube([saddle + V(s * .02, -.1, .02), V(s * .30, .55, .02)], .011, frame)
        # Handlebar with grips and brake levers.
        b.tube([V(0, .97, -.755), V(s * .12, 1.0, -.775), V(s * .25, 1.0, -.70), V(s * .27, .985, -.56)], .0115, chrome)
        b.tube([V(s * .27, .985, -.60), V(s * .27, .98, -.48)], .017, tone('red'))
        b.tube([V(s * .25, .985, -.70), V(s * .275, .95, -.56)], .005, chrome, 4)
    b.tube([head_top, V(0, .985, -.755)], .012, chrome)
    b.tube([V(-.05, .92, -.80), V(-.05, .92, -.86)], [.03, .055], chrome, 10)  # lamp
    b.tube([V(-.05, .92, -.862), V(-.05, .92, -.866)], .05, tone('lamp'), 10)
    b.tube([V(.06, 1.02, -.75), V(.06, 1.05, -.75)], [.03, .02], chrome, 8)  # bell
    b.loft([(V(0, .885, -.34), .02, .012), (V(0, .895, -.28), .035, .02), (V(0, .90, -.19), .085, .026), (V(0, .905, -.12), .095, .022), (V(0, .90, -.09), .07, .012)], tone('darkred'))
    # Chain, ring and guard.
    b.tube([crank + V(-.07, 0, 0), crank + V(.07, 0, 0)], .02, chrome, 8)
    ring = Part.torus
    ring(b, crank + V(.05, 0, 0), .085, .007, chrome, 16, 4)
    b.tube([crank + V(.05, .085, 0), V(.05, R + .035, .52)], .006, black, 4, False)
    b.tube([crank + V(.05, -.085, 0), V(.05, R - .035, .52)], .006, black, 4, False)
    # Front mudguard.
    arc = [V(0, R + math.sin(a) * (R + .035), -.93 - math.cos(a) * (R + .035)) for a in np.linspace(.35, 2.5, 9)]
    rows = [[p + V(x, -abs(x) * .35, 0) for x in (-.035, 0, .035)] for p in arc]
    b.grid(rows, np.broadcast_to(np.array(tone('yellow')), (9, 3, 2)))
    b.grid(rows, np.broadcast_to(np.array(tone('yellow')), (9, 3, 2)), flip=True)
    # Rear axle, springs and body platform.
    b.tube([V(-.50, R, .52), V(.50, R, .52)], .018, tone('steel'))
    for s in (-1, 1):
        b.tube([V(s * .36, .46, .20), V(s * .36, .40, .52), V(s * .36, .47, .84)], .016, black, 5)
        b.tube([V(s * .33, .55, -.12), V(s * .33, .52, .84)], .018, tone('wood'), 4)
        # Rear mudguards over the wheels.
        arc = [V(s * .49, R + math.sin(a) * (R + .05), .52 - math.cos(a) * (R + .05)) for a in np.linspace(.25, 2.89, 10)]
        rows = [[p + V(x, 0, 0) for x in (-.06, .06)] for p in arc]
        uv = [[(.02 + .1 * k, 0), (.02 + .1 * k, .06)] for k in range(10)]
        b.grid(rows, uv); b.grid(rows, uv, flip=True)
    b.box((0, .50, .06), (.40, .02, .19), tone('wood'))                 # foot board
    b.quad(V(.40, .52, .25), V(-.40, .52, .25), V(.40, .73, .25), V(-.40, .73, .25), (640 / 1024, 640 / 1024, 1, 896 / 1024), True)  # apron
    b.box((0, .62, .53), (.40, .10, .27), tone('blue'))                  # seat box
    b.loft([(V(0, .765, .27), .40, .03), (V(0, .78, .33), .425, .055), (V(0, .775, .66), .425, .055), (V(0, .765, .74), .40, .04)], tone('seat'), 14, 5)
    b.loft([(V(0, 1.0, .70), .40, .17), (V(0, 1.0, .73), .425, .20), (V(0, 1.02, .79), .425, .20), (V(0, 1.02, .81), .40, .18)], tone('seat'), 14, 6)
    b.quad(V(-.44, .50, .84), V(.44, .50, .84), V(-.44, 1.21, .84), V(.44, 1.21, .84), (0, 384 / 1024, 640 / 1024, 896 / 1024))  # painted back
    b.quad(V(.44, .50, .835), V(-.44, .50, .835), V(.44, 1.21, .835), V(-.44, 1.21, .835), tone('blue') * 2)
    for s in (-1, 1):
        a = [V(s * .435, .54, .26), V(s * .435, .54, .82), V(s * .435, .93, .26), V(s * .435, 1.04, .82)]
        uv = (640 / 1024, 384 / 1024, 1, 640 / 1024)
        b.quad(*(a if s < 0 else [a[1], a[0], a[3], a[2]]), uv, True)
        b.tube([V(s * .44, .95, .24), V(s * .44, 1.06, .84)], .017, chrome)
        b.tube([V(s * .44, .54, .25), V(s * .44, .95, .25)], .012, chrome)
    # Folding hood: five bamboo ribs fan forward from the pivots; cloth sags between them.
    pivot = V(0, 1.02, .66)
    ribs, seg = 9, 11
    rows, uvs = [], []
    for i in range(ribs):
        t = i / (ribs - 1)
        lean = math.radians(124 - 90 * t)
        reach = .85 - (.022 if i % 2 else 0)
        row, uvrow = [], []
        for k in range(seg):
            a = math.pi * k / (seg - 1)
            w, h = -math.cos(a) * .47, math.sin(a) ** .72
            row.append(pivot + V(w, h * reach * math.sin(lean), -h * reach * math.cos(lean) * -1 * -1))
            uvrow.append((t * .97 + .01, k / (seg - 1) * .37))
        rows.append(row); uvs.append(uvrow)
    b.grid(rows, uvs)
    lined = [[p + (pivot - p) * .012 for p in row] for row in rows]
    b.grid(lined, np.broadcast_to(np.array(tone('darkred')), (ribs, seg, 2)), flip=True)
    for i in range(0, ribs, 2):
        b.tube(rows[i], .009, tone('yellow'), 4, False)
    front = rows[-1]
    fringe = [front, [p + V(0, -.05, -.01) for p in front]]
    b.grid(fringe, np.broadcast_to(np.array(tone('pink')), (2, seg, 2))); b.grid(fringe, np.broadcast_to(np.array(tone('pink')), (2, seg, 2)), flip=True)
    parts = {'body': b}
    f = Part(); wheel(f, R, .021, .012, 16, (.045, .022)); parts['wheel_front'] = f
    for side in ('left', 'right'):
        w = Part(); wheel(w, R, .023, .012, 16, (.05, .03)); parts['wheel_' + side] = w
    c = Part()
    for s in (-1, 1):
        c.tube([V(s * .075, 0, 0), V(s * .085, .165 * s, 0)], .011, chrome, 5)
        c.box((s * .135, .165 * s, 0), (.05, .012, .035), tone('black'))
    parts['cranks'] = c
    place = {'body': V(0, 0, 0), 'wheel_front': V(0, R, -.93), 'wheel_left': V(-.49, R, .52), 'wheel_right': V(.49, R, .52), 'cranks': crank}
    return parts, place, {k: material for k in parts}


def motorbike(material, paint):
    R, front, rear = .30, -.66, .62
    b, p = Part(), Part()
    black, chrome, steel = tone('black'), tone('chrome'), tone('steel')
    # Frame and engine.
    b.tube([V(0, .86, -.40), V(0, .50, -.30), V(0, .30, -.12), V(0, .30, .22)], .024, black)
    b.tube([V(0, .86, -.38), V(0, .74, .05), V(0, .70, .30)], .022, black)
    for s in (-1, 1):
        b.tube([V(s * .11, .34, .20), V(s * .115, .30, .62)], .02, black)
        b.tube([V(s * .125, .32, .57), V(s * .12, .66, .40)], .021, chrome, 7)       # shock
        for k in range(6):
            y = .40 + k * .036
            b.tube([V(s * .1245, y, .57 - (y - .32) * .5), V(s * .1245, y + .012, .564 - (y - .32) * .5)], .033, tone('red'), 7)
        b.tube([V(s * .075, .84, -.42), V(s * .08, .60, -.52), V(s * .085, R, front)], [.021, .021, .027], chrome, 8)  # fork
        b.tube([V(0, .955, -.40), V(s * .10, .965, -.42), V(s * .22, 1.02, -.37), V(s * .33, 1.005, -.26)], .011, chrome)
        b.tube([V(s * .25, 1.018, -.34), V(s * .345, 1.002, -.245)], .017, tone('rubber'), 7)
        b.tube([V(s * .20, 1.03, -.38), V(s * .24, 1.17, -.36)], .005, black, 4)
        b.loft([(V(s * .25, 1.20, -.375), .055, .036), (V(s * .25, 1.20, -.355), .058, .038)], black, 10)
        b.quad(*([V(s * .25 - .05, 1.168, -.352), V(s * .25 + .05, 1.168, -.352), V(s * .25 - .05, 1.232, -.352), V(s * .25 + .05, 1.232, -.352)]), chrome * 2)
        b.tube([V(s * .05, .32, .02), V(s * .20, .31, .02)], .014, black)              # rider pegs
        b.tube([V(s * .10, .40, .40), V(s * .20, .40, .42)], .013, black)
        b.tube([V(s * .08, .72, .52), V(s * .13, .80, .70), V(0, .82, .80)], .012, chrome)  # grab rail
        b.tube([V(s * .10, .80, -.50), V(s * .17, .80, -.50)], [.02, .028], tone('yellow'), 7)  # indicators
        b.tube([V(s * .08, .68, .78), V(s * .14, .68, .79)], [.02, .026], tone('yellow'), 7)
    b.loft([(V(0, .36, -.20), .09, .10), (V(0, .36, -.14), .115, .125), (V(0, .35, .12), .125, .125), (V(0, .35, .20), .10, .10)], tone('engine'), 12, 3.5)
    for k in range(7):  # finned barrel
        b.loft([(V(0, .47 + k * .026, -.19), .082, .006), (V(0, .475 + k * .026, .00), .085, .006)], steel, 8, 5)
    b.loft([(V(0, .56, -.16), .06, .11), (V(0, .57, -.03), .06, .11)], tone('engine'), 8)
    b.tube([V(.05, .55, -.19), V(.09, .42, -.29), V(.12, .26, -.18), V(.14, .24, .20)], .017, chrome, 7)
    b.tube([V(.14, .24, .18), V(.16, .27, .34), V(.175, .33, .80)], [.028, .044, .046], black, 9)
    b.tube([V(.172, .32, .72), V(.176, .333, .81)], .049, chrome, 9)
    b.loft([(V(-.115, .335, .16), .012, .035), (V(-.118, .32, .62), .012, .045)], black, 8)  # chain cover
    # Seat, lamp, meters, tail.
    b.loft([(V(0, .765, -.02), .07, .025), (V(0, .775, .08), .115, .04), (V(0, .785, .32), .135, .045), (V(0, .825, .50), .125, .045), (V(0, .845, .70), .09, .03), (V(0, .85, .74), .05, .012)], black, 14, 3)
    p.loft([(V(0, .81, -.60), .06, .06), (V(0, .82, -.565), .10, .105), (V(0, .84, -.50), .115, .125), (V(0, .87, -.44), .10, .10)], tone('white'), 14, 2.6)
    b.loft([(V(0, .81, -.612), .075, .07), (V(0, .81, -.585), .085, .08)], tone('lamp'), 14, 2.6)
    b.loft([(V(0, .985, -.47), .085, .03), (V(0, 1.0, -.42), .085, .035)], black, 10, 3)
    b.loft([(V(0, .735, .77), .05, .028), (V(0, .735, .805), .055, .03)], tone('tail'), 10, 3)
    b.quad(V(.09, .50, .87), V(-.09, .50, .87), V(.09, .61, .84), V(-.09, .61, .84), tone('white') * 2, True)
    # Painted bodywork: tank, side panels, tail cowl, mudguards.
    p.loft([(V(0, .83, -.37), .05, .055), (V(0, .85, -.32), .10, .095), (V(0, .865, -.22), .135, .115), (V(0, .85, -.10), .13, .11), (V(0, .81, .0), .095, .075), (V(0, .78, .06), .06, .03)], tone('white'), 16, 2.5)
    p.loft([(V(0, .62, .10), .10, .07), (V(0, .63, .20), .135, .09), (V(0, .68, .40), .125, .075), (V(0, .74, .60), .085, .06), (V(0, .765, .78), .045, .035)], tone('white'), 14, 3)
    b.loft([(V(0, .985 - .11, -.27), .025, .006), (V(0, .987 - .005, -.24), .028, .004)], chrome, 8)
    for centre, radius, a0, a1, wide in ((front, R + .035, .3, 2.35, .055), (rear, R + .06, .9, 2.75, .07)):
        arc = [V(0, R + math.sin(a) * radius, centre - math.cos(a) * radius) for a in np.linspace(a0, a1, 10)]
        rows = [[q + V(x * wide, -abs(x) ** 2 * .03, 0) for x in (-1, -.5, 0, .5, 1)] for q in arc]
        for flip in (False, True):
            p.grid(rows, np.broadcast_to(np.array(tone('white')), (10, 5, 2)), flip=flip)
    parts = {'body': b, 'paint': p}
    for name in ('wheel_front', 'wheel_rear'):
        w = Part()
        wide = .043 if name == 'wheel_front' else .05
        w.torus((0, 0, 0), R - wide, wide, tone('rubber'), 24, 8)
        w.torus((0, 0, 0), R - wide * 2.05, .014, tone('black'), 24, 4, 2.0)
        w.tube([V(-.07, 0, 0), V(.07, 0, 0)], .038, steel, 8)
        for k in range(5):
            a = k * math.tau / 5
            for s in (-.13, .13):
                w.tube([V(0, math.cos(a + s * 2) * .035, math.sin(a + s * 2) * .035), V(0, math.cos(a + s) * (R - wide * 2.1), math.sin(a + s) * (R - wide * 2.1))], .012, black, 4, False)
        w.tube([V(.045, 0, 0), V(.05, 0, 0)], .115 if name == 'wheel_front' else .08, chrome, 16)
        parts[name] = w
    place = {'body': V(0, 0, 0), 'paint': V(0, 0, 0), 'wheel_front': V(0, R, front), 'wheel_rear': V(0, R, rear)}
    mats = {k: material for k in parts}; mats['paint'] = paint
    return parts, place, mats


def helmet(material):
    p = Part()
    rows = []
    for i in range(9):
        a = math.pi * .72 * i / 8
        rows.append([V(math.sin(a) * math.cos(-k * math.tau / 14) * .142, math.cos(a) * .165, math.sin(a) * math.sin(-k * math.tau / 14) * .172) for k in range(14)])
    p.grid(rows, np.broadcast_to(np.array(tone('white')), (9, 14, 2)), close=True, flip=True)
    v = []
    for y in (.045, -.055):
        v.append([V(math.sin(a) * .147, y, -math.cos(a) * .177) for a in np.linspace(-1.15, 1.15, 9)])
    p.grid(v, np.broadcast_to(np.array(tone('black')), (2, 9, 2)), flip=True)
    return p.mesh(material)


def export(name, built):
    parts, place, mats = built
    scene = trimesh.Scene()
    total = 0
    for key, part in parts.items():
        m = part.mesh(mats[key])
        total += len(m.faces)
        t = np.eye(4); t[:3, 3] = place[key]
        scene.add_geometry(m, node_name=key, geom_name=key, transform=t)
    (OUT / f'{name}.glb').write_bytes(scene.export(file_type='glb', include_normals=True))
    print(name, total, 'triangles', scene.bounds.round(2).tolist())


if __name__ == '__main__':
    art = sheet()
    base = PBRMaterial(name='painted', baseColorTexture=art, metallicFactor=0.0, roughnessFactor=.55)
    small = art.crop((0, SIZE - 128, 512, SIZE))
    export('rickshaw', rickshaw(base))
    flat = Image.new('RGB', (SIZE, SIZE)); flat.paste(small, (0, SIZE - 128)); flat = flat.resize((256, 256), Image.NEAREST)
    export('motorbike', motorbike(PBRMaterial(name='plain', baseColorTexture=flat, metallicFactor=0.0, roughnessFactor=.45), PBRMaterial(name='body', baseColorFactor=[255, 255, 255, 255], metallicFactor=0.0, roughnessFactor=.3)))
    s = trimesh.Scene(); s.add_geometry(helmet(PBRMaterial(name='plain', baseColorTexture=flat, metallicFactor=0.0, roughnessFactor=.35)), node_name='helmet')
    (OUT / 'helmet.glb').write_bytes(s.export(file_type='glb', include_normals=True))
    art.save('/tmp/rickart.png')
