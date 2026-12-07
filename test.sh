#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
export KEYMAN_APP_SUPPORT="$PWD/.build/keyman-tests"
unset KEYMAN_UI_FIXTURES KEYMAN_UI_AUTORUN
swift build --product KeyManTests -c debug 2>&1
./.build/debug/KeyManTests
