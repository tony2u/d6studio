{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit SdDupWatch;

{ D6 Studio - the copies of the routines being edited, for Code Lens (SdCodeLens): which routines of the project have
  statements in common with a routine, and whether one of them was changed without the others since the project was
  opened. The project's files are cut (SdDuplicates) in small steps, again only when their text changed.
  Two routines that were once seen as copies stay a pair: each time they are alike their code is noted; when they are
  not any more, the noted code tells which of them was changed. }

{$Q-,R-,B-,H+}

interface

uses
  Windows, SysUtils, Classes, SdCodeInsight, SdDuplicates;

type
  { a copy of a routine as it is now }
  TDupCopy = class
  public
    FileName, Routine: string;
    Line: Integer;
    Differs: Boolean;                // changed without the other one, or the other one without it
  end;

  TDupWatch = class
  private
    FCI: TCodeInsight;
    FFinder: TDupFinder;
    FPairs: TStringList;             // 'FILE|ROUTINE' sorted; Objects: its copies (TStringList) ...
    FNext: Integer;                  // the next file Step looks at
    FNew: TStringList;               // the files cut since the last Index
    FReady: Boolean;
    function PairsOf(const Key: string): TStringList;
    procedure NotePair(F, G: TDupFile; R, S: Integer);
    procedure NotePairs;
    function FindRoutine(const FileName: string; Ofs: Integer; out F: TDupFile): Integer;
  public
    OnStamp: TCIStampFunc;
    constructor Create(CI: TCodeInsight);
    destructor Destroy; override;
    procedure Clear;
    { Files' texts cut as far as Budget ms allow, going on from the step before. True: all of them are; the next step
      begins again }
    function Step(Files: TStrings; Budget: Cardinal): Boolean;
    { the copies of the routine whose heading holds offset Ofs of FileName's text, into List (TDupCopy, the caller frees
      them); Changed: it was changed and copies of it were not }
    procedure CopiesOf(const FileName: string; Ofs: Integer; List: TList; out Changed: Boolean);
    { ... what Code Lens says of them: '2 copies', '2 copies, 1 changed', 'changed, 2 copies are not'; '' none }
    function NoteOf(const FileName: string; Ofs: Integer): string;
  end;

implementation

uses
  SdRefactor, SdHash;

type
  { a copy of a routine as it was noted last: the code of both }
  TNotedCopy = class
  public
    Mine, Other: string;             // TDupRoutine.ValueKey
  end;

constructor TDupWatch.Create(CI: TCodeInsight);
begin
  inherited Create;
  FCI := CI;
  FFinder := TDupFinder.Create;
  FNew := TStringList.Create;
  FPairs := TStringList.Create;
  FPairs.Sorted := True;
end;

destructor TDupWatch.Destroy;
begin
  Clear;
  FPairs.Free;
  FNew.Free;
  FFinder.Free;
  inherited Destroy;
end;

procedure TDupWatch.Clear;
var
  I, J: Integer;
begin
  for I := 0 to FPairs.Count - 1 do
  begin
    for J := 0 to TStringList(FPairs.Objects[I]).Count - 1 do TStringList(FPairs.Objects[I]).Objects[J].Free;
    FPairs.Objects[I].Free;
  end;
  FPairs.Clear;
  FFinder.Clear;
  FNew.Clear;
  FNext := 0;
  FReady := False;
end;

function KeyOf(F: TDupFile; R: Integer): string;
begin
  Result := UpperCase(F.FileName + '|' + F.Routines[R].Name);
end;

function TDupWatch.PairsOf(const Key: string): TStringList;
var
  I: Integer;
begin
  if FPairs.Find(Key, I) then Result := TStringList(FPairs.Objects[I]) else Result := nil;
end;

{ routine R of F and S of G are alike now: noted for both, but for a pair that was the same in every value and is not
  any more }
procedure TDupWatch.NotePair(F, G: TDupFile; R, S: Integer);

  procedure Note(const Mine, Other, MyCode, OtherCode: string);
  var
    L: TStringList;
    N: TNotedCopy;
    I: Integer;
  begin
    L := PairsOf(Mine);
    if L = nil then
    begin
      L := TStringList.Create;
      L.Sorted := True;
      FPairs.AddObject(Mine, L);
    end;
    if L.Find(Other, I) then
    begin
      N := TNotedCopy(L.Objects[I]);
      if (N.Mine = N.Other) and (MyCode <> OtherCode) then Exit;
    end
    else
    begin
      N := TNotedCopy.Create;
      L.AddObject(Other, N);
    end;
    N.Mine := MyCode;
    N.Other := OtherCode;
  end;

begin
  Note(KeyOf(F, R), KeyOf(G, S), F.Routines[R].ValueKey, G.Routines[S].ValueKey);
  Note(KeyOf(G, S), KeyOf(F, R), G.Routines[S].ValueKey, F.Routines[R].ValueKey);
end;

{ the copies the routines of the files cut last have now }
procedure TDupWatch.NotePairs;
var
  I, J, R, S: Integer;
  F, G: TDupFile;
  L: TList;
begin
  L := TList.Create;
  try
    for I := 0 to FNew.Count - 1 do
    begin
      F := FFinder.FileOf(FNew[I]);
      if F = nil then Continue;
      for R := 0 to F.RoutineCount - 1 do
      begin
        FFinder.CopiesOf(F, R, L);
        for J := 0 to L.Count - 1 do
        begin
          S := FFinder.RoutineAt(Integer(L[J]), G);
          NotePair(F, G, R, S);
        end;
      end;
    end;
  finally
    L.Free;
  end;
end;

