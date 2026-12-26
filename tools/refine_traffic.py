#!/usr/bin/env python3
"""Repair the converted traffic models in place: python3 tools/refine_traffic.py [name ...]

The conversion averaged normals over unrelated faces, so doors and bus sides reflected like crumpled
foil. Shading is rebuilt from the geometry: faces meeting at less than CREASE share a normal weighted
by area, sharper edges stay sharp. Lamp discs and indicator blocks that had been stuck in front of
models with lenses of their own are dropped; the outer end of the artist's lens becomes the
indicator. Wheel openings had been cut by dropping whole triangles; a painted arch in the shape of
the surrounding panel closes the torn edge. The truck chassis gets a timber cargo body of our own.
Artists' UVs and textures are not touched. Safe to run again."""
import json, struct, sys
from pathlib import Path
import numpy as np

CREASE = 34.0
FOLDER = Path(__file__).resolve().parent.parent / "assets/traffic"
MODELS = ("accent altima azera camry commuter cruiser etalon etalon655 hiace kamaz march master prius quest "
          "sonata town_bus toyota_local toyota_rack voyager").split()
ARCHED = "accent altima azera camry commuter hiace march master prius sonata voyager".split()
TYPES = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
PARTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def read(path):
    raw = path.read_bytes()
    size = struct.unpack("<I", raw[12:16])[0]
    return json.loads(raw[20:20 + size]), raw[28 + size:]


def values(doc, blob, index):
    a = doc["accessors"][index]
    view = doc["bufferViews"][a["bufferView"]]
    kind, parts = np.dtype(TYPES[a["componentType"]]), PARTS[a["type"]]
    start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = view.get("byteStride", 0) or kind.itemsize * parts
    table = np.lib.stride_tricks.as_strided(np.frombuffer(blob, np.uint8, offset=start), (a["count"], kind.itemsize * parts), (stride, 1))
    return np.frombuffer(table.tobytes(), kind).reshape(-1, parts).copy()


def shade(corners, groups):
    """Area-weighted normals per corner; only faces of one group within the crease angle blend."""
    count = len(corners)
    flat = np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])
    area = np.linalg.norm(flat, axis=1)
    unit = flat / np.maximum(area, 1e-12)[:, None]
    keys = np.concatenate([np.rint(corners.reshape(-1, 3) * 4000), np.repeat(groups, 3)[:, None]], 1).astype(np.int64)
    _, spot = np.unique(keys, axis=0, return_inverse=True)
    spot = spot.ravel()
    order = np.argsort(spot, kind="stable")
    starts = np.searchsorted(spot[order], np.arange(spot.max() + 2))
    limit = np.cos(np.radians(CREASE))
    # Slivers left by decimation follow their larger neighbours before anything is averaged.
    for step in range(3):
        result = np.zeros((count * 3, 3))
        for g in range(len(starts) - 1):
            who = order[starts[g]:starts[g + 1]]
            face = who // 3
            blend = (unit[face] @ unit[face].T > limit) * area[face]
            result[who] = blend @ unit[face]
        result /= np.maximum(np.linalg.norm(result, axis=1), 1e-12)[:, None]
        if step == 2:
            break
        mean = result.reshape(-1, 3, 3).sum(1)
        mean /= np.maximum(np.linalg.norm(mean, axis=1), 1e-12)[:, None]
        small = (area < np.median(area) * 0.6)[:, None]
        unit = np.where(small, mean, unit)
    bad = np.linalg.norm(result, axis=1) < 0.5
    result[bad] = np.repeat(unit, 3, 0)[bad]
    return result


