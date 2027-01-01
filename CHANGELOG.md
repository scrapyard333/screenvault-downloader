# Changelog

All notable changes to Abbas Buddy (formerly ScreenVault) will be documented
here. The private repository keeps its original name,
`scrapyard333/screenvault-downloader`, and internal package names are
unchanged.

The format follows Keep a Changelog, and the project uses semantic versioning.

## [Unreleased]

## [1.8.0] - 2027-01-01

- Android wonderful UI, locked combined A+B design exactly as approved:
  navy premium header with orange glow, founder circular portrait and
  "Your video, in the quality your screen deserves." headline, cream
  body, paste link + navy clipboard button, quality cards (1080p
  "Best for TV" peach selected), TV-compatible MP4 "★ Recommended"
  card, big orange "3 · Download", white bottom navigation
  (Home/Queue/History/Settings/Help). Queue, history, settings and
  help restyled to match. Download and TV-safe audio logic unchanged
  from v1.7.0.

## [1.7.0] - 2027-01-01

- TV audio, final structural fix: there is no longer any mode that can
  produce a silent-on-TV file. "Maximum quality" previously made
  MKV + Opus/AV1/VP9 (plays on laptop/phone, silent/refused on TV) and
  a saved Maximum setting carried that into every download; it is now
  "Maximum quality (TV-safe MP4)", the highest strict H.264 + AAC-LC
  MP4. Exact-format picks and every retry level are bound by the same
  rule on Windows and Android.
- Every finished download (all modes) is normalised and then probed:
  exactly one H.264 Baseline/Main/High level<=4.1 yuv420p <=1080p
  <=30fps video stream + one AAC-LC 48kHz stereo audio stream, moov
  first (faststart). Audio is always re-encoded to AAC-LC; video is
  copied only when already strict-safe, otherwise re-encoded.
  Subtitles/thumbnail are sidecar files, never embedded (embedded
  mov_text/attached-picture streams and moov-at-end made some TVs
  drop audio). A file that fails the strict probe is never completed.
- Android: same strict selection in Maximum, no embedded subtitles,
  post-download FFmpeg normalisation + MediaExtractor verification
  before saving to Downloads.
- Windows installer: verifies ffprobe as well as ffmpeg, helper finds
  winget-installed FFmpeg even with a stale PATH, upgrade purges stale
  caches, and setup self-checks the TV-safe conversion.

## [1.6.1] - 2026-12-29

- TV audio guarantee, audited end to end: TV mode now selects strictly
  H.264 + AAC-LC (no MP4-container fallback that could hide AV1/VP9/Opus,
  no silent exact-format fallback). Windows probes every TV download with
  ffprobe and repairs any non-AAC audio / non-H.264 video in place before
  marking it complete; a file with no audio is never marked complete.
  Android forces AAC-LC stereo 48kHz at merge with faststart. Helper and
  contracts version strings corrected to match the release.

## [1.6.0] - 2026-12-27

- TV audio fix: TV-compatible MP4 now forces AAC audio in the exact-resolution
  path and at every retry level on Windows and Android. Previously unrestricted
  best audio (usually Opus) could be merged into the MP4, which laptops/phones
  play but TVs/LCDs show with no sound. Video stream and resolution unchanged.
- Android interface redesign: founder-branded gradient header, clear quality
  mode cards with plain-language descriptions, recommended 1080p marked.
- Windows setup: Deno install is now truly best-effort; if it fails, setup
  continues with Node.js instead of stopping.
- README corrected to the simple Windows zip route.

## [1.5.0] - 2026-12-22

- Complete Windows product: installs to a permanent location, double-click installer, uninstall option. Zip/extracted folder can be deleted safely after setup.

## [1.4.1] - 2026-12-22

- Fixed PowerShell syntax error in installer Deno check.

## [1.4.0] - 2026-12-22

- Final revision: preview/analysis now tries every invisible method (clients, impersonation, PO token, JS runtime, then your own signed-in browser session automatically) before giving up.
- Download no longer needs preview: paste link, choose quality (1080p TV MP4 default), press Download. Preview failure never blocks downloading.
- Sign-in/bot/age responses retry across all methods; only private, deleted, region/copyright-blocked videos fail with a simple message.
- Installer verifies Deno runs, retries the YouTube access helper build, and prints an engine-ready self-check.

## [1.3.2] - 2026-12-22

- Official Abbas Buddy founder sketch icon (Option 1, chosen by Kian) applied to the desktop shortcut, app header, favicon and PWA icons. Includes the v1.3.1 download-engine reliability fix.

## [1.3.1] - 2026-12-22

