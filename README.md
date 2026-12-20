# OSTAD (ওস্তাদ)

Android-first Bangladesh driving and transport-business simulator built with **Godot 4 and GDScript**.

## Play the prototype
Open `project.godot` in Godot 4.8 and press F5. On desktop use WASD or arrow keys (R to reverse); on a touchscreen use the five on-screen controls. Select CNG, Laguna, Pickup, Bus or Electric Sedan at the garage, rent it, perform pickup/drop-off jobs and repeat until the selected vehicle's daily rent is covered. Return to the garage to settle. Rental rates are Tk 800–1,000/day and prototype fares vary by vehicle (virtual game money). Recharge at the garage; full range is 100 km. Rewarded ads are not connected.

Run all checks with `bash tools/check.sh`, or the core checks individually:
```sh
godot --headless --editor --path . --import --quit
godot --headless --path . --script res://tests/smoke.gd
godot --headless --path . --script res://tests/ledger_test.gd
```

The rental game now starts in the **real Dhaka University / Nilkhet** pilot map; the separate synthetic test street is retained for development. The garage and job stops are fictional gameplay placements on a real mapped road. The five original Blender models are the initial visual pass, not final photorealistic vehicles. Android Compatibility rendering is the baseline. No APK/device performance has been validated yet.

The experimental regional OSM-road importer and bounded chunk renderer are documented in [world data](world/README.md). The independent road preview also opens the real Dhaka University / Nilkhet pilot region by default. The country-wide map is not yet available. See the [vehicle model sources and budgets](assets/vehicles/README.md).

See [architecture](docs/ARCHITECTURE.md) and [visual design](docs/DESIGN_SYSTEM.md).

Developers: read [AGENTS.md](AGENTS.md) before making changes.

## Android packaging
The Android preset uses the proposed package ID `com.evrinox.ostad` and includes the bundled real-map JSON plus imported vehicle models/textures. Run `bash tools/check_export.sh` to export a resource pack and boot it headlessly in a separate directory. This verifies packaging, **not** a signed APK or Android device performance.

Install matching Godot export templates, Android SDK and a compatible JDK, configure Godot's Android SDK/JDK paths and create a local debug keystore. Then use Project > Export > Android, or:

```sh
mkdir -p build
godot --headless --path . --export-debug Android build/ostad-debug.apk
```

Do not commit signing credentials. Before distributing the game, fulfill ODbL attribution and derived-database availability requirements; see the data provenance in `world/data/dhaka_university/README.md`.
