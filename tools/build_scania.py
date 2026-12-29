#!/usr/bin/env python3
"""The Scania coach, and a shorter Dhaka city bus made from it: python3 tools/build_scania.py scania_touring_2026.glb

Thinning the original's half a million faces tore it. Instead its outer surface is measured from six sides
(tools/ortho.c) and a closed shell is laid over it; what those views show becomes the coach's sheet.
The city bus is the same surface with three slices taken out: the tag axle, one window bay and part of the hold.
Road metres throughout: z runs backwards from the front axle, y up from the road, x across (left is negative).
"""
import ctypes, subprocess, sys, tempfile
from pathlib import Path
import cv2
import numpy as np
from PIL import Image
sys.path.insert(0, str(Path(__file__).parent))
import import_fleet as fleet
import build_local_bus as local

ROOT = Path(__file__).resolve().parent.parent
RES = 200                       # pixels per metre of the measured views
LOW, HIGH = np.array([-1.40, 0., -2.80]), np.array([1.40, 3.80, 11.40])
GLASS = {"GL_Glass_25_transparent_3mm", "GL_Glass_30_transparent_3mm", "glas_clear", "TV_Curtain", "sun_Net", "GL_Glass_25_transparent_3mm_withOpacityMap2", "GL_Glass_25_transparent_3mm_1"}
ARCH, AXLE_Y = .56, .50
SHELL, PAINTED = 19, 20


class Bus:
    def __init__(self, name, cuts, drop, axles, sill=.30):
        self.name, self.cuts, self.drop, self.axles, self.sill = name, cuts, drop, axles, sill
        self.front, self.back = -2.665, self.shorter(11.165)
        self.mid = (self.front + self.back) / 2
        self.long = self.back - self.front
        self.top = 3.64 - (drop[1] - drop[0])

    def shorter(self, z):
        return z - sum(np.clip(z - a, 0, b - a) for a, b in self.cuts)

    def source_z(self, z):
        z = np.array(z, float)
        for a, b in sorted(self.cuts):
            z = np.where(z > a, z + (b - a), z)
        return z

    def source_y(self, y):
        a, b = self.drop
        return np.where(np.asarray(y) > a, np.asarray(y) + (b - a), y)


COACH = Bus("scania", [], (9., 9.), [(0., "front_0"), (6.50, "rear_1"), (7.89, "rear_2")])
CITY = Bus("dhaka_bus", [(4.35, 5.65), (7.16, 8.55)], (1.24, 1.50), [(0., "front_0"), (5.20, "rear_1")])
HIGHWAY = Bus("highway_bus", [(7.16, 8.55)], (1.24, 1.36), [(0., "front_0"), (6.50, "rear_1")])
# How far each is taken from the Scania's own flat face: bow, lean, brow, lip (see bend() in build_local_bus.py).
SHAPE = {"dhaka_bus": (.36, .16, .09, .06), "highway_bus": (.30, .14, .04, .05)}


def original(path):
    p, _, m, mats, _ = fleet.load(path)
    p = np.stack([-p[..., 0] * .93 + .135, p[..., 1] * .93 + .75, -p[..., 2] * .93], -1)
    names = [k["name"] for k in mats]
    keep = ~np.isin(m, [i for i, n in enumerate(names) if n in ("Front_wheel", "Back_wheels")])
    colour = np.array([np.clip(k.get("pbrMetallicRoughness", {}).get("baseColorFactor", [.2, .2, .2])[:3], 0, 1) for k in mats]) ** (1 / 2.2)
    colour = np.maximum(colour, .125)
    for i, n in enumerate(names):
        if n in GLASS:
            colour[i] = 0
        elif n in ("Taillight_acrylic_texture",):
            colour[i] = (.72, .05, .04)
        elif "RAL9016" in n or n in ("RAL_7047_Guess", "paint_white_uni", "PL_White_Pearl_82_0_-1", "Light_GRAY_170042"):
            colour[i] = .94
    return p[keep], colour[m[keep]]


