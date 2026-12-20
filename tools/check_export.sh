#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
project="$PWD"
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
godot --headless --path . --export-pack Android "$temp/ostad.pck"
# Use a clean working directory, so the test cannot accidentally read source assets.
cd "$temp"
timeout 30 godot --headless --main-pack "$temp/ostad.pck" --script "$project/tests/export_pack_test.gd"
