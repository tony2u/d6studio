{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11DateRange;

{ A range of dates: TW11DateRangePicker.

    TW11CalendarDatePicker (W11Pickers)
    +- TW11DateRangePicker      a field showing "start - end" that drops a
                                calendar: the first day clicked starts the
                                range, the second ends it (either order) and
                                closes the flyout; while the end is chosen the
                                days up to the one under the mouse are
                                highlighted.
    TW11CalendarFlyout (W11Pickers)
    +- TW11RangeCalendarFlyout  the calendar flyout with the range drawn on
                                it: a band under the days between the ends,
                                the two ends in the accent colour.

  It is the date picker with a second date: DateFormat, MinDate, MaxDate,
  FirstDayOfWeek, Header, PlaceholderText, the keys and the wheel are the date
  picker's; its Date is StartDate. The calendar (TW11Calendar) is the one of
  the date picker and the calendar view.

  Descendants: RangeText (the field's text), PaintRange on the flyout (the
  band and the ends), RangeColors (their colours). }

interface

uses Windows, Messages, SysUtils, Classes, Graphics, Controls, W11Paint, W11Theme, W11Visuals, W11Controls,
  W11Lists, W11Pickers;

type
  TW11RangeCalendarFlyout = class(TW11CalendarFlyout)
  private
    FStart, FEnd: TDateTime;
    FChoosingEnd: Boolean;
  protected
    procedure PaintContent(P: TW11Painter); override;
    { The range shown now: Start .. End, or Start .. the day under the mouse
      while the end is chosen; False when there is none. }
    function ShownRange(out First, Last: TDateTime): Boolean;
    { Draws the range First .. Last on the month page laid out in R, before
      (Under True: the band) or after (the two ends) the calendar paints. }
    procedure PaintRange(P: TW11Painter; const R: TRect; First, Last: TDateTime; Under: Boolean); virtual;
    { The band's colour and the ends' fill and text. }
    procedure RangeColors(out Band, EndFill, EndText: TW11Color); virtual;
  public
    { Starts showing Start .. End (0: none). }
    procedure SetRange(AStart, AEnd: TDateTime);
    { The first day was clicked: the end is chosen next. }
    procedure BeginEnd(AStart: TDateTime);
    property RangeStart: TDateTime read FStart;
    property RangeEnd: TDateTime read FEnd;
    property ChoosingEnd: Boolean read FChoosingEnd;
  end;

  TW11DateRangePicker = class(TW11CalendarDatePicker)
  private
    FEndDate: TDateTime;
    function GetStartDate: TDateTime;
    procedure SetStartDate(Value: TDateTime);
    procedure SetEndDate(Value: TDateTime);
    procedure RangeSelect(Sender: TObject);
  protected
    function CreateFlyout: TW11PopupWindow; override;
    procedure PrepareFlyout(AFlyout: TW11PopupWindow); override;
    function IsPlaceholderStored: Boolean; override;
    function DateText: WideString; override;
    { The field's text for Start .. End (End 0: the start alone). }
    function RangeText(AStart, AEnd: TDateTime): WideString; virtual;
    { One date as the field shows it (DateFormat, else the short date). }
    function FormatDay(Value: TDateTime): WideString;
  public
    constructor Create(AOwner: TComponent); override;
    { Sets both ends at once (in either order), with one OnChange. }
    procedure SetRange(AStart, AEnd: TDateTime);
    { The number of days in the range, both ends counted; 0 for none. }
    function DayCount: Integer;
  published
    { The date picker's date is the range's start. }
    property Date stored False;
    property EndDate: TDateTime read FEndDate write SetEndDate;
    property StartDate: TDateTime read GetStartDate write SetStartDate;
  end;

implementation

type
  { the protected members of the calendar, for the flyout that draws on it }
  TW11CalendarAccess = class(TW11Calendar);

const
  DefaultRangePlaceholder = 'Pick a date range';

{ ---- TW11RangeCalendarFlyout ---- }

procedure TW11RangeCalendarFlyout.SetRange(AStart, AEnd: TDateTime);
begin
  FStart := Trunc(AStart);
  FEnd := Trunc(AEnd);
  FChoosingEnd := False;
  Invalidate;
end;

procedure TW11RangeCalendarFlyout.BeginEnd(AStart: TDateTime);
begin
  FStart := Trunc(AStart);
  FEnd := 0;
  FChoosingEnd := True;
  Invalidate;
end;

function TW11RangeCalendarFlyout.ShownRange(out First, Last: TDateTime): Boolean;
var
  C: TW11CalendarAccess;
  Hot: Integer;
  T: TDateTime;
begin
  C := TW11CalendarAccess(Calendar);
  First := FStart;
  Last := FEnd;
  if FChoosingEnd then
  begin
    Last := FStart;
    Hot := HotPart;
    if (Hot <> W11NoPart) and (PartIndex(Hot) >= 0) and (PartSub(Hot) = 0) and (C.Mode = cmMonth) then
      Last := C.CellDate(PartIndex(Hot));
  end;
  if Last = 0 then Last := First;
  if Last < First then
  begin
    T := First;
    First := Last;
    Last := T;
  end;
  Result := First <> 0;
end;

procedure TW11RangeCalendarFlyout.RangeColors(out Band, EndFill, EndText: TW11Color);
var
  Pal: PW11Palette;
begin
  Pal := Palette;
  Band := ArgbWithAlpha(Pal.Accent, $38);
  EndFill := W11ButtonColors(Pal^, bkAccent, wsRest).Fill;
  EndText := Pal.TextOnAccent;
end;

procedure TW11RangeCalendarFlyout.PaintRange(P: TW11Painter; const R: TRect; First, Last: TDateTime;
  Under: Boolean);
var
  C: TW11CalendarAccess;
  I, Row, Col, A, B: Integer;
  D: TDateTime;
  Circle, Seg: TRect;
  Band, EndFill, EndText: TW11Color;
begin
  C := TW11CalendarAccess(Calendar);
  if C.Mode <> cmMonth then Exit;
  RangeColors(Band, EndFill, EndText);
  if Under then
  begin
    if First = Last then Exit;
    { one rounded band a row, from its first day of the range to its last }
    for Row := 0 to C.CellCount div C.Cols - 1 do
    begin
      A := -1;
      B := -1;
      for Col := 0 to C.Cols - 1 do
      begin
        I := Row * C.Cols + Col;
        D := C.CellDate(I);
        if (D >= First) and (D <= Last) then
        begin
          if A < 0 then A := I;
          B := I;
        end;
      end;
      if A < 0 then Continue;
      Circle := C.CellCircle(C.CellRect(R, A));
      Seg := Circle;
      Seg.Right := C.CellCircle(C.CellRect(R, B)).Right;
      P.FillRoundRect(Seg, (Circle.Bottom - Circle.Top) / 2, Band);
    end;
  end
  else
    for I := 0 to C.CellCount - 1 do
    begin
      D := C.CellDate(I);
      if (D = First) or (D = Last) then
      begin
        Circle := C.CellCircle(C.CellRect(R, I));
        P.FillEllipse(Circle, EndFill);
        P.Text(C.CellText(I), Circle, TextFont(txBody), EndText, whCenter, wvCenter, []);
      end;
    end;
end;
procedure TW11RangeCalendarFlyout.PaintContent(P: TW11Painter);
var
  First, Last: TDateTime;
  Shown: Boolean;
begin
  Shown := ShownRange(First, Last);
  if Shown then PaintRange(P, ClientRect, First, Last, True);
  inherited PaintContent(P);
  if Shown then PaintRange(P, ClientRect, First, Last, False);
end;

{ ---- TW11DateRangePicker ---- }

constructor TW11DateRangePicker.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  PlaceholderText := DefaultRangePlaceholder;
  Width := 280;
end;

function TW11DateRangePicker.IsPlaceholderStored: Boolean;
begin
  Result := PlaceholderText <> DefaultRangePlaceholder;
end;

function TW11DateRangePicker.GetStartDate: TDateTime;
begin
  Result := Date;
end;

procedure TW11DateRangePicker.SetStartDate(Value: TDateTime);
begin
  Date := Value;
end;

procedure TW11DateRangePicker.SetEndDate(Value: TDateTime);
begin
  Value := Trunc(Value);
  if Value = FEndDate then Exit;
  FEndDate := Value;
  Invalidate;
  if not (csLoading in ComponentState) then
    Change;
end;

procedure TW11DateRangePicker.SetRange(AStart, AEnd: TDateTime);
var
  T: TDateTime;
  Changed: Boolean;
begin
  AStart := Trunc(AStart);
  AEnd := Trunc(AEnd);
  if (AEnd <> 0) and (AEnd < AStart) then
  begin
    T := AStart;
    AStart := AEnd;
    AEnd := T;
  end;
  Changed := (AStart <> Date) or (AEnd <> FEndDate);
  FEndDate := AEnd;
  if AStart <> Date then
    Date := AStart      { repaints and calls Change }
  else if Changed then
  begin
    Invalidate;
    Change;
  end;
end;

function TW11DateRangePicker.DayCount: Integer;
begin
  if Date = 0 then
    Result := 0
  else if FEndDate = 0 then
    Result := 1
  else
    Result := Abs(Trunc(FEndDate) - Trunc(Date)) + 1;
end;

function TW11DateRangePicker.FormatDay(Value: TDateTime): WideString;
begin
  Result := W11FormatDate(Value, DATE_SHORTDATE, W11Wide(DateFormat));
end;

function TW11DateRangePicker.RangeText(AStart, AEnd: TDateTime): WideString;
begin
  if AStart = 0 then
    Result := ''
  else if (AEnd = 0) or (AEnd = AStart) then
    Result := FormatDay(AStart)
  else
    Result := FormatDay(AStart) + ' ' + WideChar($2013) + ' ' + FormatDay(AEnd);
end;

function TW11DateRangePicker.DateText: WideString;
begin
  Result := RangeText(Date, FEndDate);
end;

function TW11DateRangePicker.CreateFlyout: TW11PopupWindow;
begin
  Result := TW11RangeCalendarFlyout.Create(Self);
  TW11RangeCalendarFlyout(Result).Calendar.OnSelect := RangeSelect;
end;

procedure TW11DateRangePicker.PrepareFlyout(AFlyout: TW11PopupWindow);
begin
  inherited PrepareFlyout(AFlyout);
  TW11RangeCalendarFlyout(AFlyout).SetRange(Date, FEndDate);
end;

procedure TW11DateRangePicker.RangeSelect(Sender: TObject);
var
  F: TW11RangeCalendarFlyout;
  Day: TDateTime;
begin
  F := TW11RangeCalendarFlyout(Flyout);
  Day := TW11Calendar(Sender).Date;
  if not F.ChoosingEnd then
    F.BeginEnd(Day)
  else
  begin
    CloseUp;
    SetRange(F.RangeStart, Day);
  end;
end;

end.
