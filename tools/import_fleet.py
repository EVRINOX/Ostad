#!/usr/bin/env python3
"""Turn the owner's downloaded vehicles into traffic models: python3 tools/import_fleet.py SOURCE_DIR [name ...]

Metres, forward -Z, ground at zero. Whatever cannot be seen from outside is dropped, dense meshes are thinned,
wheels become separate nodes, textures share one sheet per vehicle, and every face gets a material code for
assets/vehicle.gdshader. The shapes stay the artists' own; the open Hino chassis gets a timber goods body.
Needs numpy, scipy, Pillow, fast_simplification and a C compiler at build time.
"""
import ctypes, io, json, re, struct, subprocess, sys, tempfile
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.spatial import cKDTree
import fast_simplification
sys.path.insert(0, str(Path(__file__).parent))
from refine_traffic import shade, cargo_body

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "assets/traffic"
TYPES = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
PARTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
PAINT, BLACK, METAL, GLASS, HEAD, TAIL, LEFT, RIGHT, PLATE = 0, 1, 2, 3, 5, 6, 7, 8, 9
SKIN, MATT, FRONT_LENS, REAR_LENS, BEACON = 12, 13, 14, 15, 16

# Forward axis of the source, metres per unit, wheels as (along, radius) after conversion or by node name.
FLEET = {
    "police": dict(file="dhaka_metropolitan_police__pickup_car", forward="x", scale=.93, faces=22000, light=7000,
        wheels=[(-1.395, .352), (1.395, .352)], track=.58, drop="Seat|Dash|Gauge|Interior|Carpet|Floor|Belt|Clear_Lens"),
    "dutro": dict(file="hino_dutro", forward="x", scale=1.25, faces=14000, light=4500,
        wheels=[(-1.36, .352), (1.165, .352)], track=.6, drop=None),
    "selega": dict(file="hino_selega", forward="x", scale=1.23, faces=26000, light=6500,
        wheels=[(-3.31, .50), (2.69, .50)], track=.9, drop=None),
    "scania": dict(file="scania_touring_2026", forward="z", scale=.93, faces=36000, light=11000,
        wheels=[(0.0, .485), (6.50, .485), (7.89, .485)], track=.4, drop="Glass_Covers|seat|Seat|Curtain|Ambient", pushes=(3, 4), crumbs=.3),
    "hino500": dict(file="hino_500", forward="z", scale=5.8, faces=22000, light=8000,
        wheels=[(-1.878, .488), (1.992, .462)], track=.60, drop=None),
    "hinobox": dict(file="xe_tai_hino_500", forward="x", scale=.001, faces=38000, light=12000,
        wheels=[(-6.7317, .4427), (-2.3817, .4427)], track=.52, drop=None, guards=7, pushes=(3, 4, 5), crumbs=.25),
}


