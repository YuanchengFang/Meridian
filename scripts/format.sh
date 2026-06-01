#!/usr/bin/env bash
# Format all Swift sources with SwiftFormat using the repo .swiftformat config.
set -euo pipefail
cd "$(dirname "$0")/.."
swiftformat .
