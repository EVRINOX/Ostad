import json
import struct
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "assets"


class ArtistAssetsTest(unittest.TestCase):
    def test_mobile_geometry_and_provenance(self):
        stats = json.loads((ROOT / "artist_asset_stats.json").read_text())
        self.assertEqual(set(stats), {
            "vehicles/cng.glb", "vehicles/cng_traffic.glb", "vehicles/bus.glb", "vehicles/dump_truck.glb",
            "people/passenger_01.glb", "people/passenger_04.glb", "people/passenger_07.glb",
            "people/passenger_12.glb", "scenery/bus_shelter.glb",
        })
        for name, expected in stats.items():
            data = (ROOT / name).read_bytes()
            self.assertEqual(len(data), expected["bytes"])
            length, = struct.unpack_from("<I", data, 12)
            model = json.loads(data[20:20 + length])
            # wheels_static repeats the turning wheels for distant views; the two are never drawn together,
            # so everything else must still add up to the artist's own triangle count.
            count = sum(model["accessors"][p["indices"]]["count"] // 3
                        for m in model["meshes"] if m.get("name") != "wheels_static" for p in m["primitives"])
            self.assertEqual(count, expected["triangles"])
            self.assertLessEqual(count, 20000)
        for old in ("laguna", "pickup", "electric_sedan"):
            self.assertFalse((ROOT / "vehicles" / f"{old}.glb").exists())
        credits = (ROOT / "ATTRIBUTION.txt").read_text()
        for artist in ("asrafullislamsiam", "businessyuen", "Randonavt", "kruchu", "ANTISEMITIC"):
            self.assertIn(artist, credits)
        self.assertEqual(credits.count("license type:\tCC-BY-4.0"), 5)
