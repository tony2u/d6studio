{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11TreeList;

{ TW11TreeList: a tree with columns - the data grid's columns over the tree
  view's nodes.

  It is composed, not a copy of either:

    TW11ColumnHeader      the header row over columns (TW11GridColumns of
                          W11DataGrid): a column's caption in its alignment,
                          the sort glyph, a drag of a header's right edge
                          sizes the column, a click reports the column
                          (OnColumnClick); it scrolls with Offset. Override
                          PaintColumn for headers of one's own, and return
                          the descendant from the tree list's CreateHeader.
    TW11TreeListRows      the rows: a TW11TreeView (its nodes, chevrons,
                          keys, selection, expanding) whose rows draw the
                          first column through the tree view and the other
                          columns' texts beside it, moved by the horizontal
                          offset.
    TW11TreeList          the control: the header on top, the rows under it,
                          a horizontal overlay bar over the rows when the
                          columns are wider than the view (Shift and the
                          wheel scroll it too).

  The texts: column 0 is the node's Text; the others come from Cells[Node,
  Col] (kept by the tree list), or OnGetCellText for a tree list over data
  of one's own. In the designer, Lines makes the nodes as the tree view's
  Lines do, with the cells after the icon: "Name|Icon|Cell 1|Cell 2", the
  level by leading tabs.

  Sorting is the program's: a click on a header calls OnSort (the header
  shows the column and the direction); the program orders its nodes - the
  nodes have no way to move among their siblings.

  Extending: GetCellText for another store, PaintCell for cells of one's
  own, CreateHeader for headers of one's own (a TW11ColumnHeader descendant:
  its PaintColumn). }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, W11Paint, W11Theme, W11Visuals, W11Controls,
  W11Scroll, W11Collections, W11DataGrid;

type
  TW11TreeList = class;

  { The tree list's columns: a change reaches the tree list. }
  TW11TreeListColumns = class(TW11GridColumns)
  protected
    procedure Update(Item: TCollectionItem); override;
  end;

  { The tree list's rows: a tree view drawing the columns. }
  TW11TreeListRows = class(TW11TreeView)
  private
    FList: TW11TreeList;
  protected
    procedure Resize; override;
    procedure NodesChanged; override;
    procedure Change; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    function RowSubPartAt(Row, X, Y: Integer): Integer; override;
    procedure PaintRow(P: TW11Painter; Row: Integer; const R: TRect); override;
  public
    constructor CreateFor(AList: TW11TreeList);
    { The vertical scrolling, for the tree list's horizontal bar beside it. }
    function VScroller: TW11Scroller;
    property List: TW11TreeList read FList;
  end;

  TW11TreeCellTextEvent = procedure(Sender: TObject; Node: TW11TreeNode; ACol: Integer;
    var Text: string) of object;

  TW11TreeList = class(TW11Control)
  private
    FHeader: TW11ColumnHeader;
    FRows: TW11TreeListRows;
    FHBar: TW11ScrollBar;
    FColumns: TW11TreeListColumns;
    FHOffset: Integer;
    FHeaderHeight: Integer;
    FCells: TStringList;
    FLines: TStrings;
    FOnChange: TNotifyEvent;
    FOnExpanding: TW11TreeAllowEvent;
    FOnCollapsing: TW11TreeAllowEvent;
    FOnNodeClick: TW11TreeNodeEvent;
    FOnGetCellText: TW11TreeCellTextEvent;
    FOnSort: TW11GridSortEvent;
    procedure SetColumns(Value: TW11TreeListColumns);
    procedure SetHeaderHeight(Value: Integer);
    procedure SetLines(Value: TStrings);
    procedure LinesChanged(Sender: TObject);
    function GetNodes: TW11TreeNodes;
    function GetSelected: TW11TreeNode;
    procedure SetSelected(Value: TW11TreeNode);
    function GetEmptyText: string;
    procedure SetEmptyText(const Value: string);
    function GetItemHeight: Integer;
    procedure SetItemHeight(Value: Integer);
    function GetCell(Node: TW11TreeNode; ACol: Integer): string;
    procedure SetCell(Node: TW11TreeNode; ACol: Integer; const Value: string);
    function GetSortColumn: Integer;
    function GetSortAscending: Boolean;
    function CellKey(Node: TW11TreeNode): string;
    procedure ClearCells;
    procedure HeaderColumnClick(Sender: TObject; ACol: Integer);
    procedure HBarChange(Sender: TObject);
    procedure RowsExpanding(Sender: TObject; Node: TW11TreeNode; var Allow: Boolean);
    procedure RowsCollapsing(Sender: TObject; Node: TW11TreeNode; var Allow: Boolean);
    procedure RowsNodeClick(Sender: TObject; Node: TW11TreeNode);
    procedure CMFontChanged(var Msg: TMessage); message CM_FONTCHANGED;
  protected
    procedure Loaded; override;
    procedure CreateWnd; override;
    procedure ScaleMetrics(M, D: Integer); override;

    { ---- for descendants ---- }

    { A cell's text: column 0 the node's Text; the others Cells[Node, Col],
      then OnGetCellText. }
    function GetCellText(Node: TW11TreeNode; ACol: Integer): string; virtual;
    { Draws the text of column ACol (1 ..) of Node in R, on the row's ground. }
    procedure PaintCell(P: TW11Painter; Node: TW11TreeNode; ACol: Integer; const R: TRect;
      State: TW11State); virtual;
    { The header row over the columns, made once by the constructor: a
      TW11ColumnHeader descendant for headers of one's own (its PaintColumn). }
    function CreateHeader: TW11ColumnHeader; virtual;
    { The columns changed (a width, a caption, one added). }
    procedure ColumnsChanged; virtual;
    { The selection changed: OnChange. }
    procedure Change; virtual;
    { A header was clicked for sorting by ACol: OnSort. }
    procedure Sort(ACol: Integer; Ascending: Boolean); virtual;
    { Makes the nodes and their cells from Lines. }
    procedure LoadLines; virtual;
    { Forgets the cells of nodes that no longer exist (the nodes changed). }
    procedure PruneCells;
    { Sizes and places the horizontal bar for the columns and the view. }
    procedure UpdateScrollBars;
    procedure SetHOffset(Value: Integer);
    { The width of all the columns. }
    function ContentWidth: Integer;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure FullExpand;
    procedure FullCollapse;
    { Opens Node's parents and scrolls it into view. }
    procedure MakeVisible(Node: TW11TreeNode);
    { Shows ACol as the sort column and calls Sort, as a click on its header does. }
    procedure SortBy(ACol: Integer; Ascending: Boolean);
    { The text of column ACol (1 ..) of Node, kept by the tree list. }
    property Cells[Node: TW11TreeNode; ACol: Integer]: string read GetCell write SetCell;
    property Header: TW11ColumnHeader read FHeader;
    property HOffset: Integer read FHOffset;
    property Nodes: TW11TreeNodes read GetNodes;
    property Rows: TW11TreeListRows read FRows;
    property Selected: TW11TreeNode read GetSelected write SetSelected;
    property SortColumn: Integer read GetSortColumn;
    property SortAscending: Boolean read GetSortAscending;
  published
    property Columns: TW11TreeListColumns read FColumns write SetColumns;
    property EmptyText: string read GetEmptyText write SetEmptyText;
    { At 96 DPI. }
    property HeaderHeight: Integer read FHeaderHeight write SetHeaderHeight default 32;
    { The rows' height at 96 DPI; 0: automatic. }
    property ItemHeight: Integer read GetItemHeight write SetItemHeight default 0;
    { The nodes, one per line: the level by leading tabs (or two spaces a level),
      then "Text|Icon|Cell 1|Cell 2 ..." - an icon by name or code, the other
      columns' texts. Read when set; nodes made in code are not written back. }
    property Lines: TStrings read FLines write SetLines;
    property SystemFont;
    property TabOrder;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnCollapsing: TW11TreeAllowEvent read FOnCollapsing write FOnCollapsing;
    property OnExpanding: TW11TreeAllowEvent read FOnExpanding write FOnExpanding;
    { The text of a cell (column 1 ..) of a tree list over data of one's own. }
    property OnGetCellText: TW11TreeCellTextEvent read FOnGetCellText write FOnGetCellText;
    property OnNodeClick: TW11TreeNodeEvent read FOnNodeClick write FOnNodeClick;
    { A click on a header: order the nodes (Handled is not used by the tree list). }
    property OnSort: TW11GridSortEvent read FOnSort write FOnSort;
  end;

implementation

uses SysUtils, W11Compat;

{ ---- TW11TreeListColumns ---- }

procedure TW11TreeListColumns.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TW11TreeList then
    TW11TreeList(Owner).ColumnsChanged;
end;

{ ---- TW11TreeListRows ---- }

constructor TW11TreeListRows.CreateFor(AList: TW11TreeList);
begin
  FList := AList;
  inherited Create(AList);
end;

function TW11TreeListRows.VScroller: TW11Scroller;
begin
  Result := Scroller;
end;

procedure TW11TreeListRows.Resize;
begin
  inherited Resize;
  if FList <> nil then
    FList.UpdateScrollBars;
end;

procedure TW11TreeListRows.NodesChanged;
begin
  inherited NodesChanged;
  if (FList <> nil) and not (csDestroying in ComponentState) then
    FList.PruneCells;
end;

procedure TW11TreeListRows.Change;
begin
  inherited Change;
  if FList <> nil then
    FList.Change;
end;

function TW11TreeListRows.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  if (ssShift in Shift) and (FList <> nil) then
  begin
    FList.SetHOffset(FList.FHOffset - MulDiv(WheelDelta, Scale(48), WHEEL_DELTA));
    Result := True;
  end
  else
    Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
end;

function TW11TreeListRows.RowSubPartAt(Row, X, Y: Integer): Integer;
begin
  if (FList = nil) or (FList.FColumns.Count = 0) then
    Result := inherited RowSubPartAt(Row, X, Y)
  else if X >= FList.FColumns[0].Width - FList.FHOffset then
    { the chevron lies in the first column }
    Result := 0
  else
    Result := inherited RowSubPartAt(Row, X + FList.FHOffset, Y);
end;

procedure TW11TreeListRows.PaintRow(P: TW11Painter; Row: Integer; const R: TRect);
var
  Node: TW11TreeNode;
  C, X, W, Off, First: Integer;
  S: TW11State;
begin
  if (FList = nil) or (FList.FColumns.Count = 0) then
  begin
    inherited PaintRow(P, Row, R);
    Exit;
  end;
  Off := FList.FHOffset;
  First := FList.FColumns[0].Width;
  { the first column: the tree view's row (chevron, indent, icon, text), moved by the offset }
  P.Save;
  try
    P.ClipRect(Rect(R.Left, R.Top, First - Off, R.Bottom));
    P.MoveOrigin(-Off, 0);
    inherited PaintRow(P, Row, Rect(R.Left, R.Top, First, R.Bottom));
  finally
    P.Restore;
  end;
  { the other columns }
  Node := RowNode(Row);
  if Node = nil then Exit;
  S := RowState(Row);
  X := First - Off;
  for C := 1 to FList.FColumns.Count - 1 do
  begin
    W := FList.FColumns[C].Width;
    if (X < ClientWidth) and (X + W > 0) then
      FList.PaintCell(P, Node, C, Rect(X, R.Top, X + W, R.Bottom), S);
    Inc(X, W);
  end;
end;

{ ---- TW11TreeList ---- }

constructor TW11TreeList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FColumns := TW11TreeListColumns.Create(Self, TW11GridColumn);
  FCells := TStringList.Create;
  FCells.Sorted := True;
  FLines := TStringList.Create;
  TStringList(FLines).OnChange := LinesChanged;
  FHeaderHeight := 32;
  FHeader := CreateHeader;
  FHeader.Parent := Self;
  FHeader.Align := alTop;
  FHeader.Height := FHeaderHeight;
  FHeader.Columns := FColumns;
  FHeader.OnColumnClick := HeaderColumnClick;
  FRows := TW11TreeListRows.CreateFor(Self);
  FRows.Parent := Self;
  FRows.Align := alClient;
  FRows.OnExpanding := RowsExpanding;
  FRows.OnCollapsing := RowsCollapsing;
  FRows.OnNodeClick := RowsNodeClick;
  FHBar := TW11ScrollBar.Create(Self);
  FHBar.Kind := sbHorizontal;
  FHBar.Visible := False;
  FHBar.Parent := FRows;
  FHBar.OnChange := HBarChange;
  TabStop := False;
  Width := 480;
  Height := 260;
end;

destructor TW11TreeList.Destroy;
begin
  if FHeader <> nil then
    FHeader.Columns := nil;
  FColumns.Free;
  FColumns := nil;
  ClearCells;
  FCells.Free;
  FLines.Free;
  inherited Destroy;
end;

procedure TW11TreeList.Loaded;
begin
  inherited Loaded;
  FHeader.SystemFont := SystemFont;
  FRows.SystemFont := SystemFont;
  LoadLines;
end;

procedure TW11TreeList.CreateWnd;
begin
  inherited CreateWnd;
  UpdateScrollBars;
end;

procedure TW11TreeList.CMFontChanged(var Msg: TMessage);
begin
  inherited;
  if FHeader <> nil then FHeader.SystemFont := SystemFont;
  if FRows <> nil then FRows.SystemFont := SystemFont;
end;

procedure TW11TreeList.ScaleMetrics(M, D: Integer);
var
  I: Integer;
begin
  inherited ScaleMetrics(M, D);
  { the column widths are pixels; the header's height a 96 DPI size }
  FColumns.BeginUpdate;
  try
    for I := 0 to FColumns.Count - 1 do
      FColumns[I].Width := ScaleDpiValue(FColumns[I].Width, M, D);
  finally
    FColumns.EndUpdate;
  end;
  FHeader.Height := Scale(FHeaderHeight);
end;

procedure TW11TreeList.SetColumns(Value: TW11TreeListColumns);
begin
  FColumns.Assign(Value);
end;

procedure TW11TreeList.SetHeaderHeight(Value: Integer);
begin
  if Value < 16 then Value := 16;
  FHeaderHeight := Value;
  FHeader.Height := Scale(Value);
end;

procedure TW11TreeList.ColumnsChanged;
begin
  if (csDestroying in ComponentState) or (FHeader = nil) then Exit;
  FHeader.Invalidate;
  FRows.Invalidate;
  UpdateScrollBars;
end;

function TW11TreeList.ContentWidth: Integer;
begin
  Result := FHeader.ContentWidth;
end;

procedure TW11TreeList.UpdateScrollBars;
var
  BarW, View: Integer;
  HVisible: Boolean;
begin
  { the measures need the windows; CreateWnd and the rows' Resize come back here }
  if not HandleAllocated or (FRows = nil) or not FRows.HandleAllocated or (FColumns = nil) then Exit;
  BarW := FRows.VScroller.BarWidth;
  View := FRows.ClientWidth;
  HVisible := ContentWidth > View;
  FHBar.Visible := HVisible;
  if HVisible then
  begin
    FHBar.Max := ContentWidth;
    FHBar.PageSize := View;
    FHBar.SetBounds(0, FRows.ClientHeight - BarW, View - Ord(FRows.VScroller.Bar.Visible) * BarW, BarW);
    FHBar.BringToFront;
  end;
  SetHOffset(FHOffset);
end;

procedure TW11TreeList.SetHOffset(Value: Integer);
var
  M: Integer;
begin
  M := 0;
  if (FRows <> nil) and FRows.HandleAllocated then
    M := ContentWidth - FRows.ClientWidth;
  if Value > M then Value := M;
  if Value < 0 then Value := 0;
  FHBar.Position := Value;
  if Value = FHOffset then Exit;
  FHOffset := Value;
  FHeader.Offset := Value;
  FRows.Invalidate;
end;

procedure TW11TreeList.HBarChange(Sender: TObject);
begin
  SetHOffset(FHBar.Position);
end;

procedure TW11TreeList.HeaderColumnClick(Sender: TObject; ACol: Integer);
begin
  { sorting is the program's: without OnSort a header click does nothing }
  if not Assigned(FOnSort) then Exit;
  if ACol = FHeader.SortColumn then
    SortBy(ACol, not FHeader.SortAscending)
  else
    SortBy(ACol, True);
end;

procedure TW11TreeList.SortBy(ACol: Integer; Ascending: Boolean);
begin
  if (ACol < 0) or (ACol >= FColumns.Count) then Exit;
  FHeader.SetSort(ACol, Ascending);
  Sort(ACol, Ascending);
end;

procedure TW11TreeList.Sort(ACol: Integer; Ascending: Boolean);
var
  Handled: Boolean;
begin
  Handled := False;
  if Assigned(FOnSort) then
    FOnSort(Self, ACol, Ascending, Handled);
  FRows.Invalidate;
end;

function TW11TreeList.GetSortColumn: Integer;
begin
  Result := FHeader.SortColumn;
end;

function TW11TreeList.GetSortAscending: Boolean;
begin
  Result := FHeader.SortAscending;
end;

procedure TW11TreeList.Change;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TW11TreeList.RowsExpanding(Sender: TObject; Node: TW11TreeNode; var Allow: Boolean);
begin
  if Assigned(FOnExpanding) then
    FOnExpanding(Self, Node, Allow);
end;

procedure TW11TreeList.RowsCollapsing(Sender: TObject; Node: TW11TreeNode; var Allow: Boolean);
begin
  if Assigned(FOnCollapsing) then
    FOnCollapsing(Self, Node, Allow);
end;

procedure TW11TreeList.RowsNodeClick(Sender: TObject; Node: TW11TreeNode);
begin
  if Assigned(FOnNodeClick) then
    FOnNodeClick(Self, Node);
end;

function TW11TreeList.GetNodes: TW11TreeNodes;
begin
  Result := FRows.Nodes;
end;

function TW11TreeList.GetSelected: TW11TreeNode;
begin
  Result := FRows.Selected;
end;

procedure TW11TreeList.SetSelected(Value: TW11TreeNode);
begin
  FRows.Selected := Value;
end;

function TW11TreeList.GetEmptyText: string;
begin
  Result := FRows.EmptyText;
end;

procedure TW11TreeList.SetEmptyText(const Value: string);
begin
  FRows.EmptyText := Value;
end;

function TW11TreeList.GetItemHeight: Integer;
begin
  Result := FRows.ItemHeight;
end;

procedure TW11TreeList.SetItemHeight(Value: Integer);
begin
  FRows.ItemHeight := Value;
end;

procedure TW11TreeList.FullExpand;
begin
  FRows.FullExpand;
end;

procedure TW11TreeList.FullCollapse;
begin
  FRows.FullCollapse;
end;

procedure TW11TreeList.MakeVisible(Node: TW11TreeNode);
begin
  FRows.MakeVisible(Node);
end;

{ ---- the cells ---- }

function TW11TreeList.CellKey(Node: TW11TreeNode): string;
begin
  Result := IntToHex(NativeInt(Node), SizeOf(Pointer) * 2);
end;

procedure TW11TreeList.ClearCells;
var
  I: Integer;
begin
  for I := 0 to FCells.Count - 1 do
    FCells.Objects[I].Free;
  FCells.Clear;
end;

function TW11TreeList.GetCell(Node: TW11TreeNode; ACol: Integer): string;
var
  I: Integer;
  Values: TStrings;
begin
  Result := '';
  if (Node = nil) or (ACol < 1) then Exit;
  I := FCells.IndexOf(CellKey(Node));
  if I < 0 then Exit;
  Values := TStrings(FCells.Objects[I]);
  if ACol - 1 < Values.Count then
    Result := Values[ACol - 1];
end;

procedure TW11TreeList.SetCell(Node: TW11TreeNode; ACol: Integer; const Value: string);
var
  I: Integer;
  Values: TStrings;
begin
  if (Node = nil) or (ACol < 1) then Exit;
  I := FCells.IndexOf(CellKey(Node));
  if I < 0 then
    I := FCells.AddObject(CellKey(Node), TStringList.Create);
  Values := TStrings(FCells.Objects[I]);
  while Values.Count < ACol do
    Values.Add('');
  Values[ACol - 1] := Value;
  FRows.Invalidate;
end;

procedure TW11TreeList.PruneCells;
var
  Live: TStringList;
  I: Integer;

  procedure AddLive(Node: TW11TreeNode);
  var
    J: Integer;
  begin
    Live.Add(CellKey(Node));
    for J := 0 to Node.Count - 1 do
      AddLive(Node[J]);
  end;

begin
  if (FCells = nil) or (FCells.Count = 0) then Exit;
  Live := TStringList.Create;
  try
    for I := 0 to FRows.Nodes.Count - 1 do
      AddLive(FRows.Nodes[I]);
    Live.Sorted := True;
    for I := FCells.Count - 1 downto 0 do
      if Live.IndexOf(FCells[I]) < 0 then
      begin
        FCells.Objects[I].Free;
        FCells.Delete(I);
      end;
  finally
    Live.Free;
  end;
end;

function TW11TreeList.GetCellText(Node: TW11TreeNode; ACol: Integer): string;
begin
  if ACol = 0 then
    Result := Node.Text
  else
  begin
    Result := GetCell(Node, ACol);
    if Assigned(FOnGetCellText) then
      FOnGetCellText(Self, Node, ACol, Result);
  end;
end;

function TW11TreeList.CreateHeader: TW11ColumnHeader;
begin
  Result := TW11ColumnHeader.Create(Self);
end;

procedure TW11TreeList.PaintCell(P: TW11Painter; Node: TW11TreeNode; ACol: Integer; const R: TRect;
  State: TW11State);
const
  H: array[TAlignment] of TW11HAlign = (whLeft, whRight, whCenter);
begin
  P.Text(W11Wide(GetCellText(Node, ACol)), Rect(R.Left + Scale(12), R.Top, R.Right - Scale(12), R.Bottom),
    TextFont(txBody), W11TextColor(Palette^, State), H[FColumns[ACol].Alignment], wvCenter, [wtEllipsis]);
end;

{ ---- Lines ---- }

procedure TW11TreeList.SetLines(Value: TStrings);
begin
  FLines.Assign(Value);
end;

procedure TW11TreeList.LinesChanged(Sender: TObject);
begin
  if not (csLoading in ComponentState) then
    LoadLines;
end;

procedure TW11TreeList.LoadLines;
var
  CellRows: TList;
  Stripped: TStringList;
  I, P, Next: Integer;
  S, Lead, Rest, Part: string;
  Parts: TStringList;
  K: Integer;

  procedure TakeCells(Node: TW11TreeNode);
  var
    J: Integer;
    Values: TStrings;
  begin
    if K < CellRows.Count then
    begin
      Values := TStrings(CellRows[K]);
      for J := 0 to Values.Count - 1 do
        SetCell(Node, J + 1, Values[J]);
    end;
    Inc(K);
    for J := 0 to Node.Count - 1 do
      TakeCells(Node[J]);
  end;

begin
  CellRows := TList.Create;
  Stripped := TStringList.Create;
  try
    { the tree view's lines ("Text|Icon"), the cells of each kept in its order }
    for I := 0 to FLines.Count - 1 do
    begin
      S := FLines[I];
      if Trim(S) = '' then Continue;
      P := 1;
      while (P <= Length(S)) and CharInSet(S[P], [#9, ' ']) do
        Inc(P);
      Lead := Copy(S, 1, P - 1);
      Rest := Copy(S, P, MaxInt);
      Parts := TStringList.Create;
      repeat
        Next := Pos('|', Rest);
        if Next = 0 then
        begin
          Part := Rest;
          Rest := '';
        end
        else
        begin
          Part := Copy(Rest, 1, Next - 1);
          Delete(Rest, 1, Next);
        end;
        Parts.Add(Trim(Part));
      until Next = 0;
      S := Lead + Parts[0];
      if (Parts.Count > 1) and (Parts[1] <> '') then
        S := S + '|' + Parts[1];
      Stripped.Add(S);
      { the cells: what follows the icon }
      Parts.Delete(0);
      if Parts.Count > 0 then Parts.Delete(0);
      CellRows.Add(Parts);
    end;
    ClearCells;
    FRows.Lines.Assign(Stripped);
    { the tree view made a node a line, in this order }
    K := 0;
    for I := 0 to FRows.Nodes.Count - 1 do
      TakeCells(FRows.Nodes[I]);
  finally
    for I := 0 to CellRows.Count - 1 do
      TObject(CellRows[I]).Free;
    CellRows.Free;
    Stripped.Free;
  end;
end;

end.
