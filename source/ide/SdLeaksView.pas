{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdLeaksView;

{ D6 Studio - the Memory Leaks view: what a program run under the debugger leaked, as FastMM4
  reported it when the program ended (SdDbgLeaks: the debugger catches its message box) - a module per
  report, what leaked in it with the count and the sizes, and in FullDebugMode every block with the
  stack that allocated it. A tree in the first column of a list (SdTreeList), a column each for the
  count, the size and where it was allocated. A double click or Enter opens the code of a row (OnOpen): a
  frame's line, else the first line of the program's code below the row; a row without one says why and
  what gives it one (FullDebugMode, debug information); Record Stacks (OnRecordStacks) has the IDE give a report
  without stacks its FullDebugMode, also from Go to Code on such a row and from the status line. Copy puts the rows
  as text on the clipboard, Clear empties the view. A view made once (TSdView), docked by the IDE: its tool bar goes to its panel of
  the dock, the dock's commands to the end of its menu. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, ComCtrls, ToolWin, Menus, ActnList,
  Clipbrd, SdUI, SdIcons, SdBaseView, SdTreeList, SdDbgLeaks;

type
  TLeaksView = class(TSdView)
    Bar: TToolBar;
    tbGoto: TToolButton;
    tbStacks: TToolButton;
    tbSep1: TToolButton;
    tbExpand: TToolButton;
    tbCollapse: TToolButton;
    tbSep2: TToolButton;
    tbCopy: TToolButton;
    tbClear: TToolButton;
    LeakList: TListView;
    Actions: TActionList;
    aLeakGoto: TAction;
    aLeakStacks: TAction;
    aLeakExpand: TAction;
    aLeakCollapse: TAction;
    aLeakCopy: TAction;
    aLeakClear: TAction;
    LeakPopup: TPopupMenu;
    pmGoto: TMenuItem;
    pmStacks: TMenuItem;
    pmCopy: TMenuItem;
    pmSep1: TMenuItem;
    pmExpand: TMenuItem;
    pmCollapse: TMenuItem;
    pmSep2: TMenuItem;
    pmClear: TMenuItem;
    procedure Command(Sender: TObject);
    procedure LeakListColumnClick(Sender: TObject; Column: TListColumn);
    procedure LeakListDblClick(Sender: TObject);
    procedure LeakListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure LeakListMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer);
  private
    FRoot: TDbgLeakNode;               // the reports, one child each
    FTree: TSdTreeList;
    FOnOpen: TSdOpenEvent;
    FOnChanged: TNotifyEvent;
    FOnRecordStacks: TNotifyEvent;
    function SelectedNode: TDbgLeakNode;
    procedure Changed;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure UpdateCommands; override;
    { a report of the debugger (the view owns it from now on), shown with its types open }
    procedure AddReport(Report: TDbgLeakNode);
    procedure Clear;
    { the counts for the status line: blocks and modules ('' none) }
    function Summary: string;
    { a report is shown, and none of them has the stacks of FullDebugMode }
    function NeedsStacks: Boolean;
    { the rows shown for the test instance's state dump: each its name after a '>' per level, '=' and
      its count, size and place, '*' when chosen, then ';' }
    function DebugText: string;
    property Root: TDbgLeakNode read FRoot;
    property OnOpen: TSdOpenEvent read FOnOpen write FOnOpen;
    { a report came or the reports went (AddReport, Clear - also its command): the IDE marks the view's tab }
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
    { Record Stacks: the IDE gives the project FullDebugMode and runs it again (it asks first) }
    property OnRecordStacks: TNotifyEvent read FOnRecordStacks write FOnRecordStacks;
  end;

implementation

{$R *.dfm}

const
  OpenedTag = 1;                       // TDbgLeakNode.Tag: the row's children are shown

type
  { the reports in the list }
  TLeakTree = class(TSdTreeList)
  protected
    function ChildCount(Node: TObject): Integer; override;
    function Child(Node: TObject; I: Integer): TObject; override;
    function ParentOf(Node: TObject): TObject; override;
    function Opened(Node: TObject): Boolean; override;
    procedure SetOpened(Node: TObject; Value: Boolean); override;
    procedure RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings); override;
    function RowName(Node: TObject): string; override;
    procedure SortTree(Col: Integer; Desc: Boolean); override;
    function ColumnHint(Col: Integer): string; override;
    function CellHint(Node: TObject; Col: Integer): string; override;
  end;

function TLeakTree.ChildCount(Node: TObject): Integer;
begin
  Result := TDbgLeakNode(Node).ChildCount;
end;

function TLeakTree.Child(Node: TObject; I: Integer): TObject;
begin
  Result := TDbgLeakNode(Node)[I];
end;

function TLeakTree.ParentOf(Node: TObject): TObject;
begin
  Result := TDbgLeakNode(Node).Parent;
end;

function TLeakTree.Opened(Node: TObject): Boolean;
begin
  Result := TDbgLeakNode(Node).Tag and OpenedTag <> 0;
end;

procedure TLeakTree.SetOpened(Node: TObject; Value: Boolean);
begin
  with TDbgLeakNode(Node) do
    if Value then Tag := Tag or OpenedTag else Tag := Tag and not OpenedTag;
end;

function TLeakTree.RowName(Node: TObject): string;
begin
  Result := LeakCaption(TDbgLeakNode(Node));
end;

procedure TLeakTree.RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings);
const
  Icons: array[TDbgLeakNodeKind] of TSdIcon = (iiModules, iiClass, iiWarning, iiProcedure);
  TypeIcons: array[TDbgLeakTypeKind] of TSdIcon = (iiClass, iiResStrings, iiVar);
