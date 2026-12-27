#!/usr/bin/env python3
"""Mark the glass that earlier conversions left as paint: python3 tools/glaze_traffic.py

hino500: its cab panes came through as dark plastic. quest: windows are part of its texture; they become pure black, which
assets/vehicle.gdshader takes for clear glass on a livery sheet, and everything else is kept off pure black.
Run it once on freshly converted models.
"""
import json, struct
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

HOME = Path(__file__).resolve().parent.parent / "assets/traffic"
KINDS = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
PRIVATE = ("accent", "altima", "azera", "camry", "commuter", "prius", "sonata", "voyager", "cruiser", "march", "hiace", "master", "ambulance")
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def load(name):
    raw = (HOME / f"{name}.glb").read_bytes()
    n = struct.unpack("<I", raw[12:16])[0]
    return json.loads(raw[20:20 + n]), bytearray(raw[28 + n:])


def table(doc, blob, i):
    a = doc["accessors"][i]
    v = doc["bufferViews"][a["bufferView"]]
    assert not v.get("byteStride")
    kind = np.dtype(KINDS[a["componentType"]])
    return np.frombuffer(blob, kind, a["count"] * WIDTH[a["type"]], v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, WIDTH[a["type"]])


def add(doc, blob, array, kind):
    blob += b"\0" * (-len(blob) % 4)
    doc["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": array.nbytes, "target": 34962})
    blob += array.tobytes()
    doc["accessors"].append({"bufferView": len(doc["bufferViews"]) - 1, "componentType": 5126, "count": len(array), "type": kind})
    return len(doc["accessors"]) - 1


def save(name, doc, blob):
    blob += b"\0" * (-len(blob) % 4)
    doc["buffers"] = [{"byteLength": len(blob)}]
    head = json.dumps(doc, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    (HOME / f"{name}.glb").write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(blob)) + struct.pack("<I4s", len(head), b"JSON") + head + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))


def hino500():
    doc, blob = load("hino500")
    for node in doc["nodes"]:
        if node["name"] not in ("body", "wheels_static"):
            continue
        a = doc["meshes"][node["mesh"]]["primitives"][0]["attributes"]
        p, c, u = table(doc, blob, a["POSITION"]), table(doc, blob, a["COLOR_0"]).astype(int), table(doc, blob, a["TEXCOORD_1"])
        r, g, b = c[:, 0], c[:, 1], c[:, 2]
        pane = (p[:, 1] > 1.45) & (p[:, 2] < -1.3) & (np.abs(p[:, 0]) < 1.22) & (g > 38) & (g < 100) & (g - r > 5) & (abs(g - b) < 14)
        u.flags.writeable = True
        u[pane] = (3, 1)
        # Its whole headlamp had been taken for an indicator.
        lens = np.isin(np.rint(u[:, 0]), (7, 8)) & (p[:, 2] < -2.6) & (np.abs(p[:, 0]) < 1.2)
        u[lens] = (5, .3)
        print("hino500", node["name"], int(pane.sum()), "of", len(p), p[pane].min(0).round(2), p[pane].max(0).round(2))
    save("hino500", doc, blob)


def hinobox():
    """Its headlamps had been taken for indicators."""
    doc, blob = load("hinobox")
    for node in doc["nodes"]:
        if node["name"] in ("body", "wheels_static"):
            a = doc["meshes"][node["mesh"]]["primitives"][0]["attributes"]
            p, u, c = table(doc, blob, a["POSITION"]), table(doc, blob, a["TEXCOORD_1"]), table(doc, blob, a["COLOR_0"])
            u.flags.writeable = c.flags.writeable = True
            lens = np.isin(np.rint(u[:, 0]), (7, 8)) & (p[:, 2] < -3) & (p[:, 1] < 1.0)
            u[lens] = (5, .3)
            c[lens, :3] = 200 if c.dtype == np.uint8 else .8
            print("hinobox", node["name"], int(lens.sum()))
    save("hinobox", doc, blob)


