#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
export KEYMAN_APP_SUPPORT="$PWD/.build/keyman-tests"
unset KEYMAN_UI_FIXTURES KEYMAN_UI_AUTORUN
BUILD_OPTIONS=()
if ! xcode-select -p 2>/dev/null | grep -q "Xcode.app"; then
  export SDKROOT="${SDKROOT:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
  BUILD_OPTIONS=(--build-system native)
fi
swift build "${BUILD_OPTIONS[@]}" --product KeyManTests -c debug 2>&1
./.build/debug/KeyManTests