def load(path):
    raw = path.read_bytes()
    size = struct.unpack("<I", raw[12:16])[0]
    doc, blob = json.loads(raw[20:20 + size]), raw[28 + size:]

    def values(i):
        a = doc["accessors"][i]
        view = doc["bufferViews"][a["bufferView"]]
        kind, parts = np.dtype(TYPES[a["componentType"]]), PARTS[a["type"]]
        start, step = view.get("byteOffset", 0) + a.get("byteOffset", 0), view.get("byteStride") or kind.itemsize * parts
        table = np.lib.stride_tricks.as_strided(np.frombuffer(blob, np.uint8, offset=start), (a["count"], kind.itemsize * parts), (step, 1))
        out = np.frombuffer(table.tobytes(), kind).reshape(-1, parts)
        return out / np.iinfo(kind).max if a.get("normalized") else out

    def local(node):
        if "matrix" in node:
            return np.array(node["matrix"], float).reshape(4, 4).T
        m = np.eye(4)
        x, y, z, w = node.get("rotation", [0, 0, 0, 1])
        m[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                              [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * np.array(node.get("scale", [1, 1, 1]))
        m[:3, 3] = node.get("translation", [0, 0, 0])
        return m

    world = {}

    def walk(i, m):
        world[i] = m @ local(doc["nodes"][i])
        for child in doc["nodes"][i].get("children", []):
            walk(child, world[i])

    for root in doc["scenes"][doc.get("scene", 0)]["nodes"]:
        walk(root, np.eye(4))
    places, uvs, mats = [], [], []
    for i, m in world.items():
        node = doc["nodes"][i]
        if "mesh" not in node:
            continue
        for part in doc["meshes"][node["mesh"]]["primitives"]:
            a = part["attributes"]
            v = values(a["POSITION"]).astype(float)
            h = np.c_[v, np.ones(len(v))]
            if "skin" in node and "JOINTS_0" in a:
                skin = doc["skins"][node["skin"]]
                inverse = values(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
                bones = np.stack([world[j] @ inverse[k] for k, j in enumerate(skin["joints"])])
                weight = values(a["WEIGHTS_0"]).astype(float)
                weight /= np.maximum(weight.sum(1, keepdims=True), 1e-9)
                v = np.einsum("nk,nkab,nb->na", weight, bones[values(a["JOINTS_0"]).astype(int)], h)[:, :3]
            else:
                v = (h @ m.T)[:, :3]
            index = (values(part["indices"]).ravel().astype(int) if "indices" in part else np.arange(len(v))).reshape(-1, 3)
            if "skin" not in node and np.linalg.det(m[:3, :3]) < 0:
                index = index[:, ::-1]
            uv = values(a["TEXCOORD_0"]).astype(float) if "TEXCOORD_0" in a else np.zeros((len(v), 2))
            places.append(v[index])
            uvs.append(uv[index])
            mats.append(np.full(len(index), part.get("material", 0)))

    def picture(i):
        view = doc["bufferViews"][doc["images"][doc["textures"][i]["source"]]["bufferView"]]
        start = view.get("byteOffset", 0)
        return Image.open(io.BytesIO(blob[start:start + view["byteLength"]])).convert("RGBA")

    return np.concatenate(places), np.concatenate(uvs), np.concatenate(mats), doc["materials"], picture


def seen(corners, reach):
    source, binary = HERE / "visible_faces.c", Path(tempfile.gettempdir()) / "visible_faces.so"
    subprocess.run(["gcc", "-O3", "-march=native", "-shared", "-fPIC", str(source), "-o", str(binary), "-lm"], check=True)
    views = []
    # The camera never goes below the bumpers, so undersides do not count.
    for high in (1, 8, 24, 50, 88):
        for turn in range(0, 360, 20 if high < 60 else 180):
            a, e = np.radians(turn), np.radians(high)
            out = np.array([np.cos(e) * np.sin(a), np.sin(e), np.cos(e) * np.cos(a)])
            right = np.cross([0, 1, 0], out)
            right /= np.linalg.norm(right)
            views.append(np.stack([right, np.cross(out, right), out]))
    views = np.array(views, np.float32)
    middle = (corners.reshape(-1, 3).min(0) + corners.reshape(-1, 3).max(0)) / 2
    p = np.ascontiguousarray(corners - middle, np.float32)
    flags = np.zeros(len(p), np.uint8)
    f = ctypes.POINTER(ctypes.c_float)
    ctypes.CDLL(str(binary)).visible(p.ctypes.data_as(f), len(p), views.ctypes.data_as(f), len(views), 1500, ctypes.c_float(reach), ctypes.c_float(.006), flags.ctypes.data_as(ctypes.POINTER(ctypes.c_ubyte)))
    return flags.astype(bool)


def pieces(corners, group=None):
    """Number of the connected piece each face belongs to; faces of different groups never join."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    keys = np.rint(corners.reshape(-1, 3) * 5000).astype(np.int64)
    if group is not None:
        keys = np.c_[keys, np.repeat(group, 3)]
    _, spot = np.unique(keys, axis=0, return_inverse=True)
    spot = spot.ravel().reshape(-1, 3)
    size = spot.max() + 1
    rows, cols = spot[:, [0, 1]].ravel(), spot[:, [1, 2]].ravel()
    return connected_components(coo_matrix((np.ones(len(rows), np.int8), (rows, cols)), (size, size)), False)[1][spot[:, 0]]


def thin(data, target, smallest=.03, whole=700, pushes=(3, 5, 7), grain=.012):
    """Thin piece by piece, so panels lying close together never mix and simple panels stay whole."""
    label = pieces(data["P"], data["G"])
    order = np.argsort(label, kind="stable")
    starts = np.flatnonzero(np.r_[True, np.diff(label[order]) > 0, True])
    low = np.minimum.reduceat(data["P"].min(1)[order], starts[:-1])
    high = np.maximum.reduceat(data["P"].max(1)[order], starts[:-1])
    reach = (high - low).max(1)
    count = np.diff(starts)
    area = np.add.reduceat(np.linalg.norm(np.cross(data["P"][:, 1] - data["P"][:, 0], data["P"][:, 2] - data["P"][:, 0]), axis=1)[order], starts[:-1])
    # The roof beacon is what a police car is recognised by.
    reach[np.maximum.reduceat(data["K"][order], starts[:-1]) == BEACON] += .2
    whole_was = whole
    glass = np.maximum.reduceat((data["K"][order] == GLASS).astype(int), starts[:-1]) > 0
    while True:
        keep = reach > smallest
        # Large panels of few faces are the shape itself.
        floor = np.where((reach > .25) & (count < np.where(glass | (reach > .9) & (whole_was > 500), 1100, whole)), count, np.minimum(count, 12))
        if floor[keep].sum() < target * .8 or smallest > .5:
            break
        if whole > 60:
            whole *= .75
        else:
            smallest *= 1.2
    weight = np.sqrt(count * area) * keep
    few, many = 0, 1e9
    for _ in range(60):
        k = (few + many) / 2
        if np.minimum(count, np.maximum(floor, k * weight))[keep].sum() > target:
            many = k
        else:
            few = k
    share = np.minimum(count, np.maximum(floor, few * weight)).astype(int)
    sets = []
    for i in np.flatnonzero(keep):
        who = order[starts[i]:starts[i + 1]]
        part = {n: v[who] for n, v in data.items()}
        sets.append(part if share[i] >= count[i] * .95 else thin_piece(part, share[i], pushes, grain))
    return {n: np.concatenate([d[n] for d in sets]) for n in data}


def thin_piece(data, target, pushes, grain):
    """Fewer faces; each new one takes its finish from the old face it lies on, texture position included."""
    count = len(data["P"])
    if count <= target:
        return data
    _, first, spot = np.unique(np.rint(data["P"].reshape(-1, 3) * 5000).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    points, faces = data["P"].reshape(-1, 3)[first], spot.ravel().reshape(-1, 3)
    faces = faces[(faces[:, 0] != faces[:, 1]) & (faces[:, 1] != faces[:, 2]) & (faces[:, 0] != faces[:, 2])]
    points, faces = points.astype(np.float32), faces.astype(np.int32)
    for push in pushes:
        points, faces = fast_simplification.simplify(points, faces, target_count=max(int(target), 4), agg=push)
        if len(faces) <= target * 1.25 or not len(faces):
            break
    # Studs, seams and doubled sheets stop the simplifier. Merge points closer than anyone can tell apart, then go on.
    for cell in (grain / 3, grain / 2, grain):
        if len(faces) <= target * 1.25:
            break
        _, kept, spot = np.unique(np.rint(points / cell).astype(np.int64), axis=0, return_index=True, return_inverse=True)
        faces = spot.ravel()[faces]
        faces = faces[(faces[:, 0] != faces[:, 1]) & (faces[:, 1] != faces[:, 2]) & (faces[:, 0] != faces[:, 2])]
        _, once = np.unique(np.sort(faces, 1), axis=0, return_index=True)
        faces, points = faces[np.sort(once)].astype(np.int32), points[kept]
        if len(faces) > max(target, 8):
            points, faces = fast_simplification.simplify(points, faces, target_count=max(int(target), 4), agg=3)
    if not len(faces):
        return data
    corners = points[faces].astype(float)
    flat = lambda c: np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0])
    unit = lambda n: n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    corners = corners[np.linalg.norm(flat(corners), axis=1) > 1e-9]
    if not len(corners):
        return data
    old = data["P"]
    # Samples over the old faces, so a large neighbour is found as easily as a small one.
    area = np.linalg.norm(flat(old), axis=1) / 2
    copies = np.clip(np.ceil(area / .0004), 1, 400).astype(int)
    owner = np.repeat(np.arange(count), copies)
    r = np.random.default_rng(5).random((len(owner), 2))
    over = r.sum(1) > 1
    r[over] = 1 - r[over]
    cloud = old[owner, 0] + (old[owner, 1] - old[owner, 0]) * r[:, :1] + (old[owner, 2] - old[owner, 0]) * r[:, 1:]
    cloud, owner = np.concatenate([cloud, old.mean(1)]), np.concatenate([owner, np.arange(count)])
    near, which = cKDTree(cloud).query(corners.mean(1), k=min(8, len(cloud)))
    want, have = unit(flat(corners)), unit(flat(old))
    score = near + .03 * (1 - np.einsum("nkc,nc->nk", have[owner[which]], want))
    pick = owner[which[np.arange(len(which)), score.argmin(1)]]
    result = {n: v[pick] for n, v in data.items()}
    result["P"] = corners
    # Carry the texture mapping of the old face on across the new one.
    a, b, c = (old[pick, k] for k in range(3))
    e1, e2 = b - a, c - a
    d11, d12, d22 = (e1 * e1).sum(1), (e1 * e2).sum(1), (e2 * e2).sum(1)
    det = np.maximum(d11 * d22 - d12 ** 2, 1e-14)
    U = data["U"][pick]
    for k in range(3):
        e = corners[:, k] - a
        p, q = (e * e1).sum(1), (e * e2).sum(1)
        u, v = np.clip((d22 * p - d12 * q) / det, -40, 40), np.clip((d11 * q - d12 * p) / det, -40, 40)
        result["U"][:, k] = U[:, 0] + (U[:, 1] - U[:, 0]) * u[:, None] + (U[:, 2] - U[:, 0]) * v[:, None]
    # Never off its own sheet cell.
    result["U"] = np.clip(result["U"], result["B"][:, None, :2], result["B"][:, None, 2:])
    return result


def clean_livery(image):
    """The Selega wore a Japanese operator's name. Paint it out and letter it as an invented Dhaka coach."""
    a = np.asarray(image.convert("RGB")).copy()
    # x range, y range, column of plain paint to copy across
    for x0, x1, y0, y1, column in [(684, 900, 178, 218, 676), (372, 584, 196, 266, 366), (664, 880, 436, 478, 656), (372, 584, 451, 522, 366),
                                   (834, 884, 294, 312, 830), (834, 884, 550, 568, 830), (116, 148, 636, 652, 112), (185, 223, 673, 709, 180), (194, 216, 741, 760, 190)]:
        a[y0:y1, x0:x1] = a[y0:y1, column:column + 1]
    a[312:421, 630:886] = (30, 30, 32)
    clean = Image.fromarray(a)
    face = ImageFont.truetype(str(HERE.parent / "assets/fonts/NotoSansBengali-Regular.ttf"), 44, layout_engine=ImageFont.Layout.RAQM)
    for left, top, mirrored in [(372, 192, False), (372, 447, True)]:
        label = Image.new("RGBA", (300, 70), (0, 0, 0, 0))
        ImageDraw.Draw(label).text((150, 33), "দূরপাল্লা", font=face, fill=(40, 52, 170, 255), anchor="mm", language="bn", stroke_width=2, stroke_fill=(40, 52, 170, 255))
        clean.paste(label.transpose(Image.FLIP_LEFT_RIGHT) if mirrored else label, (left - 30, top), label.transpose(Image.FLIP_LEFT_RIGHT) if mirrored else label)
    return clean


def finish(name, corners, uv, mat, mats, picture):
    """Material code, tone, extra and sheet position for every face, plus the sheet."""
    n = len(corners)
    code, tone, extra = np.full(n, BLACK), np.full((n, 3), .5), np.zeros(n)
    box, sheet_uv = np.tile([0., 0, 1, 1], (n, 1)), np.zeros((n, 3, 2))
    middle = corners.mean(1)
    side = np.where(middle[:, 0] < 0, LEFT, RIGHT)
    used = {}
    for i in np.unique(mat):
        m, here = mats[i], mat == i
        label, pbr = m["name"], m.get("pbrMetallicRoughness", {})
        colour = np.array(pbr.get("baseColorFactor", [1, 1, 1, 1]), float)
        alpha, rough, metal = colour[3], pbr.get("roughnessFactor", 1), pbr.get("metallicFactor", 1)
        srgb = np.clip(colour[:3], 0, 1) ** (1 / 2.2)
        front = middle[:, 2] < 0
        if re.search(r"^lp\.", label):
            code[here] = PLATE
            low, high = uv[here].min((0, 1)), uv[here].max((0, 1))
            sheet_uv[here] = np.stack([np.where(uv[here][..., 0] % 1.0001 > .5, 1, 0), np.where(uv[here][..., 1] % 1.0001 > .5, 1, 0)], -1)
            continue
        if re.search("[Gg]lass|glas_|sun_Net", label) and "orange" not in label or (m.get("alphaMode") == "BLEND" and "Lens" not in label and "Decal" not in label):
            code[here], tone[here], extra[here] = GLASS, (.13, .15, .17), 1
            continue
        plain = "baseColorTexture" in pbr and np.asarray(picture(pbr["baseColorTexture"]["index"]).convert("RGB").resize((32, 32)), float).std((0, 1)).max() < 3
        if "baseColorTexture" in pbr and not plain and np.ptp(uv[here], axis=1).max() < 1.01:
            used.setdefault(pbr["baseColorTexture"]["index"], []).append(i)
            continue
        if "baseColorTexture" in pbr:
            srgb = np.asarray(picture(pbr["baseColorTexture"]["index"]).convert("RGB"), float).mean((0, 1)) / 255
        tone[here] = srgb
        code[here] = METAL if (metal > .7 and "metallicFactor" in pbr or "chrom" in label or "hrome" in label or "Silver" in label) and srgb.max() > .3 else BLACK
        if name == "police":
            if label in ("Lens_Red", "Taillight_Emissive", "LED_Red_Emissive"):
                roof = here & (middle[:, 1] > 1.5)
                code[here], tone[here] = TAIL, (.55, .02, .02)
                code[roof], tone[roof], extra[roof] = BEACON, (.85, .03, .02), 0
            elif label in ("Lens_Blue", "LED_Blue_Emissive"):
                code[here], tone[here], extra[here] = BEACON, (.03, .10, .9), 1
            elif label == "Headlight_Emissive" or label == "Reflector_Chrome":
                lamp = here & (middle[:, 2] < -2) & (middle[:, 1] < 1.2)
                code[lamp], tone[lamp], extra[lamp] = HEAD, (.9, .9, .9), .02
            elif label == "Lens_Amber":
                code[here] = side[here]
                tone[here] = (.95, .50, .08)
            elif label == "Paint_Navy":
                code[here], tone[here] = PAINT, (.085, .13, .33)
            if code[here][0] == METAL:
                tone[here] = np.minimum(tone[here], .62)
        elif name == "hinobox":
            if label in ("material_8",):
                code[here], tone[here] = PAINT, (.93, .93, .92)
            elif label == "material_6" or label == "material_9" or label == "c_13":
                code[here], tone[here] = METAL, (.55, .56, .57)
            elif label == "c_11" or label == "material_1":
                code[here], tone[here] = TAIL, (.62, .03, .03)
            elif label == "material_12" or label == "c_12":
                code[here] = side[here]
                tone[here] = (.95, .50, .08)
            elif label in ("material", "material_10"):
                code[here], tone[here] = PAINT, (.94, .94, .92)
        elif name == "scania":
            if re.search("Main_Body|RAL_7047|paint_white|White_Pearl", label):
                code[here], tone[here] = PAINT, (1, 1, 1)
            elif re.search("Headlight|Foglight|Shader6", label):
                code[here], tone[here], extra[here] = HEAD, (.9, .9, .9), .02
            elif re.search("Taillight|Plastic_RED", label):
                code[here], tone[here] = TAIL, (.6, .02, .02)
            elif label == "M_orange":
                code[here] = side[here]
                tone[here] = (.95, .50, .08)
    if name == "hinobox":
        # A white sheet lies right on the windscreen; it is part of the pane.
        pane = np.flatnonzero(np.isin(mat, [i for i, m in enumerate(mats) if m["name"] == "material_13"]))
        spots = np.concatenate([corners[pane].mean(1), corners[pane].reshape(-1, 3)])
        near = cKDTree(spots).query(middle)[0]
        low, high = spots.min(0) + (.04, .04, -.05), spots.max(0) - (.04, .04, -.05)
        covered = (near < .25) & (middle > low).all(1) & (middle < high).all(1) & (np.abs(np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])[:, 2]) > .6 * np.linalg.norm(np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0]), axis=1)) & (code != GLASS)
        code[covered], tone[covered], extra[covered] = GLASS, (.13, .15, .17), 1
        mat[covered] = 99
    # One sheet, larger pictures first.
    sheet = Image.new("RGB", (2048, 1024), (40, 40, 42))
    spots, x, y, row = {}, 0, 0, 0
    pictures = []
    for t, owners in used.items():
        image = picture(t)
        labels = {mats[i]["name"] for i in owners}
        if name == "police" and "Decal_Atlas" in labels:
            under = Image.new("RGBA", image.size, (22, 33, 84, 255))
            under.alpha_composite(image)
            image = under
        image = image.convert("RGB")
        if name == "selega" and image.size == (1024, 1024):
            image = clean_livery(image)
        small = np.asarray(image.resize((32, 32)), float)
        same = [e for e in pictures if e[0].size == image.size and np.abs(np.asarray(e[0].resize((32, 32)), float) - small).mean() < 9]
        if same:
            same[0][1].extend(owners)
            continue
        pictures.append([image, list(owners)])
    pictures.sort(key=lambda e: -e[0].size[0] * e[0].size[1])
    if name == "scania":
        pictures = [[p.resize((256, 256), Image.LANCZOS), o] for p, o in pictures]
    column = 0
    for image, owners in pictures:
        w, h = min(image.size[0], 1024), min(image.size[1], 1024)
        if y + h > 1024:
            column, y = column + row, 0
            row = 0
        assert column + w <= 2048, (name, "sheet full")
        sheet.paste(image.resize((w, h), Image.LANCZOS), (column, y))
        for i in owners:
            spots[i] = (column, y, w, h)
        y, row = y + h, max(row, w)
    pixels = np.asarray(sheet, float) / 255
    for i, (x, y, w, h) in spots.items():
        here = mat == i
        u = uv[here] - np.floor(uv[here].min(1, keepdims=True) + 1e-4)
        cell = np.array([x, y, x + w, y + h], float) + (1.5, 1.5, -1.5, -1.5)
        place = np.clip(u, 0, 1) * (w, h) + (x, y)
        inner = np.clip(place, cell[:2], cell[2:]) / (2048, 1024)
        sheet_uv[here] = inner
        box[here] = cell / (2048, 1024, 2048, 1024)
        label = mats[i]["name"]
        at = inner[:, [0, 1, 2]].mean(1)
        look = pixels[(at[:, 1] * 1023).astype(int), (at[:, 0] * 2047).astype(int)]
        r, g, b = look.T
        who = np.flatnonzero(here)
        code[here] = SKIN if re.search("paint|parts|selega|Decal", label) and "box_parts" not in label else MATT
        tone[here] = 1
        dark = (look.max(1) < .30) & (code[here] == SKIN)
        code[who[dark]] = MATT
        code[here & bool(re.search("chrome", label))] = METAL
        if re.search("chrome", label):
            tone[here] = look
        z, ends = middle[here, 2], (middle[here, 2].min(), middle[here, 2].max())
        level = middle[here, 1]
        if name in ("dutro", "selega"):
            hot = (r > .42) & (r > g * 1.9) & (r > b * 1.9)
            amber = (r > .55) & (g > .22) & (b < g * .62) & (r > g * 1.25)
            tail = (hot | amber) & (z > corners[..., 2].max() - .9) & (label != "paint.002")
            code[who[tail]] = REAR_LENS
            if "lights" in label or (label == "selega"):
                lens = (z < corners[..., 2].min() + 1.3) & (level < 1.6) & ((look.max(1) > .34) | amber)
                code[who[lens]] = FRONT_LENS
            extra[who] = (middle[who, 0] > 0).astype(float)
    if name == "hino500":
        i = next(iter(spots))
        # Its texture is thousands of scraps; the colour under each face is all it holds.
        at = sheet_uv.mean(1)
        look = pixels[(at[:, 1] * 1023).astype(int), (at[:, 0] * 2047).astype(int)]
        r, g, b = look.T
        code[:], tone[:] = BLACK, look
        code[(look.min(1) > .52) & (middle[:, 1] > .75)] = PAINT
        tone[code == PAINT] = np.clip(look[code == PAINT] * 1.12, 0, 1)
        amber = (r > .55) & (b < .35) & (r > g * 1.3) & (middle[:, 2] < -1)
        code[amber] = side[amber]
        sheet_uv[:] = 0
        sheet = None
    elif not spots:
        sheet = None
    return code, tone, extra, sheet_uv, box, sheet


