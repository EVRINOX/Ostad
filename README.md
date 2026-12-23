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

The rental game now starts in the **real Dhaka University / Nilkhet** pilot map; the separate synthetic test street is retained for development. The garage and job stops are fictional gameplay placements on a real mapped road. The garage and traffic now use the owner-supplied, credited CC BY 4.0 models, optimized from the source artwork. Laguna, pickup and electric sedan are unavailable until suitable artist models are supplied. See [asset sources and budgets](assets/vehicles/README.md). Android Compatibility rendering is the baseline. A signed Android debug APK can be exported from the project; physical-device performance still needs testing.

The experimental regional OSM-road importer and bounded chunk renderer are documented in [world data](world/README.md). Use **Explore map** in the garage to switch among the real Dhaka, Padma Bridge corridor and Chattogram hills free-drive previews. Back to rental restores the saved Dhaka shift on a graphical build. The new garage icon remains accessible during a rental; boarding and dropping off occur automatically when stopped near the marked rider. Gear, pedals, steering, horn and camera use original icons. Settings can hide optional HUD information or mute audio. Real elevation, mapped river cells, estimated bridge decks and nearby left-hand traffic are included. The national Geofabrik PBF has been indexed into [272 candidate grid cells](world/data/bangladesh/README.md); continuous nationwide driving is not implemented. See the [vehicle model sources and budgets](assets/vehicles/README.md).

See [architecture](docs/ARCHITECTURE.md) and [visual design](docs/DESIGN_SYSTEM.md).

Device test checklist: [TESTING.md](docs/TESTING.md).

Developers: read [AGENTS.md](AGENTS.md) before making changes.

## 0.5 development milestone

CNG, bus and truck retained. Driving now uses speed-sensitive wheelbase steering, braking interlock and visual slope response. The regional scene uses photo-based CC0 road/pavement materials, raised curbs and shared daylight; the compact north-up minimap displays loaded real roads and the next stop. All geometry remains bounded and the UI can hide nonessential overlays. These are incremental mobile visuals, not a fully surveyed or photorealistic Bangladesh.

## Android packaging
The Android preset uses the proposed package ID `com.evrinox.ostad` and includes the bundled real-map JSON plus imported vehicle models/textures. Run `bash tools/check_export.sh` to export a resource pack and boot it headlessly in a separate directory. This verifies packaging and all three region assets, but is not a device-performance benchmark.

### Install on an Android phone

Transfer a signed debug APK to your phone, open it, and allow installation from that file manager if Android prompts. Or enable USB debugging and run adb install -r build/ostad-debug.apk. Requires Android 7.0 (API 24) or newer on a compatible ARMv7 or ARM64 device. The 0.2.0 debug APK has been exported and its signature, ZIP structure, manifest and packaged map files verified; it has not been installed on a physical phone in this environment. If a previous OSTAD test build was signed with another key, uninstall it before installing (this erases its local data). Balanced is the current default; switch to Low if frame times are uncomfortable. The 0.4 fleet contains only the supplied vehicle art.

### Build on Linux

Install Godot 4.8, matching export templates, Android SDK and compatible JDK. In Godot 4.8, use Project > Setup Android Build or configure the SDK/JDK paths in Editor Settings. Use a local debug keystore. Then run:

```sh
bash tools/build_android.sh
```

This is a development APK, not a Play Store production release. Model attribution is available through Settings > Model credits.

Do not commit signing credentials. Before distributing the game, fulfill ODbL attribution and derived-database availability requirements; see the data provenance in `world/data/dhaka_university/README.md`.
