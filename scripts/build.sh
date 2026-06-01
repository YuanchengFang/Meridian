#!/usr/bin/env bash
# Build Meridian for an iPhone simulator.
set -euo pipefail
cd "$(dirname "$0")/.."

SCHEME="${SCHEME:-Meridian}"
DESTINATION="${DESTINATION:-platform=iOS Simulator,name=iPhone 17 Pro}"

[ -d Meridian.xcodeproj ] || xcodegen generate

set -o pipefail
xcodebuild \
  -project Meridian.xcodeproj \
  -scheme "$SCHEME" \
  -destination "$DESTINATION" \
  -configuration Debug \
  CODE_SIGNING_ALLOWED=NO \
  build | (command -v xcbeautify >/dev/null 2>&1 && xcbeautify || cat)
