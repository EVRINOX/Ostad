#!/usr/bin/env python3
"""One city bus, three Dhaka liveries: python3 tools/build_local_bus.py SOURCE.glb

The mesh is VRC-IW's Nagoya city bus (CC BY-NC 4.0, see assets/ATTRIBUTION.txt). None of its paint is kept: the faces
are laid out again on a new sheet and the liveries are drawn here after the owner's photographs of number 6,
Taranga Plus and the BRTC women's bus. Wheels keep the author's picture.
Distances below are source metres: t from the front bumper, y from the road, x across (left of the bus is negative).
"""
import random, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
sys.path.insert(0, str(Path(__file__).parent))
import import_fleet as fleet

ROOT = Path(__file__).resolve().parent.parent
K = .95                      # a 10 m bus, to suit the lanes
LONG, TOP = 10.54, 2.947
SIDE, END = 190., 262.       # pixels per source metre
RIGHT_AT, FRONT_AT, REAR_AT, WHEELS_AT, ROOF_AT = (0, 562), (0, 1130), (680, 1130), (1370, 1130), (0, 1850)
WHEELS = (604, 580, 1012, 816)   # on the author's sheet
SWATCH = {"mirror": (1370, 1500), "arch": (1440, 1500)}
PICTURE, PANE = 18, 17
SHAPE = (.40, .30, .05, .05)     # bow, lean, brow and lip of bend()
SS = 2

# Zones that need their own material: panel -> [(kind, across0, across1, y0, y1)]
ZONES = {
    "left": [("pane", .52, 1.32, .55, 2.42), ("pane", 1.50, 5.22, 1.36, 2.44), ("pane", 5.42, 6.30, 1.42, 2.40), ("pane", 6.52, 10.22, 1.36, 2.44)],
    "right": [("pane", .50, 1.36, 1.20, 2.44), ("pane", 1.58, 10.05, 1.36, 2.44)],
    "front": [("pane", -1.17, 1.17, 1.34, 2.70), ("lamp", -1.17, -.78, .70, .90), ("lamp", .78, 1.17, .70, .90), ("plate", -.29, .29, .40, .58)],
    "rear": [("pane", -1.02, 1.02, 1.98, 2.62), ("lamp", -1.17, -.80, 1.20, 1.44), ("lamp", .80, 1.17, 1.20, 1.44), ("plate", -.29, .29, .70, .88)],
}


def place(panel, p):
    """Sheet pixel of points (t, y, x) on a panel."""
    t, y, x = p[..., 0], p[..., 1], p[..., 2]
    if panel == "left":
        return np.stack([t * SIDE + 4, (TOP - y) * SIDE], -1)
    if panel == "right":
        return np.stack([(LONG - t) * SIDE + 4, (TOP - y) * SIDE + RIGHT_AT[1]], -1)
    if panel == "front":
        return np.stack([(1.29 - x) * END + FRONT_AT[0], (TOP - y) * END * .92 + FRONT_AT[1]], -1)
    if panel == "rear":
        return np.stack([(x + 1.29) * END + REAR_AT[0], (TOP - y) * END * .92 + REAR_AT[1]], -1)
    return np.stack([t * 120 + ROOF_AT[0] + 4, (x + 1.29) * 70 + ROOF_AT[1] + 6], -1)


def split(faces, axis, at):
    """Cut triangles along a plane, so that a zone ends exactly where the paint does."""
    done = []
    for f in faces:
        d = f[:, axis] - at
        if (d >= -1e-5).all() or (d <= 1e-5).all():
            done.append(f)
            continue
        for keep in (1, -1):
            ring = []
            for i in range(3):
                a, b, da, db = f[i], f[(i + 1) % 3], d[i] * keep, d[(i + 1) % 3] * keep
                if da >= 0:
                    ring.append(a)
                if da * db < 0:
                    # The same end first, whichever triangle asks: no hairline between neighbours.
                    lo, hi, l, h = (a, b, da, db) if tuple(a) < tuple(b) else (b, a, db, da)
                    ring.append(lo + (hi - lo) * (l / (l - h)))
            done += [np.stack([ring[0], ring[i], ring[i + 1]]) for i in range(1, len(ring) - 1)]
    return np.array(done)


def bend(q, long, top, bow, lean, brow=0., lip=0.):
    """Take the box out of a bus: q holds triangles of (t, y, x). They are cut finely where the shape turns, then the
    ends are bowed, the windscreen leans back, the flanks lean in and the roof is crowned."""
    q = np.asarray(q, float)
    ends = lambda a: (a[..., 0].max(1) < 1.65) | (a[..., 0].min(1) > long - 1.25)
    def cut(axis, places, only):
        nonlocal q
        for at in places:
            near = only(q)
            q = np.concatenate([q[~near], split(q[near], axis, at)]) if near.any() else q
    everywhere = lambda a: np.ones(len(a), bool)
    cut(0, (.18, .42, .80, 1.2, 1.6, long - 1.2, long - .7, long - .3), everywhere)
    cut(2, (-1.1, -.92, -.6, 0., .6, .92, 1.1), ends)
    cut(1, (.62, .74, 1.7, 2.2, top - .42, top - .30, top - .16), ends)
    return q, lambda p: warp(p, long, top, bow, lean, brow, lip)


