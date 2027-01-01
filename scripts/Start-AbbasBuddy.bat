@echo off
rem Abbas Buddy: hidden start, no terminal stays open.
rem Normal use is the desktop shortcut; this file only forwards to it.
start "" wscript.exe "%~dp0AbbasBuddy.vbs"
exit /b 0
