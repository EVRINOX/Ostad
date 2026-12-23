# Dhaka city map data

Source: [Geofabrik Bangladesh OSM PBF](https://download.geofabrik.de/asia/bangladesh-latest.osm.pbf), downloaded 24 December 2026 (replication timestamp 2026-12-22T21:21:12Z, sequence 4977). OpenStreetMap contributors, ODbL 1.0: https://www.openstreetmap.org/copyright. Derived map database is provided directly in this repository with a documented reader and build scripts. Elevation: Mapzen/AWS Terrain Tiles, Terrarium at zoom 13, resampled at 50 m. No live map/network calls required at runtime.

Bounding rectangle (not official city limits): longitude 90.31–90.46, latitude 23.68–23.90. Origin 23.733, 90.390. The build uses a local metric projection and 250 m chunk size. Raw PBF and temporary XML do not belong in Git. OSM does not include every shop, traffic signal or building/road attribute. Simple extract can omit geometry crossing the rectangle edges. Named point tags and mapped footprints are preserved when present; building heights/deck heights without tags are estimates. Water geometry includes closed ways, not all multipolygon relations. Routes are generated from road edges, not real passenger stand locations; OSM turn-restriction relations are not yet applied.

## Build on Linux

Install `osmium-tool`, Python 3 and Pillow. In the repository:

```sh
mkdir -p /tmp/ostad-map
curl -fL https://download.geofabrik.de/asia/bangladesh-latest.osm.pbf -o /tmp/ostad-map/bangladesh.osm.pbf
python tools/extract_city.py /tmp/ostad-map/bangladesh.osm.pbf /tmp/ostad-map/city.osm
python tools/import_osm.py /tmp/ostad-map/city.osm /tmp/ostad-map/tiles --lat 23.733 --lon 90.390 --chunk-m 250 --rich --region-name "Dhaka city" --bbox 90.31 23.68 90.46 23.90
PYTHONPATH=tools python -c 'from build_terrain import build; from pathlib import Path; build(Path("/tmp/ostad-map/tiles"),Path("/tmp/ostad-map/dem"),step=50)'
python tools/build_city_jobs.py /tmp/ostad-map/tiles
python tools/pack_region.py /tmp/ostad-map/tiles /tmp/ostad-map/packed
```

Inspect the manifest, test and replace the bundled region only after validation. The pack format is a manifest, tile index and zlib-compressed JSON chunks in binary shards. Each index record is `[shard, offset, compressed_length, raw_length]`. Unpack from `tiles_{shard:03}.bin` by seeking to offset and zlib-decompressing the specified byte range. Independent tiles avoid loading hundreds of megabytes of raw JSON.

## National expansion

The national OSM PBF is the source, not an assertion of nationwide playable geography. Next: unify adjacent region projections/borders, use a single real road graph and regional tile downloads, preserve save coordinates, source local landmarks and street photography under explicit reuse licenses, then extend from Dhaka through adjoining districts in continuous road-connected regions. Do not label a country's dataset index as a rendered playable map.
