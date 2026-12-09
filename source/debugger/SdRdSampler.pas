{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdRdSampler;

{ D6 Studio's remote debugger agent - the profiler's sampler of a 64-bit program (the 64-bit agent's; D6 Studio samples
  a 32-bit program itself, SdProfSampler).

  The agent starts the program (rdProfStart) - suspended, then let run once the sampling runs, so its first
  milliseconds are sampled too - and samples it with SdSampleLoop's rounds: a thread's stack unwound by the program's
  unwind data (SdDbgTarget.UnwindX64), its module bases and function tables kept here, the pages of the modules' images
  it reads kept too (a sample reads the same function tables and unwind codes again and again). What it gathers -
  the modules that came and went, the threads that came, the stacks as addresses - waits for D6 Studio's next
  rdProfTake (Take), which names them from its own debug information. The program's memory is read for D6 Studio
  (ReadProgram: the export names). Stop ends the sampling; the program runs on. }

interface

uses
  Windows, SysUtils, Classes, SdDbgTarget, SdRdProto, SdSampleLoop;

type
  TRdSampler = class(TSdSampleLoop)
  private
    FMainThread: THandle;
    FLock: TRTLCriticalSection;        // FBatch, FReads
    FBatch: TDbgProfileBatch;          // what waits for the next Take
    FReads: Cardinal;
    FModBase: array of TDbgAddr;       // the program's modules (the loop's thread only) ...
    FModSize: array of Cardinal;
    FModTable: array of TDbgUnwindTable;   // ... and their function tables
    FPageAddr: array of TDbgAddr;      // the image pages read: a direct-mapped cache by the page's number
    FPageData: array of TRdBytes;
    function ModuleIndex(Addr: TDbgAddr): Integer;
    function ReadMem(Addr: TDbgAddr; var Buf; Size: Integer): Boolean;
    function ModuleOf(Addr: TDbgAddr; out Base: TDbgAddr; out Table: PDbgUnwindTable): Boolean;
  protected
    function RefreshModules: TSdModuleRead; override;
    function ThreadAdded(Id: Cardinal): Integer; override;
    function WalkStack(const Ctx: TDbgContext; StackTop: TDbgAddr; Max: Integer): TDbgStackFrames; override;
    procedure AddSample(Thread: Integer; const Addrs: array of TDbgAddr); override;
  public
    { the program started - as TDbgLocalTarget.StartProcess starts one, without the debugger - and its sampling begun;
      nil with Error when it cannot be started }
    class function StartProgram(const CmdLine, WorkDir: WideString; const Environment: TDbgBytes; ShowCmd,
      IntervalMs: Integer; out Error: string): TRdSampler;
    destructor Destroy; override;
    { what was gathered since the last Take, written as RdWriteBatch writes it }
    procedure Take(const W: IRdWriter);
    { Size bytes of the program's memory at Addr }
    function ReadProgram(Addr: TDbgAddr; var Buf; Size: Integer): Boolean;
  end;

implementation

const
  PageSize = 4096;
  CachePages = 1024;
  CREATE_BREAKAWAY_FROM_JOB = $01000000;

class function TRdSampler.StartProgram(const CmdLine, WorkDir: WideString; const Environment: TDbgBytes; ShowCmd,
  IntervalMs: Integer; out Error: string): TRdSampler;
var
  PI: TProcessInformation;
begin
  Result := nil;
  { outside the agent's job, if it has one: the program runs on when the sampling ends and the agent with its IDE
    (a job that allows no breakaway refuses the flag: then inside it) }
  if not CreateProgram(CmdLine, WorkDir, Environment, ShowCmd, CREATE_SUSPENDED or CREATE_BREAKAWAY_FROM_JOB, PI,
    Error) and not CreateProgram(CmdLine, WorkDir, Environment, ShowCmd, CREATE_SUSPENDED, PI, Error) then Exit;
  Result := TRdSampler.Create(PI.hProcess, PI.dwProcessId, IntervalMs);
  InitializeCriticalSection(Result.FLock);
  Result.FMainThread := PI.hThread;
  SetLength(Result.FPageAddr, CachePages);
  SetLength(Result.FPageData, CachePages);
  Result.Start;
  Windows.ResumeThread(PI.hThread);
end;

destructor TRdSampler.Destroy;
var
  Process: THandle;
begin
  Stop;
  Process := FProcess;
  CloseHandle(FMainThread);
  DeleteCriticalSection(FLock);
  inherited Destroy;
  CloseHandle(Process);
end;

function TRdSampler.ModuleIndex(Addr: TDbgAddr): Integer;
begin
  Result := High(FModBase);
  while (Result >= 0) and not ((Addr >= FModBase[Result]) and (Addr - FModBase[Result] < FModSize[Result])) do
    Dec(Result);
end;

{ an image's bytes from the cache (a read within one page), the stack's and the rest from the program }
function TRdSampler.ReadMem(Addr: TDbgAddr; var Buf; Size: Integer): Boolean;
var
  Page: TDbgAddr;
  Slot: Integer;
begin
  Page := Addr and not TDbgAddr(PageSize - 1);
  if (Size <= 0) or (Addr + Size > Page + PageSize) or (ModuleIndex(Addr) < 0) then
  begin
    Result := ReadProcessBytes(FProcess, Addr, Buf, Size);
    Exit;
  end;
  Slot := Integer((Page shr 12) and (CachePages - 1));
  if (FPageAddr[Slot] <> Page) or (FPageData[Slot] = '') then
  begin
    SetLength(FPageData[Slot], PageSize div SizeOf(FPageData[Slot][1]));
    if not ReadProcessBytes(FProcess, Page, FPageData[Slot][1], PageSize) then
    begin
      FPageData[Slot] := '';
      Result := ReadProcessBytes(FProcess, Addr, Buf, Size);
      Exit;
    end;
    FPageAddr[Slot] := Page;
  end;
  Move(PByteArray(@FPageData[Slot][1])^[Integer(Addr - Page)], Buf, Size);
  Result := True;
end;

function TRdSampler.ModuleOf(Addr: TDbgAddr; out Base: TDbgAddr; out Table: PDbgUnwindTable): Boolean;
var
  I: Integer;
begin
  I := ModuleIndex(Addr);
  Result := I >= 0;
  if Result then
  begin
    Base := FModBase[I];
    Table := @FModTable[I];
  end
  else
  begin
    Base := 0;
    Table := nil;
    FUnknown := True;
  end;
end;

function TRdSampler.RefreshModules: TSdModuleRead;
var
  List: TSdModuleEntries;
  I, K, N: Integer;
  Seen: Boolean;
begin
  Result := mrFailed;
  if not SnapModules(FPid, List) then Exit;
  Result := mrSame;
  EnterCriticalSection(FLock);
  try
    Inc(FReads);
    { those that went (a list that names no module - a process ending - removes none) }
    if Length(List) > 0 then
      for I := High(FModBase) downto 0 do
      begin
        if ModuleListed(List, FModBase[I]) then Continue;
        N := Length(FBatch.Gone);
        SetLength(FBatch.Gone, N + 1);
        FBatch.Gone[N] := FModBase[I];
        for K := I to High(FModBase) - 1 do
        begin
          FModBase[K] := FModBase[K + 1];
          FModSize[K] := FModSize[K + 1];
          FModTable[K] := FModTable[K + 1];
        end;
        SetLength(FModBase, Length(FModBase) - 1);
        SetLength(FModSize, Length(FModBase));
        SetLength(FModTable, Length(FModBase));
        { another module may come at its pages }
        for K := 0 to CachePages - 1 do FPageData[K] := '';
      end;
    { those that came }
    for I := 0 to High(List) do
    begin
      Seen := False;
      for K := 0 to High(FModBase) do
        if FModBase[K] = List[I].Base then
        begin
          Seen := True;
          Break;
        end;
      if Seen then Continue;
      N := Length(FModBase);
      SetLength(FModBase, N + 1);
      SetLength(FModSize, N + 1);
      SetLength(FModTable, N + 1);
      FModBase[N] := List[I].Base;
      FModSize[N] := List[I].Size;
      FillChar(FModTable[N], SizeOf(FModTable[N]), 0);
      N := Length(FBatch.Modules);
      SetLength(FBatch.Modules, N + 1);
      FBatch.Modules[N].Base := List[I].Base;
      FBatch.Modules[N].Size := List[I].Size;
      FBatch.Modules[N].Path := List[I].Path;
      Result := mrAdded;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TRdSampler.ThreadAdded(Id: Cardinal): Integer;
var
  N: Integer;
begin
  EnterCriticalSection(FLock);
  try
    N := Length(FBatch.Threads);
    SetLength(FBatch.Threads, N + 1);
    FBatch.Threads[N] := Id;
  finally
    LeaveCriticalSection(FLock);
  end;
  Result := Integer(Id);
end;

function TRdSampler.WalkStack(const Ctx: TDbgContext; StackTop: TDbgAddr; Max: Integer): TDbgStackFrames;
begin
  Result := UnwindX64(Ctx, Max, ReadMem, ModuleOf);
end;

procedure TRdSampler.AddSample(Thread: Integer; const Addrs: array of TDbgAddr);
var
  N, I: Integer;
begin
  EnterCriticalSection(FLock);
  try
    N := FBatch.StackCount;
    if N >= Length(FBatch.Stacks) then SetLength(FBatch.Stacks, N * 2 + 256);
    FBatch.Stacks[N].Tid := Cardinal(Thread);
    SetLength(FBatch.Stacks[N].Addrs, Length(Addrs));
    for I := 0 to High(Addrs) do FBatch.Stacks[N].Addrs[I] := Addrs[I];
    FBatch.StackCount := N + 1;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TRdSampler.Take(const W: IRdWriter);
begin
  EnterCriticalSection(FLock);
  try
    FBatch.Ended := ProgramEnded;
    FBatch.Rounds := Rounds;
    FBatch.Reads := FReads;
    FBatch.Seconds := Seconds;
    RdWriteBatch(W, FBatch);
    FBatch.Modules := nil;
    FBatch.Gone := nil;
    FBatch.Threads := nil;
    FBatch.Stacks := nil;
    FBatch.StackCount := 0;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TRdSampler.ReadProgram(Addr: TDbgAddr; var Buf; Size: Integer): Boolean;
begin
  Result := ReadProcessBytes(FProcess, Addr, Buf, Size);
end;

end.
