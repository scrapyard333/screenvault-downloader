# Set up Abbas Buddy on another Windows laptop

One-time setup, about a few minutes. After this, only the desktop icon
is used - no terminal ever again.

1. Download `abbas-buddy-v1.4.0.zip` on that laptop.
2. Right-click it > **Extract All** > extract into **Documents**.
   Do not run anything from inside the zip.
3. Open the extracted folder. Hold **Shift**, right-click an empty area
   inside it, and choose **Open PowerShell window here**.
4. Run this once:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\Install-AbbasBuddy.ps1
   ```

   The installer automatically prepares Python, FFmpeg and Node.js if
   they are missing, sets up Abbas Buddy, creates the **Abbas Buddy**
   desktop icon, and opens Abbas Buddy in your browser.

5. From now on: **double-click the Abbas Buddy desktop icon**. No
   terminal, no code. Paste a link, choose quality, download.

Notes:

- Keep the extracted folder in Documents; do not move or delete it.
- Running the installer again is safe (for updates): close other
  terminals first, run it once, and let it finish.
- To stop Abbas Buddy: Start Menu > Abbas Buddy > Stop Abbas Buddy.
- This is the laptop version only - no phone or QR code is involved.