def sheet(name, material, kind, shapes, darkest):
    """Panes drawn on a texture, in 900ths of the sheet."""
    from scipy import ndimage
    doc, blob = load(name)
    skin = next((m for m in doc["materials"] if m["name"] == material), None)
    if skin is None:
        return
    skin["name"] = "finish_" + name
    which = doc["materials"].index(skin)
    for mesh in doc["meshes"]:
        for part in mesh["primitives"]:
            if part.get("material") == which:
                n = doc["accessors"][part["attributes"]["POSITION"]]["count"]
                part["attributes"]["TEXCOORD_1"] = add(doc, blob, np.tile(np.float32([kind, 0]), (n, 1)), "VEC2")
                part["attributes"]["COLOR_0"] = add(doc, blob, np.ones((n, 4), np.float32), "VEC4")
    save(name, doc, blob)
    path = HOME / f"{name}_tex0.png"
    image = Image.open(path).convert("RGB")
    k = image.size[0] / 900
    zone = Image.new("L", image.size)
    for shape in shapes:
        ImageDraw.Draw(zone).polygon([(x * k, y * k) for x, y in shape], 255)
    a = np.asarray(image).copy()
    pane = (a.max(2) < darkest) & (np.asarray(zone) > 0)
    pane = ndimage.binary_closing(ndimage.binary_opening(pane, iterations=1), iterations=2)
    a = np.maximum(a, 46)
    a[pane] = 0
    Image.fromarray(a).save(path)
    print(name, "panes", pane.mean().round(3))


def close_arches(name):
    """Where the wing had torn at the front arch the dark liner showed through; paint it like the wing."""
    doc, blob = load(name)
    hubs = [np.array(n["translation"]) for n in doc["nodes"] if n["name"].startswith("wheel_front")]
    total = 0
    for node in doc["nodes"]:
        if node["name"] not in ("body", "wheels_static"):
            continue
        for part in doc["meshes"][node["mesh"]]["primitives"]:
            a = part["attributes"]
            if "TEXCOORD_1" not in a or "COLOR_0" not in a:
                continue
            p, u, c = table(doc, blob, a["POSITION"]), table(doc, blob, a["TEXCOORD_1"]), table(doc, blob, a["COLOR_0"])
            faces = table(doc, blob, part["indices"]).reshape(-1, 3)
            m = p[faces].mean(1)
            dark = (np.rint(u[faces][:, :, 0]) == 1).all(1)
            chosen = np.zeros(len(faces), bool)
            for hub in hubs:
                r = hub[1]
                off = np.hypot(m[:, 1] - hub[1], m[:, 2] - hub[2])
                chosen |= dark & (off > 1.07 * r) & (off < 2.0 * r) & (m[:, 1] > hub[1] + .10 * r) & (np.sign(m[:, 0]) == np.sign(hub[0])) & (np.abs(m[:, 0]) > abs(hub[0]) - .30)
            v = np.unique(faces[chosen])
            u.flags.writeable = c.flags.writeable = True
            u[v] = (0, 0)
            c[v, :3] = 255 if c.dtype == np.uint8 else 1
            total += int(chosen.sum())
    save(name, doc, blob)
    print(name, "wing faces", total)


def soup(doc, blob, part):
    """One primitive as loose triangles: every attribute per corner."""
    faces = table(doc, blob, part["indices"]).reshape(-1, 3).astype(int)
    return {k: table(doc, blob, i)[faces].astype(float) for k, i in part["attributes"].items()}


