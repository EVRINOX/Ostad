#!/usr/bin/env python3
"""Fill unmapped street frontage in built-up Dhaka with ILLUSTRATIVE plots.

OpenStreetMap leaves many real blocks empty. This derives a separate overlay of plausible plots that never
touches mapped roads, buildings, water, elevated rail or the listed open spaces. Original map data is unchanged.
Record: int16 x,y (decimetres in tile), uint16 heading (1/65536 turn), uint8 width,depth (quarter metres),
uint8 kind, uint8 storeys. Kinds: 0 plain 1 street house 2 apartment block 3 mosque 4 school 5 college 6 market
7 charging station 8 hospital. stations.json lists the charging stations for navigation.
Needs numpy and opencv at build time only.
"""
import argparse, json, math, struct
from pathlib import Path
import cv2
import numpy as np
from city_tiles import load, patches
from import_osm import project

MAJOR = {'trunk', 'primary', 'secondary', 'tertiary'}
SKIP = {'motorway', 'motorway_link', 'trunk_link', 'primary_link', 'secondary_link', 'tertiary_link'}
# Approximate circles around well-known parks, airfields and grounds that must stay open (lat, lon, metres).
OPEN = [(23.7380, 90.4005, 330), (23.7332, 90.3985, 300), (23.7625, 90.3786, 430), (23.7668, 90.3785, 230),
        (23.7700, 90.3835, 420), (23.7770, 90.3820, 520), (23.7845, 90.3815, 520), (23.7920, 90.3830, 420),
        (23.8300, 90.4000, 700), (23.8400, 90.4010, 900), (23.8510, 90.4040, 900), (23.8600, 90.4080, 500),
        (23.8130, 90.3450, 700), (23.8190, 90.3470, 600), (23.7262, 90.4085, 170), (23.7245, 90.4165, 230),
        (23.7284, 90.4128, 170), (23.7305, 90.3925, 170), (23.7180, 90.3885, 150)]
# kind: (width range, depth range, setback, storeys, minimum spacing)
LANDMARKS = [(8, (28, 38), (17, 21), 6.3, (5, 8), 1000), (7, (21, 25), (14, 16), 3.2, (1, 1), 650), (5, (30, 38), (16, 19), 9, (4, 6), 1100), (4, (24, 32), (12, 15), 8, (3, 4), 520),
             (3, (13, 18), (15, 20), 3, (2, 2), 330), (6, (22, 34), (16, 22), 3, (3, 4), 480),
             (2, (18, 26), (15, 19), 4, (9, 15), 70)]


