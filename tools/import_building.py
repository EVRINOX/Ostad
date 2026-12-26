#!/usr/bin/env python3
"""The owner's five-storey institute block as street scenery: python3 tools/import_building.py SOURCE/nii3.glb

Recentred, scaled to the college plots, window joinery thinned and textures resized. Shape and textures are the artist's.
"""
import io, json, struct, sys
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
for i in np.unique(mat):
    here = mat == i
    n = here.sum()
    data = {"P": corners[here], "U": uv[here], "B": np.tile([-1e4, -1e4, 1e4, 1e4], (n, 1)), "K": np.zeros(n, int), "G": np.zeros(n, int)}
    name = mats[i]["name"]
    share = {"M_Window_frame_wood": 6000, "M_Rusty_metal": 900, "M_Zinc": 1200, "M_Window_frame_metal": 700, "lambert1": 300, "M_Golden_metal": 100}.get(name, 1600)
    data = thin(data, share, .10, 60)
    total += len(data["P"])
    normal = shade(data["P"], data["K"]).reshape(-1, 3)
    rows = np.concatenate([np.round(data["P"].reshape(-1, 3), 3), np.round(normal, 2), np.round(data["U"].reshape(-1, 2), 4)], 1)
    rows, back = np.unique(rows, axis=0, return_inverse=True)
    place = rows[:, :3].astype(np.float32)
    pbr = mats[i].get("pbrMetallicRoughness", {})
    made = {"metallicFactor": 0, "roughnessFactor": .9, "baseColorFactor": pbr.get("baseColorFactor", [1, 1, 1, 1])}
    if "baseColorTexture" in pbr:
        image = picture(pbr["baseColorTexture"]["index"]).convert("RGB")
        side = 512 if "rick" in name else 256
        held = io.BytesIO()
        image.resize((side, side), Image.LANCZOS).save(held, "JPEG", quality=84)
        images.append({"mimeType": "image/jpeg", "bufferView": store(held.getvalue()), "name": name})
        textures.append({"source": len(images) - 1})
        made["baseColorTexture"] = {"index": len(textures) - 1}
    if "glass" in name.lower():
        made.update(roughnessFactor=.18, baseColorFactor=[.05, .06, .07, 1])
    materials.append({"name": name, "pbrMetallicRoughness": made})
    primitives.append({"material": len(materials) - 1, "attributes": {
        "POSITION": store(place, 34962, componentType=5126, type="VEC3", min=place.min(0).tolist(), max=place.max(0).tolist()),
        "NORMAL": store(rows[:, 3:6].astype(np.float32), 34962, componentType=5126, type="VEC3"),
        "TEXCOORD_0": store(rows[:, 6:8].astype(np.float32), 34962, componentType=5126, type="VEC2")},
        "indices": store(back.ravel().astype(np.uint32), 34963, componentType=5125, type="SCALAR")})
doc = {"asset": {"version": "2.0", "generator": "tools/import_building.py"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"name": "institute", "mesh": 0}],
       "meshes": [{"name": "institute", "primitives": primitives}], "materials": materials, "textures": textures, "images": images,
       "bufferViews": views, "accessors": accessors, "buffers": [{"byteLength": offset}]}
head = json.dumps(doc, separators=(",", ":")).encode()
head += b" " * (-len(head) % 4)
body = b"".join(chunks)
out = Path(__file__).resolve().parent.parent / "assets/scenery/institute.glb"
out.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(body)) + struct.pack("<I4s", len(head), b"JSON") + head + struct.pack("<I4s", len(body), b"BIN\0") + body)
print("faces", total, "size", np.round((high - low), 2), "KB", out.stat().st_size // 1024, "surfaces", len(primitives))
