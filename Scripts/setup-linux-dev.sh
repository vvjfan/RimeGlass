#!/usr/bin/env bash
set -euo pipefail

# Strip non-interactive early-return guard from ~/.bashrc if present
sed -i '/case \$- in/,/esac/d' "$HOME/.bashrc" 2>/dev/null || true

SWIFT_VERSION="6.4.3"
SWIFT_DIR_NAME="swift-${SWIFT_VERSION}-RELEASE-ubuntu24.04"
SWIFT_ROOT="$HOME/.local/swift"
SWIFT_INSTALL_DIR="${SWIFT_ROOT}/${SWIFT_DIR_NAME}"
SWIFT_URL="https://download.swift.org/swift-${SWIFT_VERSION}-release/ubuntu2404/swift-${SWIFT_VERSION}-RELEASE/${SWIFT_DIR_NAME}.tar.gz"
PATH_LINE='export PATH="$HOME/.local/swift/current/usr/bin:$PATH"'

REQUIRED_PKGS=(
  binutils
  curl
  git
  gnupg2
  libc6-dev
  libcurl4-openssl-dev
  libedit2
  libgcc-13-dev
  libncurses6
  libpython3-dev
  libsqlite3-0
  libstdc++-13-dev
  libxml2-dev
  libz3-dev
  pkg-config
  tzdata
  unzip
  zlib1g-dev
)

MISSING_PKGS=()
for pkg in "${REQUIRED_PKGS[@]}"; do
  if ! dpkg -s "$pkg" >/dev/null 2>&1; then
    MISSING_PKGS+=("$pkg")
  fi
done

if [ "${#MISSING_PKGS[@]}" -gt 0 ]; then
  if command -v sudo >/dev/null 2>&1; then
    sudo DEBIAN_FRONTEND=noninteractive apt-get update
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${MISSING_PKGS[@]}"
  else
    DEBIAN_FRONTEND=noninteractive apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${MISSING_PKGS[@]}"
  fi
fi

mkdir -p "$SWIFT_ROOT"

if [ ! -x "${SWIFT_INSTALL_DIR}/usr/bin/swift" ]; then
  TMP_ARCHIVE="$(mktemp /tmp/swift-${SWIFT_VERSION}-XXXXXX.tar.gz)"
  trap 'rm -f "$TMP_ARCHIVE"' EXIT
  curl -fSL "$SWIFT_URL" -o "$TMP_ARCHIVE"
  tar -xzf "$TMP_ARCHIVE" -C "$SWIFT_ROOT"
  rm -f "$TMP_ARCHIVE"
  trap - EXIT
fi

ln -sfn "$SWIFT_INSTALL_DIR" "${SWIFT_ROOT}/current"
if [ -f "$HOME/.bashrc" ]; then
  grep -qxF "$PATH_LINE" "$HOME/.bashrc" || echo "$PATH_LINE" >> "$HOME/.bashrc"
else
  echo "$PATH_LINE" > "$HOME/.bashrc"
fi
export PATH="${SWIFT_ROOT}/current/usr/bin:$PATH"

"${SWIFT_ROOT}/current/usr/bin/swift" --version
