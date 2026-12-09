{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdTests;

{ The Test Explorer's model: the DUnit tests of the project group and their results.

  TSdTestModel holds a tree per test project - project, unit, class, test. The tests are found in the sources
  (Discover): the classes of a project's units that derive from TestFramework's TTestCase, each with the published
  methods of its own and of its ancestors up to TTestCase, as DUnit's TTestSuite runs them. The test host names the
  tests DUnit has registered (D6StudioTestRunner, its protocol there): a test found in the sources gets the host's id,
  a registered test the sources do not show is added under a unit node "(registered)", and a test of the sources that
  is not registered is tsMissing.

  TSdTestChannel is the IDE's end of the named pipe the test host reports through: a thread reads its lines and hands
  them to the IDE's thread as fields. TSdTestRun is one run of a test host: it follows the host's protocol, puts the
  results into the model and says where each failure was raised (TSdAddrLines, the host's debug information). }

interface

uses
  Windows, Messages, SysUtils, Classes, SdCodeInsight, SdDbgTD32, SdDbgModules, SdProject;

type
  TSdTestKind = (tkProject, tkUnit, tkClass, tkTest);
  { a test's state; a group's is the worst of its tests' (TSdTestNode.Summary): the order counts from tsError down }
  TSdTestState = (tsNone, tsMissing, tsPassed, tsQueued, tsRunning, tsFailed, tsError);

  TSdTestNode = class
  private
    FChildren: TList;
    FParent: TSdTestNode;
    function GetChild(I: Integer): TSdTestNode;
  public
    Kind: TSdTestKind;
    Name: string;            // a project's file name, a unit's name, a class's name, a test's method name
    FileName: string;        // the source that declares it (a project: its .dpr; a test: where its method is declared)
    Line: Integer;           // the declaration's line (1-based; 0 unknown)
    DeclClass: string;       // a test: the class that declares its method (its own or an ancestor)
    Found: Boolean;          // in the sources (else only registered)
    RunId: Integer;          // the host's id in its last listing (0: not registered)
    State: TSdTestState;
    Ms: Cardinal;            // the last run's time
    ErrorClass, Message: string;
    FailFile: string;        // where the failure was raised ('' unknown)
    FailLine: Integer;
    Opened: Boolean;         // the view's
    Mark: Boolean;           // for the model's passes
    constructor Create(AParent: TSdTestNode; AKind: TSdTestKind; const AName: string);
    destructor Destroy; override;
    function Count: Integer;
    function Find(AKind: TSdTestKind; const AName: string): TSdTestNode;
    { the tests under it (itself for a test), in order }
    procedure Tests(List: TList);
    { the worst state of its tests; Total, Passed, Failed: how many tests, passed, failed or in error }
    function Summary: TSdTestState; overload;
    function Summary(out Total, Passed, Failed: Integer): TSdTestState; overload;
    function Project: TSdTestNode;
    { 'Unit.TClass.TestName' }
    function FullName: string;
    procedure ClearResult;
    { its children in the order of Compare (two TSdTestNode), theirs too }
    procedure Sort(Compare: TListSortCompare);
    property Parent: TSdTestNode read FParent;
    property Children[I: Integer]: TSdTestNode read GetChild; default;
  end;

  TSdTestModel = class
  private
    FProjects: TList;
    function GetProject(I: Integer): TSdTestNode;
  public
    constructor Create;
    destructor Destroy; override;
    function ProjectCount: Integer;
    property Projects[I: Integer]: TSdTestNode read GetProject;
    function FindProject(const FileName: string): TSdTestNode;
    { the tests of the project ProjectFile, whose units are UnitFiles, found again in Model: the results of the tests
      that stay are kept; a project without tests leaves the model. True when the tree changed }
    function Discover(const ProjectFile: string; UnitFiles: TStrings; Model: TCIBrowseModel): Boolean;
    { the projects that are not in Files (the group's) leave the model }
    function KeepProjects(Files: TStrings): Boolean;
    { the project ProjectFile with nothing found in the sources, for the tests its host registers }
    function AddProject(const ProjectFile: string): TSdTestNode;
    { the test of the project with the class AClass and the method Method ('' a class: the class) }
    function FindTest(Project: TSdTestNode; const AClass, Method: string): TSdTestNode;
    { the source file of the name Name (a debug information's source, a scratch copy's) among the tests' files and
      Others ('' none) }
    function FileByName(const Name: string; Others: TStrings): string;
    { the marks of a source file: in Lines its classes' declarations and the implementations of the test methods it
      declares (1-based; Nav: the file's navigation), in States each one's state - the worst of the tests that run
      it }
    procedure FileMarks(const FileName: string; Nav: TCINavigation; Lines: TList; out States: array of TSdTestState;
      out Count: Integer);
    { the test node that a mark of FileName at Line stands for: a class's or a test method's, nil none }
    function NodeAtMark(const FileName: string; Nav: TCINavigation; Line: Integer; Nodes: TList): Boolean;
    { the source files of the tests' classes (to keep out of a coverage) }
    procedure TestFiles(Files: TStrings);
    { a class or a test of the model is declared in FileName }
    function HasFile(const FileName: string): Boolean;
  end;

  { the places of addresses in a test host's modules, by their debug information: TDbgProcessView's modules, each at a
    base of its own (the host may have ended); one per run }
  TSdAddrLines = class(TDbgProcessView)
  private
    FPaths: TStringList;                 // a module's path -> its base here
  protected
    function ReadMemRaw(Addr: Cardinal; var Buf; Size: Integer): Boolean; override;
  public
    constructor Create(SourceDirs: TStrings);
    destructor Destroy; override;
    { the source file (found as the debugger finds it, through SourceDirs; else its name in the debug information) and
      the line of the address Rva of the module Module; False when unknown }
    function LineOf(const Module: string; Rva: Cardinal; out FileName: string; out Line: Integer): Boolean;
  end;

  TSdTestFieldsEvent = procedure(Sender: TObject; Fields: TStrings) of object;

  { the IDE's end of the named pipe of a test host: made before the host starts (its name goes into the host's
    environment, D6STUDIO_TEST_PIPE), it waits for the host; a thread reads the lines and posts them to the IDE's
    thread, which gets each as its fields (OnFields), and OnClosed when the host closed the pipe or ended }
  TSdTestChannel = class
  private
    FPipe: THandle;
    FName: string;
    FWnd: HWND;
    FThread: TThread;
    FStop: THandle;
    FQueue: TStringList;
    FLock: TRTLCriticalSection;
    FClosed: Boolean;
    FConnected: Boolean;                 // the host opened the pipe (the reader thread sets it)
    FProcess: THandle;
    FOnFields: TSdTestFieldsEvent;
    FOnClosed: TNotifyEvent;
    procedure WndProc(var Message: TMessage);
    procedure Deliver;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Send(const Fields: array of string);
    property PipeName: string read FName;
    property Closed: Boolean read FClosed;
    property Connected: Boolean read FConnected;
    { the host's process (0: unknown - the debugger's or the coverage's): while it has not opened the pipe, its end
      closes the channel }
    property Process: THandle read FProcess write FProcess;
    property OnFields: TSdTestFieldsEvent read FOnFields write FOnFields;
    property OnClosed: TNotifyEvent read FOnClosed write FOnClosed;
  end;

  TSdTestRunKind = (trRun, trDebug, trCoverage);

  { One run of a test host of a project: the channel, the host's protocol and the results in the model. Selected: the
    tests to run (none: all). OnChanged: a test's state changed (nil: many); OnFinished: the host ended or closed the
    pipe - Finished, Summary. The project's nodes must stay while it runs: the IDE finds the tests in the sources
    again (TSdTestModel.Discover) only after the run }
  TSdTestRun = class
  private
    FModel: TSdTestModel;
    FProject: TSdTestNode;
    FChannel: TSdTestChannel;
    FKind: TSdTestRunKind;
    FIds: TList;                         // the host's id - 1 -> TSdTestNode (nil: a suite)
    FListing: TStringList;               // the host's nodes while it lists them: 'id' -> parent id, name
    FSelected: TList;
    FReported: TList;                    // the tests whose end the host reported (or that ended with it)
    FCodePage: Integer;
    FLines: TSdAddrLines;
    FFinished, FDone, FQuit: Boolean;
    FRun, FFailures, FErrors: Integer;
    FMs: Cardinal;
    FKnownFiles: TStrings;
    FOnChanged: TNotifyEvent;
    FOnFinished: TNotifyEvent;
    function Text(const S: string): string;
    procedure ChannelFields(Sender: TObject; Fields: TStrings);
    procedure ChannelClosed(Sender: TObject);
    procedure EndListing;
    procedure Changed(Node: TSdTestNode);
    procedure Finish;
  public
    { Selected: test nodes of Project's (the run keeps a copy); KnownFiles: the files a failure's source name is
      looked for among, besides the tests' (the run does not own it); SourceDirs: where the sources of the host's debug
      information are looked for }
    constructor Create(Model: TSdTestModel; Project: TSdTestNode; Kind: TSdTestRunKind; Selected: TList;
      KnownFiles, SourceDirs: TStrings);
    destructor Destroy; override;
    { the host ended - the debugger's session or the coverage's: a host that never opened the pipe ends the run (one that
      did ends it as the pipe closes, after its last lines) }
    procedure HostEnded(ExitCode: Cardinal);
    function Summary: string;
    property Channel: TSdTestChannel read FChannel;
    property Project: TSdTestNode read FProject;
    property Kind: TSdTestRunKind read FKind;
    property Finished: Boolean read FFinished;
    property Failures: Integer read FFailures;
    { the tests this run reported (TSdTestNode) }
    property Reported: TList read FReported;
    property Errors: Integer read FErrors;
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
    property OnFinished: TNotifyEvent read FOnFinished write FOnFinished;
  end;

const
  TestPipeVariable = 'D6STUDIO_TEST_PIPE';
  { the unit the IDE links into a test host, its resource and the call of its main block }
  TestRunnerUnit = 'D6StudioTestRunner';
  TestRunnerResource = 'D7STESTRUNNER';
  TestRunnerCall = 'D6StudioTestRunner.RunRegisteredTests;';
  { DUnit's exceptions of a failed check, which Debug Tests' session ignores (one a line) }
  TestFailureClasses = 'ETestFailure'#13#10'EStopTestsFailure';
  { the unit node of the tests the host registers that the sources do not show }
  RegisteredUnitName = '(registered)';
  { a test host's compile that did not find DUnit's unit }
  STestNeedsDUnit = 'The test project needs DUnit: its unit TestFramework is on neither the library path nor the ' +
    'project''s search path';

{ the class Sym (a class of the browse model) derives from TestFramework's TTestCase }
function IsTestCaseClass(Sym: TCIBrowseSym): Boolean;
{ the line (1-based) where the method AClass.Method is implemented in a file's navigation Nav; 0 none }
function TestMethodLine(Nav: TCINavigation; const AClass, Method: string): Integer;
{ the state's words for a tip and the state dump }
function TestStateText(S: TSdTestState): string;
{ the text of the test host's runner unit (the resource TestRunnerResource) }
function TestRunnerSource: string;
{ P is a DUnit test project: a program (no package or library) whose sources name TestFramework (FirstName: the
  compiles' cache of the files' first names) }
function IsTestProject(P: TSdProject; FirstName: TSdFirstNameFunc): Boolean;
{ a failed test (tsFailed, tsError) in one line: 'Unit.TClass.Test: [EClass: ]message' }
function TestFailureText(T: TSdTestNode): string;
{ where a failed test failed - else where it is declared }
procedure TestFailurePlace(T: TSdTestNode; out FileName: string; out Line: Integer);
{ the compile of a test host failed because the compiler found no DUnit (STestNeedsDUnit) }
function MissingDUnit(C: TSdCompiler): Boolean;
{ STestNeedsDUnit and where P finds it: a Win32 project the user's DUnit on Delphi 6's library path, a Win64 one RAD
  Studio's in its search path or the Win64 library path }
function DUnitMissingText(P: TSdProject): string;
implementation

uses
  Utf8Mode, SdEncoding;

const
  WM_TESTLINES = WM_USER + 1;
  FILE_FLAG_FIRST_PIPE_INSTANCE = $00080000;      // Windows 2000 and later: the pipe is this channel's alone
  StateTexts: array[TSdTestState] of string = ('not run', 'not registered', 'passed', 'queued', 'running',
    'failed', 'error');

var
  ChannelSeq: Integer;

function TestMethodLine(Nav: TCINavigation; const AClass, Method: string): Integer;
var
  I: Integer;
  R: TCINavItem;
begin
  Result := 0;
  if Nav = nil then Exit;
  for I := 0 to Nav.Routines.Count - 1 do
  begin
    R := TCINavItem(Nav.Routines[I]);
    if (R.Owner <> nil) and SameText(R.Owner.Name, AClass) and SameText(R.Name, Method) and (R.Line > 0) then
    begin
      Result := R.Line;
      Exit;
    end;
  end;
end;

function TestStateText(S: TSdTestState): string;
begin
  Result := StateTexts[S];
end;

function TestRunnerSource: string;
begin
  Result := RcDataText(TestRunnerResource);
end;

function IsTestProject(P: TSdProject; FirstName: TSdFirstNameFunc): Boolean;
begin
  Result := (P <> nil) and not P.IsPackage and not P.IsLibrary and (P.FirstUsedUnitBy(['TestFramework'], FirstName) >= 0);
end;

function TestFailureText(T: TSdTestNode): string;
begin
  Result := T.FullName + ': ';
  if (T.State = tsError) and (T.ErrorClass <> '') then Result := Result + T.ErrorClass + ': ';
  Result := Result + StringReplace(T.Message, #13#10, ' ', [rfReplaceAll]);
end;

procedure TestFailurePlace(T: TSdTestNode; out FileName: string; out Line: Integer);
begin
  if T.FailFile <> '' then
  begin
    FileName := T.FailFile;
    Line := T.FailLine;
  end
  else
  begin
    FileName := T.FileName;
    Line := T.Line;
  end;
end;

function MissingDUnit(C: TSdCompiler): Boolean;
var
  I: Integer;
begin
  Result := False;
  { dcc32: File not found: 'TestFramework.dcu'; dcc64: Unit 'TestFramework' not found }
  for I := 0 to C.MessageCount - 1 do
    if (Pos('TESTFRAMEWORK.DCU', UpperCase(C.Messages[I].Text)) > 0) or
      ((Pos('''TESTFRAMEWORK''', UpperCase(C.Messages[I].Text)) > 0) and
      (Pos('NOT FOUND', UpperCase(C.Messages[I].Text)) > 0)) then
    begin
      Result := True;
      Exit;
    end;
end;

function DUnitMissingText(P: TSdProject): string;
begin
  if P.Platform = spWin64 then
    Result := STestNeedsDUnit + '. A Win64 test project takes RAD Studio''s: add $(BDS)\source\DUnit\src to the ' +
      'project''s search path (Project | Options | Directories/Conditionals) or to the Win64 library path (Tools | ' +
      'Environment Options | Library).'
  else
    Result := STestNeedsDUnit + '. Add the folder of DUnit''s units on the Library page of Tools | Environment ' +
      'Options (DUnit: sourceforge.net/projects/dunit).';
end;
function IsTestCaseClass(Sym: TCIBrowseSym): Boolean;
begin
  Result := (Sym <> nil) and (Sym.Kind = ckClass) and not SameText(Sym.Name, 'TTestCase') and
    Sym.DescendsFrom('TTestCase');
end;

function Unescape(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '\') and (I < Length(S)) then
    begin
      Inc(I);
      case S[I] of
        't': Result := Result + #9;
        'r': Result := Result + #13;
        'n': Result := Result + #10;
      else
        Result := Result + S[I];
      end;
    end
    else
      Result := Result + S[I];
    Inc(I);
  end;
end;

function Escape(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    case S[I] of
      '\': Result := Result + '\\';
      #9: Result := Result + '\t';
      #13: Result := Result + '\r';
      #10: Result := Result + '\n';
    else
      Result := Result + S[I];
    end;
end;

{ ---------------------------------------------------------------- TSdTestNode }

constructor TSdTestNode.Create(AParent: TSdTestNode; AKind: TSdTestKind; const AName: string);
begin
  inherited Create;
  FChildren := TList.Create;
  FParent := AParent;
  Kind := AKind;
  Name := AName;
  if AParent <> nil then AParent.FChildren.Add(Self);
end;

destructor TSdTestNode.Destroy;
var
  I: Integer;
begin
  for I := 0 to FChildren.Count - 1 do
  begin
    TSdTestNode(FChildren[I]).FParent := nil;
    TSdTestNode(FChildren[I]).Free;
  end;
  FChildren.Free;
  if FParent <> nil then FParent.FChildren.Remove(Self);
  inherited;
end;

function TSdTestNode.GetChild(I: Integer): TSdTestNode;
begin
  Result := TSdTestNode(FChildren[I]);
end;

function TSdTestNode.Count: Integer;
begin
  Result := FChildren.Count;
end;

function TSdTestNode.Find(AKind: TSdTestKind; const AName: string): TSdTestNode;
var
  I: Integer;
begin
  for I := 0 to FChildren.Count - 1 do
  begin
    Result := TSdTestNode(FChildren[I]);
    if (Result.Kind = AKind) and SameText(Result.Name, AName) then Exit;
  end;
  Result := nil;
end;

procedure TSdTestNode.Tests(List: TList);
var
  I: Integer;
begin
  if Kind = tkTest then
    List.Add(Self)
  else
    for I := 0 to FChildren.Count - 1 do TSdTestNode(FChildren[I]).Tests(List);
end;

function TSdTestNode.Summary: TSdTestState;
var
  Total, Passed, Failed: Integer;
begin
  Result := Summary(Total, Passed, Failed);
end;

function TSdTestNode.Summary(out Total, Passed, Failed: Integer): TSdTestState;
var
  L: TList;
  I: Integer;
  S: TSdTestState;
begin
  Result := tsNone;
  Total := 0;
  Passed := 0;
  Failed := 0;
  L := TList.Create;
  try
    Tests(L);
    Total := L.Count;
    for I := 0 to L.Count - 1 do
    begin
      S := TSdTestNode(L[I]).State;
      if S = tsPassed then Inc(Passed)
      else if S in [tsFailed, tsError] then Inc(Failed);
      if S > Result then Result := S;
    end;
    { a group with tests run and others not: not run while none failed or runs }
    if (Result = tsPassed) and (Passed < Total) then Result := tsNone;
  finally
    L.Free;
  end;
end;

function TSdTestNode.Project: TSdTestNode;
begin
  Result := Self;
  while Result.FParent <> nil do Result := Result.FParent;
end;

function TSdTestNode.FullName: string;
var
  N: TSdTestNode;
begin
  Result := Name;
  N := FParent;
  while (N <> nil) and (N.Kind <> tkProject) do
  begin
    Result := N.Name + '.' + Result;
    N := N.FParent;
  end;
end;

procedure TSdTestNode.Sort(Compare: TListSortCompare);
var
  I: Integer;
begin
  FChildren.Sort(Compare);
  for I := 0 to FChildren.Count - 1 do TSdTestNode(FChildren[I]).Sort(Compare);
end;

procedure TSdTestNode.ClearResult;
begin
  Ms := 0;
  ErrorClass := '';
  Message := '';
  FailFile := '';
  FailLine := 0;
end;

{ ---------------------------------------------------------------- TSdTestModel }

constructor TSdTestModel.Create;
begin
  inherited Create;
  FProjects := TList.Create;
end;

destructor TSdTestModel.Destroy;
var
  I: Integer;
begin
  for I := 0 to FProjects.Count - 1 do TObject(FProjects[I]).Free;
  FProjects.Free;
  inherited;
end;

function TSdTestModel.ProjectCount: Integer;
begin
  Result := FProjects.Count;
end;

function TSdTestModel.GetProject(I: Integer): TSdTestNode;
begin
  Result := TSdTestNode(FProjects[I]);
end;

function TSdTestModel.FindProject(const FileName: string): TSdTestNode;
var
  I: Integer;
begin
  for I := 0 to FProjects.Count - 1 do
  begin
    Result := TSdTestNode(FProjects[I]);
    if SameText(Result.FileName, FileName) then Exit;
  end;
  Result := nil;
end;

function TSdTestModel.AddProject(const ProjectFile: string): TSdTestNode;
begin
  Result := FindProject(ProjectFile);
  if Result <> nil then Exit;
  Result := TSdTestNode.Create(nil, tkProject, ChangeFileExt(ExtractFileName(ProjectFile), ''));
  Result.FileName := ProjectFile;
  Result.Found := True;
  FProjects.Add(Result);
end;

function TSdTestModel.Discover(const ProjectFile: string; UnitFiles: TStrings; Model: TCIBrowseModel): Boolean;
var
  P, U, C, T: TSdTestNode;
  Files: TStringList;
  Old: TList;
  I, J, K: Integer;
  Sym, A, M: TCIBrowseSym;
  Seen: TStringList;
  Shape, NewShape: string;

  { the tree's shape from the sources (not the registered tests): to tell whether anything changed }
  function ShapeOf(N: TSdTestNode): string;
  var
    I: Integer;
    L: TStringList;
  begin
    { the children in any order: the view sorts them }
    L := TStringList.Create;
    try
      for I := 0 to N.Count - 1 do
        if (N.Kind <> tkProject) or (N[I].Name <> RegisteredUnitName) then L.Add(ShapeOf(N[I]));
      L.Sort;
      Result := N.Name + '@' + N.FileName + ':' + IntToStr(N.Line) + '/' + N.DeclClass + '(' + L.CommaText + ')';
    finally
      L.Free;
    end;
  end;

  { the old node of the same place, whose result the new one takes }
  procedure TakeResult(N: TSdTestNode);
  var
    I: Integer;
    O: TSdTestNode;
  begin
    for I := 0 to Old.Count - 1 do
    begin
      O := TSdTestNode(Old[I]);
      if SameText(O.FullName, N.FullName) or
        (SameText(O.Name, N.Name) and SameText(O.Parent.Name, N.Parent.Name)) then
      begin
        N.State := O.State;
        N.Ms := O.Ms;
        N.ErrorClass := O.ErrorClass;
        N.Message := O.Message;
        N.FailFile := O.FailFile;
        N.FailLine := O.FailLine;
        N.RunId := O.RunId;
        Old.Delete(I);
        Exit;
      end;
    end;
  end;

  { the opened state of the old group of the same place }
  procedure TakeOpened(N: TSdTestNode; OldP: TSdTestNode);
  var
    O: TSdTestNode;
  begin
    if OldP = nil then Exit;
    if N.Kind = tkUnit then
      O := OldP.Find(tkUnit, N.Name)
    else
    begin
      O := OldP.Find(tkUnit, N.Parent.Name);
      if O <> nil then O := O.Find(tkClass, N.Name);
    end;
    if O <> nil then N.Opened := O.Opened;
  end;

var
  OldP: TSdTestNode;
begin
  OldP := FindProject(ProjectFile);
  if OldP <> nil then Shape := ShapeOf(OldP) else Shape := '';
  Files := TStringList.Create;
  Old := TList.Create;
  Seen := TStringList.Create;
  try
    Files.Sorted := True;
    Files.CaseSensitive := False;
    Files.Duplicates := dupIgnore;
    Files.AddStrings(UnitFiles);
    Seen.Sorted := True;
    Seen.CaseSensitive := False;
    if OldP <> nil then OldP.Tests(Old);
    P := TSdTestNode.Create(nil, tkProject, ChangeFileExt(ExtractFileName(ProjectFile), ''));
    P.FileName := ProjectFile;
    P.Found := True;
    if OldP <> nil then P.Opened := OldP.Opened else P.Opened := True;
    if Model <> nil then
      for I := 0 to Model.ClassList.Count - 1 do
      begin
        Sym := TCIBrowseSym(Model.ClassList[I]);
        if (Sym.UnitInfo = nil) or (Files.IndexOf(Sym.UnitInfo.FileName) < 0) or not IsTestCaseClass(Sym) then
          Continue;
        U := P.Find(tkUnit, Sym.UnitInfo.Name);
        if U = nil then
        begin
          U := TSdTestNode.Create(P, tkUnit, Sym.UnitInfo.Name);
          U.FileName := Sym.UnitInfo.FileName;
          U.Found := True;
          U.Opened := True;
          TakeOpened(U, OldP);
        end;
        C := TSdTestNode.Create(U, tkClass, Sym.Name);
        C.FileName := Sym.UnitInfo.FileName;
        C.Line := Sym.Line;
        C.Found := True;
        TakeOpened(C, OldP);
        { the published methods of the class and of its ancestors up to TTestCase: DUnit runs them all, the
          class's own first; a method the class declares again is its own }
        Seen.Clear;
        A := Sym;
        K := 0;
        while (A <> nil) and not SameText(A.Name, 'TTestCase') and (K < 64) do
        begin
          if A.Members <> nil then
            for J := 0 to A.Members.Count - 1 do
            begin
              M := TCIBrowseSym(A.Members[J]);
              if (M.Visibility <> cvPublished) or not (M.Kind in [ckProcedure, ckFunction]) or
                (Seen.IndexOf(M.Name) >= 0) then Continue;
              Seen.Add(M.Name);
              T := TSdTestNode.Create(C, tkTest, M.Name);
              if A.UnitInfo <> nil then T.FileName := A.UnitInfo.FileName;
              T.Line := M.Line;
              T.DeclClass := A.Name;
              T.Found := True;
              TakeResult(T);
            end;
          A := A.Ancestor;
          Inc(K);
        end;
      end;
    { nothing changed: the old nodes stay - the view's rows and a run's lists hold them - with their results }
    NewShape := ShapeOf(P);
    if (OldP <> nil) and (NewShape = Shape) then
    begin
      P.Free;
      Result := False;
      Exit;
    end;
    { the tests the host registered that the sources do not show stay }
    if OldP <> nil then
    begin
      U := OldP.Find(tkUnit, RegisteredUnitName);
      if U <> nil then
      begin
        OldP.FChildren.Remove(U);
        U.FParent := P;
        P.FChildren.Add(U);
      end;
    end;
    Result := True;
    if OldP <> nil then
    begin
      I := FProjects.IndexOf(OldP);
      OldP.Free;
    end
    else
      I := FProjects.Count;
    if P.Count = 0 then
    begin
      P.Free;
      if OldP <> nil then FProjects.Delete(I);
      Result := OldP <> nil;
    end
    else if OldP <> nil then
      FProjects[I] := P
    else
      FProjects.Add(P);
  finally
    Seen.Free;
    Old.Free;
    Files.Free;
  end;
end;

function TSdTestModel.KeepProjects(Files: TStrings): Boolean;
var
  I, J: Integer;
  Keep: Boolean;
begin
  Result := False;
  for I := FProjects.Count - 1 downto 0 do
  begin
    Keep := False;
    for J := 0 to Files.Count - 1 do
      if SameText(Files[J], TSdTestNode(FProjects[I]).FileName) then Keep := True;
    if not Keep then
    begin
      TObject(FProjects[I]).Free;
      FProjects.Delete(I);
      Result := True;
    end;
  end;
end;

function TSdTestModel.FindTest(Project: TSdTestNode; const AClass, Method: string): TSdTestNode;
var
  I: Integer;
  C: TSdTestNode;
begin
  Result := nil;
  if Project = nil then Exit;
  for I := 0 to Project.Count - 1 do
  begin
    C := Project[I].Find(tkClass, AClass);
    if C = nil then Continue;
    if Method = '' then Result := C else Result := C.Find(tkTest, Method);
    if Result <> nil then Exit;
  end;
end;

function TSdTestModel.FileByName(const Name: string; Others: TStrings): string;
var
  I, J: Integer;
  N: string;
  P: TSdTestNode;
begin
  N := ExtractFileName(Name);
  if Others <> nil then
    for I := 0 to Others.Count - 1 do
      if SameText(ExtractFileName(Others[I]), N) then
      begin
        Result := Others[I];
        Exit;
      end;
  for I := 0 to FProjects.Count - 1 do
  begin
    P := TSdTestNode(FProjects[I]);
    for J := 0 to P.Count - 1 do
      if SameText(ExtractFileName(P[J].FileName), N) then
      begin
        Result := P[J].FileName;
        Exit;
      end;
  end;
  if FileExists(Name) then Result := Name else Result := '';
end;

function TSdTestModel.HasFile(const FileName: string): Boolean;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    TestFiles(L);
    Result := L.IndexOf(FileName) >= 0;
  finally
    L.Free;
  end;
end;

procedure TSdTestModel.TestFiles(Files: TStrings);
var
  I, J: Integer;
  L: TList;
begin
  L := TList.Create;
  try
    for I := 0 to FProjects.Count - 1 do TSdTestNode(FProjects[I]).Tests(L);
    for J := 0 to L.Count - 1 do
      if (TSdTestNode(L[J]).FileName <> '') and (Files.IndexOf(TSdTestNode(L[J]).FileName) < 0) then
        Files.Add(TSdTestNode(L[J]).FileName);
  finally
    L.Free;
  end;
end;

{ the nodes a mark of the file at Line stands for: a class declared there, or the tests that run the method whose
  implementation begins there }
function TSdTestModel.NodeAtMark(const FileName: string; Nav: TCINavigation; Line: Integer; Nodes: TList): Boolean;
var
  I, J, K: Integer;
  P, U, C, T: TSdTestNode;
  R: TCINavItem;
begin
  { the routine of the file's navigation that begins at Line: its class and name }
  R := nil;
  if Nav <> nil then
    for I := 0 to Nav.Routines.Count - 1 do
      if (TCINavItem(Nav.Routines[I]).Line = Line) and (TCINavItem(Nav.Routines[I]).Owner <> nil) then
        R := TCINavItem(Nav.Routines[I]);
  for I := 0 to FProjects.Count - 1 do
  begin
    P := TSdTestNode(FProjects[I]);
    for J := 0 to P.Count - 1 do
    begin
      U := P[J];
      for K := 0 to U.Count - 1 do
      begin
        C := U[K];
        if (R = nil) and SameText(C.FileName, FileName) and (C.Line = Line) then Nodes.Add(C);
        if R <> nil then
        begin
          T := C.Find(tkTest, R.Name);
          if (T <> nil) and SameText(T.FileName, FileName) and SameText(T.DeclClass, R.Owner.Name) then Nodes.Add(T);
        end;
      end;
    end;
  end;
  Result := Nodes.Count > 0;
end;

procedure TSdTestModel.FileMarks(const FileName: string; Nav: TCINavigation; Lines: TList;
  out States: array of TSdTestState; out Count: Integer);
var
  I, J, K, L, M: Integer;
  P, U, C, T: TSdTestNode;

  procedure Put(Line: Integer; State: TSdTestState);
  var
    X: Integer;
  begin
    X := Lines.IndexOf(Pointer(Line));
    if X < 0 then
    begin
      if Count > High(States) then Exit;
      Lines.Add(Pointer(Line));
      States[Count] := State;
      Inc(Count);
    end
    else if State > States[X] then
      States[X] := State;
  end;

begin
  Count := 0;
  for I := 0 to FProjects.Count - 1 do
  begin
    P := TSdTestNode(FProjects[I]);
    for J := 0 to P.Count - 1 do
    begin
      U := P[J];
      for K := 0 to U.Count - 1 do
      begin
        C := U[K];
        if SameText(C.FileName, FileName) and (C.Line > 0) then Put(C.Line, C.Summary);
        for L := 0 to C.Count - 1 do
        begin
          T := C[L];
          if not SameText(T.FileName, FileName) then Continue;
          M := TestMethodLine(Nav, T.DeclClass, T.Name);
          if M > 0 then Put(M, T.State);
        end;
      end;
    end;
  end;
end;

{ ---------------------------------------------------------------- TSdAddrLines }

constructor TSdAddrLines.Create(SourceDirs: TStrings);
begin
  inherited Create;
  if SourceDirs <> nil then FSrcDirs.Assign(SourceDirs);
  FPaths := TStringList.Create;
  FPaths.CaseSensitive := False;
end;

destructor TSdAddrLines.Destroy;
begin
  FPaths.Free;
  inherited;
end;

function TSdAddrLines.ReadMemRaw(Addr: Cardinal; var Buf; Size: Integer): Boolean;
begin
  Result := False;
end;

function TSdAddrLines.LineOf(const Module: string; Rva: Cardinal; out FileName: string; out Line: Integer): Boolean;
var
  I: Integer;
  Base: Cardinal;
  Info: TTD32Info;
  M: TDbgModule;
  L: TTDLine;
begin
  Result := False;
  FileName := '';
  Line := 0;
  if Module = '' then Exit;
  I := FPaths.IndexOf(Module);
  if I < 0 then
  begin
    { 256 MB apart: no image is larger }
    Base := Cardinal(FPaths.Count + 1) shl 28;
    Info := DebugInfoOf(Module, SameText(ExtractFileExt(Module), '.exe'));
    if Info <> nil then AddModule(Base, Module, Info, True);
    I := FPaths.AddObject(Module, TObject(Base));
  end;
  Base := Cardinal(FPaths.Objects[I]);
  if not FindLineAbs(Base + Rva, M, L) then Exit;
  FileName := ResolveSource(M, L.Src);
  if FileName = '' then FileName := SystemToIde(M.Info.SrcName[L.Src]);
  Line := L.Line;
  Result := True;
end;
{ ---------------------------------------------------------------- TSdTestChannel }

type
  TChannelThread = class(TThread)
  private
    FChannel: TSdTestChannel;
  protected
    procedure Execute; override;
  end;

procedure TChannelThread.Execute;
var
  C: TSdTestChannel;
  Ov: TOverlapped;
  Ev: THandle;
  Handles: array[0..1] of THandle;
  Buf: array[0..4095] of Char;
  N: DWORD;
  Pending, Line: string;
  I: Integer;
  Ok: Boolean;

  { waits for the overlapped operation: False when the channel stops, the host's process ended before it connected
    (Connecting), or the operation failed }
  function Wait(Connecting: Boolean): Boolean;
  var
    R: DWORD;
  begin
    repeat
      R := WaitForMultipleObjects(2, @Handles, False, 250);
      if (R = WAIT_TIMEOUT) and Connecting and (C.FProcess <> 0) and
        (WaitForSingleObject(C.FProcess, 0) = WAIT_OBJECT_0) then R := WAIT_OBJECT_0 + 1;
    until R <> WAIT_TIMEOUT;
    Result := R = WAIT_OBJECT_0;
    if Result then Result := GetOverlappedResult(C.FPipe, Ov, N, False)
    else
    begin
      { the cancelled operation is over before its OVERLAPPED and event go }
      CancelIo(C.FPipe);
      GetOverlappedResult(C.FPipe, Ov, N, True);
    end;
  end;

begin
  C := FChannel;
  Ev := CreateEvent(nil, True, False, nil);
  try
    Handles[0] := Ev;
    Handles[1] := C.FStop;
    FillChar(Ov, SizeOf(Ov), 0);
    Ov.hEvent := Ev;
    Ok := ConnectNamedPipe(C.FPipe, @Ov);
    if not Ok then
      case GetLastError of
        ERROR_PIPE_CONNECTED: Ok := True;
        ERROR_IO_PENDING: Ok := Wait(True);
      end;
    C.FConnected := Ok;
    Pending := '';
    while Ok and not Terminated do
    begin
      FillChar(Ov, SizeOf(Ov), 0);
      Ov.hEvent := Ev;
      ResetEvent(Ev);
      N := 0;
      Ok := ReadFile(C.FPipe, Buf, SizeOf(Buf), N, @Ov);
      if not Ok and (GetLastError = ERROR_IO_PENDING) then Ok := Wait(False);
      if not Ok or (N = 0) then Break;
      SetString(Line, Buf, N);
      Pending := Pending + Line;
      EnterCriticalSection(C.FLock);
      try
        I := Pos(#10, Pending);
        while I > 0 do
        begin
          C.FQueue.Add(Copy(Pending, 1, I - 1));
          Delete(Pending, 1, I);
          I := Pos(#10, Pending);
        end;
      finally
        LeaveCriticalSection(C.FLock);
      end;
      PostMessage(C.FWnd, WM_TESTLINES, 0, 0);
    end;
  finally
    CloseHandle(Ev);
  end;
  { the host closed the pipe or ended }
  PostMessage(C.FWnd, WM_TESTLINES, 1, 0);
end;

constructor TSdTestChannel.Create;
var
  T: TChannelThread;
begin
  inherited Create;
  InitializeCriticalSection(FLock);
  FQueue := TStringList.Create;
  Inc(ChannelSeq);
  FName := Format('\\.\pipe\D6Studio-Test-%d-%d', [GetCurrentProcessId, ChannelSeq]);
  FPipe := CreateNamedPipe(PChar(FName), PIPE_ACCESS_DUPLEX or FILE_FLAG_OVERLAPPED or FILE_FLAG_FIRST_PIPE_INSTANCE,
    PIPE_TYPE_BYTE or PIPE_READMODE_BYTE or PIPE_WAIT, 1, 65536, 65536, 0, nil);
  if FPipe = INVALID_HANDLE_VALUE then RaiseLastOSError;
  FStop := CreateEvent(nil, True, False, nil);
  FWnd := Classes.AllocateHWnd(WndProc);
  T := TChannelThread.Create(True);
  T.FChannel := Self;
  FThread := T;
  T.Resume;
end;

destructor TSdTestChannel.Destroy;
begin
  if FThread <> nil then
  begin
    FThread.Terminate;
    SetEvent(FStop);
    FThread.WaitFor;
    FThread.Free;
  end;
  if FPipe <> INVALID_HANDLE_VALUE then CloseHandle(FPipe);
  if FStop <> 0 then CloseHandle(FStop);
  if FWnd <> 0 then Classes.DeallocateHWnd(FWnd);
  FQueue.Free;
  DeleteCriticalSection(FLock);
  inherited;
end;

procedure TSdTestChannel.Send(const Fields: array of string);
var
  S: string;
  I: Integer;
  Ov: TOverlapped;
  N: DWORD;
begin
  if FClosed then Exit;
  S := '';
  for I := Low(Fields) to High(Fields) do
  begin
    if I > Low(Fields) then S := S + #9;
    S := S + Escape(Fields[I]);
  end;
  S := S + #10;
  FillChar(Ov, SizeOf(Ov), 0);
  Ov.hEvent := CreateEvent(nil, True, False, nil);
  try
    if not WriteFile(FPipe, S[1], Length(S), N, @Ov) and (GetLastError = ERROR_IO_PENDING) then
      GetOverlappedResult(FPipe, Ov, N, True);
  finally
    CloseHandle(Ov.hEvent);
  end;
end;

procedure TSdTestChannel.Deliver;
var
  Lines, Fields: TStringList;
  I, J: Integer;
  S: string;
begin
  Lines := TStringList.Create;
  Fields := TStringList.Create;
  try
    EnterCriticalSection(FLock);
    try
      Lines.Assign(FQueue);
      FQueue.Clear;
    finally
      LeaveCriticalSection(FLock);
    end;
    for I := 0 to Lines.Count - 1 do
    begin
      Fields.Clear;
      S := Lines[I];
      if (S <> '') and (S[Length(S)] = #13) then SetLength(S, Length(S) - 1);
      J := Pos(#9, S);
      while J > 0 do
      begin
        Fields.Add(Unescape(Copy(S, 1, J - 1)));
        Delete(S, 1, J);
        J := Pos(#9, S);
      end;
      Fields.Add(Unescape(S));
      if Assigned(FOnFields) then FOnFields(Self, Fields);
    end;
  finally
    Fields.Free;
    Lines.Free;
  end;
end;

procedure TSdTestChannel.WndProc(var Message: TMessage);
begin
  if Message.Msg = WM_TESTLINES then
  begin
    Deliver;
    if (Message.WParam = 1) and not FClosed then
    begin
      FClosed := True;
      if Assigned(FOnClosed) then FOnClosed(Self);
    end;
  end
  else
    Message.Result := DefWindowProc(FWnd, Message.Msg, Message.WParam, Message.LParam);
end;

{ ---------------------------------------------------------------- TSdTestRun }

constructor TSdTestRun.Create(Model: TSdTestModel; Project: TSdTestNode; Kind: TSdTestRunKind; Selected: TList;
  KnownFiles, SourceDirs: TStrings);
var
  L: TList;
  I: Integer;
begin
  inherited Create;
  FModel := Model;
  FProject := Project;
  FKind := Kind;
  FKnownFiles := KnownFiles;
  FIds := TList.Create;
  FListing := TStringList.Create;
  FSelected := TList.Create;
  if Selected <> nil then FSelected.Assign(Selected);
  FLines := TSdAddrLines.Create(SourceDirs);
  FReported := TList.Create;
  FCodePage := SystemLegacyCodePage;
  { the tests to run are queued; the others keep their last result }
  L := TList.Create;
  try
    if FSelected.Count = 0 then Project.Tests(L) else L.Assign(FSelected);
    for I := 0 to L.Count - 1 do
    begin
      TSdTestNode(L[I]).State := tsQueued;
      TSdTestNode(L[I]).ClearResult;
    end;
  finally
    L.Free;
  end;
  FChannel := TSdTestChannel.Create;
  FChannel.OnFields := ChannelFields;
  FChannel.OnClosed := ChannelClosed;
end;

destructor TSdTestRun.Destroy;
begin
  FChannel.Free;
  FLines.Free;
  FReported.Free;
  FSelected.Free;
  FListing.Free;
  FIds.Free;
  inherited;
end;

{ a text of the host in the code page it reported, as IDE text }
function TSdTestRun.Text(const S: string): string;
begin
  if HasHighBytes(S) then Result := WideToIde(ToWide(S, FCodePage)) else Result := S;
end;

procedure TSdTestRun.Changed(Node: TSdTestNode);
begin
  if Assigned(FOnChanged) then FOnChanged(Node);
end;

{ the host's tree matched with the sources': a test is found by its class (the suite above it) and its name }
procedure TSdTestRun.EndListing;
var
  I, Id, ParentId, J, K: Integer;
  Name, ParentName: string;
  IsParent: array of Boolean;
  T, U, C: TSdTestNode;
  L: TList;
begin
  L := TList.Create;
  try
    FProject.Tests(L);
    for I := 0 to L.Count - 1 do TSdTestNode(L[I]).RunId := 0;
  finally
    L.Free;
  end;
  SetLength(IsParent, FListing.Count + 1);
  for I := 0 to FListing.Count - 1 do
  begin
    ParentId := Integer(FListing.Objects[I]);
    if (ParentId > 0) and (ParentId <= FListing.Count) then IsParent[ParentId] := True;
  end;
  FIds.Count := FListing.Count;
  for I := 0 to FListing.Count - 1 do
  begin
    Id := I + 1;
    if IsParent[Id] then Continue;
    Name := FListing[I];
    ParentId := Integer(FListing.Objects[I]);
    if (ParentId > 0) and (ParentId <= FListing.Count) then ParentName := FListing[ParentId - 1]
    else ParentName := '';
    T := FModel.FindTest(FProject, ParentName, Name);
    if (T <> nil) and (T.RunId <> 0) then T := nil;     // a class registered twice: its second suite apart
    if T = nil then
    begin
      U := FProject.Find(tkUnit, RegisteredUnitName);
      if U = nil then
      begin
        U := TSdTestNode.Create(FProject, tkUnit, RegisteredUnitName);
        U.Opened := True;
      end;
      C := U.Find(tkClass, ParentName);
      if C = nil then C := TSdTestNode.Create(U, tkClass, ParentName);
      T := nil;
      for K := 0 to C.Count - 1 do
        if SameText(C[K].Name, Name) and (C[K].RunId = 0) then T := C[K];
      if T = nil then T := TSdTestNode.Create(C, tkTest, Name);
      if not (T.State in [tsQueued]) and (FSelected.Count = 0) then T.State := tsQueued;
    end;
    T.RunId := Id;
    FIds[I] := T;
  end;
  { what the sources show and the host does not run }
  L := TList.Create;
  try
    FProject.Tests(L);
    for J := 0 to L.Count - 1 do
    begin
      T := TSdTestNode(L[J]);
      if T.RunId = 0 then
        if T.Found then T.State := tsMissing
        else
        begin
          FSelected.Remove(T);
          T.Free;         // a registered test of an earlier build
        end;
    end;
  finally
    L.Free;
  end;
  { registered classes left empty go }
  U := FProject.Find(tkUnit, RegisteredUnitName);
  if U <> nil then
  begin
    for K := U.Count - 1 downto 0 do
      if U[K].Count = 0 then U[K].Free;
    if U.Count = 0 then U.Free;
  end;
end;

procedure TSdTestRun.ChannelFields(Sender: TObject; Fields: TStrings);
var
  Cmd, Src: string;
  Id, I, Line: Integer;
  T: TSdTestNode;
  Ids: array of string;
  N: Integer;
begin
  if (Fields.Count = 0) or FFinished then Exit;
  Cmd := Fields[0];
  if Cmd = 'hello' then
  begin
    if Fields.Count > 2 then FCodePage := StrToIntDef(Fields[2], FCodePage);
  end
  else if (Cmd = 'node') and (Fields.Count >= 4) then
  begin
    Id := StrToIntDef(Fields[1], 0);
    if Id = FListing.Count + 1 then FListing.AddObject(Text(Fields[3]), TObject(StrToIntDef(Fields[2], 0)));
  end
  else if Cmd = 'ready' then
  begin
    EndListing;
    Changed(nil);
    { the selected tests by the host's ids; none of them registered: nothing to run }
    if FSelected.Count = 0 then
      FChannel.Send(['run'])
    else
    begin
      SetLength(Ids, FSelected.Count + 1);
      Ids[0] := 'run';
      N := 1;
      for I := 0 to FSelected.Count - 1 do
      begin
        T := TSdTestNode(FSelected[I]);
        if T.RunId > 0 then
        begin
          Ids[N] := IntToStr(T.RunId);
          Inc(N);
        end;
      end;
      SetLength(Ids, N);
      FQuit := N = 1;
      if FQuit then FChannel.Send(['quit']) else FChannel.Send(Ids);
    end;
  end
  else if (Cmd = 'start') and (Fields.Count >= 2) then
  begin
    Id := StrToIntDef(Fields[1], 0);
    if (Id >= 1) and (Id <= FIds.Count) and (FIds[Id - 1] <> nil) then
    begin
      T := TSdTestNode(FIds[Id - 1]);
      T.State := tsRunning;
      Changed(T);
    end;
  end
  else if (Cmd = 'end') and (Fields.Count >= 8) then
  begin
    Id := StrToIntDef(Fields[1], 0);
    if (Id >= 1) and (Id <= FIds.Count) and (FIds[Id - 1] <> nil) then
    begin
      T := TSdTestNode(FIds[Id - 1]);
      T.Ms := StrToIntDef(Fields[2], 0);
      if FReported.IndexOf(T) < 0 then FReported.Add(T);
      if Fields[3] = 'pass' then T.State := tsPassed
      else if Fields[3] = 'fail' then T.State := tsFailed
      else T.State := tsError;
      T.ErrorClass := Fields[4];
      T.Message := Text(Fields[7]);
      T.FailFile := '';
      T.FailLine := 0;
      if (T.State <> tsPassed) and FLines.LineOf(Text(Fields[5]), StrToIntDef(Fields[6], 0), Src, Line) then
      begin
        if FileExists(Src) then T.FailFile := Src else T.FailFile := FModel.FileByName(Src, FKnownFiles);
        T.FailLine := Line;
      end;
      Changed(T);
    end;
  end
  else if (Cmd = 'done') and (Fields.Count >= 5) then
  begin
    FDone := True;
    FRun := StrToIntDef(Fields[1], 0);
    FFailures := StrToIntDef(Fields[2], 0);
    FErrors := StrToIntDef(Fields[3], 0);
    FMs := StrToIntDef(Fields[4], 0);
  end;
end;

procedure TSdTestRun.ChannelClosed(Sender: TObject);
begin
  Finish;
end;

procedure TSdTestRun.HostEnded(ExitCode: Cardinal);
begin
  if not FChannel.Connected then Finish;
end;

{ the run ends: the tests it left queued or running did not end - the host ended or stopped }
procedure TSdTestRun.Finish;
var
  L: TList;
  I: Integer;
  T: TSdTestNode;
begin
  if FFinished then Exit;
  FFinished := True;
  L := TList.Create;
  try
    FProject.Tests(L);
    for I := 0 to L.Count - 1 do
    begin
      T := TSdTestNode(L[I]);
      if T.State = tsRunning then
      begin
        T.State := tsError;
        T.Message := 'The test host ended while the test ran.';
        Inc(FErrors);
        if FReported.IndexOf(T) < 0 then FReported.Add(T);
      end
      else if T.State = tsQueued then
        T.State := tsNone;
    end;
  finally
    L.Free;
  end;
  Changed(nil);
  if Assigned(FOnFinished) then FOnFinished(Self);
end;

function TSdTestRun.Summary: string;
begin
  if FQuit then
    Result := 'No test ran: the host does not register the tests chosen'
  else if not FDone then
    Result := 'The test host ended before it reported all tests'
  else if FRun = 0 then
    Result := 'No test ran'
  else if FFailures + FErrors = 0 then
    Result := Format('%d tests passed (%.2f s)', [FRun, FMs / 1000])
  else
    Result := Format('%d tests: %d failed, %d errors (%.2f s)', [FRun, FFailures, FErrors, FMs / 1000]);
end;

end.
