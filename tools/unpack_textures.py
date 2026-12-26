#!/usr/bin/env python3
"""Move pictures packed inside GLBs to files beside them: python3 tools/unpack_textures.py assets/traffic/x.glb ...

Godot then imports them like every other texture of the project (compressed for the graphics card, with mipmaps)
instead of re-encoding them as Basis Universal during the scene import. The pictures are copied byte for byte.
"""
import json, struct, sys
from pathlib import Path

for name in sys.argv[1:]:
    path = Path(name)
    raw = path.read_bytes()
    size = struct.unpack("<I", raw[12:16])[0]
    doc, blob = json.loads(raw[20:20 + size]), raw[28 + size:]
    packed = [i for i in doc.get("images", []) if "bufferView" in i]
    if not packed:
        continue
    gone = {i["bufferView"] for i in packed}
    for n, image in enumerate(doc["images"]):
        if "bufferView" not in image:
            continue
        view = doc["bufferViews"][image.pop("bufferView")]
        start = view.get("byteOffset", 0)
        kind = "png" if image.pop("mimeType") == "image/png" else "jpg"
        file = path.with_name(f"{path.stem}_tex{n}.{kind}")
        file.write_bytes(blob[start:start + view["byteLength"]])
        image["uri"] = file.name
    # Close the gaps the pictures left.
    body, views, new = b"", [], {}
    for n, view in enumerate(doc["bufferViews"]):
        if n in gone:
            continue
        start = view.get("byteOffset", 0)
        new[n] = len(views)
        body += b"\0" * (-len(body) % 4)
        views.append({**view, "byteOffset": len(body)})
        body += blob[start:start + view["byteLength"]]
    body += b"\0" * (-len(body) % 4)
    for accessor in doc["accessors"]:
        if "bufferView" in accessor:
            accessor["bufferView"] = new[accessor["bufferView"]]
    doc["bufferViews"], doc["buffers"] = views, [{"byteLength": len(body)}]
    head = json.dumps(doc, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(body)) + struct.pack("<I4s", len(head), b"JSON") + head + struct.pack("<I4s", len(body), b"BIN\0") + body)
    print(path.name, len(packed), "pictures")
