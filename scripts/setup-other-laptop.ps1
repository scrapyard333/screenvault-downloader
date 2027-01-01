# Abbas Buddy setup on another laptop.
# This used to prepare only the helper. It now runs the full one-time
# installer, which sets up helper + screen, the "Abbas Buddy" desktop
# shortcut and Mobile Mode (phone on the same Wi-Fi) in one go.
# See docs/SETUP_ANY_DEVICE.md for the plain-language guide.
Write-Host "Abbas Buddy other-laptop setup: running the full installer..." -ForegroundColor Cyan
& (Join-Path $PSScriptRoot "Install-AbbasBuddy.ps1") @args
