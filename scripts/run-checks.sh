#!/usr/bin/env bash
set -euo pipefail

swift test
bash scripts/build-app.sh
codesign --verify --deep --strict .build/DesktopDrawer.app
