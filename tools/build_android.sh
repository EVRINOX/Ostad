#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
godot --headless --editor --path . --import --quit
godot --headless --path . --export-debug Android build/ostad-debug.apk
test -s build/ostad-debug.apk
echo "Debug APK: build/ostad-debug.apk"
