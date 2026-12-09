{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Charts;

{ Loading placeholders, small charts and a gauge: TW11Skeleton, TW11Chart,
  TW11Sparkline and TW11RadialGauge.

  Class tree, and what to override:

    TW11Skeleton           placeholder shapes (text lines, a rectangle, a
                           circle, list rows) with a shimmer that sweeps over
                           them while content loads; PaintShapes for shapes of
                           one's own (call PaintShape for each).
    TW11ChartSeries(es)    a series: Caption, Color (clDefault: the next of
                           the theme's series colours), Data ("3, 5.5, 2"),
                           and Values once read.
    TW11CustomChart        values to a plot rectangle (ValueToY), the series'
    |                      colours, and one routine that draws a series as a
    |                      line, an area or bars (PaintSeries) - the chart and
    |                      the sparkline both draw with it; a pie or a donut of
    |                      the first series' values (PaintPie, one slice a
    |                      value in SliceColor, SliceAt for the mouse).
    +- TW11Chart           axes, grid lines, category labels, a legend, a
    |                      highlighted point under the mouse with its value in
    |                      the hint; several series. A pie or donut: the
    |                      categories in the legend, the slice under the mouse
    |                      raised, a donut's centre the total or that slice.
    +- TW11Sparkline       one series, no axes, the last point marked.
    TW11RadialGauge        (a TW11CustomRange) a value on an arc: the track,
                           the value's part in the accent colour, ticks, a
                           needle, the value and Units in the middle; with
                           IsInteractive the mouse and the keys set it.
                           GaugeRect, AngleOf, PaintTrack, PaintNeedle,
                           PaintValue for another look. }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, W11Paint, W11Theme, W11Visuals, W11Controls, W11Range;

type
  TW11DoubleArray = array of Double;
  TW11IntArray = array of Integer;

  TW11SkeletonKind = (skText, skRectangle, skCircle, skListRows);

  TW11Skeleton = class(TW11Control)
  private
    FKind: TW11SkeletonKind;
    FLines: Integer;
    FAnimate: Boolean;
    FShimmer: TW11Animation;
    procedure SetKind(Value: TW11SkeletonKind);
    procedure SetLines(Value: Integer);
    procedure SetAnimate(Value: Boolean);
  protected
    procedure Loaded; override;
    procedure PaintContent(P: TW11Painter); override;
    { Draws the shapes of Kind (PaintShape for each). }
    procedure PaintShapes(P: TW11Painter); virtual;
    { A placeholder shape: R filled with the theme's placeholder colour, the shimmer over it. }
    procedure PaintShape(P: TW11Painter; const R: TRect; Radius: Single);
  public
    constructor Create(AOwner: TComponent); override;
  published
    property Animate: Boolean read FAnimate write SetAnimate default True;
    property Kind: TW11SkeletonKind read FKind write SetKind default skText;
    { Text lines, or list rows. }
    property Lines: Integer read FLines write SetLines default 3;
  end;

  TW11ChartKind = (ckLine, ckArea, ckBar, ckPie, ckDonut);

  TW11ChartSeries = class(TCollectionItem)
  private
    FCaption: string;
    FColor: TColor;
    FData: string;
    FValues: TW11DoubleArray;
    procedure SetCaption(const Value: string);
    procedure SetColor(Value: TColor);
    procedure SetData(const Value: string);
    function GetCount: Integer;
    function GetValue(Index: Integer): Double;
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(Collection: TCollection); override;
    procedure Assign(Source: TPersistent); override;
    { Sets the values from code (Data follows). }
    procedure SetValues(const AValues: array of Double);
    property Count: Integer read GetCount;
    property Values[Index: Integer]: Double read GetValue;
  published
    property Caption: string read FCaption write SetCaption;
    property Color: TColor read FColor write SetColor default clDefault;
    { The values, separated by commas or semicolons, a dot for the decimals. }
    property Data: string read FData write SetData;
  end;

  TW11ChartSeriesList = class(TOwnedCollection)
  private
    function GetItem(Index: Integer): TW11ChartSeries;
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    function Add: TW11ChartSeries;
    property Items[Index: Integer]: TW11ChartSeries read GetItem; default;
  end;

  TW11CustomChart = class(TW11Control)
  private
    FSeries: TW11ChartSeriesList;
    FKind: TW11ChartKind;
    FMinimum, FMaximum: Double;
    FAutoScale: Boolean;
    procedure SetSeries(Value: TW11ChartSeriesList);
    procedure SetKind(Value: TW11ChartKind);
    procedure SetMinimum(Value: Double);
    procedure SetMaximum(Value: Double);
    procedure SetAutoScale(Value: Boolean);
  protected
    { The series changed. }
    procedure SeriesChanged; virtual;
    { The value range shown: Minimum / Maximum, or the data's (0 included) widened to whole
      GridStep's when AutoScale. }
    procedure ValueRange(out Lo, Hi: Double); virtual;
    { A round step (1, 2 or 5 times a power of ten) that cuts Lo .. Hi into about four. }
    function GridStep(Lo, Hi: Double): Double;
    { The most points of a series. }
    function PointCount: Integer;
    { The colour of series I: its Color, else SliceColor(I). }
    function SeriesColor(I: Integer): TW11Color; virtual;
    { The theme's I-th chart colour: the accent, then the series hues. A pie's slice J has it. }
    function SliceColor(I: Integer): TW11Color; virtual;
    { True for ckPie and ckDonut: the first series' values are slices, there are no axes. }
    function IsPie: Boolean;
    { True when Kind draws points one can mark (line and area). }
    function KindHasPoints: Boolean;
    { The square the pie lies in, centred in Plot, with room for a raised slice. }
    function PieRect(const Plot: TRect): TRect;
    { The slice of the first series at (X, Y), -1 for none. }
    function SliceAt(X, Y: Integer; const Plot: TRect): Integer;
    { The first series' values as slices from twelve o'clock clockwise (negative values count
      as 0), a ring for ckDonut; slice Hot raised, a donut's centre the total, or Hot's value
      and category. }
    procedure PaintPie(P: TW11Painter; const Plot: TRect; Hot: Integer); virtual;
    { The text naming slice J in the donut's centre and the hint (TW11Chart: its category). }
    function SliceCaption(J: Integer): string; virtual;
    function ValueToY(V: Double; const Plot: TRect; Lo, Hi: Double): Single;
    { Point J's x in Plot (bars: the middle of its slot). }
    function PointX(J: Integer; const Plot: TRect): Single;
    { Draws series I in Plot as Kind: a line, an area under it, or bars (one slot a point,
      the slot shared by the series side by side). }
    procedure PaintSeries(P: TW11Painter; I: Integer; const Plot: TRect; Lo, Hi: Double); virtual;
    property AutoScale: Boolean read FAutoScale write SetAutoScale default True;
    property Kind: TW11ChartKind read FKind write SetKind default ckLine;
    property Maximum: Double read FMaximum write SetMaximum;
    property Minimum: Double read FMinimum write SetMinimum;
    property Series: TW11ChartSeriesList read FSeries write SetSeries;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

  TW11Chart = class(TW11CustomChart)
  private
    FCategories: TStrings;
    FShowLegend: Boolean;
    FShowGrid: Boolean;
    FHot: TPoint;
    procedure SetCategories(Value: TStrings);
    procedure SetShowLegend(Value: Boolean);
    procedure SetShowGrid(Value: Boolean);
    procedure CategoriesChanged(Sender: TObject);
    procedure CMHintShow(var Msg: TCMHintShow); message CM_HINTSHOW;
  protected
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure HotPartChanged(OldPart, NewPart: Integer); override;
    procedure PaintContent(P: TW11Painter); override;
    { The plot rectangle: the client area without the axes' labels and the legend. }
    function PlotRect: TRect; virtual;
    { The series and the point nearest to (X, Y); False when none. }
    function PointAt(X, Y: Integer; out SeriesIndex, PointIndex: Integer): Boolean;
    procedure PaintAxes(P: TW11Painter; const Plot: TRect; Lo, Hi: Double); virtual;
    procedure PaintLegend(P: TW11Painter); virtual;
    function SliceCaption(J: Integer): string; override;
    { The legend's entries: a pie's slices (its categories), else the series. }
    function LegendCount: Integer;
    procedure LegendEntry(I: Integer; out Caption: string; out Color: TW11Color);
    { Lays the entries out in rows that wrap at the control's width: entry I's left edge and
      row; returns the number of rows (0 without a legend). }
    function LegendLayout(var Lefts, Rows: TW11IntArray): Integer;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property AutoScale;
    { The labels under the points. }
    property Categories: TStrings read FCategories write SetCategories;
    property Kind;
    property Maximum;
    property Minimum;
    property Series;
    property ShowGrid: Boolean read FShowGrid write SetShowGrid default True;
    property ShowLegend: Boolean read FShowLegend write SetShowLegend default True;
    property SystemFont;
  end;

  TW11Sparkline = class(TW11CustomChart)
  private
    FShowLastPoint: Boolean;
    function GetData: string;
    procedure SetData(const Value: string);
    function GetColor: TColor;
    procedure SetColor(Value: TColor);
    procedure SetShowLastPoint(Value: Boolean);
  protected
    procedure PaintContent(P: TW11Painter); override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property AutoScale;
    property Color: TColor read GetColor write SetColor default clDefault;
    property Data: string read GetData write SetData;
    property Kind;
    property Maximum;
    property Minimum;
    property ShowLastPoint: Boolean read FShowLastPoint write SetShowLastPoint default True;
  end;

{ The numbers of S, separated by commas, semicolons or spaces, a dot for the decimals. }
  TW11RadialGauge = class(TW11CustomRange)
  private
    FStartAngle, FSweepAngle: Integer;
    FTrackWidth, FTickFrequency: Integer;
    FShowNeedle, FShowValue, FIsInteractive: Boolean;
    FUnits: string;
    procedure SetInt(Index, Value: Integer);
    procedure SetBool(Index: Integer; Value: Boolean);
    procedure SetUnits(const Value: string);
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure ScaleMetrics(M, D: Integer); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure PaintContent(P: TW11Painter); override;
    function FocusRect: TRect; override;
    { The square the arc lies in. }
    function GaugeRect: TRect; virtual;
    { The angle of value V in degrees, GDI+'s (0 at three o'clock, clockwise). }
    function AngleOf(V: Integer): Single;
    { The value at (X, Y), for the mouse. }
    function ValueAt(X, Y: Integer): Integer; virtual;
    { The track, the value's part of it and the ticks. }
    procedure PaintTrack(P: TW11Painter; const R: TRect); virtual;
    { The needle from the centre towards the value, and its hub. }
    procedure PaintNeedle(P: TW11Painter; const R: TRect); virtual;
    { The value and Units in the middle, Min and Max at the ends. }
    procedure PaintValue(P: TW11Painter; const R: TRect); virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property Min;
    property Max;
    property Position;
    { Where the arc begins, in degrees from twelve o'clock clockwise (-135: lower left). }
    property StartAngle: Integer index 0 read FStartAngle write SetInt default -135;
    { How far the arc runs, in degrees (270). }
    property SweepAngle: Integer index 1 read FSweepAngle write SetInt default 270;
    { The track's thickness in pixels (10 at 96 DPI). }
    property TrackWidth: Integer index 2 read FTrackWidth write SetInt default 10;
    { A tick every TickFrequency (0: none). }
    property TickFrequency: Integer index 3 read FTickFrequency write SetInt default 10;
    property ShowNeedle: Boolean index 0 read FShowNeedle write SetBool default True;
    property ShowValue: Boolean index 1 read FShowValue write SetBool default True;
    { The mouse (a click or a drag on the arc) and the keys set Position. }
    property IsInteractive: Boolean index 2 read FIsInteractive write SetBool default False;
    { Shown under the value ('km/h', '%'). }
    property Units: string read FUnits write SetUnits;
    property SystemFont;
    property TabOrder;
    property TabStop default False;
    property OnChange;
  end;

function W11ParseValues(const S: string): TW11DoubleArray;

implementation

uses SysUtils, Math, W11Compat;

const
  { series colours after the accent: green, magenta, orange, teal, purple (WinUI's chart hues) }
  SeriesHues: array[0..4] of TW11Color = ($FF0F7B0F, $FFC239B3, $FFCA5010, $FF038387, $FF8764B8);

{ Delphi 6's SysUtils has no TFormatSettings: a number's text with '.' as the decimal
  separator, whatever the locale, for the Values string }
function DotFloatText(V: Double): string;
var
  S: string;
begin
  S := FloatToStr(V);
  if DecimalSeparator <> '.' then
    S := StringReplace(S, DecimalSeparator, '.', [rfReplaceAll]);
  Result := S;
end;

function DotTextToFloat(const S: string; out V: Double): Boolean;
var
  T: string;
begin
  T := S;
  if DecimalSeparator <> '.' then
    T := StringReplace(T, '.', DecimalSeparator, [rfReplaceAll]);
  Result := TryStrToFloat(T, V);
end;

function W11ParseValues(const S: string): TW11DoubleArray;
var
  I, Start: Integer;
  Part: string;
  V: Double;
begin
  Result := nil;
  Start := 1;
  for I := 1 to Length(S) + 1 do
    if (I > Length(S)) or CharInSet(S[I], [',', ';', ' ', #9, #13, #10]) then
    begin
      Part := Trim(Copy(S, Start, I - Start));
      Start := I + 1;
      if (Part <> '') and DotTextToFloat(Part, V) then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := V;
      end;
    end;
end;

{ ---- TW11Skeleton ---- }

constructor TW11Skeleton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TabStop := False;
  FLines := 3;
  FAnimate := True;
  FShimmer := TW11Animation.Create(Self);
  Width := 240;
  Height := 64;
end;

procedure TW11Skeleton.Loaded;
begin
  inherited Loaded;
  if FAnimate then FShimmer.Loop(1600);
end;

procedure TW11Skeleton.SetKind(Value: TW11SkeletonKind);
begin
  FKind := Value;
  Invalidate;
end;

procedure TW11Skeleton.SetLines(Value: Integer);
begin
  if Value < 1 then Value := 1;
  FLines := Value;
  Invalidate;
end;

procedure TW11Skeleton.SetAnimate(Value: Boolean);
begin
  FAnimate := Value;
  if csLoading in ComponentState then Exit;
  if Value then FShimmer.Loop(1600) else FShimmer.Stop;
  Invalidate;
end;

procedure TW11Skeleton.PaintShape(P: TW11Painter; const R: TRect; Radius: Single);
var
  I, W, X0, BandW: Integer;
  T: Single;
begin
  P.FillRoundRect(R, Radius, Palette.ControlAltFillQuarternary);
  if not FAnimate or not FShimmer.Running then Exit;
  { a soft band of light that sweeps from left to right over the whole control }
  BandW := ClientWidth div 2;
  X0 := Round(-BandW + (ClientWidth + BandW) * FShimmer.Value);
  P.Save;
  try
    P.ClipRoundRect(R, Radius);
    for I := 0 to 7 do
    begin
      T := 1 - Abs(I - 3.5) / 4;
      W := BandW div 8;
      P.FillRect(Rect(X0 + I * W, R.Top, X0 + (I + 1) * W, R.Bottom), ArgbFade(Palette.ControlAltFillTertiary,
        Round(255 * T)));
    end;
  finally
    P.Restore;
  end;
end;

procedure TW11Skeleton.PaintShapes(P: TW11Painter);
var
  I, Y, H, Gap, D, X, W: Integer;
begin
  case FKind of
    skRectangle: PaintShape(P, ClientRect, CornerRadius);
    skCircle:
      begin
        D := ClientWidth;
        if ClientHeight < D then D := ClientHeight;
        PaintShape(P, Rect(0, 0, D, D), D / 2);
      end;
    skListRows:
      begin
        H := Scale(48);
        for I := 0 to FLines - 1 do
        begin
          Y := I * H;
          if Y + H > ClientHeight then Break;
          D := Scale(32);
          PaintShape(P, Rect(0, Y + (H - D) div 2, D, Y + (H + D) div 2), D / 2);
          X := D + Scale(12);
          PaintShape(P, Rect(X, Y + Scale(10), X + (ClientWidth - X) * 2 div 3, Y + Scale(22)), ScaleF(2));
          PaintShape(P, Rect(X, Y + Scale(28), X + (ClientWidth - X) div 3, Y + Scale(38)), ScaleF(2));
        end;
      end;
  else
    begin
      { text lines, the last one shorter }
      H := Scale(12);
      Gap := Scale(8);
      for I := 0 to FLines - 1 do
      begin
        Y := I * (H + Gap);
        if Y + H > ClientHeight then Break;
        if I = FLines - 1 then W := ClientWidth * 3 div 5 else W := ClientWidth;
        PaintShape(P, Rect(0, Y, W, Y + H), ScaleF(2));
      end;
    end;
  end;
end;

procedure TW11Skeleton.PaintContent(P: TW11Painter);
begin
  PaintShapes(P);
end;

{ ---- TW11ChartSeries ---- }

constructor TW11ChartSeries.Create(Collection: TCollection);
begin
  inherited Create(Collection);
  FColor := clDefault;
end;

procedure TW11ChartSeries.Assign(Source: TPersistent);
begin
  if Source is TW11ChartSeries then
  begin
    FCaption := TW11ChartSeries(Source).Caption;
    FColor := TW11ChartSeries(Source).Color;
    SetData(TW11ChartSeries(Source).Data);
  end
  else
    inherited Assign(Source);
end;

function TW11ChartSeries.GetDisplayName: string;
begin
  if FCaption <> '' then Result := FCaption else Result := inherited GetDisplayName;
end;

procedure TW11ChartSeries.SetCaption(const Value: string);
begin
  FCaption := Value;
  Changed(False);
end;

procedure TW11ChartSeries.SetColor(Value: TColor);
begin
  FColor := Value;
  Changed(False);
end;

procedure TW11ChartSeries.SetData(const Value: string);
begin
  FData := Value;
  FValues := W11ParseValues(Value);
  Changed(False);
end;

procedure TW11ChartSeries.SetValues(const AValues: array of Double);
var
  I: Integer;
  S: string;
begin
  S := '';
  for I := 0 to High(AValues) do
  begin
    if I > 0 then S := S + ', ';
    S := S + DotFloatText(AValues[I]);
  end;
  SetData(S);
end;

function TW11ChartSeries.GetCount: Integer;
begin
  Result := Length(FValues);
end;

function TW11ChartSeries.GetValue(Index: Integer): Double;
begin
  Result := FValues[Index];
end;

{ ---- TW11ChartSeriesList ---- }

function TW11ChartSeriesList.Add: TW11ChartSeries;
begin
  Result := TW11ChartSeries(inherited Add);
end;

function TW11ChartSeriesList.GetItem(Index: Integer): TW11ChartSeries;
begin
  Result := TW11ChartSeries(inherited Items[Index]);
end;

procedure TW11ChartSeriesList.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TW11CustomChart then
    TW11CustomChart(Owner).SeriesChanged;
end;

{ ---- TW11CustomChart ---- }

constructor TW11CustomChart.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSeries := TW11ChartSeriesList.Create(Self, TW11ChartSeries);
  FAutoScale := True;
  TabStop := False;
end;

destructor TW11CustomChart.Destroy;
begin
  FSeries.Free;
  inherited Destroy;
end;

procedure TW11CustomChart.SetSeries(Value: TW11ChartSeriesList);
begin
  FSeries.Assign(Value);
end;

procedure TW11CustomChart.SetKind(Value: TW11ChartKind);
begin
  FKind := Value;
  Invalidate;
end;

procedure TW11CustomChart.SetMinimum(Value: Double);
begin
  FMinimum := Value;
  Invalidate;
end;

procedure TW11CustomChart.SetMaximum(Value: Double);
begin
  FMaximum := Value;
  Invalidate;
end;

procedure TW11CustomChart.SetAutoScale(Value: Boolean);
begin
  FAutoScale := Value;
  Invalidate;
end;

procedure TW11CustomChart.SeriesChanged;
begin
  Invalidate;
end;

function TW11CustomChart.PointCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FSeries.Count - 1 do
    if FSeries[I].Count > Result then Result := FSeries[I].Count;
end;

procedure TW11CustomChart.ValueRange(out Lo, Hi: Double);
var
  I, J: Integer;
  V: Double;
begin
  if not FAutoScale then
  begin
    Lo := FMinimum;
    Hi := FMaximum;
  end
  else
  begin
    { the data's range, with 0 in it, a little room above }
    Lo := 0;
    Hi := 0;
    for I := 0 to FSeries.Count - 1 do
      for J := 0 to FSeries[I].Count - 1 do
      begin
        V := FSeries[I].Values[J];
        if V < Lo then Lo := V;
        if V > Hi then Hi := V;
      end;
    if Hi <= Lo then Hi := Lo + 1;
    { to whole steps, so that the axis reads 0, 10, 20 ... }
    Hi := Ceil(Hi / GridStep(Lo, Hi) - 1E-9) * GridStep(Lo, Hi);
    Lo := Floor(Lo / GridStep(Lo, Hi) + 1E-9) * GridStep(Lo, Hi);
  end;
  if Hi <= Lo then Hi := Lo + 1;
end;

function TW11CustomChart.GridStep(Lo, Hi: Double): Double;
var
  Raw, Mag, F: Double;
begin
  Raw := (Hi - Lo) / 4;
  if Raw <= 0 then
  begin
    Result := 1;
    Exit;
  end;
  Mag := Power(10, Floor(Log10(Raw)));
  F := Raw / Mag;
  if F <= 1 then Result := Mag
  else if F <= 2 then Result := 2 * Mag
  else if F <= 5 then Result := 5 * Mag
  else Result := 10 * Mag;
end;

function TW11CustomChart.SeriesColor(I: Integer): TW11Color;
begin
  if (I < FSeries.Count) and (FSeries[I].Color <> clDefault) then
    Result := ColorToArgb(FSeries[I].Color)
  else
    Result := SliceColor(I);
end;

function TW11CustomChart.SliceColor(I: Integer): TW11Color;
begin
  if I = 0 then
    Result := Palette.Accent
  else
    Result := SeriesHues[(I - 1) mod Length(SeriesHues)];
end;

function TW11CustomChart.IsPie: Boolean;
begin
  Result := FKind in [ckPie, ckDonut];
end;

function TW11CustomChart.KindHasPoints: Boolean;
begin
  Result := FKind in [ckLine, ckArea];
end;

function TW11CustomChart.PieRect(const Plot: TRect): TRect;
var
  D, CX, CY: Integer;
begin
  D := Math.Min(Plot.Right - Plot.Left, Plot.Bottom - Plot.Top) - Scale(12);
  if D < 2 then D := 2;
  CX := (Plot.Left + Plot.Right) div 2;
  CY := (Plot.Top + Plot.Bottom) div 2;
  Result := Rect(CX - D div 2, CY - D div 2, CX - D div 2 + D, CY - D div 2 + D);
end;

function TW11CustomChart.SliceCaption(J: Integer): string;
begin
  Result := '';
end;

{ The sum of the first series' positive values. }
function PieTotal(Chart: TW11CustomChart): Double;
var
  J: Integer;
begin
  Result := 0;
  if Chart.Series.Count = 0 then Exit;
  for J := 0 to Chart.Series[0].Count - 1 do
    if Chart.Series[0].Values[J] > 0 then
      Result := Result + Chart.Series[0].Values[J];
end;

function TW11CustomChart.SliceAt(X, Y: Integer; const Plot: TRect): Integer;
var
  R: TRect;
  CX, CY, Rad, D, A, Start, Total, V: Double;
  J: Integer;
begin
  Result := -1;
  if not IsPie or (FSeries.Count = 0) then Exit;
  Total := PieTotal(Self);
  if Total <= 0 then Exit;
  R := PieRect(Plot);
  CX := (R.Left + R.Right) / 2;
  CY := (R.Top + R.Bottom) / 2;
  Rad := (R.Right - R.Left) / 2;
  D := Sqrt(Sqr(X - CX) + Sqr(Y - CY));
  if (D > Rad + Scale(6)) or ((FKind = ckDonut) and (D < Rad * 0.6)) then Exit;
  { the angle from twelve o'clock, clockwise, 0 .. 360 }
  A := ArcTan2(Y - CY, X - CX) * 180 / Pi + 90;
  if A < 0 then A := A + 360;
  Start := 0;
  for J := 0 to FSeries[0].Count - 1 do
  begin
    V := Math.Max(0, FSeries[0].Values[J]) / Total * 360;
    if (V > 0) and (A >= Start) and (A < Start + V) then
    begin
      Result := J;
      Exit;
    end;
    Start := Start + V;
  end;
end;

procedure TW11CustomChart.PaintPie(P: TW11Painter; const Plot: TRect; Hot: Integer);
var
  R: TRect;
  CX, CY, Rad, Inner, Start, Sweep, Gap, Mid, Lift, Total, V: Single;
  J, N: Integer;
  F: TW11FontSpec;
  S: string;
begin
  if FSeries.Count = 0 then Exit;
  Total := PieTotal(Self);
  if Total <= 0 then Exit;
  R := PieRect(Plot);
  CX := (R.Left + R.Right) / 2;
  CY := (R.Top + R.Bottom) / 2;
  Rad := (R.Right - R.Left) / 2;
  if FKind = ckDonut then Inner := Rad * 0.6 else Inner := 0;
  N := FSeries[0].Count;
  { a gap of about two pixels between slices, as an angle at the outer edge }
  Gap := ScaleF(2) / Math.Max(Rad, 1) * 180 / Pi;
  Start := -90;
  for J := 0 to N - 1 do
  begin
    V := Math.Max(0, FSeries[0].Values[J]);
    if V <= 0 then Continue;
    Sweep := V / Total * 360;
    Lift := 0;
    if J = Hot then Lift := ScaleF(6);
    Mid := (Start + Sweep / 2) * Pi / 180;
    if Sweep >= 360 then
      P.FillSector(CX, CY, Rad, Inner, Start, 360, SliceColor(J))
    else if Sweep > Gap then
      P.FillSector(CX + Lift * Cos(Mid), CY + Lift * Sin(Mid), Rad, Inner, Start + Gap / 2, Sweep - Gap,
        SliceColor(J));
    Start := Start + Sweep;
  end;
  if (FKind <> ckDonut) or (Inner < Scale(24)) then Exit;
  { the donut's centre: the total, or the slice under the mouse }
  F := TextFont(txSubtitle);
  if (Hot >= 0) and (Hot < N) then
  begin
    S := FloatToStrF(FSeries[0].Values[Hot], ffGeneral, 6, 0);
    P.Text(W11Wide(S), Rect(Round(CX - Inner), Round(CY) - F.Height, Round(CX + Inner), Round(CY) + 2), F,
      Palette.TextPrimary, whCenter, wvBottom, []);
    S := SliceCaption(Hot);
  end
  else
  begin
    S := FloatToStrF(Total, ffGeneral, 6, 0);
    P.Text(W11Wide(S), Rect(Round(CX - Inner), Round(CY) - F.Height, Round(CX + Inner), Round(CY) + 2), F,
      Palette.TextPrimary, whCenter, wvBottom, []);
    S := FSeries[0].Caption;
  end;
  F := TextFont(txCaption);
  P.Text(W11Wide(S), Rect(Round(CX - Inner * 0.85), Round(CY) + 2, Round(CX + Inner * 0.85),
    Round(CY) + 2 + F.Height + 4), F, Palette.TextSecondary, whCenter, wvTop, [wtEllipsis]);
end;

function TW11CustomChart.ValueToY(V: Double; const Plot: TRect; Lo, Hi: Double): Single;
begin
  Result := Plot.Bottom - (V - Lo) / (Hi - Lo) * (Plot.Bottom - Plot.Top);
end;

function TW11CustomChart.PointX(J: Integer; const Plot: TRect): Single;
var
  N: Integer;
begin
  N := PointCount;
  if FKind = ckBar then
    Result := Plot.Left + (J + 0.5) * (Plot.Right - Plot.Left) / Math.Max(N, 1)
  else if N <= 1 then
    Result := (Plot.Left + Plot.Right) / 2
  else
    Result := Plot.Left + J * (Plot.Right - Plot.Left) / (N - 1);
end;

procedure TW11CustomChart.PaintSeries(P: TW11Painter; I: Integer; const Plot: TRect; Lo, Hi: Double);
var
  S: TW11ChartSeries;
  Pts, Poly: array of TW11PointF;
  J, N, Slot, BarW, X: Integer;
  Color: TW11Color;
  Y0, Y: Single;
begin
  if IsPie then
  begin
    { a pie is the first series alone }
    if I = 0 then PaintPie(P, Plot, -1);
    Exit;
  end;
  S := FSeries[I];
  N := S.Count;
  if N = 0 then Exit;
  Color := SeriesColor(I);
  Y0 := ValueToY(Math.Max(Lo, Math.Min(0, Hi)), Plot, Lo, Hi);
  if FKind = ckBar then
  begin
    { a slot a point; the series side by side in it, rounded at their free end }
    Slot := (Plot.Right - Plot.Left) div Math.Max(PointCount, 1);
    BarW := Math.Max(Scale(2), (Slot * 3 div 5) div Math.Max(FSeries.Count, 1));
    for J := 0 to N - 1 do
    begin
      X := Plot.Left + J * Slot + (Slot - BarW * FSeries.Count) div 2 + I * BarW;
      Y := ValueToY(S.Values[J], Plot, Lo, Hi);
      if Y < Y0 then
        P.FillRoundRect(Rect(X + 1, Round(Y), X + BarW - 1, Round(Y0)), ScaleF(2), ScaleF(2), 0, 0, Color)
      else
        P.FillRoundRect(Rect(X + 1, Round(Y0), X + BarW - 1, Round(Y)), 0, 0, ScaleF(2), ScaleF(2), Color);
    end;
    Exit;
  end;
  SetLength(Pts, N);
  for J := 0 to N - 1 do
  begin
    Pts[J].X := PointX(J, Plot);
    Pts[J].Y := ValueToY(S.Values[J], Plot, Lo, Hi);
  end;
  if FKind = ckArea then
  begin
    { the area between the line and the zero line, faded }
    SetLength(Poly, N + 2);
    for J := 0 to N - 1 do Poly[J] := Pts[J];
    Poly[N].X := Pts[N - 1].X; Poly[N].Y := Y0;
    Poly[N + 1].X := Pts[0].X; Poly[N + 1].Y := Y0;
    P.FillPolygon(Poly, ArgbFade(Color, 70));
  end;
  P.Polyline(Pts, ScaleF(2), Color);
end;

{ ---- TW11Chart ---- }

constructor TW11Chart.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCategories := TStringList.Create;
  TStringList(FCategories).OnChange := CategoriesChanged;
  FShowLegend := True;
  FShowGrid := True;
  FHot := Point(-1, -1);
  ShowHint := True;
  Width := 400;
  Height := 240;
end;

destructor TW11Chart.Destroy;
begin
  FCategories.Free;
  inherited Destroy;
end;

procedure TW11Chart.SetCategories(Value: TStrings);
begin
  FCategories.Assign(Value);
end;

procedure TW11Chart.CategoriesChanged(Sender: TObject);
begin
  Invalidate;
end;

procedure TW11Chart.SetShowLegend(Value: Boolean);
begin
  FShowLegend := Value;
  Invalidate;
end;

procedure TW11Chart.SetShowGrid(Value: Boolean);
begin
  FShowGrid := Value;
  Invalidate;
end;

function TW11Chart.PlotRect: TRect;
var
  F: TW11FontSpec;
  None: TW11IntArray;
begin
  F := TextFont(txCaption);
  if IsPie then
    Result := Rect(Scale(8), Scale(8), ClientWidth - Scale(8), ClientHeight - Scale(8))
  else
    Result := Rect(Scale(44), Scale(8), ClientWidth - Scale(12), ClientHeight - F.Height - Scale(12));
  if FShowLegend and (Series.Count > 0) then
    Dec(Result.Bottom, LegendLayout(None, None) * (F.Height + Scale(6)) + Scale(6));
end;

function TW11Chart.PointAt(X, Y: Integer; out SeriesIndex, PointIndex: Integer): Boolean;
var
  Plot: TRect;
  Lo, Hi, Best, D: Double;
  I, J: Integer;
begin
  Result := False;
  SeriesIndex := -1;
  PointIndex := -1;
  Plot := PlotRect;
  if IsPie then
  begin
    PointIndex := SliceAt(X, Y, Plot);
    if PointIndex >= 0 then SeriesIndex := 0;
    Result := PointIndex >= 0;
    Exit;
  end;
  if not PtInRect(Plot, Point(X, Y)) or (PointCount = 0) then Exit;
  ValueRange(Lo, Hi);
  Best := MaxInt;
  for I := 0 to Series.Count - 1 do
    for J := 0 to Series[I].Count - 1 do
    begin
      D := Sqr(PointX(J, Plot) - X) + Sqr(ValueToY(Series[I].Values[J], Plot, Lo, Hi) - Y) * 0.25;
      if D < Best then
      begin
        Best := D;
        SeriesIndex := I;
        PointIndex := J;
      end;
    end;
  Result := SeriesIndex >= 0;
end;

procedure TW11Chart.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  S, J: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  if not PointAt(X, Y, S, J) then
  begin
    S := -1;
    J := -1;
  end;
  if (S <> FHot.X) or (J <> FHot.Y) then
  begin
    FHot := Point(S, J);
    Invalidate;
    Application.CancelHint;
  end;
end;

procedure TW11Chart.HotPartChanged(OldPart, NewPart: Integer);
begin
  if NewPart = W11NoPart then
    FHot := Point(-1, -1);
  inherited HotPartChanged(OldPart, NewPart);
end;

procedure TW11Chart.CMHintShow(var Msg: TCMHintShow);
var
  S, J: Integer;
  Cat: string;
begin
  if PointAt(Msg.HintInfo.CursorPos.X, Msg.HintInfo.CursorPos.Y, S, J) then
  begin
    if J < FCategories.Count then Cat := FCategories[J] + ': ' else Cat := '';
    Msg.HintInfo.HintStr := Series[S].Caption;
    if Msg.HintInfo.HintStr <> '' then Msg.HintInfo.HintStr := Msg.HintInfo.HintStr + ' - ';
    Msg.HintInfo.HintStr := Msg.HintInfo.HintStr + Cat + FloatToStr(Series[S].Values[J]);
    if IsPie and (PieTotal(Self) > 0) then
      Msg.HintInfo.HintStr := Msg.HintInfo.HintStr + Format(' (%s %%)',
        [FloatToStrF(Math.Max(0, Series[S].Values[J]) / PieTotal(Self) * 100, ffFixed, 15, 1)]);
    Msg.HintInfo.CursorRect := Rect(Msg.HintInfo.CursorPos.X - 4, Msg.HintInfo.CursorPos.Y - 4,
      Msg.HintInfo.CursorPos.X + 4, Msg.HintInfo.CursorPos.Y + 4);
  end
  else
    Msg.Result := 1;
end;

procedure TW11Chart.PaintAxes(P: TW11Painter; const Plot: TRect; Lo, Hi: Double);
var
  I, Steps: Integer;
  V, Step: Double;
  Y, X: Single;
  F: TW11FontSpec;
  Pal: PW11Palette;
begin
  Pal := Palette;
  F := TextFont(txCaption);
  { grid lines at the round steps }
  Step := GridStep(Lo, Hi);
  Steps := Round((Hi - Lo) / Step);
  for I := 0 to Steps do
  begin
    V := Lo + I * Step;
    Y := ValueToY(V, Plot, Lo, Hi);
    if FShowGrid then
      P.Line(Plot.Left, Y, Plot.Right, Y, 1, Pal.Divider);
    P.Text(W11Wide(FloatToStrF(V, ffGeneral, 4, 0)), Rect(0, Round(Y) - F.Height, Plot.Left - Scale(6),
      Round(Y) + F.Height), F, Pal.TextSecondary, whRight, wvCenter, []);
  end;
  for I := 0 to FCategories.Count - 1 do
  begin
    if I >= PointCount then Break;
    X := PointX(I, Plot);
    P.Text(W11Wide(FCategories[I]), Rect(Round(X) - Scale(40), Plot.Bottom + Scale(4), Round(X) + Scale(40),
      Plot.Bottom + Scale(4) + F.Height + Scale(4)), F, Pal.TextSecondary, whCenter, wvTop, [wtEllipsis]);
  end;
end;

function TW11Chart.SliceCaption(J: Integer): string;
begin
  if (J >= 0) and (J < FCategories.Count) then Result := FCategories[J] else Result := '';
end;

function TW11Chart.LegendCount: Integer;
begin
  if not FShowLegend or (Series.Count = 0) then
    Result := 0
  else if IsPie then
    Result := Series[0].Count
  else
    Result := Series.Count;
end;

procedure TW11Chart.LegendEntry(I: Integer; out Caption: string; out Color: TW11Color);
begin
  if IsPie then
  begin
    Caption := SliceCaption(I);
    Color := SliceColor(I);
  end
  else
  begin
    Caption := Series[I].Caption;
    Color := SeriesColor(I);
  end;
end;

function TW11Chart.LegendLayout(var Lefts, Rows: TW11IntArray): Integer;
var
  I, X, X0, W: Integer;
  S: string;
  C: TW11Color;
  F: TW11FontSpec;
begin
  Result := 0;
  if LegendCount = 0 then Exit;
  F := TextFont(txCaption);
  if IsPie then X0 := Scale(8) else X0 := Scale(44);
  X := X0;
  Result := 1;
  for I := 0 to LegendCount - 1 do
  begin
    LegendEntry(I, S, C);
    W := Scale(14) + W11TextExtent(W11Wide(S), F).cx;
    { a new row when the entry does not fit, unless it is the row's first }
    if (X > X0) and (X + W > ClientWidth - Scale(8)) then
    begin
      Inc(Result);
      X := X0;
    end;
    if I <= High(Lefts) then Lefts[I] := X;
    if I <= High(Rows) then Rows[I] := Result - 1;
    Inc(X, W + Scale(20));
  end;
end;

procedure TW11Chart.PaintLegend(P: TW11Painter);
var
  Lefts, Rows: TW11IntArray;
  I, N, RowCount, X, Y, Pitch: Integer;
  F: TW11FontSpec;
  S: string;
  C: TW11Color;
begin
  N := LegendCount;
  if N = 0 then Exit;
  SetLength(Lefts, N);
  SetLength(Rows, N);
  RowCount := LegendLayout(Lefts, Rows);
  F := TextFont(txCaption);
  Pitch := F.Height + Scale(6);
  for I := 0 to N - 1 do
  begin
    LegendEntry(I, S, C);
    X := Lefts[I];
    Y := ClientHeight - (RowCount - Rows[I]) * Pitch;
    P.FillRoundRect(Rect(X, Y + F.Height div 2 - Scale(4), X + Scale(8), Y + F.Height div 2 + Scale(4)),
      ScaleF(2), C);
    P.Text(W11Wide(S), Rect(X + Scale(14), Y - 2, ClientWidth, Y + F.Height + 2), F, Palette.TextSecondary,
      whLeft, wvCenter, [wtEllipsis]);
  end;
end;

procedure TW11Chart.PaintContent(P: TW11Painter);
var
  Plot: TRect;
  Lo, Hi: Double;
  I: Integer;
begin
  Plot := PlotRect;
  if IsPie then
  begin
    PaintPie(P, Plot, FHot.Y);
    PaintLegend(P);
    Exit;
  end;
  ValueRange(Lo, Hi);
  PaintAxes(P, Plot, Lo, Hi);
  for I := 0 to Series.Count - 1 do
    PaintSeries(P, I, Plot, Lo, Hi);
  { the point under the mouse }
  if (FHot.X >= 0) and (FHot.X < Series.Count) and (FHot.Y < Series[FHot.X].Count) and KindHasPoints then
  begin
    P.FillEllipseF(PointX(FHot.Y, Plot), ValueToY(Series[FHot.X].Values[FHot.Y], Plot, Lo, Hi), ScaleF(5),
      Palette.ControlSolidFill);
    P.FillEllipseF(PointX(FHot.Y, Plot), ValueToY(Series[FHot.X].Values[FHot.Y], Plot, Lo, Hi), ScaleF(3.5),
      SeriesColor(FHot.X));
  end;
  PaintLegend(P);
end;

{ ---- TW11RadialGauge ---- }

constructor TW11RadialGauge.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FStartAngle := -135;
  FSweepAngle := 270;
  FTrackWidth := 10;
  FTickFrequency := 10;
  FShowNeedle := True;
  FShowValue := True;
  TabStop := False;
  Width := 160;
  Height := 160;
end;

procedure TW11RadialGauge.SetInt(Index, Value: Integer);
begin
  case Index of
    0: FStartAngle := Value;
    1: begin if Value < 1 then Value := 1; if Value > 360 then Value := 360; FSweepAngle := Value; end;
    2: begin if Value < 1 then Value := 1; FTrackWidth := Value; end;
    3: begin if Value < 0 then Value := 0; FTickFrequency := Value; end;
  end;
  Invalidate;
end;

procedure TW11RadialGauge.SetBool(Index: Integer; Value: Boolean);
begin
  case Index of
    0: FShowNeedle := Value;
    1: FShowValue := Value;
    2: begin FIsInteractive := Value; if not (csLoading in ComponentState) then TabStop := Value; end;
  end;
  Invalidate;
end;

procedure TW11RadialGauge.SetUnits(const Value: string);
begin
  FUnits := Value;
  Invalidate;
end;

procedure TW11RadialGauge.ScaleMetrics(M, D: Integer);
begin
  inherited ScaleMetrics(M, D);
  FTrackWidth := MulDiv(FTrackWidth, M, D);
end;

procedure TW11RadialGauge.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  if FIsInteractive then Msg.Result := Msg.Result or DLGC_WANTARROWS;
end;

function TW11RadialGauge.GaugeRect: TRect;
var
  D: Integer;
begin
  D := Math.Min(ClientWidth, ClientHeight) - Scale(4);
  if D < 2 then D := 2;
  Result := Rect((ClientWidth - D) div 2, (ClientHeight - D) div 2, (ClientWidth - D) div 2 + D,
    (ClientHeight - D) div 2 + D);
end;

function TW11RadialGauge.FocusRect: TRect;
begin
  Result := GaugeRect;
end;

function TW11RadialGauge.AngleOf(V: Integer): Single;
var
  F: Single;
begin
  if FMax > FMin then F := (V - FMin) / (FMax - FMin) else F := 0;
  if F < 0 then F := 0;
  if F > 1 then F := 1;
  Result := FStartAngle - 90 + F * FSweepAngle;
end;

function TW11RadialGauge.ValueAt(X, Y: Integer): Integer;
var
  R: TRect;
  A: Single;
begin
  R := GaugeRect;
  { the angle from the arc's start, clockwise, 0 .. 360 }
  A := ArcTan2(Y - (R.Top + R.Bottom) / 2, X - (R.Left + R.Right) / 2) * 180 / Pi - (FStartAngle - 90);
  while A < 0 do A := A + 360;
  while A >= 360 do A := A - 360;
  if A > FSweepAngle then
  begin
    { outside the arc: the nearer end }
    if A - FSweepAngle < 360 - A then A := FSweepAngle else A := 0;
  end;
  Result := FMin + Round(A / FSweepAngle * (FMax - FMin));
end;

procedure TW11RadialGauge.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if FIsInteractive and (Button = mbLeft) then
  begin
    if CanFocus then SetFocus;
    Position := ValueAt(X, Y);
  end;
end;

procedure TW11RadialGauge.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if FIsInteractive and (ssLeft in Shift) then
    Position := ValueAt(X, Y);
end;

procedure TW11RadialGauge.KeyDown(var Key: Word; Shift: TShiftState);
var
  Big: Integer;
begin
  inherited KeyDown(Key, Shift);
  if not FIsInteractive then Exit;
  Big := Math.Max(1, (FMax - FMin) div 10);
  case Key of
    VK_LEFT, VK_DOWN: Position := Position - 1;
    VK_RIGHT, VK_UP: Position := Position + 1;
    VK_PRIOR: Position := Position + Big;
    VK_NEXT: Position := Position - Big;
    VK_HOME: Position := FMin;
    VK_END: Position := FMax;
  else
    Exit;
  end;
  Key := 0;
end;

procedure TW11RadialGauge.PaintTrack(P: TW11Painter; const R: TRect);
var
  Pal: PW11Palette;
  V: Integer;
  A, CX, CY, R1, R2: Single;
begin
  Pal := Palette;
  P.StrokeArc(R, FStartAngle - 90, FSweepAngle, FTrackWidth, Pal.ControlStrongStroke);
  if FPosition > FMin then
    P.StrokeArc(R, FStartAngle - 90, AngleOf(FPosition) - (FStartAngle - 90), FTrackWidth, Pal.Accent);
  if (FTickFrequency <= 0) or (FMax <= FMin) then Exit;
  { short ticks just inside the track }
  CX := (R.Left + R.Right) / 2;
  CY := (R.Top + R.Bottom) / 2;
  R1 := (R.Right - R.Left) / 2 - FTrackWidth - Scale(4);
  R2 := R1 - Scale(5);
  V := FMin;
  while V <= FMax do
  begin
    A := AngleOf(V) * Pi / 180;
    P.Line(CX + R1 * Cos(A), CY + R1 * Sin(A), CX + R2 * Cos(A), CY + R2 * Sin(A), 1, Pal.TextTertiary);
    Inc(V, FTickFrequency);
  end;
end;

procedure TW11RadialGauge.PaintNeedle(P: TW11Painter; const R: TRect);
var
  A, CX, CY, L: Single;
  Pal: PW11Palette;
begin
  Pal := Palette;
  CX := (R.Left + R.Right) / 2;
  CY := (R.Top + R.Bottom) / 2;
  L := (R.Right - R.Left) / 2 - FTrackWidth - Scale(8);
  A := AngleOf(FPosition) * Pi / 180;
  P.Line(CX, CY, CX + L * Cos(A), CY + L * Sin(A), ScaleF(3), Pal.TextPrimary);
  P.FillEllipseF(CX, CY, ScaleF(7), Pal.TextPrimary);
  P.FillEllipseF(CX, CY, ScaleF(3), Pal.ControlSolidFill);
end;

procedure TW11RadialGauge.PaintValue(P: TW11Painter; const R: TRect);
var
  F, FC: TW11FontSpec;
  CX, CY, Rad, Top: Integer;
  A: Single;
  Pal: PW11Palette;
begin
  Pal := Palette;
  CX := (R.Left + R.Right) div 2;
  CY := (R.Top + R.Bottom) div 2;
  Rad := (R.Right - R.Left) div 2;
  F := TextFont(txSubtitle);
  FC := TextFont(txCaption);
  if FShowValue then
  begin
    { under the hub when there is a needle, else in the middle }
    if FShowNeedle then Top := CY + Scale(12) else Top := CY - (F.Height + FC.Height) div 2;
    P.Text(W11Wide(IntToStr(FPosition)), Rect(CX - Rad, Top, CX + Rad, Top + F.Height + 4), F, Pal.TextPrimary,
      whCenter, wvCenter, []);
    if FUnits <> '' then
      P.Text(W11Wide(FUnits), Rect(CX - Rad, Top + F.Height + 4, CX + Rad, Top + F.Height + FC.Height + 8), FC,
        Pal.TextSecondary, whCenter, wvTop, [wtEllipsis]);
  end;
  { Min and Max under the ends of the arc (the middle of the track), when the arc leaves room }
  if FSweepAngle <= 300 then
  begin
    Dec(Rad, FTrackWidth div 2);
    A := AngleOf(FMin) * Pi / 180;
    Top := CY + Round(Rad * Sin(A)) + FTrackWidth div 2 + Scale(2);
    P.Text(W11Wide(IntToStr(FMin)), Rect(CX + Round(Rad * Cos(A)) - Scale(30), Top,
      CX + Round(Rad * Cos(A)) + Scale(30), Top + FC.Height + 4), FC, Pal.TextSecondary, whCenter, wvTop, []);
    A := AngleOf(FMax) * Pi / 180;
    Top := CY + Round(Rad * Sin(A)) + FTrackWidth div 2 + Scale(2);
    P.Text(W11Wide(IntToStr(FMax)), Rect(CX + Round(Rad * Cos(A)) - Scale(30), Top,
      CX + Round(Rad * Cos(A)) + Scale(30), Top + FC.Height + 4), FC, Pal.TextSecondary, whCenter, wvTop, []);
  end;
end;

procedure TW11RadialGauge.PaintContent(P: TW11Painter);
var
  R: TRect;
begin
  R := GaugeRect;
  PaintTrack(P, R);
  if FShowNeedle then PaintNeedle(P, R);
  PaintValue(P, R);
end;

{ ---- TW11Sparkline ---- }

constructor TW11Sparkline.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FShowLastPoint := True;
  Series.Add;
  Width := 120;
  Height := 32;
end;

function TW11Sparkline.GetData: string;
begin
  Result := Series[0].Data;
end;

procedure TW11Sparkline.SetData(const Value: string);
begin
  Series[0].Data := Value;
end;

function TW11Sparkline.GetColor: TColor;
begin
  Result := Series[0].Color;
end;

procedure TW11Sparkline.SetColor(Value: TColor);
begin
  Series[0].Color := Value;
end;

procedure TW11Sparkline.SetShowLastPoint(Value: Boolean);
begin
  FShowLastPoint := Value;
  Invalidate;
end;

procedure TW11Sparkline.PaintContent(P: TW11Painter);
var
  Plot: TRect;
  Lo, Hi: Double;
  N: Integer;
begin
  Plot := Rect(Scale(4), Scale(4), ClientWidth - Scale(4), ClientHeight - Scale(4));
  ValueRange(Lo, Hi);
  PaintSeries(P, 0, Plot, Lo, Hi);
  N := Series[0].Count;
  if FShowLastPoint and (N > 0) and KindHasPoints then
    P.FillEllipseF(PointX(N - 1, Plot), ValueToY(Series[0].Values[N - 1], Plot, Lo, Hi), ScaleF(3),
      SeriesColor(0));
end;

end.