def write(path, parts, sheet, notes):
    views, chunks, accessors, offset = [], [], [], 0

    def store(array, kind, target, normalized=False, bounds=False):
        nonlocal offset
        raw = array.tobytes() if isinstance(array, np.ndarray) else array
        length = len(raw)
        raw += b"\0" * (-len(raw) % 4)
        views.append({"buffer": 0, "byteOffset": offset, "byteLength": length, **({"target": target} if target else {})})
        chunks.append(raw)
        offset += len(raw)
        if kind is None:
            return len(views) - 1
        entry = {"bufferView": len(views) - 1, "componentType": {v: k for k, v in TYPES.items()}[array.dtype.type], "count": len(array), "type": kind}
        if normalized:
            entry["normalized"] = True
        if bounds:
            entry["min"], entry["max"] = array.min(0).tolist(), array.max(0).tolist()
        accessors.append(entry)
        return len(accessors) - 1

    doc = {"asset": {"version": "2.0", "generator": "tools/import_fleet.py", "extras": notes}, "scene": 0, "nodes": [], "meshes": []}
    label = "body" if sheet is None else "finish_" + path.stem
    material = {"name": label, "doubleSided": True, "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": .8}}
    if sheet is not None:
        # Beside the model, so Godot's ordinary texture importer compresses it for the graphics card.
        sheet.save(path.with_name(path.stem + "_sheet.png"), optimize=True)
        doc["images"] = [{"uri": path.stem + "_sheet.png"}]
        doc["textures"] = [{"source": 0}]
        material["pbrMetallicRoughness"]["baseColorTexture"] = {"index": 0}
    doc["materials"] = [material]
    for name, place, data in parts:
        corners = np.round(data["P"] - place, 4)
        solid = np.linalg.norm(np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0]), axis=1) > 1e-7
        corners, data = corners[solid], {n: v[solid] for n, v in data.items()}
        normals = shade(corners, data["K"]).reshape(-1, 3)
        linear = np.clip(data["C"], 0, 1) ** 2.2
        rows = np.concatenate([np.round(corners.reshape(-1, 3), 4), np.round(normals, 2), np.round(data["S"].reshape(-1, 2), 5),
                               np.repeat(np.round(linear, 3), 3, 0), np.repeat(data["K"], 3)[:, None], np.repeat(np.round(data["X"], 3), 3)[:, None]], 1)
        _, first, back = np.unique(rows, axis=0, return_index=True, return_inverse=True)
        v = rows[first]
        colour = np.c_[np.rint(v[:, 8:11] * 255), np.full(len(v), 255)].astype(np.uint8)
        attributes = {"POSITION": store(v[:, :3].astype(np.float32), "VEC3", 34962, bounds=True), "NORMAL": store(v[:, 3:6].astype(np.float32), "VEC3", 34962),
                      "TEXCOORD_0": store(v[:, 6:8].astype(np.float32), "VEC2", 34962), "COLOR_0": store(colour, "VEC4", 34962, True),
                      "TEXCOORD_1": store(v[:, 11:13].astype(np.float32), "VEC2", 34962)}
        index = store(back.ravel().astype(np.uint32 if len(v) > 65535 else np.uint16), "SCALAR", 34963)
        doc["meshes"].append({"name": name, "primitives": [{"attributes": attributes, "indices": index, "material": 0}]})
        doc["nodes"].append({"name": name, "mesh": len(doc["meshes"]) - 1, "translation": [float(k) for k in place]})
    doc["scenes"] = [{"nodes": list(range(len(parts)))}]
    doc["bufferViews"], doc["accessors"], doc["buffers"] = views, accessors, [{"byteLength": offset}]
    head = json.dumps(doc, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    body = b"".join(chunks)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(body)) + struct.pack("<I4s", len(head), b"JSON") + head + struct.pack("<I4s", len(body), b"BIN\0") + body)
    return path.stat().st_size


