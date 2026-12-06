#!/bin/bash
# Updates ../homebrew-tap/Casks/noda.rb with the latest built DMG version & sha256.
# Usage:
#   VERSION=0.1.0 TAP=../homebrew-tap ./scripts/update-tap.sh
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"
TAP="${TAP:-../homebrew-tap}"
DMG="dist/Noda-$VERSION-arm64.dmg"
CASK="$TAP/Casks/noda.rb"

[ -f "$DMG" ] || { echo "Missing $DMG; run ./scripts/build-dmg.sh first" >&2; exit 1; }
[ -f "$CASK" ] || { echo "Missing $CASK (set TAP=…)" >&2; exit 1; }

SHA="$(shasum -a 256 "$DMG" | cut -d' ' -f1)"

sed -i '' -E \
  -e "s/^  version \".*\"/  version \"$VERSION\"/" \
  -e "s/^  sha256 \".*\"/  sha256 \"$SHA\"/" \
  "$CASK"

echo "Updated $CASK to v$VERSION"
echo "  sha256: $SHA"