def pack(name, doc, blob, changed):
    """Write the model again with some primitives replaced by loose triangles, and nothing left over."""
    fresh, views, accessors = bytearray(), [], []

    def put(array, kind, target, **more):
        fresh.extend(b"\0" * (-len(fresh) % 4))
        views.append({"buffer": 0, "byteOffset": len(fresh), "byteLength": array.nbytes, "target": target})
        fresh.extend(array.tobytes())
        code = {v: k for k, v in KINDS.items()}[array.dtype.type]
        accessors.append({"bufferView": len(views) - 1, "componentType": code, "count": len(array), "type": kind, **more})
        return len(accessors) - 1

    for i, mesh in enumerate(doc["meshes"]):
        for j, part in enumerate(mesh["primitives"]):
            old = {k: doc["accessors"][a] for k, a in part["attributes"].items()}
            if (i, j) in changed:
                data = changed[i, j]
                keys = list(data)
                rows = np.concatenate([np.round(data[k].reshape(-1, data[k].shape[-1]), 4) for k in keys], 1)
                _, first, back = np.unique(rows, axis=0, return_index=True, return_inverse=True)
                arrays = {k: data[k].reshape(-1, data[k].shape[-1])[first] for k in keys}
                index = back.ravel()
            else:
                arrays = {k: table(doc, blob, a) for k, a in part["attributes"].items()}
                index = table(doc, blob, part["indices"]).ravel()
            for k, a in arrays.items():
                kind = KINDS[old[k]["componentType"]]
                a = np.rint(a).astype(kind) if kind != np.float32 else a.astype(kind)
                more = {"normalized": True} if old[k].get("normalized") else {}
                if k == "POSITION":
                    more.update(min=a.min(0).tolist(), max=a.max(0).tolist())
                part["attributes"][k] = put(a, old[k]["type"], 34962, **more)
            part["indices"] = put(index.astype(np.uint32 if index.max() > 65534 else np.uint16), "SCALAR", 34963)
    for image in doc.get("images", []):
        if "bufferView" in image:
            v = doc["bufferViews"][image["bufferView"]]
            fresh.extend(b"\0" * (-len(fresh) % 4))
            views.append({"buffer": 0, "byteOffset": len(fresh), "byteLength": v["byteLength"]})
            fresh.extend(blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]])
            image["bufferView"] = len(views) - 1
    doc["bufferViews"], doc["accessors"] = views, accessors
    save(name, doc, fresh)


CLEAN = 200         # pixels per metre of the measured flank


def flank_map(p, side):
    """How far the bodywork reaches outwards, seen square from the side; and what is seen there."""
    import ctypes, subprocess, tempfile
    binary = Path(tempfile.gettempdir()) / "ortho_glaze.so"
    if not binary.exists():
        subprocess.run(["gcc", "-O3", "-shared", "-fPIC", str(Path(__file__).parent / "ortho.c"), "-o", str(binary), "-lm"], check=True)
    f = ctypes.POINTER(ctypes.c_float)
    t = np.ascontiguousarray(np.stack([p[..., 2], p[..., 1], p[..., 0] * side], -1), np.float32)
    w, h = 6 * CLEAN, 2 * CLEAN
    depth, who = np.full((h, w), -99, np.float32), np.full((h, w), -1, np.int32)
    ctypes.CDLL(str(binary)).ortho(t.ctypes.data_as(f), len(t), ctypes.c_float(-3), ctypes.c_float(0), ctypes.c_float(CLEAN), w, h, depth.ctypes.data_as(f), who.ctypes.data_as(ctypes.POINTER(ctypes.c_int)))
    return depth, who


def clip(d, g, chosen):
    """Keep the part of the chosen triangles where g (one value a corner) is positive."""
    whole = ~chosen | (g > 0).all(1)
    kept = [{k: v[whole] for k, v in d.items()}]
    for ups in (1, 2):
        some = chosen & ((g > 0).sum(1) == ups)
        # Turn each so that the odd corner comes first.
        odd = np.argmax((g[some] > 0) if ups == 1 else (g[some] <= 0), 1)
        order = (odd[:, None] + np.arange(3)) % 3
        q = np.take_along_axis(g[some], order, 1)
        s1, s2 = q[:, 0] / (q[:, 0] - q[:, 1]), q[:, 0] / (q[:, 0] - q[:, 2])
        one, two = {}, {}
        for k, v in d.items():
            a = np.take_along_axis(v[some], order[..., None], 1)
            m1, m2 = a[:, 0] + (a[:, 1] - a[:, 0]) * s1[:, None], a[:, 0] + (a[:, 2] - a[:, 0]) * s2[:, None]
            if k == "TEXCOORD_1":
                m1, m2 = a[:, 0], a[:, 0]
            if ups == 1:
                one[k] = np.stack([a[:, 0], m1, m2], 1)
            else:
                one[k], two[k] = np.stack([m1, a[:, 1], a[:, 2]], 1), np.stack([m1, a[:, 2], m2], 1)
        kept += [one, two] if two else [one]
    return {k: np.concatenate([a[k] for a in kept]) for k in d}


