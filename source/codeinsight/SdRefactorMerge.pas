{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit SdRefactorMerge;

{ D6 Studio - Merge into One Routine: the copies of a group (SdDuplicates) made one routine that each place calls. Each
  copy's statements are taken as Extract Method takes them (SdRefactor.TExtraction), then the copies are compared name
  by name and value by value:
  - a variable of the routine, whatever its name there, is the new routine's: a parameter when a copy hands it in or
    needs it afterwards, else a variable of its own;
  - the same symbol in every copy stays as it is;
  - another symbol - the forms' fields Table1 and Table2 -, a value that differs: a parameter, handed over so that the
    statements do what they did: an object by its reference, another variable as a var parameter, a value or constant
    as what the place it stands in expects.
  Copies in methods of one class become a method of it; others a routine of the first copy's unit, which must not need
  anything of a class then; units beside it get it into their uses clause. What cannot be handed over safely is refused,
  with the reason. }

{$Q-,R-,B-,H+}

interface

uses
  SysUtils, Classes, SdPasLex, SdPasParser, SdCodeInsight, SdRefactor, SdDuplicates;

const
  MostMergeParams = 6;               // names and values that differ, at most

type
  { a parameter of the new routine for what differs between the copies }
  TMergeParam = class
  public
    Id: string;                      // what tells it from the others: the names or values it stands for
    Name, TypeText, Modifier: string;
    Args: TStringList;               // each copy's argument
    constructor Create;
    destructor Destroy; override;
  end;

  TCopyMerge = class
  private
    FCI: TCodeInsight;
    FCopies: TList;                  // TExtraction, the one whose text the new routine takes first
    FTitles: TStringList;            // ... their places' names
    FParams: TList;                  // TMergeParam
    FPairs: array of TStringList;    // for each copy the variables of the first copy: 'key=its key'
    FNext: array of Integer;         // NameAt's place in each copy's names
    function GetCopy(Index: Integer): TExtraction;
    function NameAt(Copy, Ofs: Integer): TCINameUse;
    function PairVariables(const Uses_: array of TCINameUse; out Error: string): Boolean;
    function ParamFor(K: Integer; const Id, TypeText, Wanted: string): TMergeParam;
    function TakeName(K: Integer; out Error: string): Boolean;
    function TakeValue(K: Integer; out Error: string): Boolean;
    function InCaseLabel(K: Integer): Boolean;
    function PairedKey(Copy: Integer; V: TExtractVar): string;
    function PairedName(Copy: Integer; V: TExtractVar): string;
    function ParamsText: string;
  public
    ClassName: string;               // the class all the copies are methods of ('': the new routine is a plain one)
    constructor Create(CI: TCodeInsight);
    destructor Destroy; override;
    { the copies of Group taken and compared. False: they cannot become one routine - Error }
    function Take(Finder: TDupFinder; Group: TDupGroup; GetSource: TRefGetSource; out Error: string): Boolean;
    { the changes: the routine Name, declared as Access says when it is a method, and the calls }
    function Plan(R: TRefactoring; const Name: string; Access: Integer; out Error: string): Boolean;
    function Count: Integer;
    { the new routine's parameters for what differs: 'ATable: TTable; ACount: Integer' }
    property Params: string read ParamsText;
    property Copies[Index: Integer]: TExtraction read GetCopy; default;
  end;

implementation

constructor TMergeParam.Create;
begin
  inherited Create;
  Args := TStringList.Create;
end;

destructor TMergeParam.Destroy;
begin
  Args.Free;
  inherited Destroy;
end;

constructor TCopyMerge.Create(CI: TCodeInsight);
begin
  inherited Create;
  FCI := CI;
  FCopies := TList.Create;
  FTitles := TStringList.Create;
  FParams := TList.Create;
end;

destructor TCopyMerge.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(FPairs) do FPairs[I].Free;
  FreeObjects(FParams);
  FParams.Free;
  FTitles.Free;
  FreeObjects(FCopies);
  FCopies.Free;
  inherited Destroy;
end;

function TCopyMerge.Count: Integer;
begin
  Result := FCopies.Count;
end;

function TCopyMerge.GetCopy(Index: Integer): TExtraction;
begin
  Result := TExtraction(FCopies[Index]);
end;

{ the name code insight found at offset Ofs of a copy's text; the names are asked for in their order. nil: none }
function TCopyMerge.NameAt(Copy, Ofs: Integer): TCINameUse;
var
  L: TList;
begin
  Result := nil;
  L := Copies[Copy].Uses_;
  while (FNext[Copy] < L.Count) and (TCINameUse(L[FNext[Copy]]).Start < Ofs) do Inc(FNext[Copy]);
  if (FNext[Copy] < L.Count) and (TCINameUse(L[FNext[Copy]]).Start = Ofs) then Result := TCINameUse(L[FNext[Copy]]);
end;

{ a variable of each copy's routine at one place: they stand for one another everywhere, or nowhere }
function TCopyMerge.PairVariables(const Uses_: array of TCINameUse; out Error: string): Boolean;
var
  I, J: Integer;
  First, V: TExtractVar;
  L: TStringList;
begin
  Result := False;
  First := Copies[0].VarOf(Uses_[0].Key);
  if First = nil then
  begin
    Error := Format('%s: %s is not known', [FTitles[0], Uses_[0].Name]);
    Exit;
  end;
  for I := 1 to High(Uses_) do
  begin
    V := Copies[I].VarOf(Uses_[I].Key);
    if (V = nil) or not SameText(V.TypeText, First.TypeText) then
    begin
      Error := Format('%s is another type in %s', [First.Name, FTitles[I]]);
      Exit;
    end;
    L := FPairs[I];
    J := L.IndexOfName(First.Key);
    if J < 0 then
    begin
      for J := 0 to L.Count - 1 do
        if L.Values[L.Names[J]] = V.Key then
        begin
          Error := Format('%s stands for two variables of the first copy in %s', [V.Name, FTitles[I]]);
          Exit;
        end;
      L.Add(First.Key + '=' + V.Key);
    end
    else if L.Values[First.Key] <> V.Key then
    begin
      Error := Format('%s stands for two variables in %s', [First.Name, FTitles[I]]);
      Exit;
    end;
  end;
  Result := True;
end;

{ the parameter for what differs at token K of the copies - Id tells it from others of TypeText -: the one there is,
  else a new one named after Wanted ('': Value) }
function TCopyMerge.ParamFor(K: Integer; const Id, TypeText, Wanted: string): TMergeParam;
var
  I, N: Integer;
  Base, Name: string;

  { the first copy's statements, or another parameter, have the name }
  function Taken(const S: string): Boolean;
  var
    K: Integer;
  begin
    Result := True;
    for K := Copies[0].K0 to Copies[0].K1 do
      if Copies[0].RT.IsId(K, S) then Exit;
    for K := 0 to FParams.Count - 1 do
      if SameText(TMergeParam(FParams[K]).Name, S) then Exit;
    Result := (Copies[0].ResultVar <> nil) and SameText(Copies[0].ResultVar.Name, S);
  end;

begin
  for I := 0 to FParams.Count - 1 do
    if TMergeParam(FParams[I]).Id = Id + TypeText then
    begin
      Result := TMergeParam(FParams[I]);
      Exit;
    end;
  Base := Wanted;
  if Base = '' then Base := 'Value';
  { FTable, ATable -> ATable }
  if (Length(Base) > 1) and (Base[1] in ['F', 'A']) and (Base[2] in ['A'..'Z']) then Delete(Base, 1, 1);
  Base := 'A' + UpCase(Base[1]) + Copy(Base, 2, MaxInt);
  Name := Base;
  N := 1;
  while Taken(Name) do
  begin
    Inc(N);
    Name := Base + IntToStr(N);
  end;
  Result := TMergeParam.Create;
  Result.Id := Id + TypeText;
  Result.Name := Name;
  Result.TypeText := TypeText;
  for I := 0 to Count - 1 do Result.Args.Add(Copies[I].RT.Txt(Copies[I].K0 + K));
  FParams.Add(Result);
end;

{ the token K of the first copy is in a case statement's label: it has to be a constant }
function TCopyMerge.InCaseLabel(K: Integer): Boolean;
var
  RT: TRawToks;
begin
  RT := Copies[0].RT;
  Result := False;
  while (K < Copies[0].K1) and (RT.T[K].Kind in [tkIdent, tkNumber, tkString]) or RT.IsSy(K, syComma) or RT.IsSy(K, syDotDot) or
    RT.IsSy(K, syMinus) do Inc(K);
  if RT.IsSy(K, syColon) then Result := True;
end;

{ the names at token K of the copies (K: from each copy's first one on) }
function TCopyMerge.TakeName(K: Integer; out Error: string): Boolean;
var
  I, Tok: Integer;
  Names: array of TCINameUse;
  RT: TRawToks;
  Name, Id, SlotName, TypeText, Wanted: string;
  AllLocal, OneKey, OneText, Implicit, AnyWritten, AllVars, AllConst, Known: Boolean;
  Cat: TCITypeCategory;
  P: TMergeParam;
  N: TCINameUse;
begin
  Result := False;
  Error := '';
  SetLength(Names, Count);
  RT := Copies[0].RT;
  Tok := Copies[0].K0 + K;
  Name := RT.Txt(Tok);
  Known := True;
  AllLocal := True;
  OneKey := True;
  OneText := True;
  Implicit := False;
  AnyWritten := False;
  AllVars := True;
  AllConst := True;
  Id := '';
  for I := 0 to Count - 1 do
  begin
    N := NameAt(I, Copies[I].RT.T[Copies[I].K0 + K].Start);
    Names[I] := N;
    if not SameText(Copies[I].RT.Txt(Copies[I].K0 + K), Name) then OneText := False;
    Id := Id + Copies[I].RT.Txt(Copies[I].K0 + K) + #9;
    if (N = nil) or (N.Kind = ckUnknown) and (N.Key = '') then
    begin
      Known := False;
      Continue;
    end;
    if not (N.Local or (N.Key = 'RESULT')) then AllLocal := False;
    if N.Key <> Names[0].Key then OneKey := False;
    if N.Written then AnyWritten := True;
    if N.Member and not N.Qualified and (N.WithStart < 0) then Implicit := True;
    if not (N.Kind in [ckVar, ckField, ckParam, ckLocalVar]) or (N.Modifier = 'const') then AllVars := False;
    if not (N.Kind in [ckConst, ckEnumValue, ckResourceString]) then AllConst := False;
  end;
  { a member after a dot, a name of a with statement among the statements: the same words mean the same }
  if RT.IsSy(Tok - 1, syDot) or Known and (Names[0].WithStart >= 0) then
  begin
    Result := OneText;
    if not Result then Error := Format('%s: %s differs', [FTitles[0], Name]);
    Exit;
  end;
  if not Known then
  begin
    { one of the compiler's own, or a name nothing is known of }
    Result := OneText;
    if not Result then Error := Format('Code insight does not know %s', [Name]);
    Exit;
  end;
  if AllLocal then
  begin
    Result := PairVariables(Names, Error);
    Exit;
  end;
  if OneKey and ((ClassName <> '') or not Implicit) then
  begin
    Result := True;
    if Names[0].Key <> 'SELF' then Exit;
    Result := ClassName <> '';
    if not Result then Error := 'The copies are methods of several classes and use Self';
    Exit;
  end;
  if Names[0].Key = 'SELF' then
  begin
    Error := 'The copies are methods of several classes and use Self';
    Exit;
  end;
  { another symbol in some copy, or a member of the class a plain routine does not have }
  if not (AllVars or AllConst) then
    for I := 0 to Count - 1 do
      if Names[I].Kind in [ckProcedure, ckFunction, ckConstructor, ckDestructor, ckType, ckClass, ckUnit] then
      begin
        Error := Format('%s is another one in %s', [Name, FTitles[I]]);
        if Implicit and OneKey then Error := Format('The copies call %s of their class: they are methods of several classes', [Name]);
        Exit;
      end;
  Wanted := Name;
  if AllConst then
  begin
    if InCaseLabel(Tok) then
    begin
      Error := Format('%s differs in a case statement''s label', [Name]);
      Exit;
    end;
    TypeText := SlotTypeAt(FCI, Copies[0].FileName, Copies[0].Source, RT, Tok, SlotName);
    if (TypeText = '') or not (RT.IsSy(Tok + 1, syComma) or RT.IsSy(Tok + 1, syRParen) or RT.IsSy(Tok + 1, sySemicolon)) then
    begin
      Error := Format('The type of the constant %s is not known', [Name]);
      Exit;
    end;
    Wanted := SlotName;
  end
  else
  begin
    TypeText := Names[0].TypeText;
    for I := 0 to Count - 1 do
      if (Names[I].TypeText = '') or not SameText(Names[I].TypeText, TypeText) then
      begin
        Error := Format('%s is another type in %s', [Name, FTitles[I]]);
        Exit;
      end;
  end;
  P := ParamFor(K, Id, TypeText, Wanted);
  if not AllConst then
  begin
    Cat := FCI.TypeCategory(Copies[0].FileName, Copies[0].Source, Copies[0].Start, TypeText);
    { an object, an interface: its reference; what may change while the statements run: the variable itself }
    if AnyWritten or not (Cat in [tcClass, tcInterface]) then
    begin
      if not AllVars then
      begin
        Error := Format('%s differs and is no variable: it cannot be handed to the routine', [Name]);
        Exit;
      end;
      P.Modifier := 'var';
    end;
  end;
  Copies[0].PutName(RT.T[Tok].Start, P.Name);
  Result := True;
end;

{ the numbers, strings - True and False - at token K of the copies }
function TCopyMerge.TakeValue(K: Integer; out Error: string): Boolean;
var
  I, Tok, N: Integer;
  RT: TRawToks;
  Id, TypeText, SlotName, S: string;
  Same, Alone: Boolean;
  P: TMergeParam;
begin
  Result := True;
  Error := '';
  RT := Copies[0].RT;
  Tok := Copies[0].K0 + K;
  Same := True;
  Id := '';
  for I := 0 to Count - 1 do
  begin
    S := Copies[I].RT.Txt(Copies[I].K0 + K);
    if S <> RT.Txt(Tok) then Same := False;
    Id := Id + S + #9;
  end;
  if Same then Exit;
  Result := False;
  if InCaseLabel(Tok) then
  begin
    Error := Format('%s differs in a case statement''s label', [RT.Txt(Tok)]);
    Exit;
  end;
  Alone := RT.IsSy(Tok + 1, syComma) or RT.IsSy(Tok + 1, syRParen) or RT.IsSy(Tok + 1, sySemicolon) or
    (RT.T[Tok + 1].Kind = tkKeyword) and (RT.T[Tok + 1].Keyword in [kwElse, kwEnd, kwUntil]);
  TypeText := '';
  if Alone then TypeText := SlotTypeAt(FCI, Copies[0].FileName, Copies[0].Source, RT, Tok, SlotName);
  { the place says nothing: what the value itself is }
  if TypeText = '' then
    case RT.T[Tok].Kind of
      tkIdent: TypeText := 'Boolean';
      tkNumber:
        begin
          TypeText := 'Integer';
          for I := 0 to Count - 1 do
          begin
            S := Copies[I].RT.Txt(Copies[I].K0 + K);
            if TryStrToInt(S, N) then Continue;
            if (S[1] = '$') or (Pos('.', S) = 0) and (Pos('E', UpperCase(S)) = 0) then
            begin
              Error := Format('%s is no Integer', [S]);
              Exit;
            end;
            TypeText := 'Extended';
          end;
        end;
      tkString:
        if RT.IsSy(Tok - 1, syPlus) or RT.IsSy(Tok + 1, syPlus) or RT.IsSy(Tok - 1, syAssign) then TypeText := 'string';
    end;
  if TypeText = '' then
  begin
    Error := Format('What %s is used as is not known', [RT.Txt(Tok)]);
    Exit;
  end;
  P := ParamFor(K, Id, TypeText, SlotName);
  if SameText(TypeText, 'string') then P.Modifier := 'const';
  Copies[0].PutName(RT.T[Tok].Start, P.Name);
  Result := True;
end;

function TCopyMerge.Take(Finder: TDupFinder; Group: TDupGroup; GetSource: TRefGetSource; out Error: string): Boolean;
var
  I, K, J, First, N, A, B, Base: Integer;
  Src: string;
  Whole: Boolean;
  X: TExtraction;
  V, W: TExtractVar;
  T0, T: PToken;

  function TakePlace(Place: Integer): Boolean;
  begin
    Result := False;
    if not GetSource(Group[Place].FileName, Src) then
    begin
      Error := Group[Place].Rel + ' could not be read';
      Exit;
    end;
    Finder.RangeOf(Group[Place], First, N, A, B, Whole);
    X := TExtraction.Create(FCI, Group[Place].FileName, Src);
    FCopies.Add(X);
    FTitles.Add(Group[Place].Routine);
    Result := X.Take(A, B, Whole, Error);
    if not Result then Error := Format('%s: %s', [Group[Place].Title, Error]);
  end;

begin
  Result := False;
  Error := '';
  if Group.Kind <> duCopies then
  begin
    Error := 'The copies differ in statements. Take the changes over first, so that they are the same.';
    Exit;
  end;
  if not Finder.WholeStatements(Group, First, N) then
  begin
    Error := 'The copies have no whole statements in common';
    Exit;
  end;
  { the new routine is made of a copy in a unit: a program can use it, but no unit a program's routine }
  Base := 0;
  while (Base < Group.Count - 1) and not SameText(ExtractFileExt(Group[Base].FileName), '.pas') do Inc(Base);
  if not TakePlace(Base) then Exit;
  for I := 0 to Group.Count - 1 do
    if (I <> Base) and not TakePlace(I) then Exit;
  SetLength(FPairs, Count);
  SetLength(FNext, Count);
  for I := 0 to Count - 1 do FPairs[I] := TStringList.Create;
  { the methods of one class; class methods only among themselves }
  ClassName := Copies[0].ClassName;
  for I := 1 to Count - 1 do
    if not SameText(Copies[I].ClassName, ClassName) or not SameText(Copies[I].FileName, Copies[0].FileName) then ClassName := '';
  if ClassName <> '' then
    for I := 1 to Count - 1 do
      if (sfClassMethod in Copies[I].Method.Flags) <> (sfClassMethod in Copies[0].Method.Flags) then
      begin
        Error := 'Some of the copies are in class methods, others are not';
        Exit;
      end;
  { token by token }
  for I := 1 to Count - 1 do
    if Copies[I].K1 - Copies[I].K0 <> Copies[0].K1 - Copies[0].K0 then
    begin
      Error := 'The copies have conditional compilation in them';
      Exit;
    end;
  for K := 0 to Copies[0].K1 - Copies[0].K0 do
  begin
    T0 := @Copies[0].RT.T[Copies[0].K0 + K];
    for I := 1 to Count - 1 do
    begin
      T := @Copies[I].RT.T[Copies[I].K0 + K];
      if (T.Kind <> T0.Kind) or (T.Keyword <> T0.Keyword) or (T.Symbol <> T0.Symbol) then
      begin
        Error := 'The copies have conditional compilation in them';
        Exit;
      end;
    end;
    if (T0.Kind in [tkNumber, tkString]) or
      (T0.Kind = tkIdent) and (Copies[0].RT.IsId(Copies[0].K0 + K, 'True') or Copies[0].RT.IsId(Copies[0].K0 + K, 'False')) then
    begin
      if not TakeValue(K, Error) then Exit;
    end
    else if (T0.Kind = tkIdent) and not TakeName(K, Error) then Exit;
  end;
  if FParams.Count > MostMergeParams then
  begin
    Error := Format('%d names and values differ between the copies: a routine with so many parameters would not be easier to read',
      [FParams.Count]);
    Exit;
  end;
  { what one of the copies hands in or needs afterwards goes in or comes out for all }
  for J := 0 to Copies[0].Vars.Count - 1 do
  begin
    V := Copies[0].Item(J);
    for I := 1 to Count - 1 do
    begin
      W := Copies[I].VarOf(PairedKey(I, V));
      if W = nil then
      begin
        Error := Format('%s is not known in %s', [V.Name, FTitles[I]]);
        Exit;
      end;
      if W.GoesIn then V.GoesIn := True;
      if W.GoesOut then V.GoesOut := True;
      if W.Modifier <> 'const' then V.Modifier := '';
    end;
  end;
  Copies[0].ChooseResult;
  if ClassName = '' then
    for I := 0 to Count - 1 do Copies[I].ClassName := '';
  Result := True;
end;

function TCopyMerge.ParamsText: string;
var
  I: Integer;
  P: TMergeParam;
begin
  Result := '';
  for I := 0 to FParams.Count - 1 do
  begin
    P := TMergeParam(FParams[I]);
    if Result <> '' then Result := Result + '; ';
    if P.Modifier <> '' then Result := Result + P.Modifier + ' ';
    Result := Result + P.Name + ': ' + P.TypeText;
  end;
end;

{ the variable of a copy that stands for V of the first one }
function TCopyMerge.PairedKey(Copy: Integer; V: TExtractVar): string;
begin
  if Copy = 0 then Result := V.Key else Result := FPairs[Copy].Values[V.Key];
end;

function TCopyMerge.PairedName(Copy: Integer; V: TExtractVar): string;
begin
  Result := Copies[Copy].VarOf(PairedKey(Copy, V)).Name;
end;

function TCopyMerge.Plan(R: TRefactoring; const Name: string; Access: Integer; out Error: string): Boolean;
var
  I, J, N, Before, HeadingOfs: Integer;
  X, Base: TExtraction;
  V: TExtractVar;
  Args: array of string;
  Extra, ResultName: string;
  Others: Boolean;
  Seen, Units: TStringList;

begin
  Result := False;
  Error := '';
  Base := Copies[0];
  Others := False;
  HeadingOfs := -1;
  Before := Base.Top.HeadStart;
  for I := 0 to Count - 1 do
  begin
    X := Copies[I];
    R.SetSource(X.FileName, X.Source);
    if not X.NameIsFree(Name, Error) then Exit;
    if not SameText(X.FileName, Base.FileName) then Others := True
    else if X.Top.HeadStart < Before then Before := X.Top.HeadStart;
  end;
  if Others then
  begin
    { declared in the interface, which the other units use }
    if Base.U.ImplOfs = MaxInt then
    begin
      Error := 'The copies are in programs: put one of them into a unit first';
      Exit;
    end;
    HeadingOfs := Base.U.ImplOfs - 1;
    R.AddEdit(Base.FileName, Base.U.ImplOfs, 0, Base.Heading(Name, ParamsText, False) + Base.EOL + Base.EOL);
  end;
  if not Base.TypesFit(HeadingOfs, Error) then Exit;
  for I := 0 to FParams.Count - 1 do
    if not Base.TypeFits(TMergeParam(FParams[I]).TypeText, TMergeParam(FParams[I]).Name, HeadingOfs, Error) then Exit;
  if not Base.PutRoutine(R, Name, ParamsText, Access, Before, Error) then Exit;
  for I := 0 to Count - 1 do
  begin
    X := Copies[I];
    N := 0;
    SetLength(Args, Base.Vars.Count);
    ResultName := '';
    for J := 0 to Base.Vars.Count - 1 do
    begin
      V := Base.Item(J);
      if V = Base.ResultVar then
      begin
        { a copy that does not need it calls the function as a procedure }
        if not X.IsInside(X.VarOf(PairedKey(I, V))) then ResultName := PairedName(I, V);
      end
      else if Base.IsPassed(V) then
      begin
        Args[N] := PairedName(I, V);
        Inc(N);
      end;
    end;
    Extra := '';
    for J := 0 to FParams.Count - 1 do
    begin
      if Extra <> '' then Extra := Extra + ', ';
      Extra := Extra + TMergeParam(FParams[J]).Args[I];
    end;
    X.PutCall(R, Name, Extra, System.Copy(Args, 0, N), ResultName);
  end;
  { a variable only the statements used is the new routine's now: it leaves the routines they were in, unless another
    copy hands it over }
  for I := 0 to Count - 1 do
    for J := 0 to Base.Vars.Count - 1 do
    begin
      V := Base.Item(J);
      if Base.IsPassed(V) then Copies[I].VarOf(PairedKey(I, V)).After := True;
    end;
  for I := 0 to Count - 1 do DropInsideVars(R, Copies[I]);
  if Others then
  begin
    Seen := TStringList.Create;
    Units := TStringList.Create;
    try
      Units.Add(Base.U.Name);
      for I := 1 to Count - 1 do
      begin
        X := Copies[I];
        if SameText(X.FileName, Base.FileName) or (Seen.IndexOf(X.FileName) >= 0) then Continue;
        Seen.Add(X.FileName);
        if FileUsesUnit(FCI, X.FileName, X.Source, Base.U.Name) then Continue;
        if not AddUsesNames(R, X.FileName, X.Source, X.RT, X.U, Units, True) then
        begin
          Error := Format('%s could not be added to the uses clause of %s', [Base.U.Name, X.U.Name]);
          Exit;
        end;
      end;
    finally
      Units.Free;
      Seen.Free;
    end;
  end;
  if ClassName <> '' then R.Title := Format('Merge %d copies into %s.%s', [Count, ClassName, Name])
  else R.Title := Format('Merge %d copies into %s', [Count, Name]);
  Result := True;
end;

end.
