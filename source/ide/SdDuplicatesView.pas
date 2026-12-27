{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit SdDuplicatesView;

{ D6 Studio - the Duplicate Code view (Project | Find Duplicate Code): the copies found in a project's code - those that
  differ first, then the same ones - as a tree, a group's places below it, with how large a group is and what differs in
  it. Beside the tree the chosen place is compared with its group's first one, the names that stand for one another taken
  as the same. A place opens its code; a group is accepted into the project's baseline or merged into one routine, a
  change in the comparison taken over into the other copy. The runs and what the commands do are the main form's
  (SdDuplicateTools); the rows a TSdTreeList's. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ComCtrls, ExtCtrls, ToolWin, Menus,
  ActnList, SdUI, SdIcons, SdTreeList, SdDiffView, SdTextDiff, SdProjectInspect, SdDuplicates, SdDuplicateRun;

type
  { a row: a project, a kind of copies, a group, one of its places }
  TDupNode = class(TSdTreeNode)
  public
    Run: TSdDuplicateRun;
    Group: TDupGroup;
    Place: Integer;                  // the group's place; -1: the group
    Order: Integer;                  // as the search gives them
    NewCount: Integer;               // the new groups in it
    Note: Boolean;                   // says that a project has no copies
    constructor Create(AParent: TDupNode; const ACaption: string; AImage: TSdIcon);
  end;

  { the commands of the view, done by the main form's TSdDuplicateTools: Run on the active project or the group, the
    others on Node's group; dcTakeLeft changes the left text as the right one is, dcTakeRight the right one }
  TDupCommand = (dcRun, dcRunGroup, dcAccept, dcAcceptAll, dcMerge, dcTakeLeft, dcTakeRight, dcLeast);
  TDupCommandEvent = procedure(Command: TDupCommand; Node: TDupNode) of object;
  TDupEnabledFunc = function(Command: TDupCommand; Node: TDupNode): Boolean of object;

  TDuplicatesView = class(TSdDiffView)
    Bar: TToolBar;
    tbDupRun: TToolButton;
    tbDupRunGroup: TToolButton;
    tbDupSep1: TToolButton;
    tbDupNewOnly: TToolButton;
    tbDupSmall: TToolButton;
    tbDupSideBySide: TToolButton;
    tbDupSep2: TToolButton;
    tbDupMerge: TToolButton;
    tbDupAcceptAll: TToolButton;
    tbDupExport: TToolButton;
    CopyList: TListView;
    Splitter: TSplitter;
    DiffHost: TPanel;
    PairLabel: TPanel;
    PairLine: TPanel;
    Actions: TActionList;
    aDupRun: TAction;
    aDupRunGroup: TAction;
    aDupNewOnly: TAction;
    aDupSmall: TAction;
    aDupSideBySide: TAction;
    aDupMerge: TAction;
    aDupAcceptAll: TAction;
    aDupExport: TAction;
    aDupGoto: TAction;
    aDupCopy: TAction;
    aDupAccept: TAction;
    aDupTakeRight: TAction;
    aDupTakeLeft: TAction;
    aDupNextChange: TAction;
    aDupPrevChange: TAction;
    CopyPopup: TPopupMenu;
    pmDupGoto: TMenuItem;
    pmDupCopy: TMenuItem;
    pmDupSep1: TMenuItem;
    pmDupMerge: TMenuItem;
    pmDupAccept: TMenuItem;
    pmDupSep2: TMenuItem;
    pmDupRun: TMenuItem;
    pmDupRunGroup: TMenuItem;
    pmDupAcceptAll: TMenuItem;
    pmDupSep3: TMenuItem;
    pmDupNewOnly: TMenuItem;
    pmDupSmall: TMenuItem;
    pmDupExport: TMenuItem;
    ComparePopup: TPopupMenu;
    pmCmpTakeRight: TMenuItem;
    pmCmpTakeLeft: TMenuItem;
    pmCmpSep1: TMenuItem;
    pmCmpNext: TMenuItem;
    pmCmpPrev: TMenuItem;
    pmCmpSideBySide: TMenuItem;
    procedure Command(Sender: TObject);
    procedure CopyListChange(Sender: TObject; Item: TListItem; Change: TItemChange);
    procedure CopyListColumnClick(Sender: TObject; Column: TListColumn);
    procedure CopyListCustomDrawItem(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure CopyListDblClick(Sender: TObject);
    procedure CopyListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure CopyListMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
  private
    FTree: TSdTreeList;
    FRoot: TDupNode;
    FRuns: TList;                    // the runs shown (TSdDuplicateRun, not the view's)
    FFilling: Boolean;
    FShownRun: TSdDuplicateRun;      // the comparison shown: its run and two places (nil: none) ...
    FShown: array[TDiffSide] of TDupPlace;
    FShownStart: array[TDiffSide] of Integer;   // ... where the text shown begins in its file (0-based offset)
    FOnCommand: TDupCommandEvent;
    FOnEnabled: TDupEnabledFunc;
    procedure ShowPair;
    { the row of the group (and its place) chosen, else of the first group }
    procedure ChooseRow(Kind: TDupKind; Order, Place: Integer);
    procedure SelectRow(Row: Integer);
    procedure ExportResults;
  protected
    procedure OpenPaneLine; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure UpdateCommands; override;
    { the copies of Runs (none: an empty view); the rows open before stay open }
    procedure ShowRuns(Runs: TList);
    function SelectedNode: TDupNode;
    { the copies of the routine around offset Ofs of FileName's text chosen, those that differ before the others; False:
      it has none }
    function ChooseAt(const FileName: string; Ofs: Integer): Boolean;
    { the change of the comparison the caret is on: Place's text with it made as in the other place (Side: whose text
      changes). False: the caret is on none }
    function TakenOver(Side: TDiffSide; out FileName, OldText, NewText: string): Boolean;
    { the two places compared; nil: none }
    function ShownPlace(Side: TDiffSide): TDupPlace;
    { the rows for the test instance's state dump: a '>' per level, the name, '=' the values, '*' when chosen, ';' }
    function DebugText: string;
    property OnCommand: TDupCommandEvent read FOnCommand write FOnCommand;
    property OnEnabled: TDupEnabledFunc read FOnEnabled write FOnEnabled;
  end;

var
  { how the copies are shown (kept in the settings) }
  DuplicatesNewOnly: Boolean = False;
  DuplicatesLeast: Integer = DupLeastSize;

implementation

uses
  SdFileNames, SdEncoding, SdHash, SdPasLex, SdDiffPane;

{$R *.dfm}

const
  KindCaptions: array[TDupKind] of string = ('Copies', 'Copies That Differ');
  KindOrder: array[0..1] of TDupKind = (duDiffer, duCopies);
  MarginLines = 3;                   // of the routine, shown around a copy
  colLines = 1;
  colPlaces = 2;
  colNames = 3;
  colValues = 4;
  colChanges = 5;

type
  TDupTree = class(TSdNodeTree)
  protected
    function RowShown(Node: TObject): Boolean; override;
    procedure RowValues(Node: TSdTreeNode; Cells: TStrings); override;
    procedure SortTree(Col: Integer; Desc: Boolean); override;
    function ColumnHint(Col: Integer): string; override;
  end;

{ the value of a group's row in column Col }
function ValueOf(N: TDupNode; Col: Integer): Integer;
begin
  Result := 0;
  { a project, a kind: their names say how many groups there are }
  if N.Group = nil then Exit;
  if N.Place >= 0 then
  begin
    if Col = colLines then Result := N.Group[N.Place].LastLine - N.Group[N.Place].Line + 1;
    Exit;
  end;
  case Col of
    colLines: Result := N.Group.Lines;
    colPlaces: Result := N.Group.Count;
    colNames: Result := N.Group.Names;
    colValues: Result := N.Group.Values;
    colChanges: Result := N.Group.Differences;
  end;
end;

{ --- TDupNode, TDupTree --- }

constructor TDupNode.Create(AParent: TDupNode; const ACaption: string; AImage: TSdIcon);
begin
  inherited Create(AParent, ACaption, AImage);
  Place := -1;
  if AParent = nil then Exit;
  Run := AParent.Run;
  Group := AParent.Group;
  Order := AParent.Count;
end;

function TDupTree.RowShown(Node: TObject): Boolean;
begin
  if DuplicatesNewOnly then Result := TDupNode(Node).NewCount > 0
  { a kind nothing was found of }
  else Result := (TDupNode(Node).Group <> nil) or TDupNode(Node).Note or (TDupNode(Node).Parent = nil) or (TDupNode(Node).Parent.Parent = nil) or
    (TDupNode(Node).Count > 0);
end;

procedure TDupTree.RowValues(Node: TSdTreeNode; Cells: TStrings);
var
  C, V: Integer;
begin
  for C := colLines to colChanges do
  begin
    V := ValueOf(TDupNode(Node), C);
    if V > 0 then Cells.Add(IntToStr(V)) else Cells.Add('');
  end;
end;

function TDupTree.ColumnHint(Col: Integer): string;
begin
  case Col of
    colLines: Result := 'Lines: how long the copy is';
    colPlaces: Result := 'Places: how often the code is there';
    colNames: Result := 'Names: how many names are others in some of the copies';
    colValues: Result := 'Values: how many numbers and texts are others in some of the copies';
    colChanges: Result := 'Changes: where one copy has other statements than the other';
  else
    Result := '';
  end;
end;

var
  NodesCol: Integer;                 // CompareNodes': the column, -1 as the search gives them, 0 the names
  NodesDesc: Boolean;

{ the groups by the column; what a group has, and the kinds, stay in their order }
function CompareNodes(Item1, Item2: Pointer): Integer;
var
  A, B: TDupNode;
begin
  A := TDupNode(Item1);
  B := TDupNode(Item2);
  Result := 0;
  if (A.Group <> nil) and (A.Place < 0) then
  begin
    if NodesCol = 0 then Result := AnsiCompareText(A.Caption, B.Caption)
    else if NodesCol > 0 then Result := ValueOf(A, NodesCol) - ValueOf(B, NodesCol);
    if NodesDesc then Result := -Result;
  end;
  if Result = 0 then Result := A.Order - B.Order;
end;

procedure TDupTree.SortTree(Col: Integer; Desc: Boolean);
begin
  if Root = nil then Exit;
  NodesCol := Col;
  NodesDesc := Desc;
  TDupNode(Root).Sort(CompareNodes);
end;

{ --- the view --- }

constructor TDuplicatesView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FRuns := TList.Create;
  FTree := TDupTree.Create(CopyList);
  FTree.ShowRoot := False;
  FTree.SetColumns(['Lines', 'Places', 'Names', 'Values', 'Changes']);
  MakePane(DiffHost, ComparePopup);
end;

destructor TDuplicatesView.Destroy;
begin
  FTree.Free;
  FRoot.Free;
  FRuns.Free;
  inherited Destroy;
end;

{ a group's name: the routines it is in }
function GroupCaption(G: TDupGroup): string;
var
  I, N: Integer;
  Names: TStringList;
begin
  Names := TStringList.Create;
  try
    for I := 0 to G.Count - 1 do
      if Names.IndexOf(G[I].Routine) < 0 then Names.Add(G[I].Routine);
    Result := Names[0];
    N := Names.Count;
    if N = 2 then Result := Result + ', ' + Names[1]
    else if N > 2 then Result := Result + ', ' + Names[1] + ' and ' + IntToStr(N - 2) + ' more';
  finally
    Names.Free;
  end;
end;

procedure TDuplicatesView.ShowRuns(Runs: TList);
var
  Root, Top, N, P: TDupNode;
  Kinds: array[TDupKind] of TDupNode;
  Run: TSdDuplicateRun;
  G: TDupGroup;
  I, J, K, Order, Place: Integer;
  Kind: TDupKind;
begin
  Kind := duDiffer;
  Order := 0;
  Place := -1;
  N := SelectedNode;
  if (N <> nil) and (N.Group <> nil) then
  begin
    Kind := N.Group.Kind;
    Place := N.Place;
    if Place >= 0 then N := TDupNode(N.Parent);
    Order := N.Order;
  end;
  FRuns.Clear;
  if Runs <> nil then FRuns.Assign(Runs);
  Root := TDupNode.Create(nil, '', iiNone);
  for I := 0 to FRuns.Count - 1 do
  begin
    Run := TSdDuplicateRun(FRuns[I]);
    Top := TDupNode.Create(Root, Run.ProjectName, iiProject);
    Top.Run := Run;
    Top.Opened := True;
    for K := 0 to High(KindOrder) do
    begin
      Kinds[KindOrder[K]] := TDupNode.Create(Top, KindCaptions[KindOrder[K]], iiDuplicateCode);
      Kinds[KindOrder[K]].Opened := True;
    end;
    if Run.Finder.Count = 0 then
      TDupNode.Create(Top, Format('No copies of %d tokens or more in %s', [Run.Least, CountText(Run.Finder.FileCount,
        'file')]), iiNone).Note := True;
    for J := 0 to Run.Finder.Count - 1 do
    begin
      G := Run.Finder[J];
      N := TDupNode.Create(Kinds[G.Kind], GroupCaption(G), iiProcedure);
      N.Group := G;
      for K := 0 to G.Count - 1 do
      begin
        P := TDupNode.Create(N, G[K].Title, iiGotoLine);
        P.Place := K;
      end;
      if G.State <> fsNew then Continue;
      for K := 0 to G.Count - 1 do TDupNode(N.Items[K]).NewCount := 1;
      N.NewCount := 1;
      Inc(Kinds[G.Kind].NewCount);
      Inc(Top.NewCount);
    end;
  end;
  Root.TakeOpened(FRoot);
  { how many of a kind behind its name - after the rows that were open, which are known by their names - }
  for I := 0 to Root.Count - 1 do
    for K := 0 to Root.Items[I].Count - 1 do
      if not TDupNode(Root.Items[I].Items[K]).Note then
        with Root.Items[I].Items[K] do Caption := Format('%s (%d)', [Caption, Count]);
  FFilling := True;
  try
    FTree.SetRoot(nil);
    FRoot.Free;
    FRoot := Root;
    FTree.SetRoot(FRoot);
    ChooseRow(Kind, Order, Place);
  finally
    FFilling := False;
  end;
  ShowPair;
end;

procedure TDuplicatesView.ChooseRow(Kind: TDupKind; Order, Place: Integer);
var
  I, Row: Integer;
  N, G: TDupNode;
begin
  Row := -1;
  for I := 0 to FTree.RowCount - 1 do
  begin
    N := TDupNode(FTree.RowNode(I));
    if N.Group = nil then Continue;
    if Row < 0 then Row := I;
    if N.Place >= 0 then G := TDupNode(N.Parent) else G := N;
    if (N.Group.Kind = Kind) and (G.Order = Order) and ((N.Place < 0) or (N.Place = Place)) then Row := I;
  end;
  SelectRow(Row);
end;

function TDuplicatesView.ChooseAt(const FileName: string; Ofs: Integer): Boolean;
var
  I, K: Integer;
  G: TDupGroup;
  N: TDupNode;
begin
  Result := False;
  { the groups' rows alone: closed or open }
  for I := 0 to FTree.RowCount - 1 do
  begin
    N := TDupNode(FTree.RowNode(I));
    G := N.Group;
    if (G = nil) or (N.Place >= 0) then Continue;
    for K := 0 to G.Count - 1 do
      if SameText(G[K].FileName, FileName) and (G[K].RoutineStart <= Ofs) and (Ofs < G[K].RoutineStop) then
      begin
        SelectRow(I);
        Result := True;
        Exit;
      end;
  end;
end;

procedure TDuplicatesView.SelectRow(Row: Integer);
begin
  if Row < 0 then Exit;
  CopyList.Selected := CopyList.Items[Row];
  CopyList.ItemFocused := CopyList.Selected;
  CopyList.Selected.MakeVisible(False);
end;

function TDuplicatesView.SelectedNode: TDupNode;
begin
  Result := TDupNode(FTree.Selected);
end;

function TDuplicatesView.ShownPlace(Side: TDiffSide): TDupPlace;
begin
  Result := FShown[Side];
end;

{ the chosen place beside its group's first one; a group, or its first place: the first two }
procedure TDuplicatesView.ShowPair;
var
  N: TDupNode;
  Second: Integer;
  Side: TDiffSide;
  Src, Texts, Keys: array[TDiffSide] of string;
  Changed: string;

  { the lines of P's file that are shown: the copy's and a few of its routine around it, the whole routine when the copy
    is most of it }
  procedure TakeText(P: TDupPlace);
  var
    A, B, K: Integer;
  begin
    A := LineStartOf(Src[Side], P.Start);
    B := LineEndOf(Src[Side], P.Stop);
    if (P.Stop - P.Start) * 2 >= P.RoutineStop - P.RoutineStart then
    begin
      A := LineStartOf(Src[Side], P.RoutineStart);
      B := LineEndOf(Src[Side], P.RoutineStop);
    end
    else
      for K := 1 to MarginLines do
      begin
        if PrevLineStart(Src[Side], A) >= P.RoutineStart then A := PrevLineStart(Src[Side], A);
        if NextLineStart(Src[Side], B) < P.RoutineStop then B := LineEndOf(Src[Side], NextLineStart(Src[Side], B));
      end;
    FShownStart[Side] := A;
    Texts[Side] := Copy(Src[Side], A + 1, B - A);
    Keys[Side] := DupNamesText(Texts[Side], P.Names);
    K := P.Line - 1;
    while A < LineStartOf(Src[Side], P.Start) do
    begin
      Dec(K);
      A := NextLineStart(Src[Side], A);
    end;
    Pane.FirstLine[Side] := K;
  end;

begin
  FShown[dsOld] := nil;
  FShown[dsNew] := nil;
  FShownRun := nil;
  N := SelectedNode;
  if (N = nil) or (N.Group = nil) then
  begin
    PairLabel.Caption := '';
    Pane.Clear;
    Exit;
  end;
  Second := N.Place;
  if Second < 1 then Second := 1;
  FShown[dsOld] := N.Group[0];
  FShown[dsNew] := N.Group[Second];
  FShownRun := N.Run;
  Changed := '';
  for Side := dsOld to dsNew do
    if not FShownRun.SearchedSource(FShown[Side].FileName, Src[Side]) then Changed := FShown[Side].Rel;
  if Changed <> '' then
  begin
    PairLabel.Caption := Changed + ' has changed since the search: run it again.';
    FShown[dsOld] := nil;
    FShown[dsNew] := nil;
    Pane.Clear;
    Exit;
  end;
  for Side := dsOld to dsNew do TakeText(FShown[Side]);
  PairLabel.Caption := FShown[dsOld].Title + '   -   ' + FShown[dsNew].Title;
  PrepareFile(FShown[dsOld].FileName);
  Pane.SideBySide := DiffSideBySide;
  Pane.Compare(Texts[dsOld], Texts[dsNew], True, Keys[dsOld], Keys[dsNew]);
  Pane.ShowFirstChange;
end;

{ the line of the side with the keyboard; inline: the changed copy's, else the first one's }
procedure TDuplicatesView.OpenPaneLine;
var
  Side: TDiffSide;
  Lines: TDiffLines;
  L: Integer;
begin
  if FShown[dsOld] = nil then Exit;
  Side := dsOld;
  L := Pane.CaretLine(Lines);
  if DiffSideBySide then
  begin
    if Pane.ActiveWindow = Pane.RightWindow then Side := dsNew;
  end
  else if (L >= 0) and (L <= High(Lines)) and (Lines[L].OldLine < 0) then Side := dsNew;
  OpenCode(FShown[Side].FileName, Pane.FirstLine[Side] + Pane.CaretTextLine(Side) + 1);
end;

function TDuplicatesView.TakenOver(Side: TDiffSide; out FileName, OldText, NewText: string): Boolean;
var
  Run, A, B: Integer;
  D: TDiffRun;
  Other: TDiffSide;
  Mine, Theirs: TTextLines;
  Lines: string;
begin
  Result := False;
  if FShown[dsOld] = nil then Exit;
  Run := Pane.CaretChange;
  if Run < 0 then Exit;
  D := Pane.Diff[Run];
  if Side = dsOld then Other := dsNew else Other := dsOld;
  FileName := FShown[Side].FileName;
  if not FShownRun.SearchedSource(FileName, OldText) then Exit;
  Mine := Pane.Diff.Lines(Side);
  Theirs := Pane.Diff.Lines(Other);
  Lines := DupTakeText(Theirs.Range(RunStart(D, Other), RunLength(D, Other)), Mine.Text, FShown[Other], FShown[Side]);
  Lines := StringReplace(AdjustLineBreaks(Lines), #13#10, DetectEOL(OldText), [rfReplaceAll]);
  { whole lines, each with its line end; what is shown ends without one }
  if RunLength(D, Other) > 0 then Lines := Lines + DetectEOL(OldText);
  A := FShownStart[Side];
  if RunStart(D, Side) < Mine.Count then Inc(A, Mine.LineStart(RunStart(D, Side)))
  else A := NextLineStart(OldText, A + Length(Mine.Text));
  B := A;
  if RunLength(D, Side) > 0 then
    B := NextLineStart(OldText, FShownStart[Side] + Mine.LineStart(RunStart(D, Side) + RunLength(D, Side) - 1));
  NewText := Copy(OldText, 1, A) + Lines + Copy(OldText, B + 1, MaxInt);
  Result := True;
end;

function TDuplicatesView.DebugText: string;
var
  I: Integer;
  N: TDupNode;
begin
  Result := '';
  for I := 0 to FTree.RowCount - 1 do
  begin
    N := TDupNode(FTree.RowNode(I));
    Result := Result + StringOfChar('>', FTree.RowDepth(I)) + N.Caption + Format('=%d,%d,%d,%d,%d', [ValueOf(N, colLines),
      ValueOf(N, colPlaces), ValueOf(N, colNames), ValueOf(N, colValues), ValueOf(N, colChanges)]);
    if N.NewCount > 0 then Result := Result + '!';
    if FTree.RowSelected(I) then Result := Result + '*';
    Result := Result + ';';
  end;
end;

{ --- the list's events --- }

procedure TDuplicatesView.CopyListChange(Sender: TObject; Item: TListItem; Change: TItemChange);
begin
  if (Change = ctState) and not FFilling then ShowPair;
end;

{ a row with something new is bold, once there is a baseline to be new against }
procedure TDuplicatesView.CopyListCustomDrawItem(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState;
  var DefaultDraw: Boolean);
var
  N: TDupNode;
begin
  DefaultDraw := True;
  N := TDupNode(FTree.NodeAt(Item));
  if (N <> nil) and (N.NewCount > 0) and (N.Run <> nil) and (N.Run.Baseline <> nil) then
    Sender.Canvas.Font.Style := [fsBold]
  else Sender.Canvas.Font.Style := [];
end;

procedure TDuplicatesView.CopyListColumnClick(Sender: TObject; Column: TListColumn);
begin
  FTree.ColumnClick(Column);
end;

procedure TDuplicatesView.CopyListMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FTree.MouseDown(Button, X, Y);
end;

procedure TDuplicatesView.CopyListDblClick(Sender: TObject);
begin
  if FTree.DblClickOpens then RunCommand(aDupGoto);
end;

procedure TDuplicatesView.CopyListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  CommandKey(Key, Shift, False, aDupGoto, nil, nil);
  if Key <> 0 then FTree.KeyDown(Key);
end;

{ --- the commands --- }

procedure TDuplicatesView.UpdateCommands;
var
  N: TDupNode;

  function Can(C: TDupCommand): Boolean;
  begin
    Result := Assigned(FOnEnabled) and FOnEnabled(C, N);
  end;

  { "Change THexDump.SetTopLine as the Other Copy" }
  procedure Name(A: TAction; Side: TDiffSide);
  begin
    if FShown[Side] = nil then A.Caption := 'Take Over Change'
    else A.Caption := 'Take Over Change into ' + UINoAccel(FShown[Side].Routine);
    A.Enabled := (FShown[Side] <> nil) and (Pane.CaretChange >= 0);
  end;

begin
  N := SelectedNode;
  aDupRun.Enabled := Can(dcRun);
  aDupRunGroup.Enabled := Can(dcRunGroup);
  aDupAccept.Enabled := Can(dcAccept);
  aDupAcceptAll.Enabled := Can(dcAcceptAll);
  aDupMerge.Enabled := Can(dcMerge);
  aDupExport.Enabled := FRuns.Count > 0;
  aDupCopy.Enabled := N <> nil;
  aDupGoto.Enabled := (N <> nil) and (N.Group <> nil);
  aDupNewOnly.Checked := DuplicatesNewOnly;
  aDupSmall.Checked := DuplicatesLeast < DupLeastSize;
  aDupSideBySide.Checked := DiffSideBySide;
  Name(aDupTakeRight, dsNew);
  Name(aDupTakeLeft, dsOld);
  aDupNextChange.Enabled := (FShown[dsOld] <> nil) and Pane.CanGotoChange(True);
  aDupPrevChange.Enabled := (FShown[dsOld] <> nil) and Pane.CanGotoChange(False);
end;

procedure TDuplicatesView.ExportResults;
var
  D: TSdFileDialog;
begin
  D := TSdFileDialog.Create(Self);
  try
    D.Title := 'Export Copies';
    D.Filter := 'CSV file (*.csv)|*.csv';
    D.DefaultExt := 'csv';
    D.FileName := ChangeFileExt(TSdDuplicateRun(FRuns[0]).ProjectName, '') + '-duplicates.csv';
    if D.ExecuteSave then WriteFileU(D.FileName, #$EF#$BB#$BF + DuplicatesCsv(TSdDuplicateRun(FRuns[0]).Finder));
  finally
    D.Free;
  end;
end;

procedure TDuplicatesView.Command(Sender: TObject);
var
  N: TDupNode;
  P: TDupPlace;
  I: Integer;
  S: string;

  procedure Tell(C: TDupCommand);
  begin
    if Assigned(FOnCommand) then FOnCommand(C, N);
  end;

begin
  N := SelectedNode;
  if Sender = aDupRun then Tell(dcRun)
  else if Sender = aDupRunGroup then Tell(dcRunGroup)
  else if Sender = aDupAccept then Tell(dcAccept)
  else if Sender = aDupAcceptAll then Tell(dcAcceptAll)
  else if Sender = aDupMerge then Tell(dcMerge)
  else if Sender = aDupTakeRight then Tell(dcTakeRight)
  else if Sender = aDupTakeLeft then Tell(dcTakeLeft)
  else if Sender = aDupNextChange then Pane.GotoChange(True)
  else if Sender = aDupPrevChange then Pane.GotoChange(False)
  else if Sender = aDupExport then ExportResults
  else if Sender = aDupNewOnly then
  begin
    DuplicatesNewOnly := not DuplicatesNewOnly;
    FTree.Fill;
  end
  else if Sender = aDupSmall then
  begin
    if DuplicatesLeast < DupLeastSize then DuplicatesLeast := DupLeastSize else DuplicatesLeast := DupLeastSmall;
    Tell(dcLeast);
  end
  else if Sender = aDupSideBySide then
  begin
    DiffSideBySide := not DiffSideBySide;
    ShowPair;
  end
  else if (N = nil) then Exit
  else if Sender = aDupGoto then
  begin
    if N.Group = nil then Exit;
    if N.Place < 0 then P := N.Group[0] else P := N.Group[N.Place];
    OpenCode(P.FileName, P.Line);
  end
  else if Sender = aDupCopy then
  begin
    S := N.Caption;
    if (N.Group <> nil) and (N.Place < 0) then
      for I := 0 to N.Group.Count - 1 do S := S + #13#10 + N.Group[I].Title;
    UIClipboardSetText(IdeTextToWide(S));
  end;
end;

end.
