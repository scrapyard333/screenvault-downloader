# Setup on Kian's other laptop

This note is superseded by [`SETUP_ANY_DEVICE.md`](SETUP_ANY_DEVICE.md), which
covers the one-time Windows installer, the desktop shortcut, macOS/Linux
scripts and the optional Vercel screen.

Short version for Windows:

1. Run `powershell -ExecutionPolicy Bypass -File .\scripts\Install-ScreenVault.ps1` once.
2. Double-click the **ScreenVault** desktop shortcut.
3. Keep the helper window open and pair with its 6-digit code.

Do not expose the helper port through a router, tunnel or public firewall rule.
