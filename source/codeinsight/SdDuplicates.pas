{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit SdDuplicates;

{ D6 Studio - Project | Find Duplicate Code: the statements of a project's routines that are there more than once.
  - A routine's body is cut into pieces - up to a ;, then, do, begin, else ... Two pieces are the same when their
    tokens are but for the names and the values in them: a member after a dot, a called routine, Exit, Break and
    Continue have to be the same. The pieces are the compiler's (conditional compilation applied), assembler left out.
  - Copies: runs of the same pieces, found in the sorted array of every place of the project's pieces (a suffix
    array). A group is as long as all its places allow. Left out, and counted: a group inside a larger one, a series
    (repeated lines of one routine alone), and code alike in its form only - a name or value that differs every few
    tokens.
  - Copies that differ: two routines whose same pieces lie in one order with a few others between them.
  - What differs in a group is counted as what a routine in its place would need as parameters: a name or value that
    is another one in some place, once however often it comes.
  A file's pieces are kept while its stamp is the same, so that a second search cuts only what changed. The accepted
  copies are in Inspect Project's baseline (SdProjectInspect), known by the routines they are in, not by their code. }

{$Q-,R-,B-,H+}

interface

uses
  SysUtils, Classes, SdPasLex, SdHash, SdProjectInspect;

const
  DupLeastSize = 75;                 // the tokens a copy has at least: about ten lines ...
  DupLeastSmall = 50;                // ... and the smaller choice

type
  TDupKind = (duCopies, duDiffer);

  TDupPieceFlag = (dfLeaves,         // it has an Exit
    dfPart,                          // it ends with except or finally
    dfEnd,                           // it ends with ;
    dfNext);                         // a statement of a list begins after it
  TDupPieceFlags = set of TDupPieceFlag;

  { a name or value left open in a piece }
  TDupVar = record
    Id: Integer;                     // its text's number (TDupFinder.VarText)
    Start, Len: Integer;             // 0-based offset in the file's text
    IsName: Boolean;                 // else a number, a string, True or False
  end;
  TDupVars = array of TDupVar;

  TDupPiece = record
    Id: Integer;                     // the same pieces have one number
    Toks, Start, Stop: Integer;      // its tokens; 0-based offsets, Stop after its last token
    Line, LastLine: Integer;         // 1-based
    Opens, Closes: Integer;          // the blocks it opens and closes
    Flags: TDupPieceFlags;
    VarFirst, VarCount: Integer;     // its names and values in the file's Vars
  end;
  TDupPieces = array of TDupPiece;

  TDupRoutine = record
    Name: string;                    // 'TForm1.Button1Click', 'Outer.Inner'
    Start, Stop, Body: Integer;      // 0-based offsets: its heading, the end of its body, after its begin
    Line: Integer;                   // 1-based: its heading's
    First, Count: Integer;           // its pieces
    Key: string;                     // the same for routines whose pieces are all the same ...
    ValueKey: string;                // ... and their values too
  end;
  TDupRoutines = array of TDupRoutine;

  TDupFile = class
  public
    FileName, Rel, Stamp: string;
    Pieces: TDupPieces;
    PieceCount: Integer;
    Vars: TDupVars;
    VarCount: Integer;
    Routines: TDupRoutines;
    RoutineCount: Integer;
    FirstRoutine: Integer;           // the number of its first one among those of every file, while they are searched
  end;

  { a place of a group: whole pieces of one routine }
  TDupPlace = class
  public
    FileName, Rel, Routine: string;
    Start, Stop, Line, LastLine: Integer;
    RoutineStart, RoutineStop: Integer;
    First, Count: Integer;           // its pieces in the file's
    Whole: Boolean;                  // the routine's whole body
    { its names (upper case) that stand for others of the group's first place: 'NAME=NAME', one for one }
    Names: TStringList;
    constructor Create;
    destructor Destroy; override;
    { what the baseline knows it by }
    function Key: string;
    { its name for the user: 'Unit1.pas(12-34): TForm1.Load' }
    function Title: string;
  end;

  TDupGroup = class
  private
    FPlaces: TList;
    function GetPlace(Index: Integer): TDupPlace;
  public
    Kind: TDupKind;
    Tokens: Integer;                 // the tokens the places have in common
    Names, Values: Integer;          // the names, the values that differ
    Differences: Integer;            // duDiffer: the places where statements differ
    Percent: Integer;                // duDiffer: how much of the longer one is the same
    State: TFindingState;            // fsNew, fsKnown
    constructor Create;
    destructor Destroy; override;
    function Count: Integer;
    function Lines: Integer;         // of its longest place
    { the tokens one routine in their place would save }
    function Saving: Integer;
    property Places[Index: Integer]: TDupPlace read GetPlace; default;
  end;

  { N pieces from A of routine RA that are the same as those from B of RB }
  TDupRun = record
    RA, RB, A, B, N: Integer;
  end;

  TDupFinder = class
  private
    FFiles: TList;
    FByName: TTextMap;
    FIds, FVars: TInterner;
    FGroups: TList;
    { the pieces of every file one after another, while they are searched: their numbers, their routines, the tokens
      before each; the routines: their file, their place in it, their first piece and the last one's }
    FId, FRou, FSum: array of Integer;
    FPieces: Integer;
    FRouFile, FRouIndex, FRouFirst, FRouLast: array of Integer;
    FRoutines: Integer;
    FSuffix, FCommon: array of Integer;
    FRuns: array of TDupRun;         // the same pieces of two routines
    FRunCount: Integer;
    FLeast: Integer;
    { Index's table: every shortest run of FLeast tokens or more by its hash - the first run of a hash's slot, the
      next one with the same slot, a run's hash (two numbers) and its number of pieces, by its first piece }
    FSlots, FNextRun, FRunPieces: array of Integer;
    FHash1, FHash2: array of Cardinal;
    function GetGroup(Index: Integer): TDupGroup;
    function GetFile(Index: Integer): TDupFile;
    function CompareSuffix(I, J: Integer): Integer;
    procedure SwapSuffix(I, J: Integer);
    function CompareRun(I, J: Integer): Integer;
    procedure SwapRun(I, J: Integer);
    function TokensOf(A, N: Integer): Integer;
    function PieceAt(A: Integer; out F: TDupFile): Integer;
    function StartsRoutine(F: TDupFile; Piece: Integer): Boolean;
    procedure Gather;
    procedure SortSuffixes;
    procedure FindCopies;
    procedure FindDiffering;
    procedure DropCovered;
    procedure CountOpen(const Starts: array of Integer; N: Integer; Seen: TInterner; var Names, Values: Integer);
    function NewPlace(A, N: Integer): TDupPlace;
    procedure PairNames(P: TDupPlace; A, B, N: Integer);
    procedure DropUnclear(P: TDupPlace);
  public
    Series, FormOnly: Integer;       // what the last search left out: see above
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    { the pieces of FileName's text Source: kept when it had the same Stamp ('' - always cut). Defines: the project's
      conditional symbols }
    procedure Cut(const FileName, Rel, Source, Stamp: string; Defines: TStrings);
    { the file has pieces of this stamp already }
    function Has(const FileName, Stamp: string): Boolean;
    { the files that are not in Files (sorted) forgotten }
    procedure KeepOnly(Files: TStringList);
    { the groups of copies of Least tokens or more, the largest saving first }
    procedure Find(Least: Integer);
    { the files made ready for CopiesOf alone, in a fraction of Find's time }
    procedure Index(Least: Integer);
    { the other routines that have statements of Index's Least tokens or more in common with routine Routine of F, into
      List: the numbers RoutineAt takes }
    procedure CopiesOf(F: TDupFile; Routine: Integer; List: TList);
    function RoutineAt(Number: Integer; out F: TDupFile): Integer;
    function FileOf(const FileName: string): TDupFile;
    function VarText(Id: Integer): string;
    { the longest run of whole statements the places of G have in common: First, Count - pieces of each place from its
      first one on; False: none }
    function WholeStatements(G: TDupGroup; out First, Count: Integer): Boolean;
    { the offsets of the pieces First .. First + Count - 1 of P (WholeStatements); Whole: they are all of the routine }
    procedure RangeOf(P: TDupPlace; First, Count: Integer; out Start, Stop: Integer; out Whole: Boolean);
    function FileCount: Integer;
    property Files[Index: Integer]: TDupFile read GetFile;
    function Count: Integer;
    function CountOf(Kind: TDupKind; State: TFindingState): Integer;
    property Groups[Index: Integer]: TDupGroup read GetGroup; default;
    { the groups' states by what Baseline has accepted (nil: every one is new) }
    procedure Compare(Baseline: TInspectBaseline);
    { every group found made what Baseline accepts, or Group alone put into it }
    procedure Accept(Baseline: TInspectBaseline);
    procedure AcceptOnly(Baseline: TInspectBaseline; Group: TDupGroup);
  end;

const
  DupKindNames: array[TDupKind] of string = ('Copies', 'Differ');

{ the text S of a place with its names put as the group's first place has them (Names: TDupPlace.Names) and every word
  in upper case: two places' texts compared so differ only where the code does. Its lines stay what they are }
function DupNamesText(const S: string; Names: TStrings): string;
{ Lines - a part of the place From's text - for the place Into, whose text is Target: the names that stand for one
  another put as Target has them }
function DupTakeText(const Lines, Target: string; From, Into: TDupPlace): string;
{ the groups as the lines of a CSV file, its header first }
function DuplicatesCsv(Finder: TDupFinder): string;
{ the message of a group at its place Index: 'The same 12 lines are in Unit2.pas(40): TForm2.Load and 1 more place' }
function DupMessage(Group: TDupGroup; Index: Integer): string;

implementation

uses
  SdPasBlocks, SdRefactor;

const
  FormTokens = 6;                    // fewer tokens for each name or value that differs: alike in form only
  MostGap = 4;                       // the pieces between two same runs of copies that differ
  RunTokens = 12;                    // the tokens such a run has at least
  LeastPercent = 80;                 // of the longer one that has to be the same
  MostNeighbours = 30;               // the places looked at for each start of such a run
  MostStarts = 50;                   // the runs of two routines tried as their copy's beginning
  FixedNames: array[0..2] of string = ('EXIT', 'BREAK', 'CONTINUE');
  ValueNames: array[0..1] of string = ('TRUE', 'FALSE');

function InNames(const S: string; const Names: array of string): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to High(Names) do
    if Names[I] = S then Exit;
  Result := False;
end;

{ the identifier at token K is one a copy may have otherwise: no member, no called routine }
function IsOpenName(T: TRawToks; K: Integer): Boolean;
begin
  Result := not T.IsSy(K - 1, syDot) and not T.IsSy(K + 1, syLParen);
end;

{ --- TDupPlace, TDupGroup --- }

constructor TDupPlace.Create;
begin
  inherited Create;
  Names := TStringList.Create;
end;

destructor TDupPlace.Destroy;
begin
  Names.Free;
  inherited Destroy;
end;

function TDupPlace.Key: string;
begin
  Result := Rel + #9 + Routine;
end;

function TDupPlace.Title: string;
begin
  Result := Format('%s(%d-%d): %s', [Rel, Line, LastLine, Routine]);
end;

constructor TDupGroup.Create;
begin
  inherited Create;
  FPlaces := TList.Create;
end;

destructor TDupGroup.Destroy;
begin
  FreeObjects(FPlaces);
  FPlaces.Free;
  inherited Destroy;
end;

function TDupGroup.Count: Integer;
begin
  Result := FPlaces.Count;
end;

function TDupGroup.GetPlace(Index: Integer): TDupPlace;
begin
  Result := TDupPlace(FPlaces[Index]);
end;

function TDupGroup.Lines: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Count - 1 do
    if Places[I].LastLine - Places[I].Line >= Result then Result := Places[I].LastLine - Places[I].Line + 1;
end;

function TDupGroup.Saving: Integer;
begin
  Result := Tokens * (Count - 1);
end;

{ --- TDupFinder: the files --- }

constructor TDupFinder.Create;
begin
  inherited Create;
  FFiles := TList.Create;
  FGroups := TList.Create;
  FByName := TTextMap.Create(256);
  FIds := TInterner.Create(4096);
  FVars := TInterner.Create(4096);
end;

destructor TDupFinder.Destroy;
begin
  Clear;
  FVars.Free;
  FIds.Free;
  FByName.Free;
  FGroups.Free;
  FFiles.Free;
  inherited Destroy;
end;

procedure TDupFinder.Clear;
begin
  FreeObjects(FGroups);
  FreeObjects(FFiles);
  FByName.Clear;
end;

function TDupFinder.FileOf(const FileName: string): TDupFile;
var
  Obj: TObject;
begin
  if FByName.Find(FileName, Obj) then Result := TDupFile(Obj) else Result := nil;
end;

function TDupFinder.Has(const FileName, Stamp: string): Boolean;
var
  F: TDupFile;
begin
  F := FileOf(FileName);
  Result := (F <> nil) and (Stamp <> '') and (F.Stamp = Stamp);
end;

function TDupFinder.FileCount: Integer;
begin
  Result := FFiles.Count;
end;

function TDupFinder.GetFile(Index: Integer): TDupFile;
begin
  Result := TDupFile(FFiles[Index]);
end;

function TDupFinder.VarText(Id: Integer): string;
begin
  Result := FVars.Key(Id);
end;

function TDupFinder.WholeStatements(G: TDupGroup; out First, Count: Integer): Boolean;
var
  F: TDupFile;
  I, J, P0, Depth, Toks, Best: Integer;
  P: TDupPiece;
begin
  First := 0;
  Count := 0;
  Best := 0;
  F := FileOf(G[0].FileName);
  P0 := G[0].First;
  for I := 0 to G[0].Count - 1 do
  begin
    { a statement of a list begins here: at the routine's begin, or after such a piece }
    if not StartsRoutine(F, P0 + I) and not (dfNext in F.Pieces[P0 + I - 1].Flags) then Continue;
    Depth := 0;
    Toks := 0;
    for J := I to G[0].Count - 1 do
    begin
      P := F.Pieces[P0 + J];
      if (Depth = 0) and ((P.Closes > P.Opens) or (dfPart in P.Flags)) then Break;
      Inc(Depth, P.Opens - P.Closes);
      if Depth < 0 then Break;
      Inc(Toks, P.Toks);
      if (Depth = 0) and (dfEnd in P.Flags) and (Toks > Best) then
      begin
        Best := Toks;
        First := I;
        Count := J - I + 1;
      end;
    end;
  end;
  Result := Best >= DupLeastSmall div 2;
end;

function TDupFinder.StartsRoutine(F: TDupFile; Piece: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to F.RoutineCount - 1 do
    if F.Routines[I].First = Piece then
    begin
      Result := True;
      Exit;
    end;
end;

procedure TDupFinder.RangeOf(P: TDupPlace; First, Count: Integer; out Start, Stop: Integer; out Whole: Boolean);
var
  F: TDupFile;
begin
  F := FileOf(P.FileName);
  Start := F.Pieces[P.First + First].Start;
  Stop := F.Pieces[P.First + First + Count - 1].Stop;
  Whole := P.Whole and (Count = P.Count);
end;

procedure TDupFinder.KeepOnly(Files: TStringList);
var
  I, K: Integer;
begin
  for I := FileCount - 1 downto 0 do
    if not Files.Find(TDupFile(FFiles[I]).FileName, K) then
    begin
      TObject(FFiles[I]).Free;
      FFiles.Delete(I);
    end;
  FByName.Clear;
  for I := 0 to FileCount - 1 do FByName.Add(TDupFile(FFiles[I]).FileName, FFiles[I]);
end;

procedure TDupFinder.Cut(const FileName, Rel, Source, Stamp: string; Defines: TStrings);
var
  F: TDupFile;
  Bl: TPasBlocks;
  T: TRawToks;
  L: TPasLexer;
  Names: TStringList;
  I, K, Stop, First: Integer;
  W: string;
  Open: Boolean;
  P: TDupPiece;
  R: TDupRoutine;
  S: string;                         // the piece's text, its names and values left open
  H1, H2, V1, V2: Cardinal;          // the routine's keys

  procedure Mix(var A, B: Cardinal; V: Cardinal);
  begin
    A := HashMix(A, V);
    B := HashMix(B, V xor $5BD1E995);
  end;

  procedure Begins(Tok: Integer);
  begin
    P.Toks := 0;
    P.Start := T.T[Tok].Start;
    P.Line := T.T[Tok].Line;
    P.Opens := 0;
    P.Closes := 0;
    P.Flags := [];
    P.VarFirst := F.VarCount;
    S := '';
    Names.Clear;
  end;

  procedure AddVar(Tok: Integer; const Text: string; IsName: Boolean);
  begin
    if F.VarCount = Length(F.Vars) then SetLength(F.Vars, F.VarCount * 2 + 64);
    F.Vars[F.VarCount].Id := FVars.Id(Text);
    F.Vars[F.VarCount].Start := T.T[Tok].Start;
    F.Vars[F.VarCount].Len := T.T[Tok].Len;
    F.Vars[F.VarCount].IsName := IsName;
    if not IsName then Mix(V1, V2, F.Vars[F.VarCount].Id);
    Inc(F.VarCount);
  end;

  procedure Ends(Tok: Integer);
  begin
    if P.Toks = 0 then Exit;
    P.Id := FIds.Id(S);
    P.Stop := T.EndOf(Tok);
    P.LastLine := T.T[Tok].Line;
    P.VarCount := F.VarCount - P.VarFirst;
    if T.IsSy(Tok, sySemicolon) then P.Flags := P.Flags + [dfEnd, dfNext]
    else if (T.T[Tok].Kind = tkKeyword) and (T.T[Tok].Keyword in [kwBegin, kwTry, kwRepeat, kwFinally, kwExcept]) then
      Include(P.Flags, dfNext);
    if T.IsKw(Tok, kwFinally) or T.IsKw(Tok, kwExcept) then Include(P.Flags, dfPart);
    if F.PieceCount = Length(F.Pieces) then SetLength(F.Pieces, F.PieceCount * 2 + 64);
    F.Pieces[F.PieceCount] := P;
    Inc(F.PieceCount);
    Mix(H1, H2, P.Id);
    Mix(V1, V2, P.Id);
    P.Toks := 0;
  end;

begin
  if Has(FileName, Stamp) then Exit;
  F := FileOf(FileName);
  if F = nil then
  begin
    F := TDupFile.Create;
    F.FileName := FileName;
    FFiles.Add(F);
    FByName.Add(FileName, F);
  end;
  F.Rel := Rel;
  F.Stamp := Stamp;
  F.PieceCount := 0;
  F.VarCount := 0;
  F.RoutineCount := 0;
  Bl := TPasBlocks.Create(Source);
  T := TRawToks.Create('');
  T.Src := Source;
  L := CompilerLexer(Source, Defines);
  Names := TStringList.Create;
  try
    T.Take(L);
    { what an include file brings has no place in this text }
    K := 0;
    for I := 0 to T.N - 1 do
      if T.T[I].Len > 0 then
      begin
        if K < I then T.T[K] := T.T[I];
        Inc(K);
      end;
    T.N := K;
    SetLength(F.Routines, Bl.RoutineCount);
    for I := 0 to Bl.RoutineCount - 1 do
    begin
      First := T.FirstAt(Bl.Words[Bl.Routines[I].Body].Start);
      if not T.IsKw(First, kwBegin) or (T.T[First].Start <> Bl.Words[Bl.Routines[I].Body].Start) then Continue;
      { the body's own end is no piece: a copy ends with a statement }
      Stop := T.FirstAt(Bl.Routines[I].Stop) - 1;
      while (Stop > First) and not T.IsKw(Stop, kwEnd) do Dec(Stop);
      if Bl.Routines[I].Nested then R.Name := Bl.RoutinePath(Source, Bl.Words[Bl.Routines[I].Body].Start)
      else R.Name := HeadingName(Source, Bl.Routines[I].Start + 1);
      R.Start := Bl.Routines[I].Start;
      R.Stop := Bl.Routines[I].Stop;
      R.Body := T.EndOf(First);
      R.Line := Bl.Routines[I].Line + 1;
      R.First := F.PieceCount;
      H1 := HashSeed;
      H2 := HashSeed;
      V1 := HashSeed;
      V2 := HashSeed;
      P.Toks := 0;
      for K := First + 1 to Stop - 1 do
      begin
        if P.Toks = 0 then Begins(K);
        Inc(P.Toks);
        case T.T[K].Kind of
          tkIdent:
            begin
              W := UpperCase(T.Txt(K));
              Open := IsOpenName(T, K) and not InNames(W, FixedNames);
              if not Open then
              begin
                if (W = 'EXIT') and not T.IsSy(K - 1, syDot) then Include(P.Flags, dfLeaves);
                S := S + W + ' ';
              end
              else if InNames(W, ValueNames) then
              begin
                S := S + '? ';
                AddVar(K, W, False);
              end
              else
              begin
                { the same name twice in a piece has to be the same name twice in its copy }
                First := Names.IndexOf(W);
                if First < 0 then First := Names.Add(W);
                S := S + '#' + IntToStr(First) + ' ';
                AddVar(K, W, True);
              end;
            end;
          tkNumber, tkString:
            begin
              if T.T[K].Kind = tkNumber then S := S + '0 ' else S := S + ''''' ';
              AddVar(K, T.Txt(K), False);
            end;
          tkKeyword:
            begin
              S := S + KeywordNames[T.T[K].Keyword] + ' ';
              if T.T[K].Keyword in [kwBegin, kwTry, kwCase, kwRepeat, kwAsm] then Inc(P.Opens)
              else if T.T[K].Keyword in [kwEnd, kwUntil] then Inc(P.Closes);
              if T.T[K].Keyword in [kwThen, kwDo, kwOf, kwBegin, kwElse, kwTry, kwRepeat, kwFinally, kwExcept] then Ends(K);
            end;
        else
          S := S + T.Txt(K) + ' ';
          if T.T[K].Symbol = sySemicolon then Ends(K);
        end;
      end;
      if P.Toks > 0 then Ends(Stop - 1);
      R.Count := F.PieceCount - R.First;
      R.Key := IntToHex(H1, 8) + IntToHex(H2, 8);
      R.ValueKey := IntToHex(V1, 8) + IntToHex(V2, 8);
      if R.Count = 0 then Continue;
      F.Routines[F.RoutineCount] := R;
      Inc(F.RoutineCount);
    end;
    SetLength(F.Pieces, F.PieceCount);
    SetLength(F.Vars, F.VarCount);
    SetLength(F.Routines, F.RoutineCount);
  finally
    Names.Free;
    L.Free;
    T.Free;
    Bl.Free;
  end;
end;

{ --- the search --- }

{ the pieces of every file after one another }
procedure TDupFinder.Gather;
var
  I, J, K, N, R: Integer;
  F: TDupFile;
begin
  FPieces := 0;
  FRoutines := 0;
  for I := 0 to FileCount - 1 do
  begin
    Inc(FPieces, Files[I].PieceCount);
    Inc(FRoutines, Files[I].RoutineCount);
  end;
  SetLength(FId, FPieces);
  SetLength(FRou, FPieces);
  SetLength(FSum, FPieces + 1);
  SetLength(FRouFile, FRoutines);
  SetLength(FRouIndex, FRoutines);
  SetLength(FRouFirst, FRoutines);
  SetLength(FRouLast, FRoutines);
  N := 0;
  R := 0;
  FSum[0] := 0;
  for I := 0 to FileCount - 1 do
  begin
    F := Files[I];
    F.FirstRoutine := R;
    for J := 0 to F.RoutineCount - 1 do
    begin
      FRouFile[R] := I;
      FRouIndex[R] := J;
      FRouFirst[R] := N;
      for K := F.Routines[J].First to F.Routines[J].First + F.Routines[J].Count - 1 do
      begin
        FId[N] := F.Pieces[K].Id;
        FRou[N] := R;
        FSum[N + 1] := FSum[N] + F.Pieces[K].Toks;
        Inc(N);
      end;
      FRouLast[R] := N - 1;
      Inc(R);
    end;
  end;
end;

function TDupFinder.TokensOf(A, N: Integer): Integer;
begin
  Result := FSum[A + N] - FSum[A];
end;

{ the piece A of all is this one of F's }
function TDupFinder.PieceAt(A: Integer; out F: TDupFile): Integer;
var
  R: Integer;
begin
  R := FRou[A];
  F := Files[FRouFile[R]];
  Result := F.Routines[FRouIndex[R]].First + A - FRouFirst[R];
end;

function TDupFinder.CompareSuffix(I, J: Integer): Integer;
var
  A, B, LastA, LastB: Integer;
begin
  A := FSuffix[I];
  B := FSuffix[J];
  Result := 0;
  if A = B then Exit;
  LastA := FRouLast[FRou[A]];
  LastB := FRouLast[FRou[B]];
  while (A <= LastA) and (B <= LastB) do
  begin
    Result := FId[A] - FId[B];
    if Result <> 0 then Exit;
    Inc(A);
    Inc(B);
  end;
  if A <= LastA then Result := 1
  else if B <= LastB then Result := -1
  else Result := FSuffix[I] - FSuffix[J];
end;

procedure TDupFinder.SwapSuffix(I, J: Integer);
var
  X: Integer;
begin
  X := FSuffix[I];
  FSuffix[I] := FSuffix[J];
  FSuffix[J] := X;
end;

{ every place of the pieces in the order of what follows it in its routine, and how many pieces each has in common
  with the one before it }
procedure TDupFinder.SortSuffixes;
var
  I, A, B, N, LastA, LastB: Integer;
begin
  SetLength(FSuffix, FPieces);
  SetLength(FCommon, FPieces + 1);
  for I := 0 to FPieces - 1 do FSuffix[I] := I;
  if FPieces > 1 then QuickSort(0, FPieces - 1, CompareSuffix, SwapSuffix);
  FCommon[0] := 0;
  FCommon[FPieces] := 0;
  for I := 1 to FPieces - 1 do
  begin
    A := FSuffix[I - 1];
    B := FSuffix[I];
    LastA := FRouLast[FRou[A]];
    LastB := FRouLast[FRou[B]];
    N := 0;
    while (A + N <= LastA) and (B + N <= LastB) and (FId[A + N] = FId[B + N]) do Inc(N);
    FCommon[I] := N;
  end;
end;

{ what differs in the N pieces from each of Starts: a name or value that is another one in some of them, counted once
  for the texts it has in the places (Seen: those counted already) }
procedure TDupFinder.CountOpen(const Starts: array of Integer; N: Integer; Seen: TInterner; var Names, Values: Integer);
var
  K, V, M, Q, Id, Before: Integer;
  F: TDupFile;
  Files_: array of TDupFile;
  Pieces: array of Integer;
  S: string;
  Same: Boolean;
begin
  SetLength(Files_, Length(Starts));
  SetLength(Pieces, Length(Starts));
  for K := 0 to N - 1 do
  begin
    for M := 0 to High(Starts) do Pieces[M] := PieceAt(Starts[M] + K, Files_[M]);
    F := Files_[0];
    for V := 0 to F.Pieces[Pieces[0]].VarCount - 1 do
    begin
      S := '';
      Same := True;
      Id := F.Vars[F.Pieces[Pieces[0]].VarFirst + V].Id;
      for M := 0 to High(Starts) do
      begin
        Q := Files_[M].Vars[Files_[M].Pieces[Pieces[M]].VarFirst + V].Id;
        if Q <> Id then Same := False;
        S := S + IntToStr(Q) + ',';
      end;
      if Same then Continue;
      Before := Seen.Count;
      if Seen.Id(S) < Before then Continue;
      if F.Vars[F.Pieces[Pieces[0]].VarFirst + V].IsName then Inc(Names) else Inc(Values);
    end;
  end;
end;

function TDupFinder.NewPlace(A, N: Integer): TDupPlace;
var
  F: TDupFile;
  R: TDupRoutine;
  P, Q: Integer;
begin
  Result := TDupPlace.Create;
  P := PieceAt(A, F);
  Q := P + N - 1;
  Result.FileName := F.FileName;
  Result.Rel := F.Rel;
  Result.First := P;
  Result.Count := N;
  Result.Start := F.Pieces[P].Start;
  Result.Line := F.Pieces[P].Line;
  Result.Stop := F.Pieces[Q].Stop;
  Result.LastLine := F.Pieces[Q].LastLine;
  R := F.Routines[FRouIndex[FRou[A]]];
  Result.Routine := R.Name;
  Result.RoutineStart := R.Start;
  Result.RoutineStop := R.Stop;
  Result.Whole := N = R.Count;
end;

{ the names of the N pieces from B - P's - paired with those from A, the group's first place's. A name paired with two
  is noted as unclear ('') }
procedure TDupFinder.PairNames(P: TDupPlace; A, B, N: Integer);
var
  K, V: Integer;
  FA, FB: TDupFile;
  PA, PB: Integer;
  NA, NB, Old: string;
begin
  for K := 0 to N - 1 do
  begin
    PA := PieceAt(A + K, FA);
    PB := PieceAt(B + K, FB);
    for V := 0 to FA.Pieces[PA].VarCount - 1 do
    begin
      if not FA.Vars[FA.Pieces[PA].VarFirst + V].IsName then Continue;
      NA := FVars.Key(FA.Vars[FA.Pieces[PA].VarFirst + V].Id);
      NB := FVars.Key(FB.Vars[FB.Pieces[PB].VarFirst + V].Id);
      if P.Names.IndexOfName(NB) < 0 then P.Names.Add(NB + '=' + NA)
      else
      begin
        Old := P.Names.Values[NB];
        if (Old <> NA) and (Old <> '?') then P.Names.Values[NB] := '?';
      end;
    end;
  end;
end;

{ only the names that stand for one other, which no second name stands for }
procedure TDupFinder.DropUnclear(P: TDupPlace);
var
  I, J: Integer;
  V: string;
  Twice: Boolean;
begin
  for I := 0 to P.Names.Count - 1 do
  begin
    V := P.Names.Values[P.Names.Names[I]];
    if V = '?' then Continue;
    Twice := False;
    for J := I + 1 to P.Names.Count - 1 do
      if P.Names.Values[P.Names.Names[J]] = V then
      begin
        P.Names[J] := P.Names.Names[J] + '=?';
        Twice := True;
      end;
    if Twice then P.Names[I] := P.Names.Names[I] + '=?';
  end;
  for I := P.Names.Count - 1 downto 0 do
  begin
    V := P.Names.Values[P.Names.Names[I]];
    if (V = '?') or (V = P.Names.Names[I]) then P.Names.Delete(I);
  end;
end;

type
  TIntegers = array of Integer;
  { a group while it is searched: its places' first pieces, their length }
  TFoundRun = class
  public
    Length_, Tokens: Integer;
    Starts: TIntegers;
  end;

function CompareFound(Item1, Item2: Pointer): Integer;
begin
  Result := TFoundRun(Item2).Tokens - TFoundRun(Item1).Tokens;
  if Result = 0 then Result := TFoundRun(Item1).Starts[0] - TFoundRun(Item2).Starts[0];
end;

function ComparePlaces(Item1, Item2: Pointer): Integer;
begin
  Result := Integer(Item1) - Integer(Item2);
end;

procedure TDupFinder.FindCopies;
var
  Found, Places: TList;
  In_: array of Boolean;             // the pieces of the groups taken so far
  I, J, K, L, N, Tk, Inside, Last: Integer;
  Ok, One: Boolean;
  R: TFoundRun;
  G: TDupGroup;
  P: TDupPlace;
  Seen: TInterner;
  Names, Values: Integer;
begin
  Found := TList.Create;
  Places := TList.Create;
  try
    for I := 1 to FPieces - 1 do
    begin
      L := FCommon[I];
      if L = 0 then Continue;
      Tk := TokensOf(FSuffix[I], L);
      if Tk < FLeast then Continue;
      { the places J .. K have these L pieces; each group is taken once, at the first I that has it }
      J := I - 1;
      while (J >= 1) and (FCommon[J] > L) do Dec(J);
      if (J >= 1) and (FCommon[J] = L) then Continue;
      K := I;
      while FCommon[K + 1] >= L do Inc(K);
      { the same piece before every place: the group is there with that piece too }
      Ok := False;
      for N := J to K do
        if (FSuffix[N] = FRouFirst[FRou[FSuffix[N]]]) or (FSuffix[J] = FRouFirst[FRou[FSuffix[J]]]) or
          (FId[FSuffix[N] - 1] <> FId[FSuffix[J] - 1]) then
        begin
          Ok := True;
          Break;
        end;
      if not Ok then Continue;
      Places.Clear;
      for N := J to K do Places.Add(Pointer(FSuffix[N]));
      Places.Sort(ComparePlaces);
      { places that overlap: the first one }
      R := TFoundRun.Create;
      R.Length_ := L;
      R.Tokens := Tk;
      SetLength(R.Starts, Places.Count);
      N := 0;
      Last := -L;
      One := True;
      for J := 0 to Places.Count - 1 do
      begin
        if Integer(Places[J]) - Last < L then Continue;
        Last := Integer(Places[J]);
        R.Starts[N] := Last;
        if FRou[Last] <> FRou[R.Starts[0]] then One := False;
        Inc(N);
      end;
      SetLength(R.Starts, N);
      if One then
      begin
        Inc(Series);
        R.Free;
      end
      else Found.Add(R);
    end;
    { the larger ones first: what lies inside them says nothing more }
    Found.Sort(CompareFound);
    SetLength(In_, FPieces);
    for I := 0 to Found.Count - 1 do
    begin
      R := TFoundRun(Found[I]);
      Inside := 0;
      for J := 0 to High(R.Starts) do
      begin
        Ok := True;
        for K := R.Starts[J] to R.Starts[J] + R.Length_ - 1 do
          if not In_[K] then
          begin
            Ok := False;
            Break;
          end;
        if Ok then Inc(Inside);
      end;
      if Inside = Length(R.Starts) then Continue;
      for J := 0 to High(R.Starts) do
        for K := R.Starts[J] to R.Starts[J] + R.Length_ - 1 do In_[K] := True;
      Names := 0;
      Values := 0;
      Seen := TInterner.Create(16);
      try
        CountOpen(R.Starts, R.Length_, Seen, Names, Values);
      finally
        Seen.Free;
      end;
      if (Names + Values) * FormTokens > R.Tokens then
      begin
        Inc(FormOnly);
        Continue;
      end;
      G := TDupGroup.Create;
      FGroups.Add(G);
      G.Kind := duCopies;
      G.Tokens := R.Tokens;
      G.Names := Names;
      G.Values := Values;
      G.Percent := 100;
      for J := 0 to High(R.Starts) do
      begin
        P := NewPlace(R.Starts[J], R.Length_);
        G.FPlaces.Add(P);
        if J = 0 then Continue;
        PairNames(P, R.Starts[0], R.Starts[J], R.Length_);
        DropUnclear(P);
      end;
    end;
  finally
    FreeObjects(Found);
    Found.Free;
    Places.Free;
  end;
end;

function TDupFinder.CompareRun(I, J: Integer): Integer;
begin
  Result := FRuns[I].RA - FRuns[J].RA;
  if Result = 0 then Result := FRuns[I].RB - FRuns[J].RB;
  if Result = 0 then Result := FRuns[I].A - FRuns[J].A;
  if Result = 0 then Result := FRuns[I].B - FRuns[J].B;
end;

procedure TDupFinder.SwapRun(I, J: Integer);
var
  X: TDupRun;
begin
  X := FRuns[I];
  FRuns[I] := FRuns[J];
  FRuns[J] := X;
end;

procedure TDupFinder.FindDiffering;
var
  Same: TInterner;                   // routines with the same pieces: the first one stands for them
  IsFirst: array of Boolean;
  BestOf: array of Integer;          // a routine's nearest copy: the tokens in common
  Found: TList;                      // of the pairs: their groups
  I, J, L, A, B, X, N, First, Last, Start, Tk, BestTk, Tries: Integer;
  Chain, Best: TIntegers;
  ChainN, BestN: Integer;
  G: TDupGroup;
  PA, PB: TDupPlace;
  Seen: TInterner;

  { the runs that follow Run in both routines, a few pieces apart, into Chain: their tokens }
  function Follow(Run: Integer): Integer;
  var
    K, EndA, EndB: Integer;
  begin
    Chain[0] := Run;
    ChainN := 1;
    Result := TokensOf(FRuns[Run].A, FRuns[Run].N);
    EndA := FRuns[Run].A + FRuns[Run].N;
    EndB := FRuns[Run].B + FRuns[Run].N;
    for K := Run + 1 to Last do
    begin
      if FRuns[K].A - EndA > MostGap then Break;
      if (FRuns[K].A < EndA) or (FRuns[K].B < EndB) or (FRuns[K].B - EndB > MostGap) then Continue;
      Chain[ChainN] := K;
      Inc(ChainN);
      Inc(Result, TokensOf(FRuns[K].A, FRuns[K].N));
      EndA := FRuns[K].A + FRuns[K].N;
      EndB := FRuns[K].B + FRuns[K].N;
    end;
  end;

begin
  Same := TInterner.Create(FRoutines + 16);
  Found := TList.Create;
  try
    SetLength(IsFirst, FRoutines);
    SetLength(BestOf, FRoutines);
    for I := 0 to FRoutines - 1 do
    begin
      N := Same.Count;
      IsFirst[I] := Same.Id(Files[FRouFile[I]].Routines[FRouIndex[I]].Key) = N;
    end;
    FRunCount := 0;
    for I := 0 to FPieces - 2 do
    begin
      L := MaxInt;
      if not IsFirst[FRou[FSuffix[I]]] then Continue;
      for J := I + 1 to FPieces - 1 do
      begin
        if FCommon[J] < L then L := FCommon[J];
        if (L = 0) or (J - I > MostNeighbours) or (TokensOf(FSuffix[I], L) < RunTokens) then Break;
        A := FSuffix[I];
        B := FSuffix[J];
        if (FRou[A] = FRou[B]) or not IsFirst[FRou[B]] then Continue;
        if FRou[A] > FRou[B] then
        begin
          X := A;
          A := B;
          B := X;
        end;
        { a run begins where the pieces before it differ }
        if (A > FRouFirst[FRou[A]]) and (B > FRouFirst[FRou[B]]) and (FId[A - 1] = FId[B - 1]) then Continue;
        if FRunCount = Length(FRuns) then SetLength(FRuns, FRunCount * 2 + 4096);
        FRuns[FRunCount].RA := FRou[A];
        FRuns[FRunCount].RB := FRou[B];
        FRuns[FRunCount].A := A;
        FRuns[FRunCount].B := B;
        FRuns[FRunCount].N := L;
        Inc(FRunCount);
      end;
    end;
    if FRunCount > 1 then QuickSort(0, FRunCount - 1, CompareRun, SwapRun);
    First := 0;
    while First < FRunCount do
    begin
      Last := First;
      while (Last + 1 < FRunCount) and (FRuns[Last + 1].RA = FRuns[First].RA) and (FRuns[Last + 1].RB = FRuns[First].RB) do
        Inc(Last);
      { two runs at least, and enough of them together }
      N := 0;
      for I := First to Last do Inc(N, TokensOf(FRuns[I].A, FRuns[I].N));
      if (Last > First) and (N >= FLeast) then
      begin
        SetLength(Chain, Last - First + 1);
        BestTk := 0;
        BestN := 0;
        Tries := 0;
        for Start := First to Last do
        begin
          Inc(Tries);
          if Tries > MostStarts then Break;
          Tk := Follow(Start);
          if (ChainN < 2) or (Tk <= BestTk) then Continue;
          BestTk := Tk;
          BestN := ChainN;
          Best := Copy(Chain, 0, ChainN);
        end;
        if BestTk >= FLeast then
        begin
          I := Best[0];
          J := Best[BestN - 1];
          A := FRuns[I].A;
          B := FRuns[I].B;
          N := TokensOf(A, FRuns[J].A + FRuns[J].N - A);
          X := TokensOf(B, FRuns[J].B + FRuns[J].N - B);
          if X > N then N := X;
          if BestTk * 100 div N >= LeastPercent then
          begin
            G := TDupGroup.Create;
            G.Kind := duDiffer;
            G.Tokens := BestTk;
            G.Percent := BestTk * 100 div N;
            G.Differences := BestN - 1;
            Seen := TInterner.Create(16);
            try
              for X := 0 to BestN - 1 do
                CountOpen([FRuns[Best[X]].A, FRuns[Best[X]].B], FRuns[Best[X]].N, Seen, G.Names, G.Values);
            finally
              Seen.Free;
            end;
            if (G.Names + G.Values) * FormTokens > G.Tokens then
            begin
              Inc(FormOnly);
              G.Free;
            end
            else
            begin
              PA := NewPlace(A, FRuns[J].A + FRuns[J].N - A);
              PB := NewPlace(B, FRuns[J].B + FRuns[J].N - B);
              G.FPlaces.Add(PA);
              G.FPlaces.Add(PB);
              for X := 0 to BestN - 1 do PairNames(PB, FRuns[Best[X]].A, FRuns[Best[X]].B, FRuns[Best[X]].N);
              DropUnclear(PB);
              Found.Add(G);
              Found.Add(Pointer(FRuns[First].RA));
              Found.Add(Pointer(FRuns[First].RB));
              if BestTk > BestOf[FRuns[First].RA] then BestOf[FRuns[First].RA] := BestTk;
              if BestTk > BestOf[FRuns[First].RB] then BestOf[FRuns[First].RB] := BestTk;
            end;
          end;
        end;
      end;
      First := Last + 1;
    end;
    { of many copies that all differ, each with its nearest one }
    I := 0;
    while I < Found.Count do
    begin
      G := TDupGroup(Found[I]);
      if (G.Tokens = BestOf[Integer(Found[I + 1])]) or (G.Tokens = BestOf[Integer(Found[I + 2])]) then FGroups.Add(G)
      else G.Free;
      Inc(I, 3);
    end;
  finally
    Found.Free;
    Same.Free;
    SetLength(FRuns, 0);
    FRunCount := 0;
  end;
end;

{ the copies two routines have that lie inside what differs between them: the pair that differs says more }
procedure TDupFinder.DropCovered;
var
  Pairs: TTextMap;                   // the pairs that differ by their routines
  I: Integer;
  G, D: TDupGroup;
  Obj: TObject;

  function KeyOf(X: TDupGroup): string;
  begin
    Result := X[0].FileName + #9 + IntToStr(X[0].RoutineStart) + #9 + X[1].FileName + #9 + IntToStr(X[1].RoutineStart);
  end;

  function Inside(P, Q: TDupPlace): Boolean;
  begin
    Result := (P.Start >= Q.Start) and (P.Stop <= Q.Stop);
  end;

begin
  Pairs := TTextMap.Create(256);
  try
    for I := 0 to Count - 1 do
      if Groups[I].Kind = duDiffer then Pairs.Add(KeyOf(Groups[I]), Groups[I]);
    for I := Count - 1 downto 0 do
    begin
      G := Groups[I];
      if (G.Kind <> duCopies) or (G.Count <> 2) or not Pairs.Find(KeyOf(G), Obj) then Continue;
      D := TDupGroup(Obj);
      if not Inside(G[0], D[0]) or not Inside(G[1], D[1]) then Continue;
      G.Free;
      FGroups.Delete(I);
    end;
  finally
    Pairs.Free;
  end;
end;

function CompareGroups(Item1, Item2: Pointer): Integer;
var
  A, B: TDupGroup;
begin
  A := TDupGroup(Item1);
  B := TDupGroup(Item2);
  Result := Ord(A.Kind) - Ord(B.Kind);
  if Result = 0 then Result := B.Saving - A.Saving;
  if Result = 0 then Result := CompareStr(A[0].Title, B[0].Title);
  if Result = 0 then Result := CompareStr(A[1].Title, B[1].Title);
end;

procedure TDupFinder.Find(Least: Integer);
begin
  FreeObjects(FGroups);
  Series := 0;
  FormOnly := 0;
  FLeast := Least;
  Gather;
  SortSuffixes;
  FindCopies;
  FindDiffering;
  DropCovered;
  FGroups.Sort(CompareGroups);
end;

procedure TDupFinder.Index(Least: Integer);
var
  I, N, A, Last, Mask: Integer;
  Slot: Cardinal;
begin
  FLeast := Least;
  Gather;
  N := 1024;
  while N < FPieces do N := N * 2;
  Mask := N - 1;
  SetLength(FSlots, N);
  for I := 0 to N - 1 do FSlots[I] := -1;
  SetLength(FNextRun, FPieces);
  SetLength(FRunPieces, FPieces);
  SetLength(FHash1, FPieces);
  SetLength(FHash2, FPieces);
  for A := 0 to FPieces - 1 do
  begin
    FRunPieces[A] := 0;
    Last := FRouLast[FRou[A]];
    if FSum[Last + 1] - FSum[A] < Least then Continue;
    I := A;
    FHash1[A] := HashSeed;
    FHash2[A] := HashSeed;
    repeat
      FHash1[A] := HashMix(FHash1[A], FId[I]);
      FHash2[A] := HashMix(FHash2[A], Cardinal(FId[I]) xor $5BD1E995);
      Inc(I);
    until FSum[I] - FSum[A] >= Least;
    FRunPieces[A] := I - A;
    Slot := FHash1[A] and Cardinal(Mask);
    FNextRun[A] := FSlots[Slot];
    FSlots[Slot] := A;
  end;
end;

function TDupFinder.RoutineAt(Number: Integer; out F: TDupFile): Integer;
begin
  F := Files[FRouFile[Number]];
  Result := FRouIndex[Number];
end;

procedure TDupFinder.CopiesOf(F: TDupFile; Routine: Integer; List: TList);
var
  R, A, B, Names, Values: Integer;
  Seen: TInterner;
begin
  List.Clear;
  R := F.FirstRoutine + Routine;
  for A := FRouFirst[R] to FRouLast[R] do
  begin
    if FRunPieces[A] = 0 then Continue;
    B := FSlots[FHash1[A] and Cardinal(High(FSlots))];
    while B >= 0 do
    begin
      if (FRou[B] <> R) and (FHash1[B] = FHash1[A]) and (FHash2[B] = FHash2[A]) and (FRunPieces[B] = FRunPieces[A]) and
        (List.IndexOf(Pointer(FRou[B])) < 0) then
      begin
        Names := 0;
        Values := 0;
        Seen := TInterner.Create(16);
        try
          CountOpen([A, B], FRunPieces[A], Seen, Names, Values);
        finally
          Seen.Free;
        end;
        if (Names + Values) * FormTokens <= TokensOf(A, FRunPieces[A]) then List.Add(Pointer(FRou[B]));
      end;
      B := FNextRun[B];
    end;
  end;
end;

function TDupFinder.Count: Integer;
begin
  Result := FGroups.Count;
end;

function TDupFinder.GetGroup(Index: Integer): TDupGroup;
begin
  Result := TDupGroup(FGroups[Index]);
end;

function TDupFinder.CountOf(Kind: TDupKind; State: TFindingState): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Count - 1 do
    if (Groups[I].Kind = Kind) and (Groups[I].State = State) then Inc(Result);
end;

{ --- the baseline --- }

{ a group as the baseline has it: its kind, then its places' files and routines in their order, each once }
function AcceptedLine(G: TDupGroup): string;
var
  L: TStringList;
  I: Integer;
begin
  L := TStringList.Create;
  try
    L.Sorted := True;
    L.Duplicates := dupIgnore;
    for I := 0 to G.Count - 1 do L.Add(G[I].Key);
    Result := DupKindNames[G.Kind];
    for I := 0 to L.Count - 1 do Result := Result + #9 + L[I];
  finally
    L.Free;
  end;
end;

type
  TAcceptedLine = class
  public
    Kind: TDupKind;
    Places: TTextMap;
    Keys: TStringList;               // the places, as TDupPlace.Key gives them
    constructor Create(const Line: string);
    destructor Destroy; override;
    function Holds(G: TDupGroup): Boolean;
  end;

constructor TAcceptedLine.Create(const Line: string);
var
  L: TStringList;
  I: Integer;
begin
  inherited Create;
  Places := TTextMap.Create(8);
  Keys := TStringList.Create;
  L := TStringList.Create;
  try
    SplitFields(Line, #9, L);
    if SameText(L[0], DupKindNames[duDiffer]) then Kind := duDiffer;
    I := 1;
    while I + 1 < L.Count do
    begin
      if Places.Add(L[I] + #9 + L[I + 1]) then Keys.Add(L[I] + #9 + L[I + 1]);
      Inc(I, 2);
    end;
  finally
    L.Free;
  end;
end;

destructor TAcceptedLine.Destroy;
begin
  Keys.Free;
  Places.Free;
  inherited Destroy;
end;

{ G was accepted with this line: all its places are here. Copies accepted as the same that differ now are news - one of
  them was changed without the others -; accepted as different they may be the same again }
function TAcceptedLine.Holds(G: TDupGroup): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (G.Kind = duDiffer) and (Kind = duCopies) then Exit;
  for I := 0 to G.Count - 1 do
    if not Places.Has(G[I].Key) then Exit;
  Result := True;
end;

procedure TDupFinder.Compare(Baseline: TInspectBaseline);
var
  Lines: TList;
  ByPlace: TTextMap;                 // a place: the lines that have it (TList)
  I, J: Integer;
  G: TDupGroup;
  Obj: TObject;
  Lists: TList;
  A: TAcceptedLine;

  procedure Note(const Line: string);
  var
    K: Integer;
  begin
    A := TAcceptedLine.Create(Line);
    Lines.Add(A);
    for K := 0 to A.Keys.Count - 1 do
    begin
      if not ByPlace.Find(A.Keys[K], Obj) then
      begin
        Obj := TList.Create;
        Lists.Add(Obj);
        ByPlace.Add(A.Keys[K], Obj);
      end;
      TList(Obj).Add(A);
    end;
  end;

begin
  Lines := TList.Create;
  Lists := TList.Create;
  ByPlace := TTextMap.Create(256);
  try
    if Baseline <> nil then
      for I := 0 to Baseline.Duplicates.Count - 1 do Note(Baseline.Duplicates[I]);
    for I := 0 to Count - 1 do
    begin
      G := Groups[I];
      G.State := fsNew;
      if not ByPlace.Find(G[0].Key, Obj) then Continue;
      for J := 0 to TList(Obj).Count - 1 do
        if TAcceptedLine(TList(Obj)[J]).Holds(G) then
        begin
          G.State := fsKnown;
          Break;
        end;
    end;
  finally
    ByPlace.Free;
    FreeObjects(Lists);
    Lists.Free;
    FreeObjects(Lines);
    Lines.Free;
  end;
end;

procedure TDupFinder.Accept(Baseline: TInspectBaseline);
var
  I: Integer;
begin
  Baseline.Duplicates.Clear;
  for I := 0 to Count - 1 do Baseline.Duplicates.Add(AcceptedLine(Groups[I]));
end;

procedure TDupFinder.AcceptOnly(Baseline: TInspectBaseline; Group: TDupGroup);
begin
  if Group.State = fsNew then Baseline.Duplicates.Add(AcceptedLine(Group));
end;

{ --- texts --- }

function DupNamesText(const S: string; Names: TStrings): string;
var
  T: TRawToks;
  E: TEdits;
  K, I: Integer;
  W: string;
begin
  Result := S;
  T := TRawToks.Create(S, False);
  E := TEdits.Create;
  try
    for K := 0 to T.N - 1 do
      if T.T[K].Kind in [tkIdent, tkKeyword] then
      begin
        W := UpperCase(T.Txt(K));
        if (T.T[K].Kind = tkIdent) and IsOpenName(T, K) then
        begin
          I := Names.IndexOfName(W);
          if I >= 0 then W := Names.Values[W];
        end;
        if W <> T.Txt(K) then E.Add(T.T[K].Start, T.T[K].Len, W);
      end;
    E.Apply(Result);
  finally
    E.Free;
    T.Free;
  end;
end;

function DupTakeText(const Lines, Target: string; From, Into: TDupPlace): string;
var
  T, TT: TRawToks;
  E: TEdits;
  K, I: Integer;
  W, First, Name: string;

  { the name of Into that stands for First of the group's first place }
  function NameThere: string;
  var
    J: Integer;
  begin
    Result := First;
    for J := 0 to Into.Names.Count - 1 do
      if Into.Names.Values[Into.Names.Names[J]] = First then
      begin
        Result := Into.Names.Names[J];
        Exit;
      end;
  end;

begin
  Result := Lines;
  T := TRawToks.Create(Lines, False);
  TT := TRawToks.Create(Target, False);
  E := TEdits.Create;
  try
    for K := 0 to T.N - 1 do
    begin
      if (T.T[K].Kind <> tkIdent) or not IsOpenName(T, K) then Continue;
      W := UpperCase(T.Txt(K));
      First := W;
      if From.Names.IndexOfName(W) >= 0 then First := From.Names.Values[W];
      Name := NameThere;
      if Name = W then Continue;
      { spelled as the target spells it }
      for I := 0 to TT.N - 1 do
        if TT.IsId(I, Name) then
        begin
          Name := TT.Txt(I);
          Break;
        end;
      E.Add(T.T[K].Start, T.T[K].Len, Name);
    end;
    E.Apply(Result);
  finally
    E.Free;
    TT.Free;
    T.Free;
  end;
end;

function DuplicatesCsv(Finder: TDupFinder): string;
var
  L: TStringList;
  I, J: Integer;
  G: TDupGroup;
begin
  L := TStringList.Create;
  try
    L.Add('Group,Kind,State,Tokens,Names,Values,Differences,File,Line,LastLine,Routine');
    for I := 0 to Finder.Count - 1 do
    begin
      G := Finder[I];
      for J := 0 to G.Count - 1 do
        L.Add(Format('%d,%s,%s,%d,%d,%d,%d,', [I + 1, DupKindNames[G.Kind], StateNames[G.State], G.Tokens, G.Names,
          G.Values, G.Differences]) + CsvField(G[J].Rel) + Format(',%d,%d,', [G[J].Line, G[J].LastLine]) +
          CsvField(G[J].Routine));
    end;
    Result := L.Text;
  finally
    L.Free;
  end;
end;

function DupMessage(Group: TDupGroup; Index: Integer): string;
var
  Other: TDupPlace;
begin
  if Index = 0 then Other := Group[1] else Other := Group[0];
  if Group.Kind = duDiffer then
    Result := Format('Differs in %s from its copy in %s(%d): %s', [CountText(Group.Differences, 'place'), Other.Rel,
      Other.Line, Other.Routine])
  else
    Result := Format('The same %s are in %s(%d): %s', [CountText(Group.Lines, 'line'), Other.Rel, Other.Line,
      Other.Routine]);
  if Group.Count > 2 then Result := Result + ' and ' + CountText(Group.Count - 2, 'more place');
end;

end.
