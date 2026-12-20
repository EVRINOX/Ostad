# World source material

Do not commit large OSM extracts or unlicensed terrain imagery. Future toolchain should consume regional OSM PBF, generate bounded streaming chunks and package optional regional downloads. This first stage intentionally uses synthetic geometry only.

## Regional road pipeline

The initial portable importer accepts a **small regional OSM XML extract** with nodes followed by ways. Obtain a dated, licensed Bangladesh OSM extract from Geofabrik and clip to a district or small bounding box using a GIS/osmium tool; convert PBF to OSM XML. Provide that region's center for meter conversion. Whole-country PBF should be processed region by region, not loaded into this Python tool all at once.

Example using a synthetic fixture (not real OSM):

```sh
python3 tools/import_osm.py tests/fixtures/synthetic.osm world/generated/synthetic --lat 23.7 --lon 90.4 --synthetic
python3 -m unittest discover -s tests -p 'test_*.py'
godot --headless --path . --script res://tests/world_test.gd
```

For a real extract, omit --synthetic. The output manifest records source attribution, region origin and chunk edge size. Use the `WorldStream` node to open a generated folder and call `update_center` with region-relative x/z coordinates. A 3×3 neighborhood is retained; each tile produces one batched road mesh. This loader is tested independently and used by the separate map preview. Roads are flat strips and simple closed building ways are extruded from mapped footprints; multipolygon buildings, intersections, bridges, lane geometry, routing, real terrain, global region transitions, asynchronous load and rebasing still require development. The importer uses an approximate regional projection, so verify geographic distances before production. ODbL attribution and distribution must be reviewed before releasing datasets.

### Drive a converted region

After generating a fresh region, open its drivable preview:

```sh
godot --path . res://scenes/map_preview.tscn -- world/generated/synthetic
```

Pass an absolute generated-region folder or a path relative to the project root. The importer chooses a spawn along a road near the supplied regional origin; the preview streams nearby road meshes and uses the same CNG controller as the rental prototype. This is a flat-terrain developer preview, not production routing or a complete country map. The main rental scene now uses this same bundled region with fictional garage and job stops placed on the actual Nilkhet Road centerline in jobs.json. The region is bounded; nationwide transitions and route guidance are future work.

## Real pilot region (bundled)

`world/regions/dhaka_university` is the actual Dhaka University / Nilkhet sample (16 tiles at 250 m, 549 road segments, 324 mapped building footprints). Source and license: [world/data/dhaka_university](data/dhaka_university/README.md). Heights are OSM height tags, estimates from building levels, or a 5.5 m default; not surveyed building elevations. Buildings are batched per tile with static wall collision. The preview starts in the bundled real region by default.

To rebuild in a fresh directory:

```sh
python3 tools/import_osm.py world/data/dhaka_university/source.osm.gz world/generated/dhaka_university --lat 23.733 --lon 90.390 --chunk-m 250 --region-name "Dhaka University / Nilkhet"
godot --path . res://scenes/map_preview.tscn
```
