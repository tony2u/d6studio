{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdMetricsView;

{ D6 Studio - the Metrics view: the results of Project | Metrics (SdMetrics) - the project, its
  units, their classes and routines as a tree in the first column of a list (SdTreeList: a row
  indented by its level, the glyph that opens and closes it, a click on a column's header sorts by
  it), a column per metric that is on. A value over its upper limit is red, under its lower one blue,
  the name of a row with such a value bold. A double click or Enter opens its code (OnOpen). Hints tell what a column counts and a value's limits. Run / Run on Unit ask the IDE
  to compute them (OnRun), Options opens their page of Environment Options (OnOptions), Export
  writes them as HTML or CSV, Copy a row's values. A view made once (TSdView), docked by the IDE: its
  tool bar goes to its panel of the dock (TSdDockPanel.ToolBar), the dock's commands to the end of its
  menu (TAppBuilder.AddDockItems). }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, ComCtrls, CommCtrl, ToolWin,
  Menus, ActnList, Clipbrd, SdUI, SdIcons, SdMetrics, SdBaseView, SdTreeList;

type
  { UnitOnly: Run on Unit - the file shown, else the active project }
  TMetricRunEvent = procedure(Sender: TObject; UnitOnly: Boolean) of object;
  TMetricOpenEvent = TSdOpenEvent;

  TMetricsView = class(TSdView)
    Bar: TToolBar;
    tbRun: TToolButton;
    tbRunUnit: TToolButton;
    tbSep1: TToolButton;
    tbExpand: TToolButton;
    tbCollapse: TToolButton;
    tbOutside: TToolButton;
    tbSep2: TToolButton;
    tbExport: TToolButton;
    tbOptions: TToolButton;
    MetricList: TListView;
    Actions: TActionList;
    aMetRun: TAction;
    aMetRunUnit: TAction;
    aMetExpand: TAction;
    aMetCollapse: TAction;
    aMetOutside: TAction;
    aMetExport: TAction;
    aMetOptions: TAction;
    aMetGoto: TAction;
    aMetCopy: TAction;
    MetricsPopup: TPopupMenu;
    pmGoto: TMenuItem;
    pmCopy: TMenuItem;
    pmSep1: TMenuItem;
    pmRun: TMenuItem;
    pmRunUnit: TMenuItem;
    pmSep2: TMenuItem;
    pmExpand: TMenuItem;
    pmCollapse: TMenuItem;
    pmOutside: TMenuItem;
    pmSep3: TMenuItem;
    pmExport: TMenuItem;
    pmOptions: TMenuItem;
    procedure Command(Sender: TObject);
    procedure MetricListCustomDrawItem(Sender: TCustomListView; Item: TListItem;
      State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure MetricListColumnClick(Sender: TObject; Column: TListColumn);
    procedure MetricListCustomDrawSubItem(Sender: TCustomListView; Item: TListItem;
      SubItem: Integer; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure MetricListDblClick(Sender: TObject);
    procedure MetricListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure MetricListMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer);
  private
    FRoot: TMetricNode;
    FTree: TSdTreeList;                // the rows of FRoot
    FSettings: TMetricSettings;
    FIds: TMetricIds;                  // the columns: the metrics that are on
    FCols: array of TMetricId;         // the metric of each column after the first
    FCanRun, FCanRunUnit: Boolean;
    FOnRun: TMetricRunEvent;
    FOnOpen: TMetricOpenEvent;
    FOnOptions: TNotifyEvent;
    function NodeAt(Item: TListItem): TMetricNode;
    function SelectedNode: TMetricNode;
    procedure MakeColumns;
    procedure ExportResults;
    function RowText(N: TMetricNode): string;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure UpdateCommands; override;
    { the results of a run (the view owns Root from now on; nil: none), with the settings they were
      computed with }
    procedure ShowResults(Root: TMetricNode; const Settings: TMetricSettings);
    procedure Clear;
    { the settings changed in Environment Options: the columns, the limits' colours (values of a metric that
      was off come with the next run) }
    procedure SettingsChanged(const Settings: TMetricSettings);
    { what the IDE allows now: a run on the project, on the file shown }
    procedure SetState(CanRun, CanRunUnit: Boolean);
    { the counts for the status line: units, classes, routines, values outside their limits }
    function Summary: string;
    { the rows shown for the test instance's state dump: each its name after a '>' per level, '='
      and its values, '!' after a value outside its limits, '*' when chosen, then ';' }
    function DebugText: string;
    property Root: TMetricNode read FRoot;
    property OnRun: TMetricRunEvent read FOnRun write FOnRun;
    property OnOpen: TMetricOpenEvent read FOnOpen write FOnOpen;
    property OnOptions: TNotifyEvent read FOnOptions write FOnOptions;
  end;

implementation

uses
  SdFileNames;

{$R *.dfm}

const
  OpenedTag = 1;                       // TMetricNode.Tag: the row's children are shown
  UnderColor = TColor($00C06000);      // a value under its lower limit (over: UIErrorTabText)
  LevelIcons: array[TMetricLevel] of TSdIcon = (iiProcedure, iiClass, iiUnit, iiProject);

type
  { the tree of the metrics in the list }
  TMetricTree = class(TSdTreeList)
  private
    FView: TMetricsView;
  protected
    function ChildCount(Node: TObject): Integer; override;
    function Child(Node: TObject; I: Integer): TObject; override;
    function ParentOf(Node: TObject): TObject; override;
    function Opened(Node: TObject): Boolean; override;
    procedure SetOpened(Node: TObject; Value: Boolean); override;
    function RowShown(Node: TObject): Boolean; override;
    procedure RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings); override;
    function RowName(Node: TObject): string; override;
    procedure SortTree(Col: Integer; Desc: Boolean); override;
    function ColumnHint(Col: Integer): string; override;
    function CellHint(Node: TObject; Col: Integer): string; override;
  end;

