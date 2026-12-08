{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Sample;

{ TW11SampleChip: the worked example of "Writing controls of your own"
  (README.md, chapter 8) - a control written as a program would write one of
  its own, on TW11Control alone, and on the palette so that it can be tried
  and read. A chip: a caption with an optional icon, chosen and cleared by a
  click (Checkable), with a close button that hides it (ShowClose, OnClose).

  What it shows, and where:

    painting      PaintContent: the frame through W11Visuals (W11DrawFrame,
                  the colours of ChipColors), the icon, the text and the close
                  button through the painter; colours from Palette only,
                  sizes through Scale;
    shape         CornerRadius overridden: a pill, and the focus ring round
                  it (the base class draws the ring with the same radius);
    layout        Layout: one routine places the icon, the text and the close
                  button, for painting and for the auto size;
    parts         PartAt: the close button is part ClosePart, the rest the
                  body; PartState in PaintContent; PartClick and Click;
    animation     FCheck, a TW11Animation that moves the colours from the
                  standard button's to the accent button's when Checked
                  changes; PaintContent reads its Value;
    keyboard      KeyDown: Space and Enter toggle, Delete and Backspace close;
                  TabStop;
    a kept size   Padding, pixels at the control's DPI, scaled in ScaleMetrics;
    auto size     CanAutoSize from the text's extent, again when the caption,
                  the icon, the close button, the padding or the DPI change;
    properties    'default' on each one the constructor sets otherwise than
                  its type's default (AutoSize, TabStop, Checkable, ShowClose,
                  Padding), so that a form file stores it right.

  A descendant overrides ChipColors for other colours, Layout for another
  arrangement, PaintContent for another look and DoClose for what closing
  does. }

interface

uses Windows, Messages, Classes, Controls, W11Paint, W11Theme, W11Visuals, W11Controls;

