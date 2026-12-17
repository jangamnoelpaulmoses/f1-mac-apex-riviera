#!/bin/bash
# No rendering, networking, audio, user defaults, or existing race records.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/riviera-sessions.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
cp assets/pack/*track.bin assets/pack/*profile.bin assets/pack/c3-verge.bin "$work/"
cp tests/Sessions.swift "$work/main.swift"
swiftc -swift-version 5 -O -warnings-as-errors -target "$(uname -m)-apple-macosx14.0" \
    native/Grid.swift native/Track.swift native/Race.swift native/Session.swift "$work/main.swift" -o "$work/check"
"$work/check"
