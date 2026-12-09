{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdTypeHierarchyFrame;

{ D6 Studio - the Type Hierarchy view (Search | Type Hierarchy, Ctrl+H): a class or interface and its family as a
  tree, in one of three modes - Class Hierarchy (its ancestors from the root down to it, its subtypes under it),
  Supertypes (it, under it its ancestor and the interfaces it names, and theirs) and Subtypes (it, under it the
  classes and interfaces derived from it - an interface's: also the classes that name it). The other side lists the
  chosen type's members, a method that overrides an ancestor's or is overridden by descendants marked so. A double
  click or Enter goes to the type or the member. The data is the Browser's model of the project group's units
  (OnGetFiles; TCodeInsight.Browse), the view's own: made again by Refresh. A frame inherited from the split view's
  (SdTypeHierarchyFrame.dfm: the trees, the tool bar - the dock places it -, the menu), made by the main form
  (CreatePanes), which gives it its icons and carries out its commands. }

interface

uses
  Windows, SysUtils, Classes, Controls, Forms, ComCtrls, ToolWin, Menus, ActnList,
  SdIcons, SdSplitViewFrame, SdCodeInsight, SdCodeExplorer, SdTypeHierarchy, SdBrowserFrame;

type
  TTypeHierarchyMode = (thmHierarchy, thmSupertypes, thmSubtypes);

  TSdTypeHierarchy = class(TSdSplitView)
    TypeTree: TTreeView;
    MemberTree: TTreeView;
    Bar: TToolBar;
    tbHierarchy: TToolButton;
    tbSupertypes: TToolButton;
    tbSubtypes: TToolButton;
    tbSep1: TToolButton;
    tbRefresh: TToolButton;
    MenuActions: TActionList;
    aThGoto: TAction;
    aThHierarchy: TAction;
    aThSupertypes: TAction;
    aThSubtypes: TAction;
    aThRefresh: TAction;
    aThDetails: TAction;
    TypePopup: TPopupMenu;
    pmTh1: TMenuItem;
    pmTh2: TMenuItem;
    pmTh3: TMenuItem;
    pmTh4: TMenuItem;
    pmTh5: TMenuItem;
    pmTh6: TMenuItem;
    pmTh7: TMenuItem;
    pmTh8: TMenuItem;
    procedure TypeTreeExpanding(Sender: TObject; Node: TTreeNode; var AllowExpansion: Boolean);
    procedure TypeTreeChange(Sender: TObject; Node: TTreeNode);
  private
    FCI: TCodeInsight;
    FModel: TCIBrowseModel;
    FRoot: TCIBrowseSym;
    FRootFile, FRootName: string;
    FMode: TTypeHierarchyMode;
    FFilling: Boolean;
    FOnGoto: TBrowseGotoEvent;
    FOnGetFiles: TBrowseFilesEvent;
    function NewModel: Boolean;
    function AddNode(Parent: TTreeNode; T: TCIBrowseSym; Opens: Boolean): TTreeNode;
    procedure Below(T: TCIBrowseSym; List: TList);
    procedure FillLevel(N: TTreeNode);
    procedure FillTree;
    procedure FillMembers;
    procedure SetMode(Value: TTypeHierarchyMode);
    function ChosenType: TCIBrowseSym;
    function Target(V: TWinControl): TCIBrowseSym;
  protected
    procedure DrawHeader(const R: TRect); override;
    procedure DetailsChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { the family of the class or interface at Pos of a file's text (named there, else the one whose declaration or
      method holds Pos); False: there is none - the view stays as it was }
    function ShowAt(const FileName, Source: string; Pos: Integer): Boolean;
    { the family of the type Name declared in FileName; False: the model has no such type }
    function ShowType(const FileName, Name: string): Boolean;
    { the model made again from the files as they are now, the same type shown }
    procedure Rebuild;
    procedure Clear;
    function HasRoot: Boolean;
    function CanGoto: Boolean;
    procedure GotoSelected;          { the chosen type, or the chosen member }
    procedure Choose; override;      { Enter, a double click: GotoSelected }
    function DebugText: string;      // test mode: mode|root|the tree's nodes|the members
    property CodeInsight: TCodeInsight read FCI write FCI;
    property Mode: TTypeHierarchyMode read FMode write SetMode;
    property OnGoto: TBrowseGotoEvent read FOnGoto write FOnGoto;
    property OnGetFiles: TBrowseFilesEvent read FOnGetFiles write FOnGetFiles;
  end;

{ a type's or member's caption in the views: 'TFoo - Unit1.pas (42)' }
function TypeCaption(T: TCIBrowseSym): string;
{ a method's relation to its family: ' (overrides TBase.Paint)', ' (overridden in 2)', both, or '' }
function OverrideNote(M: TCIBrowseSym): string;

implementation

uses
  SdUI;

{$R *.dfm}

function TypeCaption(T: TCIBrowseSym): string;
begin
  Result := MethodPath(T);
  if (T.UnitInfo <> nil) and (T.UnitInfo.FileName <> '') then
    Result := Result + ' - ' + ExtractFileName(T.UnitInfo.FileName) + ' (' + IntToStr(T.Line) + ')';
end;

function OverrideNote(M: TCIBrowseSym): string;
var
  O: TCIBrowseSym;
  L: TList;
begin
  Result := '';
  if not IsMethod(M) then Exit;
  O := OverriddenMethod(M);
  if O <> nil then Result := LowerCase(OverridesText) + MethodPath(O);
  L := TList.Create;
  try
    OverridingMethods(M, L);
    if L.Count > 0 then
    begin
      if Result <> '' then Result := Result + ', ';
      Result := Result + LowerCase(OverriddenText) + IntToStr(L.Count);
    end;
  finally
    L.Free;
  end;
  if Result <> '' then Result := ' (' + Result + ')';
end;

constructor TSdTypeHierarchy.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Split := 550;
  AddSide(TypeTree, True);
  AddSide(MemberTree, False);
  FLast := TypeTree;
end;

destructor TSdTypeHierarchy.Destroy;
begin
  FModel.Free;
  inherited Destroy;
end;

{ the line above the members: the chosen type }
procedure TSdTypeHierarchy.DrawHeader(const R: TRect);
var
  T: TCIBrowseSym;
begin
  T := ChosenType;
  if T <> nil then DrawHeaderLine(R, IconList, IconIndex(KindIcon(T.Kind)), TypeCaption(T));
end;

procedure TSdTypeHierarchy.DetailsChanged;
begin
  FillMembers;
end;

{ the model of the project group's files as they are now (OnGetFiles), the root found again in it by its file and
  name; False: it is gone }
function TSdTypeHierarchy.NewModel: Boolean;
var
  Files: TStringList;
  Old: TCursor;
begin
  Result := False;
  if FCI = nil then Exit;
  Old := Screen.Cursor;
  Screen.Cursor := crHourGlass;
  Files := TStringList.Create;
  try
    if Assigned(FOnGetFiles) then FOnGetFiles(Self, Files);
    { the root's own file even when no project has it }
    if (FRootFile <> '') and (Files.IndexOf(FRootFile) < 0) then Files.Add(FRootFile);
    Clear;
    FreeAndNil(FModel);
    FModel := FCI.Browse(Files, False);
    FRoot := FindModelType(FModel, FRootFile, FRootName);
    Result := FRoot <> nil;
  finally
    Files.Free;
    Screen.Cursor := Old;
  end;
end;

{ T's node under Parent; Opens: it can be opened (its level is looked for then) }
function TSdTypeHierarchy.AddNode(Parent: TTreeNode; T: TCIBrowseSym; Opens: Boolean): TTreeNode;
var
  L: TList;
begin
  Result := TypeTree.Items.AddChildObject(Parent, TypeCaption(T), T);
  SetTreeIcon(Result, KindIcon(T.Kind));
  if Opens then
  begin
    L := TList.Create;
    try
      Below(T, L);
      Result.HasChildren := L.Count > 0;
    finally
      L.Free;
    end;
  end;
end;

{ the types under T in the mode: its ancestor and the interfaces it names (Supertypes), else its subtypes }
procedure TSdTypeHierarchy.Below(T: TCIBrowseSym; List: TList);
var
  I: Integer;
begin
  List.Clear;
  if FMode = thmSupertypes then
  begin
    if T.Ancestor <> nil then List.Add(T.Ancestor);
    for I := 0 to T.Interfaces.Count - 1 do List.Add(T.Interfaces[I]);
  end
  else
    SubtypesOf(T, List);
end;

procedure TSdTypeHierarchy.FillLevel(N: TTreeNode);
var
  L: TList;
  I: Integer;
begin
  L := TList.Create;
  try
    Below(TCIBrowseSym(N.Data), L);
    TypeTree.Items.BeginUpdate;
    try
      for I := 0 to L.Count - 1 do AddNode(N, TCIBrowseSym(L[I]), True);
    finally
      TypeTree.Items.EndUpdate;
    end;
    if N.Count = 0 then N.HasChildren := False;
  finally
    L.Free;
  end;
end;

procedure TSdTypeHierarchy.TypeTreeExpanding(Sender: TObject; Node: TTreeNode; var AllowExpansion: Boolean);
begin
  if (Node.Count = 0) and Node.HasChildren then FillLevel(Node);
  AllowExpansion := Node.Count > 0;
end;

{ the tree of the mode: Class Hierarchy - the ancestors from the root down, a level each, the type under the last,
  its first level of subtypes open; else the type at the top, its first level open }
procedure TSdTypeHierarchy.FillTree;
var
  Chain: TList;
  T: TCIBrowseSym;
  N, Own: TTreeNode;
  I: Integer;
begin
  FFilling := True;
  Chain := TList.Create;
  try
    TypeTree.Items.BeginUpdate;
    try
      TypeTree.Items.Clear;
      if FRoot = nil then Exit;
      N := nil;
      if FMode = thmHierarchy then
      begin
        T := FRoot.Ancestor;
        while (T <> nil) and (Chain.IndexOf(T) < 0) do
        begin
          Chain.Insert(0, T);
          T := T.Ancestor;
        end;
        for I := 0 to Chain.Count - 1 do
        begin
          N := AddNode(N, TCIBrowseSym(Chain[I]), False);
          N.HasChildren := True;
        end;
      end;
      Own := AddNode(N, FRoot, True);
      if Own.HasChildren then FillLevel(Own);
      TypeTree.FullCollapse;
      N := Own.Parent;
      while N <> nil do
      begin
        N.Expanded := True;
        N := N.Parent;
      end;
      Own.Expanded := True;
      TypeTree.Selected := Own;
    finally
      TypeTree.Items.EndUpdate;
    end;
  finally
    Chain.Free;
    FFilling := False;
  end;
  if TypeTree.Selected <> nil then TypeTree.Selected.MakeVisible;
  FillMembers;
  InvalidateHeader;
end;

procedure TSdTypeHierarchy.TypeTreeChange(Sender: TObject; Node: TTreeNode);
begin
  if FFilling then Exit;
  FillMembers;
  InvalidateHeader;
end;

{ the chosen type's members: methods, properties, fields - a method with how it stands to its family }
procedure TSdTypeHierarchy.FillMembers;
var
  T, M: TCIBrowseSym;
  I: Integer;
  N: TTreeNode;
begin
  MemberTree.Items.BeginUpdate;
  try
    MemberTree.Items.Clear;
    T := ChosenType;
    if (T <> nil) and Details then
      for I := 0 to T.Members.Count - 1 do
      begin
        M := TCIBrowseSym(T.Members[I]);
        N := MemberTree.Items.AddChildObject(nil, M.Caption + OverrideNote(M), M);
        SetTreeIcon(N, KindIcon(M.Kind));
      end;
  finally
    MemberTree.Items.EndUpdate;
  end;
end;

function TSdTypeHierarchy.ShowAt(const FileName, Source: string; Pos: Integer): Boolean;
var
  Name, TypeFile: string;
begin
  Result := False;
  if FCI = nil then Exit;
  Name := TypeAt(FCI, FileName, Source, Pos, TypeFile);
  Result := (Name <> '') and ShowType(TypeFile, Name);
end;

function TSdTypeHierarchy.ShowType(const FileName, Name: string): Boolean;
var
  OldFile, OldName: string;
begin
  OldFile := FRootFile;
  OldName := FRootName;
  FRootFile := FileName;
  FRootName := Name;
  Result := NewModel;
  if not Result then
  begin
    { the view stays as it was }
    FRootFile := OldFile;
    FRootName := OldName;
    if FRootName <> '' then NewModel;
  end;
  FillTree;
  FLast := TypeTree;
end;

procedure TSdTypeHierarchy.Rebuild;
begin
  if FRootName = '' then Exit;
  NewModel;
  FillTree;
end;

procedure TSdTypeHierarchy.Clear;
begin
  FFilling := True;
  try
    MemberTree.Items.Clear;
    TypeTree.Items.Clear;
  finally
    FFilling := False;
  end;
  InvalidateHeader;
end;

procedure TSdTypeHierarchy.SetMode(Value: TTypeHierarchyMode);
begin
  if Value = FMode then Exit;
  FMode := Value;
  FillTree;
end;

function TSdTypeHierarchy.HasRoot: Boolean;
begin
  Result := FRoot <> nil;
end;

function TSdTypeHierarchy.ChosenType: TCIBrowseSym;
begin
  if TypeTree.Selected <> nil then Result := TCIBrowseSym(TypeTree.Selected.Data) else Result := nil;
end;

{ what a command of V acts on: the chosen member, else the chosen type }
function TSdTypeHierarchy.Target(V: TWinControl): TCIBrowseSym;
begin
  Result := nil;
  if (V = MemberTree) and (MemberTree.Selected <> nil) then Result := TCIBrowseSym(MemberTree.Selected.Data)
  else if V = TypeTree then Result := ChosenType;
  if (Result <> nil) and ((Result.UnitInfo = nil) or (Result.UnitInfo.FileName = '') or (Result.Line <= 0)) then
    Result := nil;
end;

function TSdTypeHierarchy.CanGoto: Boolean;
begin
  Result := Target(FLast) <> nil;
end;

procedure TSdTypeHierarchy.GotoSelected;
var
  S: TCIBrowseSym;
begin
  S := Target(FLast);
  if (S <> nil) and Assigned(FOnGoto) then FOnGoto(Self, S.UnitInfo.FileName, S.Line, S.Col);
end;

procedure TSdTypeHierarchy.Choose;
begin
  GotoSelected;
end;

function TSdTypeHierarchy.DebugText: string;
const
  ModeNames: array[TTypeHierarchyMode] of string = ('hierarchy', 'supertypes', 'subtypes');
begin
  Result := ModeNames[FMode] + '|';
  if FRoot <> nil then Result := Result + FRoot.Name;
  Result := Result + '|' + UITreeText(TypeTree, MaxInt) + '|' + UITreeText(MemberTree, MaxInt);
end;

end.