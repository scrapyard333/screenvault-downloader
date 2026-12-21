# Troubleshooting

## Download fails: "YouTube temporarily refused the download"

Fixed in **v1.3.1**. YouTube now requires a JavaScript runtime, a
challenge solver and often a proof-of-origin token; without them the
video page reads fine but the file itself is refused (HTTP 403).

1. Extract `abbas-buddy-v1.3.1.zip` over the same folder, choose
   **Replace files**, and run the installer **once**. It installs Deno,
   updates the download engine to the latest version and prepares the
   YouTube access helper invisibly.
2. Double-click the Abbas Buddy icon and press **Try again** on the
   failed download. Abbas Buddy now tries several ways by itself and
   only shows "Trying another way..." - nothing for you to configure.
3. If it still fails later, open **Settings -> Update download engine**,
   then restart Abbas Buddy (Start Menu -> Stop, then double-click).

Private, age-restricted, region-blocked or sign-in-only videos still
cannot be downloaded - that is a YouTube restriction, not a bug.
Detailed logs: `%USERPROFILE%\.abbas-buddy\logs\job-*.log`.

## Terminal windows keep swapping / strange fragments like `'bas' is not recognized`

That was the old v1.2 launcher bug (batch files with wrong line
endings). It is fixed in **v1.3.0**: there is no terminal in daily use
at all.

Recovery, once:

1. Close **all** terminal/PowerShell windows.
2. Extract `abbas-buddy-v1.3.1.zip` over the same folder and choose
   **Replace files**.
3. Open PowerShell in that folder and run the installer **once**:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\Install-AbbasBuddy.ps1
   ```

4. When it finishes, Abbas Buddy opens by itself. From then on, only
   double-click the **Abbas Buddy** desktop icon.

Do not run the installer again and again - once is enough. It is safe
to re-run for updates, but let it finish each time.

## Double-clicking the icon shows a message box

Abbas Buddy could not start, and the message says why. Details are in
`%USERPROFILE%\.abbas-buddy\logs\launcher.log`. Common causes: another
app using port 3000 or 8765 (close it or restart the laptop), or setup
never finished (run the installer once, above).

## "Not started yet" in the browser

Double-click the **Abbas Buddy** desktop icon. The page then connects
by itself - no reload, no code.

Most problems have a one-line fix: **double-click the Abbas Buddy shortcut
on the laptop.** It starts whatever is missing, opens your browser already
connected, and is safe to double-click again while it is running.

## Installer says "Python was not found" (Microsoft Store message)

On Windows 10, typing `python` can open a Microsoft Store shortcut
instead of real Python. Older installers were fooled by this: they said
"Python found", installed FFmpeg and Node.js fine, then failed with
"Python was not found; run without arguments to install from the
Microsoft Store..." followed by a `.venv\Scripts\python.exe`
ObjectNotFound error.

- Use **Abbas Buddy v1.3.0 or newer** and run the installer again in the
  same extracted folder. It detects real Python, installs Python 3.12 if
  needed, cleans up the half-created `.venv`, and continues. You do not
  need to uninstall FFmpeg or Node.js.
- If it asks you to close and reopen PowerShell, do that and run the same
  installer command again - Windows sometimes only shows newly installed
  tools to new windows.
- Do not install Python from the Microsoft Store for Abbas Buddy; the
  installer handles it.

## "Not started yet"

Abbas Buddy is not running on the laptop yet (for example after a restart,
or the helper/screen windows were closed).

- On the laptop, double-click the **Abbas Buddy** desktop shortcut
  (Mac/Linux: desktop launcher or `./scripts/start-abbas-buddy.sh`).
- Wait a few seconds — the browser opens already connected. Then refresh
  the phone page if you were using the phone.
- Keep the helper and screen windows open while downloading (minimised is
  fine). Closing them stops Abbas Buddy.

## It says Abbas Buddy is already running

That is normal and safe. Double-clicking the shortcut again does not start
a second copy or cause a conflict — it just opens Abbas Buddy in your
browser for you. Carry on: paste a link, choose quality, download.



## Port busy: "Something else is already using port 3000/8765"

Another app on the laptop is using the port Abbas Buddy needs, so the
starter stopped instead of causing a conflict.

- Close that other app (often another development server), then
  double-click Abbas Buddy again. Restarting the laptop also clears it.
- If you think Abbas Buddy itself is half-running, run the stop script
  (`scripts\Stop-AbbasBuddy.bat` / `./scripts/stop-abbas-buddy.sh`) — it
  only stops Abbas Buddy's own processes and leaves other apps alone —
  then double-click the shortcut.


## How do I disconnect / revoke a device?

Open **Settings** in Abbas Buddy on the laptop and revoke the device you no
longer want connected (for example a lost or replaced phone). Revoking the
phone does not affect the laptop, and revoking the laptop browser does not
affect the phone. A revoked phone can join again any time by scanning a
fresh QR code in Settings.

## Analysis or download says unavailable/private

The video may be private, removed, age-restricted, region-blocked or require
sign-in. Abbas Buddy does not bypass access controls. Try a video you own or
have permission to save.

## The file will not play on my TV

Download it again with **TV-compatible MP4**. Maximum-quality files can use
VP9/AV1 video that older TVs and screens cannot play.

## Where did my file go?

Check **Downloads → Abbas Buddy** on the laptop, or use **Open folder** on
the finished download. You can change the folder in Settings. Files
downloaded before the v1.1.0 rename are still in **Downloads → ScreenVault**
— they were not moved or deleted. On the phone, **Save to phone** copies a
finished file onto the phone; where it lands depends on the phone browser's
download settings.

## Pause, resume and partial files

Pausing keeps a partial `.part` file in the download folder so resume can
continue. Cancelling stops the job; retrying can still reuse a partial file
when YouTube allows it.

## Update check cannot confirm a new version

The repository is private, so GitHub may not let the helper read releases
without sign-in. Abbas Buddy reports that honestly instead of guessing.
Check GitHub Releases yourself while signed in.

## Vercel page cannot reach the helper

Browsers can block an HTTPS page from calling a local `http://127.0.0.1`
helper, so automatic connecting may not work on the Vercel screen. Use the
desktop shortcut instead (which also serves your phone on the same Wi-Fi),
and never expose the helper to the public internet.

## Appendix: Advanced — the manual code does not work

The manual code (Settings → Advanced) is a fallback you should not normally
need; the laptop connects automatically and the phone connects by QR scan.
If you are using it:

- Codes expire after **10 minutes**, work **once**, and stop working after
  five wrong tries. Get a fresh one from **Settings → Advanced** on the
  laptop.
- The code is only ever shown on the laptop itself — never to the phone or
  anyone else on the Wi-Fi.
- Type only the six digits, with no spaces.
