{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdTestExplorer;

{ D6 Studio - the Test Explorer's work for the main window: the group's DUnit tests found in the sources (SdTests),
  the runs of their test hosts one after another - without the debugger, under it, or under the coverage
  (SdCoverage) -, their failures in Messages' Tests group, the tests' marks and the coverage in the code editor's
  gutter, New Test Case, and the runs the experts start (SdOtaStudio). The view is SdTestView's; the main form
  (SdMain's TAppBuilder) owns one TSdTestExplorer and gives it its commands. }

interface

uses
  Windows, Classes, Forms, SdDock, SdEditorPage, SdProject, SdMessageView, SdTests, SdTestView, SdCoverage;

type
  TSdTestExplorer = class
  private
    FMain: TForm;                  // the main form (TAppBuilder: this unit's interface cannot name it)
    FModel: TSdTestModel;          // the group's DUnit tests
    FView: TTestExplorerView;      // ... their view
    FPanel: TSdDockPanel;          // ... the view's of the dock
    FRun: TSdTestRun;              // the run of a test host (nil: none)
    FJobs: TList;                  // ... the runs waiting for it (TTestJob)
    FProcess: THandle;             // ... its program run without the debugger (0: none)
    FCover: TSdCoverage;           // ... its program run with coverage (nil: none)
    FHostDir: string;              // ... while its test host is compiled: the host's folder (TAppBuilder.CompileNow)
    FMsgs: TSdMessageGroup;        // the Tests group of Messages
    FStale: Boolean;               // the sources changed: the tests are found again when no run goes on
    FKnown: TStringList;           // the group's units: where a failure's source is looked for
    FOnSave: TStringList;          // the test projects whose tests run after the tests are found again (a save)
    FStarting: Boolean;            // a run's test host compiles: its nodes must stay (no discovery)
    FQuiet: Boolean;               // started for an expert: no boxes, why it cannot start in FProblem
    FProblem: string;
    FSummary: string;              // the last run's own summary (TSdTestRun.Summary: what did not run too)
    FAsked: TStringList;           // the files of pages that asked for a discovery (once until they are saved)
    FExpertProject: string;        // the test project of the experts' last run (StartForExpert)
    FExpertTests: string;          // ... the full names of the tests it runs, each between two #10
    { why a test run cannot start: a box, or for an expert's run (FQuiet) FProblem }
    procedure Tell(const Text: string; Icon: Cardinal);
    { the test project Run Tests runs: the active project's - a program that uses TestFramework becomes one -, else
      the group's first; '' none }
    function DefaultProject: string;
    procedure Queue(Kind: TSdTestRunKind; Nodes: TList; const ProjectFile: string);
    { the runs queued (Queue) started, Messages' test failures cleared first; False when none is queued }
    function RunQueued: Boolean;
    procedure StartNext;
    function Start(Prj: TSdProject; Kind: TSdTestRunKind; Nodes: TList): Boolean;
    procedure ViewRun(Sender: TObject; Kind: TSdTestRunKind; Nodes: TList);
    procedure Changed(Sender: TObject);
    procedure Finished(Sender: TObject);
    procedure CoverEnded(Sender: TObject);
    procedure CoverageChanged(Sender: TObject);
    procedure GotoTest(Sender: TObject; Node: TSdTestNode; Failure: Boolean);
    { the code the tests run: the Pascal units of the group's projects that are not the tests' own }
    procedure TestedUnits(Files: TStrings);
    procedure TestMembers(const FileName: string; Classes: TStrings);
  public
    { the model, the view as a tab of Group's in Dock, the Tests group of MsgView's Messages }
    constructor Create(Main: TForm; MsgView: TSdMessageView; Dock: TSdDock; Group: TSdDockPanel);
    destructor Destroy; override;
    { the main form closes: a coverage's program ends with it, one without the debugger runs on }
    procedure EndRuns;
    { the tests found again after a pause (TestTimer): the sources changed, a page of a test opened }
    procedure Wanted;
    procedure TimerTick;
    { a file saved: a test unit's tests are found again; with Environment Options' Run tests after a save the tests
      of the test projects whose units hold it run after it (TimerTick) }
    procedure PageSaved(Page: TEditorPage);
    { the group's DUnit tests found in the sources again; True when they changed }
    function Refresh: Boolean;
    { the view's Refresh: the tests found again, the editor's marks with them }
    procedure RefreshAll(Sender: TObject);
    { a test run goes on or waits }
    function Busy: Boolean;
    { a test host runs }
    function Running: Boolean;
    { the Run Tests commands' states: CanRun - a project, no debugger, compile or profile - and no run of a test host }
    procedure UpdateActions(CanRun: Boolean);
    { Stop: the test host ends, and no run waiting starts }
    procedure Stop(Sender: TObject);
    { a run that ended is freed and the next one starts (WM_SDTESTNEXT) }
    procedure Next;
    { the debugger's session ended: Debug Tests' test host with it }
    procedure DebugEnded;
    { where the test host of project P is built: its program's name in a folder of D6 Studio's data per project }
    function HostExe(P: TSdProject): string;
    { the tests at the caret of the page shown: the test method or test class whose mark is on its line, else the one
      whose code or declaration holds it }
    procedure TestsAtCaret(Nodes: TList);
    { the tests' marks of Page in the gutter and the coverage of its file }
    procedure ApplyMarks(Page: TEditorPage);
    { a test's mark clicked in the gutter (Line 1-based): the caret to it, the mark's menu at P }
    procedure MarkClick(Page: TEditorPage; Line: Integer; const P: TPoint);
    { the tip of a test's mark (Line 1-based) }
    function MarkNote(Page: TEditorPage; Line: Integer): string;
    { File | New | Other | Test Case }
    procedure NewTestCase;
    { the actions of Run Tests, Debug Tests, Run Tests with Coverage, Run / Debug / Cover Test and View | Test
      Explorer (Sender) }
    procedure Act(Sender: TObject);
    { Run Tests for an expert: ProjectFile's tests, or Test of them; no boxes - why it cannot start in Problem }
    function StartForExpert(const ProjectFile, Test: string; out Problem: string): Boolean;
    { the tests the experts' last run was started for, each with its state, and the counts }
    procedure ExpertResults(Results: TStrings; out Summary: string);
    { the test command state's lines }
    procedure DumpState(L: TStrings);
    property View: TTestExplorerView read FView;
    property Panel: TSdDockPanel read FPanel;
    { while a test host is compiled: its folder; '' otherwise }
    property HostDir: string read FHostDir;
  end;

const
  STestsNone = 'The project group has no DUnit tests: no program of it uses TestFramework';

implementation

uses
  SysUtils, Graphics, SdMain, SdUI, SdIcons, SdFileNames, SdCodeInsight, SdRefactor, SdEnvOptions,
  SdDebuggerOptions, SdDebugUI, SdRunParamsDlg, SdNewTestDlg;

type
  { a run waiting for the test host before it: its project, its kind, its tests (none: all) }
  TTestJob = class
  public
    ProjectFile: string;
    Kind: TSdTestRunKind;
    Nodes: TList;
    constructor Create;
    destructor Destroy; override;
  end;

constructor TTestJob.Create;
begin
  inherited Create;
  Nodes := TList.Create;
end;

destructor TTestJob.Destroy;
begin
  Nodes.Free;
  inherited;
end;

{ the test of Prj that Test names: Class or Class.Method, either after its unit's name (Unit.TClass.Test, as the
  results name them); nil none }
function FindNamedTest(Model: TSdTestModel; Prj: TSdTestNode; const Test: string): TSdTestNode;
var
  Parts: TStringList;
  N: Integer;
begin
  Result := nil;
  Parts := TStringList.Create;
  try
    Parts.Text := StringReplace(Test, '.', #13#10, [rfReplaceAll]);
    N := Parts.Count;
    if N >= 2 then Result := Model.FindTest(Prj, Parts[N - 2], Parts[N - 1]);
    if (Result = nil) and (N >= 1) then Result := Model.FindTest(Prj, Parts[N - 1], '');
  finally
    Parts.Free;
  end;
end;

constructor TSdTestExplorer.Create(Main: TForm; MsgView: TSdMessageView; Dock: TSdDock; Group: TSdDockPanel);
var
  App: TAppBuilder;
begin
  inherited Create;
  FMain := Main;
  App := TAppBuilder(FMain);
  FModel := TSdTestModel.Create;
  FJobs := TList.Create;
  FMsgs := TSdMessageGroup.Create(MsgView, 'Tests', App.MsgGroupDblClick);
  FKnown := TStringList.Create;
  FOnSave := TStringList.Create;
  FAsked := TStringList.Create;
  FView := TTestExplorerView.Create(App);
  FView.OnMenuPopup := App.PaneMenuPopup;
  FView.SetModel(FModel);
  FView.OnRun := ViewRun;
  FView.OnStop := Stop;
  FView.OnRefresh := RefreshAll;
  FView.OnCoverageChanged := CoverageChanged;
  FView.OnGotoTest := GotoTest;
  FView.OnOpen := App.SearchOpen;
  FPanel := Dock.AddTab(FView, 'TestExplorer', 'Test Explorer', Group);
  FPanel.ToolBar := FView.Bar;
  FPanel.FocusControl := FView.TestList;
  FPanel.PopupMenu := FView.TestPopup;
  FPanel.ShowStatus := True;
  Dock.HidePanel(FPanel);
end;

destructor TSdTestExplorer.Destroy;
begin
  EndRuns;
  if FView <> nil then FView.SetModel(nil);   // the view itself is the main form's
  FModel.Free;
  if FJobs <> nil then FreeObjects(FJobs);
  FJobs.Free;
  FMsgs.Free;
  FKnown.Free;
  FOnSave.Free;
  FAsked.Free;
  inherited Destroy;
end;

procedure TSdTestExplorer.EndRuns;
begin
  FreeAndNil(FCover);
  FreeAndNil(FRun);
  if FProcess <> 0 then CloseHandle(FProcess);
  FProcess := 0;
end;

procedure TSdTestExplorer.Wanted;
var
  App: TAppBuilder;
begin
  App := TAppBuilder(FMain);
  if App.IsClosing then Exit;
  App.TestTimer.Enabled := False;
  App.TestTimer.Enabled := True;
end;

procedure TSdTestExplorer.TimerTick;
var
  App: TAppBuilder;
  I: Integer;
begin
  App := TAppBuilder(FMain);
  App.TestTimer.Enabled := False;
  if App.IsClosing then Exit;
  RefreshAll(nil);
  { Run tests after a save: the tests of the test projects that use the files saved }
  if (FOnSave.Count = 0) or not App.aRunTests.Enabled then Exit;
  for I := 0 to FOnSave.Count - 1 do
    if FModel.FindProject(FOnSave[I]) <> nil then Queue(trRun, nil, FOnSave[I]);
  FOnSave.Clear;
  if FJobs.Count = 0 then Exit;
  FMsgs.Clear;
  StartNext;
end;

procedure TSdTestExplorer.PageSaved(Page: TEditorPage);
var
  I: Integer;
  P: TSdProject;
begin
  I := FAsked.IndexOf(Page.FileName);
  if I >= 0 then FAsked.Delete(I);
  if FModel.HasFile(Page.FileName) or (Pos('TTESTCASE', UpperCase(Page.GetSource)) > 0) then Wanted;
  if not EnvOptions.RunTestsOnSave or not Page.IsPascal then Exit;
  for I := 0 to FModel.ProjectCount - 1 do
  begin
    P := TAppBuilder(FMain).OpenGroup.LoadedProjectOf(FModel.Projects[I].FileName);
    if (P <> nil) and (P.FindUnitByName(ChangeFileExt(ExtractFileName(Page.FileName), '')) <> nil) and
      (FOnSave.IndexOf(FModel.Projects[I].FileName) < 0) then
      FOnSave.Add(FModel.Projects[I].FileName);
  end;
  if FOnSave.Count > 0 then Wanted;
end;

{ The group's DUnit tests found in the sources again: each program of the group that uses TestFramework, its units'
  classes that derive from TTestCase (the Browser's model, TAppBuilder.TypeModel); not while a test host runs or
  waits - its tests stay (FStale: after it). True when the tests changed }
function TSdTestExplorer.Refresh: Boolean;
var
  App: TAppBuilder;
  I, J: Integer;
  P: TSdProject;
  Files, Units: TStringList;
  Model: TCIBrowseModel;
begin
  Result := False;
  if (FRun <> nil) or (FJobs.Count > 0) or FStarting then
  begin
    FStale := True;
    Exit;
  end;
  FStale := False;
  App := TAppBuilder(FMain);
  Files := TStringList.Create;
  Units := TStringList.Create;
  try
    Model := nil;
    FKnown.Clear;
    for I := 0 to App.OpenGroup.Count - 1 do
    begin
      Files.Add(App.OpenGroup.Projects[I]);
      P := App.OpenGroup.Project(I);
      Units.Clear;
      if P <> nil then
        for J := 0 to P.UnitCount - 1 do
        begin
          Units.Add(P.Units[J].FileName);
          FKnown.Add(P.Units[J].FileName);
        end;
      if (P = nil) or P.IsPackage or P.IsLibrary or (P.FirstUsedUnitBy(['TestFramework'], App.FirstNameOf) < 0) then
        Units.Clear
      else if Model = nil then
        Model := App.TypeModel(P.FileName);
      Result := FModel.Discover(App.OpenGroup.Projects[I], Units, Model) or Result;
    end;
    Result := FModel.KeepProjects(Files) or Result;
  finally
    Units.Free;
    Files.Free;
  end;
  if Result then FView.ModelChanged(True);
end;

procedure TSdTestExplorer.RefreshAll(Sender: TObject);
var
  App: TAppBuilder;
  I: Integer;
begin
  App := TAppBuilder(FMain);
  Refresh;
  for I := 0 to App.PageCount - 1 do ApplyMarks(App.Pages[I]);
end;

{ the view's Run All, Run Failed, Run, Debug, Run with Coverage, Run | Run Tests ... and the code editor's: Nodes the
  tests to run (nil: every test of the active project - of the first test project when the active project has none),
  a run of a test host for each of their projects, one after another }
procedure TSdTestExplorer.ViewRun(Sender: TObject; Kind: TSdTestRunKind; Nodes: TList);
var
  I: Integer;
  F: string;
begin
  if Busy then Exit;
  if Nodes = nil then
  begin
    Refresh;
    F := DefaultProject;
    if F = '' then
    begin
      MessageBox(FMain.Handle, PChar(STestsNone + ' (File | New | Other | Test Project makes one).'), AppTitle,
        MB_OK or MB_ICONINFORMATION);
      Exit;
    end;
    Queue(Kind, nil, F);
  end
  else
    for I := 0 to FModel.ProjectCount - 1 do Queue(Kind, Nodes, FModel.Projects[I].FileName);
  RunQueued;
end;

function TSdTestExplorer.Busy: Boolean;
begin
  Result := (FRun <> nil) or (FJobs.Count > 0);
end;

function TSdTestExplorer.Running: Boolean;
begin
  Result := FRun <> nil;
end;

procedure TSdTestExplorer.UpdateActions(CanRun: Boolean);
var
  App: TAppBuilder;
begin
  App := TAppBuilder(FMain);
  { one run of a test host at a time, not while the debugger or the profiler runs }
  App.aRunTests.Enabled := CanRun and not Busy;
  App.aDebugTests.Enabled := App.aRunTests.Enabled;
  App.aRunTestsCoverage.Enabled := App.aRunTests.Enabled;
  App.aRunTest.Enabled := App.aRunTests.Enabled;
  App.aDebugTest.Enabled := App.aRunTests.Enabled;
  App.aCoverTest.Enabled := App.aRunTests.Enabled;
  FView.SetState(App.aRunTests.Enabled, FRun <> nil);
end;

function TSdTestExplorer.RunQueued: Boolean;
begin
  Result := FJobs.Count > 0;
  if not Result then Exit;
  FMsgs.Clear;
  StartNext;
end;

procedure TSdTestExplorer.Tell(const Text: string; Icon: Cardinal);
begin
  if FQuiet then FProblem := Text
  else MessageBox(FMain.Handle, PChar(Text), AppTitle, MB_OK or Icon);
end;

function TSdTestExplorer.DefaultProject: string;
var
  App: TAppBuilder;
  Prj: TSdTestNode;
  P: TSdProject;
begin
  Result := '';
  App := TAppBuilder(FMain);
  P := App.CurrentProject;
  if P <> nil then
  begin
    Prj := FModel.FindProject(P.FileName);
    if (Prj = nil) and not P.IsPackage and not P.IsLibrary and
      (P.FirstUsedUnitBy(['TestFramework'], App.FirstNameOf) >= 0) then Prj := FModel.AddProject(P.FileName);
    if Prj <> nil then Result := Prj.FileName;
  end;
  if (Result = '') and (FModel.ProjectCount > 0) then Result := FModel.Projects[0].FileName;
end;

function TSdTestExplorer.HostExe(P: TSdProject): string;
begin
  Result := LocalDataDir('TestHosts') + DataFolderName(P.FileName) + '\' + ExtractFileName(P.ExeName);
end;

{ a run of project ProjectFile's test host waits: its tests of Nodes (nil: all; none of them: no run) }
procedure TSdTestExplorer.Queue(Kind: TSdTestRunKind; Nodes: TList; const ProjectFile: string);
var
  J: TTestJob;
  I: Integer;
begin
  J := TTestJob.Create;
  J.ProjectFile := ProjectFile;
  J.Kind := Kind;
  if Nodes <> nil then
  begin
    for I := 0 to Nodes.Count - 1 do
      if SameText(TSdTestNode(Nodes[I]).Project.FileName, ProjectFile) then J.Nodes.Add(Nodes[I]);
    if J.Nodes.Count = 0 then
    begin
      J.Free;
      Exit;
    end;
  end;
  FJobs.Add(J);
end;

{ the next run waiting starts; one that cannot start ends the ones after it too }
procedure TSdTestExplorer.StartNext;
var
  App: TAppBuilder;
  J: TTestJob;
  P: TSdProject;
begin
  App := TAppBuilder(FMain);
  while (FRun = nil) and (FJobs.Count > 0) do
  begin
    J := TTestJob(FJobs[0]);
    FJobs.Delete(0);
    try
      P := App.OpenGroup.LoadedProjectOf(J.ProjectFile);
      if (P = nil) or not Start(P, J.Kind, J.Nodes) then FreeObjects(FJobs);
    finally
      J.Free;
    end;
  end;
  if (FRun = nil) and FStale then RefreshAll(nil);
  App.UpdateActionStates;
end;

{ Prj's test host built (TAppBuilder.CompileNow with FHostDir: Run's debug information, the program in a folder of
  its own) and started - without the debugger, under it, or under the coverage -, its pipe's name in its environment }
function TSdTestExplorer.Start(Prj: TSdProject; Kind: TSdTestRunKind; Nodes: TList): Boolean;
var
  App: TAppBuilder;
  Node: TSdTestNode;
  Host, Env, WorkDir, Params: string;
  Dirs, Files: TStringList;
  Err: Cardinal;
  Compiled: Boolean;
  I: Integer;
begin
  Result := False;
  App := TAppBuilder(FMain);
  if App.DebugControl.Active or (App.Sampler <> nil) or App.ProjectCompiler.Running then
  begin
    FProblem := 'The tests cannot run now: the debugger, the profiler or a compile is busy.';
    Exit;
  end;
  if Prj.IsPackage or Prj.IsLibrary or (Prj.Platform = spWin64) then
  begin
    Tell(Format('%s is no 32-bit program: its tests run in a Win32 program (Project | Options).',
      [ExtractFileName(Prj.FileName)]), MB_ICONINFORMATION);
    Exit;
  end;
  if (Kind = trDebug) and not DebuggerOptions.Integrated then Kind := trRun;
  Node := FModel.FindProject(Prj.FileName);
  if Node = nil then Node := FModel.AddProject(Prj.FileName);
  Host := HostExe(Prj);
  ForceDirectories(ExtractFilePath(Host));
  { the compile pumps messages: no discovery may free the nodes this run takes (Refresh) }
  FStarting := True;
  FHostDir := ExtractFilePath(Host);
  try
    Compiled := App.CompileProject(Prj, False, True, False, True);
  finally
    FHostDir := '';
    FStarting := False;
  end;
  if not Compiled then
  begin
    { DUnit is the user's: without it on the paths, where it comes from }
    for I := 0 to App.MessageList.Items.Count - 1 do
      if Pos('TESTFRAMEWORK.DCU', UpperCase(App.MessageList.Items[I])) > 0 then
      begin
        Tell('The test project needs DUnit: its unit TestFramework is on neither the library path nor ' +
          'the project''s search path. Add the folder of DUnit''s units on the Library page of Tools | Environment ' +
          'Options (DUnit: sourceforge.net/projects/dunit).', MB_ICONINFORMATION);
        Break;
      end;
    Exit;
  end;
  Dirs := TStringList.Create;
  App.DebugSourceDirs(Dirs);
  FRun := TSdTestRun.Create(FModel, Node, Kind, Nodes, FKnown, Dirs);
  FRun.OnChanged := Changed;
  FRun.OnFinished := Finished;
  Env := ProjectEnvironmentWith(Prj, TestPipeVariable, FRun.Channel.PipeName);
  WorkDir := Prj.OptStr('Parameters', 'DebugCWD', '');
  if WorkDir = '' then WorkDir := FolderArg(Prj.OutputDir);
  Params := Prj.OptStr('Parameters', 'RunParams', '');
  try
    case Kind of
      trRun:
        begin
          Result := App.StartProgram(Prj, Host, FProcess, Env, True, WorkDir);
          FRun.Channel.Process := FProcess;
        end;
      trDebug:
        begin
          App.DebugProject := Prj;
          Dirs.Clear;
          App.PrepareDebug(Dirs);
          { a failed check is a result, not a stop: the debugger stops at the exceptions the tested code raises }
          App.DebugControl.SessionIgnored.Text := TestFailureClasses;
          Result := App.DebugControl.Run(Host, Params, WorkDir, Dirs, False, Env);
          if not (Result and App.DebugControl.Active) then App.DebugProject := nil;
        end;
      trCoverage:
        begin
          Files := TStringList.Create;
          try
            TestedUnits(Files);
            FCover := TSdCoverage.Create(Host, Params, WorkDir, Env, Files, Dirs);
          finally
            Files.Free;
          end;
          FCover.OnEnded := CoverEnded;
          Result := FCover.Start(Err);
          if not Result then
            Tell('Cannot run ' + Host + BlockedExeHint(Host, SysErrorMessage(Err)), MB_ICONERROR)
          else
            App.DiagStart(FCover.ProcessId, ExtractFileName(Host));
        end;
    end;
  finally
    Dirs.Free;
  end;
  if not Result then
  begin
    FreeAndNil(FCover);
    FRun.OnFinished := nil;
    FRun.HostEnded(0);
    FreeAndNil(FRun);
    Changed(nil);
    Exit;
  end;
  App.ShowDockPanel(FPanel, False);
  FPanel.StatusText := Format('Running the tests of %s...', [ExtractFileName(Prj.FileName)]);
  FPanel.TabTextColor := clNone;
  Changed(nil);
end;

procedure TSdTestExplorer.Stop(Sender: TObject);
var
  App: TAppBuilder;
begin
  FreeObjects(FJobs);
  if FRun = nil then Exit;
  App := TAppBuilder(FMain);
  case FRun.Kind of
    trRun: if FProcess <> 0 then TerminateProcess(FProcess, 1);
    trDebug: if App.DebugControl.Active then App.DebugControl.Stop;
    trCoverage: if FCover <> nil then FCover.Stop;
  end;
end;

{ a test's state changed (Sender: the node), or many and the nodes too (nil: the host's tests matched with the
  sources - some may have gone): the view's rows }
procedure TSdTestExplorer.Changed(Sender: TObject);
begin
  if TAppBuilder(FMain).IsClosing then Exit;
  FView.ModelChanged(Sender = nil);
end;

{ the run ended: its failures into Messages' Tests group, the view's status line and the editor's marks; the run is
  freed and the next one starts once its channel is out of its own call (Next) }
procedure TSdTestExplorer.Finished(Sender: TObject);
var
  App: TAppBuilder;
  L: TList;
  I: Integer;
  T: TSdTestNode;
  S, F: string;
  Ln: Integer;
  Failed: Boolean;
begin
  App := TAppBuilder(FMain);
  if App.IsClosing or (FRun = nil) then Exit;
  Failed := (FRun.Failures + FRun.Errors) > 0;
  { the tests this run reported: one test's run does not report the others' failures again }
  L := FRun.Reported;
  for I := 0 to L.Count - 1 do
  begin
    T := TSdTestNode(L[I]);
    if not (T.State in [tsFailed, tsError]) then Continue;
    Failed := True;
    if T.FailFile <> '' then
    begin
      F := T.FailFile;
      Ln := T.FailLine;
    end
    else
    begin
      F := T.FileName;
      Ln := T.Line;
    end;
    if T.State = tsFailed then S := '[Failed] ' else S := '[Error] ';
    S := S + T.FullName + ': ';
    if (T.State = tsError) and (T.ErrorClass <> '') then S := S + T.ErrorClass + ': ';
    S := S + StringReplace(T.Message, #13#10, ' ', [rfReplaceAll]);
    if T.FailFile <> '' then S := S + Format(' (%s, line %d)', [ExtractFileName(T.FailFile), T.FailLine]);
    FMsgs.Add(S, F, Ln);
  end;
  FPanel.StatusText := FRun.Summary;
  FSummary := FRun.Summary;
  if Failed then FPanel.TabTextColor := UIErrorTabText else FPanel.TabTextColor := clNone;
  if Failed and (FMsgs.Count > 0) then
  begin
    FMsgs.Show;
    App.ShowBottom(BT_MESSAGES, False);
  end;
  for I := 0 to App.PageCount - 1 do ApplyMarks(App.Pages[I]);
  PostMessage(App.Handle, WM_SDTESTNEXT, 0, 0);
end;

{ a run that ended is freed - out of its channel's call and of the coverage's thread, once the coverage has its result
  (the pipe may close before the coverage's thread ends: CoverEnded posts WM_SDTESTNEXT again) - and the next one
  starts }
procedure TSdTestExplorer.Next;
begin
  if (FRun = nil) or not FRun.Finished or ((FCover <> nil) and FCover.Running) then Exit;
  FreeAndNil(FCover);
  if FProcess <> 0 then CloseHandle(FProcess);
  FProcess := 0;
  FreeAndNil(FRun);
  StartNext;
end;

procedure TSdTestExplorer.DebugEnded;
begin
  if (FRun <> nil) and (FRun.Kind = trDebug) then FRun.HostEnded(0);
end;

{ the program run with coverage ended: its coverage shown, the run ends (Finished) }
procedure TSdTestExplorer.CoverEnded(Sender: TObject);
var
  L: TList;
begin
  if TAppBuilder(FMain).IsClosing or (FCover = nil) then Exit;
  L := TList.Create;
  try
    FCover.TakeResult(L);
    FView.ShowCoverage(L);
  finally
    L.Free;
  end;
  if FRun <> nil then FRun.HostEnded(FCover.ExitCode);
  PostMessage(FMain.Handle, WM_SDTESTNEXT, 0, 0);
end;

{ the coverage shown or hidden (Show Coverage in Editor, a new one): the editor's pages with it }
procedure TSdTestExplorer.CoverageChanged(Sender: TObject);
var
  App: TAppBuilder;
  I: Integer;
begin
  App := TAppBuilder(FMain);
  for I := 0 to App.PageCount - 1 do ApplyMarks(App.Pages[I]);
end;

{ the view's Go to Code and Go to Failure: a test's method (its implementation), a class's declaration, a unit, the
  line where a test failed }
procedure TSdTestExplorer.GotoTest(Sender: TObject; Node: TSdTestNode; Failure: Boolean);
var
  App: TAppBuilder;
  Nav: TCINavigation;
  I, Line: Integer;
  P: TEditorPage;
begin
  App := TAppBuilder(FMain);
  if Failure then
  begin
    if Node.FailFile = '' then Exit;
    P := App.ShowFileLine(Node.FailFile, Node.FailLine, 1);
    if P <> nil then App.MarkErrorLine(P, Node.FailLine);
    Exit;
  end;
  if Node.FileName = '' then Exit;
  Line := Node.Line;
  if Node.Kind = tkTest then
  begin
    Nav := App.CodeInsightEngine.GetNavigation(Node.FileName, App.SourceOf(Node.FileName));
    try
      I := TestMethodLine(Nav, Node.DeclClass, Node.Name);
      if I > 0 then Line := I;
    finally
      Nav.Free;
    end;
  end;
  if Line <= 0 then Line := 1;
  App.ShowFileLine(Node.FileName, Line, 1);
end;

procedure TSdTestExplorer.TestsAtCaret(Nodes: TList);
var
  P: TEditorPage;
  Nav: TCINavigation;
  R, Cls: TCINavItem;
  Line, I: Integer;
  Found: TList;
begin
  P := TAppBuilder(FMain).ActivePage;
  if (P = nil) or not FModel.HasFile(P.FileName) then Exit;
  Nav := TAppBuilder(FMain).CodeInsightEngine.GetNavigation(P.FileName, P.GetSource);
  Found := TList.Create;
  try
    Line := P.Editor.CaretLine + 1;
    if not FModel.NodeAtMark(P.FileName, Nav, Line, Found) then
    begin
      R := Nav.At(Line, Cls);
      if (R <> nil) and (R.Owner <> nil) then FModel.NodeAtMark(P.FileName, Nav, R.Line, Found);
      if (Found.Count = 0) and (Cls <> nil) then FModel.NodeAtMark(P.FileName, nil, Cls.Line, Found);
    end;
    for I := 0 to Found.Count - 1 do TSdTestNode(Found[I]).Tests(Nodes);
  finally
    Found.Free;
    Nav.Free;
  end;
end;

{ the tests' marks of Page in the gutter - a class's at its declaration, a test method's at its implementation, in
  the image of its last result - and the coverage of its file; a page of a test unit the model does not know yet has
  the tests found again }
procedure TSdTestExplorer.ApplyMarks(Page: TEditorPage);
const
  MaxMarks = 1024;
  GutterIcons: array[TSdTestState] of TSdIcon = (iiGutterRun, iiTestMissing, iiGutterPassed, iiTestQueued,
    iiTestRunning, iiGutterFailed, iiGutterError);
var
  Nav: TCINavigation;
  Lines: TList;
  States: array[0..MaxMarks - 1] of TSdTestState;
  LineNos, Images: array of Integer;
  Count, I: Integer;
begin
  if (Page = nil) or TAppBuilder(FMain).IsClosing or not Page.IsPascal then Exit;
  Count := 0;
  Lines := TList.Create;
  try
    if FModel.HasFile(Page.FileName) then
    begin
      Nav := TAppBuilder(FMain).CodeInsightEngine.GetNavigation(Page.FileName, Page.GetSource);
      try
        FModel.FileMarks(Page.FileName, Nav, Lines, States, Count);
      finally
        Nav.Free;
      end;
    end
    else if (FRun = nil) and (FAsked.IndexOf(Page.FileName) < 0) and
      (Pos('TTESTCASE', UpperCase(Page.GetSource)) > 0) then
    begin
      { once: a file whose text names TTestCase without tests of the model (DUnit's own, a comment) asks again only
        after a save }
      FAsked.Add(Page.FileName);
      Wanted;
    end;
    SetLength(LineNos, Count);
    SetLength(Images, Count);
    for I := 0 to Count - 1 do
    begin
      LineNos[I] := Integer(Lines[I]);
      Images[I] := IconIndex(GutterIcons[States[I]]);
    end;
  finally
    Lines.Free;
  end;
  Page.ShowTestMarks(LineNos, Images, Count);
  Page.ShowCoverage(FView.FileCoverage(Page.FileName), FView.CoverageGen);
end;

procedure TSdTestExplorer.MarkClick(Page: TEditorPage; Line: Integer; const P: TPoint);
var
  App: TAppBuilder;
begin
  App := TAppBuilder(FMain);
  App.ShowFileLine(Page.FileName, Line, 1);
  App.UpdateActionStates;
  App.TestMarkPopup.Popup(P.X, P.Y);
end;

{ each test of the mark with its state and message, a class with its counts }
function TSdTestExplorer.MarkNote(Page: TEditorPage; Line: Integer): string;
var
  Nav: TCINavigation;
  Found: TList;
  I, Total, Passed, Failed: Integer;
  T: TSdTestNode;
begin
  Result := '';
  if (Page = nil) or not FModel.HasFile(Page.FileName) then Exit;
  Nav := TAppBuilder(FMain).CodeInsightEngine.GetNavigation(Page.FileName, Page.GetSource);
  Found := TList.Create;
  try
    if not FModel.NodeAtMark(Page.FileName, Nav, Line, Found) then Exit;
    for I := 0 to Found.Count - 1 do
    begin
      T := TSdTestNode(Found[I]);
      if Result <> '' then Result := Result + #13#10;
      if T.Kind = tkTest then
      begin
        Result := Result + T.FullName + ': ' + TestStateText(T.State);
        if T.Message <> '' then Result := Result + ' - ' + T.Message;
      end
      else
      begin
        T.Summary(Total, Passed, Failed);
        Result := Result + Format('%s: %d tests, %d passed, %d failed', [T.FullName, Total, Passed, Failed]);
      end;
    end;
    Result := Result + #13#10 + 'Click: Run, Debug or Run with Coverage';
  finally
    Found.Free;
    Nav.Free;
  end;
end;

{ Refresh's list of the group's units without the tests' own }
procedure TSdTestExplorer.TestedUnits(Files: TStrings);
var
  Tests: TStringList;
  I: Integer;
begin
  Tests := TStringList.Create;
  try
    FModel.TestFiles(Tests);
    for I := 0 to FKnown.Count - 1 do
      if SameText(ExtractFileExt(FKnown[I]), '.pas') and (Tests.IndexOf(FKnown[I]) < 0) and
        (Files.IndexOf(FKnown[I]) < 0) then Files.Add(FKnown[I]);
  finally
    Tests.Free;
  end;
end;

{ New Test Case's choices of a unit: its routines (''), then its classes, each with its public methods }
procedure TSdTestExplorer.TestMembers(const FileName: string; Classes: TStrings);
var
  Model: TCIBrowseModel;
  U: TCIBrowseUnit;
  S, M: TCIBrowseSym;
  I, J: Integer;
  Routines, Methods: TStringList;
begin
  Model := TAppBuilder(FMain).TypeModel(FileName);
  if Model = nil then Exit;
  U := Model.UnitOfFile(FileName);
  if U = nil then Exit;
  Routines := TStringList.Create;
  Classes.AddObject('', Routines);
  for I := 0 to U.Syms.Count - 1 do
  begin
    S := TCIBrowseSym(U.Syms[I]);
    if S.InImpl then Continue;
    if S.Kind in [ckProcedure, ckFunction] then
      Routines.Add(S.Name)
    else if (S.Kind = ckClass) and (S.Members <> nil) then
    begin
      Methods := TStringList.Create;
      Classes.AddObject(S.Name, Methods);
      for J := 0 to S.Members.Count - 1 do
      begin
        M := TCIBrowseSym(S.Members[J]);
        if (M.Kind in [ckProcedure, ckFunction]) and (M.Visibility in [cvPublic, cvPublished]) and
          (Methods.IndexOf(M.Name) < 0) then Methods.Add(M.Name);
      end;
    end;
  end;
end;

{ File | New | Other | Test Project's partner: a test unit of a unit of the group (New Test Case), in the test project -
  the active one, else the group's first -, the unit it tests joining that project when it is not in it }
procedure TSdTestExplorer.NewTestCase;
var
  App: TAppBuilder;
  Prj, P: TSdProject;
  Units, Methods: TStringList;
  I, Def: Integer;
  F, Cls, TestUnit, Tested: string;
  Model: TCIBrowseModel;
  U: TCIBrowseUnit;
  S: TCIBrowseSym;
  Component: Boolean;
begin
  App := TAppBuilder(FMain);
  Refresh;
  Prj := nil;
  for I := -1 to App.OpenGroup.Count - 1 do
  begin
    if I < 0 then P := App.CurrentProject else P := App.OpenGroup.Project(I);
    if (P <> nil) and not P.IsPackage and not P.IsLibrary and
      (P.FirstUsedUnitBy(['TestFramework'], App.FirstNameOf) >= 0) then
    begin
      Prj := P;
      Break;
    end;
  end;
  if Prj = nil then
  begin
    MessageBox(App.Handle, 'The project group has no test project: File | New | Other | Test Project makes one.',
      'New Test Case', MB_OK or MB_ICONINFORMATION);
    Exit;
  end;
  Units := TStringList.Create;
  Methods := TStringList.Create;
  try
    TestedUnits(Units);
    if Units.Count = 0 then
    begin
      MessageBox(App.Handle, 'The project group has no unit to test.', 'New Test Case', MB_OK or MB_ICONINFORMATION);
      Exit;
    end;
    Def := 0;
    if App.ActivePage <> nil then Def := Units.IndexOf(App.ActivePage.FileName);
    if Def < 0 then Def := 0;
    if not TNewTestDlg.Execute(App, Units, Def, Prj.Dir, TestMembers, F, Cls, TestUnit, Methods) then Exit;
    { a component's class is made with an owner }
    Component := False;
    Model := App.TypeModel(F);
    if Model <> nil then U := Model.UnitOfFile(F) else U := nil;
    if (U <> nil) and (Cls <> '') then
      for I := 0 to U.Syms.Count - 1 do
      begin
        S := TCIBrowseSym(U.Syms[I]);
        if (S.Kind = ckClass) and SameText(S.Name, Cls) then
        begin
          Component := S.DescendsFrom('TComponent');
          Break;
        end;
      end;
    if Prj <> App.CurrentProject then App.SetActiveProject(Prj);
    Tested := ChangeFileExt(ExtractFileName(F), '');
    if Prj.FindUnitByName(Tested) = nil then App.ProjectAddUnitTo(Prj, F, '');
    App.NewProjectUnit(TestUnit, NewTestCaseSource(TestUnit, Tested, Cls, Component, Methods));
  finally
    Methods.Free;
    Units.Free;
  end;
  Wanted;
end;

procedure TSdTestExplorer.Act(Sender: TObject);
var
  App: TAppBuilder;
  L: TList;
  Kind: TSdTestRunKind;
begin
  App := TAppBuilder(FMain);
  if Sender = App.aViewTestExplorer then
  begin
    App.ViewDockPanel(FPanel);
    Exit;
  end;
  if (Sender = App.aDebugTests) or (Sender = App.aDebugTest) then Kind := trDebug
  else if (Sender = App.aRunTestsCoverage) or (Sender = App.aCoverTest) then Kind := trCoverage
  else Kind := trRun;
  if (Sender = App.aRunTest) or (Sender = App.aDebugTest) or (Sender = App.aCoverTest) then
  begin
    L := TList.Create;
    try
      TestsAtCaret(L);
      if L.Count > 0 then ViewRun(App, Kind, L);
    finally
      L.Free;
    end;
  end
  else
    ViewRun(App, Kind, nil);
end;

function TSdTestExplorer.StartForExpert(const ProjectFile, Test: string; out Problem: string): Boolean;
var
  App: TAppBuilder;
  F: string;
  Prj, Node: TSdTestNode;
  Nodes, L: TList;
  I: Integer;
begin
  Result := False;
  Problem := '';
  App := TAppBuilder(FMain);
  if Busy then
  begin
    Problem := 'Tests are running already.';
    Exit;
  end;
  if App.DebugControl.Active or (App.Sampler <> nil) or App.ProjectCompiler.Running then
  begin
    Problem := 'The tests cannot run now: the debugger, the profiler or a compile is busy.';
    Exit;
  end;
  Refresh;
  if ProjectFile = '' then F := DefaultProject else F := ProjectFile;
  Prj := nil;
  if F <> '' then Prj := FModel.FindProject(F);
  if Prj = nil then
  begin
    if ProjectFile = '' then Problem := STestsNone + '.'
    else Problem := ExtractFileName(ProjectFile) + ' has no DUnit tests that the Test Explorer found.';
    Exit;
  end;
  Node := nil;
  if Test <> '' then
  begin
    Node := FindNamedTest(FModel, Prj, Test);
    if Node = nil then
    begin
      Problem := 'The Test Explorer knows no test ' + Test + ' in ' + ExtractFileName(Prj.FileName) + '.';
      Exit;
    end;
  end;
  Nodes := nil;
  L := TList.Create;
  try
    { the tests the results report: those of this run, by their full names (the nodes may be made again) }
    if Node <> nil then Node.Tests(L) else Prj.Tests(L);
    FExpertTests := #10;
    for I := 0 to L.Count - 1 do FExpertTests := FExpertTests + TSdTestNode(L[I]).FullName + #10;
    FExpertProject := Prj.FileName;
    FSummary := '';
    if Node <> nil then
    begin
      Nodes := TList.Create;
      Nodes.Add(Node);
    end;
    Queue(trRun, Nodes, Prj.FileName);
    FQuiet := True;
    FProblem := '';
    try
      if not RunQueued then
      begin
        Problem := 'There is no test to run.';
        Exit;
      end;
    finally
      FQuiet := False;
    end;
  finally
    Nodes.Free;
    L.Free;
  end;
  if FRun = nil then
  begin
    Problem := FProblem;
    if Problem = '' then Problem := 'The test project could not be built or started: the Messages view says why.';
    Exit;
  end;
  Result := True;
end;

{ each with its state - those that did not run too -; the run's own summary when not all ran }
procedure TSdTestExplorer.ExpertResults(Results: TStrings; out Summary: string);
const
  States: array[TSdTestState] of string = ('not run', 'missing', 'passed', 'not run', 'not run', 'failed', 'error');
var
  Prj: TSdTestNode;
  T: TSdTestNode;
  L: TList;
  I, Total, Passed, Failed, NotRun: Integer;
  S: string;
begin
  Results.Clear;
  Summary := 'No results.';
  Prj := FModel.FindProject(FExpertProject);
  if Prj = nil then Exit;
  Total := 0;
  Passed := 0;
  Failed := 0;
  NotRun := 0;
  L := TList.Create;
  try
    Prj.Tests(L);
    for I := 0 to L.Count - 1 do
    begin
      T := TSdTestNode(L[I]);
      if Pos(#10 + T.FullName + #10, FExpertTests) = 0 then Continue;
      Inc(Total);
      case T.State of
        tsPassed: Inc(Passed);
        tsFailed, tsError: Inc(Failed);
      else
        Inc(NotRun);
      end;
      S := States[T.State] + #9 + T.FullName + #9 + IntToStr(T.Ms) + #9 + T.FailFile + #9 + IntToStr(T.FailLine) + #9;
      if T.ErrorClass <> '' then S := S + T.ErrorClass + ': ';
      Results.Add(S + StringReplace(T.Message, #13#10, ' ', [rfReplaceAll]));
    end;
  finally
    L.Free;
  end;
  Summary := Format('%d tests: %d passed, %d failed', [Total, Passed, Failed]);
  if NotRun > 0 then Summary := Summary + Format(', %d not run', [NotRun]);
  if ((NotRun > 0) or (Total = 0)) and (FSummary <> '') then
    Summary := Summary + ' (the Test Explorer: ' + FSummary + ')';
end;

procedure TSdTestExplorer.DumpState(L: TStrings);
var
  S: string;
begin
  L.Add('tests=' + FView.DebugText);
  if FRun = nil then S := 'none'
  else S := Format('%d finished=%d %s', [Ord(FRun.Kind), Ord(FRun.Finished), FRun.Summary]);
  L.Add(Format('testrun=%s jobs=%d cover=%d status=%s', [S, FJobs.Count, Ord(FCover <> nil), FPanel.StatusText]));
end;

end.
