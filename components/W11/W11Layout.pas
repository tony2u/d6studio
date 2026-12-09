{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Layout;

{ Layout of pages: TW11SettingsCard, TW11SettingsExpander, TW11ScrollViewer,
  TW11SplitView and TW11Divider.

  Class tree, and what to override in a descendant:

    TW11CustomPanel (W11Containers)
    +- TW11SettingsCard      a row of Windows' Settings app: icon, header,
    |                        description at the left, its child controls laid
    |                        out at the right, vertically centred; with
    |                        IsClickEnabled the whole card is a button with a
    |                        chevron. Inside a TW11SettingsExpander it draws as a
    |                        row of it. Override RowInsets for other margins,
    |                        PaintRow for another look.
    +- TW11ScrollViewer      its children scroll vertically (TW11Scroller): the
    |                        bar at the right, smooth scrolling, the wheel, the
    |                        focused control kept in view. Override
    |                        ContentHeight to measure the content otherwise.
    +- TW11SplitView         a pane at one side (Pane, any control placed on
                             it) that opens and closes, animated, over the
                             content or beside it (DisplayMode). Override
                             PaneColor for another ground of the pane.
    TW11Expander (W11Containers)
    +- TW11SettingsExpander  an expander with a settings card's header (and a
                             control in it: HeaderControl) whose settings cards
                             stack under the header as its rows.
    TW11Control (W11Controls)
    +- TW11Divider           a line in the theme's divider colour, a caption in
                             its middle.

  The settings card's and the settings expander's headers are drawn by one
  routine, W11DrawSettingsHeader, which a control of one's own can use too.

  The scroll viewer takes the wheel whenever the pointer is over it, even when
  the focus is elsewhere, and an overlay pane closes on a click outside it: both
  through one mouse hook of the thread, installed while such a control exists
  at run time. }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, W11Paint, W11Theme, W11Visuals,
  W11Controls, W11Containers, W11Scroll;

