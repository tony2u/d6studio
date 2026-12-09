{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdTypeHierarchy;

{ D6 Studio - the family of a class or interface in the Browser's model (TCodeInsight.Browse): its ancestors from
  the root down, the interfaces a class names, its subtypes - a class's descendants; an interface's descendants and
  the classes that name it -; of a method, the ancestor's method it overrides and the descendants' methods that
  override it; and the markers of a unit's methods for the code editor's gutter. Methods are matched by name, as
  an override names the method it overrides: overloads of a name count together. }

{$Q-,R-,B-,H+}

interface

uses
  SysUtils, Classes, SdCodeInsight;

type
  { a line of a unit whose method overrides an ancestor's (Overrides) or is overridden by descendants
    (Overridden): its declaration's line in its class and its implementation's heading }
  TOverrideMark = record
    Line: Integer;                // 1-based
    Method: TCIBrowseSym;         // the method's declaration in the model
    Overrides, Overridden: Boolean;
  end;
  TOverrideMarks = array of TOverrideMark;

const
  { the words of a marker's tip and menu: before the method it overrides, before each that overrides it }
  OverridesText = 'Overrides ';
  OverriddenText = 'Overridden in ';

{ a class or an interface: what the Type Hierarchy shows }
function IsHierarchyType(S: TCIBrowseSym): Boolean;
function IsMethod(S: TCIBrowseSym): Boolean;
{ the class or interface Name declared in FileName (any case; nil: none) }
function FindModelType(Model: TCIBrowseModel; const FileName, Name: string): TCIBrowseSym;
{ the class or interface named at Pos of a text - its name, a use of it -, else the one whose declaration or method
  holds Pos ('' none): its name and its file }
function TypeAt(CI: TCodeInsight; const FileName, Source: string; Pos: Integer; out TypeFile: string): string;
{ the subtypes of T, in the model's order: a class's descendants; an interface's descendants, then the classes that
  name it }
procedure SubtypesOf(T: TCIBrowseSym; List: TList);
{ the ancestor's method M overrides, the nearest (nil: none, or no override) }
function OverriddenMethod(M: TCIBrowseSym): TCIBrowseSym;
{ the descendants' methods that override M, nearest first (none: M is static) }
procedure OverridingMethods(M: TCIBrowseSym; List: TList);
{ the markers of the methods of the classes FileName declares, by line - their declarations' lines and their
  implementations' (Nav, the navigation of the file's text); a line once }
procedure OverrideMarks(Model: TCIBrowseModel; const FileName: string; Nav: TCINavigation;
  var Marks: TOverrideMarks; out Count: Integer);
{ the methods behind the marker of Line, its targets: the ones they override (Up), else those that override them
  (TCIBrowseSym, not owned) }
procedure MarkTargets(Model: TCIBrowseModel; const FileName: string; Nav: TCINavigation; Line: Integer; Up: Boolean;
  List: TList);
{ a method's name with its class's: 'TBase.Paint' }
function MethodPath(M: TCIBrowseSym): string;
{ what the marker of Line stands for: 'Overrides TBase.Paint', then 'Overridden in TMid.Paint, TLeaf.Paint' on a line
  of its own ('' none) }
function MarkNote(Model: TCIBrowseModel; const FileName: string; Nav: TCINavigation; Line: Integer): string;

implementation

function IsHierarchyType(S: TCIBrowseSym): Boolean;
begin
  Result := (S <> nil) and (S.Kind in [ckClass, ckInterface]);
end;

function IsMethod(S: TCIBrowseSym): Boolean;
begin
  Result := (S <> nil) and (S.Kind in [ckProcedure, ckFunction, ckConstructor, ckDestructor]);
end;

function FindModelType(Model: TCIBrowseModel; const FileName, Name: string): TCIBrowseSym;
var
  I: Integer;
begin
  for I := 0 to Model.ClassList.Count - 1 do
  begin
    Result := TCIBrowseSym(Model.ClassList[I]);
    if SameText(Result.Name, Name) and ((FileName = '') or SameText(Result.UnitInfo.FileName, FileName)) then Exit;
  end;
  Result := nil;
end;

function TypeAt(CI: TCodeInsight; const FileName, Source: string; Pos: Integer; out TypeFile: string): string;
var
  Item: TCIItem;
  Nav: TCINavigation;
  Cls: TCINavItem;
  Line, I: Integer;
begin
  Result := '';
  TypeFile := '';
  if CI.FindDeclaration(FileName, Source, Pos, Item) and (Item.Kind in [ckClass, ckInterface]) then
  begin
    TypeFile := Item.FileName;
    if TypeFile = '' then TypeFile := FileName;
    Result := Item.Name;
    Exit;
  end;
  Line := 1;
  for I := 1 to Pos do
    if (I <= Length(Source)) and (Source[I] = #10) then Inc(Line);
  Nav := CI.GetNavigation(FileName, Source);
  try
    Nav.At(Line, Cls);
    if (Cls <> nil) and (Cls.Kind in [ckClass, ckInterface]) then
    begin
      Result := Cls.Name;
      TypeFile := FileName;
    end;
  finally
    Nav.Free;
  end;
end;

procedure SubtypesOf(T: TCIBrowseSym; List: TList);
var
  I: Integer;
begin
  List.Clear;
  for I := 0 to T.Descendants.Count - 1 do List.Add(T.Descendants[I]);
  for I := 0 to T.Implementers.Count - 1 do List.Add(T.Implementers[I]);
end;

{ T's method of M's name (nil: none) }
function MethodOf(T: TCIBrowseSym; const Name: string): TCIBrowseSym;
var
  I: Integer;
begin
  for I := 0 to T.Members.Count - 1 do
  begin
    Result := TCIBrowseSym(T.Members[I]);
    if IsMethod(Result) and SameText(Result.Name, Name) then Exit;
  end;
  Result := nil;
end;

function OverriddenMethod(M: TCIBrowseSym): TCIBrowseSym;
var
  T: TCIBrowseSym;
begin
  Result := nil;
  if (M.Dispatch <> cdOverride) or (M.Owner = nil) then Exit;
  T := M.Owner.Ancestor;
  while T <> nil do
  begin
    Result := MethodOf(T, M.Name);
    if (Result <> nil) and (Result.Dispatch <> cdStatic) then Exit;
    T := T.Ancestor;
  end;
  Result := nil;
end;

procedure OverridingMethods(M: TCIBrowseSym; List: TList);

  procedure Walk(T: TCIBrowseSym);
  var
    I: Integer;
    D, O: TCIBrowseSym;
  begin
    for I := 0 to T.Descendants.Count - 1 do
    begin
      D := TCIBrowseSym(T.Descendants[I]);
      O := MethodOf(D, M.Name);
      if (O <> nil) and (O.Dispatch = cdOverride) then List.Add(O);
    end;
    for I := 0 to T.Descendants.Count - 1 do Walk(TCIBrowseSym(T.Descendants[I]));
  end;

begin
  if (M.Dispatch <> cdStatic) and (M.Owner <> nil) then Walk(M.Owner);
end;

{ the implementation's line of method M of class ClassName in the navigation (0: none) }
function ImplLine(Nav: TCINavigation; const ClassName, Name: string): Integer;
var
  I: Integer;
  R: TCINavItem;
begin
  Result := 0;
  if Nav = nil then Exit;
  for I := 0 to Nav.Routines.Count - 1 do
  begin
    R := TCINavItem(Nav.Routines[I]);
    if (R.Owner <> nil) and SameText(R.Owner.Name, ClassName) and SameText(R.Name, Name) and (R.FirstLine > 0) then
    begin
      Result := R.Line;
      Exit;
    end;
  end;
end;

type
  { a virtual, dynamic, abstract or override method of a class FileName declares, its two lines (0: none) }
  TFileMethod = record
    M: TCIBrowseSym;
    DeclLine, ImplLine: Integer;
  end;
  TFileMethods = array of TFileMethod;

function FileMethods(Model: TCIBrowseModel; const FileName: string; Nav: TCINavigation): TFileMethods;
var
  I, K, N: Integer;
  T, M: TCIBrowseSym;
begin
  N := 0;
  SetLength(Result, 0);
  for I := 0 to Model.ClassList.Count - 1 do
  begin
    T := TCIBrowseSym(Model.ClassList[I]);
    if not SameText(T.UnitInfo.FileName, FileName) then Continue;
    for K := 0 to T.Members.Count - 1 do
    begin
      M := TCIBrowseSym(T.Members[K]);
      if not IsMethod(M) or (M.Dispatch = cdStatic) then Continue;
      if N = Length(Result) then SetLength(Result, N * 2 + 16);
      Result[N].M := M;
      Result[N].DeclLine := M.Line;
      Result[N].ImplLine := ImplLine(Nav, T.Name, M.Name);
      Inc(N);
    end;
  end;
  SetLength(Result, N);
end;

procedure OverrideMarks(Model: TCIBrowseModel; const FileName: string; Nav: TCINavigation;
  var Marks: TOverrideMarks; out Count: Integer);
var
  Methods: TFileMethods;
  I: Integer;
  Up, Down: Boolean;
  Over: TList;

  procedure Mark(Line: Integer; M: TCIBrowseSym);
  var
    J: Integer;
  begin
    if Line <= 0 then Exit;
    for J := 0 to Count - 1 do
      if Marks[J].Line = Line then
      begin
        Marks[J].Overrides := Marks[J].Overrides or Up;
        Marks[J].Overridden := Marks[J].Overridden or Down;
        Exit;
      end;
    if Count = Length(Marks) then SetLength(Marks, Count * 2 + 16);
    Marks[Count].Line := Line;
    Marks[Count].Method := M;
    Marks[Count].Overrides := Up;
    Marks[Count].Overridden := Down;
    Inc(Count);
  end;

begin
  Count := 0;
  Methods := FileMethods(Model, FileName, Nav);
  Over := TList.Create;
  try
    for I := 0 to High(Methods) do
    begin
      Up := OverriddenMethod(Methods[I].M) <> nil;
      Over.Clear;
      OverridingMethods(Methods[I].M, Over);
      Down := Over.Count > 0;
      if not Up and not Down then Continue;
      Mark(Methods[I].DeclLine, Methods[I].M);
      Mark(Methods[I].ImplLine, Methods[I].M);
    end;
  finally
    Over.Free;
  end;
end;

procedure MarkTargets(Model: TCIBrowseModel; const FileName: string; Nav: TCINavigation; Line: Integer; Up: Boolean;
  List: TList);
var
  Methods: TFileMethods;
  I: Integer;
  O: TCIBrowseSym;
begin
  List.Clear;
  Methods := FileMethods(Model, FileName, Nav);
  for I := 0 to High(Methods) do
  begin
    if (Methods[I].DeclLine <> Line) and (Methods[I].ImplLine <> Line) then Continue;
    if Up then
    begin
      O := OverriddenMethod(Methods[I].M);
      if (O <> nil) and (List.IndexOf(O) < 0) then List.Add(O);
    end
    else
      OverridingMethods(Methods[I].M, List);
  end;
end;

function MethodPath(M: TCIBrowseSym): string;
begin
  Result := M.Name;
  if M.Owner <> nil then Result := M.Owner.Name + '.' + Result;
end;

function MarkNote(Model: TCIBrowseModel; const FileName: string; Nav: TCINavigation; Line: Integer): string;
var
  L: TList;
  Up: Boolean;
  I: Integer;
  S: string;
begin
  Result := '';
  L := TList.Create;
  try
    for Up := True downto False do
    begin
      MarkTargets(Model, FileName, Nav, Line, Up, L);
      if L.Count = 0 then Continue;
      if Up then S := OverridesText else S := OverriddenText;
      for I := 0 to L.Count - 1 do
      begin
        if I > 0 then S := S + ', ';
        S := S + MethodPath(TCIBrowseSym(L[I]));
      end;
      if Result <> '' then Result := Result + #13#10;
      Result := Result + S;
    end;
  finally
    L.Free;
  end;
end;

end.