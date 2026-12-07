{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdCiTests;

{ d6build.exe's tests: a test project's DUnit tests found in its sources as the Test Explorer finds them (SdTests over
  code insight's browse model), its test host - built by the caller (SdBuildRun, TSdBuildJob.HostDir) - run through
  the Test Explorer's pipe and protocol (TSdTestRun), without the debugger or under the coverage (SdCoverage). A
  console program has no message loop: the wait pumps the messages the pipe's reader posts and the coverage thread's
  end (Synchronize). }

interface

uses
  Classes, SdProject, SdCiReport;

{ runs the test host HostExe of P - with the coverage of P's other units when Cover -, at most TimeoutSec seconds:
  the run's tests and coverage in Run (it ran when Run.Problem is '') }
procedure RunTestHost(P: TSdProject; const HostExe: string; Cover: Boolean; TimeoutSec: Integer; Run: TCiTestRun);

implementation

uses
  Windows, Messages, SysUtils, SdCodeInsight, SdFileNames, SdEnvOptions, SdTests, SdCoverage, SdBuildRun, SdDbgRemote;

{ the tests of P's sources into Run's model, as the Test Explorer finds them }
procedure Discover(P: TSdProject; Run: TCiTestRun);
var
  CI: TCodeInsight;
  Files, Units: TStringList;
  Model: TCIBrowseModel;
  I: Integer;
begin
  CI := TCodeInsight.Create;
  Files := TStringList.Create;
  Units := TStringList.Create;
  try
    CI.ReadFileFunc := ReadFileU;
    CI.FileAgeFunc := FileAgeU;
    ConfigureCodeInsight(CI, P);
    for I := 0 to P.UnitCount - 1 do Units.Add(P.Units[I].FileName);
    Files.Add(P.FileName);
    Files.AddStrings(Units);
    Model := CI.Browse(Files, False);
    try
      Run.Model.Discover(P.FileName, Units, Model);
    finally
      Model.Free;
    end;
  finally
    Units.Free;
    Files.Free;
    CI.Free;
  end;
end;

type
  { the end of a coverage run, in the main thread (TThread.OnTerminate through Synchronize) }
  TCoverWait = class
  public
    Ended: Boolean;
    procedure CoverEnded(Sender: TObject);
  end;

procedure TCoverWait.CoverEnded(Sender: TObject);
begin
  Ended := True;
end;

{ the messages and the synchronized calls waiting, then a wait of at most Ms for more }
procedure Pump(Ms: Cardinal);
var
  Msg: TMsg;
begin
  while PeekMessage(Msg, 0, 0, 0, PM_REMOVE) do
  begin
    TranslateMessage(Msg);
    DispatchMessage(Msg);
  end;
  CheckSynchronize;
  MsgWaitForMultipleObjects(0, Pointer(nil)^, False, Ms, QS_ALLINPUT);
end;

procedure RunTestHost(P: TSdProject; const HostExe: string; Cover: Boolean; TimeoutSec: Integer; Run: TCiTestRun);
var
  Test: TSdTestRun;
  Coverage: TSdCoverage;
  Wait: TCoverWait;
  Dirs, Known, Tests, Files: TStringList;
  Env, WorkDir, Params: string;
  Process: THandle;
  Err, Code: Cardinal;
  Started, Deadline: Cardinal;
  Kind: TSdTestRunKind;
  I, Total, Failed, Errors, Skipped: Integer;
  Target: TDbgRemoteTarget;
  Job, Agent: THandle;
  Port: Word;
  Error: string;
begin
  Started := GetTickCount;
  Target := nil;
  Job := 0;
  Agent := 0;
  Discover(P, Run);
  Run.Project := Run.Model.FindProject(P.FileName);
  if Run.Project = nil then Run.Project := Run.Model.AddProject(P.FileName);
  Dirs := TStringList.Create;
  Known := TStringList.Create;
  Files := TStringList.Create;
  Wait := TCoverWait.Create;
  Test := nil;
  Coverage := nil;
  Process := 0;
  try
    DebugSourceDirsOf(P, Dirs);
    for I := 0 to P.UnitCount - 1 do Known.Add(P.Units[I].FileName);
    if Cover then Kind := trCoverage else Kind := trRun;
    Test := TSdTestRun.Create(Run.Model, Run.Project, Kind, nil, Known, Dirs);
    Env := ProjectEnvironmentWith(P, TestPipeVariable, Test.Channel.PipeName);
    WorkDir := P.OptStr('Parameters', 'DebugCWD', '');
    if WorkDir = '' then WorkDir := FolderArg(P.OutputDir);
    Params := P.OptStr('Parameters', 'RunParams', '');
    if Cover then
    begin
      { the project's units, the tests' own left out (TSdTestExplorer.TestedUnits) }
      Tests := TStringList.Create;
      try
        Run.Model.TestFiles(Tests);
        for I := 0 to Known.Count - 1 do
          if SameText(ExtractFileExt(Known[I]), '.pas') and (Tests.IndexOf(Known[I]) < 0) then Files.Add(Known[I]);
      finally
        Tests.Free;
      end;
      { a Win64 host is covered through the 64-bit debugger agent, started for this run }
      if P.Platform = spWin64 then
      begin
        if StartLocalAgent64(Job, Agent, Port, Error) then Target := ConnectLocalAgent(Port, Agent, Error);
        if Target = nil then
        begin
          Run.Problem := 'Cannot cover the 64-bit test program: ' + Error;
          Exit;
        end;
      end;
      Coverage := TSdCoverage.Create(HostExe, Params, WorkDir, Env, Files, Dirs, Target);
      Coverage.OnEnded := Wait.CoverEnded;
      if not Coverage.Start(Err) then
      begin
        Run.Problem := Format('Cannot run %s: %s', [HostExe, SysErrorMessage(Err)]);
        Exit;
      end;
    end
    else
    begin
      if not StartProgramWith(HostExe, Params, WorkDir, Env, True, Process) then
      begin
        Run.Problem := Format('Cannot run %s: %s', [HostExe, SysErrorMessage(GetLastError)]);
        Exit;
      end;
      Test.Channel.Process := Process;
    end;
    { until the host has reported its last test and ended - at most TimeoutSec }
    if TimeoutSec > 0 then Deadline := TimeoutSec * 1000 else Deadline := INFINITE;
    repeat
      Pump(50);
      if Cover and Wait.Ended and not Test.Finished then Test.HostEnded(Coverage.ExitCode);
      if (Deadline <> INFINITE) and (GetTickCount - Started > Deadline) then
      begin
        Run.Problem := Format('The tests did not end within %d seconds: the test host was stopped', [TimeoutSec]);
        if Coverage <> nil then Coverage.Stop else TerminateProcess(Process, 1);
        { the host's end closes the pipe: the run ends with its tests that did not end in error }
        while not Test.Finished and (GetTickCount - Started < Deadline + 10000) do
        begin
          Pump(50);
          if Cover and Wait.Ended then Test.HostEnded(Coverage.ExitCode);
        end;
        Break;
      end;
    until Test.Finished and (not Cover or Wait.Ended);
    if Process <> 0 then
    begin
      WaitForSingleObject(Process, 5000);
      if GetExitCodeProcess(Process, Code) and (Code = STILL_ACTIVE) then TerminateProcess(Process, 1);
    end;
    if (Coverage <> nil) and Wait.Ended then Coverage.TakeResult(Run.Coverage);
    { a host that ran no test - it ended at once, or registers none - is a problem, not a green run }
    Run.Counts(Total, Failed, Errors, Skipped);
    if (Run.Problem = '') and (Total - Skipped = 0) then Run.Problem := Test.Summary;
  finally
    Run.Seconds := (GetTickCount - Started) / 1000;
    if Process <> 0 then CloseHandle(Process);
    { the coverage frees the agent's connection it was given }
    if Coverage <> nil then Coverage.Free else Target.Free;
    if Agent <> 0 then
    begin
      TerminateProcess(Agent, 0);
      CloseHandle(Agent);
    end;
    if Job <> 0 then CloseHandle(Job);
    Test.Free;
    Wait.Free;
    Files.Free;
    Known.Free;
    Dirs.Free;
  end;
end;

end.
