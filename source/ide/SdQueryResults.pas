{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdQueryResults;

{ D6 Studio - the Query Results view (View | Project Windows | Query Results): the rows of the last query a .sql
  page ran, a column for each field after the rows' numbers - numbers right-aligned, NULL as (null), a BLOB by its
  size. A page of 1000 rows at a time (QueryPage): First, Previous, Next and Last page through them, Next fetching the
  next 1000 from the query when they are not there yet (SdDataDrivers' TSdResultSet), Last fetching the rest. A click
  on a column's header sorts the rows fetched by it (TSdTreeList) and shows the first page. Copy puts the rows chosen
  - or the page's - on the clipboard tab-separated with the fields' names first, Export CSV writes every row of the
  query (the rest fetched first). The status line: the rows shown, how many there are, the time the query took, its
  connection. A view made once (TSdView), docked by the IDE. }

interface

uses
  Windows, Messages, SysUtils, Classes, Controls, Forms, ComCtrls, ToolWin, Menus, ActnList,
  SdBaseView, SdDock, SdTreeList, SdDataDrivers;

type
  TQueryResultsView = class(TSdView)
    Bar: TToolBar;
    tbFirst: TToolButton;
    tbPrev: TToolButton;
    tbNext: TToolButton;
    tbLast: TToolButton;
    tbSep1: TToolButton;
    tbCopy: TToolButton;
    tbExport: TToolButton;
    ResultList: TListView;
    Actions: TActionList;
    aQrFirst: TAction;
    aQrPrev: TAction;
    aQrNext: TAction;
    aQrLast: TAction;
    aQrCopy: TAction;
    aQrExport: TAction;
    ResultsPopup: TPopupMenu;
    pmCopy: TMenuItem;
    pmExport: TMenuItem;
    pmSep1: TMenuItem;
    pmFirst: TMenuItem;
    pmPrev: TMenuItem;
    pmNext: TMenuItem;
    pmLast: TMenuItem;
    procedure Command(Sender: TObject);
    procedure ResultListColumnClick(Sender: TObject; Column: TListColumn);
    procedure ResultListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ResultListMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
  private
    FTree: TSdTreeList;
    FResult: TSdResultSet;
    FPage: Integer;                  // the page shown, from 0
    FConnection: string;             // the connection the query ran on
    FMillis: Cardinal;               // the time it took
    FPanel: TSdDockPanel;
    { page Page shown (the rows fetched first when Fetch says so: 0 none, -1 all of them, else that many) }
    procedure ShowPage(Page, Fetch: Integer);
    function PageCount: Integer;
    { the rows' numbers' column as wide as the highest number the rows fetched have }
    procedure FitNumbers;
    procedure ShowStatus;
    { the rows chosen, in their order (nil: none chosen - the page's) }
    function ChosenRows: TList;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure UpdateCommands; override;
    { R shown (the view's now; nil: none), its first page fetched: the query ran on Connection in Millis }
    procedure ShowResult(R: TSdResultSet; const Connection: string; Millis: Cardinal);
    { the test mode's state: the columns, the page, the rows shown, done or not }
    function DebugText: string;
    { the dock's panel of the view: its status line }
    property Panel: TSdDockPanel read FPanel write FPanel;
  end;

const
  { the rows of a page: the first page's a query fetches at once, Next's more }
  QueryPage = 1000;

implementation

uses
  CommCtrl, SdUI, SdFileNames, SdDialogs;

{$R *.dfm}

type
  { the page's rows as the list's rows: one level below the result, no tree }
  TResultRows = class(TSdTreeList)
  private
    FView: TQueryResultsView;
    function First: Integer;
  protected
    function ChildCount(Node: TObject): Integer; override;
    function Child(Node: TObject; I: Integer): TObject; override;
    function ParentOf(Node: TObject): TObject; override;
    function Opened(Node: TObject): Boolean; override;
    procedure SetOpened(Node: TObject; Value: Boolean); override;
    procedure RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings); override;
    function RowName(Node: TObject): string; override;
    procedure SortTree(Col: Integer; Desc: Boolean); override;
  end;

{ the page's first row in the result's order }
function TResultRows.First: Integer;
begin
  Result := FView.FPage * QueryPage;
end;

function TResultRows.ChildCount(Node: TObject): Integer;
var
  N: Integer;
begin
  Result := 0;
  if not (Node is TSdResultSet) then Exit;
  N := TSdResultSet(Node).RowCount - First;
  if N > QueryPage then N := QueryPage;
  if N > 0 then Result := N;
end;

function TResultRows.Child(Node: TObject; I: Integer): TObject;
begin
  Result := TSdResultSet(Node)[First + I];
end;

function TResultRows.ParentOf(Node: TObject): TObject;
begin
  if Node is TSdResultRow then Result := Root else Result := nil;
end;

function TResultRows.Opened(Node: TObject): Boolean;
begin
  Result := Node is TSdResultSet;
end;

procedure TResultRows.SetOpened(Node: TObject; Value: Boolean);
begin
end;

function TResultRows.RowName(Node: TObject): string;
begin
  Result := IntToStr(TSdResultRow(Node).Index);
end;

procedure TResultRows.RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings);
var
  R: TSdResultSet;
  K: Integer;
begin
  Caption := RowName(Node);
  Image := -1;
  R := TSdResultSet(Root);
  for K := 0 to R.FieldCount - 1 do Cells.Add(R.CellText(TSdResultRow(Node), K));
end;

{ every row fetched in the column's order, the first page shown }
procedure TResultRows.SortTree(Col: Integer; Desc: Boolean);
begin
  if Root = nil then Exit;
  TSdResultSet(Root).Sort(Col - 1, Desc);
  FView.FPage := 0;
end;

{ ---------------------------------------------------------------- TQueryResultsView }

constructor TQueryResultsView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTree := TResultRows.Create(ResultList);
  TResultRows(FTree).FView := Self;
  FTree.ShowRoot := False;                     // the rows alone, not the result's row above them
  { rows of no icon and no children: no room kept before their numbers for an image or a node's glyph }
  ResultList.SmallImages := nil;
  ResultList.StateImages := nil;
end;

destructor TQueryResultsView.Destroy;
begin
  FTree.Free;
  FResult.Free;
  inherited;
end;

procedure TQueryResultsView.ShowResult(R: TSdResultSet; const Connection: string; Millis: Cardinal);
var
  Names: array of string;
  K: Integer;
begin
  FTree.SetRoot(nil);
  FTree.ClearSort;                     // another query's columns
  FreeAndNil(FResult);
  FResult := R;
  FPage := 0;
  FConnection := Connection;
  FMillis := Millis;
  if R <> nil then
  begin
    SetLength(Names, R.FieldCount);
    for K := 0 to R.FieldCount - 1 do Names[K] := R.FieldName(K);
    FTree.SetColumns(Names);
    { a text left-aligned, a number right-aligned (as SetColumns makes them) }
    for K := 0 to R.FieldCount - 1 do
      if not R.FieldNumeric(K) then ResultList.Columns[K + 1].Alignment := taLeftJustify;
    if R.RowCount = 0 then R.Fetch(QueryPage);
    FTree.SetRoot(R);
    FitNumbers;
  end;
  ShowStatus;
end;

procedure TQueryResultsView.FitNumbers;
var
  W: Integer;
  Bounds, Text: TRect;
begin
  if (FResult = nil) or not ResultList.HandleAllocated then Exit;
  ResultList.Canvas.Font := ResultList.Font;
  W := ResultList.Canvas.TextWidth(IntToStr(FResult.RowCount)) + 16;
  { what the list keeps before a row's text }
  if (FTree.RowCount > 0) and ListView_GetItemRect(ResultList.Handle, 0, Bounds, LVIR_BOUNDS) and
    ListView_GetItemRect(ResultList.Handle, 0, Text, LVIR_LABEL) then Inc(W, Text.Left - Bounds.Left);
  if ResultList.Columns[0].Width < W then ResultList.Columns[0].Width := W;
end;

function TQueryResultsView.PageCount: Integer;
begin
  if (FResult = nil) or (FResult.RowCount = 0) then Result := 1
  else Result := (FResult.RowCount + QueryPage - 1) div QueryPage;
end;

procedure TQueryResultsView.ShowPage(Page, Fetch: Integer);
begin
  if FResult = nil then Exit;
  if (Fetch <> 0) and FResult.CanFetch then
  begin
    Screen.Cursor := crHourGlass;
    try
      if Fetch < 0 then FResult.Fetch(0) else FResult.Fetch(Fetch);
      { the rows fetched now take their places in the order the list is sorted by }
      if FTree.SortColumn >= 0 then FResult.Sort(FTree.SortColumn - 1, FTree.SortDesc);
    finally
      Screen.Cursor := crDefault;
    end;
  end;
  if Page >= PageCount then Page := PageCount - 1;
  if Page < 0 then Page := 0;
  FPage := Page;
  FTree.Fill;
  FitNumbers;
  if FTree.RowCount > 0 then ResultList.Items[0].MakeVisible(False);
  ShowStatus;
end;

procedure TQueryResultsView.ShowStatus;
var
  S: string;
  First: Integer;
begin
  if FPanel = nil then Exit;
  if FResult = nil then S := 'Run Statement on a .sql page shows its rows here.'
  else
  begin
    First := FPage * QueryPage;
    if FResult.RowCount = 0 then S := 'No rows'
    else S := Format('Rows %d - %d of %d', [First + 1, First + FTree.RowCount, FResult.RowCount]);
    if FResult.CanFetch then S := S + ' and more'
    else if not FResult.Done then S := S + ', the connection closed before the rest';
    S := Format('%s - %.2f s - %s', [S, FMillis / 1000, FConnection]);
  end;
  FPanel.StatusText := S;
end;

function TQueryResultsView.ChosenRows: TList;
var
  I: Integer;
begin
  Result := TList.Create;
  for I := 0 to FTree.RowCount - 1 do
    if FTree.RowSelected(I) then Result.Add(FTree.RowNode(I));
  if Result.Count = 0 then
    for I := 0 to FTree.RowCount - 1 do Result.Add(FTree.RowNode(I));
end;

procedure TQueryResultsView.UpdateCommands;
var
  Later: Boolean;
begin
  Later := (FResult <> nil) and ((FPage < PageCount - 1) or FResult.CanFetch);
  aQrFirst.Enabled := (FResult <> nil) and (FPage > 0);
  aQrPrev.Enabled := aQrFirst.Enabled;
  aQrNext.Enabled := Later;
  aQrLast.Enabled := Later;
  aQrCopy.Enabled := (FResult <> nil) and (FResult.RowCount > 0);
  aQrExport.Enabled := aQrCopy.Enabled;
end;

procedure TQueryResultsView.Command(Sender: TObject);
var
  Rows: TList;
  FileName: string;
begin
  if FResult = nil then Exit;
  if Sender = aQrFirst then ShowPage(0, 0)
  else if Sender = aQrPrev then ShowPage(FPage - 1, 0)
  else if Sender = aQrNext then
  begin
    { the next page's rows fetched when they are not there yet }
    if (FPage + 2) * QueryPage > FResult.RowCount then ShowPage(FPage + 1, (FPage + 2) * QueryPage - FResult.RowCount)
    else ShowPage(FPage + 1, 0);
  end
  else if Sender = aQrLast then ShowPage(MaxInt, -1)
  else if Sender = aQrCopy then
  begin
    Rows := ChosenRows;
    try
      UIClipboardSetText(FResult.AsText(Rows, False));
    finally
      Rows.Free;
    end;
  end
  else if Sender = aQrExport then
  begin
    FileName := 'results.csv';
    if not BrowseFile('Export Query Results', 'CSV file (*.csv)|*.csv', FileName, bfSave, 'csv') then Exit;
    { every row of the query }
    ShowPage(FPage, -1);
    WriteFileU(FileName, FResult.AsText(nil, True));
  end;
end;

function TQueryResultsView.DebugText: string;
var
  K: Integer;
begin
  if FResult = nil then
  begin
    Result := 'none';
    Exit;
  end;
  Result := '';
  for K := 0 to FResult.FieldCount - 1 do Result := Result + FResult.FieldName(K) + ',';
  Result := Format('fields=%s page=%d of %d rows=%d of %d done=%d', [Result, FPage + 1, PageCount, FTree.RowCount,
    FResult.RowCount, Ord(FResult.Done)]);
  if FTree.RowCount > 0 then Result := Result + ' first=' + FResult.CellText(TSdResultRow(FTree.RowNode(0)), 0);
end;

procedure TQueryResultsView.ResultListColumnClick(Sender: TObject; Column: TListColumn);
begin
  FTree.ColumnClick(Column);
  ShowStatus;
end;

procedure TQueryResultsView.ResultListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = Ord('C')) and (Shift = [ssCtrl]) then
  begin
    RunCommand(aQrCopy);
    Key := 0;
  end;
end;

procedure TQueryResultsView.ResultListMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
begin
  FTree.MouseDown(Button, X, Y);
end;

end.
