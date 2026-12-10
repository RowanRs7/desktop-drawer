#!/usr/bin/env bash
set -euo pipefail

swift build -c release --product DesktopDrawer

app=".build/DesktopDrawer.app"
binary=".build/release/DesktopDrawer"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/DesktopDrawer"
cp Resources/Info.plist "$app/Contents/Info.plist"
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"
