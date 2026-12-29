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

## Current implementation status
- Main rental game is the Dhaka University/Nilkhet pilot using a real OSM extract (16 250 m chunks; 549 road segments and 324 building footprints). Synthetic test scene remains for debugging.
- Three selectable owner-supplied artist vehicle GLB models (CNG, bus and dump truck); catalog controls physics/rent/fare; charge and settlement use integer virtual cash and one active shift. Passenger or cargo jobs use fictional stop markers on actual mapped roads. Visible riders/cargo and proximity-based low-speed dwell automatically complete jobs. The garage can be opened throughout the shift; early return accrues virtual debt, and graphical builds save the current ledger, route and location locally.
- Static geometry is batched, regional boundary enforced, nine nearby tiles retained, original small textures and Low/Balanced shadow profiles.
- Real national Geofabrik PBF index: 272 candidate cells, with offline extraction for any bounded bbox. Three playable regions use region-relative coordinates; moving continuously between them is not implemented.
- Terrain grids use Mapzen/AWS samples; Padma water raster comes from OSM multipolygons, bridge tags produce estimated sloped decks, railings and supports. The vehicle snaps to the sampled surface and cannot drive directly into mapped water.
- Traffic graph uses loaded road endpoints, directed edges and left-side offsets. Up to 8 local vehicles (4 in Low), pooled shared-mesh CNG and bus instances; buses spawn on wider roads only; simple braking/proximity and collision proxies. No traffic lights, lane changes or full route planning.
- Next: contiguous region transitions, regional package delivery, authored landmark assets, additional licensed Laguna/pickup/EV vehicles, more accurate handling/bridge geometry, artist-created fleet and traffic assets, intersections/traffic signals, Android save-resume validation, ad integration and Android profiling. No claim that the entire country or final realistic graphics are complete.

### Driving and street rendering (0.5)
The same reusable CharacterBody3D controller remains in both rental and regional free drive. Steering is smoothed and uses wheelbase, speed and a lateral grip cap; the reverse input first brakes a forward-moving vehicle. Terrain sampling updates chassis pitch/roll visually, rejecting abrupt deck height changes rather than moving the player through a discontinuity. This is a lightweight kinematic driving model, not a rigid-body wheel/suspension simulation. Shared daylight environment and texture materials keep separate meshes per tile bounded. The minimap draws from the existing loaded road cache; no second camera or map service. Saved virtual ledger reward IDs are now persisted with backward-compatible old saves; no live ad adapter is present.

### 0.7 city realism
The city uses a derived, independently compressed building-clearance layer keyed by original map way ID and source tile. The rendered and collidable footprints share the same clipped data. Traffic controls use OSM point groups with simulated cyclic phases; the nearby traffic pool applies braking limits before signal positions. Street actors use rigged variants of owner-selected character meshes and bounded roadside walking paths. Impact severity from the incoming collision normal lowers vehicle condition, triggers recorded Foley and short camera shake; other traffic stops temporarily when hit. This is still a kinematic controller, not deformation or a full physical accident simulator. Photographic material slots and optional distant-culled window meshes remain tile-batched.

### 0.8 street and building geometry
`RoadNetwork` indexes the visible tiles plus one ring, so junctions, mitres and islands match across tile seams. `StreetMesher` builds each tile's carriageways, footpaths, islands, paint and island collision; `BuildingMesher` builds facades and wall collision; both write into `QuadMesh3D` buffers with one surface per material. While driving, `WorldStream` parses or builds at most one tile per frame and emits `tiles_changed` for traffic. `tests/street_layout_test.gd` probes all five rental routes every 3 m for obstructions and drives a CNG at islands and a tree. Balconies, sunshades and roof tanks are limited to the Dhaka map to hold the regional triangle budgets.

### 0.9 crowd, infill and shift rules
`PedestrianCrowd` walks people over the `walkways()` that `StreetMesher` derives per tile, resolves against roadside posts, vehicles and `SolidIndex` walls, and publishes `in_road` so `TrafficAI` yields. Traffic refuses any step that deepens an overlap. `WorldStream.surface_near` picks the road level nearest the vehicle, so stacked roads work. Tiles build in two frames: streets, then buildings with plots from `infill.bin`. `ShiftLedger` owns recovery fees and roadside charging. `tests/shift_flow_test.gd` and `tests/street_motion_test.gd` cover these rules.

