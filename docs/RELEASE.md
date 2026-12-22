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

4. Visitor downloads are ready-to-install files, never zip files:
   `AbbasBuddySetup.exe` (Windows, Inno Setup - see
   `installer/AbbasBuddy.iss`) and `AbbasBuddy.apk` (Android). GitHub
   Actions builds both; do not publish a zip as the website download.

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

Pushing a `v*` tag creates the GitHub Release and the Windows Installer /
Android APK workflows attach `AbbasBuddySetup.exe` and `AbbasBuddy.apk`
directly to it. Website buttons point at those release assets (or the
`NEXT_PUBLIC_*_DOWNLOAD_URL` overrides in Vercel).

## Updating an installed copy

Download the new `AbbasBuddySetup.exe` and double-click it once (nothing
to unzip). It opens Abbas Buddy already connected when it finishes. Connections,
settings, queue and history are stored outside the project folder and are
kept (migrated automatically from `~/.screenvault` to `~/.abbas-buddy`).
The installer creates the **Abbas Buddy** desktop shortcut and removes the
old ScreenVault one; old files in `Downloads/ScreenVault` are left
untouched, and new downloads go to `Downloads/Abbas Buddy`.