### Fixed
- YouTube downloads refused with HTTP 403 ("YouTube temporarily refused the
  download") even though analysis worked. Root causes: no JavaScript runtime
  named for yt-dlp's challenge solver, missing yt-dlp-ejs/curl-cffi extras,
  no PO-token provider, and a single forced format with no fallback.
- Engine now: yt-dlp[default,curl-cffi] + bgutil PO-token plugin, Deno
  installed by setup (Node named explicitly as fallback), PO-token script
  prepared invisibly by the installer (best-effort), and one job silently
  tries up to six strategies (default, Chrome impersonation, TV/mobile
  player clients, format fallback down to 720p) showing only
  "Trying another way...". Subtitle/thumbnail failures never fail the video.
- Analysis and download share identical engine options.
- Detailed per-job log in ~/.abbas-buddy/logs for diagnosis.
- Settings gains one "Update download engine" button; setup always upgrades
  the engine to the latest release.
- Honest limits remain: private, age-restricted, region-blocked or
  sign-in-only videos cannot be downloaded.

## [1.3.0] - 2026-12-22

### Fixed

- **Windows launcher completely rebuilt - one icon, no terminal.** The
  `.bat` files shipped with LF-only line endings, which `cmd.exe` mangles
  into fragments (`'~dp0.."' is not recognized`, `'bas'...`,
  `'eck_helper'...`), so Abbas Buddy never opened and re-running the
  installer caused npm `ENOTEMPTY` conflicts. All `.bat`/`.cmd`/`.ps1`/
  `.vbs` files now have CRLF endings, enforced by `.gitattributes`, and
  the release zip is byte-checked for CRLF.
- The desktop shortcut is now exactly one **Abbas Buddy** icon (proper
  multi-size `.ico`) that runs a hidden launcher (`wscript.exe` +
  `scripts/AbbasBuddy.vbs` + `scripts/Launch-AbbasBuddy.ps1`): no
  terminal window appears, the engine/screen start hidden in the
  background only if missing (single-instance, never duplicates), and
  the browser opens directly, already connected. A message box appears
  only on real failure, with logs in `~/.abbas-buddy/logs`.
- **Installer is safe to re-run**: it stops a running Abbas Buddy first,
  skips `npm ci` when packages already match `package-lock.json`, and
  retries once with a clean `node_modules` on conflict - no more
  `ENOTEMPTY` from running it again.
- Stop without a terminal: **Start Menu > Abbas Buddy > Stop Abbas
  Buddy** (hidden). The desktop keeps only the one Abbas Buddy icon.

### Changed

- **Laptop standalone**: this version is for the laptop only. QR/phone
  joining is removed from the installer, Settings and Help; the engine
  and screen bind to `127.0.0.1` only. Mobile will be its own separate
  Abbas Buddy app later - each device works by itself.

## [1.2.1] - 2026-12-22

### Fixed

- **Windows installer Python detection**: on Windows 10 the installer
  could say "Python found" when only the Microsoft Store `python` stub was
  present, then fail while creating `.venv` with "Python was not found;
  run without arguments to install from the Microsoft Store..." and a
  `.venv\Scripts\python.exe` ObjectNotFound error. The installer now
  verifies a real Python 3.11+ actually runs (Python launcher, PATH, and
  the usual install folders; Store stubs are rejected), installs Python
  3.12 with winget when needed, refreshes PATH from the registry in the
  same window after Python/FFmpeg/Node.js installs, verifies FFmpeg,
  Node.js and npm really run, recreates a half-created `.venv`, quotes
  paths containing spaces, and otherwise asks you to close/reopen
  PowerShell and re-run instead of showing a stack trace. The start
  script also refreshes PATH so the desktop shortcut works right after
  a first install.

## [1.2.0] - 2026-12-22

### Changed

- **Simple Mode**: no codes in the normal flow. Install once, double-click
  the **Abbas Buddy** shortcut, and the browser opens **already connected**
  — then 1. Paste a link 2. Choose quality 3. Download. The installers now
  open Abbas Buddy automatically when they finish ("Done. Abbas Buddy is
  opening — paste a link and download").
- The laptop browser connects invisibly over loopback
  (`POST /connect/auto`, loopback only); each device quietly keeps its own
  token, so restarting the browser or Abbas Buddy stays connected.
- The phone connects by scanning the QR code in **Settings** on the laptop
  (same Wi-Fi). The QR link carries a short-lived secret
  (`POST /connect/qr`, 30-minute expiry; QR served by `GET /mobile/qr.svg`
  and `GET /mobile/connect-url` to loopback/authenticated clients only)
  and the phone opens already connected. An expired scan just needs a
  fresh QR code.
- Start scripts (`Start-AbbasBuddy.bat`, `start-abbas-buddy.sh`) check
  whether the helper (`127.0.0.1:8765/health`) and screen
  (`127.0.0.1:3000`) are already running and start only what is missing —
  double-clicking again prints "Abbas Buddy is already running — opening
  it for you" instead of causing a conflict. They wait for readiness with
  a timeout and friendly errors (including "port busy" when another app
  holds 3000/8765), print simple status with the phone QR hint and phone
  address when detectable, and never print a code. Helper still binds
  `0.0.0.0:8765` via `ABBAS_BUDDY_HOST`; screen on `0.0.0.0:3000`.
- The 6-digit code is demoted to an Advanced fallback under
  **Settings → Advanced** (documented in the user-guide appendix). It is
  no longer shown in the start output or needed on laptop or phone.
- Docs rewritten around the simple flow: README, user guide, any-device
  and other-laptop setup, troubleshooting ("Not started yet", QR expired,
  phone can't reach, already running, port busy), QA checklist,
  architecture security notes, roadmap and release guide.

### Added

- `scripts/Stop-AbbasBuddy.bat` (+ `Stop-AbbasBuddy.ps1`) and
  `scripts/stop-abbas-buddy.sh`: stop only processes that provably belong
  to Abbas Buddy (command line / working directory); other apps using
  ports 3000/8765 are left alone.
- macOS/Linux installer creates a desktop launcher pointing at the start
  script and opens Abbas Buddy when done (skipped safely for
  non-interactive runs; `--no-start` / `-NoStart` opts out).
- Release packaging accepts an explicit version
  (`./scripts/package-release.sh 1.2.0`,
  `package-release.ps1 -Version 1.2.0`) and otherwise reads `package.json`;
  either way the zip is `abbas-buddy-v1.2.0.zip`, matching the
  `abbas-buddy-v*.zip` glob in `.github/workflows/release.yml`.

### Migration notes

- Nothing to redo: existing connections, settings, queue and history are
  kept. After updating, run the installer once (it opens Abbas Buddy
  already connected) and scan the Settings QR code to add the phone.
- Still home-Wi-Fi only: never forward ports 3000/8765 on the router or
  expose Abbas Buddy to the internet.

## [1.1.0] - 2026-12-22

### Changed

- Renamed the product from ScreenVault to **Abbas Buddy** everywhere the user
  sees it: interface, desktop shortcut, installers/starters, docs and
  release zip (`abbas-buddy-v1.1.0.zip`). The repository name and internal
  package names (`@screenvault/web`, `screenvault-helper`, …) stay the same.
- Old ScreenVault-named scripts (`Install-ScreenVault.ps1`,
  `Start-ScreenVault.bat`, `install-screenvault.sh`,
  `start-screenvault.sh`) are now thin wrappers that delegate to the new
  Abbas Buddy scripts, so old instructions and shortcuts still work.
- Helper environment variables renamed to `ABBAS_BUDDY_*`
  (`ABBAS_BUDDY_HOST`, `ABBAS_BUDDY_HELPER_PORT`, …); the legacy
  `SCREENVAULT_*` names are still read as fallbacks.
- Default download folder is now `Downloads/Abbas Buddy`. Existing files in
  `Downloads/ScreenVault` are left untouched.

### Added

- **Mobile Mode**: laptop and phone work together on the same Wi-Fi. The
  start scripts run the helper on `0.0.0.0:8765` and the screen on
  `0.0.0.0:3000`, print the laptop address (`http://localhost:3000`) and
  the phone address (`http://<laptop-LAN-IP>:3000`), and there is a QR code
  in Settings and on the helper landing page (shown on the laptop only).
  The laptop is the engine; the phone is a controller.
- **Multi-device pairing**: laptop and phone each pair with their own
  6-digit code, shown only on the laptop (helper window / landing page). A
  fresh code is issued after each pairing, and revoking one device does not
  affect the other.
- **Save to phone**: copy a finished download from the laptop onto the
  phone from the phone interface.
- **PWA**: install Abbas Buddy to the phone home screen from the browser.
- Optional `scripts/Allow-AbbasBuddy-Firewall.ps1`: adds Private-network-only
  Windows Firewall rules for ports 3000/8765 (idempotent, removable with
  `-Remove`). It is never run automatically; the starter only mentions it.
- Mobile sections in the user guide, any-device setup guide,
  troubleshooting (firewall prompt, AP/client isolation, wrong Wi-Fi,
  expired/new pairing codes, phone cannot reach laptop, revoke a device)
  and QA checklist.

### Migration notes

- Pairing, settings, queue and history move automatically from
  `~/.screenvault` to `~/.abbas-buddy` on first run; nothing needs to be
  re-paired because of the rename alone.
- Re-run the installer once after updating to get the **Abbas Buddy**
  desktop shortcut (the old ScreenVault shortcut is removed by the
  installer) and the new `Downloads/Abbas Buddy` folder.
- Mobile Mode is home-Wi-Fi only. Never forward ports 3000/8765 on the
  router or expose Abbas Buddy to the internet; away-from-home access would
  need a future private tunnel.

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
