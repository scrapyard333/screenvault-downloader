# Changelog

All notable changes to ScreenVault Downloader will be documented here.

The format follows Keep a Changelog, and the project uses semantic versioning.

## [Unreleased]

## [1.0.0] - 2026-12-22

### Added

- Complete downloading with yt-dlp and FFmpeg: TV-compatible MP4,
  maximum-quality MKV merge and audio-only M4A
- Persistent queue and history with progress, speed, ETA, pause, resume,
  cancel, retry, duplicate protection and open file/folder
- Batch links, playlist selection, clipboard paste and rights confirmation
- Settings for download folder, defaults and simultaneous downloads
- Guided plain-language interface with Download, Queue, History, Settings and
  Help views in light, dark and system appearance
- One-time Windows installer with desktop shortcut, one-click starter, and
  macOS/Linux install/start scripts
- Helper landing page, honest update check, clean release packaging and
  tag-based GitHub Release workflow
- User guide, any-device setup guide, troubleshooting, release guide and QA
  checklist

## [0.2.0] - 2026-12-22

### Added

- Secure pairing with a 6-digit code that expires after 10 minutes, allows at
  most five incorrect attempts, and stores only a SHA-256 hash of the token
- Authenticated YouTube analysis for single videos and playlists
- Real format list with resolution, FPS, size, container, codecs and
  TV-compatible MP4 detection
- Helper connection, pairing, analysis preview and format-selection UI
- Private-network CORS preflight support for an allowed future Vercel origin

## [0.1.0] - 2026-12-21

### Added

- Private monorepo structure for the web interface and local helper
- Premium Next.js interface shell with resolution and quality-mode choices
- Shared TypeScript contracts for resolutions, modes and helper status
- Python helper health and capabilities endpoints
- Architecture, roadmap and other-laptop setup documentation
- GitHub Actions CI and Dependabot configuration
