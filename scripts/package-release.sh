#!/usr/bin/env bash
set -euo pipefail

# Package a clean Abbas Buddy release zip: abbas-buddy-v<version>.zip
# Version comes from package.json, or pass one explicitly, e.g.
#   ./scripts/package-release.sh 1.2.0   ->  abbas-buddy-v1.2.0.zip
# Excludes dependencies, build output, virtual environments, old zips,
# downloaded media, secrets (.env, tokens) and local state
# (~/.abbas-buddy / ~/.screenvault style folders, state/pairing JSON, logs).
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
VERSION="${1:-$(node -p "require('./package.json').version")}"
VERSION="${VERSION#v}"
if ! printf '%s' "$VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+([-.+][0-9A-Za-z.-]+)?$'; then
  echo "Version '$VERSION' does not look like a version (expected e.g. 1.2.0)." >&2
  exit 1
fi
python3 - "$VERSION" <<'PY'
import re
import sys
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

version = sys.argv[1]
root = Path.cwd()
out = root / f"abbas-buddy-v{version}.zip"
exclude_dirs = {
    "node_modules", ".next", ".venv", ".git", "__pycache__", ".pytest_cache",
    "downloads", "Downloads", ".abbas-buddy", ".screenvault",
    "Abbas Buddy", "ScreenVault", "options", "android-ui-preview",
}
exclude_ext = {
    ".zip", ".mp4", ".mkv", ".webm", ".mp3", ".m4a", ".part", ".tsbuildinfo",
    ".log", ".db", ".sqlite", ".sqlite3", ".pem", ".key",
}
secret_name = re.compile(r"(token|secret|credential)", re.IGNORECASE)
state_name = re.compile(
    r"^(state|pairing|settings|history|queue|downloads).*\.json$", re.IGNORECASE
)
count = 0
with ZipFile(out, "w", ZIP_DEFLATED) as archive:
    for path in sorted(root.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(root)
        if any(part in exclude_dirs for part in rel.parts):
            continue
        if path.suffix.lower() in exclude_ext:
            continue
        if path.name.startswith(".env") and path.name != ".env.example":
            continue
        if secret_name.search(path.name) or state_name.match(path.name):
            continue
        if path.suffix.lower() in {".bat", ".cmd", ".ps1", ".vbs"}:
            # Windows scripts MUST be CRLF in the zip: cmd.exe mangles
            # LF-only batch files into "'bas' is not recognized" fragments.
            data = path.read_bytes().replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
            archive.writestr(rel.as_posix(), data)
        else:
            archive.write(path, rel.as_posix())
        count += 1
print(f"Created {out} with {count} files")
PY
