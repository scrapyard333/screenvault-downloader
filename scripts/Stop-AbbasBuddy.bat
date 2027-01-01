@echo off
rem Stop Abbas Buddy quietly (no terminal stays open).
start "" wscript.exe "%~dp0Stop-AbbasBuddy.vbs"
exit /b 0
