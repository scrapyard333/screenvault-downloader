# Abbas Buddy Helper

Private Python helper for Abbas Buddy (formerly ScreenVault; the internal
package and command names stay `screenvault_helper` / `screenvault-helper`).
It runs on Kian's laptop — the engine — and does the analysing and
downloading with `yt-dlp` and FFmpeg.

By default it binds to `127.0.0.1:8765` (laptop only). In Mobile Mode the
start scripts set `ABBAS_BUDDY_HOST=0.0.0.0` so a paired phone on the same
home Wi-Fi can reach it. It must never be exposed through a router port
forward, a public tunnel or a public firewall rule; away-from-home access
would need a future private tunnel.

## Pairing

On startup the helper prints a 6-digit pairing code, valid for 10 minutes,
and shows it on the helper landing page (`http://localhost:8765`) — **on the
laptop only**; the code is never served to LAN clients. Each device (laptop
browser, phone) pairs with its own code, a fresh code is issued after each
pairing, and revoking one device does not affect the others. API calls
require the paired device's bearer token; only a SHA-256 hash is stored.

State (pairing, settings, queue, history) lives in `~/.abbas-buddy` and is
migrated automatically from `~/.screenvault` on first run. Downloads default
to `~/Downloads/Abbas Buddy`.

## Environment variables

New `ABBAS_BUDDY_*` names are preferred; legacy `SCREENVAULT_*` names are
still read as fallbacks, so old setups keep working.

| Variable | Legacy fallback | Default | Meaning |
| --- | --- | --- | --- |
| `ABBAS_BUDDY_HOST` | `SCREENVAULT_HOST` | `127.0.0.1` | Bind address. Start scripts set `0.0.0.0` for Mobile Mode (home LAN). |
| `ABBAS_BUDDY_HELPER_PORT` | `SCREENVAULT_HELPER_PORT` | `8765` | Helper port. |
| `ABBAS_BUDDY_ALLOWED_ORIGINS` | `SCREENVAULT_ALLOWED_ORIGINS` | *(local origins)* | Extra exact web origins allowed by CORS, e.g. a Vercel deployment URL. |
| `ABBAS_BUDDY_STATE_FILE` | `SCREENVAULT_STATE_FILE` | `~/.abbas-buddy/…` | Override pairing/settings state file location (mainly for tests). |
| `ABBAS_BUDDY_DOWNLOADS_STATE_FILE` | `SCREENVAULT_DOWNLOADS_STATE_FILE` | `~/.abbas-buddy/…` | Override queue/history state file location (mainly for tests). |

Example (Mobile Mode, PowerShell):

```powershell
$env:ABBAS_BUDDY_HOST = "0.0.0.0"
$env:ABBAS_BUDDY_HELPER_PORT = "8765"
screenvault-helper
```

Normally you do not set these by hand — `scripts/Start-AbbasBuddy.bat` /
`scripts/start-abbas-buddy.sh` set them for you.

## Development

```powershell
cd apps\helper
python -m venv .venv
.venv\Scripts\Activate.ps1
python -m pip install -e ".[dev]"
python -m pytest
screenvault-helper
```

Health check: `http://127.0.0.1:8765/health`

See also [`../../docs/ARCHITECTURE.md`](../../docs/ARCHITECTURE.md) for the
multi-device / LAN security model and
[`../../docs/TROUBLESHOOTING.md`](../../docs/TROUBLESHOOTING.md) for phone
connection problems (firewall, AP/client isolation, wrong Wi-Fi).
