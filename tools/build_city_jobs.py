#!/usr/bin/env python3
"""Pack the directed main-road graph used for live routing, plus the garage and named areas.

road_graph.bin: uint32 point count, uint32 edge count, then int32 x,z (centimetres) per point,
uint8 stand flag per point (a rider may wait here), then uint32 a,b per directed edge.
Only the largest mutually reachable part is kept, so every trip has a legal way there and back.
"""
import argparse, json, math, struct, sys
from collections import defaultdict
from pathlib import Path
from city_tiles import load
from import_osm import project

ROADS = {'trunk', 'primary', 'secondary', 'tertiary', 'trunk_link', 'primary_link', 'secondary_link', 'tertiary_link'}
# Approximate neighbourhood centres, snapped to the nearest routable node.
AREAS = [('Nilkhet', 'নীলক্ষেত', 23.7330, 90.3870), ('Science Lab', 'সায়েন্স ল্যাব', 23.7388, 90.3835), ('Kalabagan', 'কলাবাগান', 23.7480, 90.3800),
         ('Dhanmondi 27', 'ধানমন্ডি ২৭', 23.7555, 90.3750), ('Farmgate', 'ফার্মগেট', 23.7587, 90.3904), ('Karwan Bazar', 'কারওয়ান বাজার', 23.7510, 90.3930),
         ('Shahbagh', 'শাহবাগ', 23.7383, 90.3958), ('Paltan', 'পল্টন', 23.7330, 90.4110), ('Motijheel', 'মতিঝিল', 23.7334, 90.4177),
         ('Dhaka Medical', 'ঢাকা মেডিকেল', 23.7262, 90.3980), ('Gulistan', 'গুলিস্তান', 23.7240, 90.4120), ('Lalbagh', 'লালবাগ', 23.7205, 90.3880),
         ('Hazaribagh', 'হাজারীবাগ', 23.7330, 90.3700), ('Mohammadpur', 'মোহাম্মদপুর', 23.7630, 90.3620), ('Shyamoli', 'শ্যামলী', 23.7745, 90.3655),
         ('Agargaon', 'আগারগাঁও', 23.7780, 90.3790), ('Mirpur 1', 'মিরপুর ১', 23.7980, 90.3535), ('Mirpur 10', 'মিরপুর ১০', 23.8068, 90.3687),
         ('Mohakhali', 'মহাখালী', 23.7780, 90.4050), ('Gulshan 1', 'গুলশান ১', 23.7806, 90.4167), ('Banani', 'বনানী', 23.7940, 90.4043),
         ('Moghbazar', 'মগবাজার', 23.7485, 90.4035), ('Malibagh', 'মালিবাগ', 23.7500, 90.4130), ('Rampura', 'রামপুরা', 23.7610, 90.4200),
         ('Badda', 'বাড্ডা', 23.7805, 90.4255), ('Khilgaon', 'খিলগাঁও', 23.7480, 90.4260), ('Sayedabad', 'সায়েদাবাদ', 23.7150, 90.4260),
         ('Jatrabari', 'যাত্রাবাড়ী', 23.7105, 90.4345), ('Uttara', 'উত্তরা', 23.8725, 90.3975), ('Bashundhara', 'বসুন্ধরা', 23.8130, 90.4240)]


def largest_component(points, out):
    # Iterative Kosaraju.
    back = defaultdict(list)
    for a, targets in out.items():
        for b in targets: back[b].append(a)
    seen, order = set(), []
    for start in points:
        if start in seen: continue
        seen.add(start); stack = [(start, iter(out.get(start, ())))]
        while stack:
            node, it = stack[-1]
            for nxt in it:
                if nxt not in seen:
                    seen.add(nxt); stack.append((nxt, iter(out.get(nxt, ())))); break
            else:
                order.append(node); stack.pop()
    done, best = set(), []
    for start in reversed(order):
        if start in done: continue
        group, stack = [], [start]; done.add(start)
        while stack:
            node = stack.pop(); group.append(node)
            for nxt in back[node]:
                if nxt not in done: done.add(nxt); stack.append(nxt)
        if len(group) > len(best): best = group
    return set(best)


def build(region):
    manifest = json.loads((region/'manifest.json').read_text()); size = manifest['chunk_m']
    out, stand, raised = defaultdict(set), set(), set()
    for _name, tile in load(region):
        def node(p): return tuple(round(p[i]+tile['tile'][i]*size, 2) for i in range(2))
        for road in tile['roads']:
            if road['class'] not in ROADS: continue
            a, b = node(road['a']), node(road['b'])
            if math.dist(a, b) < .05: continue
            if road['oneway'] != '-1': out[a].add(b)
            if road['oneway'] not in ('yes', '1', 'true'): out[b].add(a)
            if road.get('bridge'): raised.update((a, b))
            elif not road['class'].endswith('_link'): stand.update((a, b))
    keep = largest_component(sorted(set(out)|{b for t in out.values() for b in t}), out)
    points = sorted(keep); number = {p: i for i, p in enumerate(points)}
    edges = [(number[a], number[b]) for a in points for b in sorted(out.get(a, ())) if b in keep]
    blob = bytearray(struct.pack('<II', len(points), len(edges)))
    for p in points: blob += struct.pack('<ii', round(p[0]*100), round(p[1]*100))
    blob += bytes(1 if p in stand and p not in raised else 0 for p in points)
    for e in edges: blob += struct.pack('<II', *e)
    (region/'road_graph.bin').write_bytes(blob)
    stands = [p for p in points if p in stand and p not in raised]
    old = json.loads((region/'jobs.json').read_text())
    garage = min(stands, key=lambda p: math.dist(p, old['garage']))
    ahead = min((b for b in out[garage] if b in keep), key=lambda b: abs(math.dist(garage, b)-30))
    areas = []
    for name, bangla, lat, lon in AREAS:
        spot = min(stands, key=lambda p: math.dist(p, project(lat, lon, *manifest['origin'])))
        areas.append({'name': name, 'bn': bangla, 'p': spot})
    jobs = {'description': 'Garage and approximate area centres on the real directed OSM main-road graph. Riders and fares are fictional.',
            'garage': garage, 'yaw': math.atan2(garage[0]-ahead[0], garage[1]-ahead[1]), 'areas': areas}
    (region/'jobs.json').write_text(json.dumps(jobs, ensure_ascii=False, separators=(',', ':')))
    print('points', len(points), 'edges', len(edges), 'dropped', len(out)-len(keep), 'garage', garage)


if __name__ == '__main__':
    p = argparse.ArgumentParser(); p.add_argument('region', type=Path); build(p.parse_args().region)
