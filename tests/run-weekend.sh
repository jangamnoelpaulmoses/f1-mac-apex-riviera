#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
node tools/entries.cjs --check
work="$(mktemp -d "${TMPDIR:-/tmp}/riviera-weekend.XXXXXX")"
trap 'rm -rf "$work"' EXIT
cp assets/pack/* assets/*.ttf assets/Motor.pcm "$work/"
cat tools/car/dashboard.metal tools/venue.metal native/Riviera.metal > "$work/Riviera.metal"
cp -RX assets/Photography "$work/"
cp native/*.swift "$work/"
sed '/^final class Delegate/,$d' native/main.swift > "$work/main.swift"
cat tests/Weekend.swift >> "$work/main.swift"
swiftc -swift-version 5 -O "$work"/*.swift -o "$work/weekend"
"$work/weekend" --bench --drive
