#!/bin/bash
# Packages dist/Noda.app into a clean drag-to-Applications DMG for GitHub Release.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"

./scripts/build-app.sh

STAGE="$PWD/dist/dmg-stage"
DMG="$PWD/dist/Noda-$VERSION-arm64.dmg"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$PWD/dist/Noda.app" "$STAGE/诺达画板.app"
ln -s /Applications "$STAGE/Applications"

hdiutil create -volname "诺达画板 $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"
echo "Created $DMG"
