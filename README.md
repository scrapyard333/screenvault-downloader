# Abbas Buddy

**Abbas Buddy** is Kian's personal video downloader. This version is the
**laptop version**: it works completely by itself on your laptop. No
phone, no QR code, no connecting devices together. (Mobile will be its
own separate Abbas Buddy app later; each device works by itself.)

## Use it (Windows laptop)

1. **One-time setup** (only once): extract the zip and double-click
   **Install Abbas Buddy**. No PowerShell needed. The installer copies
   Abbas Buddy to its permanent home
   (`%LOCALAPPDATA%\AbbasBuddy\app`), creates the desktop icon, and
   opens Abbas Buddy for you. After setup you may **delete the zip and
   the extracted folder safely** - Abbas Buddy, your settings and your
   downloaded videos are kept separately.

2. **Every day after that**: double-click the **Abbas Buddy** icon on
   your desktop. That is all. No terminal opens - your browser opens
   Abbas Buddy directly, already connected.

3. **Download**: 1. Paste a link  2. Choose quality (1080p +
   TV-compatible MP4 recommended)  3. Download. Files are saved in
   `Downloads\Abbas Buddy`.

Double-clicking the icon again while Abbas Buddy is running is safe: it
just opens the browser again. It never starts duplicates.

**To stop Abbas Buddy**: Start Menu > Abbas Buddy > Stop Abbas Buddy.
**To uninstall**: Start Menu > Abbas Buddy > Uninstall Abbas Buddy
(downloads and settings are kept by default).

## What it does

- Paste a YouTube link (single video, playlist, or many links at once),
  see the real available qualities, and download at 2160p / 1440p /
  1080p / 720p / 480p / 360p.
- **TV-compatible MP4** (H.264 + AAC) plays on TVs, LCDs and older Dell
  screens. Maximum-quality and audio-only modes are also available.
- Queue with progress, pause/resume/cancel/retry, history, subtitles and
  thumbnail options, download-folder setting, light/dark themes.
- Private and personal: everything runs and stays on your laptop
  (`127.0.0.1` only). Only save videos you own or have permission to
  download, for your own personal use.

## Guides

- [`docs/USER_GUIDE.md`](docs/USER_GUIDE.md) - simple user guide
- [`docs/SETUP_OTHER_LAPTOP.md`](docs/SETUP_OTHER_LAPTOP.md) - set up on
  another Windows laptop
- [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md) - if something
  looks wrong
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) - how it works inside
- [`CHANGELOG.md`](CHANGELOG.md) - version history

Version 1.5.0. Preview is optional: paste a link, choose quality, press Download. Abbas Buddy tries every method automatically, including your own signed-in browser session on your laptop when YouTube asks. Only private, deleted or region/copyright-blocked videos cannot be downloaded. The private repository keeps its original name,
`scrapyard333/screenvault-downloader`; internal package names are
unchanged so updates keep working.
