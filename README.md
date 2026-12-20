# OSTAD (ওস্তাদ)

Android-first Bangladesh driving and transport-business simulator built with **Godot 4 and GDScript**.

## Play the prototype
Open `project.godot` in Godot 4.8 and press F5. On desktop, use WASD or arrow keys; on a touchscreen use the four on-screen controls. Rent the starter CNG at the garage, drive to a marked pickup, stop and accept the passenger, deliver to the marked drop-off, and repeat until the Tk 1,000 daily rental is covered. Return to the garage to settle. Each completed demo fare is Tk 300 (game money). Recharge at the garage; full range is 100 km. Rewarded ads are not connected.

Run all checks with `bash tools/check.sh`, or the core checks individually:
```sh
godot --headless --editor --path . --import --quit
godot --headless --path . --script res://tests/smoke.gd
godot --headless --path . --script res://tests/ledger_test.gd
```

The street and CNG are original, procedural placeholder assets, not actual Bangladesh GIS or final realistic models. Android Compatibility rendering is the baseline. No APK/device performance has been validated yet.

The experimental regional OSM-road importer and bounded chunk renderer are documented in [world data](world/README.md). A separate drivable road preview reuses the CNG controller; the rental scene remains separate.

See [architecture](docs/ARCHITECTURE.md) and [visual design](docs/DESIGN_SYSTEM.md).

Developers: read [AGENTS.md](AGENTS.md) before making changes.
