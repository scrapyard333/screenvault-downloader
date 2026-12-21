# Changelog

All notable changes to ScreenVault Downloader will be documented here.

The format follows Keep a Changelog, and the project uses semantic versioning.

## [Unreleased]

### Planned

- Download queue with progress controls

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
