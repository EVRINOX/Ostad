#!/usr/bin/env python3
"""Rebind the arms of the pedestrian rig.

The first automatic rig tied most of the upper arm to the chest, which tore the sleeve when an arm was
raised. Every vertex along shoulder, elbow and hand now follows the bone it surrounds, with short soft
bands at shoulder and elbow. Positions, texture and skeleton are untouched.
Usage: python3 tools/fix_arm_weights.py
"""
import json
import struct
from pathlib import Path
import numpy as np

PEOPLE = Path(__file__).resolve().parent.parent / 'assets/people'
TYPES = {5121: 'u1', 5123: '<u2', 5126: '<f4'}
WIDE = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}


def ease(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def rebind(path):
    raw = bytearray(path.read_bytes())
    size = struct.unpack('<I', raw[12:16])[0]
    doc = json.loads(raw[20:20 + size])
    base = 28 + size

    def view(index):
        a = doc['accessors'][index]
        v = doc['bufferViews'][a['bufferView']]
        kind = np.dtype(TYPES[a['componentType']])
        start = base + v.get('byteOffset', 0) + a.get('byteOffset', 0)
        assert v.get('byteStride', kind.itemsize * WIDE[a['type']]) == kind.itemsize * WIDE[a['type']]
        return np.frombuffer(raw, kind, WIDE[a['type']] * a['count'], start).reshape(-1, WIDE[a['type']])

    skin = doc['skins'][0]
    names = [doc['nodes'][j]['name'] for j in skin['joints']]
    binds = view(skin['inverseBindMatrices'])
    origin = {n: np.linalg.inv(binds[i].reshape(4, 4).T)[:3, 3] for i, n in enumerate(names)}
    part = doc['meshes'][0]['primitives'][0]['attributes']
    points, joints, weights = view(part['POSITION']), view(part['JOINTS_0']), view(part['WEIGHTS_0'])
    scale = 1.0 if weights.dtype.kind == 'f' else np.iinfo(weights.dtype).max
    full = np.zeros((len(points), len(names)))
    for k in range(4):
        np.add.at(full, (np.arange(len(points)), joints[:, k]), weights[:, k] / scale)
    changed = 0
    for side in 'LR':
        shoulder, elbow = origin['arm' + side], origin['forearm' + side]
        axis = elbow - shoulder
        length = np.linalg.norm(axis)
        axis = axis / length
        sign = np.sign(shoulder[0])
        along = (points - shoulder) @ axis
        # Where the arm's centre line is at this height, and how far outside the chest a vertex lies.
        centre = shoulder[0] * sign + (shoulder[1] - points[:, 1]) * abs(axis[0] / axis[1])
        lateral = points[:, 0] * sign
        # The sleeve hangs clear of the body lower down, so the test can be wider there.
        slack = .035 * ease(0, length * .8, along)
        inside = ease(-.088, -.048, lateral - centre + slack) * (lateral > .13)
        arm = inside * ease(-.02, .085, along) * (points[:, 1] > .55)
        fore = ease(length - .055, length + .055, along)
        a, f, s = (names.index(n) for n in ('arm' + side, 'forearm' + side, 'spine'))
        touched = (arm > 0) | (full[:, a] + full[:, f] > 0)
        rest = full.copy()
        rest[:, [a, f]] = 0
        total = rest.sum(1, keepdims=True)
        # What the arm gives up goes to the chest where nothing else held the vertex.
        rest[:, s] += np.where(total[:, 0] < 1e-4, 1, 0)
        rest /= np.maximum(rest.sum(1, keepdims=True), 1e-6)
        new = rest * (1 - arm[:, None])
        new[:, a] += arm * (1 - fore)
        new[:, f] += arm * fore
        full = np.where(touched[:, None], new, full)
        changed += int(touched.sum())
    order = np.argsort(-full, 1)[:, :4]
    best = np.take_along_axis(full, order, 1)
    best /= best.sum(1, keepdims=True)
    joints[:] = order
    weights[:] = best if scale == 1.0 else np.round(best * scale)
    path.write_bytes(raw)
    print(path.name, changed, 'vertices rebound')


for number in ('01', '04', '07'):
    rebind(PEOPLE / f'walker_{number}.glb')