def shells(corners, mask):
    """Connected pieces among the masked triangles, as index arrays."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    faces = np.flatnonzero(mask)
    if not len(faces):
        return []
    _, spot = np.unique(np.rint(corners[faces].reshape(-1, 3) * 2000).astype(np.int64), axis=0, return_inverse=True)
    spot = spot.ravel().reshape(-1, 3)
    size = spot.max() + 1
    rows, cols = spot[:, [0, 1]].ravel(), spot[:, [1, 2]].ravel()
    _, label = connected_components(coo_matrix((np.ones(len(rows)), (rows, cols)), (size, size)), False)
    label = label[spot[:, 0]]
    return [faces[label == k] for k in np.unique(label)]


def panel(point, tri, outer):
    """Outermost paint on one side at a point of the side view: (x, triangle, weights) or None."""
    a, b, c = tri[:, 0, 1:], tri[:, 1, 1:], tri[:, 2, 1:]
    d = (b[:, 1] - c[:, 1]) * (a[:, 0] - c[:, 0]) + (c[:, 0] - b[:, 0]) * (a[:, 1] - c[:, 1])
    d = np.where(np.abs(d) < 1e-12, np.nan, d)
    u = ((b[:, 1] - c[:, 1]) * (point[0] - c[:, 0]) + (c[:, 0] - b[:, 0]) * (point[1] - c[:, 1])) / d
    v = ((c[:, 1] - a[:, 1]) * (point[0] - c[:, 0]) + (a[:, 0] - c[:, 0]) * (point[1] - c[:, 1])) / d
    w = 1 - u - v
    hit = np.flatnonzero((u >= -1e-6) & (v >= -1e-6) & (w >= -1e-6))
    if not len(hit):
        return None
    x = np.abs(u[hit] * tri[hit, 0, 0] + v[hit] * tri[hit, 1, 0] + w[hit] * tri[hit, 2, 0])
    if x.max() < outer * 0.80:
        return None
    k = hit[x.argmax()]
    return x.max(), k, (u[k], v[k], w[k])


def arches(data, wheels):
    """Painted wheel arches over the torn openings, shaped by the panels around them."""
    corners = data["POSITION"].astype(np.float64)
    code = np.rint(data["TEXCOORD_1"][:, 0, 0]).astype(int)
    paint = np.isin(code, (0, 10, 12))
    outer = np.percentile(np.abs(corners[paint][:, :, 0]), 97)
    # The torn liner stands outside the panels here and there; tuck it behind the new arch.
    for hub, radius in wheels:
        for t in np.flatnonzero((code == 1) & (corners[:, :, 0].mean(1) * np.sign(hub[0]) > outer * 0.55)):
            away = np.hypot(corners[t, :, 1] - hub[1], corners[t, :, 2] - hub[2])
            if away.max() < radius * 1.9 and away.min() < radius * 1.5 and corners[t, :, 1].min() > 0.1:
                corners[t, :, 0] -= np.sign(hub[0]) * 0.09
    data["POSITION"] = corners.astype(np.float32)
    others = {s: corners[np.isin(code, (2, 3, 5, 6, 7, 8)) & (corners[:, :, 0].mean(1) * s > outer * 0.55)] for s in (-1.0, 1.0)}
    extra = {n: [] for n in data}
    for hub, radius in wheels:
        side = np.sign(hub[0])
        pick = np.flatnonzero(paint & (corners[:, :, 0].mean(1) * side > outer * 0.6) & (np.abs(corners[:, :, 2].mean(1) - hub[2]) < radius * 3))
        if len(pick) < 8:
            continue
        tri = corners[pick]
        rings = [radius * 1.10, radius * 1.22, radius * 1.36, radius * 1.52, radius * 1.74]
        steps = 36
        grid = {}
        for i in range(steps + 1):
            turn = np.radians(-28 + 236 * i / steps)
            found = None
            for r in range(len(rings) - 1, -1, -1):
                spot = np.array([hub[1] + np.sin(turn) * rings[r], hub[2] + np.cos(turn) * rings[r]])
                hit = panel(spot, tri, outer)
                if hit is None and r == len(rings) - 1:
                    for far in (1.86, 2.0):
                        hit = hit or panel(np.array([hub[1] + np.sin(turn) * radius * far, hub[2] + np.cos(turn) * radius * far]), tri, outer)
                found = hit or found
                if found is None:
                    continue
                # A panel folds inwards at its own lip; carry the outer surface on instead.
                x = max(found[0], grid[i, r + 1][0][0] * side - 0.012 if (i, r + 1) in grid else 0)
                grid[i, r] = (np.array([x * side, spot[0], spot[1]]), pick[found[1]], found[2])
        for i in range(steps):
            cells = [(r, r + 1) for r in range(len(rings) - 1)]
            for r0, r1 in cells:
                keys = [(i, r0), (i + 1, r0), (i, r1), (i + 1, r1)]
                if all(k in grid for k in keys):
                    if r0 >= 3:
                        # Out here only real holes are filled, never a lamp or a sound panel.
                        spot = np.mean([grid[k][0] for k in keys], 0)
                        if any(panel(spot[1:], shown, outer) for shown in (tri, others[side])):
                            continue
                    add(extra, data, [grid[k] for k in keys], side, 0.004 if r1 < len(rings) - 1 else (0.004, -0.004), np.array([side, 0, 0]))
            if (i, 0) in grid and (i + 1, 0) in grid:
                # The lip turned in towards the wheel.
                near, far = grid[i, 0], grid[i + 1, 0]
                fold = lambda g: (g[0] - np.array([0.07 * side, 0, 0]), g[1], g[2])
                add(extra, data, [fold(near), fold(far), near, far], side, 0.004, (hub - near[0]) * np.array([0, 1, 1]))
    return {n: np.concatenate([data[n], np.array(v, data[n].dtype)]) if v else data[n] for n, v in extra.items()}


def add(extra, data, cells, side, lift, facing):
    lift = lift if isinstance(lift, tuple) else (lift, lift)
    places = []
    for k, (place, face, weights) in enumerate(cells):
        values = {n: np.tensordot(np.array(weights), data[n][face].astype(np.float64), 1) for n in data}
        values["POSITION"] = place + np.array([lift[k // 2] * side, 0, 0])
        values["TEXCOORD_1"] = data["TEXCOORD_1"][face][0]
        places.append(values)
    for order in ((0, 1, 2), (2, 1, 3)):
        a, b, c = (places[k]["POSITION"] for k in order)
        if np.dot(np.cross(b - a, c - a), facing) < 0:
            order = order[::-1]
        for n in data:
            extra[n].append(np.stack([places[k][n] for k in order]))


def cargo_body(data):
    """A Dhaka goods truck: timber sides on a steel frame, tailboard and cab guard, painted by hand."""
    boxes = []
    def box(low, high, tone, code):
        boxes.append((np.array(low, float), np.array(high, float), tone, code))
    front, back, floor, top, half = -1.62, 3.86, 1.13, 2.36, 1.19
    wood, frame, iron = (146, 104, 66), (190, 40, 34), (66, 68, 70)
    box((-half, floor - .13, front), (half, floor, back), (84, 62, 42), 1)
    for x in (-0.42, 0.42):
        box((x - .06, floor - .25, front + .1), (x + .06, floor - .13, back - .2), iron, 1)
    boards = [(floor + .02 + .245 * k, floor + .235 + .245 * k) for k in range(5)]
    tints = [(48, 118, 186), (228, 172, 40), (48, 118, 186), (222, 214, 196), (40, 140, 96)]
    for (low, high), tint in zip(boards, tints):
        for x in (-half, half - .045):
            box((x, low, front + .05), (x + .045, high, back - .05), tint, 1)
        box((-half + .05, low, back - .05), (half - .05, high, back), tint, 1)
        box((-half + .05, low, front), (half - .05, high, front + .045), wood, 1)
    for k in range(7):
        z = front + .04 + (back - front - .14) * k / 6
        for x in (-half - .035, half - .01):
            box((x, floor - .16, z), (x + .045, top + .03, z + .065), frame, 1)
    for x in (-half - .035, half - .03):
        box((x, top, front), (x + .065, top + .06, back), frame, 1)
    for z in (front - .02, back - .05):
        box((-half, top, z), (half, top + .06, z + .07), frame, 1)
    for x in (-.62, 0, .62):
        box((x - .03, floor - .1, back - .005), (x + .03, top + .03, back + .035), frame, 1)
    extra = {n: [] for n in data}
    faces = [((0, 4, 6, 2)), ((5, 1, 3, 7)), ((1, 0, 2, 3)), ((4, 5, 7, 6)), ((2, 6, 7, 3)), ((0, 1, 5, 4))]
    for low, high, tone, code in boxes:
        tips = np.array([[(low, high)[(k >> a) & 1][a] for a in range(3)] for k in range(8)])
        for face in faces:
            quad = tips[list(face)]
            # Point every face outwards whichever way its corners were listed.
            if np.dot(np.cross(quad[1] - quad[0], quad[2] - quad[0]), quad.mean(0) - (low + high) / 2) < 0:
                quad = quad[::-1]
            for order in ((0, 1, 2), (0, 2, 3)):
                for n in data:
                    width = data[n].shape[-1]
                    if n == "POSITION":
                        value = quad[list(order)]
                    elif n == "TEXCOORD_1":
                        value = np.tile([code, 0.0], (3, 1))
                    elif n == "COLOR_0":
                        scale = 255 if data[n].dtype == np.uint8 else 1.0
                        linear = ((np.array(tone) / 255) ** 2.2) * scale
                        value = np.tile(np.append(linear, scale)[:width], (3, 1))
                    else:
                        value = np.zeros((3, width))
                    extra[n].append(value)
    return {n: np.concatenate([data[n], np.array(v).astype(data[n].dtype)]) for n, v in extra.items()}


def grille(data):
    """The Camry's grille arrived as torn slats in body colour: a dark opening with plated bars instead."""
    corners = data["POSITION"].astype(np.float64)
    code = np.rint(data["TEXCOORD_1"][:, 0, 0]).astype(int)
    middle = corners.mean(1)
    low, high = 0.555, 0.725
    half = lambda y: 0.33 + 0.11 * np.clip((y - low) / (high - low), 0, 1)
    nose = (middle[:, 2] < -1.9) & np.isin(code, (0, 1, 2, 12))
    ring = nose & (np.abs(middle[:, 0]) < 0.62) & (middle[:, 1] > 0.42) & (middle[:, 1] < 0.86)
    terms = lambda x, y: np.stack([np.ones_like(x), x ** 2, x ** 4, y, y ** 2], -1)
    points = corners[ring].reshape(-1, 3)
    # Fit the outermost skin only.
    for _ in range(6):
        fit = np.linalg.lstsq(terms(points[:, 0], points[:, 1]), points[:, 2], rcond=None)[0]
        points = points[points[:, 2] < terms(points[:, 0], points[:, 1]) @ fit + 0.012]
    skin = lambda x, y: float(terms(np.array(x), np.array(y)) @ fit)
    inside = nose & (np.abs(corners[:, :, 0]).max(1) < half(middle[:, 1]) + 0.012) & (corners[:, :, 1].min(1) > low - 0.012) & (corners[:, :, 1].max(1) < high + 0.012)
    data = {n: v[~inside] for n, v in data.items()}
    extra = {n: [] for n in data}

    def strip(y0, y1, lift, tone, kind, inset=0.0):
        steps = 14
        for i in range(steps):
            quad = []
            for t, y in ((i, y0), (i + 1, y0), (i + 1, y1), (i, y1)):
                x = (half(y) - inset) * (2 * t / steps - 1)
                quad.append([x, y, skin(x, y) - lift])
            quad = np.array(quad)
            if np.cross(quad[1] - quad[0], quad[2] - quad[0])[2] > 0:
                quad = quad[::-1]
            for order in ((0, 1, 2), (0, 2, 3)):
                for n in data:
                    width = data[n].shape[-1]
                    value = np.zeros((3, width))
                    if n == "POSITION":
                        value = quad[list(order)]
                    elif n == "TEXCOORD_1":
                        value = np.tile([kind, 0.0], (3, 1))
                    elif n == "COLOR_0":
                        scale = 255 if data[n].dtype == np.uint8 else 1.0
                        value = np.tile(np.append((np.array(tone) / 255) ** 2.2 * scale, scale)[:width], (3, 1))
                    extra[n].append(value)

    strip(low - 0.01, high + 0.01, 0.004, (16, 17, 18), 1, -0.012)
    for k in range(4):
        y = low + 0.026 + k * 0.038
        strip(y, y + 0.016, 0.014, (176, 180, 184), 2, 0.02)
    strip(high - 0.006, high + 0.012, 0.016, (196, 199, 203), 2, -0.012)
    return {n: np.concatenate([data[n], np.array(v).astype(data[n].dtype)]) for n, v in extra.items()}


