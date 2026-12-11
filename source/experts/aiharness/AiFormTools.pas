{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiFormTools;

{ The harness's tools for forms, through the form designer (IOTAFormEditor) and the designed
  components themselves (INTAComponent, RTTI):
    reading:  form_list_components, form_get_properties, form_screenshot (a picture of the form);
    changing: form_set_property, form_add_component, form_delete_component (approved first).
  A form is named by its unit (or .dfm); without a path the form of the current module is used.
  Values are text as the Object Inspector shows them: numbers, True/False, enumeration names
  (alClient), sets ([akLeft,akTop]), colours (clRed or $00FF8000), cursors, shortcuts (Ctrl+S),
  component names for references, the lines of a TStrings. Nested properties are named with a
  dot (Font.Style). An event's value is its handler's name, as on the Object Inspector's Events page: the
  designer makes the method in the unit when it has none (IDesigner.CreateMethod), '' takes it away.
  Each change gives the session the call that undoes it (TAiToolContext.AddUndo), which Changes makes to
  put it back: the old value, the component added deleted, a component deleted made again from its text
  (form_restore_component, a tool the model does not get). }

interface

uses
  AiCore;

procedure AddFormTools(List: TAiToolList);

implementation

uses
  Windows, SysUtils, Classes, TypInfo, Variants, Graphics, Controls, Menus, ToolsAPI, DesignIntf,
  AiJson, AiText, AiIde, AiImages, AiCompileCore;

type
  TFormPictureTool = class(TAiPathTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TListComponentsTool = class(TAiPathTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TGetPropertiesTool = class(TAiPathTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function Summarize(Input: TJson): string; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TSetPropertyTool = class(TAiChangeTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function Summarize(Input: TJson): string; override;
    procedure ChangedFiles(Input: TJson; Files: TStrings); override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TAddComponentTool = class(TAiChangeTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function Summarize(Input: TJson): string; override;
    procedure ChangedFiles(Input: TJson; Files: TStrings); override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TDeleteComponentTool = class(TAiChangeTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function Summarize(Input: TJson): string; override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

type
  { form_delete_component undone: the component made again from its form text, with its children }
  TRestoreComponentTool = class(TAiChangeTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

procedure AddFormTools(List: TAiToolList);
begin
  List.Add(TListComponentsTool.Create);
  List.Add(TGetPropertiesTool.Create);
  List.Add(TFormPictureTool.Create);
  List.Add(TSetPropertyTool.Create);
  List.Add(TAddComponentTool.Create);
  List.Add(TDeleteComponentTool.Create);
  List.AddHidden(TRestoreComponentTool.Create);
end;

{ ---------------------------------------------------------------- helpers }


{ the form editor of the input's path (a unit or its .dfm), else of the current module }
function FormEditorFor(Input: TJson; out FE: IOTAFormEditor; out Problem: string): Boolean;
var
  F: string;
  M: IOTAModule;
begin
  Result := False;
  FE := nil;
  Problem := '';
  { a form file stands for its unit }
  F := UnitFileOf(ArgPath(Input, 'path'));
  if F = '' then
  begin
    M := ModuleServices.CurrentModule;
    if M = nil then
    begin
      Problem := 'No module is open: give the path of the form''s unit.';
      Exit;
    end;
  end
  else
  begin
    M := FindModuleOf(F);
    if M = nil then
    begin
      if not FileExists(F) then
      begin
        Problem := 'There is no file ' + IdeToUtf8(F) + '.';
        Exit;
      end;
      KitOpenFile(F);
      M := FindModuleOf(F);
    end;
  end;
  FE := FormEditorOf(M);
  if FE = nil then
  begin
    if M <> nil then Problem := IdeToUtf8(M.FileName) + ' has no form.' else Problem := 'The form could not be opened.';
    Exit;
  end;
  if FE.GetRootComponent = nil then FE.Show;
  if FE.GetRootComponent = nil then
  begin
    Problem := 'The form of ' + IdeToUtf8(M.FileName) + ' could not be loaded in the designer.';
    Exit;
  end;
  Result := True;
end;

function RootOf(FE: IOTAFormEditor): TComponent;
var
  N: INTAComponent;
begin
  Result := nil;
  if Supports(FE.GetRootComponent, INTAComponent, N) then Result := N.GetComponent;
end;

function DesignerOf(FE: IOTAFormEditor): IDesigner;
var
  N: INTAFormEditor;
begin
  Result := nil;
  if Supports(FE, INTAFormEditor, N) then Result := N.FormDesigner;
end;

type
  { the class group of a form (VCL or CLX) active while the object lives, the one active before given back when it
    goes. Classes are found by name only in the active group, and Delphi 6's IDE changes the group only when a
    designer becomes the active window: a form the designer does not show active may find the other group's classes,
    or none (TButton, TLabel under CLX's) - the designer's CreateComponent and the reader alike }
  TClassGroupUse = class(TInterfacedObject)
  private
    FOld: TPersistentClass;
    FChanged: Boolean;
  public
    constructor Create(Root: TComponent);
    destructor Destroy; override;
  end;

constructor TClassGroupUse.Create(Root: TComponent);
var
  Group: TPersistentClass;
begin
  inherited Create;
  if Root = nil then Exit;
  Group := ClassGroupOf(Root);
  if Group = nil then Exit;
  FOld := ActivateClassGroup(Group);
  FChanged := (FOld <> nil) and (FOld <> Group);
end;

destructor TClassGroupUse.Destroy;
begin
  if FChanged then ActivateClassGroup(FOld);
  inherited Destroy;
end;

{ Root's class group active until the result is released (the end of the routine that holds it) }
function UseClassGroupOf(Root: TComponent): IUnknown;
begin
  Result := TClassGroupUse.Create(Root);
end;

{ the component called Name on the form ('' and the form's own name: the form) }
function ComponentOf(Root: TComponent; const Name: string): TComponent;
begin
  if (Name = '') or SameText(Name, Root.Name) then Result := Root
  else Result := Root.FindComponent(Name);
end;

{ the form of the input (its member path) and its component that the member Member names ('': the form); False
  with Problem (UTF-8) }
function FormComponentArg(Input: TJson; const Member: string; out FE: IOTAFormEditor; out Root, C: TComponent;
  out Problem: string): Boolean;
begin
  Root := nil;
  C := nil;
  Result := FormEditorFor(Input, FE, Problem);
  if not Result then Exit;
  Root := RootOf(FE);
  C := ComponentOf(Root, Utf8ToIde(Input.Str(Member)));
  Result := C <> nil;
  if not Result then Problem := 'The form has no component ' + Input.Str(Member) + '.';
end;

{ the object a dotted property path leads to, and the last name in it }
function WalkPath(Instance: TPersistent; const Path: string; out Target: TPersistent; out Last: string;
  out Problem: string): Boolean;
var
  Rest, Part: string;
  P: Integer;
  Info: PPropInfo;
  Obj: TObject;
begin
  Result := False;
  Target := Instance;
  Problem := '';
  Rest := Path;
  repeat
    P := Pos('.', Rest);
    if P = 0 then Break;
    Part := Copy(Rest, 1, P - 1);
    Delete(Rest, 1, P);
    Info := GetPropInfo(Target, Part);
    if (Info = nil) or (Info^.PropType^.Kind <> tkClass) then
    begin
      Problem := Format('%s has no object property %s.', [Target.ClassName, Part]);
      Exit;
    end;
    Obj := GetObjectProp(Target, Info);
    if not (Obj is TPersistent) then
    begin
      Problem := Format('%s.%s is not set.', [Target.ClassName, Part]);
      Exit;
    end;
    Target := TPersistent(Obj);
  until False;
  Last := Rest;
  Result := Last <> '';
  if not Result then Problem := 'The property name is empty.';
end;

{ the published property a dotted path names on Instance: the object that holds it and its RTTI;
  '' or the problem (an IDE string) }
function FindProp(Instance: TPersistent; const Path: string; out Target: TPersistent; out Info: PPropInfo): string;
var
  Last: string;
begin
  Info := nil;
  if not WalkPath(Instance, Path, Target, Last, Result) then Exit;
  Info := GetPropInfo(Target, Last);
  if Info = nil then Result := Format('%s has no published property %s.', [Target.ClassName, Last])
  else Result := '';
end;

function FloatText(X: Extended): string;
begin
  Result := FloatToStr(X);
  if AiDecimalSeparator <> '.' then Result := StringReplace(Result, AiDecimalSeparator, '.', []);
end;

function ValueText(Instance: TPersistent; Info: PPropInfo; FE: IOTAFormEditor): string;
var
  T: PTypeInfo;
  Obj: TObject;
  M: TMethod;
  D: IDesigner;
  S: TStrings;
  I: Integer;
begin
  T := Info^.PropType^;
  case T^.Kind of
    tkInteger:
      if T = TypeInfo(TColor) then Result := ColorToString(GetOrdProp(Instance, Info))
      else if T = TypeInfo(TCursor) then Result := CursorToString(GetOrdProp(Instance, Info))
      else if T = TypeInfo(TShortCut) then Result := ShortCutToText(GetOrdProp(Instance, Info))
      else Result := IntToStr(GetOrdProp(Instance, Info));
    tkChar: Result := Chr(GetOrdProp(Instance, Info));
    tkWChar: Result := WideToCodePage(WideChar(GetOrdProp(Instance, Info)), CP_ACP);
    tkEnumeration: Result := GetEnumProp(Instance, Info);
    tkSet: Result := GetSetProp(Instance, Info, True);
    tkFloat: Result := FloatText(GetFloatProp(Instance, Info));
    tkString, tkLString{$IFDEF UNICODE}, tkUString{$ENDIF}: Result := GetStrProp(Instance, Info);
    tkWString: Result := WideToCodePage(GetWideStrProp(Instance, Info), CP_ACP);
    tkVariant: Result := VarToStr(GetVariantProp(Instance, Info));
    tkInt64: Result := IntToStr(GetInt64Prop(Instance, Info));
    tkClass:
      begin
        Obj := GetObjectProp(Instance, Info);
        if Obj = nil then Result := 'nil'
        else if Obj is TComponent then Result := TComponent(Obj).Name
        else if Obj is TStrings then
        begin
          S := TStrings(Obj);
          Result := '';
          for I := 0 to S.Count - 1 do
          begin
            if I >= 20 then
            begin
              Result := Result + Format(' ... (%d lines)', [S.Count]);
              Break;
            end;
            if I > 0 then Result := Result + '\n';
            Result := Result + S[I];
          end;
          Result := '(' + Obj.ClassName + ') ' + Result;
        end
        else Result := '(' + Obj.ClassName + ': name it as ' + string(Info^.Name) + '.<property>)';
      end;
    tkMethod:
      begin
        M := GetMethodProp(Instance, Info);
        D := DesignerOf(FE);
        if (M.Code = nil) and (M.Data = nil) then Result := ''
        else if D <> nil then Result := D.GetMethodName(M)
        else Result := '(handler)';
      end;
  else
    Result := '(' + GetEnumName(TypeInfo(TTypeKind), Ord(T^.Kind)) + ')';
  end;
end;

type
  { the names IDesigner.GetMethods gives }
  TMethodNames = class
  public
    Names: TStringList;
    procedure Add(const S: string);
  end;

procedure TMethodNames.Add(const S: string);
begin
  Names.Add(S);
end;

{ the unit's method Name fits an event of the type TypeData }
function HandlerFits(D: IDesigner; TypeData: PTypeData; const Name: string): Boolean;
var
  N: TMethodNames;
begin
  N := TMethodNames.Create;
  N.Names := TStringList.Create;
  try
    D.GetMethods(TypeData, N.Add);
    Result := N.Names.IndexOf(Name) >= 0;
  finally
    N.Names.Free;
    N.Free;
  end;
end;

{ I within the range of the ordinal type T (a subrange such as TBorderStyle = bsNone..bsSingle, a
  TFontCharset = 0..255); Cardinal has no Longint range to check }
function InRange(T: PTypeInfo; I: Longint): Boolean;
var
  TD: PTypeData;
begin
  TD := GetTypeData(T);
  Result := ((T^.Kind = tkInteger) and (TD^.OrdType = otULong)) or ((I >= TD^.MinValue) and (I <= TD^.MaxValue));
end;

{ Value (IDE string; Utf8 for wide strings) set on Instance.Info; '' or the problem }
function SetValue(Root: TComponent; FE: IOTAFormEditor; Instance: TPersistent; Info: PPropInfo; const Value, Utf8: string;
  CheckOnly: Boolean; Raw: Boolean = False): string;
var
  T: PTypeInfo;
  I: Longint;
  I64: Int64;
  X: Extended;
  Code: Integer;
  V: string;
  Obj: TObject;
  C: TComponent;
  Cls: TClass;
  D: IDesigner;
  M: TMethod;
begin
  Result := '';
  T := Info^.PropType^;
  V := Trim(Value);
  if (Info^.SetProc = nil) and (T^.Kind <> tkClass) then
  begin
    Result := string(Info^.Name) + ' is read-only.';
    Exit;
  end;
  try
    case T^.Kind of
      tkInteger:
        begin
          if T = TypeInfo(TColor) then
          begin
            if not IdentToColor(V, I) then I := StrToInt(V);
          end
          else if T = TypeInfo(TCursor) then
          begin
            if not IdentToCursor(V, I) then I := StrToInt(V);
          end
          else if T = TypeInfo(TShortCut) then
          begin
            I := TextToShortCut(V);
            if (I = 0) and (V <> '') and (V <> '0') then I := StrToInt(V);
          end
          else I := StrToInt(V);
          if not InRange(T, I) then
            raise Exception.CreateFmt('%d is outside the range of %s (%d..%d)',
              [I, T^.Name, GetTypeData(T)^.MinValue, GetTypeData(T)^.MaxValue]);
          if not CheckOnly then SetOrdProp(Instance, Info, I);
        end;
      tkChar:
        begin
          if Length(Value) <> 1 then raise Exception.Create('one character expected');
          if not CheckOnly then SetOrdProp(Instance, Info, Ord(Value[1]));
        end;
      tkEnumeration:
        begin
          if (T = TypeInfo(Boolean)) or (GetTypeData(T)^.BaseType^ = TypeInfo(Boolean)) then
          begin
            if SameText(V, 'True') then I := 1
            else if SameText(V, 'False') then I := 0
            else raise Exception.Create('True or False expected');
          end
          else
          begin
            { GetEnumValue knows the names of the base type: a subrange takes fewer }
            I := GetEnumValue(T, V);
            if (I < 0) or not InRange(T, I) then raise Exception.CreateFmt('%s is not a value of %s', [V, T^.Name]);
          end;
          if not CheckOnly then SetOrdProp(Instance, Info, I);
        end;
      tkSet:
        if CheckOnly then StringToSet(Info, V) else SetSetProp(Instance, Info, V);
      tkFloat:
        begin
          Val(V, X, Code);
          if Code <> 0 then raise Exception.Create('a number expected (with a dot)');
          if not CheckOnly then SetFloatProp(Instance, Info, X);
        end;
      tkString, tkLString{$IFDEF UNICODE}, tkUString{$ENDIF}:
        if not CheckOnly then SetStrProp(Instance, Info, Value);
      tkWString:
        if not CheckOnly then SetWideStrProp(Instance, Info, Utf8ToWide(Utf8));
      tkVariant:
        if not CheckOnly then SetVariantProp(Instance, Info, Value);
      tkInt64:
        begin
          I64 := StrToInt64(V);
          if not CheckOnly then SetInt64Prop(Instance, Info, I64);
        end;
      tkClass:
        begin
          Obj := GetObjectProp(Instance, Info);
          Cls := GetTypeData(T)^.ClassType;
          if (Obj is TStrings) or Cls.InheritsFrom(TStrings) then
          begin
            if Obj = nil then raise Exception.Create('the list is not there');
            if CheckOnly then
            else if Raw then TStrings(Obj).Text := NormalizeNewLines(Value, #13#10)
            else TStrings(Obj).Text := StringReplace(NormalizeNewLines(Value, #13#10), '\n', #13#10, [rfReplaceAll]);
          end
          else if Cls.InheritsFrom(TComponent) then
          begin
            if Info^.SetProc = nil then raise Exception.Create('read-only');
            if (V = '') or SameText(V, 'nil') then C := nil
            else
            begin
              C := Root.FindComponent(V);
              if C = nil then raise Exception.CreateFmt('the form has no component %s', [V]);
              if not C.InheritsFrom(Cls) then raise Exception.CreateFmt('%s is not a %s', [V, Cls.ClassName]);
            end;
            if not CheckOnly then SetObjectProp(Instance, Info, C);
          end
          else
            raise Exception.CreateFmt('%s is an object: set its properties as %s.<property>', [Info^.Name, Info^.Name]);
        end;
      tkMethod:
        if V = '' then
        begin
          M.Code := nil;
          M.Data := nil;
          if not CheckOnly then SetMethodProp(Instance, Info, M);
        end
        else
        begin
          if not IsValidIdent(V) then raise Exception.CreateFmt('"%s" is not a method name', [V]);
          D := DesignerOf(FE);
          if D = nil then raise Exception.Create('the designer cannot make event handlers here');
          if D.MethodExists(V) and not HandlerFits(D, GetTypeData(T), V) then
            raise Exception.CreateFmt('the unit has a method %s whose parameters are not those of %s', [V, T^.Name]);
          if not CheckOnly then SetMethodProp(Instance, Info, D.CreateMethod(V, GetTypeData(T)));
        end;
    else
      raise Exception.Create('this kind of property cannot be set here');
    end;
  except
    on E: EConvertError do Result := Format('"%s" is not a valid value of %s: %s', [Value, Info^.Name, E.Message]);
    on E: Exception do Result := Format('%s: %s', [Info^.Name, E.Message]);
  end;
end;

{ the property's value now as SetValue takes it, to put it back: a list's whole text (Raw: its line breaks as they
  are, a '\n' in a line kept), a referenced component's name ('' for none), a handler's name ('' for none), else what
  ValueText shows; False for an object that is neither (its own properties are set one by one) }
function UndoValue(Instance: TPersistent; Info: PPropInfo; FE: IOTAFormEditor; out Value: string;
  out Raw: Boolean): Boolean;
var
  Obj: TObject;
begin
  Result := True;
  Value := '';
  Raw := False;
  if Info^.PropType^^.Kind <> tkClass then
  begin
    Value := ValueText(Instance, Info, FE);
    Exit;
  end;
  Obj := GetObjectProp(Instance, Info);
  if Obj = nil then Exit;
  if Obj is TComponent then Value := TComponent(Obj).Name
  else if Obj is TStrings then
  begin
    Value := TStrings(Obj).Text;
    Raw := True;
  end
  else Result := False;
end;

{ C and the components it holds as the form file writes them (an IDE string), C's own name first }
function ComponentText(Root, C: TComponent): string;
var
  Bin, Txt: TMemoryStream;
  W: TWriter;
begin
  Bin := TMemoryStream.Create;
  Txt := TMemoryStream.Create;
  try
    W := TWriter.Create(Bin, 4096);
    try
      W.Root := Root;
      W.WriteSignature;
      W.WriteComponent(C);
    finally
      W.Free;
    end;
    Bin.Position := 0;
    ObjectBinaryToText(Bin, Txt);
    { RAD Studio writes the text in UTF-8, Delphi 6 in the IDE's code page }
    Result := KitWidenBuf(Txt.Memory, Txt.Size);
    {$IFDEF UNICODE}
    Result := Utf8ToIde(Result);
    {$ENDIF}
  finally
    Txt.Free;
    Bin.Free;
  end;
end;

type
  TComponentAccess = class(TComponent);

  { collects a component and those the form file writes inside it: what TComponent.GetChildren gives, as TWriter
    asks for them - a container's controls, a menu's items, an action list's actions, a dataset's fields; with
    Shallow only the children themselves }
  TWrittenList = class
  private
    FRoot: TComponent;
    FList: TList;
    FShallow: Boolean;
    procedure Add(Child: TComponent);
  end;

procedure TWrittenList.Add(Child: TComponent);
begin
  FList.Add(Child);
  if not FShallow then TComponentAccess(Child).GetChildren(Add, FRoot);
end;

{ C and the components the form file writes inside it (Root's form), into L }
procedure WrittenComponents(Root, C: TComponent; L: TList);
var
  W: TWrittenList;
begin
  W := TWrittenList.Create;
  try
    W.FRoot := Root;
    W.FList := L;
    W.Add(C);
  finally
    W.Free;
  end;
end;

type
  { what a scan of published properties collects (ForEachProp's Data) }
  TPropScan = record
    D: IDesigner;
    Written: TList;
    Lines: TStrings;
  end;
  PPropScan = ^TPropScan;
  TPropProc = procedure(Comp: TComponent; Info: PPropInfo; Data: PPropScan);

{ the published properties of Kinds of Comp, Proc called with each }
procedure ForEachProp(Comp: TComponent; Kinds: TTypeKinds; Proc: TPropProc; Data: PPropScan);
var
  N, K: Integer;
  List: PPropList;
begin
  N := GetPropList(Comp.ClassInfo, Kinds, nil);
  if N = 0 then Exit;
  GetMem(List, N * SizeOf(Pointer));
  try
    GetPropList(Comp.ClassInfo, Kinds, List);
    for K := 0 to N - 1 do Proc(Comp, List^[K], Data);
  finally
    FreeMem(List);
  end;
end;

procedure AddHandler(Comp: TComponent; Info: PPropInfo; Data: PPropScan);
var
  M: TMethod;
begin
  M := GetMethodProp(Comp, Info);
  if (M.Code <> nil) or (M.Data <> nil) then
    Data^.Lines.Add(Comp.Name + '.' + string(Info^.Name) + '=' + Data^.D.GetMethodName(M));
end;

procedure AddReference(Comp: TComponent; Info: PPropInfo; Data: PPropScan);
var
  Obj: TObject;
begin
  if Info^.SetProc = nil then Exit;
  Obj := GetObjectProp(Comp, Info);
  if (Obj is TComponent) and (Data^.Written.IndexOf(Obj) >= 0) then
    Data^.Lines.Add(Comp.Name + '.' + string(Info^.Name) + '=' + TComponent(Obj).Name);
end;

{ the event handlers that are set of Written (WrittenComponents), as lines 'Component.Event=Handler' (IDE strings) }
procedure HandlersOf(Written: TList; D: IDesigner; L: TStrings);
var
  I: Integer;
  S: TPropScan;
begin
  if D = nil then Exit;
  S.D := D;
  S.Written := Written;
  S.Lines := L;
  for I := 0 to Written.Count - 1 do ForEachProp(TComponent(Written[I]), [tkMethod], AddHandler, @S);
end;

{ the properties of the form's other components - the form's own too - that refer to one of Written, as lines
  'Component.Property=Name' (IDE strings): a deleted component's references, nil once it is gone }
procedure ReferencesTo(Root: TComponent; Written: TList; L: TStrings);
var
  I: Integer;
  Comp: TComponent;
  S: TPropScan;
begin
  S.D := nil;
  S.Written := Written;
  S.Lines := L;
  for I := 0 to Root.ComponentCount do
  begin
    if I = Root.ComponentCount then Comp := Root else Comp := Root.Components[I];
    if Written.IndexOf(Comp) < 0 then ForEachProp(Comp, [tkClass], AddReference, @S);
  end;
end;

type
  { a reader of a component's form text into the designed form: the handlers it names are left unset (the
    designed form has no such methods), and set again afterwards through the designer }
  TRestoreReader = class(TReader)
  private
    procedure SkipMethod(Reader: TReader; const MethodName: string; var Address: Pointer; var Error: Boolean);
  end;

procedure TRestoreReader.SkipMethod(Reader: TReader; const MethodName: string; var Address: Pointer;
  var Error: Boolean);
begin
  Address := nil;
  Error := False;
end;

{ the component C lies in when that is not its owner: a control's parent, a menu item's menu or item, an action's
  action list, a field's dataset; nil when it has none }
function HolderOf(C: TComponent): TComponent;
begin
  if C.HasParent then Result := C.GetParentComponent else Result := nil;
end;

{ C's place among the children its holder writes into the form file; -1 when it has no holder }
function ChildIndex(C: TComponent; Root: TComponent): Integer;
var
  Holder: TComponent;
  W: TWrittenList;
begin
  Result := -1;
  Holder := HolderOf(C);
  if Holder = nil then Exit;
  W := TWrittenList.Create;
  try
    W.FRoot := Root;
    W.FList := TList.Create;
    W.FShallow := True;
    try
      TComponentAccess(Holder).GetChildren(W.Add, Root);
      Result := W.FList.IndexOf(C);
    finally
      W.FList.Free;
    end;
  finally
    W.Free;
  end;
end;

{ what a component of class Cls must lie in, as the form file holds it, when that is no control: '' for any other
  class. Compared by name where the class lives in a unit that differs between Delphi 6 and RAD Studio }
function HolderNeeded(Cls: TClass): string;
begin
  Result := '';
  if Cls.InheritsFrom(TMenuItem) then
  begin
    Result := 'a menu or a menu item';
    Exit;
  end;
  while Cls <> nil do
  begin
    if Cls.ClassName = 'TContainedAction' then Result := 'an action list'
    else if Cls.ClassName = 'TField' then Result := 'a dataset';
    if Result <> '' then Exit;
    Cls := Cls.ClassParent;
  end;
end;

{ the registered component class called Name (the form's class group active), or nil }
function ComponentClassOf(const Name: string): TComponentClass;
var
  P: TPersistentClass;
begin
  Result := nil;
  P := GetClass(Name);
  if (P <> nil) and P.InheritsFrom(TComponent) then Result := TComponentClass(P);
end;

{ a component of class Cls made in Holder, a component that is no control (a menu, an action list, a dataset), as
  the menu designer and the action list editor make theirs: owned by the form, which tells the designer, put into
  Holder as the form reader does it, then named (the designer declares its field). Nil with Problem when Holder
  does not take it }
function AddHeldComponent(FE: IOTAFormEditor; Root, Holder: TComponent; Cls: TComponentClass;
  const CompName: string; out Problem: string): TComponent;
var
  D: IDesigner;
begin
  Result := nil;
  Problem := '';
  D := DesignerOf(FE);
  if D = nil then
  begin
    Problem := 'The form has no designer.';
    Exit;
  end;
  Result := Cls.Create(Root);
  try
    TComponentAccess(Result).SetParentComponent(Holder);
    if HolderOf(Result) <> Holder then
    begin
      Problem := Format('%s (%s) does not take a %s.', [Holder.Name, Holder.ClassName, Cls.ClassName]);
      FreeAndNil(Result);
      Exit;
    end;
    if CompName <> '' then Result.Name := CompName else Result.Name := D.UniqueName(Cls.ClassName);
  except
    on E: Exception do
    begin
      Problem := E.Message;
      FreeAndNil(Result);
    end;
  end;
end;

{ the unit of class Cls and where it goes into the interface uses clause of the form's unit, open in the editor E:
  False when that clause lists it already, it is the form's own unit, or the unit is not open. The IDEs put it there
  only when the module is saved or they compile; compile_project compiles the editor's text before that }
function ClassUnitPlace(FE: IOTAFormEditor; Cls: TClass; out E: IOTASourceEditor; out UnitName, Text: string;
  out Pos: Integer): Boolean;
var
  Pas: string;
begin
  Result := False;
  E := nil;
  Pos := 0;
  Text := '';
  UnitName := string(GetTypeData(Cls.ClassInfo)^.UnitName);
  Pas := UnitFileOf(FE.FileName);
  if (UnitName = '') or SameText(UnitName, ChangeFileExt(ExtractFileName(Pas), '')) then Exit;
  E := FindSourceEditor(Pas);
  if E = nil then Exit;
  Result := UsesAddition(EditorText(E), UnitName, Pos, Text);
end;

procedure Modified(FE: IOTAFormEditor);
var
  D: IDesigner;
begin
  D := DesignerOf(FE);
  if D <> nil then D.Modified;
  FE.MarkModified;
end;

function Bounds(C: TComponent): string;
begin
  if C is TControl then
    Result := Format(' (Left %d, Top %d, Width %d, Height %d)', [TControl(C).Left, TControl(C).Top,
      TControl(C).Width, TControl(C).Height])
  else Result := '';
end;

function ParentName(C: TControl): string;
begin
  if C.Parent <> nil then Result := C.Parent.Name else Result := 'none';
end;

{ a short text the component shows, when it has one }
function Label_(C: TComponent): string;
var
  Info: PPropInfo;
begin
  Result := '';
  Info := GetPropInfo(C, 'Caption');
  if Info = nil then Info := GetPropInfo(C, 'Text');
  if (Info <> nil) and (Info^.PropType^.Kind in [tkString, tkLString{$IFDEF UNICODE}, tkUString{$ENDIF}]) then
    Result := ' ' + string(Info^.Name) + '=''' + Copy(GetStrProp(C, Info), 1, 60) + '''';
end;

{ ---------------------------------------------------------------- form_list_components }

function TListComponentsTool.Name: string;
begin
  Result := 'form_list_components';
end;

function TListComponentsTool.Description: string;
begin
  Result := 'Lists the components of a form as a tree: each control under its parent with its class, position, size ' +
    'and caption, then the non-visual components. The form is the one of the unit given (path), else the form of ' +
    'the current module. Call it before you change a form.';
end;

procedure TListComponentsTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'path', 'string', 'The form''s unit (or .dfm); default: the current module.', False);
end;

procedure TListComponentsTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  FE: IOTAFormEditor;
  Problem: string;
  Root: TComponent;
  B: TStringList;
  Listed: TList;
  I: Integer;
  C: TComponent;

  procedure AddControls(Parent: TWinControl; const Indent: string);
  var
    K: Integer;
    Ctl: TControl;
  begin
    for K := 0 to Parent.ControlCount - 1 do
    begin
      Ctl := Parent.Controls[K];
      if Ctl.Owner <> Root then Continue;
      B.Add(Indent + Ctl.Name + ': ' + Ctl.ClassName + Bounds(Ctl) + Label_(Ctl));
      Listed.Add(Ctl);
      if Ctl is TWinControl then AddControls(TWinControl(Ctl), Indent + '  ');
    end;
  end;

begin
  if not FormEditorFor(Input, FE, Problem) then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  Root := RootOf(FE);
  B := TStringList.Create;
  Listed := TList.Create;
  try
    B.Add(Format('%s: %s%s, in %s', [Root.Name, Root.ClassName, Bounds(Root), FE.FileName]));
    if Root is TWinControl then AddControls(TWinControl(Root), '  ');
    for I := 0 to Root.ComponentCount - 1 do
    begin
      C := Root.Components[I];
      if (C is TControl) and (Listed.IndexOf(C) < 0) then
        B.Add('  ' + C.Name + ': ' + C.ClassName + Bounds(C) + ' (parent ' + ParentName(TControl(C)) + ')');
    end;
    Listed.Clear;
    for I := 0 to Root.ComponentCount - 1 do
    begin
      C := Root.Components[I];
      if not (C is TControl) then Listed.Add(C);
    end;
    if Listed.Count > 0 then
    begin
      B.Add('Non-visual components:');
      for I := 0 to Listed.Count - 1 do
        B.Add('  ' + TComponent(Listed[I]).Name + ': ' + TComponent(Listed[I]).ClassName);
    end;
    Res.Ok(IdeToUtf8(B.Text), Format('%d components', [Root.ComponentCount]));
  finally
    Listed.Free;
    B.Free;
  end;
end;

{ ---------------------------------------------------------------- form_get_properties }

function TGetPropertiesTool.Name: string;
begin
  Result := 'form_get_properties';
end;

function TGetPropertiesTool.Description: string;
begin
  Result := 'Returns the published properties and events of a component on a form (or of the form itself when no ' +
    'component is given), with their types and values as the Object Inspector shows them (an event: its handler). With object, the properties of a ' +
    'nested object (e.g. "Font"). With filter, only the properties whose names start with it.';
end;

procedure TGetPropertiesTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'path', 'string', 'The form''s unit (or .dfm); default: the current module.', False);
  SchemaProp(Schema, 'component', 'string', 'The component''s name (default: the form).', False);
  SchemaProp(Schema, 'object', 'string', 'A nested object property, e.g. "Font" or "Constraints".', False);
  SchemaProp(Schema, 'filter', 'string', 'Only properties whose names start with this.', False);
end;

function TGetPropertiesTool.Summarize(Input: TJson): string;
begin
  Result := Input.Str('component');
  if Input.Str('object') <> '' then Result := Result + '.' + Input.Str('object');
end;

procedure TGetPropertiesTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  FE: IOTAFormEditor;
  Problem, Filter, Obj, Last: string;
  Root, C: TComponent;
  Target: TPersistent;
  List: PPropList;
  N, I: Integer;
  B: TStringList;
  Info: PPropInfo;
begin
  if not FormEditorFor(Input, FE, Problem) then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  Root := RootOf(FE);
  C := ComponentOf(Root, Utf8ToIde(Input.Str('component')));
  if C = nil then
  begin
    Res.Fail('The form has no component ' + Input.Str('component') + '.');
    Exit;
  end;
  Target := C;
  Obj := Utf8ToIde(Input.Str('object'));
  if Obj <> '' then
  begin
    if not WalkPath(C, Obj + '.x', Target, Last, Problem) then
    begin
      Res.Fail(IdeToUtf8(Problem));
      Exit;
    end;
  end;
  Filter := LowerCase(Utf8ToIde(Input.Str('filter')));
  B := TStringList.Create;
  try
    if Obj <> '' then B.Add(Format('%s.%s (%s):', [C.Name, Obj, Target.ClassName]))
    else B.Add(Format('%s (%s):', [C.Name, C.ClassName]));
    N := GetPropList(Target.ClassInfo, tkAny, nil);
    GetMem(List, N * SizeOf(PPropInfo));
    try
      GetPropList(Target.ClassInfo, tkAny, List);
      for I := 0 to N - 1 do
      begin
        Info := List^[I];
        if (Filter <> '') and (Copy(LowerCase(string(Info^.Name)), 1, Length(Filter)) <> Filter) then Continue;
        try
          B.Add(Format('  %s: %s = %s', [Info^.Name, Info^.PropType^^.Name, ValueText(Target, Info, FE)]));
        except
          on E: Exception do B.Add(Format('  %s: %s (cannot be read: %s)', [Info^.Name, Info^.PropType^^.Name, E.Message]));
        end;
      end;
    finally
      FreeMem(List);
    end;
    Res.Ok(IdeToUtf8(B.Text), Format('%d properties', [B.Count - 1]));
  finally
    B.Free;
  end;
end;

{ ---------------------------------------------------------------- form_screenshot }

function TFormPictureTool.Name: string;
begin
  Result := 'form_screenshot';
end;

function TFormPictureTool.Description: string;
begin
  Result := 'Returns a picture of a form as the designer shows it - its client area with its controls - for a model ' +
    'that sees pictures: to check a layout, alignment, sizes, captions that do not fit. Larger forms are made ' +
    'smaller (at most 1568 pixels on the long side). A data module has no picture.';
end;

procedure TFormPictureTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'path', 'string', 'The form''s unit (or .dfm); default: the current module.', False);
end;

procedure TFormPictureTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  FE: IOTAFormEditor;
  Root: TComponent;
  Problem: string;
  Image: TAiImage;
  Before: IOTAEditor;
  Shown: Boolean;
begin
  if not FormEditorFor(Input, FE, Problem) then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  Root := RootOf(FE);
  if not (Root is TWinControl) then
  begin
    Res.Fail(IdeToUtf8(Root.Name + ' is a ' + Root.ClassParent.ClassName + ': it has no picture; form_list_components ' +
      'lists its components.'));
    Exit;
  end;
  { the form as its designer shows it on screen, the editor shown before shown again: in a picture the VCL draws
    (PaintTo) a hidden form's native controls (buttons, check boxes) are missing, a combo box has no text - its edit is
    no VCL control - and an edit has the old 3D border instead of the theme's }
  Before := FE.Module.CurrentEditor;
  FE.Show;
  KitPause(300);
  Shown := ScreenControlImage(TWinControl(Root), Image, Problem);
  if (Before <> nil) and ((Before as IUnknown) <> (FE as IUnknown)) then Before.Show;
  if not Shown and not ControlImage(TWinControl(Root), Image, Problem) then
  begin
    Res.Fail('The picture could not be made: ' + IdeToUtf8(Problem));
    Exit;
  end;
  Res.Ok(IdeToUtf8(Format('The picture of %s (%s, %d x %d) follows.', [Root.Name, ExtractFileName(FE.FileName),
    Image.Width, Image.Height])), Format('picture %d x %d', [Image.Width, Image.Height]));
  PutImage(Res, Image, IdeToUtf8(Root.Name));
end;

{ ---------------------------------------------------------------- form_set_property }

function TSetPropertyTool.Name: string;
begin
  Result := 'form_set_property';
end;

function TSetPropertyTool.Description: string;
begin
  Result := 'Sets a published property of a component on a form (or of the form), as the Object Inspector does. ' +
    'Give the value as text: numbers, True/False, enumeration names (alClient), sets ([akLeft,akTop]), colours ' +
    '(clRed, $00FF8000), cursors (crHandPoint), shortcuts (Ctrl+S), a component''s name for a reference, the lines ' +
    'of a list separated by \n. Name nested properties with a dot (Font.Style). For an event (OnClick ...) give ' +
    'the handler''s name (Button1Click): the designer makes the method in the unit when it has none - then ' +
    'write its body with edit_file -, or assigns the unit''s method of that name; an empty value takes the ' +
    'handler away. The user is asked to approve it.';
end;

procedure TSetPropertyTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'path', 'string', 'The form''s unit (or .dfm); default: the current module.', False);
  SchemaProp(Schema, 'component', 'string', 'The component''s name (empty: the form).', False);
  SchemaProp(Schema, 'property', 'string', 'The property, e.g. "Caption" or "Font.Size".', True);
  SchemaProp(Schema, 'value', 'string', 'The new value as text.', True);
end;

function TSetPropertyTool.Summarize(Input: TJson): string;
begin
  Result := Input.Str('component');
  if Result <> '' then Result := Result + '.';
  Result := Result + Input.Str('property') + ' := ' + TruncateUtf8(Input.Str('value'), 60);
end;

{ the property of the input: the form editor, the object, the property; False with Problem }
function PropertyOf(Input: TJson; out FE: IOTAFormEditor; out Root, C: TComponent; out Target: TPersistent;
  out Info: PPropInfo; out Problem: string): Boolean;
begin
  Result := False;
  Info := nil;
  Root := nil;
  C := nil;
  Target := nil;
  if not FormEditorFor(Input, FE, Problem) then Exit;
  Root := RootOf(FE);
  C := ComponentOf(Root, Utf8ToIde(Input.Str('component')));
  if C = nil then
  begin
    Problem := 'The form has no component ' + Input.Str('component') + '.';
    Exit;
  end;
  Problem := FindProp(C, Utf8ToIde(Input.Str('property')), Target, Info);
  if Problem <> '' then
  begin
    Problem := IdeToUtf8(Problem);
    Exit;
  end;
  Result := True;
end;

function TSetPropertyTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
var
  FE: IOTAFormEditor;
  Root, C: TComponent;
  Target: TPersistent;
  Info: PPropInfo;
  Problem: string;
begin
  Result := False;
  if not PropertyOf(Input, FE, Root, C, Target, Info, Problem) then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  Problem := SetValue(Root, FE, Target, Info, Utf8ToIde(Input.Str('value')), Input.Str('value'), True);
  if Problem <> '' then
  begin
    Res.Fail(IdeToUtf8(Problem));
    Exit;
  end;
  Change.FileName := FE.FileName;
  Change.Title := Format('Set %s.%s on %s', [C.Name, Utf8ToIde(Input.Str('property')), ExtractFileName(FE.FileName)]);
  Change.Before := ValueText(Target, Info, FE);
  Change.After := Utf8ToIde(Input.Str('value'));
  Result := True;
end;

{ an event's handler may be a new method of the unit: the unit's text changes too }
procedure TSetPropertyTool.ChangedFiles(Input: TJson; Files: TStrings);
var
  FE: IOTAFormEditor;
  Root, C: TComponent;
  Target: TPersistent;
  Info: PPropInfo;
  Problem: string;
begin
  if PropertyOf(Input, FE, Root, C, Target, Info, Problem) and (Info^.PropType^^.Kind = tkMethod) then
    Files.Add(UnitFileOf(FE.FileName));
end;

procedure TSetPropertyTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  FE: IOTAFormEditor;
  Root, C: TComponent;
  Target: TPersistent;
  Info: PPropInfo;
  Problem, Old, Handler: string;
  HasUndo, IsNew, Raw: Boolean;
  D: IDesigner;
  U: TJson;
begin
  if not PropertyOf(Input, FE, Root, C, Target, Info, Problem) then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  { the change made where the developer sees it: the form's designer shown }
  FE.Show;
  HasUndo := UndoValue(Target, Info, FE, Old, Raw);
  Handler := Trim(Utf8ToIde(Input.Str('value')));
  D := DesignerOf(FE);
  IsNew := (Info^.PropType^^.Kind = tkMethod) and (Handler <> '') and (D <> nil) and not D.MethodExists(Handler);
  Problem := SetValue(Root, FE, Target, Info, Utf8ToIde(Input.Str('value')), Input.Str('value'), False,
    Input.Bool('raw', False));
  if Problem <> '' then
  begin
    Res.Fail(IdeToUtf8(Problem));
    Exit;
  end;
  Modified(FE);
  if HasUndo then
  begin
    U := TJson.NewObject;
    try
      U.PutStr('path', IdeToUtf8(FE.FileName));
      if C <> Root then U.PutStr('component', IdeToUtf8(C.Name));
      U.PutStr('property', Input.Str('property'));
      U.PutStr('value', IdeToUtf8(Old));
      { not in the schema: only the undoing call sets it }
      if Raw then U.PutBool('raw', True);
      Context.AddUndo(Name, U);
    finally
      U.Free;
    end;
  end;
  if IsNew then
    Res.Ok(IdeToUtf8(Format('%s.%s is now %s, a new method of %s: read the unit and write its body with edit_file.',
      [C.Name, Utf8ToIde(Input.Str('property')), Handler, ExtractFileName(UnitFileOf(FE.FileName))])), 'new handler')
  else
    Res.Ok(IdeToUtf8(Format('%s.%s is now %s.', [C.Name, Utf8ToIde(Input.Str('property')), ValueText(Target, Info, FE)])), 'set');
end;

{ ---------------------------------------------------------------- form_add_component }

function TAddComponentTool.Name: string;
begin
  Result := 'form_add_component';
end;

function TAddComponentTool.Description: string;
begin
  Result := 'Adds a component of a registered class (TButton, TLabel, TPanel, TTimer ...) to a form: inside a ' +
    'parent container (default: the form), at a position and size (default: the designer''s), with a name ' +
    '(default: the designer''s, e.g. Button2) and with initial properties as in form_set_property. A menu item ' +
    '(TMenuItem) goes into a menu or another menu item, an action (TAction) into an action list, a field into a ' +
    'dataset: name it as the parent; items and actions are appended in the order they are added. The way to put ' +
    'controls on a form: prefer it to creating them in code. The user is asked to approve it.';
end;

procedure TAddComponentTool.DefineInput(Schema: TJson);
var
  Props: TJson;
begin
  SchemaProp(Schema, 'path', 'string', 'The form''s unit (or .dfm); default: the current module.', False);
  SchemaProp(Schema, 'class_name', 'string', 'The component''s class, e.g. "TButton".', True);
  SchemaProp(Schema, 'parent', 'string', 'The container control to put it in (default: the form); for a menu ' +
    'item its menu or menu item, for an action its action list, for a field its dataset.', False);
  SchemaProp(Schema, 'name', 'string', 'The component''s name.', False);
  SchemaProp(Schema, 'left', 'integer', 'Left, in the parent''s client coordinates (default 8).', False);
  SchemaProp(Schema, 'top', 'integer', 'Top (default 8).', False);
  SchemaProp(Schema, 'width', 'integer', 'Width.', False);
  SchemaProp(Schema, 'height', 'integer', 'Height.', False);
  SchemaProp(Schema, 'properties', 'object', 'Properties to set: {"Caption": "OK", "Anchors": "[akRight,akBottom]"}.', False);
  Props := Schema.Obj('properties').Obj('properties');
  Props.PutObject('additionalProperties').PutStr('type', 'string');
end;

function TAddComponentTool.Summarize(Input: TJson): string;
begin
  Result := Input.Str('class_name');
  if Input.Str('name') <> '' then Result := Input.Str('name') + ': ' + Result;
end;

{ the unit changes when its uses clause gets the class's unit, or an event among the properties brings a new method }
procedure TAddComponentTool.ChangedFiles(Input: TJson; Files: TStrings);
var
  FE: IOTAFormEditor;
  E: IOTASourceEditor;
  Problem, UnitName, Text: string;
  Root, Parent: TComponent;
  Cls: TComponentClass;
  Props: TJson;
  I, Pos: Integer;
  Info: PPropInfo;
  Group: IUnknown;
begin
  if not FormComponentArg(Input, 'parent', FE, Root, Parent, Problem) then Exit;
  Group := UseClassGroupOf(Root);
  Cls := ComponentClassOf(Utf8ToIde(Input.Str('class_name')));
  if Cls = nil then Exit;
  if ClassUnitPlace(FE, Cls, E, UnitName, Text, Pos) then
  begin
    Files.Add(UnitFileOf(FE.FileName));
    Exit;
  end;
  Props := Input.Obj('properties');
  if Props = nil then Exit;
  for I := 0 to Props.Count - 1 do
  begin
    Info := GetPropInfo(Cls, Utf8ToIde(Props.Name(I)));
    if (Info <> nil) and (Info^.PropType^^.Kind = tkMethod) then
    begin
      Files.Add(UnitFileOf(FE.FileName));
      Exit;
    end;
  end;
end;

function TAddComponentTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
var
  FE: IOTAFormEditor;
  Problem, CompName: string;
  Root, Parent: TComponent;
  Props: TJson;
  Cls: TComponentClass;
  Group: IUnknown;
  Need: string;
begin
  Result := False;
  if not FormComponentArg(Input, 'parent', FE, Root, Parent, Problem) then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  Group := UseClassGroupOf(Root);
  Cls := ComponentClassOf(Utf8ToIde(Input.Str('class_name')));
  if Cls <> nil then Need := HolderNeeded(Cls) else Need := '';
  { the form or data module itself takes any component but those that lie in another one (a menu item, an action, a
    field); a named parent holds controls, or the components that lie in it (a menu its items, an action list its
    actions) }
  if (Parent = Root) and (Need <> '') then
  begin
    Res.Fail(Input.Str('class_name') + ' goes into ' + Need + ': name it as the parent.');
    Exit;
  end;
  if (Parent <> Root) and not (Parent is TWinControl) then
  begin
    if Cls = nil then
    begin
      Res.Fail(Input.Str('class_name') + ' is no registered component class: is its package installed?');
      Exit;
    end;
    if Cls.InheritsFrom(TControl) then
    begin
      Res.Fail(Input.Str('parent') + ' is no container of controls.');
      Exit;
    end;
  end;
  CompName := Utf8ToIde(Input.Str('name'));
  if (CompName <> '') and (Root.FindComponent(CompName) <> nil) then
  begin
    Res.Fail('The form has a component ' + Input.Str('name') + ' already.');
    Exit;
  end;
  if (CompName <> '') and not IsValidIdent(CompName) then
  begin
    Res.Fail(Input.Str('name') + ' is not a valid component name.');
    Exit;
  end;
  Change.IsAction := True;
  Change.FileName := FE.FileName;
  Change.Title := Format('Add a %s to %s', [Utf8ToIde(Input.Str('class_name')), ExtractFileName(FE.FileName)]);
  Change.After := Format('Class: %s'#13#10'Name: %s'#13#10'Parent: %s',
    [Utf8ToIde(Input.Str('class_name')), CompName, Parent.Name]);
  if Input.Has('left') or Input.Has('top') then
    Change.After := Change.After + Format(#13#10'Position: %d, %d', [Input.Int('left', 0), Input.Int('top', 0)]);
  if Input.Has('width') or Input.Has('height') then
    Change.After := Change.After + Format(#13#10'Size: %d x %d', [Input.Int('width', -1), Input.Int('height', -1)]);
  Props := Input.Obj('properties');
  if (Props <> nil) and (Props.Count > 0) then Change.After := Change.After + #13#10'Properties: ' + Utf8ToIde(Props.ToJson);
  Result := True;
end;

procedure TAddComponentTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  FE: IOTAFormEditor;
  Problem, CompName, Errors, V: string;
  Root, Parent, Made: TComponent;
  Container, C: IOTAComponent;
  N: INTAComponent;
  Props, Undo: TJson;
  I, UsesPos: Integer;
  Target: TPersistent;
  Info: PPropInfo;
  Group: IUnknown;
  Cls: TComponentClass;
  E: IOTASourceEditor;
  UnitName, UsesText, Added: string;
begin
  if not FormComponentArg(Input, 'parent', FE, Root, Parent, Problem) then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  FE.Show;
  Group := UseClassGroupOf(Root);
  Errors := '';
  CompName := Utf8ToIde(Input.Str('name'));
  if (Parent <> Root) and not (Parent is TWinControl) then
  begin
    { a menu item, an action, a field: made in its holder, named there }
    Cls := ComponentClassOf(Utf8ToIde(Input.Str('class_name')));
    if Cls = nil then
    begin
      Res.Fail(Input.Str('class_name') + ' is no registered component class: is its package installed?');
      Exit;
    end;
    Made := AddHeldComponent(FE, Root, Parent, Cls, CompName, Problem);
    if Made = nil then
    begin
      Res.Fail(IdeToUtf8(Problem));
      Exit;
    end;
    C := FE.FindComponent(Made.Name);
  end
  else
  begin
    if Parent = Root then Container := FE.GetRootComponent else Container := FE.FindComponent(Parent.Name);
    if Container = nil then
    begin
      Res.Fail('The container was not found.');
      Exit;
    end;
    C := FE.CreateComponent(Container, Utf8ToIde(Input.Str('class_name')), Input.Int('left', 8), Input.Int('top', 8),
      Input.Int('width', -1), Input.Int('height', -1));
    if (C = nil) or not Supports(C, INTAComponent, N) or (N.GetComponent = nil) then
    begin
      Res.Fail('The designer could not make a ' + Input.Str('class_name') + ': is the class registered (its package ' +
        'installed)?');
      Exit;
    end;
    Made := N.GetComponent;
    if CompName <> '' then
      try
        Made.Name := CompName;
      except
        on E: Exception do Errors := Errors + 'Name: ' + E.Message + #13#10;
      end;
  end;
  Props := Input.Obj('properties');
  if Props <> nil then
    for I := 0 to Props.Count - 1 do
    begin
      Problem := FindProp(Made, Utf8ToIde(Props.Name(I)), Target, Info);
      if Problem <> '' then
      begin
        Errors := Errors + Problem + #13#10;
        Continue;
      end;
      V := Props.Item(I).AsString;
      Problem := SetValue(Root, FE, Target, Info, Utf8ToIde(V), V, False);
      if Problem <> '' then Errors := Errors + Problem + #13#10;
    end;
  { its unit into the form unit's uses clause now, as the IDE would at a save or a compile: compile_project compiles
    the editor's text }
  if ClassUnitPlace(FE, Made.ClassType, E, UnitName, UsesText, UsesPos) then
  begin
    ReplaceText(E, UsesPos - 1, UsesPos - 1, UsesText);
    Added := Format('; %s added to the uses clause of %s', [UnitName, ExtractFileName(UnitFileOf(FE.FileName))]);
  end
  else Added := '';
  Modified(FE);
  if C <> nil then C.Select(False);
  Undo := TJson.NewObject;
  try
    Undo.PutStr('path', IdeToUtf8(FE.FileName));
    Undo.PutStr('component', IdeToUtf8(Made.Name));
    Context.AddUndo('form_delete_component', Undo);
  finally
    Undo.Free;
  end;
  if Errors = '' then
    Res.Ok(IdeToUtf8(Format('Added %s: %s to %s%s%s.', [Made.Name, Made.ClassName, Parent.Name, Bounds(Made), Added])),
      'added ' + IdeToUtf8(Made.Name))
  else
    Res.Ok(IdeToUtf8(Format('Added %s: %s to %s%s%s, but some properties were not set:'#13#10'%s',
      [Made.Name, Made.ClassName, Parent.Name, Bounds(Made), Added, Errors])), 'added ' + IdeToUtf8(Made.Name) + ' with problems');
end;

{ ---------------------------------------------------------------- form_delete_component }

function TDeleteComponentTool.Name: string;
begin
  Result := 'form_delete_component';
end;

function TDeleteComponentTool.Description: string;
begin
  Result := 'Deletes a component (with the controls inside it) from a form. The user is asked to approve it.';
end;

procedure TDeleteComponentTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'path', 'string', 'The form''s unit (or .dfm); default: the current module.', False);
  SchemaProp(Schema, 'component', 'string', 'The component''s name.', True);
end;

function TDeleteComponentTool.Summarize(Input: TJson): string;
begin
  Result := Input.Str('component');
end;

{ the form and the component of the input, one that can be deleted; False with Problem (UTF-8) }
function DeletePlan(Input: TJson; out FE: IOTAFormEditor; out C: TComponent; out Problem: string): Boolean;
var
  Root: TComponent;
begin
  Result := FormComponentArg(Input, 'component', FE, Root, C, Problem);
  if Result and (C = Root) then
  begin
    Problem := 'The form itself cannot be deleted: delete its unit with delete_file.';
    Result := False;
  end;
end;

function TDeleteComponentTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
var
  FE: IOTAFormEditor;
  Problem: string;
  C: TComponent;
begin
  Result := DeletePlan(Input, FE, C, Problem);
  if not Result then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  Change.IsAction := True;
  Change.FileName := FE.FileName;
  Change.Title := Format('Delete %s (%s) from %s', [C.Name, C.ClassName, ExtractFileName(FE.FileName)]);
  Change.Before := C.Name + ': ' + C.ClassName + Bounds(C);
end;

procedure TDeleteComponentTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  FE: IOTAFormEditor;
  Problem: string;
  Comp, Root, Holder: TComponent;
  C: IOTAComponent;
  Undo, A: TJson;
  Handlers, Refs: TStringList;
  Written: TList;
  I: Integer;
begin
  if not DeletePlan(Input, FE, Comp, Problem) then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  FE.Show;
  { what makes it again: its text, its parent, its handlers; a component that cannot be written has none }
  Root := RootOf(FE);
  Undo := TJson.NewObject;
  Handlers := TStringList.Create;
  Refs := TStringList.Create;
  Written := TList.Create;
  try
    try
      Undo.PutStr('path', IdeToUtf8(FE.FileName));
      { its holder: a control's parent, a menu item's menu or item, an action's list; what is no control keeps its
        place among its holder's children }
      Holder := HolderOf(Comp);
      if (Holder <> nil) and (Holder <> Root) then
      begin
        Undo.PutStr('parent', IdeToUtf8(Holder.Name));
        if not (Comp is TControl) then Undo.PutInt('index', ChildIndex(Comp, Root));
      end;
      Undo.PutStr('text', IdeToUtf8(ComponentText(Root, Comp)));
      WrittenComponents(Root, Comp, Written);
      HandlersOf(Written, DesignerOf(FE), Handlers);
      A := Undo.PutArray('handlers');
      for I := 0 to Handlers.Count - 1 do A.AddString(IdeToUtf8(Handlers[I]));
      ReferencesTo(Root, Written, Refs);
      if Refs.Count > 0 then
      begin
        A := Undo.PutArray('references');
        for I := 0 to Refs.Count - 1 do A.AddString(IdeToUtf8(Refs[I]));
      end;
    except
      FreeAndNil(Undo);
    end;
    C := FE.FindComponent(Comp.Name);
    if C = nil then
    begin
      Res.Fail('The designer has no component ' + Input.Str('component') + '.');
      Exit;
    end;
    if not C.Delete then
    begin
      Res.Fail('The designer did not delete ' + Input.Str('component') + '.');
      Exit;
    end;
    C := nil;
    Modified(FE);
    if Undo <> nil then Context.AddUndo('form_restore_component', Undo);
    Res.Ok('Deleted ' + Input.Str('component') + '.', 'deleted');
  finally
    Written.Free;
    Refs.Free;
    Handlers.Free;
    Undo.Free;
  end;
end;

{ ---------------------------------------------------------------- form_restore_component }

function TRestoreComponentTool.Name: string;
begin
  Result := 'form_restore_component';
end;

function TRestoreComponentTool.Description: string;
begin
  Result := 'Makes a deleted component again from its form text, inside its parent, with its handlers and the ' +
    'references of the other components to it.';
end;

procedure TRestoreComponentTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'path', 'string', 'The form''s unit or form file.', True);
  SchemaProp(Schema, 'parent', 'string', 'The container it was in (default: the form): a control, a menu or menu ' +
    'item, an action list, a dataset.', False);
  SchemaProp(Schema, 'index', 'integer', 'Its place among its parent''s children when it is no control (a menu ' +
    'item''s, an action''s).', False);
  SchemaProp(Schema, 'text', 'string', 'The component as the form file writes it.', True);
  SchemaArray(Schema, 'handlers', 'string', 'Its handlers and those of what it holds: "Component.Event=Handler".', False);
  SchemaArray(Schema, 'references', 'string', 'The other components'' properties that referred to it or what it ' +
    'holds: "Component.Property=Name".', False);
end;

procedure TRestoreComponentTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  FE: IOTAFormEditor;
  Problem, Text, S, CompName, Prop: string;
  Root, Parent, Made, Comp: TComponent;
  Txt, Bin: TMemoryStream;
  Raw: KitBytes;
  R: TRestoreReader;
  A: TJson;
  I, P, Q, N: Integer;
  Target: TPersistent;
  Info: PPropInfo;
  Errors: string;
  Group: IUnknown;
begin
  if not FormComponentArg(Input, 'parent', FE, Root, Parent, Problem) then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  FE.Show;
  Group := UseClassGroupOf(Root);
  Text := Utf8ToIde(Input.Str('text'));
  Txt := TMemoryStream.Create;
  Bin := TMemoryStream.Create;
  try
    { RAD Studio reads the text in UTF-8 (a byte order mark first), Delphi 6 in the IDE's code page }
    Raw := KitNarrow({$IFDEF UNICODE}#$00EF#$00BB#$00BF + IdeToUtf8(Text){$ELSE}Text{$ENDIF});
    Txt.Write(PAnsiChar(Raw)^, Length(Raw));
    Txt.Position := 0;
    ObjectTextToBinary(Txt, Bin);
    Bin.Position := 0;
    R := TRestoreReader.Create(Bin, 4096);
    try
      R.Root := Root;
      R.Owner := Root;
      R.Parent := Parent;
      R.OnFindMethod := R.SkipMethod;
      R.ReadSignature;
      R.BeginReferences;
      try
        Made := R.ReadComponent(nil);
        R.FixupReferences;
      finally
        R.EndReferences;
      end;
    finally
      R.Free;
    end;
  finally
    Bin.Free;
    Txt.Free;
  end;
  { the reader appends a menu item or an action to its holder: put back at its place there }
  if (Parent <> Root) and (Input.Int('index', -1) >= 0) and (HolderOf(Made) = Parent) then
    TComponentAccess(Parent).SetChildOrder(Made, Input.Int('index', -1));
  { the handlers through the designer, which knows the unit's methods; then the references to it }
  Errors := '';
  for N := 0 to 1 do
  begin
    if N = 0 then A := Input.Arr('handlers') else A := Input.Arr('references');
    if A = nil then Continue;
    for I := 0 to A.Count - 1 do
    begin
      S := Utf8ToIde(A.Item(I).AsString);
      P := Pos('.', S);
      Q := Pos('=', S);
      if (P = 0) or (Q < P) then Continue;
      CompName := Copy(S, 1, P - 1);
      Prop := Copy(S, P + 1, Q - P - 1);
      Comp := ComponentOf(Root, CompName);
      if Comp = nil then Continue;
      Problem := FindProp(Comp, Prop, Target, Info);
      if Problem = '' then Problem := SetValue(Root, FE, Target, Info, Copy(S, Q + 1, MaxInt), '', False);
      if Problem <> '' then Errors := Errors + Problem + #13#10;
    end;
  end;
  Modified(FE);
  if Errors = '' then Res.Ok(IdeToUtf8('Made ' + Made.Name + ' again.'), 'made again')
  else Res.Ok(IdeToUtf8('Made ' + Made.Name + ' again, but not all its handlers and references:'#13#10 + Errors),
    'made again');
end;

end.

