#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
VERSION="$(node -p "require('./package.json').version")"
python3 - "$VERSION" <<'PY'
import sys
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

version = sys.argv[1]
root = Path.cwd()
out = root / f"screenvault-v{version}.zip"
exclude_dirs = {"node_modules", ".next", ".venv", ".git", "__pycache__", ".pytest_cache", "downloads"}
exclude_ext = {".zip", ".mp4", ".mkv", ".webm", ".mp3", ".m4a", ".part", ".tsbuildinfo"}
count = 0
with ZipFile(out, "w", ZIP_DEFLATED) as archive:
    for path in sorted(root.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(root)
        if any(part in exclude_dirs for part in rel.parts):
            continue
        if path.suffix in exclude_ext:
            continue
        if path.name.startswith(".env") and path.name != ".env.example":
            continue
        archive.write(path, rel.as_posix())
        count += 1
print(f"Created {out} with {count} files")
PY
