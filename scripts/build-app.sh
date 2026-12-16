#!/usr/bin/env bash
set -euo pipefail

swift build -c release --product DesktopDrawer
bash scripts/build-icon.sh

app=".build/DesktopDrawer.app"
binary=".build/release/DesktopDrawer"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/DesktopDrawer"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/DrawerIcon.png "$app/Contents/Resources/DrawerIcon.png"
cp .build/DesktopDrawer.icns "$app/Contents/Resources/DesktopDrawer.icns"
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"
