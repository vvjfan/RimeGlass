#!/usr/bin/env bash
set -euo pipefail

if [ "$(uname -s)" != "Darwin" ]; then
  echo "Error: uninstall.sh must be run on macOS." >&2
  exit 1
fi

PURGE_USER_DATA=0
ASSUME_YES=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --purge-user-data)
      PURGE_USER_DATA=1
      shift
      ;;
    --yes|-y)
      ASSUME_YES=1
      shift
      ;;
    *)
      echo "Usage: $0 [--purge-user-data] [--yes]" >&2
      exit 1
      ;;
  esac
done

SYSTEM_APP="/Library/Input Methods/RimeGlass.app"
USER_APP="${HOME}/Library/Input Methods/RimeGlass.app"
USER_DATA_DIR="${HOME}/Library/Application Support/RimeGlass"

for app in "$SYSTEM_APP" "$USER_APP"; do
  if [ -x "${app}/Contents/MacOS/RimeGlass" ]; then
    "${app}/Contents/MacOS/RimeGlass" --disable-input-source || true
  fi
done

if pgrep -x "RimeGlass" >/dev/null 2>&1; then
  pkill -TERM -x "RimeGlass" || true
  sleep 1
fi

remove_bundle() {
  local target="$1"
  if [ -d "$target" ]; then
    if [ -w "$(dirname "$target")" ]; then
      rm -rf "$target"
    else
      echo "Removing ${target} (requires administrator privileges)..."
      sudo rm -rf "$target"
    fi
    echo "Removed: ${target}"
  fi
}

remove_bundle "$USER_APP"
remove_bundle "$SYSTEM_APP"

if pkgutil --pkg-info dev.rimeglass.inputmethod.RimeGlass.pkg >/dev/null 2>&1; then
  sudo pkgutil --forget dev.rimeglass.inputmethod.RimeGlass.pkg || true
fi

if [ "$PURGE_USER_DATA" -eq 1 ] && [ -d "$USER_DATA_DIR" ]; then
  if [ "$ASSUME_YES" -eq 1 ]; then
    rm -rf "$USER_DATA_DIR"
    echo "Purged user data directory: ${USER_DATA_DIR}"
  else
    read -r -p "Delete personal RimeGlass dictionaries & settings at ${USER_DATA_DIR}? [y/N] " reply
    if [[ "$reply" =~ ^[Yy]$ ]]; then
      rm -rf "$USER_DATA_DIR"
      echo "Purged user data directory: ${USER_DATA_DIR}"
    else
      echo "Kept user data directory: ${USER_DATA_DIR}"
    fi
  fi
else
  echo "Preserved user data directory: ${USER_DATA_DIR}"
fi

echo "RimeGlass uninstall complete."
