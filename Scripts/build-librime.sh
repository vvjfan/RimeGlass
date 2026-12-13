#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VENDOR_DIR="${REPO_ROOT}/Vendor"
MODE="${1:---prebuilt}"
LIBRIME_PACK_VERSION="1.18.0-pack.0.0.0"
PREBUILT_URL="https://github.com/ghostflyby/librime-xcframework/releases/download/${LIBRIME_PACK_VERSION}/librime-static.xcframework.zip"
PREBUILT_SHA256="9abea526a506ca343bdd46faef76af7cd5281f545232057596b0b094e1486194"

mkdir -p "$VENDOR_DIR"

case "$MODE" in
  --prebuilt)
    TMP_ZIP="$(mktemp "${TMPDIR:-/tmp}/librime-static-XXXXXX.zip")"
    trap 'rm -f "$TMP_ZIP"' EXIT
    echo "Downloading librime-static.xcframework (${LIBRIME_PACK_VERSION})..."
    curl -fSL "$PREBUILT_URL" -o "$TMP_ZIP"

    ACTUAL_SHA=""
    if command -v shasum >/dev/null 2>&1; then
      ACTUAL_SHA="$(shasum -a 256 "$TMP_ZIP" | awk '{print $1}')"
    elif command -v sha256sum >/dev/null 2>&1; then
      ACTUAL_SHA="$(sha256sum "$TMP_ZIP" | awk '{print $1}')"
    fi

    if [ -n "$ACTUAL_SHA" ] && [ "$ACTUAL_SHA" != "$PREBUILT_SHA256" ]; then
      echo "Error: SHA-256 mismatch! Expected ${PREBUILT_SHA256}, got ${ACTUAL_SHA}" >&2
      exit 1
    fi

    rm -rf "${VENDOR_DIR}/Rime.xcframework" "${VENDOR_DIR}/librime-static.xcframework"
    unzip -q -o "$TMP_ZIP" -d "$VENDOR_DIR"
    if [ -d "${VENDOR_DIR}/librime-static.xcframework" ]; then
      mv "${VENDOR_DIR}/librime-static.xcframework" "${VENDOR_DIR}/Rime.xcframework"
    fi
    echo "Verified and unpacked Rime.xcframework into ${VENDOR_DIR}/Rime.xcframework."
    ;;

  --from-source)
    if [ "$(uname -s)" != "Darwin" ]; then
      echo "Error: --from-source XCFramework build requires macOS with Xcode & vcpkg." >&2
      exit 1
    fi
    : "${VCPKG_ROOT:?Please set VCPKG_ROOT to a checked-out vcpkg directory before running --from-source.}"
    BUILD_ROOT="${REPO_ROOT}/.tmp/librime-xcframework-src"
    rm -rf "$BUILD_ROOT"
    git clone --depth 1 --branch "${LIBRIME_PACK_VERSION}" --recurse-submodules \
      https://github.com/ghostflyby/librime-xcframework.git "$BUILD_ROOT"
    (
      cd "$BUILD_ROOT"
      bash scripts/build-one-arch.sh macos-arm64-static
      ls -la out/macos-arm64/static/lib/librime.a
    )
    ;;

  *)
    echo "Usage: $0 [--prebuilt | --from-source]" >&2
    exit 1
    ;;
esac
