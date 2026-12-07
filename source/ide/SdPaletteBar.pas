{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdPaletteBar;

{ D6 Studio - the designer's palette bar: the second bar of a file's page while its Design view is shown
  (a TSdPageBar under the page bar), one for every page, the main form's, lent to the page shown as its
  other bars are. From the left:
  * a drop-down list of the categories - the palette engine's: the Favourites while one is offered, then
    the palette's pages in Delphi's order (Environment Options | Palette arranges and hides them); a choice
    runs the category's action. It looks as the Components view's header box (SdUI's TUIHeaderCombo): the
    category in bold on the bar's ground with the chevron after it, its list's rows the category shown in bold;
  * the components of the category chosen, a button each with its palette icon (24 x 24, 2 px round it),
    in the palette's order; when they do not fit, the arrows at the right end scroll them a bar's width
    less a button, and so does the wheel a button a notch.
  A button dragged onto the designed form drops its component there; a click chooses it as the tool -
  its button stays down - and the next click on the form places it (Shift there keeps the tool), a click
  on the chosen button chooses none again, as Delphi 7's palette; a double click adds the component to the
  form's selected container. Its hint is the component's name; a right click opens its owner's menu (PopupMenu) about
  the button under the pointer (MenuItem). Adding, dropping, the drag and the tool are
  the engine's (SdPaletteEngine), which the Components view shares: the bar shows them and passes the mouse
  on. It paints itself (no tool bar: its buttons are the palette's items); its buttons and arrows are boxes of a
  TSdPressBoxes - lit under the pointer, pressed while a press that began on one is over it -, a component's box
  empty while it is scrolled out of view. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, StdCtrls, ActnList, Forms, SdUI, SdDesignHost,
  SdPaletteEngine;

type
  TSdPaletteBar = class(TSdControl)
  private
    FEngine: TSdPaletteEngine;
    FBox: TComboBox;                  // the categories
    FBoxLook: TUIHeaderCombo;         // ... drawn as the header's text
    FActions: TActionList;            // ... an action each (a choice runs it)
    FCategories: TStringList;         // ... the engine's
    FCategory: string;                // the category shown
    FWanted: string;                  // ... the one asked for (the user's choice, the settings'): shown when it is there
    FBoxStale: Boolean;               // the box's list is not the categories' (it takes items only with a parent)
    FItems: TList;                    // the category's items (TPaletteItem), in the palette's order
    FFirst: Integer;                  // the first one shown (the buttons scroll)
    FBoxes: TSdPressBoxes;            // the buttons (an item's index) and the arrows (ArrowBack, ArrowOn)
    FWheel: Integer;                  // parts of wheel notches (UIWheelSteps)
    FMenuItem: TPaletteItem;          // the item whose button the menu opened on (nil: none)
    procedure EngineChanged(Sender: TObject; Change: TSdPaletteChange);
    procedure ReadCategories;
    procedure ReadItems;
    procedure SetCategory(const Value: string);
    function GetCategory: string;
    procedure ShowCategory(const Value: string);
    procedure CategoryClick(Sender: TObject);
    procedure BoxSelect(Sender: TObject);
    procedure SizeBox;
    procedure FillBox;
    function BarWidth: Integer;
    function BarHeight: Integer;
    function ButtonsLeft: Integer;
    function Overflows: Boolean;
    function AreaRight: Integer;
    function ShownCount: Integer;
    function ArrowBack: Integer;
    function ArrowOn: Integer;
    function IsArrow(Box: Integer): Boolean;
    function ArrowScrolls(Box: Integer): Boolean;
    function BoxRect(Index: Integer; out R: TRect): Boolean;
    procedure ScrollTo(First: Integer);
    procedure PressCancel(Sender: TObject);
    procedure WMMouseLeave(var Message: TMessage); message WM_MOUSELEAVE;
    procedure WMContextMenu(var Message: TWMContextMenu); message WM_CONTEXTMENU;
    procedure WMMouseWheel(var Message: TWMMouseWheel); message WM_MOUSEWHEEL;
    procedure CMHintShow(var Message: TCMHintShow); message CM_HINTSHOW;
  protected
    procedure SetParent(AParent: TWinControl); override;
    procedure PaintBuffer(C: TCanvas); override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    { Engine: the owner's palette engine, which outlives the bar }
    constructor Create(AOwner: TComponent; Engine: TSdPaletteEngine); reintroduce;
    destructor Destroy; override;
    { the category shown (kept by the owner with the settings); one that is not there: Standard, else the first }
    property Category: string read GetCategory write SetCategory;
    { the category shown ('': none) }
    property Shown: string read FCategory;
    { the categories' actions, in the box's order (a menu's Category items run them) }
    property CategoryActions: TActionList read FActions;
    { the item whose button the menu (PopupMenu) opened on; nil: none - beside the buttons, from the keyboard }
    property MenuItem: TPaletteItem read FMenuItem;
    property PopupMenu;                 // the owner's menu, on a right click
    { test mode: category|items|first|shown|tool }
    function DebugText: string;
  end;

implementation

const
  BoxLeft = 4;                        // the box from the bar's left edge
  SepWidth = 8;                       // a tool bar separator's, after the box
  ArrowWidth = 16;
  DefaultCategory = 'Standard';

constructor TSdPaletteBar.Create(AOwner: TComponent; Engine: TSdPaletteEngine);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle - [csSetCaption] + [csOpaque];
  Buffered := True;
  Color := UIBarColor;
  Font.Assign(UIFont);
  ShowHint := True;
  Hint := ' ';                        // CM_HINTSHOW gives a button's
  { a palette icon's 24 px and 2 px round it: the page's bar takes this height }
  Height := ComponentRowHeight;
  Constraints.MinHeight := ComponentRowHeight;
  FCategories := TStringList.Create;
  FItems := TList.Create;
  FBoxes := TSdPressBoxes.Create(Self, BoxRect);
  FActions := TActionList.Create(Self);
  UIOwnActionStates(Self);            // the categories' actions: their states are the bar's
  FBox := TComboBox.Create(Self);
  FBox.Parent := Self;
  FBox.TabStop := False;
  FBox.Hint := 'The category of the components';
  FBox.OnSelect := BoxSelect;
  FBoxLook := TUIHeaderCombo.Create(FBox);
  UIOnPressCancel(Self, PressCancel);
  FEngine := Engine;
  FEngine.AddListener(EngineChanged);
  ReadCategories;
end;

destructor TSdPaletteBar.Destroy;
begin
  if FEngine <> nil then FEngine.RemoveListener(EngineChanged);
  FBoxes.Free;
  FItems.Free;
  FCategories.Free;
  inherited Destroy;
end;

procedure TSdPaletteBar.EngineChanged(Sender: TObject; Change: TSdPaletteChange);
begin
  case Change of
    pcPalette, pcFavourites: ReadCategories;
    pcTool: Invalidate;
  end;
end;

{ the categories again (the Favourites listed while one is offered or they are shown), the one asked for
  shown while it is there }
procedure TSdPaletteBar.ReadCategories;
begin
  FEngine.GetCategories(FCategories, FCategory);
  MakeCategoryActions(FActions, FCategories, CategoryClick);
  FBoxStale := True;
  SizeBox;
  ShowCategory(FWanted);
end;

{ the box's list: the categories, the one shown chosen - a combo box keeps its items in its window, which it has
  only with a parent: the bar is the main form's and has none until a page's bar takes it (SetParent) }
procedure TSdPaletteBar.FillBox;
begin
  if Parent = nil then
  begin
    FBoxStale := True;
    Exit;
  end;
  if FBoxStale then FBox.Items.Assign(FCategories);
  FBoxStale := False;
  FBox.ItemIndex := FCategories.IndexOf(FCategory);
  FBoxLook.Current := FCategory;
end;

procedure TSdPaletteBar.SetParent(AParent: TWinControl);
begin
  inherited SetParent(AParent);
  if AParent <> nil then FillBox;
end;

{ Favourites left with no favourite in it: the category goes, as in the Components view }
procedure TSdPaletteBar.SetCategory(const Value: string);
var
  Leaving: Boolean;
begin
  Leaving := SameText(FCategory, FavouritesName) and not SameText(Value, FavouritesName);
  FWanted := Value;
  ShowCategory(Value);
  if Leaving then ReadCategories;
end;

function TSdPaletteBar.GetCategory: string;
begin
  if FWanted <> '' then Result := FWanted else Result := FCategory;
end;

{ Value's components, else Standard's, else the first category's; another category from its first component }
procedure TSdPaletteBar.ShowCategory(const Value: string);
var
  I: Integer;
  Name: string;
begin
  I := FCategories.IndexOf(Value);
  if I < 0 then I := FCategories.IndexOf(DefaultCategory);
  if (I < 0) and (FCategories.Count > 0) then I := 0;
  if I >= 0 then Name := FCategories[I] else Name := '';
  if Name <> FCategory then FFirst := 0;
  FCategory := Name;
  FillBox;
  ReadItems;
end;

{ the category's items again (the favourites may have changed), the scroll kept as far as it can be }
procedure TSdPaletteBar.ReadItems;
begin
  FBoxes.Reset;
  FMenuItem := nil;
  FItems.Clear;
  if FCategory <> '' then FEngine.GetItems(FCategory, FItems);
  ScrollTo(FFirst);
  Invalidate;
end;

procedure TSdPaletteBar.CategoryClick(Sender: TObject);
var
  I: Integer;
begin
  I := TComponent(Sender).Tag;
  if (I >= 0) and (I < FCategories.Count) then SetCategory(FCategories[I]);
end;

{ a category chosen in the box: its action }
procedure TSdPaletteBar.BoxSelect(Sender: TObject);
var
  I: Integer;
begin
  I := FBox.ItemIndex;
  if (I >= 0) and (I < FActions.ActionCount) then FActions.Actions[I].Execute;
end;

{ the box as wide as its longest category in bold with the chevron, 4 px in from the bar's left as the Components
  view's header box, in the middle of its height }
procedure TSdPaletteBar.SizeBox;
begin
  FBox.SetBounds(BoxLeft, (Height - FBox.Height) div 2, FBoxLook.TextWidth(FCategories), FBox.Height);
  Invalidate;
end;

procedure TSdPaletteBar.Resize;
begin
  inherited Resize;
  if FBox <> nil then FBox.Top := (Height - FBox.Height) div 2;
  ScrollTo(FFirst);
end;

{ ---- the boxes' places }

{ the client area's size - also while it has no window (the main form's, until a page's bar takes it), when
  ClientWidth would make one: it has no border }
function TSdPaletteBar.BarWidth: Integer;
begin
  if HandleAllocated then Result := ClientWidth else Result := Width;
end;

function TSdPaletteBar.BarHeight: Integer;
begin
  if HandleAllocated then Result := ClientHeight else Result := Height;
end;

function TSdPaletteBar.ButtonsLeft: Integer;
begin
  Result := FBox.Left + FBox.Width + SepWidth;
end;

function TSdPaletteBar.Overflows: Boolean;
begin
  Result := FItems.Count * ComponentRowHeight > BarWidth - ButtonsLeft;
end;

function TSdPaletteBar.AreaRight: Integer;
begin
  Result := BarWidth;
  if Overflows then Dec(Result, 2 * ArrowWidth);
end;

{ how many buttons fit (at least one) }
function TSdPaletteBar.ShownCount: Integer;
begin
  Result := (AreaRight - ButtonsLeft) div ComponentRowHeight;
  if Result < 1 then Result := 1;
end;

{ the arrows' boxes, after the items' }
function TSdPaletteBar.ArrowBack: Integer;
begin
  Result := FItems.Count;
end;

function TSdPaletteBar.ArrowOn: Integer;
begin
  Result := FItems.Count + 1;
end;

function TSdPaletteBar.IsArrow(Box: Integer): Boolean;
begin
  Result := (Box = ArrowBack) or (Box = ArrowOn);
end;

{ the arrow scrolls: there are buttons beyond it }
function TSdPaletteBar.ArrowScrolls(Box: Integer): Boolean;
begin
  if Box = ArrowBack then Result := FFirst > 0
  else Result := (Box = ArrowOn) and (FFirst + ShownCount < FItems.Count);
end;

{ box Index (TSdPressBoxes): an item's button - empty while it is scrolled out of view -, then the two arrows -
  empty while the buttons fit }
function TSdPaletteBar.BoxRect(Index: Integer; out R: TRect): Boolean;
begin
  Result := (Index >= 0) and (Index <= ArrowOn);
  if not Result then Exit;
  R := Rect(0, 0, 0, 0);
  if Index < FItems.Count then
  begin
    if (Index >= FFirst) and (Index < FFirst + ShownCount) then
      R := Bounds(ButtonsLeft + (Index - FFirst) * ComponentRowHeight, (BarHeight - ComponentRowHeight) div 2,
        ComponentRowHeight, ComponentRowHeight);
  end
  else if Overflows then
  begin
    R.Left := AreaRight + (Index - ArrowBack) * ArrowWidth;
    R := Rect(R.Left, 0, R.Left + ArrowWidth, BarHeight);
  end;
end;

procedure TSdPaletteBar.ScrollTo(First: Integer);
begin
  if First > FItems.Count - ShownCount then First := FItems.Count - ShownCount;
  if First < 0 then First := 0;
  if First = FFirst then Exit;
  FFirst := First;
  Invalidate;
end;

{ ---- painting }

procedure TSdPaletteBar.PaintBuffer(C: TCanvas);
const
  Dirs: array[Boolean] of TUIArrowDir = (uaRight, uaLeft);
var
  I: Integer;
  R: TRect;
  B: TBitmap;
  Item: TPaletteItem;
  Ink: TColor;
begin
  UIFill(C.Handle, ClientRect, Color);
  UIDrawToolSeparator(C.Handle, Rect(ButtonsLeft - SepWidth, 0, ButtonsLeft, BarHeight), Color);
  for I := FFirst to FFirst + ShownCount - 1 do
  begin
    if I >= FItems.Count then Break;
    Item := TPaletteItem(FItems[I]);
    BoxRect(I, R);
    if Item = FEngine.Tool then UIDrawFlatButton(C.Handle, R, bsChecked, Color)
    else UIDrawFlatButton(C.Handle, R, FBoxes.State(I), Color);
    B := DesignHost.ItemBitmap(Item);
    if B <> nil then DrawPaletteIcon(C, R.Left + (ComponentRowHeight - B.Width) div 2, R.Top, R.Bottom, B);
  end;
  if not Overflows then Exit;
  for I := ArrowBack to ArrowOn do
  begin
    BoxRect(I, R);
    if ArrowScrolls(I) then
    begin
      UIDrawFlatButton(C.Handle, R, FBoxes.State(I), Color);
      Ink := clBtnText;
    end
    else
      Ink := clGrayText;
    UIDrawArrow(C, (R.Left + R.Right) div 2, (R.Top + R.Bottom) div 2, ArrowWidth div 4, Dirs[I = ArrowBack], Ink);
  end;
end;

{ ---- the mouse }

procedure TSdPaletteBar.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Box: Integer;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  FEngine.CancelPress;
  if not FBoxes.Press(X, Y) then Exit;
  Box := FBoxes.BoxAt(X, Y);
  if IsArrow(Box) then Exit;          // it scrolls when the press ends on it
  { a double click: the component added, the tool its first click chose taken back }
  if ssDouble in Shift then
  begin
    FBoxes.Reset;
    FEngine.ChooseTool(nil);
    FEngine.Add(TPaletteItem(FItems[Box]));
    Exit;
  end;
  FEngine.Press(TPaletteItem(FItems[Box]), ClientToScreen(Point(X, Y)));
end;

{ the boxes follow the pointer; a press on a button becomes the engine's drag once it is far enough - no button lit
  or pressed during it }
procedure TSdPaletteBar.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if HandleAllocated then UITrackMouseLeave(Handle);
  if (ssLeft in Shift) and (FEngine.PressItem <> nil) and FEngine.PressMove(ClientToScreen(Point(X, Y))) then
    FBoxes.Reset
  else
    FBoxes.Move(X, Y);
end;

{ a drag dropped where it ends (the engine's); a click on a button chooses its tool, on the chosen one none; a
  click on an arrow scrolls the bar's width less a button }
procedure TSdPaletteBar.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Box, Step: Integer;
  Clicked: TPaletteItem;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  Box := FBoxes.Release(X, Y);
  FEngine.Release(ClientToScreen(Point(X, Y)), Clicked);
  if ArrowScrolls(Box) then
  begin
    Step := ShownCount - 1;
    if Step < 1 then Step := 1;
    if Box = ArrowBack then Step := -Step;
    ScrollTo(FFirst + Step);
    FBoxes.Move(X, Y);
  end
  else if (Clicked <> nil) and (Box >= 0) and (Box < FItems.Count) and (FItems[Box] = Clicked) then
    if FEngine.Tool = Clicked then FEngine.ChooseTool(nil) else FEngine.ChooseTool(Clicked);
end;

{ Esc, or another window took the mouse: the press ends, nothing is dropped, chosen or scrolled }
procedure TSdPaletteBar.PressCancel(Sender: TObject);
begin
  FEngine.CancelPress;
  FBoxes.Reset;
end;

{ the wheel over the buttons scrolls them a button a notch - here, not through the form, which gives the wheel
  to the control that has the keyboard }
procedure TSdPaletteBar.WMMouseWheel(var Message: TWMMouseWheel);
var
  P: TPoint;
begin
  if not Overflows then
  begin
    inherited;
    Exit;
  end;
  ScrollTo(FFirst - UIWheelSteps(FWheel, Message.WheelDelta, 1));
  P := ScreenToClient(Point(Message.XPos, Message.YPos));
  FBoxes.Move(P.X, P.Y);              // the button now under the pointer lit
  Message.Result := 1;
end;

procedure TSdPaletteBar.WMMouseLeave(var Message: TMessage);
begin
  inherited;
  if not FBoxes.Pressed then FBoxes.Move(-1, -1);
end;

{ a right click: the menu (PopupMenu) about the button under the pointer, none from the keyboard (-1, -1) or beside
  the buttons }
procedure TSdPaletteBar.WMContextMenu(var Message: TWMContextMenu);
var
  P: TPoint;
  Box: Integer;
begin
  FMenuItem := nil;
  if (Message.XPos <> -1) or (Message.YPos <> -1) then
  begin
    P := ScreenToClient(Point(Message.XPos, Message.YPos));
    Box := FBoxes.BoxAt(P.X, P.Y);
    if (Box >= 0) and (Box < FItems.Count) then FMenuItem := TPaletteItem(FItems[Box]);
  end;
  inherited;
end;

{ a button's hint: its component's name; each button its own (CursorRect) }
procedure TSdPaletteBar.CMHintShow(var Message: TCMHintShow);
var
  Box: Integer;
begin
  Message.Result := 1;
  with Message.HintInfo^ do
  begin
    Box := FBoxes.BoxAt(CursorPos.X, CursorPos.Y);
    if (Box < 0) or IsArrow(Box) then Exit;
    HintStr := ItemName(TPaletteItem(FItems[Box]));
    BoxRect(Box, CursorRect);
    Message.Result := 0;
  end;
end;

function TSdPaletteBar.DebugText: string;
var
  S: string;
begin
  if FEngine.Tool <> nil then S := ItemTitle(FEngine.Tool) else S := '';
  Result := Format('%s|%d|%d|%d|%s', [FCategory, FItems.Count, FFirst, ShownCount, S]);
end;

end.
