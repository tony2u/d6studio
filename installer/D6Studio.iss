; D6 Studio's Setup.
;
; Installs D6 Studio into an installed Delphi 6 with Update 2, patches that Delphi 6's RTL and
; VCL in place (patch\patch.ps1 applies the differences), and adds the AI assistant and Git
; experts, the Windows 11 components and the demos. source\README.md describes what it changes
; and what uninstalling gives back.
;
; Build it with tools\release\Make-Installer.ps1, which assembles payload\ and the list of the
; files to install, payload-files.iss, and then runs Inno Setup 6's ISCC.exe on this file.
;
; Delphi 6's own folder is DefaultDirName: Setup finds it through RootDir of
; HKEY_CURRENT_USER or HKEY_LOCAL_MACHINE\Software\Borland\Delphi\6.0. For a test of Setup on a
; copy of Delphi 6, /Delphi=<folder> chooses it and /SystemFolder=<folder> the 32-bit system
; folder (SysWOW64) patch.ps1 and inuse.ps1 read the packages from; /WinHelp=no leaves the
; WinHelp viewer alone.

[Setup]
AppName=D6 Studio
AppVerName=D6 Studio 2.2.7.0
AppId={{A6299721-8ECC-4022-BA1A-92E417AFEE55}
AppVersion=2.2.7.0
AppPublisher=iznoguuud
AppPublisherURL=https://github.com/tony2u/d6studio
AppSupportURL=https://github.com/tony2u/d6studio
AppUpdatesURL=https://github.com/tony2u/d6studio/releases/latest
DefaultDirName={code:DelphiDir}
DefaultGroupName=D6 Studio
OutputBaseFilename=D6Studio-2.2.7.0-setup
OutputDir=..\dist
UninstallDisplayIcon={app}\Bin\D6Studio.exe
UninstallDisplayName=D6 Studio
UninstallFilesDir={app}\D6Studio
Compression=lzma2/max
SolidCompression=yes
DisableDirPage=yes
DisableProgramGroupPage=yes
ChangesAssociations=yes
ShowLanguageDialog=no
LicenseFile=payload\Bin\LICENSE.txt
SetupIconFile=..\source\D6Studio.ico
WizardStyle=modern
PrivilegesRequired=admin
; Delphi 6's settings, and so the packages it loads, are per user (HKEY_CURRENT_USER): Setup
; writes there as the installing user, as Delphi 6 itself does
UsedUserAreasWarning=no
MinVersion=10.0.18362
CloseApplications=yes
RestartApplications=no

[Files]
; the JetBrains Mono font, the code editor's default: Windows' Fonts folder, kept when D6 Studio goes
Source: "fonts\JetBrainsMono-Regular.ttf"; DestDir: "{commonfonts}"; FontInstall: "JetBrains Mono"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "fonts\JetBrainsMono-Bold.ttf"; DestDir: "{commonfonts}"; FontInstall: "JetBrains Mono"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "fonts\JetBrainsMono-Italic.ttf"; DestDir: "{commonfonts}"; FontInstall: "JetBrains Mono"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "fonts\JetBrainsMono-BoldItalic.ttf"; DestDir: "{commonfonts}"; FontInstall: "JetBrains Mono"; Flags: onlyifdoesntexist uninsneveruninstall
; the patch and the WinHelp viewer are only extracted (ExtractTemporaryFiles in [Code]); the
; path after {tmp} keeps the {app} of DestDir as it stands, which is how Setup finds them again
Source: "payload\patch\*"; DestDir: "{app}\D6Studio\Patch"; Flags: dontcopy recursesubdirs createallsubdirs
Source: "payload\winhelp\*"; DestDir: "{app}\D6Studio\WinHelpSrc"; Flags: dontcopy recursesubdirs createallsubdirs
Source: "payload\inuse.ps1"; DestDir: "{app}\D6Studio"; Flags: dontcopy
Source: "payload\winhelp.ps1"; DestDir: "{tmp}"; Flags: dontcopy
; the files Make-Installer.ps1 lists: Bin, the experts and the components in Projects\Bpl, the
; Windows 11 units and the demos, each with its backup before it is replaced
; Roboto, Android's typeface: a Material control whose font is a raster font draws its text in it on Windows
Source: "fonts\Roboto-Regular.ttf"; DestDir: "{commonfonts}"; FontInstall: "Roboto"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "fonts\Roboto-Medium.ttf"; DestDir: "{commonfonts}"; FontInstall: "Roboto"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "fonts\Roboto-Bold.ttf"; DestDir: "{commonfonts}"; FontInstall: "Roboto"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "fonts\Roboto-Italic.ttf"; DestDir: "{commonfonts}"; FontInstall: "Roboto"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "fonts\Roboto-BoldItalic.ttf"; DestDir: "{commonfonts}"; FontInstall: "Roboto"; Flags: onlyifdoesntexist uninsneveruninstall
#include "payload-files.iss"
; D6 Studio's settings, as they are left: an update keeps the ones of the installation
Source: "payload\Bin\D6Studio.ini"; DestDir: "{app}\Bin"; Flags: onlyifdoesntexist

[Dirs]
Name: "{app}\Bin"; Flags: uninsneveruninstall
Name: "{app}\Lib"; Flags: uninsneveruninstall
Name: "{app}\Projects"; Flags: uninsneveruninstall
Name: "{app}\D6Studio"; Flags: uninsneveruninstall

[Registry]
; the experts and the components, as Delphi 6's installed packages: both the IDE and D6 Studio
; load the design packages of this list (Components | Install Packages)
Root: HKCU; Subkey: "Software\Borland\Delphi\6.0\Known Packages"; ValueType: string; ValueName: "{app}\Projects\Bpl\AiHarness.bpl"; ValueData: "AI Harness"; Tasks: aiharness; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Borland\Delphi\6.0\Known Packages"; ValueType: string; ValueName: "{app}\Projects\Bpl\GitExpert.bpl"; ValueData: "Git"; Tasks: gitexpert; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Borland\Delphi\6.0\Known Packages"; ValueType: string; ValueName: "{app}\Projects\Bpl\W11Components60.bpl"; ValueData: "Windows 11 Components"; Tasks: w11; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Borland\Delphi\6.0\Known Packages"; ValueType: string; ValueName: "{app}\Projects\Bpl\dclW11Components60.bpl"; ValueData: "Windows 11 Components (design)"; Tasks: w11; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Borland\Delphi\6.0\Known Packages"; ValueType: string; ValueName: "{app}\Projects\Bpl\MaterialControls60.bpl"; ValueData: "Material Controls"; Tasks: material; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Borland\Delphi\6.0\Known Packages"; ValueType: string; ValueName: "{app}\Projects\Bpl\dclMaterialControls60.bpl"; ValueData: "Material Controls (design)"; Tasks: material; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Borland\Delphi\6.0\Known Packages"; ValueType: string; ValueName: "{app}\Projects\Bpl\dclImageCollection60.bpl"; ValueData: "Image Collection Components (design)"; Flags: uninsdeletevalue

; the file associations, each off by default
Root: HKA; Subkey: "Software\Classes\.dpr"; ValueType: String; ValueData: "D6Studio.dpr"; Tasks: assoc\dpr; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\.dpr\OpenWithProgids"; ValueName: "D6Studio.dpr"; ValueType: String; Tasks: assoc\dpr; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\D6Studio.dpr"; ValueType: String; ValueData: "Delphi project"; Tasks: assoc\dpr; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\D6Studio.dpr\DefaultIcon"; ValueType: String; ValueData: "{app}\Bin\D6Studio.exe,0"; Tasks: assoc\dpr
Root: HKA; Subkey: "Software\Classes\D6Studio.dpr\shell\open\command"; ValueType: String; ValueData: """{app}\Bin\D6Studio.exe"" ""%1"""; Tasks: assoc\dpr
Root: HKA; Subkey: "Software\Classes\.dpk"; ValueType: String; ValueData: "D6Studio.dpk"; Tasks: assoc\dpk; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\.dpk\OpenWithProgids"; ValueName: "D6Studio.dpk"; ValueType: String; Tasks: assoc\dpk; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\D6Studio.dpk"; ValueType: String; ValueData: "Delphi package"; Tasks: assoc\dpk; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\D6Studio.dpk\DefaultIcon"; ValueType: String; ValueData: "{app}\Bin\D6Studio.exe,0"; Tasks: assoc\dpk
Root: HKA; Subkey: "Software\Classes\D6Studio.dpk\shell\open\command"; ValueType: String; ValueData: """{app}\Bin\D6Studio.exe"" ""%1"""; Tasks: assoc\dpk
Root: HKA; Subkey: "Software\Classes\.bpg"; ValueType: String; ValueData: "D6Studio.bpg"; Tasks: assoc\bpg; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\.bpg\OpenWithProgids"; ValueName: "D6Studio.bpg"; ValueType: String; Tasks: assoc\bpg; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\D6Studio.bpg"; ValueType: String; ValueData: "Delphi project group"; Tasks: assoc\bpg; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\D6Studio.bpg\DefaultIcon"; ValueType: String; ValueData: "{app}\Bin\D6Studio.exe,0"; Tasks: assoc\bpg
Root: HKA; Subkey: "Software\Classes\D6Studio.bpg\shell\open\command"; ValueType: String; ValueData: """{app}\Bin\D6Studio.exe"" ""%1"""; Tasks: assoc\bpg
Root: HKA; Subkey: "Software\Classes\.pas"; ValueType: String; ValueData: "D6Studio.pas"; Tasks: assoc\pas; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\.pas\OpenWithProgids"; ValueName: "D6Studio.pas"; ValueType: String; Tasks: assoc\pas; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\D6Studio.pas"; ValueType: String; ValueData: "Delphi unit"; Tasks: assoc\pas; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\D6Studio.pas\DefaultIcon"; ValueType: String; ValueData: "{app}\Bin\D6Studio.exe,0"; Tasks: assoc\pas
Root: HKA; Subkey: "Software\Classes\D6Studio.pas\shell\open\command"; ValueType: String; ValueData: """{app}\Bin\D6Studio.exe"" ""%1"""; Tasks: assoc\pas
Root: HKA; Subkey: "Software\Classes\.dfm"; ValueType: String; ValueData: "D6Studio.dfm"; Tasks: assoc\dfm; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\.dfm\OpenWithProgids"; ValueName: "D6Studio.dfm"; ValueType: String; Tasks: assoc\dfm; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\D6Studio.dfm"; ValueType: String; ValueData: "Delphi form"; Tasks: assoc\dfm; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\D6Studio.dfm\DefaultIcon"; ValueType: String; ValueData: "{app}\Bin\D6Studio.exe,0"; Tasks: assoc\dfm
Root: HKA; Subkey: "Software\Classes\D6Studio.dfm\shell\open\command"; ValueType: String; ValueData: """{app}\Bin\D6Studio.exe"" ""%1"""; Tasks: assoc\dfm
Root: HKA; Subkey: "Software\Classes\.inc"; ValueType: String; ValueData: "D6Studio.inc"; Tasks: assoc\inc; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\.inc\OpenWithProgids"; ValueName: "D6Studio.inc"; ValueType: String; Tasks: assoc\inc; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\D6Studio.inc"; ValueType: String; ValueData: "Delphi include file"; Tasks: assoc\inc; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\D6Studio.inc\DefaultIcon"; ValueType: String; ValueData: "{app}\Bin\D6Studio.exe,0"; Tasks: assoc\inc
Root: HKA; Subkey: "Software\Classes\D6Studio.inc\shell\open\command"; ValueType: String; ValueData: """{app}\Bin\D6Studio.exe"" ""%1"""; Tasks: assoc\inc
Root: HKA; Subkey: "Software\Classes\.res"; ValueType: String; ValueData: "D6Studio.res"; Tasks: assoc\res; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\.res\OpenWithProgids"; ValueName: "D6Studio.res"; ValueType: String; Tasks: assoc\res; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\D6Studio.res"; ValueType: String; ValueData: "Resource file"; Tasks: assoc\res; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\D6Studio.res\DefaultIcon"; ValueType: String; ValueData: "{app}\Bin\D6Studio.exe,0"; Tasks: assoc\res
Root: HKA; Subkey: "Software\Classes\D6Studio.res\shell\open\command"; ValueType: String; ValueData: """{app}\Bin\D6Studio.exe"" ""%1"""; Tasks: assoc\res
Root: HKA; Subkey: "Software\Classes\.rc"; ValueType: String; ValueData: "D6Studio.rc"; Tasks: assoc\rc; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\.rc\OpenWithProgids"; ValueName: "D6Studio.rc"; ValueType: String; Tasks: assoc\rc; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\D6Studio.rc"; ValueType: String; ValueData: "Resource script"; Tasks: assoc\rc; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\D6Studio.rc\DefaultIcon"; ValueType: String; ValueData: "{app}\Bin\D6Studio.exe,0"; Tasks: assoc\rc
Root: HKA; Subkey: "Software\Classes\D6Studio.rc\shell\open\command"; ValueType: String; ValueData: """{app}\Bin\D6Studio.exe"" ""%1"""; Tasks: assoc\rc
Root: HKA; Subkey: "Software\Classes\.tlb"; ValueType: String; ValueData: "D6Studio.tlb"; Tasks: assoc\tlb; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\.tlb\OpenWithProgids"; ValueName: "D6Studio.tlb"; ValueType: String; Tasks: assoc\tlb; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "Software\Classes\D6Studio.tlb"; ValueType: String; ValueData: "Type library"; Tasks: assoc\tlb; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\D6Studio.tlb\DefaultIcon"; ValueType: String; ValueData: "{app}\Bin\D6Studio.exe,0"; Tasks: assoc\tlb
Root: HKA; Subkey: "Software\Classes\D6Studio.tlb\shell\open\command"; ValueType: String; ValueData: """{app}\Bin\D6Studio.exe"" ""%1"""; Tasks: assoc\tlb

[Tasks]
Name: "startmenu"; Description: "Create a &Start menu group (D6 Studio, its documents, Uninstall)"; GroupDescription: "{cm:AdditionalIcons}"
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "assoc"; Description: "Open these files with D6 Studio"; GroupDescription: "File associations:"
Name: "assoc\dpr"; Description: "Projects (.dpr)"; GroupDescription: "File associations:"
Name: "assoc\dpk"; Description: "Packages (.dpk)"; GroupDescription: "File associations:"
Name: "assoc\bpg"; Description: "Project groups (.bpg)"; GroupDescription: "File associations:"
Name: "assoc\pas"; Description: "Units (.pas)"; GroupDescription: "File associations:"
Name: "assoc\dfm"; Description: "Forms (.dfm)"; GroupDescription: "File associations:"
Name: "assoc\inc"; Description: "Include files (.inc)"; GroupDescription: "File associations:"
Name: "assoc\res"; Description: "Compiled resources (.res)"; GroupDescription: "File associations:"
Name: "assoc\rc"; Description: "Resource scripts (.rc)"; GroupDescription: "File associations:"
Name: "assoc\tlb"; Description: "Type libraries (.tlb)"; GroupDescription: "File associations:"
Name: "aiharness"; Description: "&AI assistant, an expert of the IDE (View > AI Assistant)"; GroupDescription: "Components:"
Name: "gitexpert"; Description: "&Git, an expert of the IDE (View > Git, View > Git History)"; GroupDescription: "Components:"
Name: "w11"; Description: "&Windows 11 components: four palette pages of controls in the style of Windows 11, their units on the library path, the W11Demo gallery"; GroupDescription: "Components:"
Name: "material"; Description: "&Material controls of Android forms: the palette page Material Controls, their units on the library path, their text in Roboto"; GroupDescription: "Components:"

[Icons]
Name: "{group}\D6 Studio"; Filename: "{app}\Bin\D6Studio.exe"; WorkingDir: "{app}\Bin"; Tasks: startmenu
Name: "{group}\D6 Studio Read Me"; Filename: "{app}\Bin\README.md"; Tasks: startmenu
Name: "{group}\D6 Studio Compared with Delphi 6"; Filename: "{app}\Bin\FEATURES.md"; Tasks: startmenu
Name: "{group}\Android Programs with D6 Studio"; Filename: "{app}\Bin\ANDROID.md"; Tasks: startmenu
Name: "{group}\D6 Studio Release Notes"; Filename: "{app}\Bin\RELEASE-NOTES.md"; Tasks: startmenu
Name: "{group}\D6 Studio Command-Line Build"; Filename: "{app}\Bin\D6BUILD.md"; Tasks: startmenu
Name: "{group}\Modernized RTL and VCL"; Filename: "{app}\Bin\MODERNIZATION.md"; Tasks: startmenu
Name: "{group}\D6 Studio License"; Filename: "{app}\Bin\LICENSE.txt"; Tasks: startmenu
Name: "{group}\Uninstall D6 Studio"; Filename: "{uninstallexe}"; Tasks: startmenu
Name: "{autodesktop}\D6 Studio"; Filename: "{app}\Bin\D6Studio.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\Bin\D6Studio.exe"; Description: "{cm:LaunchProgram,D6 Studio}"; Flags: postinstall skipifsilent nowait

[InstallDelete]
; an earlier version put the demos straight in Demos: 2.2.2.0 has them under Demos\D6Studio, a folder each
Type: filesandordirs; Name: "{app}\Demos\AndroidDemos"
Type: filesandordirs; Name: "{app}\Demos\ModernDemo"
Type: filesandordirs; Name: "{app}\Demos\OtaDemo"
Type: filesandordirs; Name: "{app}\Demos\W11Demo"

[UninstallDelete]
Type: files; Name: "{app}\Bin\dcc32u8.exe"
; the files D6 Studio writes in Bin: its settings, a crash log and its report, the imports and
; debug output it keeps there
Type: files; Name: "{app}\Bin\D6Studio.ini"
Type: files; Name: "{app}\Bin\D6Studio.dof"
Type: files; Name: "{app}\Bin\error.log"
Type: files; Name: "{app}\Bin\import.log"
Type: files; Name: "{app}\Bin\bugreport.txt"
Type: filesandordirs; Name: "{app}\Bin\Debug"
Type: filesandordirs; Name: "{app}\Bin\Imports"
; the help Setup installs into Delphi 6's Help folder
Type: files; Name: "{app}\Help\D6Studio.hlp"
Type: files; Name: "{app}\Help\D6Studio.cnt"

[Code]
const
  DelphiKey = 'Software\Borland\Delphi\6.0';
  DelphiKeyWow = 'SOFTWARE\WOW6432Node\Borland\Delphi\6.0';
  KnownPackagesKey = 'Known Packages';
  LibraryKey = 'Library';
  UninstallRoot = 'Software\Microsoft\Windows\CurrentVersion\Uninstall';
  PatchDone = 'patch.ps1: done';
  InUseDone = 'inuse.ps1: done';
  CRLF = #13#10;

var
  DelphiPath: String;
  StudioPath: String;
  BinPath: String;
  BplPath: String;
  SystemOverride: String;
  SkipWinHelp: Boolean;
  IsUpdate: Boolean;
  PatchApplied: Boolean;
  InstallSucceeded: Boolean;
  RestoreFailed: Boolean;

function DelphiDir(Param: String): String;
begin
  Result := DelphiPath;
end;

function AppUninstallKey: String;
begin
  Result := UninstallRoot + '\' + Chr(123) + 'A6299721-8ECC-4022-BA1A-92E417AFEE55' + Chr(125) + '_is1';
end;

function RemoveTrailingSlash(const S: String): String;
begin
  Result := S;
  while (Length(Result) > 1) and (Result[Length(Result)] = '\') do
    Delete(Result, Length(Result), 1);
end;

function FindDelphi: String;
var
  S: String;
begin
  S := ExpandConstant('{param:Delphi|}');
  if S = '' then
    S := ExpandConstant('{param:delphi|}');
  if S = '' then
    RegQueryStringValue(HKCU, DelphiKey, 'RootDir', S);
  if S = '' then
    RegQueryStringValue(HKLM, DelphiKeyWow, 'RootDir', S);
  if S = '' then
    RegQueryStringValue(HKLM, DelphiKey, 'RootDir', S);
  Result := RemoveTrailingSlash(Trim(S));
end;

function InstalledAt: String;
var
  S: String;
begin
  Result := '';
  if RegQueryStringValue(HKLM, AppUninstallKey, 'Inno Setup: App Path', S) then
    Result := S
  else if RegQueryStringValue(HKCU, AppUninstallKey, 'Inno Setup: App Path', S) then
    Result := S
  else if RegQueryStringValue(HKLM, AppUninstallKey, 'InstallLocation', S) then
    Result := S
  else if RegQueryStringValue(HKCU, AppUninstallKey, 'InstallLocation', S) then
    Result := S;
  Result := RemoveTrailingSlash(Trim(Result));
end;

{ another D6 Studio (another AppId, an older release): its DisplayName in Windows' list of programs }
function OtherInstall: String;
var
  Names: TArrayOfString;
  I: Integer;
  Name, Display: String;
begin
  Result := '';
  if RegGetSubkeyNames(HKLM, UninstallRoot, Names) then
    for I := 0 to GetArrayLength(Names) - 1 do
    begin
      Name := Names[I];
      if Name = ExtractFileName(AppUninstallKey) then Continue;
      if RegQueryStringValue(HKLM, UninstallRoot + '\' + Name, 'DisplayName', Display) and
         (CompareText(Display, 'D6 Studio') = 0) then
      begin
        Result := Name;
        Exit;
      end;
    end;
  if RegGetSubkeyNames(HKCU, UninstallRoot, Names) then
    for I := 0 to GetArrayLength(Names) - 1 do
    begin
      Name := Names[I];
      if Name = ExtractFileName(AppUninstallKey) then Continue;
      if RegQueryStringValue(HKCU, UninstallRoot + '\' + Name, 'DisplayName', Display) and
         (CompareText(Display, 'D6 Studio') = 0) then
      begin
        Result := Name;
        Exit;
      end;
    end;
end;

{ another D6 Studio's uninstaller: its UninstallString }
function OtherUninstall(const Name: String): String;
begin
  Result := '';
  if not RegQueryStringValue(HKLM, UninstallRoot + '\' + Name, 'UninstallString', Result) then
    RegQueryStringValue(HKCU, UninstallRoot + '\' + Name, 'UninstallString', Result);
end;

function InitializeSetup: Boolean;
var
  Other, Cmd: String;
  Code: Integer;
begin
  Result := False;
  DelphiPath := FindDelphi;
  if (DelphiPath = '') or (not FileExists(DelphiPath + '\Bin\dcc32.exe')) then
  begin
    MsgBox('Setup needs an installed Delphi 6 (Update 2): it found none.' + CRLF + CRLF +
      'Delphi 6 is looked for through RootDir of' + CRLF +
      'HKEY_CURRENT_USER\Software\Borland\Delphi\6.0' + CRLF +
      'or HKEY_LOCAL_MACHINE\Software\Borland\Delphi\6.0.', mbError, MB_OK);
    Exit;
  end;
  BinPath := DelphiPath + '\Bin';
  StudioPath := DelphiPath + '\D6Studio';
  BplPath := DelphiPath + '\Projects\Bpl';
  SystemOverride := RemoveTrailingSlash(ExpandConstant('{param:SystemFolder|}'));
  if SystemOverride = '' then
    SystemOverride := RemoveTrailingSlash(ExpandConstant('{param:sysfolder|}'));
  SkipWinHelp := CompareText(ExpandConstant('{param:WinHelp|yes}'), 'no') = 0;

  Other := InstalledAt;
  if Other <> '' then
  begin
    if CompareText(Other, DelphiPath) <> 0 then
    begin
      MsgBox('D6 Studio is installed in another Delphi 6:' + CRLF + CRLF + Other + CRLF + CRLF +
        'Uninstall it first (Windows'' Settings, Apps), then run Setup again.', mbError, MB_OK);
      Exit;
    end;
    IsUpdate := True;
  end
  else
  begin
    Other := OtherInstall;
    if Other <> '' then
    begin
      if MsgBox('D6 Studio is already installed. Remove it now with its own uninstaller?',
         mbConfirmation, MB_YESNO or MB_DEFBUTTON1) = IDYES then
      begin
        Cmd := OtherUninstall(Other);
        if Cmd <> '' then
          Exec(ExpandConstant('{sys}\cmd.exe'),
            '/c ' + Cmd + ' /SILENT /SUPPRESSMSGBOXES /NORESTART', '',
            SW_SHOW, ewWaitUntilTerminated, Code);
      end;
      if OtherInstall <> '' then
      begin
        MsgBox('D6 Studio is still installed. Uninstall it (Windows'' Settings, Apps), ' +
          'then run Setup again.', mbError, MB_OK);
        Exit;
      end;
    end;
    { an installation that did not finish: its uninstaller is gone, its folder is not }
    if FileExists(BinPath + '\D6Studio.exe') and DirExists(StudioPath) and
       (not FileExists(StudioPath + '\unins000.exe')) then
    begin
      MsgBox('An earlier D6 Studio installation left ' + StudioPath + ' behind.' + CRLF + CRLF +
        'Remove that folder, then run Setup again.', mbError, MB_OK);
      Exit;
    end;
  end;
  Result := True;
end;

{ ---- the patch: patch.ps1, and the programs that use Delphi 6's run-time packages ---- }

function PatchRoot: String;
begin
  Result := ExpandConstant('{tmp}') + '\{app}\D6Studio\Patch';
end;

function WinHelpSrc: String;
begin
  Result := ExpandConstant('{tmp}') + '\{app}\D6Studio\WinHelpSrc';
end;

function ReadTextFile(const FileName: String): String;
var
  A: AnsiString;
begin
  Result := '';
  if LoadStringFromFile(FileName, A) then
    Result := A;
end;

{ the tail of a log for a message box }
function Tail(const S: String): String;
begin
  Result := S;
  if Length(Result) > 1800 then
    Result := '...' + Copy(Result, Length(Result) - 1800, 1800);
  Result := Trim(Result);
end;

{ runs cmd /c powershell ... with the output in Log; True when the process started }
function RunPowerShell(const ScriptFile, Params, Log: String; var Code: Integer): Boolean;
var
  CmdLine: String;
begin
  { Windows PowerShell's own modules: a PSModulePath that names PowerShell 7's modules (a
    PowerShell 7 installed beside it) makes its module auto-loading take those, which fail }
  CmdLine := '/c set "PSModulePath=' + ExpandConstant('{sys}\WindowsPowerShell\v1.0\Modules') +
    '" & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' + ScriptFile + '" ' +
    Params + ' > "' + Log + '" 2>&1';
  Result := Exec(ExpandConstant('{sys}\cmd.exe'), CmdLine, '', SW_HIDE, ewWaitUntilTerminated, Code);
end;

{ patch.ps1 on Delphi 6: -Check (nothing changes), the patch, or -Restore }
function RunPatch(Check, Restore, Setup: Boolean; const Log: String): Boolean;
var
  Script, Params, Text: String;
  Code: Integer;
begin
  Result := False;
  Script := PatchRoot + '\patch.ps1';
  if Restore then
    Script := StudioPath + '\patch.ps1';
  if not FileExists(Script) then Exit;
  Params := '-Delphi "' + DelphiPath + '"';
  if SystemOverride <> '' then
    Params := Params + ' -SystemFolder "' + SystemOverride + '"';
  if Check then Params := Params + ' -Check';
  if Restore then Params := Params + ' -Restore';
  if Setup then Params := Params + ' -Setup';
  if not RunPowerShell(Script, Params, Log, Code) then Exit;
  Text := ReadTextFile(Log);
  Result := (Code = 0) and (Pos(PatchDone, Text) > 0);
end;

{ the processes that use Delphi 6's packages: their lines, '' when none }
function ProgramsInUse(const ScriptFile: String): String;
var
  Params, Text: String;
  Code, P: Integer;
begin
  Result := '';
  if not FileExists(ScriptFile) then Exit;
  Params := '-Delphi "' + DelphiPath + '"';
  if SystemOverride <> '' then
    Params := Params + ' -SystemFolder "' + SystemOverride + '"';
  if not RunPowerShell(ScriptFile, Params, ExpandConstant('{tmp}\inuse.log'), Code) then Exit;
  Text := ReadTextFile(ExpandConstant('{tmp}\inuse.log'));
  P := Pos(InUseDone, Text);
  if P = 0 then Exit;
  Text := Trim(Copy(Text, 1, P - 1));
  Result := Trim(Text);
end;

{ waits until no program uses the packages the patch replaces (Close them, Retry) }
function WaitNotInUse(const ScriptFile: String): Boolean;
var
  Programs: String;
begin
  Result := False;
  repeat
    Programs := ProgramsInUse(ScriptFile);
    if Programs = '' then
    begin
      Result := True;
      Exit;
    end;
    if WizardSilent then Exit;
    if MsgBox('These programs use Delphi 6''s run-time packages, which Setup replaces:' +
      CRLF + CRLF + Programs + CRLF + CRLF +
      'Close them, then choose Retry.', mbError, MB_RETRYCANCEL) <> IDRETRY then
      Exit;
  until False;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Log: String;
begin
  Result := '';
  try
    ExtractTemporaryFiles('{app}\D6Studio\Patch\*');
    ExtractTemporaryFile('inuse.ps1');
    ExtractTemporaryFile('winhelp.ps1');
    if not SkipWinHelp then
      ExtractTemporaryFiles('{app}\D6Studio\WinHelpSrc\*');
  except
    Result := 'Setup''s files could not be extracted: ' + GetExceptionMessage;
    Exit;
  end;
  if not WaitNotInUse(ExpandConstant('{tmp}\inuse.ps1')) then
  begin
    Result := 'D6 Studio was not installed: close the programs that use Delphi 6''s ' +
      'run-time packages, then run Setup again.';
    Exit;
  end;
  Log := ExpandConstant('{tmp}\patch-check.log');
  if not RunPatch(True, False, False, Log) then
  begin
    Result := 'Delphi 6 cannot be patched, so D6 Studio was not installed:' + CRLF + CRLF +
      Tail(ReadTextFile(Log));
    Exit;
  end;
  Log := ExpandConstant('{tmp}\patch.log');
  if not RunPatch(False, False, False, Log) then
  begin
    Result := 'Delphi 6 could not be patched, so D6 Studio was not installed:' + CRLF + CRLF +
      Tail(ReadTextFile(Log));
    Exit;
  end;
  PatchApplied := True;
end;

{ ---- the files Setup adds: a file that was there before is kept for uninstall ---- }

procedure BackupFile(const Rel: String);
var
  Target, Backup: String;
begin
  if IsUpdate then Exit;
  Target := DelphiPath + '\' + Rel;
  Backup := StudioPath + '\Backup\Replaced\' + Rel;
  if FileExists(Target) and (not FileExists(Backup)) then
  begin
    ForceDirectories(ExtractFileDir(Backup));
    CopyFile(Target, Backup, False);
  end;
end;

{ the tree of Dir below Root, a path each: Dirs with a trailing backslash }
procedure Walk(const Dir, Rel: String; var Lines: TArrayOfString; var Count: Integer);
var
  FR: TFindRec;
  R: String;
begin
  if not FindFirst(Dir + '\*', FR) then Exit;
  try
    repeat
      if (FR.Name = '.') or (FR.Name = '..') then Continue;
      R := Rel + FR.Name;
      if (FR.Attributes and $10) <> 0 then
      begin
        SetArrayLength(Lines, Count + 1);
        Lines[Count] := R + '\';
        Inc(Count);
        Walk(Dir + '\' + FR.Name, R + '\', Lines, Count);
      end
      else
      begin
        SetArrayLength(Lines, Count + 1);
        Lines[Count] := R;
        Inc(Count);
      end;
    until not FindNext(FR);
  finally
    FindClose(FR);
  end;
end;

procedure RestoreFrom(const Dir, Rel: String);
var
  FR: TFindRec;
  R, Target: String;
begin
  if not FindFirst(Dir + '\*', FR) then Exit;
  try
    repeat
      if (FR.Name = '.') or (FR.Name = '..') then Continue;
      R := Rel + FR.Name;
      if (FR.Attributes and $10) <> 0 then
        RestoreFrom(Dir + '\' + FR.Name, R + '\')
      else
      begin
        Target := DelphiPath + '\' + R;
        ForceDirectories(ExtractFileDir(Target));
        try
          CopyFile(Dir + '\' + FR.Name, Target, False);
        except
        end;
      end;
    until not FindNext(FR);
  finally
    FindClose(FR);
  end;
end;

{ the files of a component that this update leaves out }
procedure RemoveExpert(const Bpl, ValueName: String);
begin
  DeleteFile(BplPath + '\' + Bpl);
  RegDeleteValue(HKCU, DelphiKey + '\' + KnownPackagesKey, ValueName);
end;

procedure RemoveW11;
begin
  DeleteFile(BplPath + '\W11Components60.bpl');
  DeleteFile(BplPath + '\W11Components.dcp');
  DeleteFile(BplPath + '\dclW11Components60.bpl');
  { the names before 1.9.4.2 }
  DeleteFile(BplPath + '\W11Components.bpl');
  DeleteFile(BplPath + '\dclW11Components.bpl');
  RegDeleteValue(HKCU, DelphiKey + '\' + KnownPackagesKey, BplPath + '\W11Components60.bpl');
  RegDeleteValue(HKCU, DelphiKey + '\' + KnownPackagesKey, BplPath + '\dclW11Components60.bpl');
  RegDeleteValue(HKCU, DelphiKey + '\' + KnownPackagesKey, BplPath + '\W11Components.bpl');
  RegDeleteValue(HKCU, DelphiKey + '\' + KnownPackagesKey, BplPath + '\dclW11Components.bpl');
  DelTree(DelphiPath + '\Components\W11', True, True, True);
  DelTree(DelphiPath + '\Demos\W11Demo', True, True, True);
end;

{ the old package names an update from before 1.9.4.2 leaves beside the new ones }
procedure RemoveOldW11;
begin
  if not IsUpdate then Exit;
  DeleteFile(BplPath + '\W11Components.bpl');
  DeleteFile(BplPath + '\dclW11Components.bpl');
  RegDeleteValue(HKCU, DelphiKey + '\' + KnownPackagesKey, BplPath + '\W11Components.bpl');
  RegDeleteValue(HKCU, DelphiKey + '\' + KnownPackagesKey, BplPath + '\dclW11Components.bpl');
end;

{ the Material controls: their packages, their palette page and their units }
procedure RemoveMaterial;
begin
  DeleteFile(BplPath + '\MaterialControls60.bpl');
  DeleteFile(BplPath + '\MaterialControls.dcp');
  DeleteFile(BplPath + '\dclMaterialControls60.bpl');
  DeleteFile(BplPath + '\dclMaterialControls.dcp');
  RegDeleteValue(HKCU, DelphiKey + '\' + KnownPackagesKey, BplPath + '\MaterialControls60.bpl');
  RegDeleteValue(HKCU, DelphiKey + '\' + KnownPackagesKey, BplPath + '\dclMaterialControls60.bpl');
  DelTree(DelphiPath + '\Components\Android', True, True, True);
end;

procedure RemoveLeftOut;
begin
  if not IsUpdate then Exit;
  if not WizardIsTaskSelected('aiharness') then
    RemoveExpert('AiHarness.bpl', BplPath + '\AiHarness.bpl');
  if not WizardIsTaskSelected('gitexpert') then
    RemoveExpert('GitExpert.bpl', BplPath + '\GitExpert.bpl');
  if not WizardIsTaskSelected('w11') then
    RemoveW11;
  if not WizardIsTaskSelected('material') then
    RemoveMaterial;
end;

{ ---- the UTF-8 compiler: dcc32.exe under another name, with the manifest beside it ---- }

procedure CreateUtf8Compiler;
var
  Dcc, U8: String;
  Code: Integer;
begin
  Dcc := BinPath + '\dcc32.exe';
  U8 := BinPath + '\dcc32u8.exe';
  if FileExists(U8) or (not FileExists(Dcc)) then Exit;
  Exec(ExpandConstant('{sys}\cmd.exe'), '/c mklink /H "' + U8 + '" "' + Dcc + '"', '',
    SW_HIDE, ewWaitUntilTerminated, Code);
  if not FileExists(U8) then
    CopyFile(Dcc, U8, False);
end;

{ ---- the library path: Delphi 6's Library\Search Path gets Components\W11 ---- }

procedure AddOnePath(const Entry: String);
var
  S: String;
begin
  if not RegQueryStringValue(HKCU, DelphiKey + '\' + LibraryKey, 'Search Path', S) then
    S := '';
  if Pos(';' + Entry + ';', ';' + S + ';') = 0 then
  begin
    if (S <> '') and (S[Length(S)] <> ';') then S := S + ';';
    RegWriteStringValue(HKCU, DelphiKey + '\' + LibraryKey, 'Search Path', S + Entry);
  end;
end;

procedure AddLibraryPath;
begin
  if WizardIsTaskSelected('w11') then
    AddOnePath(DelphiPath + '\Components\W11');
  if WizardIsTaskSelected('material') then
    AddOnePath(DelphiPath + '\Components\Android');
end;

function RemovePathEntry(const List, Entry: String): String;
var
  S, Item: String;
  P: Integer;
begin
  Result := '';
  S := List;
  repeat
    P := Pos(';', S);
    if P = 0 then
      Item := S
    else
      Item := Copy(S, 1, P - 1);
    if (Item <> '') and (CompareText(Item, Entry) <> 0) then
    begin
      if Result <> '' then
        Result := Result + ';';
      Result := Result + Item;
    end;
    if P = 0 then Break;
    S := Copy(S, P + 1, MaxInt);
  until False;
end;

procedure RemoveLibraryPath;
var
  S: String;
begin
  if RegQueryStringValue(HKCU, DelphiKey + '\' + LibraryKey, 'Search Path', S) then
  begin
    S := RemovePathEntry(S, DelphiPath + '\Components\W11');
    S := RemovePathEntry(S, DelphiPath + '\Components\Android');
    RegWriteStringValue(HKCU, DelphiKey + '\' + LibraryKey, 'Search Path', S);
  end;
end;

{ ---- the WinHelp viewer (Microsoft's, from KB917607), where Windows' stub is ---- }

function WinHelpTarget(const Rel: String): String;
var
  Name: String;
begin
  Name := ExtractFileName(Rel);
  if (CompareText(ExtractFileExt(Rel), '.dll') = 0) or
     (CompareText(Name, 'ftsrch.dll.mui') = 0) then
    Result := ExpandConstant('{sys}\') + Rel
  else
    Result := ExpandConstant('{win}\') + Rel;
end;

{ winhelp.ps1 writes the files Resource Protection kept from Setup: it takes their ownership,
  copies, and gives the owner back to TrustedInstaller. Targets: a relative path each ("|"
  between); Backup is where the copies that failed are, not the viewer's (uninstall). }
function FixWinHelp(const Targets, Backup: String): Boolean;
var
  Script, Params, Text: String;
  Code: Integer;
begin
  Result := False;
  if Targets = '' then Exit;
  Script := StudioPath + '\winhelp.ps1';
  if not FileExists(Script) then
    Script := ExpandConstant('{tmp}\winhelp.ps1');
  Params := '-Win "' + ExpandConstant('{win}') + '" -Sys "' + ExpandConstant('{sys}') +
    '" -Targets "' + Targets + '"';
  if Backup = '' then
    Params := Params + ' -Source "' + WinHelpSrc + '"'
  else
    Params := Params + ' -Backup "' + Backup + '"';
  if not RunPowerShell(Script, Params, ExpandConstant('{tmp}\winhelp.log'), Code) then Exit;
  Text := ReadTextFile(ExpandConstant('{tmp}\winhelp.log'));
  Result := (Code = 0) and (Pos('winhelp.ps1: done', Text) > 0);
  if not Result then
    Log('WinHelp: ' + Tail(Text));
end;

{ the tree of the backup, WinHelp\<rel>, copied back to the Windows folder and the 32-bit
  system folder }
procedure RestoreWinHelpTree(const Dir, Rel: String);
var
  FR: TFindRec;
  Target: String;
begin
  if not FindFirst(Dir + '\*', FR) then Exit;
  try
    repeat
      if (FR.Name = '.') or (FR.Name = '..') then Continue;
      if (FR.Attributes and $10) <> 0 then
        RestoreWinHelpTree(Dir + '\' + FR.Name, Rel + FR.Name + '\')
      else
      begin
        Target := WinHelpTarget(Rel + FR.Name);
        try
          CopyFile(Dir + '\' + FR.Name, Target, False);
        except
        end;
      end;
    until not FindNext(FR);
  finally
    FindClose(FR);
  end;
end;

procedure InstallWinHelp;
var
  Lines: TArrayOfString;
  Count, I, Failed: Integer;
  Rel, Src, Target, Backup: String;
  Added, FailedList: String;
begin
  if SkipWinHelp or (not DirExists(WinHelpSrc)) then Exit;
  Count := 0;
  Walk(WinHelpSrc, '', Lines, Count);
  Failed := 0;
  FailedList := '';
  for I := 0 to Count - 1 do
  begin
    Rel := Lines[I];
    if Rel[Length(Rel)] = '\' then Continue;
    Src := WinHelpSrc + '\' + Rel;
    Target := WinHelpTarget(Rel);
    { an update keeps the first installation's backup and list of the files it added }
    if (not IsUpdate) or ((not DirExists(StudioPath + '\WinHelp')) and
       (not FileExists(StudioPath + '\winhelp-added.txt'))) then
    begin
      if FileExists(Target) then
      begin
        Backup := StudioPath + '\WinHelp\' + Rel;
        if not FileExists(Backup) then
        begin
          ForceDirectories(ExtractFileDir(Backup));
          CopyFile(Target, Backup, False);
        end;
      end
      else
      begin
        Added := StudioPath + '\winhelp-added.txt';
        SaveStringToFile(Added, Rel + CRLF, True);
      end;
    end;
    ForceDirectories(ExtractFileDir(Target));
    try
      if not CopyFile(Src, Target, False) then
      begin
        Inc(Failed);
        if FailedList <> '' then FailedList := FailedList + '|';
        FailedList := FailedList + Rel;
        Log('WinHelp: ' + Target + ' could not be written');
      end;
    except
      Inc(Failed);
      if FailedList <> '' then FailedList := FailedList + '|';
      FailedList := FailedList + Rel;
      Log('WinHelp: ' + Target + ' could not be written: ' + GetExceptionMessage);
    end;
  end;
  { Windows Resource Protection keeps Setup from writing some of them: winhelp.ps1 takes their
    ownership, copies, and gives it back to TrustedInstaller }
  if (Failed > 0) and FixWinHelp(FailedList, '') then
  begin
    Log('WinHelp: ' + IntToStr(Failed) + ' file(s) written with their ownership taken');
    Failed := 0;
  end;
  if Failed > 0 then
  begin
    if WizardSilent then
      Log('WinHelp: ' + IntToStr(Failed) + ' file(s) could not be put in place')
    else
      MsgBox('Setup could not put all of Microsoft''s WinHelp viewer in place (' +
        IntToStr(Failed) + ' file(s)). Delphi 6''s help needs it: run Setup again as ' +
        'administrator, or install the viewer from Microsoft''s KB917607 yourself.', mbInformation, MB_OK);
  end;
end;

procedure RestoreWinHelp;
var
  Added, List: String;
  Lines: TStringList;
  Files: TArrayOfString;
  Count, I: Integer;
begin
  if FileExists(StudioPath + '\winhelp-added.txt') then
  begin
    Added := ReadTextFile(StudioPath + '\winhelp-added.txt');
    Lines := TStringList.Create;
    try
      Lines.Text := Added;
      for I := 0 to Lines.Count - 1 do
      begin
        Added := Trim(Lines[I]);
        if Added <> '' then
          try
            DeleteFile(WinHelpTarget(Added));
          except
          end;
      end;
    finally
      Lines.Free;
    end;
    DeleteFile(StudioPath + '\winhelp-added.txt');
  end;
  if DirExists(StudioPath + '\WinHelp') then
  begin
    Count := 0;
    Walk(StudioPath + '\WinHelp', '', Files, Count);
    List := '';
    for I := 0 to Count - 1 do
    begin
      if Files[I][Length(Files[I])] = '\' then Continue;
      if List <> '' then List := List + '|';
      List := List + Files[I];
    end;
    if (List <> '') and (not FixWinHelp(List, StudioPath + '\WinHelp')) then
      Log('WinHelp: some of Windows'' own files could not be put back');
    DelTree(StudioPath + '\WinHelp', True, True, True);
  end;
end;

{ ---- steps ---- }

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
  begin
    { the uninstaller runs it to see the programs that use the packages }
    CopyFile(ExpandConstant('{tmp}\inuse.ps1'), StudioPath + '\inuse.ps1', False);
    CopyFile(ExpandConstant('{tmp}\winhelp.ps1'), StudioPath + '\winhelp.ps1', False);
    CreateUtf8Compiler;
    if not SkipWinHelp then
      InstallWinHelp;
    if WizardIsTaskSelected('w11') or WizardIsTaskSelected('material') then
      AddLibraryPath
    else if IsUpdate then
      RemoveLibraryPath;
    RemoveLeftOut;
    RemoveOldW11;
    SaveStringToFile(StudioPath + '\setup.txt',
      'SystemFolder=' + SystemOverride + CRLF +
      'WinHelp=' + IntToStr(Ord(not SkipWinHelp)) + CRLF +
      'Delphi=' + DelphiPath + CRLF, False);
  end
  else if CurStep = ssDone then
    InstallSucceeded := True;
end;

procedure RestoreReplaced;
begin
  if DirExists(StudioPath + '\Backup\Replaced') then
  begin
    RestoreFrom(StudioPath + '\Backup\Replaced', '');
    DelTree(StudioPath + '\Backup\Replaced', True, True, True);
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  LogFile, Text: String;
  SetupText, Line: String;
  P: Integer;
begin
  if CurUninstallStep = usUninstall then
  begin
    DelphiPath := ExpandConstant('{app}');
    StudioPath := DelphiPath + '\D6Studio';
    BinPath := DelphiPath + '\Bin';
    { Setup wrote the 32-bit system folder it used: none on a normal installation }
    SystemOverride := '';
    SetupText := ReadTextFile(StudioPath + '\setup.txt');
    P := Pos(CRLF, SetupText);
    if P = 0 then P := Length(SetupText) + 1;
    Line := Copy(SetupText, 1, P - 1);
    if Pos('SystemFolder=', Line) = 1 then
      SystemOverride := Copy(Line, Length('SystemFolder=') + 1, MaxInt);
    if not WaitNotInUse(StudioPath + '\inuse.ps1') then
    begin
      RestoreFailed := True;
      if WizardSilent then
        Log('D6 Studio: Delphi 6''s RTL and VCL were not put back (programs using them ran)')
      else
        MsgBox('D6 Studio was uninstalled, but Delphi 6''s RTL and VCL were not put back: ' +
          'the programs that use them were still running.' + CRLF + CRLF +
          'Delphi 6''s own files are kept in ' + StudioPath + '\Backup. To put them back run' +
          CRLF + StudioPath + '\patch.ps1 -Restore' + CRLF +
          'from an elevated PowerShell.', mbError, MB_OK);
    end
    else if FileExists(StudioPath + '\patch.ps1') then
    begin
      LogFile := ExpandConstant('{tmp}\patch-restore.log');
      if not RunPatch(False, True, True, LogFile) then
      begin
        RestoreFailed := True;
        Text := ReadTextFile(LogFile);
        if WizardSilent then
          Log('D6 Studio: Delphi 6''s RTL and VCL could not be put back: ' + Tail(Text))
        else
          MsgBox('Delphi 6''s RTL and VCL could not be put back:' + CRLF + CRLF +
            Tail(Text) + CRLF + CRLF +
            'Delphi 6''s own files are kept in ' + StudioPath + '\Backup. Uninstall finished; ' +
            'to put them back later run' + CRLF + StudioPath + '\patch.ps1 -Restore' +
            CRLF + 'from an elevated PowerShell.', mbError, MB_OK);
      end;
    end;
  end
  else if CurUninstallStep = usPostUninstall then
  begin
    RemoveLibraryPath;
    RestoreWinHelp;
    RestoreReplaced;
    RegDeleteKeyIncludingSubkeys(HKCU, 'Software\D6Studio');
    if not RestoreFailed then
    begin
      DeleteFile(StudioPath + '\setup.txt');
      DeleteFile(StudioPath + '\inuse.ps1');
      DeleteFile(StudioPath + '\winhelp.ps1');
      RemoveDir(StudioPath + '\Backup');
      RemoveDir(StudioPath);
    end;
  end;
end;

procedure DeinitializeSetup;
var
  LogFile, Text: String;
begin
  if PatchApplied and (not InstallSucceeded) then
  begin
    LogFile := ExpandConstant('{tmp}\patch-restore.log');
    if not RunPatch(False, True, True, LogFile) then
    begin
      Text := ReadTextFile(LogFile);
      if WizardSilent then
        Log('Setup: Delphi 6''s RTL and VCL could not be put back: ' + Tail(Text))
      else
        MsgBox('Setup did not finish, and Delphi 6''s RTL and VCL could not be put back:' +
          CRLF + CRLF + Tail(Text) + CRLF + CRLF +
          'Delphi 6''s own files are kept in ' + StudioPath + '\Backup. To put them back later ' +
          'run' + CRLF + StudioPath + '\patch.ps1 -Restore' + CRLF +
          'from an elevated PowerShell.', mbError, MB_OK);
    end;
  end;
end;
