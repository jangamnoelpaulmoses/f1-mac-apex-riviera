#!/bin/bash
# Offline simulation and audio checks. No window or audio device is opened.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/riviera-race.XXXXXX")"
trap 'rm -rf "$work"' EXIT
cp assets/pack/track.bin assets/pack/profile.bin "$work/"
# Keep the private source-node mixer private in the shipping app.
cat native/Sound.swift tests/Synth.swift > "$work/TestSound.swift"
cp tests/RaceSmoke.swift "$work/main.swift"
swiftc -swift-version 5 -O -warnings-as-errors -target "$(uname -m)-apple-macosx14.0" \
  native/Grid.swift native/Track.swift native/Race.swift "$work/TestSound.swift" "$work/main.swift" -o "$work/smoke"
"$work/smoke"