def convert(source, name):
    plan = FLEET[name]
    corners, uv, mat, mats, picture = load(source / (plan["file"] + ".glb"))
    if plan["drop"]:
        gone = np.array([bool(re.search(plan["drop"], m["name"])) for m in mats])
        keep = ~gone[mat]
        corners, uv, mat = corners[keep], uv[keep], mat[keep]
    x, y, z = corners[..., 0], corners[..., 1], corners[..., 2]
    corners = (np.stack([z, y, -x], -1) if plan["forward"] == "x" else np.stack([-x, y, -z], -1)) * plan["scale"]
    along = np.abs(np.ptp(corners.reshape(-1, 3), axis=0))
    corners[..., 1] -= corners[..., 1].min()
    # Mirrors may stick out unevenly; the wheels say where the middle is.
    hubs = plan["wheels"]
    low = corners.reshape(-1, 3)[corners[..., 1].ravel() < .05]
    centre = (low[:, 0].min() + low[:, 0].max()) / 2
    corners[..., 0] -= centre
    if plan.get("guards"):
        # Perforated side guards: tens of thousands of faces nobody can tell from a gap.
        who = np.flatnonzero(mat == plan["guards"])
        label = pieces(corners[who])
        size = np.bincount(label)
        keep = np.ones(len(mat), bool)
        keep[who[size[label] > 250]] = False
        # The engine is only seen through those guards.
        label = pieces(corners)
        size = np.bincount(label)
        keep &= size[label] != 24066
        corners, uv, mat = corners[keep], uv[keep], mat[keep]
    shown = seen(corners, np.linalg.norm(along) / 2 * 1.02)
    corners, uv, mat = corners[shown], uv[shown], mat[shown]
    # Origin halfway along the vehicle.
    shift = (corners[..., 2].min() + corners[..., 2].max()) / 2
    corners[..., 2] -= shift
    code, tone, extra, sheet_uv, box, sheet = finish(name, corners, uv, mat, mats, picture)
    data = {"P": corners, "U": sheet_uv, "B": box, "C": tone, "K": code, "X": extra, "G": mat}
    wheel = np.full(len(corners), -1)
    places = []
    for k, (spot, radius) in enumerate(hubs):
        for s in (-1, 1):
            hub = np.array([0, radius, spot - shift])
            off = np.hypot(corners[..., 1] - hub[1], corners[..., 2] - hub[2]).max(1)
            mine = (off < radius * 1.035) & ((corners[..., 0] * s).min(1) > plan["track"]) & (wheel < 0)
            if name == "hinobox" and k == 1:
                # Twin tyres: the inner one is only half seen and costs as much as the outer.
                wheel[mine & ((corners[..., 0] * s).max(1) < .80)] = 99
                mine &= wheel != 99
            wheel[mine] = len(places)
            across = corners[mine][..., 0]
            hub[0] = (across.min() + across.max()) / 2
            places.append((f"wheel_{'front' if k == 0 else 'rear'}_{k}{'l' if s < 0 else 'r'}", hub, mine))
    # Outermost skin only for decals: lift them off the panel beneath.
    pick = lambda who: {n: v[who] for n, v in data.items()}
    joined = lambda sets: {n: np.concatenate([d[n] for d in sets]) for n in sets[0]}
    body = thin(pick(wheel < 0), plan["faces"], pushes=plan.get("pushes", (3, 5, 7)))
    if name == "hino500":
        body = goods(body)
    parts = []
    for label, hub, mine in places:
        part = thin(pick(mine), 1400, .05, pushes=(3, 4))
        parts.append((label, hub, part))
    light = joined([thin(body, plan["light"], plan.get("crumbs", .12), 220, grain=.05)] + [thin(part, 320, .2, 100) for _, _, part in parts])
    parts += [("body", np.zeros(3), body), ("wheels_static", np.zeros(3), light)]
    for _, _, part in parts:
        part["S"] = part["U"]
    notes = {"source": plan["file"]}
    size = write(OUT / f"{name}.glb", parts, sheet, notes)
    solid = body["P"].reshape(-1, 3)
    flank = np.abs(solid[(solid[:, 1] > .5)][:, 0])
    lamp = lambda codes, end: np.round(np.abs(body["P"][np.isin(body["K"], codes) & (body["P"][..., 2].mean(1) * end > solid[:, 2].max() * .6)].reshape(-1, 3)).mean(0), 3) if np.any(np.isin(body["K"], codes) & (body["P"][..., 2].mean(1) * end > solid[:, 2].max() * .6)) else None
    print(name, "visible", shown.sum(), "of", len(shown), "body", len(body["P"]), "far", len(light["P"]), "KB", size // 1024,
          "\n  size", np.round([np.percentile(flank, 97) * 2, solid[:, 1].max(), np.ptp(solid[:, 2])], 2), "hubs", [(np.round(h, 3).tolist(), len(p["P"])) for _, h, p in parts[:-2]],
          "\n  head", lamp((HEAD, FRONT_LENS), -1), "tail", lamp((TAIL, REAR_LENS), 1), "turn", lamp((LEFT, RIGHT), -1), "codes", {int(k): int((body["K"] == k).sum()) for k in np.unique(body["K"])})


def goods(body):
    """Timber body for the bare chassis, in the manner of tools/refine_traffic.py."""
    n = len(body["P"])
    empty = {"POSITION": np.zeros((0, 3, 3)), "TEXCOORD_1": np.zeros((0, 3, 2)), "COLOR_0": np.zeros((0, 3, 3))}
    made = cargo_body(empty, front=-1.22, back=3.52, floor=1.36, top=2.62, half=1.21)
    count = len(made["POSITION"])
    extra = {"P": made["POSITION"], "U": np.zeros((count, 3, 2)), "B": np.tile([0., 0, 1, 1], (count, 1)), "C": made["COLOR_0"][:, 0] ** (1 / 2.2), "K": made["TEXCOORD_1"][:, 0, 0].astype(int), "X": np.zeros(count), "G": np.full(count, -1)}
    return {k: np.concatenate([body[k], extra[k]]) for k in body}


if __name__ == "__main__":
    for name in sys.argv[2:] or FLEET:
        convert(Path(sys.argv[1]), name)
