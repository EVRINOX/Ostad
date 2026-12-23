#!/usr/bin/env python3
"""Derive render-only building clearance patches from packed OSM road/building data.
Requires Shapely 2.x at build time, not in the game. Original OSM records stay intact.
Coordinates in each patch remain relative to the original building's source tile.
"""
import argparse, json, zlib
from pathlib import Path

def tiles(region):
    index=json.loads((region/'tile_index.json').read_text())
    shards={}
    for filename,(shard,offset,compressed,raw) in index.items():
        if shard not in shards: shards[shard]=(region/f'tiles_{shard:03}.bin').read_bytes()
        yield filename,json.loads(zlib.decompress(shards[shard][offset:offset+compressed]))

def derive(region,output):
    from shapely import LineString, Polygon, STRtree, union_all, make_valid
    size=json.loads((region/'manifest.json').read_text())['chunk_m']
    road_surfaces=[]
    for _,tile in tiles(region):
        x,z=tile['tile']
        for road in tile['roads']:
            # The same width as WorldStream + a narrow edge clearance.
            a,b=road['a'],road['b']; width=max(2,min(30,float(road.get('width',5))))
            if a==b: continue
            # Preserve true elevated buildings under flyovers only if known clearance permits.
            if road.get('bridge') and min(road.get('deck_offset',[0,0]))>=4.5: continue
            line=LineString([(a[0]+x*size,a[1]+z*size),(b[0]+x*size,b[1]+z*size)])
            road_surfaces.append(line.buffer(width/2+0.25,quad_segs=2,cap_style='square'))
    tree=STRtree(road_surfaces); patches={}; touched=removed=fragments=0
    for filename,tile in tiles(region):
        x,z=tile['tile']; local={}
        for building in tile['buildings']:
            poly=Polygon([(p[0]+x*size,p[1]+z*size) for p in building.get('footprint',[])])
            if poly.is_empty or poly.area<0.01: continue
            if not poly.is_valid:
                poly=make_valid(poly)
                if poly.geom_type!='Polygon': continue
            hits=tree.query(poly,predicate='intersects')
            if not len(hits): continue
            clearance=union_all([road_surfaces[i] for i in hits])
            if poly.intersection(clearance).area<0.015: continue
            remainder=poly.difference(clearance)
            parts=[remainder] if remainder.geom_type=='Polygon' else list(getattr(remainder,'geoms',[]))
            # Do not re-fill a road through a hole. Tiny slivers are not credible buildings.
            rings=[]
            for part in parts:
                if part.geom_type!='Polygon' or part.area<max(3.0,poly.area*.06) or part.interiors:
                    continue
                ring=[[round(px-x*size,2),round(pz-z*size,2)] for px,pz in list(part.exterior.coords)[:-1]]
                if len(ring)>=3: rings.append(ring)
            local[building['way']]=rings
            touched+=1; removed+=not rings; fragments+=len(rings)
        if local: patches[filename]=local
    result={'version':1,'source':'render clearance derived from bundled OSM road rectangles','adjusted':touched,'omitted':removed,'fragments':fragments,'tiles':patches}
    output.write_text(json.dumps(result,separators=(',',':')))
    print('Road-clearance:',touched,'adjusted,',removed,'omitted,',fragments,'remaining fragments,',output.stat().st_size,'bytes')

if __name__=='__main__':
    p=argparse.ArgumentParser(); p.add_argument('region',type=Path);p.add_argument('output',type=Path);a=p.parse_args();derive(a.region,a.output)
