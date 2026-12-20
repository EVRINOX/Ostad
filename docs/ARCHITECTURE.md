# OSTAD architecture: Bangladesh-scale Android driving game

## Purpose and constraints
- Android-first, Godot 4 / GDScript, scalable to nationwide Bangladesh.
- Target: optimized realistic art direction through low-to-medium polygon geometry, baked lighting, compressed textures, believable material palettes and consistent silhouettes. The starter scene is prototype art **not** final realistic graphics.
- Avoid country-wide scene instantiation. Build **offline** OSM ingestion and generate separately downloadable regional bundles with scene meshes, collision data, POIs and road graph.
- Geography: OpenStreetMap provides partial, evolving coverage, not a legally or visually accurate 3D replica of every location. Preserve ODbL attribution and review database sharing obligations; do not embed third-party map tiles without permission.

## Proposed modules
1. `world/import`: offline PBF extract, reproject coordinates to local meters, normalize and validate segments/buildings, build chunk bundles. Handle missing geometry.
2. `world/stream`: sector manifest, content-addressed bundles, background read/decompression, bounded main-thread scene creation, LRU unload, origin rebasing.
3. `simulation/vehicle`: vehicle definitions, handling, fuel/charging profiles, input abstraction, damage.
4. `simulation/economy`: passenger tasks, daily garage deposit, cash ledger (idempotent events), offline save.
5. `simulation/traffic`: traffic graph, budgeted NPC spawns, intersection control and pedestrian logic.
6. `ui`: theme tokens, localization, responsive safe areas, accessibility and touch controls.
7. `platform`: Android deployment, performance metrics, ads. Rewarded ads must be optional and grant only in-game benefits after verified completion. No real-world money for ad viewing.

## World-space strategy
- Choose regional WGS84 -> projected meters for authoring; store global position as double-precision geographic coordinates and render in floating local origin.
- Begin with 250-500 m chunks, profile before fixing sizes. Store each chunk with compact geometry, simplified collision and authored landmarks.
- Only load a few rings of chunks; distant scenery uses impostors/LOD. Android RAM, draw calls, texture bandwidth and shader cost are constrained.
- Ground truth comes from properly licensed geodata. Do not claim "100% real" or completed nationwide map until field validation.

## First milestone acceptance criteria
- Project opens in Godot 4 using Compatibility renderer.
- One controllable prototype vehicle and basic mobile controls.
- Procedural test street with buildings; explicitly *not* mapped Bangladesh.
- Documented nationwide map pipeline and staged roadmap.

## Roadmap
P0: runnable prototype, vehicle movement and touch controls.
P1: small licensed OSM area import, accurate origin and road graph.
P2: optimized chunk streaming + benchmark on entry-level Android.
P3: CNG/laguna/pickup/bus models and distinct driving profiles.
P4: passenger missions, income/garage settlement and persistence.
P5: realistic materials, lighting, traffic, localization, accessible UI.
P6: download-on-demand Bangladesh regions and ongoing mapping QA.
