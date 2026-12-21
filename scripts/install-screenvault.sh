#!/usr/bin/env bash
set -euo pipefail

# ScreenVault one-time setup for macOS/Linux.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

missing=()
command -v python3 >/dev/null 2>&1 || missing+=("Python 3.12+")
command -v ffmpeg >/dev/null 2>&1 || missing+=("FFmpeg")
command -v node >/dev/null 2>&1 || missing+=("Node.js 22+")
command -v npm >/dev/null 2>&1 || missing+=("npm")

if [ "${#missing[@]}" -gt 0 ]; then
  echo "Please install these first: ${missing[*]}"
  if [ "$(uname -s)" = "Darwin" ]; then
    echo "With Homebrew: brew install python@3.12 ffmpeg node"
  else
    echo "On Debian/Ubuntu: sudo apt install python3 python3-venv ffmpeg nodejs npm"
  fi
  exit 1
fi

echo "Preparing the private helper..."
cd apps/helper
[ -x .venv/bin/python ] || python3 -m venv .venv
.venv/bin/python -m pip install --upgrade pip
.venv/bin/python -m pip install -e .

cd "$ROOT"
echo "Preparing the ScreenVault screen..."
npm ci
npm run build:web
mkdir -p "$HOME/Downloads/ScreenVault"

echo
echo "ScreenVault is ready."
echo "Start it with: ./scripts/start-screenvault.sh"
