#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
swift build --product KeyManTests -c debug 2>&1
./.build/debug/KeyManTests