type
  TW11SettingsCard = class(TW11CustomPanel)
  private
    FIcon: TW11Icon;
    FHeader: string;
    FDescription: string;
    FIsClickEnabled: Boolean;
    procedure SetIcon(Value: TW11Icon);
    procedure SetHeader(const Value: string);
    procedure SetDescription(const Value: string);
    procedure SetIsClickEnabled(Value: Boolean);
    procedure CMControlChange(var Msg: TCMControlChange); message CM_CONTROLCHANGE;
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure AlignControls(AControl: TControl; var Rect: TRect); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure PaintSurface(P: TW11Painter); override;
    procedure PaintContent(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    { True when the card is a row of a TW11SettingsExpander. }
    function IsRow: Boolean;
    { The margins of the card's content: left of the icon, right of the
      controls (16 px; 58 and 56 px as a row of a settings expander, so that it
      lines up with the expander's header). }
    function RowInsets: TRect; virtual;
    { The ground of a row (a divider over every row but the first). }
    procedure PaintRow(P: TW11Painter); virtual;
    { The left edge of the controls laid out at the right (ClientWidth when none). }
    function ControlsLeft: Integer;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property Description: string read FDescription write SetDescription;
    property Header: string read FHeader write SetHeader;
    property Icon: TW11Icon read FIcon write SetIcon default icoNone;
    { The whole card is a button (a chevron at the right, OnClick). }
    property IsClickEnabled: Boolean read FIsClickEnabled write SetIsClickEnabled default False;
    property SystemFont;
    property TabOrder;
    property OnClick;
  end;

  TW11SettingsExpander = class(TW11Expander)
  private
    FHeaderControl: TControl;
    FLaying: Boolean;
    function GetHeader: string;
    procedure SetHeader(const Value: string);
    procedure SetHeaderControl(Value: TControl);
    procedure CMControlChange(var Msg: TCMControlChange); message CM_CONTROLCHANGE;
  protected
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure AlignControls(AControl: TControl; var Rect: TRect); override;
    procedure PaintContent(P: TW11Painter); override;
    { Lays the settings cards out under the header, one under another, and
      opens to their height. }
    procedure StackItems; virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    { The header's text (the expander's Caption). }
    property Header: string read GetHeader write SetHeader stored False;
    { A control in the header, at its right (a toggle switch for the whole group). }
    property HeaderControl: TControl read FHeaderControl write SetHeaderControl;
    property HeaderHeight default 68;
  end;

  TW11ScrollViewer = class(TW11CustomPanel)
  private
    FScroller: TW11Scroller;
    FApplied: Integer;
    FUpdating: Boolean;
    procedure Scrolled(Sender: TObject);
    procedure CMFocusChanged(var Msg: TCMFocusChanged); message CM_FOCUSCHANGED;
    procedure CMControlChange(var Msg: TCMControlChange); message CM_CONTROLCHANGE;
  protected
    procedure Loaded; override;
    procedure AdjustClientRect(var Rect: TRect); override;
    procedure AlignControls(AControl: TControl; var Rect: TRect); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    { The height of the content: the lowest child's bottom and the padding. }
    function ContentHeight: Integer; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Measures the content again (after children moved without the viewer
      knowing) and shows the bar as needed. }
    procedure UpdateContent;
    { Scrolls by a wheel's turn; True when it scrolled. }
    function ScrollByWheel(WheelDelta: Integer): Boolean;
    { Scrolls Control (a control inside the viewer) into view. }
    procedure ScrollInView(Control: TControl);
    property Scroller: TW11Scroller read FScroller;
  published
    property Padding;
  end;

  TW11SplitDisplayMode = (sdOverlay, sdInline, sdCompactOverlay, sdCompactInline);
  TW11PanePlacement = (ppLeft, ppRight);
  { The pane's ground: Auto is the flyout's colour over the content (the
    overlay modes) and a layer beside it (the inline modes). }
  TW11PaneBackground = (pbAuto, pbFlyout, pbLayer, pbSolid, pbNone);

  TW11SplitView = class(TW11CustomPanel)
  private
    FPane: TWinControl;
    FPaneWidth: Integer;
    FCompactPaneWidth: Integer;
    FIsPaneOpen: Boolean;
    FDisplayMode: TW11SplitDisplayMode;
    FPanePlacement: TW11PanePlacement;
    FPaneBackground: TW11PaneBackground;
    FAnim: TW11Animation;
    FOnPaneOpening: TNotifyEvent;
    FOnPaneClosed: TNotifyEvent;
    procedure SetPane(Value: TWinControl);
    procedure SetPaneWidth(Value: Integer);
    procedure SetCompactPaneWidth(Value: Integer);
    procedure SetIsPaneOpen(Value: Boolean);
    procedure SetDisplayMode(Value: TW11SplitDisplayMode);
    procedure SetPanePlacement(Value: TW11PanePlacement);
    procedure SetPaneBackground(Value: TW11PaneBackground);
    procedure AnimStep(Sender: TObject);
  protected
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure ScaleMetrics(M, D: Integer); override;
    function ContentInsets: TRect; override;
    procedure AlignControls(AControl: TControl; var Rect: TRect); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure PaintSurface(P: TW11Painter); override;
    { True in the two overlay modes: the open pane lies over the content. }
    function IsOverlay: Boolean;
    { The pane's width now (it moves while the pane opens or closes). }
    function CurrentPaneWidth: Integer;
    { The width the pane keeps when closed: CompactPaneWidth in the compact
      modes, else 0. }
    function ClosedPaneWidth: Integer;
    { The pane's rectangle in the client area. }
    function PaneRect: TRect;
    { The colour of the pane's ground. }
    function PaneColor: TW11Color; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property CompactPaneWidth: Integer read FCompactPaneWidth write SetCompactPaneWidth default 48;
    property DisplayMode: TW11SplitDisplayMode read FDisplayMode write SetDisplayMode default sdOverlay;
    property IsPaneOpen: Boolean read FIsPaneOpen write SetIsPaneOpen default False;
    property Padding;
    { The control that is the pane: placed on the split view, it is laid out at
      the pane's side, as wide as the pane. }
    property Pane: TWinControl read FPane write SetPane;
    property PaneBackground: TW11PaneBackground read FPaneBackground write SetPaneBackground default pbAuto;
    property PanePlacement: TW11PanePlacement read FPanePlacement write SetPanePlacement default ppLeft;
    property PaneWidth: Integer read FPaneWidth write SetPaneWidth default 320;
    property OnPaneClosed: TNotifyEvent read FOnPaneClosed write FOnPaneClosed;
    property OnPaneOpening: TNotifyEvent read FOnPaneOpening write FOnPaneOpening;
  end;

  TW11DividerOrientation = (doHorizontal, doVertical);

  TW11Divider = class(TW11Control)
  private
    FOrientation: TW11DividerOrientation;
    procedure SetOrientation(Value: TW11DividerOrientation);
  protected
    procedure PaintContent(P: TW11Painter); override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    { Shown in the middle of a horizontal divider, the line on both sides. }
    property Caption;
    property Orientation: TW11DividerOrientation read FOrientation write SetOrientation default doHorizontal;
    property SystemFont;
  end;

implementation

uses SysUtils, W11Compat;

type
  TW11ControlAccess = class(TW11Control);

{ ---- the thread's mouse hook: the scroll viewers' wheel, the split views' light dismiss ---- }

type
  TMouseHookStructEx = record
    pt: TPoint;
    hwnd: HWND;
    wHitTestCode: UINT;
    dwExtraInfo: DWORD;
    mouseData: DWORD;
  end;
  PMouseHookStructEx = ^TMouseHookStructEx;

var
  MouseHook: HHOOK;
  HookClients: TList;

{ The VCL control of Wnd or of its nearest parent window; a flyout counts as
  the control that owns it. }
function ControlOfWindow(Wnd: HWND): TControl;
begin
  Result := nil;
  while (Wnd <> 0) and (Result = nil) do
  begin
    Result := FindControl(Wnd);
    if Result = nil then
      Wnd := GetParent(Wnd);
  end;
  while (Result is TW11PopupWindow) and (Result.Owner is TControl) do
    Result := TControl(Result.Owner);
end;

function IsInside(C, Container: TControl): Boolean;
begin
  while (C <> nil) and (C <> Container) do
    C := C.Parent;
  Result := C <> nil;
end;

function MouseHookProc(Code: Integer; WParam: WPARAM; LParam: LPARAM): LRESULT; stdcall;
var
  Info: PMouseHookStructEx;
  C, Focus: TControl;
  I: Integer;
  S: TW11SplitView;
begin
  if Code = HC_ACTION then
  begin
    Info := PMouseHookStructEx(LParam);
    case WParam of
      WM_MOUSEWHEEL:
        begin
          { over a scroll viewer whose children do not have the focus: the wheel
            would go to the focused control elsewhere - the viewer takes it }
          C := ControlOfWindow(Info.hwnd);
          while (C <> nil) and not (C is TW11ScrollViewer) do
            C := C.Parent;
          Focus := Screen.ActiveControl;
          if (C <> nil) and not IsInside(Focus, C) and
            TW11ScrollViewer(C).ScrollByWheel(SmallInt(HiWord(Info.mouseData))) then
          begin
            Result := 1;
            Exit;
          end;
        end;
      WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN, WM_NCLBUTTONDOWN, WM_NCRBUTTONDOWN:
        if HookClients <> nil then
        begin
          { a click outside an open overlay pane closes it }
          C := ControlOfWindow(Info.hwnd);
          for I := HookClients.Count - 1 downto 0 do
            if (I < HookClients.Count) and (TObject(HookClients[I]) is TW11SplitView) then
            begin
              S := TW11SplitView(HookClients[I]);
              if S.IsPaneOpen and S.IsOverlay and (S.Pane <> nil) and not IsInside(C, S.Pane) and
                not ((C = S) and PtInRect(S.PaneRect, S.ScreenToClient(Info.pt))) then
                S.IsPaneOpen := False;
            end;
        end;
    end;
  end;
  Result := CallNextHookEx(MouseHook, Code, WParam, LParam);
end;

procedure HookAdd(Client: TControl);
begin
  if csDesigning in Client.ComponentState then Exit;
  if HookClients = nil then
    HookClients := TList.Create;
  if HookClients.IndexOf(Client) < 0 then
    HookClients.Add(Client);
  if MouseHook = 0 then
    MouseHook := SetWindowsHookEx(WH_MOUSE, @MouseHookProc, 0, GetCurrentThreadId);
end;

procedure HookRemove(Client: TControl);
begin
  if HookClients = nil then Exit;
  HookClients.Remove(Client);
  if (HookClients.Count = 0) and (MouseHook <> 0) then
  begin
    UnhookWindowsHookEx(MouseHook);
    MouseHook := 0;
  end;
end;

{ ---- TW11SettingsCard ---- }

constructor TW11SettingsCard.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 480;
  Height := 68;
end;

procedure TW11SettingsCard.SetIcon(Value: TW11Icon);
begin
  FIcon := Value;
  Invalidate;
end;

procedure TW11SettingsCard.SetHeader(const Value: string);
begin
  FHeader := Value;
  Invalidate;
end;

procedure TW11SettingsCard.SetDescription(const Value: string);
begin
  FDescription := Value;
  Invalidate;
end;

procedure TW11SettingsCard.SetIsClickEnabled(Value: Boolean);
begin
  FIsClickEnabled := Value;
  TabStop := Value;
  Realign;
  Invalidate;
end;

procedure TW11SettingsCard.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  if FIsClickEnabled then
    Msg.Result := Msg.Result or DLGC_WANTCHARS;
end;

procedure TW11SettingsCard.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if FIsClickEnabled and (Key in [VK_SPACE, VK_RETURN]) then
  begin
    Click;
    Key := 0;
  end;
end;

procedure TW11SettingsCard.CMControlChange(var Msg: TCMControlChange);
begin
  inherited;
  Realign;
end;

function TW11SettingsCard.IsRow: Boolean;
begin
  Result := Parent is TW11SettingsExpander;
end;

function TW11SettingsCard.RowInsets: TRect;
begin
  if IsRow then
    Result := Rect(Scale(58), 0, Scale(56), 0)
  else
    Result := Rect(Scale(16), 0, Scale(16), 0);
  if FIsClickEnabled then
    Inc(Result.Right, Scale(32));
end;

procedure TW11SettingsCard.AlignControls(AControl: TControl; var Rect: TRect);
var
  I, X: Integer;
  C: TControl;
begin
  inherited AlignControls(AControl, Rect);
  { the controls that are not aligned: right-aligned in their order, centred vertically }
  X := ClientWidth - RowInsets.Right;
  for I := ControlCount - 1 downto 0 do
  begin
    C := Controls[I];
    if (C.Align <> alNone) or not C.Visible then Continue;
    Dec(X, C.Width);
    C.SetBounds(X, (ClientHeight - C.Height) div 2, C.Width, C.Height);
    Dec(X, Scale(8));
  end;
end;

function TW11SettingsCard.ControlsLeft: Integer;
var
  I: Integer;
begin
  Result := ClientWidth - RowInsets.Right;
  for I := 0 to ControlCount - 1 do
    if (Controls[I].Align = alNone) and Controls[I].Visible and (Controls[I].Left < Result) then
      Result := Controls[I].Left;
end;

function TW11SettingsCard.PartAt(X, Y: Integer): Integer;
begin
  if FIsClickEnabled then
    Result := inherited PartAt(X, Y)
  else
    Result := W11NoPart;
end;

procedure TW11SettingsCard.PaintRow(P: TW11Painter);
var
  I: Integer;
begin
  { a divider over every row but the first of the expander }
  for I := 0 to Parent.ControlCount - 1 do
    if Parent.Controls[I] is TW11SettingsCard then
    begin
      if Parent.Controls[I] <> Self then
        P.Line(0, 0.5, ClientWidth, 0.5, 1, Palette.CardStroke);
      Break;
    end;
end;

procedure TW11SettingsCard.PaintSurface(P: TW11Painter);
var
  Pal: PW11Palette;
  Fill: TW11Color;
  S: TW11State;
begin
  Pal := Palette;
  S := BodyState;
  case S of
    wsHover: Fill := Pal.ControlFillSecondary;
    wsPressed: Fill := Pal.ControlFillTertiary;
    wsDisabled: Fill := Pal.ControlFillDisabled;
  else
    if IsRow then Fill := 0 else Fill := Pal.CardBackground;
  end;
  if IsRow then
  begin
    P.FillRect(ClientRect, Fill);
    PaintRow(P);
  end
  else
  begin
    P.FillRoundRect(ClientRect, CornerRadius, Fill);
    P.StrokeRoundRect(ClientRect, CornerRadius, 1, Pal.CardStroke);
  end;
end;

procedure TW11SettingsCard.PaintContent(P: TW11Painter);
var
  I: TRect;
  Right: Integer;
begin
  I := RowInsets;
  Right := ControlsLeft - Scale(16);
  W11DrawSettingsHeader(Self, P, Rect(I.Left, Scale(8), Right, ClientHeight - Scale(8)), FIcon, W11Wide(FHeader),
    W11Wide(FDescription), BodyState);
  if FIsClickEnabled then
    P.Glyph(icoChevronRight, Rect(ClientWidth - Scale(16) - Scale(24), 0, ClientWidth - Scale(16), ClientHeight),
      Scale(12), Palette.TextSecondary);
end;

{ ---- TW11SettingsExpander ---- }

constructor TW11SettingsExpander.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  HeaderHeight := 68;
end;

function TW11SettingsExpander.GetHeader: string;
begin
  Result := Caption;
end;

procedure TW11SettingsExpander.SetHeader(const Value: string);
begin
  Caption := Value;
end;

procedure TW11SettingsExpander.SetHeaderControl(Value: TControl);
begin
  if Value = FHeaderControl then Exit;
  FHeaderControl := Value;
  if Value <> nil then
  begin
    Value.FreeNotification(Self);
    Value.Align := alNone;
  end;
  Realign;
end;

procedure TW11SettingsExpander.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FHeaderControl) then
    FHeaderControl := nil;
end;

procedure TW11SettingsExpander.Loaded;
begin
  inherited Loaded;
  StackItems;
end;

procedure TW11SettingsExpander.CMControlChange(var Msg: TCMControlChange);
begin
  inherited;
  Realign;
end;

procedure TW11SettingsExpander.AlignControls(AControl: TControl; var Rect: TRect);
begin
  inherited AlignControls(AControl, Rect);
  StackItems;
end;

procedure TW11SettingsExpander.StackItems;
var
  I, Y, Total: Integer;
  C: TControl;
  R: TRect;
begin
  if FLaying or (csLoading in ComponentState) then Exit;
  FLaying := True;
  try
    R := ContentRect;
    Y := R.Top;
    for I := 0 to ControlCount - 1 do
    begin
      C := Controls[I];
      if not (C is TW11SettingsCard) or not C.Visible or (C.Align <> alNone) or (C = FHeaderControl) then Continue;
      C.SetBounds(R.Left, Y, R.Right - R.Left, C.Height);
      Inc(Y, C.Height);
    end;
    if FHeaderControl <> nil then
      FHeaderControl.SetBounds(ClientWidth - Scale(56) - FHeaderControl.Width,
        (HeaderHeight - FHeaderControl.Height) div 2, FHeaderControl.Width, FHeaderControl.Height);
    { the expander opens to its rows' height }
    Total := Y + Padding.Bottom + 1;
    if Total > HeaderHeight + 1 then
    begin
      ExpandedHeight := Total;
      if Expanded and (Height <> Total) then
        Height := Total;
    end;
  finally
    FLaying := False;
  end;
end;

procedure TW11SettingsExpander.PaintContent(P: TW11Painter);
var
  H, B: TRect;
  S: TW11State;
  Right, CY: Integer;
  Chevron: TW11Icon;
begin
  H := HeaderRect;
  S := PartState(MakePart(-1, 1));
  Right := H.Right - Scale(56);
  if (FHeaderControl <> nil) and FHeaderControl.Visible then
    Right := FHeaderControl.Left;
  W11DrawSettingsHeader(Self, P, Rect(Scale(16), H.Top + Scale(8), Right - Scale(16), H.Bottom - Scale(8)), Icon,
    CaptionW, W11Wide(Description), S);
  if Expanded then Chevron := icoChevronUp else Chevron := icoChevronDown;
  CY := (H.Top + H.Bottom) div 2;
  B := Rect(H.Right - Scale(48), CY - Scale(16), H.Right - Scale(16), CY + Scale(16));
  W11DrawGlyphButton(P, B, Chevron, Scale(12), S, Palette^, Dpi);
end;

{ ---- TW11ScrollViewer ---- }

constructor TW11ScrollViewer.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FScroller := TW11Scroller.Create(Self, Scrolled);
  HookAdd(Self);
end;

destructor TW11ScrollViewer.Destroy;
begin
  HookRemove(Self);
  FScroller.Free;
  inherited Destroy;
end;

procedure TW11ScrollViewer.Loaded;
begin
  inherited Loaded;
  UpdateContent;
end;

procedure TW11ScrollViewer.CMControlChange(var Msg: TCMControlChange);
begin
  inherited;
  if (FScroller <> nil) and (Msg.Control <> FScroller.Bar) then
    Realign;
end;

procedure TW11ScrollViewer.AdjustClientRect(var Rect: TRect);
begin
  inherited AdjustClientRect(Rect);
  if FScroller = nil then Exit;
  { the bar's strip stays free; aligned children move with the content }
  Dec(Rect.Right, FScroller.BarWidth);
  OffsetRect(Rect, 0, -FApplied);
end;

function TW11ScrollViewer.ContentHeight: Integer;
var
  I: Integer;
  C: TControl;
begin
  Result := 0;
  for I := 0 to ControlCount - 1 do
  begin
    C := Controls[I];
    if ((FScroller <> nil) and (C = FScroller.Bar)) or not C.Visible then Continue;
    if C.Top + C.Height + FApplied > Result then
      Result := C.Top + C.Height + FApplied;
  end;
  Inc(Result, Padding.Bottom);
end;

procedure TW11ScrollViewer.AlignControls(AControl: TControl; var Rect: TRect);
begin
  inherited AlignControls(AControl, Rect);
  UpdateContent;
end;

procedure TW11ScrollViewer.UpdateContent;
begin
  if FUpdating or (FScroller = nil) or (csLoading in ComponentState) then Exit;
  FUpdating := True;
  try
    FScroller.Update(ContentHeight);
    { the designer shows the children where they are, with no bar }
    if csDesigning in ComponentState then
      FScroller.Bar.Visible := False;
  finally
    FUpdating := False;
  end;
end;

procedure TW11ScrollViewer.Scrolled(Sender: TObject);
var
  I, Delta: Integer;
  C: TControl;
begin
  Delta := FApplied - FScroller.Offset;
  if Delta = 0 then Exit;
  FApplied := FScroller.Offset;
  if HandleAllocated then
    SendMessage(Handle, WM_SETREDRAW, 0, 0);
  DisableAlign;
  try
    { the children placed by hand move by the change; Realign moves the aligned ones }
    for I := 0 to ControlCount - 1 do
    begin
      C := Controls[I];
      if (C <> FScroller.Bar) and (C.Align = alNone) then
        C.SetBounds(C.Left, C.Top + Delta, C.Width, C.Height);
    end;
  finally
    EnableAlign;
  end;
  Realign;
  if HandleAllocated then
  begin
    SendMessage(Handle, WM_SETREDRAW, 1, 0);
    RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_ERASE or RDW_ALLCHILDREN or RDW_FRAME);
  end;
end;

function TW11ScrollViewer.ScrollByWheel(WheelDelta: Integer): Boolean;
begin
  Result := not (csDesigning in ComponentState) and FScroller.Wheel(WheelDelta);
end;

function TW11ScrollViewer.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
  if not Result then
    Result := ScrollByWheel(WheelDelta);
end;

procedure TW11ScrollViewer.ScrollInView(Control: TControl);
var
  R: TRect;
  Margin: Integer;
begin
  if (Control = nil) or (Control = Self) or not IsInside(Control, Self) or (Control.Parent = nil) then Exit;
  R := Control.BoundsRect;
  R.TopLeft := ScreenToClient(Control.Parent.ClientToScreen(R.TopLeft));
  R.BottomRight := ScreenToClient(Control.Parent.ClientToScreen(R.BottomRight));
  Margin := Scale(12);
  FScroller.EnsureVisible(R.Top + FApplied - Margin, R.Bottom + FApplied + Margin);
end;

procedure TW11ScrollViewer.CMFocusChanged(var Msg: TCMFocusChanged);
begin
  if not (csDesigning in ComponentState) and (Msg.Sender <> nil) and IsInside(Msg.Sender, Self) then
    ScrollInView(Msg.Sender);
  inherited;
end;

{ ---- TW11SplitView ---- }

constructor TW11SplitView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FPaneWidth := 320;
  FCompactPaneWidth := 48;
  FAnim := TW11Animation.Create(Self);
  FAnim.OnStep := AnimStep;
  Width := 640;
  Height := 400;
  HookAdd(Self);
end;

destructor TW11SplitView.Destroy;
begin
  HookRemove(Self);
  inherited Destroy;
end;

procedure TW11SplitView.Loaded;
begin
  inherited Loaded;
  FAnim.Jump(Ord(FIsPaneOpen));
  Realign;
end;

procedure TW11SplitView.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FPane) then
    FPane := nil;
end;

procedure TW11SplitView.ScaleMetrics(M, D: Integer);
begin
  inherited ScaleMetrics(M, D);
  FPaneWidth := ScaleDpiValue(FPaneWidth, M, D);
  FCompactPaneWidth := ScaleDpiValue(FCompactPaneWidth, M, D);
end;

procedure TW11SplitView.SetPane(Value: TWinControl);
begin
  if Value = FPane then Exit;
  FPane := Value;
  if Value <> nil then
  begin
    Value.FreeNotification(Self);
    Value.Align := alNone;
  end;
  Realign;
  Invalidate;
end;

procedure TW11SplitView.SetPaneWidth(Value: Integer);
begin
  FPaneWidth := Value;
  Realign;
  Invalidate;
end;

procedure TW11SplitView.SetCompactPaneWidth(Value: Integer);
begin
  FCompactPaneWidth := Value;
  Realign;
  Invalidate;
end;

procedure TW11SplitView.SetDisplayMode(Value: TW11SplitDisplayMode);
begin
  FDisplayMode := Value;
  Realign;
  Invalidate;
end;

procedure TW11SplitView.SetPanePlacement(Value: TW11PanePlacement);
begin
  FPanePlacement := Value;
  Realign;
  Invalidate;
end;

procedure TW11SplitView.SetPaneBackground(Value: TW11PaneBackground);
begin
  FPaneBackground := Value;
  InvalidateTree;
end;

procedure TW11SplitView.SetIsPaneOpen(Value: Boolean);
begin
  if Value = FIsPaneOpen then Exit;
  if Value and Assigned(FOnPaneOpening) and not (csLoading in ComponentState) then
    FOnPaneOpening(Self);
  FIsPaneOpen := Value;
  if csLoading in ComponentState then Exit;
  FAnim.AnimateTo(Ord(Value), 200);
  AnimStep(nil);
end;

procedure TW11SplitView.AnimStep(Sender: TObject);
begin
  Realign;
  InvalidateTree;
  if not FIsPaneOpen and not FAnim.Running and (FAnim.Value = 0) and Assigned(FOnPaneClosed) and
    not (csLoading in ComponentState) then
    FOnPaneClosed(Self);
end;

function TW11SplitView.IsOverlay: Boolean;
begin
  Result := FDisplayMode in [sdOverlay, sdCompactOverlay];
end;

function TW11SplitView.ClosedPaneWidth: Integer;
begin
  if FDisplayMode in [sdCompactOverlay, sdCompactInline] then
    Result := FCompactPaneWidth
  else
    Result := 0;
end;

function TW11SplitView.CurrentPaneWidth: Integer;
begin
  Result := ClosedPaneWidth + Round((FPaneWidth - ClosedPaneWidth) * FAnim.Value);
end;

function TW11SplitView.PaneRect: TRect;
var
  W: Integer;
begin
  W := CurrentPaneWidth;
  if FPanePlacement = ppLeft then
    Result := Rect(0, 0, W, ClientHeight)
  else
    Result := Rect(ClientWidth - W, 0, ClientWidth, ClientHeight);
end;

function TW11SplitView.ContentInsets: TRect;
var
  W: Integer;
begin
  { inline: the content beside the pane; overlay: beside its compact strip only }
  if IsOverlay then W := ClosedPaneWidth else W := CurrentPaneWidth;
  if FPanePlacement = ppLeft then
    Result := Rect(W, 0, 0, 0)
  else
    Result := Rect(0, 0, W, 0);
end;

procedure TW11SplitView.AlignControls(AControl: TControl; var Rect: TRect);
var
  R: TRect;
begin
  inherited AlignControls(AControl, Rect);
  if FPane = nil then Exit;
  R := PaneRect;
  FPane.SetBounds(R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top);
  if IsOverlay then
    FPane.BringToFront;
end;

procedure TW11SplitView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if FIsPaneOpen and IsOverlay and not PtInRect(PaneRect, Point(X, Y)) and
    not (csDesigning in ComponentState) then
    IsPaneOpen := False;
end;

function TW11SplitView.PaneColor: TW11Color;
var
  Pal: PW11Palette;
  B: TW11PaneBackground;
begin
  Pal := Palette;
  B := FPaneBackground;
  if B = pbAuto then
    if IsOverlay and (FAnim.Value > 0) then B := pbFlyout else B := pbLayer;
  case B of
    pbFlyout: Result := Pal.Flyout;
    pbLayer: Result := Pal.LayerFill;
    pbSolid: Result := Pal.SolidBackgroundTertiary;
  else
    Result := 0;
  end;
end;

procedure TW11SplitView.PaintSurface(P: TW11Painter);
var
  R: TRect;
  Pal: PW11Palette;
  I: Integer;
  X: Single;
begin
  R := PaneRect;
  if R.Right <= R.Left then Exit;
  Pal := Palette;
  P.FillRect(R, PaneColor);
  { the pane's open edge: a stroke, and over the content a soft shadow }
  if FPanePlacement = ppLeft then X := R.Right - 0.5 else X := R.Left + 0.5;
  P.Line(X, 0, X, ClientHeight, 1, Pal.FlyoutStroke);
  if IsOverlay and (FAnim.Value > 0) then
    for I := 1 to Scale(8) do
      if FPanePlacement = ppLeft then
        P.Line(X + I, 0, X + I, ClientHeight, 1, Argb(Round(28 * (1 - I / (Scale(8) + 1)) * FAnim.Value), 0, 0, 0))
      else
        P.Line(X - I, 0, X - I, ClientHeight, 1, Argb(Round(28 * (1 - I / (Scale(8) + 1)) * FAnim.Value), 0, 0, 0));
end;

{ ---- TW11Divider ---- }

constructor TW11Divider.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle - [csSetCaption];
  TabStop := False;
  Width := 240;
  Height := 16;
end;

procedure TW11Divider.SetOrientation(Value: TW11DividerOrientation);
begin
  FOrientation := Value;
  Invalidate;
end;

procedure TW11Divider.PaintContent(P: TW11Painter);
var
  Pal: PW11Palette;
  S: WideString;
  W, Gap: Integer;
  CY, CX: Single;
begin
  Pal := Palette;
  if FOrientation = doVertical then
  begin
    CX := Round(ClientWidth / 2) + 0.5;
    P.Line(CX, 0, CX, ClientHeight, 1, Pal.Divider);
    Exit;
  end;
  CY := Round(ClientHeight / 2) + 0.5;
  S := CaptionW;
  if S = '' then
  begin
    P.Line(0, CY, ClientWidth, CY, 1, Pal.Divider);
    Exit;
  end;
  { the caption in the middle, the line on both sides }
  W := W11TextExtent(S, TextFont(txCaption)).cx;
  Gap := Scale(8);
  P.Text(S, ClientRect, TextFont(txCaption), Pal.TextSecondary, whCenter, wvCenter, [wtEllipsis]);
  P.Line(0, CY, (ClientWidth - W) / 2 - Gap, CY, 1, Pal.Divider);
  P.Line((ClientWidth + W) / 2 + Gap, CY, ClientWidth, CY, 1, Pal.Divider);
end;

initialization

finalization
  if MouseHook <> 0 then
    UnhookWindowsHookEx(MouseHook);
  MouseHook := 0;
  { a split view freed later (with its form, after the units' finalization) finds no list }
  FreeAndNil(HookClients);
end.
