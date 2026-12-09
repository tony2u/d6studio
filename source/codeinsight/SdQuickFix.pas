{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdQuickFix;

{ D6 Studio - quick fixes of Error Insight's errors (Edit | Quick Fix, Alt+Enter; the light bulb in the
  code editor's gutter; the Error List's menu): what can be done about an error, by its message.
  - Undeclared identifier: a declared name spelled almost the same, the units that declare it (into
    the uses clause), a local variable or a field of the class (the refactorings' Declare Variable /
    Field, the type they guess, else Variant); a method implemented but not declared: Complete Class.
  - Unsatisfied forward declaration: a method's body by Complete Class, a plain routine's an empty
    body at the end of the implementation.
  - A heading that differs from its declaration: the declaration's name, parameters and result.
  - The syntax check's "X expected but Y found": the token inserted after the token before Y (a
    missing END on a line of its own), '=' and ':=' exchanged; a ';' before ELSE removed.
  - Its hints of code nothing uses (SdUnused): the unit out of its uses clause - or every unit the text
    does not use -; the variable, the private member, the routine taken out (Safe Delete within the unit).
  - Its warnings, the code inspections (SdInspect): the fix the inspection gives - a change of the text, or the with
    statement taken away by Remove With.
  A fix is made as the refactorings' changes are (TRefactoring): PlanQuickFix puts them into one, which
  the IDE applies to the file at once. }

interface

uses
  SdCompat,
  Classes, SdCodeInsight, SdRefactor;

type
  { qfAddWord, qfIgnoreWord: a misspelled word (Text, IDE text) into the user's dictionary, ignored until D6 Studio
    closes - no change of the text: the IDE makes them (SdSpell) }
  TQuickFixKind = (qfText, qfDeclareVar, qfDeclareField, qfAddUses, qfCompleteClass, qfRemoveUnits, qfSafeDelete,
    qfRemoveWith, qfAddWord, qfIgnoreWord);

  TQuickFix = class
  public
    Kind: TQuickFixKind;
    Caption: string;
    Pos: Integer;              // where it works (0-based): the name's end; the declaration (Complete Class)
    Start, Len: Integer;       // qfText: the part of the text replaced ...
    Text: string;              // ... and its new text
    Name, TypeName: string;    // qfDeclareVar, qfDeclareField
    UnitName: string;          // qfAddUses ...; qfRemoveUnits: the units, ',' between them; qfText: a unit its text
                               // needs ('' none), added to the uses clause unless the file uses it
    InImpl: Boolean;           // ... into the implementation's uses clause
  end;

{ the error is of a kind that may have fixes (by its message alone: the light bulb) }
function HasQuickFixes(const E: TCIError): Boolean;
{ the fixes of the error E of Source - FileName's text - into Fixes (TQuickFix; the caller frees
  them), the likeliest first. Unused - a hint's: the units the text's hints say it does not use (nil none) }
