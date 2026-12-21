#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [ ! -x apps/helper/.venv/bin/screenvault-helper ]; then
  echo "ScreenVault is not set up yet. Run ./scripts/install-screenvault.sh first."
  exit 1
fi

if [ ! -f apps/web/.next/BUILD_ID ]; then
  npm ci
  npm run build:web
fi

cleanup() {
  kill "${HELPER_PID:-}" "${WEB_PID:-}" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

echo "Starting the private helper. Keep this terminal open."
echo "The helper prints your 6-digit pairing code below."
(cd apps/helper && .venv/bin/screenvault-helper) &
HELPER_PID=$!

npm run start --workspace=@screenvault/web &
WEB_PID=$!

sleep 5
if command -v open >/dev/null 2>&1; then
  open http://localhost:3000 || true
elif command -v xdg-open >/dev/null 2>&1; then
  xdg-open http://localhost:3000 || true
fi

echo "Open http://localhost:3000 if your browser did not open."
echo "Press Ctrl+C to stop ScreenVault."
wait
