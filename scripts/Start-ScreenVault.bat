@echo off
setlocal
cd /d "%~dp0.."
title ScreenVault

if not exist "apps\helper\.venv\Scripts\screenvault-helper.exe" (
  echo ScreenVault is not set up yet.
  echo Run this in PowerShell first:
  echo powershell -ExecutionPolicy Bypass -File .\scripts\Install-ScreenVault.ps1
  pause
  exit /b 1
)

if not exist "apps\web\.next\BUILD_ID" (
  echo Preparing the ScreenVault screen for the first time...
  call npm ci
  call npm run build:web
  if errorlevel 1 (
    echo The screen could not be prepared. Check the messages above.
    pause
    exit /b 1
  )
)

echo Starting the private ScreenVault helper...
echo Keep the helper window open. It shows your 6-digit pairing code.
start "ScreenVault Helper - keep open" cmd /k "cd /d %~dp0..\apps\helper && .venv\Scripts\screenvault-helper.exe"

echo Starting the ScreenVault screen...
start "ScreenVault Screen - keep open" cmd /k "cd /d %~dp0.. && npm run start --workspace=@screenvault/web"

echo Waiting a few seconds, then opening ScreenVault...
timeout /t 5 /nobreak >nul
start "" http://localhost:3000

echo.
echo ScreenVault should now be open in your browser.
echo 1. Look at the helper window for the 6-digit code.
echo 2. Type the code in ScreenVault and click Pair.
echo 3. Paste a link, choose quality, and download.
echo.
echo To stop ScreenVault, close the helper and screen windows.
pause
