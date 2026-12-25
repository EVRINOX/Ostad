#!/usr/bin/env python3
"""Give the licensed vehicle models turning wheels.

Triangles that lie inside a wheel's cylinder move to their own node with its origin on the axle.
Nothing is remodelled. A second node, wheels_static, keeps all wheels together for distant vehicles.
Usage: python3 tools/split_wheels.py            (standard library + numpy; skips models already split)
"""
import json
import struct
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parent.parent / 'assets'
# Axles: z, radius, |x| from, |x| to (0 = a single centre wheel).
MODELS = {
    'traffic/sedan': [(-1.405, .295, .60, .88), (1.355, .295, .60, .88)],
    'traffic/hatchback': None, 'traffic/suv': None, 'traffic/pickup': None, 'traffic/city_bus': None, 'traffic/ambulance': None,
    'vehicles/cng': [(-1.09, .205, 0, .06), (.905, .205, .555, .67)],
    'vehicles/cng_traffic': [(-1.09, .205, 0, .06), (.905, .205, .555, .67)],
    'vehicles/bus': [(-2.45, .45, .60, 1.12), (1.40, .46, .60, 1.12), (2.705, .45, .60, 1.12)],
    'vehicles/dump_truck': [(-2.78, .535, .86, 1.28), (.965, .55, .60, 1.28), (2.365, .55, .60, 1.28)],
    'traffic/truck': [(-2.78, .535, .86, 1.28), (.965, .55, .60, 1.28), (2.365, .55, .60, 1.28)],
}
TYPES = {5120: 'i1', 5121: 'u1', 5122: '<i2', 5123: '<u2', 5125: '<u4', 5126: '<f4'}
WIDTH = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}


class Glb:
    def __init__(self, path):
        data = path.read_bytes()
        size = struct.unpack('<I', data[12:16])[0]
        self.doc = json.loads(data[20:20 + size])
        self.blob = bytearray(data[28 + size:])

    def read(self, index):
        a = self.doc['accessors'][index]
        view = self.doc['bufferViews'][a['bufferView']]
        kind, wide = np.dtype(TYPES[a['componentType']]), WIDTH[a['type']]
        start = view.get('byteOffset', 0) + a.get('byteOffset', 0)
        step = view.get('byteStride') or kind.itemsize * wide
        rows = np.frombuffer(bytes(self.blob[start:start + step * (a['count'] - 1) + kind.itemsize * wide]).ljust(step * a['count'], b'\0'), np.uint8).reshape(a['count'], step)
        return rows[:, :kind.itemsize * wide].copy().view(kind).reshape(a['count'], wide)

    def add(self, array, like=None, target=34962):
        array = np.ascontiguousarray(array)
        self.blob += b'\0' * (-len(self.blob) % 4)
        self.doc['bufferViews'].append({'buffer': 0, 'byteOffset': len(self.blob), 'byteLength': array.nbytes, 'target': target})
        self.blob += array.tobytes()
        entry = {'bufferView': len(self.doc['bufferViews']) - 1, 'componentType': like['componentType'] if like else 5125,
                 'count': len(array), 'type': like['type'] if like else 'SCALAR'}
        if like and like.get('normalized'):
            entry['normalized'] = True
        if like and like['type'] == 'VEC3' and array.dtype.kind == 'f':
            entry['min'], entry['max'] = array.min(0).tolist(), array.max(0).tolist()
        self.doc['accessors'].append(entry)
        return len(self.doc['accessors']) - 1

    def tidy(self):
        # Drop geometry nothing refers to any more.
        doc = self.doc
        used = sorted({a for m in doc['meshes'] for q in m['primitives'] for a in list(q['attributes'].values()) + [q['indices']] if a is not None})
        swap = {a: i for i, a in enumerate(used)}
        for m in doc['meshes']:
            m['primitives'] = [{**q, 'attributes': {k: swap[a] for k, a in q['attributes'].items()}, 'indices': swap[q['indices']]} for q in m['primitives']]
        doc['accessors'] = [doc['accessors'][a] for a in used]
        blob, views, moved = bytearray(), [], {}
        for holder in doc['accessors'] + doc.get('images', []):
            v = holder.get('bufferView')
            if v is None:
                continue
            if v not in moved:
                view = dict(doc['bufferViews'][v])
                start = view.get('byteOffset', 0)
                blob += b'\0' * (-len(blob) % 4)
                part = self.blob[start:start + view['byteLength']]
                view['byteOffset'] = len(blob)
                blob += part
                moved[v] = len(views)
                views.append(view)
            holder['bufferView'] = moved[v]
        doc['bufferViews'], self.blob = views, blob

    def save(self, path):
        self.tidy()
        self.blob += b'\0' * (-len(self.blob) % 4)
        self.doc['buffers'][0]['byteLength'] = len(self.blob)
        text = json.dumps(self.doc, separators=(',', ':'), ensure_ascii=False).encode()
        text += b' ' * (-len(text) % 4)
        path.write_bytes(struct.pack('<4sII', b'glTF', 2, 28 + len(text) + len(self.blob)) + struct.pack('<I4s', len(text), b'JSON') + text + struct.pack('<I4s', len(self.blob), b'BIN\0') + bytes(self.blob))


