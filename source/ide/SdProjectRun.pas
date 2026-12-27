{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit SdProjectRun;

{ D6 Studio - TSdProjectRun: a look at every unit of a project whose results are held against the baseline file beside
  it, <project>.d6baseline (SdProjectInspect) - the inspections (SdInspectRun), the copied code (SdDuplicateRun) -, as
  the IDE's commands and d6build both do it: the project's files, their texts as the builder's host has them, code
  insight set up for the project, the baseline read, written and watched. The file has a part for each kind of run; one
  that was never accepted counts as no baseline. }

interface

uses
  Classes, SdCodeInsight, SdProject, SdBuildRun, SdProjectInspect;

type
  TSdProjectRun = class
  private
    FBuilder: TSdBuilder;
    FCI: TCodeInsight;
    FFile: TInspectBaseline;         // what the baseline file has (nil: no file)
    FFiles: TStringList;
    FProjectFile, FConfig, FPlatform: string;
    FBaselineBytes: string;          // the baseline file as it was read or written last ('' none)
    function FileBytes: string;
    function GetBaseline: TInspectBaseline;
    function HeldSource(const FileName: string; var Source: string): Boolean;
  protected
    { the kind's part of the baseline file is there; made in it (NeedBaseline) }
    function HasPart(B: TInspectBaseline): Boolean; virtual; abstract;
    procedure MakePart(B: TInspectBaseline); virtual; abstract;
    { S - text of FileName as the editor has it - in UTF-8 }
    function Utf8Text(const FileName, S: string): string;
  public
    { P is read here alone: the run outlives the project. Its baseline file is read: EInspectBaseline when it cannot be }
    constructor Create(Builder: TSdBuilder; P: TSdProject);
    destructor Destroy; override;
    { P's source and units, and those of its own that only a uses clause names (TSdProject.OwnSourceUnits), into List;
      the texts as Builder's host has them }
    class procedure ListFiles(Builder: TSdBuilder; P: TSdProject; List: TStrings);
    { the units of P looked at too (a project of the same group) }
    procedure AddFiles(P: TSdProject);
    function GetSource(const FileName: string; out Source: string): Boolean;
    { the results' states by the baseline (again: it changed) }
    procedure Compare; virtual; abstract;
    { everything found put into the baseline }
    procedure AcceptAll; virtual; abstract;
    function CountNew: Integer; virtual; abstract;
    { "3 new, 120 known, 2 fixed" }
    function Summary: string; virtual; abstract;
    { the baseline, made when there is none yet }
    function NeedBaseline: TInspectBaseline;
    { the baseline written; an exception when it cannot be }
    procedure SaveBaseline;
    { ... read again (none: Baseline nil) }
    procedure LoadBaseline;
    { the file is not the one read or written last: another program changed it (an update from version control) }
    function BaselineChanged: Boolean;
    function BaselineFile: string;
    { the baseline is of the configuration and platform looked at: what it has and is not found is fixed }
    function SameBuild: Boolean;
    function ProjectName: string;
    property Baseline: TInspectBaseline read GetBaseline;    // nil: none, or nothing of this kind accepted
    property CI: TCodeInsight read FCI;
    property Files: TStringList read FFiles;
    property ProjectFile: string read FProjectFile;
    property Config: string read FConfig;
    property Platform: string read FPlatform;
  end;

implementation

uses
  SysUtils, SdFileNames, SdEncoding, SdBuildConfigs;

constructor TSdProjectRun.Create(Builder: TSdBuilder; P: TSdProject);
begin
  inherited Create;
  FBuilder := Builder;
  FProjectFile := P.FileName;
  FConfig := ActiveBuildConfig(P);
  FPlatform := PlatformNames[P.Platform];
  FFiles := TStringList.Create;
  AddFiles(P);
  FCI := ProjectCodeInsight(P);
  FCI.OnGetSource := HeldSource;
  LoadBaseline;
end;

destructor TSdProjectRun.Destroy;
begin
  FFile.Free;
  FCI.Free;
  FFiles.Free;
  inherited Destroy;
end;

procedure TSdProjectRun.AddFiles(P: TSdProject);
begin
  ListFiles(FBuilder, P, FFiles);
end;

class procedure TSdProjectRun.ListFiles(Builder: TSdBuilder; P: TSdProject; List: TStrings);
var
  I: Integer;
  Others: TStringList;

  procedure Add(const FileName: string);
  begin
    if List.IndexOf(FileName) < 0 then List.Add(FileName);
  end;

begin
  Add(P.FileName);
  for I := 0 to P.UnitCount - 1 do
    if SameText(ExtractFileExt(P.Units[I].FileName), '.pas') then Add(P.Units[I].FileName);
  Others := TStringList.Create;
  try
    P.OwnSourceUnits(Builder.SourceOf, Others);
    for I := 0 to Others.Count - 1 do Add(Others[I]);
  finally
    Others.Free;
  end;
end;

function TSdProjectRun.GetSource(const FileName: string; out Source: string): Boolean;
begin
  Source := '';
  Result := FBuilder.Host.Holds(FileName) or FileExistsU(FileName);
  if not Result then Exit;
  try
    Source := FBuilder.SourceOf(FileName);
  except
    { a file another program has locked: said among those that could not be read }
    on EInOutError do Result := False;
    on EStreamError do Result := False;
  end;
end;

{ code insight's texts: the host's, an editor's unsaved one; it reads the other files itself }
function TSdProjectRun.HeldSource(const FileName: string; var Source: string): Boolean;
begin
  Result := FBuilder.Host.Holds(FileName);
  if Result then Source := FBuilder.SourceOf(FileName);
end;

{ the IDE's text is UTF-8 (SdEncoding: D6 Studio and d6build run in UTF-8) }
function TSdProjectRun.Utf8Text(const FileName, S: string): string;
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

function TSdProjectRun.BaselineFile: string;
begin
  Result := ChangeFileExt(FProjectFile, BaselineExt);
end;

function TSdProjectRun.ProjectName: string;
begin
  Result := ExtractFileName(FProjectFile);
end;

function TSdProjectRun.GetBaseline: TInspectBaseline;
begin
  if (FFile <> nil) and HasPart(FFile) then Result := FFile else Result := nil;
end;

function TSdProjectRun.SameBuild: Boolean;
begin
  Result := (Baseline <> nil) and SameText(FFile.Config, FConfig) and SameText(FFile.Platform, FPlatform);
end;

function TSdProjectRun.NeedBaseline: TInspectBaseline;
begin
  if FFile = nil then
  begin
    FFile := TInspectBaseline.Create;
    FFile.Inspected := False;
    FFile.Config := FConfig;
    FFile.Platform := FPlatform;
  end;
  if not HasPart(FFile) then MakePart(FFile);
  Result := FFile;
end;

function TSdProjectRun.FileBytes: string;
begin
  if FileExistsU(BaselineFile) then Result := ReadFileU(BaselineFile) else Result := '';
end;

procedure TSdProjectRun.LoadBaseline;
begin
  FreeAndNil(FFile);
  FBaselineBytes := FileBytes;
  if (FBaselineBytes = '') and not FileExistsU(BaselineFile) then Exit;
  FFile := TInspectBaseline.Create;
  FFile.SetText(FBaselineBytes);
end;

function TSdProjectRun.BaselineChanged: Boolean;
begin
  Result := FileBytes <> FBaselineBytes;
end;

procedure TSdProjectRun.SaveBaseline;
var
  S: string;
begin
  S := NeedBaseline.Text;
  WriteFileU(BaselineFile, S);
  FBaselineBytes := S;
end;

end.
