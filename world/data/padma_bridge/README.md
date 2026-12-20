# Padma Bridge corridor source

- OpenStreetMap API map snapshot, retrieved 2026-12-20: https://api.openstreetmap.org/api/0.6/map?bbox=90.250,23.407,90.270,23.475
- `source.osm.gz` retains map geometry, object IDs and game tags only; no contributor metadata. OpenStreetMap contributors, ODbL 1.0: https://www.openstreetmap.org/copyright
- River multipolygons [9618200](https://www.openstreetmap.org/relation/9618200) and [9618201](https://www.openstreetmap.org/relation/9618201) were obtained from the API's relation/full endpoint and clipped to the same region in `clipped_water.json` (regional meter coordinates, not longitude/latitude).
- Elevation: Mapzen / AWS Terrain Tiles, zoom 13 Terrarium PNG; SRTM and other open sources. Source tiles are recorded in elevation.json. Water surface uses the median DEM height inside the mapped river (approximate, not a surveyed water level).
- Bridge length, position, directions and layer are derived from OSM. Deck height, edge barriers and ramps are approximations, not an architectural replica.

Rebuild:
```sh
python tools/import_osm.py world/data/padma_bridge/source.osm.gz world/generated/padma_bridge --lat 23.442 --lon 90.26 --chunk-m 1000 --region-name 'Padma Bridge corridor'
python tools/build_terrain.py world/generated/padma_bridge
# Obtain the two complete water relations from the OSM API; pass their local files:
python tools/build_water.py world/generated/padma_bridge world/generated/clipped_water.json 9618200.osm 9618201.osm
```
