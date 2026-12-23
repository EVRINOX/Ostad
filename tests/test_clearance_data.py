"""Check all shipped clearance overlays against source tiles without external dependencies."""
import json
import unittest
import zlib
from pathlib import Path

REGION=Path(__file__).resolve().parents[1]/"world"/"regions"/"dhaka_city"

class ClearanceData(unittest.TestCase):
    def test_packed_overlays(self):
        manifest=json.loads((REGION/"building_clearance_index.json").read_text())
        original=json.loads((REGION/"tile_index.json").read_text())
        cache={}
        def chunk(prefix,entry):
            n,start,size,raw=entry
            name=f"{prefix}_{n:03}.bin"
            if name not in cache: cache[name]=(REGION/name).read_bytes()
            data=zlib.decompress(cache[name][start:start+size])
            self.assertEqual(len(data),raw)
            return json.loads(data)
        adjusted=removed=fragments=0
        for name,entry in manifest["index"].items():
            patch=chunk("clearance",entry)
            tile=chunk("tiles",original[name])
            ids={str(x["way"]) for x in tile["buildings"]}
            self.assertTrue(set(patch)<=ids)
            for rings in patch.values():
                adjusted+=1
                removed+=not rings
                fragments+=len(rings)
                self.assertTrue(all(len(ring)>=3 for ring in rings))
        self.assertEqual((adjusted,removed,fragments),(manifest["adjusted"],manifest["omitted"],manifest["fragments"]))

    def test_actual_signal_and_crossing_records(self):
        data=json.loads((REGION/"street_controls.json").read_text())
        self.assertEqual(sum(len(x["ids"]) for x in data["signals"]),93)
        self.assertEqual(len(data["signals"]),54)
        self.assertEqual(len(data["crossings"]),263)
