# OSTAD (ওস্তাদ)

Android-first Bangladesh driving and transport-business simulator built with **Godot 4 and GDScript**.

## Play the prototype
Open `project.godot` in Godot 4.8 and press F5. On desktop use WASD or arrow keys (R to reverse); on a touchscreen use the five on-screen controls. Select CNG, Bus or Tatra 815 dump truck at the garage, rent it, perform pickup/drop-off jobs and repeat until the selected vehicle's daily rent is covered. Return to the garage to settle. Rental rates are Tk 800–1,000/day and prototype fares vary by vehicle (virtual game money). Recharge at the garage; full range is 100 km. Rewarded ads are not connected.

Run all checks with `bash tools/check.sh`, or the core checks individually:
```sh
godot --headless --editor --path . --import --quit
godot --headless --path . --script res://tests/smoke.gd
godot --headless --path . --script res://tests/ledger_test.gd
```

The rental game now starts in the **real Dhaka city** map; the separate synthetic test street is retained for development. The garage and job stops are fictional gameplay placements on a real mapped road. The garage and traffic now use the owner-supplied, credited CC BY 4.0 models, optimized from the source artwork. Laguna, pickup and electric sedan are unavailable until suitable artist models are supplied. See [asset sources and budgets](assets/vehicles/README.md). Android Compatibility rendering is the baseline. A signed Android debug APK can be exported from the project; physical-device performance still needs testing.

The experimental regional OSM-road importer and bounded chunk renderer are documented in [world data](world/README.md). Use **Explore map** in the garage to switch among Dhaka city, the Padma Bridge corridor, Chattogram hills and the earlier Nilkhet pilot free-drive previews. Back to rental restores the saved Dhaka shift on a graphical build. The new garage icon remains accessible during a rental; boarding and dropping off occur automatically when stopped near the marked rider. Gear, pedals, steering, horn and camera use original icons. Settings can hide optional HUD information or mute audio. Real elevation, mapped river cells, estimated bridge decks and nearby left-hand traffic are included. The national Geofabrik PBF has been indexed into [272 candidate grid cells](world/data/bangladesh/README.md); continuous nationwide driving is not implemented. See the [vehicle model sources and budgets](assets/vehicles/README.md).

See [architecture](docs/ARCHITECTURE.md) and [visual design](docs/DESIGN_SYSTEM.md).

Device test checklist: [TESTING.md](docs/TESTING.md).

Developers: read [AGENTS.md](AGENTS.md) before making changes.

## 0.5 development milestone

CNG, bus and truck retained. Driving now uses speed-sensitive wheelbase steering, braking interlock and visual slope response. The regional scene uses photo-based CC0 road/pavement materials, raised curbs and shared daylight; the compact north-up minimap displays loaded real roads and the next stop. All geometry remains bounded and the UI can hide nonessential overlays. These are incremental mobile visuals, not a fully surveyed or photorealistic Bangladesh.

## Android packaging
The Android preset uses the proposed package ID `com.evrinox.ostad` and includes the bundled real-map JSON plus imported vehicle models/textures. Run `bash tools/check_export.sh` to export a resource pack and boot it headlessly in a separate directory. This verifies packaging and the city and regional assets, but is not a device-performance benchmark.

### Install on an Android phone

Transfer a signed debug APK to your phone, open it, and allow installation from that file manager if Android prompts. Or enable USB debugging and run adb install -r build/ostad-debug.apk. Requires Android 7.0 (API 24) or newer on a compatible ARMv7 or ARM64 device. The 0.2.0 debug APK has been exported and its signature, ZIP structure, manifest and packaged map files verified; it has not been installed on a physical phone in this environment. If a previous OSTAD test build was signed with another key, uninstall it before installing (this erases its local data). Balanced is the current default; switch to Low if frame times are uncomfortable. The 0.4 fleet contains only the supplied vehicle art.

### Build on Linux

Install Godot 4.8, matching export templates, Android SDK and compatible JDK. In Godot 4.8, use Project > Setup Android Build or configure the SDK/JDK paths in Editor Settings. Use a local debug keystore. Then run:

```sh
bash tools/build_android.sh
```

This is a development APK, not a Play Store production release. Model attribution is available through Settings > Model credits.

Do not commit signing credentials. Before distributing the game, fulfill ODbL attribution and derived-database availability requirements; see the data provenance in `world/data/dhaka_university/README.md`.

## 0.6 development milestone — Dhaka first

The new default map covers an approximately 15.3 × 24.5 km rectangle of greater Dhaka. It contains real OSM geometry from the Bangladesh Geofabrik extract: 5,635 independently packed 250 m tiles, 184,697 road segments, 566,295 building footprints, 29,416 mapped point features, 911 elevated rail segments, and 1,702 mapped closed water polygons. These are counts of imported records, not a guarantee of complete official city boundary coverage.

