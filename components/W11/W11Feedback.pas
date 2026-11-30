{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Feedback;

{ Feedback while a program works or has nothing to show: TW11BusyOverlay and
  TW11EmptyState.

  Class tree, and what to override:

    TW11BusyOverlay        (a TComponent) covers Target - a control, or the
    |                      form's client area when Target is nil - while Show
    |                      is in effect: the covered part dimmed, a card with a
    |                      progress ring, Message and an optional Cancel button
    |                      in its middle; the mouse and the keyboard stay off
    |                      what it covers. CreateLayer for a layer of one's
    |                      own, DoCancel.
    +- TW11BusyLayer       the window that covers: a child of Target (or of the
                           form), anchored to it, that paints a picture of what
                           it covers taken when it shows and at every resize
                           (TakeSnapshot), the theme's smoke over it, and the
                           card; the ring (a TW11ProgressRing) and the Cancel
                           button (a TW11Button) are its children. CardRect,
                           LayoutParts, PaintCard for another card.
    TW11EmptyState         the "nothing here yet" view: a large glyph, a title,
                           a text that wraps and an action button, centred;
                           the button is a part of the control (PartAt), so the
                           form designer treats the whole as one control.
                           LayoutParts, PaintAction, DoAction.

  The layer is a child window, so the covered controls keep their places and
  their states; it is opaque, so it paints the picture of them under the smoke
  (a child window cannot show its siblings through itself). }

interface

uses Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, W11Paint, W11Theme, W11Visuals,
  W11Controls, W11Buttons, W11Range;

type
  TW11BusyOverlay = class;

  { The window that covers the target while a TW11BusyOverlay shows. }
  TW11BusyLayer = class(TW11Control)
  private
    FOverlay: TW11BusyOverlay;
    FSnap: array of Cardinal;
    FSnapW, FSnapH: Integer;
    FRing: TW11ProgressRing;
    FCancel: TW11Button;
    procedure CancelClick(Sender: TObject);
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure WMKillFocus(var Msg: TWMKillFocus); message WM_KILLFOCUS;
    procedure WMRefocus(var Msg: TMessage); message WM_USER + 1;
    procedure WMResnap(var Msg: TMessage); message WM_USER + 2;
  protected
    procedure Resize; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure ThemeChanged(ModeChanged: Boolean); override;
    { The parent's ground, then the picture of what the layer covers. }
    procedure PaintBackground(P: TW11Painter); override;
    { The smoke over the picture, rounded as the covered control is when the layer covers all
      of it, and the card (PaintCard). }
    procedure PaintSurface(P: TW11Painter); override;
    { Takes the picture of what the layer covers: the parent's client area
      printed (PrintWindow) with the layer itself left out, the part under the
      layer kept. }
    procedure TakeSnapshot; virtual;
    { Takes the picture again once the messages waiting are handled: after a resize or a theme
      change, when what is covered has laid itself out and repainted. }
    procedure Resnap;
    { The card in the middle: wide enough for the ring, the message and the
      button, centred in the layer. }
    function CardRect: TRect; virtual;
    { The message's rectangle in the card R. }
    function MessageRect(const R: TRect): TRect; virtual;
    { Places the ring and the Cancel button in the card. }
    procedure LayoutParts; virtual;
    { Draws the card R: the flyout's ground and stroke, the message. }
    procedure PaintCard(P: TW11Painter; const R: TRect); virtual;
    property Overlay: TW11BusyOverlay read FOverlay;
  public
    constructor CreateFor(AOverlay: TW11BusyOverlay); virtual;
    { Shows the overlay's settings (message, progress, the Cancel button). }
    procedure Changed;
    property Ring: TW11ProgressRing read FRing;
    property CancelButton: TW11Button read FCancel;
  end;

  TW11BusyLayerClass = class of TW11BusyLayer;

  TW11BusyOverlay = class(TComponent)
  private
    FTarget: TControl;
    FMessage: string;
    FCancelCaption: string;
    FShowCancel: Boolean;
    FProgress: Integer;
    FLayer: TW11BusyLayer;
    FPrevFocus: HWND;
    FOnCancel: TNotifyEvent;
    procedure SetTarget(Value: TControl);
    procedure SetMessage(const Value: string);
    procedure SetCancelCaption(const Value: string);
    procedure SetShowCancel(Value: Boolean);
    procedure SetProgress(Value: Integer);
    function IsCancelCaptionStored: Boolean;
    function GetActive: Boolean;
    procedure SetActive(Value: Boolean);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { The window the layer is a child of: Target when it is a windowed control,
      else Target's parent, else the form that owns the overlay. }
    function HostControl: TWinControl; virtual;
    { The layer's rectangle in HostControl's client area. }
    function CoverRect(Host: TWinControl): TRect; virtual;
    { Makes the layer (TW11BusyLayer by default). }
    function CreateLayer: TW11BusyLayer; virtual;
    { Cancel was pressed (the button or Esc): OnCancel. The overlay stays until
      Hide. }
    procedure DoCancel; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    { Covers the target (nothing at design time). }
    procedure Show;
    { Takes the cover away and gives the focus back to the control that had it. }
    procedure Hide;
    property Active: Boolean read GetActive write SetActive;
    property Layer: TW11BusyLayer read FLayer;
  published
    property CancelCaption: string read FCancelCaption write SetCancelCaption stored IsCancelCaptionStored;
    property Message: string read FMessage write SetMessage;
    { -1 (the default): the ring turns; 0 .. 100: it shows that much. }
    property Progress: Integer read FProgress write SetProgress default -1;
    property ShowCancel: Boolean read FShowCancel write SetShowCancel default False;
    { What is covered; nil: the client area of the form that owns the overlay. }
    property Target: TControl read FTarget write SetTarget;
    property OnCancel: TNotifyEvent read FOnCancel write FOnCancel;
  end;

  TW11EmptyState = class(TW11Control)
  private
    FIcon: TW11Icon;
    FTitle: string;
    FText: string;
    FActionCaption: string;
    FOnAction: TNotifyEvent;
    procedure SetIcon(Value: TW11Icon);
    procedure SetString(Index: Integer; const Value: string);
  protected
    procedure PaintContent(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function FocusRect: TRect; override;
    { The places of the glyph, the title, the text and the action button (an
      empty ActionR without ActionCaption), centred as a block. }
    procedure LayoutParts(out IconR, TitleR, TextR, ActionR: TRect); virtual;
    { Draws the action button in R (an accent button). }
    procedure PaintAction(P: TW11Painter; const R: TRect; State: TW11State); virtual;
    { The action button was pressed (a click, Enter, Space): OnAction. }
    procedure DoAction; virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    { The action button's caption; empty: no button. }
    property ActionCaption: string index 2 read FActionCaption write SetString;
    property Icon: TW11Icon read FIcon write SetIcon default $E7B8;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property Text: string index 1 read FText write SetString;
    property Title: string index 0 read FTitle write SetString;
    property OnAction: TNotifyEvent read FOnAction write FOnAction;
  end;

implementation

uses WindowsEx;

type
  { the covered control's corner radius }
  TW11ControlAccess = class(TW11Control);

resourcestring
  SBusyCancel = 'Cancel';

const
  { the action part of the empty state }
  PartAction = 1;
  { the card's room round its content, at 96 DPI }
  CardPad = 24;
  MessageMax = 280;

{ ---- TW11BusyLayer ---- }

constructor TW11BusyLayer.CreateFor(AOverlay: TW11BusyOverlay);
begin
  inherited Create(AOverlay);
  FOverlay := AOverlay;
  TabStop := True;
  FRing := TW11ProgressRing.Create(Self);
  FRing.SetBounds(0, 0, Scale(32), Scale(32));
  FRing.Parent := Self;
  FCancel := TW11Button.Create(Self);
  FCancel.SetBounds(0, 0, Scale(120), Scale(32));
  FCancel.OnClick := CancelClick;
  FCancel.Parent := Self;
end;

procedure TW11BusyLayer.Changed;
begin
  if FOverlay.Progress < 0 then
    FRing.Indeterminate := True
  else
  begin
    FRing.Indeterminate := False;
    FRing.Position := FOverlay.Progress;
  end;
  FCancel.Caption := FOverlay.CancelCaption;
  FCancel.Visible := FOverlay.ShowCancel;
  LayoutParts;
  Invalidate;
end;

procedure TW11BusyLayer.CancelClick(Sender: TObject);
begin
  FOverlay.DoCancel;
end;

procedure TW11BusyLayer.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  { Tab and the arrows stay here: they would move the focus to what is covered }
  Msg.Result := Msg.Result or DLGC_WANTTAB or DLGC_WANTARROWS;
end;

procedure TW11BusyLayer.WMKillFocus(var Msg: TWMKillFocus);
begin
  inherited;
  { the focus went to a covered control (a mnemonic, a click elsewhere in the
    form that reached one): it comes back once the change is done }
  if Visible and (Parent <> nil) and Parent.HandleAllocated and (Msg.FocusedWnd <> 0) and
    (Msg.FocusedWnd <> Handle) and not IsChild(Handle, Msg.FocusedWnd) and
    ((Msg.FocusedWnd = Parent.Handle) or IsChild(Parent.Handle, Msg.FocusedWnd)) then
    PostMessage(Handle, WM_USER + 1, 0, 0);
end;

procedure TW11BusyLayer.WMRefocus(var Msg: TMessage);
begin
  if Visible and CanFocus then SetFocus;
end;

procedure TW11BusyLayer.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if (Key = VK_ESCAPE) and FOverlay.ShowCancel then
  begin
    Key := 0;
    FOverlay.DoCancel;
  end
  else if Key in [VK_TAB, VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN] then
    Key := 0;
end;

procedure TW11BusyLayer.Resize;
begin
  inherited Resize;
  Resnap;
  LayoutParts;
end;

procedure TW11BusyLayer.ThemeChanged(ModeChanged: Boolean);
begin
  { what is covered repaints itself in the new theme: a new picture of it }
  Resnap;
  inherited ThemeChanged(ModeChanged);
end;

procedure TW11BusyLayer.Resnap;
begin
  if Visible and HandleAllocated then PostMessage(Handle, WM_USER + 2, 0, 0);
end;

procedure TW11BusyLayer.WMResnap(var Msg: TMessage);
var
  M: TMsg;
begin
  { one picture for a burst of changes }
  while PeekMessage(M, Handle, WM_USER + 2, WM_USER + 2, PM_REMOVE) do ;
  if not Visible then Exit;
  TakeSnapshot;
  Invalidate;
end;

procedure TW11BusyLayer.TakeSnapshot;
var
  Host: TWinControl;
  W, H, X, Y, SX, SY: Integer;
  Info: TBitmapInfo;
  DC, Mem: HDC;
  Bmp, Old: HBITMAP;
  Bits: Pointer;
  Style: Longint;
  C: Cardinal;
begin
  FSnap := nil;
  FSnapW := 0;
  FSnapH := 0;
  Host := Parent;
  if (Host = nil) or not Host.HandleAllocated then Exit;
  W := Host.ClientWidth;
  H := Host.ClientHeight;
  if (W <= 0) or (H <= 0) or (Width <= 0) or (Height <= 0) then Exit;
  FillChar(Info, SizeOf(Info), 0);
  Info.bmiHeader.biSize := SizeOf(Info.bmiHeader);
  Info.bmiHeader.biWidth := W;
  Info.bmiHeader.biHeight := -H;
  Info.bmiHeader.biPlanes := 1;
  Info.bmiHeader.biBitCount := 32;
  DC := GetDC(0);
  Mem := CreateCompatibleDC(DC);
  ReleaseDC(0, DC);
  Bmp := CreateDIBSection(Mem, Info, DIB_RGB_COLORS, Bits, 0, 0);
  if Bmp = 0 then
  begin
    DeleteDC(Mem);
    Exit;
  end;
  Old := SelectObject(Mem, Bmp);
  try
    { the layer leaves the picture without being hidden on the screen: a
      window without WS_VISIBLE is left out of WM_PRINT's children, and taking
      the style off and back repaints nothing }
    Style := 0;
    if HandleAllocated then
    begin
      Style := GetWindowLong(Handle, GWL_STYLE);
      SetWindowLong(Handle, GWL_STYLE, Style and not WS_VISIBLE);
    end;
    try
      PrintWindow(Host.Handle, Mem, PW_CLIENTONLY);
      GdiFlush;
    finally
      if HandleAllocated then SetWindowLong(Handle, GWL_STYLE, Style);
    end;
    FSnapW := Width;
    FSnapH := Height;
    SetLength(FSnap, FSnapW * FSnapH);
    for Y := 0 to FSnapH - 1 do
    begin
      SY := Top + Y;
      for X := 0 to FSnapW - 1 do
      begin
        SX := Left + X;
        if (SX < 0) or (SY < 0) or (SX >= W) or (SY >= H) then
          C := 0
        else
        begin
          C := PCardinal(Cardinal(Bits) + Cardinal((SY * W + SX) * 4))^;
          { GDI leaves the alpha at 0: what it drew is opaque; a pixel with no
            colour and no alpha is a backdrop's and stays transparent }
          if (C shr 24 = 0) and (C and $FFFFFF <> 0) then
            C := C or $FF000000;
        end;
        FSnap[Y * FSnapW + X] := C;
      end;
    end;
  finally
    SelectObject(Mem, Old);
    DeleteObject(Bmp);
    DeleteDC(Mem);
  end;
end;

procedure TW11BusyLayer.PaintBackground(P: TW11Painter);
begin
  inherited PaintBackground(P);
  if (FSnapW > 0) and (Length(FSnap) = FSnapW * FSnapH) then
    P.DrawPixels(0, 0, FSnapW, FSnapH, FSnap);
end;

function TW11BusyLayer.MessageRect(const R: TRect): TRect;
var
  S: TSize;
  Y: Integer;
begin
  Y := FRing.Top + FRing.Height + Scale(12);
  S := W11TextExtent(W11Wide(FOverlay.Message), TextFont(txBody), Scale(MessageMax));
  Result := Rect(R.Left + Scale(CardPad), Y, R.Right - Scale(CardPad), Y + S.cy);
end;

function TW11BusyLayer.CardRect: TRect;
var
  S: TSize;
  W, H: Integer;
begin
  S := W11TextExtent(W11Wide(FOverlay.Message), TextFont(txBody), Scale(MessageMax));
  W := S.cx;
  if W < Scale(160) then W := Scale(160);
  Inc(W, 2 * Scale(CardPad));
  H := 2 * Scale(CardPad) + Scale(32);
  if FOverlay.Message <> '' then Inc(H, Scale(12) + S.cy);
  if FOverlay.ShowCancel then Inc(H, Scale(20) + Scale(32));
  Result := Rect((ClientWidth - W) div 2, (ClientHeight - H) div 2, (ClientWidth - W) div 2 + W,
    (ClientHeight - H) div 2 + H);
end;

procedure TW11BusyLayer.LayoutParts;
var
  R, M: TRect;
begin
  if (FOverlay = nil) or (FRing = nil) then Exit;
  R := CardRect;
  FRing.SetBounds((R.Left + R.Right - FRing.Width) div 2, R.Top + Scale(CardPad), FRing.Width, FRing.Height);
  if FOverlay.Message <> '' then
    M := MessageRect(R)
  else
    M := Rect(R.Left, FRing.Top + FRing.Height, R.Right, FRing.Top + FRing.Height);
  FCancel.SetBounds((R.Left + R.Right - FCancel.Width) div 2, M.Bottom + Scale(20), FCancel.Width, FCancel.Height);
end;

procedure TW11BusyLayer.PaintCard(P: TW11Painter; const R: TRect);
var
  Pal: PW11Palette;
begin
  Pal := Palette;
  P.FillRoundRect(R, ScaleF(8), Pal.Flyout);
  P.StrokeRoundRect(R, ScaleF(8), 1, Pal.FlyoutStroke);
  if FOverlay.Message <> '' then
    P.Text(W11Wide(FOverlay.Message), MessageRect(R), TextFont(txBody), Pal.TextPrimary, whCenter, wvTop,
      [wtWrap]);
end;

procedure TW11BusyLayer.PaintSurface(P: TW11Painter);
begin
  if (Parent is TW11Control) and (FOverlay.Target = Parent) then
    P.FillRoundRect(ClientRect, TW11ControlAccess(Parent).CornerRadius, Palette.Smoke)
  else
    P.FillRect(ClientRect, Palette.Smoke);
  PaintCard(P, CardRect);
end;

{ ---- TW11BusyOverlay ---- }

constructor TW11BusyOverlay.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FProgress := -1;
  FCancelCaption := SBusyCancel;
end;

procedure TW11BusyOverlay.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation <> opRemove then Exit;
  if AComponent = FLayer then
    FLayer := nil
  else if AComponent = FTarget then
  begin
    Hide;
    FTarget := nil;
  end;
end;

procedure TW11BusyOverlay.SetTarget(Value: TControl);
var
  WasActive: Boolean;
begin
  if Value = FTarget then Exit;
  WasActive := Active;
  if WasActive then Hide;
  { the layer belongs to a host of the old target: a new one is made }
  FreeAndNil(FLayer);
  if FTarget <> nil then FTarget.RemoveFreeNotification(Self);
  FTarget := Value;
  if FTarget <> nil then FTarget.FreeNotification(Self);
  if WasActive then Show;
end;

procedure TW11BusyOverlay.SetMessage(const Value: string);
begin
  FMessage := Value;
  if FLayer <> nil then FLayer.Changed;
end;

procedure TW11BusyOverlay.SetCancelCaption(const Value: string);
begin
  FCancelCaption := Value;
  if FLayer <> nil then FLayer.Changed;
end;

function TW11BusyOverlay.IsCancelCaptionStored: Boolean;
begin
  Result := FCancelCaption <> SBusyCancel;
end;

procedure TW11BusyOverlay.SetShowCancel(Value: Boolean);
begin
  FShowCancel := Value;
  if FLayer <> nil then FLayer.Changed;
end;

procedure TW11BusyOverlay.SetProgress(Value: Integer);
begin
  if Value < -1 then Value := -1;
  if Value > 100 then Value := 100;
  FProgress := Value;
  if FLayer <> nil then FLayer.Changed;
end;

function TW11BusyOverlay.GetActive: Boolean;
begin
  Result := (FLayer <> nil) and FLayer.Visible;
end;

procedure TW11BusyOverlay.SetActive(Value: Boolean);
begin
  if Value then Show else Hide;
end;

function TW11BusyOverlay.HostControl: TWinControl;
begin
  if FTarget is TWinControl then
    Result := TWinControl(FTarget)
  else if FTarget <> nil then
    Result := FTarget.Parent
  else if Owner is TWinControl then
    Result := TWinControl(Owner)
  else
    Result := Screen.ActiveForm;
end;

function TW11BusyOverlay.CoverRect(Host: TWinControl): TRect;
begin
  if (FTarget <> nil) and (FTarget <> Host) then
    Result := FTarget.BoundsRect
  else
    Result := Host.ClientRect;
end;

function TW11BusyOverlay.CreateLayer: TW11BusyLayer;
begin
  Result := TW11BusyLayer.CreateFor(Self);
end;

procedure TW11BusyOverlay.DoCancel;
begin
  if Assigned(FOnCancel) then FOnCancel(Self);
end;

procedure TW11BusyOverlay.Show;
var
  Host: TWinControl;
begin
  if csDesigning in ComponentState then Exit;
  Host := HostControl;
  if Host = nil then Exit;
  if (FLayer <> nil) and (FLayer.Parent <> Host) then FreeAndNil(FLayer);
  if FLayer = nil then
  begin
    FLayer := CreateLayer;
    FLayer.Visible := False;
    FLayer.Parent := Host;
  end;
  FLayer.BoundsRect := CoverRect(Host);
  if (FTarget <> nil) and (FTarget <> Host) then
    FLayer.Anchors := FTarget.Anchors
  else
    FLayer.Anchors := [akLeft, akTop, akRight, akBottom];
  if not FLayer.Visible then
  begin
    FPrevFocus := GetFocus;
    FLayer.HandleNeeded;
    FLayer.TakeSnapshot;
  end;
  FLayer.Changed;
  FLayer.BringToFront;
  FLayer.Visible := True;
  { the keyboard leaves what is covered }
  if (FPrevFocus = 0) or (FPrevFocus = Host.Handle) or IsChild(Host.Handle, FPrevFocus) then
    if FLayer.CanFocus then FLayer.SetFocus;
end;

procedure TW11BusyOverlay.Hide;
var
  HadFocus: Boolean;
begin
  if (FLayer = nil) or not FLayer.Visible then Exit;
  HadFocus := FLayer.HandleAllocated and ((GetFocus = FLayer.Handle) or IsChild(FLayer.Handle, GetFocus));
  { hidden, not freed: Hide may be called from the Cancel button's own click }
  FLayer.Visible := False;
  FLayer.FSnap := nil;
  if HadFocus and (FPrevFocus <> 0) and IsWindow(FPrevFocus) and IsWindowVisible(FPrevFocus) and
    IsWindowEnabled(FPrevFocus) then
    Windows.SetFocus(FPrevFocus);
  FPrevFocus := 0;
end;

{ ---- TW11EmptyState ---- }

constructor TW11EmptyState.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FIcon := $E7B8;
  TabStop := True;
  Width := 360;
  Height := 260;
end;

procedure TW11EmptyState.SetIcon(Value: TW11Icon);
begin
  FIcon := Value;
  Invalidate;
end;

procedure TW11EmptyState.SetString(Index: Integer; const Value: string);
begin
  case Index of
    0: FTitle := Value;
    1: FText := Value;
    2: FActionCaption := Value;
  end;
  Invalidate;
end;

procedure TW11EmptyState.LayoutParts(out IconR, TitleR, TextR, ActionR: TRect);
var
  W, H, Y, TextW, IconSize: Integer;
  TS, XS, AS_: TSize;
begin
  IconSize := Scale(48);
  TextW := ClientWidth - Scale(48);
  if TextW > Scale(360) then TextW := Scale(360);
  if TextW < Scale(40) then TextW := Scale(40);
  if FTitle <> '' then TS := W11TextExtent(W11Wide(FTitle), TextFont(txSubtitle), TextW) else TS.cy := 0;
  if FText <> '' then XS := W11TextExtent(W11Wide(FText), TextFont(txBody), TextW) else XS.cy := 0;
  if FActionCaption <> '' then
  begin
    AS_ := W11TextExtent(W11Wide(FActionCaption), TextFont(txBody));
    AS_.cx := AS_.cx + Scale(48);
    if AS_.cx < Scale(120) then AS_.cx := Scale(120);
    AS_.cy := Scale(32);
  end
  else
  begin
    AS_.cx := 0;
    AS_.cy := 0;
  end;
  { the block's height: the glyph, then each part that has something, with its gap }
  H := IconSize;
  if TS.cy > 0 then Inc(H, Scale(16) + TS.cy);
  if XS.cy > 0 then Inc(H, Scale(8) + XS.cy);
  if AS_.cy > 0 then Inc(H, Scale(20) + AS_.cy);
  Y := (ClientHeight - H) div 2;
  W := ClientWidth;
  IconR := Rect((W - IconSize) div 2, Y, (W - IconSize) div 2 + IconSize, Y + IconSize);
  Inc(Y, IconSize);
  if TS.cy > 0 then Inc(Y, Scale(16));
  TitleR := Rect((W - TextW) div 2, Y, (W - TextW) div 2 + TextW, Y + TS.cy);
  Inc(Y, TS.cy);
  if XS.cy > 0 then Inc(Y, Scale(8));
  TextR := Rect((W - TextW) div 2, Y, (W - TextW) div 2 + TextW, Y + XS.cy);
  Inc(Y, XS.cy);
  if AS_.cy > 0 then
  begin
    Inc(Y, Scale(20));
    ActionR := Rect((W - AS_.cx) div 2, Y, (W - AS_.cx) div 2 + AS_.cx, Y + AS_.cy);
  end
  else
    ActionR := Rect(0, 0, 0, 0);
end;

procedure TW11EmptyState.PaintAction(P: TW11Painter; const R: TRect; State: TW11State);
var
  C: TW11FrameColors;
begin
  C := W11ButtonColors(Palette^, bkAccent, State);
  W11DrawFrame(P, R, CornerRadius, C);
  P.Text(W11Wide(FActionCaption), R, TextFont(txBody), C.Text, whCenter, wvCenter, [wtEllipsis]);
end;

procedure TW11EmptyState.PaintContent(P: TW11Painter);
var
  IconR, TitleR, TextR, ActionR: TRect;
  Pal: PW11Palette;
begin
  Pal := Palette;
  LayoutParts(IconR, TitleR, TextR, ActionR);
  P.Glyph(FIcon, IconR, Scale(48), Pal.TextSecondary);
  if FTitle <> '' then
    P.Text(W11Wide(FTitle), TitleR, TextFont(txSubtitle), Pal.TextPrimary, whCenter, wvTop, [wtWrap]);
  if FText <> '' then
    P.Text(W11Wide(FText), TextR, TextFont(txBody), Pal.TextSecondary, whCenter, wvTop, [wtWrap]);
  if not IsRectEmpty(ActionR) then
    PaintAction(P, ActionR, PartState(MakePart(-1, PartAction)));
end;

function TW11EmptyState.PartAt(X, Y: Integer): Integer;
var
  IconR, TitleR, TextR, ActionR: TRect;
begin
  LayoutParts(IconR, TitleR, TextR, ActionR);
  if PtInRect(ActionR, Point(X, Y)) then
    Result := MakePart(-1, PartAction)
  else
    Result := W11NoPart;
end;

procedure TW11EmptyState.PartClick(Part: Integer);
begin
  if Part = MakePart(-1, PartAction) then DoAction;
end;

procedure TW11EmptyState.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if (Key in [VK_RETURN, VK_SPACE]) and (FActionCaption <> '') then
  begin
    Key := 0;
    DoAction;
  end;
end;

function TW11EmptyState.FocusRect: TRect;
var
  IconR, TitleR, TextR: TRect;
begin
  LayoutParts(IconR, TitleR, TextR, Result);
  if IsRectEmpty(Result) then Result := ClientRect;
end;

procedure TW11EmptyState.DoAction;
begin
  if Assigned(FOnAction) then FOnAction(Self);
end;

end.
