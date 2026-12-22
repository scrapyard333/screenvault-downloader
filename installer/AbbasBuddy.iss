; Abbas Buddy single-file Windows installer (Inno Setup).
; Build: ISCC.exe installer\AbbasBuddy.iss  (payload staged by
; scripts\stage-windows-payload.ps1 into build\windows-payload)
; Result: AbbasBuddySetup.exe - visitor double-clicks, no unzip step.
#ifndef PayloadDir
  #define PayloadDir "..\build\windows-payload"
#endif
#ifndef AppVersion
  #define AppVersion "1.5.0"
#endif

[Setup]
AppId={{8F3A2C41-6B7D-4E19-9A52-ABBA5B0DD101}
AppName=Abbas Buddy
AppVersion={#AppVersion}
AppPublisher=Kian
DefaultDirName={localappdata}\AbbasBuddy\app
DisableDirPage=yes
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\build
OutputBaseFilename=AbbasBuddySetup
SetupIconFile=..\scripts\AbbasBuddy.ico
UninstallDisplayIcon={app}\scripts\AbbasBuddy.ico
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=force

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Files]
Source: "{#PayloadDir}\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Icons]
Name: "{userdesktop}\Abbas Buddy"; Filename: "{sys}\wscript.exe"; Parameters: """{app}\scripts\AbbasBuddy.vbs"""; WorkingDir: "{app}"; IconFilename: "{app}\scripts\AbbasBuddy.ico"; Comment: "Open Abbas Buddy - paste a link and download"
Name: "{userprograms}\Abbas Buddy\Abbas Buddy"; Filename: "{sys}\wscript.exe"; Parameters: """{app}\scripts\AbbasBuddy.vbs"""; WorkingDir: "{app}"; IconFilename: "{app}\scripts\AbbasBuddy.ico"
Name: "{userprograms}\Abbas Buddy\Stop Abbas Buddy"; Filename: "{sys}\wscript.exe"; Parameters: """{app}\scripts\Stop-AbbasBuddy.vbs"""; WorkingDir: "{app}"; IconFilename: "{app}\scripts\AbbasBuddy.ico"
Name: "{userprograms}\Abbas Buddy\Uninstall Abbas Buddy"; Filename: "{uninstallexe}"; IconFilename: "{app}\scripts\AbbasBuddy.ico"

[Code]
// After files are copied, run the existing Abbas Buddy setup logic from the
// install folder (source == install home, so it configures in place):
// installs Python/FFmpeg/Node/Deno if missing, prepares the engine, creates
// the desktop shortcut and launches Abbas Buddy. Settings (~/.abbas-buddy)
// and Downloads\Abbas Buddy are never touched.
procedure CurStepChanged(CurStep: TSetupStep);
var
  ResultCode: Integer;
  Params: String;
begin
  if CurStep = ssPostInstall then
  begin
    Params := '-NoProfile -ExecutionPolicy Bypass -File "' +
      ExpandConstant('{app}\scripts\Install-AbbasBuddy.ps1') + '"';
    if not Exec(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'),
        Params, ExpandConstant('{app}'), SW_SHOW, ewWaitUntilTerminated,
        ResultCode) or (ResultCode <> 0) then
      MsgBox('Abbas Buddy files are installed, but first-time setup did not ' +
        'finish. Please run AbbasBuddySetup.exe once more; your settings ' +
        'and downloads are preserved.' + #13#10#13#10 +
        'Details were saved to:' + #13#10 +
        ExpandConstant('{userprofile}\.abbas-buddy\logs\setup.log'),
        mbError, MB_OK);
  end;
end;
