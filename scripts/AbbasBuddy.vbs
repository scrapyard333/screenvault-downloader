Option Explicit
' Abbas Buddy hidden launcher. The desktop shortcut points here through
' wscript.exe, so double-clicking shows NO terminal window at all.
' It quietly runs the PowerShell launcher, which starts Abbas Buddy
' (only if it is not already running) and opens the browser.
Dim shell, fso, scriptDir, psFile, command
Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)
psFile = fso.BuildPath(scriptDir, "Launch-AbbasBuddy.ps1")
command = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File " & Chr(34) & psFile & Chr(34)
shell.Run command, 0, False
