#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Gate is intentionally closed until both the player fleet and traffic art are approved.
if [[ "${OSTAD_ALLOW_PLACEHOLDER_VEHICLES:-}" != "1" ]]; then
    echo "Android release blocked: licensed human-authored fleet and traffic assets are not yet installed." >&2
    echo "For an explicitly approved INTERNAL gameplay test only, set OSTAD_ALLOW_PLACEHOLDER_VEHICLES=1." >&2
    exit 1
fi
mkdir -p build
godot --headless --editor --path . --import --quit
godot --headless --path . --export-debug Android build/ostad-debug.apk
test -s build/ostad-debug.apk
echo "Debug APK: build/ostad-debug.apk"
