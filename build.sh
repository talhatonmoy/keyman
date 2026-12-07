#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIGURATION="${KEYMAN_BUILD_CONFIGURATION:-release}"

# CLT-only machines cannot compile SwiftUI's macro-based @State (SDK 27+ needs
# the SwiftUIMacros plugin, which ships only with full Xcode). Pin the last
# property-wrapper SDK when no Xcode is installed.
BUILD_OPTIONS=()
if ! xcode-select -p 2>/dev/null | grep -q "Xcode.app"; then
  export SDKROOT="${SDKROOT:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
  BUILD_OPTIONS=(--build-system native)
fi
APP_DIR="${KEYMAN_APP_DIR:-$ROOT_DIR/build/KeyMan.app}"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
SOURCE_ID="$(shasum -a 256 "$ROOT_DIR/Package.swift" "$ROOT_DIR"/Sources/KeyMan/*.swift "$ROOT_DIR"/Sources/KeyManCore/*.swift "$ROOT_DIR/Resources/Info.plist" | shasum -a 256 | cut -c 1-12)"
BUILD_ID="$CONFIGURATION-$SOURCE_ID-$(date -u +%Y%m%dT%H%M%SZ)"
printf '%s\n' "$BUILD_ID" > "$ROOT_DIR/build/BuildIdentifier"
printf '%s\n' "$BUILD_ID" > "$RESOURCES_DIR/BuildIdentifier"
if ! plutil -replace KeyManBuildID -string "$BUILD_ID" "$CONTENTS_DIR/Info.plist" 2>/dev/null; then
    plutil -insert KeyManBuildID -string "$BUILD_ID" "$CONTENTS_DIR/Info.plist"
fi

swift build "${BUILD_OPTIONS[@]}" -c "$CONFIGURATION" --product KeyManApp

cp "$ROOT_DIR/.build/$CONFIGURATION/KeyManApp" "$MACOS_DIR/KeyMan"
chmod +x "$MACOS_DIR/KeyMan"
echo "$APP_DIR"