var
  N: TDbgLeakNode;
begin
  N := TDbgLeakNode(Node);
  Caption := RowName(Node);
  if N.Kind = lnType then Image := IconIndex(TypeIcons[LeakTypeKind(N)])
  else Image := IconIndex(Icons[N.Kind]);
  if N.Kind = lnFrame then Cells.Add('') else Cells.Add(IntToStr(N.Count));
  Cells.Add(N.SizeText);
  Cells.Add(LeakWhere(N));
end;

procedure TLeakTree.SortTree(Col: Integer; Desc: Boolean);
begin
  if Root <> nil then TDbgLeakNode(Root).Sort(Col, Desc);
end;

function TLeakTree.ColumnHint(Col: Integer): string;
begin
  case Col of
    1: Result := 'Count'#13#10'The blocks left allocated when the program ended';
    2: Result := 'Size'#13#10'The size of the blocks in bytes (FastMM4 groups small blocks by size)';
    3: Result := 'Allocated at'#13#10'Where the block was allocated: the first line with code of the program in ' +
      'its stack (FullDebugMode)';
  else
    Result := '';
  end;
end;

function TLeakTree.CellHint(Node: TObject; Col: Integer): string;
var
  N: TDbgLeakNode;
begin
  Result := '';
  N := TDbgLeakNode(Node);
  if (Col = 3) and (N.Kind = lnFrame) and (N.FileName <> '') then Result := N.FileName
  else if (Col = 3) and (N.Kind <> lnFrame) and (N.FirstSourceFrame = nil) then Result := LeakNoCodeText(N)
  else if (Col = 1) and (N.Kind = lnReport) then Result := N.Text
  else if Col = 1 then Result := LeakTypeHint(N);
end;

constructor TLeaksView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FRoot := TDbgLeakNode.Create(nil, lnReport, '');
  FTree := TLeakTree.Create(LeakList);
  FTree.ShowRoot := False;
  FTree.SetColumns(['Count', 'Size', 'Allocated at']);
end;

destructor TLeaksView.Destroy;
begin
  FTree.Free;
  FRoot.Free;
  inherited Destroy;
end;

function TLeaksView.SelectedNode: TDbgLeakNode;
begin
  Result := TDbgLeakNode(FTree.Selected);
end;

procedure TLeaksView.AddReport(Report: TDbgLeakNode);
var
  I: Integer;
begin
  if Report = nil then Exit;
  FTree.SetRoot(nil);
  FRoot.Add(Report);
  Report.Tag := OpenedTag;
  { a few types are shown opened, their blocks at once }
  if Report.ChildCount <= 8 then
    for I := 0 to Report.ChildCount - 1 do Report[I].Tag := OpenedTag;
  FTree.SetRoot(FRoot);
  Changed;
