#!/usr/bin/env python3
"""Join flyover decks and ramps into one continuous, drivable height profile.

The importer ramps every OSM bridge way down to the ground at both of its own ends, so a flyover made of
several ways dips or jumps where they meet. This overlay recomputes estimated deck heights over the connected
bridge graph: ground at real junctions with surface roads, the mapped layer height elsewhere, and never
steeper than SLOPE. Map geometry and the original records are unchanged.
"""
import argparse, heapq, json, math
from collections import defaultdict
from pathlib import Path
from city_tiles import load

SLOPE = 0.075


def main(region):
    size = json.loads((region/'manifest.json').read_text())['chunk_m']
    key = lambda p, t: (round(p[0]+t[0]*size, 1), round(p[1]+t[1]*size, 1))
    segments, way_top, surface = [], defaultdict(float), set()
    for name, tile in load(region):
        for i, r in enumerate(tile['roads']):
            a, b = key(r['a'], tile['tile']), key(r['b'], tile['tile'])
            if r.get('bridge'):
                off = r.get('deck_offset', [0, 0])
                segments.append((name, i, a, b, r['way'], off))
                way_top[r['way']] = max(way_top[r['way']], *off)
            else:
                surface.update((a, b))
    graph, target = defaultdict(list), {}
    for _n, _i, a, b, way, _off in segments:
        d = max(.1, math.dist(a, b))
        graph[a].append((b, d)); graph[b].append((a, d))
        level = max(5.0, math.ceil(way_top[way]/5-.02)*5.0)
        for p in (a, b):
            target[p] = 0.0 if p in surface else min(target.get(p, level), level) if target.get(p) != 0 else 0.0
    # The Malibagh-Mouchak descending branch merges into the 5 m link
    # (OSM ways 1098259102 and 507171181). The coarse layer estimate
    # previously kept the descending lane 1.9 m above its adjacent link
    # inside the overlapping cross-section. This is a modeled approach,
    # not a surveyed elevation. Reach the shared grade one station earlier
    # and propagate through the connected graph, preserving the slope cap.
    for merge in [(1398.4, -1750.0), (1443.8, -1766.4)]:
        if merge in target and any(way == "1098259102" and merge in (a,b) for _,_,a,b,way,_ in segments):
            target[merge] = min(target[merge], 5.0)
    height = dict(target)
    queue = [(h, p) for p, h in height.items()]
    heapq.heapify(queue)
    while queue:
        h, p = heapq.heappop(queue)
        if h > height[p]+1e-9:
            continue
        for q, d in graph[p]:
            if h+SLOPE*d < height[q]-1e-6:
                height[q] = h+SLOPE*d
                heapq.heappush(queue, (height[q], q))
    out, moved = defaultdict(dict), 0
    for name, i, a, b, _way, off in segments:
        new = [round(height[a], 2), round(height[b], 2)]
        if max(abs(new[0]-off[0]), abs(new[1]-off[1])) > .02:
            out[name][str(i)] = new
            moved += 1
    (region/'deck_heights.json').write_text(json.dumps({'version': 1, 'source': 'Estimated continuous deck profile, not surveyed', 'tiles': out}, separators=(',', ':')))
    steep = max(abs(height[a]-height[b])/max(.1, math.dist(a, b)) for _n, _i, a, b, _w, _o in segments)
    print('bridge segments', len(segments), 'adjusted', moved, 'steepest', round(steep, 3), 'highest', max(height.values()))


if __name__ == '__main__':
    p = argparse.ArgumentParser(); p.add_argument('region', type=Path); main(p.parse_args().region)
