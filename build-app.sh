#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"
swift build -c release
APP="$ROOT/NotchGoblin.app"
BIN="$ROOT/.build/release/NotchGoblin"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/NotchGoblin"
cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"
RESOURCE_BUNDLE="$ROOT/.build/release/NotchGoblin_NotchGoblin.bundle"
if [[ ! -d "$RESOURCE_BUNDLE" ]]; then
  echo "Missing SwiftPM resource bundle: $RESOURCE_BUNDLE" >&2
  exit 1
fi
rm -rf "$APP/Contents/Resources/NotchGoblin_NotchGoblin.bundle"
cp -R "$RESOURCE_BUNDLE" "$APP/Contents/Resources/NotchGoblin_NotchGoblin.bundle"
/usr/bin/codesign --force --deep --sign - "$APP"
if [[ "${1:-}" == "--run" ]]; then
  open "$APP"
fi
printf 'Built %s\n' "$APP"
