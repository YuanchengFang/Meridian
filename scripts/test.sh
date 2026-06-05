#!/usr/bin/env bash
# Run Meridian's test suites.
#   • Pure-logic packages run on the host toolchain — fast, no simulator.
#   • MeridianServices also runs on host (macOS 14+ for SwiftData).
set -euo pipefail
cd "$(dirname "$0")/.."

HOST_PACKAGES=("MeridianModels" "MeridianEngine" "MeridianMarketData" "MeridianServices")
TOTAL=0
for pkg in "${HOST_PACKAGES[@]}"; do
  echo "==> Testing $pkg (host)"
  ( cd "Packages/$pkg" && swift test )
done

echo ""
echo "==> All test suites passed"
