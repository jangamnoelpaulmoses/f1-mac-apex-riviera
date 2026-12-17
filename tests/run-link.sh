#!/bin/bash
# Runs in a throwaway directory, with neither an app window nor saved settings.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/riviera-link.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
cp assets/pack/c2-track.bin assets/pack/c2-profile.bin assets/pack/c3-{track,profile,verge}.bin "$work/"
# Exercise the shipping host/join paths and private packet codec. Constrain the
# test listener to 127.0.0.1 and fail before compiling if the call site changed.
sed 's/let server=try NWListener(using:params,on:Self.port)/let server=try Self.loopbackListener(params)/' \
    native/RaceLink.swift > "$work/main.swift"
grep -Fq 'let server=try Self.loopbackListener(params)' "$work/main.swift"
if grep -Fq 'NWListener(' "$work/main.swift"; then
    echo "Refusing to test with an unrestricted listener" >&2
    exit 1
fi
cat tests/Link.swift >> "$work/main.swift"
swiftc -swift-version 5 -O -warnings-as-errors -target "$(uname -m)-apple-macosx14.0" \
    native/Grid.swift native/Track.swift native/Race.swift native/Session.swift "$work/main.swift" -o "$work/check"
"$work/check"
"$work/check" --direct
"$work/check" --wrong-key