def main(region):
    manifest = json.loads((region/'manifest.json').read_text())
    size = manifest['chunk_m']
    west, north, east, south = manifest['bounds_m']
    w, h = int(east-west)+2, int(south-north)+2
    taken = np.zeros((h, w), np.uint8)
    homes = np.zeros((h//10+1, w//10+1), np.float32)
    fixed = patches(region)
    roads = []

    def px(points, x, z):
        return np.int32(np.round((np.array(points, np.float64)+[x*size-west, z*size-north])*16))

    for name, tile in load(region):
        x, z = tile['tile']
        patch = fixed.get(name, {})
        for b in tile['buildings']:
            for ring in patch.get(b['way'], [b['footprint']]):
                if len(ring) < 3:
                    continue
                p = px(ring, x, z)
                cv2.fillPoly(taken, [p], 1, shift=4)
                cv2.polylines(taken, [p], True, 1, 1, shift=4)
                cx, cy = p.mean(0)/160
                if 0 <= cy < homes.shape[0] and 0 <= cx < homes.shape[1]:
                    homes[int(cy), int(cx)] += 1
        for area in tile.get('water', []):
            if len(area.get('footprint', [])) > 2:
                cv2.fillPoly(taken, [px(area['footprint'], x, z)], 1, shift=4)
        for rail in tile.get('rails', []):
            p = px([rail['a'], rail['b']], x, z)
            cv2.line(taken, tuple(map(int, p[0])), tuple(map(int, p[1])), 1, 10, shift=4)
        for r in tile['roads']:
            p = px([r['a'], r['b']], x, z)
            wide = float(r['width'])+(4.6 if r['class'] in MAJOR else 1.8)
            cv2.line(taken, tuple(map(int, p[0])), tuple(map(int, p[1])), 1, max(3, math.ceil(wide)), shift=4)
            if r['class'] not in SKIP and not r.get('bridge'):
                roads.append((p[0]/16, p[1]/16, float(r['width'])/2, r['class'] in MAJOR, r['class'] == 'service'))
    for lat, lon, radius in OPEN:
        x, z = project(lat, lon, *manifest['origin'])
        cv2.circle(taken, (int(x-west), int(z-north)), radius, 1, -1)
    # Terrain water cells.
    built = cv2.boxFilter(homes, -1, (41, 41), normalize=False)
    rng = np.random.default_rng(1971)
    order = rng.permutation(len(roads))
    lots = []

    def place(center, axis, width, depth):
        """Claim a rectangle if every metre of it is free."""
        n = np.array([-axis[1], axis[0]])
        us = np.linspace(-width/2, width/2, max(3, int(width)+1))
        vs = np.linspace(-depth/2, depth/2, max(3, int(depth)+1))
        xs = (center[0]+us[:, None]*axis[0]+vs[None]*n[0])
        ys = (center[1]+us[:, None]*axis[1]+vs[None]*n[1])
        if xs.min() < 6 or ys.min() < 6 or xs.max() >= w-6 or ys.max() >= h-6:
            return False
        if taken[ys.astype(np.int32), xs.astype(np.int32)].any():
            return False
        corners = np.array([center+axis*sx*width/2+n*sy*depth/2 for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        cv2.fillPoly(taken, [np.int32(np.round(corners*16))], 1, shift=4)
        return True

    def urban(p):
        return built[min(built.shape[0]-1, max(0, int(p[1]/10))), min(built.shape[1]-1, max(0, int(p[0]/10)))]

    def record(center, facing, width, depth, kind, floors):
        # heading points from the plot towards its street.
        lots.append((center, math.atan2(facing[1], facing[0]), width, depth, kind, floors))

    for kind, widths, depths, back, floors, spacing in LANDMARKS:
        placed = {}
        for index in order:
            a, b, half, major, service = roads[index]
            length = math.dist(a, b)
            if length < 6 or service or (kind in (5, 6, 7, 8) and not major) or urban(a) < 45:
                continue
            axis = (b-a)/length
            for side in rng.permutation([-1, 1]):
                n = np.array([-axis[1], axis[0]])*side
                along = rng.uniform(0, length)
                width, depth = rng.uniform(*widths), rng.uniform(*depths)
                # Yards are part of the claimed plot.
                yard = 7.0 if kind == 8 else (6.0 if kind in (4, 5) else 0.0)
                c = a+axis*along+n*(half+back+(depth+yard)/2-(3 if yard else 0))
                key = (int(c[0]//spacing), int(c[1]//spacing))
                if any(math.dist(c, q) < spacing for dx in (-1, 0, 1) for dy in (-1, 0, 1) for q in placed.get((key[0]+dx, key[1]+dy), [])):
                    continue
                if place(c, axis, width, depth+yard):
                    placed.setdefault(key, []).append(c)
                    record(c, -n, width, depth+yard, kind, int(rng.integers(floors[0], floors[1]+1)))
                    break
    big = len(lots)
    for row in range(3):
        for a, b, half, major, service in roads:
            length = math.dist(a, b)
            if length < 3 or urban((a+b)/2) < 40 or (service and row):
                continue
            axis = (b-a)/length
            for side in (-1, 1):
                n = np.array([-axis[1], axis[0]])*side
                s = rng.uniform(0, 3)
                while s < length:
                    done = False
                    base = half+(2.7 if major else 1.3)+row*15.5+rng.uniform(0, .9)
                    probe = a+axis*(s+4)+n*(base+4)
                    iy, ix = int(probe[1]), int(probe[0])
                    if 0 <= iy < h and 0 <= ix < w and not taken[iy, ix]:
                        for scale in (1.0, .72, .5):
                            width, depth = rng.uniform(10, 16)*scale, rng.uniform(10, 14.5)*max(scale, .6)
                            c = a+axis*(s+width/2)+n*(base+depth/2)
                            if place(c, axis, width, depth):
                                tall = rng.random()
                                floors = 1+int(tall*2.4) if scale < .6 else (3+int(tall*5) if major else 2+int(tall*5))
                                record(c, -n, width, depth, 1 if row == 0 else 0, floors)
                                s += width+rng.uniform(.6, 1.8)
                                done = True
                                break
                    if not done:
                        s += 4.0
    groups = {}
    for center, heading, width, depth, kind, floors in lots:
        x, z = center[0]+west, center[1]+north
        tx, tz = math.floor(x/size), math.floor(z/size)
        groups.setdefault(f'{tx}_{tz}.json', []).append(struct.pack('<hhHBBBB', round((x-tx*size)*10), round((z-tz*size)*10),
            round(heading/(2*math.pi)*65536) % 65536, round(width*4), round(depth*4), kind, floors))
    blob, index = bytearray(), {}
    for name, records in sorted(groups.items()):
        index[name] = [len(blob), len(records)]
        blob += b''.join(records)
    (region/'infill.bin').write_bytes(blob)
    (region/'infill_index.json').write_text(json.dumps({'version': 1, 'source': 'Illustrative plots, not map data', 'record_bytes': 10, 'index': index}, separators=(',', ':')))
    stations = [[round(float(c[0]+west), 1), round(float(c[1]+north), 1), round(heading, 4), round(width, 2), round(depth, 2)] for c, heading, width, depth, kind, _f in lots if kind == 7]
    (region/'stations.json').write_text(json.dumps({'source': 'Illustrative charging stations, not map data', 'stations': stations}, separators=(',', ':')))
    kinds = np.bincount([l[4] for l in lots], minlength=9)
    print('plots', len(lots), 'landmarks', big, 'by kind', kinds.tolist(), 'bytes', len(blob))


if __name__ == '__main__':
    p = argparse.ArgumentParser()
    p.add_argument('region', type=Path)
    main(p.parse_args().region)
