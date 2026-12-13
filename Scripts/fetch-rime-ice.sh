#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST_DIR="${REPO_ROOT}/Resources/SharedSupport/rime-ice"
RIME_ICE_REPO="https://github.com/iDvel/rime-ice.git"
PINNED_REF="${RIME_ICE_REF:-31ab2d1b4d0b12e94ec7346d9994998c4b02ff25}"

if [ -d "${DEST_DIR}" ] && [ -f "${DEST_DIR}/rime_ice.schema.yaml" ]; then
  echo "rime-ice already present at ${DEST_DIR}."
  exit 0
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/rime-ice-XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

git init -q "$TMP_DIR"
git -C "$TMP_DIR" remote add origin "$RIME_ICE_REPO"
git -C "$TMP_DIR" fetch --depth 1 origin "$PINNED_REF"
git -C "$TMP_DIR" checkout -q FETCH_HEAD

rm -rf "$DEST_DIR"
mkdir -p "$DEST_DIR"

# Copy schemas, dictionaries, Lua scripts, and default configuration cleanly without .git metadata
rsync_or_cp() {
  if command -v rsync >/dev/null 2>&1; then
    rsync -a --exclude='.git' --exclude='.github' "${TMP_DIR}/" "${DEST_DIR}/"
  else
    rm -rf "${TMP_DIR}/.git" "${TMP_DIR}/.github"
    cp -R "${TMP_DIR}/." "${DEST_DIR}/"
  fi
}
rsync_or_cp

echo "rime-ice (${PINNED_REF}) staged into ${DEST_DIR}."
