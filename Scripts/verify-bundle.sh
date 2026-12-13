#!/usr/bin/env bash
set -euo pipefail

if [ "$(uname -s)" != "Darwin" ]; then
  echo "Error: verify-bundle.sh must be run on macOS." >&2
  exit 1
fi

APP_PATH=""
PKG_PATH=""
EXPECTED_VERSION=""
EXPECTED_BUILD=""

while [ "$#" -gt 0 ]; do
  case "$1" in
    --app)
      APP_PATH="${2:?Missing value for --app}"
      shift 2
      ;;
    --pkg)
      PKG_PATH="${2:?Missing value for --pkg}"
      shift 2
      ;;
    --expected-version)
      EXPECTED_VERSION="${2:?Missing value for --expected-version}"
      shift 2
      ;;
    --expected-build)
      EXPECTED_BUILD="${2:?Missing value for --expected-build}"
      shift 2
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

if [ -z "$APP_PATH" ]; then
  echo "Usage: $0 --app <RimeGlass.app> [--pkg <RimeGlass.pkg>] [--expected-version <ver>] [--expected-build <num>]" >&2
  exit 1
fi

if [ ! -d "$APP_PATH" ]; then
  echo "Error: App bundle not found at ${APP_PATH}" >&2
  exit 1
fi

CONTENTS_DIR="${APP_PATH}/Contents"
EXEC_BIN="${CONTENTS_DIR}/MacOS/RimeGlass"
INFO_PLIST="${CONTENTS_DIR}/Info.plist"
RES_DIR="${CONTENTS_DIR}/Resources"
SHARED_DIR="${CONTENTS_DIR}/SharedSupport"

echo "Verifying app bundle: ${APP_PATH}"

test -x "$EXEC_BIN" || { echo "Missing executable: ${EXEC_BIN}" >&2; exit 1; }

ARCHS="$(lipo -archs "$EXEC_BIN")"
echo "Binary architectures: ${ARCHS}"
echo "$ARCHS" | grep -qw "arm64" || { echo "Expected arm64 architecture in ${EXEC_BIN}" >&2; exit 1; }

VERSION_OUTPUT="$("$EXEC_BIN" --version)"
echo "CLI --version output: ${VERSION_OUTPUT}"
echo "$VERSION_OUTPUT" | grep -q "^RimeGlass " || { echo "Unexpected --version output: ${VERSION_OUTPUT}" >&2; exit 1; }
if [ -n "$EXPECTED_VERSION" ]; then
  echo "$VERSION_OUTPUT" | grep -q "$EXPECTED_VERSION" || { echo "CLI version mismatch: ${VERSION_OUTPUT}" >&2; exit 1; }
fi

plutil -lint "$INFO_PLIST" >/dev/null

python3 - "$INFO_PLIST" "$EXPECTED_VERSION" "$EXPECTED_BUILD" <<'PY'
import plistlib
import sys
from pathlib import Path

plist_path, expected_ver, expected_build = sys.argv[1:4]
with Path(plist_path).open("rb") as f:
    info = plistlib.load(f)

assert info.get("CFBundleIdentifier") == "dev.rimeglass.inputmethod.RimeGlass", info.get("CFBundleIdentifier")
assert info.get("InputMethodConnectionName") == "RimeGlass_Connection", info.get("InputMethodConnectionName")
assert info.get("InputMethodServerControllerClass"), "Missing InputMethodServerControllerClass"
assert info.get("InputMethodServerDelegateClass"), "Missing InputMethodServerDelegateClass"
assert info.get("LSMinimumSystemVersion") == "26.0", info.get("LSMinimumSystemVersion")
assert info.get("LSUIElement") is True, info.get("LSUIElement")
assert info.get("LSBackgroundOnly") is False, info.get("LSBackgroundOnly")
assert str(info.get("SUFeedURL", "")).startswith("https://"), info.get("SUFeedURL")

mode_dict = info.get("ComponentInputModeDict", {})
mode_list = mode_dict.get("tsInputModeListKey", {})
hans_mode = mode_list.get("dev.rimeglass.inputmethod.RimeGlass.Hans")
assert isinstance(hans_mode, dict), "Missing ComponentInputModeDict.tsInputModeListKey.dev.rimeglass.inputmethod.RimeGlass.Hans"
assert hans_mode.get("TISInputSourceID") == "dev.rimeglass.inputmethod.RimeGlass.Hans", hans_mode
assert hans_mode.get("TISIntendedLanguage") == "zh-Hans", hans_mode
assert "Hans" in (hans_mode.get("tsInputModeCharacterRepertoireKey") or []), hans_mode

if expected_ver:
    assert info.get("CFBundleShortVersionString") == expected_ver, (
        f"Expected CFBundleShortVersionString={expected_ver}, got {info.get('CFBundleShortVersionString')}"
    )
if expected_build:
    assert str(info.get("CFBundleVersion")) == str(expected_build), (
        f"Expected CFBundleVersion={expected_build}, got {info.get('CFBundleVersion')}"
    )
print("Info.plist validated:", info.get("CFBundleShortVersionString"), info.get("CFBundleVersion"))
PY

