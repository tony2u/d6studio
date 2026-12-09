{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdOtaFormEditor;

{ D6 Studio - the form editor of the Open Tools API: IOTAFormEditor on the page's TFormDesigner
  (made when needed), its components through IOTAComponent - published properties by TypInfo. The
  module that makes it: SdOtaModules. }

interface

uses
  { ActiveX before TypInfo: both declare TTypeKind, the API means TypInfo's }
  ActiveX, Classes, TypInfo, ToolsAPI, DesignIntf, SdOtaCore, SdEditorPage, SdFormDesigner, SdDfmConvert, SdOtaModules;

type
  TSdOtaFormEditor = class(TInterfacedObject, IOTAEditor, IOTAFormEditor, INTAFormEditor, ISdOtaFile)
  private
    FModule: TSdOtaModule;
    FModuleRef: IOTAModule;
    function Designer: TFormDesigner;
    function Wrap(P: TPersistent): IOTAComponent;
  public
    constructor Create(AModule: TSdOtaModule);
    function OtaFileName: string;
    { IOTAEditor }
    function AddNotifier(const ANotifier: IOTANotifier): Integer;
    function GetFileName: string;
    function GetModified: Boolean;
    function GetModule: IOTAModule;
    function MarkModified: Boolean;
    procedure RemoveNotifier(Index: Integer);
    procedure Show;
    { IOTAFormEditor }
    function GetRootComponent: IOTAComponent;
    function FindComponent(const Name: string): IOTAComponent;
    function GetComponentFromHandle(ComponentHandle: TOTAHandle): IOTAComponent;
    function GetSelCount: Integer;
    function GetSelComponent(Index: Integer): IOTAComponent;
    function GetCreateParent: IOTAComponent;
    function CreateComponent(const Container: IOTAComponent; const TypeName: string;
      X, Y, W, H: Integer): IOTAComponent;
    procedure GetFormResource(const Stream: IStream);
    { INTAFormEditor }
    function GetFormDesigner: IDesigner;
    procedure NtaGetFormResource(Stream: TStream);
    procedure INTAFormEditor.GetFormResource = NtaGetFormResource;
  end;

  TSdOtaComponent = class(TInterfacedObject, IOTAComponent, INTAComponent)
  private
    FInstance: TPersistent;
    FDesigner: TFormDesigner;
    FProps: PPropList;                  // the properties Props lists (made once: nil not yet) ...
    FPropCount: Integer;                // ... and how many
    function HostOnly(const PropName: string): Boolean;
    function ModuleOfRoot: TComponent;
    function Target(P: PPropInfo): TObject;
    function Props: Integer;
    procedure FreeProps;
    function PropNamed(const Name: string): PPropInfo;
    function PropByIndex(Index: Integer): PPropInfo;
    function ReadProp(P: PPropInfo; var Value): Boolean;
    function WriteProp(P: PPropInfo; const Value): Boolean;
    function Wrap(P: TPersistent): IOTAComponent;
  public
    constructor Create(AInstance: TPersistent; ADesigner: TFormDesigner);
    destructor Destroy; override;
    function GetComponentType: string;
    function GetComponentHandle: TOTAHandle;
    function GetParent: IOTAComponent;
    function IsTControl: Boolean;
    function GetPropCount: Integer;
    function GetPropName(Index: Integer): string;
    function GetPropType(Index: Integer): TTypeKind;
    function GetPropTypeByName(const Name: string): TTypeKind;
    function GetPropValue(Index: Integer; var Value): Boolean;
    function GetPropValueByName(const Name: string; var Value): Boolean;
    function SetProp(Index: Integer; const Value): Boolean;
    function SetPropByName(const Name: string; const Value): Boolean;
    function GetChildren(Param: Pointer; Proc: TOTAGetChildCallback): Boolean;
    function GetControlCount: Integer;
    function GetControl(Index: Integer): IOTAComponent;
    function GetComponentCount: Integer;
    function GetComponent(Index: Integer): IOTAComponent;
    function Select(AddToSelection: Boolean): Boolean;
    function Focus(AddToSelection: Boolean): Boolean;
    function Delete: Boolean;
    { INTAComponent }
    function GetPersistent: TPersistent;
    function NtaGetComponent: TComponent;
    function INTAComponent.GetComponent = NtaGetComponent;
  end;

implementation

uses
  SysUtils, Controls, SdDesignHost;

{ ---------------------------------------------------------------- TSdOtaFormEditor }

constructor TSdOtaFormEditor.Create(AModule: TSdOtaModule);
begin
  inherited Create;
  FModule := AModule;
  FModuleRef := AModule;
end;

function TSdOtaFormEditor.Designer: TFormDesigner;
var
  P: TEditorPage;
begin
  Result := nil;
  P := FModule.Page;
  if (P <> nil) and P.HasForm and P.EnsureDesigner then Result := P.Designer;
end;

function TSdOtaFormEditor.Wrap(P: TPersistent): IOTAComponent;
begin
  if P = nil then Result := nil else Result := TSdOtaComponent.Create(P, Designer);
end;

function TSdOtaFormEditor.OtaFileName: string;
begin
  Result := FModule.FormFileName;
end;

function TSdOtaFormEditor.AddNotifier(const ANotifier: IOTANotifier): Integer;
begin
  Result := FModule.FormNotifiers.Add(ANotifier);
  OtaModules.NeedDesignNotes;
end;

function TSdOtaFormEditor.GetFileName: string;
begin
  Result := FModule.FormFileName;
end;

function TSdOtaFormEditor.GetModified: Boolean;
var
  P: TEditorPage;
begin
  P := FModule.Page;
  Result := (P <> nil) and (P.FormModified or ((P.Designer <> nil) and P.Designer.IsModified));
end;

function TSdOtaFormEditor.GetModule: IOTAModule;
begin
  Result := FModuleRef;
end;

function TSdOtaFormEditor.MarkModified: Boolean;
var
  D: TFormDesigner;
begin
  D := Designer;
  Result := D <> nil;
  if Result then D.Modified;
end;

procedure TSdOtaFormEditor.RemoveNotifier(Index: Integer);
begin
  FModule.FormNotifiers.Remove(Index);
end;

procedure TSdOtaFormEditor.Show;
var
  P: TEditorPage;
begin
  P := FModule.Page;
  if P = nil then Exit;
  OtaHost.ShowPage(P);
  P.ShowDesign(True);
end;

function TSdOtaFormEditor.GetRootComponent: IOTAComponent;
var
  D: TFormDesigner;
begin
  D := Designer;
  if D = nil then Result := nil else Result := Wrap(D.Root);
end;

function TSdOtaFormEditor.FindComponent(const Name: string): IOTAComponent;
var
  D: TFormDesigner;
begin
  Result := nil;
  D := Designer;
  if (D = nil) or (D.Root = nil) then Exit;
  if SameText(D.Root.Name, Name) then Result := Wrap(D.Root)
  else Result := Wrap(D.Root.FindComponent(Name));
end;

function TSdOtaFormEditor.GetComponentFromHandle(ComponentHandle: TOTAHandle): IOTAComponent;
var
  D: TFormDesigner;
  I: Integer;
begin
  Result := nil;
  D := Designer;
  if (D = nil) or (D.Root = nil) or (ComponentHandle = nil) then Exit;
  if ComponentHandle = Pointer(D.Root) then
  begin
    Result := Wrap(D.Root);
    Exit;
  end;
  for I := 0 to D.Root.ComponentCount - 1 do
    if Pointer(D.Root.Components[I]) = ComponentHandle then
    begin
      Result := Wrap(D.Root.Components[I]);
      Exit;
    end;
end;

function TSdOtaFormEditor.GetSelCount: Integer;
var
  D: TFormDesigner;
begin
  D := Designer;
  if D = nil then Result := 0 else Result := D.SelectionCount;
end;

function TSdOtaFormEditor.GetSelComponent(Index: Integer): IOTAComponent;
var
  D: TFormDesigner;
begin
  D := Designer;
  if (D = nil) or (Index < 0) or (Index >= D.SelectionCount) then Result := nil
  else Result := Wrap(D.Selections[Index]);
end;

function TSdOtaFormEditor.GetCreateParent: IOTAComponent;
var
  D: TFormDesigner;
  I: Integer;
  P: TPersistent;
begin
  Result := nil;
  D := Designer;
  if D = nil then Exit;
  for I := 0 to D.SelectionCount - 1 do
  begin
    P := D.Selections[I];
    if (P is TWinControl) and (csAcceptsControls in TWinControl(P).ControlStyle) then
    begin
      Result := Wrap(P);
      Exit;
    end;
  end;
  Result := Wrap(D.Root);
end;

function TSdOtaFormEditor.CreateComponent(const Container: IOTAComponent; const TypeName: string;
  X, Y, W, H: Integer): IOTAComponent;
var
  D: TFormDesigner;
  Cls: TComponentClass;
  Parent: TComponent;
  N: INTAComponent;
  P: TPersistentClass;
begin
  Result := nil;
  D := Designer;
  if D = nil then Exit;
  Cls := nil;
  if DesignHost <> nil then Cls := DesignHost.FindComponentClass(TypeName);
  if Cls = nil then
  begin
    P := GetClass(TypeName);
    if (P <> nil) and P.InheritsFrom(TComponent) then Cls := TComponentClass(P);
  end;
  if Cls = nil then Exit;
  Parent := nil;
  if Supports(Container, INTAComponent, N) then Parent := N.GetComponent;
  if Parent = nil then Parent := D.Root;
  Result := Wrap(D.AddComponent(Cls, Parent, X, Y, W, H));
end;

{ the form as Delphi 6's form editor gives it (GetFormResource): in its file's format - its text for
  a text form file (measured in Delphi 6's IDE), else the binary form file (the resource header
  before the TPF0 stream) }
function FormResource(Page: TEditorPage): string;
begin
  Result := '';
  if (Page = nil) or not Page.HasForm then Exit;
  Result := Page.CurrentDfm;
  if Result = '' then Exit;
  if Page.DfmText then
  begin
    if DfmIsBinary(Result) then Result := DfmBinaryToText(Result);
  end
  else if not DfmIsBinary(Result) then
    Result := DfmTextToBinary(Result);
end;

procedure TSdOtaFormEditor.GetFormResource(const Stream: IStream);
var
  S: string;
  Written: Longint;
begin
  S := FormResource(FModule.Page);
  if (Stream <> nil) and (S <> '') then Stream.Write(PChar(S), Length(S), @Written);
end;

function TSdOtaFormEditor.GetFormDesigner: IDesigner;
var
  D: TFormDesigner;
begin
  D := Designer;
  if D = nil then Result := nil else Result := D;
end;

procedure TSdOtaFormEditor.NtaGetFormResource(Stream: TStream);
var
  S: string;
begin
  S := FormResource(FModule.Page);
  if (Stream <> nil) and (S <> '') then Stream.WriteBuffer(S[1], Length(S));
end;

{ ---------------------------------------------------------------- TSdOtaComponent }

constructor TSdOtaComponent.Create(AInstance: TPersistent; ADesigner: TFormDesigner);
begin
  inherited Create;
  FInstance := AInstance;
  FDesigner := ADesigner;
end;

destructor TSdOtaComponent.Destroy;
begin
  FreeProps;
  inherited;
end;

function TSdOtaComponent.Wrap(P: TPersistent): IOTAComponent;
begin
  if P = nil then Result := nil else Result := TSdOtaComponent.Create(P, FDesigner);
end;

{ The root of a data module or a frame is designed on a form (the designer's host): of its
  properties only those of a TDataModule / TFrame are the root's, as the Object Inspector shows. }
function TSdOtaComponent.HostOnly(const PropName: string): Boolean;
begin
  Result := (FDesigner <> nil) and (FInstance = FDesigner.Root) and (FDesigner.HostKind <> hkForm) and
    not FDesigner.RootPropVisible(PropName);
end;

{ the root of a custom module (RegisterCustomModule: TService ...): its designer's instance of the
  module's class, which holds the root's own properties (nil: none) }
function TSdOtaComponent.ModuleOfRoot: TComponent;
begin
  Result := nil;
  if (FDesigner <> nil) and (FInstance = FDesigner.Root) then Result := FDesigner.Module;
end;

{ the object a property is read from and written to: a custom module's own properties are its
  module instance's, the rest the instance's (the properties the host form represents - Name,
  Tag, OldCreateOrder, OnCreate, OnDestroy - keep their host's information) }
function TSdOtaComponent.Target(P: PPropInfo): TObject;
var
  Module: TComponent;
begin
  Result := FInstance;
  Module := ModuleOfRoot;
  if (P <> nil) and (Module <> nil) and (GetPropInfo(FInstance, P^.Name) <> P) then Result := Module;
end;

{ The properties as Delphi 6 lists them: the class's published ones in its order. A custom module's
  root lists its module class's, those the host form represents taken from the host. Made once for
  the component (FProps): an expert's loop over the properties by index asks for each one. }
function TSdOtaComponent.Props: Integer;
var
  I, N: Integer;
  Module: TComponent;
  HP: PPropInfo;
begin
  if FProps <> nil then
  begin
    Result := FPropCount;
    Exit;
  end;
  Result := 0;
  if (FInstance = nil) or (FInstance.ClassInfo = nil) then Exit;
  Module := ModuleOfRoot;
  if Module <> nil then
  begin
    N := GetTypeData(Module.ClassInfo)^.PropCount;
    if N = 0 then Exit;
    GetMem(FProps, N * SizeOf(Pointer));
    GetPropInfos(Module.ClassInfo, FProps);
    for I := 0 to N - 1 do
    begin
      HP := GetPropInfo(FInstance, FProps^[I]^.Name);
      if (HP <> nil) and not HostOnly(HP^.Name) then FProps^[I] := HP;
    end;
    Result := N;
  end
  else
  begin
    N := GetTypeData(FInstance.ClassInfo)^.PropCount;
    if N = 0 then Exit;
    GetMem(FProps, N * SizeOf(Pointer));
    GetPropInfos(FInstance.ClassInfo, FProps);
    for I := 0 to N - 1 do
      if not HostOnly(FProps^[I]^.Name) then
      begin
        FProps^[Result] := FProps^[I];
        Inc(Result);
      end;
  end;
  FPropCount := Result;
end;

procedure TSdOtaComponent.FreeProps;
begin
  if FProps <> nil then FreeMem(FProps);
  FProps := nil;
  FPropCount := 0;
end;

function TSdOtaComponent.PropNamed(const Name: string): PPropInfo;
var
  Module: TComponent;
begin
  Result := GetPropInfo(FInstance, Name);
  if (Result <> nil) and HostOnly(Name) then Result := nil;
  Module := ModuleOfRoot;
  if (Result = nil) and (Module <> nil) then Result := GetPropInfo(Module, Name);
end;

function TSdOtaComponent.PropByIndex(Index: Integer): PPropInfo;
begin
  if (Index >= 0) and (Index < Props) then Result := FProps^[Index] else Result := nil;
end;

function TSdOtaComponent.GetComponentType: string;
begin
  Result := FInstance.ClassName;
end;

function TSdOtaComponent.GetComponentHandle: TOTAHandle;
begin
  Result := Pointer(FInstance);
end;

function TSdOtaComponent.GetParent: IOTAComponent;
var
  Root: TComponent;
begin
  Result := nil;
  if FDesigner = nil then Exit;
  Root := FDesigner.Root;
  if (FInstance = Root) or (FInstance = FDesigner.Form) then Exit;
  if (FInstance is TControl) and (TControl(FInstance).Parent <> nil) then
  begin
    if TControl(FInstance).Parent = FDesigner.Form then Result := Wrap(Root)
    else Result := Wrap(TControl(FInstance).Parent);
  end
  else if FInstance is TComponent then
    Result := Wrap(TComponent(FInstance).Owner);
end;

{ a data module's root is no control, though its designer's host is one }
function TSdOtaComponent.IsTControl: Boolean;
begin
  Result := (FInstance is TControl) and not ((FDesigner <> nil) and (FInstance = FDesigner.Root) and
    (FDesigner.HostKind = hkDataModule));
end;

function TSdOtaComponent.GetPropCount: Integer;
begin
  Result := Props;
end;

function TSdOtaComponent.GetPropName(Index: Integer): string;
var
  P: PPropInfo;
begin
  P := PropByIndex(Index);
  if P = nil then Result := '' else Result := P^.Name;
end;

function TSdOtaComponent.GetPropType(Index: Integer): TTypeKind;
var
  P: PPropInfo;
begin
  P := PropByIndex(Index);
  if P = nil then Result := tkUnknown else Result := P^.PropType^^.Kind;
end;

function TSdOtaComponent.GetPropTypeByName(const Name: string): TTypeKind;
var
  P: PPropInfo;
begin
  P := PropNamed(Name);
  if P = nil then Result := tkUnknown else Result := P^.PropType^^.Kind;
end;

{ a property's value into the caller's variable of the property's type - a short string's into a
  string (AnsiString), as Delphi 6 gives it (measured) }
function TSdOtaComponent.ReadProp(P: PPropInfo; var Value): Boolean;
var
  Obj: TObject;
  O: TObject;
begin
  Result := P <> nil;
  if not Result then Exit;
  Obj := Target(P);
  try
    case P^.PropType^^.Kind of
      tkInteger, tkChar, tkWChar, tkEnumeration, tkSet:
        case GetTypeData(P^.PropType^)^.OrdType of
          otSByte, otUByte: Byte(Value) := GetOrdProp(Obj, P);
          otSWord, otUWord: Word(Value) := GetOrdProp(Obj, P);
        else
          Integer(Value) := GetOrdProp(Obj, P);
        end;
      tkFloat:
        case GetTypeData(P^.PropType^)^.FloatType of
          ftSingle: Single(Value) := GetFloatProp(Obj, P);
          ftDouble: Double(Value) := GetFloatProp(Obj, P);
          ftComp: Comp(Value) := GetFloatProp(Obj, P);
          ftCurr: Currency(Value) := GetFloatProp(Obj, P);
        else
          Extended(Value) := GetFloatProp(Obj, P);
        end;
      TypInfo.tkString, tkLString: string(Value) := GetStrProp(Obj, P);
      tkWString: WideString(Value) := GetWideStrProp(Obj, P);
      tkVariant: Variant(Value) := GetVariantProp(Obj, P);
      tkInt64: Int64(Value) := GetInt64Prop(Obj, P);
      tkMethod: TMethod(Value) := GetMethodProp(Obj, P);
      tkInterface: IInterface(Value) := GetInterfaceProp(Obj, P);
      tkClass:
        begin
          O := GetObjectProp(Obj, P);
          if O is TPersistent then IOTAComponent(Value) := Wrap(TPersistent(O))
          else Pointer(Value) := nil;
        end;
    else
      Result := False;
    end;
  except
    Result := False;
  end;
end;

function TSdOtaComponent.WriteProp(P: PPropInfo; const Value): Boolean;
var
  Obj: TObject;
  N: INTAComponent;
begin
  Result := (P <> nil) and (P^.SetProc <> nil);
  if not Result then Exit;
  Obj := Target(P);
  try
    case P^.PropType^^.Kind of
      tkInteger, tkChar, tkWChar, tkEnumeration, tkSet:
        case GetTypeData(P^.PropType^)^.OrdType of
          otSByte, otUByte: SetOrdProp(Obj, P, Byte(Value));
          otSWord, otUWord: SetOrdProp(Obj, P, Word(Value));
        else
          SetOrdProp(Obj, P, Integer(Value));
        end;
      tkFloat:
        case GetTypeData(P^.PropType^)^.FloatType of
          ftSingle: SetFloatProp(Obj, P, Single(Value));
          ftDouble: SetFloatProp(Obj, P, Double(Value));
          ftComp: SetFloatProp(Obj, P, Comp(Value));
          ftCurr: SetFloatProp(Obj, P, Currency(Value));
        else
          SetFloatProp(Obj, P, Extended(Value));
        end;
      { a short string's from a string (AnsiString), as Delphi 6 takes it (measured); SetStrProp
        keeps its first n characters }
      TypInfo.tkString, tkLString: SetStrProp(Obj, P, string(Value));
      tkWString: SetWideStrProp(Obj, P, WideString(Value));
      tkVariant: SetVariantProp(Obj, P, Variant(Value));
      tkInt64: SetInt64Prop(Obj, P, Int64(Value));
      tkMethod: SetMethodProp(Obj, P, TMethod(Value));
      tkInterface: SetInterfaceProp(Obj, P, IInterface(Value));
      tkClass:
        if Supports(IOTAComponent(Value), INTAComponent, N) then SetObjectProp(Obj, P, N.GetPersistent)
        else SetObjectProp(Obj, P, nil);
    else
      Result := False;
    end;
  except
    Result := False;
  end;
  if Result and (FDesigner <> nil) then FDesigner.Modified;
end;

function TSdOtaComponent.GetPropValue(Index: Integer; var Value): Boolean;
begin
  Result := ReadProp(PropByIndex(Index), Value);
end;

function TSdOtaComponent.GetPropValueByName(const Name: string; var Value): Boolean;
begin
  Result := ReadProp(PropNamed(Name), Value);
end;

function TSdOtaComponent.SetProp(Index: Integer; const Value): Boolean;
begin
  Result := WriteProp(PropByIndex(Index), Value);
end;

function TSdOtaComponent.SetPropByName(const Name: string; const Value): Boolean;
begin
  Result := WriteProp(PropNamed(Name), Value);
end;

{ as TComponent.GetChildren: the root's components (of the root), a container's controls }
function TSdOtaComponent.GetChildren(Param: Pointer; Proc: TOTAGetChildCallback): Boolean;
var
  I: Integer;
  Go: Boolean;
  C: TPersistent;
begin
  Result := True;
  if not Assigned(Proc) then Exit;
  Go := True;
  if (FDesigner <> nil) and (FInstance = FDesigner.Root) then
  begin
    for I := 0 to FDesigner.Root.ComponentCount - 1 do
    begin
      C := FDesigner.Root.Components[I];
      if (C is TControl) and (TControl(C).Parent <> FDesigner.Form) and (TControl(C).Parent <> nil) then Continue;
      Proc(Param, Wrap(C), Go);
      if not Go then Break;
    end;
  end
  else if FInstance is TWinControl then
    for I := 0 to TWinControl(FInstance).ControlCount - 1 do
    begin
      Proc(Param, Wrap(TWinControl(FInstance).Controls[I]), Go);
      if not Go then Break;
    end;
end;

function TSdOtaComponent.GetControlCount: Integer;
begin
  if (FDesigner <> nil) and (FInstance = FDesigner.Root) and (FDesigner.Form <> nil) then
    Result := FDesigner.Form.ControlCount
  else if FInstance is TWinControl then Result := TWinControl(FInstance).ControlCount
  else Result := 0;
end;

function TSdOtaComponent.GetControl(Index: Integer): IOTAComponent;
var
  W: TWinControl;
begin
  Result := nil;
  if (FDesigner <> nil) and (FInstance = FDesigner.Root) and (FDesigner.Form <> nil) then W := FDesigner.Form
  else if FInstance is TWinControl then W := TWinControl(FInstance)
  else Exit;
  if (Index >= 0) and (Index < W.ControlCount) then Result := Wrap(W.Controls[Index]);
end;

function TSdOtaComponent.GetComponentCount: Integer;
begin
  if FInstance is TComponent then Result := TComponent(FInstance).ComponentCount else Result := 0;
end;

function TSdOtaComponent.GetComponent(Index: Integer): IOTAComponent;
begin
  if (FInstance is TComponent) and (Index >= 0) and (Index < TComponent(FInstance).ComponentCount) then
    Result := Wrap(TComponent(FInstance).Components[Index])
  else
    Result := nil;
end;

function TSdOtaComponent.Select(AddToSelection: Boolean): Boolean;
begin
  Result := FDesigner <> nil;
  if Result then FDesigner.Select(FInstance, AddToSelection);
end;

function TSdOtaComponent.Focus(AddToSelection: Boolean): Boolean;
var
  I: Integer;
  P: TEditorPage;
begin
  Result := Select(AddToSelection);
  if not Result or (OtaHost = nil) then Exit;
  for I := 0 to OtaHost.PageCount - 1 do
  begin
    P := OtaHost.Pages(I);
    if P.Designer = FDesigner then
    begin
      OtaHost.ShowPage(P);
      P.ShowDesign(True);
      Exit;
    end;
  end;
end;

{ the designer may refuse (a component of the ancestor form): then it is still there and the
  result is False }
function TSdOtaComponent.Delete: Boolean;
var
  Name: string;
begin
  Result := (FDesigner <> nil) and (FInstance <> FDesigner.Root);
  if not Result then Exit;
  if FInstance is TComponent then Name := TComponent(FInstance).Name else Name := '';
  FDesigner.Select(FInstance, False);
  FDesigner.DeleteSelected;
  Result := (Name = '') or (FDesigner.Root.FindComponent(Name) = nil);
  if Result then
  begin
    FInstance := nil;
    FreeProps;                       // the properties of the component that went
  end;
end;

function TSdOtaComponent.GetPersistent: TPersistent;
begin
  Result := FInstance;
end;

function TSdOtaComponent.NtaGetComponent: TComponent;
begin
  if FInstance is TComponent then Result := TComponent(FInstance) else Result := nil;
end;

end.