procedure QuickFixes(CI: TCodeInsight; const FileName, Source: string; const E: TCIError; Fixes: TList;
  Unused: TStrings = nil);
{ a fix of Kind added to Fixes; a fix of the text: Len bytes from Start (0-based) replaced by Text }
function AddFix(Fixes: TList; Kind: TQuickFixKind; const Caption: string; Pos: Integer): TQuickFix;
function AddText(Fixes: TList; const Caption: string; Start, Len: Integer; const Text: string): TQuickFix;
{ the changes of fix F into R, finished (TRefactoring.Finish); False with Error when it cannot be
  made. FinishProperties: Complete Class's (Environment Options | Explorer) }
function PlanQuickFix(R: TRefactoring; CI: TCodeInsight; const FileName, Source: string; F: TQuickFix;
  FinishProperties: Boolean; out Error: string): Boolean;
{ the number of one-character edits - insert, delete, change, swap two neighbours - that make A into
  B, the letters' case not counting }
function EditDistance(const A, B: string): Integer;

implementation

uses
  SysUtils, StrUtils, SdPasLex, SdPasParser, SdFormSrc, SdUnused, SdRefactorClean, SdInspect;

const
  MsgUndeclared = 'Undeclared identifier: ''';
  MsgUnsatisfied = 'Unsatisfied forward or external declaration: ''';
  MsgDiffers = 'Declaration of ''';
  MsgExpected = ' expected but ';
  MsgSemicolon = 'Missing operator or semicolon';
  MsgElse = ''';'' not allowed before ''ELSE''';
  { the tokens a syntax error's fix inserts }
  InsertTokens: array[0..8] of string = (';', ')', ']', ',', 'THEN', 'DO', 'OF', 'TO', 'END');
  MaxUnits = 5;
  MaxSpellings = 3;

{ the name quoted after Prefix at the message's start }
function QuotedName(const Msg, Prefix: string; out Name: string): Boolean;
var
  P: Integer;
begin
  Result := AnsiStartsText(Prefix, Msg);
  if not Result then Exit;
  Name := Copy(Msg, Length(Prefix) + 1, MaxInt);
  P := Pos('''', Name);
  if P > 0 then Name := Copy(Name, 1, P - 1);
  Result := Name <> '';
end;

{ "X expected but Y found": the quoted tokens of X ("',' or ';'") into Wanted, upper case }
function ExpectedTokens(const Msg: string; Wanted: TStrings): Boolean;
var
  W: string;
  P, Q: Integer;
begin
  Wanted.Clear;
  P := Pos(MsgExpected, Msg);
  Result := P > 0;
  if not Result then Exit;
  W := Copy(Msg, 1, P - 1);
  P := Pos('''', W);
  while P > 0 do
  begin
    Q := PosEx('''', W, P + 1);
    if Q = 0 then Break;
    Wanted.Add(UpperCase(Copy(W, P + 1, Q - P - 1)));
    P := PosEx('''', W, Q + 1);
  end;
end;

function IsInsertToken(const S: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := Low(InsertTokens) to High(InsertTokens) do
    if S = InsertTokens[I] then Result := True;
end;

function HasQuickFixes(const E: TCIError): Boolean;
var
  Wanted: TStringList;
  I: Integer;
  Kind: TUnusedKind;
  Name: string;
begin
  { a hint of code nothing uses: what is never named goes (a value only assigned stays: its assignments
    may do more) }
  if UnusedKindOf(E.Msg, Kind, Name) then
  begin
    Result := Kind <> ukValue;
    Exit;
  end;
  { a warning of the code inspections: by its kind }
  if InspectionHasFix(E.Msg) then
  begin
    Result := True;
    Exit;
  end;
  Result := AnsiStartsText(MsgUndeclared, E.Msg) or AnsiStartsText(MsgUnsatisfied, E.Msg) or
    AnsiStartsText(MsgDiffers, E.Msg) or SameText(E.Msg, MsgSemicolon) or SameText(E.Msg, MsgElse);
  if Result then Exit;
  Wanted := TStringList.Create;
  try
    if ExpectedTokens(E.Msg, Wanted) then
      for I := 0 to Wanted.Count - 1 do
        if IsInsertToken(Wanted[I]) or (Wanted[I] = ':=') or (Wanted[I] = '=') then Result := True;
  finally
    Wanted.Free;
  end;
end;

function EditDistance(const A, B: string): Integer;
var
  S, T: string;
  D: array of array of Integer;
  I, J, C: Integer;

  function Min3(X, Y, Z: Integer): Integer;
  begin
    Result := X;
    if Y < Result then Result := Y;
    if Z < Result then Result := Z;
  end;

begin
  S := UpperCase(A);
  T := UpperCase(B);
  SetLength(D, Length(S) + 1, Length(T) + 1);
  for I := 0 to Length(S) do D[I, 0] := I;
  for J := 0 to Length(T) do D[0, J] := J;
  for I := 1 to Length(S) do
    for J := 1 to Length(T) do
    begin
      if S[I] = T[J] then C := 0 else C := 1;
      D[I, J] := Min3(D[I - 1, J] + 1, D[I, J - 1] + 1, D[I - 1, J - 1] + C);
      if (I > 1) and (J > 1) and (S[I] = T[J - 1]) and (S[I - 1] = T[J]) and (D[I - 2, J - 2] + 1 < D[I, J]) then
        D[I, J] := D[I - 2, J - 2] + 1;
    end;
  Result := D[Length(S), Length(T)];
end;

function AddFix(Fixes: TList; Kind: TQuickFixKind; const Caption: string; Pos: Integer): TQuickFix;
begin
  Result := TQuickFix.Create;
  Result.Kind := Kind;
  Result.Caption := Caption;
  Result.Pos := Pos;
  Fixes.Add(Result);
end;

function AddText(Fixes: TList; const Caption: string; Start, Len: Integer; const Text: string): TQuickFix;
begin
  Result := AddFix(Fixes, qfText, Caption, Start);
  Result.Start := Start;
  Result.Len := Len;
  Result.Text := Text;
end;

{ the token that ends the heading begun at I: its ';' outside brackets (-1: none) }
function HeadingEnd(RT: TRawToks; I: Integer): Integer;
var
  Depth: Integer;
begin
  Result := -1;
  Depth := 0;
  while I < RT.N do
  begin
    if RT.IsSy(I, syLParen) or RT.IsSy(I, syLBracket) then Inc(Depth)
    else if RT.IsSy(I, syRParen) or RT.IsSy(I, syRBracket) then Dec(Depth)
    else if (Depth = 0) and RT.IsSy(I, sySemicolon) then
    begin
      Result := I;
      Exit;
    end
    else if (Depth = 0) and (RT.IsKw(I, kwBegin) or RT.IsKw(I, kwEnd)) then Exit;
    Inc(I);
  end;
end;

function IsRoutineKw(RT: TRawToks; I: Integer): Boolean;
begin
  Result := RT.IsKw(I, kwProcedure) or RT.IsKw(I, kwFunction) or RT.IsKw(I, kwConstructor) or
    RT.IsKw(I, kwDestructor);
end;

{ a declared name spelled almost as Name, visible at the error: up to MaxSpellings, the nearest first }
procedure AddSpellings(CI: TCodeInsight; const FileName, Source, Name: string; const E: TCIError; Fixes: TList);
var
  Items: TCIItemList;
  Found: TStringList;
  I, D, Limit, PrefixStart: Integer;
  It: PCIItem;
begin
  { a third of the name's letters, at least one: Countr - Counter, not TBase - Erase }
  Limit := Length(Name) div 3;
  if Limit < 1 then Limit := 1;
  Items := TCIItemList.Create;
  Found := TStringList.Create;
  try
    if not CI.GetCompletions(FileName, Source, E.Start + E.Len, Items, PrefixStart) then Exit;
    for I := 0 to Items.Count - 1 do
    begin
      It := Items[I];
      if (It^.Kind in [ckKeyword, ckTemplate]) or (Abs(Length(It^.Name) - Length(Name)) > Limit) then Continue;
      D := EditDistance(Name, It^.Name);
      if (D = 0) or (D > Limit) then Continue;
      if Found.IndexOfName(UpperCase(It^.Name)) >= 0 then Continue;
      Found.Add(UpperCase(It^.Name) + '=' + Format('%d', [D]) + It^.Name);
    end;
    { the nearest first, then by name }
    for I := 0 to Found.Count - 1 do Found[I] := ValueFromIndex(Found, I);
    Found.Sort;
    for I := 0 to Found.Count - 1 do
    begin
      if I = MaxSpellings then Break;
      AddText(Fixes, Format('Change to %s', [Copy(Found[I], 2, MaxInt)]), E.Start, E.Len, Copy(Found[I], 2, MaxInt));
    end;
  finally
    Found.Free;
    Items.Free;
  end;
end;

procedure UndeclaredFixes(CI: TCodeInsight; const FileName, Source, Name: string; const E: TCIError;
  RT: TRawToks; Fixes: TList);
var
  K, I: Integer;
  Nm, Ty, Err: string;
  InMethod, InImpl: Boolean;
  Units: TStringList;
  F: TQuickFix;
begin
  K := RT.FirstAt(E.Start);
  { a method implemented but not declared ("TFoo.Bar" of its heading): Complete Class declares it }
  if RT.IsSy(K - 1, syDot) and RT.IsIdent(K - 2) and IsRoutineKw(RT, K - 3) then
  begin
    AddFix(Fixes, qfCompleteClass, Format('Declare %s in its class (Complete Class)', [Name]), E.Start);
    Exit;
  end;
  AddSpellings(CI, FileName, Source, Name, E, Fixes);
  { a member after a dot: only its spelling - a unit or a declaration here would not give it }
  if RT.IsSy(K - 1, syDot) then Exit;
  Units := TStringList.Create;
  try
    if FindUnitTarget(CI, FileName, Source, E.Start + E.Len, Nm, Units, InImpl, Err) then
      for I := 0 to Units.Count - 1 do
      begin
        if I = MaxUnits then Break;
        F := AddFix(Fixes, qfAddUses, Format('Add %s to the uses clause', [Units.Names[I]]), E.Start + E.Len);
        F.UnitName := Units.Names[I];
        F.InImpl := InImpl;
      end;
  finally
    Units.Free;
  end;
  if DeclareTarget(CI, FileName, Source, E.Start + E.Len, Nm, Ty, InMethod, Err) then
  begin
    if Trim(Ty) = '' then Ty := 'Variant';
    F := AddFix(Fixes, qfDeclareVar, Format('Declare variable %s: %s', [Nm, Ty]), E.Start + E.Len);
    F.Name := Nm;
    F.TypeName := Ty;
    if InMethod then
    begin
      F := AddFix(Fixes, qfDeclareField, Format('Declare field %s: %s', [Nm, Ty]), E.Start + E.Len);
      F.Name := Nm;
      F.TypeName := Ty;
    end;
  end;
end;

{ the place an empty body goes: before initialization / finalization, else before the unit's last
  "end." (-1: no implementation) }
function BodyPlace(RT: TRawToks): Integer;
var
  I, Impl: Integer;
begin
  Result := -1;
  Impl := -1;
  for I := 0 to RT.N - 1 do
    if RT.IsKw(I, kwImplementation) then
    begin
      Impl := I;
      Break;
    end;
  if Impl < 0 then Exit;
  for I := Impl + 1 to RT.N - 1 do
    if RT.IsKw(I, kwInitialization) or RT.IsKw(I, kwFinalization) then
    begin
      Result := I;
      Exit;
    end;
  for I := RT.N - 2 downto Impl + 1 do
    if RT.IsKw(I, kwEnd) and RT.IsSy(I + 1, syDot) then
    begin
      Result := I;
      Exit;
    end;
end;

procedure UnsatisfiedFixes(const Source, Name: string; const E: TCIError; RT: TRawToks; Fixes: TList);
var
  S, EOL: string;
  L, C, K, H, J, At, LS: Integer;
begin
  S := Source;
  if FSCompleteClass(S, E.Start, False, L, C) and (S <> Source) then
  begin
    AddFix(Fixes, qfCompleteClass, Format('Write the body of %s (Complete Class)', [Name]), E.Start);
    Exit;
  end;
  { a plain routine: its heading up to its ';', then an empty body }
  K := RT.FirstAt(E.Start);
  H := K - 1;
  if not IsRoutineKw(RT, H) then Exit;
  J := HeadingEnd(RT, K);
  At := BodyPlace(RT);
  if (J < 0) or (At < 0) then Exit;
  EOL := DetectEOL(Source);
  LS := LineStartOf(Source, RT.T[At].Start);
  AddText(Fixes, Format('Add an empty body for %s', [Name]), LS, 0,
    Copy(Source, RT.T[H].Start + 1, RT.EndOf(J) - RT.T[H].Start) + EOL + 'begin' + EOL + 'end;' + EOL + EOL);
end;

procedure DiffersFixes(CI: TCodeInsight; const FileName, Source, Name: string; const E: TCIError; RT: TRawToks;
  Fixes: TList);
var
  U: TUnitInfo;
  ToLine, ToCol, K, KEnd, D, DEnd, I: Integer;
begin
  U := ParseText(CI, FileName, Source);
  try
    if not U.FindCounterpart(E.Line, ToLine, ToCol) then Exit;
  finally
    U.Free;
  end;
  D := -1;
  for I := 0 to RT.N - 1 do
    if (RT.T[I].Line = ToLine) and (RT.T[I].Col = ToCol) then
    begin
      D := I;
      Break;
    end;
  K := RT.FirstAt(E.Start);
  if (D < 0) or (K >= RT.N) or (D = K) then Exit;
  DEnd := HeadingEnd(RT, D);
  KEnd := HeadingEnd(RT, K);
  if (DEnd < 0) or (KEnd < 0) then Exit;
  { the name, parameters and result of the declaration over those of the implementation (a method's
    class before the name stays) }
  AddText(Fixes, Format('Make the heading of %s match its declaration', [Name]), RT.T[K].Start,
    RT.T[KEnd].Start - RT.T[K].Start, Copy(Source, RT.T[D].Start + 1, RT.T[DEnd].Start - RT.T[D].Start));
end;

procedure SyntaxFixes(const Source: string; const E: TCIError; RT: TRawToks; Fixes: TList);
var
  Wanted: TStringList;
  K, I, LS: Integer;
  W, Found, Indent: string;
begin
  K := RT.FirstAt(E.Start);
  if K < 1 then Exit;
  if SameText(E.Msg, MsgElse) then
  begin
    if RT.IsSy(K - 1, sySemicolon) then AddText(Fixes, 'Remove the '';'' before else', RT.T[K - 1].Start, 1, '');
    Exit;
  end;
  if SameText(E.Msg, MsgSemicolon) then
  begin
    AddText(Fixes, 'Insert '';''', RT.EndOf(K - 1), 0, ';');
    Exit;
  end;
  Wanted := TStringList.Create;
  try
    if not ExpectedTokens(E.Msg, Wanted) then Exit;
    if K < RT.N then Found := RT.Txt(K) else Found := '';
    for I := 0 to Wanted.Count - 1 do
    begin
      W := Wanted[I];
      if ((W = ':=') and (Found = '=')) or ((W = '=') and (Found = ':=')) then
        AddText(Fixes, Format('Replace ''%s'' with ''%s''', [Found, W]), RT.T[K].Start, RT.T[K].Len, W)
      else if W = 'END' then
      begin
        { on a line of its own before the found token, when that begins its line }
        LS := LineStartOf(Source, E.Start);
        Indent := Copy(Source, LS + 1, E.Start - LS);
        if Trim(Indent) = '' then
          AddText(Fixes, 'Insert ''end;''', LS, 0, Indent + 'end;' + DetectEOL(Source))
        else
          AddText(Fixes, 'Insert ''end;''', RT.EndOf(K - 1), 0, ' end;');
      end
      else if IsInsertToken(W) then
        if W[1] in ['A'..'Z'] then
          AddText(Fixes, Format('Insert ''%s''', [LowerCase(W)]), RT.EndOf(K - 1), 0, ' ' + LowerCase(W))
        else
          AddText(Fixes, Format('Insert ''%s''', [W]), RT.EndOf(K - 1), 0, W);
    end;
  finally
    Wanted.Free;
  end;
end;

procedure QuickFixes(CI: TCodeInsight; const FileName, Source: string; const E: TCIError; Fixes: TList;
  Unused: TStrings = nil);
const
  What: array[TUnusedKind] of string = ('unit', 'variable', 'variable', 'member', 'routine');
var
  RT: TRawToks;
  Name: string;
  Kind: TUnusedKind;
  F: TQuickFix;
  Fix: TInspectFix;
begin
  { a warning of the code inspections: its fix }
  if InspectionFix(Source, E, Fix) then
  begin
    if Fix.RemoveWith then AddFix(Fixes, qfRemoveWith, Fix.Caption, Fix.Start)
    else AddText(Fixes, Fix.Caption, Fix.Start, Fix.Len, Fix.Text).UnitName := Fix.UsesUnit;
    Exit;
  end;
  if UnusedKindOf(E.Msg, Kind, Name) then
  begin
    case Kind of
      ukUnit:
        begin
          AddFix(Fixes, qfRemoveUnits, Format('Remove unused unit ''%s''', [Name]), E.Start).UnitName := Name;
          if (Unused <> nil) and (Unused.Count > 1) then
          begin
            F := AddFix(Fixes, qfRemoveUnits, 'Remove all unused units', E.Start);
            Unused.Delimiter := ',';
            F.UnitName := Unused.DelimitedText;
          end;
        end;
      ukVariable, ukMember, ukRoutine:
        AddFix(Fixes, qfSafeDelete, Format('Remove unused %s ''%s''', [What[Kind], Name]), E.Start);
    end;
    Exit;
  end;
  RT := TRawToks.Create(Source, False);
  try
    if QuotedName(E.Msg, MsgUndeclared, Name) then UndeclaredFixes(CI, FileName, Source, Name, E, RT, Fixes)
    else if QuotedName(E.Msg, MsgUnsatisfied, Name) then UnsatisfiedFixes(Source, Name, E, RT, Fixes)
    else if QuotedName(E.Msg, MsgDiffers, Name) then DiffersFixes(CI, FileName, Source, Name, E, RT, Fixes)
    else SyntaxFixes(Source, E, RT, Fixes);
  finally
    RT.Free;
  end;
end;

{ the units of F (qfRemoveUnits) out of the uses clauses }
function PlanRemoveUnits(R: TRefactoring; CI: TCodeInsight; const FileName, Source: string; F: TQuickFix;
  out Error: string): Boolean;
var
  Items, Kept: TStringList;
  I: Integer;
begin
  Items := TStringList.Create;
  Kept := TStringList.Create;
  try
    Items.Delimiter := ',';
    Items.DelimitedText := F.UnitName;
    for I := 0 to Items.Count - 1 do Items[I] := 'remove'#9 + Items[I];
    Result := PlanCleanUses(R, CI, FileName, Source, Items, Kept, Error);
  finally
    Kept.Free;
    Items.Free;
  end;
end;

{ the declaration at F.Pos taken out (qfSafeDelete), when nothing in the file names it }
function PlanRemoveDecl(R: TRefactoring; CI: TCodeInsight; const FileName, Source: string; F: TQuickFix;
  out Error: string): Boolean;
var
  Files, Used: TStringList;
  Info: TCISymbolInfo;
begin
  Files := TStringList.Create;
  Used := TStringList.Create;
  try
    Files.Add(FileName);
    Result := PlanSafeDelete(R, CI, FileName, Source, F.Pos, Files, Used, Info, Error);
    if not Result and (Error = '') and (Used.Count > 0) then Error := Format('%s is named: %s', [Info.Name, Used[0]]);
  finally
    Used.Free;
    Files.Free;
  end;
end;

function PlanQuickFix(R: TRefactoring; CI: TCodeInsight; const FileName, Source: string; F: TQuickFix;
  FinishProperties: Boolean; out Error: string): Boolean;
var
  S: string;
  L, C: Integer;
begin
  Error := '';
  R.SetSource(FileName, Source);
  R.Title := F.Caption;
  case F.Kind of
    qfText:
      begin
        Result := R.AddEdit(FileName, F.Start, F.Len, F.Text) <> nil;
        if not Result then Error := 'The change could not be made'
        { the unit the new text needs, unless the file uses it }
        else if (F.UnitName <> '') and not FileUsesUnit(CI, FileName, Source, F.UnitName) then
          Result := PlanAddUses(R, CI, FileName, Source, F.UnitName, False, Error);
      end;
    qfDeclareVar: Result := PlanDeclareVariable(R, CI, FileName, Source, F.Pos, F.Name, F.TypeName, Error);
    { a field private (the Code Explorer's access 1) }
    qfDeclareField: Result := PlanDeclareField(R, CI, FileName, Source, F.Pos, F.Name, F.TypeName, 1, Error);
    qfAddUses: Result := PlanAddUses(R, CI, FileName, Source, F.UnitName, F.InImpl, Error);
    qfCompleteClass:
      begin
        S := Source;
        Result := FSCompleteClass(S, F.Pos, FinishProperties, L, C) and (S <> Source);
        if Result then R.AddTextChange(FileName, Source, S) else Error := 'Complete Class has nothing to add';
      end;
    qfRemoveUnits: Result := PlanRemoveUnits(R, CI, FileName, Source, F, Error);
    qfSafeDelete: Result := PlanRemoveDecl(R, CI, FileName, Source, F, Error);
    qfRemoveWith: Result := PlanRemoveWith(R, CI, FileName, Source, F.Pos, Error);
  else
    Result := False;
  end;
  R.Title := F.Caption;
  if Result then R.Finish;
end;

end.