#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "Error: make-pkg.sh must be run on macOS." >&2
  exit 1
fi

VERSION="${1:-0.1.0}"
APP_INPUT="${REPO_ROOT}/build/DerivedData/Build/Products/Release/RimeGlass.app"
DIST_DIR="${REPO_ROOT}/dist"
STAGE_ROOT="${REPO_ROOT}/build/pkg-root"

if [ ! -d "$APP_INPUT" ]; then
  bash "${REPO_ROOT}/Scripts/fetch-rime-ice.sh"
  xcodegen generate
  xcodebuild build \
    -project "${REPO_ROOT}/RimeGlass.xcodeproj" \
    -scheme RimeGlass \
    -configuration Release \
    -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "${REPO_ROOT}/build/DerivedData" \
    CODE_SIGNING_ALLOWED=NO
fi

rm -rf "$STAGE_ROOT"
mkdir -p "${STAGE_ROOT}/Library/Input Methods" "$DIST_DIR"
cp -R "$APP_INPUT" "${STAGE_ROOT}/Library/Input Methods/RimeGlass.app"

chmod +x "${REPO_ROOT}/Packaging/scripts/postinstall"

pkgbuild \
  --root "$STAGE_ROOT" \
  --scripts "${REPO_ROOT}/Packaging/scripts" \
  --identifier "dev.rimeglass.inputmethod.RimeGlass.pkg" \
  --version "$VERSION" \
  "${DIST_DIR}/RimeGlass-${VERSION}-arm64.pkg"

echo "Created installer package: ${DIST_DIR}/RimeGlass-${VERSION}-arm64.pkg"
