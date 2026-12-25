#!/usr/bin/env python3
"""Convert artist vehicles and street props from the OSRF Gazebo model database (CC BY 3.0) to small GLBs.

git clone https://github.com/osrf/gazebo_models SOURCE && python3 tools/import_traffic_models.py SOURCE
Changes: metres, ground aligned, forward -Z, one body and one wheel material, textures resized, glazing darkened.
Geometry is the artists' own; nothing is generated. Needs numpy, trimesh, pycollada and Pillow at build time.
"""
import sys
from pathlib import Path
import numpy as np
import trimesh
from PIL import Image

OUT = Path(__file__).resolve().parent.parent / 'assets/traffic'
# name: folder, mesh, real length in metres, forward sign along the source y axis
VEHICLES = {
    'sedan': ('prius_hybrid', 'Hybrid.obj', 4.45),
    'hatchback': ('hatchback', 'hatchback.obj', 3.95),
    'suv': ('suv', 'suv.obj', 4.75),
    'pickup': ('pickup', 'pickup.dae', 5.2),
    'city_bus': ('bus', 'bus.obj', 9.4),
    'ambulance': ('ambulance', 'ambulance.obj', 5.9),
}
PROPS = {'dumpster': ('dumpster', 'dumpster.dae', 1.9)}


def picture(material, folder):
    image = getattr(material, 'image', None)
    if image is None:
        image = getattr(material, 'baseColorTexture', None)
    if image is None:
        names = sorted((folder/'materials/textures').glob('*'))
        label = str(getattr(material, 'name', '')).lower()
        pick = [n for n in names if ('wheel' in n.stem.lower()) == ('wheel' in label) and 'spec' not in n.stem.lower()]
        image = Image.open(pick[0] if pick else folder.parent/'hatchback/materials/textures/wheels3.png')
    return image


def wear(image):
    # Years of Dhaka traffic: scraped paint, rust runs and road dust over the artist's shading.
    a = np.asarray(image, float).copy()
    r = np.random.default_rng(12)
    h, w = a.shape[:2]
    soft = lambda n, seed: np.asarray(Image.fromarray((np.random.default_rng(seed).random((n, n))*255).astype(np.uint8)).resize((w, h), Image.BICUBIC), float)/255
    a *= (.78+.3*soft(24, 1))[..., None]
    for _ in range(150):
        x, y, length = r.integers(0, w), r.integers(0, h), int(r.integers(20, 190))
        thick = int(r.integers(1, 4))
        a[y:y+thick, x:x+length] = a[y:y+thick, x:x+length]*.45+np.array([92, 78, 66])*.5
    rust = np.clip((soft(70, 2)*.6+soft(200, 3)*.4-.66)*9, 0, 1)[..., None]
    a = a*(1-rust*.75)+np.array([104, 66, 42])*rust*.75
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def convert(source, name, entry, axis_long=1):
    folder, mesh, length = source/entry[0], entry[1], entry[2]
    scene = trimesh.load(folder/'meshes'/mesh, force='scene', process=False)
    parts = [g for g in scene.dump() if isinstance(g, trimesh.Trimesh)]
    low, high = np.min([p.bounds[0] for p in parts], 0), np.max([p.bounds[1] for p in parts], 0)
    scale = length/(high-low)[axis_long if name != 'dumpster' else 0]
    middle = (low+high)/2
    out = trimesh.Scene()
    for index, part in enumerate(parts):
        v = (part.vertices-[middle[0], middle[1], low[2]])*scale
        # Source is z-up with the bonnet towards -y; Godot wants y-up and forward -z.
        flat = np.column_stack([-v[:, 0], v[:, 2], v[:, 1]]) if name in FLIP else np.column_stack([v[:, 0], v[:, 2], -v[:, 1]])
        faces = part.faces
        label = str(getattr(part.visual.material, 'name', '') or list(scene.geometry)[index])
        uv = np.array(part.visual.uv)
        image = picture(part.visual.material, folder)
        kind = 'wheel' if 'heel' in label or label.endswith('_1') else ('glass' if 'indow' in label else ('cabin' if 'nterior' in label else 'body'))
        if kind == 'glass':
            material = trimesh.visual.material.PBRMaterial(name='glass', baseColorFactor=[24, 30, 34, 255], roughnessFactor=.25, metallicFactor=0)
        else:
            if name in ('hatchback', 'city_bus') and kind == 'body' and image.mode == 'RGBA':
                # The artist masks glazing in alpha; bake it as dark glass.
                layer = Image.new('RGBA', image.size, (26, 31, 35, 255))
                layer.alpha_composite(image)
                image = layer
            image = image.convert('RGB')
            if name == 'city_bus' and kind == 'body':
                image = wear(image)
            side = {'body': 512, 'cabin': 128, 'wheel': 128}[kind]
            image = image.resize((side, side), Image.LANCZOS)
            material = trimesh.visual.material.PBRMaterial(name=kind, baseColorTexture=image, roughnessFactor=.55 if kind == 'body' else .9, metallicFactor=0)
        mesh_out = trimesh.Trimesh(flat, faces, process=False)
        mesh_out.visual = trimesh.visual.TextureVisuals(uv=uv, material=material)
        mesh_out.vertex_normals
        out.add_geometry(mesh_out, node_name=kind, geom_name=kind)
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT/f'{name}.glb'
    path.write_bytes(out.export(file_type='glb', include_normals=True))
    size = out.bounds[1]-out.bounds[0]
    print(name, 'triangles', sum(len(g.faces) for g in out.geometry.values()), 'size', np.round(size, 2), list(out.geometry), path.stat().st_size)


# These four are drawn nose-first along +y in the source.
FLIP = {'sedan', 'hatchback', 'ambulance', 'city_bus'}
if __name__ == '__main__':
    for name, entry in {**VEHICLES, **PROPS}.items():
        convert(Path(sys.argv[1]), name, entry)
