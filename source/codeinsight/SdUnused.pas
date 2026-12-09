{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdUnused;

{ D6 Studio - Error Insight's hints: the code of a unit nothing uses, drawn faded in the code editor.
  - the units of its uses clauses that Clean Uses would take out (SdRefactorClean: not those that bring
    start-up code or a resource into a program), not Delphi's own;
  - the local variables of its routines never named, or only assigned (a value nothing reads);
  - the private fields, methods and properties of its classes the unit never names (not a virtual,
    dynamic, overriding or message method, nor a method of a class that implements interfaces);
  - the routines only its implementation declares that nothing in it names - nested routines too.
  A name counts as used wherever code insight does not know what a place of its spelling names: no hint
  is ever given for code that is used. The caller asks only for a text without errors. }

{$Q-,R-,B-,H+}

interface

uses
  SysUtils, Classes, SdPasLex, SdPasParser, SdCodeInsight;

type
  TUnusedKind = (ukUnit, ukVariable, ukValue, ukMember, ukRoutine);
  TUnusedKinds = array of TUnusedKind;

  { the hints of a text: Hints (in the text's order, each at the name where it is declared) with their
    Kinds; the faded ranges - FadeStarts / FadeLens, the hint each belongs to FadeHints }
  TUnusedResult = class
  public
    Hints: TCIErrors;
    Kinds: TUnusedKinds;
    Count: Integer;
    FadeStarts, FadeLens, FadeHints: array of Integer;
    FadeCount: Integer;
    { the units the hints say are not used, into Units }
    procedure UnitNames(Units: TStrings);
  end;

const
  { the hints' messages - Delphi 6's compiler's where it has one }
  SUnusedUnit = 'Unit ''%s'' is not used';
  SUnusedVariable = 'Variable ''%s'' is declared but never used in ''%s''';
  SUnusedValue = 'Value assigned to ''%s'' never used';
  SUnusedMember = 'Private symbol ''%s'' declared but never used';
  SUnusedRoutine = 'Routine ''%s'' is declared but never used';

{ the hints of FileName's text Source; Files - the projects, whose programs say whether a unit's start-up
  code would leave them (nil: the unit alone); StdDir - a folder whose units get no hint of their own (Delphi's:
  its RTL, VCL and packages). nil when code insight could not read the text }
function FindUnused(CI: TCodeInsight; const FileName, Source: string; Files: TStrings;
  const StdDir: string = ''): TUnusedResult;
{ ... of the text of a snapshot, with what the snapshot has made of it already }
function FindUnusedIn(Snap: TCISnapshot; Files: TStrings; const StdDir: string = ''): TUnusedResult;

{ the kind of a hint by its message; False: no hint of this unit's }
function UnusedKindOf(const Msg: string; out Kind: TUnusedKind; out Name: string): Boolean;

implementation

uses
  StrUtils, Contnrs, SdRefactor, SdRefactorClean, SdHash;

type
  { a declaration that may be unused }
  TCand = class
  public
    Kind: TUnusedKind;
    Sym: TSymbol;
    Name, Routine: string;     // Routine: a local variable's routine, as the compiler names it
    ScopeA, ScopeB: Integer;   // where its uses can be
    ClassA, ClassB: Integer;   // a member's: its class's declaration, where a place of its name is a use (a property's
                               // read, write, stored ... whatever code insight finds there)
    Own: array of Integer;     // the places of its name that declare it (code insight's keys name one of them)
    UseCount, WriteCount: Integer;  // the places that name it; those that assign it (X := ...)
    Fades: array of Integer;   // its faded ranges: start, length ...
    procedure AddOwn(Ofs: Integer);
    procedure AddFade(A, B: Integer);
    procedure AddHeading(S: TSymbol);
    function IsOwn(Ofs: Integer): Boolean;
  end;

procedure TCand.AddOwn(Ofs: Integer);
begin
  SetLength(Own, Length(Own) + 1);
  Own[High(Own)] := Ofs;
end;

procedure TCand.AddFade(A, B: Integer);
begin
  if B <= A then Exit;
  SetLength(Fades, Length(Fades) + 2);
  Fades[High(Fades) - 1] := A;
  Fades[High(Fades)] := B - A;
end;

{ S declares it too (a routine's implementation or forward declaration; its own declaration): S's name is
  no use of it, S's heading - a property's declaration - is faded }
procedure TCand.AddHeading(S: TSymbol);
begin
  if not IsOwn(S.DeclStart) then AddOwn(S.DeclStart);
  if (S is TRoutineSym) and (TRoutineSym(S).HeadStart > 0) then AddFade(TRoutineSym(S).HeadStart, S.FullEnd)
  else AddFade(S.DeclStart, S.FullEnd);
end;

function TCand.IsOwn(Ofs: Integer): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to High(Own) do
    if Own[I] = Ofs then Exit;
  Result := False;
end;

type
  { the candidates of one name: those whose uses can be anywhere in the text (Wide), and those of a routine's
    text (Narrow: locals, nested routines) by where their scopes begin, with the furthest end of the scopes up to
    each (MaxEnd) - a place of the name looks only at the narrow ones whose scope may hold it }
  TCandList = class
  private
    FSeek: Integer;            // the offset LastBefore looks for
    function CompareSeek(Index: Integer): Integer;
  public
    Wide, Narrow: TList;
    MaxEnd: array of Integer;
    constructor Create;
    destructor Destroy; override;
    procedure Add(C: TCand);
    procedure Prepare;
    function Compare(I, J: Integer): Integer;
    procedure Swap(I, J: Integer);
    { the narrow candidates whose scope may hold Ofs: indexes 0 .. Result, from Result down while
      MaxEnd > Ofs (-1: none) }
    function LastBefore(Ofs: Integer): Integer;
  end;

constructor TCandList.Create;
begin
  inherited Create;
  Wide := TList.Create;
  Narrow := TList.Create;
end;

destructor TCandList.Destroy;
begin
  Narrow.Free;
  Wide.Free;
  inherited Destroy;
end;

procedure TCandList.Add(C: TCand);
begin
  if C.ScopeA > 0 then Narrow.Add(C) else Wide.Add(C);
end;

function TCandList.Compare(I, J: Integer): Integer;
begin
  Result := TCand(Narrow[I]).ScopeA - TCand(Narrow[J]).ScopeA;
end;

procedure TCandList.Swap(I, J: Integer);
begin
  Narrow.Exchange(I, J);
end;

procedure TCandList.Prepare;
var
  I, M: Integer;
begin
  QuickSort(0, Narrow.Count - 1, Compare, Swap);
  SetLength(MaxEnd, Narrow.Count);
  M := 0;
  for I := 0 to Narrow.Count - 1 do
  begin
    if TCand(Narrow[I]).ScopeB > M then M := TCand(Narrow[I]).ScopeB;
    MaxEnd[I] := M;
  end;
end;

function TCandList.CompareSeek(Index: Integer): Integer;
begin
  Result := TCand(Narrow[Index]).ScopeA - FSeek;
end;

function TCandList.LastBefore(Ofs: Integer): Integer;
begin
  FSeek := Ofs;
  Result := BinaryLast(Narrow.Count, CompareSeek);
end;


procedure TUnusedResult.UnitNames(Units: TStrings);
var
  I: Integer;
  K: TUnusedKind;
  Name: string;
begin
  for I := 0 to Count - 1 do
    if (Kinds[I] = ukUnit) and UnusedKindOf(Hints[I].Msg, K, Name) then Units.Add(Name);
end;

function UnusedKindOf(const Msg: string; out Kind: TUnusedKind; out Name: string): Boolean;
const
  Formats: array[TUnusedKind] of string = (SUnusedUnit, SUnusedVariable, SUnusedValue, SUnusedMember,
    SUnusedRoutine);
var
  K: TUnusedKind;
  Head, Tail: string;
  P, Q: Integer;
begin
  Result := False;
  for K := Low(K) to High(K) do
  begin
    P := Pos('%s', Formats[K]);
    Head := Copy(Formats[K], 1, P - 1);
    Tail := Copy(Formats[K], P + 2, MaxInt);
    Q := Pos('%s', Tail);
    if Q > 0 then Tail := Copy(Tail, 1, Q - 1);
    if (Copy(Msg, 1, Length(Head)) <> Head) then Continue;
    Name := Copy(Msg, Length(Head) + 1, MaxInt);
    Q := Pos(Tail, Name);
    if Q <= 1 then Continue;
    Name := Copy(Name, 1, Q - 1);
    Kind := K;
    Result := True;
    Exit;
  end;
end;

{ the text has the word W (any case) between A and B }
function HasWord(const Src, W: string; A, B: Integer): Boolean;
var
  S: string;
  P: Integer;
begin
  S := LowerCase(Copy(Src, A + 1, B - A));
  P := Pos(W, S);
  Result := (P > 0) and ((P = 1) or not (S[P - 1] in ['A'..'Z', 'a'..'z', '0'..'9', '_'])) and
    ((P + Length(W) > Length(S)) or not (S[P + Length(W)] in ['A'..'Z', 'a'..'z', '0'..'9', '_']));
end;

{ the text has the directive $Short (or $Short + Rest) with a file name: not a switch (+, -) }
function HasFileDirective(const Src, Short, Rest: string): Boolean;
var
  U: string;
  P, Q: Integer;
begin
  Result := False;
  U := UpperCase(Src);
  P := Pos('$' + Short, U);
  while P > 0 do
  begin
    if (P > 1) and (U[P - 1] in ['{', '*']) then
    begin
      Q := P + 1 + Length(Short);
      if Copy(U, Q, Length(Rest)) = Rest then Inc(Q, Length(Rest));
      if (Q <= Length(U)) and (U[Q] in [' ', #9]) then
      begin
        while (Q <= Length(U)) and (U[Q] in [' ', #9]) do Inc(Q);
        if (Q <= Length(U)) and not (U[Q] in ['+', '-', '}']) then
        begin
          Result := True;
          Exit;
        end;
      end;
    end;
    P := PosEx('$' + Short, U, P + 1 + Length(Short));
  end;
end;

{ the text includes a file - the directive $I or $INCLUDE with a file name, not the switches $I+ and
  $I- -: what that file declares and names, code insight does not see }
function HasInclude(const Src: string): Boolean;
begin
  Result := HasFileDirective(Src, 'I', 'NCLUDE');
end;

{ the text links an object file - $L or $LINK with a file name, not the switches $L+ and $L- -: its
  code may call the unit's routines }
function HasLink(const Src: string): Boolean;
begin
  Result := HasFileDirective(Src, 'L', 'INK');
end;

{ the first routine named Name of Tab - Forward: declared forward -; nil none }
function FindRoutine(Tab: TSymTable; const Name: string; Forward: Boolean): TSymbol;
begin
  Result := Tab.Find(Name);
  while (Result <> nil) and not ((Result.Kind = skRoutine) and (not Forward or (sfForward in Result.Flags))) do
    Result := Tab.FindNext(Result);
end;

{ the class implements interfaces: its methods may be what an interface's are mapped to }
function HasInterfaces(D: TTypeDesc): Boolean;
var
  I: Integer;
  A: string;
begin
  Result := (D.Ancestors <> nil) and (D.Ancestors.Count > 1);
  if Result or (D.Ancestors = nil) then Exit;
  for I := 0 to D.Ancestors.Count - 1 do
  begin
    A := D.Ancestors[I];
    if (Length(A) > 1) and (A[1] = 'I') and (A[2] in ['A'..'Z']) then Result := True;
  end;
end;

function FindUnused(CI: TCodeInsight; const FileName, Source: string; Files: TStrings;
  const StdDir: string = ''): TUnusedResult;
var
  Snap: TCISnapshot;
begin
  Snap := TCISnapshot.Create(CI, FileName, Source);
  try
    Result := FindUnusedIn(Snap, Files, StdDir);
  finally
    Snap.Free;
  end;
end;

function FindUnusedIn(Snap: TCISnapshot; Files: TStrings; const StdDir: string = ''): TUnusedResult;
var
  CI: TCodeInsight;
  FileName, Source: string;
  U: TUnitInfo;
  Names, Cands: TList;
  RT: TRawToks;
  Index: TTextMap;               // the candidates' names (any case) -> TList of TCand
  IndexLists: TList;             // ... those lists
  NoFiles: TStringList;
  Res: TUnusedResult;
  ThisFile, LastFile: string;  // the text's file expanded; the last key's file and ...
  LastIn: Boolean;            // ... whether it is the text's
  KeyFiles: TExpandedNames;   // the keys' files expanded

  { the name code insight found at Ofs (nil: none) }
  function UseAt(Ofs: Integer): TCINameUse;
  var
    Lo, Hi, M: Integer;
  begin
    Result := nil;
    Lo := 0;
    Hi := Names.Count - 1;
    while Lo <= Hi do
    begin
      M := (Lo + Hi) div 2;
      if TCINameUse(Names[M]).Start < Ofs then Lo := M + 1
      else if TCINameUse(Names[M]).Start > Ofs then Hi := M - 1
      else
      begin
        Result := TCINameUse(Names[M]);
        Exit;
      end;
    end;
  end;

  function NewCand(AKind: TUnusedKind; S: TSymbol; A, B: Integer): TCand;
  begin
    Result := TCand.Create;
    Result.Kind := AKind;
    Result.Sym := S;
    Result.Name := S.Name;
    Result.ScopeA := A;
    Result.ScopeB := B;
    Result.AddOwn(S.DeclStart);
    Cands.Add(Result);
  end;

  function RoutineTitle(R: TRoutineSym): string;
  begin
    Result := R.Name;
    if R.ClassQual <> '' then Result := R.ClassQual + '.' + Result;
  end;

  { the locals of R and of the routines nested in it; its nested routines }
  procedure AddLocals(R: TRoutineSym; const Title: string);
  var
    I: Integer;
    S, F: TSymbol;
    C: TCand;
  begin
    if (R.Locals = nil) or (R.BodyEnd <= 0) then Exit;
    for I := 0 to R.Locals.Count - 1 do
    begin
      S := R.Locals[I];
      if S.Kind = skLocal then
      begin
        C := NewCand(ukVariable, S, S.FullEnd, R.BodyEnd);
        C.Routine := Title;
      end
      else if (S.Kind = skRoutine) and (S is TRoutineSym) and (sfImplBody in S.Flags) then
      begin
        if not (sfOverload in S.Flags) and not (sfForward in S.Flags) then
        begin
          C := NewCand(ukRoutine, S, R.HeadStart, R.BodyEnd);
          C.AddHeading(S);
          { its forward declaration in the routine }
          F := FindRoutine(R.Locals, S.Name, True);
          if F <> nil then C.AddHeading(F);
        end;
        AddLocals(TRoutineSym(S), S.Name);
      end;
    end;
  end;

  { the private members of the unit's classes and objects }
  procedure AddMembers(Tab: TSymTable);
  var
    I, K: Integer;
    S, M: TSymbol;
    D: TTypeDesc;
    Impls: TList;
    Intf: Boolean;
    C: TCand;
    A, B: Integer;
  begin
    Impls := TList.Create;
    try
      for I := 0 to Tab.Count - 1 do
      begin
        S := Tab[I];
        if (S.Kind <> skType) or (S.TypeDesc = nil) or (S.TypeDesc.Sym <> S) or
          not (S.TypeDesc.Kind in [tyClass, tyObject]) or (S.TypeDesc.Members = nil) then Continue;
        D := S.TypeDesc;
        Intf := HasInterfaces(D);
        A := D.HeaderEnd;
        B := D.EndOfs;
        if B <= A then B := Length(Source);
        for K := 0 to D.Members.Count - 1 do
        begin
          M := D.Members[K];
          if (M.Visibility <> viPrivate) or not (M.Kind in [skField, skProperty, skRoutine]) or
            (M.Kind = skRoutine) and (Intf or (M.Flags * [sfVirtual, sfDynamic, sfOverride, sfAbstract, sfOverload] <> []) or
            HasWord(Source, 'message', M.DeclEnd, M.FullEnd)) then Continue;
          C := NewCand(ukMember, M, 0, Length(Source));
          C.ClassA := A;
          C.ClassB := B;
          { a field is faded with its declaration's other names (FadeVariables) }
          if M.Kind <> skField then C.AddHeading(M);
          if M.Kind = skRoutine then
          begin
            Impls.Clear;
            U.GetImpls(Impls, S.Name, M.Name);
            if Impls.Count > 0 then C.AddHeading(TSymbol(Impls[0]));
          end;
        end;
      end;
    finally
      Impls.Free;
    end;
  end;

  { the routines only the implementation declares }
  procedure AddRoutines;
  var
    I: Integer;
    R: TRoutineSym;
    S: TSymbol;
    C: TCand;
  begin
    { an object file linked may call them }
    if HasLink(Source) then Exit;
    for I := 0 to U.ImplRoutines.Count - 1 do
    begin
      R := TRoutineSym(U.ImplRoutines[I]);
      if (R.ClassQual <> '') or (R.Name = '') or (sfOverload in R.Flags) then Continue;
      if not U.IsProgram and (FindRoutine(U.IntfSyms, R.Name, False) <> nil) then Continue;
      { a forward declaration of it }
      S := FindRoutine(U.ImplSyms, R.Name, True);
      if (S <> nil) and (sfOverload in S.Flags) then Continue;
      C := NewCand(ukRoutine, R, 0, Length(Source));
      C.AddHeading(R);
      if S <> nil then C.AddHeading(S);
    end;
  end;

  { the candidates by their names }
  procedure IndexCands;
  var
    I: Integer;
    C: TCand;
    L: TObject;
  begin
    for I := 0 to Cands.Count - 1 do
    begin
      C := TCand(Cands[I]);
      if not Index.Find(C.Name, L) then
      begin
        L := TCandList.Create;
        IndexLists.Add(L);
        Index.Add(C.Name, L);
      end;
      TCandList(L).Add(C);
    end;
    for I := 0 to IndexLists.Count - 1 do TCandList(IndexLists[I]).Prepare;
  end;

  { a key of code insight's (file#offset) is of a declaration of this text }
  function InThisFile(const Key: string): Boolean;
  var
    F: string;
  begin
    F := KeyFile(Key);
    if F <> LastFile then
    begin
      LastFile := F;
      LastIn := SameText(KeyFiles.Expand(F), ThisFile);
    end;
    Result := LastIn;
  end;

  { every place of the candidates' names counted: a use of the one it names, of each whose scope it is
    in when code insight does not know what it names - or finds another unit's declaration without a
    qualifier (a member, a local, a routine of the unit hides it there); an assignment (X := ...) apart }
  procedure CountUses;
  var
    I, J, P, Nx: Integer;
    L: TCandList;
    NU: TCINameUse;
    Assign: Boolean;
    Found: TObject;

    procedure Count(C: TCand);
    begin
      if (P < C.ScopeA) or (P >= C.ScopeB) or C.IsOwn(P) then Exit;
      if (NU = nil) or (NU.Key = '') or (not NU.Qualified and not InThisFile(NU.Key)) or ((P >= C.ClassA) and (P < C.ClassB)) then
        Inc(C.UseCount)
      else if C.IsOwn(KeyOffset(NU.Key)) and InThisFile(NU.Key) then
      begin
        Inc(C.UseCount);
        if Assign then Inc(C.WriteCount);
      end;
    end;

  begin
    for I := 0 to RT.N - 1 do
    begin
      if not RT.IsIdent(I) or not Index.Find(RT.Txt(I), Found) then Continue;
      L := TCandList(Found);
      P := RT.T[I].Start;
      NU := UseAt(P);
      Nx := RT.NextCode(I);
      Assign := (Nx >= 0) and (Nx < RT.N) and RT.IsSy(Nx, syAssign) and
        not ((I > 0) and (RT.IsSy(I - 1, syDot) or RT.IsKw(I - 1, kwFor)));
      for J := 0 to L.Wide.Count - 1 do Count(TCand(L.Wide[J]));
      J := L.LastBefore(P);
      while (J >= 0) and (L.MaxEnd[J] > P) do
      begin
        Count(TCand(L.Narrow[J]));
        Dec(J);
      end;
    end;
  end;

  { a local only assigned: worth a hint unless keeping a value alive is its point (an interface's, a
    Variant's: released at the routine's end) or it overlays another (absolute) }
  function ValueHint(C: TCand): Boolean;
  var
    S: TSymbol;
  begin
    S := C.Sym;
    Result := (S.TypeEnd > S.TypeStart) and not HasWord(Source, 'absolute', S.TypeEnd, S.FullEnd) and
      (CI.TypeCategory(FileName, Source, S.DeclStart, Copy(Source, S.TypeStart + 1, S.TypeEnd - S.TypeStart)) in
        [tcOrdinal, tcReal, tcString, tcShortString, tcClass, tcRecord, tcObject, tcArray, tcSet, tcPointer, tcProc]);
  end;

  { nothing uses it - or reads its value }
  function IsUnused(C: TCand): Boolean;
  begin
    Result := (C.UseCount = 0) or (C.Kind = ukValue);
  end;

  { a variable or field faded: its whole declaration when every name it declares is unused, else its name }
  procedure FadeVariables;
  var
    I, J: Integer;
    C, D: TCand;
    All: Boolean;
    Tab: TSymTable;
    S: TSymbol;
    SymCands: TBucketList;     // the variables' and fields' symbols -> their candidates
    P: Pointer;
  begin
    SymCands := TBucketList.Create(bl256);
    try
      for I := 0 to Cands.Count - 1 do
      begin
        C := TCand(Cands[I]);
        if (C.Sym.Kind in [skLocal, skField]) and not SymCands.Exists(C.Sym) then SymCands.Add(C.Sym, C);
      end;
      for I := 0 to Cands.Count - 1 do
      begin
        C := TCand(Cands[I]);
        if not (C.Sym.Kind in [skLocal, skField]) or not IsUnused(C) then Continue;
        Tab := nil;
        if C.Sym.Owner is TRoutineSym then Tab := TRoutineSym(C.Sym.Owner).Locals
        else if C.Sym.Owner is TTypeDesc then Tab := TTypeDesc(C.Sym.Owner).Members;
        All := Tab <> nil;
        if All then
          for J := 0 to Tab.Count - 1 do
          begin
            S := Tab[J];
            if (S.Kind <> C.Sym.Kind) or (S.TypeStart <> C.Sym.TypeStart) then Continue;
            D := nil;
            if SymCands.Find(S, P) then D := TCand(P);
            if (D = nil) or not IsUnused(D) then All := False;
          end;
        if All then C.AddFade(C.Sym.DeclStart, C.Sym.FullEnd)
        else C.AddFade(C.Sym.DeclStart, C.Sym.DeclStart + Length(C.Sym.Name));
      end;
    finally
      SymCands.Free;
    end;
  end;

  { the hint of a candidate, with its ranges }
  procedure AddHint(Kind: TUnusedKind; Start, Len: Integer; const Msg: string; const Fades: array of Integer);
  var
    Line, Col, K: Integer;
  begin
    if Res.Count >= MaxErrors then Exit;
    if Res.Count = Length(Res.Hints) then
    begin
      SetLength(Res.Hints, Res.Count * 2 + 16);
      SetLength(Res.Kinds, Length(Res.Hints));
    end;
    Line := U.LineOfOffset(Start, Col);
    Res.Hints[Res.Count].Start := Start;
    Res.Hints[Res.Count].Len := Len;
    Res.Hints[Res.Count].Line := Line;
    Res.Hints[Res.Count].Col := Col;
    Res.Hints[Res.Count].Msg := Msg;
    Res.Kinds[Res.Count] := Kind;
    K := 0;
    while K + 1 <= High(Fades) do
    begin
      if Res.FadeCount = Length(Res.FadeStarts) then
      begin
        SetLength(Res.FadeStarts, Res.FadeCount * 2 + 16);
        SetLength(Res.FadeLens, Length(Res.FadeStarts));
        SetLength(Res.FadeHints, Length(Res.FadeStarts));
      end;
      Res.FadeStarts[Res.FadeCount] := Fades[K];
      Res.FadeLens[Res.FadeCount] := Fades[K + 1];
      Res.FadeHints[Res.FadeCount] := Res.Count;
      Inc(Res.FadeCount);
      Inc(K, 2);
    end;
    Inc(Res.Count);
  end;

  { the units of the uses clauses nothing needs }
  procedure AddUnits;
  var
    R: TRefactoring;
    Items, Kept: TStringList;
    Err, Name, Text: string;
    I, K, A, B: Integer;
  begin
    if U.IsProgram or ((U.IntfUses.Count = 0) and (U.ImplUses.Count = 0)) then Exit;
    R := TRefactoring.Create(nil);
    Items := TStringList.Create;
    Kept := TStringList.Create;
    try
      if Files = nil then Files := NoFiles;
      if not CleanUsesTarget(R, CI, FileName, Source, Files, Items, Kept, Err, Names, StdDir, U) then Exit;
      for I := 0 to Items.Count - 1 do
      begin
        if Copy(Items[I], 1, 7) <> 'remove'#9 then Continue;
        Name := Copy(Items[I], 8, MaxInt);
        { a unit that includes a file may declare there what the unit names }
        if not CI.ReadText(ExpandFileName(CI.FindUnitFile(Name, FileName)), Text) or HasInclude(Text) then Continue;
        { its name in its clause }
        if U.IntfUses.IndexOf(Name) >= 0 then
        begin
          A := U.IntfUsesStart;
          B := U.IntfUsesEnd;
        end
        else
        begin
          A := U.ImplUsesStart;
          B := U.ImplUsesEnd;
        end;
        K := RT.IndexAt(A);
        while (K >= 0) and (K < RT.N) and (RT.T[K].Start < B) and not (RT.IsIdent(K) and SameText(RT.Txt(K), Name)) do Inc(K);
        if (K < 0) or (K >= RT.N) or (RT.T[K].Start >= B) then Continue;
        AddHint(ukUnit, RT.T[K].Start, RT.EndOf(K) - RT.T[K].Start, Format(SUnusedUnit, [Name]),
          [RT.T[K].Start, RT.EndOf(K) - RT.T[K].Start]);
      end;
    finally
      Kept.Free;
      Items.Free;
      R.Free;
    end;
  end;

  procedure SortHints;
  var
    I, J, K: Integer;
    E: TCIError;
    Kd: TUnusedKind;
    Order, Back: array of Integer;
    H: TCIErrors;
    Ks: TUnusedKinds;
  begin
    SetLength(Order, Res.Count);
    for I := 0 to Res.Count - 1 do Order[I] := I;
    for I := 1 to Res.Count - 1 do
    begin
      K := Order[I];
      J := I;
      while (J > 0) and (Res.Hints[Order[J - 1]].Start > Res.Hints[K].Start) do
      begin
        Order[J] := Order[J - 1];
        Dec(J);
      end;
      Order[J] := K;
    end;
    SetLength(H, Res.Count);
    SetLength(Ks, Res.Count);
    SetLength(Back, Res.Count);
    for I := 0 to Res.Count - 1 do
    begin
      E := Res.Hints[Order[I]];
      Kd := Res.Kinds[Order[I]];
      H[I] := E;
      Ks[I] := Kd;
      Back[Order[I]] := I;
    end;
    Res.Hints := H;
    Res.Kinds := Ks;
    for I := 0 to Res.FadeCount - 1 do Res.FadeHints[I] := Back[Res.FadeHints[I]];
  end;

var
  I: Integer;
  C: TCand;
  R: TRoutineSym;
begin
  Result := nil;
  CI := Snap.CI;
  FileName := Snap.FileName;
  Source := Snap.Source;
  U := Snap.Parsed;
  Cands := TList.Create;
  Index := TTextMap.Create(256);
  IndexLists := TList.Create;
  KeyFiles := TExpandedNames.Create;
  NoFiles := TStringList.Create;
  Res := TUnusedResult.Create;
  ThisFile := ExpandFileName(FileName);
  LastFile := #0;
  try
    { an included file may use what the text declares, or declare what it names }
    if HasInclude(Source) then
    begin
      Result := Res;
      Res := nil;
      Exit;
    end;
    Names := Snap.Names;
    if Names = nil then Exit;
    RT := Snap.Tokens;
    { the candidates }
    for I := 0 to U.ImplRoutines.Count - 1 do
    begin
      R := TRoutineSym(U.ImplRoutines[I]);
      AddLocals(R, RoutineTitle(R));
    end;
    AddMembers(U.IntfSyms);
    AddMembers(U.ImplSyms);
    AddRoutines;
    IndexCands;
    CountUses;
    { the hints }
    for I := 0 to Cands.Count - 1 do
    begin
      C := TCand(Cands[I]);
      if (C.Kind = ukVariable) and (C.UseCount > 0) then
      begin
        if (C.UseCount = C.WriteCount) and ValueHint(C) then C.Kind := ukValue
        else C.UseCount := MaxInt;
      end;
    end;
    FadeVariables;
    for I := 0 to Cands.Count - 1 do
    begin
      C := TCand(Cands[I]);
      case C.Kind of
        ukVariable:
          if C.UseCount = 0 then
            AddHint(ukVariable, C.Sym.DeclStart, Length(C.Name), Format(SUnusedVariable, [C.Name, C.Routine]), C.Fades);
        ukValue:
          AddHint(ukValue, C.Sym.DeclStart, Length(C.Name), Format(SUnusedValue, [C.Name]), C.Fades);
        ukMember:
          if C.UseCount = 0 then
            AddHint(ukMember, C.Sym.DeclStart, Length(C.Name), Format(SUnusedMember, [C.Name]), C.Fades);
        ukRoutine:
          if C.UseCount = 0 then
            AddHint(ukRoutine, C.Sym.DeclStart, Length(C.Name), Format(SUnusedRoutine, [C.Name]), C.Fades);
      end;
    end;
    AddUnits;
    SortHints;
    Result := Res;
    Res := nil;
  finally
    Res.Free;
    NoFiles.Free;
    KeyFiles.Free;
    FreeObjects(IndexLists);
    IndexLists.Free;
    Index.Free;
    FreeObjects(Cands);
    Cands.Free;
  end;
end;

end.