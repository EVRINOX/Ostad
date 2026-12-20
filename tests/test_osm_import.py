import json
import math
import tempfile
import unittest
from pathlib import Path
from tools.import_osm import import_roads, pieces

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

if __name__ == "__main__":
    unittest.main()
