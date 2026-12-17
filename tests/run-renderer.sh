#!/bin/bash
# Offline Metal lap benchmark. Usage: tests/run-renderer.sh [width height [circuit]]
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .test
work="$(mktemp -d .test/renderer.XXXXXX)"
trap 'rm -rf "$work"' EXIT
cp assets/pack/* "$work/"
cat tools/car/dashboard.metal tools/venue.metal native/Riviera.metal > "$work/Riviera.metal"
cp tests/RendererSmoke.swift "$work/main.swift"
swiftc -swift-version 5 -O -target "$(uname -m)-apple-macosx14.0" \
    native/Grid.swift native/Renderer.swift native/Race.swift native/Track.swift "$work/main.swift" -o "$work/smoke"
"$work/smoke" "$@"
