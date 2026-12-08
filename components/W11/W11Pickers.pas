{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Pickers;

{ Dates and times: TW11CalendarView, TW11CalendarDatePicker, TW11TimePicker.

  Class tree, and what to override in a descendant:

    TW11Calendar               the calendar itself, without a window: the
                               month, year and decade pages, their layout,
                               painting, hit testing, clicks and keys. A host
                               control owns one and hands it its rectangle,
                               its parts and its keys - the calendar view and
                               the date picker's flyout are such hosts, so the
                               calendar exists once. Override PaintHeader and
                               PaintCell for another look, CellEnabled for
                               dates that cannot be chosen (holidays ...).
    TW11CalendarView           a calendar on the form (TW11Control).
    TW11CalendarFlyout         a calendar in a flyout (TW11PopupWindow).
    TW11CustomDropDownField    (W11Lists) a field that drops a flyout down:
    |                          the frame, the text, a glyph at the right,
    |                          opening and closing, the keys passed on to the
    |                          flyout while it is open; the combo box's base
    |                          too.
    +- TW11CalendarDatePicker  a date; a calendar flyout.
    +- TW11TimePicker          a time in segments; a flyout of looping
                               columns (hours, minutes, AM / PM) with accept
                               and dismiss buttons.
    TW11TimeFlyout             that flyout.

  Names of months and days, the first day of the week, the 12 or 24 hour clock
  and the date's format come from Windows' user locale through its Unicode
  calls, so they read right in every language and in UTF-8 mode. }

interface

uses Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, W11Paint, W11Theme, W11Visuals, W11Lists,
  W11Controls;

type
  TW11FirstDayOfWeek = (fdLocale, fdSunday, fdMonday, fdTuesday, fdWednesday, fdThursday, fdFriday,
    fdSaturday);

  { The calendar's pages: the days of a month, the months of a year, the years
    of a decade. }
  TW11CalendarMode = (cmMonth, cmYear, cmDecade);

  TW11Calendar = class
  private
    FHost: TW11Control;
    FDate: TDateTime;
    FMinDate: TDateTime;
    FMaxDate: TDateTime;
    FFocus: TDateTime;
    FFirstDayOfWeek: TW11FirstDayOfWeek;
    FYear, FMonth: Word;
    FMode: TW11CalendarMode;
    FUsedKeyboard: Boolean;
    FOnSelect: TNotifyEvent;
    procedure SetDate(Value: TDateTime);
    procedure SetMode(Value: TW11CalendarMode);
    procedure SetFirstDayOfWeek(Value: TW11FirstDayOfWeek);
    procedure MoveFocus(Value: TDateTime);
  protected
    { The host repaints. }
    procedure Changed; virtual;
    { The rectangles of the calendar laid out in R. }
    function HeaderRect(const R: TRect): TRect;
    function TitleRect(const R: TRect): TRect;
    function PrevRect(const R: TRect): TRect;
    function NextRect(const R: TRect): TRect;
    function WeekdayRect(const R: TRect): TRect;
    function GridRect(const R: TRect): TRect;
    function CellRect(const R: TRect; Index: Integer): TRect;
    { The circle (a pill for months and years) a cell drawn in R shows. }
    function CellCircle(const R: TRect): TRect;
    { The cells of the page: 42 days, 16 months, 16 years. }
    function Cols: Integer;
    function CellCount: Integer;
    { The date of a cell: the day, the month's first day, the year's 1 January. }
    function CellDate(Index: Integer): TDateTime;
    function CellIndexOf(Value: TDateTime): Integer;
    function CellText(Index: Integer): WideString; virtual;
    { True when the cell belongs to the page's month, year or decade. }
    function CellInPage(Index: Integer): Boolean;
    { True when the cell's day, month or year lies between MinDate and MaxDate. }
    function CellEnabled(Index: Integer): Boolean; virtual;
    function CellIsToday(Index: Integer): Boolean;
    function CellIsSelected(Index: Integer): Boolean;
    { The page's title: the month and year, the year, the decade. }
    function TitleText: WideString; virtual;
    { Draws the header: the title (a button that zooms out) and the arrows. }
    procedure PaintHeader(P: TW11Painter; const R: TRect); virtual;
    { Draws one cell in R in State; Focused draws the keyboard's focus. }
    procedure PaintCell(P: TW11Painter; const R: TRect; Index: Integer; State: TW11State;
      Focused: Boolean); virtual;
  public
    constructor Create(AHost: TW11Control);
    { Paints the calendar into R of the host; ShowFocus shows the keyboard's
      cell. }
    procedure Paint(P: TW11Painter; const R: TRect; ShowFocus: Boolean);
    { The part at (X, Y): the title MakePart(-1, 1), the arrows (-1, 2) and
      (-1, 3), a cell MakePart(Index, 0); W11NoPart elsewhere. }
    function PartAt(const R: TRect; X, Y: Integer): Integer;
    procedure Click(Part: Integer);
    { The calendar's keys; True when Key was one. Enter and Space choose. }
    function KeyDown(var Key: Word; Shift: TShiftState): Boolean;
    { One notch of the wheel: the next or previous page. }
    procedure Wheel(Delta: Integer);
    { The previous (-1) or next (1) page. }
    procedure Page(Delta: Integer);
    { Shows the month of Value (today when 0) as the month page. }
    procedure ShowDate(Value: TDateTime);
    { The first day of the week: 0 Sunday .. 6 Saturday. }
    function FirstDay: Integer;
    { The chosen date, 0 for none; setting it shows its month. }
    property Date: TDateTime read FDate write SetDate;
    { The range of dates that can be chosen; 0: no bound. }
    property MinDate: TDateTime read FMinDate write FMinDate;
    property MaxDate: TDateTime read FMaxDate write FMaxDate;
    property FirstDayOfWeek: TW11FirstDayOfWeek read FFirstDayOfWeek write SetFirstDayOfWeek;
    property Mode: TW11CalendarMode read FMode write SetMode;
    { True after the keyboard moved the focus cell, until the mouse clicks. }
    property UsedKeyboard: Boolean read FUsedKeyboard write FUsedKeyboard;
    property Host: TW11Control read FHost;
    { A date was chosen (a click on a day, Enter). }
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
  end;

  TW11CalendarView = class(TW11Control)
  private
    FCalendar: TW11Calendar;
    FOnChange: TNotifyEvent;
    function GetDate: TDateTime;
    procedure SetDate(Value: TDateTime);
    function GetMinDate: TDateTime;
    procedure SetMinDate(Value: TDateTime);
    function GetMaxDate: TDateTime;
    procedure SetMaxDate(Value: TDateTime);
    function GetFirstDayOfWeek: TW11FirstDayOfWeek;
    procedure SetFirstDayOfWeek(Value: TW11FirstDayOfWeek);
    procedure CalendarSelect(Sender: TObject);
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure PaintSurface(P: TW11Painter); override;
    procedure PaintContent(P: TW11Painter); override;
    procedure PaintFocus(P: TW11Painter); override;
    function CornerRadius: Single; override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    { A date was chosen: OnChange. }
    procedure Change; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    property Calendar: TW11Calendar read FCalendar;
  published
    property Date: TDateTime read GetDate write SetDate;
    property FirstDayOfWeek: TW11FirstDayOfWeek read GetFirstDayOfWeek write SetFirstDayOfWeek default fdLocale;
    property MaxDate: TDateTime read GetMaxDate write SetMaxDate;
    property MinDate: TDateTime read GetMinDate write SetMinDate;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  TW11CalendarFlyout = class(TW11PopupWindow)
  private
    FCalendar: TW11Calendar;
  protected
    procedure PaintContent(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    property Calendar: TW11Calendar read FCalendar;
  end;

  TW11CalendarDatePicker = class(TW11CustomDropDownField)
  private
    FDate: TDateTime;
    FMinDate: TDateTime;
    FMaxDate: TDateTime;
    FDateFormat: string;
    FFirstDayOfWeek: TW11FirstDayOfWeek;
    FOnChange: TNotifyEvent;
    procedure SetDate(Value: TDateTime);
    procedure SetDateFormat(const Value: string);
    procedure CalendarSelect(Sender: TObject);
  protected
    function CreateFlyout: TW11PopupWindow; override;
    procedure PrepareFlyout(AFlyout: TW11PopupWindow); override;
    function FlyoutSize: TSize; override;
    procedure PaintFieldContent(P: TW11Painter; const R: TRect); override;
    function FieldGlyph: TW11Icon; override;
    procedure FlyoutKeyDown(var Key: Word; Shift: TShiftState); override;
    procedure FlyoutWheel(WheelDelta: Integer; MousePos: TPoint); override;
    function IsPlaceholderStored: Boolean; override;
    { The date as the field shows it. }
    function DateText: WideString; virtual;
    { The date changed: OnChange. }
    procedure Change; virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    { The date, 0 for none. }
    property Date: TDateTime read FDate write SetDate;
    { Windows' date picture (d, dd, ddd, dddd, M, MM, MMM, MMMM, yy, yyyy and
      text in quotes); empty: the user's short date. }
    property DateFormat: string read FDateFormat write SetDateFormat;
    property FirstDayOfWeek: TW11FirstDayOfWeek read FFirstDayOfWeek write FFirstDayOfWeek default fdLocale;
    property Header;
    property MaxDate: TDateTime read FMaxDate write FMaxDate;
    property MinDate: TDateTime read FMinDate write FMinDate;
    property PlaceholderText;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  TW11ClockIdentifier = (ciLocale, ci12Hour, ci24Hour);
  TW11TimeSegments = array of WideString;

  TW11TimeColumn = record
    Count: Integer;      { the values }
    Index: Integer;      { the value in the middle row }
    Loop: Boolean;       { the values go round (hours, minutes); AM / PM does not }
  end;

  TW11TimeFlyout = class(TW11PopupWindow)
  private
    FCols: array of TW11TimeColumn;
    FActive: Integer;
    FUse12: Boolean;
    FIncrement: Integer;
    FAM, FPM: WideString;
    FUsedKeyboard: Boolean;
    FOnAccept: TNotifyEvent;
  protected
    procedure PaintContent(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    { The text of value Index of column Col. }
    function ValueText(Col, Index: Integer): WideString; virtual;
    { Columns of one's own in place of a time's (a duration's hours, minutes and seconds): Counts[I]
      values in column I, Indexes[I] in its middle row, every column going round; ValueText gives
      their texts. }
    procedure SetColumns(const Counts, Indexes: array of Integer);
    { The value in the middle row of column Col. }
    function ColumnIndex(Col: Integer): Integer;
    function RowHeight: Integer;
    function ColumnWidth: Integer;
    function RowRect(Col, Row: Integer): TRect;
    function AcceptRect: TRect;
    function DismissRect: TRect;
  public
    { The rows shown in each column; the middle one is the value. }
    class function VisibleRows: Integer;
    { Fills the columns for a time of Hour (0 .. 23) and Minute. }
    procedure Setup(Hour, Minute: Integer; Use12: Boolean; Increment: Integer; const AM, PM: WideString);
    { Moves column Col by Delta values. }
    procedure Step(Col, Delta: Integer);
    { The keys: Up / Down change the active column, Left / Right choose it, Enter
      accepts, Esc closes. True when Key was one. }
    function HandleKey(var Key: Word; Shift: TShiftState): Boolean;
    { One notch of the wheel on the column under Pos (client), else the active one. }
    procedure Wheel(WheelDelta: Integer; Pos: TPoint);
    procedure Accept;
    { The time the columns show. }
    function Time: TDateTime;
    { The flyout's height for its rows and buttons. }
    function NeededHeight: Integer;
    { The top of the middle row, from the flyout's top. }
    function MiddleTop: Integer;
    property OnAccept: TNotifyEvent read FOnAccept write FOnAccept;
  end;

  { A field of time segments that drops looping columns: the base of the time picker and the
    duration picker, its properties protected for a descendant to publish what it needs. }
  TW11CustomTimePicker = class(TW11CustomDropDownField)
  private
    FTime: TDateTime;
    FClock: TW11ClockIdentifier;
    FMinuteIncrement: Integer;
    FOnChange: TNotifyEvent;
    procedure SetTime(Value: TDateTime);
    procedure SetClock(Value: TW11ClockIdentifier);
    procedure SetMinuteIncrement(Value: Integer);
    procedure FlyoutAccept(Sender: TObject);
  protected
    function CreateFlyout: TW11PopupWindow; override;
    procedure PrepareFlyout(AFlyout: TW11PopupWindow); override;
    function FlyoutSize: TSize; override;
    function FlyoutOrigin(const Anchor: TRect; const Size: TSize): TPoint; override;
    procedure PaintFieldContent(P: TW11Painter; const R: TRect); override;
    function FieldGlyph: TW11Icon; override;
    procedure FlyoutKeyDown(var Key: Word; Shift: TShiftState); override;
    procedure FlyoutWheel(WheelDelta: Integer; MousePos: TPoint); override;
    { True when the clock shows 12 hours and AM / PM. }
    function Use12Hour: Boolean;
    { The texts of the field's segments: hour, minute, and AM / PM. }
    function SegmentTexts: TW11TimeSegments; virtual;
    { The texts of AM and PM in the user's locale. }
    procedure PeriodTexts(out AM, PM: WideString);
    { The time changed: OnChange. }
    procedure Change; virtual;
    property ClockIdentifier: TW11ClockIdentifier read FClock write SetClock default ciLocale;
    { The minutes' column steps by this. }
    property MinuteIncrement: Integer read FMinuteIncrement write SetMinuteIncrement default 1;
    { The time (the time part of a TDateTime). }
    property Time: TDateTime read FTime write SetTime;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  { WinUI's TimePicker: a time in segments, its flyout of looping columns (hours, minutes, AM / PM)
    with accept and dismiss buttons. }
  TW11TimePicker = class(TW11CustomTimePicker)
  published
    property ClockIdentifier;
    property Header;
    property MinuteIncrement;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property Time;
    property OnChange;
  end;

{ Value formatted by Windows' user locale through the Unicode call (right in UTF-8 mode too): with
  Picture (a date picture such as 'dd MMMM yyyy'), else by Flags (DATE_SHORTDATE, DATE_LONGDATE,
  DATE_YEARMONTH). }
function W11FormatDate(Value: TDateTime; Flags: Cardinal; const Picture: WideString): WideString;

{ The user's first day of the week (Windows' locale): 0 Sunday .. 6 Saturday. }
function W11LocaleFirstDay: Integer;

implementation

uses W11Compat;

type
  { the protected members of a host control, for the calendar that paints in it }
  TW11HostAccess = class(TW11Control);

const
  LOCALE_SSHORTESTDAYNAME1 = $60;   { Monday; Windows Vista and later }
  DATE_YEARMONTH = $00000008;
  DefaultDatePlaceholder = 'Pick a date';
  PartTitle = 1;
  PartPrev = 2;
  PartNext = 3;
  PartAccept = 1;
  PartDismiss = 2;

{ ---- the user's locale, through the Unicode calls ---- }

function LocaleText(LCType: Cardinal): WideString;
var
  Buf: array[0..95] of WideChar;
begin
  if GetLocaleInfoW(LOCALE_USER_DEFAULT, LCType, Buf, Length(Buf)) > 0 then
    Result := Buf
  else
    Result := '';
end;

function W11LocaleFirstDay: Integer;
begin
  { LOCALE_IFIRSTDAYOFWEEK: 0 Monday .. 6 Sunday }
  Result := (StrToIntDef(LocaleText(LOCALE_IFIRSTDAYOFWEEK), 0) + 1) mod 7;
end;

function Locale12Hour: Boolean;
begin
  Result := LocaleText(LOCALE_ITIME) = '0';
end;

{ The shortest name of a day, Day 0 Sunday .. 6 Saturday. }
function DayName(Day: Integer): WideString;
begin
  Result := LocaleText(LOCALE_SSHORTESTDAYNAME1 + Cardinal((Day + 6) mod 7));
  if Result = '' then
    Result := LocaleText(LOCALE_SABBREVDAYNAME1 + Cardinal((Day + 6) mod 7));
end;

function MonthAbbrev(Month: Integer): WideString;
begin
  Result := LocaleText(LOCALE_SABBREVMONTHNAME1 + Cardinal(Month - 1));
end;

{ Value formatted by Windows: with Picture (Windows' date picture), else by Flags. }
function W11FormatDate(Value: TDateTime; Flags: Cardinal; const Picture: WideString): WideString;
var
  ST: TSystemTime;
  Buf: array[0..127] of WideChar;
  P: PWideChar;
begin
  DateTimeToSystemTime(Value, ST);
  if Picture <> '' then
  begin
    P := PWideChar(Picture);
    Flags := 0;
  end
  else
    P := nil;
  if GetDateFormatW(LOCALE_USER_DEFAULT, Flags, @ST, P, Buf, Length(Buf)) > 0 then
    Result := Buf
  else
    Result := W11Wide(DateToStr(Value));
end;

function DaysOf(Year, Month: Word): Integer;
begin
  Result := MonthDays[IsLeapYear(Year), Month];
end;

{ ---- TW11Calendar ---- }

constructor TW11Calendar.Create(AHost: TW11Control);
begin
  inherited Create;
  FHost := AHost;
  ShowDate(0);
end;

procedure TW11Calendar.Changed;
begin
  FHost.Invalidate;
end;

function TW11Calendar.FirstDay: Integer;
begin
  if FFirstDayOfWeek = fdLocale then
    Result := W11LocaleFirstDay
  else
    Result := Ord(FFirstDayOfWeek) - Ord(fdSunday);
end;

procedure TW11Calendar.SetFirstDayOfWeek(Value: TW11FirstDayOfWeek);
begin
  FFirstDayOfWeek := Value;
  Changed;
end;

procedure TW11Calendar.ShowDate(Value: TDateTime);
var
  D: Word;
begin
  if Value = 0 then Value := SysUtils.Date;
  DecodeDate(Value, FYear, FMonth, D);
  FFocus := Trunc(Value);
  FMode := cmMonth;
  Changed;
end;

procedure TW11Calendar.SetDate(Value: TDateTime);
begin
  FDate := Trunc(Value);
  ShowDate(FDate);
end;

procedure TW11Calendar.SetMode(Value: TW11CalendarMode);
var
  D: Word;
begin
  FMode := Value;
  { the focus on the page's first cell of its kind: the shown month, its year }
  case Value of
    cmYear, cmDecade: FFocus := EncodeDate(FYear, FMonth, 1);
  else
    if CellIndexOf(FFocus) < 0 then
    begin
      DecodeDate(FFocus, FYear, D, D);
      FFocus := EncodeDate(FYear, FMonth, 1);
    end;
  end;
  Changed;
end;

function TW11Calendar.Cols: Integer;
begin
  if FMode = cmMonth then Result := 7 else Result := 4;
end;

function TW11Calendar.CellCount: Integer;
begin
  if FMode = cmMonth then Result := 42 else Result := 16;
end;

function TW11Calendar.CellDate(Index: Integer): TDateTime;
var
  First: TDateTime;
begin
  case FMode of
    cmYear: Result := EncodeDate(FYear + Index div 12, Index mod 12 + 1, 1);
    cmDecade: Result := EncodeDate(FYear div 10 * 10 + Index, 1, 1);
  else
    First := EncodeDate(FYear, FMonth, 1);
    Result := First - (DayOfWeek(First) - 1 - FirstDay + 7) mod 7 + Index;
  end;
end;

function TW11Calendar.CellIndexOf(Value: TDateTime): Integer;
var
  Y, M, D: Word;
begin
  DecodeDate(Value, Y, M, D);
  case FMode of
    cmYear: Result := (Y - FYear) * 12 + M - 1;
    cmDecade: Result := Y - FYear div 10 * 10;
  else
    Result := Trunc(Value) - Trunc(CellDate(0));
  end;
  if (Result < 0) or (Result >= CellCount) then
    Result := -1;
end;

function TW11Calendar.CellInPage(Index: Integer): Boolean;
var
  Y, M, D: Word;
begin
  case FMode of
    cmYear: Result := Index < 12;
    cmDecade: Result := Index < 10;
  else
    DecodeDate(CellDate(Index), Y, M, D);
    Result := M = FMonth;
  end;
end;

function TW11Calendar.CellEnabled(Index: Integer): Boolean;
var
  First, Last: TDateTime;
  Y, M, D: Word;
begin
  First := CellDate(Index);
  DecodeDate(First, Y, M, D);
  case FMode of
    cmYear: Last := First + DaysOf(Y, M) - 1;
    cmDecade: Last := EncodeDate(Y, 12, 31);
  else
    Last := First;
  end;
  Result := ((FMinDate = 0) or (Last >= Trunc(FMinDate))) and ((FMaxDate = 0) or (First <= Trunc(FMaxDate)));
end;

function TW11Calendar.CellIsToday(Index: Integer): Boolean;
begin
  Result := CellIndexOf(SysUtils.Date) = Index;
end;

function TW11Calendar.CellIsSelected(Index: Integer): Boolean;
begin
  Result := (FDate <> 0) and (CellIndexOf(FDate) = Index);
end;

function TW11Calendar.CellText(Index: Integer): WideString;
var
  Y, M, D: Word;
begin
  DecodeDate(CellDate(Index), Y, M, D);
  case FMode of
    cmYear: Result := MonthAbbrev(M);
    cmDecade: Result := IntToStr(Y);
  else
    Result := IntToStr(D);
  end;
end;

function TW11Calendar.TitleText: WideString;
var
  Start: Integer;
begin
  case FMode of
    cmYear: Result := IntToStr(FYear);
    cmDecade:
      begin
        Start := FYear div 10 * 10;
        Result := IntToStr(Start) + ' - ' + IntToStr(Start + 9);
      end;
  else
    Result := W11FormatDate(EncodeDate(FYear, FMonth, 1), DATE_YEARMONTH, '');
  end;
end;

function TW11Calendar.HeaderRect(const R: TRect): TRect;
var
  H: TW11HostAccess;
begin
  H := TW11HostAccess(FHost);
  Result := Rect(R.Left + H.Scale(8), R.Top + H.Scale(4), R.Right - H.Scale(8), R.Top + H.Scale(48));
end;

function TW11Calendar.NextRect(const R: TRect): TRect;
var
  Hd: TRect;
  S, CY: Integer;
begin
  Hd := HeaderRect(R);
  S := TW11HostAccess(FHost).Scale(32);
  CY := (Hd.Top + Hd.Bottom) div 2;
  Result := Rect(Hd.Right - S, CY - S div 2, Hd.Right, CY - S div 2 + S);
end;

function TW11Calendar.PrevRect(const R: TRect): TRect;
begin
  Result := NextRect(R);
  OffsetRect(Result, -(Result.Right - Result.Left) - TW11HostAccess(FHost).Scale(4), 0);
end;

function TW11Calendar.TitleRect(const R: TRect): TRect;
var
  Hd: TRect;
  S: Integer;
begin
  Hd := HeaderRect(R);
  S := TW11HostAccess(FHost).Scale(32);
  Result := Rect(Hd.Left, (Hd.Top + Hd.Bottom) div 2 - S div 2, PrevRect(R).Left - TW11HostAccess(FHost).Scale(8),
    (Hd.Top + Hd.Bottom) div 2 - S div 2 + S);
end;

function TW11Calendar.WeekdayRect(const R: TRect): TRect;
var
  H: TW11HostAccess;
begin
  H := TW11HostAccess(FHost);
  Result := Rect(R.Left + H.Scale(4), HeaderRect(R).Bottom + H.Scale(4), R.Right - H.Scale(4),
    HeaderRect(R).Bottom + H.Scale(32));
end;

function TW11Calendar.GridRect(const R: TRect): TRect;
var
  H: TW11HostAccess;
begin
  H := TW11HostAccess(FHost);
  if FMode = cmMonth then
    Result := Rect(R.Left + H.Scale(4), WeekdayRect(R).Bottom, R.Right - H.Scale(4), R.Bottom - H.Scale(4))
  else
    Result := Rect(R.Left + H.Scale(4), HeaderRect(R).Bottom + H.Scale(8), R.Right - H.Scale(4),
      R.Bottom - H.Scale(4));
end;

function TW11Calendar.CellRect(const R: TRect; Index: Integer): TRect;
var
  G: TRect;
  C, Row, Rows: Integer;
begin
  G := GridRect(R);
  C := Index mod Cols;
  Row := Index div Cols;
  Rows := CellCount div Cols;
  Result := Rect(G.Left + MulDiv(G.Right - G.Left, C, Cols), G.Top + MulDiv(G.Bottom - G.Top, Row, Rows),
    G.Left + MulDiv(G.Right - G.Left, C + 1, Cols), G.Top + MulDiv(G.Bottom - G.Top, Row + 1, Rows));
end;

procedure TW11Calendar.Paint(P: TW11Painter; const R: TRect; ShowFocus: Boolean);
var
  H: TW11HostAccess;
  I, Day, FocusIndex: Integer;
  W: TRect;
  Hd: TRect;
begin
  H := TW11HostAccess(FHost);
  PaintHeader(P, R);
  Hd := HeaderRect(R);
  P.Line(R.Left, Hd.Bottom, R.Right, Hd.Bottom, 1, H.Palette.Divider);
  if FMode = cmMonth then
    for I := 0 to 6 do
    begin
      W := CellRect(R, I);
      W.Top := WeekdayRect(R).Top;
      W.Bottom := WeekdayRect(R).Bottom;
      Day := (FirstDay + I) mod 7;
      P.Text(DayName(Day), W, H.TextFont(txCaption), H.Palette.TextPrimary, whCenter, wvCenter, []);
    end;
  if ShowFocus then FocusIndex := CellIndexOf(FFocus) else FocusIndex := -1;
  for I := 0 to CellCount - 1 do
    PaintCell(P, CellRect(R, I), I, H.PartState(MakePart(I, 0)), I = FocusIndex);
end;

procedure TW11Calendar.PaintHeader(P: TW11Painter; const R: TRect);
var
  H: TW11HostAccess;
  T: TRect;
  S: TW11State;
begin
  H := TW11HostAccess(FHost);
  T := TitleRect(R);
  S := H.PartState(MakePart(-1, PartTitle));
  if FMode = cmDecade then
    S := wsRest;   { the decade is the outermost page }
  P.FillRoundRect(T, H.CornerRadius, W11ButtonColors(H.Palette^, bkSubtle, S).Fill);
  Inc(T.Left, H.Scale(8));
  P.Text(TitleText, T, H.TextFont(txBodyStrong), W11TextColor(H.Palette^, S), whLeft, wvCenter, [wtEllipsis]);
  W11DrawGlyphButton(P, PrevRect(R), icoChevronUp, H.Scale(12), H.PartState(MakePart(-1, PartPrev)), H.Palette^,
    H.Dpi);
  W11DrawGlyphButton(P, NextRect(R), icoChevronDown, H.Scale(12), H.PartState(MakePart(-1, PartNext)), H.Palette^,
    H.Dpi);
end;

function TW11Calendar.CellCircle(const R: TRect): TRect;
var
  H: TW11HostAccess;
  D: Integer;
begin
  H := TW11HostAccess(FHost);
  { the day's circle (a pill for the wider months and years) }
  D := R.Bottom - R.Top - H.Scale(6);
  if FMode = cmMonth then
  begin
    if R.Right - R.Left - H.Scale(4) < D then D := R.Right - R.Left - H.Scale(4);
    Result := Rect((R.Left + R.Right - D) div 2, (R.Top + R.Bottom - D) div 2, (R.Left + R.Right - D) div 2 + D,
      (R.Top + R.Bottom - D) div 2 + D);
  end
  else
    Result := Rect(R.Left + H.Scale(4), (R.Top + R.Bottom - D) div 2, R.Right - H.Scale(4),
      (R.Top + R.Bottom - D) div 2 + D);
end;

procedure TW11Calendar.PaintCell(P: TW11Painter; const R: TRect; Index: Integer; State: TW11State;
  Focused: Boolean);
var
  H: TW11HostAccess;
  Pal: PW11Palette;
  D: Integer;
  C: TRect;
  TextColor, Fill: TW11Color;
  Enabled: Boolean;
begin
  H := TW11HostAccess(FHost);
  Pal := H.Palette;
  Enabled := CellEnabled(Index) and FHost.Enabled;
  if not Enabled then State := wsDisabled;
  C := CellCircle(R);
  D := C.Bottom - C.Top;
  if not Enabled then
    TextColor := Pal.TextDisabled
  else if not CellInPage(Index) then
    TextColor := Pal.TextTertiary
  else
    TextColor := Pal.TextPrimary;
  if CellIsToday(Index) and Enabled then
  begin
    Fill := W11ButtonColors(Pal^, bkAccent, State).Fill;
    P.FillRoundRect(C, D / 2, Fill);
    TextColor := Pal.TextOnAccent;
    if CellIsSelected(Index) then
    begin
      InflateRect(C, -H.Scale(2), -H.Scale(2));
      P.StrokeRoundRect(C, D / 2 - H.ScaleF(2), H.ScaleF(1), Pal.TextOnAccent);
      InflateRect(C, H.Scale(2), H.Scale(2));
    end;
  end
  else
  begin
    P.FillRoundRect(C, D / 2, W11ButtonColors(Pal^, bkSubtle, State).Fill);
    if CellIsSelected(Index) then
    begin
      P.StrokeRoundRect(C, D / 2, H.ScaleF(1), Pal.Accent);
      if Enabled then TextColor := Pal.AccentText;
    end;
  end;
  P.Text(CellText(Index), C, H.TextFont(txBody), TextColor, whCenter, wvCenter, []);
  if Focused then
  begin
    InflateRect(C, H.Scale(2), H.Scale(2));
    W11DrawFocus(P, C, D / 2 + H.ScaleF(2), Pal^, H.Dpi);
  end;
end;

function TW11Calendar.PartAt(const R: TRect; X, Y: Integer): Integer;
var
  I: Integer;
  Pt: TPoint;
begin
  Pt := Point(X, Y);
  Result := W11NoPart;
  if PtInRect(PrevRect(R), Pt) then
    Result := MakePart(-1, PartPrev)
  else if PtInRect(NextRect(R), Pt) then
    Result := MakePart(-1, PartNext)
  else if PtInRect(TitleRect(R), Pt) then
  begin
    if FMode <> cmDecade then
      Result := MakePart(-1, PartTitle);
  end
  else if PtInRect(GridRect(R), Pt) then
    for I := 0 to CellCount - 1 do
      if PtInRect(CellRect(R, I), Pt) then
      begin
        if CellEnabled(I) then
          Result := MakePart(I, 0);
        Exit;
      end;
end;

procedure TW11Calendar.Page(Delta: Integer);
var
  Y, M, D: Word;
  V: TDateTime;
begin
  case FMode of
    cmYear: Inc(FYear, Delta);
    cmDecade: Inc(FYear, Delta * 10);
  else
    V := IncMonth(EncodeDate(FYear, FMonth, 1), Delta);
    DecodeDate(V, Y, M, D);
    FYear := Y;
    FMonth := M;
  end;
  Changed;
end;

procedure TW11Calendar.Wheel(Delta: Integer);
begin
  if Delta > 0 then Page(-1) else Page(1);
end;

procedure TW11Calendar.Click(Part: Integer);
var
  I: Integer;
  Y, M, D: Word;
begin
  FUsedKeyboard := False;
  if PartIndex(Part) < 0 then
    case PartSub(Part) of
      PartPrev: Page(-1);
      PartNext: Page(1);
      PartTitle: if FMode = cmMonth then SetMode(cmYear) else SetMode(cmDecade);
    end
  else
  begin
    I := PartIndex(Part);
    DecodeDate(CellDate(I), Y, M, D);
    case FMode of
      cmDecade:
        begin
          FYear := Y;
          SetMode(cmYear);
        end;
      cmYear:
        begin
          FYear := Y;
          FMonth := M;
          SetMode(cmMonth);
        end;
    else
      FDate := CellDate(I);
      FFocus := FDate;
      if M <> FMonth then
      begin
        FYear := Y;
        FMonth := M;
      end;
      Changed;
      if Assigned(FOnSelect) then
        FOnSelect(Self);
    end;
  end;
end;

procedure TW11Calendar.MoveFocus(Value: TDateTime);
var
  Y, M, D: Word;
begin
  if (FMinDate <> 0) and (Value < Trunc(FMinDate)) then Value := Trunc(FMinDate);
  if (FMaxDate <> 0) and (Value > Trunc(FMaxDate)) then Value := Trunc(FMaxDate);
  FFocus := Value;
  { the page follows the focus }
  DecodeDate(Value, Y, M, D);
  case FMode of
    cmYear: FYear := Y;
    cmDecade: if CellIndexOf(Value) < 0 then FYear := Y;
  else
    FYear := Y;
    FMonth := M;
  end;
  FUsedKeyboard := True;
  Changed;
end;

function TW11Calendar.KeyDown(var Key: Word; Shift: TShiftState): Boolean;
var
  Y, M, D: Word;
  Step, Big: Integer;
begin
  Result := True;
  DecodeDate(FFocus, Y, M, D);
  if Key in [VK_RETURN, VK_SPACE] then
  begin
    FUsedKeyboard := True;
    if CellIndexOf(FFocus) >= 0 then
      Click(MakePart(CellIndexOf(FFocus), 0));
    Exit;
  end;
  case FMode of
    cmMonth:
      case Key of
        VK_LEFT: MoveFocus(FFocus - 1);
        VK_RIGHT: MoveFocus(FFocus + 1);
        VK_UP: MoveFocus(FFocus - 7);
        VK_DOWN: MoveFocus(FFocus + 7);
        VK_PRIOR: MoveFocus(IncMonth(FFocus, -1));
        VK_NEXT: MoveFocus(IncMonth(FFocus, 1));
        VK_HOME: MoveFocus(EncodeDate(Y, M, 1));
        VK_END: MoveFocus(EncodeDate(Y, M, DaysOf(Y, M)));
      else
        Result := False;
      end;
  else
    begin
      { a month (year page) or a year (decade page) at a time }
      if FMode = cmYear then begin Step := 1; Big := 12; end else begin Step := 12; Big := 120; end;
      case Key of
        VK_LEFT: MoveFocus(IncMonth(FFocus, -Step));
        VK_RIGHT: MoveFocus(IncMonth(FFocus, Step));
        VK_UP: MoveFocus(IncMonth(FFocus, -4 * Step));
        VK_DOWN: MoveFocus(IncMonth(FFocus, 4 * Step));
        VK_PRIOR: MoveFocus(IncMonth(FFocus, -Big));
        VK_NEXT: MoveFocus(IncMonth(FFocus, Big));
      else
        Result := False;
      end;
    end;
  end;
end;

{ ---- TW11CalendarView ---- }

constructor TW11CalendarView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCalendar := TW11Calendar.Create(Self);
  FCalendar.OnSelect := CalendarSelect;
  Width := 300;
  Height := 340;
  TabStop := True;
end;

destructor TW11CalendarView.Destroy;
begin
  FCalendar.Free;
  inherited Destroy;
end;

function TW11CalendarView.GetDate: TDateTime;
begin
  Result := FCalendar.Date;
end;

procedure TW11CalendarView.SetDate(Value: TDateTime);
begin
  FCalendar.Date := Value;
end;

function TW11CalendarView.GetMinDate: TDateTime;
begin
  Result := FCalendar.MinDate;
end;

procedure TW11CalendarView.SetMinDate(Value: TDateTime);
begin
  FCalendar.MinDate := Value;
  Invalidate;
end;

function TW11CalendarView.GetMaxDate: TDateTime;
begin
  Result := FCalendar.MaxDate;
end;

procedure TW11CalendarView.SetMaxDate(Value: TDateTime);
begin
  FCalendar.MaxDate := Value;
  Invalidate;
end;

function TW11CalendarView.GetFirstDayOfWeek: TW11FirstDayOfWeek;
begin
  Result := FCalendar.FirstDayOfWeek;
end;

procedure TW11CalendarView.SetFirstDayOfWeek(Value: TW11FirstDayOfWeek);
begin
  FCalendar.FirstDayOfWeek := Value;
end;

procedure TW11CalendarView.CalendarSelect(Sender: TObject);
begin
  Change;
end;

procedure TW11CalendarView.Change;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TW11CalendarView.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  Msg.Result := Msg.Result or DLGC_WANTARROWS;
end;

procedure TW11CalendarView.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if FCalendar.KeyDown(Key, Shift) then
    Key := 0;
end;

procedure TW11CalendarView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FCalendar.UsedKeyboard := False;
  inherited MouseDown(Button, Shift, X, Y);
end;

function TW11CalendarView.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
  if not Result then
  begin
    FCalendar.Wheel(WheelDelta);
    Result := True;
  end;
end;

function TW11CalendarView.CornerRadius: Single;
begin
  Result := ScaleF(8);
end;

procedure TW11CalendarView.PaintSurface(P: TW11Painter);
begin
  P.FillRoundRect(ClientRect, CornerRadius, Palette.CardBackground);
  P.StrokeRoundRect(ClientRect, CornerRadius, 1, Palette.CardStroke);
end;

procedure TW11CalendarView.PaintContent(P: TW11Painter);
begin
  FCalendar.Paint(P, ClientRect, Focused and (FocusVisible or FCalendar.UsedKeyboard));
end;

procedure TW11CalendarView.PaintFocus(P: TW11Painter);
begin
  { the focus cell shows the focus }
end;

function TW11CalendarView.PartAt(X, Y: Integer): Integer;
begin
  Result := FCalendar.PartAt(ClientRect, X, Y);
end;

procedure TW11CalendarView.PartClick(Part: Integer);
begin
  FCalendar.Click(Part);
end;

{ ---- TW11CalendarFlyout ---- }

constructor TW11CalendarFlyout.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCalendar := TW11Calendar.Create(Self);
end;

destructor TW11CalendarFlyout.Destroy;
begin
  FCalendar.Free;
  inherited Destroy;
end;

procedure TW11CalendarFlyout.PaintContent(P: TW11Painter);
begin
  FCalendar.Paint(P, ClientRect, FCalendar.UsedKeyboard);
end;

function TW11CalendarFlyout.PartAt(X, Y: Integer): Integer;
begin
  Result := FCalendar.PartAt(ClientRect, X, Y);
end;

procedure TW11CalendarFlyout.PartClick(Part: Integer);
begin
  FCalendar.Click(Part);
end;

{ ---- TW11CalendarDatePicker ---- }

constructor TW11CalendarDatePicker.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  PlaceholderText := DefaultDatePlaceholder;
end;

function TW11CalendarDatePicker.IsPlaceholderStored: Boolean;
begin
  Result := PlaceholderText <> DefaultDatePlaceholder;
end;

procedure TW11CalendarDatePicker.SetDate(Value: TDateTime);
begin
  Value := Trunc(Value);
  if Value = FDate then Exit;
  FDate := Value;
  Invalidate;
  if not (csLoading in ComponentState) then
    Change;
end;

procedure TW11CalendarDatePicker.SetDateFormat(const Value: string);
begin
  FDateFormat := Value;
  Invalidate;
end;

procedure TW11CalendarDatePicker.Change;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

function TW11CalendarDatePicker.DateText: WideString;
begin
  if FDate = 0 then
    Result := ''
  else
    Result := W11FormatDate(FDate, DATE_SHORTDATE, W11Wide(FDateFormat));
end;

function TW11CalendarDatePicker.CreateFlyout: TW11PopupWindow;
begin
  Result := TW11CalendarFlyout.Create(Self);
  TW11CalendarFlyout(Result).Calendar.OnSelect := CalendarSelect;
end;

procedure TW11CalendarDatePicker.PrepareFlyout(AFlyout: TW11PopupWindow);
var
  C: TW11Calendar;
begin
  C := TW11CalendarFlyout(AFlyout).Calendar;
  C.MinDate := FMinDate;
  C.MaxDate := FMaxDate;
  C.FirstDayOfWeek := FFirstDayOfWeek;
  C.UsedKeyboard := False;
  C.Date := FDate;
end;

function TW11CalendarDatePicker.FlyoutSize: TSize;
begin
  Result.cx := Scale(300);
  Result.cy := Scale(340);
end;

procedure TW11CalendarDatePicker.CalendarSelect(Sender: TObject);
begin
  CloseUp;
  SetDate(TW11Calendar(Sender).Date);
end;

procedure TW11CalendarDatePicker.FlyoutKeyDown(var Key: Word; Shift: TShiftState);
begin
  if TW11CalendarFlyout(Flyout).Calendar.KeyDown(Key, Shift) then
    Key := 0
  else
    inherited FlyoutKeyDown(Key, Shift);
end;

procedure TW11CalendarDatePicker.FlyoutWheel(WheelDelta: Integer; MousePos: TPoint);
begin
  TW11CalendarFlyout(Flyout).Calendar.Wheel(WheelDelta);
end;

procedure TW11CalendarDatePicker.PaintFieldContent(P: TW11Painter; const R: TRect);
begin
  PaintFieldText(P, R, DateText);
end;

function TW11CalendarDatePicker.FieldGlyph: TW11Icon;
begin
  Result := icoCalendar;
end;

{ ---- TW11TimeFlyout ---- }

class function TW11TimeFlyout.VisibleRows: Integer;
begin
  Result := 7;
end;

function TW11TimeFlyout.RowHeight: Integer;
begin
  Result := Scale(40);
end;

function TW11TimeFlyout.MiddleTop: Integer;
begin
  Result := Scale(4) + (VisibleRows div 2) * RowHeight;
end;

function TW11TimeFlyout.NeededHeight: Integer;
begin
  Result := Scale(4) + VisibleRows * RowHeight + Scale(4) + Scale(40) + Scale(4);
end;

function TW11TimeFlyout.ColumnWidth: Integer;
begin
  if Length(FCols) = 0 then
    Result := ClientWidth
  else
    Result := (ClientWidth - Scale(8)) div Length(FCols);
end;

function TW11TimeFlyout.RowRect(Col, Row: Integer): TRect;
var
  X, Y: Integer;
begin
  X := Scale(4) + Col * ColumnWidth;
  Y := Scale(4) + Row * RowHeight;
  Result := Rect(X, Y, X + ColumnWidth, Y + RowHeight);
end;

function TW11TimeFlyout.AcceptRect: TRect;
var
  Top: Integer;
begin
  Top := Scale(4) + VisibleRows * RowHeight + Scale(4);
  Result := Rect(Scale(4), Top, ClientWidth div 2 - Scale(2), Top + Scale(40));
end;

function TW11TimeFlyout.DismissRect: TRect;
begin
  Result := AcceptRect;
  Result.Left := ClientWidth div 2 + Scale(2);
  Result.Right := ClientWidth - Scale(4);
end;

procedure TW11TimeFlyout.SetColumns(const Counts, Indexes: array of Integer);
var
  I: Integer;
begin
  SetLength(FCols, Length(Counts));
  for I := 0 to High(Counts) do
  begin
    FCols[I].Count := Counts[I];
    FCols[I].Index := Indexes[I];
    FCols[I].Loop := True;
  end;
  FUse12 := False;
  FActive := 0;
  FUsedKeyboard := False;
  Invalidate;
end;

function TW11TimeFlyout.ColumnIndex(Col: Integer): Integer;
begin
  Result := FCols[Col].Index;
end;

procedure TW11TimeFlyout.Setup(Hour, Minute: Integer; Use12: Boolean; Increment: Integer;
  const AM, PM: WideString);
begin
  FUse12 := Use12;
  if Increment < 1 then Increment := 1;
  FIncrement := Increment;
  FAM := AM;
  FPM := PM;
  if Use12 then SetLength(FCols, 3) else SetLength(FCols, 2);
  if Use12 then
  begin
    FCols[0].Count := 12;
    FCols[0].Index := Hour mod 12;     { index 0 shows 12 }
    FCols[2].Count := 2;
    FCols[2].Index := Hour div 12;
    FCols[2].Loop := False;
  end
  else
  begin
    FCols[0].Count := 24;
    FCols[0].Index := Hour;
  end;
  FCols[0].Loop := True;
  FCols[1].Count := (59 div Increment) + 1;
  FCols[1].Index := Minute div Increment;
  FCols[1].Loop := True;
  FActive := 0;
  FUsedKeyboard := False;
  Invalidate;
end;

function TW11TimeFlyout.ValueText(Col, Index: Integer): WideString;
begin
  case Col of
    0:
      if FUse12 then
      begin
        if Index = 0 then Result := '12' else Result := IntToStr(Index);
      end
      else
        Result := Format('%.2d', [Index]);
    1: Result := Format('%.2d', [Index * FIncrement]);
  else
    if Index = 0 then Result := FAM else Result := FPM;
  end;
end;

function TW11TimeFlyout.Time: TDateTime;
var
  H, M: Integer;
begin
  H := FCols[0].Index;
  if FUse12 then
    H := H + 12 * FCols[2].Index;
  M := FCols[1].Index * FIncrement;
  Result := EncodeTime(H, M, 0, 0);
end;

procedure TW11TimeFlyout.Step(Col, Delta: Integer);
begin
  if (Col < 0) or (Col > High(FCols)) then Exit;
  with FCols[Col] do
    if Loop then
      Index := ((Index + Delta) mod Count + Count) mod Count
    else
    begin
      Index := Index + Delta;
      if Index < 0 then Index := 0;
      if Index >= Count then Index := Count - 1;
    end;
  FActive := Col;
  Invalidate;
end;

procedure TW11TimeFlyout.Accept;
begin
  CloseUp;
  if Assigned(FOnAccept) then
    FOnAccept(Self);
end;

function TW11TimeFlyout.HandleKey(var Key: Word; Shift: TShiftState): Boolean;
begin
  Result := True;
  FUsedKeyboard := True;
  case Key of
    VK_UP: Step(FActive, -1);
    VK_DOWN: Step(FActive, 1);
    VK_LEFT: if FActive > 0 then Dec(FActive);
    VK_RIGHT: if FActive < High(FCols) then Inc(FActive);
    VK_RETURN, VK_SPACE: Accept;
    VK_ESCAPE: CloseUp;
  else
    Result := False;
  end;
  Invalidate;
end;

procedure TW11TimeFlyout.Wheel(WheelDelta: Integer; Pos: TPoint);
var
  Col: Integer;
begin
  Col := FActive;
  if (Pos.X >= Scale(4)) and (ColumnWidth > 0) and (Pos.Y < AcceptRect.Top) then
    Col := (Pos.X - Scale(4)) div ColumnWidth;
  if WheelDelta > 0 then Step(Col, -1) else Step(Col, 1);
end;

function TW11TimeFlyout.PartAt(X, Y: Integer): Integer;
var
  Col, Row: Integer;
begin
  Result := W11NoPart;
  if PtInRect(AcceptRect, Point(X, Y)) then
    Result := MakePart(-1, PartAccept)
  else if PtInRect(DismissRect, Point(X, Y)) then
    Result := MakePart(-1, PartDismiss)
  else if (X >= Scale(4)) and (Y >= Scale(4)) and (ColumnWidth > 0) then
  begin
    Col := (X - Scale(4)) div ColumnWidth;
    Row := (Y - Scale(4)) div RowHeight;
    if (Col <= High(FCols)) and (Row < VisibleRows) then
      Result := MakePart(Col, Row + 1);
  end;
end;

procedure TW11TimeFlyout.PartClick(Part: Integer);
begin
  FUsedKeyboard := False;
  if PartIndex(Part) < 0 then
  begin
    if PartSub(Part) = PartAccept then Accept else CloseUp;
  end
  else
    Step(PartIndex(Part), PartSub(Part) - 1 - VisibleRows div 2);
end;

procedure TW11TimeFlyout.PaintContent(P: TW11Painter);
var
  Pal: PW11Palette;
  Col, Row, Mid, Idx, Top: Integer;
  R, M: TRect;
  S: TW11State;
  Color: TW11Color;
begin
  Pal := Palette;
  Mid := VisibleRows div 2;
  { the selected row across the columns, in the accent colour }
  M := Rect(Scale(4), MiddleTop, ClientWidth - Scale(4), MiddleTop + RowHeight);
  InflateRect(M, -Scale(2), -Scale(2));
  P.FillRoundRect(M, CornerRadius / 2, Pal.Accent);
  for Col := 0 to High(FCols) do
    for Row := 0 to VisibleRows - 1 do
    begin
      Idx := FCols[Col].Index + Row - Mid;
      if FCols[Col].Loop then
        Idx := (Idx mod FCols[Col].Count + FCols[Col].Count) mod FCols[Col].Count
      else if (Idx < 0) or (Idx >= FCols[Col].Count) then
        Continue;
      R := RowRect(Col, Row);
      S := PartState(MakePart(Col, Row + 1));
      if Row = Mid then
        Color := Pal.TextOnAccent
      else
      begin
        if S in [wsHover, wsPressed] then
        begin
          InflateRect(R, -Scale(2), -Scale(2));
          P.FillRoundRect(R, CornerRadius / 2, W11ButtonColors(Pal^, bkSubtle, S).Fill);
          InflateRect(R, Scale(2), Scale(2));
        end;
        Color := Pal.TextPrimary;
      end;
      P.Text(ValueText(Col, Idx), R, TextFont(txBody), Color, whCenter, wvCenter, []);
    end;
  if FUsedKeyboard then
  begin
    R := RowRect(FActive, Mid);
    InflateRect(R, -Scale(2), -Scale(2));
    W11DrawFocus(P, R, CornerRadius / 2, Pal^, Dpi);
  end;
  { the buttons under a divider }
  Top := AcceptRect.Top - Scale(2);
  P.Line(0, Top, ClientWidth, Top, 1, Pal.Divider);
  W11DrawGlyphButton(P, AcceptRect, icoCheckMark, Scale(16), PartState(MakePart(-1, PartAccept)), Pal^, Dpi);
  W11DrawGlyphButton(P, DismissRect, icoCancel, Scale(16), PartState(MakePart(-1, PartDismiss)), Pal^, Dpi);
end;

{ ---- TW11TimePicker ---- }

constructor TW11CustomTimePicker.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FMinuteIncrement := 1;
  Width := 242;
end;

function TW11CustomTimePicker.Use12Hour: Boolean;
begin
  case FClock of
    ci12Hour: Result := True;
    ci24Hour: Result := False;
  else
    Result := Locale12Hour;
  end;
end;

procedure TW11CustomTimePicker.SetTime(Value: TDateTime);
begin
  Value := Frac(Value);
  if Value = FTime then Exit;
  FTime := Value;
  Invalidate;
  if not (csLoading in ComponentState) then
    Change;
end;

procedure TW11CustomTimePicker.SetClock(Value: TW11ClockIdentifier);
begin
  FClock := Value;
  Invalidate;
end;

procedure TW11CustomTimePicker.SetMinuteIncrement(Value: Integer);
begin
  if Value < 1 then Value := 1;
  if Value > 30 then Value := 30;
  FMinuteIncrement := Value;
end;

procedure TW11CustomTimePicker.Change;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TW11CustomTimePicker.PeriodTexts(out AM, PM: WideString);
begin
  AM := LocaleText(LOCALE_S1159);
  PM := LocaleText(LOCALE_S2359);
  if AM = '' then AM := 'AM';
  if PM = '' then PM := 'PM';
end;

function TW11CustomTimePicker.SegmentTexts: TW11TimeSegments;
var
  H, M, S, MS: Word;
  AM, PM: WideString;
begin
  DecodeTime(FTime, H, M, S, MS);
  if Use12Hour then
  begin
    SetLength(Result, 3);
    if H mod 12 = 0 then Result[0] := '12' else Result[0] := IntToStr(H mod 12);
    Result[1] := Format('%.2d', [M]);
    PeriodTexts(AM, PM);
    if H < 12 then Result[2] := AM else Result[2] := PM;
  end
  else
  begin
    SetLength(Result, 2);
    Result[0] := Format('%.2d', [H]);
    Result[1] := Format('%.2d', [M]);
  end;
end;

procedure TW11CustomTimePicker.PaintFieldContent(P: TW11Painter; const R: TRect);
var
  Segs: TW11TimeSegments;
  I, X0, X1: Integer;
begin
  Segs := SegmentTexts;
  for I := 0 to High(Segs) do
  begin
    X0 := R.Left + MulDiv(R.Right - R.Left, I, Length(Segs));
    X1 := R.Left + MulDiv(R.Right - R.Left, I + 1, Length(Segs));
    if I > 0 then
      P.Line(X0, R.Top + 1, X0, R.Bottom - 1, 1, Palette.ControlStroke);
    P.Text(Segs[I], Rect(X0, R.Top, X1, R.Bottom), TextFont(txBody), W11TextColor(Palette^, BodyState), whCenter,
      wvCenter, [wtEllipsis]);
  end;
end;

function TW11CustomTimePicker.FieldGlyph: TW11Icon;
begin
  Result := icoNone;
end;

function TW11CustomTimePicker.CreateFlyout: TW11PopupWindow;
begin
  Result := TW11TimeFlyout.Create(Self);
  TW11TimeFlyout(Result).OnAccept := FlyoutAccept;
end;

procedure TW11CustomTimePicker.PrepareFlyout(AFlyout: TW11PopupWindow);
var
  H, M, S, MS: Word;
  AM, PM: WideString;
begin
  DecodeTime(FTime, H, M, S, MS);
  PeriodTexts(AM, PM);
  TW11TimeFlyout(AFlyout).Setup(H, M, Use12Hour, FMinuteIncrement, AM, PM);
end;

function TW11CustomTimePicker.FlyoutSize: TSize;
begin
  Result.cx := FieldRect.Right - FieldRect.Left;
  if Result.cx < Scale(242) then Result.cx := Scale(242);
  Result.cy := TW11TimeFlyout(Flyout).NeededHeight;
end;

function TW11CustomTimePicker.FlyoutOrigin(const Anchor: TRect; const Size: TSize): TPoint;
var
  Work: TRect;
begin
  { the middle row over the field, as WinUI places it, inside the work area }
  Work := MonitorWorkAreaAt(Point((Anchor.Left + Anchor.Right) div 2, (Anchor.Top + Anchor.Bottom) div 2));
  Result.X := Anchor.Left;
  Result.Y := (Anchor.Top + Anchor.Bottom) div 2 - TW11TimeFlyout(Flyout).MiddleTop - Scale(20);
  if Result.X + Size.cx > Work.Right then Result.X := Work.Right - Size.cx;
  if Result.X < Work.Left then Result.X := Work.Left;
  if Result.Y + Size.cy > Work.Bottom then Result.Y := Work.Bottom - Size.cy;
  if Result.Y < Work.Top then Result.Y := Work.Top;
end;

procedure TW11CustomTimePicker.FlyoutAccept(Sender: TObject);
begin
  SetTime(TW11TimeFlyout(Sender).Time);
end;

procedure TW11CustomTimePicker.FlyoutKeyDown(var Key: Word; Shift: TShiftState);
begin
  if TW11TimeFlyout(Flyout).HandleKey(Key, Shift) then
    Key := 0
  else
    inherited FlyoutKeyDown(Key, Shift);
end;

procedure TW11CustomTimePicker.FlyoutWheel(WheelDelta: Integer; MousePos: TPoint);
begin
  TW11TimeFlyout(Flyout).Wheel(WheelDelta, Flyout.ScreenToClient(MousePos));
end;

end.