for lang in en zh-Hans zh-Hant; do
  STRINGS_FILE="${RES_DIR}/${lang}.lproj/InfoPlist.strings"
  test -f "$STRINGS_FILE" || { echo "Missing localized InfoPlist.strings: ${STRINGS_FILE}" >&2; exit 1; }
  plutil -lint "$STRINGS_FILE" >/dev/null
done
echo "Localized InfoPlist.strings validated (en, zh-Hans, zh-Hant)."

TEMPLATE_PDF="${RES_DIR}/rimeglass_template.pdf"
test -f "$TEMPLATE_PDF" || { echo "Missing menu icon template PDF: ${TEMPLATE_PDF}" >&2; exit 1; }
PDF_HEADER="$(LC_ALL=C head -c 5 "$TEMPLATE_PDF")"
[ "$PDF_HEADER" = "%PDF-" ] || { echo "Invalid PDF header in ${TEMPLATE_PDF}: ${PDF_HEADER}" >&2; exit 1; }

MANIFEST_JSON="${RES_DIR}/ModelsManifest.json"
test -f "$MANIFEST_JSON" || { echo "Missing ModelsManifest.json" >&2; exit 1; }
python3 -m json.tool "$MANIFEST_JSON" >/dev/null

if [ ! -f "${RES_DIR}/Assets.car" ] && [ ! -f "${RES_DIR}/AppIcon.icns" ]; then
  echo "Error: Compiled AppIcon missing (expected Assets.car or AppIcon.icns in ${RES_DIR})" >&2
  exit 1
fi

test -f "${SHARED_DIR}/default.yaml" || { echo "Missing SharedSupport/default.yaml" >&2; exit 1; }
test -f "${SHARED_DIR}/rime_ice.schema.yaml" || { echo "Missing SharedSupport/rime_ice.schema.yaml" >&2; exit 1; }

codesign --verify --deep --strict "$APP_PATH"
echo "Code signature verification passed."

if [ -n "$PKG_PATH" ]; then
  echo "Verifying installer package: ${PKG_PATH}"
  test -f "$PKG_PATH" || { echo "Missing pkg: ${PKG_PATH}" >&2; exit 1; }

  SHA_FILE="${PKG_PATH}.sha256"
  test -f "$SHA_FILE" || { echo "Missing checksum file: ${SHA_FILE}" >&2; exit 1; }
  (cd "$(dirname "$PKG_PATH")" && shasum -a 256 -c "$(basename "$SHA_FILE")")

  TMP_EXPAND="$(mktemp -d "${TMPDIR:-/tmp}/rimeglass-pkg-verify-XXXXXX")"
  trap 'rm -rf "$TMP_EXPAND"' EXIT
  pkgutil --expand-full "$PKG_PATH" "${TMP_EXPAND}/expanded"

  DIST_FILE="${TMP_EXPAND}/expanded/Distribution"
  test -f "$DIST_FILE" || { echo "Missing expanded Distribution XML" >&2; exit 1; }

  python3 - "$DIST_FILE" <<'PY'
import xml.etree.ElementTree as ET
from pathlib import Path
import sys

dist_path = Path(sys.argv[1])
root = ET.fromstring(dist_path.read_text(encoding="utf-8"))
options = root.find("options")
assert options is not None, "Missing <options> in Distribution"
assert options.attrib.get("hostArchitectures") == "arm64", options.attrib
os_ver = root.find(".//os-version")
assert os_ver is not None and os_ver.attrib.get("min") == "26.0", "Missing min=26.0 OS constraint"
print("Expanded Distribution XML verified (arm64 + macOS 26.0).")
PY

  test -f "${TMP_EXPAND}/expanded/Resources/welcome.html" || { echo "Missing welcome.html in pkg" >&2; exit 1; }
  test -f "${TMP_EXPAND}/expanded/Resources/conclusion.html" || { echo "Missing conclusion.html in pkg" >&2; exit 1; }
  test -f "${TMP_EXPAND}/expanded/Resources/LICENSE.txt" || { echo "Missing LICENSE.txt in pkg" >&2; exit 1; }

  COMPONENT_DIR="$(find "${TMP_EXPAND}/expanded" -maxdepth 1 -type d -name '*.pkg' | head -n 1)"
  test -n "$COMPONENT_DIR" || { echo "Missing expanded component package directory" >&2; exit 1; }
  test -x "${COMPONENT_DIR}/Scripts/preinstall" || { echo "preinstall missing or not executable" >&2; exit 1; }
  test -x "${COMPONENT_DIR}/Scripts/postinstall" || { echo "postinstall missing or not executable" >&2; exit 1; }
  test -x "${COMPONENT_DIR}/Payload/Library/Input Methods/RimeGlass.app/Contents/MacOS/RimeGlass" || {
    echo "Payload RimeGlass executable missing" >&2
    exit 1
  }
  test -f "${COMPONENT_DIR}/Payload/Library/Input Methods/RimeGlass.app/Contents/SharedSupport/rime_ice.schema.yaml" || {
    echo "Payload rime_ice.schema.yaml missing" >&2
    exit 1
  }
  echo "Expanded .pkg verification passed."
fi

echo "All bundle & installer verification checks passed!"
