"""Resize embedded artist-model textures after Blender export (Pillow).
Rebuild aligned GLB buffer views without changing mesh data or UVs.
"""
import io
import json
import struct
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1] / "assets"
stats = json.loads((ROOT / "artist_asset_stats.json").read_text())
for name, info in stats.items():
    path = ROOT / name
    data = path.read_bytes()
    json_len, = struct.unpack_from("<I", data, 12)
    doc = json.loads(data[20:20 + json_len])
    source = data[28 + json_len:]
    images = {im["bufferView"]: im for im in doc.get("images", [])}
    target = bytearray()
    for i, view in enumerate(doc["bufferViews"]):
        offset = view.get("byteOffset", 0)
        raw = source[offset:offset + view["byteLength"]]
        if i in images and name != "vehicles/cng.glb":
            img = Image.open(io.BytesIO(raw))
            # Keep the palette bus texture and the artist-supplied glass alpha.
            limit = 256 if "normal" in images[i].get("name", "").lower() else 512
            if max(img.size) > limit:
                img.thumbnail((limit, limit), Image.Resampling.LANCZOS)
                out = io.BytesIO()
                if "A" in img.getbands() and img.getextrema()[-1][0] < 255:
                    img.save(out, "PNG", optimize=True)
                    images[i]["mimeType"] = "image/png"
                else:
                    img.convert("RGB").save(out, "JPEG", quality=84, optimize=True)
                    images[i]["mimeType"] = "image/jpeg"
                raw = out.getvalue()
        target.extend(b"\0" * (-len(target) % 4))
        view["byteOffset"] = len(target)
        view["byteLength"] = len(raw)
        target.extend(raw)
    target.extend(b"\0" * (-len(target) % 4))
    doc["buffers"][0]["byteLength"] = len(target)
    encoded = json.dumps(doc, separators=(",", ":")).encode()
    encoded += b" " * (-len(encoded) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(encoded) + len(target))
                     + struct.pack("<I4s", len(encoded), b"JSON") + encoded
                     + struct.pack("<I4s", len(target), b"BIN\0") + target)
    info["bytes"] = path.stat().st_size
    print(name, info["bytes"])
(ROOT / "artist_asset_stats.json").write_text(json.dumps(stats, indent=2) + "\n")
