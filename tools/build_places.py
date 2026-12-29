#!/usr/bin/env python3
"""Names on the map only: python3 tools/build_places.py world/regions/dhaka_city

These are not trip points; those live in jobs.json. Positions were read off OpenStreetMap names in the region itself
(bus stops, bazars, junctions, stations) and are put on the nearest main road, except where marked off-road.
"""
import json, math, struct, sys
from pathlib import Path
from import_osm import project

# name, Bangla, lat, lon, rank (0 shows first when labels crowd), on a main road
PLACES = [
    ("Khilkhet", "খিলক্ষেত", 23.8300, 90.4195, 2, True),
    ("Kuril Bishwa Road", "কুড়িল বিশ্বরোড", 23.8211, 90.4195, 0, True),
    ("Jamuna Future Park", "যমুনা ফিউচার পার্ক", 23.8141, 90.4218, 3, True),
    ("Bashundhara", "বসুন্ধরা", 23.8122, 90.4214, 0, True),
    ("Nadda", "নদ্দা", 23.8085, 90.4214, 2, True),
    ("Notun Bazar", "নতুনবাজার", 23.7977, 90.4236, 0, True),
    ("Shahjadpur", "শাহজাদপুর", 23.7930, 90.4243, 2, True),
    ("Uttar Badda", "উত্তর বাড্ডা", 23.7860, 90.4257, 0, True),
    ("Hossain Market", "হোসেন মার্কেট", 23.7835, 90.4258, 4, True),
    ("Badda Link Road", "লিংক রোড", 23.7806, 90.4256, 2, True),
    ("Badda", "বাড্ডা", 23.7777, 90.4257, 2, True),
    ("Merul Badda", "মেরুল বাড্ডা", 23.7719, 90.4252, 3, True),
    ("Rampura Bridge", "রামপুরা ব্রিজ", 23.7683, 90.4235, 3, True),
    ("Aftabnagar", "আফতাবনগর", 23.7686, 90.4262, 4, False),
    ("Hatirjheel", "হাতিরঝিল", 23.7700, 90.4142, 0, False),
    ("Rampura", "রামপুরা", 23.7602, 90.4186, 0, True),
    ("Abul Hotel", "আবুল হোটেল", 23.7546, 90.4154, 3, True),
    ("Malibagh", "মালিবাগ", 23.7496, 90.4141, 0, True),
    ("Mouchak", "মৌচাক", 23.7457, 90.4119, 3, True),
    ("Shantinagar", "শান্তিনগর", 23.7411, 90.4122, 3, True),
    ("Rajarbagh", "রাজারবাগ", 23.7406, 90.4168, 3, True),
    ("Khilgaon", "খিলগাঁও", 23.7446, 90.4260, 0, True),
    ("Basabo", "বাসাবো", 23.7402, 90.4283, 3, True),
    ("Mugda", "মুগদা", 23.7310, 90.4287, 3, True),
    ("Kamalapur", "কমলাপুর", 23.7319, 90.4256, 0, False),
    ("Mohakhali", "মহাখালী", 23.7779, 90.3985, 0, True),
    ("Gulshan 2", "গুলশান ২", 23.7945, 90.4145, 2, True),
    # Asked for by players; approximate centres.
    ("Gulistan", "গুলিস্তান", 23.7250, 90.4128, 1, True),
    ("Hanif Flyover", "হানিফ ফ্লাইওভার", 23.7150, 90.4245, 1, True),
    ("Elevated Expressway", "এলিভেটেড এক্সপ্রেসওয়ে", 23.7930, 90.4003, 1, True),
    ("Bijoy Sarani", "বিজয় সরণি", 23.7643, 90.3890, 0, True),
    ("Doel Chattar", "দোয়েল চত্বর", 23.7278, 90.4001, 1, True),
    ("Zero Point", "জিরো পয়েন্ট", 23.7281, 90.4112, 0, True),
    ("TSC", "টিএসসি", 23.7323, 90.3957, 1, True),
    ("Dhaka University", "ঢাকা বিশ্ববিদ্যালয়", 23.7338, 90.3928, 0, False),
    ("Puran Dhaka", "পুরান ঢাকা", 23.7160, 90.3960, 0, False),
    ("New Market", "নিউ মার্কেট", 23.7335, 90.3848, 1, True),
    ("Uttara House Building", "উত্তরা হাউস বিল্ডিং", 23.8737, 90.4006, 1, True),
    ("Airport", "বিমানবন্দর", 23.8513, 90.4081, 0, True),
    ("300 Feet", "তিনশো ফিট", 23.8222, 90.4290, 1, True),
    ("East West University", "ইস্ট ওয়েস্ট ইউনিভার্সিটি", 23.7687, 90.4256, 2, False),
    ("BRAC University", "ব্র্যাক ইউনিভার্সিটি", 23.7726, 90.4252, 2, False),
]


def main(region):
    origin = json.loads((region / "manifest.json").read_text())["origin"]
    blob = (region / "road_graph.bin").read_bytes()
    count = struct.unpack_from("<I", blob)[0]
    points = [(x / 100, z / 100) for x, z in struct.iter_unpack("<ii", blob[8:8 + count * 8])]
    done = []
    for name, bangla, lat, lon, rank, road in PLACES:
        spot = project(lat, lon, *origin)
        near = min(points, key=lambda p: math.dist(p, spot))
        print(f"{name:20} moved {math.dist(near, spot):5.0f} m" if road else f"{name:20} as given")
        done.append({"name": name, "bn": bangla, "p": [round(k, 1) for k in (near if road else spot)], "rank": rank})
    (region / "places.json").write_text(json.dumps({"description": "Map labels only, after OpenStreetMap names; approximate centres.", "places": done}, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
