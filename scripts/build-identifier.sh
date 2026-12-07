#!/usr/bin/env bash
# Build-identifier scheme for the Tauri app, ported from the Swift build.sh:
#   BUILD_ID = <configuration>-<source-content-hash>-<utc-timestamp>
# The identifier is stamped into:
#   - the project record file  build/BuildIdentifier
#   - the Tauri bundle         src-tauri/BuildIdentifier (bundled as a resource
#                             via tauri.conf.json, embedded via build.rs)
# Usage: scripts/build-identifier.sh [--configuration release|debug]
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CONFIGURATION="${KEYMAN_BUILD_CONFIGURATION:-release}"
if [[ "${1:-}" == "--configuration" ]]; then
  CONFIGURATION="$2"
elif [[ "${1:-}" != "" && "${1:0:2}" != "--" ]]; then
  CONFIGURATION="$1"
fi

source_files() {
  # Content identity covers the whole maintained app surface: Rust engine,
  # Tauri backend, Svelte frontend, packaging config. Swift sources are
  # excluded here; the Swift app keeps its own build.sh scheme.
  find "$ROOT_DIR/crates" "$ROOT_DIR/src-tauri" \
       \( -name '*.rs' -o -name 'Cargo.toml' -o -name 'tauri.conf.json' \) \
       -not -path '*/target/*' -type f | sort
  find "$ROOT_DIR/src" "$ROOT_DIR/public" -type f 2>/dev/null | sort
  echo "$ROOT_DIR/package.json"
  echo "$ROOT_DIR/vite.config.ts"
  echo "$ROOT_DIR/tsconfig.json"
}

SOURCE_ID="$(source_files | xargs shasum -a 256 | shasum -a 256 | cut -c 1-12)"
BUILD_ID="$CONFIGURATION-$SOURCE_ID-$(date -u +%Y%m%dT%H%M%SZ)"

mkdir -p "$ROOT_DIR/build"
printf '%s\n' "$BUILD_ID" > "$ROOT_DIR/build/BuildIdentifier"
printf '%s\n' "$BUILD_ID" > "$ROOT_DIR/src-tauri/BuildIdentifier"
echo "$BUILD_ID"
