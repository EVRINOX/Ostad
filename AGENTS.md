# OSTAD — developer and agent guide

Android-first Bangladesh transport and rental simulator (Godot 4.8, GDScript, Compatibility renderer). Keep the core playable on lower-end Android devices; prefer small vertical slices to speculative systems.

## Start here
- Read `README.md`, `docs/ARCHITECTURE.md`, `docs/DESIGN_SYSTEM.md`, and `world/README.md`.
- Open `project.godot` in Godot 4.8; F5 opens the real Dhaka pilot rental game; Explore map opens the Dhaka, Padma Bridge and Chattogram previews. `scenes/test_street.tscn` is the synthetic developer-only scene. The regional driving scene is `scenes/map_preview.tscn`.
- Before and after changing code, run `bash tools/check.sh` (includes a packed-resource boot check) (Godot CLI + Python 3, no third-party Python deps).
- Branch from the latest `main`; keep each milestone in one logical commit. Do not commit a failing test, editor caches, secrets, export signing keys, raw country-size GIS extracts or generated map caches.

## Source map
- `scenes/main.tscn`, `scripts/main.gd`: rental game orchestration.
- `scenes/vehicle.tscn`, `scripts/vehicle.gd`: reusable vehicle controller; `scripts/vehicle_catalog.gd` defines selection, prices, physics and model IDs. `assets/vehicles/` holds owner-supplied CC BY 4.0 artist GLBs and optimized traffic LOD; do not generate or ship AI-created vehicles, except those the owner explicitly asked to have modelled: the rickshaw and motorcycle (tools/build_two_wheelers.py), the cars, microbus, ambulance, Dhaka buses, traffic truck and helmet (tools/build_vehicles.py, painted by tools/build_vehicle_art.py) and the puller's lungi and gamcha (tools/bake_riders.gd). Retain author, license, origin and optimization provenance. Read `assets/vehicles/README.md`.
- `scripts/shift_ledger.gd`: virtual BDT settlement, distance-based fuel and ad reward idempotency.
- `scripts/hud.gd`: landscape, touch-friendly interface.
- `tools/import_osm.py`, `scripts/world_stream.gd`, `scenes/map_preview.tscn`: regional geodata conversion and bounded streaming.
- `tests/`: headless behavior tests and synthetic-only fixtures; label real-data tests separately.

