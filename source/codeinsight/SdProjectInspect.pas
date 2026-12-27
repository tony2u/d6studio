{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit SdProjectInspect;

{ D6 Studio - Project | Inspect Project: the code inspections (SdInspect) and the hints of unused code (SdUnused) run
  over a project's files, and the baseline that tells what is new from what was there.
  - TInspectRules: which inspections run - the user's (Editor Options), or the baseline file's, so that everyone who
    works on the project, and its build server, finds the same.
  - TFinding: a warning or a hint of a file. What makes two findings the same is never a line number, which every edit
    above it changes: the file, the inspection, the routine it is in, and the name it is about or the code of its line
    without blanks and without regard to case. Findings that are the same are counted.
  - TInspectBaseline: the findings accepted, as a text file beside the project: sorted, a line each, without line
    numbers or dates, so that it changes only when they do and a version control system can merge it. The copies
    Find Duplicate Code found (SdDuplicates) are accepted in the same file, in a section of their own.
  - TProjectInspection: a run. A file with errors is not inspected (as in the code editor); what the baseline has of it
    is then neither found nor fixed. }

{$Q-,R-,B-,H+}

interface

uses
  SysUtils, Classes, SdCodeInsight, SdRefactor, SdInspect, SdUnused, SdStructSearch;

type
  EInspectBaseline = class(Exception);

  TUnusedKindSet = set of TUnusedKind;

  TInspectRules = class
  public
    Enabled: TInspections;
    Unused: TUnusedKindSet;
    Patterns: TStructLibrary;        // the structural patterns that are inspections (those marked Inspect)
    constructor Create;
    destructor Destroy; override;
    procedure Assign(Source: TInspectRules);
    function SameAs(Other: TInspectRules): Boolean;
    { the patterns marked Inspect of Source (nil: none) }
    procedure TakePatterns(Source: TStructLibrary);
    { the keys of what is off, ',' between them }
    function OffText: string;
    procedure SetOff(const Text: string);
    { the inspection Key is on (a pattern: it is there) }
    function IsOn(const Key: string): Boolean;
    procedure TurnOff(const Key: string);
  end;

  TFindingState = (fsNew, fsKnown, fsFixed);

  TFinding = class
  public
    FileName: string;                // the file; Rel - as the baseline names it: relative to the project's folder
    Rel: string;
    Key: string;                     // the inspection: SdInspect's key, UnusedKeys' or PatternPrefix and the pattern's name
    Routine: string;                 // 'TForm1.Button1Click', 'Outer.Inner'; '' outside routines
    Name: string;                    // what an unused hint is about
    Code: string;                    // the line's code, blanks left out, lower case ('': Name or Routine say it)
    Error: TCIError;                 // its place and message (a fixed one: Line 0)
    State: TFindingState;
    Same, SameNew: Integer;          // how many findings are the same, and how many of those are new
    function IsHint: Boolean;        // unused code (else a warning)
    function Identity: string;
  end;

  { what the baseline has: a finding and how many times }
  TBaselineEntry = class
  public
    Rel, Key, Routine, Name, Code: string;
    Count: Integer;
    function Identity: string;
  end;

  TInspectBaseline = class
  private
    FEntries: TList;
    function GetEntry(Index: Integer): TBaselineEntry;
    procedure Put(const Rel, Key, Routine, Name, Code: string; Count: Integer);
  public
    Rules: TInspectRules;
    Config, Platform: string;        // the build configuration and the platform it was made with
    Inspected: Boolean;              // it has accepted findings (none too) - else copies alone
    LeastSize: Integer;              // the least size of the copies accepted (0: copies were never accepted) ...
    Duplicates: TStringList;         // ... and they, a line each (SdDuplicates), sorted
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    { the file's text (UTF-8); SetText raises EInspectBaseline when it is none }
    function Text: string;
    procedure SetText(const S: string);
    function Count: Integer;
    property Entries[Index: Integer]: TBaselineEntry read GetEntry; default;
  end;

  { a file that was not inspected, with the reason (an error of it: its line) }
  TNotInspected = class
  public
    FileName, Rel, Reason: string;
    Line: Integer;
  end;

  { S - text of the file FileName as the editor has it - in UTF-8 }
  TInspectTextFunc = function(const FileName, S: string): string of object;

  TProjectInspection = class
  private
    FCI: TCodeInsight;
    FDir: string;
    FGetSource: TRefGetSource;
    FOnText: TInspectTextFunc;
    FFindings, FNotInspected: TList;
    FFiles: Integer;
    FRules: TInspectRules;
    function GetFinding(Index: Integer): TFinding;
    function GetNotInspected(Index: Integer): TNotInspected;
    function RelOf(const FileName: string): string;
    procedure Skipped(const FileName, Reason: string; Line: Integer);
    function KeyRuns(const Key: string): Boolean;
    function WasInspected(const Rel: string): Boolean;
    procedure ClearFixed;
  public
    { ProjectDir: the folder the baseline's file names are relative to; GetSource: a file's text as the editor has it.
      CI is set up for the project and stays the caller's }
    constructor Create(CI: TCodeInsight; const ProjectDir: string; GetSource: TRefGetSource);
    destructor Destroy; override;
    { inspects Files with Rules, which are copied; False: cancelled }
    function Run(Files: TStrings; Rules: TInspectRules; OnProgress: TCIProgress = nil): Boolean;
    { the findings' states by Baseline (nil: every one is new); what it has and is not found any more is added as
      fixed - only when SameBuild: under another configuration or platform other code is active }
    procedure Compare(Baseline: TInspectBaseline; SameBuild: Boolean);
    { Baseline made what was found. Its entries of files that were not inspected, and of another platform's
      inspections, stay }
    procedure Accept(Baseline: TInspectBaseline);
    { the findings List put into Baseline, the fixed ones among them taken out }
    procedure AcceptOnly(Baseline: TInspectBaseline; List: TList);
    function Count: Integer;
    function CountOf(State: TFindingState): Integer;
    function NotInspectedCount: Integer;
    property Findings[Index: Integer]: TFinding read GetFinding; default;
    property NotInspected[Index: Integer]: TNotInspected read GetNotInspected;
    property Files: Integer read FFiles;             // the files inspected
    property Rules: TInspectRules read FRules;
    property CI: TCodeInsight read FCI;
    property OnText: TInspectTextFunc read FOnText write FOnText;
  end;

const
  BaselineExt = '.d6baseline';
  PatternPrefix = 'Pattern:';
  UnusedKeys: array[TUnusedKind] of string = ('UnusedUnit', 'UnusedVariable', 'UnusedValue', 'UnusedMember',
    'UnusedRoutine');
  UnusedCaptions: array[TUnusedKind] of string = ('A unit that is not used', 'A variable that is never used',
    'A value assigned that is never used', 'A private field, method or property that is never used',
    'A routine that is never used');
  StateNames: array[TFindingState] of string = ('New', 'Known', 'Fixed');

{ an inspection's name for the user by its key }
function InspectionCaption(const Key: string): string;
{ the inspections and hints Rules has on in FileName's text Source, into List (TFinding: their places and what they
  are, not their files' names). False: the text has errors or cannot be read - Reason, Line }
function InspectText(CI: TCodeInsight; const FileName, Source: string; Rules: TInspectRules; List: TList;
  out Reason: string; out Line: Integer): Boolean;
{ the findings of a run as the lines of a CSV file, its header first when WithHeader }
function FindingsCsv(Run: TProjectInspection; WithHeader: Boolean): string;

implementation

uses
  IniFiles, SdPasLex, SdPasBlocks, SdHash;

const
  BaselineVersion = 2;               // the newest read: 2 has accepted copies, a file without them stays 1
  HeadSection = 'Baseline';
  FindingsMark = '[Findings]';
  DuplicatesMark = '[Duplicates]';
  HeadComment = '; D6 Studio: the findings of Project | Inspect Project accepted for this project (d6build -inspect).';
  CopiesComment = '; D6 Studio: the findings of Project | Inspect Project and the copies of Project | Find Duplicate Code accepted ' +
    'for this project (d6build -inspect, -duplicates).';  MaxCode = 200;               // a longer line's code: its beginning and a number for the rest
  { found once in a routine, at its heading: the routine says which it is, whatever its parameters become }
  RoutineInspections = [inResultNotSet, inMissingInherited];

function IdentityOf(const Rel, Key, Routine, Name, Code: string): string;
begin
  Result := Rel + #9 + Key + #9 + Routine + #9 + Name + #9 + Code;
end;

function KeyIndex(const Key: string; out Kind: TInspection): Boolean;
var
  K: TInspection;
begin
  Result := False;
  for K := Low(K) to High(K) do
    if SameText(InspectionKeys[K], Key) then
    begin
      Kind := K;
      Result := True;
      Exit;
    end;
end;

function UnusedKeyIndex(const Key: string; out Kind: TUnusedKind): Boolean;
var
  K: TUnusedKind;
begin
  Result := False;
  for K := Low(K) to High(K) do
    if SameText(UnusedKeys[K], Key) then
    begin
      Kind := K;
      Result := True;
      Exit;
    end;
end;

function IsPatternKey(const Key: string; out Name: string): Boolean;
begin
  Result := SameText(Copy(Key, 1, Length(PatternPrefix)), PatternPrefix);
  if Result then Name := Copy(Key, Length(PatternPrefix) + 1, MaxInt) else Name := '';
end;

{ a pattern's key: its name without what separates a baseline line's fields }
function PatternKey(P: TStructPattern): string;
begin
  Result := PatternPrefix + StringReplace(P.Name, #9, ' ', [rfReplaceAll]);
end;

function InspectionCaption(const Key: string): string;
var
  K: TInspection;
  U: TUnusedKind;
begin
  if KeyIndex(Key, K) then Result := InspectionCaptions[K]
  else if UnusedKeyIndex(Key, U) then Result := UnusedCaptions[U]
  else if not IsPatternKey(Key, Result) then Result := Key;
end;

{ --- TInspectRules --- }

constructor TInspectRules.Create;
begin
  inherited Create;
  Enabled := AllInspections;
  Unused := [Low(TUnusedKind)..High(TUnusedKind)];
  Patterns := TStructLibrary.Create;
end;

destructor TInspectRules.Destroy;
begin
  Patterns.Free;
  inherited Destroy;
end;

procedure TInspectRules.Assign(Source: TInspectRules);
begin
  Enabled := Source.Enabled;
  Unused := Source.Unused;
  Patterns.Assign(Source.Patterns);
end;

function TInspectRules.SameAs(Other: TInspectRules): Boolean;
begin
  Result := (Enabled = Other.Enabled) and (Unused = Other.Unused) and Patterns.SameAs(Other.Patterns);
end;

procedure TInspectRules.TakePatterns(Source: TStructLibrary);
var
  I: Integer;
begin
  Patterns.Clear;
  if Source = nil then Exit;
  Patterns.Assign(Source);
  for I := Patterns.Count - 1 downto 0 do
    if not Patterns[I].Inspect then Patterns.Delete(I);
end;

function TInspectRules.OffText: string;
var
  K: TUnusedKind;
begin
  Result := InspectionsText(Enabled);
  for K := Low(K) to High(K) do
    if not (K in Unused) then
    begin
      if Result <> '' then Result := Result + ',';
      Result := Result + UnusedKeys[K];
    end;
end;

procedure TInspectRules.SetOff(const Text: string);
var
  K: TUnusedKind;
begin
  Enabled := InspectionsFromText(Text);
  Unused := [Low(K)..High(K)];
  for K := Low(K) to High(K) do
    if Pos(',' + LowerCase(UnusedKeys[K]) + ',', ',' + LowerCase(Text) + ',') > 0 then Exclude(Unused, K);
end;

function TInspectRules.IsOn(const Key: string): Boolean;
var
  K: TInspection;
  U: TUnusedKind;
  I: Integer;
begin
  if KeyIndex(Key, K) then Result := K in Enabled
  else if UnusedKeyIndex(Key, U) then Result := U in Unused
  else
  begin
    Result := False;
    for I := 0 to Patterns.Count - 1 do
      if SameText(PatternKey(Patterns[I]), Key) then Result := True;
  end;
end;

procedure TInspectRules.TurnOff(const Key: string);
var
  K: TInspection;
  U: TUnusedKind;
  I: Integer;
begin
  if KeyIndex(Key, K) then Exclude(Enabled, K)
  else if UnusedKeyIndex(Key, U) then Exclude(Unused, U)
  else
    for I := Patterns.Count - 1 downto 0 do
      if SameText(PatternKey(Patterns[I]), Key) then Patterns.Delete(I);
end;

{ --- the findings --- }

function TFinding.IsHint: Boolean;
var
  U: TUnusedKind;
begin
  Result := UnusedKeyIndex(Key, U);
end;

function TFinding.Identity: string;
begin
  Result := IdentityOf(Rel, Key, Routine, Name, Code);
end;

function TBaselineEntry.Identity: string;
begin
  Result := IdentityOf(Rel, Key, Routine, Name, Code);
end;

{ the code of the line at Ofs: blanks left out, lower case }
function LineCode(const Source: string; Ofs: Integer): string;
var
  A, B, I, N: Integer;
begin
  A := LineStartOf(Source, Ofs);
  B := LineEndOf(Source, Ofs);
  SetLength(Result, B - A);
  N := 0;
  for I := A + 1 to B do
    if Source[I] > ' ' then
    begin
      Inc(N);
      Result[N] := Source[I];
      if Source[I] in ['A'..'Z'] then Result[N] := Chr(Ord(Source[I]) + 32);
    end;
  SetLength(Result, N);
end;

{ the code of a very long line shortened: its first characters - whole ones of UTF-8 - and a number of all of it }
function ShortCode(const S: string): string;
var
  N: Integer;
begin
  Result := S;
  if Length(S) <= MaxCode then Exit;
  N := MaxCode;
  while (N > 0) and (Ord(S[N + 1]) and $C0 = $80) do Dec(N);
  Result := Copy(S, 1, N) + '...' + IntToHex(TextHash(S), 8);
end;

function InspectText(CI: TCodeInsight; const FileName, Source: string; Rules: TInspectRules; List: TList;
  out Reason: string; out Line: Integer): Boolean;
var
  Snap: TCISnapshot;
  Errs: TCIErrors;
  N, I: Integer;
  Ins: TInspectResult;
  Un: TUnusedResult;
  Before: TStructLibrary;
  P: TStructPattern;

  function Add(const Key: string; const E: TCIError): TFinding;
  begin
    Result := TFinding.Create;
    Result.FileName := FileName;
    Result.Key := Key;
    Result.Error := E;
    Result.Routine := Snap.Blocks.RoutinePath(Snap.Source, E.Start);
    List.Add(Result);
  end;

  function NameOf(const Msg: string): string;
  var
    K: TUnusedKind;
  begin
    if not UnusedKindOf(Msg, K, Result) then Result := '';
  end;

begin
  Result := False;
  Reason := 'could not be read';
  Line := 0;
  if not CI.Diagnose(FileName, Source, Errs, N) then Exit;
  if N > 0 then
  begin
    Reason := Errs[0].Msg;
    Line := Errs[0].Line;
    Exit;
  end;
  Reason := '';
  Result := True;
  Snap := TCISnapshot.Create(CI, FileName, Source);
  Before := InspectPatterns;
  InspectPatterns := Rules.Patterns;
  try
    Ins := InspectIn(Snap, Rules.Enabled);
    if Ins <> nil then
      try
        for I := 0 to Ins.Count - 1 do
        begin
          P := Rules.Patterns.PatternOfWarning(Ins.Warnings[I].Msg);
          if P <> nil then Add(PatternKey(P), Ins.Warnings[I]).Code := LineCode(Source, Ins.Warnings[I].Start)
          else
            with Add(InspectionKeys[Ins.Kinds[I]], Ins.Warnings[I]) do
              if not (Ins.Kinds[I] in RoutineInspections) or (Routine = '') then
                Code := LineCode(Source, Ins.Warnings[I].Start);
        end;
      finally
        Ins.Free;
      end;
    if Rules.Unused <> [] then
    begin
      Un := FindUnusedIn(Snap, nil, CI.StdDir);
      if Un <> nil then
        try
          for I := 0 to Un.Count - 1 do
            if Un.Kinds[I] in Rules.Unused then
              Add(UnusedKeys[Un.Kinds[I]], Un.Hints[I]).Name := NameOf(Un.Hints[I].Msg);
        finally
          Un.Free;
        end;
    end;
  finally
    InspectPatterns := Before;
    Snap.Free;
  end;
end;

{ --- TInspectBaseline --- }

constructor TInspectBaseline.Create;
begin
  inherited Create;
  FEntries := TList.Create;
  Rules := TInspectRules.Create;
  Inspected := True;
  Duplicates := TStringList.Create;
  Duplicates.Sorted := True;
  Duplicates.Duplicates := dupIgnore;
end;

destructor TInspectBaseline.Destroy;
begin
  Clear;
  Duplicates.Free;
  FEntries.Free;
  Rules.Free;
  inherited Destroy;
end;

procedure TInspectBaseline.Clear;
begin
  FreeObjects(FEntries);
end;

function TInspectBaseline.Count: Integer;
begin
  Result := FEntries.Count;
end;

function TInspectBaseline.GetEntry(Index: Integer): TBaselineEntry;
begin
  Result := TBaselineEntry(FEntries[Index]);
end;

procedure TInspectBaseline.Put(const Rel, Key, Routine, Name, Code: string; Count: Integer);
var
  E: TBaselineEntry;
begin
  E := TBaselineEntry.Create;
  E.Rel := Rel;
  E.Key := Key;
  E.Routine := Routine;
  E.Name := Name;
  E.Code := Code;
  E.Count := Count;
  FEntries.Add(E);
end;

{ the order of the file: bytes, whatever the locale }
function CompareEntries(Item1, Item2: Pointer): Integer;
begin
  Result := CompareStr(LowerCase(TBaselineEntry(Item1).Identity), LowerCase(TBaselineEntry(Item2).Identity));
end;

function CompareLines(List: TStringList; Index1, Index2: Integer): Integer;
begin
  Result := CompareStr(LowerCase(List[Index1]), LowerCase(List[Index2]));
end;

function TInspectBaseline.Text: string;
var
  Ini: TMemIniFile;
  L, Copies: TStringList;
  I: Integer;
begin
  L := TStringList.Create;
  Copies := TStringList.Create;
  Ini := TMemIniFile.Create('');
  try
    if LeastSize > 0 then Ini.WriteInteger(HeadSection, 'Version', BaselineVersion)
    else Ini.WriteInteger(HeadSection, 'Version', 1);
    Ini.WriteString(HeadSection, 'Configuration', Config);
    Ini.WriteString(HeadSection, 'Platform', Platform);
    if not Inspected then Ini.WriteInteger(HeadSection, 'Inspected', 0);
    if LeastSize > 0 then Ini.WriteInteger(HeadSection, 'LeastSize', LeastSize);
    Ini.WriteString(HeadSection, 'Off', Rules.OffText);
    if Rules.Patterns.Count > 0 then Rules.Patterns.Save(Ini);
    Ini.GetStrings(L);
    if LeastSize > 0 then L.Insert(0, CopiesComment) else L.Insert(0, HeadComment);
    L.Add(FindingsMark);
    FEntries.Sort(CompareEntries);
    for I := 0 to Count - 1 do L.Add(Entries[I].Identity + #9 + IntToStr(Entries[I].Count));
    if LeastSize > 0 then
    begin
      L.Add(DuplicatesMark);
      Copies.AddStrings(Duplicates);
      Copies.CustomSort(CompareLines);
      L.AddStrings(Copies);
    end;
    Result := L.Text;
  finally
    Ini.Free;
    Copies.Free;
    L.Free;
  end;
end;

procedure TInspectBaseline.SetText(const S: string);
var
  Ini: TMemIniFile;
  L, Head: TStringList;
  I, K, N, P: Integer;
  F: array[0..5] of string;
  Line: string;
  Copies: Boolean;
begin
  Clear;
  L := TStringList.Create;
  Head := TStringList.Create;
  Ini := TMemIniFile.Create('');
  try
    if Copy(S, 1, 3) = #$EF#$BB#$BF then L.Text := Copy(S, 4, MaxInt) else L.Text := S;
    I := 0;
    while (I < L.Count) and not SameText(Trim(L[I]), FindingsMark) do
    begin
      Head.Add(L[I]);
      Inc(I);
    end;
    Ini.SetStrings(Head);
    K := Ini.ReadInteger(HeadSection, 'Version', 0);
    if (K < 1) or (I >= L.Count) then raise EInspectBaseline.Create('it is not an inspection baseline');
    if K > BaselineVersion then
      raise EInspectBaseline.CreateFmt('it is of a newer D6 Studio (version %d of the file)', [K]);
    Config := Ini.ReadString(HeadSection, 'Configuration', '');
    Platform := Ini.ReadString(HeadSection, 'Platform', '');
    Rules.SetOff(Ini.ReadString(HeadSection, 'Off', ''));
    Rules.Patterns.Load(Ini);
    Inspected := Ini.ReadInteger(HeadSection, 'Inspected', 1) <> 0;
    LeastSize := Ini.ReadInteger(HeadSection, 'LeastSize', 0);
    Duplicates.Clear;
    Copies := False;
    for K := I + 1 to L.Count - 1 do
    begin
      Line := L[K];
      if Trim(Line) = '' then Continue;
      if SameText(Trim(Line), DuplicatesMark) then
      begin
        Copies := True;
        Continue;
      end;
      if Copies then
      begin
        if Pos(#9, Line) = 0 then
          raise EInspectBaseline.CreateFmt('line %d is no accepted copy (a merge left unfinished?)', [K + 1]);
        Duplicates.Add(Line);
        Continue;
      end;
      for N := 0 to High(F) do
      begin
        P := Pos(#9, Line);
        if (P = 0) and (N < High(F)) then
          raise EInspectBaseline.CreateFmt('line %d is no finding (a merge left unfinished?)', [K + 1]);
        if P = 0 then P := Length(Line) + 1;
        F[N] := Copy(Line, 1, P - 1);
        Delete(Line, 1, P);
      end;
      N := StrToIntDef(Trim(F[5]), 0);
      if N < 1 then raise EInspectBaseline.CreateFmt('line %d has no count', [K + 1]);
      Put(F[0], F[1], F[2], F[3], F[4], N);
    end;
  finally
    Ini.Free;
    Head.Free;
    L.Free;
  end;
end;

{ --- TProjectInspection --- }

constructor TProjectInspection.Create(CI: TCodeInsight; const ProjectDir: string; GetSource: TRefGetSource);
begin
  inherited Create;
  FCI := CI;
  FDir := IncludeTrailingPathDelimiter(ProjectDir);
  FGetSource := GetSource;
  FFindings := TList.Create;
  FNotInspected := TList.Create;
  FRules := TInspectRules.Create;
end;

destructor TProjectInspection.Destroy;
begin
  FreeObjects(FFindings);
  FreeObjects(FNotInspected);
  FFindings.Free;
  FNotInspected.Free;
  FRules.Free;
  inherited Destroy;
end;

function TProjectInspection.Count: Integer;
begin
  Result := FFindings.Count;
end;

function TProjectInspection.GetFinding(Index: Integer): TFinding;
begin
  Result := TFinding(FFindings[Index]);
end;

function TProjectInspection.NotInspectedCount: Integer;
begin
  Result := FNotInspected.Count;
end;

function TProjectInspection.GetNotInspected(Index: Integer): TNotInspected;
begin
  Result := TNotInspected(FNotInspected[Index]);
end;

function TProjectInspection.CountOf(State: TFindingState): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Count - 1 do
    if Findings[I].State = State then Inc(Result);
end;

function TProjectInspection.RelOf(const FileName: string): string;
begin
  Result := ExtractRelativePath(FDir, FileName);
end;

procedure TProjectInspection.Skipped(const FileName, Reason: string; Line: Integer);
var
  N: TNotInspected;
begin
  N := TNotInspected.Create;
  N.FileName := FileName;
  N.Rel := RelOf(FileName);
  N.Reason := Reason;
  N.Line := Line;
  FNotInspected.Add(N);
end;

function TProjectInspection.Run(Files: TStrings; Rules: TInspectRules; OnProgress: TCIProgress): Boolean;
var
  I, K, First, Line: Integer;
  Src, Reason: string;
  Cancel: Boolean;
  F: TFinding;
begin
  Result := False;
  FreeObjects(FFindings);
  FreeObjects(FNotInspected);
  FFiles := 0;
  FRules.Assign(Rules);
  Cancel := False;
  for I := 0 to Files.Count - 1 do
  begin
    if Assigned(OnProgress) then OnProgress(I, Files.Count, ExtractFileName(Files[I]), Cancel);
    if Cancel then Exit;
    if not FGetSource(Files[I], Src) then
    begin
      Skipped(Files[I], 'could not be read', 0);
      Continue;
    end;
    First := Count;
    if not InspectText(FCI, Files[I], Src, FRules, FFindings, Reason, Line) then
    begin
      Skipped(Files[I], Reason, Line);
      Continue;
    end;
    Inc(FFiles);
    for K := First to Count - 1 do
    begin
      F := Findings[K];
      F.Rel := RelOf(Files[I]);
      if Assigned(FOnText) then
      begin
        F.Code := FOnText(F.FileName, F.Code);
        F.Routine := FOnText(F.FileName, F.Routine);
        F.Name := FOnText(F.FileName, F.Name);
        F.Error.Msg := FOnText(F.FileName, F.Error.Msg);
      end;
      F.Code := ShortCode(F.Code);
    end;
  end;
  Result := True;
end;

{ the inspection Key was looked for: it is on, and runs on the platform of the code read }
function TProjectInspection.KeyRuns(const Key: string): Boolean;
var
  K: TInspection;
begin
  Result := FRules.IsOn(Key);
  if Result and KeyIndex(Key, K) then Result := K in RunningInspections(FCI, FRules.Enabled);
end;

function TProjectInspection.WasInspected(const Rel: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to NotInspectedCount - 1 do
    if SameText(NotInspected[I].Rel, Rel) then Exit;
  Result := True;
end;

{ the fixed ones of the last Compare gone }
procedure TProjectInspection.ClearFixed;
var
  I: Integer;
begin
  for I := Count - 1 downto 0 do
    if Findings[I].State = fsFixed then
    begin
      Findings[I].Free;
      FFindings.Delete(I);
    end;
end;

procedure TProjectInspection.Compare(Baseline: TInspectBaseline; SameBuild: Boolean);
var
  Known, Seen: TTextMap;
  I, N, Found: Integer;
  Obj: TObject;
  F: TFinding;
  E: TBaselineEntry;
begin
  ClearFixed;
  Known := TTextMap.Create(1024);
  Seen := TTextMap.Create(1024);
  try
    if Baseline <> nil then
      for I := 0 to Baseline.Count - 1 do
      begin
        E := Baseline[I];
        { a line twice (two branches merged): the larger count }
        if not Known.Add(E.Identity, E) then
        begin
          Known.Find(E.Identity, Obj);
          if TBaselineEntry(Obj).Count < E.Count then Known.Put(E.Identity, E);
        end;
      end;
    { the same findings counted; the first ones, as many as the baseline has, are known }
    for I := 0 to Count - 1 do
    begin
      F := Findings[I];
      Seen.Find(F.Identity, Obj);
      N := Integer(Obj) + 1;
      Seen.Put(F.Identity, TObject(N));
      if Known.Find(F.Identity, Obj) and (N <= TBaselineEntry(Obj).Count) then F.State := fsKnown
      else F.State := fsNew;
    end;
    Found := Count;
    for I := 0 to Found - 1 do
    begin
      F := Findings[I];
      Seen.Find(F.Identity, Obj);
      F.Same := Integer(Obj);
      F.SameNew := F.Same;
      if Known.Find(F.Identity, Obj) then
      begin
        Dec(F.SameNew, TBaselineEntry(Obj).Count);
        if F.SameNew < 0 then F.SameNew := 0;
      end;
    end;
    if (Baseline = nil) or not SameBuild then Exit;
    for I := 0 to Baseline.Count - 1 do
    begin
      E := Baseline[I];
      Known.Find(E.Identity, Obj);
      if (Obj <> E) or not KeyRuns(E.Key) or not WasInspected(E.Rel) then Continue;
      Seen.Find(E.Identity, Obj);
      for N := Integer(Obj) + 1 to E.Count do
      begin
        F := TFinding.Create;
        F.Rel := E.Rel;
        if ExtractFileDrive(E.Rel) <> '' then F.FileName := E.Rel else F.FileName := ExpandFileName(FDir + E.Rel);
        F.Key := E.Key;
        F.Routine := E.Routine;
        F.Name := E.Name;
        F.Code := E.Code;
        F.State := fsFixed;
        FFindings.Add(F);
      end;
    end;
  finally
    Seen.Free;
    Known.Free;
  end;
end;

procedure TProjectInspection.Accept(Baseline: TInspectBaseline);
var
  I: Integer;
  E: TBaselineEntry;
  F: TFinding;
  Map: TTextMap;
  Obj: TObject;
begin
  Map := TTextMap.Create(1024);
  try
    for I := Baseline.Count - 1 downto 0 do
    begin
      E := Baseline[I];
      { what this run could not look for stays, what the rules leave out goes }
      if Baseline.Rules.IsOn(E.Key) and (not KeyRuns(E.Key) or not WasInspected(E.Rel)) and Map.Add(E.Identity, E) then
        Continue;
      E.Free;
      Baseline.FEntries.Delete(I);
    end;
    for I := 0 to Count - 1 do
    begin
      F := Findings[I];
      if F.State = fsFixed then Continue;
      if Map.Find(F.Identity, Obj) then Inc(TBaselineEntry(Obj).Count)
      else
      begin
        Baseline.Put(F.Rel, F.Key, F.Routine, F.Name, F.Code, 1);
        Map.Add(F.Identity, Baseline[Baseline.Count - 1]);
      end;
    end;
  finally
    Map.Free;
  end;
end;

procedure TProjectInspection.AcceptOnly(Baseline: TInspectBaseline; List: TList);
var
  I: Integer;
  F: TFinding;
  E: TBaselineEntry;
  Map: TTextMap;
  Obj: TObject;
begin
  Map := TTextMap.Create(1024);
  try
    for I := 0 to Baseline.Count - 1 do Map.Add(Baseline[I].Identity, Baseline[I]);
    for I := 0 to List.Count - 1 do
    begin
      F := TFinding(List[I]);
      if F.State = fsKnown then Continue;
      if not Map.Find(F.Identity, Obj) then
      begin
        if F.State <> fsNew then Continue;
        Baseline.Put(F.Rel, F.Key, F.Routine, F.Name, F.Code, 0);
        Obj := Baseline[Baseline.Count - 1];
        Map.Add(F.Identity, Obj);
      end;
      if F.State = fsNew then Inc(TBaselineEntry(Obj).Count) else Dec(TBaselineEntry(Obj).Count);
    end;
    for I := Baseline.Count - 1 downto 0 do
    begin
      E := Baseline[I];
      if E.Count > 0 then Continue;
      Baseline.FEntries.Delete(I);
      E.Free;
    end;
  finally
    Map.Free;
  end;
end;

function FindingsCsv(Run: TProjectInspection; WithHeader: Boolean): string;
var
  L: TStringList;
  I: Integer;
  F: TFinding;
  S: string;
begin
  L := TStringList.Create;
  try
    if WithHeader then L.Add('State,File,Line,Inspection,Routine,Message');
    for I := 0 to Run.Count - 1 do
    begin
      F := Run[I];
      if F.Error.Line > 0 then S := IntToStr(F.Error.Line) else S := '';
      L.Add(StateNames[F.State] + ',' + CsvField(F.Rel) + ',' + S + ',' + CsvField(InspectionCaption(F.Key)) + ',' +
        CsvField(F.Routine) + ',' + CsvField(F.Error.Msg));
    end;
    Result := L.Text;
  finally
    L.Free;
  end;
end;

end.
