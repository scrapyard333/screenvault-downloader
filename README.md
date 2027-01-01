<div align="center">

<img src="branding/abbas-buddy-logo-frameless.png" alt="Abbas Buddy founder sketch icon" width="160" />

# Abbas Buddy

### Paste a link. Choose quality. Download.

**A personal, cross-platform video downloader for Windows and Android — built to be simple enough for anyone, and reliable enough for everyday use.**

[![Version](https://img.shields.io/badge/version-1.8.0-orange)](#releases)
[![Windows](https://img.shields.io/badge/Windows-10%2F11-0078D6?logo=windows&logoColor=white)](#windows)
[![Android](https://img.shields.io/badge/Android-8%2B-3DDC84?logo=android&logoColor=white)](#android)
[![Website](https://img.shields.io/badge/website-live-000000?logo=vercel&logoColor=white)](https://website-ruddy-chi-60.vercel.app/)
[![Tests](https://img.shields.io/badge/helper_tests-79_passing-brightgreen)](#quality--verification)

**[🌐 Live Website](https://website-ruddy-chi-60.vercel.app/)** ·
**[⬇ Download](#download)** ·
**[✨ Features](#features)** ·
**[🏗 Architecture](#architecture)** ·
**[🛠 Tech Stack](#tech-stack)**

</div>

---

## Overview

**Abbas Buddy** is a complete personal product that grew from a real problem: saving
videos in the best quality that still plays everywhere — TV, LCD, older Dell
screens, laptop and phone — without complexity, conflicts, or technical knowledge.

It ships as **one product with two independent apps** plus a product website:

| Platform | Experience |
| --- | --- |
| **Windows** | Double-click the desktop icon → Abbas Buddy opens in the browser, already ready. No terminals, no pairing codes. |
| **Android** | A standalone native app. Paste a link, or Share directly from YouTube to Abbas Buddy. No laptop, no QR code. |
| **Website** | Product page with downloads, complete installation guides, how-to-use and troubleshooting, deployed on Vercel. |

Each device works **completely by itself**. There is no device pairing, no
account, and no cloud service in the middle — downloads happen on the user's own
device and stay there.

> **Design principle:** every technical complexity is handled invisibly.
> The user only ever does three things: **1 · Paste link → 2 · Choose quality → 3 · Download.**

## Download

Visit the **[Abbas Buddy website](https://website-ruddy-chi-60.vercel.app/#download)**
for the Windows and Android downloads with step-by-step installation guides.

### Windows

1. Click **Download for Windows** — one zip file (about 5 MB) downloads.
2. Right-click the zip, choose **Extract All**, open the extracted folder and
   double-click **Install Abbas Buddy**, then click **Run** if Windows asks.
3. Wait for the one-time setup to finish by itself (keep internet on). It
   creates the founder-icon desktop shortcut and opens Abbas Buddy.
4. After setup, delete the zip and extracted folder freely; Abbas Buddy
   lives in its own permanent location (`%LOCALAPPDATA%\AbbasBuddy\app`).
5. Every day after that: double-click the **Abbas Buddy** desktop icon.

### Android

1. Click **Download for Android** — `AbbasBuddy.apk` downloads directly to
   the phone, ready to install. Tap it.
2. Allow **Install unknown apps** once, then tap **Install**.
3. Open Abbas Buddy, paste a link (or Share from YouTube), choose quality, download.

## Features

- **Every quality** — 2160p, 1440p, **1080p (recommended)**, 720p, 480p, 360p and audio-only
- **TV-compatible MP4** — H.264 video + AAC audio that plays on TVs, LCDs and older screens, plus a maximum-quality mode
- **Automatic reliability** — if one download method is refused, Abbas Buddy quietly tries other strategies by itself; the user never sees login/access/resolution errors for public videos
- **Direct download** — preview is optional and never blocks downloading; best available quality at or below the chosen resolution is selected automatically
- **Queue & history** — progress, speed and ETA, pause / resume / cancel / retry, searchable history
- **Playlists & batch links** on Windows; **Share-to-Abbas-Buddy** from YouTube on Android
- **Subtitles & thumbnail** options that can never fail the video download
- **Simple Mode UX** — no pairing codes, no helper screens, no terminals in daily use; plain-language help built in
- **Private by design** — everything runs locally on the user's device (`127.0.0.1` only on Windows); settings and downloads never leave the device
- **Self-maintaining** — one-click *Update download engine* in Settings, semantic versioning, changelog and GitHub releases

## Architecture

```text
┌──────────────────────────── Windows ────────────────────────────┐
│  Desktop icon → hidden single-instance launcher                  │
│      ├─ Next.js interface (127.0.0.1:3000)                       │
│      └─ Python/FastAPI local engine (127.0.0.1:8765)             │
│             └─ yt-dlp + FFmpeg → Downloads\Abbas Buddy           │
└──────────────────────────────────────────────────────────────────┘

┌──────────────────────────── Android ────────────────────────────┐
│  Kotlin + Jetpack Compose app (com.abbasbuddy.app)               │
│      └─ youtubedl-android (yt-dlp + FFmpeg on-device)            │
│             └─ MediaStore → Downloads/Abbas Buddy                │
└──────────────────────────────────────────────────────────────────┘

┌──────────────────────────── Website ────────────────────────────┐
│  Next.js product site on Vercel — downloads, guides, help        │
│  (installed apps keep working even if the website is down)       │
└──────────────────────────────────────────────────────────────────┘
```

Key engineering decisions:

- **Local-first engine instead of a cloud downloader** — avoids serverless
  file-size, timeout, bandwidth and storage limits, and keeps the product
  personal rather than a public downloading service.
- **Invisible multi-strategy retries** — current yt-dlp extras, JavaScript
  runtime (Deno/Node), PO-token provider preparation, player-client fallbacks,
  format fallback chains and an automatic own-browser-session fallback, all
  hidden behind one friendly status line.
- **No-conflict Windows launcher** — CRLF-safe scripts, hidden single-instance
  start, identity-checked ports, friendly message boxes instead of terminals,
  and an installer that is safe to re-run.
- **Shared product identity** — one name, one founder-sketch icon, one design
  language (cream / orange / navy) across Windows, Android and web.

## Tech Stack

| Area | Technology |
| --- | --- |
| Windows interface | Next.js, React, TypeScript, Tailwind CSS |
| Windows engine | Python, FastAPI, yt-dlp, FFmpeg, Deno |
| Android app | Kotlin, Jetpack Compose, youtubedl-android, FFmpeg |
| Website | Next.js, TypeScript, Vercel |
| Installer / launcher | PowerShell, VBScript, Windows shortcuts (`.ico`) |
| CI / releases | GitHub Actions (CI, Android APK build, release packaging) |
| Shared contracts | TypeScript package (`packages/contracts`) |

## Project Structure

```text
apps/
  web/        Windows interface (Next.js)
  helper/     Windows local download engine (Python/FastAPI)
  android/    Standalone Android app (Kotlin/Jetpack Compose)
  website/    Product website for Vercel (Next.js)
packages/
  contracts/  Shared TypeScript types and quality options
scripts/      Windows installer, launcher, stop/uninstall, release packaging
docs/         User guide, setup, architecture, troubleshooting, QA, product plan
branding/     Founder sketch icon and brand assets
```

## Quality & Verification

- **79 automated tests** for the Windows download engine (strategy ladder,
  format fallbacks, error classification, queue behaviour, security boundaries)
- Web and website: **lint clean, typecheck and production builds pass**
- Windows scripts verified with a real PowerShell parser; batch files byte-checked
  for CRLF line endings
- Android APK built by GitHub Actions on every Android change
- Live-tested on Windows 10: install, desktop-icon launch and real downloads

## Releases

Semantic versioning with a maintained [CHANGELOG](CHANGELOG.md).
Current release: **v1.8.0** — complete Windows product, standalone Android app
and product website.

## Documentation

- [User Guide](docs/USER_GUIDE.md) · [Setup on another laptop](docs/SETUP_OTHER_LAPTOP.md)
- [Architecture](docs/ARCHITECTURE.md) · [Troubleshooting](docs/TROUBLESHOOTING.md)
- [Product Plan](docs/PRODUCT_PLAN.md) · [QA Checklist](docs/QA_CHECKLIST.md)
- [Android app guide](apps/android/README.md) · [Website guide](apps/website/README.md)

## Responsible Use

Abbas Buddy is a personal product, shared with people who request it. Please only
download videos you own or have permission to save, for your own personal use.
Private, deleted, or region/copyright-blocked videos cannot be downloaded, and
the product does not bypass DRM, paywalls or other access controls.

## Author

Built by **Kian** ([@scrapyard333](https://github.com/scrapyard333)) — part of a
public portfolio of development projects. The repository keeps its original
name, `screenvault-downloader`, from the project's first version; the product
was renamed to **Abbas Buddy** at v1.1.0.

<div align="center">

**Abbas Buddy** · Paste a link. Choose quality. Download. ·
[website-ruddy-chi-60.vercel.app](https://website-ruddy-chi-60.vercel.app/)

</div>
