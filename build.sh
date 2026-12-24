#!/bin/zsh
# Kääntää Memoranin ja paketoi sen Memoran.app-sovellukseksi.
set -e
cd "$(dirname "$0")"
swift build -c release
APP=build/Memoran.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Memoran "$APP/Contents/MacOS/Memoran"
cp Resources/Info.plist "$APP/Contents/Info.plist"
ICONSET=build/AppIcon.iconset
rm -rf "$ICONSET"
swift Resources/make_icon.swift "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"
codesign --force --sign - "$APP"
echo "Valmis: $PWD/$APP"
