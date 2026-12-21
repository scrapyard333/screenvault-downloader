#!/usr/bin/env bash
set -euo pipefail

# Abbas Buddy Simple Mode (macOS/Linux): run this, the browser opens already
# connected — no code to type. Starts only what is missing, so running it
# Optional: ./scripts/start-abbas-buddy.sh --no-browser  (used for checks)
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

NO_BROWSER="${ABBAS_BUDDY_NO_BROWSER:-}"
for arg in "$@"; do
  case "$arg" in
    --no-browser) NO_BROWSER=1 ;;
    *) echo "Unknown option: $arg (only --no-browser is supported)"; exit 1 ;;
  esac
done

fetch() { # fetch <url> — print body, fail quietly
  if command -v curl >/dev/null 2>&1; then
    curl -fsS --max-time 2 "$1" 2>/dev/null
  elif command -v wget >/dev/null 2>&1; then
    wget -qO- -T 2 "$1" 2>/dev/null
  else
    python3 -c 'import sys,urllib.request; print(urllib.request.urlopen(sys.argv[1], timeout=2).read().decode("utf-8","replace"))' "$1" 2>/dev/null
  fi
}

# Identity-checked probes: a random app on the port does not count as us.
# (Capture the body first — grep -q on a pipe can SIGPIPE the fetch.)
body_has_abbas_buddy() { # body_has_abbas_buddy <url>
  local body
  body="$(fetch "$1")" || return 1
  case "$body" in *"Abbas Buddy"*) return 0 ;; *) return 1 ;; esac
}
helper_ok() { body_has_abbas_buddy "http://127.0.0.1:8765/health"; }
web_ok()    { body_has_abbas_buddy "http://127.0.0.1:3000"; }
port_busy() { # port_busy <port> — something is listening there
  python3 -c 'import socket,sys; s=socket.socket(); s.settimeout(1); sys.exit(0 if s.connect_ex(("127.0.0.1", int(sys.argv[1]))) == 0 else 1)' "$1"
}

detect_lan_ip() {
  local ip=""
  if [ "$(uname -s)" = "Darwin" ]; then
    ip="$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || true)"
  else
    ip="$(hostname -I 2>/dev/null | awk '{print $1}' || true)"
  fi
  printf '%s' "$ip"
}

open_browser() {
  [ -n "$NO_BROWSER" ] && return 0
  if command -v open >/dev/null 2>&1; then
    open http://localhost:3000 || true
  elif command -v xdg-open >/dev/null 2>&1; then
    xdg-open http://localhost:3000 || true
  fi
}

print_status() { # print_status <already|ready>
  echo
  echo "============================================================"
  if [ "$1" = "ready" ]; then
    echo " Abbas Buddy is ready — already connected, no code needed."
    echo
  fi
  echo " On this computer:  http://localhost:3000"
  echo " 1. Paste a link   2. Choose quality   3. Download"
  echo
  echo " Laptop only: Abbas Buddy runs on this computer (127.0.0.1)."
  echo "============================================================"
}

# --- Already running? Just open it; never start a second copy. ---
if helper_ok && web_ok; then
  echo "Abbas Buddy is already running — opening it for you."
  open_browser
  print_status already
  exit 0
fi

if ! helper_ok && [ ! -x apps/helper/.venv/bin/screenvault-helper ]; then
  echo "Abbas Buddy is not installed yet. Run ./scripts/install-abbas-buddy.sh first."
  exit 1
fi

# First run only: prepare the screen if it has never been built.
if ! web_ok && [ ! -f apps/web/.next/BUILD_ID ]; then
  echo "Preparing Abbas Buddy for the first time. This can take a minute..."
  npm ci
  npm run build:web
fi

# A port taken by something that is not Abbas Buddy: stop kindly.
if ! helper_ok && port_busy 8765; then
  echo "Something else on this computer is already using port 8765,"
  echo "so Abbas Buddy cannot start its helper."
  echo "Close that other app (or restart), then try again."
  echo "See docs/TROUBLESHOOTING.md, \"Port busy\"."
  exit 1
fi
if ! web_ok && port_busy 3000; then
  echo "Something else on this computer is already using port 3000,"
  echo "so Abbas Buddy cannot start its screen."
  echo "Close that other app (or restart), then try again."
  echo "See docs/TROUBLESHOOTING.md, \"Port busy\"."
  exit 1
fi

STARTED_PIDS=()
cleanup() {
  local pid
  for pid in "${STARTED_PIDS[@]:-}"; do
    [ -n "$pid" ] || continue
    pkill -TERM -P "$pid" 2>/dev/null || true
    kill "$pid" 2>/dev/null || true
  done
}
trap cleanup EXIT INT TERM

echo "Starting Abbas Buddy..."
if ! helper_ok; then
  # same Wi-Fi. Connecting is automatic; there is no code to type.
  (cd apps/helper && exec env ABBAS_BUDDY_HOST=127.0.0.1 ABBAS_BUDDY_HELPER_PORT=8765 .venv/bin/screenvault-helper) &
  STARTED_PIDS+=($!)
fi
if ! web_ok; then
  npm run start --workspace=@screenvault/web -- -H 127.0.0.1 -p 3000 &
  STARTED_PIDS+=($!)
fi

echo "Waiting for Abbas Buddy to be ready..."
ready=""
for _ in $(seq 1 30); do
  if helper_ok && web_ok; then ready=1; break; fi
  # If something we just started died, fail fast instead of waiting it out.
  for pid in "${STARTED_PIDS[@]}"; do
    if ! kill -0 "$pid" 2>/dev/null; then
      echo
      echo "Abbas Buddy could not start — see the error above."
      echo "Fix that, then run this script again. Help: docs/TROUBLESHOOTING.md"
      exit 1
    fi
  done
  sleep 2
done
if [ -z "$ready" ]; then
  echo
  echo "Abbas Buddy did not finish starting in time."
  echo "Check the messages above, then run this script again."
  echo "If it keeps happening, see docs/TROUBLESHOOTING.md."
  exit 1
fi

open_browser
print_status ready
echo
echo "Keep this terminal open while downloading."
echo "Press Ctrl+C to stop Abbas Buddy (or run ./scripts/stop-abbas-buddy.sh)."
wait "${STARTED_PIDS[@]}"
