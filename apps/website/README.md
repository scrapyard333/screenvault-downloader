# Abbas Buddy Website

Official Abbas Buddy product website (v1.5.0): what it is, Windows + Android
download buttons, complete install guides, how to use, features, and help.
Static Next.js site — Vercel hosts the website only; the installed Windows and
Android apps work independently of it.

## Deploy on Vercel

1. Push this repository to GitHub.
2. In Vercel: **Add New → Project**, import `scrapyard333/screenvault-downloader`.
3. Set **Root Directory** to `apps/website`. Framework preset: **Next.js**
   (auto-detected). Leave build/output settings as default.
4. (Recommended) In **Settings → Environment Variables**, set direct download
   links so the buttons download files in one click:
   - `NEXT_PUBLIC_WINDOWS_DOWNLOAD_URL` — direct link to `AbbasBuddySetup.exe`
   - `NEXT_PUBLIC_ANDROID_DOWNLOAD_URL` — direct link to `AbbasBuddy.apk`
   Without these, the buttons fall back to the GitHub release / Actions pages,
   which require GitHub sign-in while the repository is private.
5. **Deploy.** Share the production URL (not a preview URL).

## Local development

```bash
cd apps/website
npm install
npm run dev
```

## Download-link note

The GitHub repository is private, so its release asset and Actions APK
artifact are not public download links. For one-click public downloads,
host `AbbasBuddySetup.exe` and `AbbasBuddy.apk` publicly (for example a
public GitHub release - the workflows attach both files to releases
automatically) and set the two environment variables above, then redeploy.
Visitors must always receive the ready-to-install .exe/.apk directly,
never a zip file.
