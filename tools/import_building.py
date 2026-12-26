#!/usr/bin/env python3
"""The owner's five-storey institute block as street scenery: python3 tools/import_building.py SOURCE/nii3.glb

Recentred, scaled to the college plots, window joinery thinned and textures resized. Shape and textures are the artist's.
"""
import json, struct, sys
from pathlib import Path
import numpy as np
from PIL import Image
sys.path.insert(0, str(Path(__file__).parent))
from import_fleet import load, thin
from refine_traffic import shade

SCALE = 0.66
corners, uv, mat, mats, picture = load(Path(sys.argv[1]))
corners = corners * SCALE
low, high = corners.reshape(-1, 3).min(0), corners.reshape(-1, 3).max(0)
corners -= [(low[0] + high[0]) / 2, low[1], (low[2] + high[2]) / 2]
views, chunks, accessors, images, textures, materials, primitives, offset = [], [], [], [], [], [], [], 0
OUT = Path(__file__).resolve().parent.parent / "assets/scenery/institute.glb"
# Walls and roofs keep their pictures; joinery and trim keep their average colour in one shared surface.
TILED = {"M_Brick_red": 512, "M_White_bricks": 512, "M_Concrete": 256, "M_Tar": 256}
plain = {"P": [], "C": []}


def store(raw, target=None, **entry):
    global offset
    data = raw.tobytes() if isinstance(raw, np.ndarray) else raw
    views.append({"buffer": 0, "byteOffset": offset, "byteLength": len(data), **({"target": target} if target else {})})
    data += b"\0" * (-len(data) % 4)
    chunks.append(data)
    offset += len(data)
    if entry:
        accessors.append({"bufferView": len(views) - 1, "count": len(raw), **entry})
        return len(accessors) - 1
    return len(views) - 1


total = 0


def surface(name, corners, made, uv=None, tone=None):
    global total
    corners = np.round(corners, 3)
    solid = np.linalg.norm(np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0]), axis=1) > 1e-6
    corners = corners[solid]
    total += len(corners)
    normal = shade(corners, np.zeros(len(corners), int)).reshape(-1, 3)
    extra = np.round(uv[solid].reshape(-1, 2), 4) if uv is not None else np.repeat(tone[solid], 3, 0)
    rows = np.concatenate([corners.reshape(-1, 3), np.round(normal, 2), extra], 1)
    rows, back = np.unique(rows, axis=0, return_inverse=True)
    place = rows[:, :3].astype(np.float32)
    attributes = {"POSITION": store(place, 34962, componentType=5126, type="VEC3", min=place.min(0).tolist(), max=place.max(0).tolist()),
                  "NORMAL": store(rows[:, 3:6].astype(np.float32), 34962, componentType=5126, type="VEC3")}
    if uv is not None:
        attributes["TEXCOORD_0"] = store(rows[:, 6:8].astype(np.float32), 34962, componentType=5126, type="VEC2")
    else:
        paint = np.c_[np.rint(rows[:, 6:9] * 255), np.full(len(rows), 255)].astype(np.uint8)
        attributes["COLOR_0"] = store(paint, 34962, componentType=5121, type="VEC4", normalized=True)
    materials.append({"name": name, "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": .9, **made}})
    primitives.append({"material": len(materials) - 1, "attributes": attributes,
                       "indices": store(back.ravel().astype(np.uint16 if len(rows) < 65536 else np.uint32), 34963, componentType=5123 if len(rows) < 65536 else 5125, type="SCALAR")})


SHARE = {"M_Window_frame_wood": 5000, "M_Rusty_metal": 700, "M_Zinc": 900, "M_Window_frame_metal": 600, "lambert1": 200, "M_Golden_metal": 60}
for i in np.unique(mat):
    here = mat == i
    n = here.sum()
    data = {"P": corners[here], "U": uv[here], "B": np.tile([-1e4, -1e4, 1e4, 1e4], (n, 1)), "K": np.zeros(n, int), "G": np.zeros(n, int)}
    name = mats[i]["name"]
    data = thin(data, SHARE.get(name, 1100), .10, 60)
    pbr = mats[i].get("pbrMetallicRoughness", {})
    if name in TILED:
        file = OUT.with_name(f"institute_{name[2:].lower()}.jpg")
        picture(pbr["baseColorTexture"]["index"]).convert("RGB").resize((TILED[name],) * 2, Image.LANCZOS).save(file, quality=86)
        images.append({"uri": file.name})
        textures.append({"source": len(images) - 1})
        surface(name, data["P"], {"baseColorTexture": {"index": len(textures) - 1}}, uv=data["U"])
    elif "glass" in name.lower():
        surface(name, data["P"], {"roughnessFactor": .18}, tone=np.tile([.05, .06, .07], (len(data["P"]), 1)))
    else:
        if "baseColorTexture" in pbr:
            tone = (np.asarray(picture(pbr["baseColorTexture"]["index"]).convert("RGB"), float).mean((0, 1)) / 255) ** 2.2
        else:
            tone = np.array(pbr.get("baseColorFactor", [1, 1, 1, 1]))[:3]
        plain["P"].append(data["P"])
        plain["C"].append(np.tile(np.round(tone, 3), (len(data["P"]), 1)))
surface("trim", np.concatenate(plain["P"]), {}, tone=np.concatenate(plain["C"]))
doc = {"asset": {"version": "2.0", "generator": "tools/import_building.py"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"name": "institute", "mesh": 0}],
       "meshes": [{"name": "institute", "primitives": primitives}], "materials": materials, "textures": textures, "images": images,
       "bufferViews": views, "accessors": accessors, "buffers": [{"byteLength": offset}]}
head = json.dumps(doc, separators=(",", ":")).encode()
head += b" " * (-len(head) % 4)
body = b"".join(chunks)
OUT.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(body)) + struct.pack("<I4s", len(head), b"JSON") + head + struct.pack("<I4s", len(body), b"BIN\0") + body)
print("faces", total, "size", np.round((high - low), 2), "KB", OUT.stat().st_size // 1024, "surfaces", len(primitives))
