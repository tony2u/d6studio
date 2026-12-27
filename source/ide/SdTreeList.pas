{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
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
  (SortTree). A view that makes its rows itself has TSdTreeNode for them and TSdNodeTree over them. The Metrics view's tree of metrics and the Profiler view's routines and call trees are
  such descendants.
  The list is virtual (OwnerData): the rows shown are a list of their nodes (Fill walks the open
  branches), and a row's texts are asked of the model only when the list draws it - its hook answers
  the list's LVN_GETDISPINFO from the texts of the row asked for last, kept for one paint (several
  requests of one row: its columns, the custom drawing's events); the VCL's OnData (a TListItem of
  Items[]) gets them without the values' columns (RowCells has those) - so that opening every row of a
  large tree costs the walk, not a row of the list view each. Typing finds a row by its name (OnDataFind).
  A column of values is as wide as the widest text measured in it: Fill and SetRoot set the widths of
  the rows in view, a new tree (SetRoot) beginning from the captions; a row drawn the first time and
  Refresh's values only widen a column narrower than they need, so a width the user gave stays. The rows
  are made again (Fill) when the list's window is made again (a view docked or floated). }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, ComCtrls, CommCtrl, SdUI, SdIcons, SdHash;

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
    FKept: TObject;                    // the row chosen when the list's window went: chosen again in its next one
    FRows: TList;                      // the nodes of the rows, in their order
    FDepths: TList;                    // ... the level of each (an Integer)
    FWidths: array of Integer;         // the columns of values: the width the widest text measured needs
    FWider: array of Boolean;          // ... grown since the widths were last applied
    FMeasured: TPointerSet;            // the nodes whose texts were measured since the widths began
    FWidenPosted: Boolean;             // a row drawn needs a wider column: set after the paint
    FCacheRow: Integer;                // the row whose texts the list asked for last (-1: none) ...
    FCacheNode: TObject;               // ... its node
    FCacheCaption: string;             // ... its texts and image (RowTexts')
    FCacheImage: Integer;
    FCacheCells: TStringList;
    procedure OpenBelow(N: TObject; Opened: Boolean);
    procedure ListData(Sender: TObject; Item: TListItem);
    { the widths from the captions again, no row measured }
    procedure ResetWidths;
    { Node's texts Cells (RowTexts') measured (DC: the list's font selected), Node counted as measured;
      True when a column must widen }
    function MeasureCells(N: TObject; Cells: TStrings; DC: HDC): Boolean;
    { the columns of values as wide as FWidths says - Grow: only those a wider value was measured in since, when
      they are narrower (a width the user gave stays otherwise) }
    procedure ApplyWidths(Grow: Boolean);
    { the rows in view measured now, then ApplyWidths(Grow) }
    procedure MeasureInView(Grow: Boolean);
    { the name of row Index (typing to find a row) }
    function RowCaption(List: TListView; Index: Integer): string;
    procedure ListDataFind(Sender: TObject; Find: TItemFind; const FindString: string; const FindPosition: TPoint;
      FindData: Pointer; StartIndex: Integer; Direction: TSearchDirection; Wrap: Boolean; var Index: Integer);
    { the texts of row Index in the cache, which a paint begins anew (measured the first time, a wider column
      after the paint); False: no such row }
    function FetchRow(Index: Integer): Boolean;
    { the list's LVN_GETDISPINFO for a row: its texts, image, glyph and level }
    procedure DispInfo(var Item: TLVItem);
    { Node's glyph: -1 none (no children), 0 closed, 1 open }
    function GlyphOf(Node: TObject): Integer;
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
    { the name of Node's row alone (typing finds a row by it): RowTexts' caption by default - a descendant that
      has it for less gives it here (and RowTexts takes it from here) }
    function RowName(Node: TObject): string; virtual;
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
      drawn again, a wider value widening its column }
    procedure Refresh;
    procedure Clear;
    { every row below the root opened or closed }
    procedure OpenAll(Value: Boolean);
    procedure Toggle(Node: TObject);
    function NodeAt(Item: TListItem): TObject;
    { the node of row Index; nil: none }
    function RowNode(Index: Integer): TObject;
    { the row of Node; -1: not shown }
    function RowOf(Node: TObject): Integer;
    { the number of rows, the level of row Index (0 the top), whether it is chosen }
    function RowCount: Integer;
    function RowDepth(Index: Integer): Integer;
    function RowSelected(Index: Integer): Boolean;
    { the texts of row Index as the list shows them: its name, and its values' columns in Cells }
    function RowCells(Index: Integer; Cells: TStrings): string;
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
    { no column sorts the rows (until a click on one): a new root of other columns }
    procedure ClearSort;
    property SortColumn: Integer read FSortCol;
    property SortDesc: Boolean read FSortDesc;
  end;

  { a row of a view that makes its rows itself: its name and image, the rows below it, which it owns }
  TSdTreeNode = class
  private
    FParent: TSdTreeNode;
    FItems: TList;
    function GetItem(Index: Integer): TSdTreeNode;
    { the names of the rows from the top to this one }
    function Path: string;
    procedure AddOpened(Paths: TTextMap);
    procedure OpenThose(Paths: TTextMap);
  public
    Caption: string;
    Image: TSdIcon;
    Opened: Boolean;
    constructor Create(AParent: TSdTreeNode; const ACaption: string; AImage: TSdIcon);
    destructor Destroy; override;
    function Count: Integer;
    { the rows below this one, on every level, in Compare's order }
    procedure Sort(Compare: TListSortCompare);
    { opens the rows below that are open - by their names - below Old (nil: none) }
    procedure TakeOpened(Old: TSdTreeNode);
    property Items[Index: Integer]: TSdTreeNode read GetItem;
    property Parent: TSdTreeNode read FParent;
  end;

  { a tree of such rows: a descendant has their values and their order }
  TSdNodeTree = class(TSdTreeList)
  protected
    function ChildCount(Node: TObject): Integer; override;
    function Child(Node: TObject; I: Integer): TObject; override;
    function ParentOf(Node: TObject): TObject; override;
    function Opened(Node: TObject): Boolean; override;
    procedure SetOpened(Node: TObject; Value: Boolean); override;
    function RowName(Node: TObject): string; override;
    procedure RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings); override;
    { the values of Node's row, one for each column after the first }
    procedure RowValues(Node: TSdTreeNode; Cells: TStrings); virtual; abstract;
  end;

implementation

const
  ValueColumnPad = 28;                 // a column of values: its widest text and the sort mark's room

type
  { the list's hints, its rows again when its window is made again, the columns widened after a paint }
  TTreeListHook = class(TUIWindowHook)
  private
    FTree: TSdTreeList;
  protected
    procedure Hook(var Message: TMessage); override;
  end;

var
  WidenMessage: UINT;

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
  { the items come back after the window is made: the rows again once they are there }
  if UIRefillAfterCreate(Message, FControl, FOldProc, FTree.Fill) then Exit;
  if Message.Msg = WM_DESTROY then FTree.FKept := FTree.Selected;
  if (Message.Msg = WidenMessage) and (WidenMessage <> 0) then
  begin
    FTree.FWidenPosted := False;
    FTree.ApplyWidths(True);
    Exit;
  end;
  { the texts a paint draws are asked for anew: the model may have changed since the last paint }
  if (Message.Msg = WM_PAINT) or (Message.Msg = WM_PRINTCLIENT) then FTree.FCacheRow := -1;
  if (Message.Msg = CN_NOTIFY) and (TWMNotify(Message).NMHdr^.code = LVN_GETDISPINFO) then
  begin
    FTree.DispInfo(PLVDispInfo(TWMNotify(Message).NMHdr)^.item);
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
  FRows := TList.Create;
  FDepths := TList.Create;
  FMeasured := TPointerSet.Create;
  FCacheCells := TStringList.Create;
  FCacheRow := -1;
  FList.OwnerData := True;
  FList.OnData := ListData;
  FList.OnDataFind := ListDataFind;
  UIPlainRows(FList);            // also when the list is made after the main window's controls were prepared
end;

destructor TSdTreeList.Destroy;
var
  H: TUIWindowHook;
begin
  { the list's hook stays with the list; it calls no tree any more }
  H := UIFindHook(FList, TTreeListHook);
  if H <> nil then TTreeListHook(H).FTree := nil;
  if FList.StateImages = FGlyphs then FList.StateImages := nil;
  FList.OnData := nil;
  FList.OnDataFind := nil;
  if FList.HandleAllocated then FList.Items.Count := 0;
  FGlyphs.Free;
  FCacheCells.Free;
  FMeasured.Free;
  FDepths.Free;
  FRows.Free;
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
  if Item = nil then Result := nil else Result := RowNode(Item.Index);
end;

function TSdTreeList.RowNode(Index: Integer): TObject;
begin
  if (Index >= 0) and (Index < FRows.Count) then Result := TObject(FRows[Index]) else Result := nil;
end;

function TSdTreeList.RowOf(Node: TObject): Integer;
begin
  if Node = nil then Result := -1 else Result := FRows.IndexOf(Node);
end;

function TSdTreeList.RowCount: Integer;
begin
  Result := FRows.Count;
end;

function TSdTreeList.RowDepth(Index: Integer): Integer;
begin
  if (Index >= 0) and (Index < FDepths.Count) then Result := Integer(FDepths[Index]) else Result := 0;
end;

function TSdTreeList.RowSelected(Index: Integer): Boolean;
begin
  Result := FList.HandleAllocated and (ListView_GetItemState(FList.Handle, Index, LVIS_SELECTED) <> 0);
end;

function TSdTreeList.RowCells(Index: Integer; Cells: TStrings): string;
begin
  Cells.Clear;
  Result := '';
  FCacheRow := -1;                     // read in code: the texts as the model has them now
  if not FetchRow(Index) then Exit;
  Result := FCacheCaption;
  Cells.Assign(FCacheCells);
end;

function TSdTreeList.GlyphOf(Node: TObject): Integer;
begin
  if ChildCount(Node) = 0 then Result := -1
  else if Opened(Node) then Result := 1
  else Result := 0;
end;

function TSdTreeList.Selected: TObject;
begin
  if FList.HandleAllocated then Result := RowNode(ListView_GetNextItem(FList.Handle, -1, LVNI_SELECTED))
  else Result := nil;
end;

procedure TSdTreeList.Fill;
var
  Keep: TObject;
  I, Sel: Integer;

  procedure AddRow(N: TObject; Depth: Integer);
  var
    K: Integer;
  begin
    if not RowShown(N) then Exit;
    FRows.Add(N);
    FDepths.Add(Pointer(Depth));
    if Opened(N) then
      for K := 0 to ChildCount(N) - 1 do AddRow(Child(N, K), Depth + 1);
  end;

begin
  Keep := Selected;
  if Keep = nil then Keep := FKept;
  FKept := nil;
  FRows.Clear;
  FDepths.Clear;
  FCacheRow := -1;
  if FRoot <> nil then
    if FShowRoot then AddRow(FRoot, 0)
    else
      for I := 0 to ChildCount(FRoot) - 1 do AddRow(Child(FRoot, I), 0);
  if Length(FWidths) <> FList.Columns.Count - 1 then ResetWidths;
  Sel := RowOf(Keep);
  UIFillVirtualList(FList, FRows.Count, Sel);
  { the rows in view measured now: their columns as wide as they need before they are drawn }
  MeasureInView(False);
  UIListSortArrow(FList, FSortCol, not FSortDesc);
  if Sel >= 0 then ListView_EnsureVisible(FList.Handle, Sel, False);
end;

procedure TSdTreeList.MeasureInView(Grow: Boolean);
var
  I, Top, Last: Integer;
begin
  if FList.HandleAllocated then
  begin
    Top := ListView_GetTopIndex(FList.Handle);
    Last := Top + ListView_GetCountPerPage(FList.Handle);
    if Last >= FRows.Count then Last := FRows.Count - 1;
    for I := Top to Last do FetchRow(I);
  end;
  ApplyWidths(Grow);
end;

function TSdTreeList.RowName(Node: TObject): string;
var
  Cells: TStringList;
  Image: Integer;
begin
  Result := '';
  Image := -1;
  Cells := TStringList.Create;
  try
    RowTexts(Node, Result, Image, Cells);
  finally
    Cells.Free;
  end;
end;

function TSdTreeList.RowCaption(List: TListView; Index: Integer): string;
begin
  if RowNode(Index) = nil then Result := '' else Result := RowName(RowNode(Index));
end;

{ typing in the list: the next row whose name begins with what was typed }
procedure TSdTreeList.ListDataFind(Sender: TObject; Find: TItemFind; const FindString: string;
  const FindPosition: TPoint; FindData: Pointer; StartIndex: Integer; Direction: TSearchDirection; Wrap: Boolean;
  var Index: Integer);
begin
  Index := UIFindListRow(FList, FRows.Count, RowCaption, FindString, StartIndex, Wrap);
end;

{ a row of Items[] (the VCL's OnData: the custom drawing's events, a row read in code): its node, name,
  image, level and glyph - not the values' columns, which the list asks of DispInfo }
procedure TSdTreeList.ListData(Sender: TObject; Item: TListItem);
begin
  if not FetchRow(Item.Index) then Exit;
  Item.Caption := FCacheCaption;
  Item.Data := FCacheNode;
  Item.ImageIndex := FCacheImage;
  Item.Indent := RowDepth(Item.Index);
  Item.StateIndex := GlyphOf(FCacheNode);
end;

function TSdTreeList.FetchRow(Index: Integer): Boolean;
var
  N: TObject;
  DC: HDC;
  OldFont: HGDIOBJ;
  Wider: Boolean;
begin
  N := RowNode(Index);
  Result := N <> nil;
  if not Result or ((Index = FCacheRow) and (N = FCacheNode)) then Exit;
  FCacheRow := Index;
  FCacheNode := N;
  FCacheCaption := '';
  FCacheImage := -1;
  FCacheCells.Clear;
  RowTexts(N, FCacheCaption, FCacheImage, FCacheCells);
  if FMeasured.Has(N) then Exit;
  DC := GetDC(0);
  OldFont := SelectObject(DC, FList.Font.Handle);
  try
    Wider := MeasureCells(N, FCacheCells, DC);
  finally
    SelectObject(DC, OldFont);
    ReleaseDC(0, DC);
  end;
  if Wider and not FWidenPosted and FList.HandleAllocated then
  begin
    FWidenPosted := True;
    PostMessage(FList.Handle, WidenMessage, 0, 0);
  end;
end;

procedure TSdTreeList.DispInfo(var Item: TLVItem);
var
  S: string;
begin
  if not FetchRow(Item.iItem) then
  begin
    if (Item.mask and LVIF_TEXT <> 0) and (Item.pszText <> nil) and (Item.cchTextMax > 0) then Item.pszText^ := #0;
    Exit;
  end;
  if (Item.mask and LVIF_TEXT <> 0) and (Item.pszText <> nil) and (Item.cchTextMax > 0) then
  begin
    if Item.iSubItem = 0 then S := FCacheCaption
    else if Item.iSubItem <= FCacheCells.Count then S := FCacheCells[Item.iSubItem - 1]
    else S := '';
    StrPLCopy(Item.pszText, S, Item.cchTextMax - 1);
  end;
  if Item.mask and LVIF_IMAGE <> 0 then
    if Item.iSubItem > 0 then Item.iImage := -1
    else
    begin
      Item.iImage := FCacheImage;
      { the glyph is the row's state image }
      if FList.StateImages <> nil then UIDispStateImage(Item, GlyphOf(FCacheNode));
    end;
  if (Item.mask and LVIF_INDENT <> 0) and (Item.iSubItem = 0) then Item.iIndent := RowDepth(Item.iItem);
end;

procedure TSdTreeList.ResetWidths;
var
  DC: HDC;
  OldFont: HGDIOBJ;
  I: Integer;
begin
  FMeasured.Clear;
  SetLength(FWidths, FList.Columns.Count - 1);
  SetLength(FWider, Length(FWidths));
  DC := GetDC(0);
  OldFont := SelectObject(DC, FList.Font.Handle);
  try
    for I := 0 to High(FWidths) do
    begin
      FWidths[I] := UITextWidth(DC, FList.Columns[I + 1].Caption) + ValueColumnPad;
      FWider[I] := False;
    end;
  finally
    SelectObject(DC, OldFont);
    ReleaseDC(0, DC);
  end;
end;

function TSdTreeList.MeasureCells(N: TObject; Cells: TStrings; DC: HDC): Boolean;
var
  K, W: Integer;
begin
  Result := False;
  FMeasured.Add(N);
  for K := 0 to Cells.Count - 1 do
    if K <= High(FWidths) then
    begin
      W := UITextWidth(DC, Cells[K]) + ValueColumnPad;
      if W > FWidths[K] then
      begin
        FWidths[K] := W;
        FWider[K] := True;
        Result := True;
      end;
    end;
end;

procedure TSdTreeList.ApplyWidths(Grow: Boolean);
var
  I, W: Integer;
begin
  for I := 0 to High(FWidths) do
  begin
    if I + 1 < FList.Columns.Count then
    begin
      W := FList.Columns[I + 1].Width;
      if (Grow and FWider[I] and (W < FWidths[I])) or (not Grow and (W <> FWidths[I])) then
        FList.Columns[I + 1].Width := FWidths[I];
    end;
    FWider[I] := False;
  end;
end;

procedure TSdTreeList.Refresh;
begin
  { the rows' values asked for and measured again - those in view now, so that a column they make wider is
    wide enough before the caller lays out what depends on it, the others as they are drawn }
  FMeasured.Clear;
  FCacheRow := -1;
  MeasureInView(True);
  FList.Invalidate;
end;

procedure TSdTreeList.ClearSort;
begin
  FSortCol := -1;
  FSortDesc := False;
end;

procedure TSdTreeList.SetRoot(Root: TObject);
begin
  FRoot := Root;
  FKept := nil;
  if FRoot <> nil then
  begin
    SetOpened(FRoot, True);
    if FSortCol >= 0 then SortTree(FSortCol, FSortDesc);
  end;
  ResetWidths;
  Fill;
end;

procedure TSdTreeList.Clear;
begin
  SetRoot(nil);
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
          begin
            I := RowOf(P);
            if I >= 0 then UIChooseItem(FList.Items[I]);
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
  N := RowNode(Info.iItem);
  if N = nil then Exit;
  Text := CellHint(N, Col);
  if Text = '' then Exit;
  ListView_GetSubItemRect(FList.Handle, Info.iItem, Col, LVIR_BOUNDS, @Area);
  Result := True;
end;

{ --- TSdTreeNode --- }

constructor TSdTreeNode.Create(AParent: TSdTreeNode; const ACaption: string; AImage: TSdIcon);
begin
  inherited Create;
  FItems := TList.Create;
  FParent := AParent;
  Caption := ACaption;
  Image := AImage;
  if AParent <> nil then AParent.FItems.Add(Self);
end;

destructor TSdTreeNode.Destroy;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do Items[I].Free;
  FItems.Free;
  inherited Destroy;
end;

function TSdTreeNode.Count: Integer;
begin
  Result := FItems.Count;
end;

function TSdTreeNode.GetItem(Index: Integer): TSdTreeNode;
begin
  Result := TSdTreeNode(FItems[Index]);
end;

procedure TSdTreeNode.Sort(Compare: TListSortCompare);
var
  I: Integer;
begin
  FItems.Sort(Compare);
  for I := 0 to Count - 1 do Items[I].Sort(Compare);
end;

function TSdTreeNode.Path: string;
var
  N: TSdTreeNode;
begin
  Result := '';
  N := Self;
  while N.FParent <> nil do
  begin
    Result := N.Caption + #9 + Result;
    N := N.FParent;
  end;
end;

procedure TSdTreeNode.AddOpened(Paths: TTextMap);
var
  I: Integer;
begin
  if Opened then Paths.Add(Path);
  for I := 0 to Count - 1 do Items[I].AddOpened(Paths);
end;

procedure TSdTreeNode.OpenThose(Paths: TTextMap);
var
  I: Integer;
begin
  if Paths.Has(Path) then Opened := True;
  for I := 0 to Count - 1 do Items[I].OpenThose(Paths);
end;

procedure TSdTreeNode.TakeOpened(Old: TSdTreeNode);
var
  Paths: TTextMap;
begin
  if Old = nil then Exit;
  Paths := TTextMap.Create(64);
  try
    Old.AddOpened(Paths);
    OpenThose(Paths);
  finally
    Paths.Free;
  end;
end;

{ --- TSdNodeTree --- }

function TSdNodeTree.ChildCount(Node: TObject): Integer;
begin
  Result := TSdTreeNode(Node).Count;
end;

function TSdNodeTree.Child(Node: TObject; I: Integer): TObject;
begin
  Result := TSdTreeNode(Node).Items[I];
end;

function TSdNodeTree.ParentOf(Node: TObject): TObject;
begin
  Result := TSdTreeNode(Node).Parent;
end;

function TSdNodeTree.Opened(Node: TObject): Boolean;
begin
  Result := TSdTreeNode(Node).Opened;
end;

procedure TSdNodeTree.SetOpened(Node: TObject; Value: Boolean);
begin
  TSdTreeNode(Node).Opened := Value;
end;

function TSdNodeTree.RowName(Node: TObject): string;
begin
  Result := TSdTreeNode(Node).Caption;
end;

procedure TSdNodeTree.RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings);
begin
  Caption := RowName(Node);
  Image := IconIndex(TSdTreeNode(Node).Image);
  RowValues(TSdTreeNode(Node), Cells);
end;

initialization
  WidenMessage := RegisterWindowMessage('D6Studio.TreeListWiden');
end.
