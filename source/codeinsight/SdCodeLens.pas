{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdCodeLens;

{ D7 Studio - Code Lens: how many places name each declaration of a unit - its routines and methods (counted
  where they are implemented), its types, its classes' and records' fields and properties, its constants and
  variables -, in the unit itself and in the project's units that use it.
  A declaration is known by its path - 'TFOO.BAR' -, not by its place: the counts of another unit
  (TLensCache) stay right while the unit is edited. A routine's overloads share their count: code insight
  takes a call for its first overload, whatever its arguments. Neither a
  declaration's own name, a routine's implementation's or forward declaration's, nor the class of a method's
  implementation heading counts as a place that names it. }

{$Q-,R-,B-,H+}

interface

uses
  Windows, SysUtils, Classes, Types, SdPasParser, SdCodeInsight;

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
  end;

  { a unit's declarations by their places: offset -> path ('TFOO.BAR', 'HELPER'; the implementations of
    its routines and methods too, but not those of nested routines) }
  TPathMap = class
  private
    FOfs: TIntegerDynArray;
    FPaths: TStringDynArray;
    FCount: Integer;
    procedure Add(Ofs: Integer; const Path: string);
    procedure Collect(Tab: TSymTable; const Prefix: string);
    procedure Sort;
  public
    constructor Create(U: TUnitInfo);
    function PathAt(Ofs: Integer): string;   // '': no declaration begins there
  end;

  { a file's stamp - it is the same while its text is (the open page's version, the file's age) }
  TLensStampFunc = function(const FileName: string): string of object;
  { the files of the project group (the units the counts may come from) }
  TLensFilesProc = procedure(Files: TStrings) of object;

  { the counts of the project's units, kept while their texts stay the same: what each unit uses, and the
    places of each in which code insight finds another unit's declaration ('FILE|PATH' -> how many), the
    latter for the units that use a unit whose lenses are wanted }
  TLensCache = class
  private
    FCI: TCodeInsight;
    FEntries: TStringList;       // the files normalized, sorted; Objects: TLensEntry
    function Entry(const Norm: string): TObject;
    procedure CountFile(E: TObject; const FileName, Text: string; Project: TStrings);
  public
    OnFiles: TLensFilesProc;
    OnStamp: TLensStampFunc;
    constructor Create(CI: TCodeInsight);
    destructor Destroy; override;
    procedure Clear;
    { a step towards FileName's lenses: the project's units read and counted, as far as Budget ms allow
      (one unit at least). True: every unit that uses FileName's has been counted }
    function Step(const FileName: string; Budget: Cardinal): Boolean;
    { FileName's text's lenses with the counts at hand (after Step said True); nil when it cannot be read }
    function Lenses(const FileName, Source: string): TLensResult;
    { the project's units that use FileName's (counted or not), FileName first }
    procedure UserFiles(const FileName: string; Files: TStrings);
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
  SdPasLex, SdRefactor;

type
  TLensEntry = class
  public
    Stamp: string;
    UsesNames: TStringList;      // the units it uses, upper case, sorted
    Counts: TStringList;         // 'FILE|PATH' sorted, Objects: how many; nil: not counted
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

{ a sorted list of counts: Key one more }
procedure AddCount(L: TStringList; const Key: string);
var
  I: Integer;
begin
  if L.Find(Key, I) then L.Objects[I] := TObject(Integer(L.Objects[I]) + 1)
  else L.AddObject(Key, TObject(1));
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
procedure TPathMap.Sort;

  procedure QSort(L, R: Integer);
  var
    I, J, P, T: Integer;
    S: string;
  begin
    repeat
      I := L;
      J := R;
      P := FOfs[(L + R) shr 1];
      repeat
        while FOfs[I] < P do Inc(I);
        while FOfs[J] > P do Dec(J);
        if I <= J then
        begin
          T := FOfs[I]; FOfs[I] := FOfs[J]; FOfs[J] := T;
          S := FPaths[I]; FPaths[I] := FPaths[J]; FPaths[J] := S;
          Inc(I);
          Dec(J);
        end;
      until I > J;
      if L < J then QSort(L, J);
      L := I;
    until I >= R;
  end;

begin
  if FCount > 1 then QSort(0, FCount - 1);
end;

function TPathMap.PathAt(Ofs: Integer): string;
var
  Lo, Hi, M: Integer;
begin
  Result := '';
  Lo := 0;
  Hi := FCount - 1;
  while Lo <= Hi do
  begin
    M := (Lo + Hi) div 2;
    if FOfs[M] < Ofs then Lo := M + 1
    else if FOfs[M] > Ofs then Hi := M - 1
    else
    begin
      Result := FPaths[M];
      Exit;
    end;
  end;
end;

{ --- what declares --- }

{ the places of FileName's text that declare (the names of its declarations; those of its routines'
  implementations and forward declarations) or are a method's implementation's class ('TFoo' of
  'procedure TFoo.Bar'): no place that names a declaration }
function DeclPlaces(U: TUnitInfo; const Src: string): TBits;
var
  Bits: TBits;
  RT: TRawToks;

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
  Bits.Size := Length(Src) + 1;
  RT := TRawToks.Create(Src, False);
  try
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
  finally
    RT.Free;
  end;
  Result := Bits;
end;

function LensPlaces(CI: TCodeInsight; const FileName, Source: string; Offset: Integer; Files: TStrings;
  Places: TList; Info: PCISymbolInfo): Boolean;
var
  Sym: TCISymbolInfo;
  U: TUnitInfo;
  Decl: TBits;
  I: Integer;
  P: TCIPlace;
  This: string;
begin
  Result := False;
  if not CI.SymbolPlaces(FileName, Source, Offset + 1, Files, Sym, Places) then Exit;
  if Info <> nil then Info^ := Sym;
  U := ParseText(CI, FileName, Source);
  Decl := DeclPlaces(U, Source);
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
    U.Free;
  end;
  Result := Places.Count > 0;
end;

{ --- TLensEntry, TLensCache --- }

destructor TLensEntry.Destroy;
begin
  UsesNames.Free;
  Counts.Free;
  inherited Destroy;
end;

constructor TLensCache.Create(CI: TCodeInsight);
begin
  inherited Create;
  FCI := CI;
  FEntries := TStringList.Create;
  FEntries.Sorted := True;
end;

destructor TLensCache.Destroy;
begin
  Clear;
  FEntries.Free;
  inherited Destroy;
end;

procedure TLensCache.Clear;
var
  I: Integer;
begin
  for I := 0 to FEntries.Count - 1 do FEntries.Objects[I].Free;
  FEntries.Clear;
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
procedure TLensCache.CountFile(E: TObject; const FileName, Text: string; Project: TStrings);
var
  Names, Maps: TList;
  MapFiles: TStringList;
  I, K: Integer;
  NU: TCINameUse;
  This, KF, LastKF, LastNorm, Path, Src: string;
  Map: TPathMap;
  U: TUnitInfo;
  Counts: TStringList;
begin
  Counts := NewCounts;
  Names := TList.Create;
  Maps := TList.Create;
  MapFiles := TStringList.Create;
  try
    This := NormName(FileName);
    LastKF := #0;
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
          LastNorm := NormName(KF);
        end;
        if (LastNorm = This) or (Project.IndexOf(LastNorm) < 0) then Continue;
        { the declarations of that unit by their places, as code insight reads its text now }
        K := MapFiles.IndexOf(LastNorm);
        if K < 0 then
        begin
          Map := nil;
          if FCI.ReadText(KF, Src) then
          begin
            U := ParseText(FCI, KF, Src);
            try
              Map := TPathMap.Create(U);
            finally
              U.Free;
            end;
          end;
          K := MapFiles.Add(LastNorm);
          Maps.Add(Map);
        end;
        Map := TPathMap(Maps[K]);
        if Map = nil then Continue;
        Path := Map.PathAt(KeyOffset(NU.Key));
        if Path <> '' then AddCount(Counts, LastNorm + '|' + Path);
      end;
    TLensEntry(E).Counts.Free;
    TLensEntry(E).Counts := Counts;
    Counts := nil;
  finally
    Counts.Free;
    for I := 0 to Maps.Count - 1 do TObject(Maps[I]).Free;
    Maps.Free;
    MapFiles.Free;
    FreeObjects(Names);
    Names.Free;
  end;
end;

function TLensCache.Step(const FileName: string; Budget: Cardinal): Boolean;
var
  Files, Project: TStringList;
  I, J: Integer;
  T0: Cardinal;
  This, Target, Norm, St, Text: string;
  E: TLensEntry;
  U: TUnitInfo;
  Worked: Boolean;

  function TimeUp: Boolean;
  begin
    Result := Worked and (GetTickCount - T0 >= Budget);
  end;

begin
  Result := False;
  T0 := GetTickCount;
  Worked := False;
  Files := TStringList.Create;
  Project := TStringList.Create;
  try
    if Assigned(OnFiles) then OnFiles(Files);
    for I := 0 to Files.Count - 1 do Project.Add(NormName(Files[I]));
    Project.Sorted := True;
    This := NormName(FileName);
    Target := UnitOfFile(FileName);
    for I := 0 to Files.Count - 1 do
    begin
      Norm := NormName(Files[I]);
      if Norm = This then Continue;
      if Assigned(OnStamp) then St := OnStamp(Files[I]) else St := '';
      E := TLensEntry(Entry(Norm));
      Text := '';
      if (E.Stamp <> St) or (St = '') or (E.UsesNames = nil) then
      begin
        if TimeUp then Exit;
        Worked := True;
        FreeAndNil(E.Counts);
        FreeAndNil(E.UsesNames);
        E.UsesNames := NewCounts;
        E.Stamp := St;
        if FCI.ReadText(Files[I], Text) then
        begin
          U := ParseText(FCI, Files[I], Text);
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
        if TimeUp then Exit;
        Worked := True;
        if (Text <> '') or FCI.ReadText(Files[I], Text) then CountFile(E, Files[I], Text, Project)
        else E.Counts := NewCounts;
      end;
    end;
    Result := True;
  finally
    Project.Free;
    Files.Free;
  end;
end;

procedure TLensCache.UserFiles(const FileName: string; Files: TStrings);
var
  All: TStringList;
  I, K: Integer;
  Target, This: string;
begin
  Files.Clear;
  Files.Add(FileName);
  All := TStringList.Create;
  try
    if Assigned(OnFiles) then OnFiles(All);
    Target := UnitOfFile(FileName);
    This := NormName(FileName);
    for I := 0 to All.Count - 1 do
      if (NormName(All[I]) <> This) and FEntries.Find(NormName(All[I]), K) and
        (TLensEntry(FEntries.Objects[K]).UsesNames <> nil) and
        (TLensEntry(FEntries.Objects[K]).UsesNames.IndexOf(Target) >= 0) then
        Files.Add(All[I]);
  finally
    All.Free;
  end;
end;

function TLensCache.Lenses(const FileName, Source: string): TLensResult;
var
  U: TUnitInfo;
  Map: TPathMap;
  Decl: TBits;
  Names: TList;
  Own: TStringList;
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
    Refs := CountOf(Own, Path);
    for J := 0 to Users.Count - 1 do Inc(Refs, CountOf(TLensEntry(Users[J]).Counts, This + '|' + Path));
    if Res.Count = Length(Res.Kinds) then
    begin
      SetLength(Res.Kinds, Res.Count * 2 + 32);
      SetLength(Res.Names, Length(Res.Kinds));
      SetLength(Res.Offsets, Length(Res.Kinds));
      SetLength(Res.Lines, Length(Res.Kinds));
      SetLength(Res.Refs, Length(Res.Kinds));
      SetLength(Res.Routines, Length(Res.Kinds));
    end;
    Res.Kinds[Res.Count] := Kind;
    Res.Names[Res.Count] := S.Name;
    Res.Offsets[Res.Count] := S.DeclStart;
    Res.Lines[Res.Count] := U.LineOfOffset(Ofs, Col) - 1;
    Res.Refs[Res.Count] := Refs;
    Res.Routines[Res.Count] := Routine;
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
    Nm: string;
    O, L, R: Integer;
    Ro: Boolean;
  begin
    N := Res.Count;
    for J := 1 to N - 1 do
    begin
      Kd := Res.Kinds[J]; Nm := Res.Names[J]; O := Res.Offsets[J]; L := Res.Lines[J]; R := Res.Refs[J];
      Ro := Res.Routines[J];
      K := J;
      while (K > 0) and (Res.Offsets[K - 1] > O) do
      begin
        Res.Kinds[K] := Res.Kinds[K - 1]; Res.Names[K] := Res.Names[K - 1]; Res.Offsets[K] := Res.Offsets[K - 1];
        Res.Lines[K] := Res.Lines[K - 1]; Res.Refs[K] := Res.Refs[K - 1]; Res.Routines[K] := Res.Routines[K - 1];
        Dec(K);
      end;
      Res.Kinds[K] := Kd; Res.Names[K] := Nm; Res.Offsets[K] := O; Res.Lines[K] := L; Res.Refs[K] := R;
      Res.Routines[K] := Ro;
    end;
  end;

var
  NU: TCINameUse;
  R: TRoutineSym;
  Path, LastKF: string;
  LastIn: Boolean;
begin
  Result := nil;
  U := ParseText(FCI, FileName, Source);
  Map := TPathMap.Create(U);
  Decl := DeclPlaces(U, Source);
  Names := TList.Create;
  Own := NewCounts;
  Users := TList.Create;
  Res := TLensResult.Create;
  try
    if not FCI.NameUses(FileName, Source, 0, Length(Source), Names) then Exit;
    This := NormName(FileName);
    Target := UnitOfFile(FileName);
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
        LastIn := (LastKF <> '') and (NormName(LastKF) = This);
      end;
      if not LastIn then Continue;
      Path := Map.PathAt(KeyOffset(NU.Key));
      if Path <> '' then AddCount(Own, Path);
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
    Own.Free;
    FreeObjects(Names);
    Names.Free;
    Decl.Free;
    Map.Free;
    U.Free;
  end;
end;

end.
