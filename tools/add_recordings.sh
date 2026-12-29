#!/usr/bin/env bash
# Replace the synthetic street calls with real recordings. Needs ffmpeg.
# Usage: bash tools/add_recordings.sh FOLDER
# Name each recording after the clip it replaces (auto_m1.m4a, rickshaw_f1.wav, ...).
set -euo pipefail
out="$(cd "$(dirname "$0")/.." && pwd)/assets/audio/calls"
for file in "$1"/*; do
  name="$(basename "${file%.*}")"
  if [ ! -f "$out/$name.ogg" ]; then echo "skipped $file: no clip called $name"; continue; fi
  ffmpeg -loglevel error -y -i "$file" -vn -ac 1 -ar 22050 -af "silenceremove=start_periods=1:start_threshold=-45dB,loudnorm" -c:a libvorbis "$out/$name.ogg"
  echo "replaced $name"
done
