import importlib.util
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from country_map import cells, overlaps, scan

class CountryMapTests(unittest.TestCase):
    def test_grid_and_intersection(self):
        self.assertEqual(set(cells((90.24,23.74,90.26,23.76))), {(360,94),(360,95),(361,94),(361,95)})
        self.assertTrue(overlaps((90,23,91,24),(90.5,23.5,90.6,23.6)))
        self.assertFalse(overlaps((90,23,91,24),(92,24,93,25)))

    def test_committed_national_index(self):
        index = json.loads(Path("world/data/bangladesh/country_index.json").read_text())
        self.assertEqual(index["grid_degrees"],0.25)
        self.assertEqual(len(index["cells"]),272)
        self.assertEqual(len({cell["id"] for cell in index["cells"]}),272)
        self.assertTrue(all(cell["intersecting_way_bounds"]>0 for cell in index["cells"]))

    @unittest.skipUnless(importlib.util.find_spec("osmium"), "optional offline importer")
    def test_extract_real_source(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)/"region.osm"
            self.assertGreater(scan(Path("world/data/dhaka_university/source.osm.gz"),path,(90.3865,23.7295,90.3935,23.7365)),0)
            self.assertIn(b'<bounds',path.read_bytes())
            self.assertNotIn(b'user=',path.read_bytes())

if __name__ == "__main__":
    unittest.main()
