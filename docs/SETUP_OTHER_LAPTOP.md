# Set up Abbas Buddy on another Windows laptop

One-time setup, about a few minutes. After this, only the desktop icon
is used - no terminal ever again.

1. On that laptop, open the Abbas Buddy website and press
   **Download for Windows**. `AbbasBuddySetup.exe` downloads directly to
   the Downloads folder - it is ready to install, nothing to unzip.
2. Double-click **AbbasBuddySetup.exe**.
   - If Windows shows a blue protection message, tap
     **More info > Run anyway**.
   - The installer automatically prepares Python, FFmpeg, Node.js and
     Deno if they are missing, sets up Abbas Buddy in its permanent
     home (`%LOCALAPPDATA%\AbbasBuddy\app`), creates the **Abbas Buddy**
     desktop icon, and opens Abbas Buddy in your browser.
   - Keep the laptop connected to the internet during this first setup.
3. From now on: **double-click the Abbas Buddy desktop icon**. No
   terminal, no code. Paste a link, choose quality, download.

Notes:

- After setup you may delete `AbbasBuddySetup.exe` safely.
- Running the installer again is safe (for updates); your settings,
  history and downloaded videos are preserved.
- To stop Abbas Buddy: Start Menu > Abbas Buddy > Stop Abbas Buddy.
- To uninstall: Start Menu > Abbas Buddy > Uninstall Abbas Buddy
  (downloads and settings are kept by default).
- This is the laptop version only - no phone or QR code is involved.
