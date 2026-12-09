{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdTabStrip;

{ D6 Studio - tabs. Every tab of the IDE is drawn by
  UIDrawTab: flat, the chosen one in the window colour, outlined by the views' flat line.
  * TSdTabStrip: a strip of tabs on a side of the view it switches - the tabs of the dock's
    groups (TSdDockTabs: below, above, left or right of the view), the Code /
    Design tabs of a form unit's page (below) and the inspector's Properties / Events (above).
    The tab under the pointer hot. A tab may show an icon before its title (TabImage of
    TabImages) and a title in a colour of its own (TabTextColor). A tab is as long as its title
    and icon; when the strip is too short they are cut down alike (TabFit tfShrink, the default) -
    or, a strip above or below its view (the palette bar's categories), they stay in one row that
    arrows at its right end and the wheel scroll, the chosen tab brought into view (tfScroll).
    Painted through a bitmap it keeps and never erased (no flicker); a change of the hot or the
    chosen tab repaints those two tabs only.
  * TSdFileTabs: the editor's file tabs - Windows' tab control (it scrolls its tabs and keeps
    every file name), painted over with the same tabs and close boxes; the row of tabs only. }

interface

uses
  Windows, Messages, Classes, Graphics, Controls, ComCtrls, CommCtrl, ImgList, SdUI;

type
  TSdTabCloseEvent = procedure(Sender: TObject; Index: Integer) of object;
  { tab FromIndex is now at ToIndex (TStrings.Move: the others between them moved one place) }
  TSdTabMoveEvent = procedure(Sender: TObject; FromIndex, ToIndex: Integer) of object;

{ A tab dragged along its row - the file tabs, the dock's tab strips: Lo..Hi its span along the
  row, X the pointer, Dir the move's direction along it (X less where the pointer was before).
  1: it changes places with the next tab (HasNext) - the pointer, moving on, reached that tab
  (passed the dragged tab's end); -1: with the tab before it (HasPrev) - moving back, the pointer
  reached that one; 0: it stays. Only the direction of the move counts: after a step the pointer
  may lie over the neighbour (a longer one), and the tab goes back only when the pointer moves
  back. A fast move passes several: ask again after each step }
function TabReorderStep(X, Dir, Lo, Hi: Integer; HasPrev, HasNext: Boolean): Integer;

type
  { what a strip does with tabs longer than it: cut them down alike, scroll them }
  TSdTabFit = (tfShrink, tfScroll);

  TSdTabStrip = class(TSdControl)
  private
    FTabs: TStringList;
    FTabIndex: Integer;
    FRects: array of TRect;
    FHot: Integer;
    FSide: TUITabSide;
    FImages: TCustomImageList;
    FAtEnd: Boolean;
    FLines: array[0..1] of Boolean;   // OuterLine, InnerLine
    FTabFit: TSdTabFit;
    FFirstTab: Integer;               // tfScroll: the first tab shown
    FMaxFirst: Integer;               // ... the last it can be: the rest fit from there
    FScrolls: Boolean;                // ... the tabs longer than the strip: the arrows shown
    FHotArrow: Integer;               // ... the arrow under the pointer (0 back, 1 on; -1 none)
    FOpenOuter: Boolean;              // the chosen tab without the line along its outer edge (OpenOuter)
    FOpenStart: Boolean;              // ... the first tab without its line at the row's start
    FWheel: Integer;                  // ... parts of wheel notches (UIWheelSteps)
    FOnChange: TNotifyEvent;
    FOnTabPress: TNotifyEvent;
    procedure SetTabFit(Value: TSdTabFit);
    procedure ArrangeScroll;
    function ArrowRect(Index: Integer): TRect;
    function ArrowAt(X, Y: Integer): Integer;
    function CanScroll(Index: Integer): Boolean;
    procedure ScrollTabs(First: Integer);
    procedure WMMouseWheel(var Message: TWMMouseWheel); message WM_MOUSEWHEEL;
    procedure SetImages(Value: TCustomImageList);
    function GetLine(Index: Integer): Boolean;
    procedure SetLine(Index: Integer; Value: Boolean);
    function GetTabs: TStrings;
    procedure SetTabIndex(Value: Integer);
    procedure SetSide(Value: TUITabSide);
    procedure SetAtEnd(Value: Boolean);
    procedure SetHot(Value: Integer);
    procedure InvalidateTab(Index: Integer);
    procedure TabsChanged(Sender: TObject);
    procedure Arrange;
    procedure CMMouseLeave(var Message: TMessage); message CM_MOUSELEAVE;
  protected
    procedure PaintBuffer(C: TCanvas); override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    { a click (either button) on another tab: by default it becomes the chosen one and
      OnChange follows }
    procedure Choose(Index: Integer); virtual;
    { a tab's name in DebugPositions: by default its title }
    function TabName(Index: Integer): string; virtual;
    { the icon of TabImages before a tab's title: -1 none (the default) }
    function TabImage(Index: Integer): Integer; virtual;
    { the list of the tabs' icons: by default Images }
    function TabImages: TCustomImageList; virtual;
    { a tab's title colour: clNone (the default) the state's }
    function TabTextColor(Index: Integer): TColor; virtual;
    { a gap (GroupGap) before tab Index along the strip: a group of tabs begins there - the dock's edge strip of its
      unpinned groups; False (the default) }
    function TabGapBefore(Index: Integer): Boolean; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function TabAt(X, Y: Integer): Integer;       // -1: no tab there
    function TabRect(Index: Integer): TRect;
    { where tab Index starts and ends along the strip (top to bottom on a left or right strip) }
    procedure TabSpan(Index: Integer; out Lo, Hi: Integer);
    function Vertical: Boolean;                   // left or right of the view: tabs top to bottom
    { the tabs become the strings and objects of Items - made again (one repaint) only when they
      differ from what the strip has }
    procedure SetItems(Items: TStrings);
    function TabObject(Index: Integer): TObject;  // Tabs.Objects[Index]
    { test mode: 'name@start-end,...' - every tab's place along the strip (TabSpan) }
    function DebugPositions: string;
    { the tabs' icons (TabImage) or title colours (TabTextColor) changed, or the images of their
      list: measured and painted again }
    procedure LooksChanged;
    property Side: TUITabSide read FSide write SetSide;   // where the strip lies next to the view
    { the tabs at the strip's end - its right, or its foot when it is left or right of the view -, the
      room before them empty; off (the default): from its start }
    property AtEnd: Boolean read FAtEnd write SetAtEnd;
    property PopupMenu;                           // a right click: after the tab under it is chosen
    property Images: TCustomImageList read FImages write SetImages;   // the tabs' icons (TabImage)
    { the views' flat line along the strip's outer edge (the side away from its view): a strip inside
      a view, between its content and the dock's tabs - the view's groups (the Watch List's, Messages') }
    property OuterLine: Boolean index 0 read GetLine write SetLine;
    { the views' flat line along the strip's edge towards its view, under every tab: a strip above a
      view's content that has no frame of its own (a flat split view's tabs: History) }
    property InnerLine: Boolean index 1 read GetLine write SetLine;
    { tabs longer than the strip (TSdTabFit): tfShrink cut down alike (the default), or on a strip above or below
      its view tfScroll - the tabs at their length, the arrows at its right end and the wheel scrolling them, the
      chosen tab brought into view }
    property TabFit: TSdTabFit read FTabFit write SetTabFit;
    { tfScroll: the tabs scrolled until tab Index is shown whole (as far as they scroll), and its left neighbour when
      it would be the first shown - also when it is chosen (a click, TabIndex) and when the strip changes size }
    procedure ScrollIntoView(Index: Integer);
    { the chosen tab without the line and the accent along its outer edge: a strip whose outer edge meets another line
      (the palette bar's tabs, under the line of the page's bar above) }
    property OpenOuter: Boolean read FOpenOuter write FOpenOuter;
    { the chosen tab without its line at the row's start when it is the first tab (on a strip above or below its
      view) }
    property OpenStart: Boolean read FOpenStart write FOpenStart;
    property Tabs: TStrings read GetTabs;         // titles (Objects free for the owner)
    property TabIndex: Integer read FTabIndex write SetTabIndex;   // setting it calls no OnChange
    property OnChange: TNotifyEvent read FOnChange write FOnChange;   // a click chose a tab
    { a left press on a tab - the chosen one too, which changes nothing - after it was chosen: what the
      strip switches takes the keyboard (a press on the tab shown while another view has it) }
    property OnTabPress: TNotifyEvent read FOnTabPress write FOnTabPress;
  end;

  { The file tabs: Windows' tab control measures, scrolls and hit-tests the tabs and keeps their
    titles (also names outside the code page: SetTabTextW); it is the row of tabs only (the pages
    lie below it, beside it Back and Forward: TAppBuilder's FTabRow), painted over with the tabs as
    UIDrawTab's. A click on a tab's close box calls OnClose instead of choosing the tab. A tab
    pressed (and so chosen) and dragged along the row changes places with a neighbour the moment
    the pointer reaches it, in the direction the pointer moves (TabReorderStep, as the dock's tabs;
    OnMove after each step; in rows - MultiLine, Editor Options' Multi-line file tabs - it changes
    places with the tab the pointer is over); Esc or another window taking the mouse puts it back
    where it was. }
  TSdFileTabs = class(TTabControl)
  private
    FCloser: TSdPressBoxes;
    FHotTab: Integer;
    FOnClose: TSdTabCloseEvent;
    FPress: Integer;              // the tab the left button went down on (-1: none); it moves while dragged
    FPressOrigin: Integer;        // ... its place when the press began
    FLastX: Integer;              // ... where the pointer was at the last move (the press first)
    FDragging: Boolean;           // ... the pointer moved with the button down: the row holds the mouse
    FItemHeight: Integer;         // the tabs' height as comctl32 makes them (0: not measured yet)
    FRowInset: Integer;           // where comctl32 begins a row of tabs, from the control's left (FitRowHeight)
    FOnMove: TSdTabMoveEvent;
    FKeyboardIn: Boolean;
    function BoxOf(Index: Integer; out R: TRect): Boolean;
    procedure SetHotTab(Value: Integer);
    procedure SetKeyboardIn(Value: Boolean);
    procedure DragTo(Index: Integer);
    procedure EndPress;
    procedure PressCancelled(Sender: TObject);
    procedure CMMouseLeave(var Message: TMessage); message CM_MOUSELEAVE;
    procedure WMCaptureChanged(var Message: TMessage); message WM_CAPTURECHANGED;
    procedure WMLButtonDown(var Message: TWMLButtonDown); message WM_LBUTTONDOWN;
    procedure WMLButtonDblClk(var Message: TWMLButtonDblClk); message WM_LBUTTONDBLCLK;
    procedure WMLButtonUp(var Message: TWMLButtonUp); message WM_LBUTTONUP;
    procedure WMMouseMove(var Message: TWMMouseMove); message WM_MOUSEMOVE;
    procedure WMPaint(var Message: TWMPaint); message WM_PAINT;
  protected
    procedure CreateWnd; override;
    procedure PaintWindow(DC: HDC); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function RowHeight: Integer;                  // the height of the tabs (in rows: the first row's)
    function StripHeight: Integer;                // ... of every row of them
    { a tab's place as it is drawn: the control's, the first row from the control's top }
    function TabBand(Index: Integer): TRect;
    { the left edge of Windows' scroll arrows of the row (an up-down control while the tabs do not fit
      one row), client coordinates; -1: none }
    function ArrowsLeft: Integer;
    { the tabs' height (TabHeight): comctl32's own less RowTrim, raised when the row would be lower
      than MinHeight: what lies beside them in the row (Back / Forward) is as high as the row }
    procedure FitRowHeight(MinHeight: Integer);
    { the room comctl32 leaves before a row's first tab (2 px), measured with the height by
      FitRowHeight - not scrolled then -; 0 before: what holds the control may let it start that
      far left of its own edge, so that the first tab lines up with the pages below }
    property RowInset: Integer read FRowInset;
    { the keyboard is in the pages the tabs choose: the chosen tab in UIFocusColors, else in the
      window colour as the other strips' chosen tabs }
    property KeyboardIn: Boolean read FKeyboardIn write SetKeyboardIn;
    function TabTextW(Index: Integer): WideString;
    procedure SetTabTextW(Index: Integer; const W: WideString);
    { a modified file's tab: a green dot where its close box is (others a grey one), the box in its
      place under the pointer (kept as the tab's object: it moves with the tab) }
    function TabModified(Index: Integer): Boolean;
    procedure SetTabModified(Index: Integer; Value: Boolean);
    { tab FromIndex to ToIndex with its title and object, the chosen tab still chosen (no OnChange,
      no OnMove: the caller moves what belongs to the tabs) }
    procedure MoveTab(FromIndex, ToIndex: Integer);
    { test mode: 'title@left-right/box left,top,right,bottom;...' (client coordinates; the titles
      as DebugTitle gives them) }
    function DebugTabs: string;
    function DebugTitle(Index: Integer): string;      // test mode: the title, '*' after it when modified
    property OnClose: TSdTabCloseEvent read FOnClose write FOnClose;
    { a dragged tab changed places (MoveTab done): what belongs to the tabs follows }
    property OnMove: TSdTabMoveEvent read FOnMove write FOnMove;
  end;

implementation

uses
  SysUtils, SdEncoding;

const
  TabPad = 8;            // between the title and the ends of its tab
  MinTab = 32;            // a tab is cut down to this when the strip is too short
  GroupGap = 8;           // before a tab that begins a group (TabGapBefore)

function TabReorderStep(X, Dir, Lo, Hi: Integer; HasPrev, HasNext: Boolean): Integer;
begin
  if (Dir > 0) and HasNext and (X >= Hi) then Result := 1
  else if (Dir < 0) and HasPrev and (X < Lo) then Result := -1
  else Result := 0;
end;

{ ---------------------------------------------------------------- TSdTabStrip }

constructor TSdTabStrip.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque] - [csAcceptsControls, csSetCaption];
  FTabs := TStringList.Create;
  FTabs.OnChange := TabsChanged;
  FTabIndex := -1;
  FHot := -1;
  FHotArrow := -1;
  Height := UIDockTabHeight;
  Buffered := True;
  RedrawWhole := True;
end;

destructor TSdTabStrip.Destroy;
begin
  FTabs.Free;
  inherited;
end;

procedure TSdTabStrip.SetTabFit(Value: TSdTabFit);
begin
  if Value = FTabFit then Exit;
  FTabFit := Value;
  FFirstTab := 0;
  FHotArrow := -1;
  LooksChanged;
end;

function TSdTabStrip.GetTabs: TStrings;
begin
  Result := FTabs;
end;


procedure TSdTabStrip.TabsChanged(Sender: TObject);
begin
  if FTabIndex >= FTabs.Count then FTabIndex := FTabs.Count - 1;
  FHot := -1;
  Arrange;
  Invalidate;
end;

procedure TSdTabStrip.SetTabIndex(Value: Integer);
begin
  if (Value < -1) or (Value >= FTabs.Count) then Value := -1;
  if Value <> FTabIndex then
  begin
    InvalidateTab(FTabIndex);
    FTabIndex := Value;
    InvalidateTab(FTabIndex);
    if FTabFit = tfScroll then ScrollIntoView(Value);
  end;
end;

procedure TSdTabStrip.SetHot(Value: Integer);
begin
  if Value = FHot then Exit;
  InvalidateTab(FHot);
  FHot := Value;
  InvalidateTab(FHot);
end;

procedure TSdTabStrip.InvalidateTab(Index: Integer);
var
  R: TRect;
begin
  if (Index < 0) or (Index > High(FRects)) or not HandleAllocated then Exit;
  R := FRects[Index];
  InvalidateRect(Handle, @R, False);
end;

procedure TSdTabStrip.SetItems(Items: TStrings);
var
  I: Integer;
  Same: Boolean;
begin
  Same := Items.Count = FTabs.Count;
  for I := 0 to Items.Count - 1 do
    if Same and ((FTabs.Objects[I] <> Items.Objects[I]) or (FTabs[I] <> Items[I])) then Same := False;
  if not Same then FTabs.Assign(Items);         // one change (TStrings.Assign: BeginUpdate)
end;

function TSdTabStrip.TabObject(Index: Integer): TObject;
begin
  Result := FTabs.Objects[Index];
end;

function TSdTabStrip.TabName(Index: Integer): string;
begin
  Result := FTabs[Index];
end;

function TSdTabStrip.TabImage(Index: Integer): Integer;
begin
  Result := -1;
end;

function TSdTabStrip.TabImages: TCustomImageList;
begin
  Result := FImages;
end;

function TSdTabStrip.TabTextColor(Index: Integer): TColor;
begin
  Result := clNone;
end;

function TSdTabStrip.TabGapBefore(Index: Integer): Boolean;
begin
  Result := False;
end;

procedure TSdTabStrip.SetImages(Value: TCustomImageList);
begin
  if Value = FImages then Exit;
  FImages := Value;
  LooksChanged;
end;

procedure TSdTabStrip.LooksChanged;
begin
  Arrange;
  Invalidate;
end;

function TSdTabStrip.DebugPositions: string;
var
  I, Lo, Hi: Integer;
begin
  Result := '';
  for I := 0 to FTabs.Count - 1 do
  begin
    if I > 0 then Result := Result + ',';
    TabSpan(I, Lo, Hi);
    Result := Result + Format('%s@%d-%d', [TabName(I), Lo, Hi]);
  end;
end;

procedure TSdTabStrip.SetSide(Value: TUITabSide);
begin
  if Value = FSide then Exit;
  FSide := Value;
  Arrange;
  Invalidate;
end;

procedure TSdTabStrip.SetAtEnd(Value: Boolean);
begin
  if Value = FAtEnd then Exit;
  FAtEnd := Value;
  FHot := -1;
  Arrange;
  Invalidate;
end;

function TSdTabStrip.Vertical: Boolean;
begin
  Result := FSide in [tsLeft, tsRight];
end;

type
  TTabWidths = array of Integer;

{ every tab as long as its title and its icon, measured on the screen, so that it works before the strip has a window }
function MeasureTabs(Strip: TSdTabStrip; out Total: Integer): TTabWidths;
var
  I: Integer;
  DC: HDC;
  Old: HGDIOBJ;
begin
  SetLength(Result, Strip.Tabs.Count);
  Total := 0;
  DC := GetDC(0);
  Old := SelectObject(DC, UIFont.Handle);
  try
    for I := 0 to Strip.Tabs.Count - 1 do
    begin
      Result[I] := UITextWidth(DC, Strip.Tabs[I]) + 2 * TabPad + UITabImageRoom(Strip.TabImages, Strip.TabImage(I));
      Inc(Total, Result[I]);
    end;
  finally
    SelectObject(DC, Old);
    ReleaseDC(0, DC);
  end;
end;

{ tfScroll: the tabs at their length from the first shown, the arrows after them while they are longer than the
  strip; a tab before the first, or past the arrows, has no place (an empty rectangle), the last one shown is cut
  where the arrows begin. The first tab shown goes no further than the one from which the rest fit }
procedure TSdTabStrip.ArrangeScroll;
var
  I, X, Total, Avail, Sum: Integer;
  W: TTabWidths;
begin
  W := MeasureTabs(Self, Total);
  SetLength(FRects, FTabs.Count);
  FScrolls := Total > Width;
  Avail := Width;                         // where the tabs end
  if FScrolls then Dec(Avail, 2 * UIScrollArrowWidth);
  FMaxFirst := 0;
  if FScrolls then
  begin
    FMaxFirst := FTabs.Count - 1;
    Sum := 0;
    for I := FTabs.Count - 1 downto 0 do
    begin
      Inc(Sum, W[I]);
      if Sum > Avail then Break;
      FMaxFirst := I;
    end;
  end;
  if FFirstTab > FMaxFirst then FFirstTab := FMaxFirst;
  if FFirstTab < 0 then FFirstTab := 0;
  X := 0;
  for I := 0 to FTabs.Count - 1 do
    if (I < FFirstTab) or (X >= Avail) then FRects[I] := Rect(0, 0, 0, 0)
    else
    begin
      FRects[I] := Rect(X, 0, X + W[I], Height);
      if FRects[I].Right > Avail then FRects[I].Right := Avail;
      Inc(X, W[I]);
    end;
end;

{ tfScroll's arrows at the strip's right end: 0 back, 1 on - above InnerLine }
function TSdTabStrip.ArrowRect(Index: Integer): TRect;
begin
  Result := Rect(Width - (2 - Index) * UIScrollArrowWidth, 0, Width - (1 - Index) * UIScrollArrowWidth, Height);
  if FLines[1] then Dec(Result.Bottom);
end;

function TSdTabStrip.ArrowAt(X, Y: Integer): Integer;
begin
  Result := -1;
  if not FScrolls then Exit;
  if PtInRect(ArrowRect(0), Point(X, Y)) then Result := 0
  else if PtInRect(ArrowRect(1), Point(X, Y)) then Result := 1;
end;

{ the arrow scrolls: tabs lie beyond it }
function TSdTabStrip.CanScroll(Index: Integer): Boolean;
begin
  if Index = 0 then Result := FScrolls and (FFirstTab > 0)
  else Result := FScrolls and (FFirstTab < FMaxFirst);
end;

procedure TSdTabStrip.ScrollTabs(First: Integer);
begin
  if First > FMaxFirst then First := FMaxFirst;
  if First < 0 then First := 0;
  if First = FFirstTab then Exit;
  FFirstTab := First;
  FHot := -1;
  Arrange;
  Invalidate;
end;

procedure TSdTabStrip.ScrollIntoView(Index: Integer);
var
  W: TTabWidths;
  Total, Was: Integer;
begin
  if not FScrolls or (Index < 0) or (Index >= FTabs.Count) or (Index > High(FRects)) then Exit;
  if Index < FFirstTab then ScrollTabs(Index)
  else
  begin
    Was := FFirstTab;
    W := MeasureTabs(Self, Total);
    while (FFirstTab < FMaxFirst) and (FRects[Index].Right - FRects[Index].Left < W[Index]) do
    begin
      Inc(FFirstTab);
      ArrangeScroll;
    end;
    if FFirstTab <> Was then Invalidate;
  end;
  { the first tab shown while tabs lie hidden before it: its left neighbour shown too, so that one click on it goes
    back - whether the tab was chosen by a click or from code (a menu's command) }
  if (Index > 0) and (Index = FFirstTab) then ScrollTabs(Index - 1);
end;

{ tfScroll: the wheel scrolls the tabs a tab a notch }
procedure TSdTabStrip.WMMouseWheel(var Message: TWMMouseWheel);
begin
  if not FScrolls then
  begin
    inherited;
    Exit;
  end;
  ScrollTabs(FFirstTab - UIWheelSteps(FWheel, Message.WheelDelta, 1));
  Message.Result := 1;
end;

{ the tabs as long as their titles, all cut down alike when the strip is too short (the titles
  then end in an ellipsis), tfScroll's scrolled instead (ArrangeScroll). A tab fills the strip across.
  The tabs side by side from the strip's start (its end with AtEnd: the first tab where the room left
  over ends), a GroupGap before each that begins a group; cut down alike, to MinTab at least }
procedure TSdTabStrip.Arrange;
var
  I, X, Total, Avail, Len, Used, Gaps: Integer;
  W: TTabWidths;
begin
  FScrolls := False;
  if not Vertical and (FTabFit = tfScroll) then
  begin
    ArrangeScroll;
    Exit;
  end;
  SetLength(FRects, FTabs.Count);
  Gaps := 0;
  for I := 1 to FTabs.Count - 1 do
    if TabGapBefore(I) then Inc(Gaps, GroupGap);
  W := MeasureTabs(Self, Total);
  if Vertical then Len := Height else Len := Width;
  Avail := Len - Gaps;
  if (Total > Avail) and (Total > 0) then
    for I := 0 to FTabs.Count - 1 do
    begin
      W[I] := W[I] * Avail div Total;
      if W[I] < MinTab then W[I] := MinTab;
    end;
  X := 0;
  if FAtEnd then
  begin
    Used := Gaps;
    for I := 0 to FTabs.Count - 1 do Inc(Used, W[I]);
    if Used < Len then X := Len - Used;
  end;
  for I := 0 to FTabs.Count - 1 do
  begin
    if (I > 0) and TabGapBefore(I) then Inc(X, GroupGap);
    if Vertical then FRects[I] := Rect(0, X, Width, X + W[I])
    else FRects[I] := Rect(X, 0, X + W[I], Height);
    Inc(X, W[I]);
  end;
end;

{ a new length: the tabs placed again - tfScroll's from the first tab, scrolled no further than the chosen one needs
  (scrolled while the strip was short, the tabs before it stayed hidden once it was long) }
procedure TSdTabStrip.Resize;
begin
  inherited;
  if FTabFit = tfScroll then FFirstTab := 0;
  Arrange;
  if FTabFit = tfScroll then ScrollIntoView(FTabIndex);
  Invalidate;
end;

function TSdTabStrip.TabRect(Index: Integer): TRect;
begin
  Result := FRects[Index];
end;

procedure TSdTabStrip.TabSpan(Index: Integer; out Lo, Hi: Integer);
begin
  if Vertical then
  begin
    Lo := FRects[Index].Top;
    Hi := FRects[Index].Bottom;
  end
  else
  begin
    Lo := FRects[Index].Left;
    Hi := FRects[Index].Right;
  end;
end;


function TSdTabStrip.TabAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  Result := -1;
  if (X < 0) or (X >= Width) or (Y < 0) or (Y >= Height) then Exit;
  for I := 0 to High(FRects) do
    if PtInRect(FRects[I], Point(X, Y)) then
    begin
      Result := I;
      Exit;
    end;
end;

{ what is to be painted (the tabs that changed, else all) in the bitmap, then copied in one piece }
procedure TSdTabStrip.PaintBuffer(C: TCanvas);
var
  I: Integer;
  S: TUIButtonState;
  Clip, X: TRect;
  DC: HDC;
  Open: TUIEdges;
begin
  DC := C.Handle;
  Clip := Canvas.ClipRect;
  UIFill(DC, Clip, clBtnFace);
  for I := 0 to High(FRects) do
    if IntersectRect(X, FRects[I], Clip) then
    begin
      if I = FTabIndex then S := bsChecked
      else if I = FHot then S := bsHot
      else S := bsNormal;
      Open := [];
      if FOpenOuter then Include(Open, FSide);
      if FOpenStart and not Vertical and (I = 0) then Include(Open, tsLeft);
      UIDrawTab(DC, FRects[I], ToWide(FTabs[I], CP_ACP), S, FSide, False, bsNormal, TabImages, TabImage(I),
        TabTextColor(I), clNone, Open);
    end;
  { tfScroll's arrows, lit under the pointer }
  if FScrolls then
    for I := 0 to 1 do
    begin
      if I = FHotArrow then S := bsHot else S := bsNormal;
      UIDrawScrollArrow(C, ArrowRect(I), I = 0, CanScroll(I), S, clBtnFace);
    end;
  if FLines[1] then UIEdgeLine(DC, ClientRect, UITowardsView(FSide), clBtnShadow);
  if FLines[0] then
  begin
    UIEdgeLine(DC, ClientRect, FSide, clBtnShadow);
    { the line lies on the chosen tab's outer edge too: its accent over it again }
    if (FTabIndex >= 0) and (FTabIndex <= High(FRects)) then UIDrawTabAccent(DC, FRects[FTabIndex], FSide);
  end;
end;

function TSdTabStrip.GetLine(Index: Integer): Boolean;
begin
  Result := FLines[Index];
end;

procedure TSdTabStrip.SetLine(Index: Integer; Value: Boolean);
begin
  if Value = FLines[Index] then Exit;
  FLines[Index] := Value;
  Invalidate;
end;


procedure TSdTabStrip.CMMouseLeave(var Message: TMessage);
begin
  inherited;
  SetHot(-1);
  if FHotArrow >= 0 then
  begin
    FHotArrow := -1;
    Invalidate;
  end;
end;


{ a tab chosen by the mouse: as TabIndex from code (tfScroll: ScrollIntoView), then OnChange }
procedure TSdTabStrip.Choose(Index: Integer);
begin
  TabIndex := Index;
  if Assigned(FOnChange) then FOnChange(Self);
end;

{ positions come from the mouse messages }
procedure TSdTabStrip.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
begin
  inherited;
  { tfScroll: an arrow scrolls a tab }
  I := ArrowAt(X, Y);
  if I >= 0 then
  begin
    if (Button = mbLeft) and CanScroll(I) then
      if I = 0 then ScrollTabs(FFirstTab - 1) else ScrollTabs(FFirstTab + 1);
    Exit;
  end;
  I := TabAt(X, Y);
  if (I >= 0) and (I <> FTabIndex) and (Button in [mbLeft, mbRight]) then Choose(I);
  if (I >= 0) and (Button = mbLeft) and Assigned(FOnTabPress) then FOnTabPress(Self);
end;

procedure TSdTabStrip.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  A: Integer;
  R: TRect;
begin
  inherited;
  if not (ssLeft in Shift) then SetHot(TabAt(X, Y));
  A := ArrowAt(X, Y);
  if A <> FHotArrow then
  begin
    FHotArrow := A;
    if FScrolls and HandleAllocated then
    begin
      R := Rect(ArrowRect(0).Left, 0, Width, Height);
      InvalidateRect(Handle, @R, False);
    end;
  end;
end;


{ ---------------------------------------------------------------- TSdFileTabs }

const
  ItemPadX = 6;           // comctl32's own padding at each end of a title
  ItemPadY = 4;           // above and below it: 1 more than comctl32's 3, the tabs 2 px higher
  RowTrim = 1;            // ... and then 1 px lower (FitRowHeight): the padding moves in steps of 2

constructor TSdFileTabs.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCloser := TSdPressBoxes.Create(Self, BoxOf);
  FHotTab := -1;
  FPress := -1;
  UIOnPressCancel(Self, PressCancelled);         // a tab dragged along the row
end;

destructor TSdFileTabs.Destroy;
begin
  FreeAndNil(FCloser);
  inherited;
end;

{ the title ends a close box before the tab's end; the tab control centres it, so the same room
  lies before it. No minimum width: the control's own (74 px here) applied only to tabs whose
  title was set again, so a tab that lost its modified mark stayed wider than it was opened }
procedure TSdFileTabs.CreateWnd;
begin
  inherited CreateWnd;
  SendMessage(Handle, TCM_SETPADDING, 0, MakeLParam(ItemPadX + UITabCloseRoom, ItemPadY));
  SendMessage(Handle, TCM_SETMINTABWIDTH, 0, 0);
end;

{ the row of tabs: as high as the control makes its items - the first row's bottom }
function TSdFileTabs.RowHeight: Integer;
var
  I: Integer;
  R: TRect;
begin
  Result := UIDockTabHeight;
  if not HandleAllocated then Exit;
  for I := 0 to Tabs.Count - 1 do
  begin
    R := TabBand(I);
    if R.Top = 0 then
    begin
      Result := R.Bottom;
      Exit;
    end;
  end;
end;

function TSdFileTabs.StripHeight: Integer;
var
  I: Integer;
begin
  Result := RowHeight;
  if MultiLine and HandleAllocated then
    for I := 0 to Tabs.Count - 1 do
      if TabRect(I).Bottom > Result then Result := TabRect(I).Bottom;
end;

function TSdFileTabs.ArrowsLeft: Integer;
var
  W: HWND;
  R: TRect;
begin
  Result := -1;
  if not HandleAllocated then Exit;
  W := FindWindowEx(Handle, 0, 'msctls_updown32', nil);
  if (W = 0) or not IsWindowVisible(W) then Exit;
  GetWindowRect(W, R);
  MapWindowPoints(0, Handle, R, 2);
  Result := R.Left;
end;

{ the first row lies a few pixels below the control's top (the room of a chosen tab, which the tabs
  drawn here do not take): a tab whose top is less than its height away from it is in that row }
function TSdFileTabs.TabBand(Index: Integer): TRect;
begin
  Result := TabRect(Index);
  if Result.Top < Result.Bottom - Result.Top then Result.Top := 0;
end;

{ comctl32's height is measured once, before TabHeight changes it, so that the trim is not taken
  again at the next call. With a small UI font (Tahoma 8) the tabs were 20 px and the tool buttons
  beside them 22 px (a 16 px image and its frame - a tool bar makes no button lower): the buttons'
  bottom was cut off, so the tabs are raised to the buttons' height }
procedure TSdFileTabs.FitRowHeight(MinHeight: Integer);
var
  R: TRect;
  H: Integer;
begin
  if not HandleAllocated or (Tabs.Count = 0) or
    (SendMessage(Handle, TCM_GETITEMRECT, 0, Integer(@R)) = 0) then Exit;
  if FItemHeight = 0 then
  begin
    FItemHeight := R.Bottom - R.Top;
    FRowInset := R.Left;
  end;
  H := FItemHeight - RowTrim;
  if R.Top + H < MinHeight then H := MinHeight - R.Top;    // the row ends at the item's bottom (RowHeight)
  if H <> R.Bottom - R.Top then TabHeight := H;
end;

function TSdFileTabs.TabTextW(Index: Integer): WideString;
var
  Item: TTCItemW;
  Buf: array[0..MAX_PATH] of WideChar;
begin
  FillChar(Item, SizeOf(Item), 0);
  Item.mask := TCIF_TEXT;
  Item.pszText := Buf;
  Item.cchTextMax := Length(Buf);
  Buf[0] := #0;
  if HandleAllocated and (SendMessage(Handle, TCM_GETITEMW, Index, LPARAM(@Item)) <> 0) then
    Result := Item.pszText
  else
    Result := ToWide(Tabs[Index], CP_ACP);
end;

procedure TSdFileTabs.SetTabTextW(Index: Integer; const W: WideString);
var
  Item: TTCItemW;
begin
  FillChar(Item, SizeOf(Item), 0);
  Item.mask := TCIF_TEXT;
  Item.pszText := PWideChar(W);
  SendMessage(Handle, TCM_SETITEMW, Index, LPARAM(@Item));
  Invalidate;
end;

function TSdFileTabs.TabModified(Index: Integer): Boolean;
begin
  Result := (Index >= 0) and (Index < Tabs.Count) and (Tabs.Objects[Index] <> nil);
end;

procedure TSdFileTabs.SetTabModified(Index: Integer; Value: Boolean);
var
  R: TRect;
begin
  if (Index < 0) or (Index >= Tabs.Count) or (TabModified(Index) = Value) then Exit;
  Tabs.Objects[Index] := TObject(Ord(Value));
  if HandleAllocated then
  begin
    R := UITabCloseRect(TabBand(Index));
    InvalidateRect(Handle, @R, False);
  end;
end;

{ Windows' tab control has no move: the tab goes and comes again (TStrings.Move, one repaint) with
  its title as the control had it - a name outside the code page too }
procedure TSdFileTabs.MoveTab(FromIndex, ToIndex: Integer);
var
  W: WideString;
  Chosen: Integer;
begin
  if (FromIndex = ToIndex) or (FromIndex < 0) or (ToIndex < 0) or (FromIndex >= Tabs.Count) or
    (ToIndex >= Tabs.Count) then Exit;
  W := TabTextW(FromIndex);
  Chosen := TabIndex;
  if Chosen = FromIndex then Chosen := ToIndex
  else if (FromIndex < Chosen) and (ToIndex >= Chosen) then Dec(Chosen)
  else if (FromIndex > Chosen) and (ToIndex <= Chosen) then Inc(Chosen);
  Tabs.Move(FromIndex, ToIndex);
  if HandleAllocated then SetTabTextW(ToIndex, W);
  TabIndex := Chosen;
end;

function TSdFileTabs.DebugTabs: string;
var
  I: Integer;
  R, B: TRect;
begin
  Result := '';
  if not HandleAllocated then Exit;
  for I := 0 to Tabs.Count - 1 do
  begin
    R := TabRect(I);
    if not BoxOf(I, B) then B := Rect(0, 0, 0, 0);
    Result := Result + Format('%s@%d-%d/%d,%d,%d,%d;', [DebugTitle(I), R.Left, R.Right, B.Left, B.Top,
      B.Right, B.Bottom]);
  end;
end;

function TSdFileTabs.DebugTitle(Index: Integer): string;
begin
  Result := Tabs[Index] + Copy('*', 1, Ord(TabModified(Index)));
end;

function TSdFileTabs.BoxOf(Index: Integer; out R: TRect): Boolean;
begin
  Result := (Index >= 0) and (Index < Tabs.Count) and HandleAllocated;
  if Result then
  begin
    R := UITabCloseRect(TabBand(Index));
  end;
end;

procedure TSdFileTabs.SetHotTab(Value: Integer);
var
  R: TRect;
begin
  if Value = FHotTab then Exit;
  FHotTab := Value;
  if HandleAllocated then
  begin
    R := Rect(0, 0, ClientWidth, StripHeight);
    InvalidateRect(Handle, @R, False);
  end;
end;

procedure TSdFileTabs.SetKeyboardIn(Value: Boolean);
var
  R: TRect;
begin
  if Value = FKeyboardIn then Exit;
  FKeyboardIn := Value;
  if HandleAllocated and (TabIndex >= 0) then
  begin
    R := TabBand(TabIndex);
    InvalidateRect(Handle, @R, False);
  end;
end;

{ the VCL paints the control through PaintWindow also when it has no pages yet }
procedure TSdFileTabs.WMPaint(var Message: TWMPaint);
begin
  ControlState := ControlState + [csCustomPaint];
  inherited;
  ControlState := ControlState - [csCustomPaint];
end;

const
  FileTabFocusBack = clWindow;        // the chosen file's tab while the keyboard is in the pages
  FileTabFocusFore = clWindowText;    // ... its title

{ The control's own painting (its themed tabs and frame) is covered: the face colour, the tabs
  on it. Painted into the VCL's buffer (DoubleBuffered: no flicker). }
procedure TSdFileTabs.PaintWindow(DC: HDC);
var
  I, Arrows: Integer;
  R: TRect;
  S, Box: TUIButtonState;
  Saved: Integer;
  Back, Fore: TColor;
begin
  UIFill(DC, Rect(0, 0, ClientWidth, ClientHeight), clBtnFace);
  { the scroll arrows lie a little below the row's top: a tab under them would show above and below
    them - none is drawn from their left edge on, the face colour stays there }
  Saved := SaveDC(DC);
  Arrows := ArrowsLeft;
  if Arrows >= 0 then ExcludeClipRect(DC, Arrows, 0, ClientWidth, StripHeight);
  try
    for I := 0 to Tabs.Count - 1 do
    begin
      R := TabBand(I);
      if I = TabIndex then S := bsChecked
      else if I = FHotTab then S := bsHot
      else S := bsNormal;
      { the close box shows on the tab under the pointer (and while a press on it lasts); a dot
        in its place otherwise, green for a modified file }
      Box := FCloser.State(I);
      if (Box = bsNormal) and (I <> FHotTab) then Box := bsDisabled;
      { the chosen file's tab in FileTabFocusBack / Fore while the keyboard is in the pages, else
        the state's }
      Back := clNone;
      Fore := clNone;
      if (S = bsChecked) and FKeyboardIn then
      begin
        Back := FileTabFocusBack;
        Fore := FileTabFocusFore;
      end;
      UIDrawTab(DC, R, TabTextW(I), S, tsTop, True, Box, nil, -1, Fore, Back);
      if Box = bsDisabled then UIDrawTabDot(DC, UITabCloseRect(R), TabModified(I));
    end;
  finally
    RestoreDC(DC, Saved);
  end;
end;

{ a press on a box does not reach the tab control: the tab is not chosen. A press on a tab chooses
  it (the tab control: OnChange) and may become a drag of it along the row - the row takes the
  mouse only then, at a move with the button still down (a dialog that came up meanwhile took the
  press) }
procedure TSdFileTabs.WMLButtonDown(var Message: TWMLButtonDown);
begin
  if (FCloser <> nil) and FCloser.Press(Message.XPos, Message.YPos) then
    MouseCapture := True
  else
  begin
    inherited;
    FPress := IndexOfTabAt(Message.XPos, Message.YPos);
    FPressOrigin := FPress;
    FLastX := Message.XPos;
    FDragging := False;
  end;
end;

{ the pressed tab changes places with tab Index (OnMove follows); a tab list changed meanwhile ends
  the drag }
procedure TSdFileTabs.DragTo(Index: Integer);
var
  From: Integer;
begin
  From := FPress;
  if (From < 0) or (From >= Tabs.Count) or (Index < 0) or (Index >= Tabs.Count) then
  begin
    EndPress;
    Exit;
  end;
  if Index = From then Exit;
  MoveTab(From, Index);
  FPress := Index;
  if Assigned(FOnMove) then FOnMove(Self, From, Index);
end;

procedure TSdFileTabs.EndPress;
var
  Held: Boolean;
begin
  Held := FDragging;
  FPress := -1;
  FDragging := False;
  if Held and MouseCapture then MouseCapture := False;
end;

{ Esc, or another window took the mouse (UIOnPressCancel): a dragged tab goes back to where the
  press found it; a pressed close box closes nothing }
procedure TSdFileTabs.PressCancelled(Sender: TObject);
begin
  if FDragging and (FPress >= 0) and (FPress <> FPressOrigin) then DragTo(FPressOrigin);
  EndPress;
  if (FCloser <> nil) and FCloser.Pressed then
  begin
    FCloser.Reset;
    if MouseCapture then MouseCapture := False;
  end;
end;

procedure TSdFileTabs.WMLButtonDblClk(var Message: TWMLButtonDblClk);
begin
  if (FCloser <> nil) and (FCloser.BoxAt(Message.XPos, Message.YPos) >= 0) then
    WMLButtonDown(TWMLButtonDown(Message))
  else
    inherited;
end;

procedure TSdFileTabs.WMLButtonUp(var Message: TWMLButtonUp);
var
  I: Integer;
begin
  if (FCloser = nil) or not FCloser.Pressed then
  begin
    EndPress;                     // a dragged tab stays where it is now
    inherited;
    Exit;
  end;
  I := FCloser.Release(Message.XPos, Message.YPos);
  MouseCapture := False;
  if (I >= 0) and Assigned(FOnClose) then FOnClose(Self, I);
end;

{ a dragged tab follows the pointer at once: it changes places with the neighbour the pointer
  reaches, in the direction the pointer moves (TabReorderStep); in rows with the tab under the pointer }
procedure TSdFileTabs.WMMouseMove(var Message: TWMMouseMove);
var
  X, Dir, Guard, Under: Integer;
  R: TRect;
begin
  inherited;
  if FCloser = nil then Exit;
  if FCloser.Pressed or (Message.Keys and MK_LBUTTON = 0) then FCloser.Move(Message.XPos, Message.YPos);
  if FPress >= 0 then
    if Message.Keys and MK_LBUTTON = 0 then
      EndPress                    // let go elsewhere: a dialog took the press
    else
    begin
      X := Message.XPos;
      Dir := X - FLastX;
      FLastX := X;
      if not FDragging then
      begin
        FDragging := True;
        MouseCapture := True;
      end;
      if MultiLine then
      begin
        Under := IndexOfTabAt(X, Message.YPos);
        if (Under >= 0) and (Under <> FPress) then DragTo(Under);
      end
      else
        for Guard := 1 to Tabs.Count do
        begin
          if FPress < 0 then Break;
          R := TabRect(FPress);
          case TabReorderStep(X, Dir, R.Left, R.Right, FPress > 0, FPress + 1 < Tabs.Count) of
            1: DragTo(FPress + 1);
            -1: DragTo(FPress - 1);
          else
            Break;
          end;
        end;
    end;
  SetHotTab(IndexOfTabAt(Message.XPos, Message.YPos));
end;

procedure TSdFileTabs.CMMouseLeave(var Message: TMessage);
begin
  inherited;
  if FCloser = nil then Exit;
  if not FCloser.Pressed then FCloser.Reset;
  SetHotTab(-1);
end;

procedure TSdFileTabs.WMCaptureChanged(var Message: TMessage);
begin
  inherited;
  if (FCloser <> nil) and UICaptureLost(Self, Message) then FCloser.Reset;
end;

end.