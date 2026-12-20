#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
rm -f build/ostad-debug.apk build/ostad-debug.apk.idsig
godot --headless --editor --path . --import --quit
godot --headless --path . --export-debug Android build/ostad-debug.apk
test -s build/ostad-debug.apk
echo "Development APK: build/ostad-debug.apk"
