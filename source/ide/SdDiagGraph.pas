{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDiagGraph;

{ D6 Studio - the Diagnostic Tools view's graphs: a running program's session (SdProcStats) on one time line. From
  the top: a ruler of the time since the session began; a lane of its events - the debugger's stops as bars as long
  as the program stood, exceptions as red diamonds, debug strings as grey squares -; Process Memory (the private
  bytes, the working set in a lighter line) and CPU (the share of all processors, filled) as graphs, the stops shaded
  across both. The whole session fits the width, at least MinSpan of it; a column of pixels holds the highest value
  of its samples, so that no peak is lost however long the session runs. Over the graphs the pointer shows a line and
  a hint of the time, the values and the events there. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, SdUI, SdProcStats;

type
  TSdDiagGraph = class(TSdControl)
  private
    FStats: TSdProcStats;              // shown (not owned); nil none
    FNote: string;                     // shown in the middle when there is nothing to draw
    FHoverX: Integer;                  // the pointer's line; -1 none
    FTextH: Integer;
    function Span: Cardinal;
    function Content: TRect;
    function TimeToX(T: Cardinal): Integer;
    function XToTime(X: Integer): Cardinal;
    procedure Layout(out Ruler, Lane, MemHead, MemPlot, CpuHead, CpuPlot: TRect);
    function MemoryMax: Int64;
    procedure CMHintShow(var Message: TCMHintShow); message CM_HINTSHOW;
    procedure CMFontChanged(var Message: TMessage); message CM_FONTCHANGED;
    procedure WMMouseLeave(var Message: TMessage); message WM_MOUSELEAVE;
  protected
    procedure PaintBuffer(C: TCanvas); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    { the session drawn (nil: none) and the note shown while it has no samples ('' none) }
    procedure ShowStats(Stats: TSdProcStats; const Note: string);
    { the height at which the graphs are readable: the ruler, the events and two plots of a few lines of text }
    function PreferredHeight: Integer;
    property Stats: TSdProcStats read FStats;
    property PopupMenu;
  end;

const
  MemoryColor = TColor($00227EE6);     // the private bytes
  CpuColor = TColor($00D77800);
  ExceptionColor = TColor($003834D1);

implementation

const
  MinSpan = 30000;                     // ms: the width shows at least this much of a session
  Pad = 6;                             // between the frame and the content, between the parts
  LaneH = 14;
  MinPlotLines = 4;                    // a plot's least height, in lines of text
  MaxHintEvents = 8;                   // the events a hint lists
  { the ruler's steps, in seconds: the first whose labels do not crowd }
  TickSteps: array[0..14] of Cardinal = (1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600, 7200, 14400);
  MemoryTitle = 'Process Memory (MB)';
  CpuTitle = 'CPU (% of all processors)';

constructor TSdDiagGraph.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Buffered := True;
  RedrawWhole := True;
  ShowHint := True;
  Hint := ' ';
  Color := clWindow;
  FHoverX := -1;
  FTextH := 15;
end;

procedure TSdDiagGraph.CMFontChanged(var Message: TMessage);
begin
  inherited;
  Canvas.Font := Font;
  FTextH := Canvas.TextHeight('Wg');
  Invalidate;
end;

procedure TSdDiagGraph.ShowStats(Stats: TSdProcStats; const Note: string);
begin
  FStats := Stats;
  FNote := Note;
  Invalidate;
end;

function TSdDiagGraph.PreferredHeight: Integer;
begin
  Result := 2 * Pad + FTextH + 4 + 2 + LaneH + 2 * (2 + FTextH + 4) + Pad + 2 * MinPlotLines * FTextH;
end;

function TSdDiagGraph.Span: Cardinal;
begin
  Result := MinSpan;
  if (FStats <> nil) and (FStats.Elapsed > Result) then Result := FStats.Elapsed;
end;

{ inside the padding (the frame is the view's) }
function TSdDiagGraph.Content: TRect;
begin
  Result := ClientRect;
  InflateRect(Result, -Pad, -Pad);
end;

function TSdDiagGraph.TimeToX(T: Cardinal): Integer;
var
  R: TRect;
begin
  R := Content;
  Result := R.Left + Round(T / Span * (R.Right - R.Left - 1));
end;

function TSdDiagGraph.XToTime(X: Integer): Cardinal;
var
  R: TRect;
begin
  R := Content;
  if X <= R.Left then Result := 0
  else Result := Round((X - R.Left) / (R.Right - R.Left - 1) * Span);
end;

procedure TSdDiagGraph.Layout(out Ruler, Lane, MemHead, MemPlot, CpuHead, CpuPlot: TRect);
var
  R: TRect;
  HeadH, PlotH: Integer;
begin
  R := Content;
  Ruler := Rect(R.Left, R.Top, R.Right, R.Top + FTextH + 4);
  Lane := Rect(R.Left, Ruler.Bottom + 2, R.Right, Ruler.Bottom + 2 + LaneH);
  HeadH := FTextH + 4;
  PlotH := (R.Bottom - Lane.Bottom - 2 * HeadH - Pad) div 2;
  if PlotH < 8 then PlotH := 8;
  MemHead := Rect(R.Left, Lane.Bottom + 2, R.Right, Lane.Bottom + 2 + HeadH);
  MemPlot := Rect(R.Left, MemHead.Bottom, R.Right, MemHead.Bottom + PlotH);
  CpuHead := Rect(R.Left, MemPlot.Bottom + Pad, R.Right, MemPlot.Bottom + Pad + HeadH);
  CpuPlot := Rect(R.Left, CpuHead.Bottom, R.Right, CpuHead.Bottom + PlotH);
end;

{ the memory graph's top: the highest value of the session and a tenth more, up to 1, 2 or 5 times a power of ten
  megabytes }
function TSdDiagGraph.MemoryMax: Int64;
const
  MB = 1024 * 1024;
var
  I: Integer;
  M: Int64;
  Step: Int64;
begin
  M := 0;
  for I := 0 to FStats.Count - 1 do
  begin
    if FStats[I].PrivateBytes > M then M := FStats[I].PrivateBytes;
    if FStats[I].WorkingSet > M then M := FStats[I].WorkingSet;
  end;
  M := M + M div 10;
  Step := MB;
  repeat
    if M <= Step then Break;
    if M <= 2 * Step then
    begin
      Step := 2 * Step;
      Break;
    end;
    if M <= 5 * Step then
    begin
      Step := 5 * Step;
      Break;
    end;
    Step := Step * 10;
  until False;
  Result := Step;
end;

procedure TSdDiagGraph.PaintBuffer(C: TCanvas);
var
  Ruler, Lane, MemHead, MemPlot, CpuHead, CpuPlot: TRect;
  Grid, Shade: TColor;
  MemMax: Int64;

  procedure Text(X, Y: Integer; const S: string; Ink: TColor);
  begin
    C.Font.Color := Ink;
    C.Brush.Style := bsClear;
    C.TextOut(X, Y, S);
    C.Brush.Style := bsSolid;
  end;

  procedure HLine(X1, X2, Y: Integer; Col: TColor);
  begin
    C.Pen.Color := Col;
    C.MoveTo(X1, Y);
    C.LineTo(X2, Y);
  end;

  procedure VLine(X, Y1, Y2: Integer; Col: TColor);
  begin
    C.Pen.Color := Col;
    C.MoveTo(X, Y1);
    C.LineTo(X, Y2);
  end;

  { a plot's ground: the stops shaded, the quarters lined, its frame }
  procedure Ground(const P: TRect);
  var
    I, X1, X2: Integer;
    E: TProcEvent;
  begin
    for I := 0 to FStats.EventCount - 1 do
    begin
      E := FStats.Events[I];
      if E.Kind <> peBreak then Continue;
      X1 := TimeToX(E.Time);
      X2 := TimeToX(E.EndTime);
      if X2 <= X1 then X2 := X1 + 1;
      C.Brush.Color := Shade;
      C.FillRect(Rect(X1, P.Top + 1, X2, P.Bottom - 1));
    end;
    for I := 1 to 3 do HLine(P.Left + 1, P.Right - 1, P.Top + (P.Bottom - P.Top) * I div 4, Grid);
    UIDrawBorder(C.Handle, P);
  end;

  { a line through the samples' values (Value 0: private bytes, 1: the working set, 2: the processor's share) up to
    Max; Filled: the area under it too }
  procedure Series(const P: TRect; Value: Integer; Max: Double; Col: TColor; Filled: Boolean);
  var
    Pts: array of TPoint;
    I, N, X, Y, H: Integer;
    S: TProcSample;
    V: Double;
  begin
    if (FStats.Count = 0) or (Max <= 0) then Exit;
    SetLength(Pts, FStats.Count + 2);
    N := 0;
    H := P.Bottom - P.Top - 2;
    for I := 0 to FStats.Count - 1 do
    begin
      S := FStats[I];
      case Value of
        0: V := S.PrivateBytes;
        1: V := S.WorkingSet;
      else
        V := S.Cpu;
      end;
      X := TimeToX(S.Time);
      Y := P.Bottom - 1 - Round(V / Max * H);
      if Y < P.Top + 1 then Y := P.Top + 1;
      { a column keeps its highest value }
      if (N > 0) and (Pts[N - 1].X = X) then
      begin
        if Y < Pts[N - 1].Y then Pts[N - 1].Y := Y;
      end
      else
      begin
        Pts[N] := Point(X, Y);
        Inc(N);
      end;
    end;
    if Filled then
    begin
      Pts[N] := Point(Pts[N - 1].X, P.Bottom - 1);
      Pts[N + 1] := Point(Pts[0].X, P.Bottom - 1);
      C.Brush.Color := UIBlend(Col, clWindow, 30);
      C.Pen.Color := C.Brush.Color;
      Polygon(C.Handle, Pts[0], N + 2);
    end;
    C.Pen.Color := Col;
    if N = 1 then
    begin
      C.MoveTo(Pts[0].X, Pts[0].Y);
      C.LineTo(Pts[0].X + 1, Pts[0].Y);
    end
    else
      Polyline(C.Handle, Pts[0], N);
  end;

  { a graph's title, its legend when there is room, its value now at the right }
  procedure Head(const R: TRect; const Title, Now: string; const Legend: array of string;
    const Colors: array of TColor);
  var
    X, I, W: Integer;
  begin
    Text(R.Left, R.Top + 1, Title, clWindowText);
    Text(R.Right - C.TextWidth(Now), R.Top + 1, Now, clWindowText);
    X := R.Left + C.TextWidth(Title) + 3 * Pad;
    W := 0;
    for I := 0 to High(Legend) do Inc(W, FTextH div 2 + 4 + C.TextWidth(Legend[I]) + 2 * Pad);
    if X + W > R.Right - C.TextWidth(Now) - Pad then Exit;
    for I := 0 to High(Legend) do
    begin
      C.Brush.Color := Colors[I];
      C.FillRect(Rect(X, R.Top + FTextH div 2 - 2, X + FTextH div 2, R.Top + FTextH div 2 + FTextH div 2 - 2));
      Inc(X, FTextH div 2 + 4);
      Text(X, R.Top + 1, Legend[I], clGrayText);
      Inc(X, C.TextWidth(Legend[I]) + 2 * Pad);
    end;
  end;

  procedure DrawRuler;
  var
    I, X, MinGap: Integer;
    Step, T: Cardinal;
  begin
    MinGap := C.TextWidth('0:00:00') + 2 * Pad;
    Step := TickSteps[High(TickSteps)];
    for I := 0 to High(TickSteps) do
      if TimeToX(TickSteps[I] * 1000) - TimeToX(0) >= MinGap then
      begin
        Step := TickSteps[I];
        Break;
      end;
    HLine(Ruler.Left, Ruler.Right, Ruler.Bottom - 1, Grid);
    T := 0;
    while T <= Span do
    begin
      X := TimeToX(T);
      VLine(X, Ruler.Bottom - 4, Ruler.Bottom, clBtnShadow);
      if T > 0 then
      begin
        VLine(X, MemPlot.Top + 1, MemPlot.Bottom - 1, Grid);
        VLine(X, CpuPlot.Top + 1, CpuPlot.Bottom - 1, Grid);
      end;
      if X + C.TextWidth(ProcTimeText(T)) <= Ruler.Right then Text(X + 2, Ruler.Top, ProcTimeText(T), clGrayText);
      Inc(T, Step * 1000);
    end;
  end;

  procedure DrawLane;
  var
    I, X, X2, M: Integer;
    E: TProcEvent;
    K: TProcEventKind;
    D: array[0..3] of TPoint;
  begin
    M := (Lane.Top + Lane.Bottom) div 2;
    for K := Low(K) to High(K) do
      for I := 0 to FStats.EventCount - 1 do
      begin
        E := FStats.Events[I];
        if E.Kind <> K then Continue;
        X := TimeToX(E.Time);
        case K of
          peBreak:
            begin
              X2 := TimeToX(E.EndTime);
              if X2 < X + 2 then X2 := X + 2;
              C.Brush.Color := UIBlend(clHighlight, clWindow, 45);
              C.FillRect(Rect(X, M - 3, X2, M + 3));
              C.Brush.Color := clHighlight;
              C.FillRect(Rect(X, M - 5, X + 2, M + 5));
            end;
          peOutput:
            begin
              C.Brush.Color := clGrayText;
              C.FillRect(Rect(X - 2, M - 2, X + 3, M + 3));
            end;
          peException:
            begin
              D[0] := Point(X, M - 5);
              D[1] := Point(X + 5, M);
              D[2] := Point(X, M + 5);
              D[3] := Point(X - 5, M);
              C.Brush.Color := ExceptionColor;
              C.Pen.Color := ExceptionColor;
              Polygon(C.Handle, D, 4);
            end;
        end;
      end;
  end;

var
  R: TRect;
  S: string;
begin
  R := ClientRect;
  C.Font := Font;
  C.Brush.Color := clWindow;
  C.FillRect(R);
  if (FStats = nil) or (FStats.Count = 0) then
  begin
    S := FNote;
    if S = '' then S := 'No program runs';
    C.Font.Color := clGrayText;
    InflateRect(R, -Pad, -Pad);
    DrawText(C.Handle, PChar(S), Length(S), R, DT_CENTER or DT_VCENTER or DT_WORDBREAK or DT_NOPREFIX);
    if FStats = nil then Exit;
    R := ClientRect;
  end;
  Layout(Ruler, Lane, MemHead, MemPlot, CpuHead, CpuPlot);
  Grid := UIBlend(clBtnShadow, clWindow, 25);
  Shade := UIBlend(clBtnShadow, clWindow, 20);
  Ground(MemPlot);
  Ground(CpuPlot);
  DrawRuler;
  DrawLane;
  if FStats.Count > 0 then
  begin
    MemMax := MemoryMax;
    Series(MemPlot, 1, MemMax, UIBlend(MemoryColor, clWindow, 45), False);
    Series(MemPlot, 0, MemMax, MemoryColor, False);
    Series(CpuPlot, 2, 100, CpuColor, True);
    { the scales' tops, where a plot has room for them }
    if MemPlot.Bottom - MemPlot.Top >= 2 * FTextH then
    begin
      Text(MemPlot.Left + 3, MemPlot.Top + 1, IntToStr(MemMax div (1024 * 1024)), clGrayText);
      Text(CpuPlot.Left + 3, CpuPlot.Top + 1, '100', clGrayText);
    end;
    Head(MemHead, MemoryTitle, ProcBytesText(FStats.Current(pcPrivate)), ['Private bytes', 'Working set'],
      [MemoryColor, UIBlend(MemoryColor, clWindow, 45)]);
    Head(CpuHead, CpuTitle, ProcCounterText(pcCpu, FStats.Current(pcCpu)), [], []);
  end;
  if FHoverX >= 0 then VLine(FHoverX, Ruler.Bottom, CpuPlot.Bottom, clGrayText);
end;

procedure TSdDiagGraph.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  R: TRect;
  H: Integer;
begin
  inherited;
  R := Content;
  if (FStats <> nil) and (FStats.Count > 0) and (X >= R.Left) and (X < R.Right) then H := X else H := -1;
  if H = FHoverX then Exit;
  FHoverX := H;
  UITrackMouseLeave(Handle);
  Invalidate;
end;

procedure TSdDiagGraph.WMMouseLeave(var Message: TMessage);
begin
  inherited;
  if FHoverX < 0 then Exit;
  FHoverX := -1;
  Invalidate;
end;

procedure TSdDiagGraph.CMHintShow(var Message: TCMHintShow);
var
  T: Cardinal;
  I, Best, X, Shown: Integer;
  S: TProcSample;
  E: TProcEvent;
  Txt: string;
begin
  Message.Result := 1;
  if (FStats = nil) or (FStats.Count = 0) then Exit;
  with Message.HintInfo^ do
  begin
    X := CursorPos.X;
    if (X < Content.Left) or (X >= Content.Right) then Exit;
    { the sample nearest the time under the pointer }
    T := XToTime(X);
    Best := 0;
    for I := 1 to FStats.Count - 1 do
      if Abs(Int64(FStats[I].Time) - T) < Abs(Int64(FStats[Best].Time) - T) then Best := I;
    S := FStats[Best];
    Txt := ProcTimeText(S.Time) + #13#10 +
      'CPU: ' + ProcCounterText(pcCpu, Round(S.Cpu * 100)) + #13#10 +
      'Private bytes: ' + ProcBytesText(S.PrivateBytes) + #13#10 +
      'Working set: ' + ProcBytesText(S.WorkingSet);
    { the events at the pointer: a stop that lasts over it, any other within a few pixels; MaxHintEvents of them }
    Shown := 0;
    for I := 0 to FStats.EventCount - 1 do
    begin
      E := FStats.Events[I];
      if ((E.Kind = peBreak) and (X >= TimeToX(E.Time) - 3) and (X <= TimeToX(E.EndTime) + 3)) or
        ((E.Kind <> peBreak) and (Abs(TimeToX(E.Time) - X) <= 4)) then
      begin
        if Shown < MaxHintEvents then
          Txt := Txt + #13#10 + ProcEventNames[E.Kind] + ' (' + ProcTimeText(E.Time) + '): ' + E.Text;
        Inc(Shown);
      end;
    end;
    if Shown > MaxHintEvents then Txt := Txt + #13#10 + Format('... and %d more', [Shown - MaxHintEvents]);
    HintStr := Txt;
    CursorRect := Rect(X, 0, X + 1, ClientHeight);
    Message.Result := 0;
  end;
end;

end.
