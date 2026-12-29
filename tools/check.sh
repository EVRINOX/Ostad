#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
godot --headless --editor --path . --import --quit
godot --headless --path . --script res://tests/smoke.gd
godot --headless --fixed-fps 60 --path . --script res://tests/driving_physics_test.gd
godot --headless --path . --script res://tests/ledger_test.gd
godot --headless --fixed-fps 60 --path . --script res://tests/issues_test.gd
python3 -m unittest discover -s tests -p 'test_*.py'
# The fixture directory is a disposable test-only output; preserve developer data.
fixture_dir="$(mktemp -d)"
trap 'rm -rf "$fixture_dir"' EXIT
python3 tools/import_osm.py tests/fixtures/synthetic.osm "$fixture_dir" --lat 23.7 --lon 90.4 --synthetic
godot --headless --path . --script res://tests/world_test.gd -- "$fixture_dir"
godot --headless --path . --script res://tests/map_preview_test.gd -- "$fixture_dir"
godot --headless --path . --script res://tests/real_region_test.gd
godot --headless --path . --script res://tests/inventory_test.gd
godot --headless --path . --script res://tests/real_job_test.gd
godot --headless --fixed-fps 60 --path . --script res://tests/playable_trip_test.gd
godot --headless --path . --script res://tests/touch_controls_test.gd
godot --headless --path . --script res://tests/minimap_test.gd
godot --headless --path . --script res://tests/local_environment_test.gd
godot --headless --path . --script res://tests/local_environment_placement_test.gd
godot --headless --path . --script res://tests/premium_environment_test.gd
godot --headless --path . --script res://tests/arterial_vegetation_test.gd
godot --headless --path . --script res://tests/dhaka_corridor_test.gd
godot --headless --path . --script res://tests/bus_visual_detail_test.gd
godot --headless --path . --script res://tests/traffic_wheel_finish_test.gd
godot --headless --fixed-fps 60 --path . --script res://tests/v8_features_test.gd
godot --headless --path . --script res://tests/dhaka_real_corridor_test.gd
godot --headless --path . --script res://tests/render_budget_test.gd
godot --headless --path . --script res://tests/terrain_bridge_test.gd
godot --headless --path . --script res://tests/traffic_test.gd
timeout 30 godot --headless --fixed-fps 60 --path . --script res://tests/queue_test.gd
timeout 30 godot --headless --fixed-fps 60 --path . --script res://tests/mobile_budget_test.gd
godot --headless --path . --script res://tests/street_life_test.gd
godot --headless --fixed-fps 60 --path . --script res://tests/city_test.gd
timeout 150 godot --headless --fixed-fps 60 --path . --script res://tests/city_controls_test.gd
godot --headless --fixed-fps 60 --path . --script res://tests/street_layout_test.gd
godot --headless --fixed-fps 60 --path . --script res://tests/shift_flow_test.gd
godot --headless --fixed-fps 60 --path . --script res://tests/street_motion_test.gd
godot --headless --path . --script res://tests/flyover_ramp_clearance_test.gd
godot --headless --fixed-fps 60 --path . --script res://tests/flyover_ramp_drive_test.gd
timeout 400 godot --headless --fixed-fps 60 --path . --script res://tests/flyover_test.gd
timeout 300 godot --headless --fixed-fps 60 --path . --script res://tests/vehicle_motion_test.gd
timeout 400 godot --headless --fixed-fps 60 --path . --script res://tests/hailing_test.gd
timeout 300 godot --headless --fixed-fps 60 --path . --script res://tests/vehicle_look_test.gd
timeout 400 godot --headless --fixed-fps 60 --path . --script res://tests/horn_test.gd
timeout 400 godot --headless --fixed-fps 60 --path . --script res://tests/junction_test.gd
timeout 300 godot --headless --fixed-fps 60 --path . --script res://tests/kerb_test.gd
timeout 300 godot --headless --fixed-fps 60 --path . --script res://tests/performance_test.gd
bash tools/check_export.sh

