{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdTreeList;

{ D6 Studio - a tree in the first column of a list view in report style, its values in the other
  columns: a row indented by its level, its state image the glyph that opens and closes it. A click on
  a column's header sorts by it (again: the other way, the header's arrow showing which); a row's
  glyph, Left / Right and + / - open and close it; hints tell what a column holds and what a value is.

  TSdTreeList does it for a list view of a form (its .dfm has the list and its events, which call
  MouseDown, DblClickOpens, KeyDown and ColumnClick here); the model is a descendant's: the nodes are
  objects it knows (ChildCount, Child, ParentOf, Opened), the texts of a row (RowTexts), the order
  (SortTree). The Metrics view's tree of metrics and the Profiler view's routines and call trees are
  such descendants. The rows are made again (Fill) when the list's window is made again: the VCL keeps
  the items over a new window (a view docked or floated) but not their indents. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, ComCtrls, CommCtrl, SdUI, SdIcons;

type
  TSdTreeList = class
  private
    FList: TListView;
    FGlyphs: TImageList;               // the rows' state images: closed, open
    FRoot: TObject;
    FShowRoot: Boolean;
    FSortCol: Integer;                 // -1 none, 0 the names, else a column of values
    FSortDesc: Boolean;
    FGlyphHit: Boolean;                // the last press was on a row's glyph (no double click then)
    procedure ShowSortMark;
    procedure OpenBelow(N: TObject; Opened: Boolean);
  protected
    { the model }
    function ChildCount(Node: TObject): Integer; virtual; abstract;
    function Child(Node: TObject; I: Integer): TObject; virtual; abstract;
    function ParentOf(Node: TObject): TObject; virtual; abstract;
    function Opened(Node: TObject): Boolean; virtual; abstract;
    procedure SetOpened(Node: TObject; Value: Boolean); virtual; abstract;
    { whether the row of Node is shown (a filter; by default every one) }
    function RowShown(Node: TObject): Boolean; virtual;
    { the row of Node: its name, its image (an index of the IDE's icons; -1 none) and the texts of the
      other columns, one each }
    procedure RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings); virtual; abstract;
    { the tree in the order of column Col (0: the names), Desc: the other way }
    procedure SortTree(Col: Integer; Desc: Boolean); virtual; abstract;
    { what column Col (1 on) holds, and the hint of the value of Node in it ('' none) }
    function ColumnHint(Col: Integer): string; virtual;
    function CellHint(Node: TObject; Col: Integer): string; virtual;
  public
    constructor Create(AList: TListView);
    destructor Destroy; override;
    { the columns after the first one (Name), right-aligned }
    procedure SetColumns(const Captions: array of string);
    { the tree shown (nil: none), sorted as the header says; Root's row first when ShowRoot }
    procedure SetRoot(Root: TObject);
    { the rows again, the chosen one kept }
    procedure Fill;
    { the texts of the rows shown made new, the rows themselves kept (values that change while they are shown):
      only a text that changed is set }
    procedure Refresh;
    procedure Clear;
    { every row below the root opened or closed }
    procedure OpenAll(Value: Boolean);
    procedure Toggle(Node: TObject);
    function NodeAt(Item: TListItem): TObject;
    function Selected: TObject;
    { the hint of a point of the list (client coordinates): a column's header or a value; False none }
    function HintAt(P: TPoint; out Text: string; out Area: TRect): Boolean;
    { the list's events }
    procedure MouseDown(Button: TMouseButton; X, Y: Integer);
    { a double click: True when it opens the row's code - it was not on a glyph }
    function DblClickOpens: Boolean;
    { Left, Right, + and -: True (Key 0) when the key was the tree's }
    function KeyDown(var Key: Word): Boolean;
    procedure ColumnClick(Column: TListColumn);
    property List: TListView read FList;
    property Root: TObject read FRoot;
    property ShowRoot: Boolean read FShowRoot write FShowRoot;
    property SortColumn: Integer read FSortCol;
    property SortDesc: Boolean read FSortDesc;
  end;

implementation

const
  ValueColumnPad = 28;                 // a column of values: its widest text and the sort mark's room

type
  { the list's hints, and its rows again when its window is made again }
  TTreeListHook = class(TUIWindowHook)
  private
    FTree: TSdTreeList;
  protected
    procedure Hook(var Message: TMessage); override;
  end;

var
  RefillMessage: UINT;

procedure TTreeListHook.Hook(var Message: TMessage);
var
  Text: string;
  Area: TRect;
begin
  if FTree = nil then
  begin
    FOldProc(Message);
    Exit;
  end;
  if Message.Msg = WM_CREATE then
  begin
    FOldProc(Message);
    { the items come back after the window is made: the rows again once they are there }
    PostMessage(FControl.Handle, RefillMessage, 0, 0);
    Exit;
  end;
  if (Message.Msg = RefillMessage) and (RefillMessage <> 0) then
  begin
    FTree.Fill;
    Exit;
  end;
  if Message.Msg = CM_HINTSHOW then
    with TCMHintShow(Message).HintInfo^ do
    begin
      if FTree.HintAt(CursorPos, Text, Area) then
      begin
        HintStr := Text;
        CursorRect := Area;
        Message.Result := 0;
      end
      else
        Message.Result := 1;
      Exit;
    end;
  FOldProc(Message);
end;

{ TSdTreeList }

constructor TSdTreeList.Create(AList: TListView);

  procedure AddGlyph(Icon: TSdIcon);
  var
    H: HICON;
  begin
    H := ImageList_GetIcon(IconList.Handle, IconIndex(Icon), ILD_NORMAL);
    ImageList_AddIcon(FGlyphs.Handle, H);
    DestroyIcon(H);
  end;

begin
  inherited Create;
  FList := AList;
  FShowRoot := True;
  FSortCol := -1;
  FList.SmallImages := IconList;
  { the glyphs of a row with children, closed and open: IconList's images, their alpha kept }
  FGlyphs := TImageList.Create(nil);
  FGlyphs.Handle := ImageList_Create(16, 16, ILC_COLOR32, 2, 0);
  AddGlyph(iiNodeCollapsed);
  AddGlyph(iiNodeExpanded);
  FList.StateImages := FGlyphs;
  TTreeListHook.Create(FList, True).FTree := Self;
  FList.ShowHint := True;
  FList.Hint := ' ';
end;

destructor TSdTreeList.Destroy;
var
  H: TUIWindowHook;
begin
  { the list's hook stays with the list; it calls no tree any more }
  H := UIFindHook(FList, TTreeListHook);
  if H <> nil then TTreeListHook(H).FTree := nil;
  if FList.StateImages = FGlyphs then FList.StateImages := nil;
  FGlyphs.Free;
  inherited Destroy;
end;

function TSdTreeList.RowShown(Node: TObject): Boolean;
begin
  Result := True;
end;

function TSdTreeList.ColumnHint(Col: Integer): string;
begin
  Result := '';
end;

function TSdTreeList.CellHint(Node: TObject; Col: Integer): string;
begin
  Result := '';
end;

procedure TSdTreeList.SetColumns(const Captions: array of string);
var
  C: TListColumn;
  I: Integer;
begin
  FList.Columns.BeginUpdate;
  try
    if FList.Columns.Count = 0 then
    begin
      C := FList.Columns.Add;
      C.Caption := 'Name';
      C.Width := 280;
    end;
    while FList.Columns.Count > Length(Captions) + 1 do FList.Columns.Delete(FList.Columns.Count - 1);
    while FList.Columns.Count < Length(Captions) + 1 do
    begin
      C := FList.Columns.Add;
      C.Alignment := taRightJustify;
    end;
    for I := 0 to High(Captions) do FList.Columns[I + 1].Caption := Captions[I];
  finally
    FList.Columns.EndUpdate;
  end;
  if FSortCol > Length(Captions) then FSortCol := -1;
end;

function TSdTreeList.NodeAt(Item: TListItem): TObject;
begin
  if Item = nil then Result := nil else Result := TObject(Item.Data);
end;

function TSdTreeList.Selected: TObject;
begin
  Result := NodeAt(FList.Selected);
end;

procedure TSdTreeList.Fill;
var
  Keep: TObject;
  Widths: array of Integer;
  Cells: TStringList;
  DC: HDC;
  OldFont: HGDIOBJ;
  I: Integer;

  procedure AddRow(N: TObject; Depth: Integer);
  var
    It: TListItem;
    K, W, Image: Integer;
    Caption: string;
  begin
    if not RowShown(N) then Exit;
    Caption := '';
    Image := -1;
    Cells.Clear;
    RowTexts(N, Caption, Image, Cells);
    It := FList.Items.Add;
    It.Caption := Caption;
    It.Data := N;
    It.ImageIndex := Image;
    It.Indent := Depth;
    if ChildCount(N) = 0 then It.StateIndex := -1
    else if Opened(N) then It.StateIndex := 1
    else It.StateIndex := 0;
    for K := 0 to Cells.Count - 1 do
    begin
      It.SubItems.Add(Cells[K]);
      if K <= High(Widths) then
      begin
        W := UITextWidth(DC, Cells[K]);
        if W > Widths[K] then Widths[K] := W;
      end;
    end;
    if N = Keep then UIChooseItem(It, False);
    if Opened(N) then
      for K := 0 to ChildCount(N) - 1 do AddRow(Child(N, K), Depth + 1);
  end;

begin
  Keep := Selected;
  SetLength(Widths, FList.Columns.Count - 1);
  Cells := TStringList.Create;
  DC := GetDC(0);
  OldFont := SelectObject(DC, FList.Font.Handle);
  try
    for I := 0 to High(Widths) do Widths[I] := UITextWidth(DC, FList.Columns[I + 1].Caption);
    FList.Items.BeginUpdate;
    try
      FList.Items.Clear;
      if FRoot <> nil then
        if FShowRoot then AddRow(FRoot, 0)
        else
          for I := 0 to ChildCount(FRoot) - 1 do AddRow(Child(FRoot, I), 0);
    finally
      FList.Items.EndUpdate;
    end;
  finally
    SelectObject(DC, OldFont);
    ReleaseDC(0, DC);
    Cells.Free;
  end;
  { the columns of values as wide as their widest text, the sort mark's room included }
  for I := 0 to High(Widths) do FList.Columns[I + 1].Width := Widths[I] + ValueColumnPad;
  ShowSortMark;
  if FList.Selected <> nil then FList.Selected.MakeVisible(False);
end;

procedure TSdTreeList.Refresh;
var
  Cells: TStringList;
  It: TListItem;
  I, K, Image, W: Integer;
  Caption: string;
  DC: HDC;
  OldFont: HGDIOBJ;
begin
  Cells := TStringList.Create;
  DC := GetDC(0);
  OldFont := SelectObject(DC, FList.Font.Handle);
  try
    for I := 0 to FList.Items.Count - 1 do
    begin
      It := FList.Items[I];
      Caption := '';
      Image := -1;
      Cells.Clear;
      RowTexts(It.Data, Caption, Image, Cells);
      if It.Caption <> Caption then It.Caption := Caption;
      if It.ImageIndex <> Image then It.ImageIndex := Image;
      for K := 0 to Cells.Count - 1 do
      begin
        if K >= It.SubItems.Count then It.SubItems.Add(Cells[K])
        else if It.SubItems[K] = Cells[K] then Continue
        else It.SubItems[K] := Cells[K];
        { a value wider than its column widens it, as Fill would }
        if K + 1 < FList.Columns.Count then
        begin
          W := UITextWidth(DC, Cells[K]) + ValueColumnPad;
          if W > FList.Columns[K + 1].Width then FList.Columns[K + 1].Width := W;
        end;
      end;
    end;
  finally
    SelectObject(DC, OldFont);
    ReleaseDC(0, DC);
    Cells.Free;
  end;
end;

procedure TSdTreeList.SetRoot(Root: TObject);
begin
  FRoot := Root;
  if FRoot <> nil then
  begin
    SetOpened(FRoot, True);
    if FSortCol >= 0 then SortTree(FSortCol, FSortDesc);
  end;
  Fill;
end;

procedure TSdTreeList.Clear;
begin
  SetRoot(nil);
end;

{ the header's arrow on the sorted column (Common Controls 6) }
procedure TSdTreeList.ShowSortMark;
const
  HDF_SORTDOWN = $0200;
  HDF_SORTUP = $0400;
var
  H: HWND;
  I: Integer;
  Item: THDItem;
begin
  if not FList.HandleAllocated then Exit;
  H := ListView_GetHeader(FList.Handle);
  if H = 0 then Exit;
  for I := 0 to Header_GetItemCount(H) - 1 do
  begin
    FillChar(Item, SizeOf(Item), 0);
    Item.Mask := HDI_FORMAT;
    if not Header_GetItem(H, I, Item) then Continue;
    Item.fmt := Item.fmt and not (HDF_SORTUP or HDF_SORTDOWN);
    if I = FSortCol then
      if FSortDesc then Item.fmt := Item.fmt or HDF_SORTDOWN else Item.fmt := Item.fmt or HDF_SORTUP;
    Header_SetItem(H, I, Item);
  end;
end;

{ --- opening and closing rows --- }

procedure TSdTreeList.OpenBelow(N: TObject; Opened: Boolean);
var
  I: Integer;
begin
  SetOpened(N, Opened);
  for I := 0 to ChildCount(N) - 1 do OpenBelow(Child(N, I), Opened);
end;

procedure TSdTreeList.OpenAll(Value: Boolean);
begin
  if FRoot = nil then Exit;
  OpenBelow(FRoot, Value);
  SetOpened(FRoot, True);
  Fill;
end;

procedure TSdTreeList.Toggle(Node: TObject);
begin
  if (Node = nil) or (ChildCount(Node) = 0) then Exit;
  SetOpened(Node, not Opened(Node));
  Fill;
end;

{ --- the list's events --- }

procedure TSdTreeList.MouseDown(Button: TMouseButton; X, Y: Integer);
var
  It: TListItem;
begin
  FGlyphHit := False;
  if Button <> mbLeft then Exit;
  It := FList.GetItemAt(X, Y);
  if It = nil then Exit;
  if htOnStateIcon in FList.GetHitTestInfoAt(X, Y) then
  begin
    FGlyphHit := True;
    Toggle(NodeAt(It));
  end;
end;

function TSdTreeList.DblClickOpens: Boolean;
begin
  Result := not FGlyphHit;
  FGlyphHit := False;
end;

function TSdTreeList.KeyDown(var Key: Word): Boolean;
var
  N, P: TObject;
  I: Integer;
begin
  Result := False;
  N := Selected;
  case Key of
    VK_RIGHT, VK_ADD:
      if (N <> nil) and (ChildCount(N) > 0) then
      begin
        if not Opened(N) then Toggle(N)
        else if (Key = VK_RIGHT) and (FList.Selected.Index + 1 < FList.Items.Count) then
          UIChooseItem(FList.Items[FList.Selected.Index + 1]);
      end;
    VK_LEFT, VK_SUBTRACT:
      if N <> nil then
        if (ChildCount(N) > 0) and Opened(N) then Toggle(N)
        else if Key = VK_LEFT then
        begin
          P := ParentOf(N);
          if P <> nil then
            for I := 0 to FList.Items.Count - 1 do
              if NodeAt(FList.Items[I]) = P then
              begin
                UIChooseItem(FList.Items[I]);
                Break;
              end;
        end;
  else
    Exit;
  end;
  Key := 0;
  Result := True;
end;

{ a column's header: the rows sorted by it, the names A to Z first, the values highest first; again
  the other way }
procedure TSdTreeList.ColumnClick(Column: TListColumn);
begin
  if FRoot = nil then Exit;
  if Column.Index = FSortCol then FSortDesc := not FSortDesc
  else
  begin
    FSortCol := Column.Index;
    FSortDesc := Column.Index > 0;
  end;
  SortTree(FSortCol, FSortDesc);
  Fill;
end;

function TSdTreeList.HintAt(P: TPoint; out Text: string; out Area: TRect): Boolean;
var
  H: HWND;
  HR: TRect;
  I, Col: Integer;
  Info: TLVHitTestInfo;
  N: TObject;
begin
  Result := False;
  Text := '';
  if not FList.HandleAllocated then Exit;
  { a column's header: what it holds }
  H := ListView_GetHeader(FList.Handle);
  if (H <> 0) and IsWindowVisible(H) then
  begin
    GetWindowRect(H, HR);
    HR.TopLeft := FList.ScreenToClient(HR.TopLeft);
    HR.BottomRight := FList.ScreenToClient(HR.BottomRight);
    if PtInRect(HR, P) then
    begin
      for I := 1 to Header_GetItemCount(H) - 1 do
      begin
        Header_GetItemRect(H, I, @Area);
        OffsetRect(Area, HR.Left, HR.Top);
        if PtInRect(Area, P) then
        begin
          Text := ColumnHint(I);
          Result := Text <> '';
          Exit;
        end;
      end;
      Exit;
    end;
  end;
  { a value }
  FillChar(Info, SizeOf(Info), 0);
  Info.pt := P;
  if ListView_SubItemHitTest(FList.Handle, @Info) < 0 then Exit;
  Col := Info.iSubItem;
  if (Info.iItem < 0) or (Col < 1) then Exit;
  N := NodeAt(FList.Items[Info.iItem]);
  if N = nil then Exit;
  Text := CellHint(N, Col);
  if Text = '' then Exit;
  ListView_GetSubItemRect(FList.Handle, Info.iItem, Col, LVIR_BOUNDS, @Area);
  Result := True;
end;

initialization
  RefillMessage := RegisterWindowMessage('D6Studio.TreeListRefill');
end.
