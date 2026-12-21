# Release guide

Abbas Buddy (formerly ScreenVault) uses semantic versions. `1.0.0` was the
first complete personal product release; `1.1.0` is the Abbas Buddy rename
plus Mobile Mode; `1.2.0` is Simple Mode (install once, double-click,
already connected — no codes in the normal flow). The private repository
keeps its original name, `scrapyard333/screenvault-downloader`.

## Before tagging (example: v1.2.0)

1. Update the version to `1.2.0` in `package.json`, `apps/web/package.json`,
   `packages/contracts/package.json`, `apps/helper/pyproject.toml` and
   `apps/helper/src/screenvault_helper/__init__.py` (internal names stay
   `screenvault*` — only the version number changes).
2. Add the release notes to `CHANGELOG.md` under `## [1.2.0] - <date>`
   (Simple Mode auto-connect, QR connect, start/stop script behaviour,
   migration notes).
3. Run the checks:

   ```bash
   npm run lint:web
   npm run typecheck
   npm run build:web
   cd apps/helper && python -m pytest
   bash -n scripts/install-abbas-buddy.sh scripts/start-abbas-buddy.sh \
           scripts/stop-abbas-buddy.sh scripts/package-release.sh \
           scripts/install-screenvault.sh scripts/start-screenvault.sh
   ```

4. Build a clean zip locally if wanted:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\package-release.ps1
   ```

   or `./scripts/package-release.sh`. The version is read from
   `package.json`, or pass it explicitly
   (`./scripts/package-release.sh 1.2.0` /
   `package-release.ps1 -Version 1.2.0`). The zip is named
   `abbas-buddy-v<version>.zip` (for example `abbas-buddy-v1.2.0.zip`) and
   excludes dependencies, virtual environments, build output, old zips,
   secrets (`.env`, tokens), local state (`~/.abbas-buddy` /
   `~/.screenvault` style folders, state/pairing JSON, logs) and downloaded
   media. Spot-check the zip contents before publishing.

5. Walk through `docs/QA_CHECKLIST.md` on the real laptop + phone,
   especially Simple Mode: fresh install opens connected with no code,
   browser restart stays connected, phone QR opens connected, laptop+phone
   together, revoke a device, and the Advanced code still works.

## Tag and publish

```bash
git add -A
git commit -m "release: Abbas Buddy v1.2.0"
git push
git tag v1.2.0
git push origin v1.2.0
```

Pushing a `v*` tag runs `.github/workflows/release.yml`, which builds the
clean `abbas-buddy-v<version>.zip` (its `abbas-buddy-v*.zip` glob matches
`abbas-buddy-v1.2.0.zip`) and attaches it to a GitHub Release. The
repository stays private, so only signed-in authorised users can download
it.

## Updating an installed copy

Download the new release zip, unzip it over the old folder (or pull with
Git), then run the installer once more
(`powershell -ExecutionPolicy Bypass -File .\scripts\Install-AbbasBuddy.ps1`
on Windows). It opens Abbas Buddy already connected when it finishes — no
code to type; scan the Settings QR code to add the phone. Connections,
settings, queue and history are stored outside the project folder and are
kept (migrated automatically from `~/.screenvault` to `~/.abbas-buddy`).
The installer creates the **Abbas Buddy** desktop shortcut and removes the
old ScreenVault one; old files in `Downloads/ScreenVault` are left
untouched, and new downloads go to `Downloads/Abbas Buddy`.
