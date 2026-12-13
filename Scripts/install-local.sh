#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "Error: install-local.sh must be run on macOS." >&2
  exit 1
fi

bash "${REPO_ROOT}/Scripts/fetch-rime-ice.sh"
xcodegen generate

DERIVED_DIR="${REPO_ROOT}/build/DerivedData"
xcodebuild build \
  -project "${REPO_ROOT}/RimeGlass.xcodeproj" \
  -scheme RimeGlass \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$DERIVED_DIR" \
  CODE_SIGNING_ALLOWED=NO

BUILT_APP="${DERIVED_DIR}/Build/Products/Debug/RimeGlass.app"
DEST_DIR="$HOME/Library/Input Methods"
DEST_APP="${DEST_DIR}/RimeGlass.app"

if [ ! -d "$BUILT_APP" ]; then
  echo "Error: Built app not found at ${BUILT_APP}" >&2
  exit 1
fi

if pgrep -x "RimeGlass" >/dev/null 2>&1; then
  pkill -TERM -x "RimeGlass" || true
  sleep 1
fi

mkdir -p "$DEST_DIR"
rm -rf "$DEST_APP"
cp -R "$BUILT_APP" "$DEST_APP"

# Ad-hoc sign locally so InputMethodKit loads the bundle cleanly on Apple Silicon
codesign --force --deep --sign - "$DEST_APP"

/usr/bin/swift -e '
import Carbon
import Foundation
let url = URL(fileURLWithPath: NSString("~/Library/Input Methods/RimeGlass.app").expandingTildeInPath) as CFURL
TISRegisterInputSource(url)
' || true

echo "Installed RimeGlass.app to ${DEST_APP}."
echo "Enable RimeGlass in System Settings -> Keyboard -> Input Sources -> Edit -> Chinese, Simplified."
