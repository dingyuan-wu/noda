#!/bin/bash
# Packages dist/Noda.app into a clean drag-to-Applications DMG for GitHub Release.
# Optional Apple Notarization + Stapling:
#   NOTARIZE=1 NOTARY_PROFILE=<profile> VERSION=0.1.0 ./scripts/build-dmg.sh
# or with App Store Connect API Key:
#   NOTARIZE=1 ASC_KEY_PATH=~/.appstoreconnect/private_keys/AuthKey_XXXX.p8 \
#     ASC_KEY_ID=XXXX ASC_ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx \
#     VERSION=0.1.0 ./scripts/build-dmg.sh
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"

./scripts/build-app.sh

notarize_artifact() {
  local target="$1"
  local auth=()
  if [ -n "${NOTARY_PROFILE:-}" ]; then
    auth=(--keychain-profile "$NOTARY_PROFILE")
  else
    auth=(
      --key "${ASC_KEY_PATH:?Set NOTARY_PROFILE or ASC_KEY_PATH}"
      --key-id "${ASC_KEY_ID:?Set ASC_KEY_ID}"
      --issuer "${ASC_ISSUER_ID:?Set ASC_ISSUER_ID}"
    )
  fi
  echo "Submitting $target for Apple notarization..."
  local out
  out="$(xcrun notarytool submit "$target" "${auth[@]}" --wait 2>&1)" || {
    echo "$out" >&2
    exit 1
  }
  echo "$out"
  if ! echo "$out" | grep -q "status: Accepted"; then
    local sub_id
    sub_id="$(echo "$out" | awk '/id:/{print $2; exit}')"
    if [ -n "$sub_id" ]; then
      xcrun notarytool log "$sub_id" "${auth[@]}" >&2 || true
    fi
    exit 1
  fi
}

APP="$PWD/dist/Noda.app"
if [ "${NOTARIZE:-0}" = "1" ]; then
  APP_ZIP="$PWD/dist/Noda-$VERSION-notarize.zip"
  rm -f "$APP_ZIP"
  ditto -c -k --keepParent "$APP" "$APP_ZIP"
  notarize_artifact "$APP_ZIP"
  rm -f "$APP_ZIP"
  xcrun stapler staple "$APP"
  echo "Stapled notarization ticket onto $APP"
fi

STAGE="$PWD/dist/dmg-stage"
DMG="$PWD/dist/Noda-$VERSION-arm64.dmg"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/Noda.app"
ln -s /Applications "$STAGE/Applications"

hdiutil create -volname "诺达画板 $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"

# Sign the DMG container itself with Developer ID when available
if [ -z "${SIGN_IDENTITY:-}" ]; then
  DETECTED_ID="$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 'Developer ID Application:' | sed -E 's/.*"([^"]+)".*/\1/' || true)"
  SIGN_IDENTITY="${DETECTED_ID:--}"
fi
if [ "$SIGN_IDENTITY" != "-" ]; then
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
  echo "Signed $DMG with Developer ID"
fi

if [ "${NOTARIZE:-0}" = "1" ]; then
  notarize_artifact "$DMG"
  xcrun stapler staple "$DMG"
  xcrun stapler validate "$DMG"
  echo "Notarized and stapled $DMG"
fi

SHA="$(shasum -a 256 "$DMG" | awk '{print $1}')"
echo "Created $DMG"
echo "SHA-256: $SHA"