Five connected jobs run Nilkhet → Mirpur 10 → Uttara → Farmgate → Motijheel → Nilkhet. Gameplay stops are fictional locations snapped to real directed roads; route guidance is precomputed (no dynamic re-routing yet). Open the map icon during a rental to see the city overview and active route. Boarding, fares, return/rent/charge management, save migration, camera controls and audio mute work without internet. Traffic and standing pedestrian models are game actors, not live location data.

The map uses elevation samples, real road and building geometry, estimated untagged building heights, approximated bridge/metro structures, synthetic layout/icon geometry, and artist-supplied models. The metro guideway is not an animated train system; shops/facades are not individually surveyed. Engine and street recordings are sourced under CC0/CC BY, not claimed to have been recorded in Dhaka. The city remains a mobile development milestone, not a photo-real digital twin.

See [city build recipe and provenance](world/data/dhaka_city/README.md) and [Dhaka acceptance checklist](docs/DHAKA_ACCEPTANCE.md).

## 0.7 — street life and road clearance
See [game vision and production research](docs/GAME_VISION.md). Derived OSM road-clearance overlays adjust 136,712 building records (1,281 omitted because no usable footprint remains) without altering the original map data; independently compressed patches add about 5.5 MB. 93 mapped traffic signal nodes are grouped into 54 junctions; timings and officer presence are simulated. Up to 22 local mixed CNG/bus vehicles and 28 animated sidewalk pedestrians use the existing city streaming budget (10 traffic and 14 people in Low). Collision severity affects vehicle condition and camera feedback, and licensed Foley is used for impacts. Generic photo-source materials replace tiled faux facades in Dhaka; architectural panes are original visual modules. No model is presented as a photograph or exact real-world landmark. No physical phone performance or zero-bug claim is made.

## 0.8 — streets and buildings rebuilt
Opposing one-way carriageways now get a kerbed central island (or a slim divider where the mapped lanes touch) that stops vehicles and opens wherever a mapped road crosses it. Trees, lamp posts, signal posts, the bus shelter, metro columns and pedestrians are solid. Footpaths and paint are cut at junctions, bends are mitred, lanes are marked, and signalled junctions have zebra crossings and stop lines. Buildings use 3 m floors and bays with shops, sunshades, balconies, parapets and roof tanks. Storeys of untagged buildings, facades, shop trades, islands and planting are illustrative; road alignments, footprints and tagged heights remain map data. Dhaka's SRTM elevation is averaged at load to remove rooftop noise. No physical phone performance has been measured.

## 0.9 — a short rental day in a crowded city
One day is now three to eight short hops round central Dhaka (Nilkhet, Science Lab, Kalabagan, Farmgate, Karwan Bazar, Shahbagh, Paltan, Dhaka Medical); three trips cover the CNG rent in about 5 km. The next rider waits further along the road, "Garage after this trip" can be queued with a passenger aboard, ending a rental away from the garage costs a recovery fee, and an empty battery limps until a paid mobile charger is called. Empty frontage is filled by an illustrative overlay (`tools/build_infill.py`): homes, shops, apartment towers, mosques, schools, colleges and markets. These plots are NOT map data and stay in `infill.bin`, separate from OpenStreetMap records. Parks and airfields are kept open with approximate hand-entered circles. Pedestrians follow footpaths and signalled zebras, avoid furniture, walls, vehicles and each other; vehicles can pass under flyovers. No physical phone performance has been measured.

## 0.10 — open fares, charging stations and Dhaka traffic
Up to four riders wait in different places at once. Pull up beside one to bargain: take the offer, ask for more or refuse; push too hard and the rider leaves. Routes are found live on the directed main-road graph (30 named areas) and recomputed after a wrong turn. The battery now lasts about 20 km and is refilled for money at 106 illustrative charging stations, where other autos also pull in, charge and leave. Traffic mixes CNGs, private cars, pickups, local buses with Bangla route boards, double-deckers, trucks and ambulances from licensed artist models. The third camera is a driver's seat view. Flyovers use one continuous estimated deck profile with parapets and piers and can be climbed or driven under. Speed breakers jolt a fast vehicle, some neighbourhoods are littered and others clean, and hospitals join the illustrative plots. No physical phone performance has been measured.

## 0.11 — steering traffic, rickshaws, day and season
Traffic follows rounded lane lines with a rear-axle steering model: every vehicle has a wheelbase, a tightest turn, a pull-away and a braking rate, slows for bends, keeps its distance and may overtake where there is a second lane. Cycle rickshaws and commuter motorcycles were modelled for this project (`tools/build_two_wheelers.py`); their riders are the credited pedestrian figures, reposed and recoloured. The day has four parts (morning, noon, evening, night) of four minutes each and two seasons, summer and winter; both can be fixed in Settings. After dark windows, shops, street lamps and vehicle lamps come on. Avenues are planted by scheme with flame trees, palms, mast trees, flowering shrubs and coloured foliage. Facades have recessed windows and verandahs, sky reflections, varied curtains and weathering; some infill plots facing a street are modern residential blocks with parking floors and balconies. These plots, planting and times are illustrative, not map data. No physical phone performance has been measured.

