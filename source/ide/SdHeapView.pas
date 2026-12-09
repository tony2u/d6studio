{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdHeapView;

{ D6 Studio - the Heap Snapshots view: what a program run under the debugger had allocated at a moment (SdDbgHeap),
  a row per type - a class, AnsiString, other memory by size - with its blocks and bytes, and in FullDebugMode a row
  per place that allocated them, its stack under it. Take Snapshot (OnTake) has the IDE ask the debugger for one; a
  new snapshot is compared with the one shown before it - each row's change in blocks and bytes, red where it grew,
  green where it shrank -, Compare... with a saved one, End Comparison takes the changes away. Open... shows a saved
  snapshot. A double click or Enter on a place or frame opens its line (OnOpen). A tree in the first column of a
  list (SdTreeList). A view made once (TSdView), docked by the IDE: its tool bar goes to its panel of the dock, the
  dock's commands to the end of its menu. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, ComCtrls, ToolWin, Menus, ActnList,
  SdUI, SdIcons, SdBaseView, SdTreeList, SdDbgHeap;

type
  THeapView = class(TSdView)
    Bar: TToolBar;
    tbTake: TToolButton;
    tbSep1: TToolButton;
    tbTypes: TToolButton;
    tbPlaces: TToolButton;
    tbSep2: TToolButton;
    tbOpen: TToolButton;
    tbCompare: TToolButton;
    tbSep3: TToolButton;
    tbGoto: TToolButton;
    tbCopy: TToolButton;
    tbClear: TToolButton;
    HeapList: TListView;
    Actions: TActionList;
    aHeapTake: TAction;
    aHeapTypes: TAction;
    aHeapPlaces: TAction;
    aHeapOpen: TAction;
    aHeapCompare: TAction;
    aHeapNoCompare: TAction;
    aHeapGoto: TAction;
    aHeapCopy: TAction;
    aHeapExpand: TAction;
    aHeapCollapse: TAction;
    aHeapClear: TAction;
    HeapPopup: TPopupMenu;
    pmGoto: TMenuItem;
    pmCopy: TMenuItem;
    pmSep1: TMenuItem;
    pmTake: TMenuItem;
    pmTypes: TMenuItem;
    pmPlaces: TMenuItem;
    pmSep2: TMenuItem;
    pmOpen: TMenuItem;
    pmCompare: TMenuItem;
    pmNoCompare: TMenuItem;
    pmSep3: TMenuItem;
    pmExpand: TMenuItem;
    pmCollapse: TMenuItem;
    pmSep4: TMenuItem;
    pmClear: TMenuItem;
    procedure Command(Sender: TObject);
    procedure HeapListColumnClick(Sender: TObject; Column: TListColumn);
    procedure HeapListCustomDrawSubItem(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
      State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure HeapListDblClick(Sender: TObject);
    procedure HeapListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure HeapListMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
  private
    FSnap: TDbgHeapSnapshot;         // the snapshot shown (nil: none)
    FFile: string;                   // ... its file ('' not saved)
    FPlaces: Boolean;                // the places that allocated the blocks, not the types
    FCanTake: Boolean;
    FTaking: Boolean;                // a snapshot asked for, not yet come
    FSnapshotDir: string;
    FTree: TSdTreeList;
    FOnOpen: TSdOpenEvent;
    FOnTake: TNotifyEvent;
    FOnChanged: TNotifyEvent;
    function SelectedNode: TDbgHeapNode;
    function ChooseFile(const Title: string; out FileName: string): Boolean;
    function LoadFile(const FileName: string): TDbgHeapSnapshot;
    procedure ShowRows;
    procedure Changed;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure UpdateCommands; override;
    { a snapshot (the view owns it from now on), saved in FileName ('' not saved): compared with the one shown before
      it when Compare is set (a new one of the same program) }
    procedure ShowSnapshot(S: TDbgHeapSnapshot; const FileName: string; Compare: Boolean);
    procedure Clear;
    { the IDE: a snapshot can be taken (a program runs under the debugger) - without one, none is awaited any more }
    procedure SetState(CanTake: Boolean);
    { the counts for the status line ('' none) }
    function Summary: string;
    { the rows shown for the test instance's state dump: each its name after a '>' per level, '=' and its values,
      '*' when chosen, then ';' }
    function DebugText: string;
    property Snapshot: TDbgHeapSnapshot read FSnap;
    { the folder of the active project's snapshots: Open and Compare begin there }
    property SnapshotDir: string read FSnapshotDir write FSnapshotDir;
    property OnOpen: TSdOpenEvent read FOnOpen write FOnOpen;
    { Take Snapshot: the IDE asks the debugger for one (ShowSnapshot brings it) }
    property OnTake: TNotifyEvent read FOnTake write FOnTake;
    { a snapshot came or went: the IDE sets the status line }
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
  end;

implementation

uses
  SdEncoding, SdDialogs;

{$R *.dfm}

const
  OpenedTag = 1;                       // TDbgHeapNode.Tag: the row's children are shown
  GrewColor = TColor($000000C0);       // more blocks or bytes than in the snapshot compared with
  ShrankColor = TColor($00208000);     // fewer

type
  { the snapshot's types or places in the list; the columns: blocks, bytes, their changes, where }
  THeapTree = class(TSdTreeList)
  public
    Compared: Boolean;                 // the snapshot shown is compared with another: the changes' columns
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

function THeapTree.ChildCount(Node: TObject): Integer;
begin
  Result := TDbgHeapNode(Node).ChildCount;
end;

function THeapTree.Child(Node: TObject; I: Integer): TObject;
begin
  Result := TDbgHeapNode(Node)[I];
end;

function THeapTree.ParentOf(Node: TObject): TObject;
begin
  Result := TDbgHeapNode(Node).Parent;
end;

function THeapTree.Opened(Node: TObject): Boolean;
begin
  Result := TDbgHeapNode(Node).Tag and OpenedTag <> 0;
end;

procedure THeapTree.SetOpened(Node: TObject; Value: Boolean);
begin
  with TDbgHeapNode(Node) do
    if Value then Tag := Tag or OpenedTag else Tag := Tag and not OpenedTag;
end;

function THeapTree.RowName(Node: TObject): string;
begin
  Result := TDbgHeapNode(Node).Name;
end;

procedure THeapTree.RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings);
var
  N: TDbgHeapNode;
begin
  N := TDbgHeapNode(Node);
  Caption := N.Name;
  case N.Kind of
    hnType:
      if Copy(N.Name, 1, 5) = 'Other' then Image := IconIndex(iiVar)
      else if N.Name = 'AnsiString' then Image := IconIndex(iiResStrings)
      else Image := IconIndex(iiClass);
  else
    Image := IconIndex(iiProcedure);
  end;
  if N.Kind = hnFrame then
  begin
    Cells.Add('');
    Cells.Add('');
    Cells.Add('');
    Cells.Add('');
  end
  else
  begin
    Cells.Add(IntToStr(N.Count));
    Cells.Add(HeapBytesText(N.Bytes));
    if Compared then
    begin
      Cells.Add(HeapDeltaText(N.Count - N.BaseCount, False));
      Cells.Add(HeapDeltaText(N.Bytes - N.BaseBytes, True));
    end
    else
    begin
      Cells.Add('');
      Cells.Add('');
    end;
  end;
  Cells.Add(N.Location);
end;

procedure THeapTree.SortTree(Col: Integer; Desc: Boolean);
begin
  { the place column sorts by name }
  if Col > 4 then Col := 0;
  if Root <> nil then TDbgHeapNode(Root).Sort(Col, Desc);
end;

function THeapTree.ColumnHint(Col: Integer): string;
begin
  case Col of
    1: Result := 'Blocks'#13#10'The blocks of memory allocated when the snapshot was taken';
    2: Result := 'Bytes'#13#10'The bytes the program asked for in them';
    3: Result := 'Change'#13#10'Blocks more (+) or fewer (-) than in the snapshot compared with';
    4: Result := 'Bytes change'#13#10'Bytes more (+) or fewer (-) than in the snapshot compared with';
    5: Result := 'Allocated at'#13#10'The first line of the program''s code in the stack that allocated the blocks ' +
      '(FullDebugMode)';
  else
    Result := '';
  end;
end;

function THeapTree.CellHint(Node: TObject; Col: Integer): string;
var
  N: TDbgHeapNode;
begin
  Result := '';
  N := TDbgHeapNode(Node);
  if (Col = 5) and (N.Kind = hnFrame) and (N.FileName <> '') then Result := N.FileName
  else if (Col in [3, 4]) and (N.Kind <> hnFrame) and (N.Count = 0) then
    Result := 'None left: the snapshot compared with had them';
end;

{ ---------------------------------------------------------------- THeapView }

constructor THeapView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTree := THeapTree.Create(HeapList);
  FTree.ShowRoot := False;
  FTree.SetColumns(['Blocks', 'Bytes', 'Change', 'Bytes change', 'Allocated at']);
end;

destructor THeapView.Destroy;
begin
  FTree.Free;
  FSnap.Free;
  inherited Destroy;
end;

function THeapView.SelectedNode: TDbgHeapNode;
begin
  Result := TDbgHeapNode(FTree.Selected);
end;

procedure THeapView.ShowRows;
begin
  FTree.SetRoot(nil);
  THeapTree(FTree).Compared := (FSnap <> nil) and FSnap.Compared;
  if FSnap = nil then Exit;
  if FPlaces and (FSnap.StackDepth > 0) then FTree.SetRoot(FSnap.Places)
  else FTree.SetRoot(FSnap.Types);
end;

procedure THeapView.Changed;
begin
  if Assigned(FOnChanged) then FOnChanged(Self);
end;

procedure THeapView.ShowSnapshot(S: TDbgHeapSnapshot; const FileName: string; Compare: Boolean);
begin
  FTaking := False;
  if S = nil then
  begin
    Changed;
    Exit;
  end;
  FTree.SetRoot(nil);
  if Compare and (FSnap <> nil) then
    S.CompareWith(FSnap, 'the snapshot of ' + FormatDateTime('hh:nn:ss', FSnap.Taken));
  FSnap.Free;
  FSnap := S;
  FFile := FileName;
  { the places only when the blocks have stacks }
  if FSnap.StackDepth = 0 then FPlaces := False;
  ShowRows;
  Changed;
end;

procedure THeapView.Clear;
begin
  FTree.SetRoot(nil);
  FreeAndNil(FSnap);
  FFile := '';
  Changed;
end;

procedure THeapView.SetState(CanTake: Boolean);
begin
  FCanTake := CanTake;
  if not CanTake then FTaking := False;
end;

function THeapView.Summary: string;

  function Change(Delta: Int64; AsBytes: Boolean): string;
  begin
    Result := HeapDeltaText(Delta, AsBytes);
    if Result = '' then Result := '0';
  end;

begin
  Result := '';
  if FSnap = nil then
  begin
    if FTaking then Result := 'Taking a snapshot...';
    Exit;
  end;
  Result := Format('%d blocks, %s', [FSnap.Count, HeapBytesText(FSnap.Bytes)]);
  if FSnap.Module <> '' then Result := Result + ' in ' + FSnap.Module;
  Result := Result + ' at ' + FormatDateTime('hh:nn:ss', FSnap.Taken);
  if FSnap.Compared and (FSnap.Count = FSnap.BaseCount) and (FSnap.Bytes = FSnap.BaseBytes) then
    Result := Result + '; no change since ' + FSnap.BaseName
  else if FSnap.Compared then
    Result := Result + Format('; %s blocks, %s since %s', [Change(FSnap.Count - FSnap.BaseCount, False),
      Change(FSnap.Bytes - FSnap.BaseBytes, True), FSnap.BaseName]);
  if FSnap.StackDepth = 0 then Result := Result + ' - no stacks (FullDebugMode records them)';
end;

function THeapView.DebugText: string;
var
  I: Integer;
  S: string;
  Cells: TStringList;
begin
  Result := '';
  Cells := TStringList.Create;
  try
    for I := 0 to FTree.RowCount - 1 do
    begin
      S := StringOfChar('>', FTree.RowDepth(I)) + FTree.RowCells(I, Cells) + '=' +
        StringReplace(Cells.CommaText, '"', '', [rfReplaceAll]);
      if FTree.RowSelected(I) then S := S + '*';
      Result := Result + S + ';';
    end;
  finally
    Cells.Free;
  end;
end;

procedure THeapView.HeapListMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FTree.MouseDown(Button, X, Y);
end;

procedure THeapView.HeapListDblClick(Sender: TObject);
begin
  if FTree.DblClickOpens then RunCommand(aHeapGoto);
end;

procedure THeapView.HeapListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  CommandKey(Key, Shift, False, aHeapGoto, nil, nil);
  if Key <> 0 then FTree.KeyDown(Key);
end;

procedure THeapView.HeapListColumnClick(Sender: TObject; Column: TListColumn);
begin
  FTree.ColumnClick(Column);
end;

{ a change since the snapshot compared with: red where it grew, green where it shrank }
procedure THeapView.HeapListCustomDrawSubItem(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
  State: TCustomDrawState; var DefaultDraw: Boolean);
var
  N: TDbgHeapNode;
  D: Int64;
begin
  DefaultDraw := True;
  { as an RGB value: never equal to the canvas's own colour (a system colour), so that the list is told of it }
  Sender.Canvas.Font.Color := ColorToRGB(HeapList.Font.Color);
  N := TDbgHeapNode(FTree.NodeAt(Item));
  if (N = nil) or (N.Kind = hnFrame) or not (SubItem in [3, 4]) or not THeapTree(FTree).Compared then Exit;
  if SubItem = 3 then D := N.Count - N.BaseCount else D := N.Bytes - N.BaseBytes;
  if D > 0 then Sender.Canvas.Font.Color := GrewColor
  else if D < 0 then Sender.Canvas.Font.Color := ShrankColor;
end;

function THeapView.ChooseFile(const Title: string; out FileName: string): Boolean;
var
  Dir: string;
begin
  FileName := '';
  Dir := '';
  if (FSnapshotDir <> '') and DirectoryExists(FSnapshotDir) then Dir := FSnapshotDir;
  Result := BrowseFile(Title, 'Heap snapshots (*' + HeapSnapshotExt + ')|*' + HeapSnapshotExt, FileName, bfOpen,
    Copy(HeapSnapshotExt, 2, MaxInt), Dir);
end;

function THeapView.LoadFile(const FileName: string): TDbgHeapSnapshot;
begin
  Result := TDbgHeapSnapshot.Create;
  try
    Result.LoadFromFile(FileName);
  except
    on E: Exception do
    begin
      FreeAndNil(Result);
      MessageBox(Handle, PChar(E.Message), 'Heap Snapshots', MB_OK or MB_ICONERROR);
    end;
  end;
end;

procedure THeapView.UpdateCommands;
var
  N: TDbgHeapNode;
begin
  N := SelectedNode;
  aHeapTake.Enabled := FCanTake and not FTaking;
  aHeapTypes.Enabled := FSnap <> nil;
  aHeapTypes.Checked := not FPlaces or (FSnap = nil) or (FSnap.StackDepth = 0);
  aHeapPlaces.Enabled := (FSnap <> nil) and (FSnap.StackDepth > 0);
  aHeapPlaces.Checked := not aHeapTypes.Checked;
  aHeapCompare.Enabled := FSnap <> nil;
  aHeapNoCompare.Enabled := (FSnap <> nil) and FSnap.Compared;
  aHeapGoto.Enabled := (N <> nil) and (N.SourceFrame <> nil);
  aHeapCopy.Enabled := FSnap <> nil;
  aHeapExpand.Enabled := aHeapPlaces.Checked;
  aHeapCollapse.Enabled := aHeapPlaces.Checked;
  aHeapClear.Enabled := FSnap <> nil;
end;

procedure THeapView.Command(Sender: TObject);
var
  F: string;
  S: TDbgHeapSnapshot;
  N: TDbgHeapNode;
begin
  if Sender = aHeapTake then
  begin
    if Assigned(FOnTake) then
    begin
      FTaking := True;
      Changed;
      FOnTake(Self);
    end;
  end
  else if (Sender = aHeapTypes) or (Sender = aHeapPlaces) then
  begin
    FPlaces := Sender = aHeapPlaces;
    ShowRows;
  end
  else if Sender = aHeapOpen then
  begin
    if not ChooseFile('Open Heap Snapshot', F) then Exit;
    S := LoadFile(F);
    if S <> nil then ShowSnapshot(S, F, False);
  end
  else if Sender = aHeapCompare then
  begin
    if (FSnap = nil) or not ChooseFile('Compare with Heap Snapshot', F) then Exit;
    S := LoadFile(F);
    if S = nil then Exit;
    try
      FTree.SetRoot(nil);
      FSnap.CompareWith(S, ExtractFileName(F));
    finally
      S.Free;
    end;
    ShowRows;
    Changed;
  end
  else if Sender = aHeapNoCompare then
  begin
    if FSnap = nil then Exit;
    FTree.SetRoot(nil);
    FSnap.ClearCompare;
    ShowRows;
    Changed;
  end
  else if Sender = aHeapGoto then
  begin
    N := SelectedNode;
    if N <> nil then N := N.SourceFrame;
    if (N <> nil) and Assigned(FOnOpen) then FOnOpen(Self, N.FileName, N.Line);
  end
  else if Sender = aHeapCopy then
  begin
    if FSnap = nil then Exit;
    if SelectedNode <> nil then UIClipboardSetText(IdeTextToWide(HeapText(SelectedNode, FSnap.Compared)))
    else UIClipboardSetText(IdeTextToWide(HeapText(TDbgHeapNode(FTree.Root), FSnap.Compared)));
  end
  else if (Sender = aHeapExpand) or (Sender = aHeapCollapse) then
    FTree.OpenAll(Sender = aHeapExpand)
  else if Sender = aHeapClear then
    Clear;
end;

end.
