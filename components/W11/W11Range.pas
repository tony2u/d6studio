{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Range;

{ Controls that show a value between a minimum and a maximum: TW11Slider,
  TW11RangeSelector, TW11RatingControl, TW11ProgressBar and TW11ProgressRing.

  Class tree:

    TW11CustomRange        Min, Max, Position, OnChange; Fraction is Position
    |                      as 0..1. Descendants paint from Fraction.
    +- TW11CustomSlider    a track with thumbs, horizontal or vertical: value to
    |  |                   pixel, PaintTrack, PaintThumb; ThumbCount,
    |  |                   ThumbValue, SetThumbValue, AccentRange.
    |  +- TW11Slider       one thumb.
    |  +- TW11RangeSelector  two: RangeStart and RangeEnd.
    +- TW11RatingControl   stars; StarRect, StarPitch for another size.
    +- TW11CustomProgress  Indeterminate (an animation that loops) and a
       |                   ProgressState (normal, paused, error) that colours
       |                   it. Override PaintProgress.
       +- TW11ProgressBar  a line.
       +- TW11ProgressRing a ring. }

interface

uses Windows, Messages, Classes, Graphics, Controls, W11Paint, W11Theme, W11Visuals, W11Controls;

type
  TW11CustomRange = class(TW11Control)
  private
    FOnChange: TNotifyEvent;
  protected
    FMin, FMax, FPosition: Integer;
    procedure SetMin(Value: Integer);
    procedure SetMax(Value: Integer);
    procedure SetPosition(Value: Integer); virtual;
    { Position changed: OnChange. }
    procedure Changed; virtual;
    { Position as 0 (Min) .. 1 (Max). }
    function Fraction: Single;
    property Min: Integer read FMin write SetMin default 0;
    property Max: Integer read FMax write SetMax default 100;
    property Position: Integer read FPosition write SetPosition default 0;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TW11Orientation = (orHorizontal, orVertical);

  { A track with thumbs that the user drags: the base of the slider and the
    range selector. It maps values to the track (ValueToPixel / PixelToValue,
    a vertical track's minimum at the bottom), draws the track with the part
    between two values in the accent colour (PaintTrack), a thumb
    (PaintThumb) and the ticks; a descendant says which thumb is where
    (ThumbCount, ThumbValue, SetThumbValue). }
  TW11CustomSlider = class(TW11CustomRange)
  private
    FOrientation: TW11Orientation;
    FSmallChange, FLargeChange, FTickFrequency: Integer;
    FDragThumb: Integer;
    procedure SetOrientation(Value: TW11Orientation);
    procedure SetTickFrequency(Value: Integer);
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PaintContent(P: TW11Painter); override;
    function FocusRect: TRect; override;

    { ---- for descendants ---- }

    { The number of thumbs. }
    function ThumbCount: Integer; virtual; abstract;
    function ThumbValue(I: Integer): Integer; virtual; abstract;
    procedure SetThumbValue(I, Value: Integer); virtual; abstract;
    { The thumb the keys move (the focused one). }
    function KeyThumb: Integer; virtual;
    { The values between which the track is in the accent colour. }
    procedure AccentRange(out FromValue, ToValue: Integer); virtual; abstract;
    { The track's rectangle: where the thumbs' centres move. }
    function TrackRect: TRect; virtual;
    function ValueToPixel(Value: Integer): Integer;
    function PixelToValue(X, Y: Integer): Integer;
    { The thumb nearest to (X, Y). }
    function ThumbAt(X, Y: Integer): Integer;
    procedure PaintTrack(P: TW11Painter); virtual;
    procedure PaintThumb(P: TW11Painter; I: Integer); virtual;
    property LargeChange: Integer read FLargeChange write FLargeChange default 10;
    property Orientation: TW11Orientation read FOrientation write SetOrientation default orHorizontal;
    property SmallChange: Integer read FSmallChange write FSmallChange default 1;
    { A tick beside the track every TickFrequency units; 0: none. }
    property TickFrequency: Integer read FTickFrequency write SetTickFrequency default 0;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TW11Slider = class(TW11CustomSlider)
  protected
    function ThumbCount: Integer; override;
    function ThumbValue(I: Integer): Integer; override;
    procedure SetThumbValue(I, Value: Integer); override;
    procedure AccentRange(out FromValue, ToValue: Integer); override;
  published
    property LargeChange;
    property Max;
    property Min;
    property Orientation;
    property Position;
    property SmallChange;
    property TabOrder;
    property TabStop default True;
    property TickFrequency;
    property OnChange;
    property OnKeyDown;
  end;

  { The Windows Community Toolkit's RangeSelector: two thumbs, RangeStart and
    RangeEnd, between Min and Max; the track between them in the accent colour.
    Tab moves the keys' thumb from one to the other. }
  TW11RangeSelector = class(TW11CustomSlider)
  private
    FRangeStart, FRangeEnd: Integer;
    FKeyThumb: Integer;
    procedure SetRangeStart(Value: Integer);
    procedure SetRangeEnd(Value: Integer);
  protected
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function ThumbCount: Integer; override;
    function ThumbValue(I: Integer): Integer; override;
    procedure SetThumbValue(I, Value: Integer); override;
    function KeyThumb: Integer; override;
    procedure AccentRange(out FromValue, ToValue: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property LargeChange;
    property Max;
    property Min;
    property Orientation;
    property RangeEnd: Integer read FRangeEnd write SetRangeEnd default 100;
    property RangeStart: Integer read FRangeStart write SetRangeStart default 0;
    property SmallChange;
    property TabOrder;
    property TabStop default True;
    property TickFrequency;
    property OnChange;
  end;
  TW11ProgressState = (wpNormal, wpPaused, wpError);

  TW11CustomProgress = class(TW11CustomRange)
  private
    FIndeterminate: Boolean;
    FProgressState: TW11ProgressState;
    FAnim: TW11Animation;
    procedure SetIndeterminate(Value: Boolean);
    procedure SetProgressState(Value: TW11ProgressState);
  protected
    procedure Loaded; override;
    procedure PaintContent(P: TW11Painter); override;
    { The indicator's colour for ProgressState. }
    function IndicatorColor: TW11Color;
    { Draws the progress; Phase 0..1 loops while Indeterminate. }
    procedure PaintProgress(P: TW11Painter; Phase: Single); virtual; abstract;
    { The loop's period in milliseconds. }
    function LoopPeriod: Cardinal; virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property Indeterminate: Boolean read FIndeterminate write SetIndeterminate default False;
    property Max;
    property Min;
    property Position;
    property ProgressState: TW11ProgressState read FProgressState write SetProgressState default wpNormal;
    property OnChange;
  end;

  TW11ProgressBar = class(TW11CustomProgress)
  protected
    procedure PaintProgress(P: TW11Painter; Phase: Single); override;
    function LoopPeriod: Cardinal; override;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TW11ProgressRing = class(TW11CustomProgress)
  protected
    procedure PaintProgress(P: TW11Painter; Phase: Single); override;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  { WinUI's RatingControl: MaxRating stars, Value of them filled in the accent
    colour; the mouse previews a value, a click sets it (on the same value
    again it clears it when IsClearEnabled); PlaceholderValue shows greyed while
    there is no value; Caption after the stars. Its Min is 0, its Max
    MaxRating. }
  TW11RatingControl = class(TW11CustomRange)
  private
    FIsReadOnly: Boolean;
    FIsClearEnabled: Boolean;
    FPlaceholderValue: Integer;
    procedure SetPlaceholderValue(Value: Integer);
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure PaintContent(P: TW11Painter); override;
    { Star I's rectangle (I from 1). }
    function StarRect(I: Integer): TRect;
    { The stars' pitch at 96 DPI. }
    function StarPitch: Integer; virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property Caption;
    property IsClearEnabled: Boolean read FIsClearEnabled write FIsClearEnabled default True;
    property IsReadOnly: Boolean read FIsReadOnly write FIsReadOnly default False;
    property MaxRating: Integer read FMax write SetMax default 5;
    property PlaceholderValue: Integer read FPlaceholderValue write SetPlaceholderValue default 0;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property Value: Integer read FPosition write SetPosition default 0;
    property OnChange;
  end;
implementation

{ ---- TW11CustomRange ---- }

constructor TW11CustomRange.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FMax := 100;
end;

procedure TW11CustomRange.SetMin(Value: Integer);
begin
  FMin := Value;
  if FMax < FMin then FMax := FMin;
  SetPosition(FPosition);
  Invalidate;
end;

procedure TW11CustomRange.SetMax(Value: Integer);
begin
  FMax := Value;
  if FMin > FMax then FMin := FMax;
  SetPosition(FPosition);
  Invalidate;
end;

procedure TW11CustomRange.SetPosition(Value: Integer);
begin
  if not (csLoading in ComponentState) then
  begin
    if Value < FMin then Value := FMin;
    if Value > FMax then Value := FMax;
  end;
  if Value = FPosition then Exit;
  FPosition := Value;
  Invalidate;
  if not (csLoading in ComponentState) then
    Changed;
end;

procedure TW11CustomRange.Changed;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

function TW11CustomRange.Fraction: Single;
begin
  if FMax <= FMin then
    Result := 0
  else
    Result := (FPosition - FMin) / (FMax - FMin);
  if Result < 0 then Result := 0;
  if Result > 1 then Result := 1;
end;

{ ---- TW11CustomSlider ---- }

constructor TW11CustomSlider.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 200;
  Height := 32;
  TabStop := True;
  FSmallChange := 1;
  FLargeChange := 10;
  FDragThumb := -1;
end;

procedure TW11CustomSlider.SetOrientation(Value: TW11Orientation);
begin
  if Value = FOrientation then Exit;
  FOrientation := Value;
  { a slider turned keeps its proportions: width and height swap in the designer }
  if not (csLoading in ComponentState) then
    SetBounds(Left, Top, Height, Width);
  Invalidate;
end;

procedure TW11CustomSlider.SetTickFrequency(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FTickFrequency := Value;
  Invalidate;
end;

procedure TW11CustomSlider.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  Msg.Result := Msg.Result or DLGC_WANTARROWS;
end;

function TW11CustomSlider.TrackRect: TRect;
var
  Pad, C: Integer;
begin
  Pad := Scale(10);
  if FOrientation = orVertical then
  begin
    C := ClientWidth div 2;
    Result := Rect(C - Scale(2), Pad, C + Scale(2), ClientHeight - Pad);
  end
  else
  begin
    C := ClientHeight div 2;
    Result := Rect(Pad, C - Scale(2), ClientWidth - Pad, C + Scale(2));
  end;
end;

function TW11CustomSlider.FocusRect: TRect;
begin
  Result := ClientRect;
end;

function TW11CustomSlider.KeyThumb: Integer;
begin
  Result := 0;
end;

function TW11CustomSlider.ValueToPixel(Value: Integer): Integer;
var
  R: TRect;
  F: Single;
begin
  R := TrackRect;
  if Max <= Min then F := 0 else F := (Value - Min) / (Max - Min);
  if FOrientation = orVertical then
    Result := R.Bottom - Round((R.Bottom - R.Top) * F)
  else
    Result := R.Left + Round((R.Right - R.Left) * F);
end;

function TW11CustomSlider.PixelToValue(X, Y: Integer): Integer;
var
  R: TRect;
  F: Single;
begin
  R := TrackRect;
  if FOrientation = orVertical then
  begin
    if R.Bottom <= R.Top then F := 0 else F := (R.Bottom - Y) / (R.Bottom - R.Top);
  end
  else if R.Right <= R.Left then
    F := 0
  else
    F := (X - R.Left) / (R.Right - R.Left);
  Result := Min + Round(F * (Max - Min));
end;

function TW11CustomSlider.ThumbAt(X, Y: Integer): Integer;
var
  I, D, Best, A: Integer;
begin
  Result := 0;
  Best := MaxInt;
  if FOrientation = orVertical then A := Y else A := X;
  for I := 0 to ThumbCount - 1 do
  begin
    D := Abs(ValueToPixel(ThumbValue(I)) - A);
    { of two thumbs on one place, the one that can move towards the mouse }
    if (D < Best) or ((D = Best) and (A > ValueToPixel(ThumbValue(I))) = (FOrientation = orHorizontal)) then
    begin
      Best := D;
      Result := I;
    end;
  end;
end;

function TW11CustomSlider.PartAt(X, Y: Integer): Integer;
begin
  if PtInRect(ClientRect, Point(X, Y)) then
    Result := MakePart(ThumbAt(X, Y), 0)
  else
    Result := W11NoPart;
end;

procedure TW11CustomSlider.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if (Button = mbLeft) and Enabled then
  begin
    FDragThumb := ThumbAt(X, Y);
    SetThumbValue(FDragThumb, PixelToValue(X, Y));
  end;
end;

procedure TW11CustomSlider.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if (FDragThumb >= 0) and (ssLeft in Shift) then
    SetThumbValue(FDragThumb, PixelToValue(X, Y));
end;

procedure TW11CustomSlider.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FDragThumb := -1;
  inherited MouseUp(Button, Shift, X, Y);
end;

procedure TW11CustomSlider.KeyDown(var Key: Word; Shift: TShiftState);
var
  I: Integer;
begin
  inherited KeyDown(Key, Shift);
  I := KeyThumb;
  case Key of
    VK_LEFT, VK_DOWN: SetThumbValue(I, ThumbValue(I) - FSmallChange);
    VK_RIGHT, VK_UP: SetThumbValue(I, ThumbValue(I) + FSmallChange);
    VK_PRIOR: SetThumbValue(I, ThumbValue(I) + FLargeChange);
    VK_NEXT: SetThumbValue(I, ThumbValue(I) - FLargeChange);
    VK_HOME: SetThumbValue(I, Min);
    VK_END: SetThumbValue(I, Max);
  else
    Exit;
  end;
  Key := 0;
end;

function TW11CustomSlider.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
var
  I: Integer;
begin
  Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
  if not Result then
  begin
    I := KeyThumb;
    if WheelDelta > 0 then
      SetThumbValue(I, ThumbValue(I) + FSmallChange)
    else
      SetThumbValue(I, ThumbValue(I) - FSmallChange);
    Result := True;
  end;
end;

procedure TW11CustomSlider.PaintTrack(P: TW11Painter);
var
  Pal: PW11Palette;
  R, Done: TRect;
  A, B, I, Steps, T: Integer;
  Track, Accent: TW11Color;
begin
  Pal := Palette;
  if Enabled then
  begin
    Track := Pal.ControlStrongFill;
    Accent := Pal.Accent;
  end
  else
  begin
    Track := Pal.ControlStrongFillDisabled;
    Accent := Pal.AccentDisabled;
  end;
  R := TrackRect;
  P.FillRoundRect(R, ScaleF(2), Track);
  AccentRange(A, B);
  Done := R;
  if FOrientation = orVertical then
  begin
    Done.Top := ValueToPixel(B);
    Done.Bottom := ValueToPixel(A);
  end
  else
  begin
    Done.Left := ValueToPixel(A);
    Done.Right := ValueToPixel(B);
  end;
  P.FillRoundRect(Done, ScaleF(2), Accent);
  if (FTickFrequency > 0) and (Max > Min) then
  begin
    Steps := (Max - Min) div FTickFrequency;
    for I := 0 to Steps do
    begin
      T := ValueToPixel(Min + I * FTickFrequency);
      if FOrientation = orVertical then
        P.Line(R.Right + Scale(6), T, R.Right + Scale(10), T, 1, Pal.ControlStrongFill)
      else
        P.Line(T, R.Bottom + Scale(6), T, R.Bottom + Scale(10), 1, Pal.ControlStrongFill);
    end;
  end;
end;

procedure TW11CustomSlider.PaintThumb(P: TW11Painter; I: Integer);
var
  Pal: PW11Palette;
  R: TRect;
  CX, CY, Inner: Single;
  S: TW11State;
begin
  Pal := Palette;
  R := TrackRect;
  if FOrientation = orVertical then
  begin
    CX := (R.Left + R.Right) / 2;
    CY := ValueToPixel(ThumbValue(I));
  end
  else
  begin
    CX := ValueToPixel(ThumbValue(I));
    CY := (R.Top + R.Bottom) / 2;
  end;
  { a solid circle with the elevation border, an accent dot inside that grows under the mouse }
  P.FillEllipseF(CX, CY, ScaleF(10), Pal.ControlSolidFill);
  P.StrokeEllipse(Rect(Round(CX) - Scale(10), Round(CY) - Scale(10), Round(CX) + Scale(10),
    Round(CY) + Scale(10)), 1, Pal.ControlStroke);
  S := PartState(MakePart(I, 0));
  case S of
    wsHover: Inner := 7;
    wsPressed: Inner := 5;
  else
    Inner := 6;
  end;
  if S = wsDisabled then
    P.FillEllipseF(CX, CY, ScaleF(Inner), Pal.AccentDisabled)
  else
    P.FillEllipseF(CX, CY, ScaleF(Inner), Pal.Accent);
end;

procedure TW11CustomSlider.PaintContent(P: TW11Painter);
var
  I: Integer;
begin
  PaintTrack(P);
  for I := 0 to ThumbCount - 1 do
    PaintThumb(P, I);
end;

{ ---- TW11Slider ---- }

function TW11Slider.ThumbCount: Integer;
begin
  Result := 1;
end;

function TW11Slider.ThumbValue(I: Integer): Integer;
begin
  Result := Position;
end;

procedure TW11Slider.SetThumbValue(I, Value: Integer);
begin
  Position := Value;
end;

procedure TW11Slider.AccentRange(out FromValue, ToValue: Integer);
begin
  FromValue := Min;
  ToValue := Position;
end;

{ ---- TW11RangeSelector ---- }

constructor TW11RangeSelector.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FRangeEnd := 100;
end;

function TW11RangeSelector.ThumbCount: Integer;
begin
  Result := 2;
end;

function TW11RangeSelector.ThumbValue(I: Integer): Integer;
begin
  if I = 0 then Result := FRangeStart else Result := FRangeEnd;
end;

procedure TW11RangeSelector.SetThumbValue(I, Value: Integer);
begin
  if I = 0 then SetRangeStart(Value) else SetRangeEnd(Value);
end;

function TW11RangeSelector.KeyThumb: Integer;
begin
  Result := FKeyThumb;
end;

procedure TW11RangeSelector.AccentRange(out FromValue, ToValue: Integer);
begin
  FromValue := FRangeStart;
  ToValue := FRangeEnd;
end;

procedure TW11RangeSelector.SetRangeStart(Value: Integer);
begin
  if not (csLoading in ComponentState) then
  begin
    if Value < Min then Value := Min;
    if Value > FRangeEnd then Value := FRangeEnd;
  end;
  if Value = FRangeStart then Exit;
  FRangeStart := Value;
  Invalidate;
  if not (csLoading in ComponentState) then Changed;
end;

procedure TW11RangeSelector.SetRangeEnd(Value: Integer);
begin
  if not (csLoading in ComponentState) then
  begin
    if Value > Max then Value := Max;
    if Value < FRangeStart then Value := FRangeStart;
  end;
  if Value = FRangeEnd then Exit;
  FRangeEnd := Value;
  Invalidate;
  if not (csLoading in ComponentState) then Changed;
end;

procedure TW11RangeSelector.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { Shift+arrows move the other thumb }
  if ssShift in Shift then FKeyThumb := 1 else FKeyThumb := 0;
  inherited KeyDown(Key, Shift);
end;
{ ---- TW11CustomProgress ---- }

constructor TW11CustomProgress.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TabStop := False;
  FAnim := TW11Animation.Create(Self);
end;

procedure TW11CustomProgress.Loaded;
begin
  inherited Loaded;
  if FIndeterminate then
    FAnim.Loop(LoopPeriod);
end;

function TW11CustomProgress.LoopPeriod: Cardinal;
begin
  Result := 1500;
end;

procedure TW11CustomProgress.SetIndeterminate(Value: Boolean);
begin
  if Value = FIndeterminate then Exit;
  FIndeterminate := Value;
  if csLoading in ComponentState then Exit;
  if Value then FAnim.Loop(LoopPeriod) else FAnim.Stop;
  Invalidate;
end;

procedure TW11CustomProgress.SetProgressState(Value: TW11ProgressState);
begin
  FProgressState := Value;
  Invalidate;
end;

function TW11CustomProgress.IndicatorColor: TW11Color;
begin
  if not Enabled then
    Result := Palette.AccentDisabled
  else
    case FProgressState of
      wpPaused: Result := Palette.CautionIcon;
      wpError: Result := Palette.CriticalIcon;
    else
      Result := Palette.Accent;
    end;
end;

procedure TW11CustomProgress.PaintContent(P: TW11Painter);
begin
  if FIndeterminate then
    PaintProgress(P, FAnim.Value)
  else
    PaintProgress(P, 0);
end;

{ ---- TW11ProgressBar ---- }

constructor TW11ProgressBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 200;
  Height := 8;
end;

function TW11ProgressBar.LoopPeriod: Cardinal;
begin
  Result := 2000;
end;

procedure TW11ProgressBar.PaintProgress(P: TW11Painter; Phase: Single);
var
  CY, H, W, X0, X1, Len: Single;
begin
  CY := ClientHeight / 2;
  H := ScaleF(3);
  W := ClientWidth;
  { the track: a 1 px line }
  P.Line(0, CY, W, CY, ScaleF(1), Palette.ControlStrongStroke);
  if Indeterminate and (ProgressState = wpNormal) then
  begin
    { a segment of 40 % that runs from left to right }
    Len := W * 0.4;
    X0 := -Len + (W + Len) * Phase;
    X1 := X0 + Len;
    if X0 < 0 then X0 := 0;
    if X1 > W then X1 := W;
  end
  else
  begin
    X0 := 0;
    if Indeterminate then X1 := W else X1 := W * Fraction;
  end;
  if X1 > X0 then
    P.FillRoundRect(Rect(Round(X0), Round(CY - H / 2), Round(X1), Round(CY + H / 2)), H / 2,
      IndicatorColor);
end;

{ ---- TW11ProgressRing ---- }

constructor TW11ProgressRing.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 32;
  Height := 32;
end;

procedure TW11ProgressRing.PaintProgress(P: TW11Painter; Phase: Single);
var
  R: TRect;
  D: Integer;
  Thick, Sweep, Start: Single;
begin
  D := ClientWidth;
  if ClientHeight < D then D := ClientHeight;
  R := Rect((ClientWidth - D) div 2, (ClientHeight - D) div 2, (ClientWidth + D) div 2,
    (ClientHeight + D) div 2);
  Thick := D / 8;
  if Indeterminate then
  begin
    { an arc that turns, growing and shrinking }
    Start := Phase * 720 - 90;
    Sweep := 30 + 240 * Sin(Phase * Pi);
    P.StrokeArc(R, Start, Sweep, Thick, IndicatorColor);
  end
  else
  begin
    P.StrokeEllipse(R, Thick, Palette.ControlStrongStroke);
    P.StrokeArc(R, -90, 360 * Fraction, Thick, IndicatorColor);
  end;
end;

{ ---- TW11RatingControl ---- }

constructor TW11RatingControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csSetCaption];
  FMax := 5;
  FIsClearEnabled := True;
  Width := 180;
  Height := 32;
  TabStop := True;
end;

procedure TW11RatingControl.SetPlaceholderValue(Value: Integer);
begin
  FPlaceholderValue := Value;
  Invalidate;
end;

procedure TW11RatingControl.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  Msg.Result := Msg.Result or DLGC_WANTARROWS;
end;

function TW11RatingControl.StarPitch: Integer;
begin
  Result := 24;
end;

function TW11RatingControl.StarRect(I: Integer): TRect;
var
  X: Integer;
begin
  X := Scale(StarPitch) * (I - 1);
  Result := Rect(X, 0, X + Scale(StarPitch), ClientHeight);
end;

function TW11RatingControl.PartAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  Result := W11NoPart;
  if FIsReadOnly then Exit;
  for I := 1 to FMax do
    if PtInRect(StarRect(I), Point(X, Y)) then
    begin
      Result := MakePart(I - 1, 0);
      Exit;
    end;
end;

procedure TW11RatingControl.PartClick(Part: Integer);
var
  V: Integer;
begin
  V := PartIndex(Part) + 1;
  if (V = FPosition) and FIsClearEnabled then
    V := 0;
  Position := V;
end;

procedure TW11RatingControl.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if FIsReadOnly then Exit;
  case Key of
    VK_LEFT, VK_DOWN: Position := FPosition - 1;
    VK_RIGHT, VK_UP: Position := FPosition + 1;
    VK_HOME: Position := 0;
    VK_END: Position := FMax;
  else
    Exit;
  end;
  Key := 0;
end;

procedure TW11RatingControl.PaintContent(P: TW11Painter);
var
  Pal: PW11Palette;
  I, Shown: Integer;
  Color, Empty: TW11Color;
  Preview: Boolean;
  R: TRect;
begin
  Pal := Palette;
  { the value under the mouse previews; else the value; else the placeholder, greyed }
  Preview := (HotPart <> W11NoPart) and Enabled;
  if Preview then
    Shown := PartIndex(HotPart) + 1
  else if FPosition > 0 then
    Shown := FPosition
  else
    Shown := FPlaceholderValue;
  if not Enabled then
    Color := Pal.AccentDisabled
  else if (FPosition = 0) and not Preview then
    Color := Pal.TextSecondary
  else
    Color := Pal.Accent;
  Empty := Pal.TextSecondary;
  for I := 1 to FMax do
  begin
    R := StarRect(I);
    if I <= Shown then
      P.Glyph(icoFavoriteFill, R, Scale(20), Color)
    else
      P.Glyph(icoFavorite, R, Scale(20), Empty);
  end;
  if Caption <> '' then
  begin
    R := Rect(StarRect(FMax).Right + Scale(8), 0, ClientWidth, ClientHeight);
    P.Text(CaptionW, R, TextFont(txBody), W11TextColor(Pal^, BodyState), whLeft, wvCenter, [wtEllipsis]);
  end;
end;

end.
