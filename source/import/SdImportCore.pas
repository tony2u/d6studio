{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdImportCore;

{ Tools | Import Delphi 6 Settings - what every part uses: the run's options and counts, the report,
  Delphi 6's and D6 Studio's folders and registry keys, Delphi 6's paths as D6 Studio's, the settings
  file (D6Studio.ini), copies of files.

  D6 Studio runs on the installed Delphi 6 (SdDelphiDir): its $(DELPHI) is Delphi 6's folder,
  wherever D6Studio.exe lies (Delphi 6's Bin, or a build folder). Delphi 6's packages, experts,
  Imports and ObjRepos are therefore D6 Studio's as they are: nothing of Delphi 6's folder is
  copied, a path in it is only written as $(DELPHI)\....

  D6 Studio runs in UTF-8 mode (ModernManUtf8): every string is UTF-8 -
  registry values read through the A functions, D6Studio.ini, the names of files - and text files
  of the system code page are converted when TStrings reads them (Utf8Mode.LegacyTextCodePage).
  Text is written as UTF-8 without a BOM, as D6 Studio writes its files.

  The dialog SdImportDlg runs it (RunImport) and shows the report, which goes to OnReport. What D6
  Studio shares with Delphi 6 (its registry key, SdDelphiDir.DelphiRegKey) needs no import. }

interface

uses
  SdCompat,
  Windows, SysUtils, Classes, IniFiles;

type
  EImport = class(Exception);

  { the result of copying one file into D6 Studio's settings folder }
  TCopyResult = (crCopied, crSame, crKept, crMissing);

  { a line of the report }
  TImportReportEvent = procedure(const Line: string) of object;

  { a group of parts or a part: its name (RunImport's Parts) and its text (the dialog) }
  TImportName = record
    Name, Caption: string;
  end;

const
  { the groups, in the order they run. A group's parts are named <group>.<part>; a group of one
    part is that part (tools). What D6 Studio shares with Delphi 6 - the design packages, the DLL
    experts and their settings, the library, the environment variables, the palette, the
    templates and the repository - needs no import }
  GroupCount = 6;
  ImportGroups: array[0..GroupCount - 1] of TImportName = (
    (Name: 'files'; Caption: 'Files'),
    (Name: 'environment'; Caption: 'Environment Options'),
    (Name: 'editor'; Caption: 'Editor Options'),
    (Name: 'debugger'; Caption: 'Debugger Options'),
    (Name: 'tools'; Caption: 'Tools menu'),
    (Name: 'history'; Caption: 'History'));
  { the parts, in the order they run }
  PartCount = 18;
  ImportParts: array[0..PartCount - 1] of TImportName = (
    (Name: 'files.projectoptions'; Caption: 'Default project options (defproj.dof)'),
    (Name: 'files.messagehints'; Caption: 'Message hints (msginfo70.ini)'),
    (Name: 'environment.preferences'; Caption: 'Preferences'),
    (Name: 'environment.designer'; Caption: 'Designer'),
    (Name: 'environment.inspector'; Caption: 'Object Inspector'),
    (Name: 'environment.explorer'; Caption: 'Explorer and class completion'),
    (Name: 'environment.typelibrary'; Caption: 'Type Library'),
    (Name: 'environment.todo'; Caption: 'To-Do List filters'),
    (Name: 'editor.settings'; Caption: 'Editor and code insight settings'),
    (Name: 'editor.keymapping'; Caption: 'Key mapping'),
    (Name: 'editor.colors'; Caption: 'Colours (as a colour theme)'),
    (Name: 'editor.filetypes'; Caption: 'File types (Source Options)'),
    (Name: 'debugger.settings'; Caption: 'Debugger settings and paths'),
    (Name: 'debugger.eventlog'; Caption: 'Event log'),
    (Name: 'tools'; Caption: 'Tools menu'),
    (Name: 'history.lists'; Caption: 'History lists'),
    (Name: 'history.projects'; Caption: 'Recent projects'),
    (Name: 'history.files'; Caption: 'Recent files'));
  { the name that stands for the groups environment, editor and debugger }
  OptionsName = 'options';
  OptionsGroups = '|environment|editor|debugger|';
  { the parts whose items can be left out one by one (ListItems, ItemExcluded) }
  ItemParts = 'tools';

var
  OnReport: TImportReportEvent;  // the report's lines (nil: none)
  WhatIf: Boolean;            // report what would change, change nothing
  Overwrite: Boolean;         // a copied file replaces a different one D6 Studio already has
  StudioRoot: string;         // D6 Studio's folder (its EXE's), without a trailing backslash
  SettingsDir: string;        // the folder of D6Studio.ini, without a trailing backslash
  StudioSettings: TMemIniFile;      // D6Studio.ini as it is written at the end
  Excluded: TStringList;      // items and files left out: <part>:<name> or a name alone (lower case)

  { the summary }
  SettingsChanged, FilesCopied, FilesKept, Warnings: Integer;
  BytesCopied: Int64;

{ --- the report --- }
procedure Part(const Title: string);
procedure Say(const S: string);
procedure Warn(const S: string);

{ --- paths --- }
{ a path of Delphi 6 as D6 Studio writes it: $(DELPHI)\... when it lies in Delphi 6's folder (by its
  macro or by its full name), else as it is }
function StudioPath(const P: string): string;
{ ... each folder of a ';' separated list }
function StudioPathList(const L: string): string;
{ the same folder for D6 Studio (macros expanded, any case, with or without a trailing backslash) }
function SamePath(const A, B: string): Boolean;
{ a ';' separated list: its folders, trimmed, without empty ones }
procedure SplitList(const S: string; List: TStrings);
function JoinList(List: TStrings): string;

{ --- the settings file --- }
procedure LoadSettingsFile;
{ a value set; reported when it changes }
procedure SetSetting(const Section, Key, Value: string);
{ a section made exactly Lines (Name=Value, in order) when its values differ; True: it did }
function ReplaceSection(const Section: string; Lines: TStrings): Boolean;
procedure SaveSettingsFile;

{ --- files --- }
function CopyOneFile(const Src, Dst: string): TCopyResult;
function SameFileContent(const A, B: string): Boolean;
{ text written safely (a temporary file that takes the file's place) unless WhatIf }
procedure WriteTextFile(const FileName, Text: string);
function ReadTextFile(const FileName: string): string;
function FileSizeOf(const FileName: string): Int64;

{ Excluded names Name alone }
function IsExcluded(const Name: string): Boolean;
{ an item of a part is left out: Excluded names it as <part>:<name>, or by its name alone }
function ItemExcluded(const PartName, Name: string): Boolean;

{ --- the parts --- }
{ the group of a part: its name up to the '.' }
function PartGroup(const PartName: string): string;
{ the parts a name stands for - a part, a group or "options" (the groups
  environment, editor and debugger) -, added to List unless it has them; False: no such name }
function AddParts(const Name: string; List: TStrings): Boolean;
{ the running import takes the part (RunImport's Parts) }
function Wanted(const PartName: string): Boolean;
{ ... one of the group's parts at least }
function WantedGroup(const Group: string): Boolean;

{ --- the items --- }
{ the items of Delphi 6's configuration that can be left out one by one (ItemParts: its tools), as
  lines <part> #9 <name> #9 <caption>, in the order the parts run }
procedure ListItems(List: TStrings);
{ a line of ListItems }
procedure AddItem(List: TStrings; const PartName, Name, Caption: string);

{ --- a run --- }
{ Parts (names of AddParts: parts, groups) of Delphi 6's configuration into D6 Studio's, as the
  variables above say (the folders and keys, WhatIf, Overwrite, Excluded); the counts start at 0.
  D6 Studio runs meanwhile (its Tools menu runs the import): it writes only what it changed itself
  when it closes, and it reads the imported values when it starts again. False: no Delphi 6
  configuration was found (the report says so). Raises what a part raises }
function RunImport(Parts: TStrings): Boolean;

implementation

uses
  SdFileNames, SdDelphiDir, SdImportOptions, SdImportFiles;

{ --- the report --- }

procedure Emit(const Line: string);
begin
  if Assigned(OnReport) then OnReport(Line);
end;

procedure Part(const Title: string);
begin
  Emit('');
  Emit(Title);
end;

procedure Say(const S: string);
begin
  Emit('  ' + S);
end;

procedure Warn(const S: string);
begin
  Emit('  warning: ' + S);
  Inc(Warnings);
end;

{ --- paths --- }

function StudioPath(const P: string): string;
begin
  Result := CollapseDelphiMacros(ExpandDelphiMacros(Trim(P)));
end;

function StudioPathList(const L: string): string;
var
  Items: TStringList;
  I: Integer;
begin
  Items := TStringList.Create;
  try
    SplitList(L, Items);
    for I := 0 to Items.Count - 1 do Items[I] := StudioPath(Items[I]);
    Result := JoinList(Items);
  finally
    Items.Free;
  end;
end;

function SamePath(const A, B: string): Boolean;
begin
  Result := SameText(ExcludeTrailingPathDelimiter(ExpandDelphiMacros(Trim(A))),
    ExcludeTrailingPathDelimiter(ExpandDelphiMacros(Trim(B))));
end;

procedure SplitList(const S: string; List: TStrings);
var
  L: TStringList;
  I: Integer;
begin
  List.Clear;
  L := TStringList.Create;
  try
    { at ';' only: DelimitedText splits at blanks too ("Program Files") }
    L.Text := StringReplace(S, ';', #13#10, [rfReplaceAll]);
    for I := 0 to L.Count - 1 do
      if Trim(L[I]) <> '' then List.Add(Trim(L[I]));
  finally
    L.Free;
  end;
end;

function JoinList(List: TStrings): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to List.Count - 1 do
  begin
    if I > 0 then Result := Result + ';';
    Result := Result + List[I];
  end;
end;

{ --- the settings file --- }

procedure LoadSettingsFile;
begin
  FreeAndNil(StudioSettings);
  StudioSettings := TMemIniFile.Create(SettingsDir + '\D6Studio.ini');
end;

procedure SetSetting(const Section, Key, Value: string);
var
  Old: string;
  Had: Boolean;
begin
  Had := StudioSettings.ValueExists(Section, Key);
  Old := StudioSettings.ReadString(Section, Key, '');
  if Had and (Old = Value) then Exit;
  StudioSettings.WriteString(Section, Key, Value);
  Inc(SettingsChanged);
  if Had then Say(Format('[%s] %s: %s -> %s', [Section, Key, Old, Value]))
  else Say(Format('[%s] %s = %s', [Section, Key, Value]));
end;

function ReplaceSection(const Section: string; Lines: TStrings): Boolean;
var
  Cur: TStringList;
  I: Integer;
begin
  Cur := TStringList.Create;
  try
    StudioSettings.ReadSectionValues(Section, Cur);
    Result := Cur.Count <> Lines.Count;
    if not Result then
      for I := 0 to Lines.Count - 1 do
        if (Cur.IndexOfName(Lines.Names[I]) < 0) or
          (Cur.Values[Lines.Names[I]] <> ValueFromIndex(Lines, I)) then
        begin
          Result := True;
          Break;
        end;
    if not Result then Exit;
    StudioSettings.EraseSection(Section);
    for I := 0 to Lines.Count - 1 do
      StudioSettings.WriteString(Section, Lines.Names[I], ValueFromIndex(Lines, I));
    Inc(SettingsChanged);
  finally
    Cur.Free;
  end;
end;

procedure SaveSettingsFile;
var
  L: TStringList;
begin
  if SettingsChanged = 0 then Exit;
  L := TStringList.Create;
  try
    StudioSettings.GetStrings(L);
    WriteTextFile(StudioSettings.FileName, L.Text);
  finally
    L.Free;
  end;
end;

{ --- files --- }

function FileSizeOf(const FileName: string): Int64;
var
  D: TWin32FileAttributeData;
begin
  if GetFileAttributesEx(PChar(FileName), GetFileExInfoStandard, @D) then
    Result := Int64(D.nFileSizeHigh) shl 32 or D.nFileSizeLow
  else
    Result := -1;
end;

function SameFileContent(const A, B: string): Boolean;
const
  Chunk = 65536;
var
  DA, DB: TWin32FileAttributeData;
  SA, SB: TFileStream;
  BA, BB: string;
  N: Integer;
begin
  Result := False;
  if not GetFileAttributesEx(PChar(A), GetFileExInfoStandard, @DA) or
    not GetFileAttributesEx(PChar(B), GetFileExInfoStandard, @DB) then Exit;
  if (DA.nFileSizeLow <> DB.nFileSizeLow) or (DA.nFileSizeHigh <> DB.nFileSizeHigh) then Exit;
  if CompareFileTime(DA.ftLastWriteTime, DB.ftLastWriteTime) = 0 then
  begin
    Result := True;
    Exit;
  end;
  SA := TFileStream.Create(A, fmOpenRead or fmShareDenyNone);
  try
    SB := TFileStream.Create(B, fmOpenRead or fmShareDenyNone);
    try
      SetLength(BA, Chunk);
      SetLength(BB, Chunk);
      repeat
        N := SA.Read(BA[1], Chunk);
        if SB.Read(BB[1], Chunk) <> N then Exit;
        if (N > 0) and not CompareMem(@BA[1], @BB[1], N) then Exit;
      until N < Chunk;
      Result := True;
    finally
      SB.Free;
    end;
  finally
    SA.Free;
  end;
end;

function CopyOneFile(const Src, Dst: string): TCopyResult;
begin
  if not FileExists(Src) then
  begin
    Result := crMissing;
    Exit;
  end;
  if FileExists(Dst) then
  begin
    if SameFileContent(Src, Dst) then
    begin
      Result := crSame;
      Exit;
    end;
    if not Overwrite then
    begin
      Inc(FilesKept);
      Result := crKept;
      Exit;
    end;
  end;
  if not WhatIf then
  begin
    ForceDirectories(ExtractFileDir(Dst));
    if not CopyFile(PChar(Src), PChar(Dst), False) then
      raise EImport.CreateFmt('Cannot copy %s to %s: %s', [Src, Dst, SysErrorMessage(GetLastError)]);
  end;
  Inc(FilesCopied);
  Inc(BytesCopied, FileSizeOf(Src));
  Result := crCopied;
end;

procedure WriteTextFile(const FileName, Text: string);
begin
  if WhatIf then Exit;
  ForceDirectories(ExtractFileDir(FileName));
  WriteFileU(FileName, Text);
end;

function ReadTextFile(const FileName: string): string;
var
  L: TStringList;
begin
  { through TStrings: a file of the system code page becomes UTF-8 }
  L := TStringList.Create;
  try
    L.LoadFromFile(FileName);
    Result := L.Text;
  finally
    L.Free;
  end;
end;

function IsExcluded(const Name: string): Boolean;
begin
  Result := (Name <> '') and (Excluded.IndexOf(LowerCase(Name)) >= 0);
end;

function ItemExcluded(const PartName, Name: string): Boolean;
begin
  Result := IsExcluded(Name) or ((Name <> '') and (Excluded.IndexOf(LowerCase(PartName + ':' + Name)) >= 0));
end;

{ --- the parts --- }

var
  { the parts of the running import }
  RunParts: TStringList;

function PartGroup(const PartName: string): string;
var
  K: Integer;
begin
  K := Pos('.', PartName);
  if K = 0 then Result := PartName else Result := Copy(PartName, 1, K - 1);
end;

function AddParts(const Name: string; List: TStrings): Boolean;
var
  I: Integer;
  N, G: string;
begin
  N := LowerCase(Trim(Name));
  Result := False;
  for I := 0 to PartCount - 1 do
  begin
    G := PartGroup(ImportParts[I].Name);
    if (ImportParts[I].Name = N) or (G = N) or ((N = OptionsName) and (Pos('|' + G + '|', OptionsGroups) > 0)) then
    begin
      Result := True;
      if List.IndexOf(ImportParts[I].Name) < 0 then List.Add(ImportParts[I].Name);
    end;
  end;
end;

function Wanted(const PartName: string): Boolean;
begin
  Result := RunParts.IndexOf(PartName) >= 0;
end;

function WantedGroup(const Group: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to RunParts.Count - 1 do
    if PartGroup(RunParts[I]) = Group then Result := True;
end;

{ --- the items --- }

procedure AddItem(List: TStrings; const PartName, Name, Caption: string);
begin
  List.Add(PartName + #9 + Name + #9 + Caption);
end;

procedure ListItems(List: TStrings);
begin
  ListTools(List);
end;

{ --- a run --- }

function RunImport(Parts: TStrings): Boolean;
var
  S, Root: string;
  I: Integer;
begin
  SettingsChanged := 0;
  FilesCopied := 0;
  FilesKept := 0;
  Warnings := 0;
  BytesCopied := 0;
  RunParts.Clear;
  for I := 0 to Parts.Count - 1 do AddParts(Parts[I], RunParts);
  Root := ExcludeTrailingPathDelimiter(DelphiRoot);
  Result := DelphiKeyExists('') or DirectoryExists(Root);
  if not Result then
  begin
    Emit(Format('No Delphi 6 configuration found (HKEY_CURRENT_USER\%s and its folder are missing).', [DelphiRegKey]));
    Exit;
  end;
  Emit(Format('From  Delphi 6: %s  (HKEY_CURRENT_USER\%s)', [Root, DelphiRegKey]));
  Emit(Format('Into  D6 Studio: %s  (%s\D6Studio.ini)', [StudioRoot, SettingsDir]));
  if WhatIf then Emit('WhatIf: nothing is changed.');
  if not DirectoryExists(Root) then
    Warn(Format('Delphi 6''s folder %s is not there: only its registry settings are imported', [Root]));
  LoadSettingsFile;
  if WantedGroup('files') then ImportFiles;
  if WantedGroup('environment') then ImportEnvironment;
  if WantedGroup('editor') then ImportEditor;
  if WantedGroup('debugger') then ImportDebugger;
  if Wanted('tools') then ImportTools;
  if WantedGroup('history') then ImportHistory;
  SaveSettingsFile;
  if WhatIf then S := 'Would change' else S := 'Changed';
  Emit('');
  Emit(Format('%s: %d settings, %d files copied (%.1f MB), %d files kept, %d warnings',
    [S, SettingsChanged, FilesCopied, BytesCopied / (1024 * 1024), FilesKept, Warnings]));
end;

initialization
  Excluded := TStringList.Create;
  RunParts := TStringList.Create;

finalization
  StudioSettings.Free;
  RunParts.Free;
  Excluded.Free;

end.