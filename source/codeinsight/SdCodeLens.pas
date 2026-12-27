{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdCodeLens;

{ D6 Studio - Code Lens: how many places name each declaration of a unit - its routines and methods (counted
  where they are implemented), its types, its classes' and records' fields and properties, its constants and
  variables -, in the unit itself and in the project's units that use it.
  A routine's lens also says how many copies its code has in the project, and when one of them was changed without the
  others (SdDupWatch).
  A declaration is known by its path - 'TFOO.BAR' -, not by its place: the counts of another unit
  (TLensCache) stay right while the unit is edited. A routine's overloads share their count: code insight
  takes a call for its first overload, whatever its arguments. Neither a
  declaration's own name, a routine's implementation's or forward declaration's, nor the class of a method's
  implementation heading counts as a place that names it. }

{$Q-,R-,B-,H+}

interface

uses
  Windows, SysUtils, Classes, Types, SdPasParser, SdCodeInsight, SdDupWatch;

type
  { lkAbove: a line of its own above the declaration (routines, types); lkEnd: at the end of its line }
  TLensKind = (lkAbove, lkEnd);
  TLensKinds = array of TLensKind;

  { the lenses of a text, in its order: each declaration's name (Names, its place Offsets), the line it
    begins on (Lines, 0-based: a routine's heading, with 'class'), how many places name it (Refs), whether
    it is a routine's or a method's (Routines) }
  TLensResult = class
  public
    Count: Integer;
    Kinds: TLensKinds;
    Names: TStringDynArray;
    Offsets, Lines, Refs: TIntegerDynArray;
    Routines: TBooleanDynArray;
    { the lens I: 'N references', and a routine's copies behind it }
    function Text(I: Integer): string;
  private
    Notes: TStringDynArray;    // what is said of a routine's copies (SdDupWatch; '' none)
  end;

  { a unit's declarations by their places: offset -> path ('TFOO.BAR', 'HELPER'; the implementations of
    its routines and methods too, but not those of nested routines) }
  TPathMap = class
  private
    FOfs: TIntegerDynArray;
    FPaths: TStringDynArray;
    FCount: Integer;
    FSeek: Integer;            // the offset PathAt looks for
    procedure Add(Ofs: Integer; const Path: string);
    function CompareSeek(Index: Integer): Integer;
    procedure Collect(Tab: TSymTable; const Prefix: string);
    function Compare(I, J: Integer): Integer;
    procedure Swap(I, J: Integer);
    procedure Sort;
  public
    constructor Create(U: TUnitInfo);
    function PathAt(Ofs: Integer): string;   // '': no declaration begins there
  end;

  { a file's stamp - it is the same while its text is (the open page's version, the file's age) }
  TLensStampFunc = TCIStampFunc;
  { the files of the project group (the units the counts may come from) }
  TLensFilesProc = procedure(Files: TStrings) of object;

  { the counts of the project's units, kept while their texts stay the same: what each unit uses, and the
    places of each in which code insight finds another unit's declaration ('FILE|PATH' -> how many), the
    latter for the units that use a unit whose lenses are wanted }
  TLensCache = class
  private
    FCI: TCodeInsight;
    FEntries: TStringList;       // the files normalized, sorted; Objects: TLensEntry
    { the pass under way - Step goes on where the step before stopped }
    FPass: TStringList;          // its files (OnFiles), taken once when it began
    FPassNorms: array of string; // ... normalized, in their order
    FProject: TStringList;       // ... normalized, sorted
    FPassFile: string;           // the file normalized whose lenses it counts for
    FNext: Integer;              // the next file of FPass to look at
    FPassDone: Boolean;          // every file looked at: the next Step begins a new pass
    FCopies: TDupWatch;          // the copies of the routines
    FDefines: string;            // the defines the entries were made with (TCodeInsight.DefinesText)
    function Entry(const Norm: string): TObject;
    procedure StartPass(const This: string);
    procedure CountFile(E: TObject; const FileName, Text: string);
    function MapOf(const Norm, FileName: string): TObject;
  public
    OnFiles: TLensFilesProc;
    OnStamp: TLensStampFunc;
    constructor Create(CI: TCodeInsight);
    destructor Destroy; override;
    procedure Clear;
    { a step towards FileName's lenses: the project's units read and counted, as far as Budget ms allow
      (one unit at least), going on from the step before. True: every unit that uses FileName's has been
      counted; the next step begins again with the project's files as they are then }
    function Step(const FileName: string; Budget: Cardinal): Boolean;
    { FileName's text's lenses with the counts at hand (after Step said True); nil when it cannot be read }
    function Lenses(const FileName, Source: string): TLensResult;
    { ... of the text of a snapshot, with what the snapshot has made of it already }
    function LensesIn(Snap: TCISnapshot): TLensResult;
    { the project's units that use FileName's (counted or not), FileName first }
    procedure UserFiles(const FileName: string; Files: TStrings);
    property Copies: TDupWatch read FCopies;
  end;

{ the places that name the declaration at Offset of FileName's text, in Files (FileName's first): code
  insight's places (TCIPlace, the caller frees them) without those that declare it and the class of a method's
  implementation heading in FileName; Info (nil: not wanted) - the symbol whose places they are. False: none }
function LensPlaces(CI: TCodeInsight; const FileName, Source: string; Offset: Integer; Files: TStrings;
  Places: TList; Info: PCISymbolInfo = nil): Boolean;

{ the text of a lens: 'N references' }
function LensText(Refs: Integer): string;

{ a file's name as the counts compare them: whole, in upper case }
function NormName(const FileName: string): string;

implementation

uses
  SdPasLex, SdRefactor, SdHash;

type
  { texts and how often each came (one number each, by an interner): the places counted by path before they go
    into a sorted list once }
  TCounts = class
  private
    FKeys: TInterner;
    FCounts: array of Integer;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(const Key: string);
    function CountOf(const Key: string): Integer;
    function Count: Integer;
    function Key(I: Integer): string;
    function CountAt(I: Integer): Integer;
  end;

  TLensEntry = class
  public
    Stamp: string;
    UsesNames: TStringList;      // the units it uses, upper case, sorted
    Counts: TStringList;         // 'FILE|PATH' sorted, Objects: how many; nil: not counted
    Map: TPathMap;               // its declarations by their places (CountFile of the units that use it) ...
    MapStamp: string;            // ... for the text of this stamp
    MapRead: Boolean;            // ... made (nil: the text could not be read)
    destructor Destroy; override;
  end;

function NormName(const FileName: string): string;
begin
  Result := UpperCase(ExpandFileName(FileName));
end;

function UnitOfFile(const FileName: string): string;
begin
  Result := UpperCase(ChangeFileExt(ExtractFileName(FileName), ''));
end;

function LensText(Refs: Integer): string;
begin
  if Refs = 1 then Result := '1 reference' else Result := IntToStr(Refs) + ' references';
end;

function TLensResult.Text(I: Integer): string;
begin
  Result := LensText(Refs[I]);
  if Notes[I] <> '' then Result := Result + ' | ' + Notes[I];
end;

{ a sorted list of counts: Key N more }
procedure AddCount(L: TStringList; const Key: string; N: Integer = 1);
var
  I: Integer;
begin
  if L.Find(Key, I) then L.Objects[I] := TObject(Integer(L.Objects[I]) + N)
  else L.AddObject(Key, TObject(N));
end;

function CountOf(L: TStringList; const Key: string): Integer;
var
  I: Integer;
begin
  if (L <> nil) and L.Find(Key, I) then Result := Integer(L.Objects[I]) else Result := 0;
end;

function NewCounts: TStringList;
begin
  Result := TStringList.Create;
  Result.Sorted := True;
  Result.Duplicates := dupIgnore;
end;

{ --- TCounts --- }

constructor TCounts.Create;
begin
  inherited Create;
  FKeys := TInterner.Create(256);
end;

destructor TCounts.Destroy;
begin
  FKeys.Free;
  inherited Destroy;
end;

procedure TCounts.Add(const Key: string);
var
  I: Integer;
begin
  I := FKeys.Id(Key);
  if I >= Length(FCounts) then SetLength(FCounts, I * 2 + 64);
  Inc(FCounts[I]);
end;

function TCounts.CountOf(const Key: string): Integer;
var
  I: Integer;
begin
  I := FKeys.Find(Key);
  if I >= 0 then Result := FCounts[I] else Result := 0;
end;

function TCounts.Count: Integer;
begin
  Result := FKeys.Count;
end;

function TCounts.Key(I: Integer): string;
begin
  Result := FKeys.Key(I);
end;

function TCounts.CountAt(I: Integer): Integer;
begin
  Result := FCounts[I];
end;

{ --- TPathMap --- }

constructor TPathMap.Create(U: TUnitInfo);
var
  I: Integer;
  R: TRoutineSym;
begin
  inherited Create;
  Collect(U.IntfSyms, '');
  Collect(U.ImplSyms, '');
  for I := 0 to U.ImplRoutines.Count - 1 do
  begin
    R := TRoutineSym(U.ImplRoutines[I]);
    if R.Owner is TRoutineSym then Continue;
    if R.ClassQual <> '' then Add(R.DeclStart, UpperCase(R.ClassQual + '.' + R.Name))
    else Add(R.DeclStart, UpperCase(R.Name));
  end;
  Sort;
end;

procedure TPathMap.Add(Ofs: Integer; const Path: string);
begin
  if FCount = Length(FOfs) then
  begin
    SetLength(FOfs, FCount * 2 + 64);
    SetLength(FPaths, Length(FOfs));
  end;
  FOfs[FCount] := Ofs;
  FPaths[FCount] := Path;
  Inc(FCount);
end;

procedure TPathMap.Collect(Tab: TSymTable; const Prefix: string);
var
  I: Integer;
  S: TSymbol;
  P: string;
begin
  if Tab = nil then Exit;
  for I := 0 to Tab.Count - 1 do
  begin
    S := Tab[I];
    if S.Kind in [skParam, skLocal, skLabel] then Continue;
    P := Prefix + UpperCase(S.Name);
    Add(S.DeclStart, P);
    if (S.Kind = skType) and (S.TypeDesc <> nil) and (S.TypeDesc.Sym = S) and (S.TypeDesc.Members <> nil) then
      Collect(S.TypeDesc.Members, P + '.');
  end;
end;
function TPathMap.Compare(I, J: Integer): Integer;
begin
  Result := FOfs[I] - FOfs[J];
end;

procedure TPathMap.Swap(I, J: Integer);
var
  T: Integer;
  S: string;
begin
  T := FOfs[I]; FOfs[I] := FOfs[J]; FOfs[J] := T;
  S := FPaths[I]; FPaths[I] := FPaths[J]; FPaths[J] := S;
end;

procedure TPathMap.Sort;
begin
  QuickSort(0, FCount - 1, Compare, Swap);
end;

function TPathMap.CompareSeek(Index: Integer): Integer;
begin
  Result := FOfs[Index] - FSeek;
end;

function TPathMap.PathAt(Ofs: Integer): string;
var
  I: Integer;
begin
  FSeek := Ofs;
  I := BinaryLast(FCount, CompareSeek);
  if (I >= 0) and (FOfs[I] = Ofs) then Result := FPaths[I] else Result := '';
end;

{ --- what declares --- }

{ the places of FileName's text that declare (the names of its declarations; those of its routines'
  implementations and forward declarations) or are a method's implementation's class ('TFoo' of
  'procedure TFoo.Bar'): no place that names a declaration. RT: the text's tokens }
function DeclPlaces(U: TUnitInfo; RT: TRawToks): TBits;
var
  Bits: TBits;

  procedure Mark(Ofs: Integer);
  begin
    if (Ofs >= 0) and (Ofs < Bits.Size) then Bits[Ofs] := True;
  end;

  procedure MarkTable(Tab: TSymTable);
  var
    I: Integer;
    S: TSymbol;
  begin
    if Tab = nil then Exit;
    for I := 0 to Tab.Count - 1 do
    begin
      S := Tab[I];
      Mark(S.DeclStart);
      if (S.Kind = skType) and (S.TypeDesc <> nil) and (S.TypeDesc.Sym = S) then MarkTable(S.TypeDesc.Members);
    end;
  end;

var
  I, K: Integer;
  R: TRoutineSym;
begin
  Bits := TBits.Create;
  Bits.Size := Length(RT.Src) + 1;
  MarkTable(U.IntfSyms);
  MarkTable(U.ImplSyms);
  for I := 0 to U.ImplRoutines.Count - 1 do
  begin
    R := TRoutineSym(U.ImplRoutines[I]);
    Mark(R.DeclStart);
    if (R.ClassQual = '') or (R.HeadStart <= 0) then Continue;
    K := RT.IndexAt(R.HeadStart);
    while (K >= 0) and (K < RT.N) and (RT.T[K].Start < R.DeclStart) do
    begin
      if RT.IsIdent(K) then Mark(RT.T[K].Start);
      Inc(K);
    end;
  end;
  Result := Bits;
end;

function LensPlaces(CI: TCodeInsight; const FileName, Source: string; Offset: Integer; Files: TStrings;
  Places: TList; Info: PCISymbolInfo): Boolean;
var
  Sym: TCISymbolInfo;
  Snap: TCISnapshot;
  Decl: TBits;
  I: Integer;
  P: TCIPlace;
  This: string;
begin
  Result := False;
  if not CI.SymbolPlaces(FileName, Source, Offset + 1, Files, Sym, Places) then Exit;
  if Info <> nil then Info^ := Sym;
  Snap := TCISnapshot.Create(CI, FileName, Source);
  Decl := DeclPlaces(Snap.Parsed, Snap.Tokens);
  try
    This := NormName(FileName);
    for I := Places.Count - 1 downto 0 do
    begin
      P := TCIPlace(Places[I]);
      if P.Decl or (NormName(P.FileName) = This) and (P.Start < Decl.Size) and Decl[P.Start] then
      begin
        P.Free;
        Places.Delete(I);
      end;
    end;
  finally
    Decl.Free;
    Snap.Free;
  end;
  Result := Places.Count > 0;
end;

{ --- TLensEntry, TLensCache --- }

destructor TLensEntry.Destroy;
begin
  UsesNames.Free;
  Counts.Free;
  Map.Free;
  inherited Destroy;
end;

constructor TLensCache.Create(CI: TCodeInsight);
begin
  inherited Create;
  FCI := CI;
  FEntries := TStringList.Create;
  FEntries.Sorted := True;
  FCopies := TDupWatch.Create(CI);
end;

destructor TLensCache.Destroy;
begin
  Clear;
  FCopies.Free;
  FEntries.Free;
  inherited Destroy;
end;

procedure TLensCache.Clear;
var
  I: Integer;
begin
  for I := 0 to FEntries.Count - 1 do FEntries.Objects[I].Free;
  FEntries.Clear;
  FCopies.Clear;
  FreeAndNil(FPass);
  FreeAndNil(FProject);
  FPassNorms := nil;
  FPassFile := '';
end;

{ a pass for This: the project's files now, each normalized once }
procedure TLensCache.StartPass(const This: string);
var
  I: Integer;
begin
  if FPass = nil then FPass := TStringList.Create else FPass.Clear;
  if FProject = nil then FProject := TStringList.Create else FProject.Clear;
  FProject.Sorted := False;
  if Assigned(OnFiles) then OnFiles(FPass);
  SetLength(FPassNorms, FPass.Count);
  for I := 0 to FPass.Count - 1 do
  begin
    FPassNorms[I] := NormName(FPass[I]);
    FProject.Add(FPassNorms[I]);
  end;
  FProject.Sorted := True;
  FPassFile := This;
  FNext := 0;
  FPassDone := False;
end;

{ the declarations of a unit of the project by their places, as code insight reads its text now: made again only
  when its stamp changed; nil when it cannot be read }
function TLensCache.MapOf(const Norm, FileName: string): TObject;
var
  E: TLensEntry;
  St, Src: string;
  U: TUnitInfo;
begin
  E := TLensEntry(Entry(Norm));
  if Assigned(OnStamp) then St := OnStamp(FileName) else St := '';
  if not E.MapRead or (St = '') or (E.MapStamp <> St) then
  begin
    FreeAndNil(E.Map);
    if FCI.ReadText(FileName, Src) then
    begin
      U := ParseText(FCI, FileName, Src);
      try
        E.Map := TPathMap.Create(U);
      finally
        U.Free;
      end;
    end;
    E.MapStamp := St;
    E.MapRead := True;
  end;
  Result := E.Map;
end;

function TLensCache.Entry(const Norm: string): TObject;
var
  I: Integer;
begin
  if not FEntries.Find(Norm, I) then
  begin
    Result := TLensEntry.Create;
    FEntries.AddObject(Norm, Result);
  end
  else
    Result := FEntries.Objects[I];
end;

{ the places of FileName's text that name a declaration of another unit of the project, by its path }
procedure TLensCache.CountFile(E: TObject; const FileName, Text: string);
var
  Names: TList;
  I, K, N: Integer;
  NU: TCINameUse;
  This, KF, LastKF, Path: string;
  Map: TPathMap;
  Counts: TStringList;
  KeyFiles: TInterner;         // the files of the keys as they write them, each looked at once ...
  Norms: array of string;      // ... normalized
  Maps: array of TPathMap;     // ... and their declarations' map (nil: not a unit of the project, or not read)
  Keys: TCounts;               // 'FILE|PATH' as counted here
begin
  Counts := NewCounts;
  Names := TList.Create;
  KeyFiles := TInterner.Create(16);
  Keys := TCounts.Create;
  try
    This := NormName(FileName);
    LastKF := #0;
    Map := nil;
    K := -1;
    if FCI.NameUses(FileName, Text, 0, Length(Text), Names) then
      for I := 0 to Names.Count - 1 do
      begin
        NU := TCINameUse(Names[I]);
        if NU.Key = '' then Continue;
        KF := KeyFile(NU.Key);
        if KF = '' then Continue;
        if KF <> LastKF then
        begin
          LastKF := KF;
          N := KeyFiles.Count;
          K := KeyFiles.Id(KF);
          if K = N then
          begin
            if K >= Length(Norms) then
            begin
              SetLength(Norms, K * 2 + 8);
              SetLength(Maps, Length(Norms));
            end;
            Norms[K] := NormName(KF);
            Maps[K] := nil;
            if (Norms[K] <> This) and (FProject.IndexOf(Norms[K]) >= 0) then Maps[K] := TPathMap(MapOf(Norms[K], KF));
          end;
          Map := Maps[K];
        end;
        if Map = nil then Continue;
        Path := Map.PathAt(KeyOffset(NU.Key));
        if Path = '' then Continue;
        Keys.Add(Norms[K] + '|' + Path);
      end;
    { into the sorted list, each key once with its count }
    for N := 0 to Keys.Count - 1 do AddCount(Counts, Keys.Key(N), Keys.CountAt(N));
    TLensEntry(E).Counts.Free;
    TLensEntry(E).Counts := Counts;
    Counts := nil;
  finally
    Keys.Free;
    KeyFiles.Free;
    Counts.Free;
    FreeObjects(Names);
    Names.Free;
  end;
end;

function TLensCache.Step(const FileName: string; Budget: Cardinal): Boolean;
var
  I, J, Done: Integer;
  T0: Cardinal;
  This, Target, Norm, St, Text: string;
  E: TLensEntry;
  U: TUnitInfo;
begin
  Result := False;
  T0 := GetTickCount;
  This := NormName(FileName);
  { other defines (the project's conditionals changed): what the units use and name may be other code }
  if FCI.DefinesText <> FDefines then
  begin
    Clear;
    FDefines := FCI.DefinesText;
  end;
  if (FPass = nil) or FPassDone or (FPassFile <> This) then StartPass(This);
  Target := UnitOfFile(FileName);
  Done := 0;
  while FNext < FPass.Count do
  begin
    if (Done > 0) and (GetTickCount - T0 >= Budget) then Exit;
    I := FNext;
    Inc(FNext);                  // on, also when the file raises
    Inc(Done);
    Norm := FPassNorms[I];
    if Norm = This then Continue;
    if Assigned(OnStamp) then St := OnStamp(FPass[I]) else St := '';
    E := TLensEntry(Entry(Norm));
    Text := '';
    if (E.Stamp <> St) or (St = '') or (E.UsesNames = nil) then
    begin
      FreeAndNil(E.Counts);
      FreeAndNil(E.UsesNames);
      E.UsesNames := NewCounts;
      E.Stamp := St;
      if FCI.ReadText(FPass[I], Text) then
      begin
        U := ParseText(FCI, FPass[I], Text);
        try
          for J := 0 to U.IntfUses.Count - 1 do E.UsesNames.Add(UpperCase(U.IntfUses[J]));
          for J := 0 to U.ImplUses.Count - 1 do E.UsesNames.Add(UpperCase(U.ImplUses[J]));
        finally
          U.Free;
        end;
      end;
    end;
    if (E.Counts = nil) and (E.UsesNames.IndexOf(Target) >= 0) then
    begin
      if (Text <> '') or FCI.ReadText(FPass[I], Text) then CountFile(E, FPass[I], Text)
      else E.Counts := NewCounts;
    end;
  end;
  { then the copies of the routines, in what is left of the time }
  T0 := GetTickCount - T0;
  if T0 >= Budget then Budget := 0 else Budget := Budget - T0;
  FCopies.OnStamp := OnStamp;
  if not FCopies.Step(FPass, Budget) then Exit;
  FPassDone := True;
  Result := True;
end;

procedure TLensCache.UserFiles(const FileName: string; Files: TStrings);
var
  I, K: Integer;
  Target, This: string;
begin
  Files.Clear;
  Files.Add(FileName);
  This := NormName(FileName);
  { the files of the pass for it (the step said True with them), else the project's now }
  if (FPass = nil) or (FPassFile <> This) then StartPass(This);
  Target := UnitOfFile(FileName);
  for I := 0 to FPass.Count - 1 do
    if (FPassNorms[I] <> This) and FEntries.Find(FPassNorms[I], K) and
      (TLensEntry(FEntries.Objects[K]).UsesNames <> nil) and
      (TLensEntry(FEntries.Objects[K]).UsesNames.IndexOf(Target) >= 0) then
      Files.Add(FPass[I]);
end;

function TLensCache.Lenses(const FileName, Source: string): TLensResult;
var
  Snap: TCISnapshot;
begin
  Snap := TCISnapshot.Create(FCI, FileName, Source);
  try
    Result := LensesIn(Snap);
  finally
    Snap.Free;
  end;
end;

function TLensCache.LensesIn(Snap: TCISnapshot): TLensResult;
var
  U: TUnitInfo;
  Map: TPathMap;
  Decl: TBits;
  Names: TList;
  Own: TCounts;                // the paths this text names (upper case, as the map has them)
  KeyFiles: TExpandedNames;    // the files of the keys expanded
  Users: TList;
  Res: TLensResult;
  This, Target: string;
  I: Integer;

  procedure AddLens(Kind: TLensKind; S: TSymbol; Ofs: Integer; Routine: Boolean = False);
  var
    Path: string;
    J, Refs, Col: Integer;
  begin
    Path := Map.PathAt(S.DeclStart);
    if Path = '' then Exit;
    Refs := Own.CountOf(Path);
    for J := 0 to Users.Count - 1 do Inc(Refs, CountOf(TLensEntry(Users[J]).Counts, This + '|' + Path));
    if Res.Count = Length(Res.Kinds) then
    begin
      SetLength(Res.Kinds, Res.Count * 2 + 32);
      SetLength(Res.Names, Length(Res.Kinds));
      SetLength(Res.Offsets, Length(Res.Kinds));
      SetLength(Res.Lines, Length(Res.Kinds));
      SetLength(Res.Refs, Length(Res.Kinds));
      SetLength(Res.Routines, Length(Res.Kinds));
      SetLength(Res.Notes, Length(Res.Kinds));
    end;
    Res.Kinds[Res.Count] := Kind;
    Res.Names[Res.Count] := S.Name;
    Res.Offsets[Res.Count] := S.DeclStart;
    Res.Lines[Res.Count] := U.LineOfOffset(Ofs, Col) - 1;
    Res.Refs[Res.Count] := Refs;
    Res.Routines[Res.Count] := Routine;
    if Routine then Res.Notes[Res.Count] := FCopies.NoteOf(Snap.FileName, S.DeclStart);
    Inc(Res.Count);
  end;

  procedure AddTable(Tab: TSymTable);
  var
    J, K, Col: Integer;
    S, M: TSymbol;
  begin
    for J := 0 to Tab.Count - 1 do
    begin
      S := Tab[J];
      case S.Kind of
        skConst, skResStr, skVar:
          AddLens(lkEnd, S, S.DeclStart);
        skType:
          begin
            if (S.TypeDesc <> nil) and (S.TypeDesc.Sym = S) and S.TypeDesc.IsForward then Continue;
            { a class, record, object or interface - or a type written over several lines - on a line above it;
              another (an alias, a pointer, a subrange, a set, a procedure type, an enum) at its line's end, as a
              constant }
            if (S.TypeDesc <> nil) and (S.TypeDesc.Kind in [tyClass, tyObject, tyRecord, tyInterface]) or
              (U.LineOfOffset(S.DeclStart, Col) <> U.LineOfOffset(S.FullEnd - 1, Col)) then
              AddLens(lkAbove, S, S.DeclStart)
            else
              AddLens(lkEnd, S, S.DeclStart);
            if (S.TypeDesc <> nil) and (S.TypeDesc.Sym = S) and (S.TypeDesc.Members <> nil) and
              (S.TypeDesc.Kind in [tyClass, tyObject, tyRecord]) then
              for K := 0 to S.TypeDesc.Members.Count - 1 do
              begin
                M := S.TypeDesc.Members[K];
                if M.Kind in [skField, skProperty] then AddLens(lkEnd, M, M.DeclStart);
              end;
          end;
      end;
    end;
  end;

  procedure SortLenses;
  var
    J, K, N: Integer;
    Kd: TLensKind;
    Nm, No: string;
    O, L, R: Integer;
    Ro: Boolean;
  begin
    N := Res.Count;
    for J := 1 to N - 1 do
    begin
      Kd := Res.Kinds[J]; Nm := Res.Names[J]; O := Res.Offsets[J]; L := Res.Lines[J]; R := Res.Refs[J];
      Ro := Res.Routines[J];
      No := Res.Notes[J];
      K := J;
      while (K > 0) and (Res.Offsets[K - 1] > O) do
      begin
        Res.Kinds[K] := Res.Kinds[K - 1]; Res.Names[K] := Res.Names[K - 1]; Res.Offsets[K] := Res.Offsets[K - 1];
        Res.Lines[K] := Res.Lines[K - 1]; Res.Refs[K] := Res.Refs[K - 1]; Res.Routines[K] := Res.Routines[K - 1];
        Res.Notes[K] := Res.Notes[K - 1];
        Dec(K);
      end;
      Res.Kinds[K] := Kd; Res.Names[K] := Nm; Res.Offsets[K] := O; Res.Lines[K] := L; Res.Refs[K] := R;
      Res.Routines[K] := Ro;
      Res.Notes[K] := No;
    end;
  end;

var
  NU: TCINameUse;
  R: TRoutineSym;
  Path, LastKF: string;
  LastIn: Boolean;
begin
  Result := nil;
  U := Snap.Parsed;
  Map := TPathMap.Create(U);
  Decl := DeclPlaces(U, Snap.Tokens);
  Own := TCounts.Create;
  KeyFiles := TExpandedNames.Create;
  Users := TList.Create;
  Res := TLensResult.Create;
  try
    Names := Snap.Names;
    if Names = nil then Exit;
    This := NormName(Snap.FileName);
    Target := UnitOfFile(Snap.FileName);
    { this text's places }
    LastKF := #0;
    LastIn := False;
    for I := 0 to Names.Count - 1 do
    begin
      NU := TCINameUse(Names[I]);
      if (NU.Key = '') or (NU.Start < Decl.Size) and Decl[NU.Start] then Continue;
      if KeyFile(NU.Key) <> LastKF then
      begin
        LastKF := KeyFile(NU.Key);
        LastIn := (LastKF <> '') and (UpperCase(KeyFiles.Expand(LastKF)) = This);
      end;
      if not LastIn then Continue;
      Path := Map.PathAt(KeyOffset(NU.Key));
      if Path = '' then Continue;
      Own.Add(Path);
    end;
    { the counted units that use it }
    for I := 0 to FEntries.Count - 1 do
      if (FEntries[I] <> This) and (TLensEntry(FEntries.Objects[I]).Counts <> nil) and
        (TLensEntry(FEntries.Objects[I]).UsesNames <> nil) and
        (TLensEntry(FEntries.Objects[I]).UsesNames.IndexOf(Target) >= 0) then
        Users.Add(FEntries.Objects[I]);
    { the lenses: the routines and methods where they are implemented, the types, the members and values }
    for I := 0 to U.ImplRoutines.Count - 1 do
    begin
      R := TRoutineSym(U.ImplRoutines[I]);
      if (R.Owner is TRoutineSym) or (R.Name = '') then Continue;
      if R.HeadStart > 0 then AddLens(lkAbove, R, R.HeadStart, True) else AddLens(lkAbove, R, R.DeclStart, True);
    end;
    AddTable(U.IntfSyms);
    AddTable(U.ImplSyms);
    SortLenses;
    Result := Res;
    Res := nil;
  finally
    Res.Free;
    Users.Free;
    KeyFiles.Free;
    Own.Free;
    Decl.Free;
    Map.Free;
  end;
end;

end.
