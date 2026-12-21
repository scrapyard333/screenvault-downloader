$ErrorActionPreference = "Stop"

# ScreenVault one-time Windows setup.
# Run from PowerShell:  powershell -ExecutionPolicy Bypass -File .\scripts\Install-ScreenVault.ps1

$repoRoot = Split-Path -Parent $PSScriptRoot
$helperDir = Join-Path $repoRoot "apps\helper"

function Ensure-Tool {
    param([string]$Command, [string]$WingetId, [string]$Label)
    if (Get-Command $Command -ErrorAction SilentlyContinue) {
        Write-Host "$Label found." -ForegroundColor Green
        return
    }
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        throw "$Label is missing and winget is not available. Install $Label, then run this script again."
    }
    Write-Host "Installing $Label..." -ForegroundColor Yellow
    winget install --id $WingetId --exact --accept-source-agreements --accept-package-agreements
    Write-Host "$Label installed. If the next step cannot find it, close PowerShell, reopen it, and run this script again." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "ScreenVault setup" -ForegroundColor Cyan
Write-Host "This prepares your private downloader on this device."
Write-Host ""

Ensure-Tool -Command "python" -WingetId "Python.Python.3.12" -Label "Python"
Ensure-Tool -Command "ffmpeg" -WingetId "Gyan.FFmpeg" -Label "FFmpeg"
Ensure-Tool -Command "node" -WingetId "OpenJS.NodeJS.LTS" -Label "Node.js"

Write-Host "Preparing the private helper..." -ForegroundColor Cyan
Push-Location $helperDir
try {
    if (-not (Test-Path ".venv\Scripts\python.exe")) {
        python -m venv .venv
    }
    & ".venv\Scripts\python.exe" -m pip install --upgrade pip
    & ".venv\Scripts\python.exe" -m pip install -e .
}
finally {
    Pop-Location
}

Write-Host "Preparing the ScreenVault screen..." -ForegroundColor Cyan
Push-Location $repoRoot
try {
    npm ci
    npm run build:web
}
finally {
    Pop-Location
}

$downloadDir = Join-Path $HOME "Downloads\ScreenVault"
New-Item -ItemType Directory -Force -Path $downloadDir | Out-Null

try {
    $desktop = [Environment]::GetFolderPath("Desktop")
    $shortcutPath = Join-Path $desktop "ScreenVault.lnk"
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = Join-Path $repoRoot "scripts\Start-ScreenVault.bat"
    $shortcut.WorkingDirectory = $repoRoot
    $shortcut.Description = "Start ScreenVault Downloader"
    $shortcut.Save()
    Write-Host "Desktop shortcut created: ScreenVault" -ForegroundColor Green
}
catch {
    Write-Host "Setup finished, but the desktop shortcut could not be created. Use scripts\Start-ScreenVault.bat instead." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "ScreenVault is ready." -ForegroundColor Green
Write-Host "Downloads will go to: $downloadDir"
Write-Host "Double-click the ScreenVault desktop shortcut to start."
Write-Host "Keep the helper window open. It shows the 6-digit pairing code."
