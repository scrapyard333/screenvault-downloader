#!/usr/bin/env bash
set -euo pipefail

# Abbas Buddy one-time setup for macOS/Linux (Simple Mode).
# Run once: ./scripts/install-abbas-buddy.sh
# When it finishes, Abbas Buddy opens by itself, already connected —
# no code to type. After that, use the desktop launcher (or the start
# script): paste a link, choose quality, download.
# Optional: ./scripts/install-abbas-buddy.sh --no-start  (automation/checks)
# (Renamed from ScreenVault; same private product, same repository:
# scrapyard333/screenvault-downloader.)
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

NO_START="${ABBAS_BUDDY_NO_START:-}"
for arg in "$@"; do
  case "$arg" in
    --no-start) NO_START=1 ;;
    *) echo "Unknown option: $arg (only --no-start is supported)"; exit 1 ;;
  esac
done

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

echo "Abbas Buddy setup (one time only)"
echo "When it finishes, Abbas Buddy opens by itself, already connected."

echo "Preparing the private helper..."
cd apps/helper
[ -x .venv/bin/python ] || python3 -m venv .venv
.venv/bin/python -m pip install --upgrade pip
.venv/bin/python -m pip install -e .
.venv/bin/python -m pip install -U "yt-dlp[default,curl-cffi]" bgutil-ytdlp-pot-provider || true

cd "$ROOT"
echo "Preparing the Abbas Buddy screen..."
npm ci
npm run build:web
mkdir -p "$HOME/Downloads/Abbas Buddy"

# Desktop launcher pointing at the start script (double-click to open).
if [ "$(uname -s)" = "Darwin" ] && [ -d "$HOME/Desktop" ]; then
  launcher="$HOME/Desktop/Abbas Buddy.command"
  {
    echo '#!/usr/bin/env bash'
    printf 'exec %q\n' "$ROOT/scripts/start-abbas-buddy.sh"
  } > "$launcher" && chmod +x "$launcher" \
    && echo "Desktop launcher created: Abbas Buddy" \
    || echo "Could not create the desktop launcher; use ./scripts/start-abbas-buddy.sh"
elif [ -d "$HOME/Desktop" ]; then
  launcher="$HOME/Desktop/AbbasBuddy.desktop"
  {
    echo "[Desktop Entry]"
    echo "Type=Application"
    echo "Name=Abbas Buddy"
    echo "Comment=Open Abbas Buddy — paste a link and download"
    printf 'Exec="%s/scripts/start-abbas-buddy.sh"\n' "$ROOT"
    echo "Terminal=true"
    echo "Categories=Utility;"
  } > "$launcher" && chmod +x "$launcher" \
    && echo "Desktop launcher created: Abbas Buddy" \
    || echo "Could not create the desktop launcher; use ./scripts/start-abbas-buddy.sh"
fi

echo
echo "Downloads will go to: $HOME/Downloads/Abbas Buddy"
echo "From now on, just open Abbas Buddy from the desktop launcher"
echo "(or ./scripts/start-abbas-buddy.sh): it opens in your browser"
echo "already connected — no code to type."
echo "  1. Paste a link   2. Choose quality   3. Download"
echo
echo "Upgrading from ScreenVault? Settings/history move automatically"
echo "from ~/.screenvault to ~/.abbas-buddy; old Downloads/ScreenVault"
echo "files are left untouched."
echo

if [ -n "$NO_START" ]; then
  echo "Done. Open Abbas Buddy when you are ready: ./scripts/start-abbas-buddy.sh"
elif [ -t 0 ] && [ -t 1 ]; then
  echo "Done. Abbas Buddy is opening — paste a link and download."
  exec "$ROOT/scripts/start-abbas-buddy.sh"
else
  # Non-interactive run: do not hang waiting; tell the user the one command.
  echo "Done. Open Abbas Buddy with: ./scripts/start-abbas-buddy.sh"
fi