def warp(p, long, top, bow, lean, brow, lip):
    t, y, x = p[..., 0], p[..., 1], p[..., 2]
    u = np.clip(np.abs(x) / 1.24, 0, 1)
    up = np.clip((y - 1.15) / (top - 1.15), 0, 1)
    front, back = np.clip(1 - t / 1.6, 0, 1) ** 2, np.clip(1 - (long - t) / 1.2, 0, 1) ** 2
    smooth = lambda a, b, k: (lambda v: v * v * (3 - 2 * v))(np.clip((k - a) / (b - a), 0, 1))
    move = front * (bow * (.72 * u ** 3.2 + .28 * u ** 2) + lean * up ** 1.5 - lip * (1 - smooth(.62, .74, y)) - brow * np.exp(-((y - top + .30) / .15) ** 2) * (1 - u ** 4))
    move = move - back * (bow * .5 * u ** 3 + lean * .45 * up ** 1.5)
    slim = (1 - .050 * up ** 1.6) * (1 - .045 * front - .03 * back)
    crown = .085 * (1 - u ** 2) * smooth(top - .45, top - .1, y) - (.13 * front + .08 * back) * smooth(top - .40, top, y) * (.35 + .65 * u ** 3)
    return np.stack([t + move, y + crown, x * slim], -1)


def domes(long, height):
    """Ventilators along the roof."""
    out = []
    for k in range(5):
        at, r = 2.0 + k * (long - 3.6) / 4, .20
        y = height(at)
        rings = [[(at + r * c * np.cos(a), y + h, r * c * np.sin(a)) for a in np.linspace(0, 2 * np.pi, 11)[:-1]] for c, h in ((1., -.06), (.88, .045), (.52, .085))]
        for lower, upper in zip(rings, rings[1:]):
            for i in range(10):
                j = (i + 1) % 10
                out += [[lower[i], upper[i], upper[j]], [lower[i], upper[j], lower[j]]]
        out += [[rings[-1][i], (at, y + .10, 0.), rings[-1][(i + 1) % 10]] for i in range(10)]
    return np.array(out)


