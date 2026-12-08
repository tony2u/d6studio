{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Commands;

{ Commands found and run: TW11CommandPalette and TW11TabbedCommandBar.

  Class tree, and what to override in a descendant:

    TW11CommandPalette       a pop-up at the top of its form (ShortCut, by
    |                        default Ctrl+Shift+P, or Execute) with a search box
    |                        over a list of the form's commands: its actions and
    |                        main menu items (or those of ActionList and Menu)
    |                        and Items. What is typed filters them by
    |                        W11FuzzyMatch (the letters in order, word starts
    |                        first), the matched letters marked; the commands
    |                        run lately come first. Up / Down / Page Up / Page
    |                        Down move, Enter runs, Esc or a click outside
    |                        closes. GatherCommands collects the commands (it
    |                        calls AddAction, AddMenuItems, AddItem), MatchScore
    |                        rates one against the text, RunCommand runs one,
    |                        PlaceWindow places the pop-up. The window is a
    |                        TW11Flyout's (W11Flyouts): it takes the keyboard.
    TW11PaletteCommand       one command found: its source (the action, menu
    |                        item or TW11Item), caption, path, shortcut text,
    |                        icon or image, enabled state; OnFilter may change
    |                        them or leave the command out.
    TW11CommandPaletteList   the list of the pop-up (a TW11CustomRowList):
    |                        PaintRow draws a command, PaintMatchedText its
    |                        caption with the matched letters.
    TW11TabbedCommandBar     tabs (a TW11SelectorBar) over a command bar (a
                             TW11CommandBar) on a card: Tabs is a collection of
                             TW11CommandTab, each with its own Items; the bar
                             shows the chosen tab's. TabStripHeight and
                             CommandRect lay it out, LoadCommands fills the bar,
                             CommandClick runs a command.

  The palette's list holds copies of nothing: it reads the commands of the
  palette. The tabbed bar's command bar holds copies of the tab's items
  without their OnClick; a click runs the tab's own item. }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, Menus, ActnList, ImgList, AppEvnts, W11Compat, W11Paint,
  W11Theme, W11Visuals, W11Controls, W11Containers, W11Edits, W11Navigation, W11Collections, W11Flyouts;

type
  { The characters of a text a search matched (1-based indexes, ascending). }
  TW11MatchHits = array of Integer;

  TW11PaletteCommandKind = (pcAction, pcMenuItem, pcItem);

  { A command of the palette. Source is the TCustomAction, TMenuItem or TW11Item. }
  TW11PaletteCommand = class
  public
    Kind: TW11PaletteCommandKind;
    Source: TObject;
    { What the list shows and the search reads. }
    Caption: WideString;
    { The menu path or the action's category, shown at the right in secondary text. }
    Path: WideString;
    ShortCut: WideString;
    { A glyph, or an image of Images (ImageIndex >= 0) when Icon is 0. }
    Icon: TW11Icon;
    Images: TCustomImageList;
    ImageIndex: Integer;
    Enabled: Boolean;
    { Its place in the order found; the last search's score and matched characters. }
    Order: Integer;
    Score: Integer;
    Hits: TW11MatchHits;
  end;

  TW11CommandFilterEvent = procedure(Sender: TObject; Command: TW11PaletteCommand; var Accept: Boolean) of object;
  TW11CommandExecuteEvent = procedure(Sender: TObject; Command: TW11PaletteCommand; var Handled: Boolean) of object;

  TW11CommandPalette = class;

  { The list of the palette's pop-up: the palette's shown commands, one a row,
    the chosen one (FocusedRow) with the selection's ground. It never takes the
    focus: the search box keeps it and the pop-up passes the keys on. }
  TW11CommandPaletteList = class(TW11CustomRowList)
  private
    FCommandPalette: TW11CommandPalette;
  protected
    function RowCount: Integer; override;
    function AutoRowHeight: Integer; override;
    function RowEnabled(Row: Integer): Boolean; override;
    function RowSelected(Row: Integer): Boolean; override;
    procedure PaintRow(P: TW11Painter; Row: Integer; const R: TRect); override;
    procedure RowClick(Row, Sub: Integer); override;
    { Draws Text left-aligned in R, the characters of Hits in semibold accent
      text, the rest in Color; cut with an ellipsis where it does not fit. }
    procedure PaintMatchedText(P: TW11Painter; const Text: WideString; const Hits: TW11MatchHits;
      const R: TRect; const Font: TW11FontSpec; Color: TW11Color); virtual;
  public
    constructor CreateFor(APalette: TW11CommandPalette);
    { Chooses Row (kept in range) and scrolls it into view. }
    procedure SelectRow(Row: Integer);
    { Moves the choice by Delta rows. }
    procedure MoveSelection(Delta: Integer);
    procedure Changed;
    property CommandPalette: TW11CommandPalette read FCommandPalette;
  end;

  TW11CommandPalette = class(TComponent)
  private
    FActionList: TCustomActionList;
    FMenu: TMenu;
    FItems: TW11Items;
    FShortCut: TShortCut;
    FMaxRecent: Integer;
    FVisibleRows: Integer;
    FWidth: Integer;
    FPlaceholderText: string;
    FCommands: TList;
    FShown: TList;
    FRecent: TList;
    FFlyout: TW11Flyout;
    FContent: TW11Card;
    FBox: TW11TextBox;
    FList: TW11CommandPaletteList;
    FAppEvents: TApplicationEvents;
    FFiltering: Boolean;
    FShowsIcons: Boolean;
    FOnFilter: TW11CommandFilterEvent;
    FOnExecute: TW11CommandExecuteEvent;
    FOnClosed: TNotifyEvent;
    procedure SetActionList(Value: TCustomActionList);
    procedure SetMenu(Value: TMenu);
    procedure SetItems(Value: TW11Items);
    procedure BoxChange(Sender: TObject);
    procedure AppShortCut(var Msg: TWMKey; var Handled: Boolean);
    procedure ClearCommands;
    function GetIsOpen: Boolean;
    function GetShownCount: Integer;
    function GetShown(Index: Integer): TW11PaletteCommand;
    function RecentRank(Source: TObject): Integer;
    procedure Remember(Source: TObject);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { The form the palette belongs to: its owner, else the active form. }
    function HostForm: TCustomForm; virtual;
    { Collects the commands: ActionList's actions and Menu's items, or - when
      neither is set - those of every action list and main menu the host form
      owns; then Items. Calls OnFilter for each. }
    procedure GatherCommands; virtual;
    { Adds a command of Source and returns it; nil when OnFilter leaves it out
      (the command is then freed). AddAction, AddMenuItems and AddItem use it. }
    function AddCommand(Kind: TW11PaletteCommandKind; Source: TObject; const Caption, Path: WideString;
      ShortCut: TShortCut; Enabled: Boolean): TW11PaletteCommand;
    procedure AddAction(Action: TContainedAction; Images: TCustomImageList); virtual;
    { The items under Item that have no sub-items, Path their parents' captions. }
    procedure AddMenuItems(Item: TMenuItem; const Path: WideString; Images: TCustomImageList); virtual;
    procedure AddItem(Item: TW11Item); virtual;
    { True when a command of Source was found already. }
    function HasCommand(Source: TObject): Boolean;
    { Rates Command against Query (not empty): its score, -1 when it does not
      match; sets Command.Hits. W11FuzzyMatch on the caption by default. }
    function MatchScore(Command: TW11PaletteCommand; const Query: WideString): Integer; virtual;
    { Filters and orders the commands for Query into the list. }
    procedure Filter(const Query: WideString);
    { Runs Command (the pop-up is closed already): OnExecute, then the action's
      Execute, the menu item's Click or the item's OnClick. }
    procedure RunCommand(Command: TW11PaletteCommand); virtual;
    { Places the pop-up's window AForm: centred near the top of the host form's
      client area (HostRect, on the screen), inside the monitor's work area. }
    procedure PlaceWindow(AForm: TW11FlyoutForm; const HostRect: TRect); virtual;
    procedure DoClosed; virtual;
    property List: TW11CommandPaletteList read FList;
    property SearchBox: TW11TextBox read FBox;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Opens the pop-up (nothing while it is open). }
    procedure Execute;
    procedure Close;
    { Runs the shown command Index (when enabled) after closing the pop-up. }
    procedure Choose(Index: Integer);
    property IsOpen: Boolean read GetIsOpen;
    { The commands the list shows, in its order. }
    property ShownCount: Integer read GetShownCount;
    { True when a shown command has an icon or image: the list keeps a column for them. }
    property ShowsIcons: Boolean read FShowsIcons;
    property Shown[Index: Integer]: TW11PaletteCommand read GetShown;
  published
    { The actions to offer; with Menu nil and this nil, every action list and
      main menu of the form. }
    property ActionList: TCustomActionList read FActionList write SetActionList;
    { Commands besides the actions and menu items: their OnClick runs. }
    property Items: TW11Items read FItems write SetItems;
    { The commands run lately shown first: how many are remembered (0: none). }
    property MaxRecent: Integer read FMaxRecent write FMaxRecent default 5;
    property Menu: TMenu read FMenu write SetMenu;
    property PlaceholderText: string read FPlaceholderText write FPlaceholderText;
    { Opens the pop-up while the host form is active (0: none); pressed again
      in the pop-up, closes it. }
    property ShortCut: TShortCut read FShortCut write FShortCut default 24656;
    { The rows the list shows at once. }
    property VisibleRows: Integer read FVisibleRows write FVisibleRows default 9;
    { The pop-up's width at 96 DPI (at most the form's less a margin). }
    property Width: Integer read FWidth write FWidth default 560;
    property OnClosed: TNotifyEvent read FOnClosed write FOnClosed;
    { Before a command runs; Handled skips its own run. }
    property OnExecute: TW11CommandExecuteEvent read FOnExecute write FOnExecute;
    { For each command found: Accept False leaves it out; the command's fields
      (Caption, Icon ...) may be changed. }
    property OnFilter: TW11CommandFilterEvent read FOnFilter write FOnFilter;
  end;

  TW11TabbedCommandBar = class;

  { A tab of a TW11TabbedCommandBar: its caption and icon, and its commands. }
  TW11CommandTab = class(TCollectionItem)
  private
    FCaption: string;
    FIcon: TW11Icon;
    FItems: TW11Items;
    procedure SetCaption(const Value: string);
    procedure SetIcon(Value: TW11Icon);
    procedure SetItems(Value: TW11Items);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(Collection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
  published
    property Caption: string read FCaption write SetCaption;
    property Icon: TW11Icon read FIcon write SetIcon default icoNone;
    { The tab's commands: TW11Item as on a TW11CommandBar (Group igSecondary:
      in the More menu). }
    property Items: TW11Items read FItems write SetItems;
  end;

  TW11CommandTabs = class(TOwnedCollection)
  private
    function GetItem(Index: Integer): TW11CommandTab;
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    function Add: TW11CommandTab;
    property Items[Index: Integer]: TW11CommandTab read GetItem; default;
  end;

  TW11TabbedCommandBar = class(TW11Card)
  private
    FTabs: TW11CommandTabs;
    FTabIndex: Integer;
    FSelector: TW11SelectorBar;
    FCommands: TW11CommandBar;
    FUpdating: Boolean;
    FOnItemClick: TW11ItemEvent;
    FOnTabChange: TNotifyEvent;
    procedure SetTabs(Value: TW11CommandTabs);
    procedure SetTabIndex(Value: Integer);
    function GetShowLabels: Boolean;
    procedure SetShowLabels(Value: Boolean);
    procedure SelectorChange(Sender: TObject);
    procedure LayoutParts;
  protected
    procedure Loaded; override;
    procedure CreateWnd; override;
    procedure Resize; override;
    procedure ScaleMetrics(M, D: Integer); override;
    procedure AlignControls(AControl: TControl; var Rect: TRect); override;
    procedure PaintSurface(P: TW11Painter); override;
    { The height of the tab strip at the control's DPI (40 at 96). }
    function TabStripHeight: Integer; virtual;
    { The card under the tabs that the command bar lies in. }
    function CommandRect: TRect; virtual;
    { The tabs or their commands changed: the strip and the bar again. }
    procedure TabsChanged; virtual;
    { The chosen tab's commands into the bar. }
    procedure LoadCommands; virtual;
    { The bar's command Index was clicked: the tab's item's OnClick, then OnItemClick. }
    procedure CommandClick(Index: Integer); virtual;
    { TabIndex changed: OnTabChange. }
    procedure Change; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { The chosen tab, nil when there is none. }
    function CurrentTab: TW11CommandTab;
    property TabStrip: TW11SelectorBar read FSelector;
    property CommandBar: TW11CommandBar read FCommands;
  published
    property Align default alTop;
    property Anchors;
    property Enabled;
    property ShowLabels: Boolean read GetShowLabels write SetShowLabels default True;
    property Surface default sfLayer;
    property TabIndex: Integer read FTabIndex write SetTabIndex default 0;
    property Tabs: TW11CommandTabs read FTabs write SetTabs;
    property Visible;
    { A command was clicked (the tab's own TW11Item). }
    property OnItemClick: TW11ItemEvent read FOnItemClick write FOnItemClick;
    property OnTabChange: TNotifyEvent read FOnTabChange write FOnTabChange;
  end;

{ Rates how well Query matches Text, ignoring case and the spaces of Query:
  -1 when its letters are not all in Text in their order, else a score - higher
  for letters at word starts (after a space or punctuation, or a capital after a
  small letter), letters next to each other, a match at the start, a short
  Text. Hits gets the matched characters of Text. An empty Query scores 0. }
function W11FuzzyMatch(const Query, Text: WideString; var Hits: TW11MatchHits): Integer;

implementation

uses SysUtils;

{ ---- W11FuzzyMatch ---- }

function IsWordStart(const S: WideString; I: Integer): Boolean;
var
  C, Prev: WideChar;
begin
  if I <= 1 then
  begin
    Result := True;
    Exit;
  end;
  C := S[I];
  Prev := S[I - 1];
  case Prev of
    ' ', '_', '-', '.', '/', '\', ':', '(', '>', '&', ',':
      Result := True;
  else
    Result := IsCharUpperW(C) and IsCharLowerW(Prev);
  end;
end;

{ Finds the letters of Q (lower case) in L (Text in lower case) in order, the
  first one at Start: each next one at a word start of S where one lies ahead,
  else at its next occurrence. }
function MatchPass(const Q, L, S: WideString; Start: Integer; PreferStarts: Boolean;
  var Hits: TW11MatchHits): Boolean;
var
  K, I, From, Found: Integer;
begin
  Result := False;
  SetLength(Hits, Length(Q));
  Hits[0] := Start;
  From := Start + 1;
  for K := 2 to Length(Q) do
  begin
    Found := 0;
    if PreferStarts then
      for I := From to Length(L) do
        if (L[I] = Q[K]) and IsWordStart(S, I) then
        begin
          Found := I;
          Break;
        end;
    if Found = 0 then
      for I := From to Length(L) do
        if L[I] = Q[K] then
        begin
          Found := I;
          Break;
        end;
    if Found = 0 then Exit;
    Hits[K - 1] := Found;
    From := Found + 1;
  end;
  Result := True;
end;
function PassScore(const Q, L, S: WideString; const Hits: TW11MatchHits): Integer;
var
  K, I, Gap: Integer;
begin
  Result := 0;
  for K := 0 to High(Hits) do
  begin
    I := Hits[K];
    Inc(Result);
    if IsWordStart(S, I) then Inc(Result, 10);
    if K > 0 then
    begin
      Gap := I - Hits[K - 1] - 1;
      if Gap = 0 then
        Inc(Result, 6)
      else if Gap > 3 then
        Dec(Result, 3)
      else
        Dec(Result, Gap);
    end;
  end;
  if (Length(Hits) > 0) and (Hits[0] = 1) then Inc(Result, 8);
  if Copy(L, 1, Length(Q)) = Q then Inc(Result, 20);
  if L = Q then Inc(Result, 40);
  Dec(Result, Length(S) div 10);
end;

function W11FuzzyMatch(const Query, Text: WideString; var Hits: TW11MatchHits): Integer;
var
  Q, L: WideString;
  I, Start, Score: Integer;
  Prefer: Boolean;
  Other: TW11MatchHits;
begin
  Hits := nil;
  Q := '';
  for I := 1 to Length(Query) do
    if Query[I] <> ' ' then
      Q := Q + Query[I];
  Q := WideLowerCase(Q);
  if Q = '' then
  begin
    Result := 0;
    Exit;
  end;
  L := WideLowerCase(Text);
  Result := -1;
  { every place of the first letter, each way of finding the others: the best }
  for Start := 1 to Length(L) do
    if L[Start] = Q[1] then
      for Prefer := True downto False do
        if MatchPass(Q, L, Text, Start, Prefer, Other) then
        begin
          Score := PassScore(Q, L, Text, Other);
          if Score > Result then
          begin
            Result := Score;
            Hits := Copy(Other);
          end;
        end;
end;
{ ---- the palette's pop-up ---- }

type
  { The pop-up's window: the keys that move and choose go to the list, Enter
    and Esc make no beep in the search box. }
  TW11CommandPaletteForm = class(TW11FlyoutForm)
  protected
    function ContentPadding: Integer; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
  end;

  TW11CommandPaletteFlyout = class(TW11Flyout)
  private
    FCommandPalette: TW11CommandPalette;
  protected
    function FlyoutFormClass: TW11FlyoutFormClass; override;
    procedure PlaceFlyout(AForm: TW11FlyoutForm; const TargetRect: TRect); override;
    procedure DoClosed; override;
  end;

function PaletteOf(Form: TW11FlyoutForm): TW11CommandPalette;
begin
  Result := TW11CommandPaletteFlyout(Form.Flyout).FCommandPalette;
end;

function TW11CommandPaletteForm.ContentPadding: Integer;
begin
  Result := MulDiv(8, GetControlDpi(Surface), 96);
end;

procedure TW11CommandPaletteForm.KeyDown(var Key: Word; Shift: TShiftState);
var
  Pal: TW11CommandPalette;
begin
  Pal := PaletteOf(Self);
  if Shift * [ssAlt, ssCtrl] = [] then
    case Key of
      VK_UP: Pal.List.MoveSelection(-1);
      VK_DOWN: Pal.List.MoveSelection(1);
      VK_PRIOR: Pal.List.MoveSelection(1 - Pal.VisibleRows);
      VK_NEXT: Pal.List.MoveSelection(Pal.VisibleRows - 1);
      VK_RETURN: Pal.Choose(Pal.List.FocusedRow);
    else
      inherited KeyDown(Key, Shift);
      Exit;
    end
  else
  begin
    inherited KeyDown(Key, Shift);
    Exit;
  end;
  Key := 0;
end;

procedure TW11CommandPaletteForm.KeyPress(var Key: Char);
begin
  if (Key = #13) or (Key = #27) then
    Key := #0
  else
    inherited KeyPress(Key);
end;

function TW11CommandPaletteFlyout.FlyoutFormClass: TW11FlyoutFormClass;
begin
  Result := TW11CommandPaletteForm;
end;

procedure TW11CommandPaletteFlyout.PlaceFlyout(AForm: TW11FlyoutForm; const TargetRect: TRect);
begin
  FCommandPalette.PlaceWindow(AForm, TargetRect);
end;

procedure TW11CommandPaletteFlyout.DoClosed;
begin
  inherited DoClosed;
  FCommandPalette.DoClosed;
end;

{ ---- TW11CommandPaletteList ---- }

constructor TW11CommandPaletteList.CreateFor(APalette: TW11CommandPalette);
begin
  inherited Create(APalette);
  FCommandPalette := APalette;
  TabStop := False;
  EmptyText := 'No commands found';
end;

function TW11CommandPaletteList.RowCount: Integer;
begin
  Result := FCommandPalette.ShownCount;
end;

function TW11CommandPaletteList.AutoRowHeight: Integer;
begin
  Result := 36;
end;

function TW11CommandPaletteList.RowEnabled(Row: Integer): Boolean;
begin
  Result := FCommandPalette.Shown[Row].Enabled;
end;

function TW11CommandPaletteList.RowSelected(Row: Integer): Boolean;
begin
  Result := Row = FocusedRow;
end;

procedure TW11CommandPaletteList.RowClick(Row, Sub: Integer);
begin
  FCommandPalette.Choose(Row);
end;

procedure TW11CommandPaletteList.SelectRow(Row: Integer);
begin
  if RowCount = 0 then Exit;
  if Row < 0 then Row := 0;
  if Row >= RowCount then Row := RowCount - 1;
  FocusRow(Row, []);
end;

procedure TW11CommandPaletteList.MoveSelection(Delta: Integer);
begin
  if FocusedRow < 0 then
    SelectRow(0)
  else
    SelectRow(FocusedRow + Delta);
end;

procedure TW11CommandPaletteList.Changed;
begin
  RowsChanged;
  if HandleAllocated then
    Scroller.ScrollTo(0, False);
  SelectRow(0);
end;

procedure TW11CommandPaletteList.PaintMatchedText(P: TW11Painter; const Text: WideString;
  const Hits: TW11MatchHits; const R: TRect; const Font: TW11FontSpec; Color: TW11Color);
var
  Marked: array of Boolean;
  Strong: TW11FontSpec;
  I, J, K, X, W: Integer;
  Hit: Boolean;
  Run: WideString;
  F: TW11FontSpec;
  C: TW11Color;
begin
  if Length(Hits) = 0 then
  begin
    P.Text(Text, R, Font, Color, whLeft, wvCenter, [wtEllipsis]);
    Exit;
  end;
  SetLength(Marked, Length(Text) + 1);
  for K := 0 to High(Hits) do
    if (Hits[K] >= 1) and (Hits[K] <= Length(Text)) then
      Marked[Hits[K]] := True;
  Strong := Font;
  Strong.Weight := FW_SEMIBOLD;
  X := R.Left;
  I := 1;
  while I <= Length(Text) do
  begin
    Hit := Marked[I];
    J := I;
    while (J <= Length(Text)) and (Marked[J] = Hit) do
      Inc(J);
    Run := Copy(Text, I, J - I);
    if Hit then
    begin
      F := Strong;
      C := Palette.AccentText;
      if Color = Palette.TextDisabled then C := Color;
    end
    else
    begin
      F := Font;
      C := Color;
    end;
    W := P.TextSize(Run, F).cx;
    if X + W > R.Right then
    begin
      { the rest, cut where it ends }
      P.Text(Copy(Text, I, MaxInt), Rect(X, R.Top, R.Right, R.Bottom), F, C, whLeft, wvCenter, [wtEllipsis]);
      Exit;
    end;
    P.Text(Run, Rect(X, R.Top, X + W + Scale(4), R.Bottom), F, C, whLeft, wvCenter, []);
    Inc(X, W);
    I := J;
  end;
end;

procedure TW11CommandPaletteList.PaintRow(P: TW11Painter; Row: Integer; const R: TRect);
var
  Cmd: TW11PaletteCommand;
  Pal: PW11Palette;
  F: TW11FontSpec;
  TextC, SecC: TW11Color;
  X, Right, Mid, W, Sz: Integer;
  IR: TRect;
begin
  Cmd := FCommandPalette.Shown[Row];
  Pal := Palette;
  F := TextFont(txBody);
  if Cmd.Enabled then
  begin
    TextC := Pal.TextPrimary;
    SecC := Pal.TextSecondary;
  end
  else
  begin
    TextC := Pal.TextDisabled;
    SecC := Pal.TextDisabled;
  end;
  Mid := (R.Top + R.Bottom) div 2;
  X := R.Left + Scale(16);
  if FCommandPalette.ShowsIcons then
  begin
    Sz := Scale(16);
    IR := Rect(X, Mid - Sz div 2, X + Sz, Mid - Sz div 2 + Sz);
    if Cmd.Icon <> icoNone then
      P.Glyph(Cmd.Icon, IR, Sz, TextC)
    else if (Cmd.Images <> nil) and (Cmd.ImageIndex >= 0) and (Cmd.ImageIndex < Cmd.Images.Count) then
      P.DrawImage(Cmd.Images, Cmd.ImageIndex, X + (Sz - Cmd.Images.Width) div 2, Mid - Cmd.Images.Height div 2,
        Cmd.Enabled);
    Inc(X, Scale(28));
  end;
  Right := R.Right - Scale(12);
  if Cmd.ShortCut <> '' then
  begin
    W := P.TextSize(Cmd.ShortCut, F).cx;
    P.Text(Cmd.ShortCut, Rect(Right - W - Scale(4), R.Top, Right, R.Bottom), F, SecC, whRight, wvCenter, []);
    Dec(Right, W + Scale(20));
  end;
  if Cmd.Path <> '' then
  begin
    W := P.TextSize(Cmd.Path, F).cx;
    if W > (Right - X) div 3 then W := (Right - X) div 3;
    P.Text(Cmd.Path, Rect(Right - W, R.Top, Right, R.Bottom), F, SecC, whRight, wvCenter, [wtEllipsis]);
    Dec(Right, W + Scale(16));
  end;
  PaintMatchedText(P, Cmd.Caption, Cmd.Hits, Rect(X, R.Top, Right, R.Bottom), F, TextC);
end;

{ ---- TW11CommandPalette ---- }

constructor TW11CommandPalette.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FItems := TW11Items.Create(Self, TW11Item);
  FShortCut := Menus.ShortCut(Ord('P'), [ssCtrl, ssShift]);
  FMaxRecent := 5;
  FVisibleRows := 9;
  FWidth := 560;
  FPlaceholderText := 'Type a command';
  FCommands := TList.Create;
  FShown := TList.Create;
  FRecent := TList.Create;
  if not (csDesigning in ComponentState) then
  begin
    FContent := TW11Card.Create(Self);
    FContent.Surface := sfTransparent;
    FContent.ShowBorder := False;
    FContent.Visible := False;
    FBox := TW11TextBox.Create(Self);
    FBox.Parent := FContent;
    FBox.OnChange := BoxChange;
    FList := TW11CommandPaletteList.CreateFor(Self);
    FList.Parent := FContent;
    FFlyout := TW11CommandPaletteFlyout.Create(Self);
    TW11CommandPaletteFlyout(FFlyout).FCommandPalette := Self;
    FFlyout.Content := FContent;
    FAppEvents := TApplicationEvents.Create(Self);
    FAppEvents.OnShortCut := AppShortCut;
  end;
end;

destructor TW11CommandPalette.Destroy;
begin
  if FFlyout <> nil then FFlyout.Hide;
  ClearCommands;
  FCommands.Free;
  FShown.Free;
  FRecent.Free;
  FItems.Free;
  inherited Destroy;
end;

procedure TW11CommandPalette.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation <> opRemove then Exit;
  if AComponent = FActionList then FActionList := nil;
  if AComponent = FMenu then FMenu := nil;
end;

procedure TW11CommandPalette.SetActionList(Value: TCustomActionList);
begin
  FActionList := Value;
  if Value <> nil then Value.FreeNotification(Self);
end;

procedure TW11CommandPalette.SetMenu(Value: TMenu);
begin
  FMenu := Value;
  if Value <> nil then Value.FreeNotification(Self);
end;

procedure TW11CommandPalette.SetItems(Value: TW11Items);
begin
  FItems.Assign(Value);
end;

function TW11CommandPalette.GetIsOpen: Boolean;
begin
  Result := (FFlyout <> nil) and FFlyout.IsOpen;
end;

function TW11CommandPalette.GetShownCount: Integer;
begin
  Result := FShown.Count;
end;

function TW11CommandPalette.GetShown(Index: Integer): TW11PaletteCommand;
begin
  Result := TW11PaletteCommand(FShown[Index]);
end;

function TW11CommandPalette.HostForm: TCustomForm;
begin
  if Owner is TCustomForm then
    Result := TCustomForm(Owner)
  else if Owner is TControl then
    Result := GetParentForm(TControl(Owner))
  else
    Result := nil;
  if Result = nil then
    Result := Screen.ActiveCustomForm;
end;

procedure TW11CommandPalette.ClearCommands;
var
  I: Integer;
begin
  FShown.Clear;
  for I := 0 to FCommands.Count - 1 do
    TObject(FCommands[I]).Free;
  FCommands.Clear;
end;

function TW11CommandPalette.HasCommand(Source: TObject): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to FCommands.Count - 1 do
    if TW11PaletteCommand(FCommands[I]).Source = Source then
    begin
      Result := True;
      Exit;
    end;
end;

function CleanCaption(const S: string): WideString;
var
  T: string;
begin
  T := Trim(StripHotkey(S));
  if (Length(T) > 3) and (Copy(T, Length(T) - 2, 3) = '...') then
    T := TrimRight(Copy(T, 1, Length(T) - 3));
  Result := W11Wide(T);
end;

function TW11CommandPalette.AddCommand(Kind: TW11PaletteCommandKind; Source: TObject;
  const Caption, Path: WideString; ShortCut: TShortCut; Enabled: Boolean): TW11PaletteCommand;
var
  Accept: Boolean;
begin
  Result := TW11PaletteCommand.Create;
  Result.Kind := Kind;
  Result.Source := Source;
  Result.Caption := Caption;
  Result.Path := Path;
  if ShortCut <> 0 then
    Result.ShortCut := W11Wide(ShortCutToText(ShortCut));
  Result.ImageIndex := -1;
  Result.Enabled := Enabled;
  Result.Order := FCommands.Count;
  Accept := True;
  if Assigned(FOnFilter) then FOnFilter(Self, Result, Accept);
  if Accept then
    FCommands.Add(Result)
  else
  begin
    Result.Free;
    Result := nil;
  end;
end;

procedure TW11CommandPalette.AddAction(Action: TContainedAction; Images: TCustomImageList);
var
  A: TCustomAction;
  Cmd: TW11PaletteCommand;
begin
  if not (Action is TCustomAction) then Exit;
  A := TCustomAction(Action);
  A.Update;
  if not A.Visible or (CleanCaption(A.Caption) = '') or HasCommand(A) then Exit;
  Cmd := AddCommand(pcAction, A, CleanCaption(A.Caption), W11Wide(A.Category), A.ShortCut, A.Enabled);
  if Cmd <> nil then
  begin
    Cmd.Images := Images;
    Cmd.ImageIndex := A.ImageIndex;
  end;
end;

procedure TW11CommandPalette.AddMenuItems(Item: TMenuItem; const Path: WideString; Images: TCustomImageList);
var
  I: Integer;
  M: TMenuItem;
  Sub: WideString;
  Cmd: TW11PaletteCommand;
begin
  for I := 0 to Item.Count - 1 do
  begin
    M := Item[I];
    if not M.Visible or M.IsLine or (CleanCaption(M.Caption) = '') then Continue;
    if M.Count > 0 then
    begin
      if Path = '' then
        Sub := CleanCaption(M.Caption)
      else
        Sub := Path + ' ' + WideChar($203A) + ' ' + CleanCaption(M.Caption);
      AddMenuItems(M, Sub, Images);
      Continue;
    end;
    { an item of an action already found runs that action }
    if (M.Action <> nil) and HasCommand(M.Action) then Continue;
    if M.Action <> nil then M.Action.Update;
    Cmd := AddCommand(pcMenuItem, M, CleanCaption(M.Caption), Path, M.ShortCut, M.Enabled);
    if Cmd <> nil then
    begin
      Cmd.Images := Images;
      Cmd.ImageIndex := M.ImageIndex;
    end;
  end;
end;

procedure TW11CommandPalette.AddItem(Item: TW11Item);
var
  Cmd: TW11PaletteCommand;
begin
  if not Item.Visible or Item.Separator or (Item.Caption = '') then Exit;
  Cmd := AddCommand(pcItem, Item, CleanCaption(Item.Caption), W11Wide(Item.Description), 0, Item.Enabled);
  if Cmd <> nil then
    Cmd.Icon := Item.Icon;
end;

procedure TW11CommandPalette.GatherCommands;
var
  Form: TCustomForm;
  I, J: Integer;
begin
  ClearCommands;
  if (FActionList = nil) and (FMenu = nil) then
  begin
    Form := HostForm;
    if Form <> nil then
    begin
      for I := 0 to Form.ComponentCount - 1 do
        if Form.Components[I] is TCustomActionList then
          with TCustomActionList(Form.Components[I]) do
            for J := 0 to ActionCount - 1 do
              AddAction(Actions[J], Images);
      for I := 0 to Form.ComponentCount - 1 do
        if Form.Components[I] is TMainMenu then
          AddMenuItems(TMainMenu(Form.Components[I]).Items, '', TMainMenu(Form.Components[I]).Images);
    end;
  end
  else
  begin
    if FActionList <> nil then
      for J := 0 to FActionList.ActionCount - 1 do
        AddAction(FActionList.Actions[J], FActionList.Images);
    if FMenu <> nil then
      AddMenuItems(FMenu.Items, '', FMenu.Images);
  end;
  for I := 0 to FItems.Count - 1 do
    AddItem(FItems[I]);
  { what was run lately but is no longer offered is forgotten }
  for I := FRecent.Count - 1 downto 0 do
    if not HasCommand(TObject(FRecent[I])) then
      FRecent.Delete(I);
end;

function TW11CommandPalette.RecentRank(Source: TObject): Integer;
begin
  Result := FRecent.IndexOf(Source);
end;

procedure TW11CommandPalette.Remember(Source: TObject);
begin
  FRecent.Remove(Source);
  if FMaxRecent <= 0 then Exit;
  FRecent.Insert(0, Source);
  while FRecent.Count > FMaxRecent do
    FRecent.Delete(FRecent.Count - 1);
end;

function TW11CommandPalette.MatchScore(Command: TW11PaletteCommand; const Query: WideString): Integer;
begin
  Result := W11FuzzyMatch(Query, Command.Caption, Command.Hits);
end;

procedure TW11CommandPalette.Filter(const Query: WideString);
var
  I, J, Rank: Integer;
  Cmd: TW11PaletteCommand;
  Keys: array of Integer;
  Key: Integer;
  Searching: Boolean;
begin
  FShown.Clear;
  Searching := Trim(Query) <> '';
  SetLength(Keys, FCommands.Count);
  for I := 0 to FCommands.Count - 1 do
  begin
    Cmd := TW11PaletteCommand(FCommands[I]);
    Rank := RecentRank(Cmd.Source);
    Key := 0;
    if Searching then
    begin
      Cmd.Score := MatchScore(Cmd, Query);
      if Cmd.Score < 0 then Continue;
      { higher first; a recent command gains a little }
      Key := -Cmd.Score * 64;
      if Rank >= 0 then Dec(Key, (FMaxRecent - Rank) * 8);
    end
    else
    begin
      Cmd.Score := 0;
      Cmd.Hits := nil;
      { the recent ones in their order, then the rest as found }
      if Rank >= 0 then Key := Rank - 1000000;
    end;
    { a stable insertion by key }
    J := FShown.Count;
    while (J > 0) and (Keys[J - 1] > Key) do
    begin
      Keys[J] := Keys[J - 1];
      Dec(J);
    end;
    Keys[J] := Key;
    FShown.Insert(J, Cmd);
  end;
  FShowsIcons := False;
  for I := 0 to FShown.Count - 1 do
    with Shown[I] do
      if (Icon <> icoNone) or ((Images <> nil) and (ImageIndex >= 0)) then
        FShowsIcons := True;
  if FList <> nil then FList.Changed;
end;

procedure TW11CommandPalette.BoxChange(Sender: TObject);
begin
  if not FFiltering then
    Filter(W11Wide(FBox.Text));
end;

procedure TW11CommandPalette.PlaceWindow(AForm: TW11FlyoutForm; const HostRect: TRect);
var
  Form: TCustomForm;
  Client, Work, R: TRect;
  W, H: Integer;
begin
  Form := HostForm;
  if (Form <> nil) and Form.HandleAllocated then
  begin
    Client.TopLeft := Form.ClientToScreen(Point(0, 0));
    Client.BottomRight := Form.ClientToScreen(Point(Form.ClientWidth, Form.ClientHeight));
  end
  else
    Client := HostRect;
  W := AForm.Width;
  H := AForm.Height;
  R.Left := (Client.Left + Client.Right - W) div 2;
  R.Top := Client.Top + MulDiv(40, GetControlDpi(AForm.Surface), 96);
  R.Right := R.Left + W;
  R.Bottom := R.Top + H;
  Work := MonitorWorkAreaAt(Point((Client.Left + Client.Right) div 2, Client.Top));
  if R.Right > Work.Right then OffsetRect(R, Work.Right - R.Right, 0);
  if R.Bottom > Work.Bottom then OffsetRect(R, 0, Work.Bottom - R.Bottom);
  if R.Left < Work.Left then OffsetRect(R, Work.Left - R.Left, 0);
  if R.Top < Work.Top then OffsetRect(R, 0, Work.Top - R.Top);
  AForm.SetBounds(R.Left, R.Top, W, H);
end;

procedure TW11CommandPalette.Execute;
var
  Form: TCustomForm;
  Dpi, W, BoxH, Gap, ListH: Integer;
begin
  if (FFlyout = nil) or IsOpen then Exit;
  Form := HostForm;
  if Form = nil then Exit;
  GatherCommands;
  FFiltering := True;
  try
    FBox.Text := '';
    FBox.PlaceholderText := FPlaceholderText;
  finally
    FFiltering := False;
  end;
  Filter('');
  Dpi := GetControlDpi(Form);
  W := MulDiv(FWidth, Dpi, 96);
  if (Form.ClientWidth > 0) and (W > Form.ClientWidth - MulDiv(48, Dpi, 96)) then
    W := Form.ClientWidth - MulDiv(48, Dpi, 96);
  if W < MulDiv(240, Dpi, 96) then W := MulDiv(240, Dpi, 96);
  BoxH := MulDiv(32, Dpi, 96);
  Gap := MulDiv(8, Dpi, 96);
  if FVisibleRows < 1 then FVisibleRows := 1;
  ListH := FVisibleRows * MulDiv(36, Dpi, 96) + 2 * MulDiv(4, Dpi, 96);
  FContent.SetBounds(0, 0, W, BoxH + Gap + ListH);
  FBox.SetBounds(0, 0, W, BoxH);
  FList.SetBounds(0, BoxH + Gap, W, ListH);
  FFlyout.ShowAt(Form);
  FList.Changed;
end;

procedure TW11CommandPalette.Close;
begin
  if FFlyout <> nil then FFlyout.Hide;
end;

procedure TW11CommandPalette.Choose(Index: Integer);
var
  Cmd: TW11PaletteCommand;
begin
  if (Index < 0) or (Index >= FShown.Count) then Exit;
  Cmd := Shown[Index];
  if not Cmd.Enabled then Exit;
  Remember(Cmd.Source);
  Close;
  RunCommand(Cmd);
end;

procedure TW11CommandPalette.RunCommand(Command: TW11PaletteCommand);
var
  Handled: Boolean;
begin
  Handled := False;
  if Assigned(FOnExecute) then FOnExecute(Self, Command, Handled);
  if Handled then Exit;
  case Command.Kind of
    pcAction: TBasicAction(Command.Source).Execute;
    pcMenuItem: TMenuItem(Command.Source).Click;
    pcItem:
      if Assigned(TW11Item(Command.Source).OnClick) then
        TW11Item(Command.Source).OnClick(Command.Source);
  end;
end;

procedure TW11CommandPalette.DoClosed;
begin
  if Assigned(FOnClosed) then FOnClosed(Self);
end;

procedure TW11CommandPalette.AppShortCut(var Msg: TWMKey; var Handled: Boolean);
var
  Active: TCustomForm;
begin
  if Handled or (FShortCut = 0) or (Menus.ShortCut(Msg.CharCode, KeyDataToShiftState(Msg.KeyData)) <> FShortCut) then Exit;
  Active := Screen.ActiveCustomForm;
  if IsOpen then
  begin
    if Active = FFlyout.Form then
    begin
      Close;
      Handled := True;
    end;
  end
  else if (Active <> nil) and (Active = HostForm) then
  begin
    Handled := True;
    Execute;
  end;
end;

{ ---- TW11CommandTab ---- }

type
  { A tab's items: a change reaches the tabbed bar through the tab. }
  TW11CommandTabItems = class(TW11Items)
  protected
    procedure Update(Item: TCollectionItem); override;
  end;

  { The tabbed bar's command bar: a click runs the tab's own item. }
  TW11TabCommandBar = class(TW11CommandBar)
  protected
    procedure ItemClick(Index: Integer); override;
  end;

procedure TW11CommandTabItems.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TW11CommandTab then
    TW11CommandTab(Owner).Changed(False);
end;

procedure TW11TabCommandBar.ItemClick(Index: Integer);
begin
  inherited ItemClick(Index);
  if Owner is TW11TabbedCommandBar then
    TW11TabbedCommandBar(Owner).CommandClick(Index);
end;

constructor TW11CommandTab.Create(Collection: TCollection);
begin
  FItems := TW11CommandTabItems.Create(Self, TW11Item);
  inherited Create(Collection);
end;

destructor TW11CommandTab.Destroy;
begin
  FItems.Free;
  FItems := nil;
  inherited Destroy;
end;

procedure TW11CommandTab.Assign(Source: TPersistent);
begin
  if Source is TW11CommandTab then
  begin
    FCaption := TW11CommandTab(Source).Caption;
    FIcon := TW11CommandTab(Source).Icon;
    FItems.Assign(TW11CommandTab(Source).Items);
    Changed(False);
  end
  else
    inherited Assign(Source);
end;

function TW11CommandTab.GetDisplayName: string;
begin
  if FCaption <> '' then
    Result := FCaption
  else
    Result := inherited GetDisplayName;
end;

procedure TW11CommandTab.SetCaption(const Value: string);
begin
  FCaption := Value;
  Changed(False);
end;

procedure TW11CommandTab.SetIcon(Value: TW11Icon);
begin
  FIcon := Value;
  Changed(False);
end;

procedure TW11CommandTab.SetItems(Value: TW11Items);
begin
  FItems.Assign(Value);
end;

{ ---- TW11CommandTabs ---- }

function TW11CommandTabs.Add: TW11CommandTab;
begin
  Result := TW11CommandTab(inherited Add);
end;

function TW11CommandTabs.GetItem(Index: Integer): TW11CommandTab;
begin
  Result := TW11CommandTab(inherited Items[Index]);
end;

procedure TW11CommandTabs.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TW11TabbedCommandBar then
    TW11TabbedCommandBar(Owner).TabsChanged;
end;

{ ---- TW11TabbedCommandBar ---- }

constructor TW11TabbedCommandBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTabs := TW11CommandTabs.Create(Self, TW11CommandTab);
  Surface := sfLayer;
  Align := alTop;
  Width := 640;
  Height := 96;
  FSelector := TW11SelectorBar.Create(Self);
  FSelector.Align := alNone;
  FSelector.Parent := Self;
  FSelector.OnChange := SelectorChange;
  FCommands := TW11TabCommandBar.Create(Self);
  FCommands.Align := alNone;
  FCommands.Parent := Self;
end;

destructor TW11TabbedCommandBar.Destroy;
begin
  FTabs.Free;
  FTabs := nil;
  inherited Destroy;
end;

procedure TW11TabbedCommandBar.Loaded;
begin
  inherited Loaded;
  TabsChanged;
end;

procedure TW11TabbedCommandBar.SetTabs(Value: TW11CommandTabs);
begin
  FTabs.Assign(Value);
end;

function TW11TabbedCommandBar.CurrentTab: TW11CommandTab;
begin
  if (FTabs <> nil) and (FTabIndex >= 0) and (FTabIndex < FTabs.Count) then
    Result := FTabs[FTabIndex]
  else
    Result := nil;
end;

procedure TW11TabbedCommandBar.SetTabIndex(Value: Integer);
begin
  if csLoading in ComponentState then
  begin
    FTabIndex := Value;
    Exit;
  end;
  if Value >= FTabs.Count then Value := FTabs.Count - 1;
  if Value < 0 then Value := 0;
  if Value = FTabIndex then Exit;
  FTabIndex := Value;
  FUpdating := True;
  try
    if FTabIndex < FSelector.Items.Count then
      FSelector.ItemIndex := FTabIndex;
  finally
    FUpdating := False;
  end;
  LoadCommands;
  Change;
end;

function TW11TabbedCommandBar.GetShowLabels: Boolean;
begin
  Result := FCommands.ShowLabels;
end;

procedure TW11TabbedCommandBar.SetShowLabels(Value: Boolean);
begin
  FCommands.ShowLabels := Value;
end;

procedure TW11TabbedCommandBar.SelectorChange(Sender: TObject);
begin
  if not FUpdating and (FSelector.ItemIndex >= 0) then
    TabIndex := FSelector.ItemIndex;
end;

procedure TW11TabbedCommandBar.TabsChanged;
var
  I: Integer;
  It: TW11Item;
begin
  if (FTabs = nil) or (FSelector = nil) or (csLoading in ComponentState) or
    (csDestroying in ComponentState) or FUpdating then Exit;
  FUpdating := True;
  try
    FSelector.Items.BeginUpdate;
    try
      FSelector.Items.Clear;
      for I := 0 to FTabs.Count - 1 do
      begin
        It := FSelector.Items.Add;
        It.Caption := FTabs[I].Caption;
        It.Icon := FTabs[I].Icon;
      end;
    finally
      FSelector.Items.EndUpdate;
    end;
    if FTabIndex >= FTabs.Count then FTabIndex := FTabs.Count - 1;
    if FTabIndex < 0 then FTabIndex := 0;
    if FTabs.Count > 0 then
      FSelector.ItemIndex := FTabIndex
    else
      FSelector.ItemIndex := -1;
  finally
    FUpdating := False;
  end;
  LoadCommands;
end;

procedure TW11TabbedCommandBar.LoadCommands;
var
  Tab: TW11CommandTab;
  I: Integer;
begin
  if (FCommands = nil) or (csLoading in ComponentState) then Exit;
  Tab := CurrentTab;
  FCommands.Items.BeginUpdate;
  try
    if Tab = nil then
      FCommands.Items.Clear
    else
    begin
      FCommands.Items.Assign(Tab.Items);
      { the copies run nothing themselves: CommandClick runs the tab's item }
      for I := 0 to FCommands.Items.Count - 1 do
      begin
        FCommands.Items[I].OnClick := nil;
        FCommands.Items[I].Page := nil;
      end;
    end;
  finally
    FCommands.Items.EndUpdate;
  end;
end;

procedure TW11TabbedCommandBar.CommandClick(Index: Integer);
var
  Tab: TW11CommandTab;
  Item: TW11Item;
begin
  Tab := CurrentTab;
  if (Tab = nil) or (Index < 0) or (Index >= Tab.Items.Count) then Exit;
  Item := Tab.Items[Index];
  if Assigned(Item.OnClick) then Item.OnClick(Item);
  if Assigned(FOnItemClick) then FOnItemClick(Self, Item);
end;

procedure TW11TabbedCommandBar.Change;
begin
  if Assigned(FOnTabChange) then FOnTabChange(Self);
end;

function TW11TabbedCommandBar.TabStripHeight: Integer;
begin
  Result := Scale(40);
end;

function TW11TabbedCommandBar.CommandRect: TRect;
begin
  Result := Rect(0, TabStripHeight, ClientWidth, ClientHeight);
end;

procedure TW11TabbedCommandBar.LayoutParts;
var
  C: TRect;
  Inset: Integer;
begin
  { the client size needs the window: CreateWnd comes back here }
  if (FSelector = nil) or (FCommands = nil) or not HandleAllocated then Exit;
  Inset := Scale(4);
  C := CommandRect;
  FSelector.SetBounds(Scale(4), 0, ClientWidth - Scale(8), TabStripHeight);
  FCommands.SetBounds(C.Left + Inset, C.Top + Inset, C.Right - C.Left - 2 * Inset, C.Bottom - C.Top - 2 * Inset);
end;

procedure TW11TabbedCommandBar.AlignControls(AControl: TControl; var Rect: TRect);
begin
  inherited AlignControls(AControl, Rect);
  LayoutParts;
end;

procedure TW11TabbedCommandBar.CreateWnd;
begin
  inherited CreateWnd;
  LayoutParts;
end;

procedure TW11TabbedCommandBar.Resize;
begin
  inherited Resize;
  LayoutParts;
end;

procedure TW11TabbedCommandBar.ScaleMetrics(M, D: Integer);
begin
  inherited ScaleMetrics(M, D);
  LayoutParts;
end;

procedure TW11TabbedCommandBar.PaintSurface(P: TW11Painter);
begin
  { the tabs lie on the parent's ground, the commands on the card }
  PaintCardAt(P, CommandRect);
end;

end.
