#!/bin/bash
# Builds "Converter Bar.app" (Apple Silicon) into ./build.
#   ./build.sh           build only
#   ./build.sh install   build, copy to ~/Applications, and (re)launch it
#   ./build.sh zip       build and zip the app into ./dist for sharing
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Converter Bar"
EXECUTABLE="ConverterBar"
APP="build/$APP_NAME.app"

echo "→ Compiling (release)…"
swift build -c release --product "$EXECUTABLE"
BIN_DIR="$(swift build -c release --show-bin-path)"

if [[ ! -f Resources/AppIcon.icns ]]; then
  echo "→ Generating app icon…"
  ICONSET="$(mktemp -d)/AppIcon.iconset"
  swift Scripts/make-icon.swift "$ICONSET"
  iconutil -c icns "$ICONSET" -o Resources/AppIcon.icns
fi

echo "→ Assembling $APP…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/$EXECUTABLE" "$APP/Contents/MacOS/$EXECUTABLE"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Drop extended attributes (e.g. the quarantine flag a downloaded source zip
# passes on to Info.plist) so codesign and Gatekeeper treat it as a local build.
xattr -cr "$APP"
# Ad-hoc signature: fine for running on your own Mac, nothing to notarize.
codesign --force --sign - "$APP"
echo "✓ Built $APP"

case "${1:-}" in
  install)
    DEST="$HOME/Applications"
    mkdir -p "$DEST"
    pkill -x "$EXECUTABLE" 2>/dev/null && sleep 0.5 || true
    rm -rf "$DEST/$APP_NAME.app"
    cp -R "$APP" "$DEST/"
    open "$DEST/$APP_NAME.app"
    echo "✓ Installed to $DEST/$APP_NAME.app and launched"
    ;;
  zip)
    mkdir -p dist
    rm -f "dist/$APP_NAME.zip"
    ditto -c -k --keepParent "$APP" "dist/$APP_NAME.zip"
    echo "✓ Zipped to dist/$APP_NAME.zip"
    ;;
esac
