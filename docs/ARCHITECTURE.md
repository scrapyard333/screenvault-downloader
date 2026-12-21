# Architecture

Abbas Buddy (formerly ScreenVault) is private and personal. It is not
designed as a public downloading service. The repository
(`scrapyard333/screenvault-downloader`) and internal package names
(`@screenvault/web`, `screenvault-helper`, `screenvault_helper`, …) keep
their original names; only the user-facing product name changed in v1.1.0.

## Components

### Web interface (`apps/web`)

- Next.js, React, TypeScript and Tailwind CSS
- Simple Mode interface: 1. Paste a link 2. Choose quality 3. Download.
  On load it connects automatically (see the security model below), so the
  normal flow has no code to type and no pairing screen; if the helper is
  not running it says "Not started yet" instead of showing an error form
- Runs on the laptop with the helper, or deployed to Vercel
- The start scripts serve it on `0.0.0.0:3000`, so a phone on the same
  Wi-Fi can open `http://<laptop-LAN-IP>:3000` by scanning the QR code in
  Settings, which connects it automatically
- Installable as a PWA (Add to Home Screen) on the phone
- Provides the premium interface, quality choices, queue and history views,
  and **Save to phone** for copying a finished file to the phone
- Does not download or store video files on Vercel

### Local helper (`apps/helper`)

- Python and FastAPI
- Installed and run on Kian's own laptop — the laptop is the engine; the
  phone is only a controller
- Binds to `127.0.0.1:8765` by default (`ABBAS_BUDDY_HOST`, legacy
  `SCREENVAULT_HOST`; port via `ABBAS_BUDDY_HELPER_PORT`, legacy
  `SCREENVAULT_HELPER_PORT`). The start scripts set
  `ABBAS_BUDDY_HOST=0.0.0.0` (helper `0.0.0.0:8765`, screen `0.0.0.0:3000`)
  so connected devices on the home network can reach it
- Uses `yt-dlp` for analysis/downloading and FFmpeg for merging/converting
- Saves files directly to the folder Kian chooses on that laptop (default
  `~/Downloads/Abbas Buddy`)
- State (device tokens, settings, queue, history) lives in `~/.abbas-buddy`,
  migrated automatically from `~/.screenvault` on first run

### Shared contracts (`packages/contracts`)

TypeScript types shared by the interface and documented for the helper API:
resolutions, quality modes, media options, queue states and helper status.

## Multi-device / LAN security model (Simple Mode)

Simple Mode removes code-typing from the normal flow without removing the
trust boundary. The helper/screen are reachable on the **home LAN**, but
*only a device that connected through the laptop itself can use them*:
the laptop browser proves it is on the laptop (loopback), and the phone
proves it saw the laptop's screen (QR secret). Connecting is invisible —
each device then quietly keeps its own token.

- **Laptop auto-connect is loopback-only.** `POST /connect/auto` issues a
  device token only to requests arriving from `127.0.0.1`/`::1` — i.e. a
  browser on the laptop itself. LAN clients cannot use it, so reaching the
  port from the Wi-Fi is not enough to connect.
- **Phone connects via a short-lived QR secret.** The QR code in Settings
  encodes a connect URL with a secret (`?connect=…`); the phone exchanges
  it via `POST /connect/qr`. The secret expires after **30 minutes**, so a
  screenshot or an old scan stops working — scan the fresh QR code in
  Settings. The QR image and connect URL (`GET /mobile/qr.svg`,
  `GET /mobile/connect-url`) are served only to loopback or already
  authenticated clients, never to unauthenticated LAN clients.
- **Invisible per-device tokens.** Laptop browser and phone each hold
  their own bearer token (only a SHA-256 hash is stored). Restarting the
  browser or Abbas Buddy stays connected; revoking one device in Settings
  invalidates only that device's token, and a revoked phone can rejoin by
  scanning a fresh QR code.
- **Manual code is Advanced-only.** The 6-digit code still exists as a
  fallback under **Settings → Advanced**, shown only on the laptop itself,
  expiring after 10 minutes and locking after five wrong attempts. It is
  never printed by the start scripts and never shown to LAN clients.
- **Authenticated API.** Analysis, downloads, queue, settings, history and
  Save-to-phone file transfer all require a connected device's bearer
  token, on LAN exactly as on localhost. Unconnected LAN requests get
  nothing useful.
- **Private network only.** The optional Windows Firewall helper
  (`scripts/Allow-AbbasBuddy-Firewall.ps1`) creates inbound rules for ports
  3000/8765 on the **Private** profile only, and the starter tells the user
  to allow Private, never Public. Nothing is run automatically.
- **Never internet-facing.** No router port forwarding, no public firewall
  rule, no public tunnel — auto-connect and QR secrets are designed for
  loopback + home Wi-Fi trust, not the internet. Away-from-home access
  would need a future *private* tunnel (see `docs/ROADMAP.md`); until then
  Abbas Buddy simply does not work away from the home Wi-Fi, by design.
- **Known LAN limits.** Traffic is plain HTTP on the home network (the same
  trust level as the Wi-Fi password). Guest networks / AP-client isolation
  will block phone↔laptop traffic entirely — a safe failure, documented in
  `docs/TROUBLESHOOTING.md`. Anyone with the Wi-Fi password can see that
  the ports exist; loopback/QR connecting is what protects use.

## Why not download on Vercel?

Large high-resolution files are a poor fit for serverless functions because of
execution time, temporary storage, bandwidth and datacentre-IP blocking. A
public endpoint would also create abuse, copyright and account-risk problems.
Keeping the work on Kian's own laptop is faster, free and private.

## Quality strategy

- **TV-compatible MP4:** prefer H.264 (`avc1`) video and AAC (`mp4a`) audio in
  MP4. This is the safest mode for TVs, LCDs and older Dell screens/players.
- **Maximum quality:** allow the highest available stream even when it uses
  VP9/AV1 and MKV. Some older TVs may not play those codecs.
- **Audio only:** extract/convert audio without downloading a video track.
- Resolution choices are maximums: Abbas Buddy will show the actual formats
  a video provides instead of pretending every size exists.

## Security boundaries

- The helper listens on localhost by default; the start scripts extend it
  to the home LAN only, behind invisible per-device tokens (see the LAN
  model above).
- Connecting requires loopback (laptop auto-connect), a 30-minute QR secret
  seen on the laptop (phone), or the Advanced 6-digit code shown only on
  the laptop; the helper stores only a SHA-256 hash of each device's
  bearer token.
- The web interface and helper must never be exposed to the public internet.
- Secrets, local state and downloaded media are excluded from Git and from
  release zips.
- Only videos Kian owns or is permitted/licensed to save should be downloaded.
