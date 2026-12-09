{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Menus;

{ Menus the Windows 11 way: TW11PopupMenu, TW11MenuBar and W11ShowMenu.

  * W11ShowMenu shows the items of any TMenuItem (a TPopupMenu's Items, a
    TMainMenu's sub-menu) as a Windows 11 menu flyout: rounded, the theme's
    colours, glyphs or images, check marks and radio dots, shortcut text,
    separators, sub-menus that open to the side. Like TrackPopupMenu it returns
    when the menu closed; the chosen item's Click (its OnClick, its action, its
    AutoCheck) runs after that.
  * TW11PopupMenu is a TPopupMenu (the VCL's menu designer edits it, every
    control's PopupMenu property takes it) whose Popup shows that flyout. Its
    OnGetIcon gives an item a glyph of Segoe Fluent Icons; Images works too.

  The flyout is TW11MenuList, a TW11PopupList with sub-menus: the first list
  captures the mouse and passes it to the sub-menu under it; the keys go to
  the deepest open list (arrows, Right opens a sub-menu, Left closes it, Enter,
  Esc). A control of one's own drops a menu with W11ShowMenu (the drop-down
  and split buttons of W11Buttons do). }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, Menus, ImgList, W11Paint, W11Theme,
  W11Visuals, W11Controls, W11Lists;

type
  TW11MenuIconEvent = procedure(Sender: TObject; Item: TMenuItem; var Icon: TW11Icon) of object;

  { How a menu shown from a menu bar ended: closed or chosen, or left towards the menu before or after
    it (Left / Right at its first level), or towards the one under the mouse (OnOutsideMove). }
  TW11MenuExit = (meClosed, mePrevious, meNext, meSwitch);
  { The mouse moved outside the open menu, at ScreenPt: True closes it with meSwitch. }
  TW11MenuOutsideEvent = function(const ScreenPt: TPoint): Boolean of object;

  TW11MenuList = class(TW11PopupList)
  private
    FMenuItems: TList;
    FParentList: TW11MenuList;
    FChildList: TW11MenuList;
    FChosen: TMenuItem;
    FOnGetIcon: TW11MenuIconEvent;
    FBarMode: Boolean;
    FExit: TW11MenuExit;
    FOnOutsideMove: TW11MenuOutsideEvent;
    function ListAt(const ScreenPt: TPoint): TW11MenuList;
    function Root: TW11MenuList;
    function Deepest: TW11MenuList;
    procedure OpenSubmenu(Focus: Boolean);
    procedure CloseSubmenu;
  protected
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure HotChanged; override;
    { The glyph of Item: OnGetIcon's (none by default). }
    function ItemIcon(Item: TMenuItem): TW11Icon; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Fills the list with Item's visible sub-items. }
    procedure Fill(Item: TMenuItem; AImages: TCustomImageList);
    procedure ChooseHot; override;
    procedure CloseUp; override;
    { A key while the menu is open: True when the menu took it. }
    function HandleKey(Key: Word): Boolean;
    { The item chosen when the menu closed, nil when none. }
    property Chosen: TMenuItem read FChosen;
    property OnGetIcon: TW11MenuIconEvent read FOnGetIcon write FOnGetIcon;
    { Shown from a menu bar: Left / Right at the first level leave towards the neighbour menus. }
    property BarMode: Boolean read FBarMode write FBarMode;
    { How the menu ended. }
    property MenuExit: TW11MenuExit read FExit;
    property OnOutsideMove: TW11MenuOutsideEvent read FOnOutsideMove write FOnOutsideMove;
  end;

  TW11PopupMenu = class(TPopupMenu)
  private
    FOnGetIcon: TW11MenuIconEvent;
  public
    { Shows the Windows 11 flyout at (X, Y) of the screen; returns when it closed. }
    procedure Popup(X, Y: Integer); override;
  published
    { An item's glyph of Segoe Fluent Icons (W11Visuals' ico... constants). }
    property OnGetIcon: TW11MenuIconEvent read FOnGetIcon write FOnGetIcon;
  end;

{ Shows Items' sub-items as a Windows 11 menu flyout, under Anchor (a rectangle
  of the screen) or at its top left when AtPoint; Owner gives the form, the
  theme's DPI and the menu's owner. Returns when the menu closed, after the
  chosen item's Click; the chosen item, or nil. }
function W11ShowMenu(Items: TMenuItem; const Anchor: TRect; Owner: TControl; AtPoint: Boolean = False;
  Images: TCustomImageList = nil; OnGetIcon: TW11MenuIconEvent = nil): TMenuItem;

{ W11ShowMenu with the menu bar's options: BarMode (Left / Right leave towards the neighbour menus),
  OnOutsideMove, and how the menu ended in MenuExit. }
function W11ShowMenuEx(Items: TMenuItem; const Anchor: TRect; Owner: TControl; AtPoint: Boolean;
  Images: TCustomImageList; OnGetIcon: TW11MenuIconEvent; BarMode: Boolean;
  OnOutsideMove: TW11MenuOutsideEvent; out MenuExit: TW11MenuExit): TMenuItem;

type
  { WinUI's MenuBar: the items of Menu (a TMainMenu, which the menu designer edits) in a row at the
    top of the window, each dropping its sub-items as a Windows 11 menu; while one is open the mouse
    or Left / Right move to the others; Alt and an item's accelerator open it. An item without
    sub-items is a command of its own. Windows shows no menu bar of its own for the form: the bar
    takes its menu off the form at run time. }
  TW11MenuBar = class(TW11Control)
  private
    FMenu: TMenu;
    FOpenIndex: Integer;
    FSwitchTo: Integer;
    FOnGetIcon: TW11MenuIconEvent;
    procedure SetMenu(Value: TMenu);
    function OutsideMove(const ScreenPt: TPoint): Boolean;
    procedure CMDialogChar(var Msg: TCMDialogChar); message CM_DIALOGCHAR;
  protected
    procedure Loaded; override;
    procedure CreateWnd; override;
    { At run time the form shows no menu of its own when it is the bar's. }
    procedure DetachFromForm;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    function PartState(Part: Integer): TW11State; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure PaintContent(P: TW11Painter); override;
    { The visible top-level items, and the rectangle of the I-th of them. }
    function ItemCount: Integer;
    function ItemAt(I: Integer): TMenuItem;
    function ItemRect(I: Integer): TRect;
  public
    constructor Create(AOwner: TComponent); override;
    { Opens the I-th item's menu (or runs it when it has no sub-items); the neighbours follow
      while the user moves along the bar. }
    procedure OpenMenu(I: Integer);
  published
    property Align default alTop;
    property Menu: TMenu read FMenu write SetMenu;
    property SystemFont;
    property OnGetIcon: TW11MenuIconEvent read FOnGetIcon write FOnGetIcon;
  end;

implementation

uses SysUtils, W11Compat;

{ ---- TW11MenuList ---- }

constructor TW11MenuList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FMenuItems := TList.Create;
  RowHeight := 32;
end;

destructor TW11MenuList.Destroy;
begin
  FChildList.Free;
  FMenuItems.Free;
  inherited Destroy;
end;

function TW11MenuList.ItemIcon(Item: TMenuItem): TW11Icon;
begin
  Result := icoNone;
  if Assigned(FOnGetIcon) then
    FOnGetIcon(Self, Item, Result);
end;

procedure TW11MenuList.Fill(Item: TMenuItem; AImages: TCustomImageList);
var
  I, N: Integer;
  M: TMenuItem;
  P: PW11PopupItem;
begin
  Clear;
  FMenuItems.Clear;
  Images := AImages;
  if Item = nil then Exit;
  Item.InitiateAction;
  for I := 0 to Item.Count - 1 do
  begin
    M := Item[I];
    if not M.Visible then Continue;
    M.InitiateAction;
    if M.IsLine then
    begin
      { no separator first, last, or twice }
      if (Count > 0) and not Items[Count - 1].Separator then
        AddSeparator;
      Continue;
    end;
    N := AddItem(W11Wide(StripHotKey(M.Caption)), ItemIcon(M), FMenuItems.Add(M), M.Enabled);
    P := ItemPtr(N);
    P.Checked := M.Checked;
    P.RadioItem := M.RadioItem;
    P.HasSubmenu := M.Count > 0;
    P.ImageIndex := M.ImageIndex;
    if M.ShortCut <> 0 then
      P.ShortCut := W11Wide(ShortCutToText(M.ShortCut));
  end;
  while (Count > 0) and Items[Count - 1].Separator do
    DeleteItem(Count - 1);
end;

function TW11MenuList.Root: TW11MenuList;
begin
  Result := Self;
  while Result.FParentList <> nil do
    Result := Result.FParentList;
end;

function TW11MenuList.Deepest: TW11MenuList;
begin
  Result := Self;
  while (Result.FChildList <> nil) and Result.FChildList.Open do
    Result := Result.FChildList;
end;

{ The open list of this one's chain under ScreenPt, the deepest first; nil when none. }
function TW11MenuList.ListAt(const ScreenPt: TPoint): TW11MenuList;
var
  L: TW11MenuList;
  R: TRect;
begin
  L := Root.Deepest;
  while L <> nil do
  begin
    GetWindowRect(L.Handle, R);
    if PtInRect(R, ScreenPt) then
    begin
      Result := L;
      Exit;
    end;
    L := L.FParentList;
  end;
  Result := nil;
end;

procedure TW11MenuList.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  L: TW11MenuList;
  P: TPoint;
begin
  if (FParentList = nil) and Open then
  begin
    { the first list holds the capture: a sub-menu under the mouse gets the move }
    P := ClientToScreen(Point(X, Y));
    L := ListAt(P);
    if (L <> nil) and (L <> Self) then
    begin
      P := L.ScreenToClient(P);
      L.MouseMove(Shift, P.X, P.Y);
      Exit;
    end;
    if (L = nil) and Assigned(FOnOutsideMove) and FOnOutsideMove(P) then
    begin
      FExit := meSwitch;
      CloseUp;
      Exit;
    end;
  end;
  inherited MouseMove(Shift, X, Y);
end;

procedure TW11MenuList.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  L: TW11MenuList;
  P: TPoint;
begin
  if (FParentList = nil) and Open then
  begin
    P := ClientToScreen(Point(X, Y));
    L := ListAt(P);
    if (L <> nil) and (L <> Self) then
    begin
      P := L.ScreenToClient(P);
      L.MouseDown(Button, Shift, P.X, P.Y);
      Exit;
    end;
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TW11MenuList.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  L: TW11MenuList;
  P: TPoint;
begin
  if (FParentList = nil) and Open then
  begin
    P := ClientToScreen(Point(X, Y));
    L := ListAt(P);
    if (L <> nil) and (L <> Self) then
    begin
      P := L.ScreenToClient(P);
      L.MouseUp(Button, Shift, P.X, P.Y);
      Exit;
    end;
  end;
  inherited MouseUp(Button, Shift, X, Y);
end;

procedure TW11MenuList.HotChanged;
begin
  inherited HotChanged;
  { the sub-menu of the item under the mouse opens; another one closes }
  if (HotIndex >= 0) and Items[HotIndex].HasSubmenu then
    OpenSubmenu(False)
  else
    CloseSubmenu;
end;

procedure TW11MenuList.OpenSubmenu(Focus: Boolean);
var
  M: TMenuItem;
  R, Work: TRect;
  W, H, X: Integer;
begin
  if (HotIndex < 0) or not Items[HotIndex].HasSubmenu or not Items[HotIndex].Enabled then Exit;
  M := TMenuItem(FMenuItems[Items[HotIndex].Data]);
  if FChildList = nil then
  begin
    FChildList := TW11MenuList.Create(nil);
    FChildList.FParentList := Self;
    FChildList.CaptureMouse := False;
    FChildList.Parent := Parent;
  end
  else if FChildList.Open and (FChildList.Tag = NativeInt(M)) then
  begin
    if Focus then FChildList.MoveHot(1);
    Exit;
  end;
  FChildList.CloseUp;
  FChildList.Tag := NativeInt(M);
  FChildList.OnGetIcon := FOnGetIcon;
  FChildList.Fill(M, Images);
  if FChildList.Count = 0 then Exit;
  W := FChildList.ContentWidth;
  H := FChildList.ContentHeight;
  R := ItemRect(HotIndex);
  R.TopLeft := ClientToScreen(R.TopLeft);
  R.BottomRight := ClientToScreen(R.BottomRight);
  Work := MonitorWorkAreaAt(R.TopLeft);
  { to the right of the item, else to the left of this list }
  X := R.Right - Scale(4);
  if X + W > Work.Right then
    X := R.Left - W + Scale(4);
  if R.Top - Scale(4) + H > Work.Bottom then
    FChildList.ShowAt(X, Work.Bottom - H, W, H)
  else
    FChildList.ShowAt(X, R.Top - Scale(4), W, H);
  if Focus then
    FChildList.MoveHot(1);
end;

procedure TW11MenuList.CloseSubmenu;
begin
  if FChildList <> nil then
    FChildList.CloseUp;
end;

procedure TW11MenuList.ChooseHot;
var
  I: Integer;
  L: TW11MenuList;
begin
  I := HotIndex;
  if (I < 0) or (I >= Count) or Items[I].Separator or not Items[I].Enabled then Exit;
  if Items[I].HasSubmenu then
  begin
    OpenSubmenu(True);
    Exit;
  end;
  L := Root;
  L.FChosen := TMenuItem(FMenuItems[Items[I].Data]);
  L.CloseUp;
end;

procedure TW11MenuList.CloseUp;
begin
  CloseSubmenu;
  inherited CloseUp;
end;

function TW11MenuList.HandleKey(Key: Word): Boolean;
var
  L: TW11MenuList;
begin
  Result := True;
  L := Deepest;
  case Key of
    VK_UP: L.MoveHot(-1);
    VK_DOWN: L.MoveHot(1);
    VK_RIGHT:
      if (L.HotIndex >= 0) and L.Items[L.HotIndex].HasSubmenu then
        L.OpenSubmenu(True)
      else if Root.FBarMode then
      begin
        Root.FExit := meNext;
        Root.CloseUp;
      end;
    VK_LEFT:
      if L.FParentList <> nil then
        L.CloseUp
      else if FBarMode then
      begin
        FExit := mePrevious;
        CloseUp;
      end;
    VK_RETURN, VK_SPACE: L.ChooseHot;
    VK_ESCAPE:
      if L.FParentList <> nil then
        L.CloseUp
      else
        Root.CloseUp;
    VK_MENU, VK_F10: Root.CloseUp;
  else
    Result := False;
  end;
end;

{ ---- W11ShowMenu ---- }

function W11ShowMenuEx(Items: TMenuItem; const Anchor: TRect; Owner: TControl; AtPoint: Boolean;
  Images: TCustomImageList; OnGetIcon: TW11MenuIconEvent; BarMode: Boolean;
  OnOutsideMove: TW11MenuOutsideEvent; out MenuExit: TW11MenuExit): TMenuItem;
var
  List: TW11MenuList;
  Msg: TMsg;
  Form: TCustomForm;
  W, H: Integer;
  Work: TRect;
  X, Y: Integer;
begin
  Result := nil;
  MenuExit := meClosed;
  if (Items = nil) or (Items.Count = 0) then Exit;
  Form := nil;
  if Owner <> nil then Form := GetParentForm(Owner);
  if Form = nil then Form := Screen.ActiveCustomForm;
  if Form = nil then Form := Application.MainForm;
  if Form = nil then Exit;
  List := TW11MenuList.Create(nil);
  try
    List.Parent := Form;
    List.OnGetIcon := OnGetIcon;
    List.BarMode := BarMode;
    List.OnOutsideMove := OnOutsideMove;
    List.Fill(Items, Images);
    if List.Count = 0 then Exit;
    W := List.ContentWidth;
    if not AtPoint and not BarMode and (W < Anchor.Right - Anchor.Left) then
      W := Anchor.Right - Anchor.Left;
    H := List.ContentHeight;
    if AtPoint then
    begin
      { at the point, moved into the work area of its monitor }
      Work := MonitorWorkAreaAt(Anchor.TopLeft);
      X := Anchor.Left;
      Y := Anchor.Top;
      if X + W > Work.Right then X := X - W;
      if Y + H > Work.Bottom then Y := Y - H;
      if X < Work.Left then X := Work.Left;
      if Y < Work.Top then Y := Work.Top;
      List.ShowAt(X, Y, W, H);
    end
    else
      List.DropDown(Anchor, W, H);
    { modal, as TrackPopupMenu: the keys go to the menu until it closes }
    while List.Open and not Application.Terminated do
      if PeekMessage(Msg, 0, 0, 0, PM_REMOVE) then
      begin
        if Msg.message = WM_QUIT then
        begin
          PostQuitMessage(Msg.wParam);
          Break;
        end;
        if (Msg.message = WM_KEYDOWN) or (Msg.message = WM_SYSKEYDOWN) then
        begin
          if not List.HandleKey(Msg.wParam) then
            List.CloseUp;
          Continue;
        end;
        if (Msg.message = WM_KEYUP) or (Msg.message = WM_SYSKEYUP) or (Msg.message = WM_CHAR) or
          (Msg.message = WM_SYSCHAR) then
          Continue;
        TranslateMessage(Msg);
        DispatchMessage(Msg);
      end
      else
        WaitMessage;
    List.CloseUp;
    Result := List.Chosen;
    MenuExit := List.MenuExit;
  finally
    List.Free;
  end;
  if Result <> nil then
    Result.Click;
end;

function W11ShowMenu(Items: TMenuItem; const Anchor: TRect; Owner: TControl; AtPoint: Boolean;
  Images: TCustomImageList; OnGetIcon: TW11MenuIconEvent): TMenuItem;
var
  E: TW11MenuExit;
begin
  Result := W11ShowMenuEx(Items, Anchor, Owner, AtPoint, Images, OnGetIcon, False, nil, E);
end;
{ ---- TW11PopupMenu ---- }

procedure TW11PopupMenu.Popup(X, Y: Integer);
var
  Owner: TControl;
begin
  DoPopup(Self);
  if PopupComponent is TControl then
    Owner := TControl(PopupComponent)
  else
    Owner := nil;
  W11ShowMenu(Items, Rect(X, Y, X, Y), Owner, True, Images, FOnGetIcon);
end;

{ ---- TW11MenuBar ---- }

constructor TW11MenuBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FOpenIndex := -1;
  TabStop := False;
  Align := alTop;
  Height := 40;
end;

procedure TW11MenuBar.SetMenu(Value: TMenu);
begin
  FMenu := Value;
  if Value <> nil then
    Value.FreeNotification(Self);
  DetachFromForm;
  Invalidate;
end;

procedure TW11MenuBar.Loaded;
begin
  inherited Loaded;
  DetachFromForm;
end;

procedure TW11MenuBar.CreateWnd;
begin
  inherited CreateWnd;
  DetachFromForm;
end;

procedure TW11MenuBar.DetachFromForm;
var
  Form: TCustomForm;
begin
  if (FMenu = nil) or (csDesigning in ComponentState) or (csLoading in ComponentState) then Exit;
  Form := GetParentForm(Self);
  if (Form is TForm) and (TForm(Form).Menu = FMenu) then
    TForm(Form).Menu := nil;
end;

procedure TW11MenuBar.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FMenu) then
    FMenu := nil;
end;

function TW11MenuBar.ItemCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  if FMenu <> nil then
    for I := 0 to FMenu.Items.Count - 1 do
      if FMenu.Items[I].Visible then Inc(Result);
end;

function TW11MenuBar.ItemAt(I: Integer): TMenuItem;
var
  J: Integer;
begin
  Result := nil;
  if FMenu = nil then Exit;
  for J := 0 to FMenu.Items.Count - 1 do
    if FMenu.Items[J].Visible then
    begin
      if I = 0 then
      begin
        Result := FMenu.Items[J];
        Exit;
      end;
      Dec(I);
    end;
end;

function TW11MenuBar.ItemRect(I: Integer): TRect;
var
  J, X, W: Integer;
begin
  X := Scale(4);
  for J := 0 to I do
  begin
    W := W11TextExtent(W11Wide(StripHotKey(ItemAt(J).Caption)), TextFont(txBody)).cx + Scale(22);
    if J = I then
    begin
      Result := Rect(X, Scale(4), X + W, ClientHeight - Scale(4));
      Exit;
    end;
    Inc(X, W);
  end;
end;

function TW11MenuBar.PartAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  Result := W11NoPart;
  for I := 0 to ItemCount - 1 do
    if PtInRect(ItemRect(I), Point(X, Y)) then
    begin
      Result := MakePart(I, 0);
      Exit;
    end;
end;

function TW11MenuBar.PartState(Part: Integer): TW11State;
begin
  Result := inherited PartState(Part);
  if (FOpenIndex >= 0) and (PartIndex(Part) = FOpenIndex) and (Result <> wsDisabled) then
    Result := wsPressed;
end;

procedure TW11MenuBar.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  { a menu opens as the button goes down, as Windows' menu bars do }
  if (Button = mbLeft) and (PartIndex(PartAt(X, Y)) >= 0) then
    OpenMenu(PartIndex(PartAt(X, Y)));
end;

procedure TW11MenuBar.PartClick(Part: Integer);
begin
end;

function TW11MenuBar.OutsideMove(const ScreenPt: TPoint): Boolean;
var
  Part: Integer;
begin
  Part := PartAt(ScreenToClient(ScreenPt).X, ScreenToClient(ScreenPt).Y);
  Result := (PartIndex(Part) >= 0) and (PartIndex(Part) <> FOpenIndex);
  if Result then
    FSwitchTo := PartIndex(Part);
end;

procedure TW11MenuBar.OpenMenu(I: Integer);
var
  Item: TMenuItem;
  R: TRect;
  E: TW11MenuExit;
begin
  if (I < 0) or (I >= ItemCount) or (FOpenIndex >= 0) then Exit;
  repeat
    Item := ItemAt(I);
    if Item.Count = 0 then
    begin
      Item.Click;
      Exit;
    end;
    R := ItemRect(I);
    R.TopLeft := ClientToScreen(R.TopLeft);
    R.BottomRight := ClientToScreen(R.BottomRight);
    FOpenIndex := I;
    Invalidate;
    try
      W11ShowMenuEx(Item, R, Self, False, FMenu.Images, FOnGetIcon, True, OutsideMove, E);
    finally
      FOpenIndex := -1;
      Invalidate;
    end;
    case E of
      mePrevious: I := (I + ItemCount - 1) mod ItemCount;
      meNext: I := (I + 1) mod ItemCount;
      meSwitch: I := FSwitchTo;
    else
      Exit;
    end;
  until False;
end;

procedure TW11MenuBar.CMDialogChar(var Msg: TCMDialogChar);
var
  I: Integer;
begin
  { Alt and an item's accelerator open its menu }
  if KeyDataToShiftState(Msg.KeyData) = [ssAlt] then
    for I := 0 to ItemCount - 1 do
      if IsAccel(Msg.CharCode, ItemAt(I).Caption) then
      begin
        Msg.Result := 1;
        OpenMenu(I);
        Exit;
      end;
  inherited;
end;

procedure TW11MenuBar.PaintContent(P: TW11Painter);
var
  I: Integer;
  R: TRect;
  C: TW11FrameColors;
  S: TW11State;
begin
  for I := 0 to ItemCount - 1 do
  begin
    R := ItemRect(I);
    S := PartState(MakePart(I, 0));
    if not ItemAt(I).Enabled then S := wsDisabled;
    C := W11ButtonColors(Palette^, bkSubtle, S);
    P.FillRoundRect(R, CornerRadius, C.Fill);
    P.Text(W11Wide(StripHotKey(ItemAt(I).Caption)), R, TextFont(txBody), C.Text, whCenter, wvCenter, []);
  end;
end;
end.