def lamps(corners, data):
    """Use the artist's own lenses. Returns which triangles to keep."""
    code = np.rint(data["TEXCOORD_1"][:, 0, 0]).astype(int)
    extra = data["TEXCOORD_1"][:, 0, 1]
    keep = np.ones(len(code), bool)
    middle = corners.mean(1)
    for front in (True, False):
        end = middle[:, 2] < 0 if front else middle[:, 2] > 0
        disc = end & (code == 5) & (extra > 0.9) if front else np.zeros(len(code), bool)
        lens = end & (code == (5 if front else 6)) & ~disc
        if lens.sum() < 60:
            continue
        side = np.abs(middle[:, 0])
        # The main cluster on either side, not fog lamps or a high brake light.
        level = np.median(middle[lens, 1])
        main = lens & (np.abs(middle[:, 1] - level) < 0.22) & (side > 0.3)
        if main.sum() < 40:
            continue
        inner, outer = np.percentile(side[main], [2, 99])
        blocks = end & ((code == 7) | (code == 8))
        if blocks.sum() > 16:
            continue
        keep &= ~(disc | blocks)
        # The dark bezels that came with them are separate shells of sixteen triangles.
        spots = middle[disc | blocks]
        for shell in shells(corners, (code == 1) & end):
            if len(shell) <= 20 and len(spots) and np.linalg.norm(spots[:, None] - middle[shell].mean(0), axis=2).min() < 0.16:
                keep[shell] = False
        # How far out on the lens each corner lies, 0.1-0.45 on the left lamp, 0.5-0.85 on the right:
        # the shader draws the indicator over the outer end with a clean edge.
        across = np.clip((np.abs(corners[main][:, :, 0]) - inner) / (outer - inner), 0, 1) * 0.35
        data["TEXCOORD_1"][main, :, 1] = across + np.where(middle[main, 0] < 0, 0.1, 0.5)[:, None]
    # Crumbs of the simplified dashboard sticking through the panes.
    glass = middle[code == 3]
    if len(glass):
        for shell in shells(corners, (code == 1) | (code == 2)):
            if len(shell) <= 10 and np.linalg.norm(glass - middle[shell].mean(0), axis=1).min() < 0.09 and np.ptp(corners[shell].reshape(-1, 3), axis=0).max() < 0.22:
                keep[shell] = False
        # Large panes are window glass whatever the source called them.
        size = np.linalg.norm(np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0]), axis=1) / 2
        data["TEXCOORD_1"][(code == 3) & (size > 0.004), :, 1] = 1.0
        data["TEXCOORD_1"][(code == 3) & np.isin(np.arange(len(code)), np.concatenate([x for x in shells(corners, code == 3) if size[x].sum() > 0.05] or [np.array([], int)])), :, 1] = 1.0
    return keep


