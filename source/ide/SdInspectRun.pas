{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit SdInspectRun;

{ D6 Studio - a project's inspection (SdProjectInspect) as the IDE's Project | Inspect Project and d6build -inspect
  both run it: the project's files, their texts as the builder's host has them, code insight set up for the project and
  the baseline file beside it, <project>.d6baseline. The rules are the baseline's when there is one, else the caller's
  (Editor Options | Inspections). }

interface

uses
  Classes, IniFiles, SdCodeInsight, SdProject, SdBuildRun, SdProjectInspect;

type
  TSdInspectRun = class
  private
    FBuilder: TSdBuilder;
    FCI: TCodeInsight;
    FInspection: TProjectInspection;
    FBaseline: TInspectBaseline;
    FFiles: TStringList;
    FProjectFile, FConfig, FPlatform: string;
    FBaselineBytes: string;          // the baseline file as it was read or written last ('' none)
    function FileBytes: string;
    function GetSource(const FileName: string; out Source: string): Boolean;
    function HeldSource(const FileName: string; var Source: string): Boolean;
    function Utf8Text(const FileName, S: string): string;
  public
    { P is read here alone: the run outlives the project. Its baseline file is read: EInspectBaseline when it cannot be }
    constructor Create(Builder: TSdBuilder; P: TSdProject);
    destructor Destroy; override;
    { False: cancelled }
    function Run(OwnRules: TInspectRules; OnProgress: TCIProgress = nil): Boolean;
    { the findings' states again (the baseline changed) }
    procedure Compare;
    { the baseline, made with Rules when there is none yet }
    function NeedBaseline: TInspectBaseline;
    { the baseline written; an exception when it cannot be }
    procedure SaveBaseline;
    { ... read again (none: Baseline nil) }
    procedure LoadBaseline;
    { the file is not the one read or written last: another program changed it (an update from version control) }
    function BaselineChanged: Boolean;
    function BaselineFile: string;
    { the baseline is of the configuration and platform inspected: what it has and is not found is fixed }
    function SameBuild: Boolean;
    function ProjectName: string;
    { "3 new, 120 known, 2 fixed", and what was not inspected }
    function Summary: string;
    property Baseline: TInspectBaseline read FBaseline;      // nil: none
    property Inspection: TProjectInspection read FInspection;
    property CI: TCodeInsight read FCI;
    property ProjectFile: string read FProjectFile;
    property Config: string read FConfig;
    property Platform: string read FPlatform;
  end;

{ the rules of the settings Ini as Editor Options | Inspections has them }
procedure ReadOwnRules(Ini: TCustomIniFile; Rules: TInspectRules);

implementation

uses
  SysUtils, SdFileNames, SdEncoding, SdBuildConfigs, SdStructSearch, SdInspect, SdHash;

procedure ReadOwnRules(Ini: TCustomIniFile; Rules: TInspectRules);
var
  L: TStructLibrary;
begin
  Rules.SetOff(Ini.ReadString('Editor', 'InspectionsOff', ''));
  L := TStructLibrary.Create;
  try
    L.Load(Ini);
    Rules.TakePatterns(L);
  finally
    L.Free;
  end;
end;

constructor TSdInspectRun.Create(Builder: TSdBuilder; P: TSdProject);
var
  I: Integer;
begin
  inherited Create;
  FBuilder := Builder;
  FProjectFile := P.FileName;
  FConfig := ActiveBuildConfig(P);
  FPlatform := PlatformNames[P.Platform];
  FFiles := TStringList.Create;
  FFiles.Add(P.FileName);
  for I := 0 to P.UnitCount - 1 do
    if SameText(ExtractFileExt(P.Units[I].FileName), '.pas') then FFiles.Add(P.Units[I].FileName);
  FCI := ProjectCodeInsight(P);
  FCI.OnGetSource := HeldSource;
  FInspection := TProjectInspection.Create(FCI, P.Dir, GetSource);
  FInspection.OnText := Utf8Text;
  LoadBaseline;
end;

destructor TSdInspectRun.Destroy;
begin
  FBaseline.Free;
  FInspection.Free;
  FCI.Free;
  FFiles.Free;
  inherited Destroy;
end;

function TSdInspectRun.GetSource(const FileName: string; out Source: string): Boolean;
begin
  Source := '';
  Result := FBuilder.Host.Holds(FileName) or FileExistsU(FileName);
  if not Result then Exit;
  try
    Source := FBuilder.SourceOf(FileName);
  except
    { a file another program has locked: said among those not inspected }
    on EInOutError do Result := False;
    on EStreamError do Result := False;
  end;
end;

{ code insight's texts: the host's, an editor's unsaved one; it reads the other files itself }
function TSdInspectRun.HeldSource(const FileName: string; var Source: string): Boolean;
begin
  Result := FBuilder.Host.Holds(FileName);
  if Result then Source := FBuilder.SourceOf(FileName);
end;

{ the IDE's text is UTF-8 (SdEncoding: D6 Studio and d6build run in UTF-8) }
function TSdInspectRun.Utf8Text(const FileName, S: string): string;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to Length(S) do
    if S[I] >= #128 then
    begin
      Result := EditorToAnsi(S, FBuilder.SourceEncoding(FileName));
      Exit;
    end;
end;

function TSdInspectRun.BaselineFile: string;
begin
  Result := ChangeFileExt(FProjectFile, BaselineExt);
end;

function TSdInspectRun.ProjectName: string;
begin
  Result := ExtractFileName(FProjectFile);
end;

function TSdInspectRun.SameBuild: Boolean;
begin
  Result := (FBaseline <> nil) and SameText(FBaseline.Config, FConfig) and SameText(FBaseline.Platform, FPlatform);
end;

function TSdInspectRun.Run(OwnRules: TInspectRules; OnProgress: TCIProgress): Boolean;
begin
  if FBaseline <> nil then OwnRules := FBaseline.Rules;
  Result := FInspection.Run(FFiles, OwnRules, OnProgress);
  if Result then Compare;
end;

procedure TSdInspectRun.Compare;
begin
  FInspection.Compare(FBaseline, SameBuild);
end;

function TSdInspectRun.NeedBaseline: TInspectBaseline;
begin
  if FBaseline = nil then
  begin
    FBaseline := TInspectBaseline.Create;
    FBaseline.Rules.Assign(FInspection.Rules);
    FBaseline.Config := FConfig;
    FBaseline.Platform := FPlatform;
  end;
  Result := FBaseline;
end;

function TSdInspectRun.FileBytes: string;
begin
  if FileExistsU(BaselineFile) then Result := ReadFileU(BaselineFile) else Result := '';
end;

procedure TSdInspectRun.LoadBaseline;
begin
  FreeAndNil(FBaseline);
  FBaselineBytes := FileBytes;
  if (FBaselineBytes = '') and not FileExistsU(BaselineFile) then Exit;
  FBaseline := TInspectBaseline.Create;
  FBaseline.SetText(FBaselineBytes);
end;

function TSdInspectRun.BaselineChanged: Boolean;
begin
  Result := FileBytes <> FBaselineBytes;
end;

procedure TSdInspectRun.SaveBaseline;
var
  S: string;
begin
  S := NeedBaseline.Text;
  WriteFileU(BaselineFile, S);
  FBaselineBytes := S;
end;

function TSdInspectRun.Summary: string;
begin
  Result := Format('%d new, %d known, %d fixed', [FInspection.CountOf(fsNew), FInspection.CountOf(fsKnown),
    FInspection.CountOf(fsFixed)]);
  if FInspection.NotInspectedCount > 0 then
    Result := Result + ', ' + CountText(FInspection.NotInspectedCount, 'file') + ' not inspected';
end;

end.
