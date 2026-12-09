{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDataExplorer;

{ D6 Studio - the Data Explorer view (View | Project Windows | Data Explorer): database connections as a tree. At
  its top the saved connections (New Connection, Edit, Delete; [Data Connection <n>] of the settings), under them
  the active project's node with the connection components of its forms (TADOConnection, TSQLConnection,
  TIBDatabase, TDatabase), read from the forms as the IDE has them - opened through a copy of the component, so
  the designed one never changes. A connection opens when it is expanded or connected (SdDataDrivers): its Tables
  and Procedures, a table's fields with their types, each level read when it is first opened. What reaches beyond the view the IDE
  does (TDataExplorerHost). A view made once (TSdView), docked by the IDE: its tool bar goes to its panel of the
  dock, the dock's commands to the end of its menu; its status line tells what the node chosen is. A connection, a
  table, a procedure or a field dragged onto the designed form drops its components there (SdDataDrop, through the
  host). }

interface

uses
  Windows, Messages, SysUtils, Classes, Controls, Forms, ComCtrls, ToolWin, Menus, ActnList, StdCtrls, IniFiles,
  SdBaseView, SdDock, SdDataDrivers, SdDataDrop;

type
  { what the view asks of the IDE }
  TDataExplorerHost = class
  public
    { the active project's file ('': none) }
    function ProjectFile: string; virtual; abstract;
    { the active project's units that have a form }
    procedure GetFormUnits(Units: TStrings); virtual; abstract;
    { a unit's form as the IDE has it - the designer's when it is open -, and its file; False: none }
    function FormText(const UnitFile: string; out Text, FormFile: string): Boolean; virtual; abstract;
    { a drag from the view is over ScreenPt: True when the designed form there takes a drop }
    function CanDropData(const ScreenPt: TPoint): Boolean; virtual; abstract;
    { ... dropped there: True when its components went onto the form }
    function DropData(const Drop: TSdDataDrop; const ScreenPt: TPoint): Boolean; virtual; abstract;
  end;

  { New SQL File (Table '') and Select Rows of a table, on a connection }
  TDxSqlEvent = procedure(Sender: TObject; const Connection, Table: string) of object;
  { a saved connection renamed (NewName) or deleted (NewName ''): what the IDE keeps by its name follows }
  TDxRenameEvent = procedure(Sender: TObject; const OldName, NewName: string) of object;

  TDataExplorerView = class(TSdView)
    Bar: TToolBar;
    tbNew: TToolButton;
    tbEdit: TToolButton;
    tbDelete: TToolButton;
    tbSep1: TToolButton;
    tbConnect: TToolButton;
    tbDisconnect: TToolButton;
    tbSep2: TToolButton;
    tbRefresh: TToolButton;
    Tree: TTreeView;
    Actions: TActionList;
    aDxNew: TAction;
    aDxEdit: TAction;
    aDxDelete: TAction;
    aDxConnect: TAction;
    aDxDisconnect: TAction;
    aDxRefresh: TAction;
    aDxCopyName: TAction;
    aDxCollapseAll: TAction;
    aDxNewSqlFile: TAction;
    aDxSelectRows: TAction;
    DxPopup: TPopupMenu;
    pmConnect: TMenuItem;
    pmDisconnect: TMenuItem;
    pmSep1: TMenuItem;
    pmNew: TMenuItem;
    pmEdit: TMenuItem;
    pmDelete: TMenuItem;
    pmSep2: TMenuItem;
    pmCopyName: TMenuItem;
    pmSep3: TMenuItem;
    pmNewSqlFile: TMenuItem;
    pmSelectRows: TMenuItem;
    pmSep4: TMenuItem;
    pmCollapseAll: TMenuItem;
    pmRefresh: TMenuItem;
    procedure Command(Sender: TObject);
    procedure TreeChange(Sender: TObject; Node: TTreeNode);
    procedure TreeExpanding(Sender: TObject; Node: TTreeNode; var AllowExpansion: Boolean);
    procedure TreeKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure TreeDblClick(Sender: TObject);
  private
    FHost: TDataExplorerHost;
    FPanel: TSdDockPanel;
    FDefs: TList;                    // the saved connections, in their order (TSdConnectionDef)
    FProjectDefs: TList;             // the project's forms' connections
    FProjectFile: string;            // the project they were read for
    FProjectStale: Boolean;          // the project or its forms changed: read again when shown
    FOnSql: TDxSqlEvent;
    FQuietFailed: TStringList;       // the connections a quiet open (completion's) could not open: not tried again so
    FDrop: TSdDataDrop;              // a drag's drop, done after the tree's press (FDropping) ...
    FDropConn: string;               // ... its connection's name (FDrop.Def found again by it: the tree may change)
    FOnRename: TDxRenameEvent;
    FDropAt: TPoint;
    FDropping: Boolean;
    { what node N drops on a form; False: nothing (a folder, the project's node) }
    function DropOf(N: TTreeNode; var Drop: TSdDataDrop): Boolean;
    { the tree's drag of N (TVN_BEGINDRAG): followed until the button goes up, Esc or another window takes the mouse }
    procedure StartDrag(N: TTreeNode);
    { the drop of the drag that ended, posted to the tree after its press }
    procedure FinishDrop;
    function NewNode(Parent: TTreeNode; Item: TObject; const Text: string): TTreeNode;
    function AddConnection(Parent: TTreeNode; Def: TSdConnectionDef): TTreeNode;
    procedure SetConnectionLook(N: TTreeNode);
    procedure ReadProject;
    function ProjectNode: TTreeNode;
    { the connection node N is in (nil: none) }
    function ConnectionOf(N: TTreeNode): TTreeNode;
    { N's children made: a connection opened, its folders; a folder's names read; a table's fields. False when it
      could not, after a message (Quiet: none) }
    function LoadNode(N: TTreeNode; Quiet: Boolean = False): Boolean;
    { a folder's names, as its children }
    procedure FillFolder(N: TTreeNode);
    { a connection's node back to closed: its children gone, its session closed (Disconnect) or kept }
    procedure Unload(N: TTreeNode; CloseSession: Boolean);
    procedure NewConnection;
    procedure EditConnection(N: TTreeNode);
    procedure DeleteConnection(N: TTreeNode);
    procedure Connect(N: TTreeNode);
    procedure RefreshNode(N: TTreeNode);
    procedure CopyName(N: TTreeNode);
    { the saved connections' names but Skip's }
    procedure TakenNames(Skip: TSdConnectionDef; Names: TStrings);
    { the connection opened: a quiet open may try it again }
    procedure QuietOpened(const Name: string);
    { a saved connection renamed or deleted (NewName ''): the quiet opens' list follows, then the IDE (OnRename) }
    procedure Renamed(const OldName, NewName: string);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure UpdateCommands; override;
    procedure Load(Ini: TCustomIniFile);
    procedure Save(Ini: TCustomIniFile);
    { the active project, or a form of it, changed: its connections are read again when the view shows }
    procedure ProjectChanged;
    { the view is shown: what changed while it was hidden }
    procedure Shown;
    { the test mode's state: the project read, its connections, the saved ones }
    function DebugText: string;
    { the connections' names: the saved ones, then the project's }
    procedure ConnectionNames(Names: TStrings);
    { the connection of that name opened - as Connect opens it, in the tree -; nil when there is none or it cannot be
      opened (Quiet: no message then) }
    function SessionFor(const Name: string; Quiet: Boolean): TSdDataSession;
    { the test mode: a drag of the node chosen starts, as the tree's own does, once the command has returned }
    procedure TestDrag;
    property Host: TDataExplorerHost read FHost write FHost;
    { the dock's panel of the view: its status line tells what the node chosen is }
    property Panel: TSdDockPanel read FPanel write FPanel;
    { New SQL File and Select Rows: what the IDE opens }
    property OnSql: TDxSqlEvent read FOnSql write FOnSql;
    { a saved connection renamed or deleted }
    property OnRename: TDxRenameEvent read FOnRename write FOnRename;
  end;

{ the connection components of a form's text (FormFile: the form's file; Prefix before each name, the form's own),
  each as a definition: its object's text with the properties of its kind's FormProps alone - no Connected, no
  events, no references to other components - added to List }
procedure FormConnections(const Text, FormFile, Prefix: string; List: TList);

implementation

uses
  CommCtrl, DB, SdUI, SdIcons, SdFormDesigner, SdDfmText, SdConnectionDlg;

{$R *.dfm}

const
  FolderTitles: array[0..1] of string = ('Tables', 'Procedures');

type
  TDxKind = (dxConnection, dxProject, dxFolder, dxTable, dxProcedure, dxField);

  { a node's object (TTreeNode.Data, freed by UIDeleteNodes) }
  TDxItem = class
  public
    Kind: TDxKind;
    Def: TSdConnectionDef;           // a connection: its definition (FDefs' or FProjectDefs')
    Session: TSdDataSession;         // ... opened (its own)
    Folder: Integer;                 // a folder: 0 tables, 1 procedures
    Name: string;                    // a table, procedure or field
    FieldType: TFieldType;           // a field's type
    Loaded: Boolean;                 // its children made
    destructor Destroy; override;
  end;

destructor TDxItem.Destroy;
begin
  Session.Free;
  inherited;
end;

function ItemOf(N: TTreeNode): TDxItem;
begin
  if N <> nil then Result := TDxItem(N.Data) else Result := nil;
end;

const
  WM_DXDROP = WM_APP + 71;           // to the tree: the drag's drop, after the tree's press
  WM_DXTESTDRAG = WM_APP + 72;       // ... the test mode's drag of the node chosen

type
  { the tree's drag - Windows' own (TVN_BEGINDRAG), not the VCL's - and its drop after the press }
  TDxTreeHook = class(TUIWindowHook)
  protected
    procedure Hook(var Message: TMessage); override;
  end;

procedure TDxTreeHook.Hook(var Message: TMessage);
var
  Code: Integer;
  N: TTreeNode;
begin
  if Message.Msg = WM_DXDROP then
  begin
    TDataExplorerView(FControl.Owner).FinishDrop;
    Exit;
  end;
  if Message.Msg = WM_DXTESTDRAG then
  begin
    if TTreeView(FControl).Selected <> nil then TDataExplorerView(FControl.Owner).StartDrag(TTreeView(FControl).Selected);
    Exit;
  end;
  if Message.Msg = CN_NOTIFY then
  begin
    Code := TWMNotify(Message).NMHdr^.code;
    if (Code = TVN_BEGINDRAGA) or (Code = TVN_BEGINDRAGW) then
    begin
      N := TTreeView(FControl).Items.GetNode(PNMTreeView(Message.LParam)^.itemNew.hItem);
      if N <> nil then TDataExplorerView(FControl.Owner).StartDrag(N);
      Message.Result := 0;
      Exit;
    end;
  end;
  FOldProc(Message);
end;

procedure FreeDefs(List: TList);
var
  I: Integer;
begin
  for I := 0 to List.Count - 1 do TObject(List[I]).Free;
  List.Clear;
end;

procedure FormConnections(const Text, FormFile, Prefix: string; List: TList);
var
  Lines, Names, Texts: TStringList;
  I, K, J, Indent: Integer;
  S, EndLine, ObjName, ObjClass, Block, Header, Rest, Props, Prop: string;
  Kind: TSdDataKind;
  Def: TSdConnectionDef;
begin
  Lines := TStringList.Create;
  Names := TStringList.Create;
  Texts := TStringList.Create;
  try
    Lines.Text := Text;
    for I := 0 to Lines.Count - 1 do
    begin
      S := Lines[I];
      if not DfmObjectHeader(S, ObjName, ObjClass) or not DataKindOfClass(ObjClass, Kind) then Continue;
      { the object's lines to its "end", its indentation taken off: its properties as a root's }
      Indent := Length(S) - Length(TrimLeft(S));
      EndLine := StringOfChar(' ', Indent) + 'end';
      Block := '';
      K := I;
      repeat
        Block := Block + Copy(Lines[K], Indent + 1, MaxInt) + #13#10;
        Inc(K);
      until (K >= Lines.Count) or (Lines[K - 1] = EndLine);
      Names.Clear;
      Texts.Clear;
      SplitDfmRoot(Block, Header, Names, Texts, Rest);
      Props := ',' + LowerCase(DataKinds[Kind].FormProps) + ',';
      Block := 'object ' + ObjName + ': ' + ObjClass + #13#10;
      for J := 0 to Names.Count - 1 do
      begin
        { Params.Strings: Params }
        Prop := Names[J];
        if Pos('.', Prop) > 0 then Prop := Copy(Prop, 1, Pos('.', Prop) - 1);
        if Pos(',' + LowerCase(Prop) + ',', Props) > 0 then Block := Block + Texts[J] + #13#10;
      end;
      Block := Block + 'end'#13#10;
      Def := TSdConnectionDef.Create;
      Def.Name := Prefix + ObjName;
      Def.Kind := Kind;
      Def.FormFile := FormFile;
      Def.ObjectText := Block;
      List.Add(Def);
    end;
  finally
    Texts.Free;
    Names.Free;
    Lines.Free;
  end;
end;

{ ---------------------------------------------------------------- TDataExplorerView }

constructor TDataExplorerView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Tree.Images := IconList;
  TDxTreeHook.Create(Tree, True);
  UITreeOwnDrag(Tree);
  FDefs := TList.Create;
  FProjectDefs := TList.Create;
  FQuietFailed := TStringList.Create;
  FProjectStale := True;
end;

destructor TDataExplorerView.Destroy;
begin
  Tree.OnChange := nil;
  UIDeleteNodes(Tree, nil, False);
  FreeDefs(FDefs);
  FreeDefs(FProjectDefs);
  FDefs.Free;
  FProjectDefs.Free;
  FQuietFailed.Free;
  inherited;
end;

procedure TDataExplorerView.Load(Ini: TCustomIniFile);
var
  I: Integer;
begin
  UIDeleteNodes(Tree, nil, False);
  FreeDefs(FDefs);
  LoadConnections(Ini, FDefs);
  Tree.Items.BeginUpdate;
  try
    for I := 0 to FDefs.Count - 1 do AddConnection(nil, TSdConnectionDef(FDefs[I]));
  finally
    Tree.Items.EndUpdate;
  end;
  FProjectStale := True;
end;

procedure TDataExplorerView.Save(Ini: TCustomIniFile);
begin
  SaveConnections(Ini, FDefs);
end;

function TDataExplorerView.NewNode(Parent: TTreeNode; Item: TObject; const Text: string): TTreeNode;
begin
  Result := Tree.Items.AddChildObject(Parent, Text, Item);
end;

function TDataExplorerView.AddConnection(Parent: TTreeNode; Def: TSdConnectionDef): TTreeNode;
var
  It: TDxItem;
  Before: TTreeNode;
begin
  It := TDxItem.Create;
  It.Kind := dxConnection;
  It.Def := Def;
  { a saved connection goes before the project's node }
  Before := ProjectNode;
  if (Parent = nil) and (Before <> nil) then Result := Tree.Items.InsertObject(Before, Def.Name, It)
  else Result := NewNode(Parent, It, Def.Name);
  SetConnectionLook(Result);
end;

{ a connection's icon: open or not }
procedure TDataExplorerView.SetConnectionLook(N: TTreeNode);
var
  It: TDxItem;
begin
  It := ItemOf(N);
  N.Text := It.Def.Name;
  if (It.Session <> nil) and It.Session.Active then SetTreeIcon(N, iiDbConnected) else SetTreeIcon(N, iiDatabase);
end;

function TDataExplorerView.ProjectNode: TTreeNode;
begin
  Result := Tree.Items.GetFirstNode;
  while (Result <> nil) and (ItemOf(Result).Kind <> dxProject) do Result := Result.GetNextSibling;
end;

{ the same connections as before (Defs against FProjectDefs): their names, forms and texts }
function SameDefs(A, B: TList): Boolean;
var
  I: Integer;
  X, Y: TSdConnectionDef;
begin
  Result := A.Count = B.Count;
  for I := 0 to A.Count - 1 do
  begin
    if not Result then Exit;
    X := TSdConnectionDef(A[I]);
    Y := TSdConnectionDef(B[I]);
    Result := (X.Name = Y.Name) and SameText(X.FormFile, Y.FormFile) and (X.ObjectText = Y.ObjectText);
  end;
end;

{ the active project's forms read: its node made again when their connections changed - else it stays, the
  connections open in it too (the project's tree changes for many reasons: a unit added, a project activated) }
procedure TDataExplorerView.ReadProject;
var
  Units: TStringList;
  Defs: TList;
  I: Integer;
  Text, FormFile, Root, Cls, Project: string;
  N: TTreeNode;
  It: TDxItem;
begin
  FProjectStale := False;
  if FHost = nil then Project := '' else Project := FHost.ProjectFile;
  Defs := TList.Create;
  try
    if Project <> '' then
    begin
      Units := TStringList.Create;
      try
        FHost.GetFormUnits(Units);
        for I := 0 to Units.Count - 1 do
          if FHost.FormText(Units[I], Text, FormFile) then
          begin
            if not DfmObjectHeader(Text, Root, Cls) then Root := ChangeFileExt(ExtractFileName(FormFile), '');
            FormConnections(Text, FormFile, Root + '.', Defs);
          end;
      finally
        Units.Free;
      end;
    end;
    if SameText(Project, FProjectFile) and SameDefs(Defs, FProjectDefs) then
    begin
      FreeDefs(Defs);
      Exit;
    end;
    Tree.Items.BeginUpdate;
    try
      N := ProjectNode;
      if N <> nil then UIDeleteNodes(Tree, N, False);
      FreeDefs(FProjectDefs);
      FProjectDefs.Assign(Defs);
      FProjectFile := Project;
      if FProjectDefs.Count > 0 then
      begin
        It := TDxItem.Create;
        It.Kind := dxProject;
        N := NewNode(nil, It, ExtractFileName(FProjectFile));
        SetTreeIcon(N, iiProject);
        for I := 0 to FProjectDefs.Count - 1 do AddConnection(N, TSdConnectionDef(FProjectDefs[I]));
        N.Expand(False);
      end;
    finally
      Tree.Items.EndUpdate;
    end;
  finally
    Defs.Free;
  end;
end;

procedure TDataExplorerView.ProjectChanged;
begin
  FProjectStale := True;
  if Showing then Shown;
end;

procedure TDataExplorerView.Shown;
begin
  if FProjectStale then ReadProject;
  TreeChange(Tree, Tree.Selected);
end;

function TDataExplorerView.DebugText: string;
begin
  Result := Format('project=%s stale=%d projectconns=%d saved=%d', [ExtractFileName(FProjectFile), Ord(FProjectStale),
    FProjectDefs.Count, FDefs.Count]);
end;

procedure TDataExplorerView.ConnectionNames(Names: TStrings);
var
  I: Integer;
begin
  for I := 0 to FDefs.Count - 1 do Names.Add(TSdConnectionDef(FDefs[I]).Name);
  if FProjectStale then ReadProject;
  for I := 0 to FProjectDefs.Count - 1 do Names.Add(TSdConnectionDef(FProjectDefs[I]).Name);
end;

function TDataExplorerView.SessionFor(const Name: string; Quiet: Boolean): TSdDataSession;
var
  N: TTreeNode;
  It: TDxItem;
begin
  Result := nil;
  if FProjectStale then ReadProject;
  N := Tree.Items.GetFirstNode;
  while N <> nil do
  begin
    It := ItemOf(N);
    if (It.Kind = dxConnection) and (It.Def.Name = Name) then
    begin
      { a quiet open (completion while typing) that failed waits for the user's own: no wait at every key }
      if Quiet and not It.Loaded and (FQuietFailed.IndexOf(Name) >= 0) then Exit;
      { open in the tree but no longer connected (the server closed it): opened again }
      if It.Loaded and ((It.Session = nil) or not It.Session.Active) then Unload(N, True);
      if LoadNode(N, Quiet) and (It.Session <> nil) and It.Session.Active then Result := It.Session;
      if Result <> nil then QuietOpened(Name)
      else if Quiet and (FQuietFailed.IndexOf(Name) < 0) then FQuietFailed.Add(Name);
      Exit;
    end;
    N := N.GetNext;
  end;
end;
function TDataExplorerView.ConnectionOf(N: TTreeNode): TTreeNode;
begin
  Result := N;
  while (Result <> nil) and (ItemOf(Result).Kind <> dxConnection) do Result := Result.Parent;
end;

function TDataExplorerView.LoadNode(N: TTreeNode; Quiet: Boolean): Boolean;
var
  It, C: TDxItem;
  I: Integer;
  Fields: TSdFieldInfos;
  Child: TTreeNode;
  Error: string;
begin
  Result := True;
  It := ItemOf(N);
  if (It = nil) or It.Loaded or (It.Kind = dxProject) then Exit;
  Screen.Cursor := crHourGlass;
  Tree.Items.BeginUpdate;
  try
    try
      case It.Kind of
        dxConnection:
          begin
            if It.Session = nil then It.Session := TSdDataSession.Create(It.Def);
            It.Session.Open;
            SetConnectionLook(N);
            for I := 0 to High(FolderTitles) do
            begin
              C := TDxItem.Create;
              C.Kind := dxFolder;
              C.Folder := I;
              Child := NewNode(N, C, FolderTitles[I]);
              Child.HasChildren := True;
              SetTreeIcon(Child, iiFolder);
            end;
          end;
        dxFolder: FillFolder(N);
        dxTable:
          begin
            ItemOf(ConnectionOf(N)).Session.Fields(It.Name, Fields);
            for I := 0 to High(Fields) do
            begin
              C := TDxItem.Create;
              C.Kind := dxField;
              C.Name := Fields[I].Name;
              C.FieldType := Fields[I].DataType;
              SetTreeIcon(NewNode(N, C, Fields[I].Name + ': ' + FieldText(Fields[I])), iiField);
            end;
          end;
      end;
      It.Loaded := True;
    except
      on E: Exception do
      begin
        Result := False;
        Error := E.Message;
        if It.Kind = dxConnection then
        begin
          FreeAndNil(It.Session);
          SetConnectionLook(N);
          Error := Format('%s cannot be opened:'#13#10#13#10'%s', [It.Def.Name, Error]);
        end;
      end;
    end;
  finally
    Tree.Items.EndUpdate;
    Screen.Cursor := crDefault;
  end;
  { the message after the tree is drawn again }
  if not Result and not Quiet then Ask(Error, MB_OK or MB_ICONWARNING);
  { a folder or a table that could not be read keeps its button: opening it again tries again }
  N.HasChildren := (N.Count > 0) or (not Result and (It.Kind in [dxFolder, dxTable]));
  if N = Tree.Selected then TreeChange(Tree, N);
end;

{ a folder's names read from the database, sorted, as its children; its caption counts them }
procedure TDataExplorerView.FillFolder(N: TTreeNode);
var
  It, C: TDxItem;
  Names: TStringList;
  I: Integer;
  Child: TTreeNode;
begin
  It := ItemOf(N);
  Names := TStringList.Create;
  Tree.Items.BeginUpdate;
  try
    if It.Folder = 0 then Names.Assign(ItemOf(ConnectionOf(N)).Session.Tables)
    else ItemOf(ConnectionOf(N)).Session.ProcedureNames(Names);
    Names.Sort;
    for I := 0 to Names.Count - 1 do
    begin
      C := TDxItem.Create;
      C.Name := Names[I];
      Child := NewNode(N, C, C.Name);
      if It.Folder = 0 then
      begin
        C.Kind := dxTable;
        Child.HasChildren := True;
        SetTreeIcon(Child, iiDbTable);
      end
      else
      begin
        C.Kind := dxProcedure;
        SetTreeIcon(Child, iiProcedure);
      end;
    end;
    N.Text := Format('%s (%d)', [FolderTitles[It.Folder], Names.Count]);
  finally
    Tree.Items.EndUpdate;
    Names.Free;
  end;
end;
procedure TDataExplorerView.Unload(N: TTreeNode; CloseSession: Boolean);
var
  It: TDxItem;
begin
  It := ItemOf(N);
  N.Collapse(True);
  UIDeleteNodes(Tree, N, True);
  It.Loaded := False;
  if CloseSession then FreeAndNil(It.Session);
  { a connection not open has nothing below it and no button: Connect, Enter or a double click opens it }
  N.HasChildren := False;
  SetConnectionLook(N);
end;

procedure TDataExplorerView.TakenNames(Skip: TSdConnectionDef; Names: TStrings);
var
  I: Integer;
begin
  for I := 0 to FDefs.Count - 1 do
    if FDefs[I] <> Skip then Names.Add(TSdConnectionDef(FDefs[I]).Name);
end;

procedure TDataExplorerView.NewConnection;
var
  Def: TSdConnectionDef;
  Taken: TStringList;
  N: Integer;
begin
  Def := TSdConnectionDef.Create;
  Taken := TStringList.Create;
  try
    TakenNames(nil, Taken);
    N := 1;
    while Taken.IndexOf('Connection' + IntToStr(N)) >= 0 do Inc(N);
    Def.Name := 'Connection' + IntToStr(N);
    if not TConnectionDlg.Execute(Self, 'New Connection', Def, Taken) then
    begin
      FreeAndNil(Def);
      Exit;
    end;
    FDefs.Add(Def);
    Tree.Selected := AddConnection(nil, Def);
  finally
    Taken.Free;
  end;
end;

procedure TDataExplorerView.EditConnection(N: TTreeNode);
var
  It: TDxItem;
  Def: TSdConnectionDef;
  Taken: TStringList;
begin
  It := ItemOf(N);
  if It.Def.IsProject then Exit;
  Def := TSdConnectionDef.Create;
  Taken := TStringList.Create;
  try
    Def.Assign(It.Def);
    TakenNames(It.Def, Taken);
    if not TConnectionDlg.Execute(Self, 'Edit Connection', Def, Taken) then Exit;
    if Def.Name <> It.Def.Name then Renamed(It.Def.Name, Def.Name);
    It.Def.Assign(Def);
    Unload(N, True);
  finally
    Taken.Free;
    Def.Free;
  end;
end;

procedure TDataExplorerView.DeleteConnection(N: TTreeNode);
var
  Def: TSdConnectionDef;
begin
  Def := ItemOf(N).Def;
  if Def.IsProject then Exit;
  if Ask(Format('Delete the connection %s?', [Def.Name]), MB_YESNO or MB_ICONQUESTION) <> IDYES then Exit;
  UIDeleteNodes(Tree, N, False);
  FDefs.Remove(Def);
  Renamed(Def.Name, '');
  Def.Free;
  TreeChange(Tree, Tree.Selected);
end;

procedure TDataExplorerView.Connect(N: TTreeNode);
begin
  if LoadNode(N) then
  begin
    QuietOpened(ItemOf(N).Def.Name);
    N.Expand(False);
  end;
end;

{ the node read again from the database: a connection's lists (its session kept open), or what lies below a
  folder or a table }
procedure TDataExplorerView.RefreshNode(N: TTreeNode);
var
  It: TDxItem;
  Expanded: Boolean;
begin
  It := ItemOf(N);
  if (It = nil) or not It.Loaded or (It.Kind in [dxProject, dxProcedure, dxField]) then Exit;
  Expanded := N.Expanded;
  ItemOf(ConnectionOf(N)).Session.Forget;
  if It.Kind = dxConnection then
  begin
    Unload(N, False);
    Connect(N);
  end
  else
  begin
    N.Collapse(True);
    UIDeleteNodes(Tree, N, True);
    It.Loaded := False;
    N.HasChildren := True;
    if Expanded and LoadNode(N) then N.Expand(False);
  end;
end;

procedure TDataExplorerView.CopyName(N: TTreeNode);
var
  It: TDxItem;
begin
  It := ItemOf(N);
  if It = nil then Exit;
  if It.Kind = dxConnection then UIClipboardSetText(It.Def.Name)
  else if It.Kind in [dxTable, dxProcedure, dxField] then UIClipboardSetText(It.Name)
  else UIClipboardSetText(N.Text);
end;

procedure TDataExplorerView.QuietOpened(const Name: string);
var
  I: Integer;
begin
  I := FQuietFailed.IndexOf(Name);
  if I >= 0 then FQuietFailed.Delete(I);
end;

procedure TDataExplorerView.Renamed(const OldName, NewName: string);
var
  I: Integer;
begin
  I := FQuietFailed.IndexOf(OldName);
  if I >= 0 then FQuietFailed.Delete(I);
  if Assigned(FOnRename) then FOnRename(Self, OldName, NewName);
end;

procedure TDataExplorerView.UpdateCommands;
var
  N, C: TTreeNode;
  Open, Saved: Boolean;
begin
  N := Tree.Selected;
  C := ConnectionOf(N);
  Saved := (C <> nil) and not ItemOf(C).Def.IsProject;
  Open := (C <> nil) and (ItemOf(C).Session <> nil) and ItemOf(C).Session.Active;
  aDxEdit.Enabled := Saved;
  aDxDelete.Enabled := Saved;
  aDxConnect.Enabled := (C <> nil) and not Open;
  aDxDisconnect.Enabled := Open;
  aDxRefresh.Enabled := True;
  aDxCopyName.Enabled := N <> nil;
  aDxCollapseAll.Enabled := Tree.Items.Count > 0;
  aDxNewSqlFile.Enabled := C <> nil;
  aDxSelectRows.Enabled := (ItemOf(N) <> nil) and (ItemOf(N).Kind = dxTable);
end;

procedure TDataExplorerView.Command(Sender: TObject);
var
  N: TTreeNode;
begin
  N := Tree.Selected;
  if Sender = aDxNew then NewConnection
  else if Sender = aDxEdit then
  begin
    N := ConnectionOf(N);
    if N <> nil then EditConnection(N);
  end
  else if Sender = aDxDelete then
  begin
    N := ConnectionOf(N);
    if N <> nil then DeleteConnection(N);
  end
  else if Sender = aDxConnect then
  begin
    N := ConnectionOf(N);
    if N <> nil then Connect(N);
  end
  else if Sender = aDxDisconnect then
  begin
    N := ConnectionOf(N);
    if N <> nil then Unload(N, True);
  end
  else if Sender = aDxRefresh then
  begin
    { nothing chosen or the project's node: the project's forms read again; else what is chosen read again from its
      database }
    if (N = nil) or (ItemOf(N).Kind = dxProject) then ReadProject else RefreshNode(N);
  end
  else if (Sender = aDxNewSqlFile) and (ConnectionOf(N) <> nil) and Assigned(FOnSql) then
    FOnSql(Self, ItemOf(ConnectionOf(N)).Def.Name, '')
  else if (Sender = aDxSelectRows) and (ItemOf(N) <> nil) and (ItemOf(N).Kind = dxTable) and Assigned(FOnSql) then
    FOnSql(Self, ItemOf(ConnectionOf(N)).Def.Name, DataDriver(ItemOf(ConnectionOf(N)).Def.Kind).SqlName(ItemOf(N).Name))
  else if Sender = aDxCopyName then CopyName(N)
  else if Sender = aDxCollapseAll then Tree.FullCollapse;
  TreeChange(Tree, Tree.Selected);
end;

procedure TDataExplorerView.TreeExpanding(Sender: TObject; Node: TTreeNode; var AllowExpansion: Boolean);
begin
  if not ItemOf(Node).Loaded then AllowExpansion := LoadNode(Node);
  AllowExpansion := AllowExpansion and (Node.Count > 0);
end;

procedure TDataExplorerView.TreeChange(Sender: TObject; Node: TTreeNode);
var
  It, C: TDxItem;
  S: string;
begin
  if FPanel = nil then Exit;
  It := ItemOf(Node);
  if It = nil then
  begin
    if Tree.Items.Count = 0 then S := 'New Connection adds a connection to a database.' else S := '';
  end
  else
    case It.Kind of
      dxConnection:
        begin
          S := DataKinds[It.Def.Kind].Title;
          if It.Def.IsProject then S := S + ', ' + ExtractFileName(It.Def.FormFile);
          if (It.Session <> nil) and It.Session.Active then S := S + ', connected' else S := S + ', not connected';
        end;
      dxProject: S := Format('The connections of %s''s forms', [ExtractFileName(FProjectFile)]);
      dxField: S := Node.Text;
    else
      begin
        C := ItemOf(ConnectionOf(Node));
        S := Node.Text;
        if C <> nil then S := C.Def.Name + ': ' + S;
      end;
    end;
  FPanel.StatusText := S;
end;

function TDataExplorerView.DropOf(N: TTreeNode; var Drop: TSdDataDrop): Boolean;
var
  It: TDxItem;
begin
  Result := False;
  It := ItemOf(N);
  if (It = nil) or (ConnectionOf(N) = nil) then Exit;
  Drop.Def := ItemOf(ConnectionOf(N)).Def;
  Drop.Table := '';
  Drop.Name := '';
  Drop.FieldType := ftUnknown;
  case It.Kind of
    dxConnection: Drop.Kind := dropConnection;
    dxTable:
      begin
        Drop.Kind := dropTable;
        Drop.Table := It.Name;
      end;
    dxProcedure:
      begin
        Drop.Kind := dropProcedure;
        Drop.Name := It.Name;
      end;
    dxField:
      begin
        Drop.Kind := dropField;
        Drop.Table := ItemOf(N.Parent).Name;
        Drop.Name := It.Name;
        Drop.FieldType := It.FieldType;
      end;
  else
    Exit;
  end;
  Result := True;
end;

{ The drag runs in a loop of its own, as Windows' drags do, the mouse captured by the tree: the pointer's place
  comes from the messages (the tree's client coordinates), the cursor says whether the place takes a drop. The drop
  itself is posted, to run after the tree's press has ended. }
procedure TDataExplorerView.StartDrag(N: TTreeNode);
var
  Msg: TMsg;
  P: TPoint;
  Dropped: Boolean;
  OldCursor: TCursor;
begin
  if (FHost = nil) or FDropping or not DropOf(N, FDrop) then Exit;
  FDropConn := FDrop.Def.Name;
  Tree.Selected := N;
  Dropped := False;
  OldCursor := Screen.Cursor;
  SetCapture(Tree.Handle);
  try
    while GetCapture = Tree.Handle do
    begin
      if not GetMessage(Msg, 0, 0, 0) then
      begin
        PostQuitMessage(Msg.wParam);
        Break;
      end;
      case Msg.message of
        WM_MOUSEMOVE:
          begin
            P := Tree.ClientToScreen(Point(SmallInt(LoWord(Msg.lParam)), SmallInt(HiWord(Msg.lParam))));
            if FHost.CanDropData(P) then Screen.Cursor := crDrag else Screen.Cursor := crNo;
          end;
        WM_LBUTTONUP:
          begin
            FDropAt := Tree.ClientToScreen(Point(SmallInt(LoWord(Msg.lParam)), SmallInt(HiWord(Msg.lParam))));
            Dropped := FHost.CanDropData(FDropAt);
            Break;
          end;
        WM_KEYDOWN, WM_SYSKEYDOWN:
          if Msg.wParam = VK_ESCAPE then Break;
        WM_RBUTTONDOWN:
          Break;
      else
        TranslateMessage(Msg);
        DispatchMessage(Msg);
      end;
    end;
  finally
    if GetCapture = Tree.Handle then ReleaseCapture;
    Screen.Cursor := OldCursor;
  end;
  if Dropped then
  begin
    FDropping := True;
    PostMessage(Tree.Handle, WM_DXDROP, 0, 0);
  end;
end;

procedure TDataExplorerView.TestDrag;
begin
  PostMessage(Tree.Handle, WM_DXTESTDRAG, 0, 0);
end;

{ the drag's connection found again by its name: what ran during the drag (the project's forms read again) may have
  made its definitions anew }
procedure TDataExplorerView.FinishDrop;
var
  I: Integer;
  L: TList;
begin
  if not FDropping then Exit;
  FDropping := False;
  FDrop.Def := nil;
  L := FDefs;
  repeat
    for I := 0 to L.Count - 1 do
      if TSdConnectionDef(L[I]).Name = FDropConn then FDrop.Def := TSdConnectionDef(L[I]);
    if L = FProjectDefs then Break;
    L := FProjectDefs;
  until FDrop.Def <> nil;
  if (FHost <> nil) and (FDrop.Def <> nil) then FHost.DropData(FDrop, FDropAt);
end;

{ a double click on a connection not open connects it, as Enter does }
procedure TDataExplorerView.TreeDblClick(Sender: TObject);
var
  N: TTreeNode;
begin
  N := Tree.Selected;
  if (N <> nil) and (ItemOf(N).Kind = dxConnection) and not ItemOf(N).Loaded and not Tree.IsEditing then
    RunCommand(aDxConnect);
end;

{ the tree's keys: Enter connects, F2 edits, Del deletes a saved connection }
procedure TDataExplorerView.TreeKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  { the keys act on a connection's own node, not on what lies below it }
  if ((Key = VK_RETURN) or (Key = VK_F2) or (Key = VK_DELETE)) and (ItemOf(Tree.Selected) <> nil) and
    (ItemOf(Tree.Selected).Kind <> dxConnection) then Exit;
  CommandKey(Key, Shift, Tree.IsEditing, aDxConnect, aDxEdit, aDxDelete);
end;

end.
