#!/usr/bin/env bash
set -euo pipefail

# Stop Abbas Buddy (macOS/Linux). Only stops processes listening on the
# Abbas Buddy ports (3000 screen, 8765 helper) that provably belong to
# Abbas Buddy — command line mentions the helper / this folder, or the
# process is running from this folder. Anything else is left alone.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

listening_pids() { # listening_pids <port>
  local port="$1"
  if command -v lsof >/dev/null 2>&1; then
    lsof -nP -iTCP:"$port" -sTCP:LISTEN -t 2>/dev/null | sort -u || true
  elif command -v ss >/dev/null 2>&1; then
    ss -tlnpH "sport = :$port" 2>/dev/null \
      | grep -o 'pid=[0-9]*' | cut -d= -f2 | sort -u || true
  elif command -v fuser >/dev/null 2>&1; then
    fuser "$port/tcp" 2>/dev/null | tr ' ' '\n' | grep -E '^[0-9]+$' | sort -u || true
  fi
}

cwd_of() { # cwd_of <pid>
  if [ -e "/proc/$1/cwd" ]; then
    readlink "/proc/$1/cwd" 2>/dev/null || true
  elif command -v lsof >/dev/null 2>&1; then
    lsof -a -p "$1" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p' | head -n 1 || true
  fi
}

belongs_to_abbas_buddy() { # belongs_to_abbas_buddy <pid>
  local pid="$1" cmd cwd
  cmd="$(ps -p "$pid" -o command= 2>/dev/null || true)"
  case "$cmd" in
    *screenvault-helper*|*"$ROOT"*) return 0 ;;
  esac
  cwd="$(cwd_of "$pid")"
  case "$cwd" in
    "$ROOT"|"$ROOT/apps/web"|"$ROOT/apps/helper") return 0 ;;
  esac
  return 1
}

stopped=0
left_alone=0
for port in 8765 3000; do
  pids="$(listening_pids "$port")"
  if [ -z "$pids" ]; then
    continue
  fi
  for pid in $pids; do
    if belongs_to_abbas_buddy "$pid"; then
      echo "Stopping Abbas Buddy process $pid (port $port)..."
      kill "$pid" 2>/dev/null || true
      stopped=1
    else
      echo "Port $port is used by another app (process $pid) — leaving it alone."
      left_alone=1
    fi
  done
done

if [ "$stopped" -eq 1 ]; then
  sleep 1
  echo "Abbas Buddy stopped. Double-click / run the start script to open it again."
elif [ "$left_alone" -eq 1 ]; then
  echo "Abbas Buddy itself was not running, so nothing was stopped."
else
  echo "Abbas Buddy is not running — nothing to stop."
fi
