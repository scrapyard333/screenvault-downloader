@echo off
title Install Abbas Buddy
echo Installing Abbas Buddy - please wait, this happens only once.
echo When it finishes, Abbas Buddy opens by itself.
echo After setup you can delete this folder and the zip safely.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Install-AbbasBuddy.ps1"
if errorlevel 1 (
  echo.
  echo Setup did not finish. Please take a screenshot of this window.
  pause
)
