# Abbas Buddy for Android

Standalone Android version of Abbas Buddy. Same name, founder icon and simple
flow as Windows: **paste link → choose quality → Download**. It works
completely on the phone — no laptop, no QR code, no pairing.

- Quality: 2160p / 1440p / **1080p** / 720p / 480p / 360p
- **TV-compatible MP4** (H.264 + AAC) recommended for TV/LCD/older screens,
  plus Maximum quality and Audio only
- Queue with progress, history, settings, help
- Downloads saved to **Downloads → Abbas Buddy**
- Engine: yt-dlp on Android (youtubedl-android) + FFmpeg, with automatic
  retry strategies and best-at-or-below-chosen-height format fallback
- Share a video from YouTube directly to Abbas Buddy

Only save videos you own or have permission to save offline. Private,
deleted, region-blocked or DRM videos cannot be downloaded.

## Install on the phone (simple)

1. Download `abbas-buddy-android.apk` (from the Abbas Buddy website or
   GitHub Actions artifact / release).
2. Tap the file. If Android asks, allow **Install unknown apps** for your
   browser/Files app once.
3. Tap **Install**, then open **Abbas Buddy** from the home screen.
4. Paste a link, keep **1080p TV-compatible MP4**, tick the box, Download.

First launch prepares the download engine automatically; keep internet on.

## Build

Requires JDK 17 + Android SDK 35:

```bash
cd apps/android
gradle assembleDebug
# APK: app/build/outputs/apk/debug/app-debug.apk
```

Or use GitHub Actions: **Actions → Android APK → Run workflow**, then
download the `abbas-buddy-android-apk` artifact.