def views(p, colour):
    """Outward distance and colour, seen from each side."""
    binary = Path(tempfile.gettempdir()) / "ortho.so"
    subprocess.run(["gcc", "-O3", "-march=native", "-shared", "-fPIC", str(Path(__file__).parent / "ortho.c"), "-o", str(binary), "-lm"], check=True)
    tool, f = ctypes.CDLL(str(binary)).ortho, ctypes.POINTER(ctypes.c_float)
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    normal = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    normal = np.abs(normal) / np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-9)
    result = {}
    for name, u, v, d, a, b, axis in (("left", z, y, -x, 2, 1, 0), ("right", z, y, x, 2, 1, 0), ("front", x, y, -z, 0, 1, 2), ("rear", x, y, z, 0, 1, 2), ("roof", z, x, y, 2, 0, 1)):
        w, h = int((HIGH[a] - LOW[a]) * RES), int((HIGH[b] - LOW[b]) * RES)
        t = np.ascontiguousarray(np.stack([u, v, d], -1), np.float32)
        depth, who = np.full((h, w), -99, np.float32), np.full((h, w), -1, np.int32)
        tool(t.ctypes.data_as(f), len(t), ctypes.c_float(LOW[a]), ctypes.c_float(LOW[b]), ctypes.c_float(RES), w, h, depth.ctypes.data_as(f), who.ctypes.data_as(ctypes.POINTER(ctypes.c_int)))
        skin = depth.copy()
        # Joints between panels are not part of the shape.
        k = np.ones((19, 19), np.uint8)
        skin = cv2.erode(cv2.dilate(skin, k), k)
        k = np.ones((13, 13), np.uint8)
        skin = np.where(skin < -50, skin, np.minimum(skin, cv2.dilate(cv2.erode(skin, k), k) + .012))
        shade = .80 + .20 * normal[who, axis] if name != "roof" else .86 + .14 * normal[who, axis]
        gap = np.clip((np.where(skin < -50, depth, skin) - depth - .006) / .05, 0, 1)
        look = colour[who] * (shade * (1 - .72 * gap))[..., None]
        # Glass stays pure black; everything else must not be taken for glass.
        solid = colour[who].max(-1) > 0
        look = np.where(solid[..., None], np.maximum(look, .125), 0)
        look[who < 0] = .16
        light = np.where(solid & (who >= 0), shade * (1 - .72 * gap), 1.)
        result[name] = dict(depth=depth, skin=skin, look=look.astype(np.float32), light=light.astype(np.float32), u0=LOW[a], v0=LOW[b])
    # Behind the wheels the flank simply runs on downwards.
    for name in ("left", "right"):
        s = result[name]["skin"]
        for at in (0., 6.50, 7.89):
            for col in range(int((at - .66 - LOW[2]) * RES), int((at + .66 - LOW[2]) * RES)):
                s[: int(1.12 * RES), col] = s[int(1.14 * RES), col]
        s[: int(.42 * RES)] = np.maximum(s[: int(.42 * RES)], s[int(.44 * RES)][None])
    # The bumpers' lower lips, likewise.
    for name in ("front", "rear"):
        s = result[name]["skin"]
        s[: int(.46 * RES)] = np.maximum(s[: int(.46 * RES)], s[int(.48 * RES)][None] - .03)
    return result


