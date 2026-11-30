{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Metrics;

{ Figures at a glance: TW11MetricTile and TW11HeatMap.

  Class tree, and what to override:

    TW11MetricTile         (a TW11Card) a KPI card: Caption, a big Value, the
                           Change since before as an arrow and a percentage in
                           green or red (GoodWhenLower turns them round), a
                           sparkline under them - a TW11Sparkline of W11Charts
                           that the tile holds and places (Sparkline), so the
                           sparkline is drawn by the charts' own code.
                           ChangeColor, ChangeText, LayoutSparkline, or
                           PaintContent for another arrangement.
    TW11HeatMap            a calendar heat map: Weeks columns of days as small
                           squares, a row per weekday from the locale's first
                           day, shaded in five steps of the accent colour by
                           the value of the day (SetValue), the months above,
                           some weekdays at the left, a Less ... More legend;
                           the day under the mouse is ringed, its value and
                           date in the hint, OnDayClick. Level, LevelColor,
                           PaintCell, PaintLabels, PaintLegend for another
                           look. }

interface

uses Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, W11Paint, W11Theme, W11Visuals,
  W11Controls, W11Containers, W11Charts, W11Pickers;

type
  TW11MetricTile = class(TW11Card)
  private
    FValue: string;
    FChange: Double;
    FShowChange: Boolean;
    FGoodWhenLower: Boolean;
    FSpark: TW11Sparkline;
    procedure SetValue(const Value: string);
    procedure SetChange(Value: Double);
    procedure SetShowChange(Value: Boolean);
    procedure SetGoodWhenLower(Value: Boolean);
    function GetData: string;
    procedure SetData(const Value: string);
    function GetSparkKind: TW11ChartKind;
    procedure SetSparkKind(Value: TW11ChartKind);
    function GetSparkColor: TColor;
    procedure SetSparkColor(Value: TColor);
  protected
    procedure Resize; override;
    procedure PaintContent(P: TW11Painter); override;
    { The colour of the change: green when it is good, red when it is bad,
      secondary text for none. }
    function ChangeColor: TW11Color; virtual;
    { The change as text: '+12.5 %'. }
    function ChangeText: WideString; virtual;
    { Places the sparkline at the foot of the content area (hidden without
      Data). }
    procedure LayoutSparkline; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    { The sparkline the tile holds (its Data, Kind and Color are the tile's). }
    property Sparkline: TW11Sparkline read FSpark;
  published
    property Caption;
    { The change in percent since before; positive is up. }
    property Change: Double read FChange write SetChange;
    { The sparkline's values: "3, 5.5, 2"; empty: no sparkline. }
    property Data: string read GetData write SetData;
    { Lower is better (costs, errors): a fall shows green, a rise red. }
    property GoodWhenLower: Boolean read FGoodWhenLower write SetGoodWhenLower default False;
    property ShowChange: Boolean read FShowChange write SetShowChange default True;
    property SparkColor: TColor read GetSparkColor write SetSparkColor default clDefault;
    property SparkKind: TW11ChartKind read GetSparkKind write SetSparkKind default ckArea;
    property SystemFont;
    { The figure as it is shown ('1,284', '98.2 %', '3.4 s'). }
    property Value: string read FValue write SetValue;
    property OnClick;
  end;

  TW11HeatMapDayEvent = procedure(Sender: TObject; Date: TDateTime; Value: Double) of object;

  TW11HeatMap = class(TW11Control)
  private
    FDays: array of Integer;
    FValues: array of Double;
    FEndDate: TDateTime;
    FWeeks: Integer;
    FFirstDayOfWeek: TW11FirstDayOfWeek;
    FMaxValue: Double;
    FShowLabels: Boolean;
    FShowLegend: Boolean;
    FOnDayClick: TW11HeatMapDayEvent;
    FOrigin: TPoint;
    FOriginKey: Integer;
    procedure SetEndDate(Value: TDateTime);
    procedure SetWeeks(Value: Integer);
    procedure SetFirstDayOfWeek(Value: TW11FirstDayOfWeek);
    procedure SetMaxValue(Value: Double);
    procedure SetShowLabels(Value: Boolean);
    procedure SetShowLegend(Value: Boolean);
    function Find(Day: Integer; out Index: Integer): Boolean;
    procedure CMHintShow(var Msg: TCMHintShow); message CM_HINTSHOW;
  protected
    function CanAutoSize(var NewWidth, NewHeight: Integer): Boolean; override;
    procedure PaintContent(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    { The first day of the week: 0 Sunday .. 6 Saturday (the locale's for
      fdLocale). }
    function FirstWeekday: Integer;
    { The day (a TDateTime's whole part) of the first cell: the first day of the
      week Weeks - 1 weeks before the one of EndDate. }
    function FirstDay: Integer;
    { The last day shown: EndDate, today when it is 0. }
    function LastDay: Integer;
    { A cell's side and the gap between cells, in pixels. }
    function CellSize: Integer; virtual;
    function CellGap: Integer; virtual;
    { The top left corner of the first cell: right of the weekday labels,
      under the month labels. }
    function GridOrigin: TPoint;
    { The cell of day Index (0: FirstDay), by week (column) and weekday (row). }
    function CellRect(Index: Integer): TRect;
    { The level of Value: 0 (none) .. 4, against MaxValue or the largest value
      shown. }
    function Level(Value, Top: Double): Integer; virtual;
    { The colour of a level: the theme's quiet fill for 0, the accent in four
      strengths. }
    function LevelColor(ALevel: Integer): TW11Color; virtual;
    { Draws a day's cell. }
    procedure PaintCell(P: TW11Painter; const R: TRect; ALevel: Integer; State: TW11State); virtual;
    { The months above the columns and some weekdays at the left of the rows. }
    procedure PaintLabels(P: TW11Painter); virtual;
    { Less, the five levels, More: at the bottom right. }
    procedure PaintLegend(P: TW11Painter); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetValue(Date: TDateTime; Value: Double);
    { The value of a day; 0 when it has none. }
    function ValueOf(Date: TDateTime): Double;
    procedure Clear;
  published
    property AutoSize default True;
    { The last day shown, in the last column; 0: today. }
    property EndDate: TDateTime read FEndDate write SetEndDate;
    property FirstDayOfWeek: TW11FirstDayOfWeek read FFirstDayOfWeek write SetFirstDayOfWeek default fdLocale;
    { The value of the darkest level; 0: the largest value shown. }
    property MaxValue: Double read FMaxValue write SetMaxValue;
    property ShowHint default True;
    property ShowLabels: Boolean read FShowLabels write SetShowLabels default True;
    property ShowLegend: Boolean read FShowLegend write SetShowLegend default True;
    property SystemFont;
    property Weeks: Integer read FWeeks write SetWeeks default 53;
    property OnDayClick: TW11HeatMapDayEvent read FOnDayClick write FOnDayClick;
  end;

implementation

uses Utf8Mode;

resourcestring
  SHeatLess = 'Less';
  SHeatMore = 'More';
  SHeatNoValue = 'No value';

{ ---- TW11MetricTile ---- }

constructor TW11MetricTile.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FShowChange := True;
  FSpark := TW11Sparkline.Create(Self);
  FSpark.Kind := ckArea;
  FSpark.Visible := False;
  FSpark.Parent := Self;
  Width := 220;
  Height := 150;
end;

procedure TW11MetricTile.SetValue(const Value: string);
begin
  FValue := Value;
  Invalidate;
end;

procedure TW11MetricTile.SetChange(Value: Double);
begin
  FChange := Value;
  Invalidate;
end;

procedure TW11MetricTile.SetShowChange(Value: Boolean);
begin
  FShowChange := Value;
  Invalidate;
end;

procedure TW11MetricTile.SetGoodWhenLower(Value: Boolean);
begin
  FGoodWhenLower := Value;
  Invalidate;
end;

function TW11MetricTile.GetData: string;
begin
  Result := FSpark.Data;
end;

procedure TW11MetricTile.SetData(const Value: string);
begin
  FSpark.Data := Value;
  LayoutSparkline;
end;

function TW11MetricTile.GetSparkKind: TW11ChartKind;
begin
  Result := FSpark.Kind;
end;

procedure TW11MetricTile.SetSparkKind(Value: TW11ChartKind);
begin
  FSpark.Kind := Value;
end;

function TW11MetricTile.GetSparkColor: TColor;
begin
  Result := FSpark.Color;
end;

procedure TW11MetricTile.SetSparkColor(Value: TColor);
begin
  FSpark.Color := Value;
end;

procedure TW11MetricTile.Resize;
begin
  inherited Resize;
  LayoutSparkline;
end;

procedure TW11MetricTile.LayoutSparkline;
var
  R: TRect;
  H: Integer;
begin
  if FSpark = nil then Exit;
  R := ContentRect;
  InflateRect(R, -Scale(16), -Scale(12));
  H := Scale(36);
  FSpark.Visible := (FSpark.Data <> '') and (R.Bottom - R.Top > H + Scale(80));
  FSpark.SetBounds(R.Left - Scale(4), R.Bottom - H, R.Right - R.Left + Scale(8), H);
end;

function TW11MetricTile.ChangeColor: TW11Color;
begin
  if FChange = 0 then
    Result := Palette.TextSecondary
  else if (FChange > 0) <> FGoodWhenLower then
    Result := Palette.SuccessIcon
  else
    Result := Palette.CriticalIcon;
end;

function TW11MetricTile.ChangeText: WideString;
begin
  if FChange > 0 then
    Result := W11Wide('+' + FormatFloat('0.#', FChange) + ' %')
  else
    Result := W11Wide(FormatFloat('0.#', FChange) + ' %');
end;

procedure TW11MetricTile.PaintContent(P: TW11Painter);
var
  R: TRect;
  F: TW11FontSpec;
  Y, X: Integer;
  C: TW11Color;
  Arrow: TW11Icon;
begin
  R := ContentRect;
  InflateRect(R, -Scale(16), -Scale(12));
  Y := R.Top;
  { the caption, the figure, the change }
  F := TextFont(txBody);
  P.Text(CaptionW, Rect(R.Left, Y, R.Right, Y + F.Height * 4 div 3), F, Palette.TextSecondary, whLeft, wvCenter,
    [wtEllipsis]);
  Inc(Y, F.Height * 4 div 3 + Scale(2));
  F := TextFont(txTitle);
  P.Text(W11Wide(FValue), Rect(R.Left, Y, R.Right, Y + F.Height * 4 div 3), F, Palette.TextPrimary, whLeft,
    wvCenter, [wtEllipsis]);
  Inc(Y, F.Height * 4 div 3 + Scale(2));
  if FShowChange then
  begin
    C := ChangeColor;
    X := R.Left;
    if FChange <> 0 then
    begin
      if FChange > 0 then Arrow := icoUp else Arrow := icoDown;
      P.Glyph(Arrow, Rect(X, Y, X + Scale(14), Y + Scale(20)), Scale(12), C);
      Inc(X, Scale(18));
    end;
    P.Text(ChangeText, Rect(X, Y, R.Right, Y + Scale(20)), TextFont(txBodyStrong), C, whLeft, wvCenter,
      [wtEllipsis]);
  end;
end;

{ ---- TW11HeatMap ---- }

constructor TW11HeatMap.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FWeeks := 53;
  FShowLabels := True;
  FShowLegend := True;
  TabStop := False;
  ShowHint := True;
  Width := 760;
  Height := 140;
  AutoSize := True;
end;

function TW11HeatMap.Find(Day: Integer; out Index: Integer): Boolean;
var
  Lo, Hi, M: Integer;
begin
  { binary search in the days, kept in order }
  Lo := 0;
  Hi := High(FDays);
  while Lo <= Hi do
  begin
    M := (Lo + Hi) div 2;
    if FDays[M] = Day then
    begin
      Index := M;
      Result := True;
      Exit;
    end;
    if FDays[M] < Day then Lo := M + 1 else Hi := M - 1;
  end;
  Index := Lo;
  Result := False;
end;

procedure TW11HeatMap.SetValue(Date: TDateTime; Value: Double);
var
  I, J, N: Integer;
begin
  if not Find(Trunc(Date), I) then
  begin
    N := Length(FDays);
    SetLength(FDays, N + 1);
    SetLength(FValues, N + 1);
    for J := N downto I + 1 do
    begin
      FDays[J] := FDays[J - 1];
      FValues[J] := FValues[J - 1];
    end;
    FDays[I] := Trunc(Date);
  end;
  FValues[I] := Value;
  Invalidate;
end;

function TW11HeatMap.ValueOf(Date: TDateTime): Double;
var
  I: Integer;
begin
  if Find(Trunc(Date), I) then Result := FValues[I] else Result := 0;
end;

procedure TW11HeatMap.Clear;
begin
  FDays := nil;
  FValues := nil;
  Invalidate;
end;

procedure TW11HeatMap.SetEndDate(Value: TDateTime);
begin
  FEndDate := Value;
  Invalidate;
end;

procedure TW11HeatMap.SetWeeks(Value: Integer);
begin
  if Value < 1 then Value := 1;
  if Value > 260 then Value := 260;
  FWeeks := Value;
  AdjustSize;
  Invalidate;
end;

procedure TW11HeatMap.SetFirstDayOfWeek(Value: TW11FirstDayOfWeek);
begin
  FFirstDayOfWeek := Value;
  AdjustSize;
  Invalidate;
end;

procedure TW11HeatMap.SetMaxValue(Value: Double);
begin
  if Value < 0 then Value := 0;
  FMaxValue := Value;
  Invalidate;
end;

procedure TW11HeatMap.SetShowLabels(Value: Boolean);
begin
  FShowLabels := Value;
  AdjustSize;
  Invalidate;
end;

procedure TW11HeatMap.SetShowLegend(Value: Boolean);
begin
  FShowLegend := Value;
  AdjustSize;
  Invalidate;
end;

function TW11HeatMap.FirstWeekday: Integer;
begin
  if FFirstDayOfWeek <> fdLocale then
    Result := Ord(FFirstDayOfWeek) - 1
  else
    Result := W11LocaleFirstDay;
end;

function TW11HeatMap.LastDay: Integer;
begin
  if FEndDate = 0 then Result := Trunc(Date) else Result := Trunc(FEndDate);
end;

function TW11HeatMap.FirstDay: Integer;
var
  L: Integer;
begin
  L := LastDay;
  { the first day of the week of the last day, then whole weeks back }
  Result := L - (DayOfWeek(L) - 1 - FirstWeekday + 7) mod 7 - (FWeeks - 1) * 7;
end;

function TW11HeatMap.CellSize: Integer;
begin
  Result := Scale(11);
end;

function TW11HeatMap.CellGap: Integer;
begin
  Result := Scale(3);
end;

function TW11HeatMap.GridOrigin: TPoint;
var
  F: TW11FontSpec;
  I, W, Key: Integer;
begin
  Result := Point(0, 0);
  if not FShowLabels then Exit;
  F := TextFont(txCaption);
  { measured once for the labels' font and first weekday: every cell asks }
  Key := F.Height * 100 + FirstWeekday + 1;
  if Key = FOriginKey then
  begin
    Result := FOrigin;
    Exit;
  end;
  { room for the widest weekday label at the left, a line of month labels above }
  W := 0;
  for I := 1 to 5 do
    if Odd(I) and (W11TextExtent(W11FormatDate(FirstDay + I, 0, 'ddd'), F).cx > W) then
      W := W11TextExtent(W11FormatDate(FirstDay + I, 0, 'ddd'), F).cx;
  Result := Point(W + Scale(8), F.Height + Scale(6));
  FOrigin := Result;
  FOriginKey := Key;
end;

function TW11HeatMap.CellRect(Index: Integer): TRect;
var
  O: TPoint;
  X, Y: Integer;
begin
  O := GridOrigin;
  X := O.X + (Index div 7) * (CellSize + CellGap);
  Y := O.Y + (Index mod 7) * (CellSize + CellGap);
  Result := Rect(X, Y, X + CellSize, Y + CellSize);
end;

function TW11HeatMap.CanAutoSize(var NewWidth, NewHeight: Integer): Boolean;
var
  O: TPoint;
begin
  Result := True;
  O := GridOrigin;
  NewWidth := O.X + FWeeks * (CellSize + CellGap) - CellGap + Scale(2);
  NewHeight := O.Y + 7 * (CellSize + CellGap) - CellGap + Scale(2);
  if FShowLegend then
    Inc(NewHeight, Scale(8) + TextFont(txCaption).Height + Scale(4));
end;

function TW11HeatMap.Level(Value, Top: Double): Integer;
begin
  if (Value <= 0) or (Top <= 0) then
    Result := 0
  else
  begin
    Result := 1 + Trunc(Value / Top * 3.999);
    if Result > 4 then Result := 4;
  end;
end;

function TW11HeatMap.LevelColor(ALevel: Integer): TW11Color;
const
  Strength: array[1..4] of Byte = (80, 135, 195, 255);
begin
  if ALevel <= 0 then
    Result := Palette.ControlAltFillQuarternary
  else
    Result := ArgbFade(Palette.Accent, Strength[ALevel]);
end;

procedure TW11HeatMap.PaintCell(P: TW11Painter; const R: TRect; ALevel: Integer; State: TW11State);
begin
  P.FillRoundRect(R, ScaleF(2), LevelColor(ALevel));
  if State in [wsHover, wsPressed] then
    P.StrokeRoundRect(R, ScaleF(2), ScaleF(1.5), Palette.TextPrimary);
end;

procedure TW11HeatMap.PaintLabels(P: TW11Painter);
var
  F: TW11FontSpec;
  O: TPoint;
  C, Day, LastLabel, Y: Integer;
  Yr, Mo, Mo2, D: Word;
begin
  if not FShowLabels then Exit;
  F := TextFont(txCaption);
  O := GridOrigin;
  { a month's name over the first column of its weeks, when the last label is far enough }
  LastLabel := -4;
  for C := 0 to FWeeks - 1 do
  begin
    Day := FirstDay + C * 7;
    DecodeDate(Day, Yr, Mo, D);
    DecodeDate(Day - 7, Yr, Mo2, D);
    if ((C = 0) or (Mo <> Mo2)) and (C - LastLabel >= 4) and (C < FWeeks - 1) then
    begin
      P.Text(W11FormatDate(Day, 0, 'MMM'), Rect(O.X + C * (CellSize + CellGap), 0, O.X + (C + 4) * (CellSize +
        CellGap), F.Height + Scale(2)), F, Palette.TextSecondary, whLeft, wvTop, []);
      LastLabel := C;
    end;
  end;
  { the second, fourth and sixth weekdays at the left of their rows }
  for D := 1 to 5 do
    if Odd(D) then
    begin
      Y := O.Y + D * (CellSize + CellGap);
      P.Text(W11FormatDate(FirstDay + D, 0, 'ddd'), Rect(0, Y - Scale(2), O.X - Scale(6), Y + CellSize + Scale(2)),
        F, Palette.TextSecondary, whRight, wvCenter, []);
    end;
end;

procedure TW11HeatMap.PaintLegend(P: TW11Painter);
var
  F: TW11FontSpec;
  X, Y, I, W: Integer;
begin
  if not FShowLegend then Exit;
  F := TextFont(txCaption);
  Y := CellRect(6).Bottom + Scale(8);
  { right aligned to the grid: More, the five levels, Less - laid out from the right }
  X := CellRect((FWeeks - 1) * 7).Right;
  W := W11TextExtent(W11Wide(SHeatMore), F).cx;
  P.Text(W11Wide(SHeatMore), Rect(X - W, Y, X, Y + F.Height + Scale(2)), F, Palette.TextSecondary, whRight,
    wvCenter, []);
  Dec(X, W + Scale(6));
  for I := 4 downto 0 do
  begin
    PaintCell(P, Rect(X - CellSize, Y + (F.Height + Scale(2) - CellSize) div 2, X,
      Y + (F.Height + Scale(2) - CellSize) div 2 + CellSize), I, wsRest);
    Dec(X, CellSize + CellGap);
  end;
  W := W11TextExtent(W11Wide(SHeatLess), F).cx;
  Dec(X, Scale(3));
  P.Text(W11Wide(SHeatLess), Rect(X - W, Y, X, Y + F.Height + Scale(2)), F, Palette.TextSecondary, whRight,
    wvCenter, []);
end;

procedure TW11HeatMap.PaintContent(P: TW11Painter);
var
  First, Last, I, K: Integer;
  Top: Double;
begin
  First := FirstDay;
  Last := LastDay;
  { the darkest level: MaxValue, else the largest value shown }
  Top := FMaxValue;
  if Top <= 0 then
    for K := 0 to High(FDays) do
      if (FDays[K] >= First) and (FDays[K] <= Last) and (FValues[K] > Top) then
        Top := FValues[K];
  for I := 0 to Last - First do
    PaintCell(P, CellRect(I), Level(ValueOf(First + I), Top), PartState(MakePart(I, 0)));
  PaintLabels(P);
  PaintLegend(P);
end;

function TW11HeatMap.PartAt(X, Y: Integer): Integer;
var
  O: TPoint;
  C, R, I: Integer;
begin
  Result := W11NoPart;
  O := GridOrigin;
  if (X < O.X) or (Y < O.Y) then Exit;
  C := (X - O.X) div (CellSize + CellGap);
  R := (Y - O.Y) div (CellSize + CellGap);
  if (C >= FWeeks) or (R > 6) then Exit;
  I := C * 7 + R;
  if (I <= LastDay - FirstDay) and PtInRect(CellRect(I), Point(X, Y)) then
    Result := MakePart(I, 0);
end;

procedure TW11HeatMap.PartClick(Part: Integer);
var
  Day: Integer;
begin
  if PartIndex(Part) < 0 then Exit;
  Day := FirstDay + PartIndex(Part);
  if Assigned(FOnDayClick) then FOnDayClick(Self, Day, ValueOf(Day));
end;

procedure TW11HeatMap.CMHintShow(var Msg: TCMHintShow);
var
  Part, Day: Integer;
  V: Double;
  W: WideString;
  R: TRect;
begin
  Part := PartAt(Msg.HintInfo.CursorPos.X, Msg.HintInfo.CursorPos.Y);
  if PartIndex(Part) < 0 then
  begin
    Msg.Result := 1;
    Exit;
  end;
  Day := FirstDay + PartIndex(Part);
  V := ValueOf(Day);
  if V = 0 then W := W11Wide(SHeatNoValue) else W := W11Wide(FloatToStr(V));
  W := W + ' - ' + W11FormatDate(Day, DATE_LONGDATE, '');
  { the hint is a string of the program's code page }
  Msg.HintInfo.HintStr := WideToCodePage(W, CP_ACP);
  R := CellRect(PartIndex(Part));
  Msg.HintInfo.CursorRect := R;
end;

end.
