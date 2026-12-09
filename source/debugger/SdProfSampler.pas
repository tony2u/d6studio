{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdProfSampler;

{ D6 Studio's profiler - the sampler: a running program sampled from outside, without the debugger. A 32-bit program
  is sampled here (TSdSampler: the rounds of SdSampleLoop, its stacks walked as the debugger walks a stopped thread's,
  TDbgProcessView.WalkFrames); a 64-bit one by the 64-bit agent (SdRdSampler), which sends its stacks' addresses,
  its modules and threads in batches (TSdRemoteSampler).

  The frames' addresses are named at once, while the program still runs - its export names are read from its memory -,
  each address once (the innermost frame's at the instruction, a caller's at its call): a routine and line of the debug
  information (the program's own TD32 information, kept apart by the IDE; its map file else), the nearest export of a
  package or system DLL, else the module. The stacks of such places go into a profile (SdProfile) - TakeProfile gives a
  copy at any time.

  A stack with an address outside every module the program had listed is held, its addresses kept, until the modules
  are read again: it is named and added when modules came, and holds '(unknown)' when the list was complete without
  them - code outside every module. So the samples of a program's first milliseconds, before Windows lists its modules
  (ERROR_PARTIAL_COPY while its loader maps them), are named by the modules that come; what is held when the sampling
  ends is added as it is. A list that names no module - a process ending - removes none. The local sampler copies the
  code of each module when it is first seen: the walk checks return addresses against their calls there, without a
  read of the program's memory each time. }

interface

uses
  Windows, SysUtils, Classes, SdDbgTD32, SdDbgModules, SdDbgTarget, SdDbgRemote, SdProfile, SdHash, SdSampleLoop;

const
  ProfileMaxDepth = SdSampleLoop.ProfileMaxDepth;
  ActiveCycles = SdSampleLoop.ActiveCycles;

type
  { a sample whose stack had an address outside every module the program had listed: the addresses,
    innermost first (a caller's at its call) }
  TSdHeldStack = record
    Thread: Integer;
    Addrs: array of TDbgAddr;
  end;

  TSdModuleRead = SdSampleLoop.TSdModuleRead;

  { what both samplers share: the profile, the naming of the addresses, the held stacks }
  TSdSamplerBase = class(TDbgProcessView)
  private
    FAddrs: TInterner;                 // the addresses met (8 bytes each) -> their numbers
    FAddrValue: array of TDbgAddr;     // a number's address
    FAddrPlace: array of Integer;      // ... its place in FProfile, -1 not named (yet)
    FProvisional: array of Integer;    // the addresses named '(unknown)': named again when modules come
    FUnknownPlace: Integer;            // the place '(unknown)' in FProfile, -1 not made yet
    FHeld: array of TSdHeldStack;      // stacks with an address not placed yet (under FDataLock)
    FHeldCount: Integer;
    function PlaceOfAddr(Addr: TDbgAddr): Integer;
    function UnknownPlace: Integer;
  protected
    FExeName: string;
    FDataLock: TRTLCriticalSection;
    FProfile: TSdProfile;              // under FDataLock
    FUnknownAddr: Boolean;             // a frame lay outside every known module
    { a sample's stack into the profile (under FDataLock), or held while one of its addresses is outside every
      module listed }
    procedure AddStack(Thread: Integer; const Addrs: array of TDbgAddr);
    { the held stacks placed again after a reading of the modules: those whose addresses are all placed now - every one
      when Final - go into the profile, the others wait for the next reading }
    procedure PlaceHeld(Final: Boolean);
    { the profile's number of the thread Id (under FDataLock) }
    function AddThread(Id: Cardinal): Integer;
    { a reading of the modules: what it did to the held stacks }
    procedure ModulesRead(Read: TSdModuleRead);
    { a module the program's list names, with its debug information (the program's own when it is the EXE) }
    procedure AddListedModule(Base: TDbgAddr; const ListedPath: WideString);
    procedure ModuleAdded(M: TDbgModule); override;
    procedure ModuleRemoving(M: TDbgModule); override;
    function Elapsed: Double; virtual; abstract;
    function RoundCount: Integer; virtual; abstract;
  public
    constructor Create(const ExeName: string; SourceDirs: TStrings);
    destructor Destroy; override;
    procedure Start; virtual; abstract;
    { the sampling ends - the program runs on - and the sampler's thread with it }
    procedure Stop; virtual; abstract;
    { the sampler's thread runs: the program runs and Stop was not called }
    function Sampling: Boolean; virtual; abstract;
    { the program ended (the sampling with it) }
    function ProgramEnded: Boolean; virtual; abstract;
    { a copy of the profile so far, its header filled (ExeName, Started, Duration, Interval, Rounds) }
    function TakeProfile: TSdProfile;
    function SampleCount: Integer;
    function Seconds: Double;
  end;

  { a 32-bit program sampled here }
  TSdSampler = class(TSdSamplerBase)
  private
    FProcess: THandle;
    FLoop: TSdSampleLoop;
    FCodeLo, FCodeHi: array of TDbgAddr;   // the modules' code copied (ModuleAdded), under the lock
    FCode: array of string;
    function RefreshModules: TSdModuleRead;
  protected
    function ReadMemRaw(Addr: Cardinal; var Buf; Size: Integer): Boolean; override;
    procedure ModuleAdded(M: TDbgModule); override;
    procedure ModuleRemoving(M: TDbgModule); override;
    function Elapsed: Double; override;
    function RoundCount: Integer; override;
  public
    { Process: a handle with PROCESS_QUERY_INFORMATION, PROCESS_VM_READ and SYNCHRONIZE (the caller
      keeps it); SourceDirs: where the sources are looked for }
    constructor Create(Process: THandle; ProcessId: Cardinal; const ExeName: string; SourceDirs: TStrings;
      IntervalMs: Integer = 1);
    destructor Destroy; override;
    function ReadCode(Addr: Cardinal; var Buf; Size: Integer): Boolean; override;
    procedure Start; override;
    procedure Stop; override;
    function Sampling: Boolean; override;
    function ProgramEnded: Boolean; override;
  end;

  { a program sampled by an agent (the 64-bit one for a 64-bit program): its batches taken every 100 ms on a thread of
    the sampler's own, the program's memory read through the agent for the export names }
  TSdRemoteSampler = class(TSdSamplerBase)
  private
    FTarget: TDbgRemoteTarget;
    FWorker: TSdWorker;
    FTids: array of Cardinal;          // the agent's thread ids ...
    FTidIndex: array of Integer;       // ... and their numbers in the profile
    FEnded: Boolean;
    FRounds: Integer;                  // under FDataLock, as FSeconds
    FReads: Cardinal;                  // the agent's readings of the modules so far
    FSeconds: Double;
    procedure Run;
    function TakeBatch: Boolean;
    function ThreadIndex(Tid: Cardinal): Integer;
  protected
    function ReadMemRaw(Addr: Cardinal; var Buf; Size: Integer): Boolean; override;
    function Elapsed: Double; override;
    function RoundCount: Integer; override;
  public
    { Target: connected to the agent, which samples the program it started (TDbgRemoteTarget.ProfileStart); the
      sampler frees it }
    constructor Create(Target: TDbgRemoteTarget; const ExeName: string; SourceDirs: TStrings);
    destructor Destroy; override;
    function ReadMemAt(Addr: TDbgAddr; var Buf; Size: Integer): Boolean; override;
    procedure Start; override;
    procedure Stop; override;
    function Sampling: Boolean; override;
    function ProgramEnded: Boolean; override;
  end;

implementation

uses
  SdFileNames, SdRdProto;

type
  { the local sampler's rounds }
  TLocalLoop = class(TSdSampleLoop)
  private
    FOwner: TSdSampler;
  protected
    function RefreshModules: TSdModuleRead; override;
    procedure ModulesRead(Read: TSdModuleRead); override;
    procedure SamplingEnded; override;
    function ThreadAdded(Id: Cardinal): Integer; override;
    function WalkStack(const Ctx: TDbgContext; StackTop: TDbgAddr; Max: Integer): TDbgStackFrames; override;
    procedure AddSample(Thread: Integer; const Addrs: array of TDbgAddr); override;
  end;


{ ---------------------------------------------------------------- TSdSamplerBase }

constructor TSdSamplerBase.Create(const ExeName: string; SourceDirs: TStrings);
begin
  inherited Create;
  FExeName := ExeName;
  if SourceDirs <> nil then FSrcDirs.Assign(SourceDirs);
  InitializeCriticalSection(FDataLock);
  FProfile := TSdProfile.Create;
  FProfile.ExeName := ExeName;
  FProfile.Started := Now;
  FAddrs := TInterner.Create(4096);
  FUnknownPlace := -1;
end;

destructor TSdSamplerBase.Destroy;
begin
  FAddrs.Free;
  FProfile.Free;
  DeleteCriticalSection(FDataLock);
  inherited Destroy;
end;

function TSdSamplerBase.Seconds: Double;
begin
  Result := Elapsed;
end;

function TSdSamplerBase.SampleCount: Integer;
begin
  EnterCriticalSection(FDataLock);
  try
    Result := FProfile.Samples;
  finally
    LeaveCriticalSection(FDataLock);
  end;
end;

function TSdSamplerBase.TakeProfile: TSdProfile;
begin
  Result := TSdProfile.Create;
  EnterCriticalSection(FDataLock);
  try
    FProfile.Duration := Seconds;
    FProfile.Rounds := RoundCount;
    if FProfile.Rounds > 0 then FProfile.Interval := 1000 * FProfile.Duration / FProfile.Rounds;
    Result.Assign(FProfile);
  finally
    LeaveCriticalSection(FDataLock);
  end;
end;

function TSdSamplerBase.AddThread(Id: Cardinal): Integer;
begin
  Result := FProfile.AddThread(Id);
end;

procedure TSdSamplerBase.ModulesRead(Read: TSdModuleRead);
begin
  case Read of
    mrAdded: PlaceHeld(False);
    mrSame: PlaceHeld(True);
  end;
end;

procedure TSdSamplerBase.ModuleAdded(M: TDbgModule);
var
  I: Integer;
begin
  { the addresses no module held may be this one's }
  for I := 0 to High(FProvisional) do FAddrPlace[FProvisional[I]] := -1;
  FProvisional := nil;
end;

procedure TSdSamplerBase.ModuleRemoving(M: TDbgModule);
var
  I: Integer;
begin
  { its addresses are named again: another module may come there }
  for I := 0 to FAddrs.Count - 1 do
    if (FAddrValue[I] >= M.Base) and (FAddrValue[I] - M.Base < M.Size) then FAddrPlace[I] := -1;
end;

procedure TSdSamplerBase.AddListedModule(Base: TDbgAddr; const ListedPath: WideString);
var
  Path: string;
begin
  Path := UsablePath(ListedPath);
  AddModule(Base, Path, DebugInfoOf(Path, SameText(ExpandFileName(Path), ExpandFileName(FExeName))), True);
end;

function TSdSamplerBase.UnknownPlace: Integer;
begin
  if FUnknownPlace < 0 then FUnknownPlace := FProfile.AddPlace(FProfile.AddRoutine('(unknown)', '', '', 0), '', 0);
  Result := FUnknownPlace;
end;

procedure TSdSamplerBase.AddStack(Thread: Integer; const Addrs: array of TDbgAddr);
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

procedure TSdSamplerBase.PlaceHeld(Final: Boolean);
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
function TSdSamplerBase.PlaceOfAddr(Addr: TDbgAddr): Integer;
var
  Key: string;
  Id, R, Known: Integer;
  P, S: TDbgPlace;
  Name, RFile: string;
  RLine: Integer;
begin
  SetLength(Key, SizeOf(Addr));
  Move(Addr, Key[1], SizeOf(Addr));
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
    FUnknownAddr := True;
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

{ ---------------------------------------------------------------- TLocalLoop }

function TLocalLoop.RefreshModules: TSdModuleRead;
begin
  Result := FOwner.RefreshModules;
end;

procedure TLocalLoop.ModulesRead(Read: TSdModuleRead);
begin
  FOwner.ModulesRead(Read);
end;

procedure TLocalLoop.SamplingEnded;
begin
  FOwner.PlaceHeld(True);
end;

function TLocalLoop.ThreadAdded(Id: Cardinal): Integer;
begin
  EnterCriticalSection(FOwner.FDataLock);
  try
    Result := FOwner.AddThread(Id);
  finally
    LeaveCriticalSection(FOwner.FDataLock);
  end;
end;

function TLocalLoop.WalkStack(const Ctx: TDbgContext; StackTop: TDbgAddr; Max: Integer): TDbgStackFrames;
begin
  Result := FramesOf(FOwner.WalkFrames(Cardinal(StackTop), Cardinal(Ctx.Ip), Cardinal(Ctx.Fp), Cardinal(Ctx.Sp), Max));
end;

procedure TLocalLoop.AddSample(Thread: Integer; const Addrs: array of TDbgAddr);
begin
  EnterCriticalSection(FOwner.FDataLock);
  try
    FOwner.AddStack(Thread, Addrs);
    if FOwner.FUnknownAddr then
    begin
      FOwner.FUnknownAddr := False;
      FUnknown := True;
    end;
  finally
    LeaveCriticalSection(FOwner.FDataLock);
  end;
end;

{ ---------------------------------------------------------------- TSdSampler }

constructor TSdSampler.Create(Process: THandle; ProcessId: Cardinal; const ExeName: string; SourceDirs: TStrings;
  IntervalMs: Integer);
begin
  inherited Create(ExeName, SourceDirs);
  FProcess := Process;
  FLoop := TLocalLoop.Create(Process, ProcessId, IntervalMs);
  TLocalLoop(FLoop).FOwner := Self;
end;

destructor TSdSampler.Destroy;
begin
  FLoop.Free;
  inherited Destroy;
end;

procedure TSdSampler.Start;
begin
  FLoop.Start;
end;

procedure TSdSampler.Stop;
begin
  FLoop.Stop;
end;

function TSdSampler.Sampling: Boolean;
begin
  Result := FLoop.Sampling;
end;

function TSdSampler.ProgramEnded: Boolean;
begin
  Result := FLoop.ProgramEnded;
end;

function TSdSampler.Elapsed: Double;
begin
  Result := FLoop.Seconds;
end;

function TSdSampler.RoundCount: Integer;
begin
  Result := FLoop.Rounds;
end;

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
  inherited ModuleAdded(M);
  for I := 0 to M.ExecCount - 1 do
  begin
    SetLength(Data, M.ExecHi[I] - M.ExecLo[I]);
    if (Data = '') or not ReadMemRaw(Cardinal(M.ExecLo[I]), Data[1], Length(Data)) then Continue;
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
  inherited ModuleRemoving(M);
end;

function TSdSampler.RefreshModules: TSdModuleRead;
var
  List: TSdModuleEntries;
  I: Integer;
  M: TDbgModule;
begin
  Result := mrFailed;
  if not SnapModules(FLoop.ProcessId, List) then Exit;
  Result := mrSame;
  for I := 0 to High(List) do
  begin
    if ModuleByBase(List[I].Base) <> nil then Continue;
    AddListedModule(List[I].Base, List[I].Path);
    Result := mrAdded;
  end;
  { a list without a module is not of a running program (its start, its end): it removes none }
  if Length(List) > 0 then
    for I := FModules.Count - 1 downto 0 do
    begin
      M := TDbgModule(FModules[I]);
      if not ModuleListed(List, M.Base) then RemoveModule(M.Base);
    end;
end;

{ ---------------------------------------------------------------- TSdRemoteSampler }

constructor TSdRemoteSampler.Create(Target: TDbgRemoteTarget; const ExeName: string; SourceDirs: TStrings);
begin
  inherited Create(ExeName, SourceDirs);
  FTarget := Target;
  FWorker := TSdWorker.Create(Run);
end;

destructor TSdRemoteSampler.Destroy;
begin
  FWorker.Free;
  { the agent's session ends with the connection: its sampler goes, the program runs on }
  FTarget.Free;
  inherited Destroy;
end;

procedure TSdRemoteSampler.Start;
begin
  FWorker.Start;
end;

procedure TSdRemoteSampler.Stop;
begin
  FWorker.Stop;
end;

function TSdRemoteSampler.Sampling: Boolean;
begin
  Result := FWorker.Running;
end;

function TSdRemoteSampler.ProgramEnded: Boolean;
begin
  Result := FEnded;
end;

function TSdRemoteSampler.Elapsed: Double;
begin
  EnterCriticalSection(FDataLock);
  try
    Result := FSeconds;
  finally
    LeaveCriticalSection(FDataLock);
  end;
end;

function TSdRemoteSampler.RoundCount: Integer;
begin
  EnterCriticalSection(FDataLock);
  try
    Result := FRounds;
  finally
    LeaveCriticalSection(FDataLock);
  end;
end;

function TSdRemoteSampler.ReadMemRaw(Addr: Cardinal; var Buf; Size: Integer): Boolean;
begin
  Result := ReadMemAt(Addr, Buf, Size);
end;

function TSdRemoteSampler.ReadMemAt(Addr: TDbgAddr; var Buf; Size: Integer): Boolean;
begin
  Result := FTarget.ProfileRead(Addr, Buf, Size);
end;

function TSdRemoteSampler.ThreadIndex(Tid: Cardinal): Integer;
var
  I, N: Integer;
begin
  for I := 0 to High(FTids) do
    if FTids[I] = Tid then
    begin
      Result := FTidIndex[I];
      Exit;
    end;
  N := Length(FTids);
  SetLength(FTids, N + 1);
  SetLength(FTidIndex, N + 1);
  FTids[N] := Tid;
  EnterCriticalSection(FDataLock);
  try
    FTidIndex[N] := AddThread(Tid);
  finally
    LeaveCriticalSection(FDataLock);
  end;
  Result := FTidIndex[N];
end;

{ a batch of the agent's: its modules first (the stacks are named by them), then the threads and stacks; False when the
  agent could not be asked }
function TSdRemoteSampler.TakeBatch: Boolean;
var
  B: TDbgProfileBatch;
  I: Integer;
  Read: TSdModuleRead;
begin
  Result := FTarget.ProfileTake(B);
  if not Result then Exit;
  Read := mrSame;
  for I := 0 to High(B.Gone) do RemoveModule(B.Gone[I]);
  { the stacks are named by the modules of the same batch: they come before them }
  for I := 0 to High(B.Modules) do
    if ModuleByBase(B.Modules[I].Base) = nil then
    begin
      AddListedModule(B.Modules[I].Base, B.Modules[I].Path);
      Read := mrAdded;
    end;
  for I := 0 to High(B.Threads) do ThreadIndex(B.Threads[I]);
  EnterCriticalSection(FDataLock);
  try
    for I := 0 to High(B.Stacks) do AddStack(ThreadIndex(B.Stacks[I].Tid), B.Stacks[I].Addrs);
    FRounds := B.Rounds;
    FSeconds := B.Seconds;
  finally
    LeaveCriticalSection(FDataLock);
  end;
  { the agent read the modules again since the batch before: the held stacks are named by what came - by none, those
    outside every module are '(unknown)' }
  if B.Reads <> FReads then
  begin
    FReads := B.Reads;
    ModulesRead(Read);
  end;
  if B.Ended then FEnded := True;
end;

procedure TSdRemoteSampler.Run;
var
  Ok: Boolean;
begin
  repeat
    Ok := TakeBatch;
  until not Ok or FEnded or (WaitForSingleObject(FWorker.StopEvent, 100) = WAIT_OBJECT_0);
  { the sampling ends there too - the program runs on -; what came meanwhile }
  if Ok and not FEnded then
  begin
    FTarget.ProfileStop;
    TakeBatch;
  end;
  PlaceHeld(True);
end;

end.