function TMetricTree.ChildCount(Node: TObject): Integer;
begin
  Result := TMetricNode(Node).Count;
end;

function TMetricTree.Child(Node: TObject; I: Integer): TObject;
begin
  Result := TMetricNode(Node).Child(I);
end;

function TMetricTree.ParentOf(Node: TObject): TObject;
begin
  Result := TMetricNode(Node).Parent;
end;

function TMetricTree.Opened(Node: TObject): Boolean;
begin
  Result := TMetricNode(Node).Tag and OpenedTag <> 0;
end;

procedure TMetricTree.SetOpened(Node: TObject; Value: Boolean);
begin
  with TMetricNode(Node) do
    if Value then Tag := Tag or OpenedTag else Tag := Tag and not OpenedTag;
end;

{ a row is shown unless Only Outside Limits hides it: nothing outside its limits in it or below it }
function TMetricTree.RowShown(Node: TObject): Boolean;
var
  N: TMetricNode;
begin
  N := TMetricNode(Node);
  Result := not FView.aMetOutside.Checked or (N.Level = mlProject) or TreeOutside(N, FView.FSettings, FView.FIds);
end;

function TMetricTree.RowName(Node: TObject): string;
begin
  Result := TMetricNode(Node).Name;
end;

procedure TMetricTree.RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings);
var
  N: TMetricNode;
  K: Integer;
begin
  N := TMetricNode(Node);
  Caption := RowName(Node);
  Image := IconIndex(LevelIcons[N.Level]);
  for K := 0 to High(FView.FCols) do
    if FView.FCols[K] in N.Has then Cells.Add(MetricValueText(FView.FCols[K], N.Values[FView.FCols[K]]))
    else Cells.Add('');
end;

procedure TMetricTree.SortTree(Col: Integer; Desc: Boolean);
begin
  if Root = nil then Exit;
  if Col = 0 then SortMetricTree(TMetricNode(Root), miLOC, True, Desc)
  else if Col <= Length(FView.FCols) then SortMetricTree(TMetricNode(Root), FView.FCols[Col - 1], False, Desc);
end;