def new_arches(name, wide=.17, stops=(2, 3, 5, 6, 7, 8), axle="front"):
    """The thinned wings had crumpled round the front wheels. Take that ring out and lay a smooth one in its place,
    stretched between the sound bodywork around it, with a clean lip turned inwards."""
    from scipy import ndimage
    doc, blob = load(name)
    hubs = [np.array(n["translation"]) for n in doc["nodes"] if n["name"].startswith("wheel_" + axle)]
    changed, note = {}, []
    for node in doc["nodes"]:
        if node["name"] not in ("body", "wheels_static"):
            continue
        for j, part in enumerate(doc["meshes"][node["mesh"]]["primitives"]):
            if "TEXCOORD_1" not in part["attributes"]:
                continue
            d = soup(doc, blob, part)
            for hub in hubs:
                side, r = np.sign(hub[0]), hub[1]
                near = lambda q: np.hypot(q[..., 2] - hub[2], q[..., 1] - hub[1])
                # Fine enough here to be cut along a circle.
                for _ in range(2):
                    p = d["POSITION"]
                    long = np.linalg.norm(p - np.roll(p, 1, 1), axis=2).max(1)
                    big = (long > .09) & (near(p).min(1) < r * 1.1 + wide + .05) & (p[..., 0].mean(1) * side > abs(hub[0]) - .3) & (np.rint(d["TEXCOORD_1"][:, 0, 0]) == 0)
                    for k, a in d.items():
                        b = a[big]
                        m = (b + np.roll(b, -1, 1)) / 2
                        d[k] = np.concatenate([a[~big], np.stack([b[:, 0], m[:, 0], m[:, 2]], 1), np.stack([m[:, 0], b[:, 1], m[:, 1]], 1), np.stack([m[:, 2], m[:, 1], b[:, 2]], 1), np.stack([m[:, 0], m[:, 1], m[:, 2]], 1)])
                p, kind = d["POSITION"], np.rint(d["TEXCOORD_1"][:, 0, 0]).astype(int)
                skin = ~(np.isin(kind, (1,)) & (near(p.mean(1)) < r * 1.45))
                depth, who = flank_map(p[skin], side)
                seen = np.where(who >= 0, kind[skin][who], -1)
                z, y = np.meshgrid((np.arange(depth.shape[1]) + .5) / CLEAN - 3, (np.arange(depth.shape[0]) + .5) / CLEAN)
                far = np.hypot(z - hub[2], y - hub[1])
                low = y[(who >= 0) & (np.abs(z - hub[2]) < r + .35) & (far > r * 1.12)].min() + .015
                inner = r * 1.115
                turn = np.arctan2(y - hub[1], z - hub[2])
                sectors = np.radians(np.linspace(-32, 212, 41))
                reach = []
                for a in sectors:
                    beam = np.arange(inner + .03, inner + wide + .012, .005)
                    u, v = ((hub[2] + np.cos(a) * beam + 3) * CLEAN).astype(int), ((hub[1] + np.sin(a) * beam) * CLEAN).astype(int)
                    ok = (v >= 0) & (v < depth.shape[0])
                    other = ok & np.isin(seen[np.clip(v, 0, depth.shape[0] - 1), u], stops)
                    reach.append(max(beam[np.argmax(other)] - .015 if other.any() else inner + wide, inner + .03))
                reach = ndimage.minimum_filter1d(np.array(reach), 3)
                angle = np.where(turn < sectors[0], turn + 2 * np.pi, turn)
                edge = np.interp(angle, sectors, reach)
                valid = (who >= 0) & (far > edge) & (seen >= 0) & (depth > abs(hub[0]) - .35)
                # Laplace's membrane across everything taken out, held by the sound skin around it.
                box = (np.abs(z - hub[2]) < r + .62) & (y < hub[1] + r + .5)
                _, at = ndimage.distance_transform_edt(~valid, return_indices=True)
                field = depth[tuple(at)].astype(np.float32)
                free = box & ~valid
                for step in (24, 12, 6, 3, 1.5):
                    for _ in range(60):
                        smooth = ndimage.gaussian_filter(field, step)
                        field[free] = smooth[free]
                field = np.where(free, field, ndimage.gaussian_filter(field, 1.2))
                sample = lambda zz, yy: ndimage.map_coordinates(field, [yy * CLEAN - .5, (zz + 3) * CLEAN - .5], order=1, mode="nearest")
                m = p.mean(1)
                a = np.arctan2(m[:, 1] - hub[1], m[:, 2] - hub[2])
                a = np.where(a < sectors[0], a + 2 * np.pi, a)
                outside = np.isin(kind, (0, 2)) & (m[:, 0] * side > abs(hub[0]) - .22)
                gone = (kind == 1) & (near(m) < np.interp(a, sectors, reach)) & (m[:, 0] * side > sample(m[:, 2], m[:, 1]) - .035) & (near(m) > r * 1.05)
                # The ring itself; the outermost row slips under what stays.
                rows = [0., .012, .04, .30, .65, 1.]
                grid = []
                for f in rows:
                    q = inner + (reach - inner) * f if f > .04 else inner + f * .6
                    zz, yy = hub[2] + np.cos(sectors) * q, np.maximum(hub[1] + np.sin(sectors) * q, low)
                    xx = sample(zz, yy) + (.006 if f in (.012, .04) else 0.) + (.001 if f == .30 else 0)
                    grid.append(np.stack([xx * side, yy, zz], -1))
                q = reach + .02
                zz, yy = hub[2] + np.cos(sectors) * q, np.maximum(hub[1] + np.sin(sectors) * q, low)
                grid.append(np.stack([(sample(zz, yy) - .004) * side, yy, zz], -1))
                grid = np.array(grid)
                # Lip, then the dark well.
                lip = grid[0] - np.array([side * .035, 0, 0])
                well = np.stack([np.full(len(sectors), side * (abs(hub[0]) - .24)), lip[:, 1], lip[:, 2]], -1)

                def sheet_of(g, code, tone, smooth):
                    a0, b0, c0, d0 = g[:-1, :-1], g[1:, :-1], g[1:, 1:], g[:-1, 1:]
                    t = np.concatenate([np.stack([a0, b0, c0], 2).reshape(-1, 3, 3), np.stack([a0, c0, d0], 2).reshape(-1, 3, 3)])
                    du, dv = np.gradient(g, axis=0), np.gradient(g, axis=1)
                    n = np.cross(du, dv)
                    n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
                    flip = 1.
                    if smooth:
                        flip = np.sign((n[..., 0] * side).mean())
                    else:       # towards the hub
                        way = np.stack([np.zeros(g.shape[:2]), hub[1] - g[..., 1], hub[2] - g[..., 2]], -1)
                        flip = np.sign((n * way).sum(-1).mean())
                    n = n * flip
                    nn = np.concatenate([np.stack([n[:-1, :-1], n[1:, :-1], n[1:, 1:]], 2).reshape(-1, 3, 3), np.stack([n[:-1, :-1], n[1:, 1:], n[:-1, 1:]], 2).reshape(-1, 3, 3)])
                    solid = np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1) > 1e-7
                    t, nn = t[solid], nn[solid]
                    # Godot shows the side whose corners run clockwise in glTF's counter-clockwise sense: match the normal.
                    wrong = (np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]) * nn[:, 0]).sum(1) < 0
                    t[wrong], nn[wrong] = t[wrong][:, ::-1], nn[wrong][:, ::-1]
                    made = {k: np.zeros((len(t), 3, v.shape[-1])) for k, v in d.items()}
                    made["POSITION"], made["NORMAL"] = t, nn
                    made["COLOR_0"][:] = 255 if d["COLOR_0"].max() > 1.5 else 1.
                    made["COLOR_0"][..., :3] *= tone
                    made["TEXCOORD_1"][..., 0] = code
                    return made

                extra = [sheet_of(grid, 0, 1., True), sheet_of(np.stack([grid[0], lip]), 0, 1., False), sheet_of(np.stack([lip, well]), 1, .02, False)]
                c = np.arctan2(p[..., 1] - hub[1], p[..., 2] - hub[2])
                c = np.where(c < sectors[0], c + 2 * np.pi, c)
                rest = clip({k: v[~gone] for k, v in d.items()}, (near(p) - np.interp(c, sectors, reach))[~gone], outside[~gone])
                d = {k: np.concatenate([v] + [e[k] for e in extra]) for k, v in rest.items()}
                note.append(len(d["POSITION"]))
            changed[node["mesh"], j] = d
    pack(name, doc, blob, changed)
    print(name, "arches renewed", note)


def polish(name, reach=.075, angle=28.):
    """Thinning left the skin faceted, and polished paint shows every facet. Average the shading over a hand's breadth
    among surfaces that face much the same way; edges and creases stay."""
    from scipy.spatial import cKDTree
    doc, blob = load(name)
    changed = {}
    for node in doc["nodes"]:
        if node["name"] not in ("body", "wheels_static"):
            continue
        for j, part in enumerate(doc["meshes"][node["mesh"]]["primitives"]):
            if "TEXCOORD_1" not in part["attributes"]:
                continue
            d = soup(doc, blob, part)
            skin = np.isin(np.rint(d["TEXCOORD_1"][:, 0, 0]), (0, 3, 12))
            p = d["POSITION"][skin]
            if not len(p):
                continue
            flat = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
            area = np.linalg.norm(flat, axis=1)
            flat /= np.maximum(area, 1e-12)[:, None]
            # Even samples over the skin, each with the normal of its face.
            n = np.clip(np.ceil(area / 2 / .0005), 1, 300).astype(int)
            owner = np.repeat(np.arange(len(p)), n)
            r = np.random.default_rng(2).random((len(owner), 2))
            r[r.sum(1) > 1] = 1 - r[r.sum(1) > 1]
            cloud = p[owner, 0] + (p[owner, 1] - p[owner, 0]) * r[:, :1] + (p[owner, 2] - p[owner, 0]) * r[:, 1:]
            corner, own = p.reshape(-1, 3), d["NORMAL"][skin].reshape(-1, 3)
            # Leave alone what faces away from its own corner normal.
            face = np.repeat(flat, 3, 0)
            own = np.where(((own * face).sum(1) < .3)[:, None], face, own)
            tree = cKDTree(cloud)
            soft = own / np.maximum(np.linalg.norm(own, axis=1, keepdims=True), 1e-9)
            limit = np.cos(np.radians(angle))
            near, who = tree.query(corner, k=48, distance_upper_bound=reach, workers=-1)
            ok = np.isfinite(near)
            who = np.where(ok, who, 0)
            around = flat[owner[who]]
            for _ in range(2):
                like = np.einsum("nkc,nc->nk", around, soft)
                weight = ok * np.exp(-(np.where(ok, near, 1) / reach) ** 2 * 2) * np.clip((like - limit) / (1 - limit), 0, 1) ** .5
                total = (around * weight[..., None]).sum(1) + soft * .15
                soft = total / np.maximum(np.linalg.norm(total, axis=1, keepdims=True), 1e-9)
            d["NORMAL"][skin] = soft.reshape(-1, 3, 3)
            changed[node["mesh"], j] = d
    pack(name, doc, blob, changed)
    print(name, "polished")


def uncover_lamps(name, x, y, z, kind=None):
    """Bonnet skin that thinning had pulled across a lamp: taken away, or (kind) made part of the lens."""
    doc, blob = load(name)
    changed, total = {}, 0
    for node in doc["nodes"]:
        if node["name"] not in ("body", "wheels_static"):
            continue
        for j, part in enumerate(doc["meshes"][node["mesh"]]["primitives"]):
            if "TEXCOORD_1" not in part["attributes"]:
                continue
            d = soup(doc, blob, part)
            for axis, at in ((0, x[0]), (0, x[1]), (0, -x[0]), (0, -x[1]), (1, y[0]), (1, y[1])):
                p = d["POSITION"]
                skin = (np.rint(d["TEXCOORD_1"][:, 0, 0]) == 0) & (p[..., 2].mean(1) < z)
                g = p[..., axis] - at
                cross = skin & (g.min(1) < -1e-4) & (g.max(1) > 1e-4)
                some = {k: v[cross] for k, v in d.items()}
                every = np.ones(int(cross.sum()), bool)
                both = [clip(some, k * g[cross], every) for k in (1, -1)]
                d = {k: np.concatenate([v[~cross]] + [b[k] for b in both]) for k, v in d.items()}
            p = d["POSITION"]
            m = p.mean(1)
            m[:, 0] = np.abs(m[:, 0])
            n = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
            n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
            here = (np.rint(d["TEXCOORD_1"][:, 0, 0]) == 0) & (m[:, 0] > x[0]) & (m[:, 0] < x[1]) & (m[:, 1] > y[0]) & (m[:, 1] < y[1]) & (m[:, 2] < z) & (np.abs(n[:, 1]) < .8)
            total += int(here.sum())
            if kind is None:
                d = {k: v[~here] for k, v in d.items()}
            else:
                d["TEXCOORD_1"][here] = (kind, .3)
            changed[node["mesh"], j] = d
    pack(name, doc, blob, changed)
    print(name, "lamp faces", total)


