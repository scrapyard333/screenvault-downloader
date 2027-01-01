# ScreenVault was renamed to Abbas Buddy (same private product).
# This old name is kept only as a wrapper so old instructions still work.
Write-Host "Note: ScreenVault is now called Abbas Buddy. Running Install-AbbasBuddy.ps1..." -ForegroundColor Yellow
& (Join-Path $PSScriptRoot "Install-AbbasBuddy.ps1") @args
