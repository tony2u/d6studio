{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Panels;

{ Panels that lay their children out by themselves: TW11StackPanel,
  TW11WrapPanel, TW11UniformGrid, TW11Grid, TW11DockPanel; and
  TW11HeaderedContent and TW11Viewbox.

  Class tree, and what to override in a descendant:

    TW11Card (W11Containers)
    +- TW11SurfacePanel      a card that is transparent and borderless by
       |                     default: Surface, Radius, ShowBorder, Padding are
       |                     the card's, so a panel may show a card's ground.
       +- TW11LayoutPanel    places its visible children itself, in one pass,
       |  |                  whenever a child is added, removed, shown, hidden
       |  |                  or resized, when the panel is resized and after a
       |  |                  DPI change - in the designer too. A descendant
       |  |                  places them (Arrange), may order them otherwise
       |  |                  (ChildBefore) and measures its content for
       |  |                  AutoSize (MeasureContent). The children's own
       |  |                  Align and Anchors are ignored: the panel places
       |  |                  them; their Left / Top are the panel's.
       |  +- TW11StackPanel  in a row or a column, Spacing apart.
       |  +- TW11WrapPanel   flowing in rows (or columns) that wrap.
       |  +- TW11UniformGrid in equal cells.
       |  +- TW11Grid        in rows and columns of auto, pixel and star
       |  |                 sizes; Cells place a child (row, column, spans,
       |  |                 alignment), the others fill the free cells.
       |  +- TW11Viewbox     scales its children to fit (at run time).
       |  +- TW11DockPanel   docks its children to its edges in the order of
       |                     the control list, by their Align; the alClient
       |                     ones (else the last child) fill the room left.
       +- TW11HeaderedContent  a header above (or beside) the content; the
                             children align in the content area as usual.

  The order of the children is their order on the screen - the reading order
  (top to bottom, left to right; in a stack along its direction) - so in the
  designer a child dragged past another changes places with it, and a child
  dropped between two goes between them. The dock panel is the exception: it
  docks in the order of the control list (the order the children were made;
  Bring to Front / Send to Back change it), as the docking order decides who
  takes a corner. }

interface

uses Windows, Messages, Classes, Graphics, Controls, W11Paint, W11Theme, W11Visuals, W11Controls,
  W11Containers;

type
  { soVertical: from top to bottom (a column; a header above the content);
    soHorizontal: from left to right (a row; a header at the content's left). }
  TW11Orientation = (soVertical, soHorizontal);

  { Where a child goes across the direction a panel lays out in: over all of
    its room (stretched), or at its start, centre or end in its own size. }
  TW11ChildAlignment = (caStretch, caStart, caCenter, caEnd);

  TW11SurfacePanel = class(TW11Card)
  public
    constructor Create(AOwner: TComponent); override;
  published
    property ShowBorder default False;
    property Surface default sfTransparent;
  end;

  TW11LayoutPanel = class(TW11SurfacePanel)
  private
    FArranging: Boolean;
    FAdjusting: Boolean;
  protected
    procedure AlignControls(AControl: TControl; var Rect: TRect); override;
    function CanAutoSize(var NewWidth, NewHeight: Integer): Boolean; override;
    procedure ScaleMetrics(M, D: Integer); override;

    { ---- for descendants ---- }

    { Places Children (the visible children, in layout order) in R, the
      content area. }
    procedure Arrange(const R: TRect; Children: TList); virtual; abstract;
    { True when A comes before B: the reading order by default (A above B, or
      beside it at its left). }
    function ChildBefore(A, B: TControl): Boolean; virtual;
    { The content's size for AutoSize; -1 for a side the panel does not size. }
    function MeasureContent(Children: TList): TSize; virtual;
    { The visible children in layout order; the caller frees the list. }
    function LayoutChildren: TList;
    { Moves C to R if it is not there already. }
    procedure PlaceChild(C: TControl; const R: TRect);
    { C placed along an axis: Main along X when MainIsX, else along Y. }
    procedure PlaceAxes(C: TControl; MainIsX: Boolean; MainPos, MainLen, CrossPos, CrossLen: Integer);
    { Lays the children out again. }
    procedure Relayout;
    property AutoSize;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TW11StackPanel = class(TW11LayoutPanel)
  private
    FOrientation: TW11Orientation;
    FSpacing: Integer;
    FChildAlignment: TW11ChildAlignment;
    procedure SetOrientation(Value: TW11Orientation);
    procedure SetSpacing(Value: Integer);
    procedure SetChildAlignment(Value: TW11ChildAlignment);
  protected
    procedure Arrange(const R: TRect; Children: TList); override;
    function ChildBefore(A, B: TControl): Boolean; override;
    function MeasureContent(Children: TList): TSize; override;
    procedure ScaleMetrics(M, D: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property AutoSize;
    property ChildAlignment: TW11ChildAlignment read FChildAlignment write SetChildAlignment default caStretch;
    property Orientation: TW11Orientation read FOrientation write SetOrientation default soVertical;
    { The gap between two children in pixels (8 at 96 DPI). }
    property Spacing: Integer read FSpacing write SetSpacing default 8;
  end;

  TW11WrapPanel = class(TW11LayoutPanel)
  private
    FOrientation: TW11Orientation;
    FHorizontalSpacing: Integer;
    FVerticalSpacing: Integer;
    FChildAlignment: TW11ChildAlignment;
    procedure SetOrientation(Value: TW11Orientation);
    procedure SetHorizontalSpacing(Value: Integer);
    procedure SetVerticalSpacing(Value: Integer);
    procedure SetChildAlignment(Value: TW11ChildAlignment);
    function Flow(const R: TRect; Children: TList; Place: Boolean): Integer;
  protected
    procedure Arrange(const R: TRect; Children: TList); override;
    function MeasureContent(Children: TList): TSize; override;
    procedure ScaleMetrics(M, D: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property AutoSize;
    { Where a child goes across its line: the line's start by default. }
    property ChildAlignment: TW11ChildAlignment read FChildAlignment write SetChildAlignment default caStart;
    property HorizontalSpacing: Integer read FHorizontalSpacing write SetHorizontalSpacing default 8;
    { soHorizontal: rows that wrap to the next row; soVertical: columns. }
    property Orientation: TW11Orientation read FOrientation write SetOrientation default soHorizontal;
    property VerticalSpacing: Integer read FVerticalSpacing write SetVerticalSpacing default 8;
  end;

  TW11UniformGrid = class(TW11LayoutPanel)
  private
    FColumns: Integer;
    FRows: Integer;
    FSpacing: Integer;
    FChildAlignment: TW11ChildAlignment;
    procedure SetColumns(Value: Integer);
    procedure SetRows(Value: Integer);
    procedure SetSpacing(Value: Integer);
    procedure SetChildAlignment(Value: TW11ChildAlignment);
  protected
    procedure Arrange(const R: TRect; Children: TList); override;
    procedure ScaleMetrics(M, D: Integer); override;
    { The grid's columns and rows for Count children. }
    procedure GridSize(Count: Integer; out Cols, RowCount: Integer); virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    { A child's place in its cell, on both axes. }
    property ChildAlignment: TW11ChildAlignment read FChildAlignment write SetChildAlignment default caStretch;
    { 0: as many as make the grid squarest. }
    property Columns: Integer read FColumns write SetColumns default 0;
    property Rows: Integer read FRows write SetRows default 0;
    property Spacing: Integer read FSpacing write SetSpacing default 8;
  end;

  TW11Grid = class;

  TW11GridSizeKind = (gsAuto, gsPixel, gsStar);

  { A row or a column of a TW11Grid: gsAuto (as large as its largest child),
    gsPixel (Value pixels) or gsStar (a Value-weighted share of what is left). }
  TW11GridDefinition = class(TCollectionItem)
  private
    FKind: TW11GridSizeKind;
    FValue: Integer;
    procedure SetKind(Value: TW11GridSizeKind);
    procedure SetValue(Value: Integer);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(Collection: TCollection); override;
    procedure Assign(Source: TPersistent); override;
  published
    property Kind: TW11GridSizeKind read FKind write SetKind default gsStar;
    property Value: Integer read FValue write SetValue default 1;
  end;

  TW11GridDefinitions = class(TOwnedCollection)
  private
    function GetItem(Index: Integer): TW11GridDefinition;
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    function Add: TW11GridDefinition;
    property Items[Index: Integer]: TW11GridDefinition read GetItem; default;
  end;

  TW11CellHAlign = (chStretch, chLeft, chCenter, chRight);
  TW11CellVAlign = (cvStretch, cvTop, cvCenter, cvBottom);

  { A child's place in a TW11Grid. }
  TW11GridCell = class(TCollectionItem)
  private
    FControl: TControl;
    FRow, FColumn, FRowSpan, FColumnSpan: Integer;
    FHorzAlign: TW11CellHAlign;
    FVertAlign: TW11CellVAlign;
    procedure SetControl(Value: TControl);
    procedure SetInt(Index, Value: Integer);
    procedure SetHorzAlign(Value: TW11CellHAlign);
    procedure SetVertAlign(Value: TW11CellVAlign);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(Collection: TCollection); override;
    procedure Assign(Source: TPersistent); override;
    function Grid: TW11Grid;
  published
    property Column: Integer index 1 read FColumn write SetInt default 0;
    property ColumnSpan: Integer index 3 read FColumnSpan write SetInt default 1;
    property Control: TControl read FControl write SetControl;
    property HorzAlign: TW11CellHAlign read FHorzAlign write SetHorzAlign default chStretch;
    property Row: Integer index 0 read FRow write SetInt default 0;
    property RowSpan: Integer index 2 read FRowSpan write SetInt default 1;
    property VertAlign: TW11CellVAlign read FVertAlign write SetVertAlign default cvStretch;
  end;

  TW11GridCells = class(TOwnedCollection)
  private
    function GetItem(Index: Integer): TW11GridCell;
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    function Add: TW11GridCell;
    { The cell that places Control, nil when none. }
    function CellOf(Control: TControl): TW11GridCell;
    property Items[Index: Integer]: TW11GridCell read GetItem; default;
  end;

  TW11Grid = class(TW11LayoutPanel)
  private
    FRowDefinitions: TW11GridDefinitions;
    FColumnDefinitions: TW11GridDefinitions;
    FCells: TW11GridCells;
    FRowSpacing: Integer;
    FColumnSpacing: Integer;
    procedure SetRowDefinitions(Value: TW11GridDefinitions);
    procedure SetColumnDefinitions(Value: TW11GridDefinitions);
    procedure SetCells(Value: TW11GridCells);
    procedure SetRowSpacing(Value: Integer);
    procedure SetColumnSpacing(Value: Integer);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Loaded; override;
    procedure Arrange(const R: TRect; Children: TList); override;
    procedure ScaleMetrics(M, D: Integer); override;
    { Sizes the tracks of one axis: Starts[] and Sizes[] of Count tracks in
      Avail pixels, AutoSizes[] the auto tracks' needs. }
    procedure SolveAxis(Defs: TW11GridDefinitions; Count, Avail, Spacing: Integer;
      const AutoSizes: array of Integer; var Starts, Sizes: array of Integer); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property Cells: TW11GridCells read FCells write SetCells;
    property ColumnDefinitions: TW11GridDefinitions read FColumnDefinitions write SetColumnDefinitions;
    property ColumnSpacing: Integer read FColumnSpacing write SetColumnSpacing default 0;
    property RowDefinitions: TW11GridDefinitions read FRowDefinitions write SetRowDefinitions;
    property RowSpacing: Integer read FRowSpacing write SetRowSpacing default 0;
  end;

  TW11HeaderedContent = class(TW11SurfacePanel)
  private
    FHeader: string;
    FHeaderStyle: TW11TextStyle;
    FOrientation: TW11Orientation;
    FHeaderSpacing: Integer;
    procedure SetHeader(const Value: string);
    procedure SetHeaderStyle(Value: TW11TextStyle);
    procedure SetOrientation(Value: TW11Orientation);
    procedure SetHeaderSpacing(Value: Integer);
  protected
    function ContentInsets: TRect; override;
    procedure ScaleMetrics(M, D: Integer); override;
    procedure PaintContent(P: TW11Painter); override;
    { The header's size in pixels (0 x 0 without a header). }
    function HeaderSize: TSize; virtual;
    { Draws the header in R. }
    procedure PaintHeader(P: TW11Painter; const R: TRect); virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property Header: string read FHeader write SetHeader;
    { The gap between the header and the content (8 px at 96 DPI). }
    property HeaderSpacing: Integer read FHeaderSpacing write SetHeaderSpacing default 8;
    property HeaderStyle: TW11TextStyle read FHeaderStyle write SetHeaderStyle default txBodyStrong;
    { soVertical: the header above the content; soHorizontal: at its left. }
    property Orientation: TW11Orientation read FOrientation write SetOrientation default soVertical;
    property SystemFont;
  end;

  TW11ViewboxStretch = (vsUniform, vsUniformToFill, vsFill);
  TW11StretchDirection = (vdBoth, vdUpOnly, vdDownOnly);

  TW11Viewbox = class(TW11LayoutPanel)
  private
    FStretch: TW11ViewboxStretch;
    FStretchDirection: TW11StretchDirection;
    FEntries: TList;
    procedure SetStretch(Value: TW11ViewboxStretch);
    procedure SetStretchDirection(Value: TW11StretchDirection);
    function EntryOf(C: TControl): Integer;
    procedure DropEntries(KeepOnly: TList);
  protected
    procedure Arrange(const R: TRect; Children: TList); override;
    procedure ScaleMetrics(M, D: Integer); override;
    { The scales (X and Y, 1 = design size) for content of design size
      DesignW x DesignH in the room W x H. }
    procedure ComputeScale(W, H, DesignW, DesignH: Integer; out SX, SY: Double); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Puts the children back to their design size and forgets it: the next
      layout takes their bounds then as the design size (after a change made
      to them in code). }
    procedure ResetDesignSize;
  published
    property Stretch: TW11ViewboxStretch read FStretch write SetStretch default vsUniform;
    property StretchDirection: TW11StretchDirection read FStretchDirection write SetStretchDirection
      default vdBoth;
  end;

  { The Community Toolkit's DockPanel. Each child docks to the side its Align
    names - alTop, alBottom, alLeft, alRight; alNone and alCustom dock left -
    taking that edge of the room left by the children before it, at its own
    height (top, bottom) or width (left, right). The alClient children fill
    the room the docked ones leave; without one, the last child fills it when
    LastChildFill. }
  TW11DockPanel = class(TW11LayoutPanel)
  private
    FLastChildFill: Boolean;
    FSpacing: Integer;
    procedure SetLastChildFill(Value: Boolean);
    procedure SetSpacing(Value: Integer);
  protected
    procedure Arrange(const R: TRect; Children: TList); override;
    function ChildBefore(A, B: TControl): Boolean; override;
    procedure ScaleMetrics(M, D: Integer); override;
    { The edge Child docks to (alTop, alBottom, alLeft or alRight), or alClient
      for a child that fills the room left. By default its Align, alNone and
      alCustom as alLeft. }
    function DockSide(Child: TControl): TAlign; virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    { The last child fills the room left when no child is alClient. }
    property LastChildFill: Boolean read FLastChildFill write SetLastChildFill default True;
    { The gap after each docked child, in pixels at 96 DPI. }
    property Spacing: Integer read FSpacing write SetSpacing default 0;
  end;

implementation

uses SysUtils, W11Compat;

type
  TControlAccess = class(TControl);

{ ---- TW11SurfacePanel ---- }

constructor TW11SurfacePanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Surface := sfTransparent;
  ShowBorder := False;
end;

{ ---- TW11LayoutPanel ---- }

constructor TW11LayoutPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 240;
  Height := 160;
end;

function TW11LayoutPanel.ChildBefore(A, B: TControl): Boolean;
begin
  { overlapping rows: left to right; else top to bottom }
  if (A.Top < B.Top + B.Height) and (B.Top < A.Top + A.Height) then
    Result := A.Left < B.Left
  else
    Result := A.Top < B.Top;
end;

function TW11LayoutPanel.LayoutChildren: TList;
var
  I, J: Integer;
  C: TControl;
begin
  Result := TList.Create;
  for I := 0 to ControlCount - 1 do
  begin
    C := Controls[I];
    if not C.Visible then Continue;
    { a stable insertion: equals keep the order of the control list }
    J := Result.Count;
    while (J > 0) and ChildBefore(C, TControl(Result[J - 1])) do
      Dec(J);
    Result.Insert(J, C);
  end;
end;

procedure TW11LayoutPanel.PlaceChild(C: TControl; const R: TRect);
begin
  if (C.Left <> R.Left) or (C.Top <> R.Top) or (C.Width <> R.Right - R.Left) or
    (C.Height <> R.Bottom - R.Top) then
    C.SetBounds(R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top);
end;

procedure TW11LayoutPanel.PlaceAxes(C: TControl; MainIsX: Boolean; MainPos, MainLen, CrossPos,
  CrossLen: Integer);
begin
  if MainIsX then
    PlaceChild(C, Rect(MainPos, CrossPos, MainPos + MainLen, CrossPos + CrossLen))
  else
    PlaceChild(C, Rect(CrossPos, MainPos, CrossPos + CrossLen, MainPos + MainLen));
end;

{ A child's place across a span: Start and Span of the room, Size its own. }
procedure AlignInSpan(Start, Span, Size: Integer; A: TW11ChildAlignment; out Pos, Len: Integer);
begin
  Len := Size;
  case A of
    caStart: Pos := Start;
    caCenter: Pos := Start + (Span - Size) div 2;
    caEnd: Pos := Start + Span - Size;
  else
    begin
      Pos := Start;
      Len := Span;
    end;
  end;
end;

{ The size of C along X (AlongX) or Y. }
function SizeAlong(C: TControl; AlongX: Boolean): Integer;
begin
  if AlongX then Result := C.Width else Result := C.Height;
end;

{ R's start and length along X (AlongX) or Y. }
procedure SpanOf(const R: TRect; AlongX: Boolean; out Start, Len: Integer);
begin
  if AlongX then
  begin
    Start := R.Left;
    Len := R.Right - R.Left;
  end
  else
  begin
    Start := R.Top;
    Len := R.Bottom - R.Top;
  end;
end;

procedure TW11LayoutPanel.AlignControls(AControl: TControl; var Rect: TRect);
var
  List: TList;
begin
  if FArranging or not HandleAllocated or (csDestroying in ComponentState) then Exit;
  FArranging := True;
  List := LayoutChildren;
  try
    Arrange(ContentRect, List);
  finally
    List.Free;
    FArranging := False;
  end;
  if AutoSize and not FAdjusting then
  begin
    FAdjusting := True;
    try
      AdjustSize;
    finally
      FAdjusting := False;
    end;
  end;
end;

function TW11LayoutPanel.MeasureContent(Children: TList): TSize;
begin
  Result.cx := -1;
  Result.cy := -1;
end;

function TW11LayoutPanel.CanAutoSize(var NewWidth, NewHeight: Integer): Boolean;
var
  List: TList;
  S: TSize;
  CR: TRect;
begin
  Result := HandleAllocated;
  if not Result then Exit;
  List := LayoutChildren;
  try
    S := MeasureContent(List);
  finally
    List.Free;
  end;
  CR := ContentRect;
  if S.cx >= 0 then NewWidth := S.cx + ClientWidth - (CR.Right - CR.Left);
  if S.cy >= 0 then NewHeight := S.cy + ClientHeight - (CR.Bottom - CR.Top);
end;

procedure TW11LayoutPanel.Relayout;
begin
  if HandleAllocated and not (csLoading in ComponentState) then
    Realign;
end;

procedure TW11LayoutPanel.ScaleMetrics(M, D: Integer);
begin
  inherited ScaleMetrics(M, D);
  Relayout;
end;

{ ---- TW11StackPanel ---- }

constructor TW11StackPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSpacing := 8;
end;

procedure TW11StackPanel.SetOrientation(Value: TW11Orientation);
begin
  FOrientation := Value;
  Relayout;
end;

procedure TW11StackPanel.SetSpacing(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FSpacing := Value;
  Relayout;
end;

procedure TW11StackPanel.SetChildAlignment(Value: TW11ChildAlignment);
begin
  FChildAlignment := Value;
  Relayout;
end;

procedure TW11StackPanel.ScaleMetrics(M, D: Integer);
begin
  FSpacing := ScaleDpiValue(FSpacing, M, D);
  inherited ScaleMetrics(M, D);
end;

function TW11StackPanel.ChildBefore(A, B: TControl): Boolean;
begin
  { along the stack, by the children's centres }
  if FOrientation = soVertical then
    Result := 2 * A.Top + A.Height < 2 * B.Top + B.Height
  else
    Result := 2 * A.Left + A.Width < 2 * B.Left + B.Width;
end;

procedure TW11StackPanel.Arrange(const R: TRect; Children: TList);
var
  I, Pos, MainStart, MainLen, CrossStart, CrossLen, CPos, CLen: Integer;
  MainIsX: Boolean;
  C: TControl;
begin
  MainIsX := FOrientation = soHorizontal;
  SpanOf(R, MainIsX, MainStart, MainLen);
  SpanOf(R, not MainIsX, CrossStart, CrossLen);
  Pos := MainStart;
  for I := 0 to Children.Count - 1 do
  begin
    C := TControl(Children[I]);
    AlignInSpan(CrossStart, CrossLen, SizeAlong(C, not MainIsX), FChildAlignment, CPos, CLen);
    PlaceAxes(C, MainIsX, Pos, SizeAlong(C, MainIsX), CPos, CLen);
    Inc(Pos, SizeAlong(C, MainIsX) + FSpacing);
  end;
end;

function TW11StackPanel.MeasureContent(Children: TList): TSize;
var
  I, Main, Cross: Integer;
  MainIsX: Boolean;
  C: TControl;
begin
  MainIsX := FOrientation = soHorizontal;
  Main := 0;
  Cross := 0;
  for I := 0 to Children.Count - 1 do
  begin
    C := TControl(Children[I]);
    Inc(Main, SizeAlong(C, MainIsX));
    if I > 0 then Inc(Main, FSpacing);
    if SizeAlong(C, not MainIsX) > Cross then Cross := SizeAlong(C, not MainIsX);
  end;
  { a stretched stack takes its cross size from the panel, not from the children }
  if FChildAlignment = caStretch then Cross := -1;
  if MainIsX then
  begin
    Result.cx := Main;
    Result.cy := Cross;
  end
  else
  begin
    Result.cx := Cross;
    Result.cy := Main;
  end;
end;

{ ---- TW11DockPanel ---- }

constructor TW11DockPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FLastChildFill := True;
end;

procedure TW11DockPanel.SetLastChildFill(Value: Boolean);
begin
  FLastChildFill := Value;
  Relayout;
end;

procedure TW11DockPanel.SetSpacing(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FSpacing := Value;
  Relayout;
end;

procedure TW11DockPanel.ScaleMetrics(M, D: Integer);
begin
  FSpacing := ScaleDpiValue(FSpacing, M, D);
  inherited ScaleMetrics(M, D);
end;

function TW11DockPanel.ChildBefore(A, B: TControl): Boolean;
begin
  { the control list's order: LayoutChildren's insertion is stable }
  Result := False;
end;

function TW11DockPanel.DockSide(Child: TControl): TAlign;
begin
  Result := Child.Align;
  if Result in [alNone, alCustom] then
    Result := alLeft;
end;

procedure TW11DockPanel.Arrange(const R: TRect; Children: TList);
var
  I, Last: Integer;
  Room: TRect;
  C: TControl;
  Side: TAlign;
  AnyFill: Boolean;
begin
  AnyFill := False;
  for I := 0 to Children.Count - 1 do
    if DockSide(TControl(Children[I])) = alClient then
      AnyFill := True;
  Last := -1;
  if FLastChildFill and not AnyFill then
    Last := Children.Count - 1;
  Room := R;
  for I := 0 to Children.Count - 1 do
  begin
    C := TControl(Children[I]);
    Side := DockSide(C);
    if (Side = alClient) or (I = Last) then Continue;
    case Side of
      alTop:
        begin
          PlaceChild(C, Rect(Room.Left, Room.Top, Room.Right, Room.Top + C.Height));
          Inc(Room.Top, C.Height + FSpacing);
        end;
      alBottom:
        begin
          PlaceChild(C, Rect(Room.Left, Room.Bottom - C.Height, Room.Right, Room.Bottom));
          Dec(Room.Bottom, C.Height + FSpacing);
        end;
      alRight:
        begin
          PlaceChild(C, Rect(Room.Right - C.Width, Room.Top, Room.Right, Room.Bottom));
          Dec(Room.Right, C.Width + FSpacing);
        end;
    else
      begin
        PlaceChild(C, Rect(Room.Left, Room.Top, Room.Left + C.Width, Room.Bottom));
        Inc(Room.Left, C.Width + FSpacing);
      end;
    end;
    { the room never turns inside out: what docks later gets no room }
    if Room.Right < Room.Left then Room.Right := Room.Left;
    if Room.Bottom < Room.Top then Room.Bottom := Room.Top;
  end;
  for I := 0 to Children.Count - 1 do
  begin
    C := TControl(Children[I]);
    if (DockSide(C) = alClient) or (I = Last) then
      PlaceChild(C, Room);
  end;
end;

{ ---- TW11WrapPanel ---- }

constructor TW11WrapPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FOrientation := soHorizontal;
  FHorizontalSpacing := 8;
  FVerticalSpacing := 8;
  FChildAlignment := caStart;
end;

procedure TW11WrapPanel.SetOrientation(Value: TW11Orientation);
begin
  FOrientation := Value;
  Relayout;
end;

procedure TW11WrapPanel.SetHorizontalSpacing(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FHorizontalSpacing := Value;
  Relayout;
end;

procedure TW11WrapPanel.SetVerticalSpacing(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FVerticalSpacing := Value;
  Relayout;
end;

procedure TW11WrapPanel.SetChildAlignment(Value: TW11ChildAlignment);
begin
  FChildAlignment := Value;
  Relayout;
end;

procedure TW11WrapPanel.ScaleMetrics(M, D: Integer);
begin
  FHorizontalSpacing := ScaleDpiValue(FHorizontalSpacing, M, D);
  FVerticalSpacing := ScaleDpiValue(FVerticalSpacing, M, D);
  inherited ScaleMetrics(M, D);
end;

{ Flows Children in lines in R (placing them when Place); returns the extent
  of the lines across (the height of the rows, the width of the columns). }
function TW11WrapPanel.Flow(const R: TRect; Children: TList; Place: Boolean): Integer;
var
  MainIsX: Boolean;
  MainStart, MainLen, CrossStart, CrossLen, MainGap, CrossGap: Integer;
  Pos, Line, LineSize, First, I: Integer;

  procedure FinishLine(Last: Integer);
  var
    J, P, CPos, CLen: Integer;
    C: TControl;
  begin
    if Place then
    begin
      P := MainStart;
      for J := First to Last do
      begin
        C := TControl(Children[J]);
        AlignInSpan(Line, LineSize, SizeAlong(C, not MainIsX), FChildAlignment, CPos, CLen);
        PlaceAxes(C, MainIsX, P, SizeAlong(C, MainIsX), CPos, CLen);
        Inc(P, SizeAlong(C, MainIsX) + MainGap);
      end;
    end;
    Inc(Line, LineSize + CrossGap);
  end;

var
  C: TControl;
begin
  MainIsX := FOrientation = soHorizontal;
  SpanOf(R, MainIsX, MainStart, MainLen);
  SpanOf(R, not MainIsX, CrossStart, CrossLen);
  if MainIsX then
  begin
    MainGap := FHorizontalSpacing;
    CrossGap := FVerticalSpacing;
  end
  else
  begin
    MainGap := FVerticalSpacing;
    CrossGap := FHorizontalSpacing;
  end;
  Pos := MainStart;
  Line := CrossStart;
  LineSize := 0;
  First := 0;
  for I := 0 to Children.Count - 1 do
  begin
    C := TControl(Children[I]);
    { a child that does not fit goes to the next line, unless it is the line's first }
    if (I > First) and (Pos + SizeAlong(C, MainIsX) > MainStart + MainLen) then
    begin
      FinishLine(I - 1);
      First := I;
      Pos := MainStart;
      LineSize := 0;
    end;
    Inc(Pos, SizeAlong(C, MainIsX) + MainGap);
    if SizeAlong(C, not MainIsX) > LineSize then LineSize := SizeAlong(C, not MainIsX);
  end;
  if Children.Count > 0 then
  begin
    FinishLine(Children.Count - 1);
    Result := Line - CrossGap - CrossStart;
  end
  else
    Result := 0;
end;

procedure TW11WrapPanel.Arrange(const R: TRect; Children: TList);
begin
  Flow(R, Children, True);
end;

function TW11WrapPanel.MeasureContent(Children: TList): TSize;
var
  Extent: Integer;
begin
  { the lines wrap at the panel's width (rows) or height (columns): the other side follows }
  Extent := Flow(ContentRect, Children, False);
  if FOrientation = soHorizontal then
  begin
    Result.cx := -1;
    Result.cy := Extent;
  end
  else
  begin
    Result.cx := Extent;
    Result.cy := -1;
  end;
end;

{ ---- TW11UniformGrid ---- }

constructor TW11UniformGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSpacing := 8;
end;

procedure TW11UniformGrid.SetColumns(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FColumns := Value;
  Relayout;
end;

procedure TW11UniformGrid.SetRows(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FRows := Value;
  Relayout;
end;

procedure TW11UniformGrid.SetSpacing(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FSpacing := Value;
  Relayout;
end;

procedure TW11UniformGrid.SetChildAlignment(Value: TW11ChildAlignment);
begin
  FChildAlignment := Value;
  Relayout;
end;

procedure TW11UniformGrid.ScaleMetrics(M, D: Integer);
begin
  FSpacing := ScaleDpiValue(FSpacing, M, D);
  inherited ScaleMetrics(M, D);
end;

procedure TW11UniformGrid.GridSize(Count: Integer; out Cols, RowCount: Integer);
begin
  if Count < 1 then Count := 1;
  Cols := FColumns;
  RowCount := FRows;
  if (Cols = 0) and (RowCount = 0) then
  begin
    Cols := 1;
    while Cols * Cols < Count do Inc(Cols);
  end;
  if Cols = 0 then
    Cols := (Count + RowCount - 1) div RowCount;
  if RowCount = 0 then
    RowCount := (Count + Cols - 1) div Cols;
end;

procedure TW11UniformGrid.Arrange(const R: TRect; Children: TList);
var
  Cols, RowCount, I, Col, Row, CellW, CellH, X0, Y0, X1, Y1, XP, XL, YP, YL: Integer;
  C: TControl;
begin
  GridSize(Children.Count, Cols, RowCount);
  CellW := (R.Right - R.Left) - (Cols - 1) * FSpacing;
  CellH := (R.Bottom - R.Top) - (RowCount - 1) * FSpacing;
  for I := 0 to Children.Count - 1 do
  begin
    C := TControl(Children[I]);
    Col := I mod Cols;
    Row := I div Cols;
    { every cell's edges from the whole, so that no rounding accumulates }
    X0 := R.Left + MulDiv(CellW, Col, Cols) + Col * FSpacing;
    X1 := R.Left + MulDiv(CellW, Col + 1, Cols) + Col * FSpacing;
    Y0 := R.Top + MulDiv(CellH, Row, RowCount) + Row * FSpacing;
    Y1 := R.Top + MulDiv(CellH, Row + 1, RowCount) + Row * FSpacing;
    AlignInSpan(X0, X1 - X0, C.Width, FChildAlignment, XP, XL);
    AlignInSpan(Y0, Y1 - Y0, C.Height, FChildAlignment, YP, YL);
    PlaceChild(C, Rect(XP, YP, XP + XL, YP + YL));
  end;
end;

{ ---- TW11GridDefinition ---- }

constructor TW11GridDefinition.Create(Collection: TCollection);
begin
  inherited Create(Collection);
  FKind := gsStar;
  FValue := 1;
end;

procedure TW11GridDefinition.Assign(Source: TPersistent);
begin
  if Source is TW11GridDefinition then
  begin
    FKind := TW11GridDefinition(Source).Kind;
    FValue := TW11GridDefinition(Source).Value;
    Changed(False);
  end
  else
    inherited Assign(Source);
end;

function TW11GridDefinition.GetDisplayName: string;
begin
  case FKind of
    gsAuto: Result := 'Auto';
    gsPixel: Result := IntToStr(FValue) + ' px';
  else
    if FValue = 1 then Result := '*' else Result := IntToStr(FValue) + '*';
  end;
end;

procedure TW11GridDefinition.SetKind(Value: TW11GridSizeKind);
begin
  FKind := Value;
  Changed(False);
end;

procedure TW11GridDefinition.SetValue(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FValue := Value;
  Changed(False);
end;

{ ---- TW11GridDefinitions ---- }

function TW11GridDefinitions.Add: TW11GridDefinition;
begin
  Result := TW11GridDefinition(inherited Add);
end;

function TW11GridDefinitions.GetItem(Index: Integer): TW11GridDefinition;
begin
  Result := TW11GridDefinition(inherited Items[Index]);
end;

procedure TW11GridDefinitions.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TW11Grid then
    TW11Grid(Owner).Relayout;
end;

{ ---- TW11GridCell ---- }

constructor TW11GridCell.Create(Collection: TCollection);
begin
  inherited Create(Collection);
  FRowSpan := 1;
  FColumnSpan := 1;
end;

procedure TW11GridCell.Assign(Source: TPersistent);
var
  S: TW11GridCell;
begin
  if Source is TW11GridCell then
  begin
    S := TW11GridCell(Source);
    FRow := S.Row;
    FColumn := S.Column;
    FRowSpan := S.RowSpan;
    FColumnSpan := S.ColumnSpan;
    FHorzAlign := S.HorzAlign;
    FVertAlign := S.VertAlign;
    SetControl(S.Control);
  end
  else
    inherited Assign(Source);
end;

function TW11GridCell.Grid: TW11Grid;
begin
  if (Collection <> nil) and (TW11GridCells(Collection).Owner is TW11Grid) then
    Result := TW11Grid(TW11GridCells(Collection).Owner)
  else
    Result := nil;
end;

function TW11GridCell.GetDisplayName: string;
begin
  if FControl <> nil then
    Result := Format('%s (%d, %d)', [FControl.Name, FRow, FColumn])
  else
    Result := inherited GetDisplayName;
end;

procedure TW11GridCell.SetControl(Value: TControl);
begin
  FControl := Value;
  if (Value <> nil) and (Grid <> nil) then
    Value.FreeNotification(Grid);
  Changed(False);
end;

procedure TW11GridCell.SetInt(Index, Value: Integer);
begin
  if Index >= 2 then
  begin
    if Value < 1 then Value := 1;
  end
  else if Value < 0 then
    Value := 0;
  case Index of
    0: FRow := Value;
    1: FColumn := Value;
    2: FRowSpan := Value;
  else
    FColumnSpan := Value;
  end;
  Changed(False);
end;

procedure TW11GridCell.SetHorzAlign(Value: TW11CellHAlign);
begin
  FHorzAlign := Value;
  Changed(False);
end;

procedure TW11GridCell.SetVertAlign(Value: TW11CellVAlign);
begin
  FVertAlign := Value;
  Changed(False);
end;

{ ---- TW11GridCells ---- }

function TW11GridCells.Add: TW11GridCell;
begin
  Result := TW11GridCell(inherited Add);
end;

function TW11GridCells.GetItem(Index: Integer): TW11GridCell;
begin
  Result := TW11GridCell(inherited Items[Index]);
end;

function TW11GridCells.CellOf(Control: TControl): TW11GridCell;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if Items[I].Control = Control then
    begin
      Result := Items[I];
      Exit;
    end;
  Result := nil;
end;

procedure TW11GridCells.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TW11Grid then
    TW11Grid(Owner).Relayout;
end;

{ ---- TW11Grid ---- }

constructor TW11Grid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FRowDefinitions := TW11GridDefinitions.Create(Self, TW11GridDefinition);
  FColumnDefinitions := TW11GridDefinitions.Create(Self, TW11GridDefinition);
  FCells := TW11GridCells.Create(Self, TW11GridCell);
end;

destructor TW11Grid.Destroy;
begin
  FCells.Free;
  FCells := nil;
  FColumnDefinitions.Free;
  FRowDefinitions.Free;
  inherited Destroy;
end;

procedure TW11Grid.Loaded;
begin
  inherited Loaded;
  Relayout;
end;

procedure TW11Grid.Notification(AComponent: TComponent; Operation: TOperation);
var
  I: Integer;
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (FCells <> nil) then
    for I := 0 to FCells.Count - 1 do
      if FCells[I].FControl = AComponent then
        FCells[I].FControl := nil;
end;

procedure TW11Grid.SetRowDefinitions(Value: TW11GridDefinitions);
begin
  FRowDefinitions.Assign(Value);
end;

procedure TW11Grid.SetColumnDefinitions(Value: TW11GridDefinitions);
begin
  FColumnDefinitions.Assign(Value);
end;

procedure TW11Grid.SetCells(Value: TW11GridCells);
begin
  FCells.Assign(Value);
end;

procedure TW11Grid.SetRowSpacing(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FRowSpacing := Value;
  Relayout;
end;

procedure TW11Grid.SetColumnSpacing(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FColumnSpacing := Value;
  Relayout;
end;

procedure TW11Grid.ScaleMetrics(M, D: Integer);

  procedure ScaleDefs(Defs: TW11GridDefinitions);
  var
    I: Integer;
  begin
    for I := 0 to Defs.Count - 1 do
      if Defs[I].Kind = gsPixel then
        Defs[I].FValue := ScaleDpiValue(Defs[I].FValue, M, D);
  end;

begin
  ScaleDefs(FRowDefinitions);
  ScaleDefs(FColumnDefinitions);
  FRowSpacing := ScaleDpiValue(FRowSpacing, M, D);
  FColumnSpacing := ScaleDpiValue(FColumnSpacing, M, D);
  inherited ScaleMetrics(M, D);
end;

procedure TW11Grid.SolveAxis(Defs: TW11GridDefinitions; Count, Avail, Spacing: Integer;
  const AutoSizes: array of Integer; var Starts, Sizes: array of Integer);
var
  I, Fixed, Stars, Left, Given, LastStar, Pos: Integer;
  Kind: TW11GridSizeKind;
  Value: Integer;
begin
  Fixed := Spacing * (Count - 1);
  Stars := 0;
  LastStar := -1;
  for I := 0 to Count - 1 do
  begin
    if I < Defs.Count then
    begin
      Kind := Defs[I].Kind;
      Value := Defs[I].Value;
    end
    else
    begin
      Kind := gsStar;
      Value := 1;
    end;
    case Kind of
      gsAuto: Sizes[I] := AutoSizes[I];
      gsPixel: Sizes[I] := Value;
    else
      begin
        Sizes[I] := -Value;   { a star's weight, until what is left is known }
        Inc(Stars, Value);
        LastStar := I;
      end;
    end;
    if Sizes[I] > 0 then Inc(Fixed, Sizes[I]);
  end;
  Left := Avail - Fixed;
  if Left < 0 then Left := 0;
  Given := 0;
  for I := 0 to Count - 1 do
    if Sizes[I] <= 0 then
      if (I < Defs.Count) and (Defs[I].Kind <> gsStar) then
        Sizes[I] := 0
      else if Stars = 0 then
        Sizes[I] := 0
      else if I = LastStar then
        Sizes[I] := Left - Given   { the last star takes what rounding left over }
      else
      begin
        Sizes[I] := MulDiv(Left, -Sizes[I], Stars);
        Inc(Given, Sizes[I]);
      end;
  Pos := 0;
  for I := 0 to Count - 1 do
  begin
    Starts[I] := Pos;
    Inc(Pos, Sizes[I] + Spacing);
  end;
end;

procedure TW11Grid.Arrange(const R: TRect; Children: TList);
var
  RowCount, ColCount, I, J, K, Free: Integer;
  RowStart, RowSize, ColStart, ColSize, RowAuto, ColAuto: array of Integer;
  Place: array of TRect;    { each child's row, column, row span, column span }
  Taken: array of Boolean;
  C: TControl;
  Cell: TW11GridCell;
  X0, X1, Y0, Y1, XP, XL, YP, YL: Integer;
  HA: TW11ChildAlignment;
  VA: TW11ChildAlignment;
const
  HMap: array[TW11CellHAlign] of TW11ChildAlignment = (caStretch, caStart, caCenter, caEnd);
  VMap: array[TW11CellVAlign] of TW11ChildAlignment = (caStretch, caStart, caCenter, caEnd);

  function IsAuto(Defs: TW11GridDefinitions; Index: Integer): Boolean;
  begin
    Result := (Index < Defs.Count) and (Defs[Index].Kind = gsAuto);
  end;

begin
  RowCount := FRowDefinitions.Count;
  if RowCount < 1 then RowCount := 1;
  ColCount := FColumnDefinitions.Count;
  if ColCount < 1 then ColCount := 1;
  SetLength(Place, Children.Count);
  SetLength(Taken, RowCount * ColCount);
  { the placed children first: their cells are taken }
  for I := 0 to Children.Count - 1 do
  begin
    Cell := FCells.CellOf(TControl(Children[I]));
    if Cell = nil then
    begin
      Place[I] := Rect(-1, -1, 1, 1);
      Continue;
    end;
    Place[I].Top := Cell.Row;
    Place[I].Left := Cell.Column;
    if Place[I].Top > RowCount - 1 then Place[I].Top := RowCount - 1;
    if Place[I].Left > ColCount - 1 then Place[I].Left := ColCount - 1;
    Place[I].Bottom := Cell.RowSpan;
    Place[I].Right := Cell.ColumnSpan;
    if Place[I].Top + Place[I].Bottom > RowCount then Place[I].Bottom := RowCount - Place[I].Top;
    if Place[I].Left + Place[I].Right > ColCount then Place[I].Right := ColCount - Place[I].Left;
    for J := Place[I].Top to Place[I].Top + Place[I].Bottom - 1 do
      for K := Place[I].Left to Place[I].Left + Place[I].Right - 1 do
        Taken[J * ColCount + K] := True;
  end;
  { the others in the free cells, row by row; when none is free, the last cell }
  Free := 0;
  for I := 0 to Children.Count - 1 do
    if Place[I].Top < 0 then
    begin
      while (Free < RowCount * ColCount) and Taken[Free] do Inc(Free);
      if Free < RowCount * ColCount then
      begin
        Place[I] := Rect(Free mod ColCount, Free div ColCount, 1, 1);
        Taken[Free] := True;
      end
      else
        Place[I] := Rect(ColCount - 1, RowCount - 1, 1, 1);
    end;
  { the auto tracks are as large as their largest child that spans no other }
  SetLength(RowAuto, RowCount);
  SetLength(ColAuto, ColCount);
  for I := 0 to Children.Count - 1 do
  begin
    C := TControl(Children[I]);
    if (Place[I].Bottom = 1) and (C.Height > RowAuto[Place[I].Top]) then RowAuto[Place[I].Top] := C.Height;
    if (Place[I].Right = 1) and (C.Width > ColAuto[Place[I].Left]) then ColAuto[Place[I].Left] := C.Width;
  end;
  SetLength(RowStart, RowCount);
  SetLength(RowSize, RowCount);
  SetLength(ColStart, ColCount);
  SetLength(ColSize, ColCount);
  SolveAxis(FRowDefinitions, RowCount, R.Bottom - R.Top, FRowSpacing, RowAuto, RowStart, RowSize);
  SolveAxis(FColumnDefinitions, ColCount, R.Right - R.Left, FColumnSpacing, ColAuto, ColStart, ColSize);
  for I := 0 to Children.Count - 1 do
  begin
    C := TControl(Children[I]);
    Cell := FCells.CellOf(C);
    X0 := R.Left + ColStart[Place[I].Left];
    X1 := R.Left + ColStart[Place[I].Left + Place[I].Right - 1] + ColSize[Place[I].Left + Place[I].Right - 1];
    Y0 := R.Top + RowStart[Place[I].Top];
    Y1 := R.Top + RowStart[Place[I].Top + Place[I].Bottom - 1] + RowSize[Place[I].Top + Place[I].Bottom - 1];
    if Cell <> nil then
    begin
      HA := HMap[Cell.HorzAlign];
      VA := VMap[Cell.VertAlign];
    end
    else
    begin
      HA := caStretch;
      VA := caStretch;
    end;
    { a child in an auto track keeps its size along it: the track is measured from it }
    if (HA = caStretch) and (Place[I].Right = 1) and IsAuto(FColumnDefinitions, Place[I].Left) then HA := caStart;
    if (VA = caStretch) and (Place[I].Bottom = 1) and IsAuto(FRowDefinitions, Place[I].Top) then VA := caStart;
    AlignInSpan(X0, X1 - X0, C.Width, HA, XP, XL);
    AlignInSpan(Y0, Y1 - Y0, C.Height, VA, YP, YL);
    PlaceChild(C, Rect(XP, YP, XP + XL, YP + YL));
  end;
end;

{ ---- TW11HeaderedContent ---- }

constructor TW11HeaderedContent.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FHeaderStyle := txBodyStrong;
  FHeaderSpacing := 8;
end;

procedure TW11HeaderedContent.SetHeader(const Value: string);
begin
  FHeader := Value;
  Realign;
  Invalidate;
end;

procedure TW11HeaderedContent.SetHeaderStyle(Value: TW11TextStyle);
begin
  FHeaderStyle := Value;
  Realign;
  Invalidate;
end;

procedure TW11HeaderedContent.SetOrientation(Value: TW11Orientation);
begin
  FOrientation := Value;
  Realign;
  Invalidate;
end;

procedure TW11HeaderedContent.SetHeaderSpacing(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FHeaderSpacing := Value;
  Realign;
  Invalidate;
end;

procedure TW11HeaderedContent.ScaleMetrics(M, D: Integer);
begin
  FHeaderSpacing := ScaleDpiValue(FHeaderSpacing, M, D);
  inherited ScaleMetrics(M, D);
end;

function TW11HeaderedContent.HeaderSize: TSize;
begin
  if FHeader = '' then
  begin
    Result.cx := 0;
    Result.cy := 0;
  end
  else
    Result := W11TextExtent(W11Wide(FHeader), TextFont(FHeaderStyle));
end;

function TW11HeaderedContent.ContentInsets: TRect;
var
  S: TSize;
begin
  Result := inherited ContentInsets;
  S := HeaderSize;
  if S.cy = 0 then Exit;
  if FOrientation = soVertical then
    Inc(Result.Top, S.cy + FHeaderSpacing)
  else
    Inc(Result.Left, S.cx + FHeaderSpacing);
end;

procedure TW11HeaderedContent.PaintHeader(P: TW11Painter; const R: TRect);
begin
  P.Text(W11Wide(FHeader), R, TextFont(FHeaderStyle), W11TextColor(Palette^, BodyState), whLeft, wvTop,
    [wtEllipsis]);
end;

procedure TW11HeaderedContent.PaintContent(P: TW11Painter);
var
  S: TSize;
  R: TRect;
begin
  inherited PaintContent(P);
  S := HeaderSize;
  if S.cy = 0 then Exit;
  { the header inside the padding, before the content }
  if FOrientation = soVertical then
    R := Rect(Padding.Left, Padding.Top, ClientWidth - Padding.Right, Padding.Top + S.cy)
  else
    R := Rect(Padding.Left, Padding.Top, Padding.Left + S.cx + 1, ClientHeight - Padding.Bottom);
  PaintHeader(P, R);
end;

{ ---- TW11Viewbox ---- }

type
  PViewboxEntry = ^TViewboxEntry;
  TViewboxEntry = record
    Control: TControl;
    Design: TRect;       { the child's bounds at scale 1 }
    Applied: Integer;    { the scale its subtree has now, in thousandths }
  end;

constructor TW11Viewbox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FEntries := TList.Create;
end;

destructor TW11Viewbox.Destroy;
begin
  DropEntries(nil);
  FEntries.Free;
  inherited Destroy;
end;

procedure TW11Viewbox.SetStretch(Value: TW11ViewboxStretch);
begin
  FStretch := Value;
  Relayout;
end;

procedure TW11Viewbox.SetStretchDirection(Value: TW11StretchDirection);
begin
  FStretchDirection := Value;
  Relayout;
end;

function TW11Viewbox.EntryOf(C: TControl): Integer;
begin
  for Result := 0 to FEntries.Count - 1 do
    if PViewboxEntry(FEntries[Result]).Control = C then Exit;
  Result := -1;
end;

{ Frees the entries of children no longer in KeepOnly (all when nil). }
procedure TW11Viewbox.DropEntries(KeepOnly: TList);
var
  I: Integer;
begin
  for I := FEntries.Count - 1 downto 0 do
    if (KeepOnly = nil) or (KeepOnly.IndexOf(PViewboxEntry(FEntries[I]).Control) < 0) then
    begin
      Dispose(PViewboxEntry(FEntries[I]));
      FEntries.Delete(I);
    end;
end;

procedure TW11Viewbox.ResetDesignSize;
var
  I: Integer;
  E: PViewboxEntry;
begin
  for I := 0 to FEntries.Count - 1 do
  begin
    E := PViewboxEntry(FEntries[I]);
    if E.Applied <> 1000 then
      TControlAccess(E.Control).ChangeScale(1000, E.Applied);
    E.Control.BoundsRect := E.Design;
  end;
  DropEntries(nil);
  Relayout;
end;

procedure TW11Viewbox.ScaleMetrics(M, D: Integer);
var
  I: Integer;
  E: PViewboxEntry;
begin
  { the design sizes follow the DPI as the children do }
  for I := 0 to FEntries.Count - 1 do
  begin
    E := PViewboxEntry(FEntries[I]);
    E.Design := ScaleDpiRect(E.Design, M, D);
  end;
  inherited ScaleMetrics(M, D);
end;

procedure TW11Viewbox.ComputeScale(W, H, DesignW, DesignH: Integer; out SX, SY: Double);
begin
  SX := W / DesignW;
  SY := H / DesignH;
  case FStretch of
    vsUniform:
      begin
        if SY < SX then SX := SY;
        SY := SX;
      end;
    vsUniformToFill:
      begin
        if SY > SX then SX := SY;
        SY := SX;
      end;
  end;
  case FStretchDirection of
    vdUpOnly:
      begin
        if SX < 1 then SX := 1;
        if SY < 1 then SY := 1;
      end;
    vdDownOnly:
      begin
        if SX > 1 then SX := 1;
        if SY > 1 then SY := 1;
      end;
  end;
end;

procedure TW11Viewbox.Arrange(const R: TRect; Children: TList);
var
  I, Applied: Integer;
  E: PViewboxEntry;
  C: TControl;
  Box: TRect;
  SX, SY, OX, OY: Double;
begin
  { in the designer the children keep their design size: the form file keeps that }
  if csDesigning in ComponentState then Exit;
  DropEntries(Children);
  for I := 0 to Children.Count - 1 do
  begin
    C := TControl(Children[I]);
    if EntryOf(C) < 0 then
    begin
      New(E);
      E.Control := C;
      E.Design := C.BoundsRect;
      E.Applied := 1000;
      FEntries.Add(E);
    end;
  end;
  if FEntries.Count = 0 then Exit;
  { the design content: the box round the children's design bounds }
  Box := PViewboxEntry(FEntries[0]).Design;
  for I := 1 to FEntries.Count - 1 do
    UnionRect(Box, Box, PViewboxEntry(FEntries[I]).Design);
  if (Box.Right <= Box.Left) or (Box.Bottom <= Box.Top) then Exit;
  ComputeScale(R.Right - R.Left, R.Bottom - R.Top, Box.Right - Box.Left, Box.Bottom - Box.Top, SX, SY);
  OX := R.Left + ((R.Right - R.Left) - (Box.Right - Box.Left) * SX) / 2;
  OY := R.Top + ((R.Bottom - R.Top) - (Box.Bottom - Box.Top) * SY) / 2;
  { the subtree (grandchildren, fonts) scaled by the smaller scale }
  if SY < SX then Applied := Round(SY * 1000) else Applied := Round(SX * 1000);
  if Applied < 1 then Applied := 1;
  for I := 0 to FEntries.Count - 1 do
  begin
    E := PViewboxEntry(FEntries[I]);
    if E.Applied <> Applied then
    begin
      TControlAccess(E.Control).ChangeScale(Applied, E.Applied);
      E.Applied := Applied;
    end;
    { the child itself always from its design bounds, so that nothing accumulates }
    PlaceChild(E.Control, Rect(Round(OX + (E.Design.Left - Box.Left) * SX),
      Round(OY + (E.Design.Top - Box.Top) * SY), Round(OX + (E.Design.Right - Box.Left) * SX),
      Round(OY + (E.Design.Bottom - Box.Top) * SY)));
  end;
end;

end.
