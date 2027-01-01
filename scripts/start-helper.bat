@echo off
setlocal
cd /d "%~dp0..\apps\helper"
title Abbas Buddy Engine (advanced)
if not exist ".venv\Scripts\python.exe" (
  echo Abbas Buddy is not installed yet.
  echo Run the one-time installer in PowerShell:
  echo powershell -ExecutionPolicy Bypass -File .\scripts\Install-AbbasBuddy.ps1
  pause
  exit /b 1
)
rem Laptop only. Normal use: double-click the Abbas Buddy desktop shortcut.
set ABBAS_BUDDY_HOST=127.0.0.1
set ABBAS_BUDDY_HELPER_PORT=8765
".venv\Scripts\python.exe" -m screenvault_helper.main
pause