def from_wheel_mesh(points, faces):
    """Axles of models whose wheels already share one mesh."""
    middle = points[faces].mean(1)
    order = np.sort(np.unique(np.round(middle[:, 2], 3)))
    groups = np.split(order, np.flatnonzero(np.diff(order) > .5) + 1)
    axles = []
    for g in groups:
        inside = (middle[:, 2] >= g[0] - .01) & (middle[:, 2] <= g[-1] + .01)
        p = points[faces[inside]].reshape(-1, 3)
        axles.append(((p[:, 2].min() + p[:, 2].max()) / 2, p[:, 1].max() / 2, abs(p[:, 0]).min(), abs(p[:, 0]).max()))
    return axles


def split(name, axles):
    path = ROOT / f'{name}.glb'
    glb = Glb(path)
    doc = glb.doc
    if any(n.get('name', '').startswith('wheel_') for n in doc['nodes']):
        print(name, 'already split')
        return
    if axles is None or name == 'traffic/sedan':
        prim = doc['meshes'][next(n['mesh'] for n in doc['nodes'] if n.get('name') == 'wheel')]['primitives'][0]
        axles = from_wheel_mesh(glb.read(prim['attributes']['POSITION']), glb.read(prim['indices']).reshape(-1, 3))
    wheels = {}
    for i, (z, r, x0, x1) in enumerate(axles):
        for tag, side in ((('c', 0),) if x0 == 0 else (('l', -1), ('r', 1))):
            wheels[f"wheel_{'front' if z < 0 else 'rear'}{i}_{tag}"] = (z, r, x0, x1, side, [])
    whole = []
    for mesh in list(doc['meshes']):
        kept = []
        for prim in mesh['primitives']:
            points = glb.read(prim['attributes']['POSITION']).astype(float)
            faces = glb.read(prim['indices']).reshape(-1, 3) if 'indices' in prim else np.arange(len(points)).reshape(-1, 3)
            corner = points[faces]
            free = np.ones(len(faces), bool)
            for z, r, x0, x1, side, found in wheels.values():
                reach = np.hypot(corner[..., 1] - r, corner[..., 2] - z).max(1) < r + .025
                x = corner[..., 0] * (side or 1)
                across = ((x > x0 - .02) & (x < x1 + .02)).all(1) if side else (abs(x) < x1).all(1)
                mine = reach & across & free
                free &= ~mine
                if mine.any():
                    found.append((prim, faces[mine]))
            if (~free).any():
                whole.append((prim, faces[~free]))
            if free.any():
                if (~free).any():
                    prim_kept = dict(prim)
                    used, back = np.unique(faces[free], return_inverse=True)
                    prim_kept['attributes'] = {k: glb.add(glb.read(a)[used], doc['accessors'][a]) for k, a in prim['attributes'].items()}
                    prim_kept['indices'] = glb.add(back.reshape(-1).astype('<u4'), None, 34963)
                    kept.append(prim_kept)
                else:
                    kept.append(prim)
        mesh['new'] = kept
    def node(title, pieces, pivot):
        prims = []
        for prim, faces in pieces:
            used, back = np.unique(faces, return_inverse=True)
            attributes = {}
            for key, a in prim['attributes'].items():
                values = glb.read(a)[used]
                if key == 'POSITION':
                    values = (values - np.array(pivot, values.dtype)).astype('<f4')
                attributes[key] = glb.add(values, doc['accessors'][a])
            entry = {k: v for k, v in prim.items() if k not in ('attributes', 'indices')}
            prims.append({**entry, 'attributes': attributes, 'indices': glb.add(back.reshape(-1).astype('<u4'), None, 34963)})
        doc['meshes'].append({'name': title, 'primitives': prims})
        doc['nodes'].append({'name': title, 'mesh': len(doc['meshes']) - 1, 'translation': [float(v) for v in pivot]})
        return len(doc['nodes']) - 1
    extra = [node('wheels_static', whole, (0, 0, 0))]
    for title, (z, r, x0, x1, side, found) in wheels.items():
        extra.append(node(title, found, (side * (x0 + x1) / 2, r, z)))
        print('   ', title, sum(len(f) for _, f in found))
    for mesh in doc['meshes']:
        if 'new' in mesh:
            mesh['primitives'] = mesh.pop('new')
    # The old shared wheel mesh is empty now.
    empty = [i for i, n in enumerate(doc['nodes']) if 'mesh' in n and not doc['meshes'][n['mesh']]['primitives']]
    for i in empty:
        doc['meshes'][doc['nodes'][i]['mesh']]['primitives'] = [doc['meshes'][-1]['primitives'][0]]
        doc['nodes'][i].pop('mesh')
        doc['nodes'][i]['name'] = 'unused'
    scene = doc['scenes'][doc.get('scene', 0)]
    home = next((n for n in doc['nodes'] if 'children' in n), None)
    (home['children'] if home else scene['nodes']).extend(extra)
    glb.save(path)
    print(name, path.stat().st_size)


for model, axles in MODELS.items():
    split(model, axles)
