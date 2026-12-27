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
  both run it, against the project's baseline (SdProjectRun). The rules are the baseline's when it has findings, else
  the caller's (Editor Options | Inspections). }
interface

uses
  IniFiles, SdCodeInsight, SdProject, SdBuildRun, SdProjectInspect, SdProjectRun;

type
  TSdInspectRun = class(TSdProjectRun)
  private
    FInspection: TProjectInspection;
  protected
    function HasPart(B: TInspectBaseline): Boolean; override;
    procedure MakePart(B: TInspectBaseline); override;
  public
    constructor Create(Builder: TSdBuilder; P: TSdProject);
    destructor Destroy; override;
    { False: cancelled }
    function Run(OwnRules: TInspectRules; OnProgress: TCIProgress = nil): Boolean;
    procedure Compare; override;
    procedure AcceptAll; override;
    function CountNew: Integer; override;
    { ..., and what was not inspected }
    function Summary: string; override;
    property Inspection: TProjectInspection read FInspection;
  end;

{ the rules of the settings Ini as Editor Options | Inspections has them }
procedure ReadOwnRules(Ini: TCustomIniFile; Rules: TInspectRules);

implementation

uses
  SysUtils, SdStructSearch, SdInspect, SdHash;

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
begin
  inherited Create(Builder, P);
  FInspection := TProjectInspection.Create(CI, P.Dir, GetSource);
  FInspection.OnText := Utf8Text;
end;

destructor TSdInspectRun.Destroy;
begin
  FInspection.Free;
  inherited Destroy;
end;

function TSdInspectRun.HasPart(B: TInspectBaseline): Boolean;begin
  Result := B.Inspected;
end;

procedure TSdInspectRun.MakePart(B: TInspectBaseline);
begin
  B.Inspected := True;
  B.Rules.Assign(FInspection.Rules);
  B.Config := Config;
  B.Platform := Platform;
end;

function TSdInspectRun.Run(OwnRules: TInspectRules; OnProgress: TCIProgress): Boolean;
begin
  if Baseline <> nil then OwnRules := Baseline.Rules;
  Result := FInspection.Run(Files, OwnRules, OnProgress);
  if Result then Compare;
end;

procedure TSdInspectRun.Compare;
begin
  FInspection.Compare(Baseline, SameBuild);
end;

procedure TSdInspectRun.AcceptAll;
begin
  FInspection.Accept(NeedBaseline);
  Baseline.Config := Config;
  Baseline.Platform := Platform;
end;

function TSdInspectRun.CountNew: Integer;
begin
  Result := FInspection.CountOf(fsNew);
end;

function TSdInspectRun.Summary: string;
begin
  Result := Format('%d new, %d known, %d fixed', [FInspection.CountOf(fsNew), FInspection.CountOf(fsKnown),
    FInspection.CountOf(fsFixed)]);
  if FInspection.NotInspectedCount > 0 then
    Result := Result + ', ' + CountText(FInspection.NotInspectedCount, 'file') + ' not inspected';
end;

end.