def box(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


if __name__ == "__main__":
    hino500()
    hinobox()
    sheet("quest", "quest_skin", 20, [[(180, 356), (332, 360), (334, 434), (276, 432), (238, 404)], [(343, 362), (560, 372), (574, 388), (570, 415), (556, 436), (346, 432)],
                                      [(180, 551), (332, 555), (334, 628), (262, 626), (232, 600)], [(343, 557), (560, 567), (574, 583), (570, 610), (556, 632), (346, 627)],
                                      [(160, 645), (249, 668), (233, 750), (245, 846), (162, 868), (130, 800), (128, 720)], [(655, 84), (846, 84), (828, 153), (668, 150)]], 44)
    sheet("kamaz", "kamaz_skin", 19, [box(130, 612, 207, 690), box(214, 612, 262, 690), box(410, 764, 468, 850), box(350, 616, 522, 720)], 78)
    for name in ("accent", "altima", "azera", "camry", "commuter", "prius", "sonata"):
        close_arches(name)
    # These start from the models as thinned; run once.
    for name in ("accent", "altima", "azera", "camry", "commuter", "prius", "sonata"):
        new_arches(name)
        new_arches(name, .30 if name == "camry" else .13, axle="rear")
    new_arches("voyager", .13, (1, 2, 3, 5, 6, 7, 8))
    uncover_lamps("accent", (.445, .64), (.603, .727), -1.7)
    uncover_lamps("cruiser", (0., .775), (.875, 1.085), -1.95)
    uncover_lamps("voyager", (.60, .885), (.625, .755), -1.85, 5)
    for name in PRIVATE:
        polish(name)
