# Abbas Buddy iPhone — Install Guide (AltStore / SideStore, free)

Status: app compiles in CI (simulator + unsigned IPA). It is **not** on the
App Store (Apple guideline 5.2.3 blocks YouTube downloaders) and **not yet
tested on Kian's iPhone**. Install = sign the unsigned IPA with your own
free Apple ID. Never install a random IPA from the internet.

## What you need
- iPhone (iOS 17+) + your Apple ID (password never shared in chat)
- Windows laptop (same Wi-Fi as iPhone) with iTunes + iCloud from Apple
  (not Microsoft Store versions — AltServer needs Apple's)
- `AbbasBuddy-unsigned.ipa` from GitHub Actions artifact / release

## AltStore route (recommended, auto-refresh)
1. On laptop: download AltServer for Windows from altstore.io, install.
2. Connect iPhone by USB once, trust the computer, enable Developer Mode:
   iPhone Settings → Privacy & Security → Developer Mode → On (restart).
3. AltServer tray icon → Install AltStore → your iPhone → sign in with
   your Apple ID (on the laptop only).
4. iPhone: Settings → General → VPN & Device Management → trust your
   Apple ID developer profile. Open AltStore.
5. In AltStore: My Apps → + → pick `AbbasBuddy-unsigned.ipa` (AirDrop /
   Files / iCloud Drive it to the phone first). Abbas Buddy installs.
6. Keep AltServer running on the laptop on home Wi-Fi: it refreshes the
   free signing automatically before the 7-day expiry. If the app stops
   opening, open AltStore → Refresh All on same Wi-Fi as laptop.

Free Apple ID limits: signing expires every 7 days (refresh fixes it),
max 3 sideloaded apps (AltStore counts as one).

## SideStore route (refresh on phone, no laptop after setup)
One-time computer setup with SideServer + pairing file, then refresh
on-device via its local VPN. Better away from home, more setup steps.
Guide: sidestore.io.

## Later paid option
Apple Developer Program US$99/yr → TestFlight internal testing (no review
for internal testers, 90-day builds) or 1-year signing, no 7-day refresh.
Decide only if refresh friction annoys.

## Honest limits today
- Engine: on-device yt-dlp extraction (BeeWare Python) is the spike in
  progress; until it lands, downloads need the companion laptop mode or
  direct media links. TV-safe verify (H.264 + AAC-LC, never save silent
  file) is built into the app pipeline.
- Public videos only. No login/cookies/private/age-restricted bypass.