### 0.10 dispatcher, router and yard
`CityRouter` loads `road_graph.bin` into an `AStar2D`; `Dispatcher` owns waiting riders, offers and the agreed trip; `main.gd::_drive_city` ties them to the HUD while the small regions keep fixed stops. `ChargingYard` takes autos out of `TrafficAI` at a station gate and returns them. `deck_heights.json` (tools/build_deck_heights.py) overrides per-way ramp estimates. `WorldStream.surface_near` climbs any surface within a wheel's reach and lets the closest centre line decide where a ramp leaves a road. `Gait` writes walk, run and idle cycles for the artist rig; playback speed follows ground speed. `tests/flyover_test.gd` drives real decks.

### 0.11 vehicle motion, day cycle and facades
`TrafficAI._plan` keeps about 58 m of route per vehicle and `LanePath.build` turns it into a line with rounded corners. `_advance` steers the rear axle towards a point ahead on that line; `_look` (every fourth tick per vehicle) derives a safe speed from bends, bodies, people, signals and bumps on the same line. `DayCycle` blends four looks, applies the season and publishes `night`, `winter`, `sky_glow` and `detail` as global shader parameters; its state is saved with the shift. `facade.gdshader` marches a relief sheet (red: depth, green: glazing, blue: rooms lit at night) within 60 m. Small street-front pieces are separate 50 m meshes that stop drawing at 120 m; `render_budget()` counts them as `near_only`.

### 0.12 wheels, hailing and lamps
`WheelRig` rolls the `wheel_*` nodes of a model; beyond 48 m the single `wheels_static` node is shown instead to save draw calls. `PedestrianCrowd` states HAILING and BOARDING hold a reference to one traffic record; the record's `call` makes `TrafficAI._look` stop beside the person, `call_ready` lets them walk over, and `fare` marks it taken. Both sides drop the arrangement on a timeout. `StreetCalls` is the only place that plays voices and spaces them out. `StreetScenery._place_lights` ranks lamp positions by a fixed hash, so lamps do not move when the player does. `DriverVehicle.set_dark` switches the lamps when darkness crosses a threshold and otherwise leaves the driver's choice alone.

### 0.13 memory, streaming and quality steps
- `WorldStream` works out one tile at a time in `WorkerThreadPool` (`TileJob`: parse, `StreetMesher`, `BuildingMesher`, walkways). The road network, solids and bridges are read-only while a job runs; `update_center` waits its turn (`_waiting_center`). The main thread only commits finished arrays, at most one heavy step per frame: streets, buildings, balconies and walls, traffic graph, then scenery in four stages. A first arrival or a jump builds all nine tiles at once with a group task. Parsed tiles are not kept.
- `TerrainGrid` smooths every corner on opening and never changes afterwards, so worker threads may read it.
- `TrafficAI.rebuild` adds and drops edges per tile. Vehicles keep one slot for life and borrow a model from a pool by kind. Beyond 36 m drivers decide every third tick (fifth beyond 75 m) and coast along their current arc in between; pedestrians do the same beyond 28 m.
- `PassengerVisual` advances its own animation: every frame nearby, less often far away, never while hidden or out of view.
- `FramePacer` steps through render scale, facade relief and shadows from measured frame time. It is automatic on phones only, so desktop captures and tests stay repeatable.
- All 3D textures import as VRAM-compressed; `tests/performance_test.gd` guards this, the node count, background streaming and the quality steps.

### 0.14 modelled vehicles
- `tools/vehicle_shell.py` lifts triangulated 2D outlines onto a curved body: one top sheet along the side profile, two flanks and a rounded shoulder. Windows, lamps, grilles and gaps are polygons cut into those sheets. `tools/build_vehicles.py` holds the vehicles. Every model is written twice, in full and as a light version (`wheels_static`, 2.6k to 5.8k triangles, one draw call) that is shown beyond 34 m and casts the shadow close up.
- `assets/vehicle.gdshader` is one material for all of them: the second UV channel names the surface (paint, trim, metal, tyre, lamps, plate, bus art). Paint, plate and lamp state are per-instance uniforms, set by `VehicleLook`.
- `TrafficAI._indicate` signals from the planned route, lane changes and stops; `_flashes` adds the glow. `DriverVehicle.indicator` follows the steering and the HUD repeats it.
- `tools/build_infill.py` bars invented plots from ground between opposing carriageways and inside junction islands. Mapped buildings there stay in the data and are listed in `median_buildings.json`, which `WorldStream` does not draw.

