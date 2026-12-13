#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "Error: make-pkg.sh must be run on macOS." >&2
  exit 1
fi

VERSION="${1:-0.1.0}"
BUILD_NUMBER="${2:-1}"
PKG_VERSION="$(printf '%s' "$VERSION" | sed -E 's/^v//; s/-.*$//')"
if ! printf '%s' "$PKG_VERSION" | grep -Eq '^[0-9]+(\.[0-9]+){0,2}$'; then
  PKG_VERSION="0.1.0"
fi

DIST_DIR="${REPO_ROOT}/dist"
BUILD_DIR="${REPO_ROOT}/build"
STAGE_ROOT="${BUILD_DIR}/pkg-root"
STAGED_APP="${STAGE_ROOT}/Library/Input Methods/RimeGlass.app"
STAGED_SCRIPTS="${BUILD_DIR}/pkg-scripts"
STAGED_RESOURCES="${BUILD_DIR}/pkg-resources"
COMPONENTS_DIR="${BUILD_DIR}/pkg-components"
COMPONENT_PKG_NAME="RimeGlass-Component.pkg"
COMPONENT_PKG_PATH="${COMPONENTS_DIR}/${COMPONENT_PKG_NAME}"
DIST_XML="${BUILD_DIR}/Distribution.xml"
DIST_PKG="${DIST_DIR}/RimeGlass-${VERSION}-arm64.pkg"

if [ -n "${APP_PATH:-}" ]; then
  APP_INPUT="$APP_PATH"
else
  bash "${REPO_ROOT}/Scripts/fetch-rime-ice.sh"
  xcodegen generate
  xcodebuild build \
    -project "${REPO_ROOT}/RimeGlass.xcodeproj" \
    -scheme RimeGlass \
    -configuration Release \
    -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "${BUILD_DIR}/DerivedData" \
    MARKETING_VERSION="$VERSION" \
    CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
    CODE_SIGNING_ALLOWED=NO
  APP_INPUT="${BUILD_DIR}/DerivedData/Build/Products/Release/RimeGlass.app"
fi

if [ ! -d "$APP_INPUT" ]; then
  echo "Error: Built RimeGlass.app not found at ${APP_INPUT}" >&2
  exit 1
fi

if [ ! -f "${APP_INPUT}/Contents/SharedSupport/rime_ice.schema.yaml" ]; then
  echo "Error: SharedSupport rime_ice.schema.yaml missing inside ${APP_INPUT}" >&2
  exit 1
fi

rm -rf "$STAGE_ROOT" "$STAGED_SCRIPTS" "$STAGED_RESOURCES" "$COMPONENTS_DIR" "$DIST_XML"
mkdir -p "${STAGE_ROOT}/Library/Input Methods" "$STAGED_SCRIPTS" "$STAGED_RESOURCES" "$COMPONENTS_DIR" "$DIST_DIR"

cp -R "$APP_INPUT" "$STAGED_APP"

# Optionally embed Sparkle EdDSA public key when supplied at release build time
STAGED_INFO_PLIST="${STAGED_APP}/Contents/Info.plist"
if [ -n "${SPARKLE_PUBLIC_ED_KEY:-}" ]; then
  /usr/libexec/PlistBuddy -c "Set :SUPublicEDKey ${SPARKLE_PUBLIC_ED_KEY}" "$STAGED_INFO_PLIST" 2>/dev/null || \
    /usr/libexec/PlistBuddy -c "Add :SUPublicEDKey string ${SPARKLE_PUBLIC_ED_KEY}" "$STAGED_INFO_PLIST"
fi

chmod -R a+rX "$STAGED_APP"

if [ -n "${DEVELOPER_ID_APP:-}" ]; then
  echo "Signing RimeGlass.app with Developer ID Application certificate..."
  codesign \
    --force \
    --deep \
    --options runtime \
    --timestamp \
    --entitlements "${REPO_ROOT}/Packaging/RimeGlass.entitlements" \
    --sign "${DEVELOPER_ID_APP}" \
    "$STAGED_APP"
else
  echo "Applying ad-hoc signature to RimeGlass.app (DEVELOPER_ID_APP not set)..."
  codesign --force --deep --sign - "$STAGED_APP"
