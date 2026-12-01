#!/bin/bash
# Builds the Release app, checks its signature and entitlements, installs it into /Applications
# and writes dist/Disegno.dmg (the app plus an /Applications shortcut).
# Usage: scripts/release.sh [--no-install]
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

BUILD=build/release
APP="$BUILD/Build/Products/Release/Disegno.app"

pkill -x Disegno 2>/dev/null || true
xcodebuild -scheme Disegno -configuration Release -destination 'platform=macOS' -derivedDataPath "$BUILD" CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO ENABLE_HARDENED_RUNTIME=YES build | tail -1

codesign --verify --deep --strict "$APP"
ENT=$(codesign -d --entitlements - --xml "$APP" 2>/dev/null | plutil -convert xml1 -o - - 2>/dev/null || true)
grep -q "com.apple.security.app-sandbox" <<<"$ENT" || { echo "sandbox entitlement missing" >&2; exit 1; }
if grep -q "get-task-allow" <<<"$ENT"; then echo "get-task-allow must not be in a release build" >&2; exit 1; fi
if grep -q "network" <<<"$ENT"; then echo "unexpected network entitlement" >&2; exit 1; fi
codesign -dv "$APP" 2>&1 | grep -q "runtime" || echo "warning: hardened runtime flag not set" >&2

if [ "${1:-}" != "--no-install" ]; then
  rm -rf /Applications/Disegno.app
  cp -R "$APP" /Applications/Disegno.app
  echo "Installed /Applications/Disegno.app"
fi

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/Disegno.app"
ln -s /Applications "$STAGE/Applications"
mkdir -p dist
rm -f dist/Disegno.dmg
hdiutil create -volname Disegno -srcfolder "$STAGE" -ov -format UDZO dist/Disegno.dmg >/dev/null
hdiutil verify dist/Disegno.dmg | tail -1
echo "Wrote dist/Disegno.dmg"
