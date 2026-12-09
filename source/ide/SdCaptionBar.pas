{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdCaptionBar;

{ Buttons on a form's title bar, left of its caption buttons (minimize, maximize, close), that look and
  work as those do.

  The form keeps Windows' own title bar, which DWM draws and no program can paint into, so each button
  is a window of its own: a borderless pop-up that the form owns - above the form, with it in the
  z-order - and that is never activated. TSdCaptionBar, one per form (ForForm), follows the form - its
  place and size (the caption buttons' bounds as DWM reports them, DWMWA_CAPTION_BUTTON_BOUNDS), its
  DPI, the system's colours and metrics, the caption's active or inactive look - and lines its buttons
  up from the caption buttons leftwards, by their Order. They are hidden while the form is hidden or
  minimized; while a modal window disables the form's input they stay but do nothing; a button goes
  away, with those after it, while the title bar has no room for it beside the form's caption.

  A TSdCaptionButton is see-through, a layered window with per-pixel alpha: the title bar shows through
  it, and the pointer over it and a press lay a translucent ground on it, as on the caption buttons -
  the hover's fading in and out. A click - pressed and let go on it, as on the caption buttons - drops
  its Menu under it, as a combo box drops its list, else runs its Action or OnClick. What it shows is
  drawn in the title bar's text colour: its Text (EmptyText, paler, when that is '') and a drop-down
  arrow (DropArrow), or a Glyph of Windows' icon font, as the caption buttons show theirs; a
  descendant draws something else in DrawContent and asks for its width in ContentWidth. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, Menus, SdUI;

type
  TSdCaptionBar = class;

  TSdCaptionButton = class(TSdControl)
  private
    FBar: TSdCaptionBar;
    FOrder: Integer;
    FMenu: TPopupMenu;
    FDropArrow: Boolean;
    FGlyph: WideChar;
    FEmptyText: string;
    FShown: Boolean;             // False: kept hidden
    FMinWidth, FMaxWidth: Integer;
    FHot: Boolean;               // the pointer is over the button
    FDown: Boolean;              // its menu is open
    FPressing: Boolean;          // the left button went down on it and is held (the mouse captured)
    FPressInside: Boolean;       // ... and the pointer is on it
    FLevel: Integer;             // the hover's ground, 0 - 255 of its full strength
    FFadeFrom, FFadeTo: Integer; // a fade of FLevel ...
    FFadeStart: Cardinal;        // ... from its start (GetTickCount) ...
    FFadeTime: Cardinal;         // ... in that many ms
    FBounds: TRect;              // where the bar put it, on the screen
    FClosedAt: Cardinal;         // when the menu closed last (0: no press seen since)
    FDpi: Integer;               // the DPI Font is made for (0: not yet)
    procedure CMTextChanged(var Message: TMessage); message CM_TEXTCHANGED;
    procedure CMEnabledChanged(var Message: TMessage); message CM_ENABLEDCHANGED;
    procedure WMMouseActivate(var Message: TWMMouseActivate); message WM_MOUSEACTIVATE;
    procedure WMMouseMove(var Message: TWMMouseMove); message WM_MOUSEMOVE;
    procedure WMMouseLeave(var Message: TMessage); message WM_MOUSELEAVE;
    procedure WMLButtonDown(var Message: TWMLButtonDown); message WM_LBUTTONDOWN;
    procedure WMLButtonUp(var Message: TWMLButtonUp); message WM_LBUTTONUP;
    procedure WMTimer(var Message: TWMTimer); message WM_TIMER;
    procedure SetEmptyText(const Value: string);
    procedure SetShown(Value: Boolean);
    procedure SetDropArrow(Value: Boolean);
    procedure SetGlyph(Value: WideChar);
    procedure SetMinWidth(Value: Integer);
    procedure SetMaxWidth(Value: Integer);
    procedure SetHot(Value: Boolean);
    procedure SetLevel(Value: Integer);
    procedure PressCancel(Sender: TObject);
    procedure Relayout;
    procedure FitFont(Dpi: Integer);
    function ShowsGlyph: Boolean;
    function MakeGlyphFont: HFONT;
    procedure PlaceAt(const R: TRect);
    procedure HideButton;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure CreateWnd; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    function GetActionLinkClass: TControlActionLinkClass; override;
    { the menu drops, else the action or OnClick runs }
    procedure Click; override;
    { what the button shows: Text, else EmptyText }
    function ShownText: string;
    { the space at its sides, around the text and the arrow, and between it and its neighbour on the
      title bar: half the text's height }
    function Padding: Integer;
    { the width the button asks for, its padding included, in Font (MinWidth and MaxWidth then apply):
      the base's is the text's and the arrow's }
    function ContentWidth: Integer; virtual;
    { what the button shows, in Ink on the title bar's colour Back: a picture W x H px whose pixels are
      Bits (32-bit, top-down, opaque, filled with Back), DC its bitmap's DC with Font selected. Drawn in
      Ink alone - the button reads back how much of Ink each pixel took, and lays that on the title
      bar. The base draws the text (DirectWrite as Windows draws the title, else GDI+, else GDI) and,
      with DropArrow, the arrow at the right }
    procedure DrawContent(DC: HDC; Bits: PCardinal; W, H: Integer; Ink, Back: TColor); virtual;
    { the button's picture given to its window, now (no queued paint: Windows draws the title bar at
      once); a descendant calls it after a change of what DrawContent draws that keeps its width }
    procedure Render;
  public
    { a button of AForm's title bar, owned by it; AOrder places it among the form's other buttons -
      the lowest next to the caption buttons, equal ones in the order they were made. Shown with the
      form's next move or show }
    constructor CreateFor(AForm: TForm; AOrder: Integer = 0);
    destructor Destroy; override;
    { Menu under the button, the button pressed while it is open }
    procedure DropDown;
    property Order: Integer read FOrder;
    property Menu: TPopupMenu read FMenu write FMenu;
    { a drop-down arrow right of the text, as a combo box's }
    property DropArrow: Boolean read FDropArrow write SetDropArrow;
    { a character of Windows' icon font shown in place of the text and the arrow (#0: none); Text
      where Windows has no icon font }
    property Glyph: WideChar read FGlyph write SetGlyph;
    { shown, paler, while Text is '' }
    property EmptyText: string read FEmptyText write SetEmptyText;
    { False: the button stays hidden whatever the form does; True (the default): it follows the form.
      An action's Visible sets it }
    property Shown: Boolean read FShown write SetShown;
    { its width's bounds in text heights (0: none) }
    property MinWidth: Integer read FMinWidth write SetMinWidth;
    property MaxWidth: Integer read FMaxWidth write SetMaxWidth;
    property Text;
    property Enabled;
    { an action's caption (without its '&'), Enabled and Visible (Shown) are the button's }
    property Action;
    property OnClick;
  end;

  { the title bar's buttons of a form: their places, the form's messages they follow }
  TSdCaptionBar = class(TComponent)
  private
    FForm: TForm;
    FHook: TComponent;
    FButtons: TList;             // TSdCaptionButton, by Order
    FCaptionActive: Boolean;     // the form's title bar looks active (WM_NCACTIVATE)
    FTitle: string;              // the caption whose width FTitleWidth is (FTitleDpi: at that DPI)
    FTitleDpi: Integer;
    FTitleWidth: Integer;        // -1: to measure
    procedure Add(B: TSdCaptionButton);
    procedure Remove(B: TSdCaptionButton);
    procedure HideAll;
    procedure MetricsChanged;
    procedure SetCaptionActive(Value: Boolean);
    function TitleEnd(FrameLeft, CaptionHeight, Dpi: Integer): Integer;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    { AForm's bar, made with its first button }
    class function ForForm(AForm: TForm): TSdCaptionBar;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { every button to the form's title bar as it is now; hidden where it has no place there }
    procedure Place;
    property Form: TForm read FForm;
    property CaptionActive: Boolean read FCaptionActive;
  end;

implementation

uses
  DwmApi, ShellScaling, SdEncoding, SdDWrite, SdGdip, SdResImage;

const
  { the caption buttons' grounds, measured on Windows 11 against the title bar's: white over a dark
    title bar (#003E7F: #0F4987 under the pointer, #0B4685 pressed - lighter), black over a light one
    (#D8D8D8: #D0D0D0 under the pointer; pressed in the same ratio); alpha of 255 }
  HoverAlphaWhite = 15;
  PressAlphaWhite = 11;
  HoverAlphaBlack = 8;
  PressAlphaBlack = 6;
  { the hover's ground fades in and out (measured: about 130 and 200 ms); a press shows at once }
  FadeInMs = 130;
  FadeOutMs = 200;
  FadeTimer = 1;
  FadeStepMs = 15;

type
  { the form's messages that move, show, hide or restyle its title bar }
  TCaptionBarHook = class(TUIWindowHook)
  private
    FBar: TSdCaptionBar;
  protected
    procedure Hook(var Message: TMessage); override;
  end;

  { an action's caption, Enabled and Visible on a caption button: Visible as its Shown - the button is
    a pop-up the VCL never shows -, no hint }
  TCaptionButtonActionLink = class(TControlActionLink)
  protected
    procedure SetCaption(const Value: string); override;
    procedure SetVisible(Value: Boolean); override;
    procedure SetHint(const Value: string); override;
  end;

procedure TCaptionBarHook.Hook(var Message: TMessage);
begin
  FOldProc(Message);
  case Message.Msg of
    WM_WINDOWPOSCHANGED, WM_DPICHANGED, WM_SETTEXT:
      FBar.Place;
    WM_SHOWWINDOW:
      if Message.WParam = 0 then FBar.HideAll;
    WM_NCACTIVATE:
      FBar.SetCaptionActive(Message.WParam <> 0);
    WM_SETTINGCHANGE, WM_THEMECHANGED, WM_SYSCOLORCHANGE, WM_DWMCOMPOSITIONCHANGED,
    WM_DWMCOLORIZATIONCOLORCHANGED:
      FBar.MetricsChanged;
  end;
end;

procedure TCaptionButtonActionLink.SetCaption(const Value: string);
begin
  if IsCaptionLinked then TSdCaptionButton(FClient).Text := StripHotkey(Value);
end;

procedure TCaptionButtonActionLink.SetVisible(Value: Boolean);
begin
  if IsVisibleLinked then TSdCaptionButton(FClient).Shown := Value;
end;

procedure TCaptionButtonActionLink.SetHint(const Value: string);
begin
end;

{ the arrow's width for a font TextHeight px high: an odd number, a quarter of the height each side }
function ArrowWidth(TextHeight: Integer): Integer;
begin
  Result := ((TextHeight + 1) div 4) * 2 + 1;
end;

{ TSdCaptionButton }

constructor TSdCaptionButton.CreateFor(AForm: TForm; AOrder: Integer = 0);
begin
  inherited Create(AForm);
  { shown and hidden through its window only (PlaceAt): the VCL has no parent to show it in }
  Visible := False;
  FShown := True;
  FOrder := AOrder;
  FBar := TSdCaptionBar.ForForm(AForm);
  FBar.FreeNotification(Self);
  FBar.Add(Self);
  UIOnPressCancel(Self, PressCancel);
end;

destructor TSdCaptionButton.Destroy;
begin
  if FBar <> nil then
  begin
    FBar.RemoveFreeNotification(Self);
    FBar.Remove(Self);
  end;
  inherited Destroy;
end;

procedure TSdCaptionButton.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation = opRemove then
    if AComponent = FBar then FBar := nil
    else if AComponent = FMenu then FMenu := nil;
end;

function TSdCaptionButton.GetActionLinkClass: TControlActionLinkClass;
begin
  Result := TCaptionButtonActionLink;
end;

procedure TSdCaptionButton.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  with Params do
  begin
    { a pop-up the form owns: above it, minimized and restored with it, never in the task bar }
    Style := (Style and not WS_CHILD) or WS_POPUP or WS_CLIPSIBLINGS;
    ExStyle := WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE or WS_EX_LAYERED;
    WndParent := TForm(Owner).Handle;
  end;
end;

procedure TSdCaptionButton.CreateWnd;
begin
  inherited CreateWnd;
  { square, as the IDE's other boxes: Windows 11 may round a pop-up's corners }
  SetWindowCornerPreference(Handle, DWMWCP_DONOTROUND);
end;

procedure TSdCaptionButton.WMMouseActivate(var Message: TWMMouseActivate);
begin
  Message.Result := MA_NOACTIVATE;
end;

procedure TSdCaptionButton.WMMouseMove(var Message: TWMMouseMove);
var
  Inside: Boolean;
begin
  inherited;
  if FPressing then
  begin
    { a press shows while the pointer is on the button; off it the button is as at rest }
    Inside := PtInRect(Rect(0, 0, FBounds.Right - FBounds.Left, FBounds.Bottom - FBounds.Top),
      Point(Message.XPos, Message.YPos));
    if Inside <> FPressInside then
    begin
      FPressInside := Inside;
      Render;
    end;
    Exit;
  end;
  if FHot or not Enabled then Exit;
  UITrackMouseLeave(Handle);
  SetHot(True);
end;

procedure TSdCaptionButton.WMMouseLeave(var Message: TMessage);
begin
  SetHot(False);
end;

procedure TSdCaptionButton.WMLButtonDown(var Message: TWMLButtonDown);
var
  Stale: Boolean;
begin
  { the press that closed the menu - on the button - reaches it after the menu: it does not open
    the menu again }
  if FClosedAt <> 0 then
  begin
    Stale := Cardinal(GetMessageTime) <= FClosedAt;
    FClosedAt := 0;
    if Stale then Exit;
  end;
  { nothing while a modal window has the form's input }
  if not Enabled or (FBar = nil) or not IsWindowEnabled(FBar.Form.Handle) then Exit;
  FPressing := True;
  FPressInside := True;
  MouseCapture := True;
  Render;
end;

{ a click: the button let go on it; let go elsewhere, the press ends with nothing }
procedure TSdCaptionButton.WMLButtonUp(var Message: TWMLButtonUp);
var
  Inside: Boolean;
begin
  if not FPressing then Exit;
  Inside := FPressInside;
  FPressing := False;
  MouseCapture := False;
  if Inside then
  begin
    Render;
    Click;
  end
  else
  begin
    FHot := False;
    SetLevel(0);
    Render;
  end;
end;

procedure TSdCaptionButton.Click;
begin
  if FMenu <> nil then
    DropDown
  else
    inherited Click;
end;

{ the press ends without a click: the mouse was taken away }
procedure TSdCaptionButton.PressCancel(Sender: TObject);
begin
  if not FPressing then Exit;
  FPressing := False;
  FHot := False;
  SetLevel(0);
  Render;
end;

procedure TSdCaptionButton.WMTimer(var Message: TWMTimer);
var
  T: Cardinal;
begin
  if Message.TimerID <> FadeTimer then
  begin
    inherited;
    Exit;
  end;
  T := GetTickCount - FFadeStart;
  if T >= FFadeTime then
  begin
    FLevel := FFadeTo;
    KillTimer(Handle, FadeTimer);
  end
  else
    FLevel := FFadeFrom + (FFadeTo - FFadeFrom) * Integer(T) div Integer(FFadeTime);
  Render;
end;

procedure TSdCaptionButton.CMTextChanged(var Message: TMessage);
begin
  inherited;
  Relayout;
end;

procedure TSdCaptionButton.CMEnabledChanged(var Message: TMessage);
begin
  inherited;
  if not Enabled then
  begin
    FHot := False;
    SetLevel(0);
  end;
  Render;
end;

{ the bar lays its buttons out again: this one's width may have changed }
procedure TSdCaptionButton.Relayout;
begin
  if FBar <> nil then FBar.Place;
end;

procedure TSdCaptionButton.SetEmptyText(const Value: string);
begin
  if Value = FEmptyText then Exit;
  FEmptyText := Value;
  if Text = '' then Relayout;
end;

procedure TSdCaptionButton.SetShown(Value: Boolean);
begin
  if Value = FShown then Exit;
  FShown := Value;
  Relayout;
end;

procedure TSdCaptionButton.SetDropArrow(Value: Boolean);
begin
  if Value = FDropArrow then Exit;
  FDropArrow := Value;
  Relayout;
end;

procedure TSdCaptionButton.SetGlyph(Value: WideChar);
begin
  if Value = FGlyph then Exit;
  FGlyph := Value;
  Relayout;
end;

procedure TSdCaptionButton.SetMinWidth(Value: Integer);
begin
  if Value = FMinWidth then Exit;
  FMinWidth := Value;
  Relayout;
end;

procedure TSdCaptionButton.SetMaxWidth(Value: Integer);
begin
  if Value = FMaxWidth then Exit;
  FMaxWidth := Value;
  Relayout;
end;

{ the hover's ground fades to its full strength or away }
procedure TSdCaptionButton.SetHot(Value: Boolean);
begin
  if Value = FHot then Exit;
  FHot := Value;
  FFadeFrom := FLevel;
  if Value then
  begin
    FFadeTo := 255;
    FFadeTime := FadeInMs;
  end
  else
  begin
    FFadeTo := 0;
    FFadeTime := FadeOutMs;
  end;
  FFadeStart := GetTickCount;
  if HandleAllocated then
    SetTimer(Handle, FadeTimer, FadeStepMs, nil)
  else
    FLevel := FFadeTo;
end;

{ the hover's ground at once, a fade stopped }
procedure TSdCaptionButton.SetLevel(Value: Integer);
begin
  if HandleAllocated then KillTimer(Handle, FadeTimer);
  FLevel := Value;
  FFadeTo := Value;
end;

function TSdCaptionButton.ShownText: string;
begin
  Result := Text;
  if Result = '' then Result := FEmptyText;
end;

function TSdCaptionButton.Padding: Integer;
begin
  Result := UIFontHeight(Font) div 2;
end;

{ the UI font at the window's DPI (the UI font is the system DPI's) }
procedure TSdCaptionButton.FitFont(Dpi: Integer);
begin
  if Dpi = FDpi then Exit;
  FDpi := Dpi;
  Font.Name := UIFont.Name;
  Font.Charset := UIFont.Charset;
  Font.Height := MulDiv(UIFont.Height, Dpi, Screen.PixelsPerInch);
end;

function TSdCaptionButton.ShowsGlyph: Boolean;
begin
  Result := (FGlyph <> #0) and (UIIconFontFace <> '');
end;

{ the icon font at the caption buttons' glyph size: 10 px at 96 DPI against the UI font's 12 }
function TSdCaptionButton.MakeGlyphFont: HFONT;
begin
  Result := CreateFont(-MulDiv(Abs(Font.Height), 5, 6), 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET,
    OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, ANTIALIASED_QUALITY, DEFAULT_PITCH, PChar(UIIconFontFace));
end;

function TSdCaptionButton.ContentWidth: Integer;
var
  DC: HDC;
  Old: HGDIOBJ;
  F: HFONT;
  Pad: Integer;
  Size: TSize;
begin
  Pad := Padding;
  DC := GetDC(0);
  try
    if ShowsGlyph then
    begin
      { at least two text heights wide: the caption buttons are wider than high }
      F := MakeGlyphFont;
      Old := SelectObject(DC, F);
      GetTextExtentPoint32W(DC, @FGlyph, 1, Size);
      SelectObject(DC, Old);
      DeleteObject(F);
      Result := Size.cx + 2 * Pad;
      if Result < 2 * UIFontHeight(Font) then Result := 2 * UIFontHeight(Font);
      Exit;
    end;
    Old := SelectObject(DC, Font.Handle);
    Result := UITextWidth(DC, ShownText);
    SelectObject(DC, Old);
  finally
    ReleaseDC(0, DC);
  end;
  if FDropArrow then
  begin
    if Result > 0 then Inc(Result, Pad div 2);
    Inc(Result, ArrowWidth(UIFontHeight(Font)));
  end;
  Inc(Result, 2 * Pad);
end;

procedure TSdCaptionButton.HideButton;
begin
  if HandleAllocated and IsWindowVisible(Handle) then ShowWindow(Handle, SW_HIDE);
end;

procedure TSdCaptionButton.PlaceAt(const R: TRect);
begin
  FBounds := R;
  HandleNeeded;
  Render;                        { places and sizes the window too }
  if not IsWindowVisible(Handle) then
    SetWindowPos(Handle, 0, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE or SWP_NOZORDER or
      SWP_NOOWNERZORDER or SWP_SHOWWINDOW);
end;

procedure TSdCaptionButton.DropDown;
var
  Wnd: HWND;
begin
  { nothing while a modal window has the form's input }
  if (FMenu = nil) or not HandleAllocated or (FBar = nil) then Exit;
  Wnd := FBar.Form.Handle;
  if not IsWindowEnabled(Wnd) then Exit;
  { a press on the title bar activates the form: so does one on the button, which never takes the
    activation itself - the menu needs the form in the foreground to close when another window is
    clicked }
  if GetForegroundWindow <> Wnd then SetForegroundWindow(Wnd);
  FDown := True;
  Render;
  try
    FMenu.PopupComponent := Self;
    FMenu.Popup(FBounds.Left, FBounds.Bottom);
  finally
    FDown := False;
    FHot := False;               // the menu took the mouse: the next move over the button shows it again
    SetLevel(0);
    FClosedAt := GetTickCount;
    Render;
  end;
end;

procedure TSdCaptionButton.DrawContent(DC: HDC; Bits: PCardinal; W, H: Integer; Ink, Back: TColor);
var
  Pad, K, X, Y: Integer;
  Pen: HPEN;
  OldPen: HGDIOBJ;
  P: array[0..2] of TPoint;
  T: TRect;
  S: WideString;
  F: HFONT;
  OldFont: HGDIOBJ;
begin
  if ShowsGlyph then
  begin
    { smoothed in grey, not ClearType: Render reads the ink's share back from one channel }
    T := Rect(0, 0, W, H);
    F := MakeGlyphFont;
    OldFont := SelectObject(DC, F);
    SetBkMode(DC, TRANSPARENT);
    SetTextColor(DC, ColorToRGB(Ink));
    DrawTextW(DC, @FGlyph, 1, T, DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);
    SelectObject(DC, OldFont);
    DeleteObject(F);
    GdiFlush;
    Exit;
  end;
  Pad := Padding;
  T := Rect(Pad, 0, W - Pad, H);
  if FDropArrow then
  begin
    { the arrow: a chevron of 1 px lines, as the caption buttons' glyphs are drawn, ArrowWidth wide }
    K := ArrowWidth(UIFontHeight(Font)) div 2;
    X := W - Pad - K - 1;
    Y := H div 2;
    P[0] := Point(X - K, Y - K div 2);
    P[1] := Point(X, Y + K - K div 2);
    P[2] := Point(X + K + 1, Y - K div 2 - 1);
    Pen := CreatePen(PS_SOLID, 1, ColorToRGB(Ink));
    OldPen := SelectObject(DC, Pen);
    Polyline(DC, P, 3);
    SelectObject(DC, OldPen);
    DeleteObject(Pen);
    T.Right := X - K - Pad div 2;
    GdiFlush;
  end;
  if (ShownText = '') or (T.Right <= T.Left) then Exit;
  S := ToWide(ShownText, CP_ACP);
  if not DWriteText(DC, T, S, Font, Ink, Back) and not GdipDrawText(Bits, W, H, DC, S, Ink, T) then
    UIText(DC, ShownText, T, DT_LEFT or DT_SINGLELINE or DT_VCENTER or DT_END_ELLIPSIS or DT_NOPREFIX, Ink);
end;

{ the button as the layered window's picture: what DrawContent draws, in the title bar's text colour
  (paler while it shows EmptyText or is disabled), on the title bar itself - under a veil, white on a
  dark title bar and black on a light one, while the pointer is over the button (faded by FLevel) or it
  is pressed or its menu open. DrawContent draws in that colour on the title bar's; each pixel's share
  of the colour is read back from its distance to the title bar's. Premultiplied alpha; never 0, which
  would let the clicks through to the window below }
procedure TSdCaptionButton.Render;
var
  W, H, A, M, I, HoverA, PressA: Integer;
  VR, VG, VB, IR, IG, IB, BC, D, Shift: Integer;
  Back, Fore, Ink: TColor;
  Veil, InkRGB, BackRGB: COLORREF;
  Ground: Cardinal;
  Dib: HBITMAP;
  Bits, Px: PCardinal;
  DC: HDC;
  OldBmp, OldFont: HGDIOBJ;
  LF: TLogFont;
  F: HFONT;
begin
  W := FBounds.Right - FBounds.Left;
  H := FBounds.Bottom - FBounds.Top;
  if not HandleAllocated or (W <= 0) or (H <= 0) then Exit;
  UIWindowTitleColors(Back, Fore, (FBar = nil) or FBar.CaptionActive);
  if ((Text <> '') or ShowsGlyph) and Enabled then Ink := Fore else Ink := UIBlend(Fore, Back, 60);
  if UIIsDark(Back) then
  begin
    Veil := $FFFFFF;
    HoverA := HoverAlphaWhite;
    PressA := PressAlphaWhite;
  end
  else
  begin
    Veil := 0;
    HoverA := HoverAlphaBlack;
    PressA := PressAlphaBlack;
  end;
  if FDown or (FPressing and FPressInside) then A := PressA
  else if FPressing then A := 0
  else A := HoverA * FLevel div 255;
  if A < 1 then A := 1;
  VR := Integer(Veil and $FF) * A div 255;
  VG := Integer((Veil shr 8) and $FF) * A div 255;
  VB := Integer((Veil shr 16) and $FF) * A div 255;
  InkRGB := ColorToRGB(Ink);
  IR := InkRGB and $FF;
  IG := (InkRGB shr 8) and $FF;
  IB := (InkRGB shr 16) and $FF;
  { the channel where the ink and the title bar differ most measures the share (a COLORREF's red is
    a pixel's bits 16 - 23, its blue bits 0 - 7) }
  BackRGB := ColorToRGB(Back);
  Shift := 16;
  BC := BackRGB and $FF;
  D := IR - BC;
  if Abs(IG - Integer((BackRGB shr 8) and $FF)) > Abs(D) then
  begin
    Shift := 8;
    BC := (BackRGB shr 8) and $FF;
    D := IG - BC;
  end;
  if Abs(IB - Integer((BackRGB shr 16) and $FF)) > Abs(D) then
  begin
    Shift := 0;
    BC := (BackRGB shr 16) and $FF;
    D := IB - BC;
  end;
  if D = 0 then D := 1;
  Dib := UICreateDib32(W, H, Bits);
  if Dib = 0 then Exit;
  DC := CreateCompatibleDC(0);
  OldBmp := SelectObject(DC, Dib);
  try
    { the title bar's colour, opaque: the content's smoothing is blended with what it is drawn on }
    Ground := $FF000000 or RGBOf(Back);
    Px := Bits;
    for I := 0 to W * H - 1 do
    begin
      Px^ := Ground;
      Inc(Px);
    end;
    GetObject(Font.Handle, SizeOf(LF), @LF);
    LF.lfQuality := ANTIALIASED_QUALITY;
    F := CreateFontIndirect(LF);
    OldFont := SelectObject(DC, F);
    try
      DrawContent(DC, Bits, W, H, Ink, Back);
    finally
      SelectObject(DC, OldFont);
      DeleteObject(F);
    end;
    GdiFlush;
    Px := Bits;
    for I := 0 to W * H - 1 do
    begin
      M := (Integer((Px^ shr Shift) and $FF) - BC) * 255 div D;
      if M < 0 then M := 0 else if M > 255 then M := 255;
      Px^ := Cardinal(M + A * (255 - M) div 255) shl 24 or
        Cardinal((IR * M + VR * (255 - M)) div 255) shl 16 or
        Cardinal((IG * M + VG * (255 - M)) div 255) shl 8 or
        Cardinal((IB * M + VB * (255 - M)) div 255);
      Inc(Px);
    end;
    UIUpdateLayered(Handle, DC, FBounds.Left, FBounds.Top, W, H);
  finally
    SelectObject(DC, OldBmp);
    DeleteDC(DC);
    DeleteObject(Dib);
  end;
end;

{ TSdCaptionBar }

class function TSdCaptionBar.ForForm(AForm: TForm): TSdCaptionBar;
var
  I: Integer;
begin
  for I := 0 to AForm.ComponentCount - 1 do
    if AForm.Components[I] is TSdCaptionBar then
    begin
      Result := TSdCaptionBar(AForm.Components[I]);
      Exit;
    end;
  Result := TSdCaptionBar.Create(AForm);
end;

constructor TSdCaptionBar.Create(AOwner: TComponent);
var
  H: TCaptionBarHook;
begin
  inherited Create(AOwner);
  FForm := AOwner as TForm;
  FButtons := TList.Create;
  FCaptionActive := True;
  FTitleWidth := -1;
  H := TCaptionBarHook.Create(FForm, True);
  H.FBar := Self;
  FHook := H;
  FHook.FreeNotification(Self);
end;

destructor TSdCaptionBar.Destroy;
begin
  if FHook <> nil then
  begin
    FHook.RemoveFreeNotification(Self);
    FHook.Free;
  end;
  FButtons.Free;
  inherited Destroy;
end;

procedure TSdCaptionBar.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FHook) then FHook := nil;
end;

{ after the buttons of a lower or equal Order }
procedure TSdCaptionBar.Add(B: TSdCaptionButton);
var
  I: Integer;
begin
  I := FButtons.Count;
  while (I > 0) and (TSdCaptionButton(FButtons[I - 1]).Order > B.Order) do Dec(I);
  FButtons.Insert(I, B);
  Place;
end;

procedure TSdCaptionBar.Remove(B: TSdCaptionButton);
begin
  FButtons.Remove(B);
  Place;
end;

procedure TSdCaptionBar.HideAll;
var
  I: Integer;
begin
  for I := 0 to FButtons.Count - 1 do TSdCaptionButton(FButtons[I]).HideButton;
end;

procedure TSdCaptionBar.MetricsChanged;
var
  I: Integer;
begin
  FTitleWidth := -1;
  for I := 0 to FButtons.Count - 1 do TSdCaptionButton(FButtons[I]).FDpi := 0;
  Place;
end;

procedure TSdCaptionBar.SetCaptionActive(Value: Boolean);
var
  I: Integer;
begin
  if Value = FCaptionActive then Exit;
  FCaptionActive := Value;
  { painted now, as Windows draws the caption: an activation is often followed by work on the main
    thread (a Run's start of the debugger), and a queued paint waits for its end }
  for I := 0 to FButtons.Count - 1 do TSdCaptionButton(FButtons[I]).Render;
end;

{ where the form's caption ends on the screen: the visible frame's left edge FrameLeft, the icon - a
  square as high as the caption buttons -, the caption in the title bar's font at the window's DPI }
function TSdCaptionBar.TitleEnd(FrameLeft, CaptionHeight, Dpi: Integer): Integer;
var
  LF: TLogFont;
  F: HFONT;
  DC: HDC;
  Old: HGDIOBJ;
begin
  if (FTitleWidth < 0) or (FTitle <> FForm.Caption) or (FTitleDpi <> Dpi) then
  begin
    FTitle := FForm.Caption;
    FTitleDpi := Dpi;
    FTitleWidth := 0;
    if UINonClientFont(ncCaption, LF) then
    begin
      { the metrics are the system DPI's }
      LF.lfHeight := MulDiv(LF.lfHeight, Dpi, Screen.PixelsPerInch);
      F := CreateFontIndirect(LF);
      DC := GetDC(0);
      try
        Old := SelectObject(DC, F);
        FTitleWidth := UITextWidth(DC, FTitle);
        SelectObject(DC, Old);
      finally
        ReleaseDC(0, DC);
        DeleteObject(F);
      end;
    end;
  end;
  Result := FrameLeft + CaptionHeight + FTitleWidth;
end;

type
  { MENUBARINFO as user32 checks its size (32 bytes): Windows.pas's TMenuBarInfo is packed, 29 bytes,
    and GetMenuBarInfo refuses it }
  TMenuBarInfo32 = record
    cbSize: DWORD;
    rcBar: TRect;
    hMenu: HMENU;
    hwndMenu: HWND;
    Flags: DWORD;
  end;

{ where Wnd's title bar ends on the screen: the top of its menu bar, else of its client area;
  Default when neither is known }
function CaptionBottom(Wnd: HWND; Default: Integer): Integer;
var
  MBI: TMenuBarInfo32;
  P: TPoint;
begin
  FillChar(MBI, SizeOf(MBI), 0);
  MBI.cbSize := SizeOf(MBI);
  if GetMenu(Wnd) <> 0 then
  begin
    if GetMenuBarInfo(Wnd, Longint(OBJID_MENU), 0, PMenuBarInfo(@MBI)^) and not IsRectEmpty(MBI.rcBar) then
    begin
      Result := MBI.rcBar.Top;
      Exit;
    end;
  end
  else
  begin
    P := Point(0, 0);
    if Windows.ClientToScreen(Wnd, P) then
    begin
      Result := P.Y;
      Exit;
    end;
  end;
  Result := Default;
end;

procedure TSdCaptionBar.Place;
var
  Wnd: HWND;
  WR, B, VR: TRect;
  Dpi, TH, CapTop, CapH, X, Y, W, H, I, TitleX, LW, PW, FrameLeft: Integer;
  Border: UINT;
  Btn: TSdCaptionButton;
  Fits: Boolean;
  PT, PB: TPoint;

  { a length of DWM's - the screen's pixels, unscaled - in the window's coordinates: a window that is
    not aware of the DPI has 96-DPI ones on a monitor of another scale, as Windows scales it }
  function L(V: Integer): Integer;
  begin
    Result := MulDiv(V, LW, PW);
  end;

begin
  if (csDestroying in FForm.ComponentState) or not FForm.HandleAllocated then Exit;
  Wnd := FForm.Handle;
  if not IsWindowVisible(Wnd) or IsIconic(Wnd) or IsIconic(Application.Handle) or not GetWindowRect(Wnd, WR) or
    (DwmGetWindowAttribute(Wnd, DWMWA_CAPTION_BUTTON_BOUNDS, @B, SizeOf(B)) <> S_OK) or IsRectEmpty(B) then
  begin
    HideAll;
    Exit;
  end;
  Dpi := GetWindowDpi(Wnd);
  { the window's own coordinates against the screen's pixels: its top left and its last pixel as
    the screen has them (the same in a window aware of the DPI) }
  LW := WR.Right - WR.Left;
  PW := LW;
  PT := WR.TopLeft;
  PB := Point(WR.Right - 1, WR.Bottom - 1);
  if LogicalToPhysicalPointForPerMonitorDPI(Wnd, PT) and LogicalToPhysicalPointForPerMonitorDPI(Wnd, PB) and
    (PB.X >= PT.X) then
    PW := PB.X - PT.X + 1
  else
    PT := WR.TopLeft;
  if (PW <= 0) or (LW <= 0) then
  begin
    LW := 1;
    PW := 1;
  end;
  { the caption buttons' bounds of such a window, measured at 125 %: their height and width the
    screen's pixels, but their place from the window's right edge as if it were as wide on the screen
    as in its own coordinates - short by the difference (the same at 100 % and in a window aware of
    the DPI) }
  B := Rect(L(B.Left + PW - LW), L(B.Top), L(B.Right + PW - LW), L(B.Bottom));
  { the caption buttons' band on the screen, B being in the window's coordinates (its top left is
    the window rectangle's). A maximized window's rectangle reaches past its monitor by its frame,
    and the band counts that part, above the screen: only what is seen of it counts - the visible
    frame, the work area }
  CapTop := WR.Top + B.Top;
  FrameLeft := WR.Left;
  if GetWindowExtendedFrameBounds(Wnd, VR) then
  begin
    FrameLeft := WR.Left + L(VR.Left - PT.X);
    if WR.Top + L(VR.Top - PT.Y) > CapTop then CapTop := WR.Top + L(VR.Top - PT.Y);
  end;
  Y := CapTop;
  if IsZoomed(Wnd) then
  begin
    VR := UIWorkArea(Wnd);
    if VR.Top > CapTop then CapTop := VR.Top;
    Y := CapTop;
  end
  else
  begin
    { the frame's top border stays visible over the buttons, as over the caption buttons }
    if DwmGetWindowAttribute(Wnd, DWMWA_VISIBLE_FRAME_BORDER_THICKNESS, @Border, SizeOf(Border)) <> S_OK then
      Border := 1;
    Inc(Y, L(Integer(Border)));
  end;
  { the title bar's height, down to the menu bar's top (the caption buttons' band is a pixel short of
    it: 30 of the 31 px at 96 DPI); the buttons reach down to the caption buttons' bottom }
  CapH := CaptionBottom(Wnd, WR.Top + B.Bottom) - CapTop;
  H := WR.Top + B.Bottom - Y;
  { from the caption buttons leftwards, each its padding from its neighbour; one that would run
    under the caption goes, and those after it }
  X := WR.Left + B.Left;
  TitleX := -1;
  Fits := True;
  for I := 0 to FButtons.Count - 1 do
  begin
    Btn := TSdCaptionButton(FButtons[I]);
    if not Btn.Shown then
    begin
      Btn.HideButton;
      Continue;
    end;
    Btn.FitFont(Dpi);
    TH := UIFontHeight(Btn.Font);
    W := Btn.ContentWidth;
    if (Btn.MinWidth > 0) and (W < TH * Btn.MinWidth) then W := TH * Btn.MinWidth;
    if (Btn.MaxWidth > 0) and (W > TH * Btn.MaxWidth) then W := TH * Btn.MaxWidth;
    X := X - Btn.Padding - W;
    if Fits then
    begin
      if TitleX < 0 then TitleX := TitleEnd(FrameLeft, CapH, Dpi);
      Fits := (H >= TH) and (X >= TitleX + TH);
    end;
    if Fits then Btn.PlaceAt(Rect(X, Y, X + W, Y + H)) else Btn.HideButton;
  end;
end;

end.
