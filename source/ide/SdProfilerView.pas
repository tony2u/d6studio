{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdProfilerView;

{ D6 Studio - the Profiler view: a profile (SdProfile) of Run | Profile, or one saved before, in four
  ways (the tool bar's mode buttons):
  - Routines: every routine the samples met, its Self (it ran) and Total (it was on the stack) as a
    share of the samples and in milliseconds - and, while another profile is compared (Compare...),
    how much each share changed since then, red slower, green faster;
  - Call Tree: from the outermost routines in, each routine's callees below it;
  - Callers: from the routines that ran out, each one's callers below it;
  - Flame Graph: the call tree as bars (SdFlameGraph).
  The lists are a tree in a list (SdTreeList): a click on a column's header sorts by it. A double
  click or Enter opens the routine's code (OnOpen). Run, Stop and Snapshot ask the IDE (OnRun,
  OnStop, OnSnapshot), which hears every quarter of a second while a run is profiled (OnTick); Open and Compare read a saved profile of the profiles' folder (ProfileDir);
  Show Heat in Editor tells the IDE to colour the lines of the profile in the code editor
  (OnHeatChanged). A view made once (TSdView), docked by the IDE. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, ComCtrls, CommCtrl, ToolWin,
  Menus, ActnList, Clipbrd, ExtCtrls, SdUI, SdIcons, SdBaseView, SdTreeList, SdProfile, SdFlameGraph;

type
  TProfileMode = (pfRoutines, pfCallTree, pfCallers, pfFlame);
  TProfileOpenEvent = TSdOpenEvent;

  TProfilerView = class(TSdView)
    Bar: TToolBar;
    tbRun: TToolButton;
    tbStop: TToolButton;
    tbSnapshot: TToolButton;
    tbSep1: TToolButton;
    tbRoutines: TToolButton;
    tbCallTree: TToolButton;
    tbCallers: TToolButton;
    tbFlame: TToolButton;
    tbSep2: TToolButton;
    tbOpen: TToolButton;
    tbCompare: TToolButton;
    tbSep3: TToolButton;
    tbHeat: TToolButton;
    ProfList: TListView;
    Actions: TActionList;
    aProfRun: TAction;
    aProfStop: TAction;
    aProfSnapshot: TAction;
    aProfRoutines: TAction;
    aProfCallTree: TAction;
    aProfCallers: TAction;
    aProfFlame: TAction;
    aProfOpen: TAction;
    aProfCompare: TAction;
    aProfNoCompare: TAction;
    aProfHeat: TAction;
    aProfGoto: TAction;
    aProfCopy: TAction;
    aProfExpand: TAction;
    aProfCollapse: TAction;
    aProfZoomOut: TAction;
    ProfPopup: TPopupMenu;
    pmGoto: TMenuItem;
    pmCopy: TMenuItem;
    pmSep1: TMenuItem;
    pmExpand: TMenuItem;
    pmCollapse: TMenuItem;
    pmZoomOut: TMenuItem;
    pmSep2: TMenuItem;
    pmRoutines: TMenuItem;
    pmCallTree: TMenuItem;
    pmCallers: TMenuItem;
    pmFlame: TMenuItem;
    pmSep3: TMenuItem;
    pmRun: TMenuItem;
    pmStop: TMenuItem;
    pmSnapshot: TMenuItem;
    pmSep4: TMenuItem;
    pmOpen: TMenuItem;
    pmCompare: TMenuItem;
    pmNoCompare: TMenuItem;
    pmHeat: TMenuItem;
    ProfTimer: TTimer;
    procedure Command(Sender: TObject);
    procedure ProfTimerTimer(Sender: TObject);
    procedure ProfListColumnClick(Sender: TObject; Column: TListColumn);
    procedure ProfListCustomDrawSubItem(Sender: TCustomListView; Item: TListItem;
      SubItem: Integer; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure ProfListDblClick(Sender: TObject);
    procedure ProfListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ProfListMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer);
  private
    FProfile: TSdProfile;              // shown (owned)
    FProfileFile: string;
    FBase: TSdProfile;                 // compared with (owned), nil none
    FBaseFile: string;
    FBaseOf: array of Integer;         // a routine's routine in FBase, -1 none
    FRoots: array[TProfileMode] of TProfNode;   // the modes' trees, made when first shown (pfFlame: the call tree's)
    FMode: TProfileMode;
    FTree: TSdTreeList;
    FFlame: TSdFlameGraph;
    FCanRun, FRunning: Boolean;
    FProfileDir: string;
    FOnRun, FOnStop, FOnSnapshot, FOnHeatChanged, FOnTick: TNotifyEvent;
    FOnOpen: TProfileOpenEvent;
    procedure FreeTrees;
    function TreeOf(M: TProfileMode): TProfNode;
    procedure SetMode(Value: TProfileMode);
    procedure Columns;
    procedure MatchBase;
    function SelectedRoutine: Integer;
    function ChooseFile(const Title: string; out FileName: string): Boolean;
    function LoadFile(const FileName: string): TSdProfile;
    procedure FlameSelect(Sender: TObject);
    procedure FlameOpen(Sender: TObject);
    function RowText(N: TProfNode): string;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure UpdateCommands; override;
    { the profile shown (the view owns P from now on; nil: none), FileName where it is saved }
    procedure ShowProfile(P: TSdProfile; const FileName: string);
    { the profile compared with (owned from now on; nil: none) }
    procedure CompareWith(P: TSdProfile; const FileName: string);
    { what the IDE allows now: a run; a run is being profiled }
    procedure SetState(CanRun, Running: Boolean);
    { the shares of a routine's samples, as the columns show them }
    function DeltaOf(R: Integer; BySelf: Boolean; out Delta: Double): Boolean;
    function Summary: string;
    { the rows shown for the test instance's state dump: the mode, then each row's name after a '>' per
      level, '=' and its values, '*' when chosen, then ';' }
    function DebugText: string;
    property Profile: TSdProfile read FProfile;
    property ProfileFile: string read FProfileFile;
    property Baseline: TSdProfile read FBase;
    property Mode: TProfileMode read FMode write SetMode;
    property Flame: TSdFlameGraph read FFlame;
    { the folder Open and Compare start in }
    property ProfileDir: string read FProfileDir write FProfileDir;
    property OnRun: TNotifyEvent read FOnRun write FOnRun;
    property OnStop: TNotifyEvent read FOnStop write FOnStop;
    property OnSnapshot: TNotifyEvent read FOnSnapshot write FOnSnapshot;
    property OnHeatChanged: TNotifyEvent read FOnHeatChanged write FOnHeatChanged;
    { a quarter of a second went by while a run is profiled: the IDE shows how far it is, and finds its end }
    property OnTick: TNotifyEvent read FOnTick write FOnTick;
    property OnOpen: TProfileOpenEvent read FOnOpen write FOnOpen;
  end;

implementation

uses
  SdDialogs;

{$R *.dfm}

const
  OpenedTag = 1;                       // TProfNode.Tag: the row's children are shown
  FasterColor = TColor($00208000);     // a share that went down since the profile compared with
  DeltaShown = 0.05;                   // a change of less (percentage points) is no change

type
  { the rows of a mode's tree in the list }
  TProfTree = class(TSdTreeList)
  private
    FView: TProfilerView;
  protected
    function ChildCount(Node: TObject): Integer; override;
    function Child(Node: TObject; I: Integer): TObject; override;
    function ParentOf(Node: TObject): TObject; override;
    function Opened(Node: TObject): Boolean; override;
    procedure SetOpened(Node: TObject; Value: Boolean); override;
    procedure RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings); override;
    function RowName(Node: TObject): string; override;
    procedure SortTree(Col: Integer; Desc: Boolean); override;
    function ColumnHint(Col: Integer): string; override;
    function CellHint(Node: TObject; Col: Integer): string; override;
  end;

  { what a column of a mode holds }
  TProfColumn = (pcSelf, pcSelfMs, pcTotal, pcTotalMs, pcSelfDelta, pcTotalDelta);

var
  SortingView: TProfilerView;
  SortingCol: TProfColumn;
  SortingByName, SortingDesc: Boolean;

{ the columns of the mode shown, in their order }
function ModeColumns(V: TProfilerView; out Cols: array of TProfColumn): Integer;
begin
  Result := 0;
  case V.FMode of
    pfRoutines:
      begin
        Cols[0] := pcSelf;
        Cols[1] := pcSelfMs;
        Cols[2] := pcTotal;
        Cols[3] := pcTotalMs;
        Result := 4;
        if V.FBase <> nil then
        begin
          Cols[4] := pcSelfDelta;
          Cols[5] := pcTotalDelta;
          Result := 6;
        end;
      end;
    pfCallTree:
      begin
        Cols[0] := pcTotal;
        Cols[1] := pcTotalMs;
        Cols[2] := pcSelf;
        Cols[3] := pcSelfMs;
        Result := 4;
      end;
    pfCallers:
      begin
        Cols[0] := pcTotal;
        Cols[1] := pcTotalMs;
        Result := 2;
      end;
  end;
end;

const
  ColumnCaptions: array[TProfColumn] of string = ('Self', 'Self ms', 'Total', 'Total ms', 'Self change',
    'Total change');

function ColumnHintText(V: TProfilerView; C: TProfColumn): string;
begin
  case C of
    pcSelf: Result := 'The share of the samples in which the routine was running';
    pcSelfMs: Result := 'The processor time the routine ran itself, in milliseconds';
    pcTotal:
      if V.FMode = pfCallers then Result := 'The share of the samples in which the routine above ran, called through this one'
      else Result := 'The share of the samples in which the routine was on the stack (itself and what it called)';
    pcTotalMs: Result := 'The processor time of the Total share, in milliseconds';
    pcSelfDelta: Result := 'How much the Self share changed since the profile compared with (percentage points)';
  else
    Result := 'How much the Total share changed since the profile compared with (percentage points)';
  end;
end;

function NodeValue(V: TProfilerView; N: TProfNode; C: TProfColumn): Double;
begin
  case C of
    pcSelf, pcSelfMs: Result := N.Self;
    pcTotal, pcTotalMs: Result := N.Total;
    pcSelfDelta: if not V.DeltaOf(N.Routine, True, Result) then Result := 0;
  else
    if not V.DeltaOf(N.Routine, False, Result) then Result := 0;
  end;
end;

function CellText(V: TProfilerView; N: TProfNode; C: TProfColumn): string;
var
  D: Double;
begin
  case C of
    pcSelf: Result := Format('%.1f %%', [V.FProfile.Percent(N.Self)]);
    pcSelfMs: Result := Format('%.0f', [V.FProfile.MsOf(N.Self)]);
    pcTotal: Result := Format('%.1f %%', [V.FProfile.Percent(N.Total)]);
    pcTotalMs: Result := Format('%.0f', [V.FProfile.MsOf(N.Total)]);
  else
    if not V.DeltaOf(N.Routine, C = pcSelfDelta, D) then Result := 'new'
    else if Abs(D) < DeltaShown then Result := '0.0'
    else
    begin
      { Delphi 6's Format has no '+' flag: a rise gets its sign here }
      Result := Format('%.1f', [D]);
      if D > 0 then Result := '+' + Result;
    end;
  end;
end;

function CompareRows(A, B: Pointer): Integer;
var
  X, Y: Double;
begin
  if SortingByName then
    Result := AnsiCompareText(SortingView.FProfile.Routines[TProfNode(A).Routine]^.Name,
      SortingView.FProfile.Routines[TProfNode(B).Routine]^.Name)
  else
  begin
    X := NodeValue(SortingView, TProfNode(A), SortingCol);
    Y := NodeValue(SortingView, TProfNode(B), SortingCol);
    if X < Y then Result := -1 else if X > Y then Result := 1 else Result := 0;
  end;
  if SortingDesc then Result := -Result;
end;

{ TProfTree }

function TProfTree.ChildCount(Node: TObject): Integer;
begin
  Result := TProfNode(Node).Count;
end;

function TProfTree.Child(Node: TObject; I: Integer): TObject;
begin
  Result := TProfNode(Node).Child[I];
end;

function TProfTree.ParentOf(Node: TObject): TObject;
begin
  Result := TProfNode(Node).Parent;
  if Result = Root then Result := nil;
end;

function TProfTree.Opened(Node: TObject): Boolean;
begin
  Result := TProfNode(Node).Tag and OpenedTag <> 0;
end;

procedure TProfTree.SetOpened(Node: TObject; Value: Boolean);
begin
  with TProfNode(Node) do
    if Value then Tag := Tag or OpenedTag else Tag := Tag and not OpenedTag;
end;

function TProfTree.RowName(Node: TObject): string;
begin
  Result := FView.FProfile.Routines[TProfNode(Node).Routine]^.Name;
end;

procedure TProfTree.RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings);
var
  N: TProfNode;
  R: PProfRoutine;
  Cols: array[0..5] of TProfColumn;
  I: Integer;
begin
  N := TProfNode(Node);
  R := FView.FProfile.Routines[N.Routine];
  Caption := RowName(Node);
  if R^.FileName <> '' then Image := IconIndex(iiProcedure) else Image := IconIndex(iiUnit);
  for I := 0 to ModeColumns(FView, Cols) - 1 do Cells.Add(CellText(FView, N, Cols[I]));
end;

procedure TProfTree.SortTree(Col: Integer; Desc: Boolean);
var
  Cols: array[0..5] of TProfColumn;
  N: Integer;
begin
  if Root = nil then Exit;
  N := ModeColumns(FView, Cols);
  if Col > N then Exit;
  SortingView := FView;
  SortingByName := Col = 0;
  if Col > 0 then SortingCol := Cols[Col - 1];
  SortingDesc := Desc;
  TProfNode(Root).Sort(CompareRows);
end;

function TProfTree.ColumnHint(Col: Integer): string;
var
  Cols: array[0..5] of TProfColumn;
begin
  if Col > ModeColumns(FView, Cols) then Result := ''
  else Result := ColumnHintText(FView, Cols[Col - 1]);
end;

function TProfTree.CellHint(Node: TObject; Col: Integer): string;
var
  R: PProfRoutine;
begin
  R := FView.FProfile.Routines[TProfNode(Node).Routine];
  Result := R^.Name;
  if R^.Module <> '' then Result := Result + #13#10 + R^.Module;
  if R^.FileName <> '' then Result := Result + #13#10 + Format('%s(%d)', [R^.FileName, R^.Line]);
end;

{ TProfilerView }

constructor TProfilerView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTree := TProfTree.Create(ProfList);
  TProfTree(FTree).FView := Self;
  FTree.ShowRoot := False;
  FFlame := TSdFlameGraph.Create(Self);
  FFlame.Parent := Self;
  FFlame.Align := alClient;
  FFlame.Visible := False;
  FFlame.PopupMenu := ProfPopup;
  FFlame.OnSelect := FlameSelect;
  FFlame.OnOpen := FlameOpen;
  FMode := pfRoutines;
  aProfHeat.Checked := True;
  Columns;
end;

destructor TProfilerView.Destroy;
begin
  FTree.Free;
  FreeTrees;
  FProfile.Free;
  FBase.Free;
  inherited Destroy;
end;

procedure TProfilerView.FreeTrees;
var
  M: TProfileMode;
begin
  if FTree <> nil then FTree.SetRoot(nil);
  if FFlame <> nil then FFlame.ShowTree(nil, nil);
  for M := Low(TProfileMode) to High(TProfileMode) do FreeAndNil(FRoots[M]);
end;

function TProfilerView.TreeOf(M: TProfileMode): TProfNode;
begin
  if M = pfFlame then M := pfCallTree;
  if (FRoots[M] = nil) and (FProfile <> nil) then
    case M of
      pfRoutines: FRoots[M] := FProfile.RoutineTree;
      pfCallTree: FRoots[M] := FProfile.CallTree;
      pfCallers: FRoots[M] := FProfile.CallerTree;
    end;
  Result := FRoots[M];
end;

procedure TProfilerView.Columns;
var
  Cols: array[0..5] of TProfColumn;
  Captions: array of string;
  I, N: Integer;
begin
  N := ModeColumns(Self, Cols);
  SetLength(Captions, N);
  for I := 0 to N - 1 do Captions[I] := ColumnCaptions[Cols[I]];
  FTree.SetColumns(Captions);
end;

procedure TProfilerView.SetMode(Value: TProfileMode);
begin
  FMode := Value;
  aProfRoutines.Checked := FMode = pfRoutines;
  aProfCallTree.Checked := FMode = pfCallTree;
  aProfCallers.Checked := FMode = pfCallers;
  aProfFlame.Checked := FMode = pfFlame;
  { the control shown first, the keyboard passed to it, then the other one hidden: hidden with the keyboard in it,
    the VCL gives the keyboard to the form, and an auto-hidden group that is out goes in }
  if FMode = pfFlame then
  begin
    FTree.SetRoot(nil);
    FFlame.ShowTree(FProfile, TreeOf(pfFlame));
    FFlame.Visible := True;
    UIPassKeyboard(ProfList, FFlame);
    ProfList.Visible := False;
  end
  else
  begin
    ProfList.Visible := True;
    UIPassKeyboard(FFlame, ProfList);
    FFlame.Visible := False;
    FTree.SetRoot(nil);
    Columns;
    FTree.SetRoot(TreeOf(FMode));
  end;
end;

procedure TProfilerView.ShowProfile(P: TSdProfile; const FileName: string);
begin
  FreeTrees;
  if P <> FProfile then FProfile.Free;
  FProfile := P;
  FProfileFile := FileName;
  if FProfile <> nil then FProfile.Compute;
  MatchBase;
  SetMode(FMode);
  if Assigned(FOnHeatChanged) then FOnHeatChanged(Self);
end;

procedure TProfilerView.CompareWith(P: TSdProfile; const FileName: string);
begin
  if P <> FBase then FBase.Free;
  FBase := P;
  FBaseFile := FileName;
  if FBase <> nil then FBase.Compute;
  MatchBase;
  if FMode = pfRoutines then
  begin
    FTree.SetRoot(nil);
    Columns;
    FTree.SetRoot(TreeOf(pfRoutines));
  end;
end;

{ each routine's in the profile compared with: by name and module }
procedure TProfilerView.MatchBase;
var
  I: Integer;
  R: PProfRoutine;
begin
  FBaseOf := nil;
  if (FProfile = nil) or (FBase = nil) then Exit;
  SetLength(FBaseOf, FProfile.RoutineCount);
  for I := 0 to FProfile.RoutineCount - 1 do
  begin
    R := FProfile.Routines[I];
    FBaseOf[I] := FBase.FindRoutine(R^.Name, R^.Module);
  end;
end;

function TProfilerView.DeltaOf(R: Integer; BySelf: Boolean; out Delta: Double): Boolean;
var
  B: Integer;
  Now, Before: Double;
begin
  Delta := 0;
  Result := False;
  if (FBase = nil) or (R < 0) or (R > High(FBaseOf)) then Exit;
  B := FBaseOf[R];
  if B < 0 then Exit;
  if BySelf then
  begin
    Now := FProfile.Percent(FProfile.Routines[R]^.Self);
    Before := FBase.Percent(FBase.Routines[B]^.Self);
  end
  else
  begin
    Now := FProfile.Percent(FProfile.Routines[R]^.Total);
    Before := FBase.Percent(FBase.Routines[B]^.Total);
  end;
  Delta := Now - Before;
  Result := True;
end;

procedure TProfilerView.SetState(CanRun, Running: Boolean);
begin
  FCanRun := CanRun;
  FRunning := Running;
  if ProfTimer.Enabled <> Running then ProfTimer.Enabled := Running;
end;

procedure TProfilerView.ProfTimerTimer(Sender: TObject);
begin
  if Assigned(FOnTick) then FOnTick(Self);
end;

function TProfilerView.SelectedRoutine: Integer;
var
  N: TProfNode;
begin
  Result := -1;
  if FProfile = nil then Exit;
  if FMode = pfFlame then N := FFlame.Selected else N := TProfNode(FTree.Selected);
  if (N <> nil) and (N.Routine >= 0) then Result := N.Routine;
end;

procedure TProfilerView.UpdateCommands;
var
  R: Integer;
begin
  R := SelectedRoutine;
  aProfRun.Enabled := FCanRun and not FRunning;
  aProfStop.Enabled := FRunning;
  aProfSnapshot.Enabled := FRunning;
  aProfCompare.Enabled := FProfile <> nil;
  aProfNoCompare.Enabled := FBase <> nil;
  aProfGoto.Enabled := (R >= 0) and (FProfile.Routines[R]^.FileName <> '');
  aProfCopy.Enabled := R >= 0;
  aProfExpand.Enabled := (FProfile <> nil) and (FMode in [pfCallTree, pfCallers]);
  aProfCollapse.Enabled := aProfExpand.Enabled;
  aProfZoomOut.Enabled := (FMode = pfFlame) and (FFlame.Focus <> nil) and (FFlame.Focus.Parent <> nil);
end;

function TProfilerView.Summary: string;
begin
  if FProfile = nil then
  begin
    Result := '';
    Exit;
  end;
  Result := Format('%d samples, %.1f s, %d routines', [FProfile.Samples, FProfile.Duration,
    TreeOf(pfRoutines).Count]);
  if FBase <> nil then Result := Result + '; compared with ' + ExtractFileName(FBaseFile);
end;

function TProfilerView.RowText(N: TProfNode): string;
var
  Cols: array[0..5] of TProfColumn;
  I: Integer;
begin
  Result := FProfile.Routines[N.Routine]^.Name;
  for I := 0 to ModeColumns(Self, Cols) - 1 do
    Result := Result + #9 + ColumnCaptions[Cols[I]] + '=' + CellText(Self, N, Cols[I]);
end;

function TProfilerView.DebugText: string;
const
  ModeNames: array[TProfileMode] of string = ('routines', 'calltree', 'callers', 'flame');
var
  I: Integer;
  S: string;
  Cells: TStringList;
begin
  Result := ModeNames[FMode] + '|';
  if FMode = pfFlame then
  begin
    if FFlame.Focus <> nil then Result := Result + 'focus=' + IntToStr(FFlame.Focus.Routine) + ';';
    Exit;
  end;
  Cells := TStringList.Create;
  try
    for I := 0 to FTree.RowCount - 1 do
    begin
      S := StringOfChar('>', FTree.RowDepth(I)) + FTree.RowCells(I, Cells) + '=' +
        StringReplace(Cells.CommaText, '"', '', [rfReplaceAll]);
      if FTree.RowSelected(I) then S := S + '*';
      Result := Result + S + ';';
    end;
  finally
    Cells.Free;
  end;
end;

{ --- the list --- }

procedure TProfilerView.ProfListColumnClick(Sender: TObject; Column: TListColumn);
begin
  FTree.ColumnClick(Column);
end;

{ a change of a share since the profile compared with: red up (slower), green down (faster) }
procedure TProfilerView.ProfListCustomDrawSubItem(Sender: TCustomListView; Item: TListItem;
  SubItem: Integer; State: TCustomDrawState; var DefaultDraw: Boolean);
var
  Cols: array[0..5] of TProfColumn;
  N: TProfNode;
  D: Double;
begin
  DefaultDraw := True;
  { as an RGB value: never equal to the canvas's own colour (a system colour), so that the list is told
    of it }
  Sender.Canvas.Font.Color := ColorToRGB(ProfList.Font.Color);
  N := TProfNode(FTree.NodeAt(Item));
  if (N = nil) or (SubItem < 1) or (SubItem > ModeColumns(Self, Cols)) then Exit;
  if not (Cols[SubItem - 1] in [pcSelfDelta, pcTotalDelta]) then Exit;
  if not DeltaOf(N.Routine, Cols[SubItem - 1] = pcSelfDelta, D) or (Abs(D) < 0.5) then Exit;
  if D > 0 then Sender.Canvas.Font.Color := UIErrorTabText else Sender.Canvas.Font.Color := FasterColor;
end;

procedure TProfilerView.ProfListDblClick(Sender: TObject);
begin
  if FTree.DblClickOpens then RunCommand(aProfGoto);
end;

procedure TProfilerView.ProfListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  CommandKey(Key, Shift, False, aProfGoto, nil, nil);
  if Key <> 0 then FTree.KeyDown(Key);
end;

procedure TProfilerView.ProfListMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
begin
  FTree.MouseDown(Button, X, Y);
end;

procedure TProfilerView.FlameSelect(Sender: TObject);
begin
  UpdateCommands;
end;

procedure TProfilerView.FlameOpen(Sender: TObject);
begin
  RunCommand(aProfGoto);
end;

{ --- the profiles' files --- }

function TProfilerView.ChooseFile(const Title: string; out FileName: string): Boolean;
var
  Dir: string;
begin
  FileName := '';
  Dir := '';
  if (FProfileDir <> '') and DirectoryExists(FProfileDir) then Dir := FProfileDir;
  Result := BrowseFile(Title, 'Profiles (*' + ProfileFileExt + ')|*' + ProfileFileExt, FileName, bfOpen,
    Copy(ProfileFileExt, 2, MaxInt), Dir);
end;

function TProfilerView.LoadFile(const FileName: string): TSdProfile;
begin
  Result := TSdProfile.Create;
  if not Result.LoadFromFile(FileName) then
  begin
    FreeAndNil(Result);
    MessageBox(Handle, PChar(FileName + ' is not a profile.'), 'Profiler', MB_OK or MB_ICONERROR);
  end;
end;

procedure TProfilerView.Command(Sender: TObject);
var
  F: string;
  P: TSdProfile;
  R: Integer;
begin
  if Sender = aProfRun then
  begin
    if Assigned(FOnRun) then FOnRun(Self);
  end
  else if Sender = aProfStop then
  begin
    if Assigned(FOnStop) then FOnStop(Self);
  end
  else if Sender = aProfSnapshot then
  begin
    if Assigned(FOnSnapshot) then FOnSnapshot(Self);
  end
  else if Sender = aProfRoutines then SetMode(pfRoutines)
  else if Sender = aProfCallTree then SetMode(pfCallTree)
  else if Sender = aProfCallers then SetMode(pfCallers)
  else if Sender = aProfFlame then SetMode(pfFlame)
  else if Sender = aProfOpen then
  begin
    if not ChooseFile('Open Profile', F) then Exit;
    P := LoadFile(F);
    if P <> nil then ShowProfile(P, F);
  end
  else if Sender = aProfCompare then
  begin
    if not ChooseFile('Compare with Profile', F) then Exit;
    P := LoadFile(F);
    if P <> nil then CompareWith(P, F);
    if FMode <> pfRoutines then SetMode(pfRoutines);
  end
  else if Sender = aProfNoCompare then CompareWith(nil, '')
  else if Sender = aProfHeat then
  begin
    aProfHeat.Checked := not aProfHeat.Checked;
    if Assigned(FOnHeatChanged) then FOnHeatChanged(Self);
  end
  else if Sender = aProfGoto then
  begin
    R := SelectedRoutine;
    if (R >= 0) and Assigned(FOnOpen) then
      FOnOpen(Self, FProfile.Routines[R]^.FileName, FProfile.Routines[R]^.Line);
  end
  else if Sender = aProfCopy then
  begin
    if FMode = pfFlame then
    begin
      if FFlame.Selected <> nil then Clipboard.AsText := RowText(FFlame.Selected);
    end
    else if FTree.Selected <> nil then
      Clipboard.AsText := RowText(TProfNode(FTree.Selected));
  end
  else if (Sender = aProfExpand) or (Sender = aProfCollapse) then
    FTree.OpenAll(Sender = aProfExpand)
  else if Sender = aProfZoomOut then
    if FFlame.Focus <> nil then FFlame.FocusOn(FFlame.Focus.Parent);
end;

end.
