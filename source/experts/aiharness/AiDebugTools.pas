{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiDebugTools;

{ The harness's tools that run the program and debug it, through the Open Tools API:
    run_program       the project made (the IDE's build, AiCompile.BuildInIde) and its program run - under
                      the IDE's debugger as Run | Run starts it, or on its own (its console output captured
                      when it is waited for);
    debug_control     the debugger's commands: Run, Step Over, Trace Into, Run to Cursor, Program Pause,
                      Program Reset;
    debug_state       where the program stopped: the line, the source around it, the call stack, the
                      threads, the IDE's exception notification;
    debug_breakpoint  source breakpoints added, removed, listed;
    debug_evaluate    an expression evaluated in the stopped program.
  The debugger answers an expert's command at once and runs on its own: run_program and debug_control
  wait in the worker thread - polling the debugger's state in the main thread - until the program
  stops, ends, or the time given runs out, then report the state. A stop is told from the state
  before the command by the place it stopped at, or by a run seen in between. Running code is
  approved first; reading the state, breakpoints and an evaluation without side effects are not. }

interface

{$I ..\kit\KitCompiler.inc}

uses
  AiCore;

procedure AddDebugTools(List: TAiToolList);
{ the IDE's debugger holds a program stopped (an exception, a breakpoint, a pause); main thread }
function ProgramStopped: Boolean;

var
  { the process run_program started on its own and left running (0: none) - program_screenshot's when no program is
    debugged }
  LastProgramPid: Cardinal;

implementation

uses
  Windows, Messages, SysUtils, Classes, ActnList, Forms, ToolsAPI, AiJson, AiText, AiIde, AiCompile, AiProcess,
  AiCommandTools, AiImages;

const
  NoticeCaption = 'Debugger Exception Notification';
  MaxFrames = 25;

type
  TDbgPhase = (dpNone, dpRunning, dpStopped);
  TDbgOutcome = (doStopped, doEnded, doRunning, doNotStarted, doCancelled);

  { a tool that starts the program or one of the debugger's commands, waits for it, reports the state }
  TDebugRunTool = class(TAiTool)
  protected
    FInput: TJson;
    FProblem: string;        // UTF-8
    FText: string;           // UTF-8: what the command did, before the state
    FWaits: Boolean;         // the command runs the program: wait for it
    FSettle: Cardinal;       // ms after which a stop at the old place counts as the command's own
    FMoves: Boolean;         // the command stops elsewhere (a step): a stop at the old place is not its own before FSettle
    FPhase: TDbgPhase;
    FSig: string;
    FStartPhase: TDbgPhase;
    FStartSig: string;
    FState: string;
    FAgain: Boolean;         // a step's command given a second time: the IDE had not taken the first
    procedure Poll;
    procedure Report;
    { main thread: the command; FProblem when it cannot be given }
    procedure Act; virtual; abstract;
    function Wait(Context: TAiToolContext; Seconds: Integer): TDbgOutcome;
  public
    function IsChange: Boolean; override;
    { the debugger's commands; a run of the program: akRun }
    function ApprovalKind(Input: TJson): TAiApprovalKind; override;
    function RunsInMainThread: Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TRunProgramTool = class(TDebugRunTool)
  private
    FExe: string;            // IDE strings
    FParams: string;
    FDir: string;
    FOther: Boolean;         // its project is not the active one (IsOtherProject)
    procedure Prepare;
    procedure StartDebug;
  protected
    procedure Act; override;
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function Summarize(Input: TJson): string; override;
    function ApprovalKind(Input: TJson): TAiApprovalKind; override;
    function ChecksCode: Boolean; override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TDebugControlTool = class(TDebugRunTool)
  protected
    procedure Act; override;
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function AsksFirst(Input: TJson): Boolean; override;
    function ReadsOnly(Input: TJson): Boolean; override;
    function Summarize(Input: TJson): string; override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
  end;

  TDebugStateTool = class(TAiTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TBreakpointTool = class(TAiPathTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function ReadsOnly(Input: TJson): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TEvaluateTool = class(TAiTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function AsksFirst(Input: TJson): Boolean; override;
    function ApprovalKind(Input: TJson): TAiApprovalKind; override;
    function Summarize(Input: TJson): string; override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  { a picture of the running program's window, for a model that sees pictures }
  TProgramScreenshotTool = class(TAiTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

procedure AddDebugTools(List: TAiToolList);
begin
  List.Add(TRunProgramTool.Create);
  List.Add(TDebugControlTool.Create);
  List.Add(TDebugStateTool.Create);
  List.Add(TBreakpointTool.Create);
  List.Add(TEvaluateTool.Create);
  List.Add(TProgramScreenshotTool.Create);
end;

{ ---------------------------------------------------------------- program_screenshot }

type
  { the windows EnumWindows finds of one process: the visible ones with an area, the largest or the one whose title
    holds a text }
  TWindowSearch = record
    Pid: Cardinal;
    Title: string;            // lower case; '' any
    Found: HWND;
    Area: Integer;
  end;
  PWindowSearch = ^TWindowSearch;

function FindProgramWindow(Wnd: HWND; Param: LPARAM): BOOL; stdcall;
var
  S: PWindowSearch;
  Pid: DWORD;
  R: TRect;
  Buf: array[0..255] of Char;
  A: Integer;
begin
  Result := True;
  S := PWindowSearch(Param);
  GetWindowThreadProcessId(Wnd, @Pid);
  if (Pid <> S^.Pid) or not IsWindowVisible(Wnd) or not GetWindowRect(Wnd, R) then Exit;
  A := (R.Right - R.Left) * (R.Bottom - R.Top);
  if A <= 0 then Exit;
  if S^.Title <> '' then
  begin
    Buf[GetWindowText(Wnd, Buf, Length(Buf) - 1)] := #0;
    if Pos(S^.Title, LowerCase(Buf)) = 0 then Exit;
  end;
  if A > S^.Area then
  begin
    S^.Area := A;
    S^.Found := Wnd;
  end;
end;

{ user32's SendMessageTimeoutW, its result by a pointer: Delphi 6's and RAD Studio's Windows units declare it apart }
function SendMessageTimeout_(Wnd: HWND; Msg: UINT; WP: WPARAM; LP: LPARAM; Flags, Timeout: UINT;
  Answer: Pointer): LRESULT; stdcall; external user32 name 'SendMessageTimeoutW';

{ the process still runs }
function ProcessRuns(Pid: Cardinal): Boolean;
var
  H: THandle;
  Code: DWORD;
begin
  Result := False;
  if Pid = 0 then Exit;
  H := OpenProcess(PROCESS_QUERY_INFORMATION, False, Pid);
  if H = 0 then Exit;
  Result := GetExitCodeProcess(H, Code) and (Code = STILL_ACTIVE);
  CloseHandle(H);
end;

function TProgramScreenshotTool.Name: string;
begin
  Result := 'program_screenshot';
end;

function TProgramScreenshotTool.Description: string;
begin
  Result := 'Takes a picture of the running program''s window - the program the IDE debugs, else the one ' +
    'run_program started on its own - for a model that sees pictures: to check a change of the user interface at ' +
    'run time. Its largest visible window, or the one whose title holds window_title. A program stopped in the ' +
    'debugger cannot paint: continue it first (debug_control). Read only.';
end;

procedure TProgramScreenshotTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'window_title', 'string', 'A text the window''s title holds (default: its largest window).', False);
end;

procedure TProgramScreenshotTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  P: IOTAProcess;
  S: TWindowSearch;
  Image: TAiImage;
  Problem: string;
  Answer: KitNativeUInt;
  Buf: array[0..255] of Char;
begin
  FillChar(S, SizeOf(S), 0);
  P := DebugProcess;
  if P <> nil then S.Pid := P.ProcessId
  else if ProcessRuns(LastProgramPid) then S.Pid := LastProgramPid;
  if S.Pid = 0 then
  begin
    Res.Fail('No program runs: start it with run_program (on its own, or under the debugger).');
    Exit;
  end;
  S.Title := LowerCase(Utf8ToIde(Input.Str('window_title')));
  EnumWindows(@FindProgramWindow, LPARAM(@S));
  if S.Found = 0 then
  begin
    if S.Title <> '' then Res.Fail('The program shows no window whose title holds that text.')
    else Res.Fail('The program shows no window (yet).');
    Exit;
  end;
  { a window whose thread does not answer (stopped in the debugger, busy) cannot paint itself for the picture }
  if SendMessageTimeout_(S.Found, WM_NULL, 0, 0, SMTO_ABORTIFHUNG or SMTO_BLOCK, 1000, @Answer) = 0 then
  begin
    Res.Fail('The program''s window does not answer: it is stopped in the debugger (continue it with debug_control) ' +
      'or busy.');
    Exit;
  end;
  if not WindowImage(S.Found, Image, Problem) then
  begin
    Res.Fail('The picture could not be made: ' + IdeToUtf8(Problem));
    Exit;
  end;
  Buf[GetWindowText(S.Found, Buf, Length(Buf) - 1)] := #0;
  Res.Ok(IdeToUtf8(Format('The picture of the window "%s" (%d x %d) follows.', [Buf, Image.Width, Image.Height])),
    Format('picture %d x %d', [Image.Width, Image.Height]));
  PutImage(Res, Image, IdeToUtf8(Buf));
end;

{ ---------------------------------------------------------------- the debugger's state }

function DebuggerServices: IOTADebuggerServices;
begin
  Result := BorlandIDEServices as IOTADebuggerServices;
end;

{ the thread the debugger shows: stopped or not }
function DebugThread(P: IOTAProcess): IOTAThread;
begin
  Result := nil;
  if P = nil then Exit;
  Result := P.CurrentThread;
  if (Result = nil) and (P.ThreadCount > 0) then Result := P.Threads[0];
end;

function IsStopped(T: IOTAThread): Boolean;
begin
  Result := (T <> nil) and (T.State = tsStopped);
end;

function ProgramStopped: Boolean;
begin
  Result := IsStopped(DebugThread(DebugProcess));
end;

{ where the stopped thread T stands: its file and line (none: no source there). RAD Studio's 64-bit IDE gives
  CurrentFile and CurrentLine of the stop before (none after the first): the call stack's innermost frame there }
procedure StopPlace(T: IOTAThread; out F: string; out Line: Integer);
{$IFDEF UNICODE}
var
  FrameFile: string;
  FrameLine: Integer;
{$ENDIF}
begin
  F := T.CurrentFile;
  Line := T.CurrentLine;
  {$IFDEF UNICODE}
  if T.GetCallCount > 0 then
  begin
    T.GetCallPos(1, FrameFile, FrameLine);
    if FrameFile <> '' then
    begin
      F := FrameFile;
      Line := FrameLine;
    end;
  end;
  {$ENDIF}
end;
{ the debugger's phase, and where the thread stopped (thread, file, line, address) }
function DebugPhase(out Sig: string): TDbgPhase;
var
  P: IOTAProcess;
  T: IOTAThread;
  Eip: Cardinal;
  F: string;
  Line: Integer;
  {$IFDEF UNICODE}
  Ctx: TOTAThreadContextEx;
  I: Integer;
  {$ENDIF}
begin
  Sig := '';
  P := DebugProcess;
  if P = nil then
  begin
    Result := dpNone;
    Exit;
  end;
  T := DebugThread(P);
  if not IsStopped(T) then
  begin
    Result := dpRunning;
    Exit;
  end;
  Result := dpStopped;
  try
    {$IFDEF UNICODE}
    { RAD Studio's context is the program's platform's (x86, x64): its bytes hashed (FNV-1a) - every stop changes
      them, the same stop reads the same }
    Ctx := T.OTAThreadContextEx;
    Eip := 2166136261;
    for I := 0 to SizeOf(Ctx) - 1 do Eip := (Eip xor PByte(PAnsiChar(@Ctx) + I)^) * 16777619;
    {$ELSE}
    Eip := T.Context.Eip;
    {$ENDIF}
  except
    Eip := 0;
  end;
  { the place as the state's report gives it (StopPlace), not CurrentFile / CurrentLine, which RAD Studio's 64-bit
    IDE leaves at the stop before }
  StopPlace(T, F, Line);
  Sig := Format('%d|%s|%d|%x', [T.GetOSThreadID, F, Line, Eip]);
end;


{ a file the debugger names, with its folder: as it is when it has one, else the active project's }
function SourcePath(const F: string): string;
begin
  if (F = '') or (ExtractFilePath(F) <> '') then Result := F
  else Result := ProjectFolder(ActiveProject) + F;
end;

{ the source line Line of F, trimmed (UTF-8); '' when it cannot be read }
function SourceLine(const F: string; Line: Integer): string;
var
  FromEditor, Modified: Boolean;
  Text: string;
  S: Integer;
  L: TStringList;
begin
  Result := '';
  if (F = '') or (Line < 1) or ((FindSourceEditor(F) = nil) and not FileExists(F)) then Exit;
  L := TStringList.Create;
  try
    Text := ReadFileUtf8(F, FromEditor, Modified);
    S := LineStart(Text, Line);
    if S = 0 then Exit;
    L.Text := Copy(Text, S, 2000);
    if L.Count > 0 then Result := Trim(L[0]);
  finally
    L.Free;
  end;
end;

function FindNoticeProc(Wnd: HWND; Found: LPARAM): BOOL; stdcall;
var
  Buf: array[0..255] of Char;
begin
  Result := True;
  if IsWindowVisible(Wnd) and (GetWindowText(Wnd, Buf, Length(Buf)) > 0) and (StrPas(Buf) = NoticeCaption) then
  begin
    PHandle(Found)^ := Wnd;
    Result := False;
  end;
end;

function NoticeTextProc(Wnd: HWND; Lines: LPARAM): BOOL; stdcall;
var
  Buf: array[0..1023] of Char;
  Cls: array[0..63] of Char;
begin
  Result := True;
  GetClassName(Wnd, Cls, Length(Cls));
  if SameText(StrPas(Cls), 'Static') and (GetWindowText(Wnd, Buf, Length(Buf)) > 0) then
    TStrings(Lines).Add(StrPas(Buf));
end;

{ the IDE's exception notification of this stop, when it shows one: its text where its window has
  it, else its title (UTF-8) }
function ExceptionNotice: string;
var
  Wnd: DWORD;
  L: TStringList;
begin
  Result := '';
  Wnd := 0;
  EnumThreadWindows(GetCurrentThreadId, @FindNoticeProc, LPARAM(@Wnd));
  if Wnd = 0 then Exit;
  L := TStringList.Create;
  try
    EnumChildWindows(Wnd, @NoticeTextProc, LPARAM(L));
    if L.Count > 0 then Result := IdeToUtf8(Trim(StringReplace(L.Text, #13#10, ' ', [rfReplaceAll])))
    else Result := NoticeCaption;
  finally
    L.Free;
  end;
end;

{ main thread: the debugger's state for the model (UTF-8) - with Source, the source around the stop }
function DebugStateText(Source: Boolean): string;
var
  P: IOTAProcess;
  T: IOTAThread;
  B: TStringList;
  F, Notice, FrameFile, Text: string;
  I, N, Line, FrameLine: Integer;
  FromEditor, Modified: Boolean;
begin
  P := DebugProcess;
  if P = nil then
  begin
    Result := 'The debugger runs no program.';
    Exit;
  end;
  T := DebugThread(P);
  B := TStringList.Create;
  try
    if not IsStopped(T) then
      B.Add(Format('The program (process %d) is running.', [P.ProcessId]))
    else
    begin
      StopPlace(T, F, Line);
      F := SourcePath(F);
      if (F <> '') and (Line > 0) then
        B.Add(Format('The program (process %d) is stopped in thread %d at %s(%d): %s', [P.ProcessId,
          T.GetOSThreadID, IdeToUtf8(F), Line, SourceLine(F, Line)]))
      else
        B.Add(Format('The program (process %d) is stopped in thread %d where there is no source (the CPU view ' +
          'shows the code).', [P.ProcessId, T.GetOSThreadID]));
      Notice := ExceptionNotice;
      if Notice <> '' then B.Add('The IDE notifies of an exception: ' + Notice);
      if Source and (F <> '') and (Line > 0) and ((FindSourceEditor(F) <> nil) or FileExists(F)) then
      begin
        Text := ReadFileUtf8(F, FromEditor, Modified);
        B.Add(Format('Line %d runs next:', [Line]));
        B.Add(TrimRightText(Snippet(Text, Line, Line)));
      end;
      N := T.GetCallCount;
      if N > 0 then
      begin
        B.Add('Call stack (innermost first):');
        for I := 1 to N do
        begin
          if I > MaxFrames then
          begin
            B.Add(Format('  ... %d more', [N - MaxFrames]));
            Break;
          end;
          T.GetCallPos(I, FrameFile, FrameLine);
          if FrameFile <> '' then
            B.Add(Format('  %s  %s(%d)', [IdeToUtf8(T.GetCallHeader(I)), IdeToUtf8(ExtractFileName(FrameFile)), FrameLine]))
          else
            B.Add('  ' + IdeToUtf8(T.GetCallHeader(I)));
        end;
      end;
    end;
    if P.ThreadCount > 1 then
    begin
      B.Add(Format('%d threads:', [P.ThreadCount]));
      for I := 0 to P.ThreadCount - 1 do
      begin
        T := P.Threads[I];
        StopPlace(T, FrameFile, FrameLine);
        if FrameFile <> '' then
          B.Add(Format('  %d at %s(%d)', [T.GetOSThreadID, IdeToUtf8(ExtractFileName(FrameFile)), FrameLine]))
        else
          B.Add(Format('  %d', [T.GetOSThreadID]));
      end;
    end;
    Result := TrimRightText(B.Text);
  finally
    B.Free;
  end;
end;

{ ---------------------------------------------------------------- TDebugRunTool }

function TDebugRunTool.IsChange: Boolean;
begin
  Result := True;
end;

function TDebugRunTool.RunsInMainThread: Boolean;
begin
  Result := False;
end;

procedure TDebugRunTool.Poll;
begin
  FPhase := DebugPhase(FSig);
end;

procedure TDebugRunTool.Report;
begin
  FState := DebugStateText(True);
end;

{ the place a DebugPhase signature names: its file and line, without the thread and the registers }
function SigPlace(const Sig: string): string;
var
  P: Integer;
begin
  Result := Sig;
  P := Pos('|', Result);
  Delete(Result, 1, P);
  P := Length(Result);
  while (P > 0) and (Result[P] <> '|') do Dec(P);
  if P > 0 then SetLength(Result, P - 1);
end;

{ Sig stops at another line of source than StartSig: a step's own stop (the file's name in any case) }
function MovedOn(const StartSig, Sig: string): Boolean;
begin
  Result := (Pos('|', SigPlace(Sig)) > 1) and not SameText(SigPlace(Sig), SigPlace(StartSig));
end;

{ a signature's place as the model reads places: Unit1.pas(12); '' without source }
function PlaceText(const Sig: string): string;
var
  P: Integer;
begin
  Result := SigPlace(Sig);
  P := Pos('|', Result);
  if P <= 1 then Result := ''
  else Result := ExtractFileName(Copy(Result, 1, P - 1)) + '(' + Copy(Result, P + 1, MaxInt) + ')';
end;

function TDebugRunTool.Wait(Context: TAiToolContext; Seconds: Integer): TDbgOutcome;
const
  { a step still stopped at its old place, never seen running, after this long: given again, once }
  AgainAfter = 5000;
var
  Start, Elapsed, Settle: Cardinal;
  SeenProcess, SeenRun: Boolean;
  Before: string;
begin
  Start := GetTickCount;
  { the place of the poll before: a step's new place counts once two polls agree on it }
  Before := '';
  { the old place counts before the time is up }
  if FSettle + 200 > Cardinal(Seconds) * 1000 then FSettle := Cardinal(Seconds) * 1000 - 200;
  SeenProcess := FStartPhase <> dpNone;
  SeenRun := False;
  repeat
    Sleep(100);
    if Context.Cancelled then
    begin
      Result := doCancelled;
      Exit;
    end;
    Context.RunInMainThread(Poll);
    Elapsed := GetTickCount - Start;
    case FPhase of
      dpNone:
        if SeenProcess then
        begin
          Result := doEnded;
          Exit;
        end;
      dpRunning:
        begin
          SeenProcess := True;
          SeenRun := True;
        end;
      dpStopped:
        begin
          SeenProcess := True;
          { a stop of its own: seen running since, or another stop, or still stopped after a while. A step's only at
            another line of source two polls agree on: RAD Studio's 64-bit IDE gives the stop before for a while after a
            step - its line in every thread, another thread current at times, one without source too }
          if (not FMoves and (SeenRun or (FSig <> FStartSig))) or
            (FMoves and MovedOn(FStartSig, FSig) and SameText(SigPlace(FSig), Before)) or
            (Elapsed >= FSettle) then
          begin
            Result := doStopped;
            Exit;
          end;
        end;
    end;
    if FPhase = dpStopped then Before := SigPlace(FSig) else Before := '';
    { RAD Studio's 64-bit IDE now and then does not take a step's command (after an evaluation): no run, no new place }
    if FMoves and not FAgain and not SeenRun and (Elapsed >= AgainAfter) and (FPhase = dpStopped) and
      not MovedOn(FStartSig, FSig) then
    begin
      FAgain := True;
      Settle := FSettle;
      Context.RunInMainThread(Act);
      FSettle := Settle;
    end;
  until Elapsed >= Cardinal(Seconds) * 1000;
  if SeenProcess then Result := doRunning else Result := doNotStarted;
end;

function TimeoutOf(Input: TJson): Integer;
begin
  Result := TimeoutArg(Input, 10);
end;

procedure TDebugRunTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
const
  Says: array[TDbgOutcome] of string = ('stopped', 'the program ended', 'running', 'not started', 'stopped waiting');
var
  Outcome: TDbgOutcome;
  Seconds: Integer;
  Text: string;
begin
  FInput := Input;
  FProblem := '';
  FText := '';
  FWaits := True;
  FSettle := 1500;
  FMoves := False;
  FAgain := False;
  Seconds := 0;
  Context.RunInMainThread(Poll);
  FStartPhase := FPhase;
  FStartSig := FSig;
  Context.RunInMainThread(Act);
  if FProblem <> '' then
  begin
    Res.Fail(FProblem);
    Exit;
  end;
  Outcome := doStopped;
  if FWaits then
  begin
    Seconds := TimeoutOf(Input);
    Context.Status('Waiting for the program ...');
    Outcome := Wait(Context, Seconds);
  end;
  if Outcome = doCancelled then
  begin
    { the IDE is not asked for its state now: a stopped session runs nothing in the main thread }
    Res.Ok(FText + 'The user stopped the assistant while it waited; the program may still run under the debugger.',
      Says[Outcome]);
    Exit;
  end;
  Context.RunInMainThread(Report);
  Text := FText;
  case Outcome of
    doEnded: Text := Text + 'The program ended.';
    doRunning: Text := Text + Format('It did not stop within %d seconds. ', [Seconds]);
    doNotStarted: Text := Text + Format('No program was seen under the debugger within %d seconds: it may have ' +
      'ended at once, or the IDE shows why it did not start (a message box, the Messages view).', [Seconds]);
  end;
  if Outcome <> doEnded then Text := Text + #10 + FState;
  if FMoves and (PlaceText(FStartSig) <> '') then Text := Text + #10'The step began at ' + PlaceText(FStartSig) + '.';
  if FAgain then Text := Text + ' The IDE did not take the step''s command at first; it was given again.';
  if (Outcome = doStopped) and FMoves and not MovedOn(FStartSig, FSig) then
    Text := Text + #10'It is still where it was before the step: the step may not have ended yet (debug_state shows ' +
      'where it is now), or the line runs again (a loop on one line).';
  if Outcome = doRunning then
    Text := Text + #10'It stops at a breakpoint or an exception; debug_state shows where, debug_control pauses or ends it.';
  Res.Ok(Text, Says[Outcome]);
end;

{ ---------------------------------------------------------------- run_program }

function TRunProgramTool.Name: string;
begin
  Result := 'run_program';
end;

function TRunProgramTool.Description: string;
begin
  Result := 'Builds a project open in the IDE (the active one by default) as build_project does, then runs its ' +
    'program. With debug true it runs under the IDE''s debugger as Run | Run (F9) does - with the project''s run ' +
    'parameters - and waits until the program stops at a breakpoint or an exception, ends, or timeout_seconds ' +
    'pass; then it reports where it stopped, as debug_state. Without the debugger the program runs on its own; ' +
    'with wait_for_exit it waits for its end and returns its exit code and its console output (a console ' +
    'program''s; it is ended after timeout_seconds). A library or package runs through the project''s host ' +
    'application. The user is asked to approve it.';
end;

procedure TRunProgramTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'project', 'string', 'The project''s file or name, for a project of the group that is not the ' +
    'active one.', False);
  SchemaProp(Schema, 'debug', 'boolean', 'Run under the IDE''s debugger (default false).', False);
  SchemaProp(Schema, 'parameters', 'string', 'The command line parameters of a run without the debugger (default: ' +
    'the project''s Run | Parameters). Under the debugger the project''s apply: set them with set_project_option ' +
    '(RunParams).', False);
  SchemaProp(Schema, 'wait_for_exit', 'boolean', 'Without the debugger: wait for the program to end and return its ' +
    'exit code and console output (default false: it is started and left running).', False);
  SchemaProp(Schema, 'timeout_seconds', 'integer', 'How long to wait: for the debugger to stop, or for the program ' +
    'to end (default 10, at most 600).', False);
end;

function TRunProgramTool.Summarize(Input: TJson): string;
begin
  Result := Input.Str('project');
  if Input.Bool('debug', False) then Result := Trim(Result + ' (debug)');
end;

function TRunProgramTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
var
  P: IOTAProject;
begin
  Result := ProjectArgOrFail(Input, Res, P);
  if not Result then Exit;
  Change.IsAction := True;
  Change.FileName := KitProjectFile(P);
  if Input.Bool('debug', False) then Change.Title := 'Run ' + DisplayPath(KitProjectFile(P)) + ' under the debugger'
  else Change.Title := 'Build and run ' + DisplayPath(KitProjectFile(P));
  Change.After := ProjectOutputFile(P);
  if Input.Has('parameters') and not Input.Bool('debug', False) then
    Change.After := Change.After + ' ' + ArgIde(Input, 'parameters');
  Change.Notes := 'The program is built first; then it runs.';
end;

{ main thread: built, and what runs found }
procedure TRunProgramTool.Prepare;
var
  P: IOTAProject;
  Output, Note, Host: string;
begin
  if not BuildableProject(FInput, 'The program runs under the debugger already: use debug_control (continue, or ' +
    'reset to end it).', P, FProblem) then Exit;
  FOther := IsOtherProject(KitProjectFile(P));
  if not BuildInIde(P, False, Output, Note) then
  begin
    FProblem := 'The build of ' + IdeToUtf8(ExtractFileName(KitProjectFile(P))) + ' failed: build_project gives its messages.';
    Exit;
  end;
  FExe := Output;
  if not SameText(ExtractFileExt(Output), '.exe') then
  begin
    Host := ExpandIdeMacros(OptionText(ProjectOptionsOf(P), 'HostApplication'));
    if Host = '' then
    begin
      FProblem := IdeToUtf8(ExtractFileName(Output)) + ' is no program: give the project a host application to ' +
        'run it with (set_project_option HostApplication).';
      Exit;
    end;
    FExe := Host;
  end;
  if not FileExists(FExe) then
  begin
    FProblem := 'There is no program ' + IdeToUtf8(FExe) + ' to run.';
    Exit;
  end;
  if FInput.Has('parameters') then FParams := ArgIde(FInput, 'parameters')
  else FParams := OptionText(ProjectOptionsOf(P), 'RunParams');
  FDir := ExtractFilePath(FExe);
  FText := IdeToUtf8(Format('Built %s (%s: %s). ', [ExtractFileName(KitProjectFile(P)), Output, Note]));
end;

{ main thread: Run | Run }
procedure TRunProgramTool.StartDebug;
var
  A: TBasicAction;
begin
  A := KitIdeAction('RunRunCommand');
  if A = nil then
    FProblem := 'The IDE has no Run | Run command to start the debugger with.'
  else if not A.Execute then
    FProblem := 'The IDE did not start the program: its Run | Run command is disabled.';
end;

procedure TRunProgramTool.Act;
begin
  Prepare;
  if (FProblem = '') and FInput.Bool('debug', False) then StartDebug;
end;

{ a program started on its own, not waited for: its process id; 0 with Problem (UTF-8) }
function StartProgram(const Exe, Params, Dir: string; out Problem: string; out ExitCode: Cardinal;
  out Ended: Boolean): Cardinal;
var
  SI: TStartupInfo;
  PI: TProcessInformation;
  Cmd: WideString;
begin
  Result := 0;
  Problem := '';
  Ended := False;
  ExitCode := 0;
  FillChar(SI, SizeOf(SI), 0);
  SI.cb := SizeOf(SI);
  Cmd := CodePageToWide('"' + Exe + '" ' + Params, CP_ACP);
  if not CreateProcessW(nil, PWideChar(Cmd), nil, nil, False, 0, nil, PWideChar(CodePageToWide(Dir, CP_ACP)), SI, PI) then
  begin
    Problem := IdeToUtf8(Format('%s could not be started: %s', [Exe, SysErrorMessage(GetLastError)]));
    Exit;
  end;
  Result := PI.dwProcessId;
  { a program that ends at once (a failed start, a console program) is reported with its exit code }
  if WaitForSingleObject(PI.hProcess, 1500) = WAIT_OBJECT_0 then
  begin
    Ended := True;
    GetExitCodeProcess(PI.hProcess, ExitCode);
  end;
  CloseHandle(PI.hThread);
  CloseHandle(PI.hProcess);
end;

procedure TRunProgramTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  Seconds, Code: Integer;
  Pid, ExitCode: Cardinal;
  Ended: Boolean;
  RunEnd: TKitRunEnd;
  Output, Errors, Problem, Summary: string;
begin
  FOther := False;
  if Input.Bool('debug', False) then
  begin
    inherited Execute(Context, Input, Res);
    Res.OtherProject := FOther;
    Exit;
  end;
  FInput := Input;
  FProblem := '';
  FText := '';
  Context.Status('Building the project ...');
  Context.RunInMainThread(Prepare);
  Res.OtherProject := FOther;
  if FProblem <> '' then
  begin
    Res.Fail(FProblem);
    Exit;
  end;
  if Input.Bool('wait_for_exit', False) then
  begin
    Seconds := TimeoutOf(Input);
    Context.Status('Running ' + IdeToUtf8(ExtractFileName(FExe)) + ' ...');
    try
      Code := RunProcessEx(CodePageToWide('"' + FExe + '" ' + FParams, CP_ACP), CodePageToWide(FDir, CP_ACP), nil, True,
        Output, Errors, Cardinal(Seconds) * 1000, Context.Cancelled, RunEnd);
    except
      on E: Exception do
      begin
        Res.Fail(FText + IdeToUtf8(FExe + ' could not be started: ' + E.Message));
        Exit;
      end;
    end;
    Output := ProcessOutcome(IdeToUtf8(FExe), Code, RunEnd, Seconds, IdeToUtf8(SystemToIde(Output)), Summary);
    Res.Ok(FText + Output, Summary);
    Exit;
  end;
  Pid := StartProgram(FExe, FParams, FDir, Problem, ExitCode, Ended);
  if Pid = 0 then Res.Fail(FText + Problem)
  else if Ended then
    Res.Ok(FText + Format('%s started and ended at once with exit code %d.', [IdeToUtf8(FExe), ExitCode]),
      Format('exit code %d', [ExitCode]))
  else
  begin
    LastProgramPid := Pid;
    Res.Ok(FText + Format('%s is running (process id %d), without the debugger.', [IdeToUtf8(FExe), Pid]), 'running');
  end;
end;

{ ---------------------------------------------------------------- debug_control }

function TDebugControlTool.Name: string;
begin
  Result := 'debug_control';
end;

function TDebugControlTool.Description: string;
begin
  Result := 'Gives the IDE''s debugger a command for the program it runs (run_program with debug true starts it): ' +
    'continue (Run, F9), step_over (F8), trace_into (F7), run_to_line (Run to Cursor, at path and line), pause ' +
    '(Program Pause), reset (Program Reset: the program ends). Then it waits until the program stops again, ' +
    'ends, or timeout_seconds pass, and reports where it stopped as debug_state does. The user is asked to ' +
    'approve every command but pause.';
end;

procedure TDebugControlTool.DefineInput(Schema: TJson);
begin
  SchemaEnum(Schema, 'action', 'continue|step_over|trace_into|run_to_line|pause|reset', 'The command.', True);
  SchemaProp(Schema, 'path', 'string', 'run_to_line: the source file.', False);
  SchemaProp(Schema, 'line', 'integer', 'run_to_line: the line (1-based).', False);
  SchemaProp(Schema, 'timeout_seconds', 'integer', 'How long to wait for the program to stop (default 10, at most ' +
    '600).', False);
end;

function TDebugRunTool.ApprovalKind(Input: TJson): TAiApprovalKind;
begin
  Result := akDebug;
end;

function TRunProgramTool.ApprovalKind(Input: TJson): TAiApprovalKind;
begin
  Result := akRun;
end;

{ a run builds the program first: a run that starts has compiled it }
function TRunProgramTool.ChecksCode: Boolean;
begin
  Result := True;
end;

{ pausing the program only stops it where it is, for its state to be read }
function TDebugControlTool.ReadsOnly(Input: TJson): Boolean;
begin
  Result := Input.Str('action') = 'pause';
end;

{ adding or removing a breakpoint changes the IDE's state }
function TBreakpointTool.ReadsOnly(Input: TJson): Boolean;
begin
  Result := Input.Str('action') = 'list';
end;

function TEvaluateTool.ApprovalKind(Input: TJson): TAiApprovalKind;
begin
  Result := akDebug;
end;

function TDebugControlTool.AsksFirst(Input: TJson): Boolean;
begin
  Result := Input.Str('action') <> 'pause';
end;

function TDebugControlTool.Summarize(Input: TJson): string;
begin
  Result := Input.Str('action');
  if Input.Str('path') <> '' then Result := Format('%s %s(%d)', [Result, FileNamePart(Input.Str('path')), Input.Int('line', 0)]);
end;

function TDebugControlTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
begin
  Result := DebugProcess <> nil;
  if not Result then
  begin
    Res.Fail('The debugger runs no program: start it with run_program (debug true).');
    Exit;
  end;
  Change.IsAction := True;
  Change.Title := 'Debugger: ' + StringReplace(Input.Str('action'), '_', ' ', [rfReplaceAll]);
  if Input.Str('action') = 'run_to_line' then
    Change.After := Format('%s(%d)', [ArgPath(Input, 'path'), Input.Int('line', 0)])
  else if Input.Str('action') = 'reset' then
    Change.Notes := 'The program ends.';
end;

procedure TDebugControlTool.Act;
var
  P: IOTAProcess;
  Action, F: string;
  Stopped: Boolean;
begin
  P := DebugProcess;
  if P = nil then
  begin
    FProblem := 'The debugger runs no program: start it with run_program (debug true).';
    Exit;
  end;
  Action := FInput.Str('action');
  { a step mostly stops elsewhere: RAD Studio's 64-bit IDE goes on reporting the old stop for a while - more than 10
    seconds once -, so the old place counts only at the end of the time given (Wait keeps it within it) }
  if (Action = 'step_over') or (Action = 'trace_into') then
  begin
    FSettle := 600000;
    FMoves := True;
  end;
  Stopped := IsStopped(DebugThread(P));
  if (Action = 'pause') and not Stopped then P.Pause
  else if Action = 'pause' then FWaits := False
  else if Action = 'reset' then P.Terminate
  else if not Stopped then
    FProblem := 'The program is running: pause it first (debug_control pause), or wait for a breakpoint (debug_state).'
  else if Action = 'continue' then P.Run(ormRun)
  else if Action = 'step_over' then P.Run(ormStmtStepOver)
  else if Action = 'trace_into' then P.Run(ormStmtStepInto)
  else if Action = 'run_to_line' then
  begin
    F := ArgPath(FInput, 'path');
    if (F = '') or (FInput.Int('line', 0) < 1) then
    begin
      FProblem := 'run_to_line needs path and line.';
      Exit;
    end;
    { Run to Cursor runs to the code editor's cursor }
    ShowFileAt(F, FInput.Int('line', 0), 1);
    P.Run(ormRunToCursor);
  end
  else FProblem := 'There is no action ' + Action + '.';
end;

{ ---------------------------------------------------------------- debug_state }

function TDebugStateTool.Name: string;
begin
  Result := 'debug_state';
end;

function TDebugStateTool.Description: string;
begin
  Result := 'Returns the state of the IDE''s debugger: whether it runs a program; when the program is stopped, ' +
    'the line it stopped at with the source around it, the call stack, the threads, and the IDE''s notification ' +
    'of an exception when it shows one.';
end;

procedure TDebugStateTool.DefineInput(Schema: TJson);
begin
end;

procedure TDebugStateTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
begin
  Res.Ok(DebugStateText(True), 'debugger state');
end;

{ ---------------------------------------------------------------- debug_breakpoint }

function TBreakpointTool.Name: string;
begin
  Result := 'debug_breakpoint';
end;

function TBreakpointTool.Description: string;
begin
  Result := 'Adds a source breakpoint at a line of a file (with a condition or a pass count if you like), removes ' +
    'the breakpoints of a line, or lists the IDE''s source breakpoints. They are the IDE''s own, shown in the ' +
    'editor''s gutter and the Breakpoints view. Put one on a line with code: a line without code is not stopped at.';
end;

procedure TBreakpointTool.DefineInput(Schema: TJson);
begin
  SchemaEnum(Schema, 'action', 'add|remove|list', 'What to do.', True);
  SchemaProp(Schema, 'path', 'string', 'add, remove: the source file.', False);
  SchemaProp(Schema, 'line', 'integer', 'add, remove: the line (1-based).', False);
  SchemaProp(Schema, 'condition', 'string', 'add: stop only when this expression is true.', False);
  SchemaProp(Schema, 'pass_count', 'integer', 'add: stop only at this pass.', False);
end;

{ the breakpoint is at Line of F }
function BreakpointAt(B: IOTABreakpoint; const F: string; Line: Integer): Boolean;
begin
  Result := (B.LineNumber = Line) and (SameText(B.FileName, F) or
    ((ExtractFilePath(B.FileName) = '') and SameText(B.FileName, ExtractFileName(F))));
end;

{ Delphi 6's editor command Toggle Breakpoint: ecToggleBreakpoint of its EditorActionLists; nil in
  an IDE without it (D6 Studio) }
function EditorToggleBreakpoint: TBasicAction;
var
  M, A: TComponent;
  I: Integer;
begin
  Result := nil;
  M := nil;
  for I := 0 to Screen.DataModuleCount - 1 do
    if SameText(Screen.DataModules[I].Name, 'EditorActionLists') then M := Screen.DataModules[I];
  if M = nil then M := Application.FindComponent('EditorActionLists');
  if M = nil then Exit;
  A := M.FindComponent('ecToggleBreakpoint');
  if A is TBasicAction then Result := TBasicAction(A);
end;

{ the source breakpoint at F(Line) set or taken out by Delphi 6's editor command, the file shown at
  the line first: there NewSourceBreakpoint raises EListError while no process runs, and a breakpoint
  taken out by Destruct raises "dangling reference count" once the expert lets it go. False in an IDE
  without the command }
function ToggleBreakpointInEditor(const F: string; Line: Integer): Boolean;
var
  A: TBasicAction;
begin
  A := EditorToggleBreakpoint;
  Result := A <> nil;
  if not Result then Exit;
  ShowFileAt(F, Line, 1);
  Result := A.Execute;
end;

{ the source breakpoint at F(Line); nil: none }
function BreakpointOf(D: IOTADebuggerServices; const F: string; Line: Integer): IOTABreakpoint;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to D.SourceBkptCount - 1 do
    if BreakpointAt(D.SourceBkpts[I], F, Line) then Result := D.SourceBkpts[I];
end;

{ a source breakpoint at F(Line): asked so that no reference to it is left held - Delphi 6's editor
  command may take it out next }
function HasBreakpoint(D: IOTADebuggerServices; const F: string; Line: Integer): Boolean;
begin
  Result := BreakpointOf(D, F, Line) <> nil;
end;

procedure TBreakpointTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  D: IOTADebuggerServices;
  B: IOTABreakpoint;
  Action, F, S: string;
  Line, I, N: Integer;
  L: TStringList;
begin
  D := DebuggerServices;
  Action := Input.Str('action');
  F := ArgPath(Input, 'path');
  Line := Input.Int('line', 0);
  if Action = 'list' then
  begin
    L := TStringList.Create;
    try
      for I := 0 to D.SourceBkptCount - 1 do
      begin
        B := D.SourceBkpts[I];
        S := Format('  %s(%d)', [IdeToUtf8(B.FileName), B.LineNumber]);
        if not B.Enabled then S := S + ' disabled';
        if B.Expression <> '' then S := S + ', condition ' + IdeToUtf8(B.Expression);
        if B.PassCount > 0 then S := S + Format(', pass count %d', [B.PassCount]);
        L.Add(S);
      end;
      if L.Count = 0 then Res.Ok('There are no source breakpoints.', 'none')
      else Res.Ok(Format('%d source breakpoints:', [L.Count]) + #10 + L.Text, Format('%d breakpoints', [L.Count]));
    finally
      L.Free;
    end;
    Exit;
  end;
  if (F = '') or (Line < 1) then
  begin
    Res.Fail(Action + ' needs path and line.');
    Exit;
  end;
  if Action = 'remove' then
  begin
    N := 0;
    if EditorToggleBreakpoint <> nil then
    begin
      { Delphi 6's: the editor's command takes it out }
      if HasBreakpoint(D, F, Line) then
      begin
        ToggleBreakpointInEditor(F, Line);
        N := 1;
      end;
    end
    else
      for I := D.SourceBkptCount - 1 downto 0 do
        if BreakpointAt(D.SourceBkpts[I], F, Line) then
        begin
          {$IFDEF UNICODE}D.RemoveBreakpoint(D.SourceBkpts[I]);{$ELSE}D.SourceBkpts[I].Destruct;{$ENDIF}
          Inc(N);
        end;
    if (N > 0) and HasBreakpoint(D, F, Line) then
      Res.Fail(Format('The IDE did not take out the breakpoint at %s(%d).', [IdeToUtf8(F), Line]))
    else if N = 0 then Res.Fail(Format('There is no breakpoint at %s(%d).', [IdeToUtf8(F), Line]))
    else Res.Ok(Format('Removed the breakpoint at %s(%d).', [IdeToUtf8(F), Line]), 'removed');
    Exit;
  end;
  if (FindSourceEditor(F) = nil) and not FileExists(F) then
  begin
    Res.Fail('There is no file ' + IdeToUtf8(F) + '.');
    Exit;
  end;
  for I := 0 to D.SourceBkptCount - 1 do
    if BreakpointAt(D.SourceBkpts[I], F, Line) then
    begin
      Res.Ok(Format('There is a breakpoint at %s(%d) already.', [IdeToUtf8(F), Line]), 'there already');
      Exit;
    end;
  try
    B := D.NewSourceBreakpoint(F, Line, nil);
  except
    on EListError do
    begin
      { Delphi 6's while no process runs: the editor's command sets it }
      B := nil;
      if ToggleBreakpointInEditor(F, Line) then B := BreakpointOf(D, F, Line);
    end;
  end;
  if B = nil then
  begin
    Res.Fail(Format('The IDE set no breakpoint at %s(%d).', [IdeToUtf8(F), Line]));
    Exit;
  end;
  if Input.Str('condition') <> '' then B.Expression := ArgIde(Input, 'condition');
  if Input.Int('pass_count', 0) > 0 then B.PassCount := Input.Int('pass_count', 0);
  Res.Ok(Format('Breakpoint at %s(%d): %s', [IdeToUtf8(F), Line, SourceLine(F, Line)]), 'added');
end;

{ ---------------------------------------------------------------- debug_evaluate }

function TEvaluateTool.Name: string;
begin
  Result := 'debug_evaluate';
end;

function TEvaluateTool.Description: string;
begin
  Result := 'Evaluates an expression in the program the debugger has stopped, as Evaluate/Modify does: variables, ' +
    'fields, array items, typecasts, with a format such as ",h" (hexadecimal) after it. It reads only, unless ' +
    'allow_side_effects lets it call functions and property getters in the program - then the user is asked to ' +
    'approve it.';
end;

procedure TEvaluateTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'expression', 'string', 'The expression, in Delphi''s syntax.', True);
  SchemaProp(Schema, 'allow_side_effects', 'boolean', 'Let the evaluator call functions and property getters in the ' +
    'program (default false).', False);
end;

function TEvaluateTool.AsksFirst(Input: TJson): Boolean;
begin
  Result := Input.Bool('allow_side_effects', False);
end;

function TEvaluateTool.Summarize(Input: TJson): string;
begin
  Result := TruncateUtf8(Input.Str('expression'), 60);
end;

function TEvaluateTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
begin
  Change.IsAction := True;
  Change.Title := 'Evaluate, calling code in the program';
  Change.After := ArgIde(Input, 'expression');
  Result := True;
end;

procedure TEvaluateTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  T: IOTAThread;
  Buf: array[0..8191] of Char;
  CanModify: Boolean;
  Addr, Size, Val: LongWord;
  Expr, Spec: string;
  R: TOTAEvaluateResult;
  K, I: Integer;
begin
  T := DebugThread(DebugProcess);
  if not IsStopped(T) then
  begin
    Res.Fail('The debugger has no stopped program to evaluate in: debug_state shows its state.');
    Exit;
  end;
  Expr := Trim(ArgIde(Input, 'expression'));
  { a format after the last comma - ",h", ",d", ",m" -, as Evaluate/Modify reads it }
  Spec := '';
  K := LastDelimiter(',', Expr);
  if (K > 1) and (K < Length(Expr)) and (Length(Expr) - K <= 4) then
  begin
    Spec := Trim(Copy(Expr, K + 1, MaxInt));
    for I := 1 to Length(Spec) do
      if not (Spec[I] in ['A'..'Z', 'a'..'z', '0'..'9']) then Spec := '';
    if Spec <> '' then Expr := Trim(Copy(Expr, 1, K - 1));
  end;
  FillChar(Buf, SizeOf(Buf), 0);
  R := T.Evaluate(Expr, Buf, Length(Buf), CanModify, Input.Bool('allow_side_effects', False),
    PAnsiChar({$IFDEF UNICODE}AnsiString(Spec){$ELSE}Spec{$ENDIF}), Addr,
    Size, Val);
  case R of
    erOK: Res.Ok(IdeToUtf8(Expr + ' = ' + StrPas(Buf)), TruncateUtf8(IdeToUtf8(StrPas(Buf)), 60));
    erDeferred: Res.Fail('The evaluator has to run code in the program to answer, and answers later, which this ' +
      'tool does not wait for: evaluate fields and variables rather than properties and functions.');
  else
    if StrPas(Buf) <> '' then Res.Fail(IdeToUtf8(Expr + ': ' + StrPas(Buf)))
    else Res.Fail(IdeToUtf8(Expr) + ' cannot be evaluated.');
  end;
end;

end.