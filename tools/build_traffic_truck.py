#!/usr/bin/env python3
"""Single-material traffic LOD of the owner-supplied Tatra truck (CC BY 4.0, see ATTRIBUTION.txt).

First: npx @gltf-transform/cli weld dump_truck.glb w.glb && npx @gltf-transform/cli simplify w.glb t.glb --ratio 0.16 --error 0.02
Then: python3 tools/build_traffic_truck.py t.glb
Texture colour is baked to vertices so a truck costs one draw call. Shape is the artist's, only decimated.
"""
import sys
from pathlib import Path
import numpy as np
import trimesh

scene = trimesh.load(sys.argv[1], force='scene', process=False)
points, normals, colors, faces, count = [], [], [], [], 0
for mesh in scene.dump():
    material = mesh.visual.material
    base = np.array(material.baseColorFactor if material.baseColorFactor is not None else [255]*4, float)[:3]
    image = material.baseColorTexture
    uv = getattr(mesh.visual, 'uv', None)
    if image is not None and uv is not None:
        pixels = np.asarray(image.convert('RGB'), float)
        h, w = pixels.shape[:2]
        centre = uv[mesh.faces].mean(1) % 1.0
        tint = pixels[np.clip(((1-centre[:, 1])*h).astype(int), 0, h-1), np.clip((centre[:, 0]*w).astype(int), 0, w-1)]*base/255
    else:
        tint = np.repeat(base[None], len(mesh.faces), 0)
    tri = mesh.vertices[mesh.faces]
    points.append(tri.reshape(-1, 3))
    normals.append(mesh.vertex_normals[mesh.faces].reshape(-1, 3))
    colors.append(np.repeat(tint, 3, 0))
points, normals, colors = np.concatenate(points), np.concatenate(normals), np.concatenate(colors)
keep = np.arange(len(points)).reshape(-1, 3)
out = trimesh.Trimesh(points, keep, vertex_normals=normals, process=False)
out.visual = trimesh.visual.ColorVisuals(out, vertex_colors=np.column_stack([colors, np.full(len(colors), 255)]).astype(np.uint8))
path = Path(__file__).resolve().parent.parent/'assets/traffic/truck.glb'
path.write_bytes(trimesh.Scene(out).export(file_type='glb', include_normals=True))
print('triangles', len(keep), 'size', np.round(out.extents, 2), path.stat().st_size)
