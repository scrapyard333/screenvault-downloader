$ErrorActionPreference = "Stop"

Write-Host "ScreenVault other-laptop setup" -ForegroundColor Cyan
Write-Host "This script prepares the private helper. Starting it prints a 6-digit pairing code."

$repoRoot = Split-Path -Parent $PSScriptRoot
$helperDir = Join-Path $repoRoot "apps\helper"

if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
    throw "Python was not found. Install Python 3.12+ and tick 'Add python.exe to PATH'."
}

if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) {
    Write-Host "FFmpeg was not found. Installing it with winget..." -ForegroundColor Yellow
    winget install --id Gyan.FFmpeg --exact --accept-source-agreements --accept-package-agreements
    Write-Host "Close and reopen PowerShell if FFmpeg is not recognised yet." -ForegroundColor Yellow
}

Push-Location $helperDir
try {
    if (-not (Test-Path ".venv\Scripts\python.exe")) {
        python -m venv .venv
    }
    & ".venv\Scripts\python.exe" -m pip install --upgrade pip
    & ".venv\Scripts\python.exe" -m pip install -e ".[dev]"
    & ".venv\Scripts\python.exe" -m pytest
    Write-Host "Helper foundation is ready." -ForegroundColor Green
    Write-Host "Start it with: .\scripts\start-helper.bat"
}
finally {
    Pop-Location
}
