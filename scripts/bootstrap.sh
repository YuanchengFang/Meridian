#!/usr/bin/env bash
# Bootstrap the Meridian project: install tooling (if needed) and generate the Xcode project.
set -euo pipefail
cd "$(dirname "$0")/.."

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "==> Installing XcodeGen via Homebrew"
  brew install xcodegen
fi
if ! command -v swiftformat >/dev/null 2>&1; then
  echo "==> Installing SwiftFormat via Homebrew"
  brew install swiftformat
fi

echo "==> Generating Meridian.xcodeproj from project.yml"
xcodegen generate

echo "==> Done. Open Meridian.xcodeproj or run scripts/build.sh"
