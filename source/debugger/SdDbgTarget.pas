{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdDbgTarget;

{ D6 Studio debugger - the machine a program is debugged on.

  TDbgTarget is what the engine asks of the operating system: a program started or attached under
  the debugger, its debug events, its memory, its threads' registers, breaking into it, ending it
  and letting it go, the processes there are. The engine names processes and threads by their ids;
  the handles stay inside the target.

  TDbgLocalTarget is this machine, through the Win32 debug API. Windows gives a program's debug
  events only to the thread that started or attached it: StartProcess, AttachProcess, WaitEvent,
  ContinueEvent, DetachProcess and EndDebugging run on that thread (the engine's debug thread);
  the others may run on any thread. }

interface

uses
  Windows, SysUtils;

const
  { the exception codes of the debug events the debugger tells apart }
  EXC_BREAKPOINT        = $80000003;
  EXC_SINGLE_STEP       = $80000004;
  EXC_WX86_BREAKPOINT   = $4000001F;
  EXC_WX86_SINGLE_STEP  = $4000001E;
  EXC_ACCESS_VIOLATION  = $C0000005;
  EXC_THREAD_NAME       = $406D1388;
  EXC_CONTROL_C         = $40010005;
  EXC_CONTROL_BREAK     = $40010008;
  EXC_DBG_PRINT         = $40010006;
  EXC_DBG_PRINT_WIDE    = $4001000A;
  { STATUS_INVALID_EXCEPTION_HANDLER: with DEP Windows takes no exception handler outside a module }
  EXC_INVALID_HANDLER   = $C00001A5;

  cDelphiException    = $0EEDFADE;
  cDelphiReRaise      = $0EEDFADF;
  cDelphiExcept       = $0EEDFAE0;
  cDelphiFinally      = $0EEDFAE1;
  cDelphiTerminate    = $0EEDFAE2;
  cDelphiUnhandled    = $0EEDFAE3;
  cNonDelphiException = $0EEDFAE4;
  cDelphiExitFinally  = $0EEDFAE5;

  TRAP_FLAG = $100;

  { StartProcess's ShowCmd: no console at all - a console program's output goes nowhere }
  SHOW_NO_CONSOLE = -2;

type
  { a process of the machine (ListProcesses) }
  TDbgProcessEntry = record
    Pid: Cardinal;
    Name: string;          // the image's file name, as Toolhelp gives it
    Path: WideString;      // its full path; '' when it cannot be read
    Title: WideString;     // the caption of its main window (LocalProcesses: a window with a task bar button first, then a VCL program's main form, a dialog box, any visible one); '' none
    Is32Bit: Boolean;      // a 32-bit process, which the debugger can take (True when it cannot be opened)
    IsOwn: Boolean;        // the debugger's own process
    { not the user's own program: another session's, one of the Windows folder, one whose path
      cannot be read }
    IsSystem: Boolean;
  end;
  TDbgProcessList = array of TDbgProcessEntry;
  TDbgIds = array of Cardinal;

  { the processes of the machine at Host ('' this one) and a line about it - its name, its Windows, where it was
    reached -; False, with Error, when it cannot be reached }
  TDbgProcessLister = function(const Host: string; out List: TDbgProcessList; out About, Error: string): Boolean
    of object;

  { a debug event as the engine gets it: Windows' record - the target keeps its process and thread
    handles and has closed its file handles (the engine uses the ids) - with what they pointed to }
  TDbgEvent = record
    DE: TDebugEvent;
    FilePath: WideString;  // CREATE_PROCESS / LOAD_DLL: the image's file ('' unknown)
    Text: string;          // OUTPUT_DEBUG_STRING: its bytes as the program has them (UTF-16 with fUnicode)
  end;

  { a function of the program the debugger runs on one of its threads (the evaluator's call): where it ends and
    what the thread gets back then }
  TDbgCall = record
    Tid: Cardinal;         // the thread (0: no call)
    Ret, Handler: Cardinal;  // the call's ends: its return address, its exception frame's handler (int 3s)
    TLB, SEH: Cardinal;    // the thread's fs:[0] and what it held before the call
    Ctx: TContext;         // the thread's registers before the call
  end;

  TDbgTarget = class
  public
    { CmdLine started under the debugger with a console of its own: WorkDir its folder ('' the
      debugger's), Environment its block of this program's code page ('' the debugger's), ShowCmd its
      nCmdShow (-1 the default, SHOW_NO_CONSOLE); DebugSpawned: the processes it starts are debugged too and live on when
      the debugger ends. False: Error says why (and GetLastError is Windows' error) }
    function StartProcess(const CmdLine, WorkDir: WideString; const Environment: string; ShowCmd: Integer;
      DebugSpawned: Boolean; out Pid, Tid: Cardinal; out Error: string): Boolean; virtual; abstract;
    { the running process Pid under the debugger: it runs on when the debugger ends }
    function AttachProcess(Pid: Cardinal; out Error: string): Boolean; virtual; abstract;
    { the next debug event, waited for at most Timeout ms: False when none came }
    function WaitEvent(out E: TDbgEvent; Timeout: Cardinal): Boolean; virtual; abstract;
    function ContinueEvent(Pid, Tid, Status: Cardinal): Boolean; virtual; abstract;
    { the program's process has ended (its exit event may still come): ExitCode its exit code }
    function ProcessEnded(out ExitCode: Cardinal): Boolean; virtual; abstract;
    { the process Pid (the program or one it started) runs on without the debugger }
    procedure DetachProcess(Pid: Cardinal); virtual; abstract;
    { the session is over, on the thread that debugged it: what that thread kept of it goes }
    procedure EndDebugging; virtual; abstract;
    { the handles of the session's processes and threads go (any thread, no session running) }
    procedure ReleaseProcess; virtual; abstract;
    { the program's process can be reached (its memory, its threads) }
    function HasProcess: Boolean; virtual; abstract;
    { the program's memory: False when not all of it could be read or written }
    function ReadMem(Addr: Cardinal; var Buf; Size: Integer): Boolean; virtual; abstract;
    function WriteMem(Addr: Cardinal; const Buf; Size: Integer): Boolean; virtual; abstract;
    { Size bytes of code written - the page made writable for it and put back - and the processor
      told }
    function WriteCode(Addr: Cardinal; const Buf; Size: Integer): Boolean; virtual; abstract;
    { new memory in the program that can be run, Size bytes of Buf written to it: its address, 0 none }
    function AllocCode(const Buf; Size: Integer): Cardinal; virtual; abstract;
    { the registers of the program's thread Tid: Ctx.ContextFlags says which }
    function GetContext(Tid: Cardinal; var Ctx: TContext): Boolean; virtual; abstract;
    function SetContext(Tid: Cardinal; const Ctx: TContext): Boolean; virtual; abstract;
    function SuspendThread(Tid: Cardinal): Boolean; virtual; abstract;
    function ResumeThread(Tid: Cardinal): Boolean; virtual; abstract;
    { a thread of the system's breaks into the program: False when it could not be made }
    function BreakIn: Boolean; virtual; abstract;
    { the program ends (exit code 0); its exit event follows }
    procedure Terminate; virtual; abstract;
    { the file behind Handle, a handle of the program's: its path, its size, the program's position
      in it }
    function HandleFile(Handle: Cardinal; out Path: WideString; out Size, Position: Int64): Boolean;
      virtual; abstract;
    { the image file of the process Pid; '' when the process cannot be opened }
    function ProcessImage(Pid: Cardinal): WideString; virtual; abstract;
    function ListProcesses: TDbgProcessList; virtual; abstract;
    { Windows' handle of the program's thread Tid in this process (the Open Tools API's IOTAThread);
      0: none, or a thread of another machine }
    function ThreadHandle(Tid: Cardinal): THandle; virtual;
    { Size bytes the program gets back at Addr when the debugger goes away without letting it go
      itself (a remote debugger's lost connection): what the debugger wrote there for itself and must
      not stay (System.DebugHook). This machine's debugger never goes away so: nothing }
    procedure KeepOnDetach(Addr: Cardinal; const Buf; Size: Integer); virtual;
    { the call running now (Kept.Tid 0: none any more), for when the debugger goes away without letting the program
      go itself: the call is run to its end and its thread put back. This machine's debugger never goes away so:
      nothing }
    procedure KeepCallOnDetach(const Kept: TDbgCall); virtual;
    { thread Tid without what the debugger set in it - the trap flag, the debug registers -, as a
      program that runs on without the debugger needs it (Detach) }
    function ClearDebugState(Tid: Cardinal): Boolean;
    { another machine: the paths of its modules are not this one's files }
    function IsRemote: Boolean; virtual;
  end;

  TDbgLocalTarget = class(TDbgTarget)
  private
    FLock: TRTLCriticalSection;
    FPid: Cardinal;                  // the program's process (0: none yet)
    FProcess: THandle;               // ... its handle, ours
    FMainThread: THandle;            // the main thread's handle CreateProcess gave (ours)
    FPids, FProcs: TDbgIds;          // the processes the program started, their handles (ours)
    FTids, FThreads: TDbgIds;        // the threads, their handles (the system's)
    { the thread / process whose exit event is pending: its handle leaves with ContinueEvent }
    FGoneTid, FGonePid: Cardinal;
    function ProcessOf(Pid: Cardinal): THandle;
    function ThreadIndex(Tid: Cardinal): Integer;
    procedure AddThread(Tid: Cardinal; H: THandle);
    procedure DropThread(Tid: Cardinal);
    procedure DropChild(Pid: Cardinal);
    procedure TakeEvent(var E: TDbgEvent);
    function UseThread(Tid: Cardinal; out Opened: Boolean): THandle;
  public
    constructor Create;
    destructor Destroy; override;
    function StartProcess(const CmdLine, WorkDir: WideString; const Environment: string; ShowCmd: Integer;
      DebugSpawned: Boolean; out Pid, Tid: Cardinal; out Error: string): Boolean; override;
    function AttachProcess(Pid: Cardinal; out Error: string): Boolean; override;
    function WaitEvent(out E: TDbgEvent; Timeout: Cardinal): Boolean; override;
    function ContinueEvent(Pid, Tid, Status: Cardinal): Boolean; override;
    function ProcessEnded(out ExitCode: Cardinal): Boolean; override;
    procedure DetachProcess(Pid: Cardinal); override;
    procedure EndDebugging; override;
    procedure ReleaseProcess; override;
    function HasProcess: Boolean; override;
    function ReadMem(Addr: Cardinal; var Buf; Size: Integer): Boolean; override;
    function WriteMem(Addr: Cardinal; const Buf; Size: Integer): Boolean; override;
    function WriteCode(Addr: Cardinal; const Buf; Size: Integer): Boolean; override;
    function AllocCode(const Buf; Size: Integer): Cardinal; override;
    function GetContext(Tid: Cardinal; var Ctx: TContext): Boolean; override;
    function SetContext(Tid: Cardinal; const Ctx: TContext): Boolean; override;
    function SuspendThread(Tid: Cardinal): Boolean; override;
    function ResumeThread(Tid: Cardinal): Boolean; override;
    function BreakIn: Boolean; override;
    procedure Terminate; override;
    function HandleFile(Handle: Cardinal; out Path: WideString; out Size, Position: Int64): Boolean; override;
    function ProcessImage(Pid: Cardinal): WideString; override;
    function ListProcesses: TDbgProcessList; override;
    function ThreadHandle(Tid: Cardinal): THandle; override;
    { the processes debugged (the program first) and their threads, as their debug events named them }
    function ProcessIds: TDbgIds;
    function ThreadIds: TDbgIds;
  end;

type
  { a process as Windows' snapshot of the processes lists it }
  TSnapProcess = record
    Pid: Cardinal;
    Name: string;          // the image's file name
    Threads: Integer;
  end;
  TSnapProcesses = array of TSnapProcess;

{ the processes of this machine (TDbgLocalTarget.ListProcesses) }
function LocalProcesses: TDbgProcessList;
{ the processes of this machine as Windows' snapshot lists them (Toolhelp): none of them opened }
function SnapProcesses: TSnapProcesses;
{ a handle of the process Pid to query it (its image, bitness, times, memory, handles, I/O): the limited right of
  Windows Vista and later, else (Windows XP, which does not know it) what psapi needs. Rights: what else the caller
  needs (SYNCHRONIZE: to wait for the end). 0 when Windows refuses it }
function OpenToQuery(Pid: Cardinal; Rights: DWORD = 0): THandle;

{ Size bytes at Addr of the process Process (a handle with PROCESS_VM_READ): False when not all of them can be
  read - the reading of every view of another process here }
function ReadProcessBytes(Process: THandle; Addr: Cardinal; var Buf; Size: Integer): Boolean;

{ the path a file handle of this process stands for, as the user writes it ('' none) }
function PathOfHandle(H: THandle): WideString;

implementation

uses
  TlHelp32, WindowsEx;

var
  NtdllProcsLoaded: Boolean;
  { the debug object of a thread (ntdll; the kernel32 functions of the debugger are WindowsEx's,
    bound at run time there) }
  PDbgUiGetThreadDebugObject: function: THandle; stdcall;
  PDbgUiSetThreadDebugObject: procedure(H: THandle); stdcall;

procedure LoadNtdllProcs;
var
  K: HMODULE;
begin
  if NtdllProcsLoaded then Exit;
  K := GetModuleHandle('ntdll.dll');
  if K <> 0 then
  begin
    @PDbgUiGetThreadDebugObject := GetProcAddress(K, 'DbgUiGetThreadDebugObject');
    @PDbgUiSetThreadDebugObject := GetProcAddress(K, 'DbgUiSetThreadDebugObject');
  end;
  NtdllProcsLoaded := True;
end;

{ Every thread that debugs a process owns a debug object. It is not released when the thread
  ends, and it keeps the (dead) debuggee process objects alive - close it explicitly. }
procedure CloseThreadDebugObject;
var
  H: THandle;
begin
  if Assigned(PDbgUiGetThreadDebugObject) and Assigned(PDbgUiSetThreadDebugObject) then
  begin
    H := PDbgUiGetThreadDebugObject;
    if H <> 0 then
    begin
      PDbgUiSetThreadDebugObject(0);
      CloseHandle(H);
    end;
  end;
end;

{ the "\\?\" form of a path Windows gives, as the user writes it }
function UserPath(const W: WideString): WideString;
begin
  Result := W;
  if Copy(Result, 1, 8) = '\\?\UNC\' then
    Result := '\\' + Copy(Result, 9, MaxInt)
  else if Copy(Result, 1, 4) = '\\?\' then
    Delete(Result, 1, 4);
end;

function PathOfHandle(H: THandle): WideString;
var
  Buf: array[0..1023] of WideChar;
  N: DWORD;
begin
  Result := '';
  if (H = 0) or (H = INVALID_HANDLE_VALUE) then Exit;
  N := GetFinalPathNameByHandleW(H, Buf, Length(Buf) - 1, 0);
  if (N = 0) or (N >= DWORD(Length(Buf))) then Exit;
  Result := UserPath(PWideChar(@Buf));
end;

function ImageOf(H: THandle): WideString;
var
  Buf: array[0..1023] of WideChar;
  Size: DWORD;
begin
  Result := '';
  Size := Length(Buf);
  if QueryFullProcessImageNameW(H, 0, Buf, Size) then SetString(Result, Buf, Size);
end;

function OpenToQuery(Pid: Cardinal; Rights: DWORD = 0): THandle;
begin
  Result := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION or Rights, False, Pid);
  if Result = 0 then Result := OpenProcess(PROCESS_QUERY_INFORMATION or PROCESS_VM_READ or Rights, False, Pid);
end;

function SnapProcesses: TSnapProcesses;
var
  Snap: THandle;
  PE: TProcessEntry32;
  N: Integer;
begin
  Result := nil;
  Snap := CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  if Snap = INVALID_HANDLE_VALUE then Exit;
  try
    N := 0;
    PE.dwSize := SizeOf(PE);
    if Process32First(Snap, PE) then
    repeat
      if N = Length(Result) then SetLength(Result, N * 2 + 64);
      Result[N].Pid := PE.th32ProcessID;
      Result[N].Name := PE.szExeFile;
      Result[N].Threads := PE.cntThreads;
      Inc(N);
    until not Process32Next(Snap, PE);
    SetLength(Result, N);
  finally
    CloseHandle(Snap);
  end;
end;

function IsWow64(H: THandle): Boolean;
var
  W: BOOL;
begin
  W := False;
  Result := IsWow64Process(H, W) and W;
end;

function SessionOf(Pid: DWORD): DWORD;
begin
  if not ProcessIdToSessionId(Pid, Result) then Result := DWORD(-1);
end;

type
  { the caption of each process's main window: of its visible top-level windows with a caption the one of the best
    rank (TitleRank), the first in the Z order among equals }
  TTitleScan = record
    Pids: array of Cardinal;
    Ranks: array of Integer;
    Titles: array of WideString;
  end;
  PTitleScan = ^TTitleScan;

{ a visible window with an area: not the VCL's application window, which is 0 x 0 }
function IsRealWindow(Wnd: HWND): Boolean;
var
  R: TRect;
begin
  Result := (Wnd <> 0) and IsWindowVisible(Wnd) and GetWindowRect(Wnd, R) and (R.Right > R.Left) and
    (R.Bottom > R.Top);
end;

{ how well a visible window stands for its process, 0 best: 0 a window with a task bar button (WS_EX_APPWINDOW, or
  no owner and no WS_EX_TOOLWINDOW); 1 one with a minimize box whose owner is hidden or 0 x 0 - a VCL program's main
  form, owned by its application window as its dialog boxes are, which have no minimize box; 2 another window that is
  not a tool window (a dialog box); 3 any other (tool windows, the VCL's application window, captioned with the
  program's name) }
function TitleRank(Wnd: HWND): Integer;
var
  Ex: Longint;
  Owner: HWND;
begin
  Result := 3;
  if not IsRealWindow(Wnd) then Exit;
  Ex := GetWindowLong(Wnd, GWL_EXSTYLE);
  Owner := GetWindow(Wnd, GW_OWNER);
  if (Ex and WS_EX_APPWINDOW <> 0) or ((Owner = 0) and (Ex and WS_EX_TOOLWINDOW = 0)) then Result := 0
  else if Ex and WS_EX_TOOLWINDOW <> 0 then Result := 3
  else if (GetWindowLong(Wnd, GWL_STYLE) and WS_MINIMIZEBOX <> 0) and not IsRealWindow(Owner) then Result := 1
  else Result := 2;
end;

function ScanTitle(Wnd: HWND; Param: LPARAM): BOOL; stdcall;
const
  MaxTitle = 256;
var
  S: PTitleScan;
  Pid: DWORD;
  Buf: array[0..MaxTitle - 1] of WideChar;
  I, N, Rank: Integer;
begin
  Result := True;
  if not IsWindowVisible(Wnd) then Exit;
  N := GetWindowTextW(Wnd, Buf, MaxTitle);
  if N <= 0 then Exit;
  Pid := 0;
  GetWindowThreadProcessId(Wnd, @Pid);
  Rank := TitleRank(Wnd);
  S := PTitleScan(Param);
  I := 0;
  while (I < Length(S.Pids)) and (S.Pids[I] <> Pid) do Inc(I);
  if I = Length(S.Pids) then
  begin
    SetLength(S.Pids, I + 1);
    SetLength(S.Ranks, I + 1);
    SetLength(S.Titles, I + 1);
    S.Pids[I] := Pid;
  end
  else if S.Ranks[I] <= Rank then Exit;
  S.Ranks[I] := Rank;
  SetString(S.Titles[I], Buf, N);
end;

function LocalProcesses: TDbgProcessList;
var
  Scan: TTitleScan;
  I: Integer;
  H: THandle;
  Snap: TSnapProcesses;
  Buf: array[0..MAX_PATH] of Char;
  WinDir: WideString;
  OS64: Boolean;
  OwnSession: DWORD;
  N: Integer;
begin
  OS64 := IsWow64(GetCurrentProcess);
  OwnSession := SessionOf(GetCurrentProcessId);
  GetWindowsDirectory(Buf, SizeOf(Buf));
  WinDir := WideString(IncludeTrailingPathDelimiter(Buf));
  Snap := SnapProcesses;
  SetLength(Result, Length(Snap));
  for N := 0 to High(Snap) do
    with Result[N] do
    begin
      Pid := Snap[N].Pid;
      Name := Snap[N].Name;
      Path := '';
      Title := '';
      Is32Bit := True;
      IsOwn := Pid = GetCurrentProcessId;
      H := OpenToQuery(Pid);
      if H <> 0 then
      try
        Is32Bit := not OS64 or IsWow64(H);
        Path := ImageOf(H);
      finally
        CloseHandle(H);
      end;
      { Windows XP names the images of its first processes as the kernel does: '\??\C:\...',
        '\SystemRoot\...' }
      if Copy(Path, 1, 4) = '\??\' then Delete(Path, 1, 4)
      else if WideCompareText(Copy(Path, 1, 12), '\SystemRoot\') = 0 then
        Path := WinDir + Copy(Path, 13, MaxInt);
      IsSystem := (Path = '') or (SessionOf(Pid) <> OwnSession) or
        (WideCompareText(Copy(Path, 1, Length(WinDir)), WinDir) = 0);
    end;
  EnumWindows(@ScanTitle, LPARAM(@Scan));
  for N := 0 to High(Result) do
    for I := 0 to High(Scan.Pids) do
      if Scan.Pids[I] = Result[N].Pid then Result[N].Title := Scan.Titles[I];
end;

{ ---------------------------------------------------------------- TDbgTarget }

function TDbgTarget.ThreadHandle(Tid: Cardinal): THandle;
begin
  Result := 0;
end;

procedure TDbgTarget.KeepCallOnDetach(const Kept: TDbgCall);
begin
end;

procedure TDbgTarget.KeepOnDetach(Addr: Cardinal; const Buf; Size: Integer);
begin
end;

function TDbgTarget.IsRemote: Boolean;
begin
  Result := False;
end;

function TDbgTarget.ClearDebugState(Tid: Cardinal): Boolean;
var
  Ctx: TContext;
begin
  FillChar(Ctx, SizeOf(Ctx), 0);
  Ctx.ContextFlags := CONTEXT_CONTROL or CONTEXT_DEBUG_REGISTERS;
  Result := GetContext(Tid, Ctx);
  if not Result then Exit;
  Ctx.EFlags := Ctx.EFlags and not TRAP_FLAG;
  Ctx.Dr6 := 0;
  Ctx.Dr7 := 0;
  Result := SetContext(Tid, Ctx);
end;

{ ---------------------------------------------------------------- TDbgLocalTarget }

constructor TDbgLocalTarget.Create;
begin
  inherited Create;
  LoadNtdllProcs;
  InitializeCriticalSection(FLock);
end;

destructor TDbgLocalTarget.Destroy;
begin
  ReleaseProcess;
  DeleteCriticalSection(FLock);
  inherited Destroy;
end;

function TDbgLocalTarget.ProcessOf(Pid: Cardinal): THandle;
var
  I: Integer;
begin
  if Pid = FPid then
  begin
    Result := FProcess;
    Exit;
  end;
  Result := 0;
  EnterCriticalSection(FLock);
  try
    for I := 0 to High(FPids) do
      if FPids[I] = Pid then Result := FProcs[I];
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TDbgLocalTarget.ThreadIndex(Tid: Cardinal): Integer;
begin
  Result := High(FTids);
  while (Result >= 0) and (FTids[Result] <> Tid) do Dec(Result);
end;

procedure TDbgLocalTarget.AddThread(Tid: Cardinal; H: THandle);
var
  N: Integer;
begin
  EnterCriticalSection(FLock);
  try
    N := Length(FTids);
    SetLength(FTids, N + 1);
    SetLength(FThreads, N + 1);
    FTids[N] := Tid;
    FThreads[N] := H;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TDbgLocalTarget.DropThread(Tid: Cardinal);
var
  I, N: Integer;
begin
  EnterCriticalSection(FLock);
  try
    I := ThreadIndex(Tid);
    if I < 0 then Exit;
    N := High(FTids);
    FTids[I] := FTids[N];
    FThreads[I] := FThreads[N];
    SetLength(FTids, N);
    SetLength(FThreads, N);
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TDbgLocalTarget.DropChild(Pid: Cardinal);
var
  I, N: Integer;
begin
  EnterCriticalSection(FLock);
  try
    for I := 0 to High(FPids) do
      if FPids[I] = Pid then
      begin
        if FProcs[I] <> 0 then CloseHandle(FProcs[I]);
        N := High(FPids);
        FPids[I] := FPids[N];
        FProcs[I] := FProcs[N];
        SetLength(FPids, N);
        SetLength(FProcs, N);
        Exit;
      end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

{ the event's handles: the processes' duplicated (the event's belong to the system), the threads'
  kept, the files' read and closed; a debug string read from its process }
procedure TDbgLocalTarget.TakeEvent(var E: TDbgEvent);
var
  H: THandle;
  N: Integer;
  Len: Integer;
  Done: DWORD;
begin
  E.FilePath := '';
  E.Text := '';
  case E.DE.dwDebugEventCode of
    CREATE_PROCESS_DEBUG_EVENT:
      begin
        H := 0;
        if (E.DE.dwProcessId <> FPid) or (FProcess = 0) then
          DuplicateHandle(GetCurrentProcess, E.DE.CreateProcessInfo.hProcess, GetCurrentProcess, @H, 0, False,
            DUPLICATE_SAME_ACCESS);
        if E.DE.dwProcessId = FPid then
        begin
          if FProcess = 0 then FProcess := H;
        end
        else
        begin
          EnterCriticalSection(FLock);
          try
            N := Length(FPids);
            SetLength(FPids, N + 1);
            SetLength(FProcs, N + 1);
            FPids[N] := E.DE.dwProcessId;
            FProcs[N] := H;
          finally
            LeaveCriticalSection(FLock);
          end;
        end;
        AddThread(E.DE.dwThreadId, E.DE.CreateProcessInfo.hThread);
        if E.DE.CreateProcessInfo.hFile <> 0 then
        begin
          E.FilePath := PathOfHandle(E.DE.CreateProcessInfo.hFile);
          CloseHandle(E.DE.CreateProcessInfo.hFile);
          E.DE.CreateProcessInfo.hFile := 0;
        end;
        { Windows XP has no path of a file handle: the process's image }
        if E.FilePath = '' then E.FilePath := ImageOf(E.DE.CreateProcessInfo.hProcess);
      end;
    CREATE_THREAD_DEBUG_EVENT:
      AddThread(E.DE.dwThreadId, E.DE.CreateThread.hThread);
    EXIT_THREAD_DEBUG_EVENT:
      FGoneTid := E.DE.dwThreadId;
    EXIT_PROCESS_DEBUG_EVENT:
      if E.DE.dwProcessId <> FPid then FGonePid := E.DE.dwProcessId;
    LOAD_DLL_DEBUG_EVENT:
      if E.DE.LoadDll.hFile <> 0 then
      begin
        E.FilePath := PathOfHandle(E.DE.LoadDll.hFile);
        CloseHandle(E.DE.LoadDll.hFile);
        E.DE.LoadDll.hFile := 0;
      end;
    OUTPUT_DEBUG_STRING_EVENT:
      begin
        Len := E.DE.DebugString.nDebugStringLength;
        if E.DE.DebugString.fUnicode <> 0 then Len := Len * 2;
        if Len > 0 then
        begin
          SetLength(E.Text, Len);
          FillChar(E.Text[1], Len, 0);
          Done := 0;
          ReadProcessMemory(ProcessOf(E.DE.dwProcessId), E.DE.DebugString.lpDebugStringData, @E.Text[1], Len, Done);
        end;
      end;
  end;
end;

function TDbgLocalTarget.StartProcess(const CmdLine, WorkDir: WideString; const Environment: string; ShowCmd: Integer;
  DebugSpawned: Boolean; out Pid, Tid: Cardinal; out Error: string): Boolean;
var
  SI: TStartupInfo;
  PI: TProcessInformation;
  Cmd: WideString;
  PDir: PWideChar;
  PEnv: PChar;
  Flags, Err: DWORD;
begin
  Pid := 0;
  Tid := 0;
  Error := '';
  FillChar(SI, SizeOf(SI), 0);
  SI.cb := SizeOf(SI);
  Flags := CREATE_NEW_CONSOLE;
  if ShowCmd = SHOW_NO_CONSOLE then Flags := CREATE_NO_WINDOW
  else if ShowCmd >= 0 then
  begin
    SI.dwFlags := STARTF_USESHOWWINDOW;
    SI.wShowWindow := ShowCmd;
  end;
  { CreateProcessW may write into the command line: a copy of its own }
  Cmd := Copy(CmdLine, 1, MaxInt);
  if WorkDir = '' then PDir := nil else PDir := PWideChar(WorkDir);
  if Environment = '' then PEnv := nil else PEnv := PChar(Environment);
  { the processes the program starts: debugged as well, and live on when it ends (the end of the
    debug thread does not take them along) }
  if DebugSpawned then Flags := Flags or DEBUG_PROCESS else Flags := Flags or DEBUG_ONLY_THIS_PROCESS;
  Result := CreateProcessW(nil, PWideChar(Cmd), nil, nil, False, Flags, PEnv, PDir, SI, PI);
  if Result and DebugSpawned then DebugSetProcessKillOnExit(False);
  if not Result then
  begin
    Err := GetLastError;
    Error := SysErrorMessage(Err);
    SetLastError(Err);
    Exit;
  end;
  FProcess := PI.hProcess;
  FMainThread := PI.hThread;
  FPid := PI.dwProcessId;
  Pid := PI.dwProcessId;
  Tid := PI.dwThreadId;
end;

{ the process's handle comes with its CREATE_PROCESS event }
function TDbgLocalTarget.AttachProcess(Pid: Cardinal; out Error: string): Boolean;
begin
  Error := '';
  Result := DebugActiveProcess(Pid);
  if not Result then
  begin
    Error := SysErrorMessage(GetLastError);
    Exit;
  end;
  DebugSetProcessKillOnExit(False);
  FPid := Pid;
  FProcess := 0;
  FMainThread := 0;
end;

function TDbgLocalTarget.WaitEvent(out E: TDbgEvent; Timeout: Cardinal): Boolean;
begin
  E.FilePath := '';
  E.Text := '';
  Result := WaitForDebugEvent(E.DE, Timeout);
  if Result then TakeEvent(E);
end;

function TDbgLocalTarget.ContinueEvent(Pid, Tid, Status: Cardinal): Boolean;
var
  Err: DWORD;
begin
  Result := ContinueDebugEvent(Pid, Tid, Status);
  Err := GetLastError;
  if FGoneTid <> 0 then DropThread(FGoneTid);
  if FGonePid <> 0 then DropChild(FGonePid);
  FGoneTid := 0;
  FGonePid := 0;
  SetLastError(Err);
end;

function TDbgLocalTarget.ProcessEnded(out ExitCode: Cardinal): Boolean;
begin
  ExitCode := 0;
  Result := (FProcess <> 0) and (WaitForSingleObject(FProcess, 0) = WAIT_OBJECT_0);
  if Result then GetExitCodeProcess(FProcess, ExitCode);
end;

procedure TDbgLocalTarget.DetachProcess(Pid: Cardinal);
begin
  DebugActiveProcessStop(Pid);
end;

procedure TDbgLocalTarget.EndDebugging;
begin
  CloseThreadDebugObject;
end;

procedure TDbgLocalTarget.ReleaseProcess;
var
  I: Integer;
begin
  EnterCriticalSection(FLock);
  try
    for I := 0 to High(FProcs) do
      if FProcs[I] <> 0 then CloseHandle(FProcs[I]);
    FPids := nil;
    FProcs := nil;
    FTids := nil;
    FThreads := nil;
    FGoneTid := 0;
    FGonePid := 0;
    if FProcess <> 0 then CloseHandle(FProcess);
    if FMainThread <> 0 then CloseHandle(FMainThread);
    FProcess := 0;
    FMainThread := 0;
    FPid := 0;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TDbgLocalTarget.HasProcess: Boolean;
begin
  Result := FProcess <> 0;
end;

function ReadProcessBytes(Process: THandle; Addr: Cardinal; var Buf; Size: Integer): Boolean;
var
  N: DWORD;
begin
  Result := False;
  if (Process = 0) or (Size <= 0) then Exit;
  N := 0;
  Result := ReadProcessMemory(Process, Pointer(Addr), @Buf, Size, N) and (Integer(N) = Size);
end;

function TDbgLocalTarget.ReadMem(Addr: Cardinal; var Buf; Size: Integer): Boolean;
begin
  Result := ReadProcessBytes(FProcess, Addr, Buf, Size);
end;

function TDbgLocalTarget.WriteMem(Addr: Cardinal; const Buf; Size: Integer): Boolean;
var
  N: DWORD;
begin
  Result := False;
  if (FProcess = 0) or (Size <= 0) then Exit;
  N := 0;
  Result := WriteProcessMemory(FProcess, Pointer(Addr), @Buf, Size, N) and (Integer(N) = Size);
end;

function TDbgLocalTarget.WriteCode(Addr: Cardinal; const Buf; Size: Integer): Boolean;
var
  Old, Dummy: DWORD;
begin
  Result := False;
  if FProcess = 0 then Exit;
  Old := 0;
  if VirtualProtectEx(FProcess, Pointer(Addr), Size, PAGE_EXECUTE_READWRITE, Old) then
  begin
    Result := WriteMem(Addr, Buf, Size);
    VirtualProtectEx(FProcess, Pointer(Addr), Size, Old, Dummy);
  end
  else
    Result := WriteMem(Addr, Buf, Size);
  FlushInstructionCache(FProcess, Pointer(Addr), Size);
end;

function TDbgLocalTarget.AllocCode(const Buf; Size: Integer): Cardinal;
begin
  Result := 0;
  if FProcess = 0 then Exit;
  Result := Cardinal(VirtualAllocEx(FProcess, nil, 4096, MEM_COMMIT, PAGE_EXECUTE_READWRITE));
  if Result = 0 then Exit;
  if not WriteMem(Result, Buf, Size) then
  begin
    Result := 0;
    Exit;
  end;
  FlushInstructionCache(FProcess, Pointer(Result), Size);
end;

function OpenThread(DesiredAccess: DWORD; InheritHandle: BOOL; ThreadId: DWORD): THandle; stdcall;
  external kernel32 name 'OpenThread';

{ the handle of thread Tid for one call: the one its debug event gave, else one opened by its id (a thread that
  existed before the debugger came, which no event named); Opened: the caller closes it }
function TDbgLocalTarget.UseThread(Tid: Cardinal; out Opened: Boolean): THandle;
const
  THREAD_SUSPEND_RESUME = $0002;
  THREAD_GET_CONTEXT = $0008;
  THREAD_SET_CONTEXT = $0010;
begin
  Result := ThreadHandle(Tid);
  Opened := Result = 0;
  if Opened then
    Result := OpenThread(THREAD_SUSPEND_RESUME or THREAD_GET_CONTEXT or THREAD_SET_CONTEXT, False, Tid);
end;

function TDbgLocalTarget.GetContext(Tid: Cardinal; var Ctx: TContext): Boolean;
var
  H: THandle;
  Opened: Boolean;
begin
  H := UseThread(Tid, Opened);
  Result := (H <> 0) and Windows.GetThreadContext(H, Ctx);
  if Opened and (H <> 0) then CloseHandle(H);
end;

function TDbgLocalTarget.SetContext(Tid: Cardinal; const Ctx: TContext): Boolean;
var
  H: THandle;
  Opened: Boolean;
begin
  H := UseThread(Tid, Opened);
  Result := (H <> 0) and Windows.SetThreadContext(H, Ctx);
  if Opened and (H <> 0) then CloseHandle(H);
end;

function TDbgLocalTarget.SuspendThread(Tid: Cardinal): Boolean;
var
  H: THandle;
  Opened: Boolean;
begin
  H := UseThread(Tid, Opened);
  Result := (H <> 0) and (Windows.SuspendThread(H) <> $FFFFFFFF);
  if Opened and (H <> 0) then CloseHandle(H);
end;

function TDbgLocalTarget.ResumeThread(Tid: Cardinal): Boolean;
var
  H: THandle;
  Opened: Boolean;
begin
  H := UseThread(Tid, Opened);
  Result := (H <> 0) and (Windows.ResumeThread(H) <> $FFFFFFFF);
  if Opened and (H <> 0) then CloseHandle(H);
end;

function TDbgLocalTarget.BreakIn: Boolean;
begin
  Result := (FProcess <> 0) and DebugBreakProcess(FProcess);
end;

procedure TDbgLocalTarget.Terminate;
begin
  if FProcess <> 0 then TerminateProcess(FProcess, 0);
end;

{ the program's handle duplicated into the debugger: the same file object, so its position is the
  program's (read with SetFilePointer, not moved) }
function TDbgLocalTarget.HandleFile(Handle: Cardinal; out Path: WideString; out Size, Position: Int64): Boolean;
var
  H: THandle;
  Hi: Longint;
  Lo: DWORD;
begin
  Path := '';
  Size := 0;
  Position := 0;
  Result := False;
  if (Handle = 0) or (Handle = INVALID_HANDLE_VALUE) or (FProcess = 0) or
    not DuplicateHandle(FProcess, Handle, GetCurrentProcess, @H, 0, False, DUPLICATE_SAME_ACCESS) then
    Exit;
  try
    if GetFileType(H) <> FILE_TYPE_DISK then Exit;
    Path := PathOfHandle(H);
    if (Path = '') or not GetFileSizeEx(H, Size) then Exit;
    Hi := 0;
    Lo := SetFilePointer(H, 0, @Hi, FILE_CURRENT);
    if (Lo = $FFFFFFFF) and (GetLastError <> NO_ERROR) then Exit;    // INVALID_SET_FILE_POINTER
    Position := Int64(Hi) shl 32 or Lo;
    Result := True;
  finally
    CloseHandle(H);
  end;
end;

function TDbgLocalTarget.ProcessImage(Pid: Cardinal): WideString;
var
  H: THandle;
begin
  Result := '';
  H := OpenToQuery(Pid);
  if H = 0 then Exit;
  try
    Result := ImageOf(H);
  finally
    CloseHandle(H);
  end;
end;

function TDbgLocalTarget.ListProcesses: TDbgProcessList;
begin
  Result := LocalProcesses;
end;

function TDbgLocalTarget.ProcessIds: TDbgIds;
var
  I: Integer;
begin
  EnterCriticalSection(FLock);
  try
    Result := nil;
    if FPid <> 0 then
    begin
      SetLength(Result, 1 + Length(FPids));
      Result[0] := FPid;
      for I := 0 to High(FPids) do Result[I + 1] := FPids[I];
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TDbgLocalTarget.ThreadIds: TDbgIds;
begin
  EnterCriticalSection(FLock);
  try
    Result := Copy(FTids, 0, Length(FTids));
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TDbgLocalTarget.ThreadHandle(Tid: Cardinal): THandle;
var
  I: Integer;
begin
  EnterCriticalSection(FLock);
  try
    I := ThreadIndex(Tid);
    if I >= 0 then Result := FThreads[I] else Result := 0;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

end.
