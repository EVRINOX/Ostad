#!/usr/bin/env python3
"""Create directed, connected gameplay trips on the real city road graph."""
import argparse, heapq, json, math
from collections import defaultdict
from pathlib import Path
from import_osm import project
from city_tiles import load

def build(region):
    manifest=json.loads((region/'manifest.json').read_text()); size=manifest['chunk_m']
    graph=defaultdict(dict); incoming=defaultdict(int); major=set(); stations=[]
    def node(p,t): return tuple(round(p[i]+t[i]*size,2) for i in range(2))
    def edge(a,b,c):
        if a!=b:
            graph[a][b]=min(graph[a].get(b,math.inf),c); incoming[b]+=1
    for _name,data in load(region):
        tile=data['tile']
        for poi in data.get('pois',[]):
            if poi['kind']=='station': stations.append((poi['name'],node(poi['p'],tile)))
        for road in data['roads']:
            if road['class'] in ('motorway','motorway_link','service'): continue
            a,b=node(road['a'],tile),node(road['b'],tile); d=math.dist(a,b)
            if d<.05: continue
            highway=road['class']
            if highway in ('primary','secondary','trunk','tertiary') and not road.get('bridge'):
                major.update((a,b))
            cost=d*(1.0 if highway in ('primary','trunk','secondary') else 1.15)
            if road['oneway']!='-1': edge(a,b,cost)
            if road['oneway'] not in ('yes','1','true'): edge(b,a,cost)
    # Trips start/end on connected mapped road nodes near known neighborhoods.
    # Actual station coordinates, when available; fallback anchors are neighborhood locations.
    def snap(point):
        return min((p for p in major if p in graph and incoming[p]),key=lambda p:math.dist(p,point))
    origin=manifest['origin']
    # A central loop of short hops, so one rental day fits a mobile session.
    anchors=[('Nilkhet',(-35.0,-2.57)),
             ('Science Lab',project(23.7388,90.3835,*origin)),
             ('Kalabagan',project(23.7480,90.3800,*origin)),
             ('Farmgate',project(23.7587,90.3904,*origin)),
             ('Karwan Bazar',project(23.7510,90.3930,*origin)),
             ('Shahbagh',project(23.7383,90.3958,*origin)),
             ('Paltan',project(23.7330,90.4110,*origin)),
             ('Dhaka Medical',project(23.7262,90.3980,*origin))]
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
    def onward(line,metres):
        # The next rider waits a short legal drive past the last drop-off, never at the same kerb.
        travelled=0.0
        for k,(a,b) in enumerate(zip(line,line[1:])):
            travelled+=math.dist(a,b)
            if travelled>=metres and b in major: return b
        return line[-1]
    routes=[]; previous=garage
    for i,(label,p) in enumerate(stops):
        dest,q=stops[(i+1)%len(stops)]
        pickup=p if i==0 else onward(path(previous,q),150.0)
        if i==len(stops)-1: q=stops[0][1]
        route=path(pickup,q); approach=path(previous,pickup); back=path(previous,garage) if i else [garage]
        routes.append(dict(pickup_name=label,dropoff_name=dest,pickup=pickup,dropoff=q,path=route,
                           approach=approach,return_path=back,
                           distance_m=round(sum(math.dist(a,b) for a,b in zip(route,route[1:])))))
        previous=q
    # Second lap: the first rider is reached from the final drop-off.
    first=onward(path(stops[0][1],stops[1][1]),150.0)
    again=path(first,stops[1][1])
    routes.append(dict(pickup_name=stops[0][0],dropoff_name=stops[1][0],pickup=first,dropoff=stops[1][1],path=again,
                       approach=path(stops[0][1],first),return_path=path(stops[0][1],garage),
                       distance_m=round(sum(math.dist(a,b) for a,b in zip(again,again[1:])))))
    approach=routes[0]['approach']; a,b=garage,approach[1]
    yaw=math.atan2(a[0]-b[0],a[1]-b[1])
    jobs=dict(description='Fictional pick-up points on the real directed OSM road network. Not actual designated stands.',
              garage=garage,yaw=yaw,pickup=routes[0]['pickup'],loop_from=1,dropoff=routes[0]['dropoff'],routes=routes)
    (region/'jobs.json').write_text(json.dumps(jobs,separators=(',',':')))
    L=lambda q:round(sum(math.dist(a,b) for a,b in zip(q,q[1:])))
    print(*[(r['pickup_name'],r['dropoff_name'],r['distance_m'],'approach',L(r['approach']),'garage',L(r['return_path'])) for r in routes],sep='\n')
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('region',type=Path);build(p.parse_args().region)
