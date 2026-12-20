# OSTAD (ওস্তাদ)

Android-first Bangladesh driving and transport-business simulator built with **Godot 4 and GDScript**.

## Play the prototype
Open `project.godot` in Godot 4.8 and press F5. On desktop, use WASD or arrow keys; on a touchscreen use the four on-screen controls. The starter CNG can accelerate, steer and brake on a bounded test street.

Run checks:
```sh
godot --headless --editor --path . --import --quit
godot --headless --path . --script res://tests/smoke.gd
```

The street and CNG are original, procedural placeholder assets, not actual Bangladesh GIS or final realistic models. Android Compatibility rendering is the baseline. No APK/device performance has been validated yet.

See [architecture](docs/ARCHITECTURE.md) and [visual design](docs/DESIGN_SYSTEM.md).
