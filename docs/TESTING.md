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
