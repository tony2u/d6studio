{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdSampleLoop;

{ D6 Studio's profiler - the rounds of a sampler, of either machine: D6 Studio's sampler of a 32-bit program
  (SdProfSampler) and the 64-bit agent's of a 64-bit one (SdRdSampler) run the same loop.

  A thread of its own does rounds, one every Interval milliseconds (a high-resolution waitable timer: Windows 11
  ignores the 1 ms timer resolution - timeBeginPeriod - of a process whose windows cannot be seen; without one,
  timeBeginPeriod): each thread of the program that used the processor since the round before (its cycle count moved by
  ActiveCycles at least) is suspended for a moment, its registers read and its stack walked (WalkStack: the sampler's),
  then it runs on. A thread that waits is not counted: the profile is of processor time. The threshold is above what
  the suspension itself costs a waiting thread - it wakes to be suspended -, which would otherwise make every waiting
  thread look busy at the next round. The frames' addresses go to AddSample, a caller's at its call (the line of the
  call), innermost first.

  Modules and threads are read again every 200 ms, and when a frame lay outside every known module (the sampler sets
  FUnknown) - not sooner than 50 ms after the last time (the reading of the system's threads takes milliseconds) -, and
  at every round until Windows lists them a first time: a program just started runs its own code within milliseconds,
  and a stack walked without the modules is cut at its first frame. }

interface

uses
  Windows, SysUtils, Classes, SdDbgTarget;

const
  ProfileMaxDepth = 256;       // frames of a stack at most
  ActiveCycles = 50000;        // a thread that used fewer processor cycles since the round before waited

type
  { a reading of the program's modules: it failed (the loader's list not ready, ERROR_PARTIAL_COPY), it added
    modules, or the list held nothing new }
  TSdModuleRead = (mrFailed, mrAdded, mrSame);

  { a module Windows lists for a process }
  TSdModuleEntry = record
    Base: TDbgAddr;
    Size: Cardinal;
    Path: WideString;
  end;
  TSdModuleEntries = array of TSdModuleEntry;

  { a thread of its own that runs a method until it returns; the method ends when StopEvent is set (Stop) }
  TSdWorker = class
  private
    FThread: TThread;
    FStopEvent: THandle;
    FRun: TThreadMethod;
  public
    constructor Create(Run: TThreadMethod);
    destructor Destroy; override;
    { the thread made and run (once until Stop) }
    procedure Start;
    { StopEvent set, the thread waited for and freed }
    procedure Stop;
    { Start was called and Stop not }
    function Started: Boolean;
    { the thread runs: Started, and its method did not return }
    function Running: Boolean;
    property StopEvent: THandle read FStopEvent;
  end;

  TSdSampleLoop = class
  private
    FWorker: TSdWorker;
    FThreads: TList;                   // TSampledThread
    FListed: Boolean;                  // Windows has listed the program's modules once
    FRefreshed: Cardinal;              // GetTickCount of the last reading of the modules and threads
    FEnded: Boolean;
    FLock: TRTLCriticalSection;        // FRounds, FLast
    FRounds: Integer;
    FFreq, FStart, FLast: Int64;       // QueryPerformanceCounter's
    procedure Run;
    procedure RefreshThreads;
    procedure SampleThread(T: TObject);
  protected
    FProcess: THandle;
    FPid: Cardinal;
    FInterval: Integer;
    FUnknown: Boolean;                 // a frame lay outside every known module: the modules are read again soon
    { the program's modules read again (on the loop's thread) }
    function RefreshModules: TSdModuleRead; virtual; abstract;
    { after a reading of the modules that did not fail }
    procedure ModulesRead(Read: TSdModuleRead); virtual;
    { the loop's last round is done: the sampling ended }
    procedure SamplingEnded; virtual;
    { a thread seen first: the number its samples go under }
    function ThreadAdded(Id: Cardinal): Integer; virtual; abstract;
    { the frames of a suspended thread's stack from its registers; StackTop: the top of its stack (its TEB's), 0
      unknown }
    function WalkStack(const Ctx: TDbgContext; StackTop: TDbgAddr; Max: Integer): TDbgStackFrames; virtual; abstract;
    { a sample: its frames' addresses, innermost first, a caller's at its call }
    procedure AddSample(Thread: Integer; const Addrs: array of TDbgAddr); virtual; abstract;
  public
    { Process: a handle with PROCESS_QUERY_INFORMATION, PROCESS_VM_READ and SYNCHRONIZE (the caller keeps it) }
    constructor Create(Process: THandle; ProcessId: Cardinal; IntervalMs: Integer);
    destructor Destroy; override;
    procedure Start;
    { the sampling ends - the program runs on - and the loop's thread with it }
    procedure Stop;
    { the loop's thread runs: the program runs and Stop was not called }
    function Sampling: Boolean;
    function Seconds: Double;
    function Rounds: Integer;
    { the program ended (the sampling with it) }
    property ProgramEnded: Boolean read FEnded;
    property ProcessId: Cardinal read FPid;
  end;

{ the modules Windows lists for the process Pid (the loader may be changing the list: tried again); False when there is
  no list (ERROR_PARTIAL_COPY while a starting program's loader maps them) }
function SnapModules(Pid: Cardinal; out List: TSdModuleEntries): Boolean;
{ List holds a module at Base }
function ModuleListed(const List: TSdModuleEntries; Base: TDbgAddr): Boolean;

implementation

uses
  TlHelp32, MMSystem, WindowsEx;

type
  TSampledThread = class
  public
    Id: Cardinal;
    Handle: THandle;
    TLB: TDbgAddr;
    Cycles: Int64;
    Index: Integer;              // the sampler's number of the thread
    Seen: Boolean;
  end;

  TWorkerThread = class(TThread)
  private
    FRun: TThreadMethod;
  protected
    procedure Execute; override;
  end;

  TThreadBasicInformation = record
    ExitStatus: Longint;
    TebBaseAddress: Pointer;
    UniqueProcess, UniqueThread: TDbgPtrUInt;
    AffinityMask: TDbgPtrUInt;
    Priority, BasePriority: Longint;
  end;

const
  CREATE_WAITABLE_TIMER_HIGH_RESOLUTION = $00000002;

var
  CreateWaitableTimerExW: function(Attributes: Pointer; Name: PWideChar; Flags, Access: Cardinal): THandle; stdcall;
  NtQueryInformationThread: function(Thread: THandle; InfoClass: Integer; Info: Pointer; Len: Cardinal;
    RetLen: PCardinal): Longint; stdcall;

{ the thread's information block (its stack's top is there), 0 unknown }
function ThreadTLB(H: THandle): TDbgAddr;
var
  TBI: TThreadBasicInformation;
begin
  Result := 0;
  if not Assigned(NtQueryInformationThread) then
    @NtQueryInformationThread := GetProcAddress(GetModuleHandle('ntdll.dll'), 'NtQueryInformationThread');
  if not Assigned(NtQueryInformationThread) then Exit;
  FillChar(TBI, SizeOf(TBI), 0);
  if NtQueryInformationThread(H, 0, @TBI, SizeOf(TBI), nil) = 0 then Result := TDbgPtrUInt(TBI.TebBaseAddress);
end;

function SnapModules(Pid: Cardinal; out List: TSdModuleEntries): Boolean;
var
  Snap: THandle;
  ME: TModuleEntry32W;
  Attempt, N: Integer;
begin
  List := nil;
  Result := False;
  { the loader may be changing the list: ERROR_BAD_LENGTH, try again }
  for Attempt := 1 to 5 do
  begin
    Snap := CreateToolhelp32Snapshot(TH32CS_SNAPMODULE, Pid);
    if (Snap <> INVALID_HANDLE_VALUE) or (GetLastError <> ERROR_BAD_LENGTH) then Break;
  end;
  if Snap = INVALID_HANDLE_VALUE then Exit;
  try
    FillChar(ME, SizeOf(ME), 0);
    ME.dwSize := SizeOf(ME);
    if not Module32FirstW(Snap, ME) then Exit;
    Result := True;
    N := 0;
    repeat
      SetLength(List, N + 1);
      List[N].Base := TDbgPtrUInt(ME.modBaseAddr);
      List[N].Size := ME.modBaseSize;
      List[N].Path := ME.szExePath;
      Inc(N);
    until not Module32NextW(Snap, ME);
  finally
    CloseHandle(Snap);
  end;
end;

function ModuleListed(const List: TSdModuleEntries; Base: TDbgAddr): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to High(List) do
    if List[I].Base = Base then Exit;
  Result := False;
end;

{ TWorkerThread }

procedure TWorkerThread.Execute;
begin
  try
    FRun;
  except
    // the work ends; what it gathered stays
  end;
end;

{ TSdWorker }

constructor TSdWorker.Create(Run: TThreadMethod);
begin
  inherited Create;
  FRun := Run;
  FStopEvent := CreateEvent(nil, True, False, nil);
end;

destructor TSdWorker.Destroy;
begin
  Stop;
  CloseHandle(FStopEvent);
  inherited Destroy;
end;

procedure TSdWorker.Start;
var
  W: TWorkerThread;
begin
  if FThread <> nil then Exit;
  ResetEvent(FStopEvent);
  W := TWorkerThread.Create(True);
  W.FRun := FRun;
  W.FreeOnTerminate := False;
  FThread := W;
  W.Resume;
end;

procedure TSdWorker.Stop;
begin
  if FThread = nil then Exit;
  SetEvent(FStopEvent);
  FThread.WaitFor;
  FreeAndNil(FThread);
end;

function TSdWorker.Started: Boolean;
begin
  Result := FThread <> nil;
end;

function TSdWorker.Running: Boolean;
begin
  Result := (FThread <> nil) and (WaitForSingleObject(FThread.Handle, 0) = WAIT_TIMEOUT);
end;

{ TSdSampleLoop }

constructor TSdSampleLoop.Create(Process: THandle; ProcessId: Cardinal; IntervalMs: Integer);
begin
  inherited Create;
  FProcess := Process;
  FPid := ProcessId;
  if IntervalMs < 1 then IntervalMs := 1;
  FInterval := IntervalMs;
  FThreads := TList.Create;
  InitializeCriticalSection(FLock);
  FWorker := TSdWorker.Create(Run);
  QueryPerformanceFrequency(FFreq);
end;

destructor TSdSampleLoop.Destroy;
var
  I: Integer;
begin
  Stop;
  for I := 0 to FThreads.Count - 1 do
  begin
    CloseHandle(TSampledThread(FThreads[I]).Handle);
    TObject(FThreads[I]).Free;
  end;
  FThreads.Free;
  FWorker.Free;
  DeleteCriticalSection(FLock);
  inherited Destroy;
end;

procedure TSdSampleLoop.ModulesRead(Read: TSdModuleRead);
begin
end;

procedure TSdSampleLoop.SamplingEnded;
begin
end;

procedure TSdSampleLoop.Start;
begin
  if FWorker.Started then Exit;
  QueryPerformanceCounter(FStart);
  FLast := FStart;
  FWorker.Start;
end;

procedure TSdSampleLoop.Stop;
begin
  FWorker.Stop;
end;

function TSdSampleLoop.Sampling: Boolean;
begin
  Result := FWorker.Running;
end;

function TSdSampleLoop.Seconds: Double;
begin
  EnterCriticalSection(FLock);
  try
    if FFreq = 0 then Result := 0 else Result := (FLast - FStart) / FFreq;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TSdSampleLoop.Rounds: Integer;
begin
  EnterCriticalSection(FLock);
  try
    Result := FRounds;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TSdSampleLoop.RefreshThreads;
var
  Snap: THandle;
  TE: TThreadEntry32;
  I: Integer;
  T: TSampledThread;
  Found: Boolean;
begin
  Snap := CreateToolhelp32Snapshot(TH32CS_SNAPTHREAD, 0);
  if Snap = INVALID_HANDLE_VALUE then Exit;
  try
    for I := 0 to FThreads.Count - 1 do TSampledThread(FThreads[I]).Seen := False;
    FillChar(TE, SizeOf(TE), 0);
    TE.dwSize := SizeOf(TE);
    if Thread32First(Snap, TE) then
      repeat
        if TE.th32OwnerProcessID <> FPid then Continue;
        Found := False;
        for I := 0 to FThreads.Count - 1 do
          if TSampledThread(FThreads[I]).Id = TE.th32ThreadID then
          begin
            TSampledThread(FThreads[I]).Seen := True;
            Found := True;
            Break;
          end;
        if Found then Continue;
        T := TSampledThread.Create;
        T.Id := TE.th32ThreadID;
        T.Handle := OpenThread(THREAD_SUSPEND_RESUME or THREAD_GET_CONTEXT or THREAD_QUERY_INFORMATION, False,
          TE.th32ThreadID);
        if T.Handle = 0 then
        begin
          T.Free;
          Continue;
        end;
        T.TLB := ThreadTLB(T.Handle);
        T.Seen := True;
        if not QueryThreadCycleTime(T.Handle, T.Cycles) then T.Cycles := 0;
        T.Index := ThreadAdded(T.Id);
        FThreads.Add(T);
      until not Thread32Next(Snap, TE);
  finally
    CloseHandle(Snap);
  end;
  for I := FThreads.Count - 1 downto 0 do
  begin
    T := TSampledThread(FThreads[I]);
    if T.Seen then Continue;
    CloseHandle(T.Handle);
    T.Free;
    FThreads.Delete(I);
  end;
end;

procedure TSdSampleLoop.SampleThread(T: TObject);
var
  Th: TSampledThread;
  Cycles: Int64;
  Busy: Boolean;
  Ctx: TDbgContext;
  Fx: TDbgStackFrames;
  Addrs: array of TDbgAddr;
  I: Integer;
begin
  Th := TSampledThread(T);
  { a thread that did not run since the round before: waiting, not counted. The count of every round: a waiting
    thread's wakes would add up over the rounds to look busy }
  if QueryThreadCycleTime(Th.Handle, Cycles) then
  begin
    Busy := Cycles - Th.Cycles >= ActiveCycles;
    Th.Cycles := Cycles;
    if not Busy then Exit;
  end;
  if Windows.SuspendThread(Th.Handle) = $FFFFFFFF then Exit;
  try
    FillChar(Ctx, SizeOf(Ctx), 0);
    Ctx.ContextFlags := CONTEXT_CONTROL or CONTEXT_INTEGER;
    if not ThreadContext(Th.Handle, Ctx) then Exit;
    Fx := WalkStack(Ctx, Th.TLB, ProfileMaxDepth);
  finally
    Windows.ResumeThread(Th.Handle);
  end;
  if Length(Fx) = 0 then Exit;
  SetLength(Addrs, Length(Fx));
  for I := 0 to High(Fx) do
  begin
    { a caller's frame at its call, not at the instruction after it (the line of the call) }
    Addrs[I] := Fx[I].Addr;
    if I > 0 then Dec(Addrs[I]);
  end;
  AddSample(Th.Index, Addrs);
end;

procedure TSdSampleLoop.Run;
var
  I: Integer;
  NextRefresh: Cardinal;
  Read: TSdModuleRead;
  Handles: array[0..2] of THandle;
  W, Wait, Count: Cardinal;
  Timer: THandle;
  Due: Int64;
begin
  if not Assigned(CreateWaitableTimerExW) then
    @CreateWaitableTimerExW := GetProcAddress(GetModuleHandle(kernel32), 'CreateWaitableTimerExW');
  Timer := 0;
  if Assigned(CreateWaitableTimerExW) then
    Timer := CreateWaitableTimerExW(nil, nil, CREATE_WAITABLE_TIMER_HIGH_RESOLUTION, TIMER_ALL_ACCESS);
  if Timer = 0 then timeBeginPeriod(1);
  try
    Read := RefreshModules;
    FListed := Read <> mrFailed;
    RefreshThreads;
    FRefreshed := GetTickCount;
    NextRefresh := FRefreshed + 200;
    Handles[0] := FWorker.StopEvent;
    Handles[1] := FProcess;
    Handles[2] := Timer;
    if Timer <> 0 then Count := 3 else Count := 2;
    repeat
      for I := 0 to FThreads.Count - 1 do SampleThread(FThreads[I]);
      EnterCriticalSection(FLock);
      try
        Inc(FRounds);
        QueryPerformanceCounter(FLast);
      finally
        LeaveCriticalSection(FLock);
      end;
      if not FListed then
      begin
        { a program just started: its modules as soon as Windows lists them }
        Read := RefreshModules;
        FListed := Read <> mrFailed;
        if FListed then ModulesRead(Read);
      end
      else if (FUnknown and (GetTickCount - FRefreshed >= 50)) or (Integer(GetTickCount - NextRefresh) >= 0) then
      begin
        FUnknown := False;
        Read := RefreshModules;
        if Read <> mrFailed then ModulesRead(Read);
        RefreshThreads;
        FRefreshed := GetTickCount;
        NextRefresh := FRefreshed + 200;
      end;
      Wait := FInterval;
      if Timer <> 0 then
      begin
        Due := -10000 * Int64(FInterval);      // relative, in 100 ns
        if SetWaitableTimer(Timer, Due, 0, nil, nil, False) then Wait := INFINITE;
      end;
      W := WaitForMultipleObjects(Count, @Handles, False, Wait);
      if W = WAIT_OBJECT_0 + 1 then FEnded := True;
    until (W <> WAIT_TIMEOUT) and (W <> WAIT_OBJECT_0 + 2);
    SamplingEnded;
  finally
    if Timer <> 0 then CloseHandle(Timer) else timeEndPeriod(1);
  end;
end;

end.
