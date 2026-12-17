#!/bin/bash
# Offline source agreement, 3D geometry, trackside clearance and contact checks.
set -euo pipefail
cd "$(dirname "$0")/.."
node tools/monza.cjs
work="$(mktemp -d "${TMPDIR:-/tmp}/riviera-monza.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
cp assets/pack/c3-{track,profile,verge,vertices,indices}.bin assets/pack/c3-scene.json "$work/"
cp tests/Monza.swift "$work/main.swift"
swiftc -swift-version 5 -O -warnings-as-errors -target "$(uname -m)-apple-macosx14.0" \
    native/Track.swift "$work/main.swift" -o "$work/check"
"$work/check"
