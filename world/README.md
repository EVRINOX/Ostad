# World source material

Do not commit large OSM extracts or unlicensed terrain imagery. Future toolchain should consume regional OSM PBF, generate bounded streaming chunks and package optional regional downloads. Synthetic data is for tests only; the bundled driving previews use real geodata.

## Regional road pipeline

The initial portable importer accepts a **small regional OSM XML extract** with nodes followed by ways. Obtain a dated, licensed Bangladesh OSM extract from Geofabrik and clip to a district or small bounding box using a GIS/osmium tool; convert PBF to OSM XML. Provide that region's center for meter conversion. Whole-country PBF should be processed region by region, not loaded into this Python tool all at once.

Example using a synthetic fixture (not real OSM):

```sh
python3 tools/import_osm.py tests/fixtures/synthetic.osm world/generated/synthetic --lat 23.7 --lon 90.4 --synthetic
python3 -m unittest discover -s tests -p 'test_*.py'
godot --headless --path . --script res://tests/world_test.gd
```

For a real extract, omit --synthetic. The output manifest records source attribution, region origin and chunk edge size. Use the `WorldStream` node to open a generated folder and call `update_center` with region-relative x/z coordinates. A 3×3 neighborhood is retained; each tile batches roads, markings, buildings, terrain, and optional bridge/water meshes. This loader is tested independently and used by the separate map preview. Road strips follow the optional elevation grid, bridge tags create approximate decks, and simple closed building ways are extruded from mapped footprints. Multipolygon buildings, accurate intersections, lane geometry, routing, global region transitions, asynchronous loading and rebasing still require development. The importer uses an approximate regional projection, so verify geographic distances before production. ODbL attribution and distribution must be reviewed before releasing datasets.

### Drive a converted region

After generating a fresh region, open its drivable preview:

```sh
godot --path . res://scenes/map_preview.tscn -- world/generated/synthetic
```

Pass an absolute generated-region folder or a path relative to the project root. The importer chooses a spawn along a road near the supplied regional origin; the preview streams nearby road meshes and uses the same CNG controller as the rental prototype. Without an elevation grid the preview uses a flat fallback; this is not production routing or a complete country map. The main rental scene now uses this same bundled region with fictional garage and job stops placed on the actual Nilkhet Road centerline in jobs.json. The region is bounded; nationwide transitions and route guidance are future work.

## Real pilot region (bundled)

`world/regions/dhaka_university` is the actual Dhaka University / Nilkhet sample (16 tiles at 250 m, 549 road segments, 324 mapped building footprints). Source and license: [world/data/dhaka_university](data/dhaka_university/README.md). Heights are OSM height tags, estimates from building levels, or a 5.5 m default; not surveyed building elevations. Buildings are batched per tile with static wall collision. The preview starts in the bundled real region by default.

To rebuild in a fresh directory:

```sh
python3 tools/import_osm.py world/data/dhaka_university/source.osm.gz world/generated/dhaka_university --lat 23.733 --lon 90.390 --chunk-m 250 --region-name "Dhaka University / Nilkhet"
godot --path . res://scenes/map_preview.tscn
```

## Bangladesh country extract workflow

