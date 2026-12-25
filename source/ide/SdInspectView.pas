{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit SdInspectView;

{ D6 Studio - the Inspect Project view (Project | Inspect Project): what the code inspections and the hints of unused
  code found in a project's files, as a tree - by inspection, by unit or by folder - with the counts of what is new,
  known (in the project's baseline) and fixed (in it and found no more). A finding opens its code; the chosen ones -
  a row's own, or every one shown below it - are fixed or put into the baseline. The runs and what the commands do are
  the main form's (SdInspectTools); the rows a TSdTreeList's. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, ComCtrls, CommCtrl, ToolWin,
  Menus, ActnList, SdUI, SdIcons, SdBaseView, SdTreeList, SdProjectInspect, SdInspectRun;

const
  { InspectGrouping's values }
  igInspection = 0;
  igUnit = 1;
  igFolder = 2;

type
  { a row: a project, a group of findings, a finding, a file that was not inspected }
  TInspectNode = class
  private
    FParent: TInspectNode;
    FItems: TList;
    FOpened: Boolean;
    FCounts: array[TFindingState] of Integer;
  public
    Caption: string;
    Key: string;                     // a group of an inspection: its key
    Image: TSdIcon;
    Run: TSdInspectRun;
    Finding: TFinding;
    Skipped: TNotInspected;
    constructor Create(AParent: TInspectNode; const ACaption: string; AImage: TSdIcon);
    destructor Destroy; override;
    function Count: Integer;
    function Child(I: Integer): TInspectNode;
    function CountOf(State: TFindingState): Integer;
  end;

  { the commands of the view, done by the main form's TSdInspectTools: Run on the active project or the group, the
    others on Node's findings }
  TInspectCommand = (icRun, icRunGroup, icFix, icAccept, icAcceptAll, icLeaveOut, icTakeRules);
  TInspectCommandEvent = procedure(Command: TInspectCommand; Node: TInspectNode) of object;
  TInspectEnabledFunc = function(Command: TInspectCommand; Node: TInspectNode): Boolean of object;

  TInspectView = class(TSdView)
    Bar: TToolBar;
    tbInsRun: TToolButton;
    tbInsRunGroup: TToolButton;
    tbInsSep1: TToolButton;
    tbInsNewOnly: TToolButton;
    tbInsExpand: TToolButton;
    tbInsCollapse: TToolButton;
    tbInsSep2: TToolButton;
    tbInsFix: TToolButton;
    tbInsAcceptAll: TToolButton;
    tbInsExport: TToolButton;
    FindingList: TListView;
    Actions: TActionList;
    aInsRun: TAction;
    aInsRunGroup: TAction;
    aInsNewOnly: TAction;
    aInsFix: TAction;
    aInsAcceptAll: TAction;
    aInsExpand: TAction;
    aInsCollapse: TAction;
    aInsExport: TAction;
    aInsGoto: TAction;
    aInsCopy: TAction;
    aInsAccept: TAction;
    aInsLeaveOut: TAction;
    aInsTakeRules: TAction;
    aInsByInspection: TAction;
    aInsByUnit: TAction;
    aInsByFolder: TAction;
    InspectPopup: TPopupMenu;
    pmInsGoto: TMenuItem;
    pmInsCopy: TMenuItem;
    pmInsSep1: TMenuItem;
    pmInsFix: TMenuItem;
    pmInsAccept: TMenuItem;
    pmInsLeaveOut: TMenuItem;
    pmInsSep2: TMenuItem;
    pmInsRun: TMenuItem;
    pmInsRunGroup: TMenuItem;
    pmInsAcceptAll: TMenuItem;
    pmInsTakeRules: TMenuItem;
    pmInsSep3: TMenuItem;
    pmInsNewOnly: TMenuItem;
    pmInsByInspection: TMenuItem;
    pmInsByUnit: TMenuItem;
    pmInsByFolder: TMenuItem;
    pmInsExpand: TMenuItem;
    pmInsCollapse: TMenuItem;
    pmInsSep4: TMenuItem;
    pmInsExport: TMenuItem;
    procedure Command(Sender: TObject);
    procedure FindingListColumnClick(Sender: TObject; Column: TListColumn);
    procedure FindingListCustomDrawItem(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure FindingListDblClick(Sender: TObject);
    procedure FindingListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FindingListMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
  private
    FTree: TSdTreeList;
    FRoot: TInspectNode;
    FRuns: TList;                    // the runs shown (TSdInspectRun, not the view's)
    FOnCommand: TInspectCommandEvent;
    FOnEnabled: TInspectEnabledFunc;
    FOnOpen: TSdOpenEvent;
    procedure Build;
    procedure ExportResults;
    function NodeText(N: TInspectNode): string;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure UpdateCommands; override;
    { the findings of Runs (none: an empty view); the rows open before stay open }
    procedure ShowRuns(Runs: TList);
    function SelectedNode: TInspectNode;
    { the findings of Node that are shown (New Only) into List; Node nil: every one }
    procedure CollectFindings(Node: TInspectNode; List: TList);
    { the rows for the test instance's state dump: a '>' per level, the name, '=' new,known,fixed, '*' when chosen, ';' }
    function DebugText: string;
    property OnCommand: TInspectCommandEvent read FOnCommand write FOnCommand;
    property OnEnabled: TInspectEnabledFunc read FOnEnabled write FOnEnabled;
    property OnOpen: TSdOpenEvent read FOnOpen write FOnOpen;
  end;

var
  { how the findings are shown (kept in the settings) }
  InspectGrouping: Integer = igInspection;
  InspectNewOnly: Boolean = False;

implementation

uses
  SdFileNames, SdEncoding, SdHash;

{$R *.dfm}

const
  StateIcons: array[Boolean] of TSdIcon = (iiWarning, iiHint);

type
  TInspectTree = class(TSdTreeList)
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

{ --- TInspectNode --- }

constructor TInspectNode.Create(AParent: TInspectNode; const ACaption: string; AImage: TSdIcon);
begin
  inherited Create;
  FItems := TList.Create;
  FParent := AParent;
  Caption := ACaption;
  Image := AImage;
  if AParent <> nil then
  begin
    AParent.FItems.Add(Self);
    Run := AParent.Run;
  end;
end;

destructor TInspectNode.Destroy;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do Child(I).Free;
  FItems.Free;
  inherited Destroy;
end;

function TInspectNode.Count: Integer;
begin
  Result := FItems.Count;
end;

function TInspectNode.Child(I: Integer): TInspectNode;
begin
  Result := TInspectNode(FItems[I]);
end;

function TInspectNode.CountOf(State: TFindingState): Integer;
begin
  Result := FCounts[State];
end;

{ --- TInspectTree --- }

function TInspectTree.ChildCount(Node: TObject): Integer;
begin
  Result := TInspectNode(Node).Count;
end;

function TInspectTree.Child(Node: TObject; I: Integer): TObject;
begin
  Result := TInspectNode(Node).Child(I);
end;

function TInspectTree.ParentOf(Node: TObject): TObject;
begin
  Result := TInspectNode(Node).FParent;
end;

function TInspectTree.Opened(Node: TObject): Boolean;
begin
  Result := TInspectNode(Node).FOpened;
end;

procedure TInspectTree.SetOpened(Node: TObject; Value: Boolean);
begin
  TInspectNode(Node).FOpened := Value;
end;

function TInspectTree.RowShown(Node: TObject): Boolean;
begin
  Result := not InspectNewOnly or (TInspectNode(Node).CountOf(fsNew) > 0);
end;

function TInspectTree.RowName(Node: TObject): string;
begin
  Result := TInspectNode(Node).Caption;
end;

procedure TInspectTree.RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings);
var
  S: TFindingState;
  N: TInspectNode;
begin
  N := TInspectNode(Node);
  Caption := RowName(Node);
  Image := IconIndex(N.Image);
  for S := Low(S) to High(S) do
    if N.CountOf(S) > 0 then Cells.Add(IntToStr(N.CountOf(S))) else Cells.Add('');
end;

var
  NodesCol: Integer;                  // CompareNodes': the column, 0 the names
  NodesDesc: Boolean;

{ findings by their file and line, groups by their names; by a count: then so }
function CompareNodes(Item1, Item2: Pointer): Integer;
var
  A, B: TInspectNode;
begin
  A := TInspectNode(Item1);
  B := TInspectNode(Item2);
  Result := 0;
  if NodesCol > 0 then Result := A.FCounts[TFindingState(NodesCol - 1)] - B.FCounts[TFindingState(NodesCol - 1)];
  if NodesDesc then Result := -Result;
  if Result <> 0 then Exit;
  if (A.Finding <> nil) and (B.Finding <> nil) then
  begin
    Result := AnsiCompareText(A.Finding.Rel, B.Finding.Rel);
    if Result = 0 then Result := A.Finding.Error.Line - B.Finding.Error.Line;
    if Result = 0 then Result := A.Finding.Error.Col - B.Finding.Error.Col;
  end
  else Result := AnsiCompareText(A.Caption, B.Caption);
  if NodesDesc and (NodesCol = 0) then Result := -Result;
end;

procedure SortNodes(N: TInspectNode);
var
  I: Integer;
begin
  N.FItems.Sort(CompareNodes);
  for I := 0 to N.Count - 1 do SortNodes(N.Child(I));
end;

procedure TInspectTree.SortTree(Col: Integer; Desc: Boolean);
begin
  if Root = nil then Exit;
  NodesCol := Col;
  NodesDesc := Desc;
  SortNodes(TInspectNode(Root));
end;

function TInspectTree.ColumnHint(Col: Integer): string;
begin
  case Col of
    1: Result := 'New: found, and not in the project''s baseline';
    2: Result := 'Known: found, and in the project''s baseline';
    3: Result := 'Fixed: in the project''s baseline, and not found any more';
  else
    Result := '';
  end;
end;

function TInspectTree.CellHint(Node: TObject; Col: Integer): string;
var
  F: TFinding;
begin
  Result := '';
  F := TInspectNode(Node).Finding;
  if (F <> nil) and (F.State = fsNew) and (F.SameNew < F.Same) then
    Result := Format('%d of %d findings that are the same are new', [F.SameNew, F.Same]);
end;

{ --- the view --- }

constructor TInspectView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FRuns := TList.Create;
  FTree := TInspectTree.Create(FindingList);
  FTree.ShowRoot := False;
  FTree.SetColumns([StateNames[fsNew], StateNames[fsKnown], StateNames[fsFixed]]);
end;

destructor TInspectView.Destroy;
begin
  FTree.Free;
  FRoot.Free;
  FRuns.Free;
  inherited Destroy;
end;

procedure TInspectView.ShowRuns(Runs: TList);
begin
  FRuns.Clear;
  if Runs <> nil then FRuns.Assign(Runs);
  Build;
end;

{ the rows of the runs' findings, grouped; those open before, by their names, open again }
procedure TInspectView.Build;
var
  Open: TTextMap;
  Root, Top, G: TInspectNode;
  Groups: TTextMap;
  Run: TSdInspectRun;
  F: TFinding;
  I, K: Integer;

  function PathOf(N: TInspectNode): string;
  begin
    Result := '';
    while (N <> nil) and (N.FParent <> nil) do
    begin
      Result := N.Caption + #9 + Result;
      N := N.FParent;
    end;
  end;

  procedure Remember(N: TInspectNode);
  var
    J: Integer;
  begin
    if N.FOpened then Open.Add(PathOf(N));
    for J := 0 to N.Count - 1 do Remember(N.Child(J));
  end;

  procedure Restore(N: TInspectNode);
  var
    J: Integer;
  begin
    if Open.Has(PathOf(N)) then N.FOpened := True;
    for J := 0 to N.Count - 1 do Restore(N.Child(J));
  end;

  { the group Name of Parent, made when it is not there; Id tells it from the others }
  function Group(Parent: TInspectNode; const Id, Name: string; Image: TSdIcon): TInspectNode;
  var
    Obj: TObject;
  begin
    if Groups.Find(Id, Obj) then
    begin
      Result := TInspectNode(Obj);
      Exit;
    end;
    Result := TInspectNode.Create(Parent, Name, Image);
    Groups.Add(Id, Result);
  end;

  function FindingText(F: TFinding; WithFile: Boolean): string;
  begin
    if F.Error.Line > 0 then Result := '(' + IntToStr(F.Error.Line) + ')' else Result := '';
    if WithFile then Result := F.Rel + Result;
    if F.Routine <> '' then
    begin
      if Result <> '' then Result := Result + ' ';
      Result := Result + F.Routine;
    end;
    if Result <> '' then Result := Result + ': ';
    { a fixed one is known by what the baseline has of it }
    if F.Error.Msg <> '' then Result := Result + F.Error.Msg
    else if F.Name <> '' then Result := Result + F.Name
    else if F.Code <> '' then Result := Result + F.Code
    else Result := Result + InspectionCaption(F.Key);
  end;

  procedure AddFinding(F: TFinding);
  var
    N: TInspectNode;
    Dir: string;
    Icon: TSdIcon;
  begin
    case InspectGrouping of
      igUnit: G := Group(Top, 'u' + F.Rel, F.Rel, iiUnit);
      igFolder:
        begin
          Dir := ExcludeTrailingPathDelimiter(ExtractFilePath(F.Rel));
          if Dir = '' then Dir := '.';
          G := Group(Group(Top, 'f' + Dir, Dir, iiFolder), 'u' + F.Rel, ExtractFileName(F.Rel), iiUnit);
        end;
    else
      G := Group(Top, 'i' + F.Key, InspectionCaption(F.Key), StateIcons[F.IsHint]);
      G.Key := F.Key;
    end;
    Icon := StateIcons[F.IsHint];
    if F.State = fsFixed then Icon := iiTestPassed;
    N := TInspectNode.Create(G, FindingText(F, G.Key <> ''), Icon);
    N.Finding := F;
    while N <> nil do
    begin
      Inc(N.FCounts[F.State]);
      N := N.FParent;
    end;
  end;

begin
  Open := TTextMap.Create(64);
  Groups := TTextMap.Create(256);
  try
    if FRoot <> nil then Remember(FRoot);
    Root := TInspectNode.Create(nil, '', iiNone);
    for I := 0 to FRuns.Count - 1 do
    begin
      Run := TSdInspectRun(FRuns[I]);
      Groups.Clear;
      Top := TInspectNode.Create(Root, Run.ProjectName, iiProject);
      Top.Run := Run;
      Top.FOpened := True;
      for K := 0 to Run.Inspection.Count - 1 do
      begin
        F := Run.Inspection[K];
        AddFinding(F);
      end;
      if Run.Inspection.NotInspectedCount > 0 then
      begin
        G := TInspectNode.Create(Top, 'Not inspected', iiError);
        for K := 0 to Run.Inspection.NotInspectedCount - 1 do
          with Run.Inspection.NotInspected[K] do
          begin
            if Line > 0 then
              TInspectNode.Create(G, Format('%s(%d): %s', [Rel, Line, Reason]), iiFile).Skipped := Run.Inspection.NotInspected[K]
            else
              TInspectNode.Create(G, Format('%s: %s', [Rel, Reason]), iiFile).Skipped := Run.Inspection.NotInspected[K];
          end;
      end;
    end;
    Restore(Root);
    { one order from the start: what is new first }
    NodesCol := 1;
    NodesDesc := True;
    SortNodes(Root);
    FTree.SetRoot(nil);
    FRoot.Free;
    FRoot := Root;
    FTree.SetRoot(FRoot);
  finally
    Groups.Free;
    Open.Free;
  end;
end;

function TInspectView.SelectedNode: TInspectNode;
begin
  Result := TInspectNode(FTree.Selected);
end;

procedure TInspectView.CollectFindings(Node: TInspectNode; List: TList);
var
  I: Integer;
begin
  if Node = nil then Node := FRoot;
  if Node = nil then Exit;
  if (Node.Finding <> nil) and (not InspectNewOnly or (Node.Finding.State = fsNew)) then List.Add(Node.Finding);
  for I := 0 to Node.Count - 1 do CollectFindings(Node.Child(I), List);
end;

function TInspectView.NodeText(N: TInspectNode): string;
var
  S: TFindingState;
begin
  if N.Finding <> nil then
    Result := Format('[%s] %s(%d): %s', [StateNames[N.Finding.State], N.Finding.FileName, N.Finding.Error.Line,
      N.Caption])
  else
  begin
    Result := N.Caption;
    for S := Low(S) to High(S) do Result := Result + #9 + StateNames[S] + '=' + IntToStr(N.CountOf(S));
  end;
end;

function TInspectView.DebugText: string;
var
  I: Integer;
  N: TInspectNode;
begin
  Result := '';
  for I := 0 to FTree.RowCount - 1 do
  begin
    N := TInspectNode(FTree.RowNode(I));
    Result := Result + StringOfChar('>', FTree.RowDepth(I)) + N.Caption + Format('=%d,%d,%d', [N.CountOf(fsNew),
      N.CountOf(fsKnown), N.CountOf(fsFixed)]);
    if FTree.RowSelected(I) then Result := Result + '*';
    Result := Result + ';';
  end;
end;

{ --- the list's events --- }

{ a row with something new is bold, once there is a baseline to be new against }
procedure TInspectView.FindingListCustomDrawItem(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState;
  var DefaultDraw: Boolean);
var
  N: TInspectNode;
begin
  DefaultDraw := True;
  N := TInspectNode(FTree.NodeAt(Item));
  if (N <> nil) and (N.CountOf(fsNew) > 0) and (N.Run <> nil) and (N.Run.Baseline <> nil) then
    Sender.Canvas.Font.Style := [fsBold]
  else Sender.Canvas.Font.Style := [];
end;

procedure TInspectView.FindingListColumnClick(Sender: TObject; Column: TListColumn);
begin
  FTree.ColumnClick(Column);
end;

procedure TInspectView.FindingListMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FTree.MouseDown(Button, X, Y);
end;

procedure TInspectView.FindingListDblClick(Sender: TObject);
begin
  if FTree.DblClickOpens then RunCommand(aInsGoto);
end;

procedure TInspectView.FindingListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  CommandKey(Key, Shift, False, aInsGoto, nil, nil);
  if Key <> 0 then FTree.KeyDown(Key);
end;

{ --- the commands --- }

procedure TInspectView.UpdateCommands;
var
  N: TInspectNode;

  function Can(C: TInspectCommand): Boolean;
  begin
    Result := Assigned(FOnEnabled) and FOnEnabled(C, N);
  end;

begin
  N := SelectedNode;
  aInsRun.Enabled := Can(icRun);
  aInsRunGroup.Enabled := Can(icRunGroup);
  aInsFix.Enabled := Can(icFix);
  aInsAccept.Enabled := Can(icAccept);
  aInsAcceptAll.Enabled := Can(icAcceptAll);
  aInsLeaveOut.Enabled := Can(icLeaveOut);
  aInsTakeRules.Enabled := Can(icTakeRules);
  aInsExpand.Enabled := FRuns.Count > 0;
  aInsCollapse.Enabled := FRuns.Count > 0;
  aInsExport.Enabled := FRuns.Count > 0;
  aInsCopy.Enabled := N <> nil;
  aInsGoto.Enabled := (N <> nil) and ((N.Skipped <> nil) or (N.Finding <> nil) and (N.Finding.State <> fsFixed));
  aInsNewOnly.Checked := InspectNewOnly;
  aInsByInspection.Checked := InspectGrouping = igInspection;
  aInsByUnit.Checked := InspectGrouping = igUnit;
  aInsByFolder.Checked := InspectGrouping = igFolder;
end;

procedure TInspectView.ExportResults;
var
  D: TSdFileDialog;
  S: string;
  I: Integer;
begin
  D := TSdFileDialog.Create(Self);
  try
    D.Title := 'Export Findings';
    D.Filter := 'CSV file (*.csv)|*.csv';
    D.DefaultExt := 'csv';
    D.FileName := ChangeFileExt(TSdInspectRun(FRuns[0]).ProjectName, '') + '-inspection.csv';
    if not D.ExecuteSave then Exit;
    S := '';
    for I := 0 to FRuns.Count - 1 do S := S + FindingsCsv(TSdInspectRun(FRuns[I]).Inspection, I = 0);
    WriteFileU(D.FileName, #$EF#$BB#$BF + S);
  finally
    D.Free;
  end;
end;

procedure TInspectView.Command(Sender: TObject);
var
  N: TInspectNode;
  L: TList;
  I: Integer;
  S: string;

  procedure Tell(C: TInspectCommand);
  begin
    if Assigned(FOnCommand) then FOnCommand(C, N);
  end;

begin
  N := SelectedNode;
  if Sender = aInsRun then Tell(icRun)
  else if Sender = aInsRunGroup then Tell(icRunGroup)
  else if Sender = aInsFix then Tell(icFix)
  else if Sender = aInsAccept then Tell(icAccept)
  else if Sender = aInsAcceptAll then Tell(icAcceptAll)
  else if Sender = aInsLeaveOut then Tell(icLeaveOut)
  else if Sender = aInsTakeRules then Tell(icTakeRules)
  else if (Sender = aInsExpand) or (Sender = aInsCollapse) then FTree.OpenAll(Sender = aInsExpand)
  else if Sender = aInsNewOnly then
  begin
    InspectNewOnly := not InspectNewOnly;
    FTree.Fill;
  end
  else if Sender = aInsExport then ExportResults
  else if Sender = aInsGoto then
  begin
    if (N = nil) or not Assigned(FOnOpen) then Exit;
    if N.Finding <> nil then FOnOpen(Self, N.Finding.FileName, N.Finding.Error.Line)
    else if N.Skipped <> nil then FOnOpen(Self, N.Skipped.FileName, N.Skipped.Line);
  end
  else if Sender = aInsCopy then
  begin
    if N = nil then Exit;
    L := TList.Create;
    try
      S := NodeText(N);
      if N.Finding = nil then
      begin
        CollectFindings(N, L);
        for I := 0 to L.Count - 1 do
          with TFinding(L[I]) do
            S := S + #13#10 + Format('[%s] %s(%d): %s', [StateNames[State], FileName, Error.Line, Error.Msg]);
      end;
      UIClipboardSetText(IdeTextToWide(S));
    finally
      L.Free;
    end;
  end
  else
  begin
    if Sender = aInsByUnit then InspectGrouping := igUnit
    else if Sender = aInsByFolder then InspectGrouping := igFolder
    else InspectGrouping := igInspection;
    Build;
  end;
end;

end.
