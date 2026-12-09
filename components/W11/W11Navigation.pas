{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Navigation;

{ Controls made of a list of items: TW11NavigationView, TW11TabView,
  TW11CommandBar, TW11BreadcrumbBar, TW11SelectorBar, TW11Segmented,
  TW11RadioButtons, TW11PipsPager.

  Class tree:

    TW11Item / TW11Items     an item: Caption, Description, Icon, Badge, Hint,
                             Enabled, Visible, Separator, Group, Page, Tag,
                             OnClick. Group is
                             igSecondary for a navigation view's footer items
                             and for a command bar's overflow commands. Page is
                             any control (a TW11Card, a panel, a frame) that
                             shows while the item is selected: the control
                             hides the other items' pages.
    TW11CustomItemsControl   the items, the selected one (ItemIndex,
    |                        OnChange), clicks (OnItemClick, the item's
    |                        OnClick), the keyboard (arrows, Home, End, Enter,
    |                        Space), hints per item, and clicks on items in the
    |                        designer (they select the item and show its page).
    |                        A descendant lays the items out (LayoutItems, with
    |                        SetItemRect) and paints one (PaintItem); it can add
    |                        parts of its own (ControlPartAt, ControlPartClick,
    |                        PaintControlParts) and parts inside an item
    |                        (ItemSubPartAt, ItemSubClick).
    +- TW11NavigationView    the pane at the left: a menu button that opens and
    |                        compacts it, the items with an accent pill on the
    |                        selected one, the footer items at the bottom.
    +- TW11TabView           tabs: the selected one joins the content under it;
    |                        close buttons, an add button.
    +- TW11CommandBar        commands with icons and labels; those that do not
    |                        fit, and the secondary ones, in the "More" menu.
    +- TW11BreadcrumbBar     the items as a path; the first ones in a "..." menu
    |                        when they do not fit.
    +- TW11CustomSelector    a row with an accent pill that slides to the
       |                     selected item; PaintItemGround, IndicatorRect.
       +- TW11SelectorBar    text in a row, the pill under the selected one.
       +- TW11Segmented      the items joined in a track, the selected raised.
    +- TW11RadioButtons      a Header and the items as radio buttons in columns.
    TW11PipsPager            dots for pages with previous / next buttons. }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, W11Paint, W11Theme, W11Visuals,
  W11Controls, W11Scroll, W11Lists;

type
  TW11CustomItemsControl = class;

  TW11ItemGroup = (igPrimary, igSecondary);

  TW11Item = class(TCollectionItem)
  private
    FCaption: string;
    FDescription: string;
    FBadge: Integer;
    FIcon: TW11Icon;
    FHint: string;
    FEnabled: Boolean;
    FVisible: Boolean;
    FSeparator: Boolean;
    FGroup: TW11ItemGroup;
    FPage: TControl;
    FTag: Integer;
    FOnClick: TNotifyEvent;
    procedure SetCaption(const Value: string);
    procedure SetDescription(const Value: string);
    procedure SetBadge(Value: Integer);
    procedure SetIcon(Value: TW11Icon);
    procedure SetEnabled(Value: Boolean);
    procedure SetVisible(Value: Boolean);
    procedure SetSeparator(Value: Boolean);
    procedure SetGroup(Value: TW11ItemGroup);
    procedure SetPage(Value: TControl);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(Collection: TCollection); override;
    procedure Assign(Source: TPersistent); override;
    { The control the item belongs to. }
    function Control: TW11CustomItemsControl;
  published
    { A badge on the item: W11BadgeNone (-1), W11BadgeDot (0) or a count. }
    property Badge: Integer read FBadge write SetBadge default W11BadgeNone;
    property Caption: string read FCaption write SetCaption;
    { A second line under the caption, where a control shows one (the list view). }
    property Description: string read FDescription write SetDescription;
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    property Group: TW11ItemGroup read FGroup write SetGroup default igPrimary;
    property Hint: string read FHint write FHint;
    property Icon: TW11Icon read FIcon write SetIcon default icoNone;
    property Page: TControl read FPage write SetPage;
    property Separator: Boolean read FSeparator write SetSeparator default False;
    property Tag: Integer read FTag write FTag default 0;
    property Visible: Boolean read FVisible write SetVisible default True;
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

  TW11Items = class(TOwnedCollection)
  private
    function GetItem(Index: Integer): TW11Item;
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    function Add: TW11Item;
    property Items[Index: Integer]: TW11Item read GetItem; default;
  end;

  TW11ItemEvent = procedure(Sender: TObject; Item: TW11Item) of object;

  TW11CustomItemsControl = class(TW11Control)
  private
    FItems: TW11Items;
    FItemIndex: Integer;
    FFocusIndex: Integer;
    FRects: array of TRect;
    FLayoutValid: Boolean;
    FOnChange: TNotifyEvent;
    FOnItemClick: TW11ItemEvent;
    procedure SetItems(Value: TW11Items);
    procedure SetItemIndex(Value: Integer);
    procedure CMHintShow(var Msg: TCMHintShow); message CM_HINTSHOW;
    procedure CMDesignHitTest(var Msg: TCMDesignHitTest); message CM_DESIGNHITTEST;
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure WMLButtonDown(var Msg: TWMLButtonDown); message WM_LBUTTONDOWN;
  protected
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Resize; override;
    procedure ScaleMetrics(M, D: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure PaintContent(P: TW11Painter); override;
    procedure PaintFocus(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;

    { ---- for descendants ---- }

    { Lays the items out: SetItemRect for each one shown (the others keep an
      empty rectangle). Called before painting and hit testing after a change. }
    procedure LayoutItems; virtual; abstract;
    procedure SetItemRect(Index: Integer; const R: TRect);
    { The item's rectangle (empty when not shown). }
    function ItemRect(Index: Integer): TRect;
    { Lays the items out when the layout is out of date. }
    procedure EnsureLayout;
    { The layout is out of date: lays out and repaints next time. }
    procedure InvalidateLayout;
    { The items changed. }
    procedure ItemsChanged; virtual;
    { Draws item Index in R. }
    procedure PaintItem(P: TW11Painter; Index: Integer; const R: TRect); virtual; abstract;
    { Draws the control's own parts (menu button, add button ...). }
    procedure PaintControlParts(P: TW11Painter); virtual;
    { A part of the control's own at (X, Y): MakePart(-1, 1..15), else W11NoPart. }
    function ControlPartAt(X, Y: Integer): Integer; virtual;
    procedure ControlPartClick(Sub: Integer); virtual;
    { A part inside item Index at (X, Y): 1..15, else 0 (the item itself). }
    function ItemSubPartAt(Index, X, Y: Integer): Integer; virtual;
    procedure ItemSubClick(Index, Sub: Integer); virtual;
    { Item Index was clicked: selected when Selectable, then its OnClick and
      OnItemClick. }
    procedure ItemClick(Index: Integer); virtual;
    { True when clicking item Index selects it (True by default). }
    function Selectable(Index: Integer): Boolean; virtual;
    { The state of item Index. }
    function ItemState(Index: Integer): TW11State;
    { True when item Index is visible, not a separator, and laid out. }
    function ItemShown(Index: Integer): Boolean;
    { The item's hint: its Hint, else its Caption. }
    function ItemHint(Index: Integer): string; virtual;
    { Shows the selected item's page and hides the others'. }
    procedure ShowPages; virtual;
    { The selection changed: OnChange. }
    procedure Change; virtual;
    { The item the keyboard is on. }
    property FocusIndex: Integer read FFocusIndex;
    property ItemIndex: Integer read FItemIndex write SetItemIndex default -1;
    property Items: TW11Items read FItems write SetItems;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnItemClick: TW11ItemEvent read FOnItemClick write FOnItemClick;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { The selected item, nil when none. }
    function SelectedItem: TW11Item;
  end;

  TW11NavigationView = class(TW11CustomItemsControl)
  private
    FExpanded: Boolean;
    FOpenPaneWidth: Integer;
    FCompactPaneWidth: Integer;
    FShowMenuButton: Boolean;
    FPaneAnim: TW11Animation;
    FPillAnim: TW11Animation;
    FScroller: TW11Scroller;
    FBand: TRect;
    FOnPaneChanged: TNotifyEvent;
    procedure SetExpanded(Value: Boolean);
    procedure SetShowMenuButton(Value: Boolean);
    procedure PaneStep(Sender: TObject);
    procedure ScrollStep(Sender: TObject);
  protected
    procedure Loaded; override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PaintFocus(P: TW11Painter); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    { The band the primary items scroll in, between the menu button and the footer items. }
    function ItemBand: TRect;
    procedure ScaleMetrics(M, D: Integer); override;
    procedure LayoutItems; override;
    procedure PaintItem(P: TW11Painter; Index: Integer; const R: TRect); override;
    { Draws item Index in R (PaintItem clips the scrolling ones first). }
    procedure PaintNavItem(P: TW11Painter; Index: Integer; const R: TRect); virtual;
    procedure PaintControlParts(P: TW11Painter); override;
    function ControlPartAt(X, Y: Integer): Integer; override;
    procedure ControlPartClick(Sub: Integer); override;
    function ItemHint(Index: Integer): string; override;
    procedure Change; override;
    function MenuButtonRect: TRect;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property Align default alLeft;
    property Caption;
    { The pane is open (OpenPaneWidth wide, the captions shown), else compact
      (CompactPaneWidth, icons only). }
    property Expanded: Boolean read FExpanded write SetExpanded default True;
    property CompactPaneWidth: Integer read FCompactPaneWidth write FCompactPaneWidth default 48;
    property ItemIndex;
    property Items;
    property OpenPaneWidth: Integer read FOpenPaneWidth write FOpenPaneWidth default 280;
    property ShowMenuButton: Boolean read FShowMenuButton write SetShowMenuButton default True;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange;
    property OnItemClick;
    property OnPaneChanged: TNotifyEvent read FOnPaneChanged write FOnPaneChanged;
  end;

  TW11TabCloseEvent = procedure(Sender: TObject; Item: TW11Item; var Allow: Boolean) of object;

  TW11TabView = class(TW11CustomItemsControl)
  private
    FCanCloseTabs: Boolean;
    FShowAddButton: Boolean;
    FTabMinWidth, FTabMaxWidth: Integer;
    FAddRect: TRect;
    FOnAddTab: TNotifyEvent;
    FOnCloseTab: TW11TabCloseEvent;
    procedure SetCanCloseTabs(Value: Boolean);
    procedure SetShowAddButton(Value: Boolean);
    function CloseRect(Index: Integer): TRect;
  protected
    procedure ScaleMetrics(M, D: Integer); override;
    procedure LayoutItems; override;
    procedure PaintItem(P: TW11Painter; Index: Integer; const R: TRect); override;
    procedure PaintControlParts(P: TW11Painter); override;
    function ControlPartAt(X, Y: Integer): Integer; override;
    procedure ControlPartClick(Sub: Integer); override;
    function ItemSubPartAt(Index, X, Y: Integer): Integer; override;
    procedure ItemSubClick(Index, Sub: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    { Closes tab Index: OnCloseTab may refuse; the tab's page is not freed. }
    procedure CloseTab(Index: Integer);
  published
    property Align default alTop;
    property CanCloseTabs: Boolean read FCanCloseTabs write SetCanCloseTabs default True;
    property ItemIndex;
    property Items;
    property ShowAddButton: Boolean read FShowAddButton write SetShowAddButton default True;
    property SystemFont;
    property TabMaxWidth: Integer read FTabMaxWidth write FTabMaxWidth default 240;
    property TabMinWidth: Integer read FTabMinWidth write FTabMinWidth default 100;
    property TabOrder;
    property TabStop default True;
    property OnAddTab: TNotifyEvent read FOnAddTab write FOnAddTab;
    property OnChange;
    property OnCloseTab: TW11TabCloseEvent read FOnCloseTab write FOnCloseTab;
    property OnItemClick;
  end;

  TW11CommandBar = class(TW11CustomItemsControl)
  private
    FShowLabels: Boolean;
    FMoreRect: TRect;
    FOverflow: array of Boolean;
    FMenu: TW11PopupList;
    procedure SetShowLabels(Value: Boolean);
    procedure MenuSelect(Sender: TObject; Index: Integer);
    function ItemWidth(Index: Integer): Integer;
  protected
    procedure LayoutItems; override;
    procedure PaintItem(P: TW11Painter; Index: Integer; const R: TRect); override;
    procedure PaintControlParts(P: TW11Painter); override;
    function ControlPartAt(X, Y: Integer): Integer; override;
    procedure ControlPartClick(Sub: Integer); override;
    function Selectable(Index: Integer): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    { Opens the "More" menu of the commands not on the bar. }
    procedure ShowMore;
  published
    property Align default alTop;
    property Items;
    property ShowLabels: Boolean read FShowLabels write SetShowLabels default True;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnItemClick;
  end;

  { WinUI's BreadcrumbBar: the items as a path, a chevron between two, the last
    one the current place; when they do not fit, the first ones go into a "..."
    menu at the start. A click on an item (not the last) is OnItemClick;
    TrimAfter drops the items after one, as a navigation back usually does. }
  TW11BreadcrumbBar = class(TW11CustomItemsControl)
  private
    FTextStyle: TW11TextStyle;
    FFirstShown: Integer;
    FEllipsisRect: TRect;
    FMenu: TW11PopupList;
    procedure SetTextStyle(Value: TW11TextStyle);
    procedure MenuSelect(Sender: TObject; Index: Integer);
  protected
    procedure LayoutItems; override;
    procedure PaintItem(P: TW11Painter; Index: Integer; const R: TRect); override;
    procedure PaintControlParts(P: TW11Painter); override;
    function ControlPartAt(X, Y: Integer): Integer; override;
    procedure ControlPartClick(Sub: Integer); override;
    function Selectable(Index: Integer): Boolean; override;
    procedure ItemClick(Index: Integer); override;
    { An item's width: its text and the chevron after it. }
    function ItemWidth(Index: Integer): Integer; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    { Deletes the items after item Index. }
    procedure TrimAfter(Index: Integer);
  published
    property Align default alTop;
    property Items;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property TextStyle: TW11TextStyle read FTextStyle write SetTextStyle default txBody;
    property OnItemClick;
  end;

  { Items in a row, the selected one marked by an accent pill that slides to it:
    the base of the selector bar and the segmented control. A descendant draws
    an item's ground (PaintItemGround) and may lay the items out otherwise. }
  TW11CustomSelector = class(TW11CustomItemsControl)
  private
    FPill: TW11Animation;
    function PillRect(Index: Integer): TRect;
  protected
    procedure LayoutItems; override;
    procedure PaintItem(P: TW11Painter; Index: Integer; const R: TRect); override;
    procedure PaintContent(P: TW11Painter); override;
    procedure Change; override;
    procedure Loaded; override;
    { An item's width: icon and text with their padding. }
    function ItemWidth(Index: Integer): Integer; virtual;
    { The item's ground under its text in its state. }
    procedure PaintItemGround(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State;
      Selected: Boolean); virtual;
    { The pill's rectangle under item rectangle R. }
    function IndicatorRect(const R: TRect): TRect; virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property ItemIndex;
    property Items;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange;
    property OnItemClick;
  end;

  { WinUI's SelectorBar: text (and icons) in a row, the selected one underlined
    by the pill. Items' Page show and hide as the selection changes. }
  TW11SelectorBar = class(TW11CustomSelector)
  public
    constructor Create(AOwner: TComponent); override;
  published
    property Align default alTop;
  end;

  { The Windows Community Toolkit's Segmented control: the items joined in one
    track, the selected one raised on it with the pill under its text. }
  TW11Segmented = class(TW11CustomSelector)
  protected
    procedure LayoutItems; override;
    procedure PaintSurface(P: TW11Painter); override;
    procedure PaintItemGround(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State;
      Selected: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
  end;
  { WinUI's RadioButtons: a Header and the items as radio buttons, one checked
    (ItemIndex), laid out in MaxColumns columns filled top to bottom; the arrow
    keys move the check. }
  TW11RadioButtons = class(TW11CustomItemsControl)
  private
    FHeader: string;
    FMaxColumns: Integer;
    FAnim: TW11Animation;
    procedure SetHeader(const Value: string);
    procedure SetMaxColumns(Value: Integer);
  protected
    procedure LayoutItems; override;
    procedure PaintItem(P: TW11Painter; Index: Integer; const R: TRect); override;
    procedure PaintContent(P: TW11Painter); override;
    procedure PaintFocus(P: TW11Painter); override;
    procedure Change; override;
    { A row's height at 96 DPI. }
    function RowHeight: Integer; virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property Header: string read FHeader write SetHeader;
    property ItemIndex;
    property Items;
    property MaxColumns: Integer read FMaxColumns write SetMaxColumns default 1;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange;
  end;

  TW11PipsButtonVisibility = (pbVisible, pbVisibleOnHover, pbCollapsed);

  { WinUI's PipsPager: a dot per page (at most MaxVisiblePips at once, the row
    moving with the selection), the selected one larger, previous / next
    buttons; a click on a dot selects its page. }
  TW11PipsPager = class(TW11Control)
  private
    FNumberOfPages: Integer;
    FSelectedPageIndex: Integer;
    FMaxVisiblePips: Integer;
    FButtonVisibility: TW11PipsButtonVisibility;
    FOnChange: TNotifyEvent;
    procedure SetNumberOfPages(Value: Integer);
    procedure SetSelectedPageIndex(Value: Integer);
    procedure SetMaxVisiblePips(Value: Integer);
    procedure SetButtonVisibility(Value: TW11PipsButtonVisibility);
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure PaintContent(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    { The first page whose dot shows. }
    function FirstVisiblePip: Integer;
    function VisiblePips: Integer;
    function PipRect(Page: Integer): TRect;
    function ButtonRect(Next: Boolean): TRect;
    function ButtonsShown: Boolean;
    procedure Change; virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property ButtonVisibility: TW11PipsButtonVisibility read FButtonVisibility write SetButtonVisibility
      default pbVisibleOnHover;
    property MaxVisiblePips: Integer read FMaxVisiblePips write SetMaxVisiblePips default 5;
    property NumberOfPages: Integer read FNumberOfPages write SetNumberOfPages default 5;
    property SelectedPageIndex: Integer read FSelectedPageIndex write SetSelectedPageIndex default 0;
    property TabOrder;
    property TabStop default True;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;
implementation

uses W11Compat;

{ ---- TW11Item ---- }

constructor TW11Item.Create(Collection: TCollection);
begin
  inherited Create(Collection);
  FEnabled := True;
  FVisible := True;
  FBadge := W11BadgeNone;
end;

procedure TW11Item.Assign(Source: TPersistent);
var
  S: TW11Item;
begin
  if Source is TW11Item then
  begin
    S := TW11Item(Source);
    FCaption := S.Caption;
    FDescription := S.Description;
    FBadge := S.Badge;
    FIcon := S.Icon;
    FHint := S.Hint;
    FEnabled := S.Enabled;
    FVisible := S.Visible;
    FSeparator := S.Separator;
    FGroup := S.Group;
    FTag := S.Tag;
    FOnClick := S.OnClick;
    SetPage(S.Page);
    Changed(True);
  end
  else
    inherited Assign(Source);
end;

function TW11Item.Control: TW11CustomItemsControl;
begin
  if (Collection <> nil) and (TW11Items(Collection).Owner is TW11CustomItemsControl) then
    Result := TW11CustomItemsControl(TW11Items(Collection).Owner)
  else
    Result := nil;
end;

function TW11Item.GetDisplayName: string;
begin
  if FSeparator then
    Result := '-'
  else if FCaption <> '' then
    Result := FCaption
  else
    Result := inherited GetDisplayName;
end;

procedure TW11Item.SetCaption(const Value: string);
begin
  FCaption := Value;
  Changed(True);
end;

procedure TW11Item.SetDescription(const Value: string);
begin
  FDescription := Value;
  Changed(True);
end;

procedure TW11Item.SetBadge(Value: Integer);
begin
  if Value < W11BadgeNone then Value := W11BadgeNone;
  FBadge := Value;
  Changed(False);
end;

procedure TW11Item.SetIcon(Value: TW11Icon);
begin
  FIcon := Value;
  Changed(True);
end;

procedure TW11Item.SetEnabled(Value: Boolean);
begin
  FEnabled := Value;
  Changed(False);
end;

procedure TW11Item.SetVisible(Value: Boolean);
begin
  FVisible := Value;
  Changed(True);
end;

procedure TW11Item.SetSeparator(Value: Boolean);
begin
  FSeparator := Value;
  Changed(True);
end;

procedure TW11Item.SetGroup(Value: TW11ItemGroup);
begin
  FGroup := Value;
  Changed(True);
end;

procedure TW11Item.SetPage(Value: TControl);
var
  C: TW11CustomItemsControl;
begin
  if Value = FPage then Exit;
  FPage := Value;
  C := Control;
  if (C <> nil) and (Value <> nil) then
    Value.FreeNotification(C);
  if C <> nil then
    C.ShowPages;
end;

{ ---- TW11Items ---- }

function TW11Items.Add: TW11Item;
begin
  Result := TW11Item(inherited Add);
end;

function TW11Items.GetItem(Index: Integer): TW11Item;
begin
  Result := TW11Item(inherited Items[Index]);
end;

procedure TW11Items.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TW11CustomItemsControl then
    TW11CustomItemsControl(Owner).ItemsChanged;
end;

{ ---- TW11CustomItemsControl ---- }

constructor TW11CustomItemsControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FItems := TW11Items.Create(Self, TW11Item);
  FItemIndex := -1;
  FFocusIndex := -1;
  TabStop := True;
  ShowHint := True;
end;

destructor TW11CustomItemsControl.Destroy;
begin
  FItems.Free;
  FItems := nil;
  inherited Destroy;
end;

procedure TW11CustomItemsControl.Loaded;
begin
  inherited Loaded;
  ItemsChanged;
  ShowPages;
end;

procedure TW11CustomItemsControl.Notification(AComponent: TComponent; Operation: TOperation);
var
  I: Integer;
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (FItems <> nil) then
    for I := 0 to FItems.Count - 1 do
      if FItems[I].FPage = AComponent then
        FItems[I].FPage := nil;
end;

procedure TW11CustomItemsControl.SetItems(Value: TW11Items);
begin
  FItems.Assign(Value);
end;

function TW11CustomItemsControl.SelectedItem: TW11Item;
begin
  if (FItemIndex >= 0) and (FItemIndex < FItems.Count) then
    Result := FItems[FItemIndex]
  else
    Result := nil;
end;

procedure TW11CustomItemsControl.SetItemIndex(Value: Integer);
begin
  if not (csLoading in ComponentState) and ((Value < -1) or (Value >= FItems.Count)) then
    Value := -1;
  if Value = FItemIndex then Exit;
  FItemIndex := Value;
  FFocusIndex := Value;
  if csLoading in ComponentState then Exit;
  ShowPages;
  Invalidate;
  Change;
end;

procedure TW11CustomItemsControl.Change;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TW11CustomItemsControl.ShowPages;
var
  I: Integer;
begin
  if (FItems = nil) or (csLoading in ComponentState) or (csDestroying in ComponentState) then Exit;
  { the new page first, so that the parent never shows none }
  if (FItemIndex >= 0) and (FItems[FItemIndex].Page <> nil) then
  begin
    FItems[FItemIndex].Page.Visible := True;
    FItems[FItemIndex].Page.BringToFront;
  end;
  for I := 0 to FItems.Count - 1 do
    if (I <> FItemIndex) and (FItems[I].Page <> nil) and
      ((FItemIndex < 0) or (FItems[I].Page <> FItems[FItemIndex].Page)) then
      FItems[I].Page.Visible := False;
end;

procedure TW11CustomItemsControl.ItemsChanged;
begin
  if (FItems <> nil) and (FItemIndex >= FItems.Count) and not (csLoading in ComponentState) then
    FItemIndex := FItems.Count - 1;
  InvalidateLayout;
end;

procedure TW11CustomItemsControl.InvalidateLayout;
begin
  FLayoutValid := False;
  Invalidate;
end;

procedure TW11CustomItemsControl.Resize;
begin
  inherited Resize;
  InvalidateLayout;
end;

procedure TW11CustomItemsControl.ScaleMetrics(M, D: Integer);
begin
  inherited ScaleMetrics(M, D);
  InvalidateLayout;
end;

procedure TW11CustomItemsControl.SetItemRect(Index: Integer; const R: TRect);
begin
  if (Index >= 0) and (Index < Length(FRects)) then
    FRects[Index] := R;
end;

procedure TW11CustomItemsControl.EnsureLayout;
var
  I: Integer;
begin
  if FLayoutValid and (Length(FRects) = FItems.Count) then Exit;
  SetLength(FRects, FItems.Count);
  for I := 0 to High(FRects) do
    FRects[I] := Rect(0, 0, 0, 0);
  FLayoutValid := True;
  LayoutItems;
end;

function TW11CustomItemsControl.ItemRect(Index: Integer): TRect;
begin
  EnsureLayout;
  Result := FRects[Index];
end;

function TW11CustomItemsControl.ItemShown(Index: Integer): Boolean;
begin
  Result := FItems[Index].Visible and not IsRectEmpty(ItemRect(Index));
end;

function TW11CustomItemsControl.ItemState(Index: Integer): TW11State;
begin
  if not FItems[Index].Enabled then
    Result := wsDisabled
  else
    Result := PartState(MakePart(Index, 0));
end;

function TW11CustomItemsControl.ItemHint(Index: Integer): string;
begin
  Result := FItems[Index].Hint;
  if Result = '' then
    Result := FItems[Index].Caption;
end;

function TW11CustomItemsControl.ControlPartAt(X, Y: Integer): Integer;
begin
  Result := W11NoPart;
end;

procedure TW11CustomItemsControl.ControlPartClick(Sub: Integer);
begin
end;

function TW11CustomItemsControl.ItemSubPartAt(Index, X, Y: Integer): Integer;
begin
  Result := 0;
end;

procedure TW11CustomItemsControl.ItemSubClick(Index, Sub: Integer);
begin
end;

function TW11CustomItemsControl.Selectable(Index: Integer): Boolean;
begin
  Result := True;
end;

procedure TW11CustomItemsControl.ItemClick(Index: Integer);
var
  Item: TW11Item;
begin
  Item := FItems[Index];
  if not Item.Enabled or Item.Separator then Exit;
  FFocusIndex := Index;
  if Selectable(Index) then
    ItemIndex := Index;
  Invalidate;
  if Assigned(Item.OnClick) then
    Item.OnClick(Item);
  if Assigned(FOnItemClick) then
    FOnItemClick(Self, Item);
end;

function TW11CustomItemsControl.PartAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  EnsureLayout;
  Result := ControlPartAt(X, Y);
  if Result <> W11NoPart then Exit;
  for I := 0 to FItems.Count - 1 do
    if ItemShown(I) and not FItems[I].Separator and PtInRect(ItemRect(I), Point(X, Y)) then
    begin
      Result := MakePart(I, ItemSubPartAt(I, X, Y));
      Exit;
    end;
end;

procedure TW11CustomItemsControl.PartClick(Part: Integer);
var
  I: Integer;
begin
  I := PartIndex(Part);
  if I < 0 then
    ControlPartClick(PartSub(Part))
  else if PartSub(Part) = 0 then
    ItemClick(I)
  else
    ItemSubClick(I, PartSub(Part));
end;

procedure TW11CustomItemsControl.PaintContent(P: TW11Painter);
var
  I: Integer;
begin
  EnsureLayout;
  for I := 0 to FItems.Count - 1 do
    if ItemShown(I) then
      PaintItem(P, I, ItemRect(I));
  PaintControlParts(P);
end;

procedure TW11CustomItemsControl.PaintControlParts(P: TW11Painter);
begin
end;

procedure TW11CustomItemsControl.PaintFocus(P: TW11Painter);
var
  R: TRect;
begin
  if (FFocusIndex < 0) or (FFocusIndex >= FItems.Count) or not ItemShown(FFocusIndex) then Exit;
  { round the item, in the gap to its neighbours, clear of what it shows }
  R := ItemRect(FFocusIndex);
  InflateRect(R, Scale(2), Scale(2));
  W11DrawFocus(P, R, CornerRadius + ScaleF(2), Palette^, Dpi);
end;

procedure TW11CustomItemsControl.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  Msg.Result := Msg.Result or DLGC_WANTARROWS;
end;

procedure TW11CustomItemsControl.KeyDown(var Key: Word; Shift: TShiftState);

  function Step(From, Delta: Integer): Integer;
  begin
    Result := From;
    repeat
      Inc(Result, Delta);
      if (Result < 0) or (Result >= FItems.Count) then
      begin
        Result := From;
        Exit;
      end;
    until ItemShown(Result) and not FItems[Result].Separator and FItems[Result].Enabled;
  end;

var
  I: Integer;
begin
  inherited KeyDown(Key, Shift);
  case Key of
    VK_LEFT, VK_UP: I := Step(FFocusIndex, -1);
    VK_RIGHT, VK_DOWN: I := Step(FFocusIndex, 1);
    VK_HOME: I := Step(-1, 1);
    VK_END: I := Step(FItems.Count, -1);
    VK_RETURN, VK_SPACE:
      begin
        if (FFocusIndex >= 0) and (FFocusIndex < FItems.Count) then
          ItemClick(FFocusIndex);
        Key := 0;
        Exit;
      end;
  else
    Exit;
  end;
  Key := 0;
  if (I < 0) or (I >= FItems.Count) then Exit;
  FFocusIndex := I;
  if Selectable(I) then
    ItemIndex := I;
  Invalidate;
end;

procedure TW11CustomItemsControl.CMHintShow(var Msg: TCMHintShow);
var
  Part, I: Integer;
begin
  Part := PartAt(Msg.HintInfo.CursorPos.X, Msg.HintInfo.CursorPos.Y);
  I := PartIndex(Part);
  if (Part <> W11NoPart) and (I >= 0) then
  begin
    Msg.HintInfo.HintStr := ItemHint(I);
    Msg.HintInfo.CursorRect := ItemRect(I);
    if Msg.HintInfo.HintStr = '' then
      Msg.Result := 1;
  end
  else
    inherited;
end;

procedure TW11CustomItemsControl.CMDesignHitTest(var Msg: TCMDesignHitTest);
begin
  { a click on an item in the designer selects it and shows its page }
  Msg.Result := Ord(PartIndex(PartAt(Msg.XPos, Msg.YPos)) >= 0);
end;

procedure TW11CustomItemsControl.WMLButtonDown(var Msg: TWMLButtonDown);
var
  Part: Integer;
begin
  if csDesigning in ComponentState then
  begin
    Part := PartAt(Msg.XPos, Msg.YPos);
    if (PartIndex(Part) >= 0) and Selectable(PartIndex(Part)) then
      ItemIndex := PartIndex(Part);
  end;
  inherited;
end;

{ ---- TW11NavigationView ---- }

const
  NavItemHeight = 36;
  NavItemGap = 4;

constructor TW11NavigationView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FExpanded := True;
  FOpenPaneWidth := 280;
  FCompactPaneWidth := 48;
  FShowMenuButton := True;
  FPaneAnim := TW11Animation.Create(Self);
  FPaneAnim.Jump(1);
  FPaneAnim.OnStep := PaneStep;
  FPillAnim := TW11Animation.Create(Self);
  FScroller := TW11Scroller.Create(Self, ScrollStep);
  Align := alLeft;
  Width := 280;
end;

destructor TW11NavigationView.Destroy;
begin
  FScroller.Free;
  inherited Destroy;
end;

procedure TW11NavigationView.ScrollStep(Sender: TObject);
begin
  InvalidateLayout;
end;

function TW11NavigationView.ItemBand: TRect;
begin
  EnsureLayout;
  Result := FBand;
end;

function TW11NavigationView.PartAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  Result := inherited PartAt(X, Y);
  if Result = W11NoPart then Exit;
  I := PartIndex(Result);
  if (I < 0) or (I >= Items.Count) or (Items[I].Group <> igPrimary) or ((Y >= FBand.Top) and (Y < FBand.Bottom)) then Exit;
  { a primary item scrolled under the header or the footer: the footer's item there, else none }
  Result := W11NoPart;
  for I := 0 to Items.Count - 1 do
    if (Items[I].Group = igSecondary) and ItemShown(I) and not Items[I].Separator and
      PtInRect(ItemRect(I), Point(X, Y)) then
    begin
      Result := MakePart(I, ItemSubPartAt(I, X, Y));
      Exit;
    end;
end;

procedure TW11NavigationView.PaintFocus(P: TW11Painter);
var
  Clip: Boolean;
begin
  Clip := (FocusIndex >= 0) and (FocusIndex < Items.Count) and (Items[FocusIndex].Group = igPrimary);
  if Clip then
  begin
    P.Save;
    P.ClipRect(Rect(0, FBand.Top - Scale(4), ClientWidth, FBand.Bottom + Scale(4)));
  end;
  try
    inherited PaintFocus(P);
  finally
    if Clip then P.Restore;
  end;
end;

function TW11NavigationView.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  Result := FScroller.Wheel(WheelDelta) or inherited DoMouseWheel(Shift, WheelDelta, MousePos);
end;

procedure TW11NavigationView.Loaded;
begin
  inherited Loaded;
  FPaneAnim.Jump(Ord(FExpanded));
end;

procedure TW11NavigationView.ScaleMetrics(M, D: Integer);
begin
  FOpenPaneWidth := ScaleDpiValue(FOpenPaneWidth, M, D);
  FCompactPaneWidth := ScaleDpiValue(FCompactPaneWidth, M, D);
  inherited ScaleMetrics(M, D);
end;

procedure TW11NavigationView.SetExpanded(Value: Boolean);
begin
  if Value = FExpanded then Exit;
  FExpanded := Value;
  if csLoading in ComponentState then Exit;
  FPaneAnim.AnimateTo(Ord(Value), 200);
  if csDesigning in ComponentState then
    PaneStep(nil);
  if Assigned(FOnPaneChanged) then
    FOnPaneChanged(Self);
end;

procedure TW11NavigationView.PaneStep(Sender: TObject);
begin
  Width := FCompactPaneWidth + Round((FOpenPaneWidth - FCompactPaneWidth) * FPaneAnim.Value);
end;

procedure TW11NavigationView.SetShowMenuButton(Value: Boolean);
begin
  FShowMenuButton := Value;
  InvalidateLayout;
end;

function TW11NavigationView.MenuButtonRect: TRect;
begin
  if FShowMenuButton then
    Result := Rect(Scale(4), Scale(4), Scale(44), Scale(4 + NavItemHeight))
  else
    Result := Rect(0, 0, 0, 0);
end;

procedure TW11NavigationView.LayoutItems;
var
  I, Y, YB, H, Top, Content, Right: Integer;
begin
  Top := Scale(4);
  if FShowMenuButton then
    Top := MenuButtonRect.Bottom + Scale(NavItemGap);
  YB := ClientHeight - Scale(4);
  { the footer items from the bottom up }
  for I := Items.Count - 1 downto 0 do
    if Items[I].Visible and (Items[I].Group = igSecondary) then
    begin
      if Items[I].Separator then H := Scale(9) else H := Scale(NavItemHeight);
      SetItemRect(I, Rect(Scale(4), YB - H, ClientWidth - Scale(4), YB));
      Dec(YB, H + Scale(NavItemGap));
    end;
  if YB < Top then YB := Top;
  FBand := Rect(0, Top, ClientWidth, YB);
  { the primary items scroll in the band when they do not fit }
  Content := 0;
  for I := 0 to Items.Count - 1 do
    if Items[I].Visible and (Items[I].Group = igPrimary) then
    begin
      if Items[I].Separator then H := Scale(9) else H := Scale(NavItemHeight);
      Inc(Content, H + Scale(NavItemGap));
    end;
  FScroller.Update(Content, YB - Top, Top);
  Right := ClientWidth - Scale(4);
  if FScroller.Bar.Visible then Dec(Right, FScroller.BarWidth - Scale(2));
  Y := Top - FScroller.Offset;
  for I := 0 to Items.Count - 1 do
    if Items[I].Visible and (Items[I].Group = igPrimary) then
    begin
      if Items[I].Separator then H := Scale(9) else H := Scale(NavItemHeight);
      SetItemRect(I, Rect(Scale(4), Y, Right, Y + H));
      Inc(Y, H + Scale(NavItemGap));
    end;
end;

procedure TW11NavigationView.Change;
var
  R: TRect;
begin
  if ItemIndex >= 0 then
  begin
    R := ItemRect(ItemIndex);
    if Items[ItemIndex].Group = igPrimary then
    begin
      { the item scrolled into the band first, then the pill moves to it }
      FScroller.EnsureVisible(R.Top - FBand.Top + FScroller.Offset, R.Bottom - FBand.Top + FScroller.Offset, False);
      R := ItemRect(ItemIndex);
    end;
    FPillAnim.AnimateTo((R.Top + R.Bottom) / 2, 200);
  end;
  inherited Change;
end;

function TW11NavigationView.ItemHint(Index: Integer): string;
begin
  { the captions show in the open pane: hints only for icons alone }
  if FExpanded and (Items[Index].Hint = '') then
    Result := ''
  else
    Result := inherited ItemHint(Index);
end;

procedure TW11NavigationView.PaintItem(P: TW11Painter; Index: Integer; const R: TRect);
begin
  { a primary item is cut at the band it scrolls in }
  if Items[Index].Group = igPrimary then
  begin
    if (R.Bottom <= FBand.Top) or (R.Top >= FBand.Bottom) then Exit;
    P.Save;
    P.ClipRect(FBand);
    try
      PaintNavItem(P, Index, R);
    finally
      P.Restore;
    end;
  end
  else
    PaintNavItem(P, Index, R);
end;

procedure TW11NavigationView.PaintNavItem(P: TW11Painter; Index: Integer; const R: TRect);
var
  Pal: PW11Palette;
  S: TW11State;
  Fill, Color: TW11Color;
  X: Integer;
  CY: Single;
begin
  Pal := Palette;
  if Items[Index].Separator then
  begin
    P.Line(R.Left, (R.Top + R.Bottom) / 2, R.Right, (R.Top + R.Bottom) / 2, 1, Pal.Divider);
    Exit;
  end;
  S := ItemState(Index);
  Fill := W11ButtonColors(Pal^, bkSubtle, S).Fill;
  if (Index = ItemIndex) and (S = wsRest) then
    Fill := Pal.SubtleFillSecondary;
  P.FillRoundRect(R, CornerRadius, Fill);
  if Index = ItemIndex then
  begin
    { the pill slides from the item selected before }
    if FPillAnim.Running then CY := FPillAnim.Value else CY := (R.Top + R.Bottom) / 2;
    W11DrawPill(P, R.Left + ScaleF(1.5), CY, True, Pal.Accent, Dpi);
  end;
  Color := W11TextColor(Pal^, S);
  X := R.Left + Scale(12);
  P.Glyph(Items[Index].Icon, Rect(X, R.Top, X + Scale(16), R.Bottom), Scale(16), Color);
  Inc(X, Scale(28));
  if R.Right - X > Scale(24) then
  begin
    { open: the caption, the badge at the right end }
    P.Text(W11Wide(Items[Index].Caption), Rect(X, R.Top, R.Right - Scale(8) - W11BadgeSize(Items[Index].Badge,
      Dpi).cx, R.Bottom), TextFont(txBody), Color, whLeft, wvCenter, [wtEllipsis]);
    W11DrawBadge(P, R.Right - Scale(8) - W11BadgeSize(Items[Index].Badge, Dpi).cx div 2, (R.Top + R.Bottom) div 2,
      Items[Index].Badge, Pal.Accent, Pal.TextOnAccent, Dpi);
  end
  else
    { compact: the badge on the icon's corner }
    W11DrawBadge(P, R.Left + Scale(28), R.Top + Scale(10), Items[Index].Badge, Pal.Accent, Pal.TextOnAccent, Dpi);
end;

procedure TW11NavigationView.PaintControlParts(P: TW11Painter);
var
  R: TRect;
begin
  if not FShowMenuButton then Exit;
  R := MenuButtonRect;
  W11DrawGlyphButton(P, R, icoGlobalNav, Scale(16), PartState(MakePart(-1, 1)), Palette^, Dpi);
  if ClientWidth - R.Right > Scale(48) then
    P.Text(CaptionW, Rect(R.Right + Scale(8), R.Top, ClientWidth - Scale(8), R.Bottom),
      TextFont(txBodyStrong), Palette.TextPrimary, whLeft, wvCenter, [wtEllipsis]);
end;

function TW11NavigationView.ControlPartAt(X, Y: Integer): Integer;
begin
  if FShowMenuButton and PtInRect(MenuButtonRect, Point(X, Y)) then
    Result := MakePart(-1, 1)
  else
    Result := W11NoPart;
end;

procedure TW11NavigationView.ControlPartClick(Sub: Integer);
begin
  if Sub = 1 then
    Expanded := not Expanded;
end;

{ ---- TW11TabView ---- }

constructor TW11TabView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCanCloseTabs := True;
  FShowAddButton := True;
  FTabMinWidth := 100;
  FTabMaxWidth := 240;
  Align := alTop;
  Height := 40;
end;

procedure TW11TabView.ScaleMetrics(M, D: Integer);
begin
  FTabMinWidth := ScaleDpiValue(FTabMinWidth, M, D);
  FTabMaxWidth := ScaleDpiValue(FTabMaxWidth, M, D);
  inherited ScaleMetrics(M, D);
end;

procedure TW11TabView.SetCanCloseTabs(Value: Boolean);
begin
  FCanCloseTabs := Value;
  InvalidateLayout;
end;

procedure TW11TabView.SetShowAddButton(Value: Boolean);
begin
  FShowAddButton := Value;
  InvalidateLayout;
end;

procedure TW11TabView.LayoutItems;
var
  I, N, X, Top, Avail, Total, W: Integer;
  Widths: array of Integer;
begin
  SetLength(Widths, Items.Count);
  Top := Scale(8);
  Avail := ClientWidth - Scale(8);
  if FShowAddButton then
    Dec(Avail, Scale(40));
  Total := 0;
  N := 0;
  for I := 0 to Items.Count - 1 do
    if Items[I].Visible then
    begin
      W := W11TextExtent(W11Wide(Items[I].Caption), TextFont(txBody)).cx + Scale(24);
      if Items[I].Icon <> 0 then Inc(W, Scale(24));
      if FCanCloseTabs then Inc(W, Scale(32));
      if W < FTabMinWidth then W := FTabMinWidth;
      if W > FTabMaxWidth then W := FTabMaxWidth;
      Widths[I] := W;
      Inc(Total, W);
      Inc(N);
    end;
  X := Scale(8);
  for I := 0 to Items.Count - 1 do
    if Items[I].Visible then
    begin
      W := Widths[I];
      { too many: every tab narrower, down to the minimum }
      if (Total > Avail) and (N > 0) then
      begin
        W := Avail div N;
        if W < FTabMinWidth then W := FTabMinWidth;
      end;
      SetItemRect(I, Rect(X, Top, X + W, ClientHeight));
      Inc(X, W);
    end;
  if FShowAddButton then
    FAddRect := Rect(X + Scale(4), Top + Scale(2), X + Scale(36), ClientHeight - Scale(4))
  else
    FAddRect := Rect(0, 0, 0, 0);
end;

function TW11TabView.CloseRect(Index: Integer): TRect;
var
  R: TRect;
  CY: Integer;
begin
  R := ItemRect(Index);
  CY := (R.Top + R.Bottom) div 2;
  Result := Rect(R.Right - Scale(32), CY - Scale(12), R.Right - Scale(8), CY + Scale(12));
end;

function TW11TabView.ItemSubPartAt(Index, X, Y: Integer): Integer;
begin
  if FCanCloseTabs and PtInRect(CloseRect(Index), Point(X, Y)) then
    Result := 1
  else
    Result := 0;
end;

procedure TW11TabView.ItemSubClick(Index, Sub: Integer);
begin
  if Sub = 1 then
    CloseTab(Index);
end;

procedure TW11TabView.CloseTab(Index: Integer);
var
  Allow: Boolean;
  Sel: Integer;
begin
  Allow := True;
  if Assigned(FOnCloseTab) then
    FOnCloseTab(Self, Items[Index], Allow);
  if not Allow then Exit;
  Sel := ItemIndex;
  if Items[Index].Page <> nil then
    Items[Index].Page.Visible := False;
  Items.Delete(Index);
  if Sel > Index then
    Dec(Sel)
  else if Sel = Index then
    if Sel >= Items.Count then Sel := Items.Count - 1;
  { the selection is set again so that the page shows and OnChange fires }
  ItemIndex := -1;
  ItemIndex := Sel;
end;

function TW11TabView.ControlPartAt(X, Y: Integer): Integer;
begin
  if FShowAddButton and PtInRect(FAddRect, Point(X, Y)) then
    Result := MakePart(-1, 1)
  else
    Result := W11NoPart;
end;

procedure TW11TabView.ControlPartClick(Sub: Integer);
begin
  if (Sub = 1) and Assigned(FOnAddTab) then
    FOnAddTab(Self);
end;

procedure TW11TabView.PaintItem(P: TW11Painter; Index: Integer; const R: TRect);
var
  Pal: PW11Palette;
  S: TW11State;
  B: TRect;
  Color: TW11Color;
  X, Right, Next: Integer;
  Selected: Boolean;
begin
  Pal := Palette;
  S := ItemState(Index);
  Selected := Index = ItemIndex;
  if Selected then
  begin
    { the selected tab: the content's colour, rounded at the top, open below }
    P.FillRoundRect(R, ScaleF(8), ScaleF(8), 0, 0, Pal.SolidBackgroundTertiary);
    P.Save;
    try
      P.ClipRect(Rect(R.Left, R.Top, R.Right, R.Bottom - 1));
      P.StrokeRoundRect(R, ScaleF(8), ScaleF(8), 0, 0, 1, Pal.CardStroke);
    finally
      P.Restore;
    end;
  end
  else
  begin
    B := Rect(R.Left + Scale(2), R.Top + Scale(2), R.Right - Scale(2), R.Bottom - Scale(4));
    P.FillRoundRect(B, CornerRadius, W11ButtonColors(Pal^, bkSubtle, S).Fill);
    { a divider between two tabs that are not selected }
    Next := Index + 1;
    while (Next < Items.Count) and not Items[Next].Visible do Inc(Next);
    if (Next < Items.Count) and (Next <> ItemIndex) then
      P.Line(R.Right, (R.Top + R.Bottom) / 2 - ScaleF(8), R.Right, (R.Top + R.Bottom) / 2 + ScaleF(8), 1,
        Pal.Divider);
  end;
  if Selected or (S <> wsRest) then
    Color := W11TextColor(Pal^, S)
  else
    Color := Pal.TextSecondary;
  X := R.Left + Scale(12);
  if Items[Index].Icon <> 0 then
  begin
    P.Glyph(Items[Index].Icon, Rect(X, R.Top, X + Scale(16), R.Bottom), Scale(16), Color);
    Inc(X, Scale(24));
  end;
  Right := R.Right - Scale(8);
  if FCanCloseTabs then
  begin
    Right := CloseRect(Index).Left;
    W11DrawGlyphButton(P, CloseRect(Index), icoCancel, Scale(10), PartState(MakePart(Index, 1)),
      Pal^, Dpi);
  end;
  P.Text(W11Wide(Items[Index].Caption), Rect(X, R.Top, Right, R.Bottom), TextFont(txBody), Color,
    whLeft, wvCenter, [wtEllipsis]);
end;

procedure TW11TabView.PaintControlParts(P: TW11Painter);
begin
  if FShowAddButton then
    W11DrawGlyphButton(P, FAddRect, icoAdd, Scale(12), PartState(MakePart(-1, 1)), Palette^, Dpi);
end;

{ ---- TW11CommandBar ---- }

constructor TW11CommandBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FShowLabels := True;
  Align := alTop;
  Height := 48;
end;

procedure TW11CommandBar.SetShowLabels(Value: Boolean);
begin
  FShowLabels := Value;
  InvalidateLayout;
end;

function TW11CommandBar.Selectable(Index: Integer): Boolean;
begin
  Result := False;
end;

function TW11CommandBar.ItemWidth(Index: Integer): Integer;
begin
  if Items[Index].Separator then
    Result := Scale(17)
  else
  begin
    Result := Scale(40);
    if FShowLabels and (Items[Index].Caption <> '') then
      Inc(Result, W11TextExtent(W11Wide(Items[Index].Caption), TextFont(txBody)).cx + Scale(8));
  end;
end;

procedure TW11CommandBar.LayoutItems;
var
  I, X, Avail, Total, W: Integer;
  NeedMore: Boolean;
begin
  SetLength(FOverflow, Items.Count);
  Total := 0;
  NeedMore := False;
  for I := 0 to Items.Count - 1 do
  begin
    FOverflow[I] := False;
    if not Items[I].Visible then Continue;
    if Items[I].Group = igSecondary then
      NeedMore := True
    else
      Inc(Total, ItemWidth(I));
  end;
  Avail := ClientWidth - Scale(8);
  if NeedMore or (Total > Avail) then
  begin
    NeedMore := True;
    Dec(Avail, Scale(44));
  end;
  X := Scale(4);
  for I := 0 to Items.Count - 1 do
  begin
    if not Items[I].Visible then Continue;
    W := ItemWidth(I);
    if (Items[I].Group = igSecondary) or (X + W > Scale(4) + Avail) then
    begin
      FOverflow[I] := True;
      Avail := -MaxInt div 2;
      Continue;
    end;
    SetItemRect(I, Rect(X, Scale(4), X + W, ClientHeight - Scale(4)));
    Inc(X, W);
  end;
  if NeedMore then
    FMoreRect := Rect(ClientWidth - Scale(44), Scale(4), ClientWidth - Scale(4), ClientHeight - Scale(4))
  else
    FMoreRect := Rect(0, 0, 0, 0);
end;

procedure TW11CommandBar.PaintItem(P: TW11Painter; Index: Integer; const R: TRect);
var
  Pal: PW11Palette;
  C: TW11FrameColors;
  X: Integer;
begin
  Pal := Palette;
  if Items[Index].Separator then
  begin
    P.Line((R.Left + R.Right) / 2, R.Top + ScaleF(8), (R.Left + R.Right) / 2, R.Bottom - ScaleF(8), 1,
      Pal.Divider);
    Exit;
  end;
  C := W11ButtonColors(Pal^, bkSubtle, ItemState(Index));
  P.FillRoundRect(R, CornerRadius, C.Fill);
  X := R.Left + Scale(12);
  P.Glyph(Items[Index].Icon, Rect(X, R.Top, X + Scale(16), R.Bottom), Scale(16), C.Text);
  if FShowLabels and (Items[Index].Caption <> '') then
    P.Text(W11Wide(Items[Index].Caption), Rect(X + Scale(24), R.Top, R.Right - Scale(4), R.Bottom),
      TextFont(txBody), C.Text, whLeft, wvCenter, [wtEllipsis]);
end;

procedure TW11CommandBar.PaintControlParts(P: TW11Painter);
begin
  if not IsRectEmpty(FMoreRect) then
    W11DrawGlyphButton(P, FMoreRect, icoMore, Scale(16), PartState(MakePart(-1, 1)), Palette^, Dpi);
end;

function TW11CommandBar.ControlPartAt(X, Y: Integer): Integer;
begin
  if not IsRectEmpty(FMoreRect) and PtInRect(FMoreRect, Point(X, Y)) then
    Result := MakePart(-1, 1)
  else
    Result := W11NoPart;
end;

procedure TW11CommandBar.ControlPartClick(Sub: Integer);
begin
  if Sub = 1 then
    ShowMore;
end;

procedure TW11CommandBar.ShowMore;
var
  I: Integer;
  R: TRect;
  Secondary: Boolean;
begin
  if FMenu = nil then
  begin
    FMenu := TW11PopupList.Create(Self);
    FMenu.Parent := GetParentForm(Self);
    FMenu.OnSelect := MenuSelect;
  end;
  FMenu.Clear;
  Secondary := False;
  for I := 0 to Items.Count - 1 do
    if (I < Length(FOverflow)) and FOverflow[I] then
    begin
      if (Items[I].Group = igSecondary) and not Secondary and (FMenu.Count > 0) then
        FMenu.AddSeparator;
      if Items[I].Group = igSecondary then Secondary := True;
      if Items[I].Separator then
        FMenu.AddSeparator
      else
        FMenu.AddItem(W11Wide(Items[I].Caption), Items[I].Icon, I, Items[I].Enabled);
    end;
  R.TopLeft := ClientToScreen(Point(FMoreRect.Left, FMoreRect.Top));
  R.BottomRight := ClientToScreen(Point(FMoreRect.Right, FMoreRect.Bottom));
  FMenu.Popup(R, Scale(200), -1);
end;

procedure TW11CommandBar.MenuSelect(Sender: TObject; Index: Integer);
begin
  ItemClick(FMenu.Items[Index].Data);
end;

{ ---- TW11BreadcrumbBar ---- }

constructor TW11BreadcrumbBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTextStyle := txBody;
  Align := alTop;
  Height := 40;
end;

procedure TW11BreadcrumbBar.SetTextStyle(Value: TW11TextStyle);
begin
  FTextStyle := Value;
  InvalidateLayout;
end;

function TW11BreadcrumbBar.Selectable(Index: Integer): Boolean;
begin
  Result := False;
end;

function TW11BreadcrumbBar.ItemWidth(Index: Integer): Integer;
begin
  Result := W11TextExtent(W11Wide(Items[Index].Caption), TextFont(FTextStyle)).cx + Scale(16);
  if Index < Items.Count - 1 then
    Inc(Result, Scale(24));
end;

procedure TW11BreadcrumbBar.LayoutItems;
var
  I, X, Total, Avail: Integer;
begin
  Total := 0;
  for I := 0 to Items.Count - 1 do
    if Items[I].Visible then Inc(Total, ItemWidth(I));
  { the first items give way to the "..." menu until the rest fit }
  FFirstShown := 0;
  Avail := ClientWidth;
  if Total > Avail then
  begin
    Dec(Avail, Scale(48));
    while (FFirstShown < Items.Count - 1) and (Total > Avail) do
    begin
      if Items[FFirstShown].Visible then Dec(Total, ItemWidth(FFirstShown));
      Inc(FFirstShown);
    end;
  end;
  X := 0;
  if FFirstShown > 0 then
  begin
    FEllipsisRect := Rect(0, Scale(4), Scale(32), ClientHeight - Scale(4));
    X := Scale(48);
  end
  else
    FEllipsisRect := Rect(0, 0, 0, 0);
  for I := FFirstShown to Items.Count - 1 do
    if Items[I].Visible then
    begin
      SetItemRect(I, Rect(X, Scale(4), X + ItemWidth(I), ClientHeight - Scale(4)));
      Inc(X, ItemWidth(I));
    end;
end;

procedure TW11BreadcrumbBar.PaintItem(P: TW11Painter; Index: Integer; const R: TRect);
var
  Pal: PW11Palette;
  T: TRect;
  Color: TW11Color;
  S: TW11State;
  Last: Boolean;
begin
  Pal := Palette;
  Last := Index = Items.Count - 1;
  S := ItemState(Index);
  T := R;
  if not Last then
    Dec(T.Right, Scale(24));
  if Last or (S = wsDisabled) then
    Color := W11TextColor(Pal^, S)
  else if S = wsPressed then
    Color := Pal.TextTertiary
  else if S = wsHover then
    Color := Pal.TextPrimary
  else
    Color := Pal.TextSecondary;
  P.Text(W11Wide(Items[Index].Caption), Rect(T.Left + Scale(8), T.Top, T.Right - Scale(8), T.Bottom),
    TextFont(FTextStyle), Color, whLeft, wvCenter, [wtEllipsis]);
  if not Last then
    P.Glyph(icoChevronRight, Rect(T.Right, R.Top, R.Right, R.Bottom), Scale(10), Pal.TextSecondary);
end;

procedure TW11BreadcrumbBar.PaintControlParts(P: TW11Painter);
begin
  if not IsRectEmpty(FEllipsisRect) then
  begin
    W11DrawGlyphButton(P, FEllipsisRect, icoMore, Scale(14), PartState(MakePart(-1, 1)), Palette^, Dpi);
    P.Glyph(icoChevronRight, Rect(FEllipsisRect.Right, FEllipsisRect.Top, FEllipsisRect.Right + Scale(16),
      FEllipsisRect.Bottom), Scale(10), Palette.TextSecondary);
  end;
end;

function TW11BreadcrumbBar.ControlPartAt(X, Y: Integer): Integer;
begin
  if not IsRectEmpty(FEllipsisRect) and PtInRect(FEllipsisRect, Point(X, Y)) then
    Result := MakePart(-1, 1)
  else
    Result := W11NoPart;
end;

procedure TW11BreadcrumbBar.ControlPartClick(Sub: Integer);
var
  I: Integer;
  R: TRect;
begin
  if Sub <> 1 then Exit;
  if FMenu = nil then
  begin
    FMenu := TW11PopupList.Create(Self);
    FMenu.RowHeight := 32;
    FMenu.OnSelect := MenuSelect;
  end;
  FMenu.Clear;
  for I := 0 to FFirstShown - 1 do
    if Items[I].Visible then
      FMenu.AddItem(W11Wide(Items[I].Caption), Items[I].Icon, I, Items[I].Enabled);
  R.TopLeft := ClientToScreen(FEllipsisRect.TopLeft);
  R.BottomRight := ClientToScreen(FEllipsisRect.BottomRight);
  FMenu.Popup(R, Scale(160), -1);
end;

procedure TW11BreadcrumbBar.MenuSelect(Sender: TObject; Index: Integer);
begin
  ItemClick(FMenu.Items[Index].Data);
end;

procedure TW11BreadcrumbBar.ItemClick(Index: Integer);
begin
  { the last item is where one is: it is not a link }
  if Index < Items.Count - 1 then
    inherited ItemClick(Index);
end;

procedure TW11BreadcrumbBar.TrimAfter(Index: Integer);
begin
  Items.BeginUpdate;
  try
    while Items.Count > Index + 1 do
      Items.Delete(Items.Count - 1);
  finally
    Items.EndUpdate;
  end;
end;

{ ---- TW11CustomSelector ---- }

constructor TW11CustomSelector.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FPill := TW11Animation.Create(Self);
  Height := 40;
  Width := 320;
end;

procedure TW11CustomSelector.Loaded;
begin
  inherited Loaded;
  if ItemIndex >= 0 then
    FPill.Jump((ItemRect(ItemIndex).Left + ItemRect(ItemIndex).Right) / 2);
end;

function TW11CustomSelector.ItemWidth(Index: Integer): Integer;
begin
  Result := W11TextExtent(W11Wide(Items[Index].Caption), TextFont(txBody)).cx + Scale(24);
  if Items[Index].Icon <> 0 then
    Inc(Result, Scale(24));
end;

procedure TW11CustomSelector.LayoutItems;
var
  I, X: Integer;
begin
  X := Scale(4);
  for I := 0 to Items.Count - 1 do
    if Items[I].Visible then
    begin
      SetItemRect(I, Rect(X, Scale(4), X + ItemWidth(I), ClientHeight - Scale(4)));
      Inc(X, ItemWidth(I));
    end;
end;

procedure TW11CustomSelector.Change;
var
  R: TRect;
begin
  if ItemIndex >= 0 then
  begin
    R := ItemRect(ItemIndex);
    FPill.AnimateTo((R.Left + R.Right) / 2, 250);
  end;
  inherited Change;
end;

function TW11CustomSelector.IndicatorRect(const R: TRect): TRect;
begin
  Result := Rect(0, R.Bottom - Scale(3), Scale(16), R.Bottom);
end;

function TW11CustomSelector.PillRect(Index: Integer): TRect;
var
  R: TRect;
  CX: Integer;
begin
  R := ItemRect(Index);
  Result := IndicatorRect(R);
  { while the pill slides it is between the old item and the new one }
  if FPill.Running then CX := Round(FPill.Value) else CX := (R.Left + R.Right) div 2;
  OffsetRect(Result, CX - (Result.Right - Result.Left) div 2 - Result.Left, 0);
end;

procedure TW11CustomSelector.PaintItemGround(P: TW11Painter; Index: Integer; const R: TRect;
  State: TW11State; Selected: Boolean);
begin
  P.FillRoundRect(R, CornerRadius, W11ButtonColors(Palette^, bkSubtle, State).Fill);
end;

procedure TW11CustomSelector.PaintItem(P: TW11Painter; Index: Integer; const R: TRect);
var
  S: TW11State;
  X: Integer;
  Color: TW11Color;
  Selected: Boolean;
begin
  S := ItemState(Index);
  Selected := Index = ItemIndex;
  PaintItemGround(P, Index, R, S, Selected);
  if Selected or (S in [wsHover, wsPressed, wsDisabled]) then
    Color := W11TextColor(Palette^, S)
  else
    Color := Palette.TextSecondary;
  X := R.Left + Scale(12);
  if Items[Index].Icon <> 0 then
  begin
    P.Glyph(Items[Index].Icon, Rect(X, R.Top, X + Scale(16), R.Bottom), Scale(16), Color);
    Inc(X, Scale(24));
  end;
  P.Text(W11Wide(Items[Index].Caption), Rect(X, R.Top, R.Right - Scale(12), R.Bottom), TextFont(txBody), Color,
    whLeft, wvCenter, [wtEllipsis]);
end;

procedure TW11CustomSelector.PaintContent(P: TW11Painter);
var
  R: TRect;
begin
  inherited PaintContent(P);
  if (ItemIndex >= 0) and ItemShown(ItemIndex) then
  begin
    R := PillRect(ItemIndex);
    P.FillRoundRect(R, (R.Bottom - R.Top) / 2, Palette.Accent);
  end;
end;

{ ---- TW11SelectorBar ---- }

constructor TW11SelectorBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Align := alTop;
end;

{ ---- TW11Segmented ---- }

constructor TW11Segmented.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Height := 36;
end;

procedure TW11Segmented.LayoutItems;
var
  I, X: Integer;
begin
  X := Scale(2);
  for I := 0 to Items.Count - 1 do
    if Items[I].Visible then
    begin
      SetItemRect(I, Rect(X, Scale(2), X + ItemWidth(I), ClientHeight - Scale(2)));
      Inc(X, ItemWidth(I));
    end;
end;

procedure TW11Segmented.PaintSurface(P: TW11Painter);
var
  I, Right: Integer;
  R: TRect;
begin
  { the track: as wide as the items }
  Right := Scale(2);
  for I := 0 to Items.Count - 1 do
    if ItemShown(I) and (ItemRect(I).Right > Right) then
      Right := ItemRect(I).Right;
  R := Rect(0, 0, Right + Scale(2), ClientHeight);
  P.FillRoundRect(R, CornerRadius, Palette.ControlAltFillSecondary);
  P.StrokeRoundRect(R, CornerRadius, 1, Palette.ControlStroke);
end;

procedure TW11Segmented.PaintItemGround(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State;
  Selected: Boolean);
begin
  if Selected then
    W11DrawFrame(P, R, CornerRadius - ScaleF(1), W11ButtonColors(Palette^, bkStandard, wsRest))
  else
    inherited PaintItemGround(P, Index, R, State, Selected);
end;

{ ---- TW11RadioButtons ---- }

constructor TW11RadioButtons.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FMaxColumns := 1;
  FAnim := TW11Animation.Create(Self);
  FAnim.Jump(1);
  Width := 240;
  Height := 140;
end;

procedure TW11RadioButtons.SetHeader(const Value: string);
begin
  FHeader := Value;
  InvalidateLayout;
end;

procedure TW11RadioButtons.SetMaxColumns(Value: Integer);
begin
  if Value < 1 then Value := 1;
  FMaxColumns := Value;
  InvalidateLayout;
end;

function TW11RadioButtons.RowHeight: Integer;
begin
  Result := 32;
end;

procedure TW11RadioButtons.LayoutItems;
var
  I, N, Rows, Col, Row, ColW, Top: Integer;
begin
  N := 0;
  for I := 0 to Items.Count - 1 do
    if Items[I].Visible then Inc(N);
  if N = 0 then Exit;
  { columns filled top to bottom, as WinUI does }
  Rows := (N + FMaxColumns - 1) div FMaxColumns;
  ColW := ClientWidth div FMaxColumns;
  Top := W11HeaderHeight(Self, FHeader);
  N := 0;
  for I := 0 to Items.Count - 1 do
    if Items[I].Visible then
    begin
      Col := N div Rows;
      Row := N mod Rows;
      SetItemRect(I, Rect(Col * ColW, Top + Row * Scale(RowHeight), (Col + 1) * ColW,
        Top + (Row + 1) * Scale(RowHeight)));
      Inc(N);
    end;
end;

procedure TW11RadioButtons.Change;
begin
  FAnim.Jump(0);
  FAnim.AnimateTo(1);
  inherited Change;
end;

procedure TW11RadioButtons.PaintContent(P: TW11Painter);
begin
  W11PaintHeader(Self, P, FHeader, BodyState);
  inherited PaintContent(P);
end;

procedure TW11RadioButtons.PaintItem(P: TW11Painter; Index: Integer; const R: TRect);
var
  S: TW11State;
  Ind: TRect;
  CY: Integer;
  Progress: Single;
begin
  S := ItemState(Index);
  CY := (R.Top + R.Bottom) div 2;
  Ind := Rect(R.Left, CY - Scale(10), R.Left + Scale(20), CY + Scale(10));
  if Index = ItemIndex then Progress := FAnim.Value else Progress := 0;
  W11DrawRadio(P, Ind, Progress, S, Palette^, Dpi);
  P.Text(W11Wide(Items[Index].Caption), Rect(Ind.Right + Scale(8), R.Top, R.Right - Scale(4), R.Bottom),
    TextFont(txBody), W11TextColor(Palette^, S), whLeft, wvCenter, [wtEllipsis]);
end;

procedure TW11RadioButtons.PaintFocus(P: TW11Painter);
var
  R: TRect;
begin
  if (FocusIndex < 0) or (FocusIndex >= Items.Count) or not ItemShown(FocusIndex) then Exit;
  R := ItemRect(FocusIndex);
  W11DrawFocus(P, R, CornerRadius, Palette^, Dpi);
end;

{ ---- TW11PipsPager ---- }

constructor TW11PipsPager.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FNumberOfPages := 5;
  FMaxVisiblePips := 5;
  FButtonVisibility := pbVisibleOnHover;
  TabStop := True;
  Width := 160;
  Height := 32;
end;

procedure TW11PipsPager.SetNumberOfPages(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FNumberOfPages := Value;
  if FSelectedPageIndex >= Value then FSelectedPageIndex := Value - 1;
  if FSelectedPageIndex < 0 then FSelectedPageIndex := 0;
  Invalidate;
end;

procedure TW11PipsPager.SetSelectedPageIndex(Value: Integer);
begin
  if not (csLoading in ComponentState) then
  begin
    if Value >= FNumberOfPages then Value := FNumberOfPages - 1;
    if Value < 0 then Value := 0;
  end;
  if Value = FSelectedPageIndex then Exit;
  FSelectedPageIndex := Value;
  Invalidate;
  if not (csLoading in ComponentState) then Change;
end;

procedure TW11PipsPager.SetMaxVisiblePips(Value: Integer);
begin
  if Value < 1 then Value := 1;
  FMaxVisiblePips := Value;
  Invalidate;
end;

procedure TW11PipsPager.SetButtonVisibility(Value: TW11PipsButtonVisibility);
begin
  FButtonVisibility := Value;
  Invalidate;
end;

procedure TW11PipsPager.Change;
begin
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TW11PipsPager.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  Msg.Result := Msg.Result or DLGC_WANTARROWS;
end;

procedure TW11PipsPager.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  case Key of
    VK_LEFT, VK_UP: SelectedPageIndex := FSelectedPageIndex - 1;
    VK_RIGHT, VK_DOWN: SelectedPageIndex := FSelectedPageIndex + 1;
    VK_HOME: SelectedPageIndex := 0;
    VK_END: SelectedPageIndex := FNumberOfPages - 1;
  else
    Exit;
  end;
  Key := 0;
end;

function TW11PipsPager.VisiblePips: Integer;
begin
  Result := FNumberOfPages;
  if Result > FMaxVisiblePips then Result := FMaxVisiblePips;
end;

function TW11PipsPager.FirstVisiblePip: Integer;
begin
  { the selected dot kept in the middle of the row while the row can move }
  Result := FSelectedPageIndex - VisiblePips div 2;
  if Result > FNumberOfPages - VisiblePips then Result := FNumberOfPages - VisiblePips;
  if Result < 0 then Result := 0;
end;

function TW11PipsPager.ButtonRect(Next: Boolean): TRect;
var
  W, CY: Integer;
begin
  W := Scale(24);
  CY := ClientHeight div 2;
  if Next then
    Result := Rect((ClientWidth + VisiblePips * Scale(12)) div 2 + Scale(4), CY - W div 2,
      (ClientWidth + VisiblePips * Scale(12)) div 2 + Scale(4) + W, CY + W div 2)
  else
    Result := Rect((ClientWidth - VisiblePips * Scale(12)) div 2 - Scale(4) - W, CY - W div 2,
      (ClientWidth - VisiblePips * Scale(12)) div 2 - Scale(4), CY + W div 2);
end;

function TW11PipsPager.PipRect(Page: Integer): TRect;
var
  X, CY: Integer;
begin
  X := (ClientWidth - VisiblePips * Scale(12)) div 2 + (Page - FirstVisiblePip) * Scale(12);
  CY := ClientHeight div 2;
  Result := Rect(X, CY - Scale(6), X + Scale(12), CY + Scale(6));
end;

function TW11PipsPager.ButtonsShown: Boolean;
begin
  case FButtonVisibility of
    pbVisible: Result := True;
    pbVisibleOnHover: Result := (HotPart <> W11NoPart) or Focused;
  else
    Result := False;
  end;
end;

function TW11PipsPager.PartAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  Result := W11NoPart;
  if not PtInRect(ClientRect, Point(X, Y)) then Exit;
  if (FButtonVisibility <> pbCollapsed) and PtInRect(ButtonRect(False), Point(X, Y)) then
    Result := MakePart(-1, 1)
  else if (FButtonVisibility <> pbCollapsed) and PtInRect(ButtonRect(True), Point(X, Y)) then
    Result := MakePart(-1, 2)
  else
  begin
    for I := FirstVisiblePip to FirstVisiblePip + VisiblePips - 1 do
      if PtInRect(PipRect(I), Point(X, Y)) then
      begin
        Result := MakePart(I, 0);
        Exit;
      end;
    { the space between the parts keeps the buttons shown on hover }
    Result := W11BodyPart;
  end;
end;

procedure TW11PipsPager.PartClick(Part: Integer);
begin
  if Part = MakePart(-1, 1) then
    SelectedPageIndex := FSelectedPageIndex - 1
  else if Part = MakePart(-1, 2) then
    SelectedPageIndex := FSelectedPageIndex + 1
  else if PartIndex(Part) >= 0 then
    SelectedPageIndex := PartIndex(Part);
end;

procedure TW11PipsPager.PaintContent(P: TW11Painter);
var
  Pal: PW11Palette;
  I: Integer;
  R: TRect;
  Radius: Single;
  Color: TW11Color;
  S: TW11State;
begin
  Pal := Palette;
  if ButtonsShown then
  begin
    if FSelectedPageIndex > 0 then S := PartState(MakePart(-1, 1)) else S := wsDisabled;
    W11DrawGlyphButton(P, ButtonRect(False), icoChevronLeft, Scale(10), S, Pal^, Dpi);
    if FSelectedPageIndex < FNumberOfPages - 1 then S := PartState(MakePart(-1, 2)) else S := wsDisabled;
    W11DrawGlyphButton(P, ButtonRect(True), icoChevronRight, Scale(10), S, Pal^, Dpi);
  end;
  for I := FirstVisiblePip to FirstVisiblePip + VisiblePips - 1 do
  begin
    R := PipRect(I);
    S := PartState(MakePart(I, 0));
    if I = FSelectedPageIndex then
    begin
      Radius := ScaleF(3.5);
      Color := Pal.TextSecondary;
    end
    else
    begin
      if S in [wsHover, wsPressed] then Radius := ScaleF(3) else Radius := ScaleF(2);
      Color := Pal.TextTertiary;
    end;
    P.FillEllipseF((R.Left + R.Right) / 2, (R.Top + R.Bottom) / 2, Radius, Color);
  end;
end;
end.