def model(source):
    corners, uv, *_ = fleet.load(source)
    author = Image.open(__import__("io").BytesIO(picture(source))).convert("RGB")
    corners = corners - (10.57, 0, -40.71)
    corners[..., 1] = np.minimum(corners[..., 1], 2.89)     # its air conditioner; Dhaka makes do with ventilators
    p = np.stack([corners[..., 0], corners[..., 1], -corners[..., 2]], -1)   # t, y, x
    pixels, look = uv * 1024, np.asarray(author, int)
    label = fleet.pieces(corners)
    sizes = np.bincount(label)
    sets = {n: [] for n in "PUBCKX"}

    def add(points, sheet, tone, kind, extra=0.):
        n = len(points)
        points = warp(points, LONG, TOP, *SHAPE)
        sets["P"].append(np.stack([points[..., 2], points[..., 1], points[..., 0] - LONG / 2], -1) * K)
        sets["U"].append(np.broadcast_to(np.asarray(sheet, float), (n, 3, 2)) / 2048)
        sets["B"].append(np.tile([0., 0, 1, 1], (n, 1)))
        sets["C"].append(np.tile(np.asarray(tone, float), (n, 1)))
        sets["K"].append(np.full(n, kind))
        sets["X"].append(np.broadcast_to(np.asarray(extra, float), n).copy())

    wheels = []
    for i in range(len(sizes)):
        mine = label == i
        q, u = p[mine], pixels[mine]
        low, high = q.min((0, 1)), q.max((0, 1))
        if high[1] < 1 and sizes[i] < 300:
            continue        # inner twin tyre, never seen behind the outer one
        if high[1] < 1:
            wheels.append((q, u))
        elif sizes[i] < 200 and high[1] < 2.9:
            add(q, (SWATCH["mirror"][0] + 30, SWATCH["mirror"][1] + 30), (1, 1, 1), PICTURE)
        elif sizes[i] < 200:
            continue
        else:
            normal = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])
            # (t, y, x) is a left-handed order; turn the normals back outwards.
            normal = -normal / np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-9)
            c = np.clip(u.mean(1).astype(int), 0, 1023)
            dark = look[c[:, 1], c[:, 0]].max(1) < 90
            um = u.mean(1)
            panel = np.full(len(q), "roof ")
            panel[(um[:, 1] < 285)] = "right"
            panel[(um[:, 1] > 285) & (um[:, 1] < 560)] = "left"
            panel[(um[:, 1] > 570) & (um[:, 0] < 350)] = "front"
            panel[(um[:, 1] > 570) & (um[:, 0] > 350) & (um[:, 0] < 602)] = "rear"
            loose = panel == "roof "
            skirt = loose & (q[..., 1].max(1) < 1.0) & (um[:, 1] > 960) & (um[:, 0] > 735) & (um[:, 0] < 912)
            facing = np.abs(normal).argmax(1)
            panel[skirt & (facing == 0)] = np.where(normal[skirt & (facing == 0), 0] < 0, "front", "rear")
            panel[skirt & (facing == 2)] = np.where(normal[skirt & (facing == 2), 2] < 0, "left", "right")
            under = loose & ~skirt & (((dark | (normal[:, 1] < -.5)) & (q[..., 1].max(1) < 2.75)) | (q[..., 1].max(1) < 1.5))
            add(q[under], (0, 0), (.13, .13, .135), fleet.BLACK)
            roof = bend(q[(panel == "roof ") & ~under], LONG, TOP, *SHAPE)[0]
            add(roof, place("roof", roof), (1, 1, 1), PICTURE)
            for name, zones in ZONES.items():
                faces = q[(panel == name) & ~under]
                axis = 0 if name in ("left", "right") else 2
                for _, a0, a1, y0, y1 in zones:
                    for ax, at in ((axis, a0), (axis, a1), (1, y0), (1, y1)):
                        faces = split(faces, ax, at)
                faces = bend(faces, LONG, TOP, *SHAPE)[0]
                kind = np.full(len(faces), PICTURE)
                m = faces.mean(1)
                sheet = place(name, faces)
                for what, a0, a1, y0, y1 in zones:
                    here = (m[:, axis] > a0) & (m[:, axis] < a1) & (m[:, 1] > y0) & (m[:, 1] < y1)
                    if what == "pane":
                        kind[here] = PANE
                    elif what == "lamp":
                        kind[here] = fleet.HEAD if name == "front" else fleet.TAIL
                    else:
                        kind[here] = fleet.PLATE
                        across = (a1 - faces[here][..., 2]) if name == "front" else (faces[here][..., 2] - a0)
                        sheet[here] = np.stack([across / (a1 - a0), (y1 - faces[here][..., 1]) / (y1 - y0)], -1) * 2048
                add(faces, sheet, (1, 1, 1), 0, .3)
                sets["K"][-1] = kind
    q = domes(LONG, lambda t: 2.89)
    add(q, place("roof", q), (1, 1, 1), PICTURE)
    body = {n: np.concatenate(v) for n, v in sets.items()}
    body["G"] = np.zeros(len(body["P"]), int)
    parts = []
    for q, u in sorted(wheels, key=lambda w: (w[0][..., 0].mean(), w[0][..., 2].mean())):
        low, high = q.min((0, 1)), q.max((0, 1))
        middle = (low + high) / 2
        hub = np.array([middle[2], (high[1] - low[1]) / 2, middle[0] - LONG / 2]) * K
        front = middle[0] < 5
        sheet = np.array(WHEELS_AT) + (np.clip(u, (604, 580), (1011, 815)) - (604, 580)) * 1.5
        points = np.stack([q[..., 2], q[..., 1] - low[1], q[..., 0] - LONG / 2], -1) * K
        n = len(points)
        part = {"P": points, "U": sheet / 2048, "B": np.tile([0., 0, 1, 1], (n, 1)), "C": np.ones((n, 3)), "K": np.full(n, fleet.MATT), "X": np.zeros(n), "G": np.zeros(n, int)}
        parts.append((f"wheel_{'front' if front else 'rear'}_{0 if front else 1}{'l' if middle[2] < 0 else 'r'}", hub, part))
    far = {n: np.concatenate([body[n]] + [fleet.thin_piece(part, 130, (3, 4, 6), .04)[n] for _, _, part in parts]) for n in body}
    parts += [("body", np.zeros(3), body), ("wheels_static", np.zeros(3), far)]
    for _, _, part in parts:
        part["S"] = part["U"]
    size = fleet.write(ROOT / "assets/traffic/local_bus.glb", parts, None, {"source": "Japanese bus Nagoya City Bus (Aichi) by VRC-IW, CC BY-NC 4.0"})
    v = body["P"].reshape(-1, 3)
    print("body", len(body["P"]), "far", len(far["P"]), "wheels", [(n, h.round(3).tolist(), len(d["P"])) for n, h, d in parts[:-2]], "KB", size // 1024, "low", v.min(0).round(3), "high", v.max(0).round(3))
    for kind in (fleet.HEAD, fleet.TAIL, fleet.PLATE, PANE):
        w = body["P"][body["K"] == kind].reshape(-1, 3)
        print(kind, len(w) // 3, np.abs(w).mean(0).round(3) if len(w) else "")
    return author


def picture(source):
    import json, struct
    raw = source.read_bytes()
    size = struct.unpack("<I", raw[12:16])[0]
    doc, blob = json.loads(raw[20:20 + size]), raw[28 + size:]
    view = doc["bufferViews"][doc["images"][0]["bufferView"]]
    return blob[view.get("byteOffset", 0):view.get("byteOffset", 0) + view["byteLength"]]


# ---------------------------------------------------------------- paint
HAND, HEAVY = "tools/fonts/Atma-Bengali.ttf", "tools/fonts/BalooDa2-Bengali-ExtraBold.ttf"
MARKS = "tools/fonts/BalooDa2-Latin-ExtraBold.ttf"
LATIN = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"


class Sheet:
    """Draws in source metres on one panel; t runs from the front on both flanks."""
    facing = False

    def __init__(self, ground):
        self.im = Image.new("RGB", (2048 * SS, 2048 * SS), ground)
        self.d = ImageDraw.Draw(self.im)

    def at(self, panel, a, y):
        if panel == "front" and self.facing:
            a = -a          # laid out as one sees it from the road, left to right
        p = np.array([a, y, 0.]) if panel in ("left", "right", "roof") else np.array([0., y, a])
        return tuple(float(k) * SS for k in place(panel, p))

    def box(self, panel, a0, a1, y0, y1, fill, round_=0, line=None, wide=0):
        (x0, v0), (x1, v1) = self.at(panel, a0, y1), self.at(panel, a1, y0)
        area = (min(x0, x1), min(v0, v1), max(x0, x1), max(v0, v1))
        self.d.rounded_rectangle(area, round_ * SS, fill, line, round(wide * SS))
        return tuple(round(k) for k in area)

    def shape(self, panel, points, fill):
        self.d.polygon([self.at(panel, *p) for p in points], fill)

    def line(self, panel, points, fill, wide):
        self.d.line([self.at(panel, *p) for p in points], fill, max(1, round(wide * SS)), joint="curve")

    def text(self, panel, a, y, words, file, height, ink, bold=0, wobble=0, edge=None):
        scale = (SIDE if panel in ("left", "right") else END * .92) * SS
        # The Bengali fonts carry no punctuation: those runs come from the Latin cut.
        runs = [["", None]]
        for c in words:
            plain = c in "-(),./" and not words.isascii()
            if runs[-1][1] not in (None, plain):
                runs.append(["", plain])
            runs[-1] = [runs[-1][0] + c, plain]
        size, w = round(height * scale), round(bold * SS)
        name = lambda k: k if k.startswith("/") else str(ROOT / k)
        parts = [(c, ImageFont.truetype(name(MARKS if plain else file), size, layout_engine=ImageFont.Layout.RAQM), {} if plain or c.isascii() else {"language": "bn"}) for c, plain in runs]
        boxes = [f.getbbox(c, anchor="ls", stroke_width=w, **o) for c, f, o in parts]
        starts = np.concatenate([[0], np.cumsum([f.getlength(c, **o) for c, f, o in parts])[:-1]])
        area = (min(k + b[0] for k, b in zip(starts, boxes)), min(b[1] for b in boxes), max(k + b[2] for k, b in zip(starts, boxes)), max(b[3] for b in boxes))
        pad = 8 * SS
        tile = Image.new("L", (int(area[2] - area[0]) + 2 * pad, int(area[3] - area[1]) + 2 * pad), 0)
        for k, (c, f, o) in zip(starts, parts):
            ImageDraw.Draw(tile).text((pad - area[0] + k, pad - area[1]), c, font=f, fill=255, stroke_width=w, anchor="ls", **o)
        if wobble:
            # A sign painter's hand: the line drifts and the strokes swell a little.
            import cv2
            h, w = tile.size[1], tile.size[0]
            r = np.random.default_rng(len(words))
            drift = [cv2.resize(r.normal(0, wobble * SS, (3, max(4, w // 90))).astype(np.float32), (w, h), interpolation=cv2.INTER_CUBIC) for _ in range(2)]
            gx, gy = np.meshgrid(np.arange(w, dtype=np.float32), np.arange(h, dtype=np.float32))
            tile = Image.fromarray(cv2.remap(np.asarray(tile), gx + drift[0], gy + drift[1], cv2.INTER_LINEAR))
        x, v = self.at(panel, a, y)
        spot = (round(x - tile.size[0] / 2), round(v - tile.size[1] / 2))
        if edge:
            self.im.paste(edge, spot, tile.filter(ImageFilter.MaxFilter(2 * SS + 1)))
        self.im.paste(ink, spot, tile)

    def paste(self, tile, area):
        self.im.paste(tile.resize((area[2] - area[0], area[3] - area[1]), Image.LANCZOS), area[:2])


def cloth(w, h, r, curtain):
    """A drawn curtain behind the glass."""
    x = np.arange(w)
    fold = .5 + .5 * np.sin(x / h * 34 + 1.6 * np.sin(x / h * 5 + r.random() * 6))
    a = np.zeros((h, w, 3), np.float32) + np.array(curtain) * (.62 + .42 * fold)[None, :, None]
    a *= np.linspace(.74, 1.02, h)[:, None, None]
    im = Image.fromarray(a.clip(0, 255).astype(np.uint8))
    # The gap between the two halves lets one look in.
    gap = int(w * r.uniform(.42, .58))
    ImageDraw.Draw(im).polygon([(gap - h * .05, h), (gap - h * .01, 0), (gap + h * .02, 0), (gap + h * .10, h)], (0, 0, 0))
    return im


def pane(s, panel, a0, a1, y0, y1, r, curtain=None, frame=(34, 35, 38), slide=True, metal=(150, 154, 156)):
    """A window: rubber, metal frame, and pure black where assets/vehicle.gdshader shall show the cabin."""
    area = s.box(panel, a0, a1, y0, y1, frame, 7)
    e = 5 * SS
    inner = (area[0] + e, area[1] + e, area[2] - e, area[3] - e)
    s.d.rectangle(inner, (0, 0, 0))
    if curtain:
        s.im.paste(cloth(inner[2] - inner[0], inner[3] - inner[1], r, curtain), inner[:2])
    if slide:
        middle = (inner[0] + inner[2]) // 2
        s.d.rectangle((middle - 2 * SS, inner[1], middle + 2 * SS, inner[3]), metal)
        s.d.rectangle(inner, outline=metal, width=2 * SS)
    if curtain:
        s.d.rectangle((inner[0], inner[1] + int((inner[3] - inner[1]) * .30), inner[2], inner[1] + int((inner[3] - inner[1]) * .30) + 4 * SS), frame)


def windscreen(s, wide=1.19, y0=1.32, y1=2.72, wipers=True):
    area = s.box("front", -wide, wide, y0, y1, (30, 31, 33), 16)
    e = 8 * SS
    s.d.rounded_rectangle((area[0] + e, area[1] + e, area[2] - e, area[3] - int(e * 1.8)), 10 * SS, (0, 0, 0))
    if wipers:
        for side in (-1, 1):
            s.line("front", [(side * .12, y0), (side * .72, y0 + .52)], (32, 32, 34), 4)
            s.line("front", [(side * .50, y0 + .18), (side * .93, y0 + .76)], (32, 32, 34), 5)


def seal(sheet, clean):
    """After all the dirt: panes exactly black again, everything else safely lighter than that."""
    pane = np.asarray(clean).max(2) < 14
    a = np.maximum(np.asarray(sheet), 30)
    a[pane] = 0
    return Image.fromarray(a)


def lamps(s, surround, tone=(224, 228, 230)):
    for side in (-1, 1):
        a = sorted((side * .72, side * 1.24))
        s.box("front", a[0], a[1], .655, .945, surround, 12)
        a = sorted((side * .78, side * 1.17))
        area = s.box("front", a[0], a[1], .70, .90, (34, 35, 37), 6)
        w, h = area[2] - area[0], area[3] - area[1]
        for k, (f, ink) in enumerate(((.16, (232, 150, 40)), (.44, tone), (.77, tone))):
            f = f if side < 0 else 1 - f
            f = 1 - f
            x, y, q = area[0] + w * f, area[1] + h / 2, h * (.30 if k == 0 else .42)
            s.d.rounded_rectangle((x - q, y - h * .42, x + q, y + h * .42), q * .5, ink)
            s.d.rounded_rectangle((x - q * .55, y - h * .24, x + q * .55, y + h * .24), q * .3, tuple(int(v * .86) for v in ink))


def rear(s, r, body, low, curtain=None):
    pane(s, "rear", -1.04, 1.04, 1.96, 2.64, r, curtain, slide=False)
    for side in (-1, 1):
        a = sorted((side * .78, side * 1.19))
        s.box("rear", a[0], a[1], 1.18, 1.46, (36, 36, 38), 6)
        for k, ink in enumerate(((196, 30, 26), (232, 146, 36), (196, 30, 26))):
            a = sorted((side * (.81 + k * .122), side * (.81 + k * .122 + .108)))
            s.box("rear", a[0], a[1], 1.205, 1.435, ink, 4)
    # Engine door with its louvres.
    s.box("rear", -.74, .74, .92, 1.84, None, 6, tuple(int(v * .55) for v in body), 2)
    for k in range(9):
        s.box("rear", -.42, .42, .98 + k * .045, 1.0 + k * .045, (26, 27, 28), 1)
    s.line("rear", [(-1.15, .60), (1.15, .60)], (40, 40, 42), 3)


def grille(s, panel, a0, a1, y0, y1, ink=(30, 32, 34), rows=6, back=None):
    if back:
        s.box(panel, a0 - .02, a1 + .02, y0 - .02, y1 + .02, back, 6)
    step = (y1 - y0) / rows
    for k in range(rows):
        s.box(panel, a0, a1, y0 + k * step, y0 + (k + .55) * step, ink, 2)


def doors(s, frame, r, leaf=None):
    """Folding front door, and the sliding door amidships."""
    a = s.box("left", .45, 1.40, .34, 2.52, frame, 4)
    for a0, a1 in ((.50, .89), (.93, 1.33)):
        s.box("left", a0, a1, .42, 2.46, leaf or frame, 3, tuple(int(v * .6) for v in frame), 2)
        for y0, y1 in ((.55, 1.32), (1.42, 2.40)):
            pane(s, "left", a0 + .05, a1 - .05, y0, y1, r, slide=False)
        s.line("left", [(a1 - .10, .85), (a1 - .10, 1.75)], (208, 178, 60), 3)


def seams(s, panel, at, y0, y1, ink):
    for t in at:
        s.line(panel, [(t, y0), (t, y1)], ink, 1.2)


def wear(sheet, r, amount, rust, dust=(150, 132, 104), levels=None, glass=(1.33, 2.5)):
    """Dust on the skirts, runs under the windows, chipped edges, dented panels."""
    import cv2
    a = np.asarray(sheet, np.float32).copy()
    g = np.random.default_rng(r.randrange(1 << 30))
    field = lambda nx, ny: cv2.resize(g.random((ny, nx), np.float32), (2048, 2048), interpolation=cv2.INTER_CUBIC)
    fine, broad, runs = field(700, 700), field(60, 60), field(620, 26)
    y = levels
    if y is None:
        y = np.full((2048, 2048), 9., np.float32)
        v = np.arange(2048, dtype=np.float32)
        y[0:560] = (TOP - v[:560] / SIDE)[:, None]
        y[562:1122] = (TOP - v[:560] / SIDE)[:, None]
        y[1130:1845, :1360] = (TOP - v[:715] / (END * .92))[:, None]
    panels = y < 8
    band = (y > glass[0]) & (y < glass[1]) & panels
    grime = np.clip((1.05 - y) / .8, 0, 1) ** 1.6 * (.45 + .55 * broad) * panels
    run = np.clip(runs - .60, 0, 1) * 1.8 * np.clip(1 - np.abs(y - glass[0] + .28) / .45, 0, 1) * panels
    dirt = np.clip((grime * .62 + run * .55 + .07 * broad * panels) * amount, 0, .8)[..., None]
    a = a * (1 - dirt) + np.array(dust, np.float32) * .82 * dirt
    # Beaten panels catch the light unevenly.
    bump = cv2.GaussianBlur(field(34, 46), (0, 0), 16)
    slope = np.roll(bump, -6, 0) - np.roll(bump, 6, 0)
    edge = cv2.GaussianBlur((panels & ~band).astype(np.float32), (0, 0), 6)
    a *= 1 + np.clip(slope * .75 * amount * edge, -.07, .07)[..., None]
    if rust:
        near = np.maximum(np.clip(1 - np.abs(y - .33) / .16, 0, 1), np.clip(1 - np.abs(y - glass[0] + .11) / .07, 0, 1) * .55)
        near = np.maximum(near, np.clip(1 - np.abs(y - glass[1] - .12) / .10, 0, 1) * .75)
        near = np.maximum(near, .13 * (panels & ~band))
        chip = np.clip((fine * .55 + field(230, 230) * .45 - (.90 - .26 * near * rust)) * 11, 0, 1) * (near > 0.01) * (~band)
        drip = np.clip(cv2.blur(chip, (1, 61)) * 2.2 - .05, 0, .5)
        tone = np.stack([96 + 60 * fine, 52 + 32 * fine, 26 + 18 * fine], -1)
        a = a * (1 - drip[..., None] * .5) + np.array((138, 86, 48)) * drip[..., None] * .5
        a = a * (1 - chip[..., None] * .85) + tone * chip[..., None] * .85
    return Image.fromarray(a.clip(0, 255).astype(np.uint8))


def flank(s, panel, r, curtain=None, frame=(34, 35, 38), metal=(150, 154, 156), band=None):
    if band:
        s.box(panel, .42 if panel == "right" else 1.44, 10.30, 1.30, 2.50, band, 6)
    if panel == "left":
        edges = [(1.52, 2.74), (2.78, 3.98), (4.02, 5.20), (6.54, 7.74), (7.78, 8.98), (9.02, 10.20)]
        pane(s, "left", 5.44, 6.28, 1.44, 2.38, r, curtain, frame, False, metal)
    else:
        edges = [(1.60 + k * 1.407, 1.60 + k * 1.407 + 1.367) for k in range(6)]
        pane(s, "right", .52, 1.34, 1.22, 2.42, r, None, frame, True, metal)
    for a0, a1 in edges:
        pane(s, panel, a0, a1, 1.38, 2.42, r, curtain, frame, True, metal)


def common(s, body, r):
    dark = tuple(int(v * .62) for v in body)
    for panel in ("left", "right"):
        seams(s, panel, (3.35, 4.75, 6.6, 8.75, 9.9) if panel == "left" else (1.5, 3.35, 5.0, 6.6, 8.75, 9.9), .30, 1.28, dark)
        s.line(panel, [(0, 2.60), (LONG, 2.60)], dark, 1.5)
        s.line(panel, [(.1, .70), (LONG, .70)], dark, 1)
        for t in (2.33, 7.71):
            x, v = s.at(panel, t, .47)
            q = .60 * SIDE * SS
            s.d.arc((x - q, v - q, x + q, v + q), 180, 360, tuple(int(k * .45) for k in body), 5 * SS)
        # Side repeaters and the fuel flap.
        for t in (3.1, 6.95):
            s.box(panel, t, t + .09, .74, .79, (226, 140, 34), 2)
    s.box("right", 4.0, 4.34, .74, 1.0, None, 3, dark, 1.5)


def number6(r):
    grey, blue, red, line = (222, 223, 219), (139, 168, 190), (190, 52, 48), (58, 92, 140)
    s = Sheet(grey)
    for panel in ("left", "right"):
        s.box(panel, 0, LONG, 0, .92, blue)
        s.box(panel, 0, LONG, 1.02, 1.24, red)
        s.box(panel, 0, LONG, .985, 1.02, (238, 238, 232))
        s.box(panel, 0, LONG, .92, .985, line)
    common(s, grey, r)
    for panel in ("left", "right"):
        flank(s, panel, r, band=(34, 35, 37), metal=(92, 96, 98))
    doors(s, (92, 128, 160), r, leaf=(84, 118, 150))
    s.box("left", 5.27, 6.45, .30, 2.50, None, 4, (120, 124, 124), 2)
    for panel, t in (("left", 4.02), ("right", 5.3)):
        s.text(panel, t, .80, "৬ নং  মতিঝিল  বনানী", HAND, .20, (150, 30, 30), 1.1, .5)
    # Front: white face, red band broken by the plate, pale blue bumper.
    s.box("front", -1.3, 1.3, 0, .66, blue)
    s.box("front", -1.3, 1.3, 1.17, 1.31, red)
    s.box("front", -1.3, 1.3, 1.13, 1.17, line)
    windscreen(s)
    s.box("front", -1.10, 1.10, 2.50, 2.68, (236, 236, 230), 4)
    s.text("front", 0, 2.59, "৬ নম্বর   মতিঝিল  ফার্মগেট  বনানী", HEAVY, .115, (166, 26, 28))
    s.box("front", -.98, -.70, 2.16, 2.44, (232, 214, 60), 3)
    s.text("front", -.84, 2.30, "৬", HEAVY, .27, (24, 104, 62))
    grille(s, "front", -.42, .42, .72, 1.08, (38, 44, 48), 7, (206, 209, 206))
    lamps(s, (188, 50, 46))
    s.box("rear", -1.3, 1.3, 0, .92, blue)
    s.box("rear", -1.3, 1.3, 1.5, 1.70, red)
    rear(s, r, grey, blue)
    s.text("rear", 0, 1.60, "৬ নম্বর", HEAVY, .16, (246, 244, 236))
    return s, (30, 31, 33), (214, 214, 209), 1.0, .85


def taranga(r):
    white, red, purple = (232, 229, 222), (208, 62, 34), (98, 62, 158)
    s = Sheet(white)
    for panel in ("left", "right"):
        s.box(panel, 0, LONG, 0, .80, purple)
        s.box(panel, 0, LONG, .80, 1.00, red)
    common(s, white, r)
    for panel in ("left", "right"):
        flank(s, panel, r, metal=(176, 178, 176))
    doors(s, (206, 202, 196), r, leaf=(196, 190, 186))
    s.box("left", 5.27, 6.45, .30, 2.50, None, 4, (150, 146, 140), 2)
    s.text("left", 3.28, 1.155, "তরঙ্গ প্লাস", HAND, .33, (188, 28, 34), 2.0, 1.1)
    s.text("right", 5.0, 1.155, "তরঙ্গ প্লাস", HAND, .33, (188, 28, 34), 2.0, 1.1)
    for panel in ("left", "right"):
        s.text(panel, 8.75 if panel == "left" else 8.6, 1.16, "বিরতিহীন", HAND, .16, (64, 44, 122), 1.0, .6)
    s.box("front", -1.3, 1.3, 0, .66, purple)
    s.box("front", -1.3, 1.3, .66, .97, red)
    windscreen(s)
    s.box("front", -1.10, 1.10, 2.49, 2.68, (190, 30, 34), 4)
    s.text("front", 0, 2.585, "তরঙ্গ প্লাস", HEAVY, .17, (250, 246, 232))
    s.box("front", .28, 1.06, 1.42, 1.62, (244, 240, 226), 3)
    s.text("front", .67, 1.52, "মোহাম্মদপুর  বনশ্রী", HEAVY, .085, (34, 40, 120))
    s.text("front", 0, 1.14, "তরঙ্গ", HAND, .24, (188, 28, 34), 1.8, .9)
    grille(s, "front", -.46, .46, .72, .92, (34, 30, 34), 4, (178, 48, 28))
    lamps(s, (60, 40, 96))
    s.box("rear", -1.3, 1.3, 0, .80, purple)
    s.box("rear", -1.3, 1.3, .80, 1.00, red)
    rear(s, r, white, purple)
    s.text("rear", 0, 1.68, "তরঙ্গ প্লাস", HAND, .27, (188, 28, 34), 1.8, .9)
    return s, (34, 34, 36), (216, 211, 202), 1.05, 1.0


def brtc(r):
    pink, red, green = (202, 46, 138), (206, 34, 46), (18, 122, 96)
    s = Sheet(pink)
    for panel in ("left", "right"):
        s.box(panel, 1.42 if panel == "left" else .1, LONG, 1.02, 1.16, red)
        s.box(panel, 1.42 if panel == "left" else .1, LONG, .84, .98, green)
    common(s, pink, r)
    for panel in ("left", "right"):
        flank(s, panel, r, curtain=(216, 116, 128), band=(32, 33, 36), metal=(52, 54, 57))
    doors(s, (196, 38, 134), r, leaf=(206, 42, 142))
    s.box("left", 5.27, 6.45, .30, 2.50, None, 4, (138, 22, 92), 2.5)
    for panel, t in (("left", 4.35), ("right", 6.35)):
        s.box(panel, t - .47, t + .47, .80, 1.20, pink)
        s.text(panel, t, 1.0, "BRTC", LATIN, .33, (246, 246, 246), 1.2)
        grille(s, panel, 9.35, 9.95, .42, .80, (92, 14, 60), 8)
    windscreen(s)
    s.box("front", -1.12, 1.12, 2.40, 2.69, (18, 40, 38), 5)
    s.text("front", 0, 2.545, "মহিলা বাস সার্ভিস", HEAVY, .20, (246, 246, 242))
    # Chrome wing across the nose.
    s.shape("front", [(-.64, 1.045), (-.10, 1.03), (.10, 1.03), (.64, 1.045), (.64, 1.075), (.12, 1.095), (-.12, 1.095), (-.64, 1.075)], (206, 208, 212))
    x, v = s.at("front", 0, 1.063)
    s.d.ellipse((x - 26 * SS, v - 13 * SS, x + 26 * SS, v + 13 * SS), (222, 224, 228), (150, 152, 158), 2 * SS)
    grille(s, "front", -.50, .50, .62, .70, (96, 14, 64), 2)
    lamps(s, (92, 16, 64))
    rear(s, r, pink, pink, curtain=(216, 116, 128))
    s.box("rear", -1.3, 1.3, 1.86, 1.93, green)
    s.text("rear", 0, 1.62, "BRTC", LATIN, .22, (246, 246, 246), 1)
    return s, (192, 42, 130), (196, 44, 134), .38, 0


LIVERIES = {"local_number6": number6, "local_taranga": taranga, "local_brtc": brtc}


def paint(author):
    wheels = author.crop(WHEELS).resize((612, 354), Image.LANCZOS)
    for seed, (name, draw) in enumerate(LIVERIES.items()):
        r = random.Random(40 + seed)
        s, mirror, roof, dirt, rust = draw(r)
        x, y = ROOF_AT
        s.d.rectangle((0, y * SS, 1300 * SS, 2048 * SS), roof)
        for k in range(1, 9):
            s.d.line(((x + k * 146) * SS, y * SS, (x + k * 146) * SS, 2048 * SS), tuple(int(v * .82) for v in roof), 2 * SS)
        clean = s.im.resize((2048, 2048), Image.LANCZOS)
        sheet = seal(wear(clean, r, dirt, rust), clean)
        noise = np.random.default_rng(seed).normal(0, 7, (198, 1300, 1))
        top = np.asarray(sheet.crop((0, y, 1300, 2048)), float)
        streak = np.random.default_rng(seed + 9).normal(0, 1, (1, 65, 1)).repeat(20, 1).repeat(198, 0)
        sheet.paste(Image.fromarray((top * (1 - .04 * dirt * np.abs(streak)) * (1 - .14 * dirt) + noise).clip(0, 255).astype(np.uint8)), (0, y))
        dusty = np.asarray(wheels, float) * (1 - .22 * dirt) + np.array((118, 98, 74)) * .22 * dirt
        sheet.paste(Image.fromarray(dusty.astype(np.uint8)), WHEELS_AT)
        a, b = SWATCH["mirror"]
        sheet.paste(mirror, (a, b, a + 60, b + 60))
        sheet.save(ROOT / f"assets/traffic/buses/{name}.jpg", quality=91, subsampling=0)
        print(name, (ROOT / f"assets/traffic/buses/{name}.jpg").stat().st_size // 1024, "KB")


if __name__ == "__main__":
    paint(model(Path(sys.argv[1])))
