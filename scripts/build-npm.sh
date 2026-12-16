#!/usr/bin/env bash
set -euo pipefail
bash scripts/build-app.sh
mkdir -p npm/native .build/npm
ditto .build/DesktopDrawer.app "npm/native/Desktop Drawer.app"
chmod +x npm/bin/desktop-drawer.cjs
npm test --prefix npm
npm pack ./npm --pack-destination .build/npm
