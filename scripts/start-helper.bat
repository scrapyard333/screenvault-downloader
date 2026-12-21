@echo off
setlocal
cd /d "%~dp0\..\apps\helper"
title ScreenVault Helper

if not exist ".venv\Scripts\screenvault-helper.exe" (
  echo The helper is not set up yet.
  echo Run scripts\setup-other-laptop.ps1 in PowerShell first.
  pause
  exit /b 1
)

echo Starting ScreenVault Helper on http://127.0.0.1:8765
echo Keep this window open while using ScreenVault.
".venv\Scripts\screenvault-helper.exe"
pause
