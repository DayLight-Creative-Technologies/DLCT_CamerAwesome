#!/usr/bin/env bash
# DLCT: build and run the LocationFixPolicy and LocationISO6709 native test as Mac Catalyst (runs on the Mac, no Simulator or device).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
src="$here/../Sources/camerawesome"
out="$(mktemp -d)"
xcrun --sdk macosx clang -fobjc-arc -target "$(uname -m)-apple-ios17.0-macabi" \
  -isysroot "$(xcrun --sdk macosx --show-sdk-path)" \
  -iframework "$(xcrun --sdk macosx --show-sdk-path)/System/iOSSupport/System/Library/Frameworks" \
  -I "$src/include" \
  "$src/Utils/Location/LocationFixPolicy.m" "$src/Utils/Location/LocationISO6709.m" "$here/LocationFixPolicyTests.m" \
  -framework Foundation -framework CoreLocation \
  -o "$out/location_fix_policy_tests"
"$out/location_fix_policy_tests"
