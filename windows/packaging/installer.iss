; Dropdeck installer (Inno Setup 6). Built by build.ps1, which passes:
;   /DAppVersion=x.y.z /DDistDir=<PyInstaller Dropdeck folder> /DIconFile=<icon.ico>
; Per-user install (no admin): %LOCALAPPDATA%\Programs\Dropdeck.

#define AppName "Dropdeck"
#define AppExe "Dropdeck.exe"

[Setup]
AppId={{6B1E2C7A-4F3D-4C55-9C1E-C10C5EE7C10C}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=Tejlilboy
DefaultDirName={localappdata}\Programs\{#AppName}
DisableDirPage=yes
; Same AppId as Clock Sheet 0.1.x, so this upgrades it; but install to the new folder, not the old one.
UsePreviousAppDir=no
DisableProgramGroupPage=yes
DisableReadyPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputBaseFilename=Dropdeck-Setup-{#AppVersion}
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
; Clock Sheet 0.1.x (the old name): its folder and shortcuts.
Type: filesandordirs; Name: "{localappdata}\Programs\Clock Sheet"
Type: files; Name: "{userprograms}\Clock Sheet.lnk"
Type: files; Name: "{userdesktop}\Clock Sheet.lnk"

[Icons]
Name: "{userprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"; Parameters: "--toggle"; AppUserModelID: "Dropdeck"
Name: "{userdesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Parameters: "--toggle"; Tasks: desktopicon

[Registry]
; Settings and the toast app id are written by the app; remove them on uninstall.
Root: HKCU; Subkey: "Software\Dropdeck"; Flags: uninsdeletekey dontcreatekey
Root: HKCU; Subkey: "Software\Classes\AppUserModelId\Dropdeck"; Flags: uninsdeletekey dontcreatekey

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
  Result := ExpandConstant('{localappdata}\Dropdeck');
end;

// A running copy (installed or dev) holds files open: ask it to quit before copying.
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Code: Integer;
begin
  if FileExists(ExpandConstant('{app}\{#AppExe}')) then
    Exec(ExpandConstant('{app}\{#AppExe}'), '--quit', '', SW_HIDE, ewWaitUntilTerminated, Code);
  // Clock Sheet 0.1.x, the old name
  if FileExists(ExpandConstant('{localappdata}\Programs\Clock Sheet\ClockSheet.exe')) then
    Exec(ExpandConstant('{localappdata}\Programs\Clock Sheet\ClockSheet.exe'), '--quit', '', SW_HIDE, ewWaitUntilTerminated, Code);
  Sleep(800);
  Result := '';
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  HasOwnData: Boolean;
begin
  if CurUninstallStep <> usPostUninstall then Exit;
  DeleteFile(DataDir() + '\lyrics.db');   // caches are never worth keeping
  DeleteFile(DataDir() + '\school.json'); // (the school feed link itself is in the registry key above)
  DeleteFile(DataDir() + '\weather.json');
  HasOwnData := FileExists(DataDir() + '\events.json') or FileExists(DataDir() + '\notes.json');
  if HasOwnData and not UninstallSilent() then
  begin
    if MsgBox('Also delete your Dropdeck calendar events and notes?', mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
      DelTree(DataDir(), True, True, True)
    else
      DeleteFile(DataDir() + '\status.txt');
  end
  else if not HasOwnData then
    DelTree(DataDir(), True, True, True);
end;
