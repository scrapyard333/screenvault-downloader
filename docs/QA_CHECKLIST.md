# Final QA checklist

## Automated

- [ ] Helper pytest passes (auto-connect loopback-only, QR connect +
      30-minute expiry, multi-device tokens/revoke, Advanced manual code,
      analysis, downloads, queue controls, settings, duplicates, batch,
      updates, state migration `~/.screenvault` → `~/.abbas-buddy`).
- [ ] Web lint, typecheck and production build pass.
- [ ] Release zip is named `abbas-buddy-v<version>.zip` (for example
      `abbas-buddy-v1.4.0.zip`, from `package.json` or an explicit
      `package-release` version argument) and contains no dependencies,
      old zips, secrets, local state or downloaded media.
- [ ] Shell scripts pass `bash -n` (start/install/stop/package-release and
      the old ScreenVault wrappers).

## Simple Mode on the target laptop

- [ ] **Fresh install opens connected with no code:** run
      `Install-AbbasBuddy.ps1` (or `install-abbas-buddy.sh`) on a clean
      copy; when it finishes, Abbas Buddy opens in the browser already
      connected. No pairing screen, no code typed anywhere, and no code
      printed in the installer/start output.
- [ ] **Abbas Buddy** desktop shortcut/launcher exists (old ScreenVault
      shortcut removed on upgrade) and points at the start script.
- [ ] 3-step flow works end to end: 1. Paste a link 2. Choose quality
      3. Download, with preview and real formats.
- [ ] **Restart browser, still connected:** close and reopen the browser
      (and restart Abbas Buddy via the shortcut); it opens already
      connected, no code.
- [ ] **Already running:** double-click the shortcut while Abbas Buddy is
      running — it says "Abbas Buddy is already running — opening it for
      you", opens the browser, and does not start duplicates or error.
- [ ] **Not started yet:** stop Abbas Buddy, open the page — it says
      "Not started yet" (not a scary error); double-click the shortcut and
      it recovers connected.
- [ ] **Port busy:** occupy port 3000 (then 8765) with another app and
      start Abbas Buddy — friendly "something else is using this port"
      message, no duplicate/conflict, other app untouched.
- [ ] **Stop scripts:** `Stop-AbbasBuddy.bat` / `stop-abbas-buddy.sh`
      stop Abbas Buddy; run again → "not running"; another app on
      3000/8765 is left alone.
- [ ] Download TV-compatible MP4 at 1080p and 720p; file plays on the
      TV/LCD and older Dell screen. New files land in
      `Downloads/Abbas Buddy`; old `Downloads/ScreenVault` files untouched.
- [ ] Maximum-quality and audio-only downloads complete.
- [ ] Pause, resume, cancel and retry behave correctly.
- [ ] Batch links and playlist selection queue correctly.
- [ ] Duplicate warning appears; download-again works when chosen.
- [ ] Open file and open folder work.
- [ ] Settings folder change and defaults survive restart.
- [ ] History search/filter and re-download work.
- [ ] Light, dark and system appearance are readable; mobile layout works.
- [ ] Update check reports honestly for the private repository.
- [ ] Upgrade from v1.1.0/v1.0.0: connections/settings/history survive; no
      forced code entry after updating.

## Phone + laptop together (same Wi-Fi)

- [ ] **Phone QR opens connected:** phone on the same Wi-Fi scans the QR
      code in **Settings** on the laptop; Abbas Buddy opens on the phone
      already connected, no code typed. Laptop stays connected.
- [ ] **Laptop + phone together:** start a download on the phone;
      queue/progress/history match on the laptop. Start one on the laptop;
      it appears on the phone. Pause/resume/cancel from the phone affects
      the laptop queue.
- [ ] **QR expired:** scan a QR code older than 30 minutes — friendly
      expired message; scanning the fresh Settings QR connects.
- [ ] QR code / connect secret is never served to unauthenticated LAN
      clients — only in Settings on the laptop (loopback/authenticated).
- [ ] **Save to phone** copies a finished file to the phone and it plays.
- [ ] PWA: Add to Home Screen / Install app works; icon and name say
      Abbas Buddy; installed app opens and stays connected.
- [ ] **Revoke device:** revoking the phone in Settings disconnects only
      the phone; revoking the laptop browser disconnects only the laptop.
      A revoked phone rejoins by scanning a fresh QR code.
- [ ] Wrong Wi-Fi / mobile data / guest network: phone fails to connect
      with understandable behaviour (no crash, no secret leak).
- [ ] Windows Firewall: first start prompts; allowing Private only works.
      Optional `Allow-AbbasBuddy-Firewall.ps1` is idempotent (re-run
      creates no duplicates), Private-profile only, and `-Remove` removes
      both rules.
- [ ] AP/client isolation network (if available): documented failure mode
      matches `docs/TROUBLESHOOTING.md`.
- [ ] Laptop rejoins Wi-Fi with a new LAN IP: Settings QR uses the new
      phone address and the phone connects with it.
- [ ] Nothing is reachable from outside the home network (no router port
      forwarding; helper/screen not exposed to the internet).

## Advanced fallback

- [ ] **Advanced code still works:** connect a device by hand via
      **Settings → Advanced** with the 6-digit code shown on the laptop;
      wrong/expired code fails kindly.
- [ ] The manual code is not visible in normal start output, the normal
      laptop flow, or anywhere on the phone.
