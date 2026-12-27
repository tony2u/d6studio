{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit SdDuplicateRun;

{ D6 Studio - the copied code of a project (SdDuplicates) as the IDE's Project | Find Duplicate Code and d6build
  -duplicates both search it, against the project's baseline (SdProjectRun). }

interface

uses
  Classes, SdCodeInsight, SdProject, SdBuildRun, SdProjectInspect, SdProjectRun, SdDuplicates;

type
  TSdDuplicateRun = class(TSdProjectRun)
  private
    FFinder: TDupFinder;
    FNotRead: TStringList;
    FDir: string;
    FLeast: Integer;
  protected
    function HasPart(B: TInspectBaseline): Boolean; override;
    procedure MakePart(B: TInspectBaseline); override;
  public
    constructor Create(Builder: TSdBuilder; P: TSdProject);
    destructor Destroy; override;
    { the copies of Least tokens or more (0: the baseline's least size, else DupLeastSize). False: cancelled }
    function Run(Least: Integer; OnProgress: TCIProgress = nil): Boolean;
    procedure Compare; override;
    procedure AcceptAll; override;
    function CountNew: Integer; override;
    { ..., and the files that could not be read }
    function Summary: string; override;
    { FileName's text as it was searched; False: it has changed since, or cannot be read }
    function SearchedSource(const FileName: string; out Source: string): Boolean;
    property Finder: TDupFinder read FFinder;
    property NotRead: TStringList read FNotRead;
    property Least: Integer read FLeast;
  end;

implementation

uses
  SysUtils, SdHash;

{ what tells a text from the one searched }
function StampOf(const Source: string): string;
begin
  Result := IntToHex(TextHash(Source), 8) + IntToStr(Length(Source));
end;

constructor TSdDuplicateRun.Create(Builder: TSdBuilder; P: TSdProject);
begin
  inherited Create(Builder, P);
  FFinder := TDupFinder.Create;
  FNotRead := TStringList.Create;
  FDir := P.Dir;
end;

destructor TSdDuplicateRun.Destroy;
begin
  FNotRead.Free;
  FFinder.Free;
  inherited Destroy;
end;

function TSdDuplicateRun.HasPart(B: TInspectBaseline): Boolean;
begin
  Result := B.LeastSize > 0;
end;

procedure TSdDuplicateRun.MakePart(B: TInspectBaseline);
begin
  B.LeastSize := FLeast;
end;

function TSdDuplicateRun.Run(Least: Integer; OnProgress: TCIProgress): Boolean;
var
  I, J: Integer;
  Src: string;
  Cancel: Boolean;
begin
  Result := False;
  FLeast := Least;
  if (FLeast = 0) and (Baseline <> nil) then FLeast := Baseline.LeastSize;
  if FLeast = 0 then FLeast := DupLeastSize;
  FNotRead.Clear;
  Cancel := False;
  for I := 0 to Files.Count - 1 do
  begin
    if Assigned(OnProgress) then OnProgress(I, Files.Count, ExtractFileName(Files[I]), Cancel);
    if Cancel then Exit;
    if GetSource(Files[I], Src) then
      FFinder.Cut(Files[I], ExtractRelativePath(IncludeTrailingPathDelimiter(FDir), Files[I]), Src, StampOf(Src), CI.Defines)
    else
      FNotRead.Add(Files[I]);
  end;
  FFinder.Find(FLeast);
  for I := 0 to FFinder.Count - 1 do
    for J := 0 to FFinder[I].Count - 1 do
      with FFinder[I][J] do Routine := Utf8Text(FileName, Routine);
  Result := True;
  Compare;
end;

procedure TSdDuplicateRun.Compare;
begin
  FFinder.Compare(Baseline);
end;

procedure TSdDuplicateRun.AcceptAll;
begin
  FFinder.Accept(NeedBaseline);
  Baseline.LeastSize := FLeast;
end;

function TSdDuplicateRun.CountNew: Integer;
begin
  Result := FFinder.CountOf(duCopies, fsNew) + FFinder.CountOf(duDiffer, fsNew);
end;

function TSdDuplicateRun.Summary: string;
begin
  Result := Format('%d new, %d known', [CountNew, FFinder.Count - CountNew]);
  if FNotRead.Count > 0 then Result := Result + ', ' + CountText(FNotRead.Count, 'file') + ' not read';
end;

function TSdDuplicateRun.SearchedSource(const FileName: string; out Source: string): Boolean;
begin
  Result := GetSource(FileName, Source) and FFinder.Has(FileName, StampOf(Source));
end;

end.
