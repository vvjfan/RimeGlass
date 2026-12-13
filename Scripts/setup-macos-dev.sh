#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "Error: setup-macos-dev.sh must be run on macOS 26+ (Apple Silicon)." >&2
  exit 1
fi

ARCH="$(uname -m)"
if [ "$ARCH" != "arm64" ]; then
  echo "Warning: RimeGlass targets Apple Silicon (arm64); detected ${ARCH}." >&2
fi

MACOS_MAJOR="$(sw_vers -productVersion | cut -d. -f1)"
if [ "$MACOS_MAJOR" -lt 26 ]; then
  echo "Error: RimeGlass requires macOS 26 (Tahoe) or newer. Current: $(sw_vers -productVersion)" >&2
  exit 1
fi

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "Error: Xcode 26+ is required. Please install Xcode and run xcode-select." >&2
  exit 1
fi

if ! command -v xcodegen >/dev/null 2>&1; then
  if command -v brew >/dev/null 2>&1; then
    echo "Installing xcodegen via Homebrew..."
    brew install xcodegen
  else
    echo "Error: xcodegen not found and Homebrew is unavailable. Install xcodegen manually." >&2
    exit 1
  fi
fi

echo "Fetching pinned rime-ice (雾凇拼音) snapshot..."
bash "${REPO_ROOT}/Scripts/fetch-rime-ice.sh"

echo "Generating RimeGlass.xcodeproj via XcodeGen..."
xcodegen generate

echo "Running RimeGlassCore unit tests..."
swift test --package-path "${REPO_ROOT}/Packages/RimeGlassCore"

echo "macOS development environment ready. Open RimeGlass.xcodeproj or run: make build-mac && make test-mac"
