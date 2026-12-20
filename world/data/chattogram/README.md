# Chattogram hills source

- Retrieved 2026-12-20 from https://api.openstreetmap.org/api/0.6/map?bbox=91.810,22.351,91.824,22.365
- `source.osm.gz` preserves OSM object IDs, geometry and relevant tags only. © OpenStreetMap contributors · ODbL 1.0 · https://www.openstreetmap.org/copyright
- Real elevation from Mapzen / AWS Terrain Tiles (Terrarium, zoom 13), sampled at 25 m, with source tiles recorded in elevation.json. Not survey-grade; building height and road widths may be estimated.

```sh
python tools/import_osm.py world/data/chattogram/source.osm.gz world/generated/chattogram --lat 22.358 --lon 91.817 --chunk-m 500 --region-name 'Chattogram hills'
python tools/build_terrain.py world/generated/chattogram
```
