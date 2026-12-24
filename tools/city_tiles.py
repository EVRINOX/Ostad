"""Read packed Dhaka tiles and their building clearance patches."""
import json, zlib

def load(region):
    index = json.loads((region/'tile_index.json').read_text())
    shards = {}
    for name, (shard, offset, size, _raw) in index.items():
        if shard not in shards:
            shards[shard] = (region/f'tiles_{shard:03}.bin').read_bytes()
        yield name, json.loads(zlib.decompress(shards[shard][offset:offset+size]))

def patches(region):
    index = json.loads((region/'building_clearance_index.json').read_text())['index']
    shards = {}
    result = {}
    for name, (shard, offset, size, _raw) in index.items():
        if shard not in shards:
            shards[shard] = (region/f'clearance_{shard:03}.bin').read_bytes()
        result[name] = json.loads(zlib.decompress(shards[shard][offset:offset+size]))
    return result
