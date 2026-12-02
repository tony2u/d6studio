{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdProfSampler;

{ D6 Studio's profiler - the sampler: a running 32-bit program sampled from outside, without the
  debugger.

  A thread of its own does rounds, one every Interval milliseconds (a high-resolution waitable timer:
  Windows 11 ignores the 1 ms timer resolution - timeBeginPeriod - of a process whose windows cannot be
  seen; without one, timeBeginPeriod): each thread of the program that used the processor since the round before (its cycle
  count moved by ActiveCycles at least) is suspended for a moment, its registers read and its stack
  walked as the debugger walks a stopped thread's (TDbgProcessView.WalkFrames), then it runs on. A
  thread that waits is not counted: the profile is of processor time. The threshold is above what
  the suspension itself costs a waiting thread - it wakes to be suspended -, which would otherwise
  make every waiting thread look busy at the next round.

  The frames' addresses are named at once, while the program still runs - its export names are read
  from its memory -, each address once (the innermost frame's at the instruction, a caller's at its
  call): a routine and line of the debug information (the program's own TD32 information, kept apart
  by the IDE; its map file else), the nearest export of a package or system DLL, else the module.
  The stacks of such places go into a profile (SdProfile) - TakeProfile gives a copy at any time.

  Modules and threads are read again every 200 ms, and when a frame lay outside every known module - not
  sooner than 50 ms after the last time (the reading of the system's threads takes milliseconds) -, and at
  every round until Windows lists them a first time: a program just started runs its own code within
  milliseconds, and a stack walked without the modules is cut at its first frame. A stack
  with such an address is held, its addresses kept, until the modules are read again: it is named and
  added when modules came, and holds '(unknown)' when the list was complete without them - code outside
  every module. So the samples of a program's first milliseconds, before Windows lists its modules
  (ERROR_PARTIAL_COPY while its loader maps them), are named by the modules that come; what is held when
  the sampling ends is added as it is. A list that names no module - a process ending - removes none.
  The code of each module is copied when it is first seen: the walk checks return addresses
  against their calls there, without a read of the program's memory each time. }

interface

uses
  Windows, SysUtils, Classes, SdDbgTD32, SdDbgModules, SdDbgTarget, SdProfile, SdHash;

const
  ProfileMaxDepth = 256;       // frames of a stack at most
  ActiveCycles = 50000;        // a thread that used fewer processor cycles since the round before waited

type
  { a sample whose stack had an address outside every module the program had listed: the addresses,
    innermost first (a caller's at its call) }
  TSdHeldStack = record
    Thread: Integer;
    Addrs: array of Cardinal;
  end;

  { a reading of the program's modules: it failed (the loader's list not ready, ERROR_PARTIAL_COPY), it
    added modules, or the list held nothing new }
  TSdModuleRead = (mrFailed, mrAdded, mrSame);

  TSdSampler = class(TDbgProcessView)
  private
    FProcess: THandle;
    FPid: Cardinal;
    FExeName: string;
    FInterval: Integer;
    FWorker: TThread;
    FStopEvent: THandle;
    FThreads: TList;                   // TSampledThread
    FCodeLo, FCodeHi: array of Cardinal;   // the modules' code copied (ModuleAdded), under the lock
    FCode: array of string;
    FDataLock: TRTLCriticalSection;
    FProfile: TSdProfile;              // under FDataLock
    FAddrs: TInterner;                 // the addresses met (4 bytes each) -> their numbers
    FAddrValue: array of Cardinal;     // a number's address
    FAddrPlace: array of Integer;      // ... its place in FProfile, -1 not named (yet)
    FUnknown: Boolean;                 // a frame lay outside every known module
    FProvisional: array of Integer;    // the addresses named '(unknown)': named again when modules come
    FUnknownPlace: Integer;            // the place '(unknown)' in FProfile, -1 not made yet
    FListed: Boolean;                  // Windows has listed the program's modules once
    FHeld: array of TSdHeldStack;      // stacks with an address not placed yet (under FDataLock)
    FHeldCount: Integer;
    FRefreshed: Cardinal;              // GetTickCount of the last reading of the modules and threads
    FEnded: Boolean;                   // the program ended
    FFreq, FStart, FLast: Int64;       // QueryPerformanceCounter's
    procedure Run;
    procedure RefreshThreads;
    function RefreshModules: TSdModuleRead;
    procedure AddStack(Thread: Integer; const Addrs: array of Cardinal);
    procedure PlaceHeld(Final: Boolean);
    procedure SampleThread(T: TObject);
    function PlaceOfAddr(Addr: Cardinal): Integer;
    function UnknownPlace: Integer;
  protected
    function ReadMemRaw(Addr: Cardinal; var Buf; Size: Integer): Boolean; override;
    procedure ModuleAdded(M: TDbgModule); override;
    procedure ModuleRemoving(M: TDbgModule); override;
  public
    { Process: a handle with PROCESS_QUERY_INFORMATION, PROCESS_VM_READ and SYNCHRONIZE (the caller
      keeps it); SourceDirs: where the sources are looked for }
    constructor Create(Process: THandle; ProcessId: Cardinal; const ExeName: string; SourceDirs: TStrings;
      IntervalMs: Integer = 1);
    destructor Destroy; override;
    function ReadCode(Addr: Cardinal; var Buf; Size: Integer): Boolean; override;
    procedure Start;
    { the sampling ends - the program runs on - and the sampler's thread with it }
    procedure Stop;
    { the sampler's thread runs: the program runs and Stop was not called }
    function Sampling: Boolean;
    { the program ended (the sampling with it) }
    property ProgramEnded: Boolean read FEnded;
    { a copy of the profile so far, its header filled (ExeName, Started, Duration, Interval, Rounds) }
    function TakeProfile: TSdProfile;
    function SampleCount: Integer;
    function Seconds: Double;
  end;

implementation

uses
  TlHelp32, MMSystem, WindowsEx, SdFileNames;

type
  TSampledThread = class
  public
    Id: Cardinal;
    Handle: THandle;
    TLB: Cardinal;
    Cycles: Int64;
    Index: Integer;              // the profile's thread
    Seen: Boolean;
  end;

  TSamplerWorker = class(TThread)
  private
    FOwner: TSdSampler;
  protected
    procedure Execute; override;
  end;

  TThreadBasicInformation = record
    ExitStatus: Longint;
    TebBaseAddress: Pointer;
    UniqueProcess, UniqueThread: Cardinal;
    AffinityMask: Cardinal;
    Priority, BasePriority: Longint;
  end;

const
  CREATE_WAITABLE_TIMER_HIGH_RESOLUTION = $00000002;

var
  CreateWaitableTimerExW: function(Attributes: Pointer; Name: PWideChar; Flags, Access: Cardinal): THandle; stdcall;
  NtQueryInformationThread: function(Thread: THandle; InfoClass: Integer; Info: Pointer; Len: Cardinal;
    RetLen: PCardinal): Longint; stdcall;

{ the thread's information block (its stack's top is there), 0 unknown }
function ThreadTLB(H: THandle): Cardinal;
var
  TBI: TThreadBasicInformation;
begin
  Result := 0;
  if not Assigned(NtQueryInformationThread) then
    @NtQueryInformationThread := GetProcAddress(GetModuleHandle('ntdll.dll'), 'NtQueryInformationThread');
  if not Assigned(NtQueryInformationThread) then Exit;
  FillChar(TBI, SizeOf(TBI), 0);
  if NtQueryInformationThread(H, 0, @TBI, SizeOf(TBI), nil) = 0 then Result := Cardinal(TBI.TebBaseAddress);
end;

{ TSamplerWorker }

procedure TSamplerWorker.Execute;
begin
  try
    FOwner.Run;
  except
    // the sampling ends; what it gathered stays
  end;
end;

{ TSdSampler }

constructor TSdSampler.Create(Process: THandle; ProcessId: Cardinal; const ExeName: string; SourceDirs: TStrings;
  IntervalMs: Integer);
begin
  inherited Create;
  FProcess := Process;
  FPid := ProcessId;
  FExeName := ExeName;
  if IntervalMs < 1 then IntervalMs := 1;
  FInterval := IntervalMs;
  if SourceDirs <> nil then FSrcDirs.Assign(SourceDirs);
  FThreads := TList.Create;
  InitializeCriticalSection(FDataLock);
  FProfile := TSdProfile.Create;
  FProfile.ExeName := ExeName;
  FProfile.Started := Now;
  FAddrs := TInterner.Create(4096);
  FUnknownPlace := -1;
  FStopEvent := CreateEvent(nil, True, False, nil);
  QueryPerformanceFrequency(FFreq);
end;

destructor TSdSampler.Destroy;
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
  CloseHandle(FStopEvent);
  FAddrs.Free;
  FProfile.Free;
  DeleteCriticalSection(FDataLock);
  inherited Destroy;
end;

procedure TSdSampler.Start;
var
  W: TSamplerWorker;
begin
  if FWorker <> nil then Exit;
  QueryPerformanceCounter(FStart);
  FLast := FStart;
  W := TSamplerWorker.Create(True);
  W.FOwner := Self;
  W.FreeOnTerminate := False;
  FWorker := W;
  W.Resume;
end;

procedure TSdSampler.Stop;
begin
  if FWorker = nil then Exit;
  SetEvent(FStopEvent);
  FWorker.WaitFor;
  FreeAndNil(FWorker);
end;

function TSdSampler.Sampling: Boolean;
begin
  Result := (FWorker <> nil) and (WaitForSingleObject(FWorker.Handle, 0) = WAIT_TIMEOUT);
end;

function TSdSampler.Seconds: Double;
begin
  if FFreq = 0 then Result := 0 else Result := (FLast - FStart) / FFreq;
end;

function TSdSampler.SampleCount: Integer;
begin
  EnterCriticalSection(FDataLock);
  try
    Result := FProfile.Samples;
  finally
    LeaveCriticalSection(FDataLock);
  end;
end;

function TSdSampler.TakeProfile: TSdProfile;
begin
  Result := TSdProfile.Create;
  EnterCriticalSection(FDataLock);
  try
    FProfile.Duration := Seconds;
    if FProfile.Rounds > 0 then FProfile.Interval := 1000 * FProfile.Duration / FProfile.Rounds;
    Result.Assign(FProfile);
  finally
    LeaveCriticalSection(FDataLock);
  end;
end;

{ memory }

function TSdSampler.ReadMemRaw(Addr: Cardinal; var Buf; Size: Integer): Boolean;
begin
  Result := ReadProcessBytes(FProcess, Addr, Buf, Size);
end;

function TSdSampler.ReadCode(Addr: Cardinal; var Buf; Size: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  Lock;
  try
    for I := 0 to High(FCodeLo) do
      if (Addr >= FCodeLo[I]) and (Addr + Cardinal(Size) <= FCodeHi[I]) and (Addr + Cardinal(Size) > Addr) then
      begin
        Move(FCode[I][Addr - FCodeLo[I] + 1], Buf, Size);
        Result := True;
        Exit;
      end;
  finally
    Unlock;
  end;
  Result := ReadMemRaw(Addr, Buf, Size);
end;

procedure TSdSampler.ModuleAdded(M: TDbgModule);
var
  I, N: Integer;
  Data: string;
begin
  { the addresses no module held may be this one's }
  for I := 0 to High(FProvisional) do FAddrPlace[FProvisional[I]] := -1;
  FProvisional := nil;
  for I := 0 to M.ExecCount - 1 do
  begin
    SetLength(Data, M.ExecHi[I] - M.ExecLo[I]);
    if (Data = '') or not ReadMemRaw(M.ExecLo[I], Data[1], Length(Data)) then Continue;
    N := Length(FCodeLo);
    SetLength(FCodeLo, N + 1);
    SetLength(FCodeHi, N + 1);
    SetLength(FCode, N + 1);
    FCodeLo[N] := M.ExecLo[I];
    FCodeHi[N] := M.ExecHi[I];
    FCode[N] := Data;
  end;
end;

procedure TSdSampler.ModuleRemoving(M: TDbgModule);
var
  I, K: Integer;
begin
  K := 0;
  for I := 0 to High(FCodeLo) do
    if (FCodeLo[I] < M.Base) or (FCodeLo[I] >= M.Base + M.Size) then
    begin
      FCodeLo[K] := FCodeLo[I];
      FCodeHi[K] := FCodeHi[I];
      FCode[K] := FCode[I];
      Inc(K);
    end;
  SetLength(FCodeLo, K);
  SetLength(FCodeHi, K);
  SetLength(FCode, K);
  { its addresses are named again: another module may come there }
  for I := 0 to FAddrs.Count - 1 do
    if (FAddrValue[I] >= M.Base) and (FAddrValue[I] - M.Base < M.Size) then FAddrPlace[I] := -1;
end;

{ the program's threads and modules }

procedure TSdSampler.RefreshThreads;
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
        EnterCriticalSection(FDataLock);
        try
          T.Index := FProfile.AddThread(T.Id);
        finally
          LeaveCriticalSection(FDataLock);
        end;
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

function TSdSampler.RefreshModules: TSdModuleRead;
var
  Snap: THandle;
  ME: TModuleEntry32W;
  Seen: TList;
  I, Attempt: Integer;
  Path: string;
  Info: TTD32Info;
  M: TDbgModule;
begin
  Result := mrFailed;
  { the loader may be changing the list: ERROR_BAD_LENGTH, try again }
  for Attempt := 1 to 5 do
  begin
    Snap := CreateToolhelp32Snapshot(TH32CS_SNAPMODULE, FPid);
    if (Snap <> INVALID_HANDLE_VALUE) or (GetLastError <> ERROR_BAD_LENGTH) then Break;
  end;
  if Snap = INVALID_HANDLE_VALUE then Exit;
  Seen := TList.Create;
  try
    FillChar(ME, SizeOf(ME), 0);
    ME.dwSize := SizeOf(ME);
    if Module32FirstW(Snap, ME) then
    begin
      Result := mrSame;
      repeat
        Seen.Add(ME.modBaseAddr);
        if ModuleByBase(Cardinal(ME.modBaseAddr)) <> nil then Continue;
        Path := UsablePath(ME.szExePath);
        Info := DebugInfoOf(Path, SameText(ExpandFileName(Path), ExpandFileName(FExeName)));
        AddModule(Cardinal(ME.modBaseAddr), Path, Info, True);
        Result := mrAdded;
      until not Module32NextW(Snap, ME);
    end;
  finally
    CloseHandle(Snap);
    { a list without a module is not of a running program (its start, its end): it removes none }
    if Seen.Count > 0 then
      for I := FModules.Count - 1 downto 0 do
      begin
        M := TDbgModule(FModules[I]);
        if Seen.IndexOf(Pointer(M.Base)) < 0 then RemoveModule(M.Base);
      end;
    Seen.Free;
  end;
end;

{ naming the addresses }

function TSdSampler.UnknownPlace: Integer;
begin
  if FUnknownPlace < 0 then FUnknownPlace := FProfile.AddPlace(FProfile.AddRoutine('(unknown)', '', '', 0), '', 0);
  Result := FUnknownPlace;
end;

{ a sample's stack into the profile (under FDataLock), or held while one of its addresses is outside every
  module listed }
procedure TSdSampler.AddStack(Thread: Integer; const Addrs: array of Cardinal);
var
  Places: array of Integer;
  I: Integer;
  Unplaced: Boolean;
begin
  SetLength(Places, Length(Addrs));
  Unplaced := False;
  for I := 0 to High(Addrs) do
  begin
    Places[I] := PlaceOfAddr(Addrs[I]);
    if Places[I] = FUnknownPlace then Unplaced := True;
  end;
  if not Unplaced then
  begin
    FProfile.AddStack(Thread, Places, 1);
    Exit;
  end;
  if FHeldCount >= Length(FHeld) then SetLength(FHeld, FHeldCount * 2 + 64);
  FHeld[FHeldCount].Thread := Thread;
  SetLength(FHeld[FHeldCount].Addrs, Length(Addrs));
  for I := 0 to High(Addrs) do FHeld[FHeldCount].Addrs[I] := Addrs[I];
  Inc(FHeldCount);
end;

{ the held stacks placed again after a reading of the modules: those whose addresses are all placed now -
  every one when Final - go into the profile, the others wait for the next reading }
procedure TSdSampler.PlaceHeld(Final: Boolean);
var
  Places: array of Integer;
  I, K, N: Integer;
  Unplaced: Boolean;
begin
  EnterCriticalSection(FDataLock);
  try
    N := 0;
    for I := 0 to FHeldCount - 1 do
    begin
      SetLength(Places, Length(FHeld[I].Addrs));
      Unplaced := False;
      for K := 0 to High(Places) do
      begin
        Places[K] := PlaceOfAddr(FHeld[I].Addrs[K]);
        if Places[K] = FUnknownPlace then Unplaced := True;
      end;
      if Unplaced and not Final then
      begin
        FHeld[N] := FHeld[I];
        Inc(N);
      end
      else
        FProfile.AddStack(FHeld[I].Thread, Places, 1);
    end;
    for I := N to FHeldCount - 1 do FHeld[I].Addrs := nil;
    FHeldCount := N;
  finally
    LeaveCriticalSection(FDataLock);
  end;
end;

{ Addr's place in the profile (under FDataLock) }
function TSdSampler.PlaceOfAddr(Addr: Cardinal): Integer;
var
  Key: string;
  Id, R, Known: Integer;
  P, S: TDbgPlace;
  Name, RFile: string;
  RLine: Integer;
begin
  SetLength(Key, 4);
  Move(Addr, Key[1], 4);
  Known := FAddrs.Count;
  Id := FAddrs.Id(Key);
  if Id >= Length(FAddrPlace) then
  begin
    SetLength(FAddrPlace, Id * 2 + 1024);
    SetLength(FAddrValue, Length(FAddrPlace));
  end;
  if Id >= Known then
  begin
    FAddrValue[Id] := Addr;
    FAddrPlace[Id] := -1;
  end;
  Result := FAddrPlace[Id];
  if Result >= 0 then Exit;
  if not PlaceOf(Addr, P) then
  begin
    FUnknown := True;
    Result := UnknownPlace;
    FAddrPlace[Id] := Result;
    SetLength(FProvisional, Length(FProvisional) + 1);
    FProvisional[High(FProvisional)] := Id;
    Exit;
  end;
  Name := P.Routine;
  if Name = '' then Name := '(' + P.ModuleName + ')';
  RFile := '';
  RLine := 0;
  R := FProfile.FindRoutine(Name, P.ModuleName);
  if R < 0 then
  begin
    { the routine's first line, where its view opens it }
    if (P.Start <> 0) and not P.Exported and PlaceOf(P.Start, S) then
    begin
      RFile := S.FileName;
      RLine := S.Line;
    end;
    R := FProfile.AddRoutine(Name, P.ModuleName, RFile, RLine);
  end;
  Result := FProfile.AddPlace(R, P.FileName, P.Line);
  FAddrPlace[Id] := Result;
end;

{ sampling }

procedure TSdSampler.SampleThread(T: TObject);
var
  Th: TSampledThread;
  Cycles: Int64;
  Busy: Boolean;
  Ctx: TContext;
  Fx: TFrameExArray;
  Addrs: array of Cardinal;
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
  if SuspendThread(Th.Handle) = $FFFFFFFF then Exit;
  try
    FillChar(Ctx, SizeOf(Ctx), 0);
    Ctx.ContextFlags := CONTEXT_CONTROL or CONTEXT_INTEGER;
    if not GetThreadContext(Th.Handle, Ctx) then Exit;
    Fx := WalkFrames(Th.TLB, Ctx.Eip, Ctx.Ebp, Ctx.Esp, ProfileMaxDepth);
  finally
    ResumeThread(Th.Handle);
  end;
  if Length(Fx) = 0 then Exit;
  SetLength(Addrs, Length(Fx));
  for I := 0 to High(Fx) do
  begin
    { a caller's frame at its call, not at the instruction after it (the line of the call) }
    Addrs[I] := Fx[I].Addr;
    if I > 0 then Dec(Addrs[I]);
  end;
  EnterCriticalSection(FDataLock);
  try
    AddStack(Th.Index, Addrs);
  finally
    LeaveCriticalSection(FDataLock);
  end;
end;

procedure TSdSampler.Run;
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
    FListed := RefreshModules <> mrFailed;
    RefreshThreads;
    FRefreshed := GetTickCount;
    NextRefresh := FRefreshed + 200;
    Handles[0] := FStopEvent;
    Handles[1] := FProcess;
    Handles[2] := Timer;
    if Timer <> 0 then Count := 3 else Count := 2;
    repeat
      for I := 0 to FThreads.Count - 1 do SampleThread(FThreads[I]);
      EnterCriticalSection(FDataLock);
      try
        FProfile.Rounds := FProfile.Rounds + 1;
        QueryPerformanceCounter(FLast);
      finally
        LeaveCriticalSection(FDataLock);
      end;
      if not FListed then
      begin
        { a program just started: its modules as soon as Windows lists them }
        Read := RefreshModules;
        FListed := Read <> mrFailed;
        if FListed then PlaceHeld(Read = mrSame);
      end
      else if (FUnknown and (GetTickCount - FRefreshed >= 50)) or (Integer(GetTickCount - NextRefresh) >= 0) then
      begin
        FUnknown := False;
        case RefreshModules of
          mrAdded: PlaceHeld(False);
          mrSame: PlaceHeld(True);
        end;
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
    PlaceHeld(True);
  finally
    if Timer <> 0 then CloseHandle(Timer) else timeEndPeriod(1);
  end;
end;

end.
