{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdCompBar;

{ D6 Studio - the Components view: the components of the installed
  packages as a list that is filtered as one types, after Component Bar (an expert for Delphi
  5 ... 2006). It replaced the component palette.

  * in the view's frame, as Component Bar's, from the top: the tool bar (Bar, hidden by default; the dock lays it out
    inside the frame, as every view's bar - OnToolBarChange: its owner gives it to the view's panel) - its four sort
    modes (by name, last used, most used, the palette's), Match Anywhere (its Extended filter mode), Letter Bar,
    Reset Usage Statistics, Properties -; Component Bar's header: what the list shows - All
    Components, a page of the palette (Delphi's order; Environment Options | Palette arranges and hides them) or
    the filter - in bold, a drop-down list of the categories drawn as that text (CategoryBox, TCategoryBoxHook: its
    list scrolls with the wheel, which a menu taller than the screen does not), the buttons at its right
    show the previous / next category, and while a category or a filter is shown a clear button left of
    them goes back to All Components (as Esc);
  * the letter bar beside the list, at its right by default (Component Bar's letter box): the letters the
    components' names begin with, a click filters the list by one, a second click clears it; when they do not
    fit, the bar scrolls (its arrows, the wheel);
  * the list: icon and name of each component (the category below the name unless hidden) -
    Delphi 7's Frames tool among them, first on Standard (the owner inserts a frame for it)
    - in the order of the sort mode. Two looks: the
    classic one (the default) and the current one (the icon as it is, the UI font). The classic one,
    Component Bar's own (on clBtnFace in clBtnText, the icon on Delphi 7's raised 28 x 28
    tile, the category in Small Fonts, the components added from the view before in bold).

  What is typed in the list is the filter, over every category (as Component Bar's: the category
  goes back to All Components, and choosing a category clears the filter): the names that begin
  with the text, then - with Match Anywhere - those that hold it further on; * and ? make it a mask.
  Enter or a double click chooses the selected component (with Shift: AddingAfter - beside the one
  added before), OnChoose: the owner's Add to Form,
  which calls AddSelected; without it AddSelected itself), AddSelected adds it to the form being
  designed (OnAdd); a
  drag onto the form drops it there (OnCanDrop, OnDrop); Esc during the drag ends it without a
  drop. Otherwise Esc shows all the components again (no filter, no category), Shift+Up /
  Shift+Down choose the previous / next category, Ctrl+Enter jumps to the selected component's
  category. Positions come from the mouse messages. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, StdCtrls, ExtCtrls, ComCtrls, Forms, Masks, Menus,
  ActnList, SdUI, SdDesignHost;

type
  TSdCompAddEvent = procedure(Sender: TObject; Cls: TComponentClass; var Done: Boolean) of object;
  TSdCompCanAddEvent = procedure(Sender: TObject; var Allowed: Boolean) of object;
  TSdCompDropEvent = procedure(Sender: TObject; Cls: TComponentClass; const ScreenPt: TPoint;
    var Done: Boolean) of object;
  TSdCompCanDropEvent = procedure(Sender: TObject; const ScreenPt: TPoint; var Accept: Boolean) of object;
  { Component Bar's sort modes: by name, the last used first, the most used first, the palette's order }
  TSdCompSort = (csName, csRecentlyUsed, csMostUsed, csPaletteOrder);

  { A filter of names, typed into a list (the Components view) or a search box (View | Component
    List, the list dialogs): the text, or a mask with * and ?. A text that cannot be a mask ("["
    without "]", more than 30 "*") matches nothing - it is being typed, an exception on every key
    would be no help. }
  TSdNameFilter = class
  private
    FText: string;
    FIsMask: Boolean;
    FMask: TMask;
    FLetters: string;             // the text without its spaces, in capitals (Score) ...
    FCased: string;               // ... and as typed
  public
    constructor Create(const Text: string);
    destructor Destroy; override;
    { 1: the name starts with the text (or matches the mask; also for no text); > 1: it holds
      the text further on; 0: no match }
    function Match(const Name: string): Integer;
    { how well a name matches the text: 0 not at all, else twice its rank, plus 1 when the text's own
      case matches as well at rank 3 and above (MF: MainForm before miFold). The ranks, any case: 6 the name is the text,
      5 it starts with it, 4 the text's parts start the name's words in order from its first one -
      CamelCase, 'TMF' and 'TMaFo' find TAppBuilder -, 3 the same from a later word ('MF', 'Form'), 2
      the name holds the text, 1 it holds its letters in order. A mask: 4 when it matches, else 0;
      no text: 2 }
    function Score(const Name: string): Integer;
  end;

  { the view: a form made once (its tool bars, header, list, menus and their events in the .dfm),
    docked by the IDE - a child window then, without a border }
  TSdComponentBar = class(TForm)
    Bar: TToolBar;
    tbSortName: TToolButton;
    tbSortRecent: TToolButton;
    tbSortMost: TToolButton;
    tbSortPalette: TToolButton;
    tbSep1: TToolButton;
    tbMatchAnywhere: TToolButton;
    tbLetterBar: TToolButton;
    tbSep2: TToolButton;
    tbFavourites: TToolButton;
    tbSep4: TToolButton;
    tbProperties: TToolButton;
    Header: TPanel;
    CategoryBox: TComboBox;
    CategoryBar: TToolBar;
    tbShowAll: TToolButton;
    tbPrevCategory: TToolButton;
    tbNextCategory: TToolButton;
    List: TListBox;
    MenuActions: TActionList;
    aCompAdd: TAction;
    aCompShowCategory: TAction;
    aCompFavourite: TAction;
    aCompShowFavourites: TAction;
    aCompAll: TAction;
    aCompPrevCategory: TAction;
    aCompNextCategory: TAction;
    aCompSortName: TAction;
    aCompSortRecent: TAction;
    aCompSortMost: TAction;
    aCompSortPalette: TAction;
    aCompMatchAnywhere: TAction;
    aCompToolBar: TAction;
    aCompLetterBar: TAction;
    aCompClassic: TAction;
    aCompLettersLeft: TAction;
    aCompLettersRight: TAction;
    aCompResetUsage: TAction;
    aCompProperties: TAction;
    CategoryActions: TActionList;
    CompPopup: TPopupMenu;
    pmComp1: TMenuItem;
    pmComp2: TMenuItem;
    pmCompFavourite: TMenuItem;
    pmComp3: TMenuItem;
    pmComp4: TMenuItem;
    pmCompSort: TMenuItem;
    pmCompSort0: TMenuItem;
    pmCompSort1: TMenuItem;
    pmCompSort2: TMenuItem;
    pmCompSort3: TMenuItem;
    pmCompSort4: TMenuItem;
    pmCompSort5: TMenuItem;
    pmCompToolBar: TMenuItem;
    pmCompLetters: TMenuItem;
    pmCompClassic: TMenuItem;
    pmCompReset: TMenuItem;
    pmComp7: TMenuItem;
    pmComp5: TMenuItem;
    pmComp11: TMenuItem;
    LetterPopup: TPopupMenu;
    pmLettersLeft: TMenuItem;
    pmLettersRight: TMenuItem;
    LetterTimer: TTimer;
    procedure CategoryBoxCloseUp(Sender: TObject);
    procedure CategoryBoxDrawItem(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
    procedure CategoryBoxDropDown(Sender: TObject);
    procedure CategoryBoxSelect(Sender: TObject);
    procedure MenuActionsUpdate(Action: TBasicAction; var Handled: Boolean);
    procedure LetterTimerTimer(Sender: TObject);
    procedure ListClick(Sender: TObject);
    procedure ListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ListKeyPress(Sender: TObject; var Key: Char);
    procedure ListDrawItem(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
    procedure ListMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure ListMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure ListMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
  private
    FLoaded: Boolean;                 // the categories were read (Reload)
    FReloadPending: Boolean;          // the palette changed while the view had no window
    FCommandsPass: Cardinal;          // the pass of the actions' updates MenuActionsUpdate ran UpdateCommands in
    FCategories: TStringList;         // the palette's pages that offer a component, in its order
    FCategory: string;                // the category shown ('': All Components)
    FMatchAnywhere: Boolean;          // the filter also keeps names that hold it further on
    FOnCanAdd: TSdCompCanAddEvent;
    FHeaderLine: Integer;             // the line under the header (client y)
    FToolBar: Boolean;                // the tool bar shown (hidden by default)
    FLetterBar: Boolean;              // the letter bar beside the list (Component Bar's letter box)
    FLettersLeft: Boolean;            // ... at its left, else at its right
    FLetterRect: TRect;               // ... its place (empty: not shown)
    FLetterLine: Integer;             // ... the line between it and the list (client x)
    FLetters: string;                 // the letters a component's name begins with, A to Z: the bar's rows
    FLetterTop: Integer;              // ... the first row shown (the bar scrolls when they do not fit)
    FLetterRowH, FLetterArrowH: Integer;  // ... a row's height and an arrow band's (Resize)
    FLetterWheel: Integer;            // ... parts of wheel notches (UIWheelSteps)
    FScrollDir: Integer;              // ... -1 / 1 while an arrow is held (LetterTimer repeats it)
    FMousePos: TPoint;                // the pointer's last place over the view
    FHotLetter: Integer;              // the row under the pointer (FLetters' index), LetterUp / LetterDown; -1 none
    FLetterOnly: Boolean;             // the filter is a letter clicked: only the names that begin with it
    FLetterBmp: TBitmap;              // the letter bar is drawn here first
    FPressed, FDragging: Boolean;
    FDragFrom: TPoint;
    FDragClass: TComponentClass;
    FDragItem: TPaletteItem;         // what is dragged (a component template too)
    FOnAdd: TSdCompAddEvent;
    FOnChoose: TNotifyEvent;
    FAddingAfter: Boolean;            // Shift held for the add being made (AddingAfter)
    FOnDrop: TSdCompDropEvent;
    FOnCanDrop: TSdCompCanDropEvent;
    FOnStatusChange: TNotifyEvent;
    FOnToolBarChange: TNotifyEvent;
    FFilter: string;              // typed in the list: TSdNameFilter's text or mask
    FClassic: Boolean;
    FHideCategory: Boolean;
    FUsed: TStringList;           // the components added from the view: Class=count;last use
    FFavourites: TStrings;        // the favourites by ItemTitle, sorted (Favourites)
    FHasFavourites: Boolean;      // the Favourites category is listed: a favourite is offered, or it is shown
    FUsedIndex: TStringList;      // ... their class names, sorted; Objects: the line in FUsed (UsageOf)
    FUsedStale: Boolean;          // ... FUsed changed since FUsedIndex was made
    FSortMode: TSdCompSort;
    FResetDelay: Integer;         // seconds after which typing in the list starts a new filter
    FLastTyped: Cardinal;         // GetTickCount of the last character typed into the list
    FListColor: TColor;           // clDefault: the look's own
    FSmallFont: TFont;            // the classic look's category: Small Fonts 7
    FRowBmp: TBitmap;             // a row is drawn here first
    FListFrame: TRect;            // the bevel around the list (the Object Inspector's)
    FChosenClass: TComponentClass;  // the item chosen (NoteChoice): its class ...
    FChosenCaption: string;         // ... and its caption ('' for a component)
    FAutoChoice: Boolean;           // the list chose its first item itself, not the user (NoteUserChoice)
    FHeaderText: string;            // the header: the category, All Components or the filter (UpdateHeader)
    FHeaderColor: TColor;           // ... its text's colour, the look's (UpdateRowHeight)
    FHeaderHot: Boolean;            // ... the pointer is over it: underlined
    procedure SetClassic(Value: Boolean);
    procedure SetHideCategory(Value: Boolean);
    procedure UpdateRowHeight;
    procedure MarkUsed(Cls: TComponentClass);
    procedure SetSortMode(Value: TSdCompSort);
    procedure SetMatchAnywhere(Value: Boolean);
    procedure SetListColor(Value: TColor);
    procedure SetToolBar(Value: Boolean);
    procedure SetLetterBar(Value: Boolean);
    procedure SetLettersLeft(Value: Boolean);
    procedure LayoutChanged;
    function LetterRows(out Top: Integer; out Arrows: Boolean): Integer;
    function LetterAt(X, Y: Integer): Integer;
    function LetterArrowOn(Hit: Integer): Boolean;
    function LetterFilter: Integer;
    procedure PaintLetters;
    procedure InvalidateLetters;
    procedure LetterClick(Index: Integer);
    function ScrollLetters(Delta: Integer): Boolean;
    procedure StopLetterScroll;
    procedure WMEraseBkgnd(var Message: TWMEraseBkgnd); message WM_ERASEBKGND;
    procedure WMContextMenu(var Message: TWMContextMenu); message WM_CONTEXTMENU;
    procedure WMMouseLeave(var Message: TMessage); message WM_MOUSELEAVE;
    procedure WMMouseWheel(var Message: TWMMouseWheel); message WM_MOUSEWHEEL;
    procedure WMCaptureChanged(var Message: TMessage); message WM_CAPTURECHANGED;
    function UsageOf(const ClassName: string; out Count: Integer; out Last: TDateTime): Boolean;
    procedure UsedChanged(Sender: TObject);
    procedure IndexUsed;
    procedure UsageChanged;
    function GetUsed: TStrings;
    procedure FavouritesChanged(Sender: TObject);
    procedure StatusChanged;
    procedure Refill;
    procedure ReadCategories;
    procedure RefillFromTop;
    procedure FillCategoryBox;
    procedure CategoryClick(Sender: TObject);
    procedure PaintHeaderBox(DC: HDC);
    procedure SetHeaderHot(Value: Boolean);
    procedure UpdateHeader;
    procedure LayoutHeader;
    procedure NoteChoice;
    procedure NoteUserChoice;
    procedure SetFilter(const Value: string);
    procedure ShowList(const Category, Filter: string; LetterOnly: Boolean);
    function ListCommandKey(Key: Word; Shift: TShiftState): Boolean;
    procedure ListDoubleClick(After: Boolean);
    function StarAt(X: Integer): Boolean;
    procedure RunCommand(A: TAction);
    procedure ListCancel;
    procedure StopDrag;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure CreateWnd; override;
    procedure Resize; override;
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Reload;                           // the palette changed (packages, its layout)
    procedure AddSelected;                      // Add to Form
    procedure Choose(After: Boolean);           // Enter, a double click: OnChoose, else AddSelected
    { the components of a category ('' = All Components), the filter cleared (Component Bar's) }
    procedure ShowCategory(const Name: string);
    { the previous (-1) / next (1) category, round; from All Components the last / first }
    procedure StepCategory(Delta: Integer);
    { Reset Usage Statistics: no component counts as added from the view any more }
    procedure ResetUsage;
    { the item is one of the favourites; Add to / Remove from Favourites on the selected one }
    function IsFavourite(Item: TPaletteItem): Boolean;
    procedure ToggleFavourite(Item: TPaletteItem = nil);        // nil: the selected item
    { the Favourites category is shown; Show Favourites shows it, or - shown - All Components }
    function ShowingFavourites: Boolean;
    procedure ShowFavourites;
    { the states of the view's commands: MenuActions' OnUpdate (at idle, when a menu opens, before a
      command runs); OnCanAdd says whether Add to Form can add }
    procedure UpdateCommands;
    { its menu opens: the states, and Component Bar's captions, which name the selected component and
      its category }
    procedure MenuOpening;
    { A is one of its switches - a sort order, Match Anywhere, Tool Bar, Letter Bar, the letter bar's
      side -: the view set as it says (its owner keeps them with the options); False for another command }
    function Switch(A: TObject): Boolean;
    function SelectedClass: TComponentClass;
    { the item chosen / dragged: a component template has its text (TPaletteItem.Template) }
    function SelectedItem: TPaletteItem;
    property DragItem: TPaletteItem read FDragItem;
    function SelectedCategory: string;
    { the status line's text: how many components the list shows, and their order }
    function StatusText: string;
    function DebugText: string;
    property FilterText: string read FFilter write SetFilter;
    property Classic: Boolean read FClassic write SetClassic;              // Component Bar's look (default)
    property HideCategory: Boolean read FHideCategory write SetHideCategory;   // False by default
    property Used: TStrings read GetUsed;      // kept by the owner (the settings): Class=count;last use
    { the favourites (kept by the owner): a component's class name, a component template's caption;
      while one of them is offered, the category Favourites leads the categories with them }
    property Favourites: TStrings read FFavourites;
    property SortMode: TSdCompSort read FSortMode write SetSortMode;           // csName by default
    { the filter keeps the names that hold the text anywhere (Component Bar's Extended mode), else
      only those that begin with it (its Simple mode); True by default }
    property MatchAnywhere: Boolean read FMatchAnywhere write SetMatchAnywhere;
    { the letter bar: A to Z beside the list, a click filters by a letter (Component Bar's letter box); shown
      by default, at the list's right (LettersLeft False) }
    property LetterBar: Boolean read FLetterBar write SetLetterBar;
    { the tool bar at the frame's top; hidden by default (the menu's Tool Bar shows it); OnToolBarChange when it
      comes or goes }
    property ToolBar: Boolean read FToolBar write SetToolBar;
    property LettersLeft: Boolean read FLettersLeft write SetLettersLeft;
    property ResetDelay: Integer read FResetDelay write FResetDelay;           // 0: never
    property ListColor: TColor read FListColor write SetListColor;             // clDefault: the look's
    property OnAdd: TSdCompAddEvent read FOnAdd write FOnAdd;
    property OnCanAdd: TSdCompCanAddEvent read FOnCanAdd write FOnCanAdd;
    property OnChoose: TNotifyEvent read FOnChoose write FOnChoose;
    { during OnChoose / OnAdd: Shift was held with Enter or the double click - the component goes
      beside the one added before (several in a row), not into the selected container }
    property AddingAfter: Boolean read FAddingAfter;
    property OnDrop: TSdCompDropEvent read FOnDrop write FOnDrop;
    property OnCanDrop: TSdCompCanDropEvent read FOnCanDrop write FOnCanDrop;
    { the header's text colour, the look's: the status line's text takes it too }
    property HeaderColor: TColor read FHeaderColor;
    { the list or the filter changed - StatusText says something new -, or the list's colour, the
      status line's ground (List.Color, the text HeaderColor) }
    property OnStatusChange: TNotifyEvent read FOnStatusChange write FOnStatusChange;
    { ToolBar changed: Bar is to be laid out above the view's header, or no longer (the dock's panel's ToolBar) }
    property OnToolBarChange: TNotifyEvent read FOnToolBarChange write FOnToolBarChange;
  end;

const
  AllComponents = 'All Components';
  FavouritesName = 'Favourites';      // the category of the favourites (a palette page of that name gives way)

{ the keys of a list that a search box above it passes on (Up, Down, Page Up, Page Down): the
  list box moves its own selection; True and Key 0 when it was one of them }
function ForwardListKey(List: TWinControl; var Key: Word): Boolean;

{ Into: the names of All that the filter Text keeps, with their objects - those that start with
  it, then (unless PrefixOnly) those that hold it further on, each in All's order }
procedure FillFiltered(const Text: string; All, Into: TStrings; PrefixOnly: Boolean = False);
{ Into: the names of All that match Text (TSdNameFilter.Score), with their objects - the best match
  first, then the shorter name, then All's order }
procedure FillFuzzy(const Text: string; All, Into: TStrings);

const
  { the height of a list's row with a component's palette icon: its 24 px, 2 px above and below }
  ComponentRowHeight = 28;

{ a palette icon (B, as the design host keeps it - transparent; nil: none) at its own size on C, X from the left,
  centred between Top and Bottom }
procedure DrawPaletteIcon(C: TCanvas; X, Top, Bottom: Integer; B: TBitmap);
{ ... AClass's }
procedure DrawComponentIcon(C: TCanvas; X, Top, Bottom: Integer; AClass: TClass);

implementation

uses
  CommCtrl, SdIcons;

{$R *.dfm}

function ForwardListKey(List: TWinControl; var Key: Word): Boolean;
begin
  Result := Key in [VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT];
  if not Result then Exit;
  SendMessage(List.Handle, WM_KEYDOWN, Key, 0);
  Key := 0;
end;

{ the star's left in a row W wide (16 px, 4 px from the right end) }
function StarLeft(W: Integer): Integer;
begin
  Result := W - 4 - 16;
end;

{ an item by its name: a component template's caption (a template of a component's class is not
  that component), else the class name - the menu's, the favourites' }
function ItemTitle(Item: TPaletteItem): string;
begin
  if Item.Caption <> '' then Result := Item.Caption else Result := Item.ComponentClass.ClassName;
end;

{ ... as the list shows it: a component without its T (Frames for the Frames tool) }
function ItemName(Item: TPaletteItem): string;
begin
  if Item.Caption <> '' then Result := Item.Caption else Result := ComponentDisplayName(Item.ComponentClass.ClassName);
end;

procedure DrawPaletteIcon(C: TCanvas; X, Top, Bottom: Integer; B: TBitmap);
begin
  if B <> nil then C.Draw(X, Top + (Bottom - Top - B.Height) div 2, B);
end;

procedure DrawComponentIcon(C: TCanvas; X, Top, Bottom: Integer; AClass: TClass);
begin
  if AClass <> nil then DrawPaletteIcon(C, X, Top, Bottom, DesignHost.ComponentBitmap(AClass));
end;

{ ---------------------------------------------------------------- TSdNameFilter }

constructor TSdNameFilter.Create(const Text: string);
begin
  inherited Create;
  FText := AnsiUpperCase(Trim(Text));
  FCased := StringReplace(Trim(Text), ' ', '', [rfReplaceAll]);
  FLetters := AnsiUpperCase(FCased);
  FIsMask := (Pos('*', FText) > 0) or (Pos('?', FText) > 0);
  if FIsMask then
    try
      FMask := TMask.Create(FText);
    except
      on EMaskException do FMask := nil;
    end;
end;

destructor TSdNameFilter.Destroy;
begin
  FMask.Free;
  inherited;
end;

function TSdNameFilter.Match(const Name: string): Integer;
begin
  if FText = '' then Result := 1
  else if FIsMask then Result := Ord((FMask <> nil) and FMask.Matches(Name))
  else Result := Pos(FText, AnsiUpperCase(Name));
end;

{ a word of a name begins at I: its first character, one after "_", a capital after a small letter or a
  digit, the last capital of a run before a small letter (HTMLParser: H, P), the first digit of a run }
function WordStart(const Name: string; I: Integer): Boolean;
begin
  if I = 1 then Result := True
  else if Name[I - 1] = '_' then Result := Name[I] <> '_'
  else if Name[I] in ['A'..'Z'] then
    Result := not (Name[I - 1] in ['A'..'Z']) or ((I < Length(Name)) and (Name[I + 1] in ['a'..'z']))
  else if Name[I] in ['0'..'9'] then Result := not (Name[I - 1] in ['0'..'9'])
  else Result := False;
end;

{ Q from QI on as parts that each start a word of Name (Upper: Name in capitals) at or after NI, in
  order - the first one exactly at NI when AtStart; a part as long as it can be first, then shorter }
function WordsMatch(const Q, Name, Upper: string; QI, NI: Integer; AtStart: Boolean): Boolean;
var
  H, K, Last: Integer;
begin
  Result := QI > Length(Q);
  if Result then Exit;
  if AtStart then Last := NI else Last := Length(Name);
  for H := NI to Last do
    if (H <= Length(Name)) and (Upper[H] = Q[QI]) and WordStart(Name, H) then
    begin
      K := 1;
      while (QI + K <= Length(Q)) and (H + K <= Length(Name)) and (Upper[H + K] = Q[QI + K]) do Inc(K);
      while K >= 1 do
      begin
        if WordsMatch(Q, Name, Upper, QI + K, H + K, False) then
        begin
          Result := True;
          Exit;
        end;
        Dec(K);
      end;
    end;
end;

{ the rank of Score: Q matched in Text, Name as Text in its own case (Text: Name, or Name in capitals) }
function NameRank(const Q, Name, Text: string): Integer;
var
  P, I: Integer;
begin
  P := Pos(Q, Text);
  if Text = Q then Result := 6
  else if P = 1 then Result := 5
  else if WordsMatch(Q, Name, Text, 1, 1, True) then Result := 4
  else if WordsMatch(Q, Name, Text, 1, 1, False) then Result := 3
  else if P > 0 then Result := 2
  else
  begin
    { the letters in order, anywhere }
    P := 1;
    for I := 1 to Length(Text) do
      if (P <= Length(Q)) and (Text[I] = Q[P]) then Inc(P);
    Result := Ord(P > Length(Q));
  end;
end;

function TSdNameFilter.Score(const Name: string): Integer;
begin
  if FLetters = '' then Result := 2
  else if FIsMask then Result := 4 * Ord((FMask <> nil) and FMask.Matches(Name))
  else
  begin
    Result := NameRank(FLetters, Name, AnsiUpperCase(Name));
    { the case counts where the text's parts are the name's words or its start: among names that only
      hold the letters, a name in capitals would have them in any text's case }
    if Result > 0 then Result := 2 * Result + Ord((Result >= 3) and (NameRank(FCased, Name, Name) = Result));
  end;
end;

procedure FillFuzzy(const Text: string; All, Into: TStrings);
var
  F: TSdNameFilter;
  Keys: TStringList;
  I, S, N: Integer;
begin
  F := TSdNameFilter.Create(Text);
  Keys := TStringList.Create;
  Into.BeginUpdate;
  try
    for I := 0 to All.Count - 1 do
    begin
      S := F.Score(All[I]);
      N := Length(All[I]);
      if N > 9999 then N := 9999;
      if S > 0 then Keys.AddObject(Format('%.2d%.4d%.7d', [99 - S, N, I]), TObject(I));
    end;
    Keys.Sort;
    Into.Clear;
    for I := 0 to Keys.Count - 1 do
      Into.AddObject(All[Integer(Keys.Objects[I])], All.Objects[Integer(Keys.Objects[I])]);
  finally
    Into.EndUpdate;
    Keys.Free;
    F.Free;
  end;
end;

procedure FillFiltered(const Text: string; All, Into: TStrings; PrefixOnly: Boolean = False);
var
  F: TSdNameFilter;
  Further: TStringList;
  I, M: Integer;
begin
  F := TSdNameFilter.Create(Text);
  Further := TStringList.Create;
  Into.BeginUpdate;
  try
    Into.Clear;
    for I := 0 to All.Count - 1 do
    begin
      M := F.Match(All[I]);
      if M = 1 then Into.AddObject(All[I], All.Objects[I])
      else if (M > 1) and not PrefixOnly then Further.AddObject(All[I], All.Objects[I]);
    end;
    Into.AddStrings(Further);
  finally
    Into.EndUpdate;
    Further.Free;
    F.Free;
  end;
end;

const
  LetterUp = -2;              // the letter bar's arrows (TSdComponentBar.LetterAt)
  LetterDown = -3;
  { the sort modes in the status line, after the count (the tool bar's captions) }
  SortTexts: array[TSdCompSort] of string = ('by name', 'last used first', 'most used first', 'in palette order');

{ the numbers of the usage list (TSdComponentBar.Used): '.' as the decimal
  separator, whatever the user's locale has. D6 has no TFormatSettings, so
  the global DecimalSeparator is what the two helpers below set for the call. }

{ "count;time" for the usage list, with '.' as the decimal separator }
function UsageText(const Count: Integer; const When: TDateTime): string;
var
  Old: Char;
begin
  Old := DecimalSeparator;
  DecimalSeparator := '.';
  try
    Result := Format('%d;%.6f', [Count, When]);
  finally
    DecimalSeparator := Old;
  end;
end;

{ the time of a usage list entry written with '.' }
function UsageTime(const Text: string): TDateTime;
var
  Old: Char;
begin
  Old := DecimalSeparator;
  DecimalSeparator := '.';
  try
    Result := StrToFloatDef(Text, 0);
  finally
    DecimalSeparator := Old;
  end;
end;


{ ---------------------------------------------------------------- the list's hook }

type
  TListAccess = class(TListBox);

  { The list: the left button is handled here, not by the list box. A press chooses the item
    under it and takes the mouse; moving and letting go then belong to the drag alone - the
    list box's own tracking chose the item under the pointer while a component was dragged and
    scrolled at the edges. The press ends without being let go on the list when another window
    takes the mouse, or on Esc (which then goes no further: the filter keeps its text). }
  TCompListHook = class(TUIWindowHook)
  private
    FBar: TSdComponentBar;
    FWidth: Integer;              // the width the rows were drawn for
    FStarClick: Boolean;          // the last press was on a star: its double click is that click's second half
  protected
    procedure Hook(var Message: TMessage); override;
  end;

  { The header's drop-down list of the categories: the closed box is painted here as the header's
    text - bold on the header's ground, underlined under the pointer, the open tree item's chevron
    after it -, without the combo box's frame and button; its list is the combo box's own. }
  TCategoryBoxHook = class(TUIWindowHook)
  private
    FBar: TSdComponentBar;
  protected
    procedure Hook(var Message: TMessage); override;
  end;

procedure TCategoryBoxHook.Hook(var Message: TMessage);
var
  PS: TPaintStruct;
  DC: HDC;
begin
  case Message.Msg of
    WM_ERASEBKGND:
      begin
        Message.Result := 1;
        Exit;
      end;
    WM_PAINT:
      begin
        if Message.WParam <> 0 then
          FBar.PaintHeaderBox(HDC(Message.WParam))
        else
        begin
          DC := BeginPaint(FControl.Handle, PS);
          try
            FBar.PaintHeaderBox(DC);
          finally
            EndPaint(FControl.Handle, PS);
          end;
        end;
        Message.Result := 0;
        Exit;
      end;
    WM_PRINTCLIENT:
      begin
        FBar.PaintHeaderBox(HDC(Message.WParam));
        Message.Result := 0;
        Exit;
      end;
    CM_MOUSEENTER, CM_MOUSELEAVE:
      FBar.SetHeaderHot(Message.Msg = CM_MOUSEENTER);
  end;
  FOldProc(Message);
end;

procedure TCompListHook.Hook(var Message: TMessage);
var
  L: TListAccess;
  P: TPoint;
  I: Integer;
  Shift: TShiftState;
  R: TRect;
begin
  L := TListAccess(FControl);
  case Message.Msg of
    WM_ERASEBKGND:
      begin
        { the rows paint themselves whole (a bitmap each): only what lies below the last one,
          or a resize shows the bare background over every row first (flicker) }
        R := L.ClientRect;
        if L.Items.Count > 0 then R.Top := L.ItemRect(L.Items.Count - 1).Bottom;
        if R.Top < 0 then R.Top := 0;
        if R.Top < R.Bottom then FillRect(TWMEraseBkgnd(Message).DC, R, L.Brush.Handle);
        Message.Result := 1;
        Exit;
      end;
    WM_MOUSEWHEEL:
      { the wheel over the letter bar, sent to the list that has the focus: the bar's }
      if PtInRect(FBar.FLetterRect, FBar.ScreenToClient(SmallPointToPoint(TWMMouseWheel(Message).Pos))) then
      begin
        Message.Result := FBar.Perform(WM_MOUSEWHEEL, Message.WParam, Message.LParam);
        Exit;
      end;
    WM_SIZE:
      begin
        { a row's texts end in "..." at the list's width, and the list box paints only what a resize
          uncovers: a new width paints every row again (each a bitmap: no flicker) }
        FOldProc(Message);
        if LoWord(Message.LParam) <> FWidth then
        begin
          FWidth := LoWord(Message.LParam);
          InvalidateRect(L.Handle, nil, False);
        end;
        Exit;
      end;
    WM_SETFOCUS, WM_KILLFOCUS:
      begin
        { the selected row changes its colours with the focus }
        FOldProc(Message);
        if L.HandleAllocated and (L.ItemIndex >= 0) then
        begin
          R := L.ItemRect(L.ItemIndex);
          InvalidateRect(L.Handle, @R, False);
        end;
        Exit;
      end;
    WM_LBUTTONDOWN, WM_LBUTTONDBLCLK:
      begin
        P := SmallPointToPoint(TWMMouse(Message).Pos);
        Shift := KeysToShiftState(TWMMouse(Message).Keys);
        { a double click after a press on a star: nothing more (the star's press may have changed the
          list - the last favourite gone takes the category -, and the row now under the pointer is
          not what was clicked) }
        if (Message.Msg = WM_LBUTTONDBLCLK) and FStarClick then
        begin
          FStarClick := False;
          Message.Result := 0;
          Exit;
        end;
        I := L.ItemAtPos(P, True);
        if L.CanFocus and not L.Focused then L.SetFocus;
        { on a row's star: that item a favourite, or no longer - not chosen, nothing scrolls }
        FStarClick := (I >= 0) and FBar.StarAt(P.X);
        if FStarClick then
        begin
          FBar.ToggleFavourite(TPaletteItem(L.Items.Objects[I]));
          Message.Result := 0;
          Exit;
        end;
        if I >= 0 then L.ItemIndex := I;
        L.MouseCapture := True;
        if Message.Msg = WM_LBUTTONDBLCLK then FBar.ListDoubleClick(ssShift in Shift)
        else L.MouseDown(mbLeft, Shift, P.X, P.Y);
        Message.Result := 0;
        Exit;
      end;
    WM_MOUSEMOVE:
      if L.MouseCapture then
      begin
        L.MouseMove(KeysToShiftState(TWMMouse(Message).Keys), TWMMouse(Message).XPos, TWMMouse(Message).YPos);
        Message.Result := 0;
        Exit;
      end;
    WM_LBUTTONUP:
      if L.MouseCapture then
      begin
        L.MouseCapture := False;
        L.MouseUp(mbLeft, KeysToShiftState(TWMMouse(Message).Keys), TWMMouse(Message).XPos, TWMMouse(Message).YPos);
        Message.Result := 0;
        Exit;
      end;
    WM_CAPTURECHANGED:
      if UICaptureLost(L, Message) then FBar.ListCancel;
    CN_KEYDOWN:
      begin
        { Esc while the button is down ends the press; the list keeps the mouse, so letting go
          still comes here (and drops nothing) }
        if UIPressEscape(L, TWMKey(Message)) then
        begin
          FBar.ListCancel;
          Message.Result := 1;
          Exit;
        end;
        { the list's own command (Ctrl+Enter), before the IDE's shortcut of the key }
        if FBar.ListCommandKey(TWMKey(Message).CharCode, KeyDataToShiftState(TWMKey(Message).KeyData)) then
        begin
          Message.Result := 1;
          Exit;
        end;
      end;
  end;
  FOldProc(Message);
end;

{ ---------------------------------------------------------------- TSdComponentBar }

constructor TSdComponentBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  { the UI font, as every form of the IDE: a form docked as a child keeps its own font }
  UIApplyFont(Self);
  { the header's box: painted as its text, its rows padded by 1 px - the box as high as the header }
  TCategoryBoxHook.Create(CategoryBox, True).FBar := Self;
  CategoryBox.ItemHeight := UITextHeight + 3;
  FHeaderText := AllComponents;
  { the panel paints in one go (no erase first) }
  Header.DoubleBuffered := True;
  { the IDE's icons: the tool bars and the menu of the letter bar }
  InitIcons;
  Bar.Images := IconList;
  CategoryBar.Images := IconList;
  LetterPopup.Images := IconList;
  UIToolBarOwnGround(CategoryBar);     // on the header's colour: the header is double-buffered
  UIOwnActionStates(Self);             // the categories' actions: their states are set by the view
  FCategories := TStringList.Create;
  FMatchAnywhere := True;
  FLetterBar := True;
  FLettersLeft := False;
  FLetterBmp := TBitmap.Create;
  TCompListHook.Create(List, True).FBar := Self;
  UINoListTracking(List);           // long names end in "...", as in Component Bar
  FUsed := TStringList.Create;
  FUsed.OnChange := UsedChanged;
  FFavourites := TStringList.Create;
  TStringList(FFavourites).Sorted := True;
  TStringList(FFavourites).Duplicates := dupIgnore;
  TStringList(FFavourites).OnChange := FavouritesChanged;
  FUsedIndex := TStringList.Create;
  FUsedIndex.Sorted := True;
  FUsedIndex.Duplicates := dupIgnore;
  FUsedStale := True;
  FListColor := clDefault;
  FSmallFont := TFont.Create;
  FSmallFont.Name := 'Small Fonts';
  FSmallFont.Size := 7;
  FRowBmp := TBitmap.Create;
  FClassic := True;               // the defaults: Component Bar's look, with the categories
  FHideCategory := False;
  UpdateRowHeight;
  { the form was laid out while it was read, before these defaults }
  LayoutChanged;
  if HandleAllocated then Reload;
end;

destructor TSdComponentBar.Destroy;
begin
  FCategories.Free;
  FLetterBmp.Free;
  FUsed.Free;
  FFavourites.Free;
  FUsedIndex.Free;
  FSmallFont.Free;
  FRowBmp.Free;
  inherited;
end;

function TSdComponentBar.GetUsed: TStrings;
begin
  Result := FUsed;
end;

{ a row, Component Bar's in both looks: the 28 x 28 tile (its place in the current look) and the
  name, with the category in Small Fonts under it; at least 4 px around the tile }
procedure TSdComponentBar.UpdateRowHeight;
var
  H: Integer;
begin
  H := 28 + 4;
  if not FHideCategory and (UITextHeight + 13 + 4 > H) then H := UITextHeight + 13 + 4;
  if FHideCategory and (UITextHeight + 4 > H) then H := UITextHeight + 4;
  if List.ItemHeight <> H then List.ItemHeight := H;      // the list box makes its window again
  { Component Bar's list takes the colour of its form (ParentColor): clBtnFace }
  if FListColor <> clDefault then List.Color := FListColor
  else if FClassic then List.Color := clBtnFace else List.Color := clWindow;
  List.Invalidate;
  { the tool bar and the header lie on the list's colour, as Component Bar's took its panel's }
  Bar.Color := List.Color;
  Header.Color := List.Color;
  CategoryBar.Color := List.Color;
  if FClassic then FHeaderColor := clBtnText else FHeaderColor := clWindowText;
  CategoryBox.Invalidate;
  StatusChanged;                  // the status line on the list's colour
  if HandleAllocated then Invalidate;      // the letter bar (the tool bar's frame paints itself)
end;

procedure TSdComponentBar.SetClassic(Value: Boolean);
begin
  if FClassic = Value then Exit;
  FClassic := Value;
  UpdateRowHeight;
end;

procedure TSdComponentBar.SetHideCategory(Value: Boolean);
begin
  if FHideCategory = Value then Exit;
  FHideCategory := Value;
  UpdateRowHeight;
end;

procedure TSdComponentBar.UsedChanged(Sender: TObject);
begin
  FUsedStale := True;
end;

{ FUsedIndex made again: the class of each entry "Class=count;last use", and after them the names
  alone of earlier versions' lists - the first entry of a class counts, as TStrings.IndexOfName
  then TStrings.IndexOf find it }
procedure TSdComponentBar.IndexUsed;
var
  I, P: Integer;
begin
  FUsedIndex.Clear;
  for I := 0 to FUsed.Count - 1 do
  begin
    P := AnsiPos('=', FUsed[I]);
    if P > 0 then FUsedIndex.AddObject(Copy(FUsed[I], 1, P - 1), TObject(I));
  end;
  for I := 0 to FUsed.Count - 1 do
    if AnsiPos('=', FUsed[I]) = 0 then FUsedIndex.AddObject(FUsed[I], TObject(I));
  FUsedStale := False;
end;

{ Component Bar's usage: how often a component was added from the view and when last }
function TSdComponentBar.UsageOf(const ClassName: string; out Count: Integer; out Last: TDateTime): Boolean;
var
  I, P: Integer;
  V: string;
begin
  Count := 0;
  Last := 0;
  if FUsedStale then IndexUsed;
  Result := FUsedIndex.Find(ClassName, I);
  if not Result then Exit;
  { the entry's value (a name alone has none) }
  V := Copy(FUsed[Integer(FUsedIndex.Objects[I])], Length(ClassName) + 2, MaxInt);
  P := Pos(';', V);
  if P = 0 then
  begin
    Count := 1;
    Exit;
  end;
  Count := StrToIntDef(Copy(V, 1, P - 1), 1);
  Last := UsageTime(Copy(V, P + 1, MaxInt));
end;

procedure TSdComponentBar.MarkUsed(Cls: TComponentClass);
var
  Count, I: Integer;
  Last: TDateTime;
begin
  if Cls = nil then Exit;
  UsageOf(Cls.ClassName, Count, Last);
  I := FUsed.IndexOf(Cls.ClassName);
  if I >= 0 then FUsed.Delete(I);
  FUsed.Values[Cls.ClassName] := UsageText(Count + 1, Now);
  UsageChanged;
end;

{ the usage changed: the list in a usage sort's order again, else its names painted bold as they are now }
procedure TSdComponentBar.UsageChanged;
begin
  if FSortMode in [csRecentlyUsed, csMostUsed] then Refill else List.Invalidate;
end;

{ no erase: what the children leave - the frame, the lines, the letter bar - is painted whole, also
  at every new size (the frame's right and bottom lines move: painting only what a resize uncovers
  left the old ones in the gap above the tool bar) }
procedure TSdComponentBar.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  Params.Style := Params.Style or WS_CLIPCHILDREN;
  Params.WindowClass.style := Params.WindowClass.style or CS_HREDRAW or CS_VREDRAW;
end;

procedure TSdComponentBar.WMEraseBkgnd(var Message: TWMEraseBkgnd);
begin
  Message.Result := 1;
end;

{ the border around the tool bar, the header and the list, the row above the tool bar, the lines between them,
  the letter bar }
procedure TSdComponentBar.Paint;
begin
  if FListFrame.Bottom <= FListFrame.Top then Exit;
  UIDrawBorder(Canvas.Handle, FListFrame);
  UIHLine(Canvas.Handle, FListFrame.Left + 1, FListFrame.Right - 1, FHeaderLine, clBtnShadow);
  if FLetterRect.Right > FLetterRect.Left then
  begin
    UIVLine(Canvas.Handle, FLetterLine, FHeaderLine + 1, FListFrame.Bottom - 1, clBtnShadow);
    PaintLetters;
  end;
end;

procedure TSdComponentBar.CreateWnd;
begin
  inherited CreateWnd;
  { the lists kept through a new window may hold items of a package gone meanwhile; not while the
    form is read (its text height makes the window before the constructor made the lists) }
  if (FCategories <> nil) and (not FLoaded or FReloadPending) then Reload;
end;

procedure TSdComponentBar.Resize;
var
  W, H, Top, L, R, LW: Integer;
  Old: TRect;
begin
  inherited;
  { Component Bar's frame: header and list have no border of their own - they lie in a flat 1 px border, as the
    Object Inspector's list, whose top is the line under the tool bar when the dock lays it out above, a line under
    the header (as high as its buttons and 2 px), the letter bar beside the list behind a line }
  W := ClientWidth;
  H := ClientHeight;
  FListFrame := Rect(0, 0, W, H);
  FHeaderLine := 1 + CategoryBar.Height + 2;
  Top := FHeaderLine + 1;
  L := 1;
  R := W - 1;
  Old := FLetterRect;
  FLetterRect := Rect(0, 0, 0, 0);
  if FLetterBar then
  begin
    Canvas.Font := Font;
    LW := Canvas.TextWidth('W') + 10;
    FLetterRowH := Canvas.TextHeight('W');
    FLetterArrowH := FLetterRowH * 3 div 4;
    Inc(FLetterRowH, 4);                      // a row: a line of text and 2 px above and below
    if FLettersLeft then
    begin
      FLetterRect := Rect(1, Top, 1 + LW, H - 1);
      FLetterLine := FLetterRect.Right;
      L := FLetterLine + 1;
    end
    else
    begin
      FLetterRect := Rect(W - 1 - LW, Top, W - 1, H - 1);
      FLetterLine := FLetterRect.Left - 1;
      R := FLetterLine;
    end;
  end;
  UIMoveControls([Header, List], [Rect(1, 1, W - 1, FHeaderLine), Rect(L, Top, R, H - 1)]);
  LayoutHeader;
  { the letters' bands follow the bar's height: all of it painted again, and where it was }
  if HandleAllocated and not EqualRect(Old, FLetterRect) then
  begin
    InvalidateRect(Handle, @Old, False);
    InvalidateLetters;
  end;
  { filled while it was small, the list may have scrolled: from the top when the chosen item
    fits there }
  if List.HandleAllocated and (List.ItemIndex >= 0) and
    ((List.ItemIndex + 1) * List.ItemHeight <= List.ClientHeight) then List.TopIndex := 0;
end;

{ ---------------------------------------------------------------- the tool bar and the letter bar }

procedure TSdComponentBar.SetToolBar(Value: Boolean);
begin
  if FToolBar = Value then Exit;
  FToolBar := Value;
  if Assigned(FOnToolBarChange) then FOnToolBarChange(Self);
end;

procedure TSdComponentBar.SetLetterBar(Value: Boolean);
begin
  if FLetterBar = Value then Exit;
  FLetterBar := Value;
  LayoutChanged;
end;

procedure TSdComponentBar.SetLettersLeft(Value: Boolean);
begin
  if FLettersLeft = Value then Exit;
  FLettersLeft := Value;
  LayoutChanged;
end;

{ a part of the frame came, went or moved: laid out and painted again; no letter is under the
  pointer until it moves }
procedure TSdComponentBar.LayoutChanged;
begin
  FHotLetter := -1;
  if not HandleAllocated then Exit;
  Resize;
  Invalidate;
end;

{ the bar's rows: how many are shown (Result), the first one's top (Top) and whether the arrows are -
  when the letters do not fit; FLetterTop kept within the letters }
function TSdComponentBar.LetterRows(out Top: Integer; out Arrows: Boolean): Integer;
var
  N, H: Integer;
begin
  N := Length(FLetters);
  H := FLetterRect.Bottom - FLetterRect.Top;
  Top := FLetterRect.Top;
  Arrows := (FLetterRowH > 0) and (N * FLetterRowH > H);
  if Arrows then
  begin
    Inc(Top, FLetterArrowH);
    Result := (H - 2 * FLetterArrowH) div FLetterRowH;
    if Result < 1 then Result := 1;
  end
  else
    Result := N;
  if FLetterTop > N - Result then FLetterTop := N - Result;
  if FLetterTop < 0 then FLetterTop := 0;
end;

{ what lies at a point of the view: a row of the letter bar (FLetters' index), its arrows (LetterUp,
  LetterDown), else -1 }
function TSdComponentBar.LetterAt(X, Y: Integer): Integer;
var
  Top, Rows: Integer;
  Arrows: Boolean;
begin
  Result := -1;
  if (FLetterRowH <= 0) or not PtInRect(FLetterRect, Point(X, Y)) then Exit;
  Rows := LetterRows(Top, Arrows);
  if Arrows and (Y < Top) then Result := LetterUp
  else if Arrows and (Y >= FLetterRect.Bottom - FLetterArrowH) then Result := LetterDown
  else if (Y >= Top) and ((Y - Top) div FLetterRowH < Rows) then
  begin
    Result := FLetterTop + (Y - Top) div FLetterRowH;
    if Result >= Length(FLetters) then Result := -1;
  end;
end;

{ an arrow scrolls: it is shown and there are letters beyond it }
function TSdComponentBar.LetterArrowOn(Hit: Integer): Boolean;
var
  Top, Rows: Integer;
  Arrows: Boolean;
begin
  Rows := LetterRows(Top, Arrows);
  if not Arrows then Result := False
  else if Hit = LetterUp then Result := FLetterTop > 0
  else Result := (Hit = LetterDown) and (FLetterTop + Rows < Length(FLetters));
end;

{ the row of the letter the filter is (FLetters' index), -1 when it is not one letter }
function TSdComponentBar.LetterFilter: Integer;
begin
  if Length(FFilter) = 1 then Result := Pos(UpCase(FFilter[1]), FLetters) - 1 else Result := -1;
end;

procedure TSdComponentBar.InvalidateLetters;
begin
  if HandleAllocated and (FLetterRect.Right > FLetterRect.Left) then InvalidateRect(Handle, @FLetterRect, False);
end;

{ The letters in their rows, drawn into a bitmap and put on the view in one piece: on the list's
  colour, 2 px smaller than the UI font, a separator between the rows, the letter the filter is on the selection's tint and bold, the row under
  the pointer on a tool button's hot box; when they do not fit, an arrow band at each end, its
  triangle grey while there is nothing beyond it. }
procedure TSdComponentBar.PaintLetters;
var
  C: TCanvas;
  W, H, I, K, Y, Top, Rows, Cur: Integer;
  Arrows: Boolean;
  Fore, Grey: TColor;
  S: string;

  procedure Arrow(Y, Hit: Integer; Up: Boolean);
  var
    On: Boolean;
    CX, CY, D: Integer;
  begin
    On := LetterArrowOn(Hit);
    if On and (FHotLetter = Hit) then UIDrawFlatButton(C.Handle, Rect(1, Y, W - 1, Y + FLetterArrowH), bsHot, List.Color);
    if On then C.Brush.Color := Fore else C.Brush.Color := Grey;
    C.Pen.Color := C.Brush.Color;
    C.Brush.Style := bsSolid;
    CX := W div 2;
    CY := Y + FLetterArrowH div 2;
    D := FLetterArrowH div 3;
    if D < 2 then D := 2;
    if Up then C.Polygon([Point(CX - D, CY + D div 2), Point(CX + D, CY + D div 2), Point(CX, CY - D div 2 - 1)])
    else C.Polygon([Point(CX - D, CY - D div 2), Point(CX + D, CY - D div 2), Point(CX, CY + D div 2 + 1)]);
  end;

begin
  W := FLetterRect.Right - FLetterRect.Left;
  H := FLetterRect.Bottom - FLetterRect.Top;
  if (W <= 0) or (H <= 0) then Exit;
  if FLetterBmp.Width <> W then FLetterBmp.Width := W;
  if FLetterBmp.Height <> H then FLetterBmp.Height := H;
  C := FLetterBmp.Canvas;
  if FClassic then
  begin
    Fore := clBtnText;
    Grey := clBtnShadow;
  end
  else
  begin
    Fore := clWindowText;
    Grey := clGrayText;
  end;
  UIFill(C.Handle, Rect(0, 0, W, H), List.Color);
  C.Font := Font;
  { 2 px smaller than the UI font (at 96 DPI; a negative height is the characters' height) }
  if Font.Height < 0 then C.Font.Height := Font.Height + MulDiv(2, Font.PixelsPerInch, 96)
  else C.Font.Height := Font.Height - MulDiv(2, Font.PixelsPerInch, 96);
  C.Font.Color := Fore;
  Rows := LetterRows(Top, Arrows);
  Dec(Top, FLetterRect.Top);
  Cur := LetterFilter;
  for I := 0 to Rows - 1 do
  begin
    K := FLetterTop + I;
    if K >= Length(FLetters) then Break;
    Y := Top + I * FLetterRowH;
    if K = Cur then
      UIFill(C.Handle, Rect(0, Y, W, Y + FLetterRowH), UISelectionTint(List.Color))
    else if K = FHotLetter then
      UIDrawFlatButton(C.Handle, Rect(1, Y, W - 1, Y + FLetterRowH), bsHot, List.Color)
    { a separator under it, as the menus' - not across a box: the hot or the chosen row and the next }
    else if (I < Rows - 1) and (K + 1 < Length(FLetters)) and (K + 1 <> Cur) and (K + 1 <> FHotLetter) then
      UIHLine(C.Handle, 3, W - 3, Y + FLetterRowH - 1, UISeparatorColor(List.Color));
    S := FLetters[K + 1];
    if K = Cur then C.Font.Style := [fsBold] else C.Font.Style := [];
    C.Brush.Style := bsClear;
    C.TextOut((W - C.TextWidth(S)) div 2, Y + (FLetterRowH - C.TextHeight(S)) div 2, S);
  end;
  if Arrows then
  begin
    Arrow(0, LetterUp, True);
    Arrow(H - FLetterArrowH, LetterDown, False);
  end;
  BitBlt(Canvas.Handle, FLetterRect.Left, FLetterRect.Top, W, H, C.Handle, 0, 0, SRCCOPY);
end;

{ a click on a letter: the components whose names begin with it, over every category; on the
  letter the filter is, the filter cleared. Typing goes on from it. }
procedure TSdComponentBar.LetterClick(Index: Integer);
begin
  if LetterFilter = Index then ShowList('', '', False) else ShowList('', FLetters[Index + 1], True);
  FLastTyped := GetTickCount;
  if List.CanFocus then List.SetFocus;
end;

{ the bar scrolled by Delta rows, within its letters; False when it could not }
function TSdComponentBar.ScrollLetters(Delta: Integer): Boolean;
var
  Old, Top: Integer;
  Arrows: Boolean;
begin
  Old := FLetterTop;
  Inc(FLetterTop, Delta);
  LetterRows(Top, Arrows);
  Result := FLetterTop <> Old;
  if Result then InvalidateLetters;
end;

procedure TSdComponentBar.StopLetterScroll;
begin
  LetterTimer.Enabled := False;
  FScrollDir := 0;
end;

{ a press on a letter filters; on an arrow it scrolls a row, and again while it is held (LetterTimer) }
procedure TSdComponentBar.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  FMousePos := Point(X, Y);
  I := LetterAt(X, Y);
  if I >= 0 then
    LetterClick(I)
  else if LetterArrowOn(I) then
  begin
    if I = LetterUp then FScrollDir := -1 else FScrollDir := 1;
    ScrollLetters(FScrollDir);
    MouseCapture := True;
    LetterTimer.Interval := 400;
    LetterTimer.Enabled := True;
  end;
end;

procedure TSdComponentBar.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if FScrollDir = 0 then Exit;
  StopLetterScroll;
  MouseCapture := False;
end;

{ a held arrow scrolls on, faster after the first wait, while the pointer is on it }
procedure TSdComponentBar.LetterTimerTimer(Sender: TObject);
var
  Hit: Integer;
begin
  LetterTimer.Interval := 50;
  if FScrollDir < 0 then Hit := LetterUp else Hit := LetterDown;
  if (FScrollDir = 0) or not LetterArrowOn(Hit) then StopLetterScroll
  else if LetterAt(FMousePos.X, FMousePos.Y) = Hit then ScrollLetters(FScrollDir);
end;

procedure TSdComponentBar.WMCaptureChanged(var Message: TMessage);
begin
  inherited;
  StopLetterScroll;
end;

{ the wheel over the letter bar scrolls it }
procedure TSdComponentBar.WMMouseWheel(var Message: TWMMouseWheel);
var
  P: TPoint;
begin
  P := ScreenToClient(Point(Message.XPos, Message.YPos));
  if not PtInRect(FLetterRect, P) then
  begin
    inherited;
    Exit;
  end;
  ScrollLetters(-UIWheelSteps(FLetterWheel, Message.WheelDelta, 1));
  Message.Result := 1;
end;

{ the row or arrow under the pointer gets a tool button's hot box (an arrow only while it scrolls);
  the box goes when the pointer leaves the view or enters one of its children (WM_MOUSELEAVE: the
  VCL's CM_MOUSELEAVE comes only when the application is idle, and its children's come here too) }
procedure TSdComponentBar.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  FMousePos := Point(X, Y);
  I := LetterAt(X, Y);
  if (I < -1) and not LetterArrowOn(I) then I := -1;
  if I = FHotLetter then Exit;
  if FHotLetter = -1 then UITrackMouseLeave(Handle);
  FHotLetter := I;
  InvalidateLetters;
end;

procedure TSdComponentBar.WMMouseLeave(var Message: TMessage);
begin
  inherited;
  if FHotLetter = -1 then Exit;
  FHotLetter := -1;
  InvalidateLetters;
end;

{ a right click on the letter bar: its menu (Left / Right Alignment) }
procedure TSdComponentBar.WMContextMenu(var Message: TWMContextMenu);
var
  P: TPoint;
begin
  P := ScreenToClient(Point(Message.XPos, Message.YPos));
  if (Message.XPos <> -1) and PtInRect(FLetterRect, P) then
  begin
    LetterPopup.Popup(Message.XPos, Message.YPos);
    Message.Result := 1;
    Exit;
  end;
  inherited;
end;

{ the categories as the palette has them; the chosen one stays if it is still there, the item the user chose too }
procedure TSdComponentBar.Reload;
begin
  if not HandleAllocated or (DesignHost = nil) then
  begin
    FReloadPending := True;           // when the window comes (CreateWnd)
    Exit;
  end;
  FReloadPending := False;
  FLoaded := True;
  ReadCategories;
  { the first item the list chose itself is the first again: the palette grows while the packages load }
  if FAutoChoice then RefillFromTop else Refill;
end;

{ the categories - the favourites' first while one of them is offered -, the letter bar's letters and
  the menu of the categories; the category shown gone: All Components }
procedure TSdComponentBar.ReadCategories;
var
  I, K: Integer;
  Any: Boolean;
  Keep, S: string;
  Item: TPaletteItem;
  Used: set of Char;
  Ch: Char;
begin
  FCategories.Clear;
  { the category shown stays while it is, also with no favourite left }
  Any := False;
  Used := [];
  for I := 0 to DesignHost.PageCount - 1 do
  begin
    if DesignHost.Pages[I].AnyOffered then FCategories.Add(DesignHost.Pages[I].Name);
    { the letter bar's letters: those that begin a name the list can show }
    for K := 0 to DesignHost.Pages[I].Items.Count - 1 do
    begin
      Item := TPaletteItem(DesignHost.Pages[I].Items[K]);
      if not Item.Offered or (Item.ComponentClass = nil) then Continue;
      S := ItemName(Item);
      if S <> '' then Include(Used, UpCase(S[1]));
      if not Any then Any := IsFavourite(Item);
    end;
  end;
  FHasFavourites := Any or ShowingFavourites;
  { the favourites first }
  if FHasFavourites and (FCategories.IndexOf(FavouritesName) < 0) then FCategories.Insert(0, FavouritesName);
  FLetters := '';
  for Ch := 'A' to 'Z' do
    if Ch in Used then FLetters := FLetters + Ch;
  FHotLetter := -1;
  Keep := FCategory;
  I := FCategories.IndexOf(Keep);
  if I >= 0 then FCategory := FCategories[I] else FCategory := '';
  FillCategoryBox;
end;

{ the header's list of the categories: All Components (aCompAll), then an item for each category - an
  action each, as every entry of a list that comes from data; a choice runs the item's action }
procedure TSdComponentBar.FillCategoryBox;
var
  I: Integer;
  A: TAction;
begin
  while CategoryActions.ActionCount > 0 do CategoryActions.Actions[0].Free;
  CategoryBox.Items.BeginUpdate;
  try
    CategoryBox.Items.Clear;
    CategoryBox.Items.Add(AllComponents);
    for I := 0 to FCategories.Count - 1 do
    begin
      A := TAction.Create(Self);
      A.Caption := UINoAccel(FCategories[I]);
      A.Hint := 'Show the components of ' + FCategories[I];
      A.Tag := I;
      A.OnExecute := CategoryClick;
      A.ActionList := CategoryActions;
      CategoryBox.Items.Add(FCategories[I]);
    end;
  finally
    CategoryBox.Items.EndUpdate;
  end;
  UpdateHeader;
end;

procedure TSdComponentBar.CategoryClick(Sender: TObject);
var
  I: Integer;
begin
  I := TComponent(Sender).Tag;
  if (I >= 0) and (I < FCategories.Count) then ShowCategory(FCategories[I]);
end;

{ a category chosen in the header's list: its action (All Components: aCompAll) }
procedure TSdComponentBar.CategoryBoxSelect(Sender: TObject);
var
  I: Integer;
begin
  I := CategoryBox.ItemIndex;
  if I = 0 then RunCommand(aCompAll)
  else if (I > 0) and (I <= CategoryActions.ActionCount) then CategoryActions.Actions[I - 1].Execute;
end;

{ the list as wide as its longest name in bold (the category shown is), at least as the box }
procedure TSdComponentBar.CategoryBoxDropDown(Sender: TObject);
var
  I, W, Widest: Integer;
begin
  SetHeaderHot(False);
  CategoryBox.Canvas.Font := CategoryBox.Font;
  CategoryBox.Canvas.Font.Style := [fsBold];
  Widest := CategoryBox.Width;
  for I := 0 to CategoryBox.Items.Count - 1 do
  begin
    W := CategoryBox.Canvas.TextWidth(CategoryBox.Items[I]) + 2 * 6 + GetSystemMetrics(SM_CXVSCROLL);
    if W > Widest then Widest := W;
  end;
  CategoryBox.Perform(CB_SETDROPPEDWIDTH, Widest, 0);
end;

{ the keyboard back to the list: the box is only a way to choose }
procedure TSdComponentBar.CategoryBoxCloseUp(Sender: TObject);
begin
  if CategoryBox.Focused and List.CanFocus then List.SetFocus;
  CategoryBox.Invalidate;
end;

{ the list's rows: the name 6 px in, the category shown in bold; the closed box is the hook's (Windows
  draws its item here when the choice changes: it is painted as the header) }
procedure TSdComponentBar.CategoryBoxDrawItem(Control: TWinControl; Index: Integer; Rect: TRect;
  State: TOwnerDrawState);
var
  C: TCanvas;
  Shown: Boolean;
begin
  C := CategoryBox.Canvas;
  if odComboBoxEdit in State then
  begin
    PaintHeaderBox(C.Handle);
    Exit;
  end;
  if (Index < 0) or (Index >= CategoryBox.Items.Count) then Exit;
  if Index = 0 then Shown := FCategory = '' else Shown := SameText(CategoryBox.Items[Index], FCategory);
  C.Font := CategoryBox.Font;
  if Shown then C.Font.Style := [fsBold];
  if odSelected in State then
  begin
    C.Brush.Color := clHighlight;
    C.Font.Color := clHighlightText;
  end
  else
  begin
    C.Brush.Color := clWindow;
    C.Font.Color := clWindowText;
  end;
  C.FillRect(Rect);
  Inc(Rect.Left, 6);
  DrawText(C.Handle, PChar(CategoryBox.Items[Index]), -1, Rect,
    DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX or DT_END_ELLIPSIS);
end;

{ the closed box as the header's text: bold on the header's ground, underlined under the pointer or
  while its list is open, the open tree item's chevron after it; through a bitmap, in one piece }
procedure TSdComponentBar.PaintHeaderBox(DC: HDC);
var
  R, T: TRect;
  B: TUIBuffer;
  Target: HDC;
  F: TFont;
  G, W: Integer;
begin
  Windows.GetClientRect(CategoryBox.Handle, R);
  Target := DC;
  if UIBufferBegin(Target, R, B) then DC := B.MemDC else Exit;
  F := TFont.Create;
  try
    UIFill(DC, R, Header.Color);
    F.Assign(CategoryBox.Font);
    F.Color := FHeaderColor;
    if FHeaderHot or CategoryBox.DroppedDown then F.Style := [fsBold, fsUnderline] else F.Style := [fsBold];
    SelectObject(DC, F.Handle);
    SetBkMode(DC, TRANSPARENT);
    SetTextColor(DC, ColorToRGB(F.Color));
    G := UITreeGlyphSize(DC);
    T := R;
    Dec(T.Right, G + 4);
    DrawText(DC, PChar(FHeaderText), -1, T, DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX or DT_END_ELLIPSIS or
      DT_CALCRECT);
    W := T.Right - T.Left;
    T := R;
    if W > R.Right - R.Left - G - 4 then W := R.Right - R.Left - G - 4;
    T.Right := T.Left + W;
    DrawText(DC, PChar(FHeaderText), -1, T, DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX or DT_END_ELLIPSIS);
    T.Left := T.Right + 3;
    T.Right := T.Left + G;
    T.Top := (R.Top + R.Bottom - G) div 2;
    T.Bottom := T.Top + G;
    UIDrawTreeGlyph(DC, T, True, FHeaderHot);
    UIBufferCopy(B);
  finally
    SelectObject(B.MemDC, GetStockObject(SYSTEM_FONT));
    UIBufferFree(B);
    F.Free;
  end;
end;

{ the pointer over the header's box, or no longer: it repaints with or without its underline }
procedure TSdComponentBar.SetHeaderHot(Value: Boolean);
begin
  if FHeaderHot = Value then Exit;
  FHeaderHot := Value;
  CategoryBox.Invalidate;
end;

{ the header's parts: its clear button (All Components) only while a category or a filter is shown,
  the buttons at its right end, the caption up to them }
procedure TSdComponentBar.LayoutHeader;
var
  I, W: Integer;
begin
  tbShowAll.Visible := (FCategory <> '') or (FFilter <> '');
  W := 0;
  for I := 0 to CategoryBar.ButtonCount - 1 do
    if CategoryBar.Buttons[I].Visible then Inc(W, CategoryBar.Buttons[I].Width);
  CategoryBar.SetBounds(Header.ClientWidth - W, CategoryBar.Top, W, CategoryBar.Height);
  CategoryBox.SetBounds(CategoryBox.Left, (Header.ClientHeight - CategoryBox.Height) div 2,
    CategoryBar.Left - CategoryBox.Left - 4, CategoryBox.Height);
end;

{ the header: the category, else All Components, or the filter while one is typed }
procedure TSdComponentBar.UpdateHeader;
var
  I, N, Top: Integer;
  Arrows: Boolean;
begin
  if FCategory <> '' then FHeaderText := FCategory
  else if FFilter = '' then FHeaderText := AllComponents
  else FHeaderText := 'Filter: ' + FFilter;
  { the box's choice: the category shown, All Components, none while a filter is typed }
  if FCategory <> '' then I := CategoryBox.Items.IndexOf(FCategory)
  else if FFilter = '' then I := 0
  else I := -1;
  if CategoryBox.ItemIndex <> I then CategoryBox.ItemIndex := I;
  CategoryBox.Invalidate;
  LayoutHeader;
  { the letter the filter is, in view }
  I := LetterFilter;
  if I >= 0 then
  begin
    N := LetterRows(Top, Arrows);
    if I < FLetterTop then FLetterTop := I
    else if I >= FLetterTop + N then FLetterTop := I - N + 1;
  end;
  InvalidateLetters;
end;

type
  { an item of the list being made, with its usage read once (not at every comparison of the
    sort: each read searches the usage list and parses its date) }
  TSortEntry = record
    Item: TPaletteItem;
    Count: Integer;
    Last: TDateTime;
  end;

var
  SortEntries: array of TSortEntry;   // what CompareItems sorts: the lists' Objects are indexes
  SortBy: TSdCompSort;

{ Component Bar's orders: by name; the last used first; the most used first (then the last used);
  never used ones after the used, by name }
function CompareItems(List: TStringList; Index1, Index2: Integer): Integer;
var
  A, B: Integer;
begin
  Result := 0;
  if SortBy <> csName then
  begin
    A := Integer(List.Objects[Index1]);
    B := Integer(List.Objects[Index2]);
    if SortBy = csMostUsed then
    begin
      if SortEntries[A].Count > SortEntries[B].Count then Result := -1
      else if SortEntries[A].Count < SortEntries[B].Count then Result := 1;
    end;
    if Result = 0 then
      if SortEntries[A].Last > SortEntries[B].Last then Result := -1
      else if SortEntries[A].Last < SortEntries[B].Last then Result := 1;
  end;
  if Result = 0 then Result := AnsiCompareText(List[Index1], List[Index2]);
end;

{ another order starts from its first component, not the one chosen before }
procedure TSdComponentBar.SetSortMode(Value: TSdCompSort);
begin
  if FSortMode = Value then Exit;
  FSortMode := Value;
  RefillFromTop;
end;

procedure TSdComponentBar.SetMatchAnywhere(Value: Boolean);
begin
  if FMatchAnywhere = Value then Exit;
  FMatchAnywhere := Value;
  Refill;
end;

procedure TSdComponentBar.SetListColor(Value: TColor);
begin
  if FListColor = Value then Exit;
  FListColor := Value;
  UpdateRowHeight;
end;

{ the list for the category and the filter: names that begin with the filter first, then (Match
  Anywhere) those that contain it (a mask with * or ?); each part in the sort mode's order
  (Component Bar's) }
procedure TSdComponentBar.Refill;
var
  I, K, P, N: Integer;
  S, KeepCaption: string;
  All, Fav: Boolean;
  Page: TPalettePage;
  Item: TPaletteItem;
  First, Rest: TStringList;
  Keep: TComponentClass;
  Matcher: TSdNameFilter;

  { the sorted list's items back from the indexes, into the list box }
  procedure Put(L: TStringList);
  var
    J: Integer;
  begin
    for J := 0 to L.Count - 1 do List.Items.AddObject(L[J], SortEntries[Integer(L.Objects[J])].Item);
  end;

begin
  if DesignHost = nil then Exit;
  Keep := FChosenClass;
  KeepCaption := FChosenCaption;
  Matcher := TSdNameFilter.Create(FFilter);
  All := FCategory = '';
  Fav := ShowingFavourites;
  First := TStringList.Create;
  Rest := TStringList.Create;
  try
    N := 0;
    for I := 0 to DesignHost.PageCount - 1 do Inc(N, DesignHost.Pages[I].Items.Count);
    SetLength(SortEntries, N);
    N := 0;
    for I := 0 to DesignHost.PageCount - 1 do
    begin
      Page := DesignHost.Pages[I];
      if not All and not Fav and not SameText(Page.Name, FCategory) then Continue;
      for K := 0 to Page.Items.Count - 1 do
      begin
        Item := TPaletteItem(Page.Items[K]);
        if not Item.Offered or (Item.ComponentClass = nil) then Continue;
        if Fav and not IsFavourite(Item) then Continue;
        S := ItemName(Item);
        P := Matcher.Match(S);
        if (P = 0) or ((P > 1) and (not FMatchAnywhere or FLetterOnly)) then Continue;
        SortEntries[N].Item := Item;
        if FSortMode in [csRecentlyUsed, csMostUsed] then
          UsageOf(Item.ComponentClass.ClassName, SortEntries[N].Count, SortEntries[N].Last);
        if P = 1 then First.AddObject(S, TObject(N)) else Rest.AddObject(S, TObject(N));
        Inc(N);
      end;
    end;
    if FSortMode <> csPaletteOrder then
    begin
      SortBy := FSortMode;
      First.CustomSort(CompareItems);
      Rest.CustomSort(CompareItems);
    end;
    List.Items.BeginUpdate;
    try
      List.Items.Clear;
      Put(First);
      Put(Rest);
    finally
      List.Items.EndUpdate;
    end;
  finally
    SortEntries := nil;
    Rest.Free;
    First.Free;
    Matcher.Free;
  end;
  { the item chosen before stays chosen - a component template of a component's class is not
    that component -, else the first of its class, else the first; from the top (choosing an
    item scrolls it into view) }
  List.TopIndex := 0;
  List.ItemIndex := -1;
  if Keep <> nil then
  begin
    for I := 0 to List.Items.Count - 1 do
    begin
      Item := TPaletteItem(List.Items.Objects[I]);
      if (Item.ComponentClass = Keep) and (Item.Caption = KeepCaption) then
      begin
        List.ItemIndex := I;
        Break;
      end;
    end;
    if List.ItemIndex < 0 then
      for I := 0 to List.Items.Count - 1 do
        if TPaletteItem(List.Items.Objects[I]).ComponentClass = Keep then
        begin
          List.ItemIndex := I;
          Break;
        end;
  end;
  if List.ItemIndex < 0 then
  begin
    FAutoChoice := True;
    if List.Items.Count > 0 then List.ItemIndex := 0;
  end;
  NoteChoice;
  UpdateHeader;
  StatusChanged;
end;

procedure TSdComponentBar.StatusChanged;
begin
  if Assigned(FOnStatusChange) then FOnStatusChange(Self);
end;

{ the count and the order (Component Bar's "n item(s) sorted by ..."); the header shows the filter }
function TSdComponentBar.StatusText: string;
var
  N: string;
begin
  if List.Items.Count = 1 then N := '1 component'
  else N := Format('%d components', [List.Items.Count]);
  Result := N + ', ' + SortTexts[FSortMode];
end;

{ a filter is typed over every category (Component Bar's): the category goes back to All }
procedure TSdComponentBar.SetFilter(const Value: string);
begin
  if Value = '' then ShowList(FCategory, '', False) else ShowList('', Value, False);
end;

{ the list of a category ('' all) that a filter keeps (LetterOnly: a letter clicked - only the
  names that begin with it). All Components without a filter starts from its first component,
  not the one chosen before - also when it is shown already }
procedure TSdComponentBar.ShowList(const Category, Filter: string; LetterOnly: Boolean);
var
  All, Leaving: Boolean;
begin
  All := (Category = '') and (Filter = '');
  if not All and (Category = FCategory) and (Filter = FFilter) and (LetterOnly = FLetterOnly) then Exit;
  Leaving := ShowingFavourites and not SameText(Category, FavouritesName);
  FCategory := Category;
  FFilter := Filter;
  FLetterOnly := LetterOnly;
  { Favourites left with no favourite in it: the category goes }
  if Leaving then ReadCategories;
  if All then RefillFromTop else Refill;
end;

{ the list made again from its first component: nothing chosen before is kept }
procedure TSdComponentBar.RefillFromTop;
begin
  FChosenClass := nil;
  FChosenCaption := '';
  Refill;
end;

{ The item chosen, by its class and its caption (a component template's, '' for a component):
  noted whenever the choice changes, while the item is alive - when the palette changes, the
  list still holds items that are gone (the templates are made again: new items, perhaps at the
  addresses of the old ones), and Refill chooses the same one again from these }
procedure TSdComponentBar.NoteChoice;
var
  Item: TPaletteItem;
begin
  Item := SelectedItem;
  if Item = nil then
  begin
    FChosenClass := nil;
    FChosenCaption := '';
  end
  else
  begin
    FChosenClass := Item.ComponentClass;
    FChosenCaption := Item.Caption;
  end;
end;

{ the user chose the item: a new palette keeps it (Reload) }
procedure TSdComponentBar.NoteUserChoice;
begin
  FAutoChoice := False;
  NoteChoice;
end;

{ the keys of the list box changed the choice (LBN_SELCHANGE) }
procedure TSdComponentBar.ListClick(Sender: TObject);
begin
  NoteUserChoice;
end;

function TSdComponentBar.SelectedItem: TPaletteItem;
begin
  if (List.ItemIndex >= 0) and (List.ItemIndex < List.Items.Count) then
    Result := TPaletteItem(List.Items.Objects[List.ItemIndex])
  else
    Result := nil;
end;

function TSdComponentBar.SelectedClass: TComponentClass;
var
  Item: TPaletteItem;
begin
  Item := SelectedItem;
  if Item <> nil then Result := Item.ComponentClass else Result := nil;
end;

function TSdComponentBar.SelectedCategory: string;
var
  Item: TPaletteItem;
begin
  Item := SelectedItem;
  if Item <> nil then Result := Item.Page else Result := '';
end;

procedure TSdComponentBar.ShowCategory(const Name: string);
var
  I: Integer;
begin
  I := FCategories.IndexOf(Name);
  if I >= 0 then ShowList(FCategories[I], '', False) else ShowList('', '', False);
end;

procedure TSdComponentBar.StepCategory(Delta: Integer);
var
  N, I: Integer;
begin
  N := FCategories.Count;
  if N = 0 then Exit;
  I := FCategories.IndexOf(FCategory);
  if I < 0 then
  begin
    if Delta > 0 then I := 0 else I := N - 1;
  end
  else
    I := (I + Delta mod N + N) mod N;
  ShowCategory(FCategories[I]);
end;

procedure TSdComponentBar.ResetUsage;
begin
  FUsed.Clear;
  UsageChanged;
end;

function TSdComponentBar.IsFavourite(Item: TPaletteItem): Boolean;
begin
  Result := FFavourites.IndexOf(ItemTitle(Item)) >= 0;
end;

procedure TSdComponentBar.ToggleFavourite(Item: TPaletteItem = nil);
var
  I: Integer;
begin
  if Item = nil then Item := SelectedItem;
  if Item = nil then Exit;
  I := FFavourites.IndexOf(ItemTitle(Item));
  if I >= 0 then FFavourites.Delete(I) else FFavourites.Add(ItemTitle(Item));
end;

{ the category comes with the first favourite (one shown stays: ReadCategories); the list is not made
  again - made again, it shows its top first - but its stars repaint: in Favourites a favourite no
  longer keeps its row, greyed (a click pins it again), until the category is shown again }
procedure TSdComponentBar.FavouritesChanged(Sender: TObject);
begin
  if not FLoaded then Exit;
  ReadCategories;
  List.Invalidate;
end;

{ X in the list (a row's) is on its star, a pixel around it }
function TSdComponentBar.StarAt(X: Integer): Boolean;
begin
  Result := (X >= StarLeft(List.ClientWidth) - 1) and (X <= StarLeft(List.ClientWidth) + 16);
end;

function TSdComponentBar.ShowingFavourites: Boolean;
begin
  Result := FHasFavourites and SameText(FCategory, FavouritesName);
end;

procedure TSdComponentBar.ShowFavourites;
begin
  if ShowingFavourites then ShowCategory('') else ShowCategory(FavouritesName);
end;

procedure TSdComponentBar.UpdateCommands;
var
  Selected, Can: Boolean;
begin
  Selected := SelectedItem <> nil;
  Can := Selected;
  if Can and Assigned(FOnCanAdd) then FOnCanAdd(Self, Can);
  aCompAdd.Enabled := Can;
  aCompShowCategory.Enabled := Selected;
  aCompFavourite.Enabled := Selected;
  aCompShowFavourites.Enabled := FHasFavourites;
  aCompShowFavourites.Checked := ShowingFavourites;
  aCompPrevCategory.Enabled := FCategories.Count > 0;
  aCompNextCategory.Enabled := FCategories.Count > 0;
  aCompSortName.Checked := FSortMode = csName;
  aCompSortRecent.Checked := FSortMode = csRecentlyUsed;
  aCompSortMost.Checked := FSortMode = csMostUsed;
  aCompSortPalette.Checked := FSortMode = csPaletteOrder;
  aCompMatchAnywhere.Checked := FMatchAnywhere;
  aCompToolBar.Checked := FToolBar;
  aCompLetterBar.Checked := FLetterBar;
  aCompClassic.Checked := FClassic;
  aCompLettersLeft.Checked := FLettersLeft;
  aCompLettersRight.Checked := not FLettersLeft;
  aCompResetUsage.Enabled := FUsed.Count > 0;
end;

procedure SetActionCaption(A: TAction; const Value: string);
begin
  if A.Caption <> Value then A.Caption := Value;
end;

procedure TSdComponentBar.MenuOpening;
var
  Item: TPaletteItem;
begin
  UpdateCommands;
  Item := SelectedItem;
  if (Item <> nil) and IsFavourite(Item) then SetActionCaption(aCompFavourite, 'Remove from &Favourites')
  else SetActionCaption(aCompFavourite, 'Add to &Favourites');
  if Item = nil then
  begin
    SetActionCaption(aCompAdd, '&Add to Form');
    SetActionCaption(aCompShowCategory, '&Jump to Category');
    Exit;
  end;
  SetActionCaption(aCompAdd, '&Add ' + UINoAccel(ItemTitle(Item)) + ' to Form');
  SetActionCaption(aCompShowCategory, '&Jump to Category: ' + UINoAccel(Item.Page));
end;

function TSdComponentBar.Switch(A: TObject): Boolean;
begin
  Result := True;
  if A = aCompMatchAnywhere then MatchAnywhere := not FMatchAnywhere
  else if A = aCompToolBar then ToolBar := not FToolBar
  else if A = aCompLetterBar then LetterBar := not FLetterBar
  else if A = aCompClassic then Classic := not FClassic
  else if (A = aCompLettersLeft) or (A = aCompLettersRight) then LettersLeft := A = aCompLettersLeft
  else if (A = aCompSortName) or (A = aCompSortRecent) or (A = aCompSortMost) or (A = aCompSortPalette) then
    SortMode := TSdCompSort(TAction(A).Tag)
  else
    Result := False;
end;

procedure TSdComponentBar.MenuActionsUpdate(Action: TBasicAction; var Handled: Boolean);
begin
  if UIActionPassDue(FCommandsPass) then UpdateCommands;
  Handled := True;
end;

procedure TSdComponentBar.RunCommand(A: TAction);
begin
  UpdateCommands;
  if A.Enabled then A.Execute;
end;

{ Ctrl+Enter: Jump to Category - True for the key, whether the command could run or not }
function TSdComponentBar.ListCommandKey(Key: Word; Shift: TShiftState): Boolean;
begin
  Result := (Key = VK_RETURN) and (Shift = [ssCtrl]);
  if Result then RunCommand(aCompShowCategory);
end;

procedure TSdComponentBar.Choose(After: Boolean);
begin
  FAddingAfter := After;
  try
    if Assigned(FOnChoose) then FOnChoose(Self) else AddSelected;
  finally
    FAddingAfter := False;
  end;
end;

procedure TSdComponentBar.AddSelected;
var
  Done: Boolean;
begin
  if (SelectedClass = nil) or not Assigned(FOnAdd) then Exit;
  Done := False;
  FOnAdd(Self, SelectedClass, Done);
  if Done then MarkUsed(SelectedClass);
end;

{ the list's keys: Enter adds, Esc shows all the components again (no filter, no category: a filter
  is over all of them), Shift+Up / Shift+Down step through the categories }
procedure TSdComponentBar.ListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_RETURN: Choose(ssShift in Shift);
    VK_ESCAPE: ShowList('', '', False);
    VK_UP, VK_DOWN:
      if ssShift in Shift then
      begin
        if Key = VK_UP then StepCategory(-1) else StepCategory(1);
      end
      else
        Exit;
  else
    Exit;
  end;
  Key := 0;
end;

{ what is typed in the list is the filter (Component Bar does so), Backspace takes its last
  character back; the header shows it }
procedure TSdComponentBar.ListKeyPress(Sender: TObject; var Key: Char);
const
  FilterChars = ['A'..'Z', 'a'..'z', '0'..'9', '_', '*', '?'];
var
  S: string;
begin
  S := FFilter;
  { Component Bar's Mask input reset delay: typed after a pause, it starts a new filter }
  if (Key in FilterChars) and (FResetDelay > 0) and (FLastTyped <> 0) and
    (GetTickCount - FLastTyped > Cardinal(FResetDelay) * 1000) then S := '';
  FLastTyped := GetTickCount;
  if Key in FilterChars then
    S := S + Key
  else if (Key = #8) and (S <> '') then
    S := Copy(S, 1, Length(S) - 1)
  else
  begin
    if Key in [#8, #13, #27] then Key := #0;      // done in OnKeyDown, or nothing to take back: no beep
    Exit;
  end;
  Key := #0;
  SetFilter(S);
end;

{ a double click on a row (TCompListHook): its Shift from the message }
procedure TSdComponentBar.ListDoubleClick(After: Boolean);
begin
  FPressed := False;
  NoteUserChoice;
  Choose(After);
end;

{ A row in the system's colours, drawn into a bitmap and put on the list in one piece: a change
  of the selection draws the rows straight on the screen (not through the list's double
  buffer), and filling the row before drawing the icon made the icon flicker. Both looks are
  Component Bar's rows, the category (unless hidden) in Small Fonts under the name: the classic
  one on clBtnFace with the icon on Delphi 7's raised tile, the current one in the window's
  colours with the icon where the tile's lies, without it. In both the name of a component added from the view before is bold,
  the star at the row's right end is lit for a favourite, else greyed, and a name or category too long
  for the row ends in "..." (before the star). }
procedure TSdComponentBar.ListDrawItem(Control: TWinControl; Index: Integer; Rect: TRect;
  State: TOwnerDrawState);
var
  C: TCanvas;
  Item: TPaletteItem;
  W, H, HC, HP, X, Y, TextRight: Integer;
  Back, Fore, Grey: TColor;
  Used: Boolean;
  UseCount: Integer;
  UseLast: TDateTime;

  { S in the canvas's font from X, Top on, cut where the row ends }
  procedure TextLine(const S: string; X, Top, Height: Integer; Color: TColor);
  var
    R: TRect;
  begin
    SelectObject(C.Handle, C.Font.Handle);
    R := Classes.Rect(X, Top, TextRight, Top + Height);
    UIText(C.Handle, S, R, DT_LEFT or DT_SINGLELINE or DT_NOPREFIX or DT_END_ELLIPSIS, Color);
  end;

begin
  W := Rect.Right - Rect.Left;
  H := Rect.Bottom - Rect.Top;
  if (W <= 0) or (H <= 0) then Exit;
  if FRowBmp.Width < W then FRowBmp.Width := W;
  if FRowBmp.Height <> H then FRowBmp.Height := H;
  C := FRowBmp.Canvas;
  C.Font := List.Font;
  Item := TPaletteItem(List.Items.Objects[Index]);
  if FClassic then
  begin
    Back := clBtnFace;
    Fore := clBtnText;
    Grey := clBtnShadow;
  end
  else
  begin
    Back := clWindow;
    Fore := clWindowText;
    Grey := clGrayText;
  end;
  if FListColor <> clDefault then Back := FListColor;      // Component Bar's Panel color
  { the selection in the selection colours while the list has the focus, else in the grey of an
    inactive caption (UITitleColors), which shows on the face colour too }
  if odSelected in State then
    if List.Focused then
    begin
      Back := clHighlight;
      Fore := clHighlightText;
      Grey := clHighlightText;
    end
    else
      UITitleColors(Back, Fore, False);
  UIFill(C.Handle, Classes.Rect(0, 0, W, H), Back);
  if FClassic then
    UIDrawComponentTile(C.Handle, Classes.Rect(2, (H - 28) div 2, 30, (H - 28) div 2 + 28), DesignHost.ItemBitmap(Item))
  else
    DrawPaletteIcon(C, 4, 0, H, DesignHost.ItemBitmap(Item));       // where the tile puts it
  X := 35;
  { the star at the row's right end - a favourite's, else greyed (a click on it makes one: StarAt) -, the
    texts up to it }
  if IsFavourite(Item) then IconList.Draw(C, StarLeft(W), (H - 16) div 2, IconIndex(iiFavourite))
  else ImageList_Draw(DisabledIcons, IconIndex(iiFavourite), C.Handle, StarLeft(W), (H - 16) div 2, ILD_TRANSPARENT);
  TextRight := StarLeft(W) - 2;
  Used := UsageOf(Item.ComponentClass.ClassName, UseCount, UseLast);
  if Used then C.Font.Style := [fsBold];
  HC := C.TextHeight('Wg');
  if FHideCategory then
    TextLine(List.Items[Index], X, (H - HC) div 2, HC, Fore)
  else
  begin
    { the category under the name in Small Fonts, 1 px lower, both from X, the two centred
      together as 2 px apart }
    C.Font := FSmallFont;
    HP := C.TextHeight('Wg');
    Y := (H - (HC + 2 + HP)) div 2;
    TextLine(Item.Page, X, Y + HC + 1, HP, Grey);
    C.Font := List.Font;
    if Used then C.Font.Style := [fsBold];
    TextLine(List.Items[Index], X, Y, HC, Fore);
  end;
  BitBlt(List.Canvas.Handle, Rect.Left, Rect.Top, W, H, C.Handle, 0, 0, SRCCOPY);
end;

{ a press may become a drag onto the form being designed }
procedure TSdComponentBar.ListMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  I: Integer;
begin
  { the press chose the item under it (TCompListHook; a right press for the menu, about that item) - below the
    rows, none }
  I := List.ItemAtPos(Point(X, Y), True);
  if I >= 0 then
  begin
    if Button = mbRight then List.ItemIndex := I;
    NoteUserChoice;
  end;
  if Button <> mbLeft then Exit;
  FPressed := I >= 0;
  FDragging := False;
  FDragFrom := Point(X, Y);
  if FPressed then
  begin
    FDragItem := TPaletteItem(List.Items.Objects[I]);
    FDragClass := FDragItem.ComponentClass;
  end;
end;

procedure TSdComponentBar.ListMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  Accept: Boolean;
begin
  if not FPressed or not (ssLeft in Shift) then Exit;
  if not FDragging and UIDragStarted(FDragFrom, Point(X, Y)) then FDragging := True;
  if not FDragging then Exit;
  Accept := False;
  if Assigned(FOnCanDrop) then FOnCanDrop(Self, List.ClientToScreen(Point(X, Y)), Accept);
  if Accept then Screen.Cursor := crDrag else Screen.Cursor := crNo;
end;

{ The drag ends before the component is dropped: whatever the drop does - creating a component
  of a package can fail with an exception - the cursor is the normal one again. }
procedure TSdComponentBar.ListMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  Done, Drop: Boolean;
begin
  if Button <> mbLeft then Exit;
  Drop := FDragging;
  StopDrag;
  if Drop and Assigned(FOnDrop) then
  begin
    Done := False;
    FOnDrop(Self, FDragClass, List.ClientToScreen(Point(X, Y)), Done);
    if Done then MarkUsed(FDragClass);
  end;
end;

{ Esc, or another window took the mouse: the press (a drag) ends, nothing is dropped }
procedure TSdComponentBar.ListCancel;
begin
  StopDrag;
end;

procedure TSdComponentBar.StopDrag;
begin
  if FDragging then Screen.Cursor := crDefault;
  FPressed := False;
  FDragging := False;
end;

{ test mode: category|filter|count|selected }
function TSdComponentBar.DebugText: string;
var
  S: string;
begin
  if SelectedClass <> nil then S := SelectedClass.ClassName else S := '';
  if FCategory <> '' then Result := FCategory else Result := AllComponents;
  Result := Format('%s|%s|%d|%s', [Result, FFilter, List.Items.Count, S]);
end;

end.
