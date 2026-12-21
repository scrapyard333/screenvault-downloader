# ScreenVault Downloader

ScreenVault is Kian's private, personal video downloader. It is one product
that runs on his own device: a friendly browser screen plus a private helper
that does the downloading locally. It is not a public downloading service.

## Start here (Windows)

1. Unzip ScreenVault somewhere permanent.
2. Open PowerShell in the folder and run once:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\Install-ScreenVault.ps1
   ```

3. Double-click the **ScreenVault** desktop shortcut.
4. Type the helper window's 6-digit code into the browser page and click
   **Pair**.
5. Paste a link, choose quality, tick the permission box, and download.

Full plain-language instructions: [`docs/USER_GUIDE.md`](docs/USER_GUIDE.md).
Setup on Windows, macOS or Linux: [`docs/SETUP_ANY_DEVICE.md`](docs/SETUP_ANY_DEVICE.md).
Problems: [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md).

## What it does

- Single videos, batch links and playlist selection
- Preview with thumbnail, title, channel, duration and real formats
- 2160p, 1440p, 1080p, 720p, 480p and 360p maximum-resolution choices
- **TV-compatible MP4** (H.264 + AAC) for TVs, LCDs and older Dell screens
- **Maximum quality** and **audio-only M4A** modes
- Subtitles and thumbnail/metadata embedding options
- Queue with progress, speed, ETA, pause, resume, cancel and retry
- Duplicate protection, history with search, and open file/folder
- Settings for download folder, defaults and simultaneous downloads
- Light, dark and system appearance; plain-language Help/FAQ
- Secure 6-digit pairing; helper listens only on `127.0.0.1`
- Update check that reports honestly when the private repo cannot be read

Only save videos you own or have permission/a licence to save offline.
ScreenVault does not bypass DRM, paywalls, private-video access controls or
other access restrictions.

## How it works

- **`apps/web`** — Next.js interface. Runs locally with the helper, or can be
  deployed to Vercel (see the browser limitation in the setup guide).
- **`apps/helper`** — Python/FastAPI helper using `yt-dlp` and FFmpeg. It
  analyses, downloads, merges and saves files directly on the device.
- **`packages/contracts`** — shared TypeScript types.
- **`scripts/`** — one-time installers, one-click starters and release
  packaging for Windows, macOS and Linux.
- **`docs/`** — user guide, setup, troubleshooting, architecture, roadmap,
  release guide and QA checklist.

Files stay on the device. Pairing, settings, queue and history are stored
under `~/.screenvault/`; downloads go to `Downloads/ScreenVault` by default.

## Current status

`v1.0.0`: complete personal product — pairing, analysis, downloading, queue,
batch/playlists, history, settings, help, easy setup and release packaging.

## Versioning

Semantic versioning. Changes are recorded in [`CHANGELOG.md`](CHANGELOG.md);
pushing a `v*` tag builds a clean release zip and publishes a private GitHub
Release. See [`docs/RELEASE.md`](docs/RELEASE.md).
