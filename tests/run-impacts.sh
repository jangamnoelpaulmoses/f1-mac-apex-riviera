#!/bin/bash
# No graphics, application preferences, controllers or sound device.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/riviera-contacts.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
cp assets/pack/{track,profile,c3-track,c3-profile,c3-verge}.bin "$work/"
cp tests/Impacts.swift "$work/main.swift"
swiftc -swift-version 5 -O -warnings-as-errors -target "$(uname -m)-apple-macosx14.0" \
    native/Grid.swift native/Track.swift native/Race.swift native/Session.swift "$work/main.swift" -o "$work/check"
"$work/check"