- tools/country_map.py, tools/build_terrain.py, tools/build_water.py, scripts/terrain_grid.gd: national index, regional DEM and mapped water.
- scripts/dispatcher.gd, scripts/city_router.gd, scripts/charging_yard.gd, scripts/gait.gd: riders and fares, live routing, station traffic, walk cycles. assets/traffic holds this project's own vehicles and one CC BY 3.0 skip; keep the credit. Bus names are real Dhaka operators, painted without logos; no affiliation may be implied.
- scripts/lane_path.gd: rounded driving lines; vehicles steer along them from the rear axle and must never be placed on a new lane directly. Run tests/vehicle_motion_test.gd.
- scripts/wheel_rig.gd, scripts/street_calls.gd: turning wheels and voices. After replacing an artist's vehicle model run tools/split_wheels.py; models from tools/build_vehicles.py come with wheels and a light far version. assets/vehicle.gdshader paints them all; scripts/vehicle_look.gd sets paint, plates and lamps. Run tests/vehicle_look_test.gd. Calls are synthetic speech under CC BY-SA 4.0; keep the credit.
- scripts/day_cycle.gd: four parts of the day, two seasons, lamps. assets/facade.gdshader, foliage.gdshader and glow.gdshader read its global parameters.
- scripts/road_network.gd, scripts/street_mesher.gd, scripts/building_mesher.gd, scripts/quad_mesh.gd: junction/island analysis and tile geometry. Run tests/street_layout_test.gd after any change here.
- scripts/traffic_ai.gd: budgeted left-hand traffic graph, pooled licensed CNG/bus render instances and collision shapes.
- scripts/junctions.gd, scripts/street_controls.gd, assets/signal.gdshader: right of way, five and ten second signals and their posts. Run tests/junction_test.gd.
- tools/import_fleet.py, tools/visible_faces.c, tools/import_building.py: convert owner-supplied originals (hidden faces dropped, wheels split, lamps and glass coded). Plans per vehicle are in FLEET.
- tools/build_local_bus.py: the everyday city bus (number 6, Taranga Plus, BRTC women's service): one mesh, three sheets in assets/traffic/buses/local_*.jpg, chosen by model key. The mesh is CC BY-NC: it must be replaced before any commercial release.
- tools/build_scania.py, tools/ortho.c, tools/paint_dhaka_bus.py: the Scania coach and its single-axle versions: dhaka_bus.glb in ten city liveries (model keys city_*) and highway_bus.glb (highway_ena). bend()/warp() in build_local_bus.py round the noses and roofs of all of them. They need the owner's scania_touring_2026.glb. Livery sheets: pure black means clear glass, keep all other paint above RGB 30.
- Reflections: assets/vehicle.gdshader mirrors a street (assets/traffic/street_day.png, street_night.png, clouds.png, made by tools/build_reflections.py from an elevation of this game's own street) and VehicleLook.roll() slides it with the distance driven. Keep SPECULAR at 0 there: the engine's own sky reflection turns glass into flat card. DRAPES in scripts/vehicle_look.gd hangs curtains.
- tools/build_places.py: names on the map only (places.json). Trip points stay in jobs.json.
- assets/vehicle.gdshader draws cabins, people and lamp bowls behind the glass. A new traffic model needs a row in CABINS and LENSES in scripts/vehicle_look.gd, or its panes and lamps stay plain. tools/glaze_traffic.py marks glass the older conversions missed, renews the front wheel arches and uncovers lamps; run it only on freshly converted models.
- The owner's Bus_GLB_Collection.zip ("BSN ASSETS 02.scs") is geometry taken from someone's simulator mod without permission. Do not import it.
- tools/unpack_textures.py: after adding a GLB with packed pictures, run this and set embedded_image_handling=1. Do not embed as Basis Universal; it is suspected of closing the editor during import on the owner's machine.
- tools/refine_traffic.py: repairs a converted traffic model once (normals, arches, lamps); it skips files already marked. Start from the unrefined file when changing the tool.
- tools/build_android.sh: local signed debug APK; see README for device installation.

## Engineering rules
- Ponytail approach: reuse Godot primitives and existing modules; choose the minimum complete solution. No plugins, services, frameworks or extra layers without a measured need.
- Use typed GDScript (tabs), explicit signals, and scene/resource composition. Keep gameplay logic out of rendering and UI. Use input actions; never assume a keyboard.
- Keep money in integer virtual BDT. A shift can settle only once; charge rewards require a completed verified ad; do not present test reward hooks as a live integration.
- World data: use licensed, attributable real sources; preserve provenance and map IDs. Never fabricate geographic data (the owner-approved illustrative plots in `infill.bin` must stay separate from map records and be described as invented) or label a synthetic fixture real. Process regional extracts offline, keep nearby tiles bounded, and document approximation limits. OSM does not provide complete building appearance or terrain.
- Visual direction: optimized realism, original/appropriately licensed assets, consistent dimensions, limited material slots, batched static geometry and LOD when measured. Test on target Android hardware before claiming FPS, RAM or visual quality.
- Add a focused test for every nontrivial behavior. Verify Godot imports without errors and rerun the full suite. Record design tradeoffs and unfinished work in documentation. Never claim an APK is release-ready before asset attribution and device acceptance are checked.

### Dhaka city build
Default rental scene uses `world/regions/dhaka_city`; do not replace with a small test map. Legacy pilot remains for deterministic tests. Rebuild city from the documented Geofabrik pipeline in `world/data/dhaka_city/README.md`. Keep independent zlib tile shards, validate actual map data and provenance; do not invent specific shops or vehicle art. Run `tests/city_test.gd` plus the full check suite and exported resource-pack test after changes. Use only verified reusable audio/artist models. Headless tests are not a claim of Android visual quality or zero bugs.

### 0.7 authenticity and regression rules
Read `docs/GAME_VISION.md` before making gameplay or art changes. Maintain the full Dhaka extent, keep original map IDs, and rebuild road clearance overlays with `python3 tools/build_road_clearance.py ...` then `python3 tools/pack_clearance.py ...` (Shapely at build time only). Regenerate mapped signals via `tools/build_street_controls.py` (pyosmium). Street control timing, police appearances, pedestrians and generic facade design are simulations, not live observations. Preserve the artist license for adaptations and original animation sources; do not use generative vehicles or claim headless verification equals device QA.
