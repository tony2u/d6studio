{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdRdAgent;

{ D6 Studio remote debugger - the agent's server. TRdAgent listens for D6 Studio (SdDbgRemote's
  TDbgRemoteTarget), one client at a time: another one is told the agent is busy; it also answers
  D6 Studio's search for agents on the network (SdRdProto.RdFind). A session
  thread serves the client: every request is a call of this machine's TDbgLocalTarget, made on the
  session's thread, which is the thread that debugs (Windows gives the debug events only to it).

  When the connection is lost while a program is debugged, the session lets the program go as a
  Detach does: the code the debugger changed and the bytes it asked to keep (KeepOnDetach) back,
  the threads' trap flags and debug registers cleared and their suspensions taken back, a pending
  debug event continued (at a breakpoint of the debugger's own the thread is put back on its
  instruction), then every process the session debugs runs on. All of it while the program stands
  at a debug event: one that runs is first stopped by a break-in. A function the evaluator was running
  in the program (KeepCallOnDetach) is first run to its end, and its thread gets back its registers
  and exception frame. }

interface

uses
  Windows, SysUtils, Classes, WinSock2, SdDbgTarget, SdRdProto;

type
  { a line of the agent's log; called on the agent's threads }
  TRdLogEvent = procedure(Sender: TObject; const Text: string) of object;

  TRdAgentState = (asStopped, asListening, asConnected, asDebugging);

  TRdAgent = class
  private
    FLock: TRTLCriticalSection;
    FAddr: string;
    FPort: Word;
    FListen: TSocket;
    FFind: TSocket;                    // the search's UDP socket (INVALID_SOCKET: not answered)
    FFindable: Boolean;
    FListener: TThread;
    FSession: TThread;
    FClient: string;
    FState: TRdAgentState;
    FOnLog: TRdLogEvent;
    FOnState: TNotifyEvent;
    procedure Accept(S: TSocket);
    procedure EndSession;
    function Busy: Boolean;
  protected
    procedure Log(const Text: string);
    procedure SetState(Value: TRdAgentState; const Client: string = '');
  public
    { an agent for Addr ('' every IPv4 address of the machine) and Port }
    constructor Create(const Addr: string; Port: Word);
    destructor Destroy; override;
    function Start(out Error: string): Boolean;
    { no more listening; a client's connection closed (its program let go) }
    procedure Stop;
    property State: TRdAgentState read FState;
    { the address of the client connected ('' none) }
    function Client: string;
    property Port: Word read FPort;
    { answers D6 Studio's Find (True by default; set before Start): False for an agent one IDE starts for itself,
      which no other client should be shown }
    property Findable: Boolean read FFindable write FFindable;
    property OnLog: TRdLogEvent read FOnLog write FOnLog;
    { the state changed; called on the agent's threads }
    property OnState: TNotifyEvent read FOnState write FOnState;
  end;

implementation

uses
  Utf8Mode, SdSysInfo, SdDiag, SdHash{$IFNDEF UNICODE}, SdFileNames{$ENDIF}{$IFDEF UNICODE}, Types{$ENDIF}{$IFDEF CPUX64},
  SdRdSampler{$ENDIF};

const
  HandshakeTimeout = 10000;      // ms a client has for the handshake
  MaxRead = 16 * 1024 * 1024;    // the most bytes one read gives

type
  TRdListener = class(TThread)
  private
    FAgent: TRdAgent;
  protected
    procedure Execute; override;
  end;

  TRdSession = class(TThread)
  private
    FAgent: TRdAgent;
    FChannel: TRdChannel;
    FTarget: TDbgLocalTarget;
    FDone: Boolean;                    // Execute has ended
    { what the session must undo when the client goes away while a program is debugged (the processes and threads
      are FTarget's) }
    FSuspends: TList;                  // a thread for each suspension the client made
    FCodeAddr: array of TDbgAddr;      // the code the client changed ...
    FCodeByte: array of Byte;          // ... and what was there before
    FKeepAddr: array of TDbgAddr;      // KeepOnDetach's places ...
    FKeepData: array of TRdBytes;      // ... and bytes
    FSampler: TObject;                 // the profiler's sampler (the 64-bit agent's TRdSampler), nil none
    FCall: TDbgCall;                   // the evaluator's call (Tid 0: none) ...
    FCallRuns: Boolean;                // ... let run: the client continued an event since it told of it
    FPending: Boolean;                 // a debug event the client has not continued
    FPendingDE: TDbgDebugEvent;
    FModBase: array of TDbgAddr;       // the program's DLLs: an unloaded one's bytes are forgotten
    FModSize: array of Cardinal;
    procedure Track(const DE: TDbgDebugEvent);
    procedure ForgetModule(Base: TDbgAddr);
    procedure Forget;
    procedure RememberCode(Addr: TDbgAddr; Size: Integer);
    function Debugging: Boolean;
    function LetGoStatus(const DE: TDbgDebugEvent): Cardinal;
    function CallEnds(const DE: TDbgDebugEvent): Boolean;
    function Freeze: Boolean;
    function EndCall: Boolean;
    procedure LetGo;
    function Serve(const Msg: TRdBytes; out Reply: TRdBytes): Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(AAgent: TRdAgent; S: TSocket);
    destructor Destroy; override;
    procedure Disconnect;
  end;

{ an exception that is the debugger's to continue, not the program's to handle: a single step, WOW64's
  loader breakpoint and step, the Delphi RTL's notifications to the debugger (System.DebugHook) }
function DebuggersOwn(Code: Cardinal): Boolean;
begin
  case Code of
    EXC_SINGLE_STEP, EXC_WX86_SINGLE_STEP, EXC_WX86_BREAKPOINT, cDelphiReRaise..cDelphiExitFinally: Result := True;
  else
    Result := False;
  end;
end;


{ ---------------------------------------------------------------- TRdAgent }

constructor TRdAgent.Create(const Addr: string; Port: Word);
begin
  inherited Create;
  InitializeCriticalSection(FLock);
  FAddr := Addr;
  FPort := Port;
  FListen := INVALID_SOCKET;
  FFind := INVALID_SOCKET;
  FFindable := True;
end;

destructor TRdAgent.Destroy;
begin
  Stop;
  DeleteCriticalSection(FLock);
  inherited Destroy;
end;

procedure TRdAgent.Log(const Text: string);
begin
  if Assigned(FOnLog) then FOnLog(Self, Text);
end;

procedure TRdAgent.SetState(Value: TRdAgentState; const Client: string);
begin
  EnterCriticalSection(FLock);
  try
    FState := Value;
    if Value in [asConnected, asDebugging] then
    begin
      if Client <> '' then FClient := Client;
    end
    else
      FClient := '';
  finally
    LeaveCriticalSection(FLock);
  end;
  if Assigned(FOnState) then FOnState(Self);
end;

function TRdAgent.Client: string;
begin
  EnterCriticalSection(FLock);
  try
    Result := FClient;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TRdAgent.Start(out Error: string): Boolean;
var
  Where: string;
begin
  Result := FListener <> nil;
  if Result then Exit;
  Result := RdListen(FAddr, FPort, FListen, Error);
  if not Result then Exit;
  if FFindable then FFind := RdFindSocket(FAddr);
  if FFindable and (FFind = INVALID_SOCKET) then Log(Format('UDP port %d is not free: D6 Studio''s Find does not see this agent', [RdFindPort]));
  FListener := TRdListener.Create(True);
  TRdListener(FListener).FAgent := Self;
  FListener.Resume;
  if FAddr = '' then Where := 'every address' else Where := FAddr;
  Log(Format('Listening on %s, port %d', [Where, FPort]));
  SetState(asListening);
end;

procedure TRdAgent.Stop;
begin
  if FListener <> nil then
  begin
    FListener.Terminate;
    FListener.WaitFor;
    FreeAndNil(FListener);
  end;
  if FFind <> INVALID_SOCKET then
  begin
    closesocket(FFind);
    FFind := INVALID_SOCKET;
  end;
  if FListen <> INVALID_SOCKET then
  begin
    closesocket(FListen);
    FListen := INVALID_SOCKET;
    Log('Stopped listening');
  end;
  EndSession;
  if FState <> asStopped then SetState(asStopped);
end;

{ the session of the last client, ended: its connection closed (its program let go), its thread joined }
procedure TRdAgent.EndSession;
var
  S: TThread;
begin
  EnterCriticalSection(FLock);
  try
    S := FSession;
    FSession := nil;
  finally
    LeaveCriticalSection(FLock);
  end;
  if S = nil then Exit;
  TRdSession(S).Disconnect;
  S.WaitFor;
  S.Free;
end;

{ a client has the agent }
function TRdAgent.Busy: Boolean;
begin
  EnterCriticalSection(FLock);
  try
    Result := (FSession <> nil) and not TRdSession(FSession).FDone;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

{ a client: the session's, or told the agent is busy }
procedure TRdAgent.Accept(S: TSocket);
var
  C: TRdChannel;
  Error: string;
begin
  if Busy then
  begin
    C := TRdChannel.Create(S);
    try
      C.SetReceiveTimeout(HandshakeTimeout);
      C.HandshakeAgent(True, Error);
      Log(Format('Refused %s: busy with %s', [C.Peer, Client]));
    finally
      C.Free;
    end;
    Exit;
  end;
  EndSession;
  EnterCriticalSection(FLock);
  try
    FSession := TRdSession.Create(Self, S);
  finally
    LeaveCriticalSection(FLock);
  end;
end;

{ ---------------------------------------------------------------- TRdListener }

procedure TRdListener.Execute;
var
  FDs: TFDSet;
  TV: TTimeVal;
  S: TSocket;
begin
  while not Terminated do
  begin
    FD_ZERO(FDs);
    FD_SET(FAgent.FListen, FDs);
    if FAgent.FFind <> INVALID_SOCKET then FD_SET(FAgent.FFind, FDs);
    TV.tv_sec := 0;
    TV.tv_usec := 250000;
    if select(0, @FDs, nil, nil, @TV) <= 0 then Continue;
    if (FAgent.FFind <> INVALID_SOCKET) and FD_ISSET(FAgent.FFind, FDs) then
      RdAnswerFind(FAgent.FFind, FAgent.FAddr, FAgent.FPort, FAgent.Busy, ComputerName, WindowsDescription);
    if not FD_ISSET(FAgent.FListen, FDs) then Continue;
    S := accept(FAgent.FListen, nil, nil);
    if S = INVALID_SOCKET then Continue;
    try
      FAgent.Accept(S);
    except
      on E: Exception do FAgent.Log('Error: ' + E.Message);
    end;
  end;
end;

{ ---------------------------------------------------------------- TRdSession }

constructor TRdSession.Create(AAgent: TRdAgent; S: TSocket);
begin
  inherited Create(True);
  FAgent := AAgent;
  FChannel := TRdChannel.Create(S);
  FSuspends := TList.Create;
  Resume;
end;

destructor TRdSession.Destroy;
begin
  FChannel.Free;
  FSuspends.Free;
  inherited Destroy;
end;

procedure TRdSession.Disconnect;
begin
  FChannel.Close;
end;

function TRdSession.Debugging: Boolean;
begin
  Result := Length(FTarget.ProcessIds) > 0;
end;

procedure TRdSession.Forget;
begin
  FSuspends.Clear;
  FCodeAddr := nil;
  FCodeByte := nil;
  FKeepAddr := nil;
  FKeepData := nil;
  FModBase := nil;
  FModSize := nil;
  FCall.Tid := 0;
  FPending := False;
end;

{ the offset of the PE header in a module's first bytes Hdr, when they hold it with its optional header up to
  SizeOfImage }
function ReadPEOffset(const Hdr: array of Byte; out PE: Integer): Boolean;
begin
  Move(Hdr[$3C], PE, 4);
  Result := (PE > 0) and (PE + 24 + 60 <= Length(Hdr)) and (Hdr[PE] = Ord('P')) and (Hdr[PE + 1] = Ord('E'));
end;

procedure TRdSession.Track(const DE: TDbgDebugEvent);
var
  Hdr: array[0..$3FF] of Byte;
  PE: Integer;
  Pids: TDbgIds;
  N: Integer;
begin
  FPending := True;
  FPendingDE := DE;
  { the program's own DLLs (the memory FTarget reads is the program's): their extent, for when they go }
  Pids := FTarget.ProcessIds;
  if (Length(Pids) = 0) or (DE.dwProcessId <> Pids[0]) then Exit;
  case DE.dwDebugEventCode of
    LOAD_DLL_DEBUG_EVENT:
      { SizeOfImage: 56 bytes into the optional header, 32-bit or 64-bit }
      if FTarget.ReadMem(DE.LoadDll.lpBaseOfDll, Hdr, SizeOf(Hdr)) and (Hdr[0] = Ord('M')) and (Hdr[1] = Ord('Z')) and
         ReadPEOffset(Hdr, PE) then
      begin
        N := Length(FModBase);
        SetLength(FModBase, N + 1);
        SetLength(FModSize, N + 1);
        FModBase[N] := DE.LoadDll.lpBaseOfDll;
        Move(Hdr[PE + 24 + 56], FModSize[N], 4);
      end;
    UNLOAD_DLL_DEBUG_EVENT:
      ForgetModule(DE.UnloadDll.lpBaseOfDll);
  end;
end;

{ a DLL gone: the bytes the session would put back inside it go (another module may take its place) }
procedure TRdSession.ForgetModule(Base: TDbgAddr);
var
  I, J, M: Integer;
  Hi: TDbgAddr;
begin
  M := -1;
  for I := 0 to High(FModBase) do
    if FModBase[I] = Base then M := I;
  if M < 0 then Exit;
  Hi := Base + FModSize[M];
  J := 0;
  for I := 0 to High(FCodeAddr) do
    if (FCodeAddr[I] < Base) or (FCodeAddr[I] >= Hi) then
    begin
      FCodeAddr[J] := FCodeAddr[I];
      FCodeByte[J] := FCodeByte[I];
      Inc(J);
    end;
  SetLength(FCodeAddr, J);
  SetLength(FCodeByte, J);
  J := 0;
  for I := 0 to High(FKeepAddr) do
    if (FKeepAddr[I] < Base) or (FKeepAddr[I] >= Hi) then
    begin
      FKeepAddr[J] := FKeepAddr[I];
      FKeepData[J] := FKeepData[I];
      Inc(J);
    end;
  SetLength(FKeepAddr, J);
  SetLength(FKeepData, J);
  I := High(FModBase);
  FModBase[M] := FModBase[I];
  FModSize[M] := FModSize[I];
  SetLength(FModBase, I);
  SetLength(FModSize, I);
end;

{ the bytes at Addr before the client's first change of them }
procedure TRdSession.RememberCode(Addr: TDbgAddr; Size: Integer);
var
  I, J, N: Integer;
  A: TDbgAddr;
  B: Byte;
  Known: Boolean;
begin
  for I := 0 to Size - 1 do
  begin
    A := Addr + I;
    Known := False;
    for J := 0 to High(FCodeAddr) do
      if FCodeAddr[J] = A then Known := True;
    if Known or not FTarget.ReadMem(A, B, 1) then Continue;
    N := Length(FCodeAddr);
    SetLength(FCodeAddr, N + 1);
    SetLength(FCodeByte, N + 1);
    FCodeAddr[N] := A;
    FCodeByte[N] := B;
  end;
end;

{ how a debug event goes on without the debugger: at an int 3 of the debugger's, its byte back, the thread runs the
  instruction that was there; an exception of the program's goes to its own handlers }
function TRdSession.LetGoStatus(const DE: TDbgDebugEvent): Cardinal;
var
  I: Integer;
  A: TDbgAddr;
  Ctx: TDbgContext;
begin
  Result := DBG_CONTINUE;
  if DE.dwDebugEventCode <> EXCEPTION_DEBUG_EVENT then Exit;
  A := DE.Exception.ExceptionRecord.ExceptionAddress;
  if DE.Exception.ExceptionRecord.ExceptionCode = EXC_BREAKPOINT then
  begin
    for I := 0 to High(FCodeAddr) do
      if FCodeAddr[I] = A then
      begin
        FillChar(Ctx, SizeOf(Ctx), 0);
        Ctx.ContextFlags := CONTEXT_CONTROL;
        if FTarget.GetContext(DE.dwThreadId, Ctx) then
        begin
          Ctx.Ip := A;
          FTarget.SetContext(DE.dwThreadId, Ctx);
        end;
      end;
  end
  else if not DebuggersOwn(DE.Exception.ExceptionRecord.ExceptionCode) then
    Result := DBG_EXCEPTION_NOT_HANDLED;
end;

{ DE ends the evaluator's call: its thread at the call's return or at its exception frame's handler (or Windows
  refused that handler: DEP), its thread or the program ended }
function TRdSession.CallEnds(const DE: TDbgDebugEvent): Boolean;
var
  A: TDbgAddr;
  Code: Cardinal;
begin
  case DE.dwDebugEventCode of
    EXCEPTION_DEBUG_EVENT:
      begin
        A := DE.Exception.ExceptionRecord.ExceptionAddress;
        Code := DE.Exception.ExceptionRecord.ExceptionCode;
        Result := (DE.dwThreadId = FCall.Tid) and
          (((Code = EXC_BREAKPOINT) and ((A = FCall.Ret) or (A = FCall.Handler))) or (Code = EXC_INVALID_HANDLER));
      end;
    EXIT_THREAD_DEBUG_EVENT:
      Result := DE.dwThreadId = FCall.Tid;
    EXIT_PROCESS_DEBUG_EVENT:
      Result := True;
  else
    Result := False;
  end;
end;

{ the program stopped at a debug event, for what LetGo changes in its threads - a running thread's registers cannot
  be changed safely: none pending, a break-in's is waited for (or whichever comes first). False: none came }
function TRdSession.Freeze: Boolean;
const
  FreezeWait = 2000;
var
  E: TDbgEvent;
  Start: Cardinal;
begin
  if not FPending and FTarget.BreakIn then
  begin
    Start := GetTickCount;
    while not FPending and (GetTickCount - Start < FreezeWait) do
      if FTarget.WaitEvent(E, 100) then Track(E.DE);
  end;
  Result := FPending;
end;

{ the evaluator's call that ran when the client went: run to its end, CallWait ms at most (the client's own
  limit) - a function stopped inside would keep what it holds, a lock of the heap -, then its thread back where it
  was, with its exception frame; one that did not end is stopped where it is for that. The other threads stay as the
  client left them meanwhile (held for the call). A call not let run yet: its thread and frame back at once, at the
  event the client stopped at. The program stays stopped at a debug event (Freeze); True: that event is the call's
  end, continued as handled }
function TRdSession.EndCall: Boolean;
const
  CallWait = 5000;
var
  E: TDbgEvent;
  Start: Cardinal;
  Ran, Done: Boolean;
begin
  Result := False;
  if FCall.Tid = 0 then Exit;
  Ran := FCallRuns;
  Done := not Ran or (FPending and CallEnds(FPendingDE));
  if FPending and not Done then
  begin
    FTarget.ContinueEvent(FPendingDE.dwProcessId, FPendingDE.dwThreadId, LetGoStatus(FPendingDE));
    FPending := False;
  end;
  Start := GetTickCount;
  while not Done and (GetTickCount - Start < CallWait) do
  begin
    if not FTarget.WaitEvent(E, 100) then Continue;
    Track(E.DE);
    Done := CallEnds(E.DE);
    if not Done then
    begin
      FTarget.ContinueEvent(E.DE.dwProcessId, E.DE.dwThreadId, LetGoStatus(E.DE));
      FPending := False;
    end;
  end;
  Freeze;
  Result := Ran and FPending and (FPendingDE.dwDebugEventCode = EXCEPTION_DEBUG_EVENT) and CallEnds(FPendingDE);
  if not FPending then FTarget.SuspendThread(FCall.Tid);
  FTarget.SetContext(FCall.Tid, FCall.Ctx);
  { an x86 call's exception frame (an x64 call has none: TLB 0) }
  if FCall.TLB <> 0 then FTarget.WriteMem(FCall.TLB, FCall.SEH, 4);
  if not FPending then FTarget.ResumeThread(FCall.Tid);
  FCall.Tid := 0;
end;

procedure TRdSession.LetGo;
var
  I: Integer;
  B: Byte;
  Ids: TDbgIds;
  CallEnd, Frozen: Boolean;
  Status: Cardinal;
begin
  for I := 0 to High(FKeepAddr) do
    FTarget.WriteMem(FKeepAddr[I], FKeepData[I][1], Length(FKeepData[I]));
  { only where the debugger's int 3 still is: a byte the program changed since stays its own }
  for I := 0 to High(FCodeAddr) do
    if FTarget.ReadMem(FCodeAddr[I], B, 1) and (B = $CC) then FTarget.WriteCode(FCodeAddr[I], FCodeByte[I], 1);
  CallEnd := EndCall;
  Frozen := Freeze;
  for I := 0 to FSuspends.Count - 1 do FTarget.ResumeThread(Cardinal(FSuspends[I]));
  Ids := FTarget.ThreadIds;
  for I := 0 to High(Ids) do
    if Frozen then
      FTarget.ClearDebugState(Ids[I])
    else if FTarget.SuspendThread(Ids[I]) then
    begin
      FTarget.ClearDebugState(Ids[I]);
      FTarget.ResumeThread(Ids[I]);
    end;
  if FPending then
  begin
    if CallEnd then Status := DBG_CONTINUE else Status := LetGoStatus(FPendingDE);
    FTarget.ContinueEvent(FPendingDE.dwProcessId, FPendingDE.dwThreadId, Status);
  end;
  Ids := FTarget.ProcessIds;
  for I := 0 to High(Ids) do FTarget.DetachProcess(Ids[I]);
  Forget;
end;
function TRdSession.Serve(const Msg: TRdBytes; out Reply: TRdBytes): Boolean;
var
  R: IRdReader;
  W: IRdWriter;
  Op: Byte;
  Id, A, B, C, Err: Cardinal;
  Addr: TDbgAddr;
  Ok, Spawned: Boolean;
  S1, S2, S3: TRdBytes;
  FileName, Error: string;
  W1, W2: WideString;
  E: TDbgEvent;
  Ctx: TDbgContext;
  Path: WideString;
  Size, Position: Int64;
begin
  R := RdReader(Msg);
  W := RdWriter;
  Op := R.Byte_;
  Id := R.Card;
  Ok := False;
  SetLastError(0);
  case Op of
    rdHello:
      begin
        Ok := True;
        W.Txt(ComputerName).Txt(WindowsDescription);
      end;
    rdStart:
      begin
        W1 := R.WStr;
        W2 := R.WStr;
        S3 := R.Str;
        A := R.Card;
        Spawned := R.Bool;
        Forget;
        Ok := FTarget.StartProcess(W1, W2, S3, Integer(A), Spawned, B, C, Error);
        if Ok then
        begin
          W.Card(B).Card(C);
          FAgent.Log('Started ' + {$IFDEF UNICODE}W1{$ELSE}WideToCodePage(W1, CP_ACP){$ENDIF});
          FAgent.SetState(asDebugging);
        end
        else
          W.Txt(Error);
      end;
    rdAttach:
      begin
        A := R.Card;
        Forget;
        Ok := FTarget.AttachProcess(A, Error);
        if Ok then
        begin
          FAgent.Log(Format('Attached to process %d', [A]));
          FAgent.SetState(asDebugging);
        end
        else
          W.Txt(Error);
      end;
    rdWaitEvent:
      begin
        Ok := True;
        if FTarget.WaitEvent(E, R.Card) then
        begin
          Track(E.DE);
          RdWriteEvent(W.Bool(True), E);
        end
        else
          W.Bool(False);
      end;
    rdContinue:
      begin
        A := R.Card;
        B := R.Card;
        C := R.Card;
        Ok := FTarget.ContinueEvent(A, B, C);
        FPending := False;
        if FCall.Tid <> 0 then FCallRuns := True;
      end;
    rdProcessEnded:
      begin
        Ok := FTarget.ProcessEnded(A);
        W.Card(A);
      end;
    rdDetach:
      begin
        A := R.Card;
        FTarget.DetachProcess(A);
        Ok := True;
      end;
    rdEndDebugging:
      begin
        FTarget.EndDebugging;
        Forget;
        Ok := True;
        FAgent.Log('The session ended');
        FAgent.SetState(asConnected);
      end;
    rdRelease:
      begin
        FTarget.ReleaseProcess;
        Forget;
        Ok := True;
      end;
    rdReadMem:
      begin
        Addr := R.Int64_;
        B := R.Card;
        if B <= MaxRead then
        begin
          SetLength(S1, B);
          Ok := (B > 0) and FTarget.ReadMem(Addr, S1[1], B);
          if Ok then W.Str(S1);
        end;
      end;
    rdWriteMem:
      begin
        Addr := R.Int64_;
        S1 := R.Str;
        Ok := FTarget.WriteMem(Addr, PAnsiChar(S1)^, Length(S1));
      end;
    rdWriteCode:
      begin
        Addr := R.Int64_;
        S1 := R.Str;
        RememberCode(Addr, Length(S1));
        Ok := FTarget.WriteCode(Addr, PAnsiChar(S1)^, Length(S1));
      end;
    rdAllocCode:
      begin
        S1 := R.Str;
        Addr := FTarget.AllocCode(PAnsiChar(S1)^, Length(S1));
        Ok := Addr <> 0;
        W.Int64_(Addr);
      end;
    rdGetContext:
      begin
        A := R.Card;
        RdReadContext(R, Ctx);
        Ok := FTarget.GetContext(A, Ctx);
        RdWriteContext(W, Ctx);
      end;
    rdSetContext:
      begin
        A := R.Card;
        RdReadContext(R, Ctx);
        Ok := FTarget.SetContext(A, Ctx);
      end;
    rdSuspend:
      begin
        A := R.Card;
        Ok := FTarget.SuspendThread(A);
        if Ok then FSuspends.Add(Pointer(A));
      end;
    rdResume:
      begin
        A := R.Card;
        Ok := FTarget.ResumeThread(A);
        if Ok then FSuspends.Remove(Pointer(A));
      end;
    rdBreakIn:
      Ok := FTarget.BreakIn;
    rdTerminate:
      begin
        FTarget.Terminate;
        Ok := True;
      end;
    rdHandleFile:
      begin
        Ok := FTarget.HandleFile(R.Card, Path, Size, Position);
        if Ok then W.WStr(Path).Int64_(Size).Int64_(Position);
      end;
    rdProcessImage:
      begin
        Path := FTarget.ProcessImage(R.Card);
        Ok := Path <> '';
        W.WStr(Path);
      end;
    rdListProcesses:
      begin
        RdWriteProcesses(W, FTarget.ListProcesses);
        Ok := True;
      end;
    rdKeepOnDetach:
      begin
        Addr := R.Int64_;
        S1 := R.Str;
        B := Length(FKeepAddr);
        SetLength(FKeepAddr, B + 1);
        SetLength(FKeepData, B + 1);
        FKeepAddr[B] := Addr;
        FKeepData[B] := S1;
        Ok := True;
      end;
    rdKeepCall:
      begin
        RdReadCall(R, FCall);
        FCallRuns := False;
        Ok := True;
      end;
    rdFileInfo:
      begin
        FileName := UsablePath(R.WStr);
        Ok := True;
        try
          if FileExistsU(FileName) then
          begin
            S2 := ReadFileU(FileName);
            W.Bool(True).Int64_(Length(S2)).Card(BytesHash(Pointer(S2), Length(S2)));
          end
          else
            W.Bool(False).Int64_(0).Card(0);
        except
          on E: Exception do
          begin
            Ok := False;
            W.Txt(E.Message);
          end;
        end;
      end;
    rdPutFile:
      begin
        FileName := UsablePath(R.WStr);
        S2 := R.Str;
        try
          if not ForceDirectoriesU(ExtractFileDir(FileName)) then RaiseLastOSError;
          WriteFileU(FileName, S2);
          Ok := True;
          FAgent.Log(Format('Received %s (%d KB)', [ExtractFileName(FileName), (Length(S2) + 1023) div 1024]));
        except
          on E: Exception do W.Txt(E.Message);
        end;
      end;
    rdProfStart:
      begin
        W1 := R.WStr;
        W2 := R.WStr;
        S3 := R.Str;
        A := R.Card;
        B := R.Card;
        FreeAndNil(FSampler);
        {$IFDEF CPUX64}
        FSampler := TRdSampler.StartProgram(W1, W2, S3, Integer(A), Integer(B), Error);
        Ok := FSampler <> nil;
        if Ok then
        begin
          W.Card(TRdSampler(FSampler).ProcessId);
          FAgent.Log('Profiling ' + W1);
        end
        else
          W.Txt(Error);
        {$ELSE}
        W.Txt('This agent samples no programs: the profiler of a 64-bit program needs D6RemoteDebugger64.exe.');
        {$ENDIF}
      end;
    rdProfTake:
      {$IFDEF CPUX64}
      if FSampler <> nil then
      begin
        TRdSampler(FSampler).Take(W);
        Ok := True;
      end;
      {$ELSE}
      ;
      {$ENDIF}
    rdProfRead:
      begin
        {$IFDEF CPUX64}
        Addr := R.Int64_;
        B := R.Card;
        if (FSampler <> nil) and (B > 0) and (B <= MaxRead) then
        begin
          SetLength(S1, B);
          Ok := TRdSampler(FSampler).ReadProgram(Addr, S1[1], B);
          if Ok then W.Str(S1);
        end;
        {$ENDIF}
      end;
    rdProfStop:
      {$IFDEF CPUX64}
      if FSampler <> nil then
      begin
        TRdSampler(FSampler).Stop;
        Ok := True;
      end;
      {$ELSE}
      ;
      {$ENDIF}
  else
    raise ERdProto.CreateFmt('unknown operation %d', [Op]);
  end;
  Err := GetLastError;
  Reply := RdWriter.Card(Id).Bool(Ok).Card(Err).Bool(FTarget.HasProcess).Text + W.Text;
  Result := True;
end;

procedure TRdSession.Execute;
var
  Msg, Reply: TRdBytes;
  Peer, Error: string;
begin
  try
    Peer := FChannel.Peer;
    FChannel.SetReceiveTimeout(HandshakeTimeout);
    if not FChannel.HandshakeAgent(False, Error) then
    begin
      FAgent.Log(Format('Refused %s: %s', [Peer, Error]));
      Exit;
    end;
    FChannel.SetReceiveTimeout(0);
    RdKeepAlive(FChannel.Socket);
    FAgent.Log('Connected: ' + Peer);
    FAgent.SetState(asConnected, Peer);
    FTarget := TDbgLocalTarget.Create;
    try
      try
        while FChannel.Receive(Msg) do
          if not Serve(Msg, Reply) or not FChannel.Send(Reply) then Break;
      except
        on E: Exception do FAgent.Log(Format('Error with %s: %s', [Peer, E.Message]));
      end;
      if Debugging then
      begin
        LetGo;
        FAgent.Log('The connection was lost: the program runs on without the debugger');
      end;
      FTarget.ReleaseProcess;
      FTarget.EndDebugging;
    finally
      { a program being profiled runs on without the sampler }
      FreeAndNil(FSampler);
      FreeAndNil(FTarget);
    end;
    FAgent.Log('Disconnected: ' + Peer);
    if FAgent.FListen <> INVALID_SOCKET then FAgent.SetState(asListening);
  finally
    FChannel.Close;
    FDone := True;
  end;
end;

end.
