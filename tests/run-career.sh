#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/riviera-career.XXXXXX")"
trap 'rm -rf "$work"' EXIT
swiftc -swift-version 5 -warnings-as-errors -target "$(uname -m)-apple-macosx14.0" \
  native/Grid.swift native/Career.swift tests/CareerSmoke.swift -o "$work/check"
"$work/check"
