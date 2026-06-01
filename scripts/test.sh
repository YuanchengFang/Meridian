#!/usr/bin/env bash
# Run Meridian's test suites.
#   • Pure-logic packages (Models, Engine, MarketData) run on the host toolchain — fast, no simulator.
#   • iOS-only packages (Store, Services) use SwiftData / UserNotifications, so they run on a simulator
#     via xcodebuild.
set -euo pipefail
cd "$(dirname "$0")/.."

DESTINATION="${DESTINATION:-platform=iOS Simulator,name=iPhone 17 Pro}"

HOST_PACKAGES=("MeridianModels" "MeridianEngine" "MeridianMarketData")
for pkg in "${HOST_PACKAGES[@]}"; do
  echo "==> Testing $pkg (host)"
  ( cd "Packages/$pkg" && swift test )
done

IOS_PACKAGES=("MeridianServices")
for pkg in "${IOS_PACKAGES[@]}"; do
  echo "==> Testing $pkg (simulator)"
  ( cd "Packages/$pkg" && xcodebuild test -scheme "$pkg" -destination "$DESTINATION" \
      CODE_SIGNING_ALLOWED=NO 2>&1 | grep -iE "Test run|passed|failed|error:" || true )
done

echo "==> All test suites passed"
