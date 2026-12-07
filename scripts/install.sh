#!/bin/bash
# Builds a Release copy of Phishing Detector and installs it in /Applications.
#
# Usage: scripts/install.sh
#
# A copy that stays put keeps its signature, so macOS remembers the permissions
# until you install a new version. Debug builds from Xcode are a separate story:
# don't run both at once, since they share a bundle ID.
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="PhishingDetector.app"
DERIVED="build/install"
DEST="/Applications/$APP_NAME"

echo "==> Generating the Xcode project"
xcodegen generate --quiet

echo "==> Building Release"
xcodebuild -project PhishingDetector.xcodeproj -scheme PhishingDetector \
    -configuration Release -derivedDataPath "$DERIVED" -quiet build

BUILT="$DERIVED/Build/Products/Release/$APP_NAME"
codesign --verify --deep --strict "$BUILT"

if pgrep -x PhishingDetector >/dev/null; then
    echo "==> Quitting the running copy"
    pkill -x PhishingDetector || true
    sleep 1
fi

echo "==> Installing to $DEST"
rm -rf "$DEST"
ditto "$BUILT" "$DEST"

echo "Done. Open it with: open \"$DEST\""
echo "A new version asks for the permissions again. If they look stuck, run:"
echo "  tccutil reset All dev.luigischmitt.PhishingDetector"
