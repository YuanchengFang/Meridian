#!/usr/bin/env bash
# Lint all Swift source for formatting issues. Exits non-zero if any file needs formatting.
set -euo pipefail
cd "$(dirname "$0")/.."

swiftformat --lint . --exclude ".build,build"
echo "✓ All files formatted correctly."
