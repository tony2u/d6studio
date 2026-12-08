{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Window;

{ The window of a Windows 11 program: TW11Window and TW11TitleBar.

  TW11Window is dropped on a form (one per form). At run time it gives the
  form:
    * the title bar in the theme's mode (dark title bar when the theme is dark);
    * a system backdrop: Mica, Mica Alt or Acrylic (Windows 11 22H2 and later),
      shown through the whole client area, which the Windows 11 controls then
      leave transparent; elsewhere the form's ground is the theme's background;
    * the corners (round, small round, square) and the colours of the caption
      and the border, when set;
    * with ExtendTitleBar, a client area that reaches up into the title bar:
      Windows still draws the caption buttons; the band at the top (the height
      of a TW11TitleBar on the form, else TitleBarHeight) moves the window, and
      a TW11TitleBar draws the icon and the title there. Windows' accent colour on
      title bars (Settings | Personalization | Colors) is ignored by default, as
      Windows 11's own apps do: AccentTitleBar follows it instead.
  Dropped on a form in the designer it sets the form's font to the Windows 11
  text font, for the VCL's own controls.

  It listens to the form's messages through W11ListenWindow. Standard VCL
  controls draw with GDI, which writes no alpha: on a backdrop their text and
  fills would be see-through. While the backdrop shows, a composer
  (TW11BackdropComposer, W11Compose) gives them their alpha
  (ComposeStandardControls, on by default).

  Extending: ApplyWindowAttributes runs whenever the window or the theme
  changes; override it in a descendant to set more DWM attributes, and
  CreateComposer for a composer of one's own. }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, W11Paint, W11Theme, W11Visuals,
  W11Controls, W11Containers, W11Compose;

type
  TW11Backdrop = (wbNone, wbMica, wbMicaAlt, wbAcrylic);
  TW11Corners = (wcDefault, wcRound, wcRoundSmall, wcSquare);
  { What a title bar that the client area reaches into does with Windows'
    setting "Show accent colour on title bars": ignores it (the bar shows the
    backdrop or the theme's background), or follows it (the bar in the accent
    colour while the window is active). }
  TW11AccentTitleBar = (atIgnore, atFollow);

  TW11Window = class(TComponent)
  private
    FForm: TCustomForm;
    FHooked: Boolean;
    FNCTop: Integer;
    FSpacer: TControl;
    FBackdrop: TW11Backdrop;
    FBackdropActive: Boolean;
    FExtendTitleBar: Boolean;
    FTitleExtended: Boolean;
    FTitleBarHeight: Integer;
    FCorners: TW11Corners;
    FCaptionColor: TColor;
    FCaptionTextColor: TColor;
    FBorderColor: TColor;
    FThemeBackground: Boolean;
    FAccentTitleBar: TW11AccentTitleBar;
    FComposeStandardControls: Boolean;
    FComposer: TW11BackdropComposer;
    procedure SetBackdrop(Value: TW11Backdrop);
    procedure SetComposeStandardControls(Value: Boolean);
    procedure UpdateComposer;
    procedure SetExtendTitleBar(Value: Boolean);
    procedure SetCorners(Value: TW11Corners);
    procedure SetCaptionColor(Value: TColor);
    procedure SetCaptionTextColor(Value: TColor);
    procedure SetBorderColor(Value: TColor);
    procedure SetThemeBackground(Value: Boolean);
    procedure SetAccentTitleBar(Value: TW11AccentTitleBar);
    procedure FormBefore(var Msg: TMessage; var Handled: Boolean);
    procedure FormAfter(var Msg: TMessage; var Handled: Boolean);
    procedure Hook;
    procedure UpdateSpacer;
    procedure UpdateTitleExtended;
    procedure Unhook;
    procedure CMW11ThemeChanged(var Msg: TMessage); message CM_W11THEMECHANGED;
  protected
    procedure Loaded; override;
    { Sets the DWM attributes, the backdrop, the frame and the form's ground;
      repaints the form. }
    procedure ApplyWindowAttributes; virtual;
    { Extends the DWM frame into the client area as the settings ask. }
    procedure ExtendFrame; virtual;
    { The height of the band that moves the window, in pixels. }
    function CaptionBandHeight: Integer; virtual;
    { The thickness of the sizing frame at the form's DPI. }
    function FrameThickness: Integer;
    { The caption button at ScreenPt - HTMINBUTTON, HTMAXBUTTON, HTCLOSE -, 0 for none: for the
      maximized window, where DWM finds no caption button over a client area that reaches into the
      title bar. The buttons' rectangle is DWM's, cut in equal parts (close alone without minimize
      and maximize). }
    function CaptionButtonAt(const ScreenPt: TPoint): Integer; virtual;
    function Active: Boolean;
    { True when the title bar shows the accent colour now: AccentTitleBar is
      atFollow, the title bar extended, and Windows' setting on. }
    function AccentTitle: Boolean;
    { Makes the composer of the form's standard controls (W11Compose) while the backdrop shows:
      override to return one of your own. }
    function CreateComposer: TW11BackdropComposer; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { True while the backdrop shows through the client area. }
    property BackdropActive: Boolean read FBackdropActive;
    { The composer of the form's standard controls while it works (a backdrop showing,
      ComposeStandardControls), else nil. }
    property Composer: TW11BackdropComposer read FComposer;
    property Form: TCustomForm read FForm;
  published
    property AccentTitleBar: TW11AccentTitleBar read FAccentTitleBar write SetAccentTitleBar default atIgnore;
    property Backdrop: TW11Backdrop read FBackdrop write SetBackdrop default wbMica;
    { clDefault: Windows' colours. }
    property BorderColor: TColor read FBorderColor write SetBorderColor default clDefault;
    property CaptionColor: TColor read FCaptionColor write SetCaptionColor default clDefault;
    property CaptionTextColor: TColor read FCaptionTextColor write SetCaptionTextColor default clDefault;
    { The VCL's own controls on the form (TButton, TEdit, TLabel ...) drawn so that they compose with
      the backdrop: their text and fills opaque, their transparent parts showing it (W11Compose). }
    property ComposeStandardControls: Boolean read FComposeStandardControls write SetComposeStandardControls
      default True;
    property Corners: TW11Corners read FCorners write SetCorners default wcDefault;
    property ExtendTitleBar: Boolean read FExtendTitleBar write SetExtendTitleBar default False;
    { The form's Color follows the theme's background (when no backdrop shows). }
    property ThemeBackground: Boolean read FThemeBackground write SetThemeBackground default True;
    { The band's height (at 96 DPI) when the form has no TW11TitleBar. }
    property TitleBarHeight: Integer read FTitleBarHeight write FTitleBarHeight default 32;
  end;

  { The title bar of a form whose TW11Window extends into it: the form's icon
    and caption (or Caption, Subtitle), clear of the caption buttons. It holds
    controls (a search box ...); where it shows nothing it moves the window.
    Where Windows cannot extend the frame (no DWM composition) the window keeps
    Windows' title bar: this bar then shows only its controls, on the theme's ground. }
  TW11TitleBar = class(TW11CustomPanel)
  private
    FSubtitle: string;
    FShowIcon: Boolean;
    procedure SetSubtitle(const Value: string);
    procedure SetShowIcon(Value: Boolean);
    procedure WMNCHitTest(var Msg: TWMNCHitTest); message WM_NCHITTEST;
  protected
    procedure PaintBackground(P: TW11Painter); override;
    procedure PaintContent(P: TW11Painter); override;
    { The area of the caption buttons, which Windows draws, in the client area
      (at the right, 138 px at 96 DPI wide when Windows does not tell). }
    function CaptionButtonsRect: TRect; virtual;
    { True when the bar shows Windows' accent colour now (the form's
      TW11Window follows that setting, and the form is active). }
    function ShowsAccent: Boolean;
    { The title: Caption, else the form's caption. }
    function TitleText: WideString; virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property Align default alTop;
    property Caption;
    property Padding;
    property ShowIcon: Boolean read FShowIcon write SetShowIcon default True;
    property Subtitle: string read FSubtitle write SetSubtitle;
    property SystemFont;
  end;

implementation

uses SysUtils, DwmApi, UxTheme, ShellScaling, W11Compat;

type
  { The band at the top of a maximized form whose client area reaches into the title bar: the
    pixels of the sizing frame that lie above the screen. Aligned first at the top, it keeps the
    form's aligned controls on the screen; it paints nothing. }
  TW11FrameSpacer = class(TGraphicControl)
  end;

{ ---- TW11Window ---- }

constructor TW11Window.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  if AOwner is TCustomForm then
    FForm := TCustomForm(AOwner);
  FBackdrop := wbMica;
  FTitleBarHeight := 32;
  FCaptionColor := clDefault;
  FCaptionTextColor := clDefault;
  FBorderColor := clDefault;
  FThemeBackground := True;
  FComposeStandardControls := True;
  { dropped in the designer: the form takes the Windows 11 text font }
  if (FForm <> nil) and (csDesigning in ComponentState) and not (csLoading in AOwner.ComponentState) then
  begin
    TForm(FForm).Font.Name := W11TextFontName;
    TForm(FForm).Font.Height := -ScaleForDpi(14, FForm);
  end;
  W11ThemeManager.AddClient(Self);
end;

destructor TW11Window.Destroy;
begin
  FreeAndNil(FComposer);
  Unhook;
  if W11ThemeManager <> nil then
    W11ThemeManager.RemoveClient(Self);
  inherited Destroy;
end;

function TW11Window.Active: Boolean;
begin
  Result := (FForm <> nil) and not (csDesigning in ComponentState);
end;

procedure TW11Window.Loaded;
begin
  inherited Loaded;
  Hook;
  if Active and FForm.HandleAllocated then
    ApplyWindowAttributes;
end;

procedure TW11Window.Hook;
begin
  if FHooked or not Active then Exit;
  W11ListenWindow(FForm, FormBefore);
  W11ListenWindow(FForm, FormAfter, True);
  FHooked := True;
  UpdateTitleExtended;
end;

{ The client area reaches into the title bar where ExtendTitleBar asks and Windows can extend the frame - DWM
  composes the window, always from Windows 8 on; not on Windows XP, nor on Vista and 7 without Aero. There the
  window keeps Windows' own title bar with its caption buttons, which DWM would draw in the extended frame. }
procedure TW11Window.UpdateTitleExtended;
var
  On: BOOL;
begin
  FTitleExtended := FExtendTitleBar and Succeeded(DwmIsCompositionEnabled(On)) and On;
end;

procedure TW11Window.Unhook;
begin
  if not FHooked then Exit;
  FHooked := False;
  W11UnlistenWindow(FForm, FormBefore);
  W11UnlistenWindow(FForm, FormAfter);
end;

procedure TW11Window.CMW11ThemeChanged(var Msg: TMessage);
begin
  if Active and FForm.HandleAllocated then
    ApplyWindowAttributes;
end;

function TW11Window.FrameThickness: Integer;
var
  Dpi: Integer;
begin
  Dpi := GetControlDpi(FForm);
  Result := GetSystemMetricForDpi(SM_CYFRAME, Dpi) + GetSystemMetricForDpi(SM_CXPADDEDBORDER, Dpi);
end;

procedure TW11Window.UpdateSpacer;
var
  Zoomed: Boolean;
  H: Integer;
begin
  if not Active or not FForm.HandleAllocated then Exit;
  Zoomed := FTitleExtended and IsZoomed(FForm.Handle);
  if Zoomed and (FSpacer = nil) then
  begin
    FSpacer := TW11FrameSpacer.Create(Self);
    FSpacer.Visible := False;
    FSpacer.Align := alTop;
    FSpacer.Parent := FForm;
    if FComposer <> nil then
      FComposer.Exclude := FSpacer;
  end;
  if FSpacer = nil then Exit;
  if Zoomed then
  begin
    H := FrameThickness;
    if (not FSpacer.Visible) or (FSpacer.Height <> H) then
    begin
      { above every other control aligned at the top }
      FSpacer.SetBounds(0, -H - 1, FForm.ClientWidth, H);
      FSpacer.Visible := True;
      ExtendFrame;
    end;
  end
  else if FSpacer.Visible then
  begin
    FSpacer.Visible := False;
    ExtendFrame;
  end;
end;

function TW11Window.CaptionButtonAt(const ScreenPt: TPoint): Integer;
var
  B, WR: TRect;
  N, W, I: Integer;
begin
  Result := 0;
  if not FForm.HandleAllocated or not IsZoomed(FForm.Handle) then Exit;
  if Failed(DwmGetWindowAttribute(FForm.Handle, DWMWA_CAPTION_BUTTON_BOUNDS, @B, SizeOf(B))) or
    IsRectEmpty(B) then Exit;
  GetWindowRect(FForm.Handle, WR);
  OffsetRect(B, WR.Left, WR.Top);
  { the band above the screen's top belongs to the buttons too: the pointer there is at the top }
  if WR.Top < 0 then B.Top := WR.Top;
  if not PtInRect(B, ScreenPt) then Exit;
  if (biMinimize in TForm(FForm).BorderIcons) or (biMaximize in TForm(FForm).BorderIcons) then N := 3 else N := 1;
  W := (B.Right - B.Left) div N;
  if W < 1 then Exit;
  I := (ScreenPt.X - B.Left) div W;
  if I >= N then I := N - 1;
  { the right-most is close }
  case N - 1 - I of
    0: Result := HTCLOSE;
    1: Result := HTMAXBUTTON;
  else
    Result := HTMINBUTTON;
  end;
end;

function TW11Window.CaptionBandHeight: Integer;
var
  I: Integer;
  C: TControl;
begin
  for I := 0 to FForm.ControlCount - 1 do
  begin
    C := FForm.Controls[I];
    if (C is TW11TitleBar) and C.Visible then
    begin
      Result := C.BoundsRect.Bottom;
      Exit;
    end;
  end;
  Result := ScaleForDpi(FTitleBarHeight, FForm);
end;

procedure TW11Window.ExtendFrame;
var
  M: TMargins;
begin
  FillChar(M, SizeOf(M), 0);
  if FBackdropActive then
  begin
    M.cxLeftWidth := -1;
    M.cxRightWidth := -1;
    M.cyTopHeight := -1;
    M.cyBottomHeight := -1;
  end
  else if FTitleExtended then
    M.cyTopHeight := CaptionBandHeight;
  DwmExtendFrameIntoClientArea(FForm.Handle, M);
end;

procedure TW11Window.ApplyWindowAttributes;
const
  CornerPref: array[TW11Corners] of Integer = (DWMWCP_DEFAULT, DWMWCP_ROUND, DWMWCP_ROUNDSMALL,
    DWMWCP_DONOTROUND);
  BackdropType: array[TW11Backdrop] of Integer = (DWMSBT_NONE, DWMSBT_MAINWINDOW, DWMSBT_TABBEDWINDOW,
    DWMSBT_TRANSIENTWINDOW);
var
  H: HWND;
  V: Integer;
  C: COLORREF;

  procedure SetColor(Attr: DWORD; Color: TColor);
  begin
    if Color = clDefault then
      C := DWMWA_COLOR_DEFAULT
    else
      C := ColorToRGB(Color);
    DwmSetWindowAttribute(H, Attr, @C, SizeOf(C));
  end;

begin
  H := FForm.Handle;
  UpdateTitleExtended;
  SetWindowDarkMode(H, W11ThemeManager.IsDark);
  SetWindowCornerPreference(H, CornerPref[FCorners]);
  V := BackdropType[FBackdrop];
  { Windows before 11 22H2 refuses the attribute: no backdrop then }
  FBackdropActive := Succeeded(DwmSetWindowAttribute(H, DWMWA_SYSTEMBACKDROP_TYPE, @V, SizeOf(V))) and
    (FBackdrop <> wbNone);
  if (FCaptionColor = clDefault) and FTitleExtended and (FAccentTitleBar = atIgnore) then
  begin
    { the caption strip DWM keeps behind the client area for the caption buttons: no colour of its
      own (the accent, with "Show accent colour on title bars"), so that the bar shows the backdrop;
      the theme's background where there is none, or when Windows refuses no colour }
    C := DWMWA_COLOR_NONE;
    if not FBackdropActive or Failed(DwmSetWindowAttribute(H, DWMWA_CAPTION_COLOR, @C, SizeOf(C))) then
    begin
      C := ColorToRGB(ArgbToColor(W11ThemeManager.Palette.SolidBackground));
      DwmSetWindowAttribute(H, DWMWA_CAPTION_COLOR, @C, SizeOf(C));
    end;
  end
  else
    SetColor(DWMWA_CAPTION_COLOR, FCaptionColor);
  SetColor(DWMWA_TEXT_COLOR, FCaptionTextColor);
  SetColor(DWMWA_BORDER_COLOR, FBorderColor);
  ExtendFrame;
  if FThemeBackground then
    TForm(FForm).Color := ArgbToColor(W11ThemeManager.Palette.SolidBackground);
  UpdateComposer;
  SetWindowPos(H, 0, 0, 0, 0, 0, SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or
    SWP_NOACTIVATE);
  RedrawWindow(H, nil, 0, RDW_INVALIDATE or RDW_ERASE or RDW_ALLCHILDREN or RDW_FRAME);
end;

procedure TW11Window.FormBefore(var Msg: TMessage; var Handled: Boolean);
const
  Commands: array[0..2] of Integer = (SC_MINIMIZE, SC_MAXIMIZE, SC_CLOSE);
var
  R: LRESULT;
  DC: HDC;
  CR: TRect;
  Cmd: Integer;
begin
  if FTitleExtended and FForm.HandleAllocated and
    DwmDefWindowProc(FForm.Handle, Msg.Msg, Msg.WParam, Msg.LParam, R) then
  begin
    { the caption buttons, which DWM draws in the extended frame }
    Msg.Result := R;
    Handled := True;
    Exit;
  end;
  { a caption button that CaptionButtonAt found (DWM did not): the click runs its command on release }
  if FTitleExtended and ((Msg.Msg = WM_NCLBUTTONDOWN) or (Msg.Msg = WM_NCLBUTTONDBLCLK) or
    (Msg.Msg = WM_NCLBUTTONUP)) and ((Msg.WParam = HTMINBUTTON) or (Msg.WParam = HTMAXBUTTON) or
    (Msg.WParam = HTCLOSE)) then
  begin
    if Msg.Msg = WM_NCLBUTTONUP then
    begin
      case Msg.WParam of
        HTMINBUTTON: Cmd := Commands[0];
        HTMAXBUTTON: if IsZoomed(FForm.Handle) then Cmd := SC_RESTORE else Cmd := Commands[1];
      else
        Cmd := Commands[2];
      end;
      PostMessage(FForm.Handle, WM_SYSCOMMAND, Cmd, 0);
    end;
    Msg.Result := 0;
    Handled := True;
    Exit;
  end;
  case Msg.Msg of
    CM_W11QUERYBACKDROP:
      begin
        Msg.Result := 0;
        if FBackdropActive then Msg.Result := Msg.Result or W11BackdropClient;
        if FTitleExtended then Msg.Result := Msg.Result or W11BackdropTitleBar;
        if FExtendTitleBar and not FTitleExtended then Msg.Result := Msg.Result or W11BackdropTitleNative;
        if AccentTitle then Msg.Result := Msg.Result or W11BackdropAccentTitle;
        Handled := True;
      end;
    WM_ERASEBKGND:
      if FBackdropActive then
      begin
        { black is transparent where the frame is extended: the backdrop shows; in the composer's white
          pass the ground is white (W11Compose) }
        DC := HDC(Msg.WParam);
        Windows.GetClientRect(FForm.Handle, CR);
        if W11GroundPass = gpWhite then
          FillRect(DC, CR, GetStockObject(WHITE_BRUSH))
        else
          FillRect(DC, CR, GetStockObject(BLACK_BRUSH));
        Msg.Result := 1;
        Handled := True;
      end;
    WM_NCCALCSIZE:
      { the client area will keep the window's top edge (FormAfter): no caption }
      if FTitleExtended and (Msg.WParam <> 0) then
        FNCTop := PNCCalcSizeParams(Msg.LParam).rgrc[0].Top;
  end;
end;

procedure TW11Window.FormAfter(var Msg: TMessage; var Handled: Boolean);
var
  P: TPoint;
begin
  case Msg.Msg of
    WM_NCCALCSIZE:
      if FTitleExtended and (Msg.WParam <> 0) then
      begin
        { the client area keeps the window's top edge, maximized too: DWM then finds its caption
          buttons there (hover, press, click); the spacer keeps the controls below the band of the
          frame that a maximized window has above the screen }
        PNCCalcSizeParams(Msg.LParam).rgrc[0].Top := FNCTop;
        Msg.Result := 0;
      end;
    WM_SIZE:
      UpdateSpacer;
    WM_NCHITTEST:
      if FTitleExtended and (CaptionButtonAt(Point(TWMNCHitTest(Msg).XPos, TWMNCHitTest(Msg).YPos)) <> 0) then
        Msg.Result := CaptionButtonAt(Point(TWMNCHitTest(Msg).XPos, TWMNCHitTest(Msg).YPos))
      else if FTitleExtended and (Msg.Result = HTCLIENT) then
      begin
        P := FForm.ScreenToClient(Point(TWMNCHitTest(Msg).XPos, TWMNCHitTest(Msg).YPos));
        if not IsZoomed(FForm.Handle) and (P.Y < FrameThickness) then
          Msg.Result := HTTOP
        else if P.Y < CaptionBandHeight then
          Msg.Result := HTCAPTION;
      end;
    WM_CREATE:
      ApplyWindowAttributes;
    WM_ACTIVATE:
      begin
        ExtendFrame;
        RedrawWindow(FForm.Handle, nil, 0, RDW_INVALIDATE or RDW_ALLCHILDREN);
      end;
    { RAD Studio's form answers it with its GlassFrame's margins - none -, which would take the extended
      frame away }
    WM_DWMNCRENDERINGCHANGED:
      ExtendFrame;
    { Aero turned on or off (Vista, 7): the title bar extended or Windows' own, the frame extended again
      (RAD Studio's form takes it away here too) }
    WM_DWMCOMPOSITIONCHANGED:
      ApplyWindowAttributes;
    { a new DPI, the form scaled for it: the modernized VCL's message after it, RAD Studio's form's own }
{$IFDEF UNICODE}
    WM_DPICHANGED:
{$ELSE}
    CM_DPICHANGED:
{$ENDIF}
      ExtendFrame;
  end;
end;
procedure TW11Window.SetComposeStandardControls(Value: Boolean);
begin
  if Value = FComposeStandardControls then Exit;
  FComposeStandardControls := Value;
  if Active and FForm.HandleAllocated then ApplyWindowAttributes;
end;

function TW11Window.CreateComposer: TW11BackdropComposer;
begin
  Result := TW11BackdropComposer.Create(Self);
end;

procedure TW11Window.UpdateComposer;
begin
  if Active and FBackdropActive and FComposeStandardControls and FForm.HandleAllocated then
  begin
    if FComposer = nil then
    begin
      FComposer := CreateComposer;
      FComposer.Exclude := FSpacer;
      FComposer.Attach(FForm);
    end;
  end
  else
    FreeAndNil(FComposer);
end;

procedure TW11Window.SetBackdrop(Value: TW11Backdrop);
begin
  FBackdrop := Value;
  if Active and FForm.HandleAllocated then ApplyWindowAttributes;
end;

procedure TW11Window.SetExtendTitleBar(Value: Boolean);
begin
  FExtendTitleBar := Value;
  UpdateTitleExtended;
  if Active and FForm.HandleAllocated then ApplyWindowAttributes;
end;

procedure TW11Window.SetCorners(Value: TW11Corners);
begin
  FCorners := Value;
  if Active and FForm.HandleAllocated then ApplyWindowAttributes;
end;

procedure TW11Window.SetCaptionColor(Value: TColor);
begin
  FCaptionColor := Value;
  if Active and FForm.HandleAllocated then ApplyWindowAttributes;
end;

procedure TW11Window.SetCaptionTextColor(Value: TColor);
begin
  FCaptionTextColor := Value;
  if Active and FForm.HandleAllocated then ApplyWindowAttributes;
end;

procedure TW11Window.SetBorderColor(Value: TColor);
begin
  FBorderColor := Value;
  if Active and FForm.HandleAllocated then ApplyWindowAttributes;
end;

procedure TW11Window.SetThemeBackground(Value: Boolean);
begin
  FThemeBackground := Value;
  if Active and FForm.HandleAllocated then ApplyWindowAttributes;
end;

procedure TW11Window.SetAccentTitleBar(Value: TW11AccentTitleBar);
begin
  FAccentTitleBar := Value;
  if Active and FForm.HandleAllocated then ApplyWindowAttributes;
end;

function TW11Window.AccentTitle: Boolean;
begin
  Result := FTitleExtended and (FAccentTitleBar = atFollow) and W11SystemAccentTitleBars;
end;

{ ---- TW11TitleBar ---- }

constructor TW11TitleBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csSetCaption];
  FShowIcon := True;
  Align := alTop;
  Height := 32;
end;

procedure TW11TitleBar.SetSubtitle(const Value: string);
begin
  FSubtitle := Value;
  Invalidate;
end;

procedure TW11TitleBar.SetShowIcon(Value: Boolean);
begin
  FShowIcon := Value;
  Invalidate;
end;

procedure TW11TitleBar.WMNCHitTest(var Msg: TWMNCHitTest);
begin
  { the form's band moves the window }
  if csDesigning in ComponentState then
    inherited
  else
    Msg.Result := HTTRANSPARENT;
end;

{ The flags of CM_W11QUERYBACKDROP of the bar's form at run time; 0 in the designer. }
function TitleBarFlags(Bar: TW11TitleBar): Integer;
var
  Form: TCustomForm;
begin
  Result := 0;
  Form := GetParentForm(Bar);
  if (Form <> nil) and Form.HandleAllocated and not (csDesigning in Bar.ComponentState) then
    Result := Form.Perform(CM_W11QUERYBACKDROP, 0, 0);
end;

function TW11TitleBar.ShowsAccent: Boolean;
var
  Form: TCustomForm;
begin
  Form := GetParentForm(Self);
  Result := (TitleBarFlags(Self) and W11BackdropAccentTitle <> 0) and (Form <> nil) and Form.Active;
end;

function TW11TitleBar.CaptionButtonsRect: TRect;
var
  Form: TCustomForm;
  B, W: TRect;
  Origin: TPoint;
begin
  Result := Rect(ClientWidth - Scale(138), 0, ClientWidth, Scale(32));
  Form := GetParentForm(Self);
  if (Form = nil) or not Form.HandleAllocated or not HandleAllocated or
    Failed(DwmGetWindowAttribute(Form.Handle, DWMWA_CAPTION_BUTTON_BOUNDS, @B, SizeOf(B))) or
    IsRectEmpty(B) then Exit;
  { DWM gives them in the window's coordinates }
  GetWindowRect(Form.Handle, W);
  Origin := ClientToScreen(Point(0, 0));
  OffsetRect(B, W.Left - Origin.X, W.Top - Origin.Y);
  Result := B;
end;

procedure TW11TitleBar.PaintBackground(P: TW11Painter);
var
  B: TRect;
begin
  if ShowsAccent then
  begin
    { the accent colour Windows paints its caption strip in, all over the bar but where the caption
      buttons are, which DWM draws on that strip behind the client area }
    B := CaptionButtonsRect;
    P.Clear(0);
    P.FillRect(Rect(0, 0, B.Left, ClientHeight), W11SystemAccentRamp[asBase]);
    P.FillRect(Rect(B.Left, B.Bottom, ClientWidth, ClientHeight), W11SystemAccentRamp[asBase]);
  end
  else if TitleBarFlags(Self) and W11BackdropTitleBar <> 0 then
    { the extended frame shows where the bar leaves its pixels transparent }
    P.Clear(0)
  else
    inherited PaintBackground(P);
end;

function TW11TitleBar.TitleText: WideString;
var
  Form: TCustomForm;
begin
  Result := CaptionW;
  if Result = '' then
  begin
    Form := GetParentForm(Self);
    if Form <> nil then
      Result := W11Wide(Form.Caption);
  end;
end;

procedure TW11TitleBar.PaintContent(P: TW11Painter);
var
  Form: TCustomForm;
  X, W, Right: Integer;
  Icon: HICON;
  Color, SubColor: TW11Color;
  S: WideString;
begin
  { Windows' own title bar shows the icon and the title: the window cannot reach into it }
  if TitleBarFlags(Self) and W11BackdropTitleNative <> 0 then Exit;
  Form := GetParentForm(Self);
  X := Scale(16);
  if FShowIcon then
  begin
    Icon := 0;
    if (Form is TForm) and not TForm(Form).Icon.Empty then
      Icon := TForm(Form).Icon.Handle
    else if not Application.Icon.Empty then
      Icon := Application.Icon.Handle;
    if Icon <> 0 then
    begin
      P.DrawIcon(Icon, Rect(X, (ClientHeight - Scale(16)) div 2, X + Scale(16),
        (ClientHeight + Scale(16)) div 2));
      Inc(X, Scale(32));
    end;
  end;
  if ShowsAccent then
  begin
    Color := W11TextOnColor(W11SystemAccentRamp[asBase]);
    SubColor := ArgbFade(Color, 200);
  end
  else
  begin
    if (Form <> nil) and not Form.Active and not (csDesigning in ComponentState) then
      Color := Palette.TextTertiary
    else
      Color := Palette.TextPrimary;
    SubColor := Palette.TextSecondary;
  end;
  { the text ends before the caption buttons }
  Right := CaptionButtonsRect.Left - Scale(8);
  S := TitleText;
  W := W11TextExtent(S, TextFont(txCaption)).cx;
  P.Text(S, Rect(X, 0, Right, ClientHeight), TextFont(txCaption), Color, whLeft, wvCenter, [wtEllipsis]);
  if FSubtitle <> '' then
    P.Text(W11Wide(FSubtitle), Rect(X + W + Scale(8), 0, Right, ClientHeight), TextFont(txCaption),
      SubColor, whLeft, wvCenter, [wtEllipsis]);
end;

end.
