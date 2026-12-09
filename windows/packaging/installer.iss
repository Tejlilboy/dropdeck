; Clock Sheet installer (Inno Setup 6). Built by build.ps1, which passes:
;   /DAppVersion=x.y.z /DDistDir=<PyInstaller ClockSheet folder> /DIconFile=<icon.ico>
; Per-user install (no admin): %LOCALAPPDATA%\Programs\Clock Sheet.

#define AppName "Clock Sheet"
#define AppExe "ClockSheet.exe"

[Setup]
AppId={{6B1E2C7A-4F3D-4C55-9C1E-C10C5EE7C10C}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=Tejlilboy
DefaultDirName={localappdata}\Programs\{#AppName}
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputBaseFilename=ClockSheet-Setup-{#AppVersion}
SetupIconFile={#IconFile}
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=no

[Tasks]
Name: "autostart"; Description: "Start with Windows (you can change this later in settings)"
Name: "desktopicon"; Description: "Desktop shortcut"; Flags: unchecked

[Files]
Source: "{#DistDir}\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[InstallDelete]
; Drop files from an older version so stale Qt/Python libraries don't linger.
Type: filesandordirs; Name: "{app}\_internal"

[Icons]
Name: "{userprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"; Parameters: "--toggle"; AppUserModelID: "local.clocksheet"
Name: "{userdesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Parameters: "--toggle"; Tasks: desktopicon

[Registry]
; Settings and the toast app id are written by the app; remove them on uninstall.
Root: HKCU; Subkey: "Software\local\clocksheet"; Flags: uninsdeletekey dontcreatekey
Root: HKCU; Subkey: "Software\local"; Flags: uninsdeletekeyifempty dontcreatekey
Root: HKCU; Subkey: "Software\Classes\AppUserModelId\local.clocksheet"; Flags: uninsdeletekey dontcreatekey

[Run]
Filename: "{app}\{#AppExe}"; Parameters: "--autostart on"; Flags: runhidden waituntilterminated; Tasks: autostart; StatusMsg: "Setting up start with Windows..."
Filename: "{app}\{#AppExe}"; Parameters: "--autostart off"; Flags: runhidden waituntilterminated; Tasks: not autostart
Filename: "{app}\{#AppExe}"; Description: "Start {#AppName} now"; Flags: postinstall nowait skipifsilent

[UninstallRun]
Filename: "{app}\{#AppExe}"; Parameters: "--quit"; Flags: runhidden waituntilterminated; RunOnceId: "Quit"
Filename: "{app}\{#AppExe}"; Parameters: "--autostart off"; Flags: runhidden waituntilterminated; RunOnceId: "Autostart"

[Code]
function DataDir(): String;
begin
  Result := ExpandConstant('{localappdata}\clocksheet');
end;

// A running copy (installed or dev) holds files open: ask it to quit before copying.
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Code: Integer;
begin
  if FileExists(ExpandConstant('{app}\{#AppExe}')) then
  begin
    Exec(ExpandConstant('{app}\{#AppExe}'), '--quit', '', SW_HIDE, ewWaitUntilTerminated, Code);
    Sleep(800);
  end;
  Result := '';
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep <> usPostUninstall then Exit;
  if FileExists(DataDir() + '\events.json') and not UninstallSilent() then
  begin
    if MsgBox('Also delete your Clock Sheet calendar events?', mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
      DelTree(DataDir(), True, True, True)
    else
      DeleteFile(DataDir() + '\status.txt');
  end
  else if not FileExists(DataDir() + '\events.json') then
    DelTree(DataDir(), True, True, True);
end;