### 0.15 lanes, islands and the horn
- `StreetMesher._split` measures, with `RoadNetwork.gap_beside`, whether the strip beside a main road ends at another carriageway. Such strips and enclosed junction pockets become half-built islands (`_islet`), one half from either road; footpaths are laid last and clipped against every island. `_nose` rounds island ends.
- Lanes (`LANES`) get `_lane_edge` (drain, concrete strip), and after the buildings `add_walls`, `add_poles` and `add_heaps`. Walls and stalls go into the tile's `SolidIndex`, so people and trees avoid them. `BuildingMesher._ground_floor` adds dado, doorway, meters and posters to the near-only blocks.
- `StreetScenery.plant_group` plants islands, roadsides and yards in separate frames. Crowns beyond 62 m use a lighter mesh without shadows; Low graphics plants fewer trees.
- `VehicleAudio.sound_horn` is called from `_input`, not the physics step. `TrafficAI._hear_horn` marks drivers in a corridor ahead, `_give_way` moves them after a reaction time and `PedestrianCrowd.warn` hurries people off the road. Run `tests/horn_test.gd`.

### Dhaka map, roadside plots and traffic

During a rental, tap the minimap to open the north-up overview. Drag to pan, use the zoom controls or Me to recenter, then tap a green pin to route to that charging yard. The regular charge button chooses the closest gate. Parking under the canopy bills the virtual wallet at Tk 2 per percentage point. Fractional charges carry over through save and restore. The garage retains its existing rental rules.

The original 108 illustrative yards are joined by 12 large infill plots near dispatch stops. WorldStream reads their dimensions and orientation from the same plot records used for construction. After rebuilding the infill overlay, review EXTRA_YARDS and rerun city_controls_test.gd. These are gameplay locations. The shop selection runs before parallel tile construction and keeps a 100 m exclusion radius across tile boundaries. The 100–150 m spacing target depends on available frontage, slope and water. Up to seven other decorative buildings can reuse the supplied models per tile. Mapped building identities stay intact.

Traffic uses rotating rectangles at each proposed step, including coasting, backing and yard manoeuvres. It checks exit space, can choose another connected exit before entering a junction, and gives one driver time to cross when another backs out. A stopped queue can open space from behind. Signals, walkers and rear clearance constrain these actions. Warnings share one spatial horn and use existing lamp batches. Steering tracks wheel angles and lateral acceleration. Nearby bodies use damped pitch, roll and heave relative to wheel pivots. Road texture is a distance-based approximation. The model does not guarantee clearance under player-initiated impacts or a completely blocked road.

`Junctions` groups forks closer than 22 m into one junction, lazily and per graph change. `TrafficAI._junction_speed` calls `ask` before each stop line. A place is granted when the signal shows green, the far side has room and no path already reserved crosses; those refused are served in order of arrival. `holders` keeps the reservations until the tail has left. `_run_signal` runs the phases. `StreetControls` only shows them: one MultiMesh of posts drawn by `assets/signal.gdshader` with lamp, seconds and arm length per instance. `TrafficAI._unlock` resolves rings of waiting vehicles in steps. Traffic on a flyover and below it is told apart by height (`_level`). Run junction_test.gd after changes to any of these.

`StreetMesher.kerbs` lists the raised footpaths per tile and `WorldStream.kerbs_at` serves them by cell. `DriverVehicle.kerb_shift` pushes the player back to the kerb line. For traffic, `LanePath.build` widens corners by body width and nose length, and `TrafficAI._keep_off_footpath` picks the nearest clear arc when a corner of the body would still mount the kerb.

Run queue_test.gd for crossing, reverse, rental clearance and suspension checks. Use vehicle_motion_test.gd and street_motion_test.gd for sampled road and actor interactions. Check map legibility, horn balance, suspension and frame pacing on Android hardware.
