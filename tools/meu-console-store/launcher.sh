#!/usr/bin/env bash
# meu-console store launcher. Serves the local store page over 127.0.0.1 and
# opens it fullscreen in an isolated browser profile — the same pattern the
# streaming shortcuts use, which is proven to work inside Steam Game Mode
# (Flatpak Chrome shares the host network namespace, so 127.0.0.1 is reachable).
# Installed by tools/meu-console-store/install-store.py. Idempotent to re-run.
set -euo pipefail

STORE_DIR="$HOME/.local/share/meu-console/store"
PORT="${MEU_CONSOLE_STORE_PORT:-8750}"
URL="http://127.0.0.1:${PORT}/"
PROFILE="$HOME/.local/share/meu-console/browser-profiles/meu-console-store"
CHROME_PROFILE="$HOME/.var/app/com.google.Chrome/config/meu-console/profiles/meu-console-store"

if [[ ! -f "$STORE_DIR/index.html" ]]; then
  echo "meu-console store not installed at $STORE_DIR" >&2
  exit 1
fi

server_pid=""
cleanup() {
  [[ -n "$server_pid" ]] && kill "$server_pid" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

# Serve the store locally (bind to loopback only).
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$STORE_DIR" \
  >/dev/null 2>&1 &
server_pid=$!

# Give the server a moment to accept connections.
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if curl -sf -o /dev/null "$URL" 2>/dev/null; then break; fi
  sleep 0.2
done

open_fullscreen() {
  if command -v flatpak >/dev/null 2>&1 && flatpak info com.google.Chrome >/dev/null 2>&1; then
    mkdir -p "$CHROME_PROFILE"
    flatpak run com.google.Chrome --user-data-dir="$CHROME_PROFILE" \
      --no-first-run --no-default-browser-check --start-fullscreen --app="$URL"
    return 0
  fi
  local browser
  for browser in google-chrome-stable google-chrome brave-browser chromium chromium-browser; do
    if command -v "$browser" >/dev/null 2>&1; then
      mkdir -p "$PROFILE"
      "$browser" --user-data-dir="$PROFILE" \
        --no-first-run --no-default-browser-check --start-fullscreen --app="$URL"
      return 0
    fi
  done
  if command -v flatpak >/dev/null 2>&1 && flatpak info com.brave.Browser >/dev/null 2>&1; then
    mkdir -p "$PROFILE"
    flatpak run com.brave.Browser --user-data-dir="$PROFILE" \
      --no-first-run --no-default-browser-check --start-fullscreen --app="$URL"
    return 0
  fi
  xdg-open "$URL"
}

open_fullscreen
