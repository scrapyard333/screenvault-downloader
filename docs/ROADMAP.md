# Roadmap

Abbas Buddy (formerly ScreenVault) is Kian's private, personal downloader.
The repository keeps its original name, `scrapyard333/screenvault-downloader`.

## Step 3 — Foundation ✅

- [x] Private monorepo structure
- [x] Premium web interface shell
- [x] Resolution and quality-mode choices
- [x] Local-helper health/capabilities API
- [x] Shared contracts, CI, changelog and setup documents

## Step 4 — Pairing and analysis ✅

- [x] Pair the interface with the helper using a 6-digit code
- [x] Analyse a link: title, thumbnail, duration and channel
- [x] List real formats with resolution, FPS, size, container and codecs
- [x] Validate links and handle unavailable/private/restricted videos clearly

## Step 5 — Downloading ✅

- [x] Single-video downloads in TV MP4, maximum-quality and audio modes
- [x] Progress, speed and ETA
- [x] Pause, resume, cancel and retry
- [x] Download-folder settings and open-file/open-folder actions
- [x] Duplicate protection and persistent queue/history

## Step 6 — Complete downloader features ✅

- [x] Batch links and playlist selection
- [x] Subtitles and thumbnail options
- [x] History with search/filter and re-download
- [x] Clipboard paste button and settings
- [x] Dark/light/system appearance and plain-language help

## Step 7 — Release and updates ✅ (v1.0.0)

- [x] One-time installer and one-click starter for Windows
- [x] macOS/Linux install and start scripts
- [x] Vercel deployment preparation and documented browser limitation
- [x] Clean release zip packaging and tag-based GitHub Release workflow
- [x] Honest update check, user guide, troubleshooting and QA checklist

## v1.1.0 — Abbas Buddy + Mobile Mode ✅

- [x] Rename ScreenVault → Abbas Buddy (user-facing); repository and
      internal package names unchanged; old script names kept as wrappers
- [x] Mobile Mode: laptop + phone together on the same Wi-Fi (helper
      `0.0.0.0:8765`, screen `0.0.0.0:3000`, printed phone address + QR code
      in Settings and on the helper landing page)
- [x] Multi-device pairing: each device pairs with its own 6-digit code
      shown only on the laptop; revoking one device does not affect others
- [x] Save to phone for finished downloads
- [x] PWA install (Add to Home Screen) on the phone
- [x] `ABBAS_BUDDY_*` environment variables with legacy `SCREENVAULT_*`
      fallbacks; state migration `~/.screenvault` → `~/.abbas-buddy`;
      default download folder `Downloads/Abbas Buddy`
- [x] Optional Private-network-only Windows Firewall helper script
      (never run automatically)
- [x] Mobile setup/troubleshooting/QA documentation

## v1.2.0 — Simple Mode

Goal: install once → double-click Abbas Buddy → browser opens already
connected → 1. Paste a link 2. Choose quality 3. Download. Phone: scan the
QR code in Settings (same Wi-Fi) → opens already connected. No code typing
in the normal flow.

- [x] Invisible connecting: laptop auto-connect over loopback
      (`POST /connect/auto`), phone via QR secret (`POST /connect/qr`,
      30-minute expiry, `GET /mobile/qr.svg` + `/mobile/connect-url`),
      per-device tokens kept quietly; manual 6-digit code only under
      Settings → Advanced
- [x] 3-step interface (Paste → Quality → Download) with friendly
      "Not started yet" state instead of "Helper offline" + pairing form
- [x] Installers open Abbas Buddy automatically when done; desktop
      shortcut/launcher points at the start script
- [x] Start scripts start only what is missing (already-running opens the
      browser, no duplicates), wait for health with friendly timeout /
      port-busy errors, print simple status + phone QR hint, no code
- [x] Safe stop scripts (only Abbas Buddy's own processes)
- [x] Docs rewritten around the simple flow; release packaging produces
      `abbas-buddy-v1.2.0.zip`
- [ ] On-device QA per `docs/QA_CHECKLIST.md` (fresh install opens
      connected, browser restart stays connected, phone QR, laptop+phone
      together, revoke, Advanced code) on the real laptop + phone

## Future ideas

- [ ] Away-from-home access via a private tunnel (for example Tailscale-style
      private networking) — never public port forwarding or internet exposure
- [ ] Native Android app / share-sheet integration ("share to Abbas Buddy")
- [ ] Signed desktop installer
- [ ] Secure-local connection for the Vercel-hosted screen
- [ ] More subtitle languages and audio formats