function TDupWatch.Step(Files: TStrings; Budget: Cardinal): Boolean;
var
  T0: Cardinal;
  St, Text: string;
  Done: Integer;
  Keep: TStringList;
begin
  Result := False;
  T0 := GetTickCount;
  Done := 0;
  while FNext < Files.Count do
  begin
    if (Done > 0) and (GetTickCount - T0 >= Budget) then Exit;
    if Assigned(OnStamp) then St := OnStamp(Files[FNext]) else St := '';
    Inc(FNext);                      // on, also when the file raises
    if FFinder.Has(Files[FNext - 1], St) then Continue;
    Inc(Done);
    if not FCI.ReadText(Files[FNext - 1], Text) then Continue;
    FFinder.Cut(Files[FNext - 1], ExtractFileName(Files[FNext - 1]), Text, St, FCI.Defines);
    if FNew.IndexOf(Files[FNext - 1]) < 0 then FNew.Add(Files[FNext - 1]);
  end;
  FNext := 0;
  Result := True;
  if (FFinder.FileCount > Files.Count) or (FNew.Count > 0) or not FReady then
  begin
    if FFinder.FileCount > Files.Count then
    begin
      Keep := TStringList.Create;
      try
        Keep.Assign(Files);
        Keep.Sorted := True;
        FFinder.KeepOnly(Keep);
      finally
        Keep.Free;
      end;
    end;
    FFinder.Index(DupLeastSize);
    FReady := True;
    NotePairs;
    FNew.Clear;
  end;
end;

{ the routine whose heading - to its body - holds Ofs: the last one that begins before it }
function TDupWatch.FindRoutine(const FileName: string; Ofs: Integer; out F: TDupFile): Integer;
var
  I: Integer;
begin
  Result := -1;
  if not FReady then Exit;
  F := FFinder.FileOf(FileName);
  if F = nil then Exit;
  for I := 0 to F.RoutineCount - 1 do
    if (F.Routines[I].Start <= Ofs) and (Ofs < F.Routines[I].Body) and
      ((Result < 0) or (F.Routines[I].Start > F.Routines[Result].Start)) then Result := I;
end;

procedure TDupWatch.CopiesOf(const FileName: string; Ofs: Integer; List: TList; out Changed: Boolean);
var
  F, G: TDupFile;
  R, S, I, P: Integer;
  Now: TList;
  Seen, L: TStringList;
  N: TNotedCopy;

  function AddCopy(G: TDupFile; S: Integer): TDupCopy;
  begin
    Result := TDupCopy.Create;
    Result.FileName := G.FileName;
    Result.Routine := G.Routines[S].Name;
    Result.Line := G.Routines[S].Line;
    List.Add(Result);
  end;

  { the routine Name (upper case) of G; -1: it is gone }
  function RoutineNamed(G: TDupFile; const Name: string): Integer;
  var
    K: Integer;
  begin
    Result := -1;
    if G <> nil then
      for K := 0 to G.RoutineCount - 1 do
        if SameText(G.Routines[K].Name, Name) then
        begin
          Result := K;
          Exit;
        end;
  end;

begin
  Changed := False;
  R := FindRoutine(FileName, Ofs, F);
  if R < 0 then Exit;
  Now := TList.Create;
  Seen := TStringList.Create;
  try
    FFinder.CopiesOf(F, R, Now);
    L := PairsOf(KeyOf(F, R));
    for I := 0 to Now.Count - 1 do
    begin
      S := FFinder.RoutineAt(Integer(Now[I]), G);
      Seen.Add(KeyOf(G, S));
      with AddCopy(G, S) do
        if (L <> nil) and L.Find(KeyOf(G, S), P) then
        begin
          N := TNotedCopy(L.Objects[P]);
          Differs := (N.Mine = N.Other) and (F.Routines[R].ValueKey <> G.Routines[S].ValueKey);
          if Differs and (F.Routines[R].ValueKey <> N.Mine) then Changed := True;
        end;
    end;
    if L <> nil then
      for I := 0 to L.Count - 1 do
      begin
        if Seen.IndexOf(L[I]) >= 0 then Continue;
        P := Pos('|', L[I]);
        G := FFinder.FileOf(Copy(L[I], 1, P - 1));
        S := RoutineNamed(G, Copy(L[I], P + 1, MaxInt));
        if S < 0 then Continue;
        N := TNotedCopy(L.Objects[I]);
        { both changed, each its own way - merged into one routine, say -: no copies any more }
        if (F.Routines[R].ValueKey <> N.Mine) and (G.Routines[S].ValueKey <> N.Other) then Continue;
        AddCopy(G, S).Differs := True;
        if F.Routines[R].ValueKey <> N.Mine then Changed := True;
      end;
  finally
    Seen.Free;
    Now.Free;
  end;
end;

function TDupWatch.NoteOf(const FileName: string; Ofs: Integer): string;
var
  L: TList;
  I, N: Integer;
  Changed: Boolean;
begin
  Result := '';
  L := TList.Create;
  try
    CopiesOf(FileName, Ofs, L, Changed);
    if L.Count = 0 then Exit;
    N := 0;
    for I := 0 to L.Count - 1 do
      if TDupCopy(L[I]).Differs then Inc(N);
    if L.Count = 1 then Result := '1 copy' else Result := IntToStr(L.Count) + ' copies';
    if N = 0 then Exit;
    if not Changed then Result := Result + ', ' + IntToStr(N) + ' changed'
    else if N = 1 then Result := 'changed, 1 copy is not'
    else Result := 'changed, ' + IntToStr(N) + ' copies are not';
  finally
    FreeObjects(L);
    L.Free;
  end;
end;

end.
