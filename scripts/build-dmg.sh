#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project_root"

bash scripts/build-app.sh

version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
dmg_path="$project_root/.build/DesktopDrawer-$version.dmg"
staging="$(mktemp -d "${TMPDIR:-/tmp}/desktopdrawer-dmg.XXXXXX")"
cleanup() {
  rm -rf "$staging"
}
trap cleanup EXIT

ditto "$project_root/.build/DesktopDrawer.app" "$staging/Desktop Drawer.app"
ln -s /Applications "$staging/Applications"
rm -f "$dmg_path"

hdiutil create \
  -volname "Desktop Drawer" \
  -srcfolder "$staging" \
  -ov \
  -format UDZO \
  "$dmg_path"

hdiutil verify "$dmg_path"
echo "$dmg_path"
