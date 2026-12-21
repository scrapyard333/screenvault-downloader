# ScreenVault Downloader

ScreenVault is Kian's private, personal video downloader. It is not a public
downloading service.

The product has two parts:

- **`apps/web`** — a Next.js interface intended for Vercel.
- **`apps/helper`** — a private Python helper installed only on Kian's other
  laptop. It will perform analysis, downloading, merging and file management
  locally with `yt-dlp` and FFmpeg.

This separation keeps large files on the laptop, avoids Vercel serverless
timeouts/storage/bandwidth limits, and prevents the public web interface from
becoming a shared downloading service.

## Planned experience

- Paste one link, several links or a playlist
- Preview title, thumbnail, duration and channel
- Choose 2160p, 1440p, 1080p, 720p, 480p, 360p or another available size
- See FPS, estimated size, container and codecs before downloading
- **TV-compatible MP4** mode: highest suitable H.264 video with AAC audio
- **Maximum quality** mode for the highest available stream
- Audio-only, subtitles and thumbnail options
- Queue with progress, speed, ETA, pause, resume, cancel and retry
- History, download-folder settings and update notifications

Only save videos you own or have permission/a licence to save offline.
ScreenVault does not bypass DRM, paywalls, private-video access controls or
other access restrictions.

## Repository layout

```text
apps/
  web/       Next.js interface for Vercel
  helper/    Private Python helper for Kian's other laptop
packages/
  contracts/ Shared TypeScript types for web/helper messages
docs/        Architecture, roadmap and other-laptop setup notes
scripts/     Windows setup/start helpers
```

## Current status

`v0.2.0`: secure pairing between the web interface and the helper running on
Kian's other laptop, plus authenticated real link analysis. The helper prints a
6-digit code that expires after 10 minutes; analysis shows video/playlist
metadata and the real available formats, including TV-compatible MP4 choices.

Next step: downloading with progress, pause, resume, cancel and retry.

## Versioning

ScreenVault uses semantic versioning. User-visible changes go in
[`CHANGELOG.md`](CHANGELOG.md), and stable builds will be published as GitHub
Releases so the helper can check for updates.
