# OSTAD 0.2.0 test checklist

## Automated checks
Run bash tools/check.sh (Godot 4.8, Python 3; optional pyosmium enables the extraction test). The 2026-12-20 run passed seven Python tests, headless movement/ledger/region/inventory/job/traffic/geometry checks and a clean-directory packed game boot with all three maps.

## Android debug build
Run bash tools/build_android.sh after configuring Godot's Android setup. APK details for the 0.2.0 test build:
- Package com.evrinox.ostad, version code 2, API 24 minimum, API 36 target.
- ARM64 and ARMv7 native libraries, landscape launcher.
- apksigner verify --verbose passed v2/v3 signing, zipalign -c 4 passed, unzip -tq found no archive errors.
- APK contains the Dhaka, Padma Bridge and Chattogram manifests/elevation grids and Padma mapped water.
- Debug key only, not a Play Store release. Future builds signed with another key require uninstalling the previous debug build.

## Device acceptance (not performed in the build environment)
1. Install the APK, open OSTAD, confirm landscape, Low default and readable controls.
2. Choose each of the five vehicle types; rent a CNG, accelerate, steer, reverse and brake using touch. Complete pickup/drop-off, recharge, and settle the shift once enough virtual fare is earned.
3. At garage choose Explore map. Select each region; follow the Padma Bridge and verify the water boundary, Chattogram elevation and Dhaka traffic. Back to rental creates a new session.
4. Try Low and Balanced. Record phone model, Android version, RAM, FPS/frame-time and any crashes or freezes, preferably via Godot profiler/adb logcat.

No real-device frame rate, full-country connected driving, production crash reporting, ads or persistent shift saves have been validated.

## 0.3.0-dev gameplay regression (2026-12-20)

The complete suite passed, including seven Python tests, headless gameplay/ledger/world/render/traffic tests, a real-map route driven with input actions (no vehicle teleport), simulated multi-touch steering and acceleration, and the clean-directory resource pack test. The rider automatically boarded and disembarked, exactly Tk 300 was credited, the inventory opened during the active shift without allowing a vehicle swap, and an early return settled the contract before renting a bus.

World geometry at the initial spawns (excludes vehicles, HUD and instanced roadside scenery):

| Region | Tiles | Batches | Triangles | Vertices |
|---|---:|---:|---:|---:|
| Dhaka | 9 | 54 | 12,973 | 17,502 |
| Padma Bridge | 9 | 27 | 39,163 | 29,010 |
| Chattogram | 9 | 47 | 58,253 | 90,686 |

The bounded roadside scenery has at most 36 trees and 24 light poles, using four MultiMesh batches. These counts do not imply a certain FPS. The sound assets are synthesized placeholders for engine/road/ambience/horn/brake/boarding/fare; no device listening or visual review has taken place. Local graphical shift persistence is implemented, but real-device restart has not been tested. Rewarded ads remain disconnected. The developer-only fleet and NPC proxies are not approved release assets; see the vehicle-art gate.

Next physical phone checks: verify icon hit targets and simultaneous touch, automatic boarding/dropoff, mute and hide/minimal HUD, each camera, garage access, restart persistence, frame time and audio. Test Balanced and Low rather than assuming a device FPS target.

## 0.4.0-dev asset integration (2026-12-21)

The five user-supplied CC BY 4.0 packs were converted to nine optimized GLBs (three playable vehicles, one CNG traffic LOD, four posed passenger variants, one shelter). All artist credits ship in the app's Settings > Model credits. Old generated vehicles and traffic proxies were removed. The full regression suite passed (eight Python tests, one optional pyosmium extraction test skipped; all Godot tests and packaged-region boot checks passed). Tests check geometry budgets, model/credit inclusion, traffic visibility, shelter placement, cargo, old rental migration, direct passenger trip, multitouch and three regions. Blender studio render inspection confirms the models retain their source silhouettes and textures. The player CNG / truck meshes contain 19,205 / 16,603 triangles and traffic CNG 2,499.
  
Device acceptance still required: install 0.4.0-dev with its debug signing key (not the older key), select all three vehicles, try camera/controls and audio, visually inspect transparency, terrain contact, passenger pose and shelter, verify save/restart and profile Low/Balanced. No physical Android device FPS, live ads, skeletal animation or continuous national driving has been verified. The bus is stylized, and the Tatra truck is an interim cargo type, not a verified local pickup replacement.

## 0.5.0-dev
Added driving regression (steering at rest, forward/reverse braking interlock, conflicting inputs, visual pitch on a slope, fleet profiles), minimap regression (real OSM segments, modal/hidden HUD, bounded foliage, PBR road and paving) and persisted reward ID deduplication after restore.

The full suite passed after the handling, world materials and HUD code changes (8 Python tests, 1 optional extraction test skipped; all Godot and packed-resource boot checks passed). After final texture/mipmap changes, Godot import and focused driving/minimap tests passed again, including wall collision, slope and deck height discontinuity rejection, and all three camera modes. The external godot-3d-essentials scene checker found a current camera, one directional light and sky ambient; 32 expected out-of-view/far-plane notices for streamed surrounding geometry and traffic, no missing meshes or lighting.
 
Latest static geometry (not FPS):

| Region | Tiles | Batches | Triangles |
|---|---:|---:|---:|
| Dhaka | 9 | 54 | 15,737 |
| Padma Bridge | 9 | 27 | 39,163 |
| Chattogram | 9 | 47 | 58,829 |

Android 0.5 debug export: version code 5, API 24–36, ARM64 and ARMv7, 65,442,297 bytes. APK signature schemes v2/v3, zipalign, ZIP integrity, launcher alias, and bundled maps/materials verified. A newly generated debug certificate requires uninstalling older differently signed builds (local data will be lost). Physical device installation, rendered screenshot validation, FPS, and full-country route coverage are not verified.
