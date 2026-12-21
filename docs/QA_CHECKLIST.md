# Final QA checklist

## Automated

- [ ] Helper pytest passes (pairing, analysis, downloads, queue controls,
      settings, duplicates, batch, updates).
- [ ] Web lint, typecheck and production build pass.
- [ ] Release zip contains no dependencies, secrets or downloaded media.

## On the target device

- [ ] Fresh Windows setup with `Install-ScreenVault.ps1` completes.
- [ ] Desktop shortcut starts helper + screen and opens the browser.
- [ ] Pairing with the 6-digit code succeeds; wrong/expired code fails kindly.
- [ ] Analyse a permitted video: preview and real formats appear.
- [ ] Download TV-compatible MP4 at 1080p and 720p; file plays on the TV/LCD
      and older Dell screen.
- [ ] Maximum-quality and audio-only downloads complete.
- [ ] Pause, resume, cancel and retry behave correctly.
- [ ] Batch links and playlist selection queue correctly.
- [ ] Duplicate warning appears; download-again works when chosen.
- [ ] Open file and open folder work.
- [ ] Settings folder change and defaults survive restart.
- [ ] History search/filter and re-download work.
- [ ] Light, dark and system appearance are readable; mobile layout works.
- [ ] Update check reports honestly for the private repository.
