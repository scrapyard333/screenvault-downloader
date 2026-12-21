# Setup on Kian's other laptop

Complete setup and use are intended for Kian's other laptop, not the laptop
used to create the repository.

## Requirements

- Windows laptop/PC
- Python 3.12 or newer
- FFmpeg
- A modern browser
- Internet access for analysis and downloading

## Planned setup flow

1. Clone this private repository or download a GitHub Release.
2. Run the Windows setup script in `scripts/`.
3. The script creates a Python virtual environment and installs the helper.
4. Start the helper; it listens only on `127.0.0.1`.
5. Open the Vercel interface and enter the pairing code shown by the helper.
6. Choose the download folder and default quality mode.

The pairing and installer steps arrive in later roadmap steps. Do not expose
the helper port through a router, tunnel or public firewall rule.
