{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdProfile;

{ D6 Studio's profiler - a profile: what the samples of a run met.

  The samples are kept as call stacks, each once with the number of samples that met it
  (AddStack): a stack is a list of places from the innermost frame out, a place a routine's source
  line (AddPlace), a routine a name in a module with its first line (AddRoutine). Everything else is
  worked out from them:
  - each routine's samples: Self - it was running -, Total - it was on the stack, once a sample
    however often it called itself (Compute);
  - each place's samples, the lines of a source file (FileLines: the editor's heat);
  - the call tree from the outermost routines in (CallTree; the flame graph draws it) and the callers'
    tree from the routines that ran out (CallerTree).
  A sample is a round of the sampler that found a thread running: Interval is the milliseconds
  between rounds, so Samples * Interval is about the processor time.

  Saved as UTF-8 text (SaveToFile, LoadFromFile): a header of Key=Value lines, then the sections
  [Threads], [Routines], [Places] and [Stacks], one item a line, tab-separated. }

interface

uses
  Windows, SysUtils, Classes, SdHash;

const
  ProfileFileExt = '.d7prof';
  ProfileHeatLevels = 4;

type
  TProfRoutine = record
    Name: string;              // 'Unit.TClass.Method'; '(module)' when no routine is known
    Module: string;
    FileName: string;          // its source, '' none
    Line: Integer;             // its first line, 0 none
    Self, Total: Integer;      // samples (Compute)
  end;
  PProfRoutine = ^TProfRoutine;

  TProfPlace = record
    Routine: Integer;
    FileName: string;          // '' none
    Line: Integer;             // 0 none
    Self, Total: Integer;      // samples (Compute)
  end;
  PProfPlace = ^TProfPlace;

  TProfStack = record
    Count: Integer;
    Thread: Integer;
    Places: array of Integer;  // the innermost first
  end;
  PProfStack = ^TProfStack;

  { a line of a source file and its samples }
  TProfLine = record
    Line: Integer;
    Self, Total: Integer;
  end;
  TProfLineArray = array of TProfLine;

  { a node of a call tree: a routine and its samples on the path from the root to it - in the call
    tree its callers above, in the callers' tree the routines it called. Tag is the views' (a row
    opened) }
  TProfNode = class
  private
    FChildren: TList;
    FParent: TProfNode;
    function GetChild(I: Integer): TProfNode;
  public
    Routine: Integer;          // -1: the root
    Self, Total: Integer;
    Tag: Integer;
    destructor Destroy; override;
    function Count: Integer;
    { the child of the routine R, made when there is none }
    function ChildOf(R: Integer): TProfNode;
    { a new child of the routine R }
    function AddChild(R: Integer): TProfNode;
    { the children by Total (or Self), the most first - and theirs below }
    procedure SortBy(BySelf: Boolean);
    { the children in the order of Compare (of two nodes) - and theirs below }
    procedure Sort(Compare: TListSortCompare);
    property Child[I: Integer]: TProfNode read GetChild;
    property Parent: TProfNode read FParent;
  end;

  TSdProfile = class
  private
    FRoutines: array of TProfRoutine;
    FRoutineCount: Integer;
    FPlaces: array of TProfPlace;
    FPlaceCount: Integer;
    FStacks: array of TProfStack;
    FStackCount: Integer;
    FThreads: array of Cardinal;
    FRoutineIndex, FPlaceIndex, FStackIndex: TInterner;   // their keys -> their numbers
    FSamples: Integer;
    FComputed: Boolean;
    procedure NewIndexes;
    function GetRoutine(I: Integer): PProfRoutine;
    function GetPlace(I: Integer): PProfPlace;
    function GetStack(I: Integer): PProfStack;
    function GetThread(I: Integer): Cardinal;
  public
    Project: string;           // the project file
    ExeName: string;
    Started: TDateTime;
    Duration: Double;          // seconds sampled
    Interval: Double;          // milliseconds between the sampler's rounds
    Rounds: Integer;
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure Assign(Src: TSdProfile);
    { the routine Name of Module (found or added; FileName and Line only when added) }
    function AddRoutine(const Name, Module, FileName: string; Line: Integer): Integer;
    function AddPlace(Routine: Integer; const FileName: string; Line: Integer): Integer;
    function AddThread(Id: Cardinal): Integer;
    { Count samples of the stack Places (the innermost first) on thread Thread }
    procedure AddStack(Thread: Integer; const Places: array of Integer; Count: Integer);
    function FindRoutine(const Name, Module: string): Integer;
    { the routines' and places' Self and Total (after stacks were added; the views call it) }
    procedure Compute;
    { the lines of FileName (any case) that the samples met, by line }
    function FileLines(const FileName: string): TProfLineArray;
    { the call tree: the root (all samples), the outermost routines below it, each routine's callees
      below it - Self where it ran itself. The caller frees it }
    function CallTree: TProfNode;
    { the callers' tree: the routines that ran (their Self as Total) below the root, then each one's
      callers. The caller frees it }
    function CallerTree: TProfNode;
    { the routines with samples below the root, each with its Self and Total, the most Self first.
      The caller frees it }
    function RoutineTree: TProfNode;
    { the milliseconds that N samples stand for }
    function MsOf(N: Integer): Double;
    { N's share of the samples, in percent }
    function Percent(N: Integer): Double;
    { N samples as the profiler shows them: '12.3 % (450 ms)' }
    function ShareText(N: Integer): string;
    { a line's samples as its note in the code editor: '12.3 %' - ', self 4.1 %' when it ran itself, but less }
    function LineText(const L: TProfLine): string;
    procedure SaveToFile(const FileName: string);
    { False when the file is no profile }
    function LoadFromFile(const FileName: string): Boolean;
    function RoutineCount: Integer;
    function PlaceCount: Integer;
    function StackCount: Integer;
    function ThreadCount: Integer;
    property Routines[I: Integer]: PProfRoutine read GetRoutine;
    property Places[I: Integer]: PProfPlace read GetPlace;
    property Stacks[I: Integer]: PProfStack read GetStack;
    property Threads[I: Integer]: Cardinal read GetThread;
    property Samples: Integer read FSamples;
  end;

{ the heat of a share of the samples (percent) in the code editor: 1 (under 1 %) .. ProfileHeatLevels (15 % and
  more) }
function ProfileHeatLevel(Percent: Double): Integer;

{ a routine's key: its name and module, any case }
function RoutineKey(const Name, Module: string): string;
{ the folder of the saved profiles of the project ProjectFile in Root (D6 Studio's data folder's
  Profiles): '<project name>~<hash of its full name>\' (DataFolderName) }
function ProfileFolder(const Root, ProjectFile: string): string;
{ the name of a new profile's file of the project: '<yyyymmdd-hhnnss>.d7prof' in ProfileFolder (Ext: another kind's,
  a heap snapshot's) }
function NewProfileFile(const Root, ProjectFile: string; When: TDateTime; const Ext: string = ProfileFileExt): string;

implementation

uses
  SdFileNames;

const
  FileHeader = 'D6 Studio Profile 1';

{ TProfNode }

destructor TProfNode.Destroy;
var
  I: Integer;
begin
  if FChildren <> nil then
  begin
    for I := 0 to FChildren.Count - 1 do TObject(FChildren[I]).Free;
    FChildren.Free;
  end;
  inherited Destroy;
end;

function TProfNode.Count: Integer;
begin
  if FChildren = nil then Result := 0 else Result := FChildren.Count;
end;

function TProfNode.GetChild(I: Integer): TProfNode;
begin
  Result := TProfNode(FChildren[I]);
end;

function TProfNode.ChildOf(R: Integer): TProfNode;
var
  I: Integer;
begin
  if FChildren <> nil then
    for I := 0 to FChildren.Count - 1 do
    begin
      Result := TProfNode(FChildren[I]);
      if Result.Routine = R then Exit;
    end;
  Result := AddChild(R);
end;

function TProfNode.AddChild(R: Integer): TProfNode;
begin
  if FChildren = nil then FChildren := TList.Create;
  Result := TProfNode.Create;
  Result.Routine := R;
  Result.FParent := Self;
  FChildren.Add(Result);
end;

var
  SortSelf: Boolean;

function CompareNodes(A, B: Pointer): Integer;
var
  X, Y: Integer;
begin
  if SortSelf then
  begin
    X := TProfNode(A).Self;
    Y := TProfNode(B).Self;
  end
  else
  begin
    X := TProfNode(A).Total;
    Y := TProfNode(B).Total;
  end;
  if X > Y then Result := -1
  else if X < Y then Result := 1
  else Result := TProfNode(A).Routine - TProfNode(B).Routine;
end;

procedure TProfNode.SortBy(BySelf: Boolean);
begin
  SortSelf := BySelf;
  Sort(CompareNodes);
end;

procedure TProfNode.Sort(Compare: TListSortCompare);
var
  I: Integer;
begin
  if FChildren = nil then Exit;
  FChildren.Sort(Compare);
  for I := 0 to FChildren.Count - 1 do Child[I].Sort(Compare);
end;

{ helpers }

function RoutineKey(const Name, Module: string): string;
begin
  Result := AnsiUpperCase(Name) + #9 + AnsiUpperCase(Module);
end;

function ProfileFolder(const Root, ProjectFile: string): string;
begin
  Result := IncludeTrailingPathDelimiter(Root) + DataFolderName(ProjectFile) + '\';
end;

function NewProfileFile(const Root, ProjectFile: string; When: TDateTime; const Ext: string): string;
var
  Base: string;
  N: Integer;
begin
  Base := ProfileFolder(Root, ProjectFile) + FormatDateTime('yyyymmdd-hhnnss', When);
  Result := Base + Ext;
  N := 2;
  while FileExistsU(Result) do
  begin
    Result := Base + '-' + IntToStr(N) + Ext;
    Inc(N);
  end;
end;

{ TSdProfile }

constructor TSdProfile.Create;
begin
  inherited Create;
  NewIndexes;
end;

procedure TSdProfile.NewIndexes;
begin
  FRoutineIndex.Free;
  FPlaceIndex.Free;
  FStackIndex.Free;
  FRoutineIndex := TInterner.Create(64);
  FPlaceIndex := TInterner.Create(256);
  FStackIndex := TInterner.Create(1024);
end;

destructor TSdProfile.Destroy;
begin
  FRoutineIndex.Free;
  FPlaceIndex.Free;
  FStackIndex.Free;
  inherited Destroy;
end;

procedure TSdProfile.Clear;
begin
  FRoutines := nil;
  FRoutineCount := 0;
  FPlaces := nil;
  FPlaceCount := 0;
  FStacks := nil;
  FStackCount := 0;
  FThreads := nil;
  NewIndexes;
  FSamples := 0;
  FComputed := False;
  Project := '';
  ExeName := '';
  Started := 0;
  Duration := 0;
  Interval := 0;
  Rounds := 0;
end;

procedure TSdProfile.Assign(Src: TSdProfile);
var
  I, T: Integer;
  P: array of Integer;
  R: PProfRoutine;
  Pl: PProfPlace;
  S: PProfStack;
begin
  Clear;
  for I := 0 to Src.RoutineCount - 1 do
  begin
    R := Src.Routines[I];
    AddRoutine(R^.Name, R^.Module, R^.FileName, R^.Line);
  end;
  for I := 0 to Src.PlaceCount - 1 do
  begin
    Pl := Src.Places[I];
    AddPlace(Pl^.Routine, Pl^.FileName, Pl^.Line);
  end;
  for I := 0 to Src.ThreadCount - 1 do AddThread(Src.Threads[I]);
  for I := 0 to Src.StackCount - 1 do
  begin
    S := Src.Stacks[I];
    SetLength(P, Length(S^.Places));
    for T := 0 to High(P) do P[T] := S^.Places[T];
    AddStack(S^.Thread, P, S^.Count);
  end;
  Project := Src.Project;
  ExeName := Src.ExeName;
  Started := Src.Started;
  Duration := Src.Duration;
  Interval := Src.Interval;
  Rounds := Src.Rounds;
end;

function TSdProfile.AddRoutine(const Name, Module, FileName: string; Line: Integer): Integer;
var
  Key: string;
begin
  Key := RoutineKey(Name, Module);
  Result := FRoutineIndex.Id(Key);
  if Result < FRoutineCount then Exit;
  if FRoutineCount >= Length(FRoutines) then SetLength(FRoutines, FRoutineCount * 2 + 64);
  FRoutines[Result].Name := Name;
  FRoutines[Result].Module := Module;
  FRoutines[Result].FileName := FileName;
  FRoutines[Result].Line := Line;
  FRoutines[Result].Self := 0;
  FRoutines[Result].Total := 0;
  Inc(FRoutineCount);
  FComputed := False;
end;

function TSdProfile.AddPlace(Routine: Integer; const FileName: string; Line: Integer): Integer;
var
  Key: string;
begin
  Key := IntToStr(Routine) + #9 + AnsiUpperCase(FileName) + #9 + IntToStr(Line);
  Result := FPlaceIndex.Id(Key);
  if Result < FPlaceCount then Exit;
  if FPlaceCount >= Length(FPlaces) then SetLength(FPlaces, FPlaceCount * 2 + 64);
  FPlaces[Result].Routine := Routine;
  FPlaces[Result].FileName := FileName;
  FPlaces[Result].Line := Line;
  FPlaces[Result].Self := 0;
  FPlaces[Result].Total := 0;
  Inc(FPlaceCount);
  FComputed := False;
end;

function TSdProfile.AddThread(Id: Cardinal): Integer;
begin
  for Result := 0 to High(FThreads) do
    if FThreads[Result] = Id then Exit;
  Result := Length(FThreads);
  SetLength(FThreads, Result + 1);
  FThreads[Result] := Id;
end;

procedure TSdProfile.AddStack(Thread: Integer; const Places: array of Integer; Count: Integer);
var
  Key: string;
  I, K: Integer;
begin
  if Count <= 0 then Exit;
  SetLength(Key, 4 * (Length(Places) + 1));
  Move(Thread, Key[1], 4);
  for I := 0 to High(Places) do Move(Places[I], Key[5 + 4 * I], 4);
  K := FStackIndex.Id(Key);
  if K = FStackCount then
  begin
    if FStackCount >= Length(FStacks) then SetLength(FStacks, FStackCount * 2 + 256);
    FStacks[K].Count := 0;
    FStacks[K].Thread := Thread;
    SetLength(FStacks[K].Places, Length(Places));
    for I := 0 to High(Places) do FStacks[K].Places[I] := Places[I];
    Inc(FStackCount);
  end;
  Inc(FStacks[K].Count, Count);
  Inc(FSamples, Count);
  FComputed := False;
end;

function TSdProfile.FindRoutine(const Name, Module: string): Integer;
begin
  Result := FRoutineIndex.Find(RoutineKey(Name, Module));
end;

procedure TSdProfile.Compute;
var
  I, K, R, P: Integer;
  SeenR, SeenP: array of Integer;     // the stack that counted a routine or place last
  S: PProfStack;
begin
  if FComputed then Exit;
  for I := 0 to FRoutineCount - 1 do
  begin
    FRoutines[I].Self := 0;
    FRoutines[I].Total := 0;
  end;
  for I := 0 to FPlaceCount - 1 do
  begin
    FPlaces[I].Self := 0;
    FPlaces[I].Total := 0;
  end;
  SetLength(SeenR, FRoutineCount);
  SetLength(SeenP, FPlaceCount);
  for I := 0 to FRoutineCount - 1 do SeenR[I] := -1;
  for I := 0 to FPlaceCount - 1 do SeenP[I] := -1;
  for I := 0 to FStackCount - 1 do
  begin
    S := @FStacks[I];
    if Length(S^.Places) = 0 then Continue;
    P := S^.Places[0];
    Inc(FPlaces[P].Self, S^.Count);
    Inc(FRoutines[FPlaces[P].Routine].Self, S^.Count);
    for K := 0 to High(S^.Places) do
    begin
      P := S^.Places[K];
      if SeenP[P] <> I then
      begin
        SeenP[P] := I;
        Inc(FPlaces[P].Total, S^.Count);
      end;
      R := FPlaces[P].Routine;
      if SeenR[R] <> I then
      begin
        SeenR[R] := I;
        Inc(FRoutines[R].Total, S^.Count);
      end;
    end;
  end;
  FComputed := True;
end;

function TSdProfile.FileLines(const FileName: string): TProfLineArray;
var
  I, K, N: Integer;
  Found: Boolean;
begin
  Compute;
  Result := nil;
  N := 0;
  for I := 0 to FPlaceCount - 1 do
    if (FPlaces[I].Line > 0) and (FPlaces[I].Total > 0) and SameText(FPlaces[I].FileName, FileName) then
    begin
      { two routines' places on one line (a nested routine's, an inline's): one line }
      Found := False;
      for K := 0 to N - 1 do
        if Result[K].Line = FPlaces[I].Line then
        begin
          Inc(Result[K].Self, FPlaces[I].Self);
          Inc(Result[K].Total, FPlaces[I].Total);
          Found := True;
          Break;
        end;
      if Found then Continue;
      if N >= Length(Result) then SetLength(Result, N * 2 + 16);
      Result[N].Line := FPlaces[I].Line;
      Result[N].Self := FPlaces[I].Self;
      Result[N].Total := FPlaces[I].Total;
      Inc(N);
    end;
  SetLength(Result, N);
end;

function TSdProfile.CallTree: TProfNode;
var
  I, K: Integer;
  S: PProfStack;
  N: TProfNode;
begin
  Result := TProfNode.Create;
  Result.Routine := -1;
  for I := 0 to FStackCount - 1 do
  begin
    S := @FStacks[I];
    Inc(Result.Total, S^.Count);
    N := Result;
    for K := High(S^.Places) downto 0 do
    begin
      N := N.ChildOf(FPlaces[S^.Places[K]].Routine);
      Inc(N.Total, S^.Count);
    end;
    if N <> Result then Inc(N.Self, S^.Count);
  end;
  Result.SortBy(False);
end;

function TSdProfile.CallerTree: TProfNode;
var
  I, K: Integer;
  S: PProfStack;
  N: TProfNode;
begin
  Result := TProfNode.Create;
  Result.Routine := -1;
  for I := 0 to FStackCount - 1 do
  begin
    S := @FStacks[I];
    Inc(Result.Total, S^.Count);
    N := Result;
    for K := 0 to High(S^.Places) do
    begin
      N := N.ChildOf(FPlaces[S^.Places[K]].Routine);
      Inc(N.Total, S^.Count);
      if K = 0 then Inc(N.Self, S^.Count);
    end;
  end;
  Result.SortBy(False);
end;

function TSdProfile.RoutineTree: TProfNode;
var
  I: Integer;
  N: TProfNode;
begin
  Compute;
  Result := TProfNode.Create;
  Result.Routine := -1;
  Result.Total := FSamples;
  for I := 0 to FRoutineCount - 1 do
    if FRoutines[I].Total > 0 then
    begin
      N := Result.AddChild(I);
      N.Self := FRoutines[I].Self;
      N.Total := FRoutines[I].Total;
    end;
  Result.SortBy(True);
end;

function TSdProfile.MsOf(N: Integer): Double;
begin
  Result := N * Interval;
end;

function TSdProfile.Percent(N: Integer): Double;
begin
  if FSamples = 0 then Result := 0 else Result := 100.0 * N / FSamples;
end;

function TSdProfile.ShareText(N: Integer): string;
begin
  Result := Format('%.1f %% (%.0f ms)', [Percent(N), MsOf(N)]);
end;

function TSdProfile.LineText(const L: TProfLine): string;
begin
  Result := Format('%.1f %%', [Percent(L.Total)]);
  if (L.Self > 0) and (L.Self < L.Total) then Result := Result + Format(', self %.1f %%', [Percent(L.Self)]);
end;

function ProfileHeatLevel(Percent: Double): Integer;
begin
  if Percent < 1 then Result := 1
  else if Percent < 5 then Result := 2
  else if Percent < 15 then Result := 3
  else Result := ProfileHeatLevels;
end;

function TSdProfile.RoutineCount: Integer;
begin
  Result := FRoutineCount;
end;

function TSdProfile.PlaceCount: Integer;
begin
  Result := FPlaceCount;
end;

function TSdProfile.StackCount: Integer;
begin
  Result := FStackCount;
end;

function TSdProfile.ThreadCount: Integer;
begin
  Result := Length(FThreads);
end;

function TSdProfile.GetRoutine(I: Integer): PProfRoutine;
begin
  Result := @FRoutines[I];
end;

function TSdProfile.GetPlace(I: Integer): PProfPlace;
begin
  Result := @FPlaces[I];
end;

function TSdProfile.GetStack(I: Integer): PProfStack;
begin
  Result := @FStacks[I];
end;

function TSdProfile.GetThread(I: Integer): Cardinal;
begin
  Result := FThreads[I];
end;

{ saving }

{ D6 has no TFormatSettings: the global DecimalSeparator is '.' for the call }
function PointFloatToStrF(const Value: Extended; const Precision, Digits: Integer): string;
var
  Old: Char;
begin
  Old := DecimalSeparator;
  DecimalSeparator := '.';
  try
    Result := FloatToStrF(Value, ffFixed, Precision, Digits);
  finally
    DecimalSeparator := Old;
  end;
end;

function PointStrToFloatDef(const S: string; const Def: Extended): Extended;
var
  Old: Char;
begin
  Old := DecimalSeparator;
  DecimalSeparator := '.';
  try
    Result := StrToFloatDef(S, Def);
  finally
    DecimalSeparator := Old;
  end;
end;

{ a value of the file: no tab, no line end }
function Clean(const S: string): string;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if Result[I] in [#9, #10, #13] then Result[I] := ' ';
end;

procedure TSdProfile.SaveToFile(const FileName: string);
var
  L: TStringList;
  I, K: Integer;
  S: string;
begin
  L := TStringList.Create;
  try
    L.Add(FileHeader);
    L.Add('Project=' + Clean(Project));
    L.Add('Exe=' + Clean(ExeName));
    L.Add('Started=' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Started));
    L.Add('Duration=' + PointFloatToStrF(Duration, 15, 3));
    L.Add('Interval=' + PointFloatToStrF(Interval, 15, 4));
    L.Add('Rounds=' + IntToStr(Rounds));
    L.Add('[Threads]');
    for I := 0 to High(FThreads) do L.Add(IntToStr(FThreads[I]));
    L.Add('[Routines]');
    for I := 0 to FRoutineCount - 1 do
      with FRoutines[I] do
        L.Add(Clean(Name) + #9 + Clean(Module) + #9 + Clean(FileName) + #9 + IntToStr(Line));
    L.Add('[Places]');
    for I := 0 to FPlaceCount - 1 do
      with FPlaces[I] do L.Add(IntToStr(Routine) + #9 + Clean(FileName) + #9 + IntToStr(Line));
    L.Add('[Stacks]');
    for I := 0 to FStackCount - 1 do
    begin
      S := IntToStr(FStacks[I].Count) + #9 + IntToStr(FStacks[I].Thread) + #9;
      for K := 0 to High(FStacks[I].Places) do
      begin
        if K > 0 then S := S + ' ';
        S := S + IntToStr(FStacks[I].Places[K]);
      end;
      L.Add(S);
    end;
    ForceDirectoriesU(ExtractFilePath(FileName));
    WriteFileU(FileName, L.Text);
  finally
    L.Free;
  end;
end;

function TSdProfile.LoadFromFile(const FileName: string): Boolean;
var
  L, F: TStringList;
  I, K, Section, T, R: Integer;
  S, Name, Value: string;
  P: array of Integer;

  function Field(I: Integer): string;
  begin
    if I < F.Count then Result := F[I] else Result := '';
  end;

  procedure Split(const S: string);
  var
    A, B: Integer;
  begin
    F.Clear;
    A := 1;
    for B := 1 to Length(S) + 1 do
      if (B > Length(S)) or (S[B] = #9) then
      begin
        F.Add(Copy(S, A, B - A));
        A := B + 1;
      end;
  end;

begin
  Result := False;
  Clear;
  L := TStringList.Create;
  F := TStringList.Create;
  try
    try
      L.Text := ReadFileU(FileName);
    except
      Exit;
    end;
    if (L.Count = 0) or (L[0] <> FileHeader) then Exit;
    Section := 0;
    for I := 1 to L.Count - 1 do
    begin
      S := L[I];
      if S = '' then Continue;
      if S = '[Threads]' then Section := 1
      else if S = '[Routines]' then Section := 2
      else if S = '[Places]' then Section := 3
      else if S = '[Stacks]' then Section := 4
      else
        case Section of
          0:
            begin
              K := Pos('=', S);
              if K = 0 then Continue;
              Name := Copy(S, 1, K - 1);
              Value := Copy(S, K + 1, MaxInt);
              if Name = 'Project' then Project := Value
              else if Name = 'Exe' then ExeName := Value
              else if Name = 'Started' then
                try
                  Started := EncodeDate(StrToIntDef(Copy(Value, 1, 4), 2000), StrToIntDef(Copy(Value, 6, 2), 1),
                    StrToIntDef(Copy(Value, 9, 2), 1)) + EncodeTime(StrToIntDef(Copy(Value, 12, 2), 0),
                    StrToIntDef(Copy(Value, 15, 2), 0), StrToIntDef(Copy(Value, 18, 2), 0), 0);
                except
                  Started := 0;
                end
              else if Name = 'Duration' then Duration := PointStrToFloatDef(Value, 0)
              else if Name = 'Interval' then Interval := PointStrToFloatDef(Value, 0)
              else if Name = 'Rounds' then Rounds := StrToIntDef(Value, 0);
            end;
          1: AddThread(Cardinal(StrToInt64Def(S, 0)));
          2:
            begin
              Split(S);
              AddRoutine(Field(0), Field(1), Field(2), StrToIntDef(Field(3), 0));
            end;
          3:
            begin
              Split(S);
              R := StrToIntDef(Field(0), -1);
              if (R < 0) or (R >= FRoutineCount) then Exit;
              AddPlace(R, Field(1), StrToIntDef(Field(2), 0));
            end;
          4:
            begin
              Split(S);
              T := StrToIntDef(Field(1), 0);
              Value := Field(2);
              SetLength(P, 0);
              K := 1;
              while K <= Length(Value) do
              begin
                R := K;
                while (K <= Length(Value)) and (Value[K] <> ' ') do Inc(K);
                SetLength(P, Length(P) + 1);
                P[High(P)] := StrToIntDef(Copy(Value, R, K - R), -1);
                if (P[High(P)] < 0) or (P[High(P)] >= FPlaceCount) then Exit;
                Inc(K);
              end;
              if (T < 0) or (T > High(FThreads)) then Exit;
              AddStack(T, P, StrToIntDef(Field(0), 0));
            end;
        end;
    end;
    Result := True;
  finally
    F.Free;
    L.Free;
    if not Result then Clear;
  end;
end;

end.