## 0.12 — wheels, calls, lamps and a dressed rickshaw puller
Wheels of every vehicle turn with the distance covered and the front ones steer; `tools/split_wheels.py` separates them from the licensed models without remodelling anything. People at the kerb wave at free rickshaws and autos and call out; some drivers pull up and the person climbs in. Riders waiting for the player wave and call "এই অটো!" when a CNG comes near. The voices are synthetic Bangla speech (see credits), not street recordings; replace the clips in `assets/audio/calls` to use real ones. Streets have curved-arm lamp posts about every 25 m, twin-armed on islands, lit after dark. Traffic switches its lamps on driver by driver at dusk and in fog. The player's lamps come on by themselves at dusk and can be switched with the lamp button or L; brake lights always work. Rickshaw pullers wear a checked lungi, gamcha and sandals modelled for this project (`tools/bake_riders.gd`). No physical phone performance has been measured.

## 0.13 — lighter and smoother
Textures are GPU-compressed, the streets ahead are worked out on background threads, and distant traffic and people think, animate and cast shadows less. On a phone the game watches its own frame time and steps picture quality down or back up (render scale, window depth, sun shadows); **Graphics: Low** starts further down. Measured on a desktop software renderer against 0.12: texture memory 124 to 31 MB, worst frame while driving 1.6 km across the city 191 to 19 ms, draw calls 483 to 313 and triangles 395k to 211k in the same view. These are comparisons, not phone frame rates; the build still needs a real-device run.

## 0.14 — real vehicles, Dhaka's buses, indicators
Cars, a microbus, an ambulance, city buses, a double-decker and a painted truck are now modelled bodies with cut-out windows, glass you can see through, lamps, plates, wheels and people inside. City buses run as Raida, Victor Classic, Turag, No. 6, BRTC, Asmani and Rajdhani. Names and places served are real; the paint schemes are our own drawing and the companies are not affiliated with the game. Vehicles signal before turning, changing lanes and pulling in; the player's indicators follow the steering. Everything except rickshaws drives about a quarter faster, each part of the day lasts nine minutes with a long, slow change, and no building stands on a central island or junction triangle any more.

## 0.15 — lanes, horn and greenery
Lanes have covered drains, poured or patched surfaces, concrete poles with tangled cables, yard walls with gates, posters, doorways and tea stalls. These are illustrative, like the infill plots: they are not map records, and every poster is invented. Junction pockets are kerbed, planted islands with rounded ends instead of stray pieces of footpath, and footpaths slope down to side roads. There are about three times as many trees, with lighter crowns far away. The horn is a real recording that starts with the touch and sounds for as long as it is held; drivers ahead move over or hug the kerb, and people in the road hurry. Indicators have their own buttons (Q and E on a keyboard) and cancel after the turn. There are about a quarter fewer pedestrians. No physical phone performance has been measured.

## 0.16 — signals, junctions and repaired vehicles
Junctions where main roads meet have traffic signals with a countdown at every stop line. One phase goes at a time: ten seconds for a wide main road, five for a small street; phases nobody waits for are skipped. Everywhere else drivers go in order of arrival, and nobody enters a junction without room to leave it. Vehicles that still end up in each other's way squeeze past, back out or, when out of the player's sight, leave the scene. The nineteen licensed vehicle models used in traffic were repaired with `tools/refine_traffic.py`: smooth panels, closed wheel arches, lamps set into the artist's own lenses, indicators, and a timber goods body on the truck. Positions of mapped signal nodes come from OpenStreetMap; the posts, further signalled junctions, timing and officers are simulated. No physical phone performance has been measured.

## 0.17 — kerbs, coaches, goods vehicles and a police pickup
Signalled junctions now run two phases at most, so a red light lasts about as long as one green for the other street. Raised footpaths can no longer be driven on: the player's tyres slide along the kerb (charging station gates and the garage stay open, and a vehicle already on the footpath can leave), and traffic swings wide before a corner and checks its body against the kerb while turning. New in traffic are a Dhaka Metropolitan Police pickup with working roof lights, two long-distance coaches, a Hino with a timber goods body and two box trucks. Coaches keep to roads at least nine metres wide. A supplied institute block stands on wide invented college plots. `tools/import_fleet.py` and `tools/import_building.py` convert the originals; the coach name and goods body are our own. No physical phone performance has been measured.

### Local environment pack
Ten original Bangladesh-inspired scenery models (tea stall, grocery, fruit,
fish market, factory, bank, office, jewellery shop, pharmacy and pedestrian
bridge) are integrated with the Dhaka illustrative infill system. Existing
mapped OSM footprints, routes, stations and landmarks stay unchanged. The pack
uses a single mipmapped, VRAM-compressed atlas and three explicitly authored
visual LODs. Footbridges are illustrative, placed only on suitable clear
two-way roads; the approach clearance check can leave a tile without one.
See [local environment notes](assets/scenery/local_environment/README.md).
Physical-device profiling and full-map visual acceptance remain required.

## Bus group boarding
After the fare is agreed, others at the same stop board the bus (8-seat gameplay limit), each paying a seat share to their own destination; nearest drop-off comes first. No mid-route pickups yet.
