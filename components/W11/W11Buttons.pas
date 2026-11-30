{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Buttons;

{ Buttons and the controls that check: TW11Button, TW11DropDownButton,
  TW11SplitButton, TW11ToggleButton, TW11CheckBox, TW11RadioButton,
  TW11ToggleSwitch.

  Class tree, and what to override in a descendant:

    TW11CustomButton       a control that is clicked: by the mouse, Space,
    |                      Enter, its accelerator (&), as the form's default or
    |                      cancel button; Icon, ModalResult. PaintContent draws
    |                      the frame of Kind (FrameColors) with the icon and the
    |                      caption (PaintIconAndCaption).
    +- TW11Button          publishes it.
    +- TW11CustomMenuButton  drops DropDownMenu (a TPopupMenu) as a Windows 11
    |  |                  menu (ShowMenu, W11Menus); ChevronRect, PaintChevron.
    |  +- TW11DropDownButton  a click drops the menu.
    |  +- TW11SplitButton  the main part clicks, the chevron part drops it.
    +- TW11CustomCheck     a button that is checked: Checked / State, a check
       |                   animation (CheckProgress 0..1), OnChange.
       +- TW11ToggleButton  a button that stays down (FrameColors).
       +- TW11CustomLabeledCheck  an indicator at the left and the label at its
          |                right; a descendant gives IndicatorSize and
          |                PaintIndicator.
          +- TW11CheckBox  a box with a check mark (W11DrawCheckBox); AllowGrayed.
          +- TW11RadioButton  a circle; checking one unchecks those of the same
          |                parent and GroupIndex.
          +- TW11ToggleSwitch  a track with a sliding knob; OnText / OffText. }
interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, StdCtrls, Menus, W11Paint, W11Theme, W11Visuals,
  W11Controls, W11Menus;

type
  TW11CustomButton = class(TW11Control)
  private
    FKind: TW11ButtonKind;
    FIcon: TW11Icon;
    FModalResult: TModalResult;
    FDefault: Boolean;
    FCancel: Boolean;
    FActive: Boolean;
    FSpaceDown: Boolean;
    procedure SetKind(Value: TW11ButtonKind);
    procedure SetIcon(Value: TW11Icon);
    procedure SetDefault(Value: Boolean);
    procedure CMDialogKey(var Msg: TCMDialogKey); message CM_DIALOGKEY;
    procedure CMDialogChar(var Msg: TCMDialogChar); message CM_DIALOGCHAR;
    procedure CMFocusChanged(var Msg: TCMFocusChanged); message CM_FOCUSCHANGED;
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyUp(var Key: Word; Shift: TShiftState); override;
    procedure DoExit; override;
    function PartState(Part: Integer): TW11State; override;
    procedure PaintContent(P: TW11Painter); override;
    { The colours of the button's frame in its state. }
    function FrameColors: TW11FrameColors; virtual;
    { The icon and the caption laid out in R, centred. }
    procedure PaintIconAndCaption(P: TW11Painter; const R: TRect; Color: TW11Color); virtual;
    property Kind: TW11ButtonKind read FKind write SetKind default bkStandard;
    property Icon: TW11Icon read FIcon write SetIcon default icoNone;
    property ModalResult: TModalResult read FModalResult write FModalResult default mrNone;
    { The button Enter presses on its form (it shows as an accent button). }
    property Default: Boolean read FDefault write SetDefault default False;
    { The button Esc presses on its form. }
    property Cancel: Boolean read FCancel write FCancel default False;
  public
    constructor Create(AOwner: TComponent); override;
    procedure Click; override;
  end;

  TW11Button = class(TW11CustomButton)
  published
    property Action;
    property Caption;
    property Cancel;
    property Default;
    property Font;
    property Icon;
    property Kind;
    property ModalResult;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnClick;
    property OnKeyDown;
    property OnKeyUp;
  end;

  TW11CustomCheck = class(TW11CustomButton)
  private
    FState: TCheckBoxState;
    FAnim: TW11Animation;
    FOnChange: TNotifyEvent;
    function GetCheckProgress: Single;
  protected
    function GetChecked: Boolean;
    procedure SetChecked(Value: Boolean);
    procedure Loaded; override;
    { Sets the state, plays the check animation and calls Changed. }
    procedure SetState(Value: TCheckBoxState); virtual;
    { The state that a click makes: the next one by default. }
    function NextState: TCheckBoxState; virtual;
    { The state changed: OnChange. }
    procedure Changed; virtual;
    { 0 unchecked .. 1 checked, moving while the check animation plays. }
    property CheckProgress: Single read GetCheckProgress;
    property Checked: Boolean read GetChecked write SetChecked default False;
    property State: TCheckBoxState read FState write SetState default cbUnchecked;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  public
    constructor Create(AOwner: TComponent); override;
    procedure Click; override;
  end;

  { A check with an indicator at the left and its label at the right: the check
    box, the radio button, the toggle switch. A descendant gives the
    indicator's size and draws it. }
  TW11CustomLabeledCheck = class(TW11CustomCheck)
  protected
    procedure PaintContent(P: TW11Painter); override;
    { The indicator's size at 96 DPI. }
    function IndicatorSize: TSize; virtual; abstract;
    { Draws the indicator in R in the body's State. }
    procedure PaintIndicator(P: TW11Painter; const R: TRect; AState: TW11State); virtual; abstract;
    { The text at the indicator's right: the caption by default. }
    function LabelText: WideString; virtual;
    { The indicator's rectangle in the client area. }
    function IndicatorRect: TRect;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  { A button that drops a menu: DropDownMenu (any TPopupMenu; a TW11PopupMenu's
    OnGetIcon gives its items glyphs) shown as a Windows 11 flyout under the
    button, a chevron at the right. The base of the drop-down and split buttons;
    a descendant decides when the menu drops (ShowMenu) and where the chevron is
    (ChevronRect). }
  TW11CustomMenuButton = class(TW11CustomButton)
  private
    FDropDownMenu: TPopupMenu;
    FMenuOpen: Boolean;
    procedure SetDropDownMenu(Value: TPopupMenu);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { Where the chevron is drawn: the right 32 px by default. }
    function ChevronRect: TRect; virtual;
    procedure PaintChevron(P: TW11Painter; Color: TW11Color);
    property DropDownMenu: TPopupMenu read FDropDownMenu write SetDropDownMenu;
    { True while the menu is open. }
    property MenuOpen: Boolean read FMenuOpen;
  public
    { Drops the menu under the button; returns when it closed. }
    procedure ShowMenu; virtual;
  end;

  { WinUI's DropDownButton: a click drops the menu. }
  TW11DropDownButton = class(TW11CustomMenuButton)
  protected
    function PartState(Part: Integer): TW11State; override;
    procedure PartClick(Part: Integer); override;
    procedure PaintContent(P: TW11Painter); override;
  published
    property Caption;
    property DropDownMenu;
    property Font;
    property Icon;
    property Kind;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnClick;
  end;

  { WinUI's SplitButton: the main part clicks, the part with the chevron drops
    the menu. }
  TW11SplitButton = class(TW11CustomMenuButton)
  protected
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    function PartState(Part: Integer): TW11State; override;
    procedure PaintContent(P: TW11Painter); override;
  published
    property Action;
    property Caption;
    property DropDownMenu;
    property Font;
    property Icon;
    property Kind;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnClick;
  end;

  { WinUI's ToggleButton: a button that stays down - an accent button while
    checked. }
  TW11ToggleButton = class(TW11CustomCheck)
  protected
    function FrameColors: TW11FrameColors; override;
  published
    property Action;
    property Caption;
    property Checked;
    property Font;
    property Icon;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange;
    property OnClick;
  end;
  TW11CheckBox = class(TW11CustomLabeledCheck)
  private
    FAllowGrayed: Boolean;
  protected
    function NextState: TCheckBoxState; override;
    function IndicatorSize: TSize; override;
    procedure PaintIndicator(P: TW11Painter; const R: TRect; AState: TW11State); override;
  published
    property Action;
    property AllowGrayed: Boolean read FAllowGrayed write FAllowGrayed default False;
    property Caption;
    property Checked;
    property Font;
    property State;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange;
    property OnClick;
    property OnKeyDown;
  end;

  TW11RadioButton = class(TW11CustomLabeledCheck)
  private
    FGroupIndex: Integer;
  protected
    function NextState: TCheckBoxState; override;
    procedure Changed; override;
    function IndicatorSize: TSize; override;
    procedure PaintIndicator(P: TW11Painter; const R: TRect; AState: TW11State); override;
  published
    property Action;
    property Caption;
    property Checked;
    property Font;
    { Radio buttons of one parent and GroupIndex check one at a time. }
    property GroupIndex: Integer read FGroupIndex write FGroupIndex default 0;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange;
    property OnClick;
  end;

  TW11ToggleSwitch = class(TW11CustomLabeledCheck)
  private
    FOnText: string;
    FOffText: string;
    procedure SetOnText(const Value: string);
    procedure SetOffText(const Value: string);
  protected
    function NextState: TCheckBoxState; override;
    function IndicatorSize: TSize; override;
    procedure PaintIndicator(P: TW11Painter; const R: TRect; AState: TW11State); override;
    function LabelText: WideString; override;
  published
    property Action;
    property Caption;
    { The switch is on. }
    property IsOn: Boolean read GetChecked write SetChecked default False;
    property Font;
    { Shown at the switch's right when it is on / off, instead of Caption;
      empty: Caption. }
    property OnText: string read FOnText write SetOnText;
    property OffText: string read FOffText write SetOffText;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange;
    property OnClick;
  end;

implementation

{ ---- TW11CustomButton ---- }

constructor TW11CustomButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csSetCaption];
  Width := 120;
  Height := 32;
  TabStop := True;
end;

procedure TW11CustomButton.SetKind(Value: TW11ButtonKind);
begin
  if Value = FKind then Exit;
  FKind := Value;
  Invalidate;
end;

procedure TW11CustomButton.SetIcon(Value: TW11Icon);
begin
  if Value = FIcon then Exit;
  FIcon := Value;
  Invalidate;
end;

procedure TW11CustomButton.SetDefault(Value: Boolean);
begin
  FDefault := Value;
  FActive := Value;
  Invalidate;
end;

procedure TW11CustomButton.Click;
var
  Form: TCustomForm;
begin
  Form := GetParentForm(Self);
  if (Form <> nil) and (FModalResult <> mrNone) then
    Form.ModalResult := FModalResult;
  inherited Click;
end;

procedure TW11CustomButton.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  if FActive then
    Msg.Result := Msg.Result or DLGC_DEFPUSHBUTTON
  else
    Msg.Result := Msg.Result or DLGC_UNDEFPUSHBUTTON;
end;

procedure TW11CustomButton.CMDialogKey(var Msg: TCMDialogKey);
begin
  if (((Msg.CharCode = VK_RETURN) and FActive) or ((Msg.CharCode = VK_ESCAPE) and FCancel)) and
    (KeyDataToShiftState(Msg.KeyData) = []) and CanFocus then
  begin
    Click;
    Msg.Result := 1;
  end
  else
    inherited;
end;

procedure TW11CustomButton.CMDialogChar(var Msg: TCMDialogChar);
begin
  if IsAccel(Msg.CharCode, Caption) and CanFocus then
  begin
    SetFocus;
    Click;
    Msg.Result := 1;
  end
  else
    inherited;
end;

procedure TW11CustomButton.CMFocusChanged(var Msg: TCMFocusChanged);
begin
  { as TButton: a focused button is the default one while it has the focus }
  if Msg.Sender is TW11CustomButton then
    FActive := Msg.Sender = Self
  else
    FActive := FDefault;
  inherited;
end;

procedure TW11CustomButton.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  case Key of
    VK_SPACE:
      if not FSpaceDown then
      begin
        FSpaceDown := True;
        Invalidate;
      end;
    VK_RETURN:
      begin
        Click;
        Key := 0;
      end;
  end;
end;

procedure TW11CustomButton.KeyUp(var Key: Word; Shift: TShiftState);
begin
  inherited KeyUp(Key, Shift);
  if (Key = VK_SPACE) and FSpaceDown then
  begin
    FSpaceDown := False;
    Invalidate;
    Click;
  end;
end;

procedure TW11CustomButton.DoExit;
begin
  FSpaceDown := False;
  inherited DoExit;
end;

function TW11CustomButton.PartState(Part: Integer): TW11State;
begin
  if FSpaceDown and Enabled and (Part = W11BodyPart) then
    Result := wsPressed
  else
    Result := inherited PartState(Part);
end;

function TW11CustomButton.FrameColors: TW11FrameColors;
var
  K: TW11ButtonKind;
begin
  K := FKind;
  if FDefault and (K = bkStandard) then
    K := bkAccent;
  Result := W11ButtonColors(Palette^, K, BodyState);
end;

procedure TW11CustomButton.PaintContent(P: TW11Painter);
var
  C: TW11FrameColors;
begin
  C := FrameColors;
  W11DrawFrame(P, ClientRect, CornerRadius, C);
  PaintIconAndCaption(P, ClientRect, C.Text);
end;

procedure TW11CustomButton.PaintIconAndCaption(P: TW11Painter; const R: TRect; Color: TW11Color);
var
  S: WideString;
  F: TW11FontSpec;
  TextW, IconW, Gap, X, W: Integer;
  RT: TRect;
begin
  S := W11Wide(StripHotKey(Caption));
  F := TextFont(txBody);
  if S <> '' then TextW := W11TextExtent(S, F).cx else TextW := 0;
  if FIcon <> 0 then IconW := Scale(16) else IconW := 0;
  if (S <> '') and (FIcon <> 0) then Gap := Scale(8) else Gap := 0;
  W := IconW + Gap + TextW;
  if W > R.Right - R.Left - Scale(16) then
    W := R.Right - R.Left - Scale(16);
  X := (R.Left + R.Right - W) div 2;
  if FIcon <> 0 then
    P.Glyph(FIcon, Rect(X, R.Top, X + IconW, R.Bottom), Scale(16), Color);
  RT := Rect(X + IconW + Gap, R.Top, X + W, R.Bottom);
  if RT.Right > RT.Left then
    P.Text(S, RT, F, Color, whLeft, wvCenter, [wtEllipsis]);
end;

{ ---- TW11CustomCheck ---- }

constructor TW11CustomCheck.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FAnim := TW11Animation.Create(Self);
end;

procedure TW11CustomCheck.Loaded;
begin
  inherited Loaded;
  FAnim.Jump(Ord(FState <> cbUnchecked));
end;

function TW11CustomCheck.GetChecked: Boolean;
begin
  Result := FState = cbChecked;
end;

procedure TW11CustomCheck.SetChecked(Value: Boolean);
begin
  if Value then SetState(cbChecked) else SetState(cbUnchecked);
end;

function TW11CustomCheck.GetCheckProgress: Single;
begin
  Result := FAnim.Value;
end;

procedure TW11CustomCheck.SetState(Value: TCheckBoxState);
begin
  if Value = FState then Exit;
  FState := Value;
  if csLoading in ComponentState then Exit;
  FAnim.AnimateTo(Ord(Value <> cbUnchecked));
  Invalidate;
  Changed;
end;

function TW11CustomCheck.NextState: TCheckBoxState;
begin
  if FState = cbUnchecked then Result := cbChecked else Result := cbUnchecked;
end;

procedure TW11CustomCheck.Changed;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TW11CustomCheck.Click;
begin
  SetState(NextState);
  inherited Click;
end;

constructor TW11CustomLabeledCheck.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 140;
end;

function TW11CustomLabeledCheck.LabelText: WideString;
begin
  Result := W11Wide(StripHotKey(Caption));
end;

function TW11CustomLabeledCheck.IndicatorRect: TRect;
var
  S: TSize;
begin
  S := IndicatorSize;
  S.cx := Scale(S.cx);
  S.cy := Scale(S.cy);
  Result.Left := 0;
  Result.Top := (ClientHeight - S.cy) div 2;
  Result.Right := S.cx;
  Result.Bottom := Result.Top + S.cy;
end;

procedure TW11CustomLabeledCheck.PaintContent(P: TW11Painter);
var
  R: TRect;
begin
  R := IndicatorRect;
  PaintIndicator(P, R, BodyState);
  P.Text(LabelText, Rect(R.Right + Scale(8), 0, ClientWidth, ClientHeight), TextFont(txBody),
    W11TextColor(Palette^, BodyState), whLeft, wvCenter, [wtEllipsis]);
end;

{ ---- TW11CheckBox ---- }

function TW11CheckBox.NextState: TCheckBoxState;
begin
  if FAllowGrayed then
    case State of
      cbUnchecked: Result := cbChecked;
      cbChecked: Result := cbGrayed;
    else
      Result := cbUnchecked;
    end
  else
    Result := inherited NextState;
end;

function TW11CheckBox.IndicatorSize: TSize;
begin
  Result.cx := 20;
  Result.cy := 20;
end;

procedure TW11CheckBox.PaintIndicator(P: TW11Painter; const R: TRect; AState: TW11State);
begin
  W11DrawCheckBox(P, R, State, AState, CheckProgress, Palette^, Dpi);
end;

{ ---- TW11RadioButton ---- }

function TW11RadioButton.NextState: TCheckBoxState;
begin
  Result := cbChecked;
end;

procedure TW11RadioButton.Changed;
var
  I: Integer;
  C: TControl;
begin
  if Checked and (Parent <> nil) then
    for I := 0 to Parent.ControlCount - 1 do
    begin
      C := Parent.Controls[I];
      if (C <> Self) and (C is TW11RadioButton) and (TW11RadioButton(C).GroupIndex = FGroupIndex) then
        TW11RadioButton(C).Checked := False;
    end;
  inherited Changed;
end;

function TW11RadioButton.IndicatorSize: TSize;
begin
  Result.cx := 20;
  Result.cy := 20;
end;

procedure TW11RadioButton.PaintIndicator(P: TW11Painter; const R: TRect; AState: TW11State);
begin
  W11DrawRadio(P, R, CheckProgress, AState, Palette^, Dpi);
end;

{ ---- TW11ToggleSwitch ---- }

function TW11ToggleSwitch.NextState: TCheckBoxState;
begin
  if Checked then Result := cbUnchecked else Result := cbChecked;
end;

function TW11ToggleSwitch.IndicatorSize: TSize;
begin
  Result.cx := 40;
  Result.cy := 20;
end;

procedure TW11ToggleSwitch.SetOnText(const Value: string);
begin
  FOnText := Value;
  Invalidate;
end;

procedure TW11ToggleSwitch.SetOffText(const Value: string);
begin
  FOffText := Value;
  Invalidate;
end;

function TW11ToggleSwitch.LabelText: WideString;
begin
  if Checked and (FOnText <> '') then
    Result := W11Wide(FOnText)
  else if not Checked and (FOffText <> '') then
    Result := W11Wide(FOffText)
  else
    Result := inherited LabelText;
end;

procedure TW11ToggleSwitch.PaintIndicator(P: TW11Painter; const R: TRect; AState: TW11State);
var
  Pal: PW11Palette;
  C: TW11FrameColors;
  Off: TW11FrameColors;
  T, KnobW, KnobH, Pad, X0, X1, CX, CY: Single;
  Knob: TW11Color;
begin
  Pal := Palette;
  T := CheckProgress;
  { the off track and the on track, cross-faded while the knob slides }
  case AState of
    wsHover: Off.Fill := Pal.ControlAltFillTertiary;
    wsPressed: Off.Fill := Pal.ControlAltFillQuarternary;
  else
    Off.Fill := Pal.ControlAltFillSecondary;
  end;
  if AState = wsDisabled then
    Off.Stroke := Pal.ControlStrongStrokeDisabled
  else
    Off.Stroke := Pal.ControlStrongStroke;
  C := W11ButtonColors(Pal^, bkAccent, AState);
  P.FillRoundRect(R, R.Bottom - R.Top, ArgbFade(Off.Fill, Round(255 * (1 - T))));
  P.StrokeRoundRect(R, R.Bottom - R.Top, 1, ArgbFade(Off.Stroke, Round(255 * (1 - T))));
  P.FillRoundRect(R, R.Bottom - R.Top, ArgbFade(C.Fill, Round(255 * T)));
  { the knob: 12 px, 14 px under the mouse, 17 x 14 px while pressed }
  case AState of
    wsHover: begin KnobW := 14; KnobH := 14; end;
    wsPressed: begin KnobW := 17; KnobH := 14; end;
  else
    KnobW := 12; KnobH := 12;
  end;
  KnobW := ScaleF(KnobW);
  KnobH := ScaleF(KnobH);
  Pad := ((R.Bottom - R.Top) - KnobH) / 2;
  X0 := R.Left + Pad;
  X1 := R.Right - Pad - KnobW;
  CX := X0 + (X1 - X0) * T;
  CY := R.Top + Pad;
  if AState = wsDisabled then
    Knob := ArgbBlend(Pal.ControlStrongFillDisabled, C.Text, T)
  else
    Knob := ArgbBlend(Pal.TextSecondary, C.Text, T);
  P.FillRoundRect(Rect(Round(CX), Round(CY), Round(CX + KnobW), Round(CY + KnobH)), KnobH / 2, Knob);
end;

{ ---- TW11CustomMenuButton ---- }

procedure TW11CustomMenuButton.SetDropDownMenu(Value: TPopupMenu);
begin
  FDropDownMenu := Value;
  if Value <> nil then
    Value.FreeNotification(Self);
end;

procedure TW11CustomMenuButton.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FDropDownMenu) then
    FDropDownMenu := nil;
end;

procedure TW11CustomMenuButton.ShowMenu;
var
  R: TRect;
  OnIcon: TW11MenuIconEvent;
begin
  if (FDropDownMenu = nil) or FMenuOpen then Exit;
  R.TopLeft := ClientToScreen(Point(0, 0));
  R.BottomRight := ClientToScreen(Point(ClientWidth, ClientHeight));
  if FDropDownMenu is TW11PopupMenu then
    OnIcon := TW11PopupMenu(FDropDownMenu).OnGetIcon
  else
    OnIcon := nil;
  FMenuOpen := True;
  Invalidate;
  try
    FDropDownMenu.PopupComponent := Self;
    W11ShowMenu(FDropDownMenu.Items, R, Self, False, FDropDownMenu.Images, OnIcon);
  finally
    FMenuOpen := False;
    Invalidate;
  end;
end;

procedure TW11CustomMenuButton.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if ((Key = VK_DOWN) and (ssAlt in Shift)) or (Key = VK_F4) then
  begin
    Key := 0;
    ShowMenu;
    Exit;
  end;
  inherited KeyDown(Key, Shift);
end;

function TW11CustomMenuButton.ChevronRect: TRect;
begin
  Result := Rect(ClientWidth - Scale(32), 0, ClientWidth, ClientHeight);
end;

procedure TW11CustomMenuButton.PaintChevron(P: TW11Painter; Color: TW11Color);
begin
  P.Glyph(icoChevronDown, ChevronRect, Scale(10), Color);
end;

{ ---- TW11DropDownButton ---- }

function TW11DropDownButton.PartState(Part: Integer): TW11State;
begin
  Result := inherited PartState(Part);
  if MenuOpen and (Result <> wsDisabled) then
    Result := wsPressed;
end;

procedure TW11DropDownButton.PartClick(Part: Integer);
begin
  if Part = W11BodyPart then
  begin
    Click;
    ShowMenu;
  end;
end;

procedure TW11DropDownButton.PaintContent(P: TW11Painter);
var
  C: TW11FrameColors;
  R: TRect;
begin
  C := FrameColors;
  W11DrawFrame(P, ClientRect, CornerRadius, C);
  R := ClientRect;
  R.Right := ChevronRect.Left + Scale(8);
  PaintIconAndCaption(P, R, C.Text);
  PaintChevron(P, C.Text);
end;

{ ---- TW11SplitButton ---- }

function TW11SplitButton.PartAt(X, Y: Integer): Integer;
begin
  if PtInRect(ChevronRect, Point(X, Y)) then
    Result := MakePart(-1, 1)
  else
    Result := inherited PartAt(X, Y);
end;

procedure TW11SplitButton.PartClick(Part: Integer);
begin
  if Part = MakePart(-1, 1) then
    ShowMenu
  else
    inherited PartClick(Part);
end;

function TW11SplitButton.PartState(Part: Integer): TW11State;
begin
  Result := inherited PartState(Part);
  if MenuOpen and (Part = MakePart(-1, 1)) and (Result <> wsDisabled) then
    Result := wsPressed;
end;

procedure TW11SplitButton.PaintContent(P: TW11Painter);
var
  K: TW11ButtonKind;
  Main, Chev: TW11FrameColors;
  R, CR: TRect;
begin
  K := Kind;
  if Default and (K = bkStandard) then
    K := bkAccent;
  Main := W11ButtonColors(Palette^, K, PartState(W11BodyPart));
  Chev := W11ButtonColors(Palette^, K, PartState(MakePart(-1, 1)));
  { one frame, each part in its own state, a divider between them }
  W11DrawFrame(P, ClientRect, CornerRadius, Main);
  CR := ChevronRect;
  P.Save;
  try
    P.ClipRect(CR);
    W11DrawFrame(P, ClientRect, CornerRadius, Chev);
  finally
    P.Restore;
  end;
  P.Line(CR.Left, Scale(6), CR.Left, ClientHeight - Scale(6), 1, ArgbFade(Main.Text, 80));
  R := ClientRect;
  R.Right := CR.Left;
  PaintIconAndCaption(P, R, Main.Text);
  PaintChevron(P, Chev.Text);
end;

{ ---- TW11ToggleButton ---- }

function TW11ToggleButton.FrameColors: TW11FrameColors;
begin
  if Checked then
    Result := W11ButtonColors(Palette^, bkAccent, BodyState)
  else
    Result := W11ButtonColors(Palette^, bkStandard, BodyState);
end;
end.
