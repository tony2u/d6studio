{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdTestView;

{ D6 Studio - the Test Explorer view: the DUnit tests of the project group (SdTests) in two pages (the tool bar's page
  buttons):
  - Tests: a tree of the test projects, their units, classes and tests, each test with its last result, its time and
    its message; a group with how many of its tests passed. Failed Only shows the tests that failed and their groups;
  - Coverage: the files and routines of the last run with coverage (SdCoverage), how many of their lines ran.
  The lists are a tree in a list (SdTreeList): a click on a column's header sorts by it. A double click or Enter goes to
  a test's code, a failure's line (OnGotoTest) or a file's or routine's code (OnOpen). Run All, Run Failed, Run, Debug,
  Run with Coverage, Stop and Refresh ask the IDE (OnRun, OnStop, OnRefresh); Show Coverage in Editor tells it to show
  the coverage in the code editor (OnCoverageChanged). A view made once (TSdView), docked by the IDE. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, ComCtrls, CommCtrl, ToolWin,
  Menus, ActnList, Clipbrd, ExtCtrls, SdUI, SdIcons, SdBaseView, SdTreeList, SdTests, SdCoverage;

type
  TTestPage = (tpTests, tpCoverage);
  { Nodes: the tests to run (nil: every test of the active test project); Failed: only those that failed }
  TTestRunEvent = procedure(Sender: TObject; Kind: TSdTestRunKind; Nodes: TList) of object;
  TTestNodeEvent = procedure(Sender: TObject; Node: TSdTestNode; Failure: Boolean) of object;

  TTestExplorerView = class(TSdView)
    Bar: TToolBar;
    tbRunAll: TToolButton;
    tbRunFailed: TToolButton;
    tbRun: TToolButton;
    tbDebug: TToolButton;
    tbCover: TToolButton;
    tbStop: TToolButton;
    tbSep1: TToolButton;
    tbTests: TToolButton;
    tbCoverage: TToolButton;
    tbSep2: TToolButton;
    tbFailedOnly: TToolButton;
    tbCoverShow: TToolButton;
    tbRefresh: TToolButton;
    TestList: TListView;
    Actions: TActionList;
    aTestRunAll: TAction;
    aTestRunFailed: TAction;
    aTestRun: TAction;
    aTestDebug: TAction;
    aTestCover: TAction;
    aTestStop: TAction;
    aTestTests: TAction;
    aTestCoverage: TAction;
    aTestFailedOnly: TAction;
    aTestCoverShow: TAction;
    aTestRefresh: TAction;
    aTestGoto: TAction;
    aTestGotoFailure: TAction;
    aTestCopy: TAction;
    aTestExpand: TAction;
    aTestCollapse: TAction;
    TestPopup: TPopupMenu;
    pmGoto: TMenuItem;
    pmGotoFailure: TMenuItem;
    pmCopy: TMenuItem;
    pmSep1: TMenuItem;
    pmRun: TMenuItem;
    pmDebug: TMenuItem;
    pmCover: TMenuItem;
    pmSep2: TMenuItem;
    pmExpand: TMenuItem;
    pmCollapse: TMenuItem;
    pmSep3: TMenuItem;
    pmTests: TMenuItem;
    pmCoverage: TMenuItem;
    pmFailedOnly: TMenuItem;
    pmCoverShow: TMenuItem;
    pmSep4: TMenuItem;
    pmRunAll: TMenuItem;
    pmRunFailed: TMenuItem;
    pmStop: TMenuItem;
    pmRefresh: TMenuItem;
    RefreshTimer: TTimer;
    procedure Command(Sender: TObject);
    procedure RefreshTimerTimer(Sender: TObject);
    procedure TestListColumnClick(Sender: TObject; Column: TListColumn);
    procedure TestListDblClick(Sender: TObject);
    procedure TestListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure TestListMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer);
  private
    FModel: TSdTestModel;
    FTree: TSdTreeList;
    FPage: TTestPage;
    FCoverage: TList;                  // TSdFileCoverage of the last run with coverage (owned)
    FCoverRoot: TObject;               // its rows (TCoverRow)
    FCoverageGen: Integer;             // the run of the coverage: 1, 2 ... for each one shown
    FCanRun, FRunning: Boolean;
    FStructure: Boolean;               // the model's nodes changed, not only their states (ModelChanged)
    FOnRun: TTestRunEvent;
    FOnStop, FOnRefresh, FOnCoverageChanged: TNotifyEvent;
    FOnGotoTest: TTestNodeEvent;
    FOnOpen: TSdOpenEvent;
    procedure SetPage(Value: TTestPage);
    procedure Columns;
    procedure RunSelected(Kind: TSdTestRunKind);
    procedure FreeCoverage;
    function SelectedTest: TSdTestNode;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure UpdateCommands; override;
    { the model shown (the IDE owns it), its rows made again after it changed - Structure: its nodes, at once (rows of
      nodes that went must not stay), else their states (a run's: the rows follow at most ten times a second) }
    procedure SetModel(Model: TSdTestModel);
    procedure ModelChanged(Structure: Boolean);
    { the tests chosen (their groups' tests), in List }
    procedure SelectedTests(List: TList);
    { the coverage of a run (the view owns the TSdFileCoverage of List from now on; nil: none) }
    procedure ShowCoverage(List: TList);
    { the coverage shown of a file (nil: none, or Show Coverage in Editor off) }
    function FileCoverage(const FileName: string): TSdFileCoverage;
    { the coverage's run, one more for each coverage shown (TEditorPage.ShowCoverage tells them apart) }
    property CoverageGen: Integer read FCoverageGen;
    { what the IDE allows now: a run; a run is going on }
    procedure SetState(CanRun, Running: Boolean);
    { the rows shown for the test instance's state dump: the page, then each row's name after a '>' per level, '='
      and its values, '*' when chosen, then ';' }
    function DebugText: string;
    property Model: TSdTestModel read FModel;
    property Page: TTestPage read FPage write SetPage;
    property OnRun: TTestRunEvent read FOnRun write FOnRun;
    property OnStop: TNotifyEvent read FOnStop write FOnStop;
    property OnRefresh: TNotifyEvent read FOnRefresh write FOnRefresh;
    property OnCoverageChanged: TNotifyEvent read FOnCoverageChanged write FOnCoverageChanged;
    { a test's or a group's code - or, Failure, the line where a test failed }
    property OnGotoTest: TTestNodeEvent read FOnGotoTest write FOnGotoTest;
    { a covered file's or routine's code }
    property OnOpen: TSdOpenEvent read FOnOpen write FOnOpen;
  end;

{ the image of a test's state }
function TestStateIcon(S: TSdTestState): TSdIcon;

implementation

uses
  SdEncoding;

{$R *.dfm}

type
  { a row of the Coverage page: the root, a file, or a routine of a file }
  TCoverRow = class
  public
    Cover: TSdFileCoverage;            // nil: the root
    Routine: Integer;                  // -1: the file
    Rows: TList;
    Opened: Boolean;
    constructor Create(ACover: TSdFileCoverage; ARoutine: Integer);
    destructor Destroy; override;
    function Total: Integer;
    function Run: Integer;
    function Name: string;
  end;

  { the rows of both pages: the model's nodes (TSdTestModel, TSdTestNode) or the coverage's (TCoverRow) }
  TTestTree = class(TSdTreeList)
  private
    FView: TTestExplorerView;
  protected
    function ChildCount(Node: TObject): Integer; override;
    function Child(Node: TObject; I: Integer): TObject; override;
    function ParentOf(Node: TObject): TObject; override;
    function Opened(Node: TObject): Boolean; override;
    procedure SetOpened(Node: TObject; Value: Boolean); override;
    function RowShown(Node: TObject): Boolean; override;
    procedure RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings); override;
    procedure SortTree(Col: Integer; Desc: Boolean); override;
    function ColumnHint(Col: Integer): string; override;
    function CellHint(Node: TObject; Col: Integer): string; override;
  end;

const
  StateIcons: array[TSdTestState] of TSdIcon = (iiTestNotRun, iiTestMissing, iiTestPassed, iiTestQueued,
    iiTestRunning, iiTestFailed, iiTestError);
  KindIcons: array[TSdTestKind] of TSdIcon = (iiTestProject, iiUnit, iiClass, iiTestNotRun);

var
  SortingCol: Integer;
  SortingDesc: Boolean;

function TestStateIcon(S: TSdTestState): TSdIcon;
begin
  Result := StateIcons[S];
end;

function Percent(Run, Total: Integer): string;
begin
  if Total = 0 then Result := '' else Result := Format('%.1f %%', [Run * 100 / Total]);
end;

{ ---------------------------------------------------------------- TCoverRow }

constructor TCoverRow.Create(ACover: TSdFileCoverage; ARoutine: Integer);
begin
  inherited Create;
  Cover := ACover;
  Routine := ARoutine;
  Rows := TList.Create;
end;

destructor TCoverRow.Destroy;
var
  I: Integer;
begin
  for I := 0 to Rows.Count - 1 do TObject(Rows[I]).Free;
  Rows.Free;
  inherited;
end;

function TCoverRow.Total: Integer;
var
  I: Integer;
begin
  if Cover = nil then
  begin
    Result := 0;
    for I := 0 to Rows.Count - 1 do Inc(Result, TCoverRow(Rows[I]).Total);
  end
  else if Routine >= 0 then Result := Cover.Routines[Routine].Total
  else Result := Cover.Total;
end;

function TCoverRow.Run: Integer;
var
  I: Integer;
begin
  if Cover = nil then
  begin
    Result := 0;
    for I := 0 to Rows.Count - 1 do Inc(Result, TCoverRow(Rows[I]).Run);
  end
  else if Routine >= 0 then Result := Cover.Routines[Routine].Run
  else Result := Cover.RunCount;
end;

function TCoverRow.Name: string;
begin
  if Cover = nil then Result := 'Coverage'
  else if Routine >= 0 then Result := Cover.Routines[Routine].Name
  else Result := ExtractFileName(Cover.FileName);
end;

{ ---------------------------------------------------------------- sorting }

function CompareTests(A, B: Pointer): Integer;
var
  X, Y: TSdTestNode;
begin
  X := TSdTestNode(A);
  Y := TSdTestNode(B);
  case SortingCol of
    1: Result := Ord(X.Summary) - Ord(Y.Summary);
    2: Result := Integer(X.Ms) - Integer(Y.Ms);
    3: Result := AnsiCompareText(X.Message, Y.Message);
  else
    Result := 0;
  end;
  if Result = 0 then Result := AnsiCompareText(X.Name, Y.Name);
  if SortingDesc then Result := -Result;
end;

function CompareCover(A, B: Pointer): Integer;
var
  X, Y: TCoverRow;
  PX, PY: Double;
begin
  X := TCoverRow(A);
  Y := TCoverRow(B);
  Result := 0;
  if SortingCol = 1 then
  begin
    if X.Total = 0 then PX := 0 else PX := X.Run / X.Total;
    if Y.Total = 0 then PY := 0 else PY := Y.Run / Y.Total;
    if PX < PY then Result := -1 else if PX > PY then Result := 1;
  end
  else if SortingCol = 2 then
    Result := X.Total - Y.Total;
  if Result = 0 then Result := AnsiCompareText(X.Name, Y.Name);
  if SortingDesc then Result := -Result;
end;

procedure SortCoverRows(R: TCoverRow);
var
  I: Integer;
begin
  R.Rows.Sort(CompareCover);
  for I := 0 to R.Rows.Count - 1 do SortCoverRows(TCoverRow(R.Rows[I]));
end;

{ ---------------------------------------------------------------- TTestTree }

function TTestTree.ChildCount(Node: TObject): Integer;
begin
  if Node is TSdTestModel then Result := TSdTestModel(Node).ProjectCount
  else if Node is TSdTestNode then Result := TSdTestNode(Node).Count
  else Result := TCoverRow(Node).Rows.Count;
end;

function TTestTree.Child(Node: TObject; I: Integer): TObject;
begin
  if Node is TSdTestModel then Result := TSdTestModel(Node).Projects[I]
  else if Node is TSdTestNode then Result := TSdTestNode(Node)[I]
  else Result := TCoverRow(Node).Rows[I];
end;

{ the row above Node: a test node's parent (a project: none), a coverage row's - found from the root }
function TTestTree.ParentOf(Node: TObject): TObject;

  function Search(R: TCoverRow): TCoverRow;
  var
    I: Integer;
  begin
    Result := nil;
    for I := 0 to R.Rows.Count - 1 do
    begin
      if R.Rows[I] = Node then Result := R else Result := Search(TCoverRow(R.Rows[I]));
      if Result <> nil then Exit;
    end;
  end;

begin
  if Node is TSdTestNode then
    Result := TSdTestNode(Node).Parent
  else if (Node is TCoverRow) and (FView.FCoverRoot <> nil) and (Node <> FView.FCoverRoot) then
  begin
    { a file's row is at the top: the root is not shown }
    Result := Search(TCoverRow(FView.FCoverRoot));
    if Result = FView.FCoverRoot then Result := nil;
  end
  else
    Result := nil;
end;

function TTestTree.Opened(Node: TObject): Boolean;
begin
  if Node is TSdTestNode then Result := TSdTestNode(Node).Opened
  else if Node is TCoverRow then Result := TCoverRow(Node).Opened
  else Result := True;
end;

procedure TTestTree.SetOpened(Node: TObject; Value: Boolean);
begin
  if Node is TSdTestNode then TSdTestNode(Node).Opened := Value
  else if Node is TCoverRow then TCoverRow(Node).Opened := Value;
end;

{ Failed Only: the tests that failed or ended in an error, and the groups that hold one }
function TTestTree.RowShown(Node: TObject): Boolean;
begin
  Result := not (Node is TSdTestNode) or not FView.aTestFailedOnly.Checked or
    (TSdTestNode(Node).Summary in [tsFailed, tsError]);
end;

procedure TTestTree.RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings);
var
  N: TSdTestNode;
  R: TCoverRow;
  Total, Passed, Failed: Integer;
  S: TSdTestState;
begin
  if Node is TSdTestNode then
  begin
    N := TSdTestNode(Node);
    Caption := N.Name;
    if N.Kind = tkTest then
    begin
      Image := IconIndex(StateIcons[N.State]);
      Cells.Add(TestStateText(N.State));
      if N.State in [tsPassed, tsFailed, tsError] then Cells.Add(Format('%d ms', [N.Ms])) else Cells.Add('');
      Cells.Add(StringReplace(N.Message, #13#10, ' ', [rfReplaceAll]));
    end
    else
    begin
      S := N.Summary(Total, Passed, Failed);
      if S in [tsFailed, tsError, tsRunning, tsQueued] then Image := IconIndex(StateIcons[S])
      else Image := IconIndex(KindIcons[N.Kind]);
      if Failed > 0 then Cells.Add(Format('%d of %d failed', [Failed, Total]))
      else if Passed > 0 then Cells.Add(Format('%d of %d passed', [Passed, Total]))
      else Cells.Add(Format('%d tests', [Total]));
      Cells.Add('');
      Cells.Add('');
    end;
  end
  else
  begin
    R := TCoverRow(Node);
    Caption := R.Name;
    if R.Routine >= 0 then Image := IconIndex(iiProcedure) else Image := IconIndex(iiUnit);
    Cells.Add(Percent(R.Run, R.Total));
    Cells.Add(Format('%d / %d', [R.Run, R.Total]));
  end;
end;

procedure TTestTree.SortTree(Col: Integer; Desc: Boolean);
var
  I: Integer;
begin
  SortingCol := Col;
  SortingDesc := Desc;
  if Root is TSdTestModel then
    for I := 0 to TSdTestModel(Root).ProjectCount - 1 do TSdTestModel(Root).Projects[I].Sort(CompareTests)
  else if Root is TCoverRow then
    SortCoverRows(TCoverRow(Root));
end;

function TTestTree.ColumnHint(Col: Integer): string;
begin
  if FView.FPage = tpTests then
    case Col of
      1: Result := 'The test''s last result; a group''s: how many of its tests passed or failed';
      2: Result := 'How long the test ran';
      3: Result := 'Why the test failed';
    else
      Result := '';
    end
  else
    case Col of
      1: Result := 'The share of the lines with code that ran';
      2: Result := 'The lines with code that ran, and all of them';
    else
      Result := '';
    end;
end;

function TTestTree.CellHint(Node: TObject; Col: Integer): string;
var
  N: TSdTestNode;
begin
  Result := '';
  if not (Node is TSdTestNode) then
  begin
    if (Node is TCoverRow) and (TCoverRow(Node).Cover <> nil) then Result := TCoverRow(Node).Cover.FileName;
    Exit;
  end;
  N := TSdTestNode(Node);
  Result := N.FullName;
  if N.FileName <> '' then Result := Result + #13#10 + Format('%s(%d)', [N.FileName, N.Line]);
  if N.Kind = tkTest then
  begin
    Result := Result + #13#10 + TestStateText(N.State);
    if N.ErrorClass <> '' then Result := Result + ': ' + N.ErrorClass;
    if N.Message <> '' then Result := Result + #13#10 + N.Message;
    if N.FailFile <> '' then Result := Result + #13#10 + Format('at %s(%d)', [N.FailFile, N.FailLine]);
  end;
end;

{ ---------------------------------------------------------------- TTestExplorerView }

constructor TTestExplorerView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCoverage := TList.Create;
  FTree := TTestTree.Create(TestList);
  TTestTree(FTree).FView := Self;
  FTree.ShowRoot := False;
  FPage := tpTests;
  aTestCoverShow.Checked := True;
  Columns;
end;

destructor TTestExplorerView.Destroy;
begin
  FTree.Free;
  FreeCoverage;
  FCoverage.Free;
  inherited;
end;

procedure TTestExplorerView.FreeCoverage;
var
  I: Integer;
begin
  FreeAndNil(FCoverRoot);
  for I := 0 to FCoverage.Count - 1 do TObject(FCoverage[I]).Free;
  FCoverage.Clear;
end;

procedure TTestExplorerView.Columns;
begin
  if FPage = tpTests then
  begin
    FTree.SetColumns(['Result', 'Time', 'Message']);
    FTree.SetRoot(FModel);
  end
  else
  begin
    FTree.SetColumns(['Covered', 'Lines']);
    FTree.SetRoot(FCoverRoot);
  end;
end;

procedure TTestExplorerView.SetPage(Value: TTestPage);
begin
  FPage := Value;
  aTestTests.Checked := Value = tpTests;
  aTestCoverage.Checked := Value = tpCoverage;
  Columns;
end;

procedure TTestExplorerView.SetModel(Model: TSdTestModel);
begin
  FModel := Model;
  if FPage = tpTests then FTree.SetRoot(FModel);
end;

procedure TTestExplorerView.ModelChanged(Structure: Boolean);
begin
  FStructure := FStructure or Structure;
  RefreshTimer.Enabled := True;
  { nodes went: no row may keep them until the timer }
  if Structure then RefreshTimerTimer(nil);
end;

procedure TTestExplorerView.RefreshTimerTimer(Sender: TObject);
begin
  RefreshTimer.Enabled := False;
  if FPage = tpTests then
    if FStructure then FTree.SetRoot(FModel) else FTree.Fill;
  FStructure := False;
  UpdateCommands;
end;

procedure TTestExplorerView.ShowCoverage(List: TList);
var
  I, J: Integer;
  F: TCoverRow;
  C: TSdFileCoverage;
begin
  FTree.SetRoot(nil);
  FreeCoverage;
  if List <> nil then
  begin
    Inc(FCoverageGen);
    FCoverage.Assign(List);
    FCoverRoot := TCoverRow.Create(nil, -1);
    for I := 0 to FCoverage.Count - 1 do
    begin
      C := TSdFileCoverage(FCoverage[I]);
      F := TCoverRow.Create(C, -1);
      TCoverRow(FCoverRoot).Rows.Add(F);
      for J := 0 to High(C.Routines) do F.Rows.Add(TCoverRow.Create(C, J));
    end;
  end;
  Columns;
  if Assigned(FOnCoverageChanged) then FOnCoverageChanged(Self);
end;

function TTestExplorerView.FileCoverage(const FileName: string): TSdFileCoverage;
var
  I: Integer;
begin
  Result := nil;
  if not aTestCoverShow.Checked then Exit;
  for I := 0 to FCoverage.Count - 1 do
    if SameText(TSdFileCoverage(FCoverage[I]).FileName, FileName) then
    begin
      Result := TSdFileCoverage(FCoverage[I]);
      Exit;
    end;
end;

procedure TTestExplorerView.SetState(CanRun, Running: Boolean);
begin
  FCanRun := CanRun;
  FRunning := Running;
end;

function TTestExplorerView.SelectedTest: TSdTestNode;
var
  O: TObject;
begin
  O := FTree.Selected;
  if O is TSdTestNode then Result := TSdTestNode(O) else Result := nil;
end;

procedure TTestExplorerView.SelectedTests(List: TList);
var
  I: Integer;
  O: TObject;
begin
  for I := 0 to TestList.Items.Count - 1 do
    if TestList.Items[I].Selected then
    begin
      O := FTree.NodeAt(TestList.Items[I]);
      if O is TSdTestNode then TSdTestNode(O).Tests(List);
    end;
end;

procedure TTestExplorerView.UpdateCommands;
var
  T: TSdTestNode;
  Any, Failed: Boolean;
  I: Integer;
begin
  T := SelectedTest;
  Any := (FModel <> nil) and (FModel.ProjectCount > 0);
  Failed := False;
  if Any then
    for I := 0 to FModel.ProjectCount - 1 do
      if FModel.Projects[I].Summary in [tsFailed, tsError] then Failed := True;
  aTestRunAll.Enabled := FCanRun and not FRunning and Any;
  aTestRunFailed.Enabled := FCanRun and not FRunning and Failed;
  aTestRun.Enabled := FCanRun and not FRunning and (T <> nil);
  aTestDebug.Enabled := aTestRun.Enabled;
  aTestCover.Enabled := aTestRun.Enabled;
  aTestStop.Enabled := FRunning;
  aTestRefresh.Enabled := not FRunning;
  aTestGoto.Enabled := ((T <> nil) and (T.FileName <> '')) or (FTree.Selected is TCoverRow);
  aTestGotoFailure.Enabled := (T <> nil) and (T.FailFile <> '');
  aTestCopy.Enabled := FTree.Selected <> nil;
  aTestExpand.Enabled := FTree.Root <> nil;
  aTestCollapse.Enabled := aTestExpand.Enabled;
  aTestCoverShow.Enabled := FCoverage.Count > 0;
end;

{ the tests chosen run (every test of their projects when a project is chosen) }
procedure TTestExplorerView.RunSelected(Kind: TSdTestRunKind);
var
  L: TList;
begin
  L := TList.Create;
  try
    SelectedTests(L);
    if (L.Count > 0) and Assigned(FOnRun) then FOnRun(Self, Kind, L);
  finally
    L.Free;
  end;
end;

procedure TTestExplorerView.Command(Sender: TObject);
var
  L: TList;
  I: Integer;
  O: TObject;
  R: TCoverRow;
  Item: TListItem;
  S: string;
begin
  if Sender = aTestRunAll then
  begin
    if Assigned(FOnRun) then FOnRun(Self, trRun, nil);
  end
  else if Sender = aTestRunFailed then
  begin
    L := TList.Create;
    try
      for I := 0 to FModel.ProjectCount - 1 do FModel.Projects[I].Tests(L);
      for I := L.Count - 1 downto 0 do
        if not (TSdTestNode(L[I]).State in [tsFailed, tsError]) then L.Delete(I);
      if (L.Count > 0) and Assigned(FOnRun) then FOnRun(Self, trRun, L);
    finally
      L.Free;
    end;
  end
  else if Sender = aTestRun then RunSelected(trRun)
  else if Sender = aTestDebug then RunSelected(trDebug)
  else if Sender = aTestCover then RunSelected(trCoverage)
  else if Sender = aTestStop then
  begin
    if Assigned(FOnStop) then FOnStop(Self);
  end
  else if Sender = aTestRefresh then
  begin
    if Assigned(FOnRefresh) then FOnRefresh(Self);
  end
  else if Sender = aTestTests then SetPage(tpTests)
  else if Sender = aTestCoverage then SetPage(tpCoverage)
  else if Sender = aTestFailedOnly then
  begin
    aTestFailedOnly.Checked := not aTestFailedOnly.Checked;
    FTree.Fill;
  end
  else if Sender = aTestCoverShow then
  begin
    aTestCoverShow.Checked := not aTestCoverShow.Checked;
    if Assigned(FOnCoverageChanged) then FOnCoverageChanged(Self);
  end
  else if (Sender = aTestGoto) or (Sender = aTestGotoFailure) then
  begin
    O := FTree.Selected;
    if O is TSdTestNode then
    begin
      if Assigned(FOnGotoTest) then FOnGotoTest(Self, TSdTestNode(O), Sender = aTestGotoFailure);
    end
    else if (O is TCoverRow) and (TCoverRow(O).Cover <> nil) and Assigned(FOnOpen) then
    begin
      R := TCoverRow(O);
      if R.Routine >= 0 then FOnOpen(Self, R.Cover.FileName, R.Cover.Routines[R.Routine].Line)
      else FOnOpen(Self, R.Cover.FileName, 0);
    end;
  end
  else if Sender = aTestCopy then
  begin
    Item := TestList.Selected;
    if Item = nil then Exit;
    S := Item.Caption;
    for I := 0 to Item.SubItems.Count - 1 do
      if Item.SubItems[I] <> '' then S := S + #9 + Item.SubItems[I];
    UIClipboardSetText(IdeTextToWide(S));
  end
  else if Sender = aTestExpand then FTree.OpenAll(True)
  else if Sender = aTestCollapse then FTree.OpenAll(False);
  UpdateCommands;
end;

procedure TTestExplorerView.TestListColumnClick(Sender: TObject; Column: TListColumn);
begin
  FTree.ColumnClick(Column);
end;

{ a test that failed: its failure's line; else the code }
procedure TTestExplorerView.TestListDblClick(Sender: TObject);
var
  T: TSdTestNode;
begin
  if not FTree.DblClickOpens then Exit;
  T := SelectedTest;
  if (T <> nil) and (T.FailFile <> '') then RunCommand(aTestGotoFailure) else RunCommand(aTestGoto);
end;

procedure TTestExplorerView.TestListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  CommandKey(Key, Shift, False, aTestGoto, nil, nil);
  FTree.KeyDown(Key);
end;

procedure TTestExplorerView.TestListMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
begin
  FTree.MouseDown(Button, X, Y);
end;

function TTestExplorerView.DebugText: string;
const
  Pages: array[TTestPage] of string = ('tests', 'coverage');
var
  I, J, Level: Integer;
  O, P: TObject;
  Item: TListItem;
begin
  Result := Pages[FPage] + ':';
  for I := 0 to TestList.Items.Count - 1 do
  begin
    Item := TestList.Items[I];
    O := FTree.NodeAt(Item);
    Level := 0;
    P := O;
    while (P <> nil) do
    begin
      P := TTestTree(FTree).ParentOf(P);
      if P <> nil then Inc(Level);
    end;
    Result := Result + StringOfChar('>', Level) + Item.Caption + '=';
    for J := 0 to Item.SubItems.Count - 1 do
    begin
      if J > 0 then Result := Result + ',';
      Result := Result + Item.SubItems[J];
    end;
    if Item.Selected then Result := Result + '*';
    Result := Result + ';';
  end;
end;

end.
