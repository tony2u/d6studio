{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdBookmarksView;

{ D6 Studio - the Bookmarks view (View | Code Windows | Bookmarks): the bookmarks 0..9 of the open files in a list -
  their number (the icon), the names given to them, the file, the line and its text -, in the order of
  the file tabs, then of the lines. Go To (a double click, Enter) shows a bookmark's place; Toggle
  Bookmark sets one at the caret of the file shown (the first number not in use) or takes away those of
  its line; Previous and Next go from the caret to the bookmark before or after it, through every open
  file; Rename (F2) names a bookmark in the list, Delete (Del) and Delete All take them away.
  The bookmarks are the pages' (TEditorPage): the list is read again when the IDE says that they or
  the text changed, a file was renamed or the tabs moved (MarkStale; not when the caret moves), at the
  next idle while the view is shown (RefreshIfStale) - only the rows that differ change, a list that
  stays the same is not drawn again. What the view asks of the IDE is TBookmarkHost. A view made once (TSdView),
  docked by the IDE: its tool bar goes to its panel of the dock, the dock's commands to the end of its
  menu. }

interface

uses
  Windows, Messages, SysUtils, Classes, Controls, Forms, ComCtrls, ToolWin, Menus, ActnList,
  SdBaseView, SdEditorPage;

type
  { what the view asks of the IDE }
  TBookmarkHost = class
  public
    { the pages of the open files, in the order of their tabs }
    procedure GetPages(Pages: TList); virtual; abstract;
    { the page shown (nil: none, or not a file's) }
    function ActivePage: TEditorPage; virtual; abstract;
    { Page shown in its code view, its editor focused: a jump of the browse history }
    procedure ShowPage(Page: TEditorPage); virtual; abstract;
    procedure ShowStatus(const Text: string); virtual; abstract;
  end;

  { a row of the list: bookmark N of Page, on Line (0-based); PageIndex its page's place in the tabs }
  TBookmarkRow = record
    Page: TEditorPage;
    PageIndex, N, Line: Integer;
  end;
  TBookmarkRows = array of TBookmarkRow;

  TBookmarksView = class(TSdView)
    Bar: TToolBar;
    tbToggle: TToolButton;
    tbSep1: TToolButton;
    tbPrev: TToolButton;
    tbNext: TToolButton;
    tbSep2: TToolButton;
    tbRename: TToolButton;
    tbDelete: TToolButton;
    BookmarkList: TListView;
    Actions: TActionList;
    aBmGoto: TAction;
    aBmToggle: TAction;
    aBmPrev: TAction;
    aBmNext: TAction;
    aBmRename: TAction;
    aBmDelete: TAction;
    aBmDeleteAll: TAction;
    BookmarkPopup: TPopupMenu;
    pmGoto: TMenuItem;
    pmSep1: TMenuItem;
    pmToggle: TMenuItem;
    pmPrev: TMenuItem;
    pmNext: TMenuItem;
    pmSep2: TMenuItem;
    pmRename: TMenuItem;
    pmDelete: TMenuItem;
    pmDeleteAll: TMenuItem;
    procedure Command(Sender: TObject);
    procedure BookmarkListDblClick(Sender: TObject);
    procedure BookmarkListEdited(Sender: TObject; Item: TListItem; var S: string);
    procedure BookmarkListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  private
    FHost: TBookmarkHost;
    FRows: TBookmarkRows;
    FStale: Boolean;
    { the bookmarks of the open files, in the list's order }
    procedure Collect(var Rows: TBookmarkRows);
    { the row chosen (-1: none, or several) }
    function SelectedIndex: Integer;
    function RowValid(I: Integer): Boolean;
    procedure ChooseRow(I: Integer);
    { the row's place shown }
    procedure GotoRow(I: Integer);
    { from the caret of the page shown to the bookmark after it (Delta 1) or before it (-1), round the end }
    procedure Step(Delta: Integer);
    procedure DeleteSelected;
    procedure DeleteAll;
  public
    constructor Create(AOwner: TComponent); override;
    procedure UpdateCommands; override;
    { the list read again: only the rows that differ change, the bookmark chosen stays chosen }
    procedure Refresh;
    { the bookmarks or a text changed: the list is read again at RefreshIfStale }
    procedure MarkStale;
    procedure RefreshIfStale;
    { Page goes: its rows are no longer used }
    procedure PageGone(Page: TEditorPage);
    property Host: TBookmarkHost read FHost write FHost;
  end;

implementation

uses
  SdUI, SdIcons;

{$R *.dfm}

constructor TBookmarksView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  { the rows' numbers: the gutter's bookmark icons }
  BookmarkList.SmallImages := IconList;
end;

{ a line's text for a row: on one line, without its indentation }
function RowText(const S: string): string;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if Result[I] in [#9, #10, #13] then Result[I] := ' ';
  Result := Trim(Result);
end;

procedure TBookmarksView.Collect(var Rows: TBookmarkRows);
var
  Pages: TList;
  I, N, K, Line, Count: Integer;
  P: TEditorPage;
  R: TBookmarkRow;
begin
  Count := 0;
  SetLength(Rows, 0);
  if FHost = nil then Exit;
  Pages := TList.Create;
  try
    FHost.GetPages(Pages);
    for I := 0 to Pages.Count - 1 do
    begin
      P := TEditorPage(Pages[I]);
      for N := 0 to 9 do
      begin
        Line := P.BookmarkLine(N);
        if Line < 0 then Continue;
        R.Page := P;
        R.PageIndex := I;
        R.N := N;
        R.Line := Line;
        { in the page's rows by line, then by number (ten at most: an insertion) }
        SetLength(Rows, Count + 1);
        K := Count;
        while (K > 0) and (Rows[K - 1].Page = P) and (Rows[K - 1].Line > Line) do
        begin
          Rows[K] := Rows[K - 1];
          Dec(K);
        end;
        Rows[K] := R;
        Inc(Count);
      end;
    end;
  finally
    Pages.Free;
  end;
end;

procedure TBookmarksView.Refresh;
var
  Rows: TBookmarkRows;
  I, Sel, Image: Integer;
  SelPage: TEditorPage;
  SelN: Integer;
  It: TListItem;
  S: string;
  Updating: Boolean;

  { the list's update begun before its first change: a list that stays as it is is not drawn again
    (EndUpdate draws the whole list) }
  procedure Change;
  begin
    if Updating then Exit;
    Updating := True;
    BookmarkList.Items.BeginUpdate;
  end;

  procedure SetText(Item: TListItem; Index: Integer; const Value: string);
  begin
    if Item.SubItems.Count <= Index then
    begin
      Change;
      while Item.SubItems.Count <= Index do Item.SubItems.Add('');
    end;
    if Item.SubItems[Index] <> Value then
    begin
      Change;
      Item.SubItems[Index] := Value;
    end;
  end;

begin
  FStale := False;
  SelPage := nil;
  SelN := -1;
  Sel := SelectedIndex;
  if RowValid(Sel) then
  begin
    SelPage := FRows[Sel].Page;
    SelN := FRows[Sel].N;
  end;
  Collect(Rows);
  FRows := Rows;
  Updating := False;
  try
    if BookmarkList.Items.Count <> Length(FRows) then Change;
    while BookmarkList.Items.Count > Length(FRows) do BookmarkList.Items.Delete(BookmarkList.Items.Count - 1);
    while BookmarkList.Items.Count < Length(FRows) do BookmarkList.Items.Add;
    for I := 0 to High(FRows) do
    begin
      It := BookmarkList.Items[I];
      with FRows[I] do
      begin
        Image := IconIndex(TSdIcon(Ord(iiBookmark0) + N));
        if It.ImageIndex <> Image then
        begin
          Change;
          It.ImageIndex := Image;
        end;
        S := Page.BookmarkNames[N];
        if It.Caption <> S then
        begin
          Change;
          It.Caption := S;
        end;
        SetText(It, 0, ExtractFileName(Page.FileName));
        SetText(It, 1, IntToStr(Line + 1));
        SetText(It, 2, RowText(Page.Editor.GetLineText(Line)));
        if (Page = SelPage) and (N = SelN) and not It.Selected then ChooseRow(I);
      end;
    end;
  finally
    if Updating then BookmarkList.Items.EndUpdate;
  end;
end;

procedure TBookmarksView.MarkStale;
begin
  FStale := True;
end;

procedure TBookmarksView.RefreshIfStale;
begin
  { an edited name waits for its edit to end }
  if FStale and Showing and not BookmarkList.IsEditing then Refresh;
end;

procedure TBookmarksView.PageGone(Page: TEditorPage);
var
  I: Integer;
begin
  for I := 0 to High(FRows) do
    if FRows[I].Page = Page then FRows[I].Page := nil;
  FStale := True;
end;

function TBookmarksView.SelectedIndex: Integer;
begin
  if (BookmarkList.SelCount = 1) and (BookmarkList.Selected <> nil) then Result := BookmarkList.Selected.Index
  else Result := -1;
end;

function TBookmarksView.RowValid(I: Integer): Boolean;
begin
  Result := (I >= 0) and (I <= High(FRows)) and (FRows[I].Page <> nil);
end;

procedure TBookmarksView.ChooseRow(I: Integer);
begin
  if (I >= 0) and (I < BookmarkList.Items.Count) then UIChooseItem(BookmarkList.Items[I]);
end;

procedure TBookmarksView.UpdateCommands;
var
  I: Integer;
  P: TEditorPage;
begin
  I := SelectedIndex;
  if FHost <> nil then P := FHost.ActivePage else P := nil;
  aBmGoto.Enabled := RowValid(I);
  aBmRename.Enabled := RowValid(I);
  aBmDelete.Enabled := RowValid(I);
  aBmDeleteAll.Enabled := Length(FRows) > 0;
  aBmToggle.Enabled := (P <> nil) and P.CodeView;
  aBmPrev.Enabled := Length(FRows) > 0;
  aBmNext.Enabled := aBmPrev.Enabled;
end;

procedure TBookmarksView.GotoRow(I: Integer);
begin
  if not RowValid(I) or (FHost = nil) then Exit;
  ChooseRow(I);
  with FRows[I] do
  begin
    FHost.ShowPage(Page);
    Page.GotoBookmark(N);
  end;
end;

procedure TBookmarksView.Step(Delta: Integer);
var
  Pages: TList;
  P: TEditorPage;
  I, PageIdx, Line: Integer;
begin
  Refresh;
  if (Length(FRows) = 0) or (FHost = nil) then Exit;
  { the caret's place in the list's order: its page's place in the tabs (-1: no page), its line (-1:
    not in the code view - before the page's first line) }
  P := FHost.ActivePage;
  PageIdx := -1;
  Line := -1;
  if P <> nil then
  begin
    Pages := TList.Create;
    try
      FHost.GetPages(Pages);
      PageIdx := Pages.IndexOf(P);
    finally
      Pages.Free;
    end;
    if P.CodeView then Line := P.Editor.CaretLine;
  end;
  if Delta > 0 then
  begin
    I := 0;
    while (I <= High(FRows)) and ((FRows[I].PageIndex < PageIdx) or
      ((FRows[I].PageIndex = PageIdx) and (FRows[I].Line <= Line))) do Inc(I);
    if I > High(FRows) then I := 0;
  end
  else
  begin
    I := High(FRows);
    while (I >= 0) and ((FRows[I].PageIndex > PageIdx) or
      ((FRows[I].PageIndex = PageIdx) and (FRows[I].Line >= Line))) do Dec(I);
    if I < 0 then I := High(FRows);
  end;
  GotoRow(I);
end;

procedure TBookmarksView.DeleteSelected;
var
  I: Integer;
begin
  I := SelectedIndex;
  if not RowValid(I) then Exit;
  FRows[I].Page.DeleteBookmark(FRows[I].N);
  Refresh;
  { the row that took its place chosen: Del again goes on }
  if I > High(FRows) then I := High(FRows);
  ChooseRow(I);
end;

procedure TBookmarksView.DeleteAll;
var
  I: Integer;
begin
  for I := 0 to High(FRows) do
    if RowValid(I) then FRows[I].Page.DeleteBookmark(FRows[I].N);
  Refresh;
end;

procedure TBookmarksView.Command(Sender: TObject);
var
  P: TEditorPage;
begin
  if Sender = aBmGoto then GotoRow(SelectedIndex)
  else if Sender = aBmToggle then
  begin
    P := FHost.ActivePage;
    if (P <> nil) and not P.ToggleLineBookmark then
      FHost.ShowStatus('All ten bookmarks of the file are in use');
    Refresh;
  end
  else if Sender = aBmPrev then Step(-1)
  else if Sender = aBmNext then Step(1)
  else if Sender = aBmRename then
  begin
    if BookmarkList.Selected <> nil then BookmarkList.Selected.EditCaption;
  end
  else if Sender = aBmDelete then DeleteSelected
  else if Sender = aBmDeleteAll then DeleteAll;
end;

{ a double click on a bookmark: Go To, the menu's command }
procedure TBookmarksView.BookmarkListDblClick(Sender: TObject);
begin
  RunCommand(aBmGoto);
end;

{ a name edited in the list: the bookmark's ('' none) }
procedure TBookmarksView.BookmarkListEdited(Sender: TObject; Item: TListItem; var S: string);
begin
  S := Trim(S);
  if RowValid(Item.Index) then
    with FRows[Item.Index] do Page.BookmarkNames[N] := S;
end;

{ the list's keys: Enter goes to the bookmark, F2 renames, Del deletes }
procedure TBookmarksView.BookmarkListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  CommandKey(Key, Shift, BookmarkList.IsEditing, aBmGoto, aBmRename, aBmDelete);
end;

end.