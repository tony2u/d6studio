{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdBuildConfigs;

{ D6 Studio - a project's build configurations: named sets of the options of Project Options'
  Compiler, Compiler Messages, Linker and Directories/Conditionals pages (Project | Build Configuration and
  Configuration Manager, the Project Manager's project menu, the status bar's configuration).

  The .dof keeps the active configuration's options where Delphi 6 reads them - its [Compiler],
  [Linker] and [Directories] sections and D6 Studio's keys of those pages -, so Delphi 6's IDE and
  dcc32 build the project as it is. Every other configuration is a section of its own,
  [Build Configuration <name>], whose keys are <section>/<key>. [Build Configurations] lists them
  (Count, Item0 ...), names the active one (Active) and, for each unit output folder, the configuration
  whose units are there (Built:<folder>). A project without that section has one configuration, Default,
  and nothing is written until a second one is added; with all but Default deleted the section goes
  again, once the units in Default's folder are Default's.

  Switching moves the active options into the old configuration's section and the new one's out of
  its own. A key a configuration does not have is the default options' (TSdProject.OptStr), in
  every configuration alike.

  dcc32's make compares only the units' times: units compiled under another configuration would be
  linked as they are. BuildConfigStale says when the next compile has to be a build - when the active
  configuration's unit output folder holds another one's units; a configuration with folders of its own
  (AddBuildConfig's OwnFolders) never needs one after a switch. }

interface

uses
  Classes, SdProject;

type
  { how a new configuration's options are made from those of the one it copies: as they are, or
    changed for debugging (no optimization, stack frames, debug information, local symbols,
    assertions, DEBUG defined) or for a release (optimization, no stack frames, no debug
    information, local symbols, assertions or TD32 information, RELEASE defined) }
  TSdConfigPreset = (cpCopy, cpDebug, cpRelease);

const
  DefaultBuildConfig = 'Default';
  ConfigPresetTexts: array[TSdConfigPreset] of string = ('As they are', 'For debugging', 'For a release');

{ the configurations of P in their order (one, Default, while it has none of its own) }
procedure BuildConfigNames(P: TSdProject; Names: TStrings);
{ the active configuration of P: the one its options are now }
function ActiveBuildConfig(P: TSdProject): string;
{ the configurations of P are its own ([Build Configurations] is in its .dof) }
function HasBuildConfigs(P: TSdProject): Boolean;
{ Name is one of P's configurations (in any case); its name as it is written, '' when it is none }
function FindBuildConfig(P: TSdProject; const Name: string): string;
{ what is wrong with a configuration's name ('' nothing): the input dialogs' check }
function BuildConfigNameError(const Name: string): string;
{ Name becomes P's active configuration: its options are the project's from now on. The changes
  below modify the project (TSdProject.OptionsChanged): its .dof and .cfg are written when it is saved }
procedure ActivateBuildConfig(P: TSdProject; const Name: string);
{ a new configuration Name with the options of From, as Preset makes them; the active one stays.
  OwnFolders: its output and unit output folders are its own - From's folders with their part that is
  From's name (From's own folders) as Name, else a folder Name under each; its units in Name\dcu under its
  output folder when From keeps them beside their sources }
procedure AddBuildConfig(P: TSdProject; const Name, From: string; Preset: TSdConfigPreset; OwnFolders: Boolean);
procedure RenameBuildConfig(P: TSdProject; const OldName, NewName: string);
{ removes a configuration that is not the active one }
procedure DeleteBuildConfig(P: TSdProject; const Name: string);
{ the active configuration's unit output folder holds another configuration's units (P's record of the
  folder, Built:<folder>): the next compile has to rebuild them all }
function BuildConfigStale(P: TSdProject): Boolean;
{ P's units were compiled under the active configuration (a compile or build that succeeded) }
procedure BuildConfigBuilt(P: TSdProject);
{ a project without configurations of its own gets Debug and Release, made from its options for debugging
  and for a release, with folders of their own; Debug is active (Environment Options | Preferences | New
  projects get Debug and Release configurations) }
procedure AddDebugAndRelease(P: TSdProject);
{ ' (<active configuration>)' after a project's name in the IDE's texts, '' while it has no configurations
  of its own }
function BuildConfigSuffix(P: TSdProject): string;
{ what the texts of a compile put after the project's name: its platform tag (TSdProject.PlatformTag) and its
  active configuration - ' [Win64] (Release)', ' (Release)', ' [Win64]' or '' }
function CompileSuffix(P: TSdProject): string;

implementation

uses
  SysUtils, SdCompat, SdSettings;

const
  ListSection = BuildConfigSections + 's';            // [Build Configurations]
  StoreSection = BuildConfigSections + ' ';           // [Build Configuration <name>]
  ActiveKey = 'Active';
  BuiltKey = 'Built:';                                 // Built:<unit output folder>=<configuration>
  OutputDirKey = 'Directories/OutputDir';
  UnitOutputDirKey = 'Directories/UnitOutputDir';

type
  { the options of a configuration: a whole section of the .dof (Key '') or one of its keys }
  TConfigKey = record
    Section, Key: string;
  end;

const
  { Compiler and Compiler Messages, Linker, Directories/Conditionals, Build Events - and D6 Studio's
    options of those pages: Use Debug DCUs, the unit scope names, Report memory leaks on exit, Modern program header, Report
    unhandled exceptions, Reserve room for Edit and Continue, the C++ object files' namespaces and symbols }
  ConfigKeys: array[0..11] of TConfigKey = (
    (Section: 'Compiler'; Key: ''),
    (Section: 'Linker'; Key: ''),
    (Section: 'Directories'; Key: ''),
    (Section: BuildEventsSection; Key: ''),
    (Section: ThemeSection; Key: 'DebugDCUs'),
    (Section: ThemeSection; Key: UnitScopesKey),
    (Section: ThemeSection; Key: ReportLeaksKey),
    (Section: ThemeSection; Key: ModernHeaderKey),
    (Section: ThemeSection; Key: ExceptReportsKey),
    (Section: ThemeSection; Key: EncRoomKey),
    (Section: ThemeSection; Key: 'ObjNamespaces'),
    (Section: ThemeSection; Key: 'ObjExportAll'));

  { the switches the presets set: <section>/<key>, then the value for debugging and for a release }
  PresetKeys: array[0..9] of array[0..2] of string = (
    ('Compiler/O', '0', '1'),               // optimization
    ('Compiler/W', '1', '0'),               // stack frames
    ('Compiler/D', '1', '0'),               // debug information
    ('Compiler/L', '1', '0'),               // local symbols
    ('Compiler/Y', '1', '0'),               // reference info: definitions only, none
    ('Compiler/C', '1', '0'),               // assertions
    ('Linker/DebugInfo', '0', '0'),         // TD32 debug information in the program
    ('Linker/RemoteSymbols', '0', '0'),
    (ThemeSection + '/DebugDCUs', '', '0'),
    (ThemeSection + '/' + EncRoomKey, '1', '0'));    // room for Edit and Continue
  PresetDefines: array[cpDebug..cpRelease] of string = ('DEBUG', 'RELEASE');
  ConditionalsKey = 'Directories/Conditionals';

function Usable(P: TSdProject): Boolean;
begin
  Result := (P <> nil) and not P.IsDefaults and (P.Dof <> nil);
end;

function HasBuildConfigs(P: TSdProject): Boolean;
begin
  Result := Usable(P) and P.Dof.SectionExists(ListSection);
end;

{ Name a folder under Base ('': the project's folder) }
function SubFolder(const Base, Name: string): string;
begin
  if Trim(Base) = '' then Result := Name else Result := IncludeTrailingPathDelimiter(Trim(Base)) + Name;
end;

{ the key of the record of the active configuration's unit output folder: Built: and the folder as the
  options write it - relative ones stay relative, so the .dof is the same on every machine -, Win64 under
  it for the Win64 platform as the compiler takes it, in lower case, without a trailing backslash ('.':
  the units beside their sources) }
function BuiltKeyOf(P: TSdProject): string;
begin
  Result := Trim(P.OptStr('Directories', 'UnitOutputDir', ''));
  if P.Platform = spWin64 then Result := SubFolder(Result, PlatformNames[spWin64]);
  Result := LowerCase(ExcludeTrailingPathDelimiter(Result));
  if Result = '' then Result := '.';
  Result := BuiltKey + Result;
end;

{ the configuration whose units are in the active configuration's unit output folder ('' none known) }
function BuiltConfig(P: TSdProject): string;
begin
  Result := P.Dof.ReadString(ListSection, BuiltKeyOf(P), '');
end;

function BuildConfigSuffix(P: TSdProject): string;
begin
  if HasBuildConfigs(P) then Result := ' (' + ActiveBuildConfig(P) + ')' else Result := '';
end;

function CompileSuffix(P: TSdProject): string;
begin
  Result := P.PlatformTag + BuildConfigSuffix(P);
end;

procedure BuildConfigNames(P: TSdProject; Names: TStrings);
var
  I: Integer;
  S: string;
begin
  Names.Clear;
  if HasBuildConfigs(P) then
    for I := 0 to P.Dof.ReadInteger(ListSection, 'Count', 0) - 1 do
    begin
      S := Trim(P.Dof.ReadString(ListSection, 'Item' + IntToStr(I), ''));
      if (S <> '') and (Names.IndexOf(S) < 0) then Names.Add(S);
    end;
  if Names.Count = 0 then Names.Add(DefaultBuildConfig);
end;

function FindBuildConfig(P: TSdProject; const Name: string): string;
var
  L: TStringList;
  I: Integer;
begin
  Result := '';
  L := TStringList.Create;
  try
    BuildConfigNames(P, L);
    I := L.IndexOf(Trim(Name));
    if I >= 0 then Result := L[I];
  finally
    L.Free;
  end;
end;

{ Active as the .dof says it, if it is one of the list; else the first of the list }
function ActiveBuildConfig(P: TSdProject): string;
var
  L: TStringList;
  I: Integer;
begin
  L := TStringList.Create;
  try
    BuildConfigNames(P, L);
    Result := L[0];
    if HasBuildConfigs(P) then
    begin
      I := L.IndexOf(P.Dof.ReadString(ListSection, ActiveKey, ''));
      if I >= 0 then Result := L[I];
    end;
  finally
    L.Free;
  end;
end;

function BuildConfigNameError(const Name: string): string;
var
  S: string;
begin
  S := Trim(Name);
  if S = '' then Result := 'Type a name for the configuration.'
  { the .dof's section and key names, and a folder's name (OwnFolders) }
  else if LastDelimiter('=[]\/:*?"<>|', S) > 0 then
    Result := 'A configuration''s name cannot contain any of = [ ] \ / : * ? " < > |.'
  else if Length(S) > 64 then Result := 'A configuration''s name can have 64 characters at most.'
  else Result := '';
end;

{ ---------------------------------------------------------------- the options of a configuration }

{ the active configuration's options from the project's sections, as <section>/<key>=<value> }
procedure ReadActive(P: TSdProject; L: TStrings);
var
  Keys: TStringList;
  I, J: Integer;
begin
  L.Clear;
  Keys := TStringList.Create;
  try
    for I := Low(ConfigKeys) to High(ConfigKeys) do
    begin
      Keys.Clear;
      if ConfigKeys[I].Key = '' then P.Dof.ReadSection(ConfigKeys[I].Section, Keys)
      else if P.Dof.ValueExists(ConfigKeys[I].Section, ConfigKeys[I].Key) then Keys.Add(ConfigKeys[I].Key);
      for J := 0 to Keys.Count - 1 do
        L.Add(ConfigKeys[I].Section + '/' + Keys[J] + '=' + P.Dof.ReadString(ConfigKeys[I].Section, Keys[J], ''));
    end;
  finally
    Keys.Free;
  end;
end;

{ the options L into the project's sections, in place of the active configuration's }
procedure WriteActive(P: TSdProject; L: TStrings);
var
  I, K: Integer;
  N: string;
begin
  for I := Low(ConfigKeys) to High(ConfigKeys) do
    if ConfigKeys[I].Key = '' then P.Dof.EraseSection(ConfigKeys[I].Section)
    else P.Dof.DeleteKey(ConfigKeys[I].Section, ConfigKeys[I].Key);
  for I := 0 to L.Count - 1 do
  begin
    N := L.Names[I];
    K := Pos('/', N);
    if K > 1 then P.Dof.WriteString(Copy(N, 1, K - 1), Copy(N, K + 1, MaxInt), ValueFromIndex(L, I));
  end;
end;

procedure ReadStored(P: TSdProject; const Name: string; L: TStrings);
begin
  L.Clear;
  P.Dof.ReadSectionValues(StoreSection + Name, L);
end;

procedure WriteStored(P: TSdProject; const Name: string; L: TStrings);
var
  I: Integer;
begin
  P.Dof.EraseSection(StoreSection + Name);
  for I := 0 to L.Count - 1 do P.Dof.WriteString(StoreSection + Name, L.Names[I], ValueFromIndex(L, I));
end;

{ the options of the configuration Name, active or not }
procedure ReadConfig(P: TSdProject; const Name: string; L: TStrings);
begin
  if SameText(Name, ActiveBuildConfig(P)) then ReadActive(P, L) else ReadStored(P, Name, L);
end;

procedure WriteNames(P: TSdProject; Names: TStrings);
var
  I: Integer;
begin
  for I := 0 to P.Dof.ReadInteger(ListSection, 'Count', 0) - 1 do P.Dof.DeleteKey(ListSection, 'Item' + IntToStr(I));
  P.Dof.WriteInteger(ListSection, 'Count', Names.Count);
  for I := 0 to Names.Count - 1 do P.Dof.WriteString(ListSection, 'Item' + IntToStr(I), Names[I]);
end;

{ the configurations become the project's own: the one it has (Default) is active, and the units in
  its unit output folder count as compiled under it }
procedure OwnConfigs(P: TSdProject);
var
  L: TStringList;
begin
  if HasBuildConfigs(P) then Exit;
  L := TStringList.Create;
  try
    BuildConfigNames(P, L);
    WriteNames(P, L);
    P.Dof.WriteString(ListSection, ActiveKey, L[0]);
    P.Dof.WriteString(ListSection, BuiltKeyOf(P), L[0]);
  finally
    L.Free;
  end;
end;

{ Default alone is the project's options as they were before it had configurations: the list goes
  - once the units in its folder are Default's, which BuildConfigStale needs to know until then }
procedure DropDefaultAlone(P: TSdProject);
var
  Names: TStringList;
begin
  Names := TStringList.Create;
  try
    BuildConfigNames(P, Names);
    if (Names.Count = 1) and (Names[0] = DefaultBuildConfig) and not BuildConfigStale(P) then
      P.Dof.EraseSection(ListSection);
  finally
    Names.Free;
  end;
end;

{ the conditional defines S (separated by ';') without Remove, with Add at their end }
function ChangeDefines(const S, Remove, Add: string): string;
var
  Rest, D: string;
  I: Integer;
begin
  Result := '';
  Rest := S;
  while Rest <> '' do
  begin
    I := Pos(';', Rest);
    if I = 0 then I := Length(Rest) + 1;
    D := Trim(Copy(Rest, 1, I - 1));
    Delete(Rest, 1, I);
    if (D <> '') and not SameText(D, Remove) and not SameText(D, Add) then Result := Result + D + ';';
  end;
  Result := Result + Add;
end;

{ the value of the option Key (<section>/<key>) of the options L: L's, else the default options' - a key
  a configuration does not have is theirs }
function ConfigValue(L: TStrings; const Key: string): string;
var
  K: Integer;
begin
  if L.IndexOfName(Key) >= 0 then Result := L.Values[Key]
  else
  begin
    K := Pos('/', Key);
    Result := DefaultOptStr(Copy(Key, 1, K - 1), Copy(Key, K + 1, MaxInt), '');
  end;
end;

{ the options L changed for debugging or for a release }
procedure ApplyPreset(L: TStrings; Preset: TSdConfigPreset);
var
  I: Integer;
  S, Other: string;
begin
  if Preset = cpCopy then Exit;
  for I := Low(PresetKeys) to High(PresetKeys) do
  begin
    S := PresetKeys[I][Ord(Preset)];
    if S <> '' then L.Values[PresetKeys[I][0]] := S;
  end;
  if Preset = cpDebug then Other := PresetDefines[cpRelease] else Other := PresetDefines[cpDebug];
  L.Values[ConditionalsKey] := ChangeDefines(ConfigValue(L, ConditionalsKey), Other, PresetDefines[Preset]);
end;

{ the folder of the configuration Name made from the folder Base of the configuration From: Base with
  its last part that is From's name - a folder of From's own - as Name, else Name under Base }
function OwnFolder(const Base, From, Name: string): string;
var
  S, Part: string;
  I, K: Integer;
begin
  S := ExcludeTrailingPathDelimiter(Trim(Base));
  { the parts of S from its end: K the start of the part that ends before I }
  I := Length(S) + 1;
  while I > 1 do
  begin
    K := I - 1;
    while (K >= 1) and (S[K] <> '\') do Dec(K);
    Part := Copy(S, K + 1, I - K - 1);
    if (From <> '') and SameText(Part, From) then
    begin
      Result := Copy(S, 1, K) + Name + Copy(S, I, MaxInt);
      Exit;
    end;
    I := K;
  end;
  Result := SubFolder(Base, Name);
end;

{ the options L, made from the configuration From's, given output and unit output folders of the
  configuration Name's own (AddBuildConfig): its units in Name\dcu under its output folder when From
  keeps them beside their sources }
procedure ApplyOwnFolders(L: TStrings; const From, Name: string);
var
  Units: string;
begin
  Units := ConfigValue(L, UnitOutputDirKey);
  L.Values[OutputDirKey] := OwnFolder(ConfigValue(L, OutputDirKey), From, Name);
  if Trim(Units) <> '' then L.Values[UnitOutputDirKey] := OwnFolder(Units, From, Name)
  else L.Values[UnitOutputDirKey] := SubFolder(L.Values[OutputDirKey], 'dcu');
end;

{ ---------------------------------------------------------------- the changes }

procedure ActivateBuildConfig(P: TSdProject; const Name: string);
var
  Current, Target: string;
  L: TStringList;
begin
  if not Usable(P) then Exit;
  Target := FindBuildConfig(P, Name);
  Current := ActiveBuildConfig(P);
  if (Target = '') or (Target = Current) then Exit;
  L := TStringList.Create;
  try
    ReadActive(P, L);
    WriteStored(P, Current, L);
    ReadStored(P, Target, L);
    WriteActive(P, L);
    P.Dof.EraseSection(StoreSection + Target);
    P.Dof.WriteString(ListSection, ActiveKey, Target);
  finally
    L.Free;
  end;
  P.OptionsChanged;
end;

procedure AddBuildConfig(P: TSdProject; const Name, From: string; Preset: TSdConfigPreset; OwnFolders: Boolean);
var
  L, Names: TStringList;
  S, Src: string;
begin
  S := Trim(Name);
  if not Usable(P) or (BuildConfigNameError(S) <> '') or (FindBuildConfig(P, S) <> '') then Exit;
  L := TStringList.Create;
  Names := TStringList.Create;
  try
    OwnConfigs(P);
    Src := FindBuildConfig(P, From);
    ReadConfig(P, Src, L);
    ApplyPreset(L, Preset);
    if OwnFolders then ApplyOwnFolders(L, Src, S);
    WriteStored(P, S, L);
    BuildConfigNames(P, Names);
    Names.Add(S);
    WriteNames(P, Names);
  finally
    L.Free;
    Names.Free;
  end;
  P.OptionsChanged;
end;

procedure RenameBuildConfig(P: TSdProject; const OldName, NewName: string);
var
  L, Names: TStringList;
  Old, S: string;
  I: Integer;
begin
  S := Trim(NewName);
  Old := FindBuildConfig(P, OldName);
  if not Usable(P) or (Old = '') or (S = Old) or (BuildConfigNameError(S) <> '') then Exit;
  { another configuration of that name; only the case changed is a rename }
  if (FindBuildConfig(P, S) <> '') and not SameText(S, Old) then Exit;
  L := TStringList.Create;
  Names := TStringList.Create;
  try
    OwnConfigs(P);
    if SameText(Old, ActiveBuildConfig(P)) then P.Dof.WriteString(ListSection, ActiveKey, S)
    else
    begin
      ReadStored(P, Old, L);
      P.Dof.EraseSection(StoreSection + Old);
      WriteStored(P, S, L);
    end;
    { the folders whose units are Old's are the new name's }
    P.Dof.ReadSection(ListSection, L);
    for I := 0 to L.Count - 1 do
      if (Pos(BuiltKey, L[I]) = 1) and SameText(P.Dof.ReadString(ListSection, L[I], ''), Old) then
        P.Dof.WriteString(ListSection, L[I], S);
    BuildConfigNames(P, Names);
    Names[Names.IndexOf(Old)] := S;
    WriteNames(P, Names);
  finally
    L.Free;
    Names.Free;
  end;
  P.OptionsChanged;
end;

{ the records of the folders that hold a deleted configuration's units stay: a configuration that uses
  such a folder later is built anew there }
procedure DeleteBuildConfig(P: TSdProject; const Name: string);
var
  Names: TStringList;
  S: string;
begin
  S := FindBuildConfig(P, Name);
  if not HasBuildConfigs(P) or (S = '') or SameText(S, ActiveBuildConfig(P)) then Exit;
  Names := TStringList.Create;
  try
    P.Dof.EraseSection(StoreSection + S);
    BuildConfigNames(P, Names);
    Names.Delete(Names.IndexOf(S));
    WriteNames(P, Names);
    DropDefaultAlone(P);
  finally
    Names.Free;
  end;
  P.OptionsChanged;
end;

{ a folder nobody has compiled into under a configuration holds no units of another one }
function BuildConfigStale(P: TSdProject): Boolean;
var
  S: string;
begin
  Result := HasBuildConfigs(P);
  if not Result then Exit;
  S := BuiltConfig(P);
  Result := (S <> '') and not SameText(S, ActiveBuildConfig(P));
end;

{ the .dof alone is written (TSdProject.RecordChanged; with the options when they are modified): SaveOptions
  would write the .cfg again too - in the system code page, where the compile that just ended gave the
  UTF-8 compiler its own. A .dof that cannot be written now keeps the old record on the disk: the first
  compile after the project is opened again builds again }
procedure BuildConfigBuilt(P: TSdProject);
var
  Active: string;
begin
  if not HasBuildConfigs(P) then Exit;
  Active := ActiveBuildConfig(P);
  if SameText(BuiltConfig(P), Active) then Exit;
  P.Dof.WriteString(ListSection, BuiltKeyOf(P), Active);
  DropDefaultAlone(P);
  try
    P.RecordChanged;
  except
    on EInOutError do ;
  end;
end;

procedure AddDebugAndRelease(P: TSdProject);
var
  From: string;
begin
  if not Usable(P) or HasBuildConfigs(P) then Exit;
  From := ActiveBuildConfig(P);
  AddBuildConfig(P, 'Debug', From, cpDebug, True);
  AddBuildConfig(P, 'Release', From, cpRelease, True);
  ActivateBuildConfig(P, 'Debug');
  DeleteBuildConfig(P, From);
end;

end.