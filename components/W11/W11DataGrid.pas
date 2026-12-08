{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11DataGrid;

{ TW11DataGrid: a data grid in the look of the Windows Community Toolkit's
  DataGrid.

  * A header row, TW11ColumnHeader (the tree list's too): the columns'
    captions, a click sorts by the column (again: the other way), a drag of a
    header's right edge sizes the column.
  * Rows: hover, the current row with the selection's ground and the accent
    pill (W11DrawRowGround, as the list view), alternate rows and grid lines
    if wanted; the current cell, moved by the arrows, Home, End, PgUp, PgDn
    (with Ctrl: the first / last row).
  * Scrolling both ways: the vertical one with a TW11Scroller (smooth, the
    wheel), the horizontal one with a TW11ScrollBar of its own (Shift and the
    wheel), both overlay bars over the rows.
  * Editing a cell in place: F2, Enter, a double click or typing open a
    TW11TextBox over the cell; Enter commits, Esc cancels, leaving the cell
    commits.
  * The data: in the grid (Columns, RowCount, Cells[Col, Row], AddRow), or
    virtual: OnGetCellText gives the text of a cell, OnSetCellText takes an
    edited one.

  Extending: override GetCellText / SetCellText for another store,
  PaintCell for cells of one's own, CreateHeader for headers of one's own (a
  TW11ColumnHeader descendant: its PaintColumn), CanEdit for cells that
  cannot be edited, Sort for another order. }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, W11Paint, W11Theme, W11Visuals, W11Controls,
  W11Scroll, W11Edits;

type
  TW11DataGrid = class;

  TW11GridColumn = class(TCollectionItem)
  private
    FCaption: string;
    FWidth: Integer;
    FAlignment: TAlignment;
    FReadOnly: Boolean;
    procedure SetCaption(const Value: string);
    procedure SetWidth(Value: Integer);
    procedure SetAlignment(Value: TAlignment);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(Collection: TCollection); override;
    procedure Assign(Source: TPersistent); override;
  published
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    property Caption: string read FCaption write SetCaption;
    { The column's cells cannot be edited. }
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
    { In pixels at the form's DPI (scaled with it). }
    property Width: Integer read FWidth write SetWidth default 120;
  end;

  TW11GridColumns = class(TOwnedCollection)
  private
    function GetItem(Index: Integer): TW11GridColumn;
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    function Add: TW11GridColumn;
    property Items[Index: Integer]: TW11GridColumn read GetItem; default;
  end;

  TW11GridLines = (glNone, glHorizontal, glVertical, glBoth);

  { the grid's own cells: a row of texts, the rows }
  TW11GridRow = array of string;
  TW11GridRows = array of TW11GridRow;

  TW11CellTextEvent = procedure(Sender: TObject; ACol, ARow: Integer; var Text: string) of object;
  TW11SetCellTextEvent = procedure(Sender: TObject; ACol, ARow: Integer; const Text: string) of object;
  TW11CellEvent = procedure(Sender: TObject; ACol, ARow: Integer) of object;
  TW11GridSortEvent = procedure(Sender: TObject; ACol: Integer; Ascending: Boolean;
    var Handled: Boolean) of object;

  TW11HeaderColumnEvent = procedure(Sender: TObject; ACol: Integer) of object;

  { A header row over Columns, scrolled by Offset: a column's part is
    MakePart(Col, 0), the edge that sizes it MakePart(Col, 1). }
  TW11ColumnHeader = class(TW11Control)
  private
    FColumns: TW11GridColumns;
    FOffset: Integer;
    FSortCol: Integer;
    FSortAscending: Boolean;
    FResizeCol, FResizeX, FResizeWidth: Integer;
    FOnColumnClick: TW11HeaderColumnEvent;
    procedure SetOffset(Value: Integer);
    procedure SetColumns(Value: TW11GridColumns);
  protected
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure PaintContent(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    { Draws column ACol's header in R: the hover fill, the caption in the
      column's alignment, the sort glyph, the separator at its right edge. }
    procedure PaintColumn(P: TW11Painter; ACol: Integer; const R: TRect; State: TW11State); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    { The left edge of a column in the content, all the columns' width. }
    function ColumnLeft(ACol: Integer): Integer;
    function ContentWidth: Integer;
    { A column's header in the client area, scrolled; the column at X (-1: none). }
    function ColumnRect(ACol: Integer): TRect;
    function ColumnAt(X: Integer): Integer;
    { Shows ACol (-1: none) as the sort column, in the given direction. }
    procedure SetSort(ACol: Integer; Ascending: Boolean);
    property Columns: TW11GridColumns read FColumns write SetColumns;
    property Offset: Integer read FOffset write SetOffset;
    property SortColumn: Integer read FSortCol;
    property SortAscending: Boolean read FSortAscending;
    property OnColumnClick: TW11HeaderColumnEvent read FOnColumnClick write FOnColumnClick;
    { The owner's (the grid's, the tree list's) choice of the type ramp or its Font. }
    property SystemFont;
  end;

  TW11DataGrid = class(TW11Control)
  private
    FColumns: TW11GridColumns;
    FCells: TW11GridRows;
    FRowCount: Integer;
    FScroller: TW11Scroller;
    FHBar: TW11ScrollBar;
    FHOffset: Integer;
    FCol, FRow: Integer;
    FSortCol: Integer;
    FSortAscending: Boolean;
    FRowHeight: Integer;
    FHeaderHeight: Integer;
    FGridLines: TW11GridLines;
    FAlternatingRows: Boolean;
    FReadOnly: Boolean;
    FEditor: TW11TextBox;
    FEditing: Boolean;
    FEditCol, FEditRow: Integer;
    FHeader: TW11ColumnHeader;
    FDownX: Integer;
    FOnGetCellText: TW11CellTextEvent;
    FOnSetCellText: TW11SetCellTextEvent;
    FOnCellEdited: TW11CellEvent;
    FOnSelectCell: TW11CellEvent;
    FOnSort: TW11GridSortEvent;
    procedure SetColumns(Value: TW11GridColumns);
    procedure SetRowCount(Value: Integer);
    procedure SetRowHeight(Value: Integer);
    procedure SetHeaderHeight(Value: Integer);
    procedure SetGridLines(Value: TW11GridLines);
    procedure SetAlternatingRows(Value: Boolean);
    function GetCell(ACol, ARow: Integer): string;
    procedure SetCell(ACol, ARow: Integer; const Value: string);
    procedure ScrollerScrolled(Sender: TObject);
    procedure HBarChange(Sender: TObject);
    procedure SetHOffset(Value: Integer);
    procedure HeaderClick(Sender: TObject; ACol: Integer);
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure CreateWnd; override;
    procedure Loaded; override;
    procedure Resize; override;
    procedure ScaleMetrics(M, D: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure DblClick; override;
    procedure PaintSurface(P: TW11Painter); override;
    procedure PaintFocus(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;

    { ---- for descendants ---- }

    { The text of a cell: OnGetCellText's, else the grid's own. }
    function GetCellText(ACol, ARow: Integer): string; virtual;
    { An edited text: OnSetCellText takes it, else the grid keeps it. }
    procedure SetCellText(ACol, ARow: Integer; const Text: string); virtual;
    { True when the cell can be edited: neither the grid nor its column is ReadOnly. }
    function CanEdit(ACol, ARow: Integer): Boolean; virtual;
    { Draws a cell's content in R (its row's ground is drawn already). }
    procedure PaintCell(P: TW11Painter; ACol, ARow: Integer; const R: TRect; State: TW11State); virtual;
    { The header row over the columns, made once by the constructor: a
      TW11ColumnHeader descendant for headers of one's own (its PaintColumn). }
    function CreateHeader: TW11ColumnHeader; virtual;

    { Sorts the rows by column ACol: OnSort first; else, unless the grid is
      virtual (OnGetCellText), its own rows - as numbers when both cells are,
      else as text. }
    procedure Sort(ACol: Integer; Ascending: Boolean); virtual;
    { The columns changed. }
    procedure ColumnsChanged; virtual;
    { The current cell changed: OnSelectCell. }
    procedure SelectCell; virtual;
    { Sizes and places the scroll bars for the content and the client area. }
    procedure UpdateScrollBars;
    { The height of a row and of the header, in pixels. }
    function RowHeightPx: Integer;
    function HeaderHeightPx: Integer;
    { The width of all the columns; the left edge of a column in the content. }
    function ContentWidth: Integer;
    function ColumnLeft(ACol: Integer): Integer;
    { The column at X and the row at Y of the client area, or -1. }
    function ColAt(X: Integer): Integer;
    function RowAtY(Y: Integer): Integer;
    { A cell's and a header's rectangle in the client area, scrolled. }
    function CellRect(ACol, ARow: Integer): TRect;
    function HeaderRect(ACol: Integer): TRect;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { A row at the end with Values in its cells; returns its index. }
    function AddRow(const Values: array of string): Integer;
    procedure DeleteRow(ARow: Integer);
    { No rows (the columns stay). }
    procedure Clear;
    { Makes (ACol, ARow) the current cell and scrolls it into view. }
    procedure SetCurrentCell(ACol, ARow: Integer);
    procedure EnsureCellVisible(ACol, ARow: Integer);
    { Sorts by column ACol (the header shows it), as a click on its header does. }
    procedure SortBy(ACol: Integer; Ascending: Boolean);
    { Opens the current cell's editor (Text: its starting text, else the cell's). }
    procedure BeginEdit; overload;
    procedure BeginEdit(const Text: string); overload;
    { Closes the editor, keeping its text when Commit. }
    procedure EndEdit(Commit: Boolean);
    function Editing: Boolean;
    property Cells[ACol, ARow: Integer]: string read GetCell write SetCell;
    { The current cell. }
    property Col: Integer read FCol;
    property Row: Integer read FRow;
    property SortColumn: Integer read FSortCol;
    property SortAscending: Boolean read FSortAscending;
    { The header row (a child control): its PaintColumn draws the headers. }
    property Header: TW11ColumnHeader read FHeader;
  published
    property AlternatingRows: Boolean read FAlternatingRows write SetAlternatingRows default False;
    property Columns: TW11GridColumns read FColumns write SetColumns;
    property GridLines: TW11GridLines read FGridLines write SetGridLines default glHorizontal;
    { At 96 DPI. }
    property HeaderHeight: Integer read FHeaderHeight write SetHeaderHeight default 32;
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
    property RowCount: Integer read FRowCount write SetRowCount default 0;
    { At 96 DPI. }
    property RowHeight: Integer read FRowHeight write SetRowHeight default 36;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnCellEdited: TW11CellEvent read FOnCellEdited write FOnCellEdited;
    property OnDblClick;
    { The text of a cell of a virtual grid. }
    property OnGetCellText: TW11CellTextEvent read FOnGetCellText write FOnGetCellText;
    property OnKeyDown;
    property OnSelectCell: TW11CellEvent read FOnSelectCell write FOnSelectCell;
    { An edited cell's text, for a virtual grid. }
    property OnSetCellText: TW11SetCellTextEvent read FOnSetCellText write FOnSetCellText;
    { A click on a header: set Handled when the rows were sorted here. }
    property OnSort: TW11GridSortEvent read FOnSort write FOnSort;
  end;

implementation

uses SysUtils, W11Collections, W11Compat;

type
  { the cell editor: a text box that hands Enter, Esc and the lost focus to the grid }
  TW11CellEditor = class(TW11TextBox)
  private
    FGrid: TW11DataGrid;
  protected
    procedure EditKeyDown(var Key: Word; Shift: TShiftState); override;
    procedure EditFocusChanged; override;
  end;

procedure TW11CellEditor.EditKeyDown(var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_RETURN: FGrid.EndEdit(True);
    VK_ESCAPE: FGrid.EndEdit(False);
  else
    inherited EditKeyDown(Key, Shift);
    Exit;
  end;
  Key := 0;
end;

procedure TW11CellEditor.EditFocusChanged;
begin
  inherited EditFocusChanged;
  { leaving the cell keeps what was typed }
  if not EditFocused and (FGrid <> nil) and FGrid.Editing then
    FGrid.EndEdit(True);
end;

{ ---- TW11GridColumn, TW11GridColumns ---- }

constructor TW11GridColumn.Create(Collection: TCollection);
begin
  inherited Create(Collection);
  FWidth := 120;
end;

procedure TW11GridColumn.Assign(Source: TPersistent);
begin
  if Source is TW11GridColumn then
  begin
    FCaption := TW11GridColumn(Source).Caption;
    FWidth := TW11GridColumn(Source).Width;
    FAlignment := TW11GridColumn(Source).Alignment;
    FReadOnly := TW11GridColumn(Source).ReadOnly;
    Changed(True);
  end
  else
    inherited Assign(Source);
end;

function TW11GridColumn.GetDisplayName: string;
begin
  Result := FCaption;
  if Result = '' then
    Result := inherited GetDisplayName;
end;

procedure TW11GridColumn.SetCaption(const Value: string);
begin
  FCaption := Value;
  Changed(False);
end;

procedure TW11GridColumn.SetWidth(Value: Integer);
begin
  if Value < 8 then Value := 8;
  FWidth := Value;
  Changed(True);
end;

procedure TW11GridColumn.SetAlignment(Value: TAlignment);
begin
  FAlignment := Value;
  Changed(False);
end;

function TW11GridColumns.Add: TW11GridColumn;
begin
  Result := TW11GridColumn(inherited Add);
end;

function TW11GridColumns.GetItem(Index: Integer): TW11GridColumn;
begin
  Result := TW11GridColumn(inherited Items[Index]);
end;

procedure TW11GridColumns.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TW11DataGrid then
    TW11DataGrid(Owner).ColumnsChanged;
end;

{ ---- TW11ColumnHeader ---- }

constructor TW11ColumnHeader.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSortCol := -1;
  FSortAscending := True;
  FResizeCol := -1;
  TabStop := False;
  Height := 32;
end;

procedure TW11ColumnHeader.SetColumns(Value: TW11GridColumns);
begin
  FColumns := Value;
  Invalidate;
end;

procedure TW11ColumnHeader.SetOffset(Value: Integer);
begin
  if Value = FOffset then Exit;
  FOffset := Value;
  Invalidate;
end;

procedure TW11ColumnHeader.SetSort(ACol: Integer; Ascending: Boolean);
begin
  FSortCol := ACol;
  FSortAscending := Ascending;
  Invalidate;
end;

function TW11ColumnHeader.ColumnLeft(ACol: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to ACol - 1 do
    Inc(Result, FColumns[I].Width);
end;

function TW11ColumnHeader.ContentWidth: Integer;
begin
  if FColumns = nil then
    Result := 0
  else
    Result := ColumnLeft(FColumns.Count);
end;

function TW11ColumnHeader.ColumnRect(ACol: Integer): TRect;
var
  X: Integer;
begin
  X := ColumnLeft(ACol) - FOffset;
  Result := Rect(X, 0, X + FColumns[ACol].Width, ClientHeight);
end;

function TW11ColumnHeader.ColumnAt(X: Integer): Integer;
var
  I, L: Integer;
begin
  Result := -1;
  if FColumns = nil then Exit;
  L := -FOffset;
  for I := 0 to FColumns.Count - 1 do
  begin
    if (X >= L) and (X < L + FColumns[I].Width) then
    begin
      Result := I;
      Exit;
    end;
    Inc(L, FColumns[I].Width);
  end;
end;

function TW11ColumnHeader.PartAt(X, Y: Integer): Integer;
var
  C: Integer;
  R: TRect;
begin
  Result := W11NoPart;
  if not PtInRect(ClientRect, Point(X, Y)) then Exit;
  C := ColumnAt(X);
  if C < 0 then Exit;
  R := ColumnRect(C);
  { the edge between two headers sizes the column at its left }
  if X >= R.Right - Scale(4) then
    Result := MakePart(C, 1)
  else if (X < R.Left + Scale(4)) and (C > 0) then
    Result := MakePart(C - 1, 1)
  else
    Result := MakePart(C, 0);
end;

procedure TW11ColumnHeader.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if (Button = mbLeft) and (PressedPart <> W11NoPart) and (PartSub(PressedPart) = 1) then
  begin
    FResizeCol := PartIndex(PressedPart);
    FResizeX := X;
    FResizeWidth := FColumns[FResizeCol].Width;
  end;
end;

procedure TW11ColumnHeader.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  W: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  if (FResizeCol >= 0) and (ssLeft in Shift) then
  begin
    W := FResizeWidth + X - FResizeX;
    if W < Scale(24) then W := Scale(24);
    FColumns[FResizeCol].Width := W;
  end;
  if (FResizeCol >= 0) or ((HotPart <> W11NoPart) and (PartSub(HotPart) = 1)) then
    Cursor := crHSplit
  else
    Cursor := crDefault;
end;

procedure TW11ColumnHeader.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FResizeCol := -1;
  inherited MouseUp(Button, Shift, X, Y);
end;

procedure TW11ColumnHeader.PartClick(Part: Integer);
begin
  if (PartIndex(Part) < 0) or (PartSub(Part) = 1) then Exit;
  if Assigned(FOnColumnClick) then
    FOnColumnClick(Self, PartIndex(Part));
end;

procedure TW11ColumnHeader.PaintColumn(P: TW11Painter; ACol: Integer; const R: TRect; State: TW11State);
const
  H: array[TAlignment] of TW11HAlign = (whLeft, whRight, whCenter);
var
  Pal: PW11Palette;
  T: TRect;
  Glyph: TW11Icon;
begin
  Pal := Palette;
  if State in [wsHover, wsPressed] then
    P.FillRect(R, W11ButtonColors(Pal^, bkSubtle, State).Fill);
  T := Rect(R.Left + Scale(12), R.Top, R.Right - Scale(12), R.Bottom);
  if ACol = FSortCol then
  begin
    if FSortAscending then Glyph := icoChevronUp else Glyph := icoChevronDown;
    P.Glyph(Glyph, Rect(T.Right - Scale(12), R.Top, T.Right, R.Bottom), Scale(8), Pal.TextSecondary);
    Dec(T.Right, Scale(16));
  end;
  P.Text(W11Wide(FColumns[ACol].Caption), T, TextFont(txBodyStrong), W11TextColor(Pal^, State),
    H[FColumns[ACol].Alignment], wvCenter, [wtEllipsis]);
  { the separator that marks the edge to drag }
  P.Line(R.Right - 0.5, R.Top + ScaleF(8), R.Right - 0.5, R.Bottom - ScaleF(8), 1, Pal.Divider);
end;

procedure TW11ColumnHeader.PaintContent(P: TW11Painter);
var
  C: Integer;
  R: TRect;
  S: TW11State;
begin
  if FColumns <> nil then
    for C := 0 to FColumns.Count - 1 do
    begin
      R := ColumnRect(C);
      if (R.Right < 0) or (R.Left > ClientWidth) then Continue;
      if not Enabled then
        S := wsDisabled
      else if HotPart = MakePart(C, 0) then
        S := PartState(HotPart)
      else
        S := wsRest;
      PaintColumn(P, C, R, S);
    end;
  P.Line(0, ClientHeight - 0.5, ClientWidth, ClientHeight - 0.5, 1, Palette.Divider);
end;

{ ---- TW11DataGrid ---- }

constructor TW11DataGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FColumns := TW11GridColumns.Create(Self, TW11GridColumn);
  FScroller := TW11Scroller.Create(Self, ScrollerScrolled);
  FHBar := TW11ScrollBar.Create(Self);
  FHBar.Kind := sbHorizontal;
  FHBar.Visible := False;
  FHBar.Parent := Self;
  FHBar.OnChange := HBarChange;
  FHeader := CreateHeader;
  FHeader.Parent := Self;
  FHeader.Columns := FColumns;
  FHeader.OnColumnClick := HeaderClick;
  FRowHeight := 36;
  FHeaderHeight := 32;
  FGridLines := glHorizontal;
  FSortCol := -1;
  FSortAscending := True;
  FCol := 0;
  FRow := -1;
  TabStop := True;
  Width := 480;
  Height := 260;
end;

destructor TW11DataGrid.Destroy;
begin
  FScroller.Free;
  FColumns.Free;
  FColumns := nil;
  inherited Destroy;
end;

procedure TW11DataGrid.CreateWnd;
begin
  inherited CreateWnd;
  UpdateScrollBars;
end;

procedure TW11DataGrid.Loaded;
begin
  inherited Loaded;
  FHeader.SystemFont := SystemFont;
end;

procedure TW11DataGrid.Resize;
begin
  inherited Resize;
  UpdateScrollBars;
end;

procedure TW11DataGrid.ScaleMetrics(M, D: Integer);
var
  I: Integer;
begin
  inherited ScaleMetrics(M, D);
  { the column widths are pixels; the row and header heights 96 DPI sizes }
  for I := 0 to FColumns.Count - 1 do
    FColumns[I].FWidth := ScaleDpiValue(FColumns[I].FWidth, M, D);
  UpdateScrollBars;
end;

procedure TW11DataGrid.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  Msg.Result := Msg.Result or DLGC_WANTARROWS or DLGC_WANTCHARS;
end;

procedure TW11DataGrid.SetColumns(Value: TW11GridColumns);
begin
  FColumns.Assign(Value);
end;

procedure TW11DataGrid.ColumnsChanged;
begin
  if (FColumns = nil) or (csDestroying in ComponentState) then Exit;
  if FCol >= FColumns.Count then FCol := FColumns.Count - 1;
  if FCol < 0 then FCol := 0;
  UpdateScrollBars;
  InvalidateTree;
end;

procedure TW11DataGrid.SetRowCount(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FRowCount := Value;
  SetLength(FCells, Value);
  if FRow >= Value then FRow := Value - 1;
  UpdateScrollBars;
  InvalidateTree;
end;

procedure TW11DataGrid.SetRowHeight(Value: Integer);
begin
  if Value < 16 then Value := 16;
  FRowHeight := Value;
  UpdateScrollBars;
  InvalidateTree;
end;

procedure TW11DataGrid.SetHeaderHeight(Value: Integer);
begin
  if Value < 16 then Value := 16;
  FHeaderHeight := Value;
  UpdateScrollBars;
  InvalidateTree;
end;

procedure TW11DataGrid.SetGridLines(Value: TW11GridLines);
begin
  FGridLines := Value;
  InvalidateTree;
end;

procedure TW11DataGrid.SetAlternatingRows(Value: Boolean);
begin
  FAlternatingRows := Value;
  InvalidateTree;
end;

function TW11DataGrid.GetCell(ACol, ARow: Integer): string;
begin
  Result := '';
  if (ARow >= 0) and (ARow < Length(FCells)) and (ACol >= 0) and (ACol < Length(FCells[ARow])) then
    Result := FCells[ARow][ACol];
end;

procedure TW11DataGrid.SetCell(ACol, ARow: Integer; const Value: string);
begin
  if (ARow < 0) or (ACol < 0) then Exit;
  if ARow >= FRowCount then SetRowCount(ARow + 1);
  if ACol >= Length(FCells[ARow]) then
    SetLength(FCells[ARow], ACol + 1);
  FCells[ARow][ACol] := Value;
  InvalidateTree;
end;

function TW11DataGrid.AddRow(const Values: array of string): Integer;
var
  I: Integer;
begin
  Result := FRowCount;
  SetRowCount(FRowCount + 1);
  SetLength(FCells[Result], Length(Values));
  for I := 0 to High(Values) do
    FCells[Result][I] := Values[I];
end;

procedure TW11DataGrid.DeleteRow(ARow: Integer);
var
  I: Integer;
begin
  if (ARow < 0) or (ARow >= FRowCount) then Exit;
  for I := ARow to FRowCount - 2 do
    FCells[I] := FCells[I + 1];
  SetRowCount(FRowCount - 1);
end;

procedure TW11DataGrid.Clear;
begin
  FCells := nil;
  SetRowCount(0);
end;

function TW11DataGrid.GetCellText(ACol, ARow: Integer): string;
begin
  Result := GetCell(ACol, ARow);
  if Assigned(FOnGetCellText) then
    FOnGetCellText(Self, ACol, ARow, Result);
end;

procedure TW11DataGrid.SetCellText(ACol, ARow: Integer; const Text: string);
begin
  if Assigned(FOnSetCellText) then
    FOnSetCellText(Self, ACol, ARow, Text)
  else
    SetCell(ACol, ARow, Text);
end;

function TW11DataGrid.CanEdit(ACol, ARow: Integer): Boolean;
begin
  Result := not FReadOnly and (ACol >= 0) and (ACol < FColumns.Count) and not FColumns[ACol].ReadOnly and
    (ARow >= 0) and (ARow < FRowCount);
end;

{ ---- geometry ---- }

function TW11DataGrid.RowHeightPx: Integer;
begin
  Result := Scale(FRowHeight);
end;

function TW11DataGrid.HeaderHeightPx: Integer;
begin
  Result := Scale(FHeaderHeight);
end;

function TW11DataGrid.ContentWidth: Integer;
begin
  Result := ColumnLeft(FColumns.Count);
end;

function TW11DataGrid.ColumnLeft(ACol: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to ACol - 1 do
    Inc(Result, FColumns[I].Width);
end;

function TW11DataGrid.ColAt(X: Integer): Integer;
var
  L: Integer;
begin
  L := -FHOffset;
  for Result := 0 to FColumns.Count - 1 do
  begin
    if (X >= L) and (X < L + FColumns[Result].Width) then Exit;
    Inc(L, FColumns[Result].Width);
  end;
  Result := -1;
end;

function TW11DataGrid.RowAtY(Y: Integer): Integer;
begin
  Result := -1;
  Y := Y - HeaderHeightPx + FScroller.Offset;
  if Y < 0 then Exit;
  Result := Y div RowHeightPx;
  if Result >= FRowCount then Result := -1;
end;

function TW11DataGrid.CellRect(ACol, ARow: Integer): TRect;
var
  X, Y: Integer;
begin
  X := ColumnLeft(ACol) - FHOffset;
  Y := HeaderHeightPx + ARow * RowHeightPx - FScroller.Offset;
  Result := Rect(X, Y, X + FColumns[ACol].Width, Y + RowHeightPx);
end;

function TW11DataGrid.HeaderRect(ACol: Integer): TRect;
var
  X: Integer;
begin
  X := ColumnLeft(ACol) - FHOffset;
  Result := Rect(X, 0, X + FColumns[ACol].Width, HeaderHeightPx);
end;

{ ---- scrolling ---- }

procedure TW11DataGrid.UpdateScrollBars;
var
  BarW, View: Integer;
  HVisible: Boolean;
begin
  { the client size needs the window; CreateWnd comes back here }
  if not HandleAllocated or (FColumns = nil) then Exit;
  BarW := FScroller.BarWidth;
  FHeader.SetBounds(0, 0, ClientWidth, HeaderHeightPx);
  HVisible := ContentWidth > ClientWidth;
  View := ClientHeight - HeaderHeightPx;
  if View < 1 then View := 1;
  { the last row clear of the horizontal bar }
  FScroller.Update(FRowCount * RowHeightPx + Ord(HVisible) * BarW, View);
  if FScroller.Bar.Visible then
    FScroller.Bar.SetBounds(ClientWidth - BarW, HeaderHeightPx, BarW, View - Ord(HVisible) * BarW);
  FHBar.Visible := HVisible;
  if HVisible then
  begin
    FHBar.Max := ContentWidth;
    FHBar.PageSize := ClientWidth;
    FHBar.SetBounds(0, ClientHeight - BarW, ClientWidth - Ord(FScroller.Bar.Visible) * BarW, BarW);
    FHBar.BringToFront;
  end;
  SetHOffset(FHOffset);
end;

procedure TW11DataGrid.SetHOffset(Value: Integer);
var
  M: Integer;
begin
  M := 0;
  if HandleAllocated then M := ContentWidth - ClientWidth;
  if Value > M then Value := M;
  if Value < 0 then Value := 0;
  FHBar.Position := Value;
  FHeader.Offset := Value;
  if Value = FHOffset then Exit;
  FHOffset := Value;
  if FEditing then EndEdit(True);
  InvalidateTree;
end;

procedure TW11DataGrid.HBarChange(Sender: TObject);
begin
  SetHOffset(FHBar.Position);
end;

procedure TW11DataGrid.ScrollerScrolled(Sender: TObject);
begin
  if FEditing then EndEdit(True);
  InvalidateTree;
end;

procedure TW11DataGrid.EnsureCellVisible(ACol, ARow: Integer);
var
  L, R: Integer;
begin
  if not HandleAllocated then Exit;
  if (ARow >= 0) and (ARow < FRowCount) then
    FScroller.EnsureVisible(ARow * RowHeightPx, (ARow + 1) * RowHeightPx);
  if (ACol >= 0) and (ACol < FColumns.Count) then
  begin
    L := ColumnLeft(ACol);
    R := L + FColumns[ACol].Width;
    if L < FHOffset then
      SetHOffset(L)
    else if R > FHOffset + ClientWidth - FScroller.BarWidth then
      SetHOffset(R - ClientWidth + FScroller.BarWidth);
  end;
end;

function TW11DataGrid.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
  if Result then Exit;
  if ssShift in Shift then
  begin
    SetHOffset(FHOffset - MulDiv(WheelDelta, Scale(48), WHEEL_DELTA));
    Result := True;
  end
  else
    Result := FScroller.Wheel(WheelDelta);
end;

{ ---- the current cell, the keyboard ---- }

procedure TW11DataGrid.SelectCell;
begin
  if Assigned(FOnSelectCell) then
    FOnSelectCell(Self, FCol, FRow);
end;

procedure TW11DataGrid.SetCurrentCell(ACol, ARow: Integer);
begin
  if FColumns.Count = 0 then Exit;
  if ACol >= FColumns.Count then ACol := FColumns.Count - 1;
  if ACol < 0 then ACol := 0;
  if ARow >= FRowCount then ARow := FRowCount - 1;
  if ARow < 0 then ARow := 0;
  if FRowCount = 0 then ARow := -1;
  EnsureCellVisible(ACol, ARow);
  if (ACol = FCol) and (ARow = FRow) then Exit;
  FCol := ACol;
  FRow := ARow;
  InvalidateTree;
  SelectCell;
end;

procedure TW11DataGrid.KeyDown(var Key: Word; Shift: TShiftState);
var
  Page: Integer;
begin
  inherited KeyDown(Key, Shift);
  Page := (ClientHeight - HeaderHeightPx) div RowHeightPx - 1;
  if Page < 1 then Page := 1;
  case Key of
    VK_UP: SetCurrentCell(FCol, FRow - 1);
    VK_DOWN: SetCurrentCell(FCol, FRow + 1);
    VK_LEFT: SetCurrentCell(FCol - 1, FRow);
    VK_RIGHT: SetCurrentCell(FCol + 1, FRow);
    VK_PRIOR: SetCurrentCell(FCol, FRow - Page);
    VK_NEXT: SetCurrentCell(FCol, FRow + Page);
    VK_HOME:
      if ssCtrl in Shift then SetCurrentCell(FCol, 0) else SetCurrentCell(0, FRow);
    VK_END:
      if ssCtrl in Shift then SetCurrentCell(FCol, FRowCount - 1) else SetCurrentCell(FColumns.Count - 1, FRow);
    VK_F2, VK_RETURN: BeginEdit;
  else
    Exit;
  end;
  Key := 0;
end;

procedure TW11DataGrid.KeyPress(var Key: Char);
begin
  inherited KeyPress(Key);
  { typing starts an edit with what was typed }
  if (Key >= ' ') and not FEditing and CanEdit(FCol, FRow) then
  begin
    BeginEdit(Key);
    Key := #0;
  end;
end;

{ ---- editing ---- }

function TW11DataGrid.Editing: Boolean;
begin
  Result := FEditing;
end;

procedure TW11DataGrid.BeginEdit;
begin
  if (FRow >= 0) and (FCol >= 0) and (FCol < FColumns.Count) then
    BeginEdit(GetCellText(FCol, FRow));
end;

procedure TW11DataGrid.BeginEdit(const Text: string);
var
  R: TRect;
begin
  if FEditing or not CanEdit(FCol, FRow) or not HandleAllocated then Exit;
  EnsureCellVisible(FCol, FRow);
  R := CellRect(FCol, FRow);
  if FEditor = nil then
  begin
    FEditor := TW11CellEditor.Create(Self);
    TW11CellEditor(FEditor).FGrid := Self;
    FEditor.Parent := Self;
  end;
  FEditCol := FCol;
  FEditRow := FRow;
  FEditing := True;
  FEditor.SetBounds(R.Left + Scale(2), R.Top + Scale(2), R.Right - R.Left - Scale(4), R.Bottom - R.Top - Scale(4));
  FEditor.Text := Text;
  FEditor.Visible := True;
  FEditor.BringToFront;
  FEditor.SetFocus;
  FEditor.SelectAll;
end;

procedure TW11DataGrid.EndEdit(Commit: Boolean);
var
  S: string;
begin
  if not FEditing then Exit;
  FEditing := False;
  S := FEditor.Text;
  FEditor.Visible := False;
  if Commit and (S <> GetCellText(FEditCol, FEditRow)) then
  begin
    SetCellText(FEditCol, FEditRow, S);
    if Assigned(FOnCellEdited) then
      FOnCellEdited(Self, FEditCol, FEditRow);
  end;
  if CanFocus then
    SetFocus;
  InvalidateTree;
end;

{ ---- sorting ---- }

var
  SortGrid: TW11DataGrid;
  SortColumnIndex: Integer;
  SortUp: Boolean;

{ Two rows by the sort column: as numbers when both cells are numbers, else as
  text; equal rows keep their order (the row index decides). }
function CompareRows(Item1, Item2: Pointer): Integer;
var
  A, B: string;
  X, Y: Double;
begin
  A := SortGrid.GetCell(SortColumnIndex, Integer(Item1));
  B := SortGrid.GetCell(SortColumnIndex, Integer(Item2));
  if TryStrToFloat(A, X) and TryStrToFloat(B, Y) then
  begin
    if X < Y then Result := -1 else if X > Y then Result := 1 else Result := 0;
  end
  else
    Result := AnsiCompareText(A, B);
  if not SortUp then Result := -Result;
  if Result = 0 then
    Result := Integer(Item1) - Integer(Item2);
end;

procedure TW11DataGrid.Sort(ACol: Integer; Ascending: Boolean);
var
  Handled: Boolean;
  Order: TList;
  Sorted: TW11GridRows;
  I: Integer;
begin
  Handled := False;
  if Assigned(FOnSort) then
    FOnSort(Self, ACol, Ascending, Handled);
  if not Handled and not Assigned(FOnGetCellText) and (FRowCount > 1) then
  begin
    Order := TList.Create;
    try
      for I := 0 to FRowCount - 1 do
        Order.Add(Pointer(I));
      SortGrid := Self;
      SortColumnIndex := ACol;
      SortUp := Ascending;
      Order.Sort(CompareRows);
      SetLength(Sorted, FRowCount);
      for I := 0 to FRowCount - 1 do
        Sorted[I] := FCells[Integer(Order[I])];
      FCells := Sorted;
    finally
      Order.Free;
    end;
  end;
  InvalidateTree;
end;

procedure TW11DataGrid.SortBy(ACol: Integer; Ascending: Boolean);
begin
  if (ACol < 0) or (ACol >= FColumns.Count) then Exit;
  FSortCol := ACol;
  FSortAscending := Ascending;
  FHeader.SetSort(ACol, Ascending);
  Sort(ACol, Ascending);
end;

procedure TW11DataGrid.HeaderClick(Sender: TObject; ACol: Integer);
begin
  { a click sorts by the column; again: the other way }
  if ACol = FSortCol then
    SortBy(ACol, not FSortAscending)
  else
    SortBy(ACol, True);
end;

{ ---- the mouse ---- }

function TW11DataGrid.PartAt(X, Y: Integer): Integer;
var
  R: Integer;
begin
  Result := W11NoPart;
  { the header row is a control of its own }
  if not PtInRect(ClientRect, Point(X, Y)) or (Y < HeaderHeightPx) then Exit;
  R := RowAtY(Y);
  if (R >= 0) and (X < ContentWidth - FHOffset) then
    Result := MakePart(R, 0);
end;

procedure TW11DataGrid.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FDownX := X;
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TW11DataGrid.PartClick(Part: Integer);
var
  C: Integer;
begin
  if PartIndex(Part) >= 0 then
  begin
    C := ColAt(FDownX);
    if C < 0 then C := FCol;
    SetCurrentCell(C, PartIndex(Part));
  end;
end;

procedure TW11DataGrid.DblClick;
begin
  if PartIndex(HotPart) >= 0 then
    BeginEdit;
  inherited DblClick;
end;

{ ---- painting ---- }

function TW11DataGrid.CreateHeader: TW11ColumnHeader;
begin
  Result := TW11ColumnHeader.Create(Self);
end;

procedure TW11DataGrid.PaintCell(P: TW11Painter; ACol, ARow: Integer; const R: TRect; State: TW11State);
const
  H: array[TAlignment] of TW11HAlign = (whLeft, whRight, whCenter);
begin
  P.Text(W11Wide(GetCellText(ACol, ARow)), Rect(R.Left + Scale(12), R.Top, R.Right - Scale(12), R.Bottom),
    TextFont(txBody), W11TextColor(Palette^, State), H[FColumns[ACol].Alignment], wvCenter, [wtEllipsis]);
end;

procedure TW11DataGrid.PaintSurface(P: TW11Painter);
var
  Pal: PW11Palette;
  First, Last, R, C, Y, RH, Right: Integer;
  RowR, CR: TRect;
  S: TW11State;
begin
  Pal := Palette;
  RH := RowHeightPx;
  Right := ContentWidth - FHOffset;
  { the rows in view, painted here so that the overlay bars show them under them }
  if (FRowCount > 0) and (FColumns.Count > 0) then
  begin
    P.Save;
    try
      P.ClipRect(Rect(0, HeaderHeightPx, ClientWidth, ClientHeight));
      First := FScroller.Offset div RH;
      Last := (FScroller.Offset + ClientHeight - HeaderHeightPx) div RH;
      if Last >= FRowCount then Last := FRowCount - 1;
      for R := First to Last do
      begin
        Y := HeaderHeightPx + R * RH - FScroller.Offset;
        RowR := Rect(-FHOffset + Scale(4), Y, Right - Scale(4), Y + RH);
        if FAlternatingRows and Odd(R) then
          P.FillRect(Rect(-FHOffset, Y, Right, Y + RH), Pal.SubtleFillTertiary);
        if not Enabled then
          S := wsDisabled
        else if PartIndex(HotPart) = R then
          S := PartState(HotPart)
        else
          S := wsRest;
        W11DrawRowGround(Self, P, RowR, S, R = FRow, R = FRow);
        for C := 0 to FColumns.Count - 1 do
        begin
          CR := CellRect(C, R);
          if (CR.Right < 0) or (CR.Left > ClientWidth) then Continue;
          PaintCell(P, C, R, CR, S);
          if (FGridLines in [glVertical, glBoth]) and (C < FColumns.Count - 1) then
            P.Line(CR.Right - 0.5, CR.Top, CR.Right - 0.5, CR.Bottom, 1, Pal.Divider);
        end;
        if FGridLines in [glHorizontal, glBoth] then
          P.Line(-FHOffset, Y + RH - 0.5, Right, Y + RH - 0.5, 1, Pal.Divider);
      end;
    finally
      P.Restore;
    end;
  end;
end;

procedure TW11DataGrid.PaintFocus(P: TW11Painter);
begin
  { the current cell, when the focus came from the keyboard }
  if not FEditing and (FRow >= 0) and (FRow < FRowCount) and (FCol >= 0) and (FCol < FColumns.Count) then
    W11DrawFocus(P, CellRect(FCol, FRow), CornerRadius, Palette^, Dpi);
end;

end.