fi

codesign --verify --deep --strict "$STAGED_APP"

cp "${REPO_ROOT}/Packaging/scripts/preinstall" "${STAGED_SCRIPTS}/preinstall"
cp "${REPO_ROOT}/Packaging/scripts/postinstall" "${STAGED_SCRIPTS}/postinstall"
chmod 755 "${STAGED_SCRIPTS}/preinstall" "${STAGED_SCRIPTS}/postinstall"

pkgbuild \
  --root "$STAGE_ROOT" \
  --component-plist "${REPO_ROOT}/Packaging/component.plist" \
  --scripts "$STAGED_SCRIPTS" \
  --identifier "dev.rimeglass.inputmethod.RimeGlass.pkg" \
  --version "$PKG_VERSION" \
  --ownership recommended \
  "$COMPONENT_PKG_PATH"

cp "${REPO_ROOT}/Packaging/resources/welcome.html" "${STAGED_RESOURCES}/welcome.html"
cp "${REPO_ROOT}/Packaging/resources/conclusion.html" "${STAGED_RESOURCES}/conclusion.html"
cp "${REPO_ROOT}/LICENSE" "${STAGED_RESOURCES}/LICENSE.txt"

python3 - "$REPO_ROOT/Packaging/Distribution.xml.in" "$DIST_XML" "$VERSION" "$PKG_VERSION" "$COMPONENT_PKG_NAME" <<'PY'
import sys
from pathlib import Path

template_path, output_path, version, pkg_version, component_pkg = sys.argv[1:6]
content = Path(template_path).read_text(encoding="utf-8")
rendered = (
    content.replace("__VERSION__", version)
    .replace("__PKG_VERSION__", pkg_version)
    .replace("__COMPONENT_PKG__", component_pkg)
)
Path(output_path).write_text(rendered, encoding="utf-8")
PY

rm -f "$DIST_PKG" "${DIST_PKG}.sha256"

PRODUCTBUILD_ARGS=(
  --distribution "$DIST_XML"
  --package-path "$COMPONENTS_DIR"
  --resources "$STAGED_RESOURCES"
)

if [ -n "${DEVELOPER_ID_INSTALLER:-}" ]; then
  echo "Signing product archive with Developer ID Installer certificate..."
  PRODUCTBUILD_ARGS+=(--sign "$DEVELOPER_ID_INSTALLER" --timestamp)
fi

productbuild "${PRODUCTBUILD_ARGS[@]}" "$DIST_PKG"

if [ -n "${DEVELOPER_ID_INSTALLER:-}" ]; then
  if [ -n "${APPLE_NOTARY_PROFILE:-}" ]; then
    echo "Submitting ${DIST_PKG} for notarization using keychain profile..."
    xcrun notarytool submit "$DIST_PKG" --keychain-profile "$APPLE_NOTARY_PROFILE" --wait
    xcrun stapler staple "$DIST_PKG"
    xcrun stapler validate "$DIST_PKG"
  elif [ -n "${APPLE_NOTARY_KEY_PATH:-}" ] && [ -n "${APPLE_NOTARY_KEY_ID:-}" ] && [ -n "${APPLE_NOTARY_ISSUER_ID:-}" ]; then
    echo "Submitting ${DIST_PKG} for notarization using App Store Connect API key..."
    xcrun notarytool submit "$DIST_PKG" \
      --key "$APPLE_NOTARY_KEY_PATH" \
      --key-id "$APPLE_NOTARY_KEY_ID" \
      --issuer "$APPLE_NOTARY_ISSUER_ID" \
      --wait
    xcrun stapler staple "$DIST_PKG"
    xcrun stapler validate "$DIST_PKG"
  else
    echo "Notice: DEVELOPER_ID_INSTALLER set without notarytool credentials; skipping notarization."
  fi
fi

(cd "$DIST_DIR" && shasum -a 256 "$(basename "$DIST_PKG")" > "$(basename "$DIST_PKG").sha256")

echo "Created installer package: ${DIST_PKG}"
echo "Created SHA-256 checksum:  ${DIST_PKG}.sha256"
