{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Timeline;

{ TW11Timeline: a vertical list of dated events, an activity feed.

  The events (Items: Date, Title, Text, Icon, Severity) are grouped by day
  under a heading - the day in the user's long date format - newest first,
  oldest first or as listed (Order). A line runs down the left through a
  marker per event: a circle with its Icon, or a dot, in its severity's
  colour (the accent for information). Beside it the title, the time at the
  right, and the text, which wraps.

  The rows have heights of their own, so the timeline scrolls itself with a
  TW11Scroller (the overlay bar, smooth, the wheel) and lays its entries out
  in LayoutEntries; the content is painted in PaintSurface so that the bar
  shows it under it. The mouse and the arrows go over the events; a click,
  Enter or Space calls OnItemClick.

  Extending: ItemHeight and PaintItem for events of another look, PaintDay
  for the headings, PaintMarker for the markers, DayText and TimeText for
  other wordings, MarkerColor for other colours. }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, W11Paint, W11Theme, W11Visuals, W11Controls,
  W11Scroll, W11Containers;

type
  TW11TimelineItem = class(TCollectionItem)
  private
    FDate: TDateTime;
    FTitle: string;
    FText: string;
    FIcon: TW11Icon;
    FSeverity: TW11InfoSeverity;
    FTag: Integer;
    procedure SetDate(Value: TDateTime);
    procedure SetTitle(const Value: string);
    procedure SetText(const Value: string);
    procedure SetIcon(Value: TW11Icon);
    procedure SetSeverity(Value: TW11InfoSeverity);
  protected
    function GetDisplayName: string; override;
  public
    procedure Assign(Source: TPersistent); override;
  published
    { When the event happened: the day groups it, the time shows beside the title. }
    property Date: TDateTime read FDate write SetDate;
    { The marker's glyph; icoNone: a dot. }
    property Icon: TW11Icon read FIcon write SetIcon default icoNone;
    { The marker's colour: the accent for information, green, yellow, red. }
    property Severity: TW11InfoSeverity read FSeverity write SetSeverity default isInformational;
    property Tag: Integer read FTag write FTag default 0;
    property Text: string read FText write SetText;
    property Title: string read FTitle write SetTitle;
  end;

  TW11TimelineItems = class(TOwnedCollection)
  private
    function GetItem(Index: Integer): TW11TimelineItem;
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    function Add: TW11TimelineItem;
    property Items[Index: Integer]: TW11TimelineItem read GetItem; default;
  end;

  TW11TimelineOrder = (toNewestFirst, toOldestFirst, toAsListed);
  TW11TimelineItemEvent = procedure(Sender: TObject; Item: TW11TimelineItem) of object;

  TW11TimelineEntryKind = (teDay, teItem);

  { One laid-out entry: a day's heading or an event, at Top in the content. }
  TW11TimelineEntry = record
    Kind: TW11TimelineEntryKind;
    Item: Integer;
    Day: TDateTime;
    Top, Height: Integer;
  end;

  TW11Timeline = class(TW11Control)
  private
    FItems: TW11TimelineItems;
    FScroller: TW11Scroller;
    FEntries: array of TW11TimelineEntry;
    FContentHeight: Integer;
    FTitleLine: Integer;
    FLayoutValid: Boolean;
    FOrder: TW11TimelineOrder;
    FShowTime: Boolean;
    FEmptyText: string;
    FFocus: Integer;
    FOnItemClick: TW11TimelineItemEvent;
    procedure SetItems(Value: TW11TimelineItems);
    procedure SetOrder(Value: TW11TimelineOrder);
    procedure SetShowTime(Value: Boolean);
    procedure SetEmptyText(const Value: string);
    procedure ScrollerScrolled(Sender: TObject);
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure CMFontChanged(var Msg: TMessage); message CM_FONTCHANGED;
  protected
    procedure CreateWnd; override;
    procedure Resize; override;
    procedure ScaleMetrics(M, D: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure PaintSurface(P: TW11Painter); override;
    procedure PaintContent(P: TW11Painter); override;
    procedure PaintFocus(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;

    { ---- for descendants ---- }

    { Lays the entries out for the client width: the headings, the events,
      their heights (ItemHeight), the scroll range. }
    procedure LayoutEntries; virtual;
    { The height of event Index laid out Width wide; Measure measures text. }
    function ItemHeight(Index, Width: Integer; Measure: TW11Painter): Integer; virtual;
    { A day's heading: the user's long date. }
    function DayText(Day: TDateTime): WideString; virtual;
    { The time shown beside an event's title: the user's short time. }
    function TimeText(Item: TW11TimelineItem): WideString; virtual;
    { The marker's colour for an event. }
    function MarkerColor(Item: TW11TimelineItem): TW11Color; virtual;
    { Draws a day's heading in R. }
    procedure PaintDay(P: TW11Painter; const R: TRect; Day: TDateTime); virtual;
    { Draws event Index in R (the entry's rectangle, scrolled): the ground of
      its state, the marker, the title, the time, the text. }
    procedure PaintItem(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State); virtual;
    { Draws an event's marker centred on (CX, CY). }
    procedure PaintMarker(P: TW11Painter; Item: TW11TimelineItem; CX, CY: Integer); virtual;
    { The items changed: a new layout. }
    procedure ItemsChanged; virtual;
    { An event was clicked (the mouse, Enter, Space): OnItemClick. }
    procedure ItemClick(Item: TW11TimelineItem); virtual;
    { The x of the line, the left edge of the events' texts. }
    function LineX: Integer;
    function TextLeft: Integer;
    { An entry's rectangle in the client area, scrolled; the ground of an event. }
    function EntryRect(Entry: Integer): TRect;
    function ItemGroundRect(const R: TRect): TRect;
    { The entry at Y of the client area, or -1. }
    function EntryAt(Y: Integer): Integer;
    { The y of an event's marker below its entry's top. }
    function MarkerTop: Integer;
    property Scroller: TW11Scroller read FScroller;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Scrolls event Index into view. }
    procedure ScrollToItem(Index: Integer);
  published
    { Shown in the middle when there are no events. }
    property EmptyText: string read FEmptyText write SetEmptyText;
    property Items: TW11TimelineItems read FItems write SetItems;
    property Order: TW11TimelineOrder read FOrder write SetOrder default toNewestFirst;
    property ShowTime: Boolean read FShowTime write SetShowTime default True;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnDblClick;
    property OnItemClick: TW11TimelineItemEvent read FOnItemClick write FOnItemClick;
    property OnKeyDown;
  end;

implementation

uses SysUtils, W11Collections, W11Pickers;

{ ---- TW11TimelineItem ---- }

procedure TW11TimelineItem.Assign(Source: TPersistent);
begin
  if Source is TW11TimelineItem then
  begin
    FDate := TW11TimelineItem(Source).Date;
    FTitle := TW11TimelineItem(Source).Title;
    FText := TW11TimelineItem(Source).Text;
    FIcon := TW11TimelineItem(Source).Icon;
    FSeverity := TW11TimelineItem(Source).Severity;
    FTag := TW11TimelineItem(Source).Tag;
    Changed(False);
  end
  else
    inherited Assign(Source);
end;

function TW11TimelineItem.GetDisplayName: string;
begin
  Result := FTitle;
  if Result = '' then
    Result := inherited GetDisplayName;
end;

procedure TW11TimelineItem.SetDate(Value: TDateTime);
begin
  FDate := Value;
  Changed(False);
end;

procedure TW11TimelineItem.SetTitle(const Value: string);
begin
  FTitle := Value;
  Changed(False);
end;

procedure TW11TimelineItem.SetText(const Value: string);
begin
  FText := Value;
  Changed(False);
end;

procedure TW11TimelineItem.SetIcon(Value: TW11Icon);
begin
  FIcon := Value;
  Changed(False);
end;

procedure TW11TimelineItem.SetSeverity(Value: TW11InfoSeverity);
begin
  FSeverity := Value;
  Changed(False);
end;

{ ---- TW11TimelineItems ---- }

function TW11TimelineItems.Add: TW11TimelineItem;
begin
  Result := TW11TimelineItem(inherited Add);
end;

function TW11TimelineItems.GetItem(Index: Integer): TW11TimelineItem;
begin
  Result := TW11TimelineItem(inherited Items[Index]);
end;

procedure TW11TimelineItems.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TW11Timeline then
    TW11Timeline(Owner).ItemsChanged;
end;

{ ---- TW11Timeline ---- }

constructor TW11Timeline.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FItems := TW11TimelineItems.Create(Self, TW11TimelineItem);
  FScroller := TW11Scroller.Create(Self, ScrollerScrolled);
  FShowTime := True;
  FFocus := -1;
  TabStop := True;
  Width := 360;
  Height := 320;
end;

destructor TW11Timeline.Destroy;
begin
  FScroller.Free;
  FItems.Free;
  FItems := nil;
  inherited Destroy;
end;

procedure TW11Timeline.SetItems(Value: TW11TimelineItems);
begin
  FItems.Assign(Value);
end;

procedure TW11Timeline.SetOrder(Value: TW11TimelineOrder);
begin
  FOrder := Value;
  ItemsChanged;
end;

procedure TW11Timeline.SetShowTime(Value: Boolean);
begin
  FShowTime := Value;
  Invalidate;
end;

procedure TW11Timeline.SetEmptyText(const Value: string);
begin
  FEmptyText := Value;
  Invalidate;
end;

procedure TW11Timeline.ItemsChanged;
begin
  if (FItems = nil) or (csDestroying in ComponentState) then Exit;
  FFocus := -1;
  LayoutEntries;
  Invalidate;
end;

procedure TW11Timeline.CreateWnd;
begin
  inherited CreateWnd;
  { the layout needs the client size: it waited for the window }
  LayoutEntries;
end;

procedure TW11Timeline.Resize;
begin
  inherited Resize;
  LayoutEntries;
end;

procedure TW11Timeline.ScaleMetrics(M, D: Integer);
begin
  inherited ScaleMetrics(M, D);
  LayoutEntries;
end;

procedure TW11Timeline.CMFontChanged(var Msg: TMessage);
begin
  inherited;
  LayoutEntries;
end;

procedure TW11Timeline.ScrollerScrolled(Sender: TObject);
begin
  Invalidate;
end;

procedure TW11Timeline.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  Msg.Result := Msg.Result or DLGC_WANTARROWS;
end;

function TW11Timeline.LineX: Integer;
begin
  Result := Scale(32);
end;

function TW11Timeline.TextLeft: Integer;
begin
  Result := Scale(60);
end;

function TW11Timeline.MarkerTop: Integer;
begin
  Result := Scale(10) + FTitleLine div 2;
end;

function TW11Timeline.EntryRect(Entry: Integer): TRect;
var
  Y: Integer;
begin
  Y := FEntries[Entry].Top - FScroller.Offset;
  Result := Rect(0, Y, ClientWidth, Y + FEntries[Entry].Height);
end;

function TW11Timeline.ItemGroundRect(const R: TRect): TRect;
begin
  Result := Rect(TextLeft - Scale(10), R.Top, ClientWidth - FScroller.BarWidth - Scale(4), R.Bottom);
end;

function TW11Timeline.EntryAt(Y: Integer): Integer;
var
  I, C: Integer;
begin
  Result := -1;
  C := Y + FScroller.Offset;
  for I := 0 to High(FEntries) do
    if (C >= FEntries[I].Top) and (C < FEntries[I].Top + FEntries[I].Height) then
    begin
      Result := I;
      Exit;
    end;
end;

function TW11Timeline.DayText(Day: TDateTime): WideString;
begin
  Result := W11FormatDate(Day, DATE_LONGDATE, '');
end;

function TW11Timeline.TimeText(Item: TW11TimelineItem): WideString;
var
  ST: TSystemTime;
  Buf: array[0..63] of WideChar;
begin
  DateTimeToSystemTime(Item.Date, ST);
  if GetTimeFormatW(LOCALE_USER_DEFAULT, TIME_NOSECONDS, @ST, nil, Buf, Length(Buf)) > 0 then
    Result := Buf
  else
    Result := W11Wide(FormatDateTime('t', Item.Date));
end;

function TW11Timeline.MarkerColor(Item: TW11TimelineItem): TW11Color;
var
  Fill: TW11Color;
  Icon: TW11Icon;
begin
  W11SeverityColors(Palette^, Item.Severity, Fill, Result, Icon);
end;

function TW11Timeline.ItemHeight(Index, Width: Integer; Measure: TW11Painter): Integer;
var
  Item: TW11TimelineItem;
  TextH: Integer;
begin
  Item := FItems[Index];
  Result := Scale(10) + FTitleLine;
  if (Item.Text <> '') and (Width > 0) then
  begin
    TextH := Measure.TextSize(W11Wide(Item.Text), TextFont(txBody), Width).cy;
    Inc(Result, Scale(2) + TextH);
  end;
  Inc(Result, Scale(12));
end;

procedure TW11Timeline.LayoutEntries;
var
  Order: array of Integer;
  I, J, T, N, Y, W: Integer;
  Day, LastDay: TDateTime;
  Measure: TW11Painter;

  function Before(A, B: Integer): Boolean;
  begin
    { newest or oldest first; equal times keep the listed order }
    if FItems[A].Date = FItems[B].Date then
      Result := A < B
    else if FOrder = toNewestFirst then
      Result := FItems[A].Date > FItems[B].Date
    else
      Result := FItems[A].Date < FItems[B].Date;
  end;

  procedure AddEntry(Kind: TW11TimelineEntryKind; Item: Integer; ADay: TDateTime; H: Integer);
  begin
    SetLength(FEntries, N + 1);
    FEntries[N].Kind := Kind;
    FEntries[N].Item := Item;
    FEntries[N].Day := ADay;
    FEntries[N].Top := Y;
    FEntries[N].Height := H;
    Inc(N);
    Inc(Y, H);
  end;

begin
  { the client size needs the window: CreateWnd comes back here }
  if (FItems = nil) or not HandleAllocated then Exit;
  FEntries := nil;
  N := 0;
  SetLength(Order, FItems.Count);
  for I := 0 to High(Order) do
    Order[I] := I;
  if FOrder <> toAsListed then
    for I := 1 to High(Order) do
    begin
      T := Order[I];
      J := I - 1;
      while (J >= 0) and Before(T, Order[J]) do
      begin
        Order[J + 1] := Order[J];
        Dec(J);
      end;
      Order[J + 1] := T;
    end;
  Measure := TW11Painter.Create(1, 1);
  try
    FTitleLine := Measure.TextSize('Ag', TextFont(txBodyStrong)).cy;
    W := ClientWidth - TextLeft - FScroller.BarWidth - Scale(14);
    Y := Scale(4);
    LastDay := -1;
    for I := 0 to High(Order) do
    begin
      Day := Trunc(FItems[Order[I]].Date);
      if (I = 0) or (Day <> LastDay) then
        AddEntry(teDay, -1, Day, Scale(40));
      LastDay := Day;
      AddEntry(teItem, Order[I], Day, ItemHeight(Order[I], W, Measure));
    end;
  finally
    Measure.Free;
  end;
  FContentHeight := Y + Scale(8);
  if Length(FEntries) = 0 then FContentHeight := 0;
  FScroller.Update(FContentHeight);
  FLayoutValid := True;
end;

procedure TW11Timeline.PaintDay(P: TW11Painter; const R: TRect; Day: TDateTime);
begin
  P.Text(DayText(Day), Rect(Scale(16), R.Top, R.Right - Scale(16), R.Bottom - Scale(8)), TextFont(txBodyStrong),
    Palette.TextPrimary, whLeft, wvBottom, [wtEllipsis]);
end;

procedure TW11Timeline.PaintMarker(P: TW11Painter; Item: TW11TimelineItem; CX, CY: Integer);
var
  C: TW11Color;
  D: Integer;
begin
  C := MarkerColor(Item);
  if Item.Icon <> icoNone then
  begin
    D := Scale(28);
    P.FillEllipse(Rect(CX - D div 2, CY - D div 2, CX - D div 2 + D, CY - D div 2 + D), C);
    P.Glyph(Item.Icon, Rect(CX - D div 2, CY - D div 2, CX - D div 2 + D, CY - D div 2 + D), Scale(14),
      W11TextOnColor(C));
  end
  else
    P.FillEllipseF(CX, CY, ScaleF(6), C);
end;

procedure TW11Timeline.PaintItem(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State);
var
  Item: TW11TimelineItem;
  G: TRect;
  Right, Y, TimeW: Integer;
  S: WideString;
  Pal: PW11Palette;
begin
  Item := FItems[Index];
  Pal := Palette;
  G := ItemGroundRect(R);
  W11DrawRowGround(Self, P, G, State, False, False);
  PaintMarker(P, Item, LineX, R.Top + MarkerTop);
  Right := G.Right - Scale(10);
  Y := R.Top + Scale(10);
  TimeW := 0;
  if FShowTime then
  begin
    S := TimeText(Item);
    TimeW := P.TextSize(S, TextFont(txCaption)).cx;
    P.Text(S, Rect(Right - TimeW, Y, Right, Y + FTitleLine), TextFont(txCaption), Pal.TextSecondary, whRight,
      wvCenter, []);
    Inc(TimeW, Scale(12));
  end;
  P.Text(W11Wide(Item.Title), Rect(TextLeft, Y, Right - TimeW, Y + FTitleLine), TextFont(txBodyStrong),
    W11TextColor(Pal^, State), whLeft, wvCenter, [wtEllipsis]);
  if Item.Text <> '' then
    P.Text(W11Wide(Item.Text), Rect(TextLeft, Y + FTitleLine + Scale(2), Right, R.Bottom - Scale(10)),
      TextFont(txBody), Pal.TextSecondary, whLeft, wvTop, [wtWrap]);
end;

procedure TW11Timeline.PaintSurface(P: TW11Painter);
var
  I, PrevY, MY, X: Integer;
  R: TRect;
  S: TW11State;
  Pal: PW11Palette;
begin
  if not FLayoutValid then LayoutEntries;
  if Length(FEntries) = 0 then Exit;
  Pal := Palette;
  X := LineX;
  P.Save;
  try
    P.ClipRect(ClientRect);
    { the line from marker to marker within each day, under the markers }
    PrevY := -1;
    for I := 0 to High(FEntries) do
      if FEntries[I].Kind = teDay then
        PrevY := -1
      else
      begin
        MY := FEntries[I].Top + MarkerTop - FScroller.Offset;
        if PrevY >= 0 then
          P.Line(X, PrevY, X, MY, ScaleF(2), Pal.ControlStrongStrokeDisabled);
        PrevY := MY;
      end;
    for I := 0 to High(FEntries) do
    begin
      R := EntryRect(I);
      if (R.Bottom <= 0) or (R.Top >= ClientHeight) then Continue;
      if FEntries[I].Kind = teDay then
        PaintDay(P, R, FEntries[I].Day)
      else
      begin
        if not Enabled then
          S := wsDisabled
        else if (HotPart <> W11NoPart) and (PartIndex(HotPart) = FEntries[I].Item) then
          S := PartState(HotPart)
        else
          S := wsRest;
        PaintItem(P, FEntries[I].Item, R, S);
      end;
    end;
  finally
    P.Restore;
  end;
end;

procedure TW11Timeline.PaintContent(P: TW11Painter);
begin
  if ((FItems = nil) or (FItems.Count = 0)) and (FEmptyText <> '') then
    P.Text(W11Wide(FEmptyText), Rect(Scale(16), 0, ClientWidth - Scale(16), ClientHeight), TextFont(txBody),
      Palette.TextSecondary, whCenter, wvCenter, [wtWrap, wtEllipsis]);
end;

procedure TW11Timeline.PaintFocus(P: TW11Painter);
begin
  if (FFocus >= 0) and (FFocus <= High(FEntries)) and (FEntries[FFocus].Kind = teItem) then
    W11DrawFocus(P, ItemGroundRect(EntryRect(FFocus)), CornerRadius, Palette^, Dpi);
end;

function TW11Timeline.PartAt(X, Y: Integer): Integer;
var
  E: Integer;
begin
  Result := W11NoPart;
  if not PtInRect(ClientRect, Point(X, Y)) then Exit;
  E := EntryAt(Y);
  if (E < 0) or (FEntries[E].Kind <> teItem) then Exit;
  if PtInRect(ItemGroundRect(EntryRect(E)), Point(X, Y)) then
    Result := MakePart(FEntries[E].Item, 0);
end;

procedure TW11Timeline.PartClick(Part: Integer);
var
  I: Integer;
begin
  if PartIndex(Part) < 0 then Exit;
  for I := 0 to High(FEntries) do
    if (FEntries[I].Kind = teItem) and (FEntries[I].Item = PartIndex(Part)) then
      FFocus := I;
  ItemClick(FItems[PartIndex(Part)]);
end;

procedure TW11Timeline.ItemClick(Item: TW11TimelineItem);
begin
  if Assigned(FOnItemClick) then
    FOnItemClick(Self, Item);
end;

procedure TW11Timeline.ScrollToItem(Index: Integer);
var
  I: Integer;
begin
  if not FLayoutValid then LayoutEntries;
  for I := 0 to High(FEntries) do
    if (FEntries[I].Kind = teItem) and (FEntries[I].Item = Index) then
    begin
      { the day's heading too when the event is the first of its day }
      if (I > 0) and (FEntries[I - 1].Kind = teDay) then
        FScroller.EnsureVisible(FEntries[I - 1].Top, FEntries[I].Top + FEntries[I].Height)
      else
        FScroller.EnsureVisible(FEntries[I].Top, FEntries[I].Top + FEntries[I].Height);
      Exit;
    end;
end;

procedure TW11Timeline.KeyDown(var Key: Word; Shift: TShiftState);

  function Step(From, Delta: Integer): Integer;
  begin
    Result := From;
    repeat
      Inc(Result, Delta);
      if (Result < 0) or (Result > High(FEntries)) then
      begin
        Result := From;
        Exit;
      end;
    until FEntries[Result].Kind = teItem;
  end;

var
  E: Integer;
begin
  inherited KeyDown(Key, Shift);
  case Key of
    VK_UP: E := Step(FFocus, -1);
    VK_DOWN: E := Step(FFocus, 1);
    VK_HOME: E := Step(-1, 1);
    VK_END: E := Step(Length(FEntries), -1);
    VK_RETURN, VK_SPACE:
      begin
        if (FFocus >= 0) and (FFocus <= High(FEntries)) and (FEntries[FFocus].Kind = teItem) then
          ItemClick(FItems[FEntries[FFocus].Item]);
        Key := 0;
        Exit;
      end;
  else
    Exit;
  end;
  Key := 0;
  if (E < 0) or (E > High(FEntries)) then Exit;
  FFocus := E;
  ScrollToItem(FEntries[E].Item);
  Invalidate;
end;

function TW11Timeline.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
  if not Result then
    Result := FScroller.Wheel(WheelDelta);
end;

end.
