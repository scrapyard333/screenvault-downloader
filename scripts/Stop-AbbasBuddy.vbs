Option Explicit
' Hidden stop launcher (Start Menu: Abbas Buddy > Stop Abbas Buddy).
Dim shell, fso, scriptDir, psFile, command
Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)
psFile = fso.BuildPath(scriptDir, "Stop-AbbasBuddy.ps1")
command = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File " & Chr(34) & psFile & Chr(34) & " -ShowMessage"
shell.Run command, 0, False
