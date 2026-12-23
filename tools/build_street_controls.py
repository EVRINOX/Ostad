"""Extract actual mapped traffic controls from the city source PBF (pyosmium)."""
import json,sys,math
from pathlib import Path
import osmium
from import_osm import project
source,out=Path(sys.argv[1]),Path(sys.argv[2])
origin=json.loads((out.parent/"manifest.json").read_text())["origin"]
signals=[];crossings=[]
for n in osmium.FileProcessor(str(source)).with_filter(osmium.filter.EntityFilter(osmium.osm.NODE)).with_filter(osmium.filter.KeyFilter("highway")):
    kind=n.tags.get("highway")
    if kind not in ("traffic_signals","crossing") or not n.location.valid():continue
    p=[round(v,2) for v in project(n.location.lat,n.location.lon,*origin)]
    if kind=="crossing":crossings.append({"id":str(n.id),"p":p});continue
    match=next((s for s in signals if math.dist(s["p"],p)<28),None)
    if match:match["ids"].append(str(n.id))
    else:signals.append({"p":p,"ids":[str(n.id)]})
out.write_text(json.dumps({"source":"OpenStreetMap highway=traffic_signals/crossing; nearby signal nodes grouped","signals":signals,"crossings":crossings},separators=(",",":")))
print(len(signals),"signal groups,",len(crossings),"crossings")
