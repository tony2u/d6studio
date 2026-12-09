{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdCallHierarchy;

{ D6 Studio - the call hierarchy of a routine or method: the routines that call it (the places Code
  Lens counts - LensPlaces -, each grouped under the routine around it) and the routines it calls (the
  names of its body that code insight resolves to a routine), one level at a time.
  A routine is shown where it is implemented, else where it is declared. A virtual method's callers
  include the calls through the other methods of its hierarchy (the ancestor's declaration, an
  override), each such caller marked with the method it goes through (Via). A routine outside the files
  searched (the RTL's, the VCL's) is a leaf: its calls are not followed.
  TCallSearch reads and parses each file once while it lives: one for a level of the tree. }

{$Q-,R-,B-,H+}

interface

uses
  SysUtils, Classes, SdPasParser, SdCodeInsight;

type
  { a routine of the hierarchy, or the code outside routines (a unit's initialization, a property's
    accessor, a program's main block) that names the routine above it }
  TCallNode = class
  public
    Name: string;          // 'TFoo.Bar', 'Helper', 'TFoo.Bar.Nested'; outside routines: the unit's name
    Kind: TCIKind;         // ckProcedure, ckFunction, ckConstructor, ckDestructor; ckUnit outside routines
    FileName: string;      // where it is implemented, else declared
    Offset: Integer;       // its name's 0-based offset there (-1: no routine - its calls are not followed)
    Line, Col: Integer;    // its name's place (1-based, the column in bytes + 1)
    Id: string;            // the same routine has the same Id ('FILE#offset')
    Via: string;           // a caller of a virtual method through another method of its hierarchy: that one
    Outside: Boolean;      // not one of the files searched
    { the places of the calls (TCIPlace, owned): a caller's places that name the routine above it; a
      routine called, the places of the routine above that call it }
    Sites: TList;
    constructor Create;
    destructor Destroy; override;
    function CanExpand: Boolean;    // its callers and the routines it calls can be looked for
    function Caption: string;       // 'TFoo.Bar - Unit1.pas (42), 3 calls'
  end;

  TCallSearch = class
  private
    FCI: TCodeInsight;
    FFiles: TStrings;
    FOwnsFiles: Boolean;
    FUnits: TStringList;   // the files normalized, sorted; Objects: TCallUnit (nil: not read)
    function UnitOf(const FileName: string): TObject;
    function NodeForRoutine(CU: TObject; R: TRoutineSym): TCallNode;
    function NodeForSymbol(CU: TObject; S: TSymbol): TCallNode;
    function NodeForKey(const Key, Name: string; Kind: TCIKind): TCallNode;
    function UnitNode(CU: TObject): TCallNode;
    function PathOf(const FileName: string; Ofs: Integer; out Name: string): string;
  public
    { Files: the files searched for callers and followed into (the project group's units); OwnsFiles: the
      search frees them }
    constructor Create(CI: TCodeInsight; Files: TStrings; OwnsFiles: Boolean = False);
    destructor Destroy; override;
    { the routine named at Pos of the text (its declaration, its implementation's heading, a call of
      it), else the one whose implementation holds Pos; nil: none }
    function Root(const FileName, Source: string; Pos: Integer): TCallNode;
    { Node's routine in its file as it is now: the implementation of its name nearest to where it was,
      else the routine still named where it was; nil - gone }
    function Again(Node: TCallNode): TCallNode;
    { the routines that name Node's (TCallNode, the caller frees them), in the order of the files and
      their texts }
    procedure Callers(Node: TCallNode; List: TList);
    { the routines Node's body calls (TCallNode, the caller frees them), in the order of their first call }
    procedure Callees(Node: TCallNode; List: TList);
  end;

implementation

uses
  SdPasLex, SdRefactor, SdCodeLens;

type
  { a file as the search reads it: its text, parsed; its declarations by their places when needed }
  TCallUnit = class
  public
    FileName, Norm, Src: string;
    U: TUnitInfo;
    FMap: TPathMap;
    destructor Destroy; override;
    function Map: TPathMap;
  end;

destructor TCallUnit.Destroy;
begin
  FMap.Free;
  U.Free;
  inherited Destroy;
end;

function TCallUnit.Map: TPathMap;
begin
  if FMap = nil then FMap := TPathMap.Create(U);
  Result := FMap;
end;

{ a routine's name with its class's, the routine it is nested in: 'TFoo.Bar', 'TFoo.Bar.Nested' }
function QualName(S: TSymbol): string;
begin
  Result := S.Name;
  if (S is TRoutineSym) and (TRoutineSym(S).ClassQual <> '') then
    Result := TRoutineSym(S).ClassQual + '.' + Result
  else if (S.Owner is TTypeDesc) and (TTypeDesc(S.Owner).Sym <> nil) then
    Result := TTypeDesc(S.Owner).Sym.Name + '.' + Result
  else if S.Owner is TSymbol then
    Result := QualName(TSymbol(S.Owner)) + '.' + Result;
end;

{ the declaration whose name begins at Ofs: a unit's, a type's member, a routine's local, a routine's
  implementation; nil none }
function DeclAt(U: TUnitInfo; Ofs: Integer): TSymbol;
begin
  Result := SymbolAt(U, Ofs);
  if Result = nil then Result := RoutineNamedAt(U, Ofs);
end;

{ the node of List with Id - and, of a virtual method's callers, Via (nil: none) }
function FindNode(List: TList; const Id, Via: string): TCallNode;
var
  I: Integer;
begin
  for I := 0 to List.Count - 1 do
  begin
    Result := TCallNode(List[I]);
    if (Result.Id = Id) and (Result.Via = Via) then Exit;
  end;
  Result := nil;
end;

function RoutineKind(S: TSymbol): TCIKind;
begin
  if sfConstructor in S.Flags then Result := ckConstructor
  else if sfDestructor in S.Flags then Result := ckDestructor
  else if sfFunction in S.Flags then Result := ckFunction
  else Result := ckProcedure;
end;

{ --- TCallNode --- }

constructor TCallNode.Create;
begin
  inherited Create;
  Offset := -1;
  Sites := TList.Create;
end;

destructor TCallNode.Destroy;
begin
  FreeObjects(Sites);
  Sites.Free;
  inherited Destroy;
end;

function TCallNode.CanExpand: Boolean;
begin
  Result := (Offset >= 0) and not Outside;
end;

function TCallNode.Caption: string;
begin
  Result := Name;
  if Via <> '' then Result := Result + ' (through ' + Via + ')';
  if FileName <> '' then
  begin
    Result := Result + ' - ' + ExtractFileName(FileName);
    if Line > 0 then Result := Result + ' (' + IntToStr(Line) + ')';
  end;
  if Sites.Count > 1 then Result := Result + ', ' + IntToStr(Sites.Count) + ' calls';
end;

{ --- TCallSearch --- }

constructor TCallSearch.Create(CI: TCodeInsight; Files: TStrings; OwnsFiles: Boolean);
begin
  inherited Create;
  FCI := CI;
  FFiles := Files;
  FOwnsFiles := OwnsFiles;
  FUnits := TStringList.Create;
  FUnits.Sorted := True;
end;

destructor TCallSearch.Destroy;
var
  I: Integer;
begin
  for I := 0 to FUnits.Count - 1 do FUnits.Objects[I].Free;
  FUnits.Free;
  if FOwnsFiles then FFiles.Free;
  inherited Destroy;
end;

{ the file read and parsed, once (nil: it cannot be read) }
function TCallSearch.UnitOf(const FileName: string): TObject;
var
  I: Integer;
  Norm, Src: string;
  CU: TCallUnit;
begin
  Norm := NormName(FileName);
  if FUnits.Find(Norm, I) then
  begin
    Result := FUnits.Objects[I];
    Exit;
  end;
  CU := nil;
  if FCI.ReadText(FileName, Src) then
  begin
    CU := TCallUnit.Create;
    CU.FileName := FileName;
    CU.Norm := Norm;
    CU.Src := Src;
    CU.U := ParseText(FCI, FileName, Src);
  end;
  FUnits.AddObject(Norm, CU);
  Result := CU;
end;

function TCallSearch.NodeForRoutine(CU: TObject; R: TRoutineSym): TCallNode;
begin
  Result := TCallNode.Create;
  Result.Name := QualName(R);
  Result.Kind := RoutineKind(R);
  Result.FileName := TCallUnit(CU).FileName;
  Result.Offset := R.DeclStart;
  Result.Line := TCallUnit(CU).U.LineOfOffset(R.DeclStart, Result.Col);
  Result.Id := TCallUnit(CU).Norm + '#' + IntToStr(R.DeclStart);
  Result.Outside := not InList(FFiles, Result.FileName);
end;

{ a routine's declaration: the routine where it is implemented (a call resolves to an overload's first
  declaration: its first implementation), else where it is declared (an abstract method, an interface's) }
function TCallSearch.NodeForSymbol(CU: TObject; S: TSymbol): TCallNode;
var
  Impl: TRoutineSym;
  Qual: string;
begin
  Impl := nil;
  if (S is TRoutineSym) and (sfHasBody in S.Flags) then Impl := TRoutineSym(S)
  else
  begin
    Qual := '';
    if (S.Owner is TTypeDesc) and (TTypeDesc(S.Owner).Sym <> nil) then Qual := TTypeDesc(S.Owner).Sym.Name;
    if not (S.Owner is TSymbol) then Impl := TCallUnit(CU).U.FindImpl(Qual, S.Name);
  end;
  if Impl <> nil then Result := NodeForRoutine(CU, Impl)
  else if S is TRoutineSym then Result := NodeForRoutine(CU, TRoutineSym(S))
  else Result := nil;
end;

{ a routine by its identity (TCINameUse.Key); Name and Kind as the use names it when its file is not read }
function TCallSearch.NodeForKey(const Key, Name: string; Kind: TCIKind): TCallNode;
var
  CU: TCallUnit;
  KF: string;
  KO: Integer;
  S: TSymbol;
begin
  Result := nil;
  KF := KeyFile(Key);
  KO := KeyOffset(Key);
  CU := nil;
  if KF <> '' then CU := TCallUnit(UnitOf(KF));
  if (CU <> nil) and (KO >= 0) then
  begin
    S := DeclAt(CU.U, KO);
    if S <> nil then Result := NodeForSymbol(CU, S);
  end;
  if Result <> nil then Exit;
  Result := TCallNode.Create;
  Result.Name := Name;
  Result.Kind := Kind;
  Result.FileName := KF;
  Result.Id := Key;
  Result.Outside := True;
end;

{ the code of a unit outside its routines }
function TCallSearch.UnitNode(CU: TObject): TCallNode;
begin
  Result := TCallNode.Create;
  Result.Name := TCallUnit(CU).U.Name;
  if Result.Name = '' then Result.Name := ChangeFileExt(ExtractFileName(TCallUnit(CU).FileName), '');
  Result.Kind := ckUnit;
  Result.FileName := TCallUnit(CU).FileName;
  Result.Id := TCallUnit(CU).Norm + '#unit';
end;

{ the declaration at Ofs of a file: its path ('FILE|TFOO.BAR'; '': none) and its name as written }
function TCallSearch.PathOf(const FileName: string; Ofs: Integer; out Name: string): string;
var
  CU: TCallUnit;
  S: TSymbol;
begin
  Result := '';
  Name := '';
  CU := TCallUnit(UnitOf(FileName));
  if CU = nil then Exit;
  Result := CU.Map.PathAt(Ofs);
  if Result = '' then Exit;
  Result := CU.Norm + '|' + Result;
  S := DeclAt(CU.U, Ofs);
  if S <> nil then Name := QualName(S);
end;

function TCallSearch.Root(const FileName, Source: string; Pos: Integer): TCallNode;
var
  CU: TCallUnit;
  RT: TRawToks;
  Names: TList;
  K, I: Integer;
  R: TRoutineSym;
  NU: TCINameUse;
begin
  Result := nil;
  CU := TCallUnit(UnitOf(FileName));
  if CU = nil then Exit;
  { the editor's text, not the file's: what the caret is in }
  if CU.Src <> Source then
  begin
    CU.Src := Source;
    CU.U.Free;
    CU.U := ParseText(FCI, FileName, Source);
    FreeAndNil(CU.FMap);
  end;
  RT := TRawToks.Create(Source, False);
  Names := TList.Create;
  try
    { the name the caret is on or right after }
    K := RT.FirstAt(Pos + 1) - 1;
    if RT.IsIdent(K) and (Pos <= RT.EndOf(K)) then
    begin
      R := RoutineNamedAt(CU.U, RT.T[K].Start);
      if R <> nil then Result := NodeForSymbol(CU, R)
      else if FCI.NameUses(FileName, Source, RT.T[K].Start, RT.EndOf(K), Names) then
        for I := 0 to Names.Count - 1 do
        begin
          NU := TCINameUse(Names[I]);
          if IsRoutineKind(NU.Kind) and (NU.Key <> '') then
          begin
            Result := NodeForKey(NU.Key, NU.Name, NU.Kind);
            Break;
          end;
        end;
    end;
    { else the routine around it }
    if Result = nil then
    begin
      R := RoutineAround(CU.U, Pos, Pos);
      if R <> nil then Result := NodeForRoutine(CU, R);
    end;
    { the root's own calls are followed wherever it is }
    if Result <> nil then Result.Outside := Result.Offset < 0;
  finally
    FreeObjects(Names);
    Names.Free;
    RT.Free;
  end;
end;

function TCallSearch.Again(Node: TCallNode): TCallNode;
var
  CU: TCallUnit;
  I: Integer;
  R, Found: TRoutineSym;
begin
  Result := nil;
  if (Node.Kind = ckUnit) or (Node.Offset < 0) then Exit;
  CU := TCallUnit(UnitOf(Node.FileName));
  if CU = nil then Exit;
  Found := nil;
  for I := 0 to CU.U.ImplRoutines.Count - 1 do
  begin
    R := TRoutineSym(CU.U.ImplRoutines[I]);
    if SameText(QualName(R), Node.Name) and
      ((Found = nil) or (Abs(R.DeclStart - Node.Offset) < Abs(Found.DeclStart - Node.Offset))) then
      Found := R;
  end;
  if Found <> nil then Result := NodeForRoutine(CU, Found)
  else
  begin
    R := RoutineNamedAt(CU.U, Node.Offset);
    if (R <> nil) and SameText(QualName(R), Node.Name) then Result := NodeForSymbol(CU, R);
  end;
  if Result <> nil then Result.Outside := False;
end;


procedure TCallSearch.Callers(Node: TCallNode; List: TList);
var
  CU, PU: TCallUnit;
  Places, Names: TList;
  Info: TCISymbolInfo;
  I, K: Integer;
  P: TCIPlace;
  R: TRoutineSym;
  C: TCallNode;
  Target, Path, Via, Id, Dummy: string;
  NU: TCINameUse;
begin
  if not Node.CanExpand then Exit;
  CU := TCallUnit(UnitOf(Node.FileName));
  if CU = nil then Exit;
  Places := TList.Create;
  Names := TList.Create;
  try
    if not LensPlaces(FCI, Node.FileName, CU.Src, Node.Offset, FFiles, Places, @Info) then Exit;
    Target := '';
    if Info.Hierarchy then Target := PathOf(Node.FileName, Node.Offset, Dummy);
    for I := 0 to Places.Count - 1 do
    begin
      P := TCIPlace(Places[I]);
      PU := TCallUnit(UnitOf(P.FileName));
      if PU = nil then Continue;
      { a call through another method of a virtual method's hierarchy: the method it names }
      Via := '';
      if Target <> '' then
      begin
        FreeObjects(Names);
        Names.Clear;
        if FCI.NameUses(P.FileName, PU.Src, P.Start, P.Start + P.Len, Names) then
          for K := 0 to Names.Count - 1 do
          begin
            NU := TCINameUse(Names[K]);
            if NU.Key = '' then Continue;
            Path := PathOf(KeyFile(NU.Key), KeyOffset(NU.Key), Via);
            if (Path = '') or (Path = Target) then Via := '';
            Break;
          end;
      end;
      R := RoutineAround(PU.U, P.Start, P.Start);
      if R <> nil then Id := PU.Norm + '#' + IntToStr(R.DeclStart) else Id := PU.Norm + '#unit';
      C := FindNode(List, Id, Via);
      if C = nil then
      begin
        if R <> nil then C := NodeForRoutine(PU, R) else C := UnitNode(PU);
        C.Via := Via;
        { outside routines: the first place is where the node goes }
        if R = nil then
        begin
          C.Line := P.Line;
          C.Col := P.Col;
        end;
        List.Add(C);
      end;
      C.Sites.Add(P);
      Places[I] := nil;
    end;
  finally
    FreeObjects(Names);
    Names.Free;
    FreeObjects(Places);
    Places.Free;
  end;
end;

procedure TCallSearch.Callees(Node: TCallNode; List: TList);
var
  CU: TCallUnit;
  R: TRoutineSym;
  Names: TList;
  Keys: TStringList;
  I, K: Integer;
  NU: TCINameUse;
  C, Known: TCallNode;
  P: TCIPlace;
begin
  if not Node.CanExpand then Exit;
  CU := TCallUnit(UnitOf(Node.FileName));
  if CU = nil then Exit;
  R := RoutineNamedAt(CU.U, Node.Offset);
  if (R = nil) or not (sfHasBody in R.Flags) or (R.BodyStart <= 0) then Exit;
  Names := TList.Create;
  Keys := TStringList.Create;
  try
    Keys.Sorted := True;
    { its own statements: a nested routine's are that routine's }
    if not FCI.NameUses(Node.FileName, CU.Src, R.BodyStart, R.BodyEnd, Names) then Exit;
    for I := 0 to Names.Count - 1 do
    begin
      NU := TCINameUse(Names[I]);
      { a function's name assigned is its result, not a call; the compiler's own (Exit, Inc ...) are
        declared in no file }
      if not IsRoutineKind(NU.Kind) or (KeyFile(NU.Key) = '') or NU.Written then Continue;
      if Keys.Find(NU.Key, K) then C := TCallNode(Keys.Objects[K])
      else
      begin
        C := NodeForKey(NU.Key, NU.Name, NU.Kind);
        { the same routine through another declaration (an interface routine and its implementation) }
        Known := FindNode(List, C.Id, '');
        if Known <> nil then
        begin
          C.Free;
          C := Known;
        end
        else
          List.Add(C);
        Keys.AddObject(NU.Key, C);
      end;
      P := TCIPlace.Create;
      P.FileName := Node.FileName;
      P.Start := NU.Start;
      P.Len := NU.Len;
      P.Line := CU.U.LineOfOffset(NU.Start, P.Col);
      P.LineText := LineAround(CU.Src, NU.Start);
      C.Sites.Add(P);
    end;
  finally
    Keys.Free;
    FreeObjects(Names);
    Names.Free;
  end;
end;

end.