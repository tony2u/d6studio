{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdCaptionBox;

{ A drop-down box on a form's title bar, left of its caption buttons (minimize, maximize, close).

  The form keeps Windows' own title bar, which DWM draws and no program can paint into, so the box
  is a window of its own: a borderless pop-up that the form owns - above the form, with it in the
  z-order - and that is never activated. It follows the form: its place and size (the caption
  buttons' bounds as DWM reports them, DWMWA_CAPTION_BUTTON_BOUNDS), its DPI, the system's colours
  and metrics, the caption's active or inactive look. It is hidden while the form is hidden or
  minimized, while a modal window disables the form's input it stays but does nothing, and it goes
  away while the title bar has no room for it beside the form's caption.

  Text is what the box shows (EmptyText, paler, when it is ''), in the title bar's colours; a press
  drops Menu under it, as a combo box drops its list. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, Menus, SdUI;

type
  TSdCaptionBox = class(TSdControl)
  private
    FForm: TForm;
    FHook: TComponent;
    FMenu: TPopupMenu;
    FEmptyText: string;
    FShown: Boolean;             // False: kept hidden (an option of the user's)
    FHot: Boolean;
    FDown: Boolean;              // the menu is open
    FCaptionActive: Boolean;     // the form's title bar looks active (WM_NCACTIVATE)
    FClosedAt: Cardinal;         // when the menu closed last (0: no press seen since)
    FDpi: Integer;               // the DPI Font is made for (0: not yet)
    FTitle: string;              // the caption whose width FTitleWidth is (FTitleDpi: at that DPI)
    FTitleDpi: Integer;
    FTitleWidth: Integer;        // -1: to measure
    procedure CMTextChanged(var Message: TMessage); message CM_TEXTCHANGED;
    procedure WMMouseActivate(var Message: TWMMouseActivate); message WM_MOUSEACTIVATE;
    procedure WMMouseMove(var Message: TWMMouseMove); message WM_MOUSEMOVE;
    procedure WMMouseLeave(var Message: TMessage); message WM_MOUSELEAVE;
    procedure WMLButtonDown(var Message: TWMLButtonDown); message WM_LBUTTONDOWN;
    procedure SetEmptyText(const Value: string);
    procedure SetShown(Value: Boolean);
    procedure SetHot(Value: Boolean);
    procedure SetCaptionActive(Value: Boolean);
    function ShownText: string;
    function Padding: Integer;
    function TitleEnd(Wnd: HWND; CaptionHeight, Dpi: Integer): Integer;
    procedure HideBox;
    procedure MetricsChanged;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure CreateWnd; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure PaintBuffer(C: TCanvas); override;
  public
    { the box of AForm's title bar, owned by it; made and shown with the form's next move or show }
    constructor CreateFor(AForm: TForm);
    destructor Destroy; override;
    { to the form's title bar as it is now; hidden when it has no place there }
    procedure Place;
    { Menu under the box, the box pressed while it is open }
    procedure DropDown;
    property Menu: TPopupMenu read FMenu write FMenu;
    property EmptyText: string read FEmptyText write SetEmptyText;
    { False: the box stays hidden whatever the form does; True (the default): it follows the form }
    property Shown: Boolean read FShown write SetShown;
    property Text;
  end;

implementation

uses
  DwmApi, ShellScaling;

type
  { the form's messages that move, show, hide or restyle its title bar }
  TCaptionBoxHook = class(TUIWindowHook)
  private
    FBox: TSdCaptionBox;
  protected
    procedure Hook(var Message: TMessage); override;
  end;

procedure TCaptionBoxHook.Hook(var Message: TMessage);
begin
  FOldProc(Message);
  case Message.Msg of
    WM_WINDOWPOSCHANGED, WM_DPICHANGED, WM_SETTEXT:
      FBox.Place;
    WM_SHOWWINDOW:
      if Message.WParam = 0 then FBox.HideBox;
    WM_NCACTIVATE:
      FBox.SetCaptionActive(Message.WParam <> 0);
    WM_SETTINGCHANGE, WM_THEMECHANGED, WM_SYSCOLORCHANGE, WM_DWMCOMPOSITIONCHANGED,
    WM_DWMCOLORIZATIONCOLORCHANGED:
      FBox.MetricsChanged;
  end;
end;

{ TSdCaptionBox }

constructor TSdCaptionBox.CreateFor(AForm: TForm);
var
  H: TCaptionBoxHook;
begin
  inherited Create(AForm);
  FForm := AForm;
  { shown and hidden through its window only (Place): the VCL has no parent to show it in }
  Visible := False;
  Buffered := True;
  RedrawWhole := True;           // its text and arrow follow its width
  ShowHint := True;
  FCaptionActive := True;
  FShown := True;
  FTitleWidth := -1;
  H := TCaptionBoxHook.Create(AForm, True);
  H.FBox := Self;
  FHook := H;
  FHook.FreeNotification(Self);
end;

destructor TSdCaptionBox.Destroy;
begin
  if FHook <> nil then
  begin
    FHook.RemoveFreeNotification(Self);
    FHook.Free;
  end;
  inherited Destroy;
end;

procedure TSdCaptionBox.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation = opRemove then
    if AComponent = FHook then FHook := nil
    else if AComponent = FMenu then FMenu := nil;
end;

procedure TSdCaptionBox.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  with Params do
  begin
    { a pop-up the form owns: above it, minimized and restored with it, never in the task bar }
    Style := (Style and not WS_CHILD) or WS_POPUP or WS_CLIPSIBLINGS;
    ExStyle := WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE;
    WndParent := FForm.Handle;
  end;
end;

procedure TSdCaptionBox.CreateWnd;
begin
  inherited CreateWnd;
  { square, as the IDE's other boxes: Windows 11 may round a pop-up's corners }
  SetWindowCornerPreference(Handle, DWMWCP_DONOTROUND);
end;

procedure TSdCaptionBox.WMMouseActivate(var Message: TWMMouseActivate);
begin
  Message.Result := MA_NOACTIVATE;
end;

procedure TSdCaptionBox.WMMouseMove(var Message: TWMMouseMove);
var
  T: TTrackMouseEvent;
begin
  inherited;
  if FHot then Exit;
  T.cbSize := SizeOf(T);
  T.dwFlags := TME_LEAVE;
  T.hwndTrack := Handle;
  T.dwHoverTime := 0;
  TrackMouseEvent(T);
  SetHot(True);
end;

procedure TSdCaptionBox.WMMouseLeave(var Message: TMessage);
begin
  SetHot(False);
end;

procedure TSdCaptionBox.WMLButtonDown(var Message: TWMLButtonDown);
var
  Stale: Boolean;
begin
  { the press that closed the menu - on the box - reaches it after the menu: it does not open
    the menu again }
  if FClosedAt <> 0 then
  begin
    Stale := Cardinal(GetMessageTime) <= FClosedAt;
    FClosedAt := 0;
    if Stale then Exit;
  end;
  DropDown;
end;

procedure TSdCaptionBox.CMTextChanged(var Message: TMessage);
begin
  inherited;
  Place;
  Invalidate;
end;

procedure TSdCaptionBox.SetEmptyText(const Value: string);
begin
  if Value = FEmptyText then Exit;
  FEmptyText := Value;
  if Text = '' then Perform(CM_TEXTCHANGED, 0, 0);
end;

procedure TSdCaptionBox.SetShown(Value: Boolean);
begin
  if Value = FShown then Exit;
  FShown := Value;
  Place;
end;

procedure TSdCaptionBox.SetHot(Value: Boolean);
begin
  if Value = FHot then Exit;
  FHot := Value;
  if HandleAllocated then Invalidate;
end;

procedure TSdCaptionBox.SetCaptionActive(Value: Boolean);
begin
  if Value = FCaptionActive then Exit;
  FCaptionActive := Value;
  if HandleAllocated then Invalidate;
end;

function TSdCaptionBox.ShownText: string;
begin
  Result := Text;
  if Result = '' then Result := FEmptyText;
end;

{ the space around the text and the arrow: half the text's height }
function TSdCaptionBox.Padding: Integer;
begin
  Result := UIFontHeight(Font) div 2;
end;

procedure TSdCaptionBox.HideBox;
begin
  if HandleAllocated and IsWindowVisible(Handle) then ShowWindow(Handle, SW_HIDE);
end;

procedure TSdCaptionBox.MetricsChanged;
begin
  FTitleWidth := -1;
  FDpi := 0;
  Place;
  if HandleAllocated then Invalidate;
end;

{ where the form's caption ends on the screen: the visible frame's left edge, the icon - a square
  as high as the caption buttons -, the caption in the title bar's font at the window's DPI }
function TSdCaptionBox.TitleEnd(Wnd: HWND; CaptionHeight, Dpi: Integer): Integer;
var
  VR: TRect;
  LF: TLogFont;
  F: HFONT;
  DC: HDC;
  Old: HGDIOBJ;
begin
  if not GetWindowExtendedFrameBounds(Wnd, VR) then GetWindowRect(Wnd, VR);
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
  Result := VR.Left + CaptionHeight + FTitleWidth;
end;

{ the arrow's width for a font TextHeight px high: an odd number, a quarter of the height each side }
function ArrowWidth(TextHeight: Integer): Integer;
begin
  Result := ((TextHeight + 1) div 4) * 2 + 1;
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

procedure TSdCaptionBox.Place;
var
  Wnd: HWND;
  WR, B, VR: TRect;
  Dpi, TH, Pad, CapTop, CapH, X, Y, W, H: Integer;
  DC: HDC;
  Old: HGDIOBJ;
begin
  if (FForm = nil) or (csDestroying in FForm.ComponentState) or not FForm.HandleAllocated then Exit;
  Wnd := FForm.Handle;
  if not FShown or not IsWindowVisible(Wnd) or IsIconic(Wnd) or IsIconic(Application.Handle) or
    not GetWindowRect(Wnd, WR) or
    (DwmGetWindowAttribute(Wnd, DWMWA_CAPTION_BUTTON_BOUNDS, @B, SizeOf(B)) <> S_OK) or IsRectEmpty(B) then
  begin
    HideBox;
    Exit;
  end;
  { the UI font at the window's DPI (the UI font is the system DPI's) }
  Dpi := GetWindowDpi(Wnd);
  if Dpi <> FDpi then
  begin
    FDpi := Dpi;
    Font.Name := UIFont.Name;
    Font.Charset := UIFont.Charset;
    Font.Height := MulDiv(UIFont.Height, Dpi, Screen.PixelsPerInch);
    if HandleAllocated then Invalidate;
  end;
  TH := UIFontHeight(Font);
  Pad := Padding;
  { the caption buttons' band on the screen, B being in the window's coordinates (its top left is
    the window rectangle's). A maximized window's rectangle reaches past its monitor by its frame,
    and the band counts that part, above the screen: only what is seen of it counts - the visible
    frame, the work area }
  CapTop := WR.Top + B.Top;
  if GetWindowExtendedFrameBounds(Wnd, VR) and (VR.Top > CapTop) then CapTop := VR.Top;
  if IsZoomed(Wnd) then
  begin
    VR := UIWorkArea(Wnd);
    if VR.Top > CapTop then CapTop := VR.Top;
  end;
  { ... down to where the title bar ends: the buttons' band is a pixel short of it (30 of the 31 px
    at 96 DPI), and the box stood that much above the middle }
  CapH := CaptionBottom(Wnd, WR.Top + B.Bottom) - CapTop;
  H := TH + 8;
  if H > CapH - 4 then H := CapH - 4;
  DC := GetDC(0);
  try
    Old := SelectObject(DC, Font.Handle);
    W := UITextWidth(DC, ShownText);
    SelectObject(DC, Old);
  finally
    ReleaseDC(0, DC);
  end;
  W := Pad + W + Pad div 2 + ArrowWidth(TH) + Pad;
  if W < TH * 7 then W := TH * 7;
  if W > TH * 16 then W := TH * 16;
  X := WR.Left + B.Left - Pad - W;
  Y := CapTop + (CapH - H) div 2;
  if (H < TH) or (X < TitleEnd(Wnd, CapH, Dpi) + TH) then
  begin
    HideBox;
    Exit;
  end;
  HandleNeeded;
  SetWindowPos(Handle, 0, X, Y, W, H, SWP_NOACTIVATE or SWP_NOZORDER or SWP_NOOWNERZORDER or SWP_SHOWWINDOW);
end;

procedure TSdCaptionBox.DropDown;
var
  R: TRect;
begin
  { nothing while a modal window has the form's input }
  if (FMenu = nil) or not HandleAllocated or not IsWindowEnabled(FForm.Handle) then Exit;
  Application.CancelHint;
  { a press on the title bar activates the form: so does one on the box, which never takes the
    activation itself - the menu needs the form in the foreground to close when another window is
    clicked }
  if GetForegroundWindow <> FForm.Handle then SetForegroundWindow(FForm.Handle);
  GetWindowRect(Handle, R);
  FDown := True;
  Repaint;
  try
    FMenu.PopupComponent := Self;
    FMenu.Popup(R.Left, R.Bottom);
  finally
    FDown := False;
    FHot := False;               // the menu took the mouse: the next move over the box shows it again
    FClosedAt := GetTickCount;
    Invalidate;
  end;
end;

{ the box in the colours Windows draws the title bar in, active or inactive (UIWindowTitleColors):
  its ground and its text. A 1 px frame, the ground under
  the pointer and while the menu is open, and the arrow are mixed from the two, so that the box reads
  on any of them; the text paler when there is no desktop }
procedure TSdCaptionBox.PaintBuffer(C: TCanvas);
var
  DC: HDC;
  R, T: TRect;
  Pad, K, X, Y: Integer;
  Back, Fore, Ink: TColor;
  Pen: HPEN;
  OldPen: HGDIOBJ;
  P: array[0..2] of TPoint;
begin
  UIWindowTitleColors(Back, Fore, FCaptionActive);
  C.Font := Font;
  DC := C.Handle;
  R := ClientRect;
  if FDown then UIFill(DC, R, UIBlend(Fore, Back, 22))
  else if FHot then UIFill(DC, R, UIBlend(Fore, Back, 12))
  else UIFill(DC, R, Back);
  UIFrame(DC, R, UIBlend(Fore, Back, 40));
  Pad := Padding;
  { the arrow: a chevron of 1 px lines, as the caption buttons' glyphs are drawn, ArrowWidth wide }
  K := ArrowWidth(UIFontHeight(Font)) div 2;
  X := R.Right - Pad - K - 1;
  Y := R.Top + (R.Bottom - R.Top) div 2;
  P[0] := Point(X - K, Y - K div 2);
  P[1] := Point(X, Y + K - K div 2);
  P[2] := Point(X + K + 1, Y - K div 2 - 1);
  Pen := CreatePen(PS_SOLID, 1, ColorToRGB(Fore));
  OldPen := SelectObject(DC, Pen);
  Polyline(DC, P, 3);
  SelectObject(DC, OldPen);
  DeleteObject(Pen);
  T := Rect(R.Left + Pad, R.Top, X - K - Pad div 2, R.Bottom);
  if Text <> '' then Ink := Fore else Ink := UIBlend(Fore, Back, 60);
  UIText(DC, ShownText, T, DT_LEFT or DT_SINGLELINE or DT_VCENTER or DT_END_ELLIPSIS or DT_NOPREFIX, Ink);
end;

end.