def refine(path):
    doc, blob = read(path)
    if doc["asset"].get("extras", {}).get("refined"):
        return print(path.stem, "already refined")
    views, chunks, accessors, offset = [], [], [], 0

    def store(array, kind, target, normalized=False, bounds=False):
        nonlocal offset
        raw = array.tobytes()
        raw += b"\0" * (-len(raw) % 4)
        views.append({"buffer": 0, "byteOffset": offset, "byteLength": len(raw), **({"target": target} if target else {})})
        chunks.append(raw)
        offset += len(raw)
        if kind is None:
            return len(views) - 1
        code = {v: k for k, v in TYPES.items()}[array.dtype.type]
        entry = {"bufferView": len(views) - 1, "componentType": code, "count": len(array), "type": kind}
        if normalized:
            entry["normalized"] = True
        if bounds:
            entry["min"], entry["max"] = array.min(0).tolist(), array.max(0).tolist()
        accessors.append(entry)
        return len(accessors) - 1

    wheels = []
    for node in doc["nodes"]:
        if node.get("name", "").startswith("wheel_"):
            reach = doc["accessors"][doc["meshes"][node["mesh"]]["primitives"][0]["attributes"]["POSITION"]]
            wheels.append((np.array(node.get("translation", [0, 0, 0])), (reach["max"][1] - reach["min"][1]) / 2))
    for mesh in doc["meshes"]:
        for part in mesh["primitives"]:
            names = list(part["attributes"])
            data = {n: values(doc, blob, part["attributes"][n]) for n in names}
            flags = {n: doc["accessors"][part["attributes"][n]].get("normalized", False) for n in names}
            index = values(doc, blob, part["indices"]).ravel() if "indices" in part else np.arange(len(data["POSITION"]))
            tri = index.reshape(-1, 3)
            data = {n: v[tri] for n, v in data.items()}
            corners = data["POSITION"].astype(np.float64)
            keep = np.linalg.norm(np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0]), axis=1) > 1e-10
            if mesh["name"] == "body" and "TEXCOORD_1" in data and "COLOR_0" in data:
                keep &= lamps(corners, data)
            data = {n: v[keep] for n, v in data.items()}
            if "TEXCOORD_1" in data and "COLOR_0" in data:
                if path.stem in ARCHED and mesh["name"] in ("body", "wheels_static"):
                    data = arches(data, wheels)
                if path.stem == "camry" and mesh["name"] == "body":
                    data = grille(data)
                if path.stem == "kamaz" and mesh["name"] in ("body", "wheels_static"):
                    data = cargo_body(data)
                glass = np.rint(data["TEXCOORD_1"][:, 0, 0]) == 3
                if mesh["name"] == "body" and glass.any():
                    # Panes sit a little proud so the simplified dashboard cannot show through them.
                    lift = shade(data["POSITION"].astype(np.float64)[glass], np.zeros(glass.sum(), int)).reshape(-1, 3, 3)
                    data["POSITION"][glass] += (lift * 0.008).astype(np.float32)
            corners = data["POSITION"].astype(np.float64)
            groups = np.rint(data["TEXCOORD_1"][:, 0, 0]).astype(int) if "TEXCOORD_1" in data else np.zeros(len(corners), int)
            groups = np.where(np.isin(groups, (7, 8)), 5, groups)
            data["NORMAL"] = shade(corners, groups).reshape(-1, 3, 3).astype(np.float32)
            rows = np.concatenate([np.round(data[n].reshape(-1, data[n].shape[-1]).astype(np.float64), 2 if n == "NORMAL" else 5) for n in data], 1)
            _, first, back = np.unique(rows, axis=0, return_index=True, return_inverse=True)
            back = back.ravel()
            part["attributes"] = {}
            for n, v in data.items():
                flat = v.reshape(-1, v.shape[-1])[first]
                part["attributes"][n] = store(flat, f"VEC{flat.shape[1]}", 34962, flags.get(n, False), n == "POSITION")
            part["indices"] = store(back.astype(np.uint32 if len(first) > 65535 else np.uint16), "SCALAR", 34963)
    for image in doc.get("images", []):
        view = doc["bufferViews"][image["bufferView"]]
        start = view.get("byteOffset", 0)
        image["bufferView"] = store(np.frombuffer(blob[start:start + view["byteLength"]], np.uint8), None, None)
        views[-1]["byteLength"] = view["byteLength"]
    doc["bufferViews"], doc["accessors"] = views, accessors
    doc["buffers"] = [{"byteLength": offset}]
    doc["asset"].setdefault("extras", {})["refined"] = True
    head = json.dumps(doc, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    body = b"".join(chunks)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(body)) + struct.pack("<I4s", len(head), b"JSON") + head + struct.pack("<I4s", len(body), b"BIN\0") + body)
    print(path.stem, "refined", len(body) // 1024, "KB")


if __name__ == "__main__":
    for name in sys.argv[1:] or MODELS:
        refine(FOLDER / f"{name}.glb")
