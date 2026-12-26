import json, struct, unittest, zlib
from pathlib import Path

class CityDatasetTest(unittest.TestCase):
    def test_all_packed_tiles_and_routes(self):
        region=Path(__file__).resolve().parents[1]/"world/regions/dhaka_city"
        manifest=json.loads((region/"manifest.json").read_text())
        index=json.loads((region/"tile_index.json").read_text())
        self.assertEqual(set(manifest["tiles"]),set(index))
        self.assertGreater(len(index),5000)
        edges=set(); counts=dict(roads=0,buildings=0,rails=0,pois=0,water=0)
        shards={}
        for name,(shard,offset,compressed,raw) in index.items():
            if shard not in shards:
                shards[shard]=(region/f"tiles_{shard:03}.bin").read_bytes()
            blob=shards[shard]
            self.assertLessEqual(offset+compressed,len(blob))
            unpacked=zlib.decompress(blob[offset:offset+compressed])
            self.assertEqual(len(unpacked),raw)
            tile=json.loads(unpacked)
            for key in counts: counts[key]+=len(tile.get(key,[]))
            x,z=tile["tile"]; size=manifest["chunk_m"]
            for road in tile["roads"]:
                a=tuple(round(v+k*size,2) for v,k in zip(road["a"],(x,z)))
                b=tuple(round(v+k*size,2) for v,k in zip(road["b"],(x,z)))
                if road["oneway"]!="-1":edges.add((a,b))
                if road["oneway"] not in ("yes","1","true"):edges.add((b,a))
        for key,metric in (("roads","road_segments"),("buildings","buildings"),("rails","rail_segments"),("pois","mapped_pois"),("water","water_polygons")):
            self.assertEqual(counts[key],manifest[metric])
        jobs=json.loads((region/"jobs.json").read_text())
        self.assertEqual(len(jobs["areas"]),30)
        blob=(region/"road_graph.bin").read_bytes()
        points,links=struct.unpack_from("<II",blob)
        self.assertEqual(len(blob),8+points*9+links*8)
        spots=[tuple(v/100 for v in struct.unpack_from("<ii",blob,8+i*8)) for i in range(points)]
        for i in range(links):
            a,b=struct.unpack_from("<II",blob,8+points*9+i*8)
            self.assertIn((spots[a],spots[b]),edges)
        known=set(spots)
        for area in jobs["areas"]: self.assertIn(tuple(area["p"]),known)
        decks=json.loads((region/"deck_heights.json").read_text())["tiles"]
        self.assertGreater(len(decks),50)

    def test_infill_overlay_is_separate_and_well_formed(self):
        region=Path(__file__).resolve().parents[1]/"world/regions/dhaka_city"
        overlay=json.loads((region/"infill_index.json").read_text())
        blob=(region/"infill.bin").read_bytes()
        self.assertIn("not map data",overlay["source"])
        self.assertEqual(sum(count for _,count in overlay["index"].values())*overlay["record_bytes"],len(blob))
        self.assertEqual({blob[i+8] for i in range(0,len(blob),10)},set(range(9)))
