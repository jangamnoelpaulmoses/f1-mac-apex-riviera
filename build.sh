#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

# Sign a fresh bundle off the cloud-backed project volume. File Provider can add
# Finder metadata while the compiler is running, which invalidates signing.
stage="$(mktemp -d "${TMPDIR:-/tmp}/apex-build.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
name="APEX Riviera.app"
app="$stage/$name"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -RX assets/Photography "$app/Contents/Resources/"
cp -X native/Info.plist "$app/Contents/"
cp -X assets/pack/* assets/*.ttf assets/OFL-Barlow.txt assets/Apex.icns assets/Motor.pcm assets/CC0-Motor.txt assets/MIT-Monza.txt assets/Surfaces.txt "$app/Contents/Resources/"
cat tools/car/dashboard.metal tools/venue.metal native/Riviera.metal > "$app/Contents/Resources/Riviera.metal"
mkdir -p "$stage/src"
cp -X native/*.swift "$stage/src/"
swiftc -swift-version 5 -O -whole-module-optimization -target arm64-apple-macos14.0 "$stage"/src/*.swift -o "$app/Contents/MacOS/Apex"
codesign --force --sign - "$app"
codesign --verify --strict "$app"

# Use fresh files when updating so an existing game keeps its mapped executable.
mkdir -p "$name"
rsync -a --checksum --delete "$app/Contents/" "$name/Contents/"
codesign --verify --verbose=2 "$name"
