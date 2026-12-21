#!/usr/bin/env bash
# ScreenVault was renamed to Abbas Buddy (same private product).
# This old name is kept only as a wrapper so old instructions still work.
set -euo pipefail
echo "Note: ScreenVault is now called Abbas Buddy. Running install-abbas-buddy.sh..." >&2
exec "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/install-abbas-buddy.sh" "$@"
