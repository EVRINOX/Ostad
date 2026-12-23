#!/usr/bin/env python3
"""Create directed, connected gameplay trips on the real city road graph."""
import argparse, heapq, json, math
from collections import defaultdict
from pathlib import Path
from import_osm import project

def build(region):
    manifest=json.loads((region/'manifest.json').read_text()); size=manifest['chunk_m']
    graph=defaultdict(dict); incoming=defaultdict(int); major=set(); roads=[]; stations=[]
    def node(p,t): return tuple(round(p[i]+t[i]*size,2) for i in range(2))
    def edge(a,b,c):
        if a!=b:
            graph[a][b]=min(graph[a].get(b,math.inf),c); incoming[b]+=1
    for name in manifest['tiles']:
        data=json.loads((region/name).read_text()); tile=data['tile']
        for poi in data.get('pois',[]):
            if poi['kind']=='station': stations.append((poi['name'],node(poi['p'],tile)))
        for road in data['roads']:
            if road['class'] in ('motorway','motorway_link','service'): continue
            a,b=node(road['a'],tile),node(road['b'],tile); d=math.dist(a,b)
            if d<.05: continue
            highway=road['class']
            if highway in ('primary','secondary','trunk','tertiary') and not road.get('bridge'):
                major.update((a,b))
            if highway in ('primary','secondary','trunk','tertiary') and d>1:
                roads.append([*a,*b])
            cost=d*(1.0 if highway in ('primary','trunk','secondary') else 1.15)
            if road['oneway']!='-1': edge(a,b,cost)
            if road['oneway'] not in ('yes','1','true'): edge(b,a,cost)
    # Trips start/end on connected mapped road nodes near known neighborhoods.
    # Actual station coordinates, when available; fallback anchors are neighborhood locations.
    def snap(point):
        return min((p for p in major if p in graph and incoming[p]),key=lambda p:math.dist(p,point))
    origin=manifest['origin']
    anchors=[('Nilkhet',(-35.0,-2.57)),
             ('Mirpur 10',project(23.8068,90.3687,*origin)),
             ('Uttara',project(23.8725,90.3975,*origin)),
             ('Farmgate',project(23.7587,90.3904,*origin)),
             ('Motijheel',project(23.7334,90.4177,*origin))]
    for idx,(label,p) in enumerate(anchors):
        matched=[q for n,q in stations if label.lower().replace(' ','') in n.lower().replace(' ','')]
        if matched: anchors[idx]=(label,min(matched,key=lambda q:math.dist(q,p)))
    stops=[(name,snap(p)) for name,p in anchors]
    garage=snap((-175.0,18.94))
    def path(a,b):
        queue=[(0,a)]; distances={a:0}; prev={}
        while queue:
            g,u=heapq.heappop(queue)
            if g!=distances[u]: continue
            if u==b:
                result=[b]
                while result[-1]!=a: result.append(prev[result[-1]])
                return result[::-1]
            for v,c in graph.get(u,{}).items():
                nd=g+c
                if nd<distances.get(v,math.inf):
                    distances[v]=nd;prev[v]=u;heapq.heappush(queue,(nd,v))
        raise ValueError(f'No connected route {a} to {b}')
    # Start upstream of the first stop on the same legal carriageway.
    # A garage at the nearest point on the opposite carriageway can force a long U-turn.
    initial=path(garage,stops[0][1])
    length=0.0
    for a,b in zip(initial[-2::-1],initial[:0:-1]):
        length+=math.dist(a,b)
        if length>=70.0:
            garage=a
            break
    routes=[]
    for i,(label,p) in enumerate(stops):
        dest,q=stops[(i+1)%len(stops)]
        route=path(p,q); back=path(p,garage); approach=path(garage,p) if i==0 else [p]
        routes.append(dict(pickup_name=label,dropoff_name=dest,pickup=p,dropoff=q,path=route,
                           approach=approach,return_path=back,
                           distance_m=round(sum(math.dist(a,b) for a,b in zip(route,route[1:])))))
    approach=routes[0]['approach']; a,b=garage,approach[1]
    yaw=math.atan2(a[0]-b[0],a[1]-b[1])
    jobs=dict(description='Fictional pick-up points on the real directed OSM road network. Not actual designated stands.',
              garage=garage,yaw=yaw,pickup=routes[0]['pickup'],dropoff=routes[0]['dropoff'],routes=routes)
    (region/'jobs.json').write_text(json.dumps(jobs,separators=(',',':')))
    # City overview uses major road geometry with no invented connecting lines.
    from PIL import Image, ImageDraw
    west,north,east,south=manifest['bounds_m']
    h=1800; w=round(h*(east-west)/(south-north))
    image=Image.new("RGB",(w,h),"#19292c"); draw=ImageDraw.Draw(image)
    for ax,az,bx,bz in roads:
        draw.line(((ax-west)/(east-west)*w,(az-north)/(south-north)*h,
                   (bx-west)/(east-west)*w,(bz-north)/(south-north)*h),fill="#849495",width=2)
    image.save(region/'overview.png',optimize=True)
    print([(r['pickup_name'],r['dropoff_name'],r['distance_m']) for r in routes])
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('region',type=Path);build(p.parse_args().region)
