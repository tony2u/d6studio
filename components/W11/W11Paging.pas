{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Paging;

{ Moving through pages and steps, and choosing among chips: TW11Pager,
  TW11ChipGroup and TW11Stepper.

    TW11Pager        WinUI's PagerControl: first / previous buttons, the pages
                     as numbers with ellipses round the current one (or a
                     number box, or a combo box, between "Page" and "of N"),
                     next / last buttons. A TW11Control of its own: its parts
                     are the buttons and the page numbers (PartAt / PartClick);
                     the boxes are real TW11NumberBox / TW11ComboBox children.
    TW11ChipGroup    chips that toggle - one chosen (smSingle), several
                     (smMultiple, a check mark on the chosen ones) or none
                     (smNone: action chips, OnItemClick only) - in rows that
                     wrap; AutoSize fits the height to the rows. A
                     TW11CustomItemsControl: the items, the keyboard, hints and
                     pages are the base's; it lays the chips out and draws
                     them.
    TW11Stepper      the steps of a wizard in a row: done (a check), current
                     (accent), to come; a caption and a description under each,
                     connector lines between them that fill as the steps are
                     done. A TW11CustomItemsControl too, so an item's Page shows
                     while its step is current, as with the navigation view.

  Descendants:
    TW11Pager        PaintPageButton (a page number's look), PageSlots (which
                     pages the panel shows), NavButtonShown, Change.
    TW11ChipGroup    PaintChip, ChipWidth, ChipHeight, ChipIcon.
    TW11Stepper      PaintMarker, PaintConnector, PaintCaption, MarkerSize,
                     StepClickable. }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, W11Paint, W11Theme, W11Visuals, W11Controls,
  W11Edits, W11Lists, W11Navigation, W11Collections;

type
  TW11PagerDisplayMode = (pdButtonPanel, pdNumberBox, pdComboBox);

  { The first / previous / next / last buttons: always shown, hidden while they
    can do nothing (their room kept, so that the pages do not move), or never. }
  TW11PagerButtonVisibility = (pvVisible, pvHiddenOnEdge, pvHidden);

  { The parts of a pager's row, from left to right. }
  TW11PagerSlotKind = (psFirst, psPrevious, psPage, psEllipsis, psBox, psNext, psLast);

  TW11PagerSlot = record
    Kind: TW11PagerSlotKind;
    Page: Integer;
    Rect: TRect;
  end;

  TW11PagerSlots = array of TW11PagerSlot;

  TW11IntegerArray = array of Integer;

  TW11Pager = class(TW11Control)
  private
    FNumberOfPages: Integer;
    FSelectedPageIndex: Integer;
    FDisplayMode: TW11PagerDisplayMode;
    FButtonVisibility: TW11PagerButtonVisibility;
    FShowFirstLast: Boolean;
    FPrefixText: string;
    FSuffixText: string;
    FNumberBox: TW11NumberBox;
    FComboBox: TW11ComboBox;
    FSyncing: Boolean;
    FSlots: TW11PagerSlots;
    FOnChange: TNotifyEvent;
    procedure SetNumberOfPages(Value: Integer);
    procedure SetSelectedPageIndex(Value: Integer);
    procedure SetDisplayMode(Value: TW11PagerDisplayMode);
    procedure SetButtonVisibility(Value: TW11PagerButtonVisibility);
    procedure SetShowFirstLast(Value: Boolean);
    procedure SetPrefixText(const Value: string);
    procedure SetSuffixText(const Value: string);
    procedure BoxChange(Sender: TObject);
    procedure CMHintShow(var Msg: TCMHintShow); message CM_HINTSHOW;
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure Loaded; override;
    procedure Resize; override;
    procedure ScaleMetrics(M, D: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure PaintContent(P: TW11Painter); override;
    procedure PaintFocus(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    { The pages the button panel shows, in order, -1 for an ellipsis: every
      page up to seven, else the first, the last and the current one with its
      neighbours, ellipses for the gaps (WinUI's PagerControl). }
    function PageSlots: TW11IntegerArray; virtual;
    { True when the button of Kind (psFirst, psPrevious, psNext, psLast) takes
      room in the row. }
    function NavButtonShown(Kind: TW11PagerSlotKind): Boolean; virtual;
    { True when the button of Kind can act (it is hidden on the edge when not). }
    function NavButtonEnabled(Kind: TW11PagerSlotKind): Boolean;
    { Lays the row out, centred in the client area: FSlots, and the boxes. }
    procedure LayoutSlots;
    { The slot under (X, Y), -1 when none. }
    function SlotAt(X, Y: Integer): Integer;
    { Draws page Page's number in R; Selected for the current page. }
    procedure PaintPageButton(P: TW11Painter; Page: Integer; const R: TRect; State: TW11State;
      Selected: Boolean); virtual;
    { The page changed: OnChange. }
    procedure Change; virtual;
    property Slots: TW11PagerSlots read FSlots;
  public
    constructor Create(AOwner: TComponent); override;
    procedure First;
    procedure Previous;
    procedure Next;
    procedure Last;
  published
    property ButtonVisibility: TW11PagerButtonVisibility read FButtonVisibility write SetButtonVisibility
      default pvVisible;
    property DisplayMode: TW11PagerDisplayMode read FDisplayMode write SetDisplayMode default pdButtonPanel;
    property NumberOfPages: Integer read FNumberOfPages write SetNumberOfPages default 10;
    { Before the box of pdNumberBox / pdComboBox. }
    property PrefixText: string read FPrefixText write SetPrefixText;
    { The page index, 0 for the first page. }
    property SelectedPageIndex: Integer read FSelectedPageIndex write SetSelectedPageIndex default 0;
    property ShowFirstLast: Boolean read FShowFirstLast write SetShowFirstLast default True;
    { After the box; %d is the number of pages. }
    property SuffixText: string read FSuffixText write SetSuffixText;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  TW11ChipGroup = class(TW11CustomItemsControl)
  private
    FSelectionMode: TW11SelectionMode;
    FSelected: array of Boolean;
    function GetSelected(Index: Integer): Boolean;
    procedure SetSelected(Index: Integer; Value: Boolean);
    procedure SetSelectionMode(Value: TW11SelectionMode);
    { Lays the chips out in rows Width wide; sets their rectangles when Apply.
      Returns the height of the rows. }
    function Arrange(AWidth: Integer; Apply: Boolean): Integer;
  protected
    function CanAutoSize(var NewWidth, NewHeight: Integer): Boolean; override;
    procedure Resize; override;
    procedure LayoutItems; override;
    procedure ItemsChanged; override;
    procedure PaintItem(P: TW11Painter; Index: Integer; const R: TRect); override;
    procedure ItemClick(Index: Integer); override;
    function Selectable(Index: Integer): Boolean; override;
    procedure Change; override;
    { A chip's height at 96 DPI (32). }
    function ChipHeight: Integer; virtual;
    { Chip Index's width in pixels: its icon, its caption and the padding. }
    function ChipWidth(Index: Integer): Integer; virtual;
    { The glyph chip Index shows before its caption: the item's Icon, or a
      check mark while it is chosen in multiple selection; icoNone for none. }
    function ChipIcon(Index: Integer): TW11Icon; virtual;
    { Draws chip Index in R. }
    procedure PaintChip(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State;
      Chosen: Boolean); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SelectAll;
    procedure ClearSelection;
    function SelectedCount: Integer;
    { Chip Index is chosen: in single selection the one of ItemIndex. }
    property Selected[Index: Integer]: Boolean read GetSelected write SetSelected;
  published
    property AutoSize default True;
    property ItemIndex;
    property Items;
    property SelectionMode: TW11SelectionMode read FSelectionMode write SetSelectionMode default smSingle;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange;
    property OnItemClick;
  end;

  TW11StepState = (ssDone, ssCurrent, ssToCome);

  { Which steps a click (or the arrow keys) goes to: none, the done ones (back
    to an earlier step), or any. }
  TW11StepClick = (scNone, scCompleted, scAll);

  TW11Stepper = class(TW11CustomItemsControl)
  private
    FStepClick: TW11StepClick;
    FAnim: TW11Animation;
    FAnimSegment: Integer;
    FLastStep: Integer;
    function GetStepIndex: Integer;
    procedure SetStepIndex(Value: Integer);
    procedure SetStepClick(Value: TW11StepClick);
    function StepFrom(From, Delta: Integer): Integer;
  protected
    procedure Loaded; override;
    procedure LayoutItems; override;
    procedure PaintContent(P: TW11Painter); override;
    procedure PaintItem(P: TW11Painter; Index: Integer; const R: TRect); override;
    procedure PaintFocus(P: TW11Painter); override;
    function Selectable(Index: Integer): Boolean; override;
    procedure Change; override;
    { The marker's diameter at 96 DPI (28). }
    function MarkerSize: Integer; virtual;
    { Step Index's marker: a circle at the top of its column. }
    function MarkerRect(Index: Integer): TRect;
    function StepState(Index: Integer): TW11StepState;
    { True when a click or the keyboard may go to step Index (StepClick). }
    function StepClickable(Index: Integer): Boolean; virtual;
    { Draws step Index's marker in R: a check when done, its number (or the
      item's Icon) otherwise. }
    procedure PaintMarker(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State;
      Step: TW11StepState); virtual;
    { Draws the line from X1 to X2 at Y between two markers; Filled 0..1 of it
      in the accent colour (a done stretch, or the one being filled). }
    procedure PaintConnector(P: TW11Painter; X1, X2, Y: Integer; Filled: Single); virtual;
    { Draws step Index's caption and description in R, under its marker. }
    procedure PaintCaption(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State;
      Step: TW11StepState); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    { Goes to the next / previous step shown and enabled; False when there is
      none. Not limited by StepClick. }
    function Next: Boolean;
    function Previous: Boolean;
  published
    property Items;
    property StepClick: TW11StepClick read FStepClick write SetStepClick default scCompleted;
    { The current step (ItemIndex); -1 before the first. }
    property StepIndex: Integer read GetStepIndex write SetStepIndex default -1;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange;
    property OnItemClick;
  end;

implementation

uses SysUtils;

resourcestring
  SW11PagerFirst = 'First page';
  SW11PagerPrevious = 'Previous page';
  SW11PagerNext = 'Next page';
  SW11PagerLast = 'Last page';
  SW11PagerPage = 'Page %d';
  SW11PagerPrefix = 'Page';
  SW11PagerSuffix = 'of %d';

const
  { the first / previous / next / last glyphs of WinUI's PagerControl }
  icoPagerFirst = $E892;
  icoPagerLast = $E893;
  { the page numbers' row: buttons 32 px square, 4 px apart }
  PagerButton = 32;
  PagerGap = 4;
  PagerNumberBoxWidth = 96;
  PagerComboWidth = 88;

{ ---- TW11Pager ---- }

constructor TW11Pager.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FNumberOfPages := 10;
  FShowFirstLast := True;
  FPrefixText := SW11PagerPrefix;
  FSuffixText := SW11PagerSuffix;
  TabStop := True;
  ShowHint := True;
  Width := 400;
  Height := 40;
end;

procedure TW11Pager.Loaded;
begin
  inherited Loaded;
  if FSelectedPageIndex >= FNumberOfPages then FSelectedPageIndex := FNumberOfPages - 1;
  if FSelectedPageIndex < 0 then FSelectedPageIndex := 0;
  LayoutSlots;
end;

procedure TW11Pager.Resize;
begin
  inherited Resize;
  LayoutSlots;
end;

procedure TW11Pager.ScaleMetrics(M, D: Integer);
begin
  inherited ScaleMetrics(M, D);
  LayoutSlots;
end;

procedure TW11Pager.SetNumberOfPages(Value: Integer);
begin
  if Value < 1 then Value := 1;
  FNumberOfPages := Value;
  if not (csLoading in ComponentState) and (FSelectedPageIndex >= Value) then
    SelectedPageIndex := Value - 1
  else
    LayoutSlots;
end;

procedure TW11Pager.SetSelectedPageIndex(Value: Integer);
begin
  if not (csLoading in ComponentState) then
  begin
    if Value >= FNumberOfPages then Value := FNumberOfPages - 1;
    if Value < 0 then Value := 0;
  end;
  if Value = FSelectedPageIndex then Exit;
  FSelectedPageIndex := Value;
  if csLoading in ComponentState then Exit;
  LayoutSlots;
  Change;
end;

procedure TW11Pager.SetDisplayMode(Value: TW11PagerDisplayMode);
begin
  FDisplayMode := Value;
  LayoutSlots;
end;

procedure TW11Pager.SetButtonVisibility(Value: TW11PagerButtonVisibility);
begin
  FButtonVisibility := Value;
  LayoutSlots;
end;

procedure TW11Pager.SetShowFirstLast(Value: Boolean);
begin
  FShowFirstLast := Value;
  LayoutSlots;
end;

procedure TW11Pager.SetPrefixText(const Value: string);
begin
  FPrefixText := Value;
  LayoutSlots;
end;

procedure TW11Pager.SetSuffixText(const Value: string);
begin
  FSuffixText := Value;
  LayoutSlots;
end;

procedure TW11Pager.Change;
begin
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TW11Pager.First;
begin
  SelectedPageIndex := 0;
end;

procedure TW11Pager.Previous;
begin
  SelectedPageIndex := FSelectedPageIndex - 1;
end;

procedure TW11Pager.Next;
begin
  SelectedPageIndex := FSelectedPageIndex + 1;
end;

procedure TW11Pager.Last;
begin
  SelectedPageIndex := FNumberOfPages - 1;
end;

function TW11Pager.PageSlots: TW11IntegerArray;
var
  N, C, I, Lo, Hi: Integer;

  procedure Add(Page: Integer);
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Page;
  end;

begin
  Result := nil;
  N := FNumberOfPages;
  C := FSelectedPageIndex;
  if N <= 7 then
  begin
    for I := 0 to N - 1 do Add(I);
    Exit;
  end;
  { seven slots: the first and the last page always, the current one with its
    neighbours, an ellipsis for each gap; near an end five pages in a row }
  if C <= 3 then
  begin
    Lo := 1; Hi := 4;
  end
  else if C >= N - 4 then
  begin
    Lo := N - 5; Hi := N - 2;
  end
  else
  begin
    Lo := C - 1; Hi := C + 1;
  end;
  Add(0);
  if Lo > 1 then Add(-1);
  for I := Lo to Hi do Add(I);
  if Hi < N - 2 then Add(-1);
  Add(N - 1);
end;

function TW11Pager.NavButtonShown(Kind: TW11PagerSlotKind): Boolean;
begin
  Result := (FButtonVisibility <> pvHidden) and (FShowFirstLast or not (Kind in [psFirst, psLast]));
end;

function TW11Pager.NavButtonEnabled(Kind: TW11PagerSlotKind): Boolean;
begin
  if Kind in [psFirst, psPrevious] then
    Result := FSelectedPageIndex > 0
  else
    Result := FSelectedPageIndex < FNumberOfPages - 1;
end;

procedure TW11Pager.LayoutSlots;
var
  Pages: TW11IntegerArray;
  Font: TW11FontSpec;
  I, X, Total, BW, Gap, BoxW, PrefW, SufW, H, Top: Integer;
  Suffix: string;

  procedure AddSlot(Kind: TW11PagerSlotKind; Page, W: Integer);
  begin
    SetLength(FSlots, Length(FSlots) + 1);
    FSlots[High(FSlots)].Kind := Kind;
    FSlots[High(FSlots)].Page := Page;
    FSlots[High(FSlots)].Rect := Rect(0, 0, W, 0);
  end;

  function PageWidth(Page: Integer): Integer;
  begin
    Result := W11TextExtent(W11Wide(IntToStr(Page + 1)), Font).cx + Scale(16);
    if Result < BW then Result := BW;
  end;

begin
  FSlots := nil;
  if csDestroying in ComponentState then Exit;
  Font := TextFont(txBody);
  BW := Scale(PagerButton);
  Gap := Scale(PagerGap);
  Suffix := Format(FSuffixText, [FNumberOfPages]);
  if NavButtonShown(psFirst) then AddSlot(psFirst, -1, BW);
  if NavButtonShown(psPrevious) then AddSlot(psPrevious, -1, BW);
  BoxW := 0;
  PrefW := 0;
  SufW := 0;
  if FDisplayMode = pdButtonPanel then
  begin
    Pages := PageSlots;
    for I := 0 to High(Pages) do
      if Pages[I] < 0 then
        AddSlot(psEllipsis, -1, BW)
      else
        AddSlot(psPage, Pages[I], PageWidth(Pages[I]));
  end
  else
  begin
    if FDisplayMode = pdNumberBox then BoxW := Scale(PagerNumberBoxWidth) else BoxW := Scale(PagerComboWidth);
    if FPrefixText <> '' then PrefW := W11TextExtent(W11Wide(FPrefixText), Font).cx + Scale(8);
    if Suffix <> '' then SufW := W11TextExtent(W11Wide(Suffix), Font).cx + Scale(8);
    AddSlot(psBox, -1, PrefW + BoxW + SufW);
  end;
  if NavButtonShown(psNext) then AddSlot(psNext, -1, BW);
  if NavButtonShown(psLast) then AddSlot(psLast, -1, BW);
  { centred as a whole }
  Total := 0;
  for I := 0 to High(FSlots) do
    Inc(Total, FSlots[I].Rect.Right + Gap);
  if Total > 0 then Dec(Total, Gap);
  X := (ClientWidth - Total) div 2;
  if X < 0 then X := 0;
  H := BW;
  Top := (ClientHeight - H) div 2;
  for I := 0 to High(FSlots) do
  begin
    FSlots[I].Rect := Rect(X, Top, X + FSlots[I].Rect.Right, Top + H);
    X := FSlots[I].Rect.Right + Gap;
  end;
  { the boxes: made when first needed, shown only in their mode }
  if (FDisplayMode = pdNumberBox) and (FNumberBox = nil) then
  begin
    FNumberBox := TW11NumberBox.Create(Self);
    FNumberBox.Parent := Self;
    FNumberBox.OnChange := BoxChange;
  end;
  if (FDisplayMode = pdComboBox) and (FComboBox = nil) then
  begin
    FComboBox := TW11ComboBox.Create(Self);
    FComboBox.Parent := Self;
    FComboBox.OnChange := BoxChange;
  end;
  FSyncing := True;
  try
    if FNumberBox <> nil then
    begin
      FNumberBox.Visible := FDisplayMode = pdNumberBox;
      if FNumberBox.Visible then
        for I := 0 to High(FSlots) do
          if FSlots[I].Kind = psBox then
          begin
            FNumberBox.SetBounds(FSlots[I].Rect.Left + PrefW, FSlots[I].Rect.Top, BoxW, H);
            FNumberBox.Minimum := 1;
            FNumberBox.Maximum := FNumberOfPages;
            FNumberBox.Value := FSelectedPageIndex + 1;
          end;
    end;
    if FComboBox <> nil then
    begin
      FComboBox.Visible := FDisplayMode = pdComboBox;
      if FComboBox.Visible then
        for I := 0 to High(FSlots) do
          if FSlots[I].Kind = psBox then
          begin
            FComboBox.SetBounds(FSlots[I].Rect.Left + PrefW, FSlots[I].Rect.Top, BoxW, H);
            if FComboBox.Items.Count <> FNumberOfPages then
            begin
              FComboBox.Items.BeginUpdate;
              try
                FComboBox.Items.Clear;
                for X := 1 to FNumberOfPages do
                  FComboBox.Items.Add(IntToStr(X));
              finally
                FComboBox.Items.EndUpdate;
              end;
            end;
            FComboBox.ItemIndex := FSelectedPageIndex;
          end;
    end;
  finally
    FSyncing := False;
  end;
  Invalidate;
end;

procedure TW11Pager.BoxChange(Sender: TObject);
begin
  if FSyncing then Exit;
  if Sender = FNumberBox then
    SelectedPageIndex := Round(FNumberBox.Value) - 1
  else if Sender = FComboBox then
    SelectedPageIndex := FComboBox.ItemIndex;
end;

function TW11Pager.SlotAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FSlots) do
    if PtInRect(FSlots[I].Rect, Point(X, Y)) then
    begin
      Result := I;
      Exit;
    end;
  Result := -1;
end;

function TW11Pager.PartAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  Result := W11NoPart;
  I := SlotAt(X, Y);
  if I < 0 then Exit;
  case FSlots[I].Kind of
    psFirst, psPrevious, psNext, psLast:
      if (FButtonVisibility <> pvHiddenOnEdge) or NavButtonEnabled(FSlots[I].Kind) then
        Result := MakePart(-1, 1 + Ord(FSlots[I].Kind));
    psPage:
      Result := MakePart(FSlots[I].Page, 0);
  end;
end;

procedure TW11Pager.PartClick(Part: Integer);
begin
  if PartIndex(Part) >= 0 then
    SelectedPageIndex := PartIndex(Part)
  else
    case TW11PagerSlotKind(PartSub(Part) - 1) of
      psFirst: First;
      psPrevious: Previous;
      psNext: Next;
      psLast: Last;
    end;
end;

procedure TW11Pager.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  Msg.Result := Msg.Result or DLGC_WANTARROWS;
end;

procedure TW11Pager.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  case Key of
    VK_LEFT, VK_UP, VK_PRIOR: Previous;
    VK_RIGHT, VK_DOWN, VK_NEXT: Next;
    VK_HOME: First;
    VK_END: Last;
  else
    Exit;
  end;
  Key := 0;
end;

procedure TW11Pager.CMHintShow(var Msg: TCMHintShow);
var
  I: Integer;
begin
  I := SlotAt(Msg.HintInfo.CursorPos.X, Msg.HintInfo.CursorPos.Y);
  if I < 0 then
  begin
    inherited;
    Exit;
  end;
  case FSlots[I].Kind of
    psFirst: Msg.HintInfo.HintStr := SW11PagerFirst;
    psPrevious: Msg.HintInfo.HintStr := SW11PagerPrevious;
    psNext: Msg.HintInfo.HintStr := SW11PagerNext;
    psLast: Msg.HintInfo.HintStr := SW11PagerLast;
    psPage: Msg.HintInfo.HintStr := Format(SW11PagerPage, [FSlots[I].Page + 1]);
  else
    Msg.Result := 1;
  end;
  Msg.HintInfo.CursorRect := FSlots[I].Rect;
end;

procedure TW11Pager.PaintPageButton(P: TW11Painter; Page: Integer; const R: TRect; State: TW11State;
  Selected: Boolean);
var
  C: TW11FrameColors;
begin
  if Selected and (State = wsRest) then
    C := W11ButtonColors(Palette^, bkSubtle, wsHover)
  else
    C := W11ButtonColors(Palette^, bkSubtle, State);
  P.FillRoundRect(R, CornerRadius, C.Fill);
  if Selected then
  begin
    P.Text(W11Wide(IntToStr(Page + 1)), R, TextFont(txBodyStrong), C.Text, whCenter, wvCenter, []);
    { the accent pill under the current page, as a list's selected row has at its side }
    W11DrawPill(P, (R.Left + R.Right) / 2, R.Bottom - ScaleF(1.5), False, Palette.Accent, Dpi);
  end
  else
    P.Text(W11Wide(IntToStr(Page + 1)), R, TextFont(txBody), C.Text, whCenter, wvCenter, []);
end;

procedure TW11Pager.PaintContent(P: TW11Painter);
const
  Glyphs: array[TW11PagerSlotKind] of TW11Icon = (icoPagerFirst, icoChevronLeft, icoNone, icoNone, icoNone,
    icoChevronRight, icoPagerLast);
var
  I, PrefW: Integer;
  R: TRect;
  Font: TW11FontSpec;
  TextColor: TW11Color;
begin
  if Length(FSlots) = 0 then LayoutSlots;
  Font := TextFont(txBody);
  TextColor := W11TextColor(Palette^, BodyState);
  for I := 0 to High(FSlots) do
  begin
    R := FSlots[I].Rect;
    case FSlots[I].Kind of
      psFirst, psPrevious, psNext, psLast:
        if NavButtonEnabled(FSlots[I].Kind) then
          W11DrawGlyphButton(P, R, Glyphs[FSlots[I].Kind], Scale(12),
            PartState(MakePart(-1, 1 + Ord(FSlots[I].Kind))), Palette^, Dpi)
        else if FButtonVisibility = pvVisible then
          W11DrawGlyphButton(P, R, Glyphs[FSlots[I].Kind], Scale(12), wsDisabled, Palette^, Dpi);
      psPage:
        PaintPageButton(P, FSlots[I].Page, R, PartState(MakePart(FSlots[I].Page, 0)),
          FSlots[I].Page = FSelectedPageIndex);
      psEllipsis:
        P.Text('...', R, Font, Palette.TextSecondary, whCenter, wvCenter, []);
      psBox:
        begin
          PrefW := 0;
          if FPrefixText <> '' then
          begin
            PrefW := W11TextExtent(W11Wide(FPrefixText), Font).cx + Scale(8);
            P.Text(W11Wide(FPrefixText), Rect(R.Left, R.Top, R.Left + PrefW, R.Bottom), Font, TextColor,
              whLeft, wvCenter, []);
          end;
          if FDisplayMode = pdNumberBox then
            Inc(PrefW, Scale(PagerNumberBoxWidth))
          else
            Inc(PrefW, Scale(PagerComboWidth));
          P.Text(W11Wide(Format(FSuffixText, [FNumberOfPages])), Rect(R.Left + PrefW + Scale(8), R.Top, R.Right,
            R.Bottom), Font, TextColor, whLeft, wvCenter, []);
        end;
    end;
  end;
end;

procedure TW11Pager.PaintFocus(P: TW11Painter);
var
  I: Integer;
  R: TRect;
begin
  for I := 0 to High(FSlots) do
    if (FSlots[I].Kind = psPage) and (FSlots[I].Page = FSelectedPageIndex) then
    begin
      R := FSlots[I].Rect;
      InflateRect(R, Scale(2), Scale(2));
      W11DrawFocus(P, R, CornerRadius + ScaleF(2), Palette^, Dpi);
    end;
end;

{ ---- TW11ChipGroup ---- }

constructor TW11ChipGroup.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSelectionMode := smSingle;
  Width := 360;
  Height := 40;
  AutoSize := True;
end;

function TW11ChipGroup.GetSelected(Index: Integer): Boolean;
begin
  case FSelectionMode of
    smSingle: Result := Index = ItemIndex;
    smMultiple: Result := (Index >= 0) and (Index < Length(FSelected)) and FSelected[Index];
  else
    Result := False;
  end;
end;

procedure TW11ChipGroup.SetSelected(Index: Integer; Value: Boolean);
begin
  case FSelectionMode of
    smSingle:
      if Value then
        ItemIndex := Index
      else if Index = ItemIndex then
        ItemIndex := -1;
    smMultiple:
      if (Index >= 0) and (Index < Length(FSelected)) and (FSelected[Index] <> Value) then
      begin
        FSelected[Index] := Value;
        InvalidateLayout;
        AdjustSize;
        Change;
      end;
  end;
end;

procedure TW11ChipGroup.SetSelectionMode(Value: TW11SelectionMode);
begin
  if Value = FSelectionMode then Exit;
  FSelectionMode := Value;
  InvalidateLayout;
  AdjustSize;
end;

procedure TW11ChipGroup.SelectAll;
var
  I: Integer;
begin
  if FSelectionMode <> smMultiple then Exit;
  for I := 0 to High(FSelected) do
    FSelected[I] := Items[I].Enabled and Items[I].Visible;
  InvalidateLayout;
  AdjustSize;
  Change;
end;

procedure TW11ChipGroup.ClearSelection;
var
  I: Integer;
begin
  if FSelectionMode = smSingle then
    ItemIndex := -1
  else
  begin
    for I := 0 to High(FSelected) do
      FSelected[I] := False;
    InvalidateLayout;
    AdjustSize;
    Change;
  end;
end;

function TW11ChipGroup.SelectedCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Items.Count - 1 do
    if GetSelected(I) then Inc(Result);
end;

procedure TW11ChipGroup.ItemsChanged;
var
  I, Old: Integer;
begin
  Old := Length(FSelected);
  SetLength(FSelected, Items.Count);
  for I := Old to High(FSelected) do
    FSelected[I] := False;
  inherited ItemsChanged;
  if not (csLoading in ComponentState) then AdjustSize;
end;

function TW11ChipGroup.Selectable(Index: Integer): Boolean;
begin
  Result := FSelectionMode = smSingle;
end;

procedure TW11ChipGroup.ItemClick(Index: Integer);
begin
  if (FSelectionMode = smMultiple) and Items[Index].Enabled then
    SetSelected(Index, not GetSelected(Index));
  inherited ItemClick(Index);
end;

procedure TW11ChipGroup.Change;
begin
  { a chip's width follows its check mark }
  InvalidateLayout;
  inherited Change;
end;

function TW11ChipGroup.ChipHeight: Integer;
begin
  Result := 32;
end;

function TW11ChipGroup.ChipIcon(Index: Integer): TW11Icon;
begin
  Result := Items[Index].Icon;
  if (Result = icoNone) and (FSelectionMode = smMultiple) and GetSelected(Index) then
    Result := icoCheckMark;
end;

function TW11ChipGroup.ChipWidth(Index: Integer): Integer;
begin
  Result := W11TextExtent(W11Wide(Items[Index].Caption), TextFont(txBody)).cx + Scale(24);
  if ChipIcon(Index) <> icoNone then
    Inc(Result, Scale(24));
end;

function TW11ChipGroup.Arrange(AWidth: Integer; Apply: Boolean): Integer;
var
  I, X, Y, W, H, Gap: Integer;
begin
  H := Scale(ChipHeight);
  Gap := Scale(8);
  X := 0;
  Y := 0;
  Result := 0;
  for I := 0 to Items.Count - 1 do
  begin
    if not Items[I].Visible or Items[I].Separator then Continue;
    W := ChipWidth(I);
    if W > AWidth then W := AWidth;
    if (X > 0) and (X + W > AWidth) then
    begin
      X := 0;
      Inc(Y, H + Gap);
    end;
    if Apply then
      SetItemRect(I, Rect(X, Y + Scale(2), X + W, Y + Scale(2) + H));
    Result := Y + H + Scale(4);
    Inc(X, W + Gap);
  end;
  if Result = 0 then Result := H + Scale(4);
end;

procedure TW11ChipGroup.LayoutItems;
begin
  Arrange(ClientWidth, True);
end;

function TW11ChipGroup.CanAutoSize(var NewWidth, NewHeight: Integer): Boolean;
begin
  Result := True;
  NewHeight := Arrange(NewWidth, False);
end;

procedure TW11ChipGroup.Resize;
begin
  inherited Resize;
  if AutoSize and not (csLoading in ComponentState) then AdjustSize;
end;

procedure TW11ChipGroup.PaintChip(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State;
  Chosen: Boolean);
begin
  W11DrawChip(P, R, W11Wide(Items[Index].Caption), ChipIcon(Index), State, Chosen, CornerRadius, Palette^,
    TextFont(txBody), Scale(12), Scale(12), Dpi);
end;

procedure TW11ChipGroup.PaintItem(P: TW11Painter; Index: Integer; const R: TRect);
begin
  PaintChip(P, Index, R, ItemState(Index), GetSelected(Index));
end;

{ ---- TW11Stepper ---- }

constructor TW11Stepper.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FStepClick := scCompleted;
  FAnim := TW11Animation.Create(Self);
  FAnim.Jump(1);
  FAnimSegment := -1;
  FLastStep := -1;
  Width := 480;
  Height := 88;
end;

procedure TW11Stepper.Loaded;
begin
  inherited Loaded;
  FLastStep := ItemIndex;
end;

function TW11Stepper.GetStepIndex: Integer;
begin
  Result := ItemIndex;
end;

procedure TW11Stepper.SetStepIndex(Value: Integer);
begin
  ItemIndex := Value;
end;

procedure TW11Stepper.SetStepClick(Value: TW11StepClick);
begin
  FStepClick := Value;
  Invalidate;
end;

function TW11Stepper.StepFrom(From, Delta: Integer): Integer;
begin
  Result := From;
  repeat
    Inc(Result, Delta);
    if (Result < 0) or (Result >= Items.Count) then
    begin
      Result := -1;
      Exit;
    end;
  until Items[Result].Visible and Items[Result].Enabled and not Items[Result].Separator;
end;

function TW11Stepper.Next: Boolean;
var
  I: Integer;
begin
  I := StepFrom(ItemIndex, 1);
  Result := I >= 0;
  if Result then ItemIndex := I;
end;

function TW11Stepper.Previous: Boolean;
var
  I: Integer;
begin
  I := StepFrom(ItemIndex, -1);
  Result := I >= 0;
  if Result then ItemIndex := I;
end;

function TW11Stepper.StepState(Index: Integer): TW11StepState;
begin
  if Index < ItemIndex then
    Result := ssDone
  else if Index = ItemIndex then
    Result := ssCurrent
  else
    Result := ssToCome;
end;

function TW11Stepper.StepClickable(Index: Integer): Boolean;
begin
  case FStepClick of
    scCompleted: Result := Index <= ItemIndex;
    scAll: Result := True;
  else
    Result := False;
  end;
end;

function TW11Stepper.Selectable(Index: Integer): Boolean;
begin
  Result := StepClickable(Index);
end;

procedure TW11Stepper.Change;
begin
  { one step forward fills the connector to the new step }
  if (FLastStep >= 0) and (ItemIndex > FLastStep) and (StepFrom(FLastStep, 1) = ItemIndex) then
  begin
    FAnimSegment := FLastStep;
    FAnim.Jump(0);
    FAnim.AnimateTo(1, 333);
  end
  else
  begin
    FAnimSegment := -1;
    FAnim.Jump(1);
  end;
  FLastStep := ItemIndex;
  inherited Change;
end;

function TW11Stepper.MarkerSize: Integer;
begin
  Result := 28;
end;

procedure TW11Stepper.LayoutItems;
var
  I, N, K, ColW: Integer;
begin
  N := 0;
  for I := 0 to Items.Count - 1 do
    if Items[I].Visible and not Items[I].Separator then Inc(N);
  if N = 0 then Exit;
  ColW := ClientWidth div N;
  K := 0;
  for I := 0 to Items.Count - 1 do
    if Items[I].Visible and not Items[I].Separator then
    begin
      SetItemRect(I, Rect(K * ColW, 0, (K + 1) * ColW, ClientHeight));
      Inc(K);
    end;
end;

function TW11Stepper.MarkerRect(Index: Integer): TRect;
var
  R: TRect;
  D, CX: Integer;
begin
  R := ItemRect(Index);
  D := Scale(MarkerSize);
  CX := (R.Left + R.Right) div 2;
  Result := Rect(CX - D div 2, Scale(4), CX - D div 2 + D, Scale(4) + D);
end;

procedure TW11Stepper.PaintConnector(P: TW11Painter; X1, X2, Y: Integer; Filled: Single);
var
  XF: Integer;
begin
  if X2 <= X1 then Exit;
  P.FillRoundRect(Rect(X1, Y - Scale(1), X2, Y + Scale(1)), ScaleF(1), Palette.ControlStrongStroke);
  if Filled > 0 then
  begin
    XF := X1 + Round((X2 - X1) * Filled);
    P.FillRoundRect(Rect(X1, Y - Scale(1), XF, Y + Scale(1)), ScaleF(1), Palette.Accent);
  end;
end;

procedure TW11Stepper.PaintMarker(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State;
  Step: TW11StepState);
var
  Pal: PW11Palette;
  Fill, Text: TW11Color;
  Inner, Halo: TRect;
  Icon: TW11Icon;
begin
  Pal := Palette;
  if State = wsDisabled then
  begin
    P.FillEllipse(R, Pal.ControlFillDisabled);
    P.StrokeEllipse(R, ScaleF(1), Pal.ControlStrongStrokeDisabled);
    Text := Pal.TextDisabled;
  end
  else if Step = ssToCome then
  begin
    if State = wsHover then Fill := Pal.ControlFillSecondary else Fill := Pal.ControlFill;
    P.FillEllipse(R, Fill);
    P.StrokeEllipse(R, ScaleF(1), Pal.ControlStrongStroke);
    Text := Pal.TextSecondary;
  end
  else
  begin
    case State of
      wsHover: Fill := Pal.AccentSecondary;
      wsPressed: Fill := Pal.AccentTertiary;
    else
      Fill := Pal.Accent;
    end;
    if Step = ssCurrent then
    begin
      { the current step ringed by a halo of the accent }
      Halo := R;
      InflateRect(Halo, Scale(4), Scale(4));
      P.FillEllipse(Halo, ArgbFade(Pal.Accent, 64));
    end;
    P.FillEllipse(R, Fill);
    Text := Pal.TextOnAccent;
  end;
  if (Step = ssDone) and (State <> wsDisabled) then
  begin
    Inner := R;
    InflateRect(Inner, -Scale(8), -Scale(8));
    W11DrawCheckMark(P, Inner, ScaleF(1.5), 1, Text);
    Exit;
  end;
  Icon := Items[Index].Icon;
  if Icon <> icoNone then
    P.Glyph(Icon, R, Scale(14), Text)
  else
    P.Text(W11Wide(IntToStr(Index + 1)), R, TextFont(txBodyStrong), Text, whCenter, wvCenter, []);
end;

procedure TW11Stepper.PaintCaption(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State;
  Step: TW11StepState);
var
  Pal: PW11Palette;
  Style: TW11TextStyle;
  Color: TW11Color;
  T: TRect;
  H: Integer;
begin
  Pal := Palette;
  if Step = ssCurrent then Style := txBodyStrong else Style := txBody;
  if State = wsDisabled then
    Color := Pal.TextDisabled
  else if Step = ssToCome then
    Color := Pal.TextSecondary
  else
    Color := Pal.TextPrimary;
  H := TextFont(Style).Height * 4 div 3 + Scale(2);
  T := Rect(R.Left + Scale(4), R.Top, R.Right - Scale(4), R.Top + H);
  P.Text(W11Wide(Items[Index].Caption), T, TextFont(Style), Color, whCenter, wvTop, [wtEllipsis]);
  if Items[Index].Description <> '' then
  begin
    T := Rect(T.Left, T.Bottom, T.Right, R.Bottom);
    if State = wsDisabled then Color := Pal.TextDisabled else Color := Pal.TextSecondary;
    P.Text(W11Wide(Items[Index].Description), T, TextFont(txCaption), Color, whCenter, wvTop, [wtWrap, wtEllipsis]);
  end;
end;

procedure TW11Stepper.PaintContent(P: TW11Painter);
var
  I, J, Y: Integer;
  A, B: TRect;
  Filled: Single;
begin
  EnsureLayout;
  { the connectors first, between each marker and the next one shown }
  I := StepFrom(-1, 1);
  while I >= 0 do
  begin
    J := I;
    repeat
      Inc(J);
    until (J >= Items.Count) or (Items[J].Visible and not Items[J].Separator);
    if J >= Items.Count then Break;
    A := MarkerRect(I);
    B := MarkerRect(J);
    Y := (A.Top + A.Bottom) div 2;
    if J <= ItemIndex then
    begin
      if I = FAnimSegment then Filled := FAnim.Value else Filled := 1;
    end
    else
      Filled := 0;
    PaintConnector(P, A.Right + Scale(8), B.Left - Scale(8), Y, Filled);
    I := J;
  end;
  inherited PaintContent(P);
end;

procedure TW11Stepper.PaintItem(P: TW11Painter; Index: Integer; const R: TRect);
var
  S: TW11State;
  Step: TW11StepState;
  M: TRect;
begin
  Step := StepState(Index);
  if not Items[Index].Enabled then
    S := wsDisabled
  else if StepClickable(Index) and (Index <> ItemIndex) then
    S := ItemState(Index)
  else
    S := wsRest;
  M := MarkerRect(Index);
  PaintMarker(P, Index, M, S, Step);
  PaintCaption(P, Index, Rect(R.Left, M.Bottom + Scale(8), R.Right, R.Bottom), S, Step);
end;

procedure TW11Stepper.PaintFocus(P: TW11Painter);
var
  R: TRect;
begin
  if (FocusIndex < 0) or (FocusIndex >= Items.Count) or not ItemShown(FocusIndex) then Exit;
  R := MarkerRect(FocusIndex);
  InflateRect(R, Scale(6), Scale(6));
  W11DrawFocus(P, R, (R.Bottom - R.Top) / 2, Palette^, Dpi);
end;

end.
