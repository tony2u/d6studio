{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Collections;

{ Scrolling collections: TW11ListView, TW11GridView, TW11TreeView and
  TW11FlipView.

  Class tree, and what to override in a descendant:

    TW11CustomRowList      cells of one size that scroll (TW11Scroller, the
    |                      overlay bar showing them through it), laid out in
    |                      lines of Columns cells - one column for a list or a
    |                      tree, several for a grid of tiles. A "row" of its
    |                      interface is one cell: the row under a point, hover
    |                      and press per row, the focused row and its focus
    |                      visual, the keyboard (arrows - Left and Right too
    |                      when there are several columns -, Home, End, PgUp,
    |                      PgDn, Space, Enter), the selection's ground and
    |                      accent pill, the empty text. A descendant gives
    |                      RowCount, RowSelected and PaintRow (the row's
    |                      content), and handles RowClick; it may override
    |                      AutoRowHeight, Columns, ColumnWidth, ColumnSpacing,
    |                      RowSpacing, RowEnabled, RowShowsPill, RowSubPartAt
    |                      (a part inside a row), PaintRowGround, FocusRow (what
    |                      the keyboard does besides moving the focus),
    |                      RowActivate and RowDblClick. It calls RowsChanged
    |                      when its rows change.
    +- TW11CustomListView  a list of TW11Item (caption, description, icon,
    |  |                   badge) with pictures (Pictures, by the item's index):
    |  |                   single or multiple selection, OnPaintItem for items
    |  |                   of one's own; PaintItemContent draws an item.
    |  +- TW11ListView     one item a row; check boxes in multiple selection.
    |  +- TW11GridView     tiles in lines that wrap (TileWidth, TileHeight,
    |                      Spacing): the picture or the icon over the caption,
    |                      the selected tile in an accent border, a check in
    |                      its corner in multiple selection.
    +- TW11TreeView        a tree of TW11TreeNode: chevrons that expand and
                           collapse, indentation, the nodes made in code
                           (Nodes) or from Lines in the designer.
    TW11FlipView           one item at a time (TW11Item and its picture), the
                           arrows at the sides while the mouse is over it, a
                           slide between items, pips at the bottom; override
                           PaintItem for content of one's own.
    TW11Pictures           pictures for the items, by index (TW11PictureItem).

  The rows are painted in PaintSurface, so that the scroll bar - a child
  window that paints its parent's ground - shows them under it. }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, W11Paint, W11Theme, W11Visuals,
  W11Controls, W11Scroll, W11Navigation;

type
  TW11CustomRowList = class(TW11Control)
  private
    FScroller: TW11Scroller;
    FFocusRow: Integer;
    FItemHeight: Integer;
    FEmptyText: string;
    procedure ScrollerScrolled(Sender: TObject);
    procedure SetItemHeight(Value: Integer);
    procedure SetEmptyText(const Value: string);
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure CreateWnd; override;
    procedure Resize; override;
    procedure ScaleMetrics(M, D: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure DblClick; override;
    procedure PaintSurface(P: TW11Painter); override;
    procedure PaintContent(P: TW11Painter); override;
    procedure PaintFocus(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;

    { ---- for descendants ---- }

    { The number of rows (cells). }
    function RowCount: Integer; virtual; abstract;
    { The height of a row at 96 DPI when ItemHeight is 0: 40 by default. }
    function AutoRowHeight: Integer; virtual;
    { The height of a row at the control's DPI. }
    function RowHeight: Integer;
    { The rows side by side in a line: 1 by default (a list, a tree). }
    function Columns: Integer; virtual;
    { The width of a row, in pixels: the client width less the margins by default. }
    function ColumnWidth: Integer; virtual;
    { The gaps between the rows of a line and between two lines, in pixels: 0 by default. }
    function ColumnSpacing: Integer; virtual;
    function RowSpacing: Integer; virtual;
    { The lines of rows, and the distance from one line to the next. }
    function LineCount: Integer;
    function LinePitch: Integer;
    { The rectangle of Row in the client area, scrolled; a list's ground lies
      2 px inside it at the top and the bottom. }
    function RowRect(Row: Integer): TRect;
    { The row at (X, Y) of the client area, or -1 (also in a gap between rows). }
    function RowAt(X, Y: Integer): Integer;
    { The line at Y of the client area, kept in 0 .. LineCount - 1. }
    function LineAt(Y: Integer): Integer;
    { The space above the first row and below the last one. }
    function RowPadding: Integer;
    { True when Row can be focused, hovered and clicked (True by default). }
    function RowEnabled(Row: Integer): Boolean; virtual;
    { True when Row is selected: its ground shows the selection. }
    function RowSelected(Row: Integer): Boolean; virtual; abstract;
    { True when Row shows the accent pill at its left: when it is selected, by
      default. }
    function RowShowsPill(Row: Integer): Boolean; virtual;
    { The visual state of Row: disabled, pressed, hover or rest. }
    function RowState(Row: Integer): TW11State;
    { A part inside Row at (X, Y): 1..15 (a chevron, a check box), else 0. }
    function RowSubPartAt(Row, X, Y: Integer): Integer; virtual;
    { The row's ground: the hover or press fill, the selection, the pill. }
    procedure PaintRowGround(P: TW11Painter; Row: Integer; const R: TRect); virtual;
    { The row's content, on its ground. }
    procedure PaintRow(P: TW11Painter; Row: Integer; const R: TRect); virtual; abstract;
    { Row (or its part Sub) was clicked. }
    procedure RowClick(Row, Sub: Integer); virtual; abstract;
    { Row was double-clicked (before OnDblClick); nothing by default. }
    procedure RowDblClick(Row: Integer); virtual;
    { Space or Enter on the focused row: RowClick(Row, 0) by default. }
    procedure RowActivate(Row: Integer); virtual;
    { The keyboard moved the focus to Row (Shift: the keys held). Moves the
      focus and keeps the row in view; a descendant selects there too. }
    procedure FocusRow(Row: Integer; Shift: TShiftState); virtual;
    { The rows changed: the scroll range, the focus kept in range, a repaint. }
    procedure RowsChanged;
    { Scrolls Row into view. }
    procedure EnsureRowVisible(Row: Integer);
    { Repaints the rows and the scroll bar over them. }
    procedure InvalidateRows;
    property FocusedRow: Integer read FFocusRow;
    property Scroller: TW11Scroller read FScroller;
    { The height of a row at 96 DPI; 0: automatic (AutoRowHeight). }
    property ItemHeight: Integer read FItemHeight write SetItemHeight default 0;
    { Shown in the middle when there are no rows. }
    property EmptyText: string read FEmptyText write SetEmptyText;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

  TW11SelectionMode = (smNone, smSingle, smMultiple);

  TW11PaintItemEvent = procedure(Sender: TObject; Painter: TW11Painter; Index: Integer; const R: TRect;
    State: TW11State; var Handled: Boolean) of object;

  { A picture of an item: the item of the same index in TW11Items shows it
    (the grid view's tiles, the flip view, a list's rows). }
  TW11PictureItem = class(TCollectionItem)
  private
    FPicture: TPicture;
    procedure SetPicture(Value: TPicture);
    procedure PictureChanged(Sender: TObject);
  public
    constructor Create(Collection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
  published
    property Picture: TPicture read FPicture write SetPicture;
  end;

  TW11Pictures = class(TOwnedCollection)
  private
    FOnChanged: TNotifyEvent;
    function GetItem(Index: Integer): TW11PictureItem;
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    function Add: TW11PictureItem;
    { The graphic of picture Index, nil when there is none or it is empty. }
    function Graphic(Index: Integer): TGraphic;
    property Items[Index: Integer]: TW11PictureItem read GetItem; default;
    { Called after a change of the collection or of a picture (the owner repaints). }
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
  end;

  TW11CustomListView = class(TW11CustomRowList)
  private
    FItems: TW11Items;
    FPictures: TW11Pictures;
    FRows: array of Integer;
    FSelected: array of Boolean;
    FItemIndex: Integer;
    FAnchor: Integer;
    FSelectionMode: TW11SelectionMode;
    FOnChange: TNotifyEvent;
    FOnItemClick: TW11ItemEvent;
    FOnPaintItem: TW11PaintItemEvent;
    procedure SetItems(Value: TW11Items);
    procedure SetPictures(Value: TW11Pictures);
    procedure SetItemIndex(Value: Integer);
    procedure SetSelectionMode(Value: TW11SelectionMode);
    function GetSelected(Index: Integer): Boolean;
    procedure SetSelected(Index: Integer; Value: Boolean);
    function GetSelectedCount: Integer;
    procedure SelectRange(FromRow, ToRow: Integer);
    procedure SelectOnly(Index: Integer);
    procedure ItemsUpdated(Sender: TObject);
    procedure PicturesUpdated(Sender: TObject);
  protected
    procedure Loaded; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function RowCount: Integer; override;
    function AutoRowHeight: Integer; override;
    function RowEnabled(Row: Integer): Boolean; override;
    function RowSelected(Row: Integer): Boolean; override;
    function RowShowsPill(Row: Integer): Boolean; override;
    procedure PaintRow(P: TW11Painter; Row: Integer; const R: TRect); override;
    procedure RowClick(Row, Sub: Integer); override;
    procedure FocusRow(Row: Integer; Shift: TShiftState); override;
    { The items changed: the rows are made again. }
    procedure ItemsChanged; virtual;
    { The selection changed: OnChange. }
    procedure Change; virtual;
    { The item shown in Row, and the row of an item (-1 when hidden). }
    function RowItem(Row: Integer): Integer;
    function ItemRow(Index: Integer): Integer;
    { The item's content, drawn when OnPaintItem leaves it: check box, picture
      or icon, caption, description, badge. }
    procedure PaintItemContent(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State); virtual;
    property ItemIndex: Integer read FItemIndex write SetItemIndex default -1;
    property Items: TW11Items read FItems write SetItems;
    { Pictures of the items, by index: item I shows Pictures[I] in place of its icon. }
    property Pictures: TW11Pictures read FPictures write SetPictures;
    property SelectionMode: TW11SelectionMode read FSelectionMode write SetSelectionMode default smSingle;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnItemClick: TW11ItemEvent read FOnItemClick write FOnItemClick;
    { An item of one's own: draw on the item's ground and set Handled. }
    property OnPaintItem: TW11PaintItemEvent read FOnPaintItem write FOnPaintItem;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure SelectAll;
    procedure ClearSelection;
    { Scrolls item Index into view. }
    procedure MakeVisible(Index: Integer);
    property Selected[Index: Integer]: Boolean read GetSelected write SetSelected;
    property SelectedCount: Integer read GetSelectedCount;
  end;

  TW11ListView = class(TW11CustomListView)
  published
    property EmptyText;
    { The selected item (smSingle), or the focused one (smMultiple); -1: none. }
    property ItemIndex;
    property ItemHeight;
    property Items;
    property Pictures;
    property SelectionMode;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange;
    property OnDblClick;
    property OnItemClick;
    property OnKeyDown;
    property OnPaintItem;
  end;

  { WinUI's GridView: the items as tiles in lines that wrap to the control's
    width. Tile sizes and the spacing are at 96 DPI, as ItemHeight is. }
  TW11GridView = class(TW11CustomListView)
  private
    FTileWidth: Integer;
    FTileHeight: Integer;
    FSpacing: Integer;
    procedure SetTileWidth(Value: Integer);
    procedure SetTileHeight(Value: Integer);
    procedure SetSpacing(Value: Integer);
  protected
    function AutoRowHeight: Integer; override;
    function Columns: Integer; override;
    function ColumnWidth: Integer; override;
    function ColumnSpacing: Integer; override;
    function RowSpacing: Integer; override;
    function RowShowsPill(Row: Integer): Boolean; override;
    procedure PaintRowGround(P: TW11Painter; Row: Integer; const R: TRect); override;
    procedure PaintFocus(P: TW11Painter); override;
    procedure PaintItemContent(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State); override;
    { The height of the text under a tile's picture: one or two lines. }
    function CaptionHeight: Integer; virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property EmptyText;
    property ItemIndex;
    property Items;
    property Pictures;
    property SelectionMode;
    { The gap between two tiles, at 96 DPI. }
    property Spacing: Integer read FSpacing write SetSpacing default 8;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property TileHeight: Integer read FTileHeight write SetTileHeight default 140;
    property TileWidth: Integer read FTileWidth write SetTileWidth default 160;
    property OnChange;
    property OnDblClick;
    property OnItemClick;
    property OnKeyDown;
    property OnPaintItem;
  end;

  TW11TreeNodes = class;
  TW11TreeView = class;

  TW11TreeNode = class
  private
    FOwner: TW11TreeNodes;
    FParent: TW11TreeNode;
    FChildren: TList;
    FText: string;
    FIcon: TW11Icon;
    FExpanded: Boolean;
    FData: Pointer;
    FTag: Integer;
    function GetCount: Integer;
    function GetItem(Index: Integer): TW11TreeNode;
    function GetLevel: Integer;
    function GetIndex: Integer;
    function GetHasChildren: Boolean;
    procedure SetText(const Value: string);
    procedure SetIcon(Value: TW11Icon);
    procedure SetExpanded(Value: Boolean);
  public
    constructor Create(AOwner: TW11TreeNodes; AParent: TW11TreeNode);
    destructor Destroy; override;
    { True when Node is this node or lies below it. }
    function Contains(Node: TW11TreeNode): Boolean;
    property Count: Integer read GetCount;
    property Items[Index: Integer]: TW11TreeNode read GetItem; default;
    property Parent: TW11TreeNode read FParent;
    { 0 for a top-level node. }
    property Level: Integer read GetLevel;
    { The node's place among its siblings. }
    property Index: Integer read GetIndex;
    property HasChildren: Boolean read GetHasChildren;
    property Text: string read FText write SetText;
    property Icon: TW11Icon read FIcon write SetIcon;
    { Opens or closes the node, through the tree's OnExpanding / OnCollapsing. }
    property Expanded: Boolean read FExpanded write SetExpanded;
    property Data: Pointer read FData write FData;
    property Tag: Integer read FTag write FTag;
  end;

  TW11TreeNodes = class
  private
    FTree: TW11TreeView;
    FRoots: TList;
    FUpdateCount: Integer;
    function GetCount: Integer;
    function GetItem(Index: Integer): TW11TreeNode;
    function ListOf(Parent: TW11TreeNode): TList;
  public
    constructor Create(ATree: TW11TreeView);
    destructor Destroy; override;
    { A node at the end of Parent's children (nil: a top-level node). }
    function Add(Parent: TW11TreeNode; const Text: string; Icon: TW11Icon = icoNone): TW11TreeNode;
    { A node at Index among Parent's children. }
    function Insert(Parent: TW11TreeNode; Index: Integer; const Text: string;
      Icon: TW11Icon = icoNone): TW11TreeNode;
    { Removes Node and its children and frees them. }
    procedure Delete(Node: TW11TreeNode);
    procedure Clear;
    { Between BeginUpdate and EndUpdate the tree is laid out once. }
    procedure BeginUpdate;
    procedure EndUpdate;
    { The nodes changed: the tree lays out its rows again. }
    procedure Changed;
    { Every node, at every level. }
    function TotalCount: Integer;
    property Tree: TW11TreeView read FTree;
    { The top-level nodes. }
    property Count: Integer read GetCount;
    property Items[Index: Integer]: TW11TreeNode read GetItem; default;
  end;

  TW11TreeNodeEvent = procedure(Sender: TObject; Node: TW11TreeNode) of object;
  TW11TreeAllowEvent = procedure(Sender: TObject; Node: TW11TreeNode; var Allow: Boolean) of object;

  TW11TreeView = class(TW11CustomRowList)
  private
    FNodes: TW11TreeNodes;
    FRows: TList;
    FRowsValid: Boolean;
    FSelected: TW11TreeNode;
    FLines: TStrings;
    FLoadingLines: Boolean;
    FOnChange: TNotifyEvent;
    FOnExpanding: TW11TreeAllowEvent;
    FOnCollapsing: TW11TreeAllowEvent;
    FOnNodeClick: TW11TreeNodeEvent;
    procedure SetSelected(Value: TW11TreeNode);
    procedure SetLines(Value: TStrings);
    procedure LinesChanged(Sender: TObject);
    function ChevronRect(Row: Integer): TRect;
    procedure EnsureRows;
  protected
    procedure Loaded; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function RowCount: Integer; override;
    function AutoRowHeight: Integer; override;
    function RowSelected(Row: Integer): Boolean; override;
    function RowSubPartAt(Row, X, Y: Integer): Integer; override;
    procedure PaintRow(P: TW11Painter; Row: Integer; const R: TRect); override;
    procedure RowClick(Row, Sub: Integer); override;
    procedure RowDblClick(Row: Integer); override;
    procedure FocusRow(Row: Integer; Shift: TShiftState); override;
    { The nodes changed (TW11TreeNodes.Changed calls it). }
    procedure NodesChanged; virtual;
    { The selection changed: OnChange. }
    procedure Change; virtual;
    { Opens or closes Node when OnExpanding / OnCollapsing allow it. }
    function SetNodeExpanded(Node: TW11TreeNode; Value: Boolean): Boolean; virtual;
    { The indentation of a level, in pixels. }
    function LevelIndent: Integer; virtual;
    { The node in Row, and the row of a node (-1 when it is inside a closed one). }
    function RowNode(Row: Integer): TW11TreeNode;
    function NodeRow(Node: TW11TreeNode): Integer;
    { Makes the nodes again from Lines. }
    procedure LoadLines; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Opens Node's parents and scrolls it into view. }
    procedure MakeVisible(Node: TW11TreeNode);
    procedure FullExpand;
    procedure FullCollapse;
    property Nodes: TW11TreeNodes read FNodes;
    property Selected: TW11TreeNode read FSelected write SetSelected;
  published
    property EmptyText;
    property ItemHeight;
    { The nodes, one per line: the level by leading tabs (or two spaces a level),
      an icon after '|' - a name of W11IconNames or a hexadecimal code. Read when
      set; nodes made in code are not written back here. }
    property Lines: TStrings read FLines write SetLines;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnCollapsing: TW11TreeAllowEvent read FOnCollapsing write FOnCollapsing;
    property OnDblClick;
    property OnExpanding: TW11TreeAllowEvent read FOnExpanding write FOnExpanding;
    property OnKeyDown;
    property OnNodeClick: TW11TreeNodeEvent read FOnNodeClick write FOnNodeClick;
  end;

  TW11FlipView = class(TW11Control)
  private
    FItems: TW11Items;
    FPictures: TW11Pictures;
    FItemIndex: Integer;
    FShowPips: Boolean;
    FSlide: TW11Animation;
    FOnChange: TNotifyEvent;
    FOnPaintItem: TW11PaintItemEvent;
    procedure SetItems(Value: TW11Items);
    procedure SetPictures(Value: TW11Pictures);
    procedure SetItemIndex(Value: Integer);
    procedure SetShowPips(Value: Boolean);
    procedure ContentChanged(Sender: TObject);
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure Loaded; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure PaintSurface(P: TW11Painter); override;
    procedure PaintContent(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    function CornerRadius: Single; override;
    { The arrow buttons at the sides and the pips' strip. }
    function PrevRect: TRect;
    function NextRect: TRect;
    function PipRect(Index: Integer): TRect; virtual;
    { True while the arrows show: the mouse is over the control. }
    function ArrowsShown: Boolean;
    { Draws item Index in R (OnPaintItem first): its picture covering R, else its
      icon, caption and description in the middle. }
    procedure PaintItem(P: TW11Painter; Index: Integer; const R: TRect); virtual;
    { The item shown changed: OnChange. }
    procedure Change; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Next;
    procedure Previous;
  published
    property ItemIndex: Integer read FItemIndex write SetItemIndex default 0;
    property Items: TW11Items read FItems write SetItems;
    { Pictures of the items, by index. }
    property Pictures: TW11Pictures read FPictures write SetPictures;
    property ShowPips: Boolean read FShowPips write SetShowPips default True;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnPaintItem: TW11PaintItemEvent read FOnPaintItem write FOnPaintItem;
  end;

{ A row's ground in R of Control, in the way of WinUI's lists: the hover or
  press fill, the selection's fill when Selected, the accent pill at its left
  when Pill; the ground lies 2 px inside R at the top and the bottom. The row
  lists of this unit and the data grid draw their rows with it. }
procedure W11DrawRowGround(Control: TW11Control; P: TW11Painter; const R: TRect; State: TW11State;
  Selected, Pill: Boolean);

implementation

uses SysUtils, StdCtrls, Math;

type
  TW11ControlAccess = class(TW11Control);

procedure W11DrawRowGround(Control: TW11Control; P: TW11Painter; const R: TRect; State: TW11State;
  Selected, Pill: Boolean);
var
  C: TW11ControlAccess;
  Pal: PW11Palette;
  B: TRect;
  Fill: TW11Color;
  CY: Integer;
begin
  C := TW11ControlAccess(Control);
  Pal := C.Palette;
  B := Rect(R.Left, R.Top + C.Scale(2), R.Right, R.Bottom - C.Scale(2));
  if Selected then
  begin
    if State in [wsHover, wsPressed] then
      Fill := Pal.SubtleFillTertiary
    else
      Fill := Pal.SubtleFillSecondary;
  end
  else
    Fill := W11ButtonColors(Pal^, bkSubtle, State).Fill;
  P.FillRoundRect(B, C.CornerRadius, Fill);
  if Pill then
  begin
    CY := (B.Top + B.Bottom) div 2;
    W11DrawPill(P, B.Left + C.ScaleF(1.5), CY, True, Pal.Accent, C.Dpi);
  end;
end;

const
  CheckStates: array[Boolean] of TCheckBoxState = (cbUnchecked, cbChecked);

{ ---- TW11CustomRowList ---- }

constructor TW11CustomRowList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FScroller := TW11Scroller.Create(Self, ScrollerScrolled);
  FFocusRow := -1;
  TabStop := True;
  Width := 280;
  Height := 240;
end;

destructor TW11CustomRowList.Destroy;
begin
  FScroller.Free;
  inherited Destroy;
end;

procedure TW11CustomRowList.ScrollerScrolled(Sender: TObject);
begin
  InvalidateRows;
end;

procedure TW11CustomRowList.InvalidateRows;
begin
  InvalidateTree;
end;

procedure TW11CustomRowList.SetItemHeight(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FItemHeight := Value;
  RowsChanged;
end;

procedure TW11CustomRowList.SetEmptyText(const Value: string);
begin
  FEmptyText := Value;
  Invalidate;
end;

procedure TW11CustomRowList.ScaleMetrics(M, D: Integer);
begin
  inherited ScaleMetrics(M, D);
  { ItemHeight is a 96 DPI size: the rows follow Scale }
  RowsChanged;
end;

procedure TW11CustomRowList.CreateWnd;
begin
  inherited CreateWnd;
  { the measures need the window: RowsChanged waited for it }
  RowsChanged;
end;

procedure TW11CustomRowList.Resize;
begin
  inherited Resize;
  RowsChanged;
end;

procedure TW11CustomRowList.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  Msg.Result := Msg.Result or DLGC_WANTARROWS;
end;

function TW11CustomRowList.AutoRowHeight: Integer;
begin
  Result := 40;
end;

function TW11CustomRowList.RowHeight: Integer;
begin
  if FItemHeight > 0 then
    Result := Scale(FItemHeight)
  else
    Result := Scale(AutoRowHeight);
  if Result < 1 then Result := 1;
end;

function TW11CustomRowList.RowPadding: Integer;
begin
  Result := Scale(4);
end;

function TW11CustomRowList.Columns: Integer;
begin
  Result := 1;
end;

function TW11CustomRowList.ColumnWidth: Integer;
begin
  Result := ClientWidth - Scale(8);
end;

function TW11CustomRowList.ColumnSpacing: Integer;
begin
  Result := 0;
end;

function TW11CustomRowList.RowSpacing: Integer;
begin
  Result := 0;
end;

function TW11CustomRowList.LinePitch: Integer;
begin
  Result := RowHeight + RowSpacing;
end;

function TW11CustomRowList.LineCount: Integer;
var
  C: Integer;
begin
  C := Columns;
  if C < 1 then C := 1;
  Result := (RowCount + C - 1) div C;
end;

function TW11CustomRowList.RowRect(Row: Integer): TRect;
var
  C, X, Y: Integer;
begin
  C := Columns;
  if C < 1 then C := 1;
  Y := RowPadding + (Row div C) * LinePitch - FScroller.Offset;
  X := Scale(4) + (Row mod C) * (ColumnWidth + ColumnSpacing);
  Result := Rect(X, Y, X + ColumnWidth, Y + RowHeight);
end;

function TW11CustomRowList.LineAt(Y: Integer): Integer;
begin
  Y := Y + FScroller.Offset - RowPadding;
  if Y < 0 then
    Result := 0
  else
    Result := Y div LinePitch;
  if Result >= LineCount then
    Result := LineCount - 1;
  if Result < 0 then
    Result := 0;
end;

function TW11CustomRowList.RowAt(X, Y: Integer): Integer;
var
  C, Line, Col, PX: Integer;
begin
  Result := -1;
  C := Columns;
  if C < 1 then C := 1;
  Y := Y + FScroller.Offset - RowPadding;
  X := X - Scale(4);
  if (Y < 0) or (X < 0) then Exit;
  Line := Y div LinePitch;
  if Y - Line * LinePitch >= RowHeight then Exit;
  PX := ColumnWidth + ColumnSpacing;
  if PX < 1 then PX := 1;
  Col := X div PX;
  if (Col >= C) or (X - Col * PX >= ColumnWidth) then Exit;
  if Line * C + Col < RowCount then
    Result := Line * C + Col;
end;

function TW11CustomRowList.RowEnabled(Row: Integer): Boolean;
begin
  Result := True;
end;

function TW11CustomRowList.RowShowsPill(Row: Integer): Boolean;
begin
  Result := RowSelected(Row);
end;

function TW11CustomRowList.RowState(Row: Integer): TW11State;
begin
  if not Enabled or not RowEnabled(Row) then
    Result := wsDisabled
  else if PartIndex(HotPart) = Row then
    Result := PartState(HotPart)
  else
    Result := wsRest;
end;

function TW11CustomRowList.RowSubPartAt(Row, X, Y: Integer): Integer;
begin
  Result := 0;
end;

procedure TW11CustomRowList.RowDblClick(Row: Integer);
begin
end;

procedure TW11CustomRowList.RowActivate(Row: Integer);
begin
  RowClick(Row, 0);
end;

procedure TW11CustomRowList.RowsChanged;
var
  Lines: Integer;
begin
  if FFocusRow >= RowCount then
    FFocusRow := RowCount - 1;
  { the client size needs the window; CreateWnd comes back here }
  if not HandleAllocated then Exit;
  Lines := LineCount;
  if Lines > 0 then
    FScroller.Update(Lines * LinePitch - RowSpacing + 2 * RowPadding)
  else
    FScroller.Update(0);
  InvalidateRows;
end;

procedure TW11CustomRowList.EnsureRowVisible(Row: Integer);
var
  Top, C: Integer;
begin
  if (Row < 0) or (Row >= RowCount) or not HandleAllocated then Exit;
  C := Columns;
  if C < 1 then C := 1;
  Top := RowPadding + (Row div C) * LinePitch;
  FScroller.EnsureVisible(Top - RowPadding, Top + RowHeight + RowPadding);
end;

procedure TW11CustomRowList.FocusRow(Row: Integer; Shift: TShiftState);
begin
  if (Row < 0) or (Row >= RowCount) then Exit;
  FFocusRow := Row;
  EnsureRowVisible(Row);
  InvalidateRows;
end;

function TW11CustomRowList.PartAt(X, Y: Integer): Integer;
var
  Row: Integer;
begin
  Result := W11NoPart;
  Row := RowAt(X, Y);
  if (Row >= 0) and RowEnabled(Row) then
    Result := MakePart(Row, RowSubPartAt(Row, X, Y));
end;

procedure TW11CustomRowList.PartClick(Part: Integer);
begin
  if PartIndex(Part) >= 0 then
  begin
    FFocusRow := PartIndex(Part);
    RowClick(PartIndex(Part), PartSub(Part));
  end;
end;

procedure TW11CustomRowList.DblClick;
begin
  if PartIndex(HotPart) >= 0 then
    RowDblClick(PartIndex(HotPart));
  inherited DblClick;
end;

function TW11CustomRowList.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
  if not Result then
    Result := FScroller.Wheel(WheelDelta);
end;

procedure TW11CustomRowList.KeyDown(var Key: Word; Shift: TShiftState);

  { the next enabled row from From in the direction of Delta, or From }
  function Step(From, Delta: Integer): Integer;
  var
    I: Integer;
  begin
    Result := From;
    I := From;
    repeat
      Inc(I, Delta);
      if (I < 0) or (I >= RowCount) then Exit;
    until RowEnabled(I);
    Result := I;
  end;

var
  Page, Row, C: Integer;
begin
  inherited KeyDown(Key, Shift);
  if RowCount = 0 then Exit;
  C := Columns;
  if C < 1 then C := 1;
  { a page is the lines that fit, a line of cells each }
  Page := (ClientHeight div LinePitch - 1) * C;
  if Page < C then Page := C;
  if (FFocusRow < 0) and (Key in [VK_UP, VK_DOWN, VK_LEFT, VK_RIGHT, VK_PRIOR, VK_NEXT]) then
    Key := VK_HOME;
  case Key of
    VK_UP: Row := Step(FFocusRow, -C);
    VK_DOWN: Row := Step(FFocusRow, C);
    VK_LEFT, VK_RIGHT:
      begin
        { Left and Right move between cells of a line only when there are several }
        if C = 1 then Exit;
        if Key = VK_LEFT then Row := Step(FFocusRow, -1) else Row := Step(FFocusRow, 1);
      end;
    VK_HOME: Row := Step(-1, 1);
    VK_END: Row := Step(RowCount, -1);
    VK_PRIOR:
      begin
        Row := FFocusRow - Page;
        if Row < 0 then Row := Step(-1, 1);
      end;
    VK_NEXT:
      begin
        Row := FFocusRow + Page;
        if Row >= RowCount then Row := Step(RowCount, -1);
      end;
    VK_SPACE, VK_RETURN:
      begin
        if (FFocusRow >= 0) and RowEnabled(FFocusRow) then
          RowActivate(FFocusRow);
        Key := 0;
        Exit;
      end;
  else
    Exit;
  end;
  Key := 0;
  if (Row >= 0) and (Row < RowCount) then
    FocusRow(Row, Shift);
end;

procedure TW11CustomRowList.PaintRowGround(P: TW11Painter; Row: Integer; const R: TRect);
begin
  W11DrawRowGround(Self, P, R, RowState(Row), RowSelected(Row), RowShowsPill(Row));
end;

procedure TW11CustomRowList.PaintSurface(P: TW11Painter);
var
  Row, First, Last, C: Integer;
begin
  if RowCount = 0 then Exit;
  C := Columns;
  if C < 1 then C := 1;
  { the cells of the lines in view }
  First := LineAt(0) * C;
  Last := (LineAt(ClientHeight - 1) + 1) * C - 1;
  if Last >= RowCount then Last := RowCount - 1;
  P.Save;
  try
    P.ClipRect(ClientRect);
    for Row := First to Last do
    begin
      PaintRowGround(P, Row, RowRect(Row));
      PaintRow(P, Row, RowRect(Row));
    end;
  finally
    P.Restore;
  end;
end;

procedure TW11CustomRowList.PaintContent(P: TW11Painter);
begin
  if (RowCount = 0) and (FEmptyText <> '') then
    P.Text(W11Wide(FEmptyText), Rect(Scale(16), 0, ClientWidth - Scale(16), ClientHeight), TextFont(txBody),
      Palette.TextSecondary, whCenter, wvCenter, [wtWrap, wtEllipsis]);
end;

procedure TW11CustomRowList.PaintFocus(P: TW11Painter);
begin
  if (FFocusRow >= 0) and (FFocusRow < RowCount) then
    W11DrawFocus(P, RowRect(FFocusRow), CornerRadius, Palette^, Dpi);
end;

{ ---- TW11PictureItem, TW11Pictures ---- }

constructor TW11PictureItem.Create(Collection: TCollection);
begin
  inherited Create(Collection);
  FPicture := TPicture.Create;
  FPicture.OnChange := PictureChanged;
end;

destructor TW11PictureItem.Destroy;
begin
  FPicture.Free;
  inherited Destroy;
end;

procedure TW11PictureItem.Assign(Source: TPersistent);
begin
  if Source is TW11PictureItem then
    FPicture.Assign(TW11PictureItem(Source).Picture)
  else
    inherited Assign(Source);
end;

procedure TW11PictureItem.SetPicture(Value: TPicture);
begin
  FPicture.Assign(Value);
end;

procedure TW11PictureItem.PictureChanged(Sender: TObject);
begin
  Changed(False);
end;

function TW11Pictures.Add: TW11PictureItem;
begin
  Result := TW11PictureItem(inherited Add);
end;

function TW11Pictures.GetItem(Index: Integer): TW11PictureItem;
begin
  Result := TW11PictureItem(inherited Items[Index]);
end;

function TW11Pictures.Graphic(Index: Integer): TGraphic;
begin
  Result := nil;
  if (Index >= 0) and (Index < Count) then
    Result := Items[Index].Picture.Graphic;
  if (Result <> nil) and Result.Empty then
    Result := nil;
end;

procedure TW11Pictures.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Assigned(FOnChanged) then
    FOnChanged(Self);
end;

type
  { items that call back after a change: the list views and the flip view lay out again }
  TW11CallbackItems = class(TW11Items)
  private
    FOnChanged: TNotifyEvent;
  protected
    procedure Update(Item: TCollectionItem); override;
  end;

procedure TW11CallbackItems.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Assigned(FOnChanged) then
    FOnChanged(Self);
end;

{ An item's image in R: its picture covering R (rounded by Radius), else its
  icon of Size pixels centred in R; nothing without either. The list's rows,
  the grid's tiles and the flip view draw with it. }
procedure PaintItemImage(P: TW11Painter; Graphic: TGraphic; Icon: TW11Icon; const R: TRect; Size: Integer;
  Radius: Single; Color: TW11Color);
begin
  if Graphic <> nil then
    P.FillGraphic(Graphic, R, False, Radius)
  else if Icon <> 0 then
    P.Glyph(Icon, R, Size, Color);
end;

{ ---- TW11CustomListView ---- }

constructor TW11CustomListView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FItems := TW11CallbackItems.Create(Self, TW11Item);
  TW11CallbackItems(FItems).FOnChanged := ItemsUpdated;
  FPictures := TW11Pictures.Create(Self, TW11PictureItem);
  FPictures.OnChanged := PicturesUpdated;
  FItemIndex := -1;
  FAnchor := -1;
  FSelectionMode := smSingle;
end;

destructor TW11CustomListView.Destroy;
begin
  FItems.Free;
  FItems := nil;
  FPictures.Free;
  FPictures := nil;
  inherited Destroy;
end;

procedure TW11CustomListView.ItemsUpdated(Sender: TObject);
begin
  ItemsChanged;
end;

procedure TW11CustomListView.PicturesUpdated(Sender: TObject);
begin
  if not (csDestroying in ComponentState) then
    InvalidateRows;
end;

procedure TW11CustomListView.SetPictures(Value: TW11Pictures);
begin
  FPictures.Assign(Value);
end;

procedure TW11CustomListView.Loaded;
begin
  inherited Loaded;
  ItemsChanged;
  if (FSelectionMode = smSingle) and (FItemIndex >= 0) and (FItemIndex < Length(FSelected)) then
    FSelected[FItemIndex] := True;
end;

procedure TW11CustomListView.SetItems(Value: TW11Items);
begin
  FItems.Assign(Value);
end;

procedure TW11CustomListView.ItemsChanged;
var
  I, N, Old: Integer;
begin
  if (FItems = nil) or (csDestroying in ComponentState) then Exit;
  Old := Length(FSelected);
  SetLength(FSelected, FItems.Count);
  for I := Old to High(FSelected) do
    FSelected[I] := False;
  N := 0;
  SetLength(FRows, FItems.Count);
  for I := 0 to FItems.Count - 1 do
    if FItems[I].Visible then
    begin
      FRows[N] := I;
      Inc(N);
    end;
  SetLength(FRows, N);
  if not (csLoading in ComponentState) and (FItemIndex >= FItems.Count) then
    FItemIndex := FItems.Count - 1;
  RowsChanged;
end;

function TW11CustomListView.RowCount: Integer;
begin
  Result := Length(FRows);
end;

function TW11CustomListView.RowItem(Row: Integer): Integer;
begin
  if (Row >= 0) and (Row < Length(FRows)) then
    Result := FRows[Row]
  else
    Result := -1;
end;

function TW11CustomListView.ItemRow(Index: Integer): Integer;
begin
  for Result := 0 to High(FRows) do
    if FRows[Result] = Index then Exit;
  Result := -1;
end;

function TW11CustomListView.AutoRowHeight: Integer;
var
  I: Integer;
begin
  { two lines when an item has a description }
  Result := 40;
  for I := 0 to High(FRows) do
    if FItems[FRows[I]].Description <> '' then
    begin
      Result := 60;
      Exit;
    end;
end;

function TW11CustomListView.RowEnabled(Row: Integer): Boolean;
begin
  Result := FItems[FRows[Row]].Enabled;
end;

function TW11CustomListView.RowSelected(Row: Integer): Boolean;
begin
  Result := (FSelectionMode <> smNone) and FSelected[FRows[Row]];
end;

function TW11CustomListView.RowShowsPill(Row: Integer): Boolean;
begin
  { multiple selection shows check boxes instead }
  Result := (FSelectionMode = smSingle) and RowSelected(Row);
end;

procedure TW11CustomListView.Change;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TW11CustomListView.SelectOnly(Index: Integer);
var
  I: Integer;
  Changed: Boolean;
begin
  Changed := False;
  for I := 0 to High(FSelected) do
    if FSelected[I] <> (I = Index) then
    begin
      FSelected[I] := I = Index;
      Changed := True;
    end;
  if FItemIndex <> Index then
  begin
    FItemIndex := Index;
    Changed := True;
  end;
  InvalidateRows;
  if Changed then
    Change;
end;

procedure TW11CustomListView.SelectRange(FromRow, ToRow: Integer);
var
  I, T: Integer;
begin
  if FromRow > ToRow then
  begin
    T := FromRow;
    FromRow := ToRow;
    ToRow := T;
  end;
  for I := 0 to High(FSelected) do
    FSelected[I] := False;
  for I := FromRow to ToRow do
    if (I >= 0) and (I < RowCount) and RowEnabled(I) then
      FSelected[FRows[I]] := True;
  InvalidateRows;
  Change;
end;

procedure TW11CustomListView.SetItemIndex(Value: Integer);
begin
  if csLoading in ComponentState then
  begin
    FItemIndex := Value;
    Exit;
  end;
  if (Value < -1) or (Value >= FItems.Count) then Value := -1;
  if FSelectionMode = smSingle then
    SelectOnly(Value)
  else if Value <> FItemIndex then
  begin
    FItemIndex := Value;
    InvalidateRows;
    Change;
  end;
  if ItemRow(Value) >= 0 then
  begin
    FFocusRow := ItemRow(Value);
    EnsureRowVisible(FFocusRow);
  end;
end;

procedure TW11CustomListView.SetSelectionMode(Value: TW11SelectionMode);
begin
  if Value = FSelectionMode then Exit;
  FSelectionMode := Value;
  if not (csLoading in ComponentState) then
    if Value = smSingle then SelectOnly(FItemIndex) else InvalidateRows;
end;

function TW11CustomListView.GetSelected(Index: Integer): Boolean;
begin
  Result := (Index >= 0) and (Index < Length(FSelected)) and FSelected[Index];
end;

procedure TW11CustomListView.SetSelected(Index: Integer; Value: Boolean);
begin
  if (Index < 0) or (Index >= Length(FSelected)) or (FSelectionMode = smNone) then Exit;
  if FSelectionMode = smSingle then
  begin
    if Value then SelectOnly(Index) else if FSelected[Index] then SelectOnly(-1);
    Exit;
  end;
  if FSelected[Index] = Value then Exit;
  FSelected[Index] := Value;
  InvalidateRows;
  Change;
end;

function TW11CustomListView.GetSelectedCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(FSelected) do
    if FSelected[I] then Inc(Result);
end;

procedure TW11CustomListView.SelectAll;
begin
  if (FSelectionMode = smMultiple) and (RowCount > 0) then
    SelectRange(0, RowCount - 1);
end;

procedure TW11CustomListView.ClearSelection;
begin
  if FSelectionMode = smSingle then
    SelectOnly(-1)
  else if GetSelectedCount > 0 then
    SelectRange(0, -1);
end;

procedure TW11CustomListView.MakeVisible(Index: Integer);
begin
  EnsureRowVisible(ItemRow(Index));
end;

procedure TW11CustomListView.FocusRow(Row: Integer; Shift: TShiftState);
begin
  inherited FocusRow(Row, Shift);
  case FSelectionMode of
    smSingle: SelectOnly(RowItem(Row));
    smMultiple:
      begin
        FItemIndex := RowItem(Row);
        if (ssShift in Shift) and (FAnchor >= 0) then
          SelectRange(FAnchor, Row)
        else
          FAnchor := Row;
      end;
  end;
end;

procedure TW11CustomListView.RowClick(Row, Sub: Integer);
var
  Index: Integer;
  Item: TW11Item;
begin
  Index := RowItem(Row);
  if Index < 0 then Exit;
  case FSelectionMode of
    smSingle:
      SelectOnly(Index);
    smMultiple:
      begin
        FItemIndex := Index;
        if (GetKeyState(VK_SHIFT) < 0) and (FAnchor >= 0) then
          SelectRange(FAnchor, Row)
        else
        begin
          FAnchor := Row;
          SetSelected(Index, not FSelected[Index]);
        end;
      end;
  end;
  InvalidateRows;
  Item := FItems[Index];
  if Assigned(Item.OnClick) then
    Item.OnClick(Item);
  if Assigned(FOnItemClick) then
    FOnItemClick(Self, Item);
end;

procedure TW11CustomListView.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if (Key = Ord('A')) and (ssCtrl in Shift) and (FSelectionMode = smMultiple) then
  begin
    SelectAll;
    Key := 0;
    Exit;
  end;
  inherited KeyDown(Key, Shift);
end;

procedure TW11CustomListView.PaintRow(P: TW11Painter; Row: Integer; const R: TRect);
var
  Handled: Boolean;
begin
  Handled := False;
  if Assigned(FOnPaintItem) then
    FOnPaintItem(Self, P, RowItem(Row), R, RowState(Row), Handled);
  if not Handled then
    PaintItemContent(P, RowItem(Row), R, RowState(Row));
end;

procedure TW11CustomListView.PaintItemContent(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State);
var
  Pal: PW11Palette;
  Item: TW11Item;
  X, CY, Right, LineH, Size: Integer;
  Color: TW11Color;
  BadgeW: Integer;
  Graphic: TGraphic;
begin
  Pal := Palette;
  Item := FItems[Index];
  CY := (R.Top + R.Bottom) div 2;
  Color := W11TextColor(Pal^, State);
  X := R.Left + Scale(12);
  if FSelectionMode = smMultiple then
  begin
    W11DrawCheckBox(P, Rect(X, CY - Scale(10), X + Scale(20), CY + Scale(10)), CheckStates[FSelected[Index]], State,
      1, Pal^, Dpi);
    Inc(X, Scale(32));
  end;
  Graphic := FPictures.Graphic(Index);
  if Graphic <> nil then
  begin
    { a picture: a thumbnail as high as the row's ground allows }
    Size := R.Bottom - R.Top - Scale(16);
    PaintItemImage(P, Graphic, 0, Rect(X, CY - Size div 2, X + Size, CY - Size div 2 + Size), Size, ScaleF(4),
      Color);
    Inc(X, Size + Scale(12));
  end
  else if Item.Icon <> 0 then
  begin
    PaintItemImage(P, nil, Item.Icon, Rect(X, R.Top, X + Scale(16), R.Bottom), Scale(16), 0, Color);
    Inc(X, Scale(28));
  end;
  BadgeW := W11BadgeSize(Item.Badge, Dpi).cx;
  Right := R.Right - Scale(12);
  if BadgeW > 0 then
  begin
    W11DrawBadge(P, Right - BadgeW div 2, CY, Item.Badge, Pal.Accent, Pal.TextOnAccent, Dpi);
    Dec(Right, BadgeW + Scale(8));
  end;
  if Item.Description = '' then
    P.Text(W11Wide(Item.Caption), Rect(X, R.Top, Right, R.Bottom), TextFont(txBody), Color, whLeft, wvCenter,
      [wtEllipsis])
  else
  begin
    { two lines: the caption over the description }
    LineH := TextFont(txBody).Height * 4 div 3;
    P.Text(W11Wide(Item.Caption), Rect(X, CY - LineH, Right, CY), TextFont(txBody), Color, whLeft, wvBottom,
      [wtEllipsis]);
    if State = wsDisabled then Color := Pal.TextDisabled else Color := Pal.TextSecondary;
    P.Text(W11Wide(Item.Description), Rect(X, CY, Right, CY + LineH), TextFont(txCaption), Color, whLeft, wvTop,
      [wtEllipsis]);
  end;
end;

{ ---- TW11TreeNode ---- }

constructor TW11TreeNode.Create(AOwner: TW11TreeNodes; AParent: TW11TreeNode);
begin
  inherited Create;
  FOwner := AOwner;
  FParent := AParent;
end;

destructor TW11TreeNode.Destroy;
var
  I: Integer;
begin
  if FChildren <> nil then
  begin
    for I := FChildren.Count - 1 downto 0 do
      TW11TreeNode(FChildren[I]).Free;
    FChildren.Free;
  end;
  inherited Destroy;
end;

function TW11TreeNode.GetCount: Integer;
begin
  if FChildren = nil then Result := 0 else Result := FChildren.Count;
end;

function TW11TreeNode.GetItem(Index: Integer): TW11TreeNode;
begin
  Result := TW11TreeNode(FChildren[Index]);
end;

function TW11TreeNode.GetHasChildren: Boolean;
begin
  Result := GetCount > 0;
end;

function TW11TreeNode.GetLevel: Integer;
var
  N: TW11TreeNode;
begin
  Result := 0;
  N := FParent;
  while N <> nil do
  begin
    Inc(Result);
    N := N.FParent;
  end;
end;

function TW11TreeNode.GetIndex: Integer;
begin
  Result := FOwner.ListOf(FParent).IndexOf(Self);
end;

function TW11TreeNode.Contains(Node: TW11TreeNode): Boolean;
begin
  while (Node <> nil) and (Node <> Self) do
    Node := Node.FParent;
  Result := Node = Self;
end;

procedure TW11TreeNode.SetText(const Value: string);
begin
  FText := Value;
  FOwner.Changed;
end;

procedure TW11TreeNode.SetIcon(Value: TW11Icon);
begin
  FIcon := Value;
  FOwner.Changed;
end;

procedure TW11TreeNode.SetExpanded(Value: Boolean);
begin
  if Value <> FExpanded then
    FOwner.Tree.SetNodeExpanded(Self, Value);
end;

{ ---- TW11TreeNodes ---- }

constructor TW11TreeNodes.Create(ATree: TW11TreeView);
begin
  inherited Create;
  FTree := ATree;
  FRoots := TList.Create;
end;

destructor TW11TreeNodes.Destroy;
begin
  Inc(FUpdateCount);
  Clear;
  FRoots.Free;
  inherited Destroy;
end;

function TW11TreeNodes.ListOf(Parent: TW11TreeNode): TList;
begin
  if Parent = nil then
    Result := FRoots
  else
  begin
    if Parent.FChildren = nil then
      Parent.FChildren := TList.Create;
    Result := Parent.FChildren;
  end;
end;

function TW11TreeNodes.GetCount: Integer;
begin
  Result := FRoots.Count;
end;

function TW11TreeNodes.GetItem(Index: Integer): TW11TreeNode;
begin
  Result := TW11TreeNode(FRoots[Index]);
end;

function TW11TreeNodes.Add(Parent: TW11TreeNode; const Text: string; Icon: TW11Icon): TW11TreeNode;
begin
  Result := Insert(Parent, ListOf(Parent).Count, Text, Icon);
end;

function TW11TreeNodes.Insert(Parent: TW11TreeNode; Index: Integer; const Text: string;
  Icon: TW11Icon): TW11TreeNode;
begin
  Result := TW11TreeNode.Create(Self, Parent);
  Result.FText := Text;
  Result.FIcon := Icon;
  ListOf(Parent).Insert(Index, Result);
  Changed;
end;

procedure TW11TreeNodes.Delete(Node: TW11TreeNode);
begin
  if Node = nil then Exit;
  if (FTree.FSelected <> nil) and Node.Contains(FTree.FSelected) then
    FTree.FSelected := nil;
  ListOf(Node.FParent).Remove(Node);
  Node.Free;
  Changed;
end;

procedure TW11TreeNodes.Clear;
var
  I: Integer;
begin
  FTree.FSelected := nil;
  for I := FRoots.Count - 1 downto 0 do
    TW11TreeNode(FRoots[I]).Free;
  FRoots.Clear;
  Changed;
end;

procedure TW11TreeNodes.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

procedure TW11TreeNodes.EndUpdate;
begin
  Dec(FUpdateCount);
  if FUpdateCount = 0 then
    Changed;
end;

procedure TW11TreeNodes.Changed;
begin
  if FUpdateCount = 0 then
    FTree.NodesChanged;
end;

function TW11TreeNodes.TotalCount: Integer;

  function CountOf(List: TList): Integer;
  var
    I: Integer;
  begin
    Result := List.Count;
    for I := 0 to List.Count - 1 do
      if TW11TreeNode(List[I]).FChildren <> nil then
        Inc(Result, CountOf(TW11TreeNode(List[I]).FChildren));
  end;

begin
  Result := CountOf(FRoots);
end;

{ ---- TW11TreeView ---- }

constructor TW11TreeView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FRows := TList.Create;
  FNodes := TW11TreeNodes.Create(Self);
  FLines := TStringList.Create;
  TStringList(FLines).OnChange := LinesChanged;
end;

destructor TW11TreeView.Destroy;
begin
  FLines.Free;
  FNodes.Free;
  FNodes := nil;
  FRows.Free;
  inherited Destroy;
end;

procedure TW11TreeView.Loaded;
begin
  inherited Loaded;
  LoadLines;
end;

procedure TW11TreeView.SetLines(Value: TStrings);
begin
  FLines.Assign(Value);
end;

procedure TW11TreeView.LinesChanged(Sender: TObject);
begin
  if not (csLoading in ComponentState) then
    LoadLines;
end;

procedure TW11TreeView.LoadLines;
var
  I, Level, P, Icon: Integer;
  S, Name: string;
  Last: array of TW11TreeNode;
  Parent: TW11TreeNode;
begin
  if FLoadingLines then Exit;
  FLoadingLines := True;
  FNodes.BeginUpdate;
  try
    FNodes.Clear;
    for I := 0 to FLines.Count - 1 do
    begin
      S := FLines[I];
      if Trim(S) = '' then Continue;
      { the level: tabs, or two spaces a level }
      Level := 0;
      P := 1;
      while P <= Length(S) do
        if S[P] = #9 then
        begin
          Inc(Level);
          Inc(P);
        end
        else if (S[P] = ' ') and (P < Length(S)) and (S[P + 1] = ' ') then
        begin
          Inc(Level);
          Inc(P, 2);
        end
        else
          Break;
      S := Trim(Copy(S, P, MaxInt));
      Icon := 0;
      P := Pos('|', S);
      if P > 0 then
      begin
        Name := Trim(Copy(S, P + 1, MaxInt));
        S := Trim(Copy(S, 1, P - 1));
        Icon := W11IconByName(Name);
        if Icon < 0 then Icon := 0;
      end;
      if Level > Length(Last) then Level := Length(Last);
      if Level = 0 then Parent := nil else Parent := Last[Level - 1];
      SetLength(Last, Level + 1);
      Last[Level] := FNodes.Add(Parent, S, Icon);
    end;
  finally
    FNodes.EndUpdate;
    FLoadingLines := False;
  end;
end;

procedure TW11TreeView.NodesChanged;
begin
  FRowsValid := False;
  if not (csDestroying in ComponentState) then
    RowsChanged;
end;

procedure TW11TreeView.EnsureRows;

  procedure AddRows(Node: TW11TreeNode);
  var
    I: Integer;
  begin
    FRows.Add(Node);
    if Node.FExpanded then
      for I := 0 to Node.Count - 1 do
        AddRows(Node[I]);
  end;

var
  I: Integer;
begin
  if FRowsValid then Exit;
  FRowsValid := True;
  FRows.Clear;
  if FNodes = nil then Exit;
  for I := 0 to FNodes.Count - 1 do
    AddRows(FNodes[I]);
end;

function TW11TreeView.RowCount: Integer;
begin
  EnsureRows;
  Result := FRows.Count;
end;

function TW11TreeView.RowNode(Row: Integer): TW11TreeNode;
begin
  EnsureRows;
  if (Row >= 0) and (Row < FRows.Count) then
    Result := TW11TreeNode(FRows[Row])
  else
    Result := nil;
end;

function TW11TreeView.NodeRow(Node: TW11TreeNode): Integer;
begin
  EnsureRows;
  Result := FRows.IndexOf(Node);
end;

function TW11TreeView.AutoRowHeight: Integer;
begin
  Result := 32;
end;

function TW11TreeView.LevelIndent: Integer;
begin
  Result := Scale(20);
end;

function TW11TreeView.RowSelected(Row: Integer): Boolean;
begin
  Result := (FSelected <> nil) and (RowNode(Row) = FSelected);
end;

function TW11TreeView.ChevronRect(Row: Integer): TRect;
var
  R: TRect;
begin
  R := RowRect(Row);
  Result.Left := R.Left + Scale(8) + RowNode(Row).Level * LevelIndent;
  Result.Top := R.Top + Scale(2);
  Result.Right := Result.Left + Scale(24);
  Result.Bottom := R.Bottom - Scale(2);
end;

function TW11TreeView.RowSubPartAt(Row, X, Y: Integer): Integer;
begin
  if RowNode(Row).HasChildren and PtInRect(ChevronRect(Row), Point(X, Y)) then
    Result := 1
  else
    Result := 0;
end;

procedure TW11TreeView.Change;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TW11TreeView.SetSelected(Value: TW11TreeNode);
begin
  if Value = FSelected then Exit;
  FSelected := Value;
  if Value <> nil then
    MakeVisible(Value);
  InvalidateRows;
  Change;
end;

function TW11TreeView.SetNodeExpanded(Node: TW11TreeNode; Value: Boolean): Boolean;
var
  Allow: Boolean;
begin
  Result := False;
  if (Node = nil) or (Node.FExpanded = Value) then Exit;
  Allow := True;
  if Value and Assigned(FOnExpanding) then
    FOnExpanding(Self, Node, Allow)
  else if not Value and Assigned(FOnCollapsing) then
    FOnCollapsing(Self, Node, Allow);
  if not Allow then Exit;
  Node.FExpanded := Value;
  { a node hidden by the collapse gives the selection to the collapsed one }
  if not Value and (FSelected <> nil) and (FSelected <> Node) and Node.Contains(FSelected) then
  begin
    FSelected := Node;
    Change;
  end;
  NodesChanged;
  { the focus stays on the node opened or closed }
  inherited FocusRow(NodeRow(Node), []);
  Result := True;
end;

procedure TW11TreeView.MakeVisible(Node: TW11TreeNode);
var
  N: TW11TreeNode;
  Changed: Boolean;
begin
  if Node = nil then Exit;
  Changed := False;
  N := Node.Parent;
  while N <> nil do
  begin
    if not N.FExpanded then
    begin
      N.FExpanded := True;
      Changed := True;
    end;
    N := N.Parent;
  end;
  if Changed then
    NodesChanged;
  EnsureRowVisible(NodeRow(Node));
end;

procedure TW11TreeView.FullExpand;

  procedure ExpandAll(Node: TW11TreeNode);
  var
    I: Integer;
  begin
    if Node.HasChildren then Node.FExpanded := True;
    for I := 0 to Node.Count - 1 do
      ExpandAll(Node[I]);
  end;

var
  I: Integer;
begin
  for I := 0 to FNodes.Count - 1 do
    ExpandAll(FNodes[I]);
  NodesChanged;
end;

procedure TW11TreeView.FullCollapse;

  procedure CollapseAll(Node: TW11TreeNode);
  var
    I: Integer;
  begin
    Node.FExpanded := False;
    for I := 0 to Node.Count - 1 do
      CollapseAll(Node[I]);
  end;

var
  I: Integer;
begin
  for I := 0 to FNodes.Count - 1 do
    CollapseAll(FNodes[I]);
  if FSelected <> nil then
  begin
    while FSelected.Parent <> nil do
      FSelected := FSelected.Parent;
    Change;
  end;
  NodesChanged;
end;

procedure TW11TreeView.FocusRow(Row: Integer; Shift: TShiftState);
begin
  inherited FocusRow(Row, Shift);
  Selected := RowNode(Row);
end;

procedure TW11TreeView.RowClick(Row, Sub: Integer);
var
  Node: TW11TreeNode;
begin
  Node := RowNode(Row);
  if Node = nil then Exit;
  if Sub = 1 then
    SetNodeExpanded(Node, not Node.FExpanded)
  else
  begin
    Selected := Node;
    if Assigned(FOnNodeClick) then
      FOnNodeClick(Self, Node);
  end;
end;

procedure TW11TreeView.RowDblClick(Row: Integer);
var
  Node: TW11TreeNode;
begin
  Node := RowNode(Row);
  if (Node <> nil) and Node.HasChildren and (PartSub(HotPart) = 0) then
    SetNodeExpanded(Node, not Node.FExpanded);
end;

procedure TW11TreeView.KeyDown(var Key: Word; Shift: TShiftState);
var
  Node: TW11TreeNode;
begin
  Node := RowNode(FocusedRow);
  if (Node <> nil) and (Key in [VK_LEFT, VK_RIGHT]) then
  begin
    if Key = VK_RIGHT then
    begin
      if Node.HasChildren and not Node.FExpanded then
        SetNodeExpanded(Node, True)
      else if Node.HasChildren then
        FocusRow(NodeRow(Node[0]), Shift);
    end
    else if Node.FExpanded then
      SetNodeExpanded(Node, False)
    else if Node.Parent <> nil then
      FocusRow(NodeRow(Node.Parent), Shift);
    Key := 0;
    Exit;
  end;
  inherited KeyDown(Key, Shift);
end;

procedure TW11TreeView.PaintRow(P: TW11Painter; Row: Integer; const R: TRect);
var
  Pal: PW11Palette;
  Node: TW11TreeNode;
  C: TRect;
  X: Integer;
  S: TW11State;
  Color: TW11Color;
  Chevron: TW11Icon;
begin
  Pal := Palette;
  Node := RowNode(Row);
  S := RowState(Row);
  Color := W11TextColor(Pal^, S);
  C := ChevronRect(Row);
  if Node.HasChildren then
  begin
    if Node.FExpanded then Chevron := icoChevronDown else Chevron := icoChevronRight;
    if PartIndex(HotPart) = Row then
      W11DrawGlyphButton(P, C, Chevron, Scale(10), PartState(MakePart(Row, 1)), Pal^, Dpi)
    else
      P.Glyph(Chevron, C, Scale(10), Pal.TextSecondary);
  end;
  X := C.Right + Scale(4);
  if Node.Icon <> 0 then
  begin
    P.Glyph(Node.Icon, Rect(X, R.Top, X + Scale(16), R.Bottom), Scale(16), Color);
    Inc(X, Scale(28));
  end;
  P.Text(W11Wide(Node.Text), Rect(X, R.Top, R.Right - Scale(12), R.Bottom), TextFont(txBody), Color, whLeft,
    wvCenter, [wtEllipsis]);
end;

{ ---- TW11GridView ---- }

constructor TW11GridView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTileWidth := 160;
  FTileHeight := 140;
  FSpacing := 8;
  Width := 520;
  Height := 360;
end;

procedure TW11GridView.SetTileWidth(Value: Integer);
begin
  if Value < 16 then Value := 16;
  FTileWidth := Value;
  RowsChanged;
end;

procedure TW11GridView.SetTileHeight(Value: Integer);
begin
  if Value < 16 then Value := 16;
  FTileHeight := Value;
  RowsChanged;
end;

procedure TW11GridView.SetSpacing(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FSpacing := Value;
  RowsChanged;
end;

function TW11GridView.AutoRowHeight: Integer;
begin
  Result := FTileHeight;
end;

function TW11GridView.ColumnWidth: Integer;
begin
  Result := Scale(FTileWidth);
end;

function TW11GridView.ColumnSpacing: Integer;
begin
  Result := Scale(FSpacing);
end;

function TW11GridView.RowSpacing: Integer;
begin
  Result := Scale(FSpacing);
end;

function TW11GridView.Columns: Integer;
begin
  { as many tiles as fit in the width; the client size needs the window }
  Result := 1;
  if HandleAllocated then
    Result := (ClientWidth - Scale(8) + ColumnSpacing) div (ColumnWidth + ColumnSpacing);
  if Result < 1 then Result := 1;
end;

function TW11GridView.RowShowsPill(Row: Integer): Boolean;
begin
  { a tile shows its selection by an accent border }
  Result := False;
end;

function TW11GridView.CaptionHeight: Integer;
var
  I: Integer;
begin
  Result := Scale(28);
  for I := 0 to RowCount - 1 do
    if Items[RowItem(I)].Description <> '' then
    begin
      Result := Scale(44);
      Exit;
    end;
end;

procedure TW11GridView.PaintRowGround(P: TW11Painter; Row: Integer; const R: TRect);
begin
  W11DrawFrame(P, R, CornerRadius, W11ButtonColors(Palette^, bkStandard, RowState(Row)));
  if RowSelected(Row) then
    P.StrokeRoundRect(R, CornerRadius, ScaleF(2), Palette.Accent);
end;

procedure TW11GridView.PaintFocus(P: TW11Painter);
var
  R: TRect;
begin
  if (FocusedRow < 0) or (FocusedRow >= RowCount) then Exit;
  { round the tile, in the spacing to its neighbours }
  R := RowRect(FocusedRow);
  InflateRect(R, Scale(3), Scale(3));
  W11DrawFocus(P, R, CornerRadius + ScaleF(3), Palette^, Dpi);
end;

procedure TW11GridView.PaintItemContent(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State);
var
  Pal: PW11Palette;
  Item: TW11Item;
  Color: TW11Color;
  CapH, LineH: Integer;
  Img, T: TRect;
begin
  Pal := Palette;
  Item := Items[Index];
  Color := W11TextColor(Pal^, State);
  CapH := CaptionHeight;
  { the picture or the icon over the caption }
  Img := Rect(R.Left + Scale(4), R.Top + Scale(4), R.Right - Scale(4), R.Bottom - CapH);
  PaintItemImage(P, Pictures.Graphic(Index), Item.Icon, Img, Scale(32), CornerRadius, Color);
  T := Rect(R.Left + Scale(10), R.Bottom - CapH, R.Right - Scale(10), R.Bottom - Scale(4));
  if Item.Description = '' then
    P.Text(W11Wide(Item.Caption), T, TextFont(txBody), Color, whLeft, wvCenter, [wtEllipsis])
  else
  begin
    LineH := (T.Bottom - T.Top) div 2;
    P.Text(W11Wide(Item.Caption), Rect(T.Left, T.Top, T.Right, T.Top + LineH), TextFont(txBody), Color, whLeft,
      wvCenter, [wtEllipsis]);
    if State = wsDisabled then Color := Pal.TextDisabled else Color := Pal.TextSecondary;
    P.Text(W11Wide(Item.Description), Rect(T.Left, T.Top + LineH, T.Right, T.Bottom), TextFont(txCaption), Color,
      whLeft, wvCenter, [wtEllipsis]);
  end;
  W11DrawBadge(P, R.Left + Scale(14) + W11BadgeSize(Item.Badge, Dpi).cx div 2, R.Top + Scale(14), Item.Badge,
    Pal.Accent, Pal.TextOnAccent, Dpi);
  { multiple selection: a check in the tile's corner }
  if SelectionMode = smMultiple then
    W11DrawCheckBox(P, Rect(R.Right - Scale(28), R.Top + Scale(8), R.Right - Scale(8), R.Top + Scale(28)),
      CheckStates[Selected[Index]], State, 1, Pal^, Dpi);
end;

{ ---- TW11FlipView ---- }

constructor TW11FlipView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FItems := TW11CallbackItems.Create(Self, TW11Item);
  TW11CallbackItems(FItems).FOnChanged := ContentChanged;
  FPictures := TW11Pictures.Create(Self, TW11PictureItem);
  FPictures.OnChanged := ContentChanged;
  FShowPips := True;
  FSlide := TW11Animation.Create(Self);
  TabStop := True;
  Width := 400;
  Height := 260;
end;

destructor TW11FlipView.Destroy;
begin
  FItems.Free;
  FItems := nil;
  FPictures.Free;
  FPictures := nil;
  inherited Destroy;
end;

procedure TW11FlipView.Loaded;
begin
  inherited Loaded;
  ContentChanged(nil);
end;

procedure TW11FlipView.SetItems(Value: TW11Items);
begin
  FItems.Assign(Value);
end;

procedure TW11FlipView.SetPictures(Value: TW11Pictures);
begin
  FPictures.Assign(Value);
end;

procedure TW11FlipView.ContentChanged(Sender: TObject);
begin
  if (FItems = nil) or (csDestroying in ComponentState) or (csLoading in ComponentState) then Exit;
  if FItemIndex >= FItems.Count then FItemIndex := FItems.Count - 1;
  if FItemIndex < 0 then FItemIndex := 0;
  FSlide.Jump(FItemIndex);
  Invalidate;
end;

procedure TW11FlipView.SetItemIndex(Value: Integer);
begin
  if not (csLoading in ComponentState) then
  begin
    if Value >= FItems.Count then Value := FItems.Count - 1;
    if Value < 0 then Value := 0;
  end;
  if Value = FItemIndex then Exit;
  FItemIndex := Value;
  if csLoading in ComponentState then Exit;
  { the items slide from the one shown to the new one }
  FSlide.AnimateTo(Value, 300, weEaseInOut);
  Invalidate;
  Change;
end;

procedure TW11FlipView.SetShowPips(Value: Boolean);
begin
  FShowPips := Value;
  Invalidate;
end;

procedure TW11FlipView.Change;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TW11FlipView.Next;
begin
  if FItemIndex < FItems.Count - 1 then
    ItemIndex := FItemIndex + 1;
end;

procedure TW11FlipView.Previous;
begin
  if FItemIndex > 0 then
    ItemIndex := FItemIndex - 1;
end;

procedure TW11FlipView.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  Msg.Result := Msg.Result or DLGC_WANTARROWS;
end;

procedure TW11FlipView.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  case Key of
    VK_LEFT, VK_UP: Previous;
    VK_RIGHT, VK_DOWN: Next;
    VK_HOME: ItemIndex := 0;
    VK_END: ItemIndex := FItems.Count - 1;
  else
    Exit;
  end;
  Key := 0;
end;

function TW11FlipView.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
  if not Result then
  begin
    if WheelDelta > 0 then Previous else Next;
    Result := True;
  end;
end;

function TW11FlipView.CornerRadius: Single;
begin
  Result := ScaleF(8);
end;

function TW11FlipView.PrevRect: TRect;
var
  CY: Integer;
begin
  CY := ClientHeight div 2;
  Result := Rect(Scale(8), CY - Scale(20), Scale(28), CY + Scale(20));
end;

function TW11FlipView.NextRect: TRect;
var
  CY: Integer;
begin
  CY := ClientHeight div 2;
  Result := Rect(ClientWidth - Scale(28), CY - Scale(20), ClientWidth - Scale(8), CY + Scale(20));
end;

function TW11FlipView.PipRect(Index: Integer): TRect;
var
  Pitch, X0: Integer;
begin
  Pitch := Scale(12);
  X0 := (ClientWidth - FItems.Count * Pitch) div 2;
  Result := Rect(X0 + Index * Pitch, ClientHeight - Scale(22), X0 + (Index + 1) * Pitch, ClientHeight - Scale(8));
end;

function TW11FlipView.ArrowsShown: Boolean;
begin
  Result := (HotPart <> W11NoPart) and Enabled and not (csDesigning in ComponentState);
end;

function TW11FlipView.PartAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  Result := inherited PartAt(X, Y);
  if Result = W11NoPart then Exit;
  if (FItemIndex > 0) and PtInRect(PrevRect, Point(X, Y)) then
    Result := MakePart(-1, 1)
  else if (FItemIndex < FItems.Count - 1) and PtInRect(NextRect, Point(X, Y)) then
    Result := MakePart(-1, 2)
  else if FShowPips and (FItems.Count > 1) then
    for I := 0 to FItems.Count - 1 do
      if PtInRect(PipRect(I), Point(X, Y)) then
      begin
        Result := MakePart(I, 1);
        Exit;
      end;
end;

procedure TW11FlipView.PartClick(Part: Integer);
begin
  if Part = MakePart(-1, 1) then
    Previous
  else if Part = MakePart(-1, 2) then
    Next
  else if PartIndex(Part) >= 0 then
    ItemIndex := PartIndex(Part)
  else
    inherited PartClick(Part);
end;

procedure TW11FlipView.PaintSurface(P: TW11Painter);
begin
  P.FillRoundRect(ClientRect, CornerRadius, Palette.CardBackground);
  P.StrokeRoundRect(ClientRect, CornerRadius, 1, Palette.CardStroke);
end;

procedure TW11FlipView.PaintItem(P: TW11Painter; Index: Integer; const R: TRect);
var
  Pal: PW11Palette;
  Handled: Boolean;
  Graphic: TGraphic;
  Item: TW11Item;
  Band: TRect;
  CY, LineH: Integer;
begin
  Handled := False;
  if Assigned(FOnPaintItem) then
    FOnPaintItem(Self, P, Index, R, BodyState, Handled);
  if Handled then Exit;
  Pal := Palette;
  Item := FItems[Index];
  Graphic := FPictures.Graphic(Index);
  if Graphic <> nil then
  begin
    { the picture covers the page; its caption on a dark band at the bottom }
    PaintItemImage(P, Graphic, 0, R, 0, 0, 0);
    if Item.Caption <> '' then
    begin
      Band := Rect(R.Left, R.Bottom - Scale(48), R.Right, R.Bottom);
      P.FillRect(Band, $80000000);
      P.Text(W11Wide(Item.Caption), Rect(Band.Left + Scale(16), Band.Top, Band.Right - Scale(16), Band.Bottom),
        TextFont(txBodyStrong), $FFFFFFFF, whLeft, wvCenter, [wtEllipsis]);
    end;
    Exit;
  end;
  { no picture: the icon, the caption and the description in the middle }
  CY := (R.Top + R.Bottom) div 2;
  LineH := TextFont(txSubtitle).Height * 4 div 3;
  PaintItemImage(P, nil, Item.Icon, Rect(R.Left, CY - Scale(64), R.Right, CY - Scale(8)), Scale(48), 0,
    Pal.TextPrimary);
  P.Text(W11Wide(Item.Caption), Rect(R.Left + Scale(16), CY, R.Right - Scale(16), CY + LineH),
    TextFont(txSubtitle), Pal.TextPrimary, whCenter, wvCenter, [wtEllipsis]);
  P.Text(W11Wide(Item.Description), Rect(R.Left + Scale(32), CY + LineH, R.Right - Scale(32), CY + LineH + Scale(44)),
    TextFont(txBody), Pal.TextSecondary, whCenter, wvTop, [wtWrap, wtEllipsis]);
end;

procedure TW11FlipView.PaintContent(P: TW11Painter);
var
  Pal: PW11Palette;
  Pos, Frac: Single;
  Base, X0, I, CX, CY: Integer;
  C: TW11FrameColors;
  R, Strip: TRect;
begin
  if FItems.Count = 0 then Exit;
  Pal := Palette;
  { the item shown and, while sliding, its neighbour: the slide's value is a
    position among the items }
  Pos := FSlide.Value;
  Base := Floor(Pos);
  Frac := Pos - Base;
  X0 := -Round(Frac * ClientWidth);
  P.Save;
  try
    P.ClipRoundRect(ClientRect, CornerRadius);
    if (Base >= 0) and (Base < FItems.Count) then
      PaintItem(P, Base, Rect(X0, 0, X0 + ClientWidth, ClientHeight));
    if (Frac > 0) and (Base + 1 < FItems.Count) then
      PaintItem(P, Base + 1, Rect(X0 + ClientWidth, 0, X0 + 2 * ClientWidth, ClientHeight));
  finally
    P.Restore;
  end;
  if ArrowsShown then
  begin
    if FItemIndex > 0 then
    begin
      C := W11ButtonColors(Pal^, bkStandard, PartState(MakePart(-1, 1)));
      W11DrawFrame(P, PrevRect, ScaleF(4), C);
      P.Glyph(icoChevronLeft, PrevRect, Scale(10), C.Text);
    end;
    if FItemIndex < FItems.Count - 1 then
    begin
      C := W11ButtonColors(Pal^, bkStandard, PartState(MakePart(-1, 2)));
      W11DrawFrame(P, NextRect, ScaleF(4), C);
      P.Glyph(icoChevronRight, NextRect, Scale(10), C.Text);
    end;
  end;
  if FShowPips and (FItems.Count > 1) then
  begin
    { the pips on a pill that keeps them readable over a picture }
    Strip := Rect(PipRect(0).Left - Scale(6), PipRect(0).Top, PipRect(FItems.Count - 1).Right + Scale(6),
      PipRect(0).Bottom);
    P.FillRoundRect(Strip, (Strip.Bottom - Strip.Top) / 2, ArgbFade(Pal.Flyout, 200));
    for I := 0 to FItems.Count - 1 do
    begin
      R := PipRect(I);
      CX := (R.Left + R.Right) div 2;
      CY := (R.Top + R.Bottom) div 2;
      if I = FItemIndex then
        P.FillEllipseF(CX, CY, ScaleF(3), Pal.TextPrimary)
      else if PartState(MakePart(I, 1)) in [wsHover, wsPressed] then
        P.FillEllipseF(CX, CY, ScaleF(2.5), Pal.TextSecondary)
      else
        P.FillEllipseF(CX, CY, ScaleF(2), Pal.TextTertiary);
    end;
  end;
end;

end.
