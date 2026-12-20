import json
import math
import tempfile
import unittest
from pathlib import Path
from tools.import_osm import import_roads, pieces, clip_segment

class RoadImportTests(unittest.TestCase):
    def test_boundary_split_preserves_length(self):
        a, b = (-600.0, -10.0), (650.0, 500.0)
        parts = list(pieces(a,b,500))
        self.assertGreater(len(parts),3)
        self.assertAlmostEqual(sum(math.dist(x,y) for _,x,y in parts),math.dist(a,b),places=2)
        for _, x, y in parts:
            self.assertTrue(all(0 <= value <= 500 for value in x+y))

    def test_import_filters_footpaths_and_writes_versioned_manifest(self):
        with tempfile.TemporaryDirectory() as folder:
            out = Path(folder)/"chunks"
            manifest = import_roads(Path("tests/fixtures/synthetic.osm"),out,23.7,90.4,500,True)
            self.assertEqual(manifest["version"],1)
            self.assertEqual(manifest["source"],"synthetic test fixture")
            self.assertGreater(len(manifest["tiles"]),3)
            for tile in manifest["tiles"]:
                data = json.loads((out/tile).read_text())
                self.assertTrue(all(road["way"] != "102" for road in data["roads"]))

    def test_real_region_rebuild_is_exact_and_attributed(self):
        bundled=Path("world/regions/dhaka_university")
        with tempfile.TemporaryDirectory() as folder:
            out=Path(folder)/"pilot"
            manifest=import_roads(Path("world/data/dhaka_university/source.osm.gz"),out,23.733,90.390,250,False,"Dhaka University / Nilkhet")
            self.assertEqual(manifest["road_segments"],549)
            self.assertEqual(manifest["buildings"],324)
            self.assertIn("OpenStreetMap contributors",manifest["attribution"])
            for path in bundled.glob("*.json"):
                if path.name in {"jobs.json","elevation.json"}: continue
                self.assertEqual(path.read_bytes(),(out/path.name).read_bytes())
        self.assertEqual(clip_segment((-2,5),(12,5),(0,0,10,10)),((0.0,5.0),(10.0,5.0)))

    def test_real_bridge_and_chattogram_rebuild(self):
        for name, lat, lon, size, label in [
            ("padma_bridge",23.442,90.26,1000,"Padma Bridge corridor"),
            ("chattogram",22.358,91.817,500,"Chattogram hills"),
        ]:
            with tempfile.TemporaryDirectory() as folder:
                out=Path(folder)/"region"
                manifest=import_roads(Path("world/data")/name/"source.osm.gz",out,lat,lon,size,False,label)
                for filename in ["manifest.json",*manifest["tiles"]]:
                    self.assertEqual((out/filename).read_bytes(),(Path("world/regions")/name/filename).read_bytes())
                if name == "padma_bridge":
                    roads=[r for f in manifest["tiles"] for r in json.loads((out/f).read_text())["roads"]]
                    self.assertTrue(any(r.get("bridge_name")=="Padma Bridge" and max(r["deck_offset"])>4 for r in roads))

if __name__ == "__main__":
    unittest.main()