{ a column's header: what it counts }
function TMetricTree.ColumnHint(Col: Integer): string;
var
  M: TMetricId;
begin
  Result := '';
  if Col > Length(FView.FCols) then Exit;
  M := FView.FCols[Col - 1];
  Result := MetricDefs[M].Name + #13#10 + MetricDefs[M].Hint;
end;

{ a value: the metric, its limits, how a value of a level above was made }
function TMetricTree.CellHint(Node: TObject; Col: Integer): string;
var
  N: TMetricNode;
  M: TMetricId;
  S: TMetricSetting;
begin
  Result := '';
  if Col > Length(FView.FCols) then Exit;
  N := TMetricNode(Node);
  M := FView.FCols[Col - 1];
  if not (M in N.Has) then Exit;
  S := FView.FSettings[M];
  Result := MetricDefs[M].Name + ': ' + MetricValueText(M, N.Values[M]);
  if not (N.Level in MetricDefs[M].Levels) then
    Result := Result + ' (' + LowerCase(MetricAggrNames[S.Aggr]) + ' of the ' +
      LowerCase(MetricLevelNames[mlRoutine]) + 's, classes or units below)';
  if MetricCellOutside(N, M, FView.FSettings) > 0 then Result := Result + #13#10 + 'Over the upper limit: ' + MetricValueText(M, S.Upper)
  else if MetricCellOutside(N, M, FView.FSettings) < 0 then Result := Result + #13#10 + 'Under the lower limit: ' + MetricValueText(M, S.Lower);
end;

constructor TMetricsView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTree := TMetricTree.Create(MetricList);
  TMetricTree(FTree).FView := Self;
  FSettings := MetricDefaults;
  MakeColumns;
end;

destructor TMetricsView.Destroy;
begin
  FTree.Free;
  FRoot.Free;
  inherited Destroy;
end;

{ --- the rows --- }

function TMetricsView.NodeAt(Item: TListItem): TMetricNode;
begin
  if Item = nil then Result := nil else Result := TMetricNode(Item.Data);
end;

function TMetricsView.SelectedNode: TMetricNode;
begin
  Result := NodeAt(MetricList.Selected);
end;

procedure TMetricsView.MakeColumns;
var
  M: TMetricId;
  I: Integer;
  Captions: array of string;
begin
  FIds := [];
  SetLength(FCols, 0);
  for M := Low(TMetricId) to High(TMetricId) do
    if FSettings[M].On then
    begin
      Include(FIds, M);
      SetLength(FCols, Length(FCols) + 1);
      FCols[High(FCols)] := M;
    end;
  SetLength(Captions, Length(FCols));
  for I := 0 to High(FCols) do Captions[I] := MetricDefs[FCols[I]].Id;
  FTree.SetColumns(Captions);
end;

procedure TMetricsView.ShowResults(Root: TMetricNode; const Settings: TMetricSettings);
begin
  FTree.SetRoot(nil);
  if Root <> FRoot then FRoot.Free;
  FRoot := Root;
  FSettings := Settings;
  MakeColumns;
  FTree.SetRoot(FRoot);
end;

procedure TMetricsView.Clear;
begin
  ShowResults(nil, FSettings);
end;

procedure TMetricsView.SettingsChanged(const Settings: TMetricSettings);
begin
  ShowResults(FRoot, Settings);
end;

procedure TMetricsView.SetState(CanRun, CanRunUnit: Boolean);
begin
  FCanRun := CanRun;
  FCanRunUnit := CanRunUnit;
end;

function TMetricsView.Summary: string;
var
  Counts: array[TMetricLevel] of Integer;
  Outside: Integer;

  procedure Count(N: TMetricNode);
  var
    I: Integer;
  begin
    Inc(Counts[N.Level]);
    if NodeOutside(N, FSettings, FIds) and (N.Level in [mlRoutine, mlClass]) then Inc(Outside);
    for I := 0 to N.Count - 1 do Count(N.Child(I));
  end;

begin
  Result := '';
  if FRoot = nil then Exit;
  FillChar(Counts, SizeOf(Counts), 0);
  Outside := 0;
  Count(FRoot);
  Result := Format('%d units, %d classes, %d routines; %d outside their limits',
    [Counts[mlUnit], Counts[mlClass], Counts[mlRoutine], Outside]);
end;

function TMetricsView.DebugText: string;
var
  I, K: Integer;
  N: TMetricNode;
  S: string;
begin
  Result := '';
  for I := 0 to FTree.RowCount - 1 do
  begin
    N := TMetricNode(FTree.RowNode(I));
    S := StringOfChar('>', FTree.RowDepth(I)) + N.Name + '=';
    for K := 0 to High(FCols) do
    begin
      if K > 0 then S := S + ',';
      if FCols[K] in N.Has then
      begin
        S := S + MetricValueText(FCols[K], N.Values[FCols[K]]);
        if MetricCellOutside(N, FCols[K], FSettings) <> 0 then S := S + '!';
      end;
    end;
    if FTree.RowSelected(I) then S := S + '*';
    Result := Result + S + ';';
  end;
end;

{ the name bold when the row has a value outside its limits }
procedure TMetricsView.MetricListCustomDrawItem(Sender: TCustomListView; Item: TListItem;
  State: TCustomDrawState; var DefaultDraw: Boolean);
var
  N: TMetricNode;
begin
  DefaultDraw := True;
  N := NodeAt(Item);
  if (N <> nil) and NodeOutside(N, FSettings, FIds) then Sender.Canvas.Font.Style := [fsBold]
  else Sender.Canvas.Font.Style := [];
end;

{ a value outside its limits: red over the upper one, blue under the lower one, bold }
procedure TMetricsView.MetricListCustomDrawSubItem(Sender: TCustomListView; Item: TListItem;
  SubItem: Integer; State: TCustomDrawState; var DefaultDraw: Boolean);
var
  N: TMetricNode;
  M: TMetricId;
begin
  DefaultDraw := True;
  N := NodeAt(Item);
  { as an RGB value: never equal to the canvas's own colour (a system colour), so that the list is told
    of it - a colour the canvas already had would leave the cell before's in the list's drawing }
  Sender.Canvas.Font.Style := [];
  Sender.Canvas.Font.Color := ColorToRGB(MetricList.Font.Color);
  if (N = nil) or (SubItem < 1) or (SubItem > Length(FCols)) then Exit;
  M := FCols[SubItem - 1];
  case MetricCellOutside(N, M, FSettings) of
    1:
      begin
        Sender.Canvas.Font.Color := UIErrorTabText;
        Sender.Canvas.Font.Style := [fsBold];
      end;
    -1:
      begin
        Sender.Canvas.Font.Color := UnderColor;
        Sender.Canvas.Font.Style := [fsBold];
      end;
  end;
end;

procedure TMetricsView.MetricListMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  FTree.MouseDown(Button, X, Y);
end;

procedure TMetricsView.MetricListDblClick(Sender: TObject);
begin
  if FTree.DblClickOpens then RunCommand(aMetGoto);
end;

procedure TMetricsView.MetricListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  CommandKey(Key, Shift, False, aMetGoto, nil, nil);
  if Key <> 0 then FTree.KeyDown(Key);
end;

procedure TMetricsView.MetricListColumnClick(Sender: TObject; Column: TListColumn);
begin
  FTree.ColumnClick(Column);
end;

{ --- the commands --- }


procedure TMetricsView.UpdateCommands;
var
  N: TMetricNode;
begin
  N := SelectedNode;
  aMetRun.Enabled := FCanRun;
  aMetRunUnit.Enabled := FCanRunUnit;
  aMetExpand.Enabled := FRoot <> nil;
  aMetCollapse.Enabled := FRoot <> nil;
  aMetExport.Enabled := FRoot <> nil;
  aMetGoto.Enabled := (N <> nil) and (N.FileName <> '') and (N.Line > 0);
  aMetCopy.Enabled := N <> nil;
end;


function TMetricsView.RowText(N: TMetricNode): string;
var
  K: Integer;
begin
  Result := N.Name;
  for K := 0 to High(FCols) do
  begin
    Result := Result + #9 + MetricDefs[FCols[K]].Id + '=';
    if FCols[K] in N.Has then Result := Result + MetricValueText(FCols[K], N.Values[FCols[K]]);
  end;
end;

procedure TMetricsView.ExportResults;
var
  D: TSdFileDialog;
begin
  if FRoot = nil then Exit;
  D := TSdFileDialog.Create(Self);
  try
    D.Title := 'Export Metrics';
    D.Filter := 'HTML file (*.html)|*.html|CSV file (*.csv)|*.csv';
    D.DefaultExt := 'html';
    D.FileName := ChangeFileExt(FRoot.Name, '') + '-metrics.html';
    if not D.ExecuteSave then Exit;
    if SameText(ExtractFileExt(D.FileName), '.csv') then
      WriteFileU(D.FileName, MetricsCsv(FRoot, FIds))
    else
      WriteFileU(D.FileName, MetricsHtml(FRoot, FSettings, FIds, 'Metrics of ' + FRoot.Name));
  finally
    D.Free;
  end;
end;

procedure TMetricsView.Command(Sender: TObject);
begin
  if Sender = aMetRun then
  begin
    if Assigned(FOnRun) then FOnRun(Self, False);
  end
  else if Sender = aMetRunUnit then
  begin
    if Assigned(FOnRun) then FOnRun(Self, True);
  end
  else if (Sender = aMetExpand) or (Sender = aMetCollapse) then
  begin
    FTree.OpenAll(Sender = aMetExpand);
  end
  else if Sender = aMetOutside then
  begin
    aMetOutside.Checked := not aMetOutside.Checked;
    { what is outside the limits is shown opened }
    if aMetOutside.Checked then FTree.OpenAll(True) else FTree.Fill;
  end
  else if Sender = aMetExport then
    ExportResults
  else if Sender = aMetOptions then
  begin
    if Assigned(FOnOptions) then FOnOptions(Self);
  end
  else if Sender = aMetGoto then
  begin
    if (SelectedNode <> nil) and Assigned(FOnOpen) then
      FOnOpen(Self, SelectedNode.FileName, SelectedNode.Line);
  end
  else if Sender = aMetCopy then
    if SelectedNode <> nil then Clipboard.AsText := RowText(SelectedNode);
end;

end.
