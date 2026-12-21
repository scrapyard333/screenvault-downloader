# Set up ScreenVault on any of your devices

ScreenVault is one personal product with two parts that run together on the
same device: the screen you use in the browser and the private helper that
downloads files onto that device.

## Windows (recommended path)

1. Download the ScreenVault release zip or clone the private repository.
2. Unzip it somewhere permanent, for example `C:\Users\<you>\Projects\ScreenVault`.
3. Open PowerShell in that folder and run once:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\Install-ScreenVault.ps1
   ```

   The installer checks for Python, FFmpeg and Node.js and installs missing
   tools with winget, prepares the helper and screen, creates the
   `Downloads\ScreenVault` folder, and adds a **ScreenVault** desktop shortcut.
4. Double-click the **ScreenVault** desktop shortcut.
5. Keep the helper window open, type its 6-digit code into the browser page,
   and click **Pair**.

If a newly installed tool is not found, close PowerShell, reopen it, and run
the installer again.

## macOS / Linux

Install Python 3.12+, FFmpeg and Node.js 22+ first (the script prints the exact
Homebrew or apt command if something is missing), then:

```bash
./scripts/install-screenvault.sh
./scripts/start-screenvault.sh
```

## Optional: screen on Vercel

The web screen can be deployed to Vercel:

- Import the private GitHub repository.
- Root Directory: `apps/web`
- Framework preset: Next.js
- Environment variable: `NEXT_PUBLIC_HELPER_URL=http://127.0.0.1:8765`
- Before starting the helper, set `SCREENVAULT_ALLOWED_ORIGINS` to the exact
  Vercel origin, for example `https://your-project.vercel.app`.

Important browser limitation: an HTTPS Vercel page calling
`http://127.0.0.1` can be blocked as mixed content or by local-network
permission rules, depending on the browser. The reliable all-in-one mode is
the desktop shortcut above, which runs the screen and helper together on your
device. Never expose the helper through a router, tunnel or public firewall
rule to work around this.

## Moving to another device

Repeat the installer on the new device and pair that browser. Downloads,
history, settings and pairing stay on each device; they are not uploaded to a
cloud account.
