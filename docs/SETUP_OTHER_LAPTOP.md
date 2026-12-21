# Setup on Kian's other laptop

Complete setup and use are intended for Kian's other laptop, not the laptop
used to create the repository.

## Requirements

- Windows laptop/PC
- Python 3.12 or newer
- FFmpeg
- A modern browser
- Internet access for analysis and downloading

## Setup and pairing flow

1. Clone this private repository or download a GitHub Release.
2. Run the Windows setup script in `scripts/`.
3. The script creates a Python virtual environment and installs the helper.
4. Start the helper with `scripts\start-helper.bat`; it listens only on
   `127.0.0.1:8765` and prints a **6-digit pairing code**.
5. Open the ScreenVault web interface in the browser on the same other laptop.
6. Enter the pairing code within **10 minutes** and click **Pair**.
7. Paste a YouTube video or playlist link and click **Analyse link**.

The code works once, allows at most five incorrect attempts, and expires after
10 minutes. Restart the helper to get a new code or to re-pair/rotate the
browser token. The helper stores only a SHA-256 hash of the token in
`~/.screenvault/helper-state.json`, so pairing survives helper restarts. Use
**Unpair this browser** in the interface to remove the token from that browser.

For local web development the helper allows `http://localhost:3000` and
`http://127.0.0.1:3000`. When the interface is deployed to Vercel, set
`SCREENVAULT_ALLOWED_ORIGINS` on the helper to the exact Vercel origin before
starting it. Browsers may still ask for local-network permission or block an
HTTPS page from calling `http://127.0.0.1`; if that happens, use the interface
locally on the other laptop until a supported secure-local route is added.

Do not expose the helper port through a router, tunnel or public firewall rule.
Downloading arrives in Step 5.