def read(view, layer, u, v):
    a = view[layer]
    u, v = np.broadcast_arrays(np.asarray(u, np.float32), np.asarray(v, np.float32))
    n = 4096
    fit = lambda k, low: np.resize(((k.ravel() - low) * RES - .5).astype(np.float32), -(-k.size // n) * n).reshape(-1, n)
    out = cv2.remap(a, fit(u, view["u0"]), fit(v, view["v0"]), cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
    return out.reshape((-1,) + a.shape[2:])[: u.size].reshape(u.shape + a.shape[2:])


def within(bus, seen, q):
    x, y, z = q[..., 0], bus.source_y(q[..., 1]), bus.source_z(q[..., 2])
    return ((-x <= read(seen["left"], "skin", z, y)) & (x <= read(seen["right"], "skin", z, y)) & (y <= read(seen["roof"], "skin", z, x))
            & (-z <= read(seen["front"], "skin", x, y)) & (z <= read(seen["rear"], "skin", x, y)))


def shell(bus, seen):
    """A box whose every grid point is pulled in along a line until it meets the measured surface."""
    zs = [bus.front - .15] + [bus.front + k for k in (.10, .24, .42, .66, .95, 1.30, 1.62)]
    for at, _ in bus.axles:
        zs += [at + ARCH * np.sin(a) for a in np.linspace(-np.pi / 2, np.pi / 2, 11)]
    step = np.arange(bus.front + 3.6, bus.back - 1.2, .62)
    zs += [s for s in step if all(abs(s - at) > ARCH + .16 for at, _ in bus.axles)]
    zs += [bus.back - k for k in (1.15, .75, .45, .24, .10)] + [bus.back + .15]
    zs = np.array(sorted(zs))
    zs = zs[np.r_[True, np.diff(zs) > .02]]
    ys = np.array([bus.sill, 1.12, 1.32, 1.62, 1.95, 2.30, bus.top - .76, bus.top - .52, bus.top - .36, 3.8 - (3.64 - bus.top)]) if bus is not COACH else np.array([bus.sill, 1.12, 1.42, 1.80, 2.19, 2.60, 2.95, 3.14, 3.30, 3.8])
    xs = np.array([-1.4, -1.16, -1.0, -.78, -.42, 0., .42, .78, 1.0, 1.16, 1.4])
    floor = np.full(len(zs), bus.sill)
    for at, _ in bus.axles:
        near = np.abs(zs - at) < ARCH + 1e-6
        floor[near] = np.maximum(bus.sill, AXLE_Y + np.sqrt(np.maximum(ARCH ** 2 - (zs[near] - at) ** 2, 0)))

    def pull(s):
        a = np.stack([np.clip(s[..., 0], -.72, .72), np.minimum(s[..., 1], 2.7 if bus is COACH else bus.top - .93), np.clip(s[..., 2], bus.front + .85, bus.back - .5)], -1)
        steps = np.linspace(0, 1, 400)
        ok = np.stack([within(bus, seen, a + (s - a) * k) for k in steps])
        first = np.argmin(ok, 0)
        first[ok.all(0)] = 399
        lo, hi = steps[np.maximum(first - 1, 0)], steps[first]
        for _ in range(12):
            m = (lo + hi) / 2
            good = within(bus, seen, a + (s - a) * m[..., None])
            lo, hi = np.where(good, m, lo), np.where(good, hi, m)
        return a + (s - a) * lo[..., None]

    grid = lambda *axes: np.stack(np.meshgrid(*axes, indexing="ij"), -1)
    faces = {}

    def quads(name, g, flip):
        a, b, c, d = g[:-1, :-1], g[1:, :-1], g[1:, 1:], g[:-1, 1:]
        t = np.concatenate([np.stack([a, b, c], -2).reshape(-1, 3, 3), np.stack([a, c, d], -2).reshape(-1, 3, 3)])
        faces[name] = t[:, ::-1] if flip else t

    for name, x, flip in (("left", -1.4, False), ("right", 1.4, True)):
        s = grid(zs, ys)
        g = np.stack([np.full(s.shape[:2], x), s[..., 1], s[..., 0]], -1)
        g[:, 0, 1] = floor
        g = pull(g)
        g[1:-1, 0, 2] = zs[1:-1]
        # The skirt hangs straight down; at the corners it must not flare.
        g[:, 0, 0] = np.sign(x) * np.minimum(np.abs(g[:, 0, 0]), np.abs(g[:, 1, 0]))
        for k in list(range(5)) + list(range(len(zs) - 4, len(zs))):
            g[k, 0, 2] = g[k, 1, 2]
        quads(name, g, flip)
        if name == "left":
            edge_l = g
        else:
            edge_r = g
    for name, z, flip in (("front", zs[0], True), ("rear", zs[-1], False)):
        s = grid(xs, ys)
        g = pull(np.stack([s[..., 0], s[..., 1], np.full(s.shape[:2], z)], -1))
        g[:, 0, 2] = g[:, 1, 2]
        k = 0 if name == "front" else -1
        g[0], g[-1] = edge_l[k], edge_r[k]
        quads(name, g, flip)
        if name == "front":
            edge_f = g
        else:
            edge_b = g
    s = grid(zs, xs)
    g = pull(np.stack([s[..., 1], np.full(s.shape[:2], ys[-1]), s[..., 0]], -1))
    g[:, 0], g[:, -1], g[0], g[-1] = edge_l[:, -1], edge_r[:, -1], edge_f[:, -1], edge_b[:, -1]
    quads("roof", g, False)
    # Inside the arches and under the floor: plain dark sheets.
    dark = []
    for edge in (edge_l, edge_r):
        rim = edge[:, 0]
        deep = rim.copy()
        deep[:, 0] = np.sign(rim[:, 0]) * .60
        deep[:, 1] = rim[:, 1] + .01
        a, b, c, d = rim[:-1], rim[1:], deep[1:], deep[:-1]
        t = np.concatenate([np.stack([a, b, c], 1), np.stack([a, c, d], 1)])
        dark += [t, t[:, ::-1]]
    x, y0, y1, z0, z1 = .66, bus.sill + .02, 1.15, bus.front + .30, bus.back - .30
    c = np.array([[sx * x, sy, sz] for sx in (-1, 1) for sy in (y0, y1) for sz in (z0, z1)])
    for q in ((0, 1, 5, 4), (0, 2, 3, 1), (4, 5, 7, 6), (0, 4, 6, 2), (1, 3, 7, 5)):
        t = np.stack([c[[q[0], q[1], q[2]]], c[[q[0], q[2], q[3]]]])
        dark += [t, t[:, ::-1]]
    return faces, np.concatenate(dark)


def layout(bus):
    """Where each panel lies on the 2048 sheet; also sets up the drawing tools of build_local_bus."""
    side = 2040 / (bus.long + .02)
    strip = int(bus.top * side) + 6
    end = min(250., (2048 - 2 * strip - 12) / bus.top)
    below = 2 * strip + 4
    wide = int(2.6 * end)
    spots = {"front": (0, below), "rear": (wide + 4, below), "roof": (2 * wide + 12, below), "swatch": (2 * wide + 12, below + 230)}
    roof = (2040 - spots["roof"][0]) / bus.long

    def place(panel, p):
        t, y, x = p[..., 0], p[..., 1], p[..., 2]
        if panel in ("left", "right"):
            return np.stack([(t if panel == "left" else bus.long - t) * side + 4, (bus.top - y) * side + (strip if panel == "right" else 0)], -1)
        if panel in ("front", "rear"):
            return np.stack([(1.3 - x if panel == "front" else x + 1.3) * end + spots[panel][0], (bus.top - y) * end + spots[panel][1]], -1)
        return np.stack([t * roof + spots["roof"][0], (x + 1.35) * 78 + spots["roof"][1] + 4], -1)

    local.place, local.SIDE, local.END, local.LONG, local.TOP = place, side, end / .92, bus.long, bus.top
    return dict(side=side, end=end, strip=strip, spots=spots, roof=roof, place=place)


# Lamps and plates: panel -> (what, across0, across1, y0, y1); across is x on the ends.
ZONES = {
    "scania": {"front": [("lamp", -1.12, -.66, .90, 1.14), ("lamp", .66, 1.12, .90, 1.14), ("plate", -.26, .26, .42, .58)],
               "rear": [("lamp", -1.17, -1.00, .92, 2.40), ("lamp", 1.00, 1.17, .92, 2.40), ("plate", -.26, .26, .66, .82)]},
    "dhaka_bus": {"front": [("lamp", -1.12, -.66, .76, .98), ("lamp", .66, 1.12, .76, .98), ("plate", -.29, .29, .37, .55)],
                  "rear": [("lamp", -1.12, -.90, .92, 1.34), ("lamp", .90, 1.12, .92, 1.34), ("plate", -.29, .29, .62, .80)]},
}
ZONES["highway_bus"] = ZONES["dhaka_bus"]


def arm(side, bus):
    """The big mirror on a curved arm that every Dhaka coach carries."""
    a, b, c, d = (np.array(k, float) for k in ((side * .84, bus.top - .45, bus.front + 1.0), (side * 1.16, bus.top - .28, bus.front + .22), (side * 1.34, bus.top - .40, bus.front - .16), (side * 1.34, bus.top - .76, bus.front - .18)))
    rings = []
    for t in np.linspace(0, 1, 9):
        m = (1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t * t * c + t ** 3 * d
        way = 3 * (1 - t) ** 2 * (b - a) + 6 * (1 - t) * t * (c - b) + 3 * t * t * (d - c)
        way /= np.linalg.norm(way)
        u = np.cross(way, (side, 0, 0))
        u /= np.linalg.norm(u)
        v = np.cross(way, u)
        thick = .085 - .035 * t
        rings.append([m + (u * np.cos(k) * 1.5 + v * np.sin(k)) * thick * .62 for k in np.linspace(0, 2 * np.pi, 7)[:-1]])
    rings = np.array(rings)
    out = []
    for i in range(len(rings) - 1):
        for k in range(6):
            n = (k + 1) % 6
            out += [[rings[i, k], rings[i + 1, k], rings[i + 1, n]], [rings[i, k], rings[i + 1, n], rings[i, n]]]
    # Housing: a rounded slab, its glass looking back at the driver.
    middle, size = np.array([side * 1.34, bus.top - 1.02, bus.front - .16]), np.array([.12, .27, .055])
    outline = [(np.sign(np.cos(k)) * abs(np.cos(k)) ** .55, np.sign(np.sin(k)) * abs(np.sin(k)) ** .55) for k in np.linspace(0, 2 * np.pi, 13)[:-1]]
    near = [middle + size * (p, q, 1) for p, q in outline]
    far = [middle + size * (p * .8, q * .86, -1) for p, q in outline]
    glass = []
    for k in range(12):
        n = (k + 1) % 12
        out += [[near[k], far[k], far[n]], [near[k], far[n], near[n]], [far[k], middle + size * (0, 0, -1.15), far[n]]]
        glass += [[near[k], near[n], middle + size * (0, 0, 1)]]
    out, glass = np.array(out), np.array(glass)
    fix = lambda t: np.concatenate([t, t[:, ::-1]])
    return fix(out), fix(glass)


def wheels(bus, budget):
    """The wheels of the first conversion were sound; they are taken over from it."""
    import json, struct
    source = Path(__file__).parent / "scania_wheels.npz"
    data = np.load(source)
    parts = []
    for at, label in bus.axles:
        for s in "lr":
            key = f"wheel_{label}{s}"
            part = {n: data[f"{key}_{n}"].astype(float if n in "PCX" else int) for n in "PCKX"}
            n = len(part["P"])
            part.update(U=np.zeros((n, 3, 2)), B=np.tile([0., 0, 1, 1], (n, 1)), G=np.zeros(n, int))
            # Road dust takes the shine off the discs.
            part["C"] = np.where(part["K"][:, None] == fleet.METAL, part["C"] * (.60, .585, .56), part["C"])
            if budget:
                part = fleet.thin_piece(part, budget, (3, 4), .02)
            hub = np.array([data[f"{key}_hub"][0], data[f"{key}_hub"][1], at - bus.mid])
            if len(bus.axles) == 2 and label == "rear_1":
                hub[0] = np.sign(hub[0]) * abs(hub[0])
            parts.append((key, hub, part))
    return parts


def build(bus, seen):
    plan = layout(bus)
    faces, dark = shell(bus, seen)
    sets = {n: [] for n in "PUBCKX"}

    def add(p, sheet, tone, kind, extra=0.):
        n = len(p)
        sets["P"].append(p - (0, 0, bus.mid))
        sets["U"].append(np.broadcast_to(np.asarray(sheet, float), (n, 3, 2)) / 2048)
        sets["B"].append(np.tile([0., 0, 1, 1], (n, 1)))
        sets["C"].append(np.tile(np.asarray(tone, float), (n, 1)))
        sets["K"].append(np.broadcast_to(kind, n).astype(int).copy())
        sets["X"].append(np.broadcast_to(np.asarray(extra, float), n).copy())

    for name, t in faces.items():
        q = np.stack([t[..., 2] - bus.front, t[..., 1], t[..., 0]], -1)
        zones = ZONES[bus.name].get(name, [])
        for _, a0, a1, y0, y1 in zones:
            for ax, at in ((2, a0), (2, a1), (1, y0), (1, y1)):
                q = local.split(q, ax, at)
        shape = SHAPE.get(bus.name)
        if shape:
            q = local.bend(q, bus.long, bus.top, *shape)[0]
        sheet, kind, m = plan["place"](name, q), np.full(len(q), PAINTED if bus is COACH else SHELL), q.mean(1)
        for what, a0, a1, y0, y1 in zones:
            here = (m[:, 2] > a0) & (m[:, 2] < a1) & (m[:, 1] > y0) & (m[:, 1] < y1)
            if what == "lamp":
                kind[here] = fleet.HEAD if name == "front" else fleet.TAIL
            else:
                kind[here] = fleet.PLATE
                across = (a1 - q[here][..., 2]) if name == "front" else (q[here][..., 2] - a0)
                sheet[here] = np.stack([across / (a1 - a0), (y1 - q[here][..., 1]) / (y1 - y0)], -1) * 2048
        if shape:
            q = local.warp(q, bus.long, bus.top, *shape)
        add(np.stack([q[..., 2], q[..., 1], q[..., 0] + bus.front], -1), sheet, (1, 1, 1), kind, .3)
    if bus is not COACH:
        d = np.stack([dark[..., 2] - bus.front, dark[..., 1], dark[..., 0]], -1)
        d = local.warp(d, bus.long, bus.top, *SHAPE[bus.name])
        dark = np.stack([d[..., 2], d[..., 1], d[..., 0] + bus.front], -1)
    add(dark, (0, 0), (.10, .10, .105), fleet.BLACK)
    if bus is COACH:
        # The same horn mirrors, hung from the corners of the roof.
        for side in (-1, 1):
            body, glass = arm(side, bus)
            x, y = plan["spots"]["swatch"]
            add(body, (x + 30, y + 30), (1, 1, 1), PAINTED)
            add(glass, (0, 0), (.62, .66, .70), fleet.METAL)
    if bus is not COACH:
        top = faces["roof"].reshape(-1, 3)
        ridge = top[np.abs(top[:, 0]) < .1]
        ridge = ridge[np.argsort(ridge[:, 2])]
        q = local.domes(bus.long, lambda t: np.interp(t + bus.front, ridge[:, 2], ridge[:, 1]))
        add(np.stack([local.warp(q, bus.long, bus.top, *SHAPE[bus.name])[..., k] + (bus.front if k == 0 else 0) for k in (2, 1, 0)], -1), plan["place"]("roof", q), (1, 1, 1), SHELL)
        for side in (-1, 1):
            body, glass = arm(side, bus)
            x, y = plan["spots"]["swatch"]
            add(body, (x + 30, y + 30), (1, 1, 1), SHELL)
            add(glass, (0, 0), (.62, .66, .70), fleet.METAL)
    body = {n: np.concatenate(v) for n, v in sets.items()}
    body["G"] = np.zeros(len(body["P"]), int)
    parts = wheels(bus, 0 if bus is COACH else 760)
    far = {n: np.concatenate([body[n]] + [fleet.thin_piece(part, 180, (3, 4, 6), .04)[n] for _, _, part in parts]) for n in body}
    # wheels_static is one mesh about the vehicle's own origin.
    count = len(body["P"])
    for _, hub, part in parts:
        n = len(fleet.thin_piece(part, 180, (3, 4, 6), .04)["P"])
        far["P"][count:count + n] = far["P"][count:count + n] + hub
        count += n
    for _, hub, part in parts:
        part["P"] = part["P"] + hub
    parts += [("body", np.zeros(3), body), ("wheels_static", np.zeros(3), far)]
    for _, _, part in parts:
        part["S"] = part["U"]
    size = fleet.write(ROOT / f"assets/traffic/{bus.name}.glb", parts, None, {"source": "Scania Touring (2026) by geyges, reshaped by tools/build_scania.py"})
    v = np.concatenate([body["P"][body["K"] >= SHELL].reshape(-1, 3)])
    print(bus.name, "body", len(body["P"]), "far", len(far["P"]), "wheels", [(n, h.round(3).tolist(), len(d["P"])) for n, h, d in parts[:-2]], "KB", size // 1024, "low", v.min(0).round(2), "high", v.max(0).round(2), "sheet", {k: (np.round(w, 1).tolist() if not callable(w) else "") for k, w in plan.items() if k != "spots"}, plan["spots"])
    for kind in (fleet.HEAD, fleet.TAIL):
        w = body["P"][body["K"] == kind].reshape(-1, 3)
        print("lamp", kind, len(w) // 3, np.abs(w).mean(0).round(3))
    return plan


def bake(bus, seen, plan, layer):
    """The measured views laid out as this bus's sheet."""
    out = np.full((2048, 2048) + ((3,) if layer == "look" else ()), .16 if layer == "look" else 1., np.float32)
    top = bus.top
    for name in ("left", "right"):
        h = plan["strip"] - 2
        t, y = np.meshgrid((np.arange(2048) + .5 - 4) / plan["side"], top - (np.arange(h) + .5) / plan["side"])
        t = t if name == "left" else bus.long - t
        at = plan["strip"] if name == "right" else 0
        out[at:at + h] = read(seen[name], layer, bus.source_z(np.clip(t, 0, bus.long) + bus.front), bus.source_y(y))
    for name in ("front", "rear"):
        x0, y0 = plan["spots"][name]
        w, h = int(2.6 * plan["end"]), min(int(top * plan["end"]), 2048 - y0)
        x, y = np.meshgrid((np.arange(w) + .5) / plan["end"] - 1.3, top - (np.arange(h) + .5) / plan["end"])
        out[y0:y0 + h, x0:x0 + w] = read(seen[name], layer, -x if name == "front" else x, bus.source_y(y))
    x0, y0 = plan["spots"]["roof"]
    t, x = np.meshgrid((np.arange(2048 - x0) + .5) / plan["roof"], (np.arange(218) + .5 - 4) / 78 - 1.35)
    out[y0:y0 + 218, x0:] = read(seen["roof"], layer, bus.source_z(np.clip(t, 0, bus.long) + bus.front), x)
    return out


def coach_sheet(seen, plan):
    a = bake(COACH, seen, plan, "look")
    image = Image.fromarray((a.clip(0, 1) * 255).round().astype(np.uint8))
    s = local.Sheet.__new__(local.Sheet)
    from PIL import ImageDraw
    s.im, s.SS = image.resize((2048 * local.SS, 2048 * local.SS), Image.LANCZOS), local.SS
    s.d = ImageDraw.Draw(s.im)
    lens(s, COACH.name)
    a = np.asarray(s.im.resize((2048, 2048), Image.LANCZOS)).copy()
    # Glass exactly black, the rest safely above it.
    pane = a.max(2) < 14
    a = np.maximum(a, 30)
    a[pane] = 0
    x, y = plan["spots"]["swatch"]
    a[y:y + 60, x:x + 60] = 236
    Image.fromarray(a).save(ROOT / "assets/traffic/buses/scania.jpg", quality=92, subsampling=0)
    return a


def shohagh_sheet(coach, name="shohagh"):
    """The coach in the dress of the photographs: white, great outlined name, a maned head at the tail, gilt headboard."""
    s = local.Sheet.__new__(local.Sheet)
    from PIL import ImageDraw
    s.im = Image.fromarray(coach).resize((2048 * local.SS, 2048 * local.SS), Image.LANCZOS)
    s.d, s.facing = ImageDraw.Draw(s.im), True
    import paint_dhaka_bus as brush
    brush.shohagh(s)
    a = np.asarray(s.im.resize((2048, 2048), Image.LANCZOS)).copy()
    pane = a.max(2) < 14
    a = np.maximum(a, 30)
    a[pane] = 0
    Image.fromarray(a).save(ROOT / f"assets/traffic/buses/{name}.jpg", quality=93, subsampling=0)


def lens(s, name):
    for what, a0, a1, y0, y1 in ZONES[name]["front"]:
        if what != "lamp":
            continue
        area = s.box("front", a0, a1, y0, y1, (34, 36, 38), 8)
        w, h = area[2] - area[0], area[3] - area[1]
        inner = a0 < 0
        for f, ink, k in ((.80, (226, 230, 232), .40), (.48, (214, 220, 224), .36), (.17, (230, 140, 36), .26)):
            f = f if not inner else 1 - f
            x, y, q = area[0] + w * f, area[1] + h / 2, h * k
            s.d.ellipse((x - q, y - q, x + q, y + q), ink, (120, 124, 128), 3)
            s.d.ellipse((x - q * .5, y - q * .5, x + q * .5, y + q * .5), tuple(int(v * .84) for v in ink))
    for what, a0, a1, y0, y1 in ZONES[name]["rear"]:
        if what != "lamp":
            continue
        s.box("rear", a0, a1, y0, y1, (36, 34, 34), 6)
        n = 5 if y1 - y0 > 1 else 3
        for k in range(n):
            u0, u1 = y0 + (y1 - y0) * (k + .10) / n, y0 + (y1 - y0) * (k + .90) / n
            s.box("rear", a0 + .02, a1 - .02, u0, u1, (228, 142, 34) if k == n // 2 else (190, 26, 22), 6)


def main(path):
    seen = views(*original(path))
    plan = build(COACH, seen)
    shohagh_sheet(coach_sheet(seen, plan))
    plan = build(CITY, seen)
    import paint_dhaka_bus
    paint_dhaka_bus.paint(CITY, plan, bake(CITY, seen, plan, "light"), paint_dhaka_bus.CITY)
    plan = build(HIGHWAY, seen)
    paint_dhaka_bus.paint(HIGHWAY, plan, bake(HIGHWAY, seen, plan, "light"), paint_dhaka_bus.HIGHWAY)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
