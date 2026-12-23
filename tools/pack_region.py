#!/usr/bin/env python3
"""Pack independent zlib-compressed JSON chunks into seekable small shards.
The manifest and index load once; the game only decompresses the nine visible chunks.
"""
import argparse, json, zlib, shutil
from pathlib import Path
def pack(region, out, shard_bytes=900_000):
    out.mkdir(parents=True,exist_ok=True)
    if any(out.iterdir()): raise ValueError("Output must be empty")
    manifest=json.loads((region/"manifest.json").read_text())
    index={}; shard=bytearray(); n=0
    for name in manifest["tiles"]:
        data=(region/name).read_bytes()
        comp=zlib.compress(data,9)
        if shard and len(shard)+len(comp)>shard_bytes:
            (out/f"tiles_{n:03}.bin").write_bytes(shard);shard.clear();n+=1
        index[name]=[n,len(shard),len(comp),len(data)]
        shard.extend(comp)
    if shard:(out/f"tiles_{n:03}.bin").write_bytes(shard)
    (out/"tile_index.json").write_text(json.dumps(index,separators=(",",":")))
    manifest["packed_tiles"]="tile_index.json"
    (out/"manifest.json").write_text(json.dumps(manifest,separators=(",",":")))
    for name in ("jobs.json","elevation.json","water.json","overview.png"):
        if (region/name).exists():shutil.copy2(region/name,out/name)
    print(f"Packed {len(index)} tiles, {n+1} shards, {sum(p.stat().st_size for p in out.glob('*.bin')):,} compressed bytes")
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("region",type=Path);p.add_argument("out",type=Path)
    a=p.parse_args();pack(a.region,a.out)