type
  { Hide is True when the event is called: the chip is hidden after it. Set it
    False to keep the chip (to ask first); never free the chip in the event. }
  TW11ChipCloseEvent = procedure(Sender: TObject; var Hide: Boolean) of object;

  TW11SampleChip = class(TW11Control)
  private
    FIcon: TW11Icon;
    FChecked: Boolean;
    FCheckable: Boolean;
    FShowClose: Boolean;
    FPadding: Integer;
    FCheck: TW11Animation;
    FOnChange: TNotifyEvent;
    FOnClose: TW11ChipCloseEvent;
    procedure SetIcon(Value: TW11Icon);
    procedure SetChecked(Value: Boolean);
    procedure SetShowClose(Value: Boolean);
    procedure SetPadding(Value: Integer);
    procedure CMTextChanged(var Msg: TMessage); message CM_TEXTCHANGED;
  protected
    { The shape: a pill (half the height). }
    function CornerRadius: Single; override;
    { The close button's part (ClosePart) or the body. }
    function PartAt(X, Y: Integer): Integer; override;
    { The close button closes; the body clicks (Click). }
    procedure PartClick(Part: Integer); override;
    { Toggles Checked when Checkable, then OnClick. }
    procedure Click; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure PaintContent(P: TW11Painter); override;
    { Padding is kept at the control's DPI: scaled with the control. }
    procedure ScaleMetrics(M, D: Integer); override;
    { The width of the icon, the text and the close button with the padding; the height of a
      standard control (32 px at 96 DPI). }
    function CanAutoSize(var NewWidth, NewHeight: Integer): Boolean; override;
    { The places of the icon, the text and the close button in R: Padding from the left, the
      close button at the right (empty rectangles for what is not shown). }
    procedure Layout(const R: TRect; out IconR, TextR, CloseR: TRect); virtual;
    { The frame's colours in State, chosen to the degree Progress (0 not .. 1 chosen): the
      standard button's blended into the accent button's. }
    function ChipColors(State: TW11State; Progress: Single): TW11FrameColors; virtual;
    { The close button or Delete: OnClose, then the chip hidden unless the event kept it. }
    procedure DoClose; virtual;
    { Checked changed: OnChange. }
    procedure Changed; virtual;
    { The close button's part number. }
    function ClosePart: Integer;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property AutoSize default True;
    property Caption;
    { A click chooses or clears the chip; False: it only clicks. }
    property Checkable: Boolean read FCheckable write FCheckable default True;
    property Checked: Boolean read FChecked write SetChecked default False;
    property Font;
    property Icon: TW11Icon read FIcon write SetIcon default icoNone;
    { The space at the chip's left (and right without the close button), in pixels. }
    property Padding: Integer read FPadding write SetPadding default 12;
    property ShowClose: Boolean read FShowClose write SetShowClose default True;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnClick;
    property OnClose: TW11ChipCloseEvent read FOnClose write FOnClose;
    property OnKeyDown;
  end;

implementation

uses W11Compat;

const
  { sizes at 96 DPI, given to Scale }
  ChipHeight = 32;
  IconSize = 16;
  IconGap = 8;
  CloseSize = 24;
  CloseMargin = 4;
  CloseGlyph = 10;

{ ---- TW11SampleChip ---- }

constructor TW11SampleChip.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csSetCaption];
  FCheckable := True;
  FShowClose := True;
  FPadding := 12;
  FCheck := TW11Animation.Create(Self);
  TabStop := True;
  Width := 96;
  Height := ChipHeight;
  AutoSize := True;
end;

function TW11SampleChip.ClosePart: Integer;
begin
  Result := MakePart(-1, 1);
end;

procedure TW11SampleChip.SetIcon(Value: TW11Icon);
begin
  if Value = FIcon then Exit;
  FIcon := Value;
  AdjustSize;
  Invalidate;
end;

procedure TW11SampleChip.SetChecked(Value: Boolean);
begin
  if Value = FChecked then Exit;
  FChecked := Value;
  { animated only where it can be seen: not while the form is read, nor in the designer }
  if ([csLoading, csDesigning] * ComponentState <> []) or not HandleAllocated or not Visible then
  begin
    FCheck.Jump(Ord(Value));
    Invalidate;
  end
  else
    FCheck.AnimateTo(Ord(Value));
  Changed;
end;

procedure TW11SampleChip.SetShowClose(Value: Boolean);
begin
  if Value = FShowClose then Exit;
  FShowClose := Value;
  AdjustSize;
  Invalidate;
end;

procedure TW11SampleChip.SetPadding(Value: Integer);
begin
  if Value < 0 then Value := 0;
  if Value = FPadding then Exit;
  FPadding := Value;
  AdjustSize;
  Invalidate;
end;

procedure TW11SampleChip.CMTextChanged(var Msg: TMessage);
begin
  inherited;
  AdjustSize;
end;

procedure TW11SampleChip.Changed;
begin
  if not (csLoading in ComponentState) and Assigned(FOnChange) then
    FOnChange(Self);
end;

function TW11SampleChip.CornerRadius: Single;
begin
  Result := ClientHeight / 2;
end;

procedure TW11SampleChip.Layout(const R: TRect; out IconR, TextR, CloseR: TRect);
var
  X, Right, CY, Half: Integer;
begin
  CY := (R.Top + R.Bottom) div 2;
  X := R.Left + FPadding;
  IconR := Rect(0, 0, 0, 0);
  if FIcon <> icoNone then
  begin
    Half := Scale(IconSize) div 2;
    IconR := Rect(X, CY - Half, X + Scale(IconSize), CY + Half);
    Inc(X, Scale(IconSize) + Scale(IconGap));
  end;
  CloseR := Rect(0, 0, 0, 0);
  Right := R.Right - FPadding;
  if FShowClose then
  begin
    Half := Scale(CloseSize) div 2;
    CloseR := Rect(R.Right - Scale(CloseMargin) - Scale(CloseSize), CY - Half, R.Right - Scale(CloseMargin),
      CY + Half);
    Right := CloseR.Left;
  end;
  TextR := Rect(X, R.Top, Right, R.Bottom);
end;

function TW11SampleChip.CanAutoSize(var NewWidth, NewHeight: Integer): Boolean;
var
  IconR, TextR, CloseR: TRect;
begin
  Result := True;
  NewHeight := Scale(ChipHeight);
  { laid out in a chip of no width: what lies left and right of the text is TextR's left and the
    negative of its right }
  Layout(Rect(0, 0, 0, NewHeight), IconR, TextR, CloseR);
  NewWidth := TextR.Left - TextR.Right + W11TextExtent(CaptionW, TextFont(txBody)).cx;
end;

procedure TW11SampleChip.ScaleMetrics(M, D: Integer);
begin
  FPadding := ScaleDpiValue(FPadding, M, D);
  inherited ScaleMetrics(M, D);
  AdjustSize;
end;

function TW11SampleChip.ChipColors(State: TW11State; Progress: Single): TW11FrameColors;
var
  Off, On_: TW11FrameColors;
begin
  Off := W11ButtonColors(Palette^, bkStandard, State);
  if Progress <= 0 then
  begin
    Result := Off;
    Exit;
  end;
  On_ := W11ButtonColors(Palette^, bkAccent, State);
  Result.Fill := ArgbBlend(Off.Fill, On_.Fill, Progress);
  Result.Stroke := ArgbBlend(Off.Stroke, On_.Stroke, Progress);
  Result.StrokeBottom := ArgbBlend(Off.StrokeBottom, On_.StrokeBottom, Progress);
  Result.Text := ArgbBlend(Off.Text, On_.Text, Progress);
end;

procedure TW11SampleChip.PaintContent(P: TW11Painter);
var
  R, IconR, TextR, CloseR: TRect;
  C: TW11FrameColors;
  CloseState: TW11State;
begin
  R := ClientRect;
  C := ChipColors(BodyState, FCheck.Value);
  W11DrawFrame(P, R, CornerRadius, C);
  Layout(R, IconR, TextR, CloseR);
  if FIcon <> icoNone then
    P.Glyph(FIcon, IconR, Scale(IconSize), C.Text);
  P.Text(CaptionW, TextR, TextFont(txBody), C.Text, whLeft, wvCenter, [wtEllipsis]);
  if FShowClose then
  begin
    { the button's ground under the mouse, in the text's colour faded, so that it shows on the
      standard and on the accent fill alike }
    CloseState := PartState(ClosePart);
    if CloseState = wsHover then
      P.FillEllipse(CloseR, ArgbFade(C.Text, 24))
    else if CloseState = wsPressed then
      P.FillEllipse(CloseR, ArgbFade(C.Text, 40));
    P.Glyph(icoCancel, CloseR, Scale(CloseGlyph), C.Text);
  end;
end;

function TW11SampleChip.PartAt(X, Y: Integer): Integer;
var
  IconR, TextR, CloseR: TRect;
begin
  Layout(ClientRect, IconR, TextR, CloseR);
  if FShowClose and PtInRect(CloseR, Point(X, Y)) then
    Result := ClosePart
  else
    Result := inherited PartAt(X, Y);
end;

procedure TW11SampleChip.PartClick(Part: Integer);
begin
  if Part = ClosePart then
    DoClose
  else
    inherited PartClick(Part);
end;

procedure TW11SampleChip.Click;
begin
  if FCheckable then
    Checked := not FChecked;
  inherited Click;
end;

procedure TW11SampleChip.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if Shift * [ssCtrl, ssAlt] <> [] then Exit;
  case Key of
    VK_SPACE, VK_RETURN:
      begin
        Click;
        Key := 0;
      end;
    VK_DELETE, VK_BACK:
      if FShowClose then
      begin
        DoClose;
        Key := 0;
      end;
  end;
end;

procedure TW11SampleChip.DoClose;
var
  Hide: Boolean;
begin
  Hide := True;
  if Assigned(FOnClose) then
    FOnClose(Self, Hide);
  if Hide then
    Visible := False;
end;

end.
