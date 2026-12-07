{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit D6StudioTestRunner;

{ Runs DUnit's registered tests for D6 Studio's Test Explorer. The IDE builds a test host of a test
  project - its own units, this unit, and a main block that calls RunRegisteredTests - and names a
  named pipe in the environment variable D6STUDIO_TEST_PIPE. Through it the runner sends the tree of
  the registered tests, takes the tests to run, and reports each one's start and result.

  The protocol: lines of fields separated by tabs, ended by a line feed; a field escapes a backslash,
  tab, carriage return and line feed as \\ \t \r \n. The runner sends
    hello  <protocol>  <code page of its strings>  <the program's file>
    node   <id>  <parent id, 0: none>  <name>  <test count>
    ready
  and reads one line from the IDE: "run" and the ids of the tests to run (none: all), or "quit". It
  then sends, for every test it runs,
    start  <id>
    status <id>  <text>                      (TAbstractTest.Status)
    end    <id>  <ms>  <result>  <exception class>  <module>  <rva>  <message>
  result: pass, fail (a check failed) or error (an exception); module and rva: where the failure was
  raised - for a check, the line of the test that called it -, the module's file and the address
  relative to its base ('' and 0 when unknown); and at the end
    done   <tests run>  <failures>  <errors>  <ms> }

interface

{ runs the tests as the IDE asks, then sets ExitCode: 0 when all passed, 1 when one failed, 2 when
  the IDE could not be reached }
procedure RunRegisteredTests;

implementation

uses
  Windows, SysUtils, Classes, TestFramework;

const
  ProtocolVersion = 1;
  PipeVariable = 'D6STUDIO_TEST_PIPE';

type
  { the protocol's bytes: a Unicode Delphi's strings (RAD Studio's dcc64 builds a Win64 test host) go as UTF-8, Delphi
    7's as they are, in the program's code page - hello says which }
  TWireText = {$IFDEF UNICODE}UTF8String{$ELSE}AnsiString{$ENDIF};
  { an address as a number: 32-bit in Delphi 7, 64-bit in a Win64 test host }
  TAddress = {$IFDEF CPUX64}NativeUInt{$ELSE}Cardinal{$ENDIF};

function WireCodePage: Cardinal;
begin
  {$IFDEF UNICODE}
  Result := CP_UTF8;
  {$ELSE}
  Result := GetACP;
  {$ENDIF}
end;

type
  TTestNode = class
    Test: ITest;
    Ident: Pointer;           // the test's IUnknown: TTestCase declares ITest again, so one test
                              // passes two different ITest references
    Id, Parent: Integer;
    Leaf: Boolean;            // a test, not a suite: only tests are reported
    Selected: Boolean;
  end;

  TIdeListener = class(TInterfacedObject, IStatusListener, ITestListener)
  private
    FPipe: THandle;
    FNodes: TList;            // TTestNode, in the order of their ids (id = index + 1)
    FFailed: Boolean;         // the current test: its first failure is the one reported
    FResult, FClass, FModule, FMessage: string;
    FRva: Cardinal;
    FAll: Boolean;
    procedure Send(const Fields: array of string);
    function ReadLine: string;
    function NodeOf(const Test: ITest): TTestNode;
    procedure AddTree(const Test: ITest; Parent: Integer);
    procedure NoteFailure(Failure: TTestFailure; const Kind: string);
  public
    constructor Create(Pipe: THandle);
    destructor Destroy; override;
    procedure Run;
    { IStatusListener, ITestListener }
    procedure Status(Test: ITest; const Msg: string);
    procedure TestingStarts;
    procedure StartTest(Test: ITest);
    procedure AddSuccess(Test: ITest);
    procedure AddError(Error: TTestFailure);
    procedure AddFailure(Failure: TTestFailure);
    procedure EndTest(Test: ITest);
    procedure TestingEnds(TestResult: TTestResult);
    function ShouldRunTest(Test: ITest): Boolean;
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

{ the module of an address and the address relative to its base }
procedure ModuleOf(Addr: Pointer; out Module: string; out Rva: Cardinal);
var
  Info: TMemoryBasicInformation;
  Name: array[0..MAX_PATH] of Char;
begin
  Module := '';
  Rva := 0;
  if (Addr = nil) or (VirtualQuery(Addr, Info, SizeOf(Info)) = 0) or (Info.AllocationBase = nil) then Exit;
  if GetModuleFileName(HMODULE(Info.AllocationBase), Name, Length(Name)) = 0 then Exit;
  Module := Name;
  Rva := Cardinal(TAddress(Addr) - TAddress(Info.AllocationBase));
end;

{ ---------------------------------------------------------------- TIdeListener }

constructor TIdeListener.Create(Pipe: THandle);
begin
  inherited Create;
  FPipe := Pipe;
  FNodes := TList.Create;
end;

destructor TIdeListener.Destroy;
var
  I: Integer;
begin
  for I := 0 to FNodes.Count - 1 do TObject(FNodes[I]).Free;
  FNodes.Free;
  inherited;
end;

procedure TIdeListener.Send(const Fields: array of string);
var
  S: string;
  W: TWireText;
  I: Integer;
  Written: DWORD;
begin
  S := '';
  for I := Low(Fields) to High(Fields) do
  begin
    if I > Low(Fields) then S := S + #9;
    S := S + Escape(Fields[I]);
  end;
  S := S + #10;
  W := TWireText(S);
  WriteFile(FPipe, W[1], Length(W), Written, nil);
end;

function TIdeListener.ReadLine: string;
var
  C: AnsiChar;
  W: TWireText;
  Read: DWORD;
begin
  W := '';
  while ReadFile(FPipe, C, 1, Read, nil) and (Read = 1) and (C <> #10) do
    if C <> #13 then
    begin
      SetLength(W, Length(W) + 1);
      W[Length(W)] := C;
    end;
  Result := string(W);
end;

function TIdeListener.NodeOf(const Test: ITest): TTestNode;
var
  I: Integer;
  P: Pointer;
begin
  P := Pointer(Test as IUnknown);
  for I := 0 to FNodes.Count - 1 do
  begin
    Result := TTestNode(FNodes[I]);
    if Result.Ident = P then Exit;
  end;
  Result := nil;
end;

procedure TIdeListener.AddTree(const Test: ITest; Parent: Integer);
var
  N: TTestNode;
  Children: IInterfaceList;
  I: Integer;
begin
  N := TTestNode.Create;
  N.Test := Test;
  N.Ident := Pointer(Test as IUnknown);
  N.Parent := Parent;
  FNodes.Add(N);
  N.Id := FNodes.Count;
  Send(['node', IntToStr(N.Id), IntToStr(Parent), Test.Name, IntToStr(Test.CountTestCases)]);
  Children := Test.Tests;
  N.Leaf := (Children = nil) or (Children.Count = 0);
  if Children <> nil then
    for I := 0 to Children.Count - 1 do
      AddTree(Children[I] as ITest, N.Id);
end;

procedure TIdeListener.Run;
var
  Root: ITest;
  Line, Field: string;
  I, Id: Integer;
  Res: TTestResult;
  Started: Cardinal;
begin
  Send(['hello', IntToStr(ProtocolVersion), IntToStr(WireCodePage), ParamStr(0)]);
  Root := RegisteredTests;
  if Root <> nil then AddTree(Root, 0);
  Send(['ready']);
  Line := ReadLine;
  if Copy(Line, 1, 3) <> 'run' then Exit;
  { the ids after "run": these tests and the suites above them; none: every test }
  FAll := True;
  Delete(Line, 1, 3);
  while Line <> '' do
  begin
    I := Pos(#9, Line);
    if I = 0 then I := Length(Line) + 1;
    Field := Copy(Line, 1, I - 1);
    Delete(Line, 1, I);
    Id := StrToIntDef(Field, 0);
    if (Id < 1) or (Id > FNodes.Count) then Continue;
    FAll := False;
    while Id > 0 do
    begin
      TTestNode(FNodes[Id - 1]).Selected := True;
      Id := TTestNode(FNodes[Id - 1]).Parent;
    end;
  end;
  Started := GetTickCount;
  Res := TTestResult.Create;
  try
    Res.AddListener(Self);
    if Root <> nil then Root.Run(Res);
    Send(['done', IntToStr(Res.RunCount), IntToStr(Res.FailureCount), IntToStr(Res.ErrorCount),
      IntToStr(GetTickCount - Started)]);
    if Res.WasSuccessful then ExitCode := 0 else ExitCode := 1;
  finally
    Res.Free;
  end;
end;

procedure TIdeListener.Status(Test: ITest; const Msg: string);
var
  N: TTestNode;
begin
  N := NodeOf(Test);
  if N <> nil then Send(['status', IntToStr(N.Id), Msg]);
end;

procedure TIdeListener.TestingStarts;
begin
end;

procedure TIdeListener.StartTest(Test: ITest);
var
  N: TTestNode;
begin
  FFailed := False;
  FResult := 'pass';
  FClass := '';
  FModule := '';
  FRva := 0;
  FMessage := '';
  N := NodeOf(Test);
  if (N <> nil) and N.Leaf then Send(['start', IntToStr(N.Id)]);
end;

procedure TIdeListener.NoteFailure(Failure: TTestFailure; const Kind: string);
begin
  if FFailed then Exit;
  FFailed := True;
  FResult := Kind;
  FClass := Failure.ThrownExceptionName;
  FMessage := Failure.ThrownExceptionMessage;
  ModuleOf(Failure.ThrownExceptionAddress, FModule, FRva);
end;

procedure TIdeListener.AddSuccess(Test: ITest);
begin
end;

procedure TIdeListener.AddError(Error: TTestFailure);
begin
  NoteFailure(Error, 'error');
end;

procedure TIdeListener.AddFailure(Failure: TTestFailure);
begin
  NoteFailure(Failure, 'fail');
end;

procedure TIdeListener.EndTest(Test: ITest);
var
  N: TTestNode;
begin
  N := NodeOf(Test);
  if (N <> nil) and N.Leaf then
    Send(['end', IntToStr(N.Id), IntToStr(Test.ElapsedTestTime), FResult, FClass, FModule, IntToStr(FRva),
      FMessage]);
end;

procedure TIdeListener.TestingEnds(TestResult: TTestResult);
begin
end;

function TIdeListener.ShouldRunTest(Test: ITest): Boolean;
var
  N: TTestNode;
begin
  if FAll then
    Result := True
  else
  begin
    N := NodeOf(Test);
    Result := (N = nil) or N.Selected;
  end;
end;

{ ---------------------------------------------------------------- RunRegisteredTests }

procedure RunRegisteredTests;
var
  Name: array[0..MAX_PATH] of Char;
  Pipe: THandle;
  Listener: TIdeListener;
  Keep: ITestListener;
begin
  ExitCode := 2;
  if GetEnvironmentVariable(PipeVariable, Name, Length(Name)) = 0 then
  begin
    if IsConsole then
      Writeln('This test host runs from D6 Studio''s Test Explorer (Run | Run Tests).');
    Exit;
  end;
  if not WaitNamedPipe(Name, 10000) then Exit;
  Pipe := CreateFile(Name, GENERIC_READ or GENERIC_WRITE, 0, nil, OPEN_EXISTING, 0, 0);
  if Pipe = INVALID_HANDLE_VALUE then Exit;
  try
    Listener := TIdeListener.Create(Pipe);
    Keep := Listener;           // the reference counting frees it
    Listener.Run;
  finally
    Keep := nil;
    CloseHandle(Pipe);
  end;
end;

end.
