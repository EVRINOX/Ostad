"""Pack clearance overlays as independently seekable compressed chunks."""
import json,zlib,sys
from pathlib import Path
source,out=Path(sys.argv[1]),Path(sys.argv[2])
data=json.loads(source.read_text())
index={}; shard=bytearray(); n=0
for name,patch in data.pop("tiles").items():
    raw=json.dumps(patch,separators=(",",":")).encode()
    compressed=zlib.compress(raw,9)
    if shard and len(shard)+len(compressed)>550000:
        (out/f"clearance_{n:03}.bin").write_bytes(shard);n+=1;shard.clear()
    index[name]=[n,len(shard),len(compressed),len(raw)]
    shard.extend(compressed)
if shard: (out/f"clearance_{n:03}.bin").write_bytes(shard)
data["index"]=index
(out/"building_clearance_index.json").write_text(json.dumps(data,separators=(",",":")))
print(len(index),"tiles,",n+1,"shards",sum(p.stat().st_size for p in out.glob("clearance_*.bin")),"bytes")