The [committed country index snapshot](data/bangladesh/README.md) records 272 populated cells from the dated 2026-12-19 extract. Use the public [Geofabrik Bangladesh extract](https://download.geofabrik.de/asia/bangladesh/) (ODbL). The offline tool scans PBF without storing the country XML in RAM, indexes road-way bounds on a 0.25° grid, and extracts any chosen bounded area for the existing importer. The grid is a **candidate coverage index**, not a road mesh, administrative boundary, or connected navigation graph.

```sh
python3 -m pip install osmium
mkdir -p world/generated
curl -fL https://download.geofabrik.de/asia/bangladesh-latest.osm.pbf -o world/generated/bangladesh.osm.pbf
python3 tools/country_map.py world/generated/bangladesh.osm.pbf world/generated/country_index.json
python3 tools/country_map.py world/generated/bangladesh.osm.pbf world/generated/region.osm --bbox 90.3865 23.7295 90.3935 23.7365
python3 tools/import_osm.py world/generated/region.osm world/generated/region --lat 23.733 --lon 90.390 --chunk-m 250
godot --path . res://scenes/map_preview.tscn -- world/generated/region
```

Keep the large PBF and generated chunks outside Git. The offline index holds a node-location cache; the game never loads it. Extract small regions on low-memory developer machines. Country-wide contiguous driving still needs region transitions and a distribution strategy; a catalog alone does not implement it.

## Terrain and bridges

The bundled Dhaka, Padma Bridge and Chattogram regions now include Mapzen / AWS Terrarium elevation samples on a 25 m grid. Padma includes OSM-mapped water polygon cells and bridge tags. The vehicle follows the streamed terrain/road surface; deck clearance, bridge approach ramps and guardrails are estimated, not surveyed. Press **Explore map** from the garage to swap among the three free-drive previews; return to the Dhaka rental loop with Back to rental.

Offline dependencies: `python -m pip install pillow shapely osmium`. See the [Padma](data/padma_bridge/README.md) and [Chattogram](data/chattogram/README.md) source notes. Terrain grids are kept outside the country-scale index; only nearby chunks are meshed. This is not yet a continuous map of the country.

### Dhaka scenery

The packed Dhaka map uses adapted artist models on OSM ways 624024874
(Lalbagh Fort Mosque) and 376290169 (Matshya Bhaban). Their heights, colours
and proportions are illustrative. A materially different footprint falls
back to ordinary extrusion. Moder Gorob is placed approximately at
23.729877 N, 90.396932 E in the Bangla Academy grounds when clear.
No source tile records were changed.

A parked cycle rickshaw and a vendor cart are illustrative street dressing.
Nearby mapped markets, stands, food shops and transit stops guide placement.
They do not assert an actual vendor or vehicle at a particular coordinate.
Each 250 m tile permits one of each, with simple solid outlines and a 72 m
visibility range. Moving rickshaws still use their rider and animated wheels.
See assets/ATTRIBUTION.txt for sources, licences and adaptations.
Placement, import and device performance remain unverified in game.

### National Parliament and Central Shaheed Minar

The packed city uses the original way 24448328 outline for the parliament
plinth, including the portion north of its owner tile. The octagonal chamber,
eight wings, geometric openings, roof flag and finishes are illustrative.
The model origin is (84, -10) in tile (-5, -13) and the roof is 47.44 m high.
The flag shares that origin and is unloaded with the main mesh.

Way 941979151 is a square, previously extruded as a building. Its outline
now defines paving, with a solid 36 by 14 m stepped memorial facing the
forecourt. These artistic reconstructions are approximate. No surveyed
interior or walkable steps are implied.

A separate parked auto can appear near taxi ranks, auto stands and stations
where the verge is clear. Its source is a South Indian vehicle adapted for
Dhaka. It shares the 72 m cutoff and one-per-type tile limit with the
other roadside props. The active CNG fleet, rental model and weights are
unchanged. These additions have not been run in Godot or on a device.

### Roadside tea shops

At most one single-storey frontage per packed Dhaka tile uses the adapted
Rusty Old Tropical Shop mesh. Only illustrative plots with a clear 6 by
6.25 m envelope and low terrain variation qualify. Mapped buildings and
named businesses are unchanged. This mesh replaces the corresponding
extrusion and has its own solid outline. It is separate from vendor carts.

### Street frontage and traffic models

The two Sketchfab Toyota buses replace the local and longer-distance AI
bus visuals only. Their wheel nodes use WheelRig and their second UV set
selects the existing fleet, glass, lamp and plate shader channels. Each
has a reduced static mesh for distance. Keep double_decker.glb for the
player. VehicleCatalog, the rental CNG and the Tatra are independent.
The legacy vehicle generator does not rebuild the Toyota adaptations.

The Dhaka infill overlay can replace up to two additional buildings per
250 m tile. Utility buildings and terrace shops can have a drum, barrel
or bin in their reserved frontage. Rear lots can contain a courtyard
house or vacant block. Plot dimensions, slope and water checks constrain
placement. Open yards reuse up to three banyans, one on low graphics.
These are illustrative sites. Artist, adaptation and licence details
are in assets/ATTRIBUTION.txt. Keep the Free Standard barrel in the
private game project. No device performance or import results recorded.