end;

procedure TLeaksView.Clear;
begin
  FTree.SetRoot(nil);
  FRoot.Free;
  FRoot := TDbgLeakNode.Create(nil, lnReport, '');
  FTree.SetRoot(FRoot);
  Changed;
end;

procedure TLeaksView.Changed;
begin
  if Assigned(FOnChanged) then FOnChanged(Self);
end;

function TLeaksView.Summary: string;
var
  I, N: Integer;
begin
  Result := '';
  if FRoot.ChildCount = 0 then Exit;
  N := 0;
  for I := 0 to FRoot.ChildCount - 1 do Inc(N, FRoot[I].Count);
  if N = 1 then Result := '1 block' else Result := Format('%d blocks', [N]);
  if FRoot.ChildCount = 1 then Result := Result + ' leaked by ' + FRoot[0].Name
  else Result := Result + Format(' leaked by %d modules', [FRoot.ChildCount]);
end;

function TLeaksView.NeedsStacks: Boolean;
begin
  Result := (FRoot.ChildCount > 0) and not LeakHasStacks(FRoot);
end;

function TLeaksView.DebugText: string;
var
  I: Integer;
  N: TDbgLeakNode;
  S: string;
begin
  Result := '';
  for I := 0 to FTree.RowCount - 1 do
  begin
    N := TDbgLeakNode(FTree.RowNode(I));
    S := StringOfChar('>', FTree.RowDepth(I)) + LeakCaption(N) + '=' + IntToStr(N.Count) + ',' + N.SizeText +
      ',' + N.Location;
    if FTree.RowSelected(I) then S := S + '*';
    Result := Result + S + ';';
  end;
end;

procedure TLeaksView.LeakListMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  FTree.MouseDown(Button, X, Y);
end;

procedure TLeaksView.LeakListDblClick(Sender: TObject);
begin
  if FTree.DblClickOpens then RunCommand(aLeakGoto);
end;

procedure TLeaksView.LeakListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  CommandKey(Key, Shift, False, aLeakGoto, nil, nil);
  if Key <> 0 then FTree.KeyDown(Key);
end;

procedure TLeaksView.LeakListColumnClick(Sender: TObject; Column: TListColumn);
begin
  FTree.ColumnClick(Column);
end;

procedure TLeaksView.UpdateCommands;
var
  Any: Boolean;
begin
  Any := FRoot.ChildCount > 0;
  aLeakGoto.Enabled := Any;
  aLeakExpand.Enabled := Any;
  aLeakCollapse.Enabled := Any;
  aLeakCopy.Enabled := Any;
  aLeakClear.Enabled := Any;
  aLeakStacks.Enabled := NeedsStacks and Assigned(FOnRecordStacks);
end;

procedure TLeaksView.Command(Sender: TObject);
var
  F, N: TDbgLeakNode;
  I: Integer;
  S: string;
begin
  if Sender = aLeakGoto then
  begin
    { the row chosen, else the first line of code of all the reports }
    N := SelectedNode;
    if N = nil then N := FRoot;
    F := N.FirstSourceFrame;
    if (F = nil) and not LeakHasStacks(N) and aLeakStacks.Enabled then
      RunCommand(aLeakStacks)
    else if F = nil then
      MessageBox(Handle, PChar(LeakNoCodeText(N)), 'Memory Leaks', MB_OK or MB_ICONERROR)
    else if Assigned(FOnOpen) then
      FOnOpen(Self, F.FileName, F.Line);
  end
  else if (Sender = aLeakExpand) or (Sender = aLeakCollapse) then
    FTree.OpenAll(Sender = aLeakExpand)
  else if Sender = aLeakCopy then
  begin
    { the row chosen and what is below it, else every report }
    if SelectedNode <> nil then S := LeakText(SelectedNode)
    else
    begin
      S := '';
      for I := 0 to FRoot.ChildCount - 1 do S := S + LeakText(FRoot[I]);
    end;
    Clipboard.AsText := S;
  end
  else if Sender = aLeakStacks then
  begin
    if Assigned(FOnRecordStacks) then FOnRecordStacks(Self);
  end
  else if Sender = aLeakClear then
    Clear;
end;

end.
