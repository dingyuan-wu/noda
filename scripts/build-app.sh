#!/bin/bash
# Builds dist/Noda.app (Apple Silicon, macOS 26+)
# Signing: auto-detects Developer ID Application certificate when available, falls back to ad-hoc (-).
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"

mkdir -p Resources
if [ ! -f Resources/AppIcon.icns ]; then
  swift scripts/make-icon.swift Resources/AppIcon.iconset
  iconutil -c icns Resources/AppIcon.iconset -o Resources/AppIcon.icns
  rm -rf Resources/AppIcon.iconset
fi

swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)/Noda"
APP="$PWD/dist/Noda.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/zh-Hans.lproj" "$APP/Contents/Resources/en.lproj"
cp "$BIN" "$APP/Contents/MacOS/Noda"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Resources/zh-Hans.lproj/InfoPlist.strings" <<'STRINGS'
"CFBundleName" = "诺达画板";
"CFBundleDisplayName" = "诺达画板";
STRINGS

cat > "$APP/Contents/Resources/en.lproj/InfoPlist.strings" <<'STRINGS'
"CFBundleName" = "Noda";
"CFBundleDisplayName" = "Noda";
STRINGS

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Noda</string>
<key>CFBundleIdentifier</key><string>app.noda.mac</string>
<key>CFBundleName</key><string>Noda</string>
<key>CFBundleDisplayName</key><string>Noda</string>
<key>LSHasLocalizedDisplayName</key><true/>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>CFBundleDevelopmentRegion</key><string>zh-Hans</string>
<key>CFBundleLocalizations</key><array><string>zh-Hans</string><string>en</string></array>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>LSArchitecturePriority</key><array><string>arm64</string></array>
<key>LSApplicationCategoryType</key><string>public.app-category.graphics-design</string>
<key>MDItemKeywords</key><string>Noda, 诺达画板, 诺达, whiteboard, diagram, mindmap, excalidraw, 白板, 架构图, 思维导图</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSHumanReadableCopyright</key><string>MIT License</string>
<key>CFBundleDocumentTypes</key>
<array>
  <dict>
    <key>CFBundleTypeName</key><string>诺达画板文档</string>
    <key>CFBundleTypeRole</key><string>Editor</string>
    <key>CFBundleTypeExtensions</key><array><string>noda</string></array>
  </dict>
  <dict>
    <key>CFBundleTypeName</key><string>Excalidraw 图表</string>
    <key>CFBundleTypeRole</key><string>Editor</string>
    <key>CFBundleTypeExtensions</key><array><string>excalidraw</string></array>
  </dict>
</array>
</dict></plist>
PLIST

if [ -z "${SIGN_IDENTITY:-}" ]; then
  DETECTED_ID="$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 'Developer ID Application:' | sed -E 's/.*"([^"]+)".*/\1/' || true)"
  SIGN_IDENTITY="${DETECTED_ID:--}"
fi

if [ "$SIGN_IDENTITY" != "-" ]; then
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
  echo "Signed $APP with Developer ID (Hardened Runtime)"
else
  codesign --force --sign - "$APP"
  echo "Signed $APP with ad-hoc identity"
fi
echo "Built $APP"
