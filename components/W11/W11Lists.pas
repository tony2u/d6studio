{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Lists;

{ Lists that drop down: TW11PopupList, TW11CustomDropDownField and TW11ComboBox.

  TW11PopupList is the flyout of Windows 11 with a list of items (text, glyph or
  image, check marks, shortcut text, sub-menu chevrons, separators): rounded corners, a shadow, the selected item marked by an accent
  pill. It does not take the focus: its owner keeps it and passes the keys on
  (MoveHot, ChooseHot, CloseUp), and it captures the mouse while it is open, so
  a click elsewhere closes it. TW11ComboBox drops one down; so does
  TW11CommandBar for the commands that do not fit (W11Navigation). A control of
  one's own can use it the same way: fill it with AddItem, show it with Popup,
  and handle OnSelect. The menus (W11Menus) derive from it.

  TW11CustomDropDownField is a field that drops a flyout: the combo box, the
  date and time pickers (W11Pickers) and a picker of one's own derive from it. }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, ImgList, W11Paint, W11Theme, W11Visuals,
  W11Controls;

type
  PW11PopupItem = ^TW11PopupItem;
  TW11PopupItem = record
    Text: WideString;
    Icon: TW11Icon;          { a glyph, or 0 }
    ImageIndex: Integer;     { an image of the list's Images, or -1 }
    Enabled: Boolean;
    Separator: Boolean;
    Checked: Boolean;        { a check mark (a dot when RadioItem) in the check column }
    RadioItem: Boolean;
    ShortCut: WideString;    { the key, at the right }
    HasSubmenu: Boolean;     { a chevron at the right }
    Data: Integer;
  end;

  TW11PopupSelectEvent = procedure(Sender: TObject; Index: Integer) of object;

  { A flyout with a list of items: text, glyph or image, check mark, shortcut
    text, sub-menu chevron, separators; the selected item marked by an accent
    pill. Its owner passes the keys on (MoveHot, ChooseHot, CloseUp). The
    combo box's list; the menus derive from it (W11Menus). }
  TW11PopupList = class(TW11PopupWindow)
  private
    FItems: array of TW11PopupItem;
    FSelected: Integer;
    FHot: Integer;
    FTopIndex: Integer;
    FMaxVisible: Integer;
    FRowHeight: Integer;
    FImages: TCustomImageList;
    FOnSelect: TW11PopupSelectEvent;
    function GetCount: Integer;
    function GetItem(Index: Integer): TW11PopupItem;
  protected
    procedure PaintContent(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    procedure HotPartChanged(OldPart, NewPart: Integer); override;
    { An item's height (a separator's is smaller). }
    function ItemHeight(Index: Integer): Integer; virtual;
    { An item's rectangle in the client area (scrolled by the top index). }
    function ItemRect(Index: Integer): TRect;
    { Draws one item. }
    procedure PaintItem(P: TW11Painter; Index: Integer; const R: TRect); virtual;
    { The font item Index's text is drawn in (the body text's by default; a font list's: the font it
      names). }
    function ItemFont(Index: Integer): TW11FontSpec; virtual;
    { The hot item changed (mouse or keys). }
    procedure HotChanged; virtual;
    { True when an item has a check mark / a glyph or image: the columns show. }
    function HasCheckColumn: Boolean;
    function HasIconColumn: Boolean;
    function VisibleCount: Integer;
    procedure ScrollTo(Index: Integer);
    procedure SetHot(Index: Integer);
  public
    constructor Create(AOwner: TComponent); override;
    procedure Clear;
    function AddItem(const Text: WideString; Icon: TW11Icon = icoNone; Data: Integer = 0;
      Enabled: Boolean = True): Integer;
    procedure AddSeparator;
    procedure DeleteItem(Index: Integer);
    { Marks item Index as the selected one, makes it hot and scrolls to it (before showing the list
      without Popup). }
    procedure Select(Index: Integer);
    { The width the items need, the height of the visible ones. }
    function ContentWidth: Integer; virtual;
    function ContentHeight: Integer;
    { The item to set its other fields (Checked, ShortCut ...) after AddItem. }
    function ItemPtr(Index: Integer): PW11PopupItem;
    { Shows the list under (or over) Anchor, a rectangle of the screen, at
      least MinWidth wide, the item Selected marked and hot. }
    procedure Popup(const Anchor: TRect; MinWidth, Selected: Integer);
    { The hot item moves by Delta (the arrow keys), skipping separators. }
    procedure MoveHot(Delta: Integer);
    { Chooses the hot item: OnSelect, then closes. }
    procedure ChooseHot; virtual;
    procedure Scroll(Lines: Integer);
    property Count: Integer read GetCount;
    property Items[Index: Integer]: TW11PopupItem read GetItem;
    property HotIndex: Integer read FHot;
    { Images for the items' ImageIndex. }
    property Images: TCustomImageList read FImages write FImages;
    { The most items shown at once; the rest scroll (wheel, keys). }
    property MaxVisible: Integer read FMaxVisible write FMaxVisible;
    { An item's height at 96 DPI: 36 (lists), 32 (menus). }
    property RowHeight: Integer read FRowHeight write FRowHeight;
    property OnSelect: TW11PopupSelectEvent read FOnSelect write FOnSelect;
  end;

  { A field that drops a flyout: the frame of a standard button with the value
    at the left and a glyph at the right, an optional Header; a click, Alt+Down,
    F4, Space or Enter open the flyout, and while it is open the keys and the
    wheel go to it (FlyoutKeyDown, FlyoutWheel); it closes when the field loses
    the focus. The base of the combo box, the date picker and the time picker -
    and of a picker of one's own (a colour picker, a font picker): make the
    flyout (CreateFlyout), fill it (PrepareFlyout), give its size (FlyoutSize)
    and draw the value (PaintFieldContent, with PaintFieldText). }
  TW11CustomDropDownField = class(TW11HeaderedControl)
  private
    FFlyout: TW11PopupWindow;
    FPlaceholderText: string;
    procedure SetPlaceholderText(const Value: string);
    procedure FlyoutClosed(Sender: TObject);
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure WMKillFocus(var Msg: TWMKillFocus); message WM_KILLFOCUS;
  protected
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure PaintContent(P: TW11Painter); override;
    function FocusRect: TRect; override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    function PartState(Part: Integer): TW11State; override;

    { ---- for descendants ---- }

    { Makes the flyout (owned by the field). }
    function CreateFlyout: TW11PopupWindow; virtual; abstract;
    { Fills the flyout before it shows. }
    procedure PrepareFlyout(AFlyout: TW11PopupWindow); virtual;
    { The flyout's size in pixels. }
    function FlyoutSize: TSize; virtual; abstract;
    { Where the flyout's top left corner goes for the field's screen rectangle
      Anchor: under the field, or over it when it does not fit below. }
    function FlyoutOrigin(const Anchor: TRect; const Size: TSize): TPoint; virtual;
    { Draws the field's value (or the placeholder) in R. }
    procedure PaintFieldContent(P: TW11Painter; const R: TRect); virtual; abstract;
    { The glyph at the field's right; icoNone for none. }
    function FieldGlyph: TW11Icon; virtual;
    { A key while the flyout is open (Esc closes it by default). }
    procedure FlyoutKeyDown(var Key: Word; Shift: TShiftState); virtual;
    { The wheel while the flyout is open, at MousePos of the screen. }
    procedure FlyoutWheel(WheelDelta: Integer; MousePos: TPoint); virtual;
    { A key while the flyout is closed, after the keys that open it. }
    procedure FieldKeyDown(var Key: Word; Shift: TShiftState); virtual;
    { Draws a field text in R: Text, or PlaceholderText in the secondary colour. }
    procedure PaintFieldText(P: TW11Painter; const R: TRect; const Text: WideString);
    function IsPlaceholderStored: Boolean; virtual;
    { The flyout, made on first use. }
    function Flyout: TW11PopupWindow;
    property PlaceholderText: string read FPlaceholderText write SetPlaceholderText stored IsPlaceholderStored;
  public
    constructor Create(AOwner: TComponent); override;
    procedure DropDown;
    procedure CloseUp;
    function DroppedDown: Boolean;
  end;

  { WinUI's ComboBox: Items, one chosen (ItemIndex), shown in a flyout list. }
  TW11ComboBox = class(TW11CustomDropDownField)
  private
    FItems: TStrings;
    FItemIndex: Integer;
    FDropDownCount: Integer;
    FOnChange: TNotifyEvent;
    procedure SetItems(Value: TStrings);
    procedure SetItemIndex(Value: Integer);
    procedure ItemsChanged(Sender: TObject);
    procedure PopupSelect(Sender: TObject; Index: Integer);
  protected
    function CreateFlyout: TW11PopupWindow; override;
    procedure PrepareFlyout(AFlyout: TW11PopupWindow); override;
    function FlyoutSize: TSize; override;
    procedure PaintFieldContent(P: TW11Painter; const R: TRect); override;
    procedure FlyoutKeyDown(var Key: Word; Shift: TShiftState); override;
    procedure FlyoutWheel(WheelDelta: Integer; MousePos: TPoint); override;
    procedure FieldKeyDown(var Key: Word; Shift: TShiftState); override;
    { The item index changed: OnChange. }
    procedure Change; virtual;
    { Fills the flyout list from Items; override to give items icons. }
    procedure FillPopup(List: TW11PopupList); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { The text of the selected item, '' when none. }
    function Text: string;
  published
    property DropDownCount: Integer read FDropDownCount write FDropDownCount default 15;
    property Header;
    property ItemIndex: Integer read FItemIndex write SetItemIndex default -1;
    property Items: TStrings read FItems write SetItems;
    property PlaceholderText;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnKeyDown;
  end;
implementation

uses W11Compat;


{ ---- TW11PopupList ---- }

constructor TW11PopupList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSelected := -1;
  FHot := -1;
  FMaxVisible := 15;
  FRowHeight := 36;
end;

function TW11PopupList.GetCount: Integer;
begin
  Result := Length(FItems);
end;

function TW11PopupList.GetItem(Index: Integer): TW11PopupItem;
begin
  Result := FItems[Index];
end;

procedure TW11PopupList.DeleteItem(Index: Integer);
var
  I: Integer;
begin
  if (Index < 0) or (Index >= Count) then Exit;
  for I := Index to Count - 2 do
    FItems[I] := FItems[I + 1];
  SetLength(FItems, Count - 1);
end;

function TW11PopupList.ItemPtr(Index: Integer): PW11PopupItem;
begin
  Result := @FItems[Index];
end;

procedure TW11PopupList.Clear;
begin
  FItems := nil;
  FTopIndex := 0;
  FHot := -1;
end;

function TW11PopupList.AddItem(const Text: WideString; Icon: TW11Icon; Data: Integer;
  Enabled: Boolean): Integer;
begin
  Result := Length(FItems);
  SetLength(FItems, Result + 1);
  FillChar(FItems[Result], SizeOf(TW11PopupItem), 0);
  FItems[Result].Text := Text;
  FItems[Result].Icon := Icon;
  FItems[Result].ImageIndex := -1;
  FItems[Result].Data := Data;
  FItems[Result].Enabled := Enabled;
end;

procedure TW11PopupList.AddSeparator;
var
  N: Integer;
begin
  N := AddItem('', icoNone, 0, False);
  FItems[N].Separator := True;
end;

function TW11PopupList.ItemHeight(Index: Integer): Integer;
begin
  if FItems[Index].Separator then
    Result := Scale(9)
  else
    Result := Scale(FRowHeight);
end;

function TW11PopupList.VisibleCount: Integer;
begin
  Result := Count - FTopIndex;
  if Result > FMaxVisible then Result := FMaxVisible;
end;

function TW11PopupList.ItemRect(Index: Integer): TRect;
var
  I, Y: Integer;
begin
  Y := Scale(2);
  for I := FTopIndex to Index - 1 do
    Inc(Y, ItemHeight(I));
  Result := Rect(0, Y, ClientWidth, Y + ItemHeight(Index));
end;

function TW11PopupList.HasCheckColumn: Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to Count - 1 do
    if FItems[I].Checked or FItems[I].RadioItem then Exit;
  Result := False;
end;

function TW11PopupList.HasIconColumn: Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to Count - 1 do
    if (FItems[I].Icon <> 0) or ((FImages <> nil) and (FItems[I].ImageIndex >= 0)) then Exit;
  Result := False;
end;

function TW11PopupList.ContentWidth: Integer;
var
  I, W, Extra: Integer;
  F: TW11FontSpec;
begin
  F := TextFont(txBody);
  Extra := Scale(40);
  if HasCheckColumn then Inc(Extra, Scale(28));
  if HasIconColumn then Inc(Extra, Scale(28));
  Result := 0;
  for I := 0 to Count - 1 do
  begin
    W := W11TextExtent(FItems[I].Text, F).cx + Extra;
    if FItems[I].ShortCut <> '' then
      Inc(W, W11TextExtent(FItems[I].ShortCut, TextFont(txCaption)).cx + Scale(24));
    if FItems[I].HasSubmenu then
      Inc(W, Scale(24));
    if W > Result then Result := W;
  end;
end;

function TW11PopupList.ContentHeight: Integer;
var
  I: Integer;
begin
  Result := Scale(4);
  for I := FTopIndex to FTopIndex + VisibleCount - 1 do
    Inc(Result, ItemHeight(I));
end;

procedure TW11PopupList.Select(Index: Integer);
begin
  FSelected := Index;
  FHot := Index;
  FTopIndex := 0;
  ScrollTo(Index);
end;

procedure TW11PopupList.Popup(const Anchor: TRect; MinWidth, Selected: Integer);
var
  W: Integer;
begin
  if Count = 0 then Exit;
  if (Parent = nil) and (Owner is TControl) then
    Parent := GetParentForm(TControl(Owner));
  Select(Selected);
  W := ContentWidth;
  if W < MinWidth then W := MinWidth;
  DropDown(Anchor, W, ContentHeight);
end;

procedure TW11PopupList.ScrollTo(Index: Integer);
begin
  if Index < 0 then Exit;
  if Index < FTopIndex then
    FTopIndex := Index
  else if Index >= FTopIndex + FMaxVisible then
    FTopIndex := Index - FMaxVisible + 1;
end;

procedure TW11PopupList.Scroll(Lines: Integer);
var
  Top: Integer;
begin
  Top := FTopIndex + Lines;
  if Top > Count - FMaxVisible then Top := Count - FMaxVisible;
  if Top < 0 then Top := 0;
  if Top = FTopIndex then Exit;
  FTopIndex := Top;
  Invalidate;
end;

procedure TW11PopupList.SetHot(Index: Integer);
begin
  if Index = FHot then Exit;
  FHot := Index;
  ScrollTo(Index);
  Invalidate;
  HotChanged;
end;

procedure TW11PopupList.HotChanged;
begin
end;

procedure TW11PopupList.MoveHot(Delta: Integer);
var
  I: Integer;
begin
  I := FHot;
  repeat
    Inc(I, Delta);
    if (I < 0) or (I >= Count) then Exit;
  until not FItems[I].Separator and FItems[I].Enabled;
  SetHot(I);
end;

procedure TW11PopupList.ChooseHot;
var
  I: Integer;
begin
  I := FHot;
  if (I < 0) or (I >= Count) or FItems[I].Separator or not FItems[I].Enabled then Exit;
  CloseUp;
  if Assigned(FOnSelect) then
    FOnSelect(Self, I);
end;

function TW11PopupList.PartAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  Result := W11NoPart;
  for I := FTopIndex to FTopIndex + VisibleCount - 1 do
    if PtInRect(ItemRect(I), Point(X, Y)) then
    begin
      if not FItems[I].Separator and FItems[I].Enabled then
        Result := MakePart(I, 0);
      Exit;
    end;
end;

procedure TW11PopupList.HotPartChanged(OldPart, NewPart: Integer);
begin
  if NewPart <> W11NoPart then
    SetHot(PartIndex(NewPart));
  inherited HotPartChanged(OldPart, NewPart);
end;

procedure TW11PopupList.PartClick(Part: Integer);
begin
  FHot := PartIndex(Part);
  ChooseHot;
end;

procedure TW11PopupList.PaintContent(P: TW11Painter);
var
  I: Integer;
begin
  for I := FTopIndex to FTopIndex + VisibleCount - 1 do
    PaintItem(P, I, ItemRect(I));
end;

procedure TW11PopupList.PaintItem(P: TW11Painter; Index: Integer; const R: TRect);
var
  Pal: PW11Palette;
  B: TRect;
  X, Right, CY: Integer;
  S: TW11State;
  Color: TW11Color;
  Item: PW11PopupItem;
begin
  Pal := Palette;
  Item := @FItems[Index];
  if Item.Separator then
  begin
    P.Line(R.Left, (R.Top + R.Bottom) / 2, R.Right, (R.Top + R.Bottom) / 2, 1, Pal.Divider);
    Exit;
  end;
  B := Rect(R.Left + Scale(4), R.Top + Scale(2), R.Right - Scale(4), R.Bottom - Scale(2));
  CY := (B.Top + B.Bottom) div 2;
  if not Item.Enabled then
    S := wsDisabled
  else if (Index = FHot) and (PartState(MakePart(Index, 0)) = wsPressed) then
    S := wsPressed
  else if Index = FHot then
    S := wsHover
  else
    S := wsRest;
  if (S = wsRest) and (Index = FSelected) then
    P.FillRoundRect(B, ScaleF(4), Pal.SubtleFillSecondary)
  else
    P.FillRoundRect(B, ScaleF(4), W11ButtonColors(Pal^, bkSubtle, S).Fill);
  if Index = FSelected then
    W11DrawPill(P, B.Left + ScaleF(1.5), CY, True, Pal.Accent, Dpi);
  Color := W11TextColor(Pal^, S);
  X := B.Left + Scale(12);
  if HasCheckColumn then
  begin
    if Item.Checked and Item.RadioItem then
      P.FillEllipseF(X + ScaleF(8), CY, ScaleF(3), Color)
    else if Item.Checked then
      W11DrawCheckMark(P, Rect(X, CY - Scale(8), X + Scale(16), CY + Scale(8)), ScaleF(1.5), 1, Color);
    Inc(X, Scale(28));
  end;
  if HasIconColumn then
  begin
    if Item.Icon <> 0 then
      P.Glyph(Item.Icon, Rect(X, B.Top, X + Scale(16), B.Bottom), Scale(16), Color)
    else if (FImages <> nil) and (Item.ImageIndex >= 0) then
      P.DrawImage(FImages, Item.ImageIndex, X + (Scale(16) - FImages.Width) div 2,
        CY - FImages.Height div 2, Item.Enabled);
    Inc(X, Scale(28));
  end;
  Right := B.Right - Scale(8);
  if Item.HasSubmenu then
  begin
    P.Glyph(icoChevronRight, Rect(Right - Scale(16), B.Top, Right, B.Bottom), Scale(12), Pal.TextSecondary);
    Dec(Right, Scale(24));
  end;
  if Item.ShortCut <> '' then
  begin
    P.Text(Item.ShortCut, Rect(X, B.Top, Right, B.Bottom), TextFont(txCaption), Pal.TextSecondary, whRight,
      wvCenter, []);
    Dec(Right, W11TextExtent(Item.ShortCut, TextFont(txCaption)).cx + Scale(24));
  end;
  P.Text(Item.Text, Rect(X, B.Top, Right, B.Bottom), ItemFont(Index), Color, whLeft, wvCenter, [wtEllipsis]);
end;

function TW11PopupList.ItemFont(Index: Integer): TW11FontSpec;
begin
  Result := TextFont(txBody);
end;

{ ---- TW11CustomDropDownField ---- }

constructor TW11CustomDropDownField.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 200;
  Height := 32;
  TabStop := True;
end;

function TW11CustomDropDownField.Flyout: TW11PopupWindow;
begin
  if FFlyout = nil then
  begin
    FFlyout := CreateFlyout;
    FFlyout.Parent := GetParentForm(Self);
    FFlyout.OnClose := FlyoutClosed;
  end;
  Result := FFlyout;
end;

function TW11CustomDropDownField.DroppedDown: Boolean;
begin
  Result := (FFlyout <> nil) and FFlyout.Open;
end;

procedure TW11CustomDropDownField.PrepareFlyout(AFlyout: TW11PopupWindow);
begin
end;

function TW11CustomDropDownField.FlyoutOrigin(const Anchor: TRect; const Size: TSize): TPoint;
begin
  Result := DropDownListPos(Anchor, Anchor.Left, Size.cx, Size.cy);
end;

procedure TW11CustomDropDownField.DropDown;
var
  F, A: TRect;
  S: TSize;
  Pt: TPoint;
begin
  if DroppedDown or (csDesigning in ComponentState) then Exit;
  PrepareFlyout(Flyout);
  S := FlyoutSize;
  F := FieldRect;
  A.TopLeft := ClientToScreen(F.TopLeft);
  A.BottomRight := ClientToScreen(F.BottomRight);
  Pt := FlyoutOrigin(A, S);
  FFlyout.ShowAt(Pt.X, Pt.Y, S.cx, S.cy);
  Invalidate;
end;

procedure TW11CustomDropDownField.CloseUp;
begin
  if DroppedDown then
    FFlyout.CloseUp;
end;

procedure TW11CustomDropDownField.FlyoutClosed(Sender: TObject);
begin
  Invalidate;
end;

procedure TW11CustomDropDownField.SetPlaceholderText(const Value: string);
begin
  FPlaceholderText := Value;
  Invalidate;
end;

function TW11CustomDropDownField.IsPlaceholderStored: Boolean;
begin
  Result := FPlaceholderText <> '';
end;

function TW11CustomDropDownField.FieldGlyph: TW11Icon;
begin
  Result := icoChevronDown;
end;

procedure TW11CustomDropDownField.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  Msg.Result := Msg.Result or DLGC_WANTARROWS;
  if DroppedDown then
    Msg.Result := Msg.Result or DLGC_WANTALLKEYS;
end;

procedure TW11CustomDropDownField.WMKillFocus(var Msg: TWMKillFocus);
begin
  CloseUp;
  inherited;
end;

procedure TW11CustomDropDownField.FlyoutKeyDown(var Key: Word; Shift: TShiftState);
begin
  if Key in [VK_ESCAPE, VK_F4] then
  begin
    CloseUp;
    Key := 0;
  end;
end;

procedure TW11CustomDropDownField.FlyoutWheel(WheelDelta: Integer; MousePos: TPoint);
begin
end;

procedure TW11CustomDropDownField.FieldKeyDown(var Key: Word; Shift: TShiftState);
begin
end;

procedure TW11CustomDropDownField.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if DroppedDown then
    FlyoutKeyDown(Key, Shift)
  else if (Key in [VK_F4, VK_RETURN, VK_SPACE]) or ((Key = VK_DOWN) and (ssAlt in Shift)) then
  begin
    DropDown;
    Key := 0;
  end
  else
    FieldKeyDown(Key, Shift);
end;

function TW11CustomDropDownField.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
  if not Result and DroppedDown then
  begin
    FlyoutWheel(WheelDelta, MousePos);
    Result := True;
  end;
end;

function TW11CustomDropDownField.FocusRect: TRect;
begin
  Result := FieldRect;
end;

function TW11CustomDropDownField.PartAt(X, Y: Integer): Integer;
begin
  if PtInRect(FieldRect, Point(X, Y)) then
    Result := W11BodyPart
  else
    Result := W11NoPart;
end;

procedure TW11CustomDropDownField.PartClick(Part: Integer);
begin
  if Part = W11BodyPart then
    if DroppedDown then CloseUp else DropDown;
end;

function TW11CustomDropDownField.PartState(Part: Integer): TW11State;
begin
  Result := inherited PartState(Part);
  if (Result <> wsDisabled) and DroppedDown then
    Result := wsPressed;
end;

procedure TW11CustomDropDownField.PaintFieldText(P: TW11Painter; const R: TRect; const Text: WideString);
begin
  if Text = '' then
    P.Text(W11Wide(FPlaceholderText), R, TextFont(txBody), Palette.TextSecondary, whLeft, wvCenter, [wtEllipsis])
  else
    P.Text(Text, R, TextFont(txBody), W11TextColor(Palette^, BodyState), whLeft, wvCenter, [wtEllipsis]);
end;

procedure TW11CustomDropDownField.PaintContent(P: TW11Painter);
var
  F, T: TRect;
begin
  PaintHeader(P);
  F := FieldRect;
  W11DrawFrame(P, F, CornerRadius, W11ButtonColors(Palette^, bkStandard, BodyState));
  T := F;
  Inc(T.Left, Scale(11));
  Dec(T.Right, Scale(8));
  if FieldGlyph <> icoNone then
  begin
    P.Glyph(FieldGlyph, Rect(F.Right - Scale(38), F.Top, F.Right - Scale(8), F.Bottom), Scale(12),
      Palette.TextSecondary);
    T.Right := F.Right - Scale(38);
  end;
  PaintFieldContent(P, T);
end;

{ ---- TW11ComboBox ---- }

constructor TW11ComboBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FItemIndex := -1;
  FDropDownCount := 15;
  FItems := TStringList.Create;
  TStringList(FItems).OnChange := ItemsChanged;
end;

destructor TW11ComboBox.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

procedure TW11ComboBox.SetItems(Value: TStrings);
begin
  FItems.Assign(Value);
end;

procedure TW11ComboBox.ItemsChanged(Sender: TObject);
begin
  if FItemIndex >= FItems.Count then
    FItemIndex := -1;
  Invalidate;
end;

procedure TW11ComboBox.SetItemIndex(Value: Integer);
begin
  if not (csLoading in ComponentState) and ((Value < -1) or (Value >= FItems.Count)) then
    Value := -1;
  if Value = FItemIndex then Exit;
  FItemIndex := Value;
  Invalidate;
  if not (csLoading in ComponentState) then
    Change;
end;

procedure TW11ComboBox.Change;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

function TW11ComboBox.Text: string;
begin
  if (FItemIndex >= 0) and (FItemIndex < FItems.Count) then
    Result := FItems[FItemIndex]
  else
    Result := '';
end;

function TW11ComboBox.CreateFlyout: TW11PopupWindow;
var
  List: TW11PopupList;
begin
  List := TW11PopupList.Create(Self);
  List.OnSelect := PopupSelect;
  Result := List;
end;

procedure TW11ComboBox.FillPopup(List: TW11PopupList);
var
  I: Integer;
begin
  List.Clear;
  for I := 0 to FItems.Count - 1 do
    List.AddItem(W11Wide(FItems[I]));
end;

procedure TW11ComboBox.PrepareFlyout(AFlyout: TW11PopupWindow);
var
  List: TW11PopupList;
begin
  List := TW11PopupList(AFlyout);
  List.MaxVisible := FDropDownCount;
  FillPopup(List);
  List.Select(FItemIndex);
end;

function TW11ComboBox.FlyoutSize: TSize;
var
  List: TW11PopupList;
  F: TRect;
begin
  List := TW11PopupList(Flyout);
  F := FieldRect;
  Result.cx := List.ContentWidth;
  if Result.cx < F.Right - F.Left then Result.cx := F.Right - F.Left;
  Result.cy := List.ContentHeight;
end;

procedure TW11ComboBox.PaintFieldContent(P: TW11Painter; const R: TRect);
begin
  PaintFieldText(P, R, W11Wide(Text));
end;

procedure TW11ComboBox.PopupSelect(Sender: TObject; Index: Integer);
begin
  ItemIndex := Index;
end;

procedure TW11ComboBox.FlyoutKeyDown(var Key: Word; Shift: TShiftState);
var
  List: TW11PopupList;
begin
  List := TW11PopupList(Flyout);
  case Key of
    VK_UP: List.MoveHot(-1);
    VK_DOWN: List.MoveHot(1);
    VK_RETURN, VK_SPACE: List.ChooseHot;
  else
    inherited FlyoutKeyDown(Key, Shift);
    Exit;
  end;
  Key := 0;
end;

procedure TW11ComboBox.FlyoutWheel(WheelDelta: Integer; MousePos: TPoint);
begin
  if WheelDelta > 0 then TW11PopupList(Flyout).Scroll(-1) else TW11PopupList(Flyout).Scroll(1);
end;

procedure TW11ComboBox.FieldKeyDown(var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_UP, VK_LEFT: if FItemIndex > 0 then ItemIndex := FItemIndex - 1;
    VK_DOWN, VK_RIGHT: if FItemIndex < FItems.Count - 1 then ItemIndex := FItemIndex + 1;
    VK_HOME: if FItems.Count > 0 then ItemIndex := 0;
    VK_END: ItemIndex := FItems.Count - 1;
  else
    Exit;
  end;
  Key := 0;
end;
end.
