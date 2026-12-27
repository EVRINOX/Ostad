#!/usr/bin/env python3
"""Mark the glass that earlier conversions left as paint: python3 tools/glaze_traffic.py

hino500: its cab panes came through as dark plastic. quest: windows are part of its texture; they become pure black, which
assets/vehicle.gdshader takes for clear glass on a livery sheet, and everything else is kept off pure black.
Safe to run twice.
"""
import json, struct
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

HOME = Path(__file__).resolve().parent.parent / "assets/traffic"
KINDS = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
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


def box(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


if __name__ == "__main__":
    hino500()
    sheet("quest", "quest_skin", 20, [[(180, 356), (332, 360), (334, 434), (276, 432), (238, 404)], [(343, 362), (560, 372), (574, 388), (570, 415), (556, 436), (346, 432)],
                                      [(180, 551), (332, 555), (334, 628), (262, 626), (232, 600)], [(343, 557), (560, 567), (574, 583), (570, 610), (556, 632), (346, 627)],
                                      [(160, 645), (249, 668), (233, 750), (245, 846), (162, 868), (130, 800), (128, 720)], [(655, 84), (846, 84), (828, 153), (668, 150)]], 44)
    sheet("kamaz", "kamaz_skin", 19, [box(130, 612, 207, 690), box(214, 612, 262, 690), box(410, 764, 468, 850), box(350, 616, 522, 720)], 78)
    for name in ("accent", "altima", "azera", "camry", "commuter", "prius", "sonata"):
        close_arches(name)
