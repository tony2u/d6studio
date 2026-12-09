{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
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
  { an address of the program: 32-bit, or a 64-bit program's - whose user addresses lie below 2^47 }
  TDbgAddr = Int64;
  TDbgAddrArray = array of TDbgAddr;
  { an address as a pointer of the compiler's size (a cast through it) }
  TDbgPtrUInt = {$IFDEF CPUX64}NativeUInt{$ELSE}Cardinal{$ENDIF};
  { bytes as the program has them - a debug string, an environment block: byte strings for both compilers }
  TDbgBytes = {$IFDEF UNICODE}RawByteString{$ELSE}string{$ENDIF};

const
  { the native CONTEXT records' sizes: an x86 thread's, an x64 thread's }
  X86ContextSize = 716;
  X64ContextSize = 1232;
  X64Xmm0Offset = $1A0;          // Xmm0 in the x64 CONTEXT (its FltSave at $100, the XMM registers 160 bytes in)

type
  { The registers of a thread of either machine (Is64: an x64 thread). ContextFlags: the parts a call reads or writes,
    CONTEXT_CONTROL, CONTEXT_INTEGER ... of either machine - the target puts in its machine's bit. The registers are
    the x86 ones widened (Ip: EIP or RIP ...), with R8 - R15 of x64; Native holds the machine's CONTEXT record as it
    is (X86ContextSize or X64ContextSize bytes), with what only a view of that machine reads - the FPU's, x86's
    FloatSave. ContextFromNative reads the registers out of it, ContextToNative writes them back into it. }
  TDbgContext = record
    ContextFlags: Cardinal;
    Is64: Boolean;
    Ip, Sp, Fp: TDbgAddr;
    Ax, Bx, Cx, Dx, Si, Di: TDbgAddr;
    R8, R9, R10, R11, R12, R13, R14, R15: TDbgAddr;
    EFlags: Cardinal;
    Dr0, Dr1, Dr2, Dr3, Dr6, Dr7: TDbgAddr;
    SegCs, SegDs, SegEs, SegFs, SegGs, SegSs: Cardinal;
    Native: array[0..X64ContextSize - 1] of Byte;
  end;

  { Windows' DEBUG_EVENT with its addresses of either machine (TDbgAddr) and without its handles, which the target
    keeps: the names are Windows' }
  TDbgExceptionRecord = record
    ExceptionCode, ExceptionFlags: Cardinal;
    ExceptionAddress: TDbgAddr;
    NumberParameters: Cardinal;
    ExceptionInformation: array[0..14] of TDbgAddr;
  end;
  TDbgDebugEvent = record
    dwDebugEventCode, dwProcessId, dwThreadId: Cardinal;
    Exception: record
      ExceptionRecord: TDbgExceptionRecord;
      dwFirstChance: Cardinal;
    end;
    CreateThread: record
      lpThreadLocalBase, lpStartAddress: TDbgAddr;
    end;
    CreateProcessInfo: record
      lpBaseOfImage, lpThreadLocalBase, lpStartAddress: TDbgAddr;
    end;
    ExitThread, ExitProcess: record
      dwExitCode: Cardinal;
    end;
    LoadDll: record
      lpBaseOfDll, lpImageName: TDbgAddr;
      fUnicode: Word;
    end;
    UnloadDll: record
      lpBaseOfDll: TDbgAddr;
    end;
    DebugString: record
      lpDebugStringData: TDbgAddr;
      fUnicode, nDebugStringLength: Word;
    end;
    RipInfo: record
      dwError, dwType: Cardinal;
    end;
  end;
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

  { a debug event as the engine gets it: Windows' record of either machine - the target keeps its process and thread
    handles and has closed its file handles (the engine uses the ids) - with what they pointed to }
  TDbgEvent = record
    DE: TDbgDebugEvent;
    FilePath: WideString;  // CREATE_PROCESS / LOAD_DLL: the image's file ('' unknown)
    Text: TDbgBytes;       // OUTPUT_DEBUG_STRING: its bytes as the program has them (UTF-16 with fUnicode)
  end;

  { a function of the program the debugger runs on one of its threads (the evaluator's call): where it ends and
    what the thread gets back then }
  TDbgCall = record
    Tid: Cardinal;         // the thread (0: no call)
    Ret, Handler: TDbgAddr;  // the call's ends: its return address, its exception frame's handler (int 3s)
    TLB, SEH: TDbgAddr;    // the thread's fs:[0] and what it held before the call
    Ctx: TDbgContext;      // the thread's registers before the call
  end;

  TDbgTarget = class
  public
    { CmdLine started under the debugger with a console of its own: WorkDir its folder ('' the
      debugger's), Environment its block of this program's code page ('' the debugger's), ShowCmd its
      nCmdShow (-1 the default, SHOW_NO_CONSOLE); DebugSpawned: the processes it starts are debugged too and live on when
      the debugger ends. False: Error says why (and GetLastError is Windows' error) }
    function StartProcess(const CmdLine, WorkDir: WideString; const Environment: TDbgBytes; ShowCmd: Integer;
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
    function ReadMem(Addr: TDbgAddr; var Buf; Size: Integer): Boolean; virtual; abstract;
    function WriteMem(Addr: TDbgAddr; const Buf; Size: Integer): Boolean; virtual; abstract;
    { Size bytes of code written - the page made writable for it and put back - and the processor
      told }
    function WriteCode(Addr: TDbgAddr; const Buf; Size: Integer): Boolean; virtual; abstract;
    { new memory in the program that can be run, Size bytes of Buf written to it: its address, 0 none }
    function AllocCode(const Buf; Size: Integer): TDbgAddr; virtual; abstract;
    { the registers of the program's thread Tid: Ctx.ContextFlags says which }
    function GetContext(Tid: Cardinal; var Ctx: TDbgContext): Boolean; virtual; abstract;
    function SetContext(Tid: Cardinal; const Ctx: TDbgContext): Boolean; virtual; abstract;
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
    procedure KeepOnDetach(Addr: TDbgAddr; const Buf; Size: Integer); virtual;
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
    procedure TakeEvent(var N: TDebugEvent; var E: TDbgEvent);
    function UseThread(Tid: Cardinal; out Opened: Boolean): THandle;
  public
    constructor Create;
    destructor Destroy; override;
    function StartProcess(const CmdLine, WorkDir: WideString; const Environment: TDbgBytes; ShowCmd: Integer;
      DebugSpawned: Boolean; out Pid, Tid: Cardinal; out Error: string): Boolean; override;
    function AttachProcess(Pid: Cardinal; out Error: string): Boolean; override;
    function WaitEvent(out E: TDbgEvent; Timeout: Cardinal): Boolean; override;
    function ContinueEvent(Pid, Tid, Status: Cardinal): Boolean; override;
    function ProcessEnded(out ExitCode: Cardinal): Boolean; override;
    procedure DetachProcess(Pid: Cardinal); override;
    procedure EndDebugging; override;
    procedure ReleaseProcess; override;
    function HasProcess: Boolean; override;
    function ReadMem(Addr: TDbgAddr; var Buf; Size: Integer): Boolean; override;
    function WriteMem(Addr: TDbgAddr; const Buf; Size: Integer): Boolean; override;
    function WriteCode(Addr: TDbgAddr; const Buf; Size: Integer): Boolean; override;
    function AllocCode(const Buf; Size: Integer): TDbgAddr; override;
    function GetContext(Tid: Cardinal; var Ctx: TDbgContext): Boolean; override;
    function SetContext(Tid: Cardinal; const Ctx: TDbgContext): Boolean; override;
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
function ReadProcessBytes(Process: THandle; Addr: TDbgAddr; var Buf; Size: Integer): Boolean;

{ the size of Ctx's native CONTEXT record (X86ContextSize, X64ContextSize) }
function NativeContextSize(const Ctx: TDbgContext): Integer;
{ Ctx's registers read out of its native CONTEXT record, by Ctx.Is64; ContextFlags too }
procedure ContextFromNative(var Ctx: TDbgContext);
{ Ctx's registers written into its native CONTEXT record, with ContextFlags and the machine's bit }
procedure ContextToNative(var Ctx: TDbgContext);
{ an address as a pointer of this program (one of its own process, or for an API that takes it so) }
function AddrPtr(A: TDbgAddr): Pointer;
{ the registers of the thread H (THREAD_GET_CONTEXT) of this program's machine, those Ctx.ContextFlags asks for (set
  them first): an x64 thread's in the 64-bit agent, an x86 thread's in D6 Studio }
function ThreadContext(H: THandle; var Ctx: TDbgContext): Boolean;
{ a program started as StartProcess starts one - CmdLine, WorkDir ('' the caller's), Environment ('' the caller's),
  ShowCmd (SHOW_NO_CONSOLE, a SW_ value, or -1), a console of its own - with Flags of CreateProcess besides (DEBUG_...,
  CREATE_SUSPENDED); False with Error and Windows' last error }
function CreateProgram(const CmdLine, WorkDir: WideString; const Environment: TDbgBytes; ShowCmd: Integer;
  Flags: DWORD; out PI: TProcessInformation; out Error: string): Boolean;

{ the path a file handle of this process stands for, as the user writes it ('' none) }
function PathOfHandle(H: THandle): WideString;

type
  { a frame of a stack of either machine - the x86 walk's or the x64 unwind's (UnwindX64): its code address, its frame
    and stack pointers (EBP / RBP, ESP / RSP), where its return address lies (0: the last frame); an x64 frame's Pushed:
    the bytes of the registers its function's prolog pushes (its unwind codes, whatever part of the prolog ran) }
  TDbgStackFrame = record
    Addr, EBP, ESP, RetLoc: TDbgAddr;
    Pushed: Integer;
  end;
  TDbgStackFrames = array of TDbgStackFrame;

  { an x64 module's function table (the exception directory: RUNTIME_FUNCTION records), read once by UnwindX64 }
  TDbgUnwindTable = record
    Read: Boolean;
    RVA, Count: Cardinal;
  end;
  PDbgUnwindTable = ^TDbgUnwindTable;

  { Size bytes of the process at Addr }
  TDbgReadMemFunc = function(Addr: TDbgAddr; var Buf; Size: Integer): Boolean of object;
  { the module that holds Addr: its base and its function table (kept by the caller, filled by UnwindX64); False when
    no module holds it }
  TDbgUnwindModuleFunc = function(Addr: TDbgAddr; out Base: TDbgAddr; out Table: PDbgUnwindTable): Boolean of object;

{ the frames of an x64 thread's stack from its registers Ctx, at most Max: each unwound by its module's unwind data
  (the function table and UNWIND_INFO read through ReadMem), a routine without one a leaf - its return address on the
  top of the stack. The walk ends at an address 0, a stack pointer that does not grow, or one unreadable. The
  debugger's (TDbgProcessView.Unwind64) and the remote agent's sampler's }
function UnwindX64(const Ctx: TDbgContext; Max: Integer; ReadMem: TDbgReadMemFunc;
  ModuleOf: TDbgUnwindModuleFunc): TDbgStackFrames;

implementation

uses
  TlHelp32, WindowsEx;

type
  { the count ReadProcessMemory and WriteProcessMemory give back: a DWORD in Delphi 6's Windows, a SIZE_T in RAD
    Studio's }
  TBytesDone = {$IFDEF UNICODE}SIZE_T{$ELSE}DWORD{$ENDIF};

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

{ ---------------------------------------------------------------- the values of either machine }

const
  { the machine's bit of CONTEXT_CONTROL ... }
  CONTEXT_I386_ = $00010000;
  CONTEXT_AMD64_ = $00100000;

function AddrPtr(A: TDbgAddr): Pointer;
begin
  Result := Pointer(TDbgPtrUInt(A));
end;

{ ---- the x64 unwind (the x64 calling convention's unwind data: RUNTIME_FUNCTION, UNWIND_INFO, UNWIND_CODE) ---- }

const
  UWOP_PUSH_NONVOL = 0;
  UWOP_ALLOC_LARGE = 1;
  UWOP_ALLOC_SMALL = 2;
  UWOP_SET_FPREG = 3;
  UWOP_SAVE_NONVOL = 4;
  UWOP_SAVE_NONVOL_FAR = 5;
  UWOP_EPILOG = 6;                 // version 2; version 1's UWOP_SAVE_XMM
  UWOP_SPARE_CODE = 7;             // version 1's UWOP_SAVE_XMM_FAR
  UWOP_SAVE_XMM128 = 8;
  UWOP_SAVE_XMM128_FAR = 9;
  UWOP_PUSH_MACHFRAME = 10;
  UNW_FLAG_CHAININFO = 4;
  RegRsp = 4;

type
  { RAX ... R15 by the unwind codes' register numbers (RSP 4, RBP 5) }
  TUnwindRegs = array[0..15] of TDbgAddr;

function UnwindX64(const Ctx: TDbgContext; Max: Integer; ReadMem: TDbgReadMemFunc;
  ModuleOf: TDbgUnwindModuleFunc): TDbgStackFrames;
var
  R: TUnwindRegs;
  Rip, Ret, Sp: TDbgAddr;
  N: Integer;

  function Q(A: TDbgAddr; out V: TDbgAddr): Boolean;
  begin
    V := 0;
    Result := ReadMem(A, V, 8);
  end;

  { the module's function table: the exception directory of its PE32+ header }
  procedure ReadTable(Base: TDbgAddr; T: PDbgUnwindTable);
  var
    Hdr: array[0..$3FF] of Byte;
    PE: Integer;
  begin
    T^.Read := True;
    if not ReadMem(Base, Hdr, SizeOf(Hdr)) then Exit;
    Move(Hdr[$3C], PE, 4);
    if (PE <= 0) or (PE + 24 + 112 + 4 * 8 > SizeOf(Hdr)) or (PWord(@Hdr[PE + 24])^ <> $20B) then Exit;
    Move(Hdr[PE + 24 + 112 + 3 * 8], T^.RVA, 4);
    Move(Hdr[PE + 24 + 112 + 3 * 8 + 4], T^.Count, 4);
    T^.Count := T^.Count div 12;
  end;

  { the unwind information's RVA of the function that holds RVA; 0 none (a leaf) }
  function FindUnwind(Base: TDbgAddr; T: PDbgUnwindTable; RVA: Cardinal; out FuncStart: Cardinal): Cardinal;
  var
    Lo, Hi, Mid: Integer;
    E: array[0..2] of Cardinal;
  begin
    Result := 0;
    FuncStart := 0;
    if not T^.Read then ReadTable(Base, T);
    Lo := 0;
    Hi := Integer(T^.Count) - 1;
    while Lo <= Hi do
    begin
      Mid := (Lo + Hi) div 2;
      if not ReadMem(Base + T^.RVA + Cardinal(Mid) * 12, E, 12) then Exit;
      if RVA < E[0] then Hi := Mid - 1
      else if RVA >= E[1] then Lo := Mid + 1
      else
      begin
        FuncStart := E[0];
        Result := E[2];
        Exit;
      end;
    end;
  end;

  { the frame's registers before its function was called, its unwind information at Info (an RVA of the module at
    Base); Ofs the offset of Rip in the function (the prolog's codes apply as far as it ran); MachFrame: Rip and RSP
    came from a machine frame }
  function ApplyUnwind(Base: TDbgAddr; Info: Cardinal; Ofs: Cardinal; out MachFrame: Boolean;
    out Pushed: Integer): Boolean;
  var
    H: array[0..3] of Byte;
    Codes: array[0..255] of Word;
    Ver, Flags, Prolog, Count, FrameReg, FrameOfs: Integer;
    I, Op, OpInfo, CodeOfs, Depth: Integer;
    V: TDbgAddr;
    W: Cardinal;
    Chain: array[0..2] of Cardinal;
  begin
    Result := False;
    MachFrame := False;
    Pushed := 0;
    Depth := 0;
    while Depth < 32 do
    begin
      if not ReadMem(Base + Info, H, 4) then Exit;
      Ver := H[0] and 7;
      Flags := H[0] shr 3;
      Prolog := H[1];
      Count := H[2];
      FrameReg := H[3] and $F;
      FrameOfs := H[3] shr 4;
      if (Count > 0) and not ReadMem(Base + Info + 4, Codes, Count * 2) then Exit;
      I := 0;
      while I < Count do
      begin
        CodeOfs := Codes[I] and $FF;
        Op := (Codes[I] shr 8) and $F;
        OpInfo := Codes[I] shr 12;
        if Op = UWOP_PUSH_NONVOL then Inc(Pushed, 8);
        { a code of the prolog applies once the prolog ran past it (a chained entry's always) }
        if (Depth > 0) or (Ofs >= Cardinal(Prolog)) or (Cardinal(CodeOfs) <= Ofs) then
          case Op of
            UWOP_PUSH_NONVOL:
              begin
                if not Q(R[RegRsp], R[OpInfo]) then Exit;
                Inc(R[RegRsp], 8);
              end;
            UWOP_ALLOC_LARGE:
              if OpInfo = 0 then
                Inc(R[RegRsp], TDbgAddr(Codes[I + 1]) * 8)
              else
                Inc(R[RegRsp], TDbgAddr(Codes[I + 1]) or (TDbgAddr(Codes[I + 2]) shl 16));
            UWOP_ALLOC_SMALL:
              Inc(R[RegRsp], OpInfo * 8 + 8);
            UWOP_SET_FPREG:
              R[RegRsp] := R[FrameReg] - FrameOfs * 16;
            UWOP_SAVE_NONVOL:
              if not Q(R[RegRsp] + TDbgAddr(Codes[I + 1]) * 8, R[OpInfo]) then Exit;
            UWOP_SAVE_NONVOL_FAR:
              if not Q(R[RegRsp] + (TDbgAddr(Codes[I + 1]) or (TDbgAddr(Codes[I + 2]) shl 16)), R[OpInfo]) then Exit;
            UWOP_PUSH_MACHFRAME:
              begin
                if OpInfo <> 0 then Inc(R[RegRsp], 8);
                if not Q(R[RegRsp], V) then Exit;
                Rip := V;
                if not Q(R[RegRsp] + 24, V) then Exit;
                R[RegRsp] := V;
                MachFrame := True;
              end;
          end;
        { the slots each code takes }
        case Op of
          UWOP_ALLOC_LARGE:
            if OpInfo = 0 then Inc(I, 2) else Inc(I, 3);
          UWOP_SAVE_NONVOL, UWOP_SAVE_XMM128:
            Inc(I, 2);
          UWOP_SAVE_NONVOL_FAR, UWOP_SAVE_XMM128_FAR, UWOP_SPARE_CODE:
            Inc(I, 3);
          UWOP_EPILOG:
            if Ver >= 2 then Inc(I) else Inc(I, 2);
        else
          Inc(I);
        end;
      end;
      if Flags and UNW_FLAG_CHAININFO = 0 then Break;
      { a chained entry: the RUNTIME_FUNCTION after the codes (aligned to an even count) }
      W := Info + 4 + Cardinal((Count + 1) and not 1) * 2;
      if not ReadMem(Base + W, Chain, 12) then Exit;
      Info := Chain[2];
      Inc(Depth);
    end;
    Result := True;
  end;

var
  Info, FuncStart: Cardinal;
  Mach: Boolean;
  Base: TDbgAddr;
  Table: PDbgUnwindTable;
begin
  Result := nil;
  R[0] := Ctx.Ax;
  R[1] := Ctx.Cx;
  R[2] := Ctx.Dx;
  R[3] := Ctx.Bx;
  R[4] := Ctx.Sp;
  R[5] := Ctx.Fp;
  R[6] := Ctx.Si;
  R[7] := Ctx.Di;
  R[8] := Ctx.R8;
  R[9] := Ctx.R9;
  R[10] := Ctx.R10;
  R[11] := Ctx.R11;
  R[12] := Ctx.R12;
  R[13] := Ctx.R13;
  R[14] := Ctx.R14;
  R[15] := Ctx.R15;
  Rip := Ctx.Ip;
  N := 0;
  while (N < Max) and (Rip <> 0) do
  begin
    SetLength(Result, N + 1);
    Result[N].Addr := Rip;
    Result[N].EBP := R[5];
    Result[N].ESP := R[RegRsp];
    Result[N].RetLoc := 0;
    Result[N].Pushed := 0;
    Inc(N);
    Sp := R[RegRsp];
    Mach := False;
    Info := 0;
    FuncStart := 0;
    if ModuleOf(Rip, Base, Table) then Info := FindUnwind(Base, Table, Cardinal(Rip - Base), FuncStart);
    if (Info <> 0) and not ApplyUnwind(Base, Info, Cardinal(Rip - Base) - FuncStart, Mach, Result[N - 1].Pushed) then
      Break;
    if not Mach then
    begin
      { the return address on the top of the stack }
      if not Q(R[RegRsp], Ret) then Break;
      Result[N - 1].RetLoc := R[RegRsp];
      Inc(R[RegRsp], 8);
      Rip := Ret;
    end;
    if R[RegRsp] <= Sp then Break;
  end;
end;

function NativeContextSize(const Ctx: TDbgContext): Integer;
begin
  if Ctx.Is64 then Result := X64ContextSize else Result := X86ContextSize;
end;

function NatD(const Ctx: TDbgContext; Ofs: Integer): Cardinal;
begin
  Move(Ctx.Native[Ofs], Result, 4);
end;

function NatW(const Ctx: TDbgContext; Ofs: Integer): Cardinal;
var
  W: Word;
begin
  Move(Ctx.Native[Ofs], W, 2);
  Result := W;
end;

function NatQ(const Ctx: TDbgContext; Ofs: Integer): TDbgAddr;
begin
  Move(Ctx.Native[Ofs], Result, 8);
end;

procedure SetNatD(var Ctx: TDbgContext; Ofs: Integer; V: Cardinal);
begin
  Move(V, Ctx.Native[Ofs], 4);
end;

procedure SetNatW(var Ctx: TDbgContext; Ofs: Integer; V: Cardinal);
var
  W: Word;
begin
  W := V;
  Move(W, Ctx.Native[Ofs], 2);
end;

procedure SetNatQ(var Ctx: TDbgContext; Ofs: Integer; V: TDbgAddr);
begin
  Move(V, Ctx.Native[Ofs], 8);
end;

{ The two layouts (winnt.h): x86 - ContextFlags 0, Dr0 - Dr3 4 - 16, Dr6 20, Dr7 24, FloatSave 28 (112 bytes), SegGs 140,
  SegFs 144, SegEs 148, SegDs 152, Edi 156, Esi 160, Ebx 164, Edx 168, Ecx 172, Eax 176, Ebp 180, Eip 184, SegCs 188,
  EFlags 192, Esp 196, SegSs 200, ExtendedRegisters 204 (512 bytes); x64 - ContextFlags 48, SegCs 56, SegDs 58,
  SegEs 60, SegFs 62, SegGs 64, SegSs 66 (words), EFlags 68, Dr0 - Dr3 72 - 96, Dr6 104, Dr7 112, Rax 120, Rcx 128,
  Rdx 136, Rbx 144, Rsp 152, Rbp 160, Rsi 168, Rdi 176, R8 - R15 184 - 240, Rip 248, FltSave 256 (512 bytes) }
procedure ContextFromNative(var Ctx: TDbgContext);
begin
  if Ctx.Is64 then
  begin
    Ctx.ContextFlags := NatD(Ctx, 48) and not CONTEXT_AMD64_;
    Ctx.SegCs := NatW(Ctx, 56);
    Ctx.SegDs := NatW(Ctx, 58);
    Ctx.SegEs := NatW(Ctx, 60);
    Ctx.SegFs := NatW(Ctx, 62);
    Ctx.SegGs := NatW(Ctx, 64);
    Ctx.SegSs := NatW(Ctx, 66);
    Ctx.EFlags := NatD(Ctx, 68);
    Ctx.Dr0 := NatQ(Ctx, 72);
    Ctx.Dr1 := NatQ(Ctx, 80);
    Ctx.Dr2 := NatQ(Ctx, 88);
    Ctx.Dr3 := NatQ(Ctx, 96);
    Ctx.Dr6 := NatQ(Ctx, 104);
    Ctx.Dr7 := NatQ(Ctx, 112);
    Ctx.Ax := NatQ(Ctx, 120);
    Ctx.Cx := NatQ(Ctx, 128);
    Ctx.Dx := NatQ(Ctx, 136);
    Ctx.Bx := NatQ(Ctx, 144);
    Ctx.Sp := NatQ(Ctx, 152);
    Ctx.Fp := NatQ(Ctx, 160);
    Ctx.Si := NatQ(Ctx, 168);
    Ctx.Di := NatQ(Ctx, 176);
    Ctx.R8 := NatQ(Ctx, 184);
    Ctx.R9 := NatQ(Ctx, 192);
    Ctx.R10 := NatQ(Ctx, 200);
    Ctx.R11 := NatQ(Ctx, 208);
    Ctx.R12 := NatQ(Ctx, 216);
    Ctx.R13 := NatQ(Ctx, 224);
    Ctx.R14 := NatQ(Ctx, 232);
    Ctx.R15 := NatQ(Ctx, 240);
    Ctx.Ip := NatQ(Ctx, 248);
  end
  else
  begin
    Ctx.ContextFlags := NatD(Ctx, 0) and not CONTEXT_I386_;
    Ctx.Dr0 := NatD(Ctx, 4);
    Ctx.Dr1 := NatD(Ctx, 8);
    Ctx.Dr2 := NatD(Ctx, 12);
    Ctx.Dr3 := NatD(Ctx, 16);
    Ctx.Dr6 := NatD(Ctx, 20);
    Ctx.Dr7 := NatD(Ctx, 24);
    Ctx.SegGs := NatD(Ctx, 140);
    Ctx.SegFs := NatD(Ctx, 144);
    Ctx.SegEs := NatD(Ctx, 148);
    Ctx.SegDs := NatD(Ctx, 152);
    Ctx.Di := NatD(Ctx, 156);
    Ctx.Si := NatD(Ctx, 160);
    Ctx.Bx := NatD(Ctx, 164);
    Ctx.Dx := NatD(Ctx, 168);
    Ctx.Cx := NatD(Ctx, 172);
    Ctx.Ax := NatD(Ctx, 176);
    Ctx.Fp := NatD(Ctx, 180);
    Ctx.Ip := NatD(Ctx, 184);
    Ctx.SegCs := NatD(Ctx, 188);
    Ctx.EFlags := NatD(Ctx, 192);
    Ctx.Sp := NatD(Ctx, 196);
    Ctx.SegSs := NatD(Ctx, 200);
    Ctx.R8 := 0;
    Ctx.R9 := 0;
    Ctx.R10 := 0;
    Ctx.R11 := 0;
    Ctx.R12 := 0;
    Ctx.R13 := 0;
    Ctx.R14 := 0;
    Ctx.R15 := 0;
  end;
end;

procedure ContextToNative(var Ctx: TDbgContext);
begin
  if Ctx.Is64 then
  begin
    SetNatD(Ctx, 48, (Ctx.ContextFlags and $FFFF) or CONTEXT_AMD64_);
    SetNatW(Ctx, 56, Ctx.SegCs);
    SetNatW(Ctx, 58, Ctx.SegDs);
    SetNatW(Ctx, 60, Ctx.SegEs);
    SetNatW(Ctx, 62, Ctx.SegFs);
    SetNatW(Ctx, 64, Ctx.SegGs);
    SetNatW(Ctx, 66, Ctx.SegSs);
    SetNatD(Ctx, 68, Ctx.EFlags);
    SetNatQ(Ctx, 72, Ctx.Dr0);
    SetNatQ(Ctx, 80, Ctx.Dr1);
    SetNatQ(Ctx, 88, Ctx.Dr2);
    SetNatQ(Ctx, 96, Ctx.Dr3);
    SetNatQ(Ctx, 104, Ctx.Dr6);
    SetNatQ(Ctx, 112, Ctx.Dr7);
    SetNatQ(Ctx, 120, Ctx.Ax);
    SetNatQ(Ctx, 128, Ctx.Cx);
    SetNatQ(Ctx, 136, Ctx.Dx);
    SetNatQ(Ctx, 144, Ctx.Bx);
    SetNatQ(Ctx, 152, Ctx.Sp);
    SetNatQ(Ctx, 160, Ctx.Fp);
    SetNatQ(Ctx, 168, Ctx.Si);
    SetNatQ(Ctx, 176, Ctx.Di);
    SetNatQ(Ctx, 184, Ctx.R8);
    SetNatQ(Ctx, 192, Ctx.R9);
    SetNatQ(Ctx, 200, Ctx.R10);
    SetNatQ(Ctx, 208, Ctx.R11);
    SetNatQ(Ctx, 216, Ctx.R12);
    SetNatQ(Ctx, 224, Ctx.R13);
    SetNatQ(Ctx, 232, Ctx.R14);
    SetNatQ(Ctx, 240, Ctx.R15);
    SetNatQ(Ctx, 248, Ctx.Ip);
  end
  else
  begin
    SetNatD(Ctx, 0, (Ctx.ContextFlags and $FFFF) or CONTEXT_I386_);
    SetNatD(Ctx, 4, Cardinal(Ctx.Dr0));
    SetNatD(Ctx, 8, Cardinal(Ctx.Dr1));
    SetNatD(Ctx, 12, Cardinal(Ctx.Dr2));
    SetNatD(Ctx, 16, Cardinal(Ctx.Dr3));
    SetNatD(Ctx, 20, Cardinal(Ctx.Dr6));
    SetNatD(Ctx, 24, Cardinal(Ctx.Dr7));
    SetNatD(Ctx, 140, Ctx.SegGs);
    SetNatD(Ctx, 144, Ctx.SegFs);
    SetNatD(Ctx, 148, Ctx.SegEs);
    SetNatD(Ctx, 152, Ctx.SegDs);
    SetNatD(Ctx, 156, Cardinal(Ctx.Di));
    SetNatD(Ctx, 160, Cardinal(Ctx.Si));
    SetNatD(Ctx, 164, Cardinal(Ctx.Bx));
    SetNatD(Ctx, 168, Cardinal(Ctx.Dx));
    SetNatD(Ctx, 172, Cardinal(Ctx.Cx));
    SetNatD(Ctx, 176, Cardinal(Ctx.Ax));
    SetNatD(Ctx, 180, Cardinal(Ctx.Fp));
    SetNatD(Ctx, 184, Cardinal(Ctx.Ip));
    SetNatD(Ctx, 188, Ctx.SegCs);
    SetNatD(Ctx, 192, Ctx.EFlags);
    SetNatD(Ctx, 196, Cardinal(Ctx.Sp));
    SetNatD(Ctx, 200, Ctx.SegSs);
  end;
end;

{ Windows' debug event of this program's machine as the engine's (the handles left to the target) }
procedure EventFromNative(const N: TDebugEvent; out E: TDbgDebugEvent);
var
  I: Integer;
begin
  FillChar(E, SizeOf(E), 0);
  E.dwDebugEventCode := N.dwDebugEventCode;
  E.dwProcessId := N.dwProcessId;
  E.dwThreadId := N.dwThreadId;
  case N.dwDebugEventCode of
    EXCEPTION_DEBUG_EVENT:
      begin
        E.Exception.ExceptionRecord.ExceptionCode := N.Exception.ExceptionRecord.ExceptionCode;
        E.Exception.ExceptionRecord.ExceptionFlags := N.Exception.ExceptionRecord.ExceptionFlags;
        E.Exception.ExceptionRecord.ExceptionAddress := TDbgPtrUInt(N.Exception.ExceptionRecord.ExceptionAddress);
        E.Exception.ExceptionRecord.NumberParameters := N.Exception.ExceptionRecord.NumberParameters;
        for I := 0 to 14 do
          E.Exception.ExceptionRecord.ExceptionInformation[I] :=
            TDbgPtrUInt(N.Exception.ExceptionRecord.ExceptionInformation[I]);
        E.Exception.dwFirstChance := N.Exception.dwFirstChance;
      end;
    CREATE_THREAD_DEBUG_EVENT:
      begin
        E.CreateThread.lpThreadLocalBase := TDbgPtrUInt(N.CreateThread.lpThreadLocalBase);
        E.CreateThread.lpStartAddress := TDbgPtrUInt(@N.CreateThread.lpStartAddress);
      end;
    CREATE_PROCESS_DEBUG_EVENT:
      begin
        E.CreateProcessInfo.lpBaseOfImage := TDbgPtrUInt(N.CreateProcessInfo.lpBaseOfImage);
        E.CreateProcessInfo.lpThreadLocalBase := TDbgPtrUInt(N.CreateProcessInfo.lpThreadLocalBase);
        E.CreateProcessInfo.lpStartAddress := TDbgPtrUInt(@N.CreateProcessInfo.lpStartAddress);
      end;
    EXIT_THREAD_DEBUG_EVENT:
      E.ExitThread.dwExitCode := N.ExitThread.dwExitCode;
    EXIT_PROCESS_DEBUG_EVENT:
      E.ExitProcess.dwExitCode := N.ExitProcess.dwExitCode;
    LOAD_DLL_DEBUG_EVENT:
      begin
        E.LoadDll.lpBaseOfDll := TDbgPtrUInt(N.LoadDll.lpBaseOfDll);
        E.LoadDll.lpImageName := TDbgPtrUInt(N.LoadDll.lpImageName);
        E.LoadDll.fUnicode := N.LoadDll.fUnicode;
      end;
    UNLOAD_DLL_DEBUG_EVENT:
      E.UnloadDll.lpBaseOfDll := TDbgPtrUInt(N.UnloadDll.lpBaseOfDll);
    OUTPUT_DEBUG_STRING_EVENT:
      begin
        E.DebugString.lpDebugStringData := TDbgPtrUInt(N.DebugString.lpDebugStringData);
        E.DebugString.fUnicode := N.DebugString.fUnicode;
        E.DebugString.nDebugStringLength := N.DebugString.nDebugStringLength;
      end;
    RIP_EVENT:
      begin
        E.RipInfo.dwError := N.RipInfo.dwError;
        E.RipInfo.dwType := N.RipInfo.dwType;
      end;
  end;
end;

{ ---------------------------------------------------------------- TDbgTarget }
function TDbgTarget.ThreadHandle(Tid: Cardinal): THandle;
begin
  Result := 0;
end;

procedure TDbgTarget.KeepCallOnDetach(const Kept: TDbgCall);
begin
end;

procedure TDbgTarget.KeepOnDetach(Addr: TDbgAddr; const Buf; Size: Integer);
begin
end;

function TDbgTarget.IsRemote: Boolean;
begin
  Result := False;
end;

function TDbgTarget.ClearDebugState(Tid: Cardinal): Boolean;
var
  Ctx: TDbgContext;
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
procedure TDbgLocalTarget.TakeEvent(var N: TDebugEvent; var E: TDbgEvent);
var
  H: THandle;
  K: Integer;
  Len: Integer;
  Done: TBytesDone;
begin
  E.FilePath := '';
  E.Text := '';
  case N.dwDebugEventCode of
    CREATE_PROCESS_DEBUG_EVENT:
      begin
        H := 0;
        if (N.dwProcessId <> FPid) or (FProcess = 0) then
          DuplicateHandle(GetCurrentProcess, N.CreateProcessInfo.hProcess, GetCurrentProcess, @H, 0, False,
            DUPLICATE_SAME_ACCESS);
        if N.dwProcessId = FPid then
        begin
          if FProcess = 0 then FProcess := H;
        end
        else
        begin
          EnterCriticalSection(FLock);
          try
            K := Length(FPids);
            SetLength(FPids, K + 1);
            SetLength(FProcs, K + 1);
            FPids[K] := N.dwProcessId;
            FProcs[K] := H;
          finally
            LeaveCriticalSection(FLock);
          end;
        end;
        AddThread(N.dwThreadId, N.CreateProcessInfo.hThread);
        if N.CreateProcessInfo.hFile <> 0 then
        begin
          E.FilePath := PathOfHandle(N.CreateProcessInfo.hFile);
          CloseHandle(N.CreateProcessInfo.hFile);
          N.CreateProcessInfo.hFile := 0;
        end;
        { Windows XP has no path of a file handle: the process's image }
        if E.FilePath = '' then E.FilePath := ImageOf(N.CreateProcessInfo.hProcess);
      end;
    CREATE_THREAD_DEBUG_EVENT:
      AddThread(N.dwThreadId, N.CreateThread.hThread);
    EXIT_THREAD_DEBUG_EVENT:
      FGoneTid := N.dwThreadId;
    EXIT_PROCESS_DEBUG_EVENT:
      if N.dwProcessId <> FPid then FGonePid := N.dwProcessId;
    LOAD_DLL_DEBUG_EVENT:
      if N.LoadDll.hFile <> 0 then
      begin
        E.FilePath := PathOfHandle(N.LoadDll.hFile);
        CloseHandle(N.LoadDll.hFile);
        N.LoadDll.hFile := 0;
      end;
    OUTPUT_DEBUG_STRING_EVENT:
      begin
        Len := N.DebugString.nDebugStringLength;
        if N.DebugString.fUnicode <> 0 then Len := Len * 2;
        if Len > 0 then
        begin
          SetLength(E.Text, Len);
          FillChar(E.Text[1], Len, 0);
          Done := 0;
          ReadProcessMemory(ProcessOf(N.dwProcessId), N.DebugString.lpDebugStringData, @E.Text[1], Len, Done);
        end;
      end;
  end;
end;

function CreateProgram(const CmdLine, WorkDir: WideString; const Environment: TDbgBytes; ShowCmd: Integer;
  Flags: DWORD; out PI: TProcessInformation; out Error: string): Boolean;
var
  SI: TStartupInfo;
  Cmd: WideString;
  PDir: PWideChar;
  PEnv: PAnsiChar;
  Err: DWORD;
begin
  Error := '';
  FillChar(PI, SizeOf(PI), 0);
  FillChar(SI, SizeOf(SI), 0);
  SI.cb := SizeOf(SI);
  if ShowCmd = SHOW_NO_CONSOLE then Flags := Flags or CREATE_NO_WINDOW
  else
  begin
    Flags := Flags or CREATE_NEW_CONSOLE;
    if ShowCmd >= 0 then
    begin
      SI.dwFlags := STARTF_USESHOWWINDOW;
      SI.wShowWindow := ShowCmd;
    end;
  end;
  { CreateProcessW may write into the command line: a copy of its own }
  Cmd := Copy(CmdLine, 1, MaxInt);
  if WorkDir = '' then PDir := nil else PDir := PWideChar(WorkDir);
  if Environment = '' then PEnv := nil else PEnv := PAnsiChar(Environment);
  Result := CreateProcessW(nil, PWideChar(Cmd), nil, nil, False, Flags, PEnv, PDir, SI, PI);
  if not Result then
  begin
    Err := GetLastError;
    Error := SysErrorMessage(Err);
    SetLastError(Err);
  end;
end;

function TDbgLocalTarget.StartProcess(const CmdLine, WorkDir: WideString; const Environment: TDbgBytes; ShowCmd: Integer;
  DebugSpawned: Boolean; out Pid, Tid: Cardinal; out Error: string): Boolean;
var
  PI: TProcessInformation;
  Flags: DWORD;
begin
  Pid := 0;
  Tid := 0;
  { the processes the program starts: debugged as well, and live on when it ends (the end of the
    debug thread does not take them along) }
  if DebugSpawned then Flags := DEBUG_PROCESS else Flags := DEBUG_ONLY_THIS_PROCESS;
  Result := CreateProgram(CmdLine, WorkDir, Environment, ShowCmd, Flags, PI, Error);
  if Result and DebugSpawned then DebugSetProcessKillOnExit(False);
  if not Result then Exit;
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
var
  N: TDebugEvent;
begin
  E.FilePath := '';
  E.Text := '';
  Result := WaitForDebugEvent(N, Timeout);
  if not Result then Exit;
  TakeEvent(N, E);
  EventFromNative(N, E.DE);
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

function ReadProcessBytes(Process: THandle; Addr: TDbgAddr; var Buf; Size: Integer): Boolean;
var
  N: TBytesDone;
begin
  Result := False;
  if (Process = 0) or (Size <= 0) then Exit;
  N := 0;
  Result := ReadProcessMemory(Process, AddrPtr(Addr), @Buf, Size, N) and (Integer(N) = Size);
end;

function TDbgLocalTarget.ReadMem(Addr: TDbgAddr; var Buf; Size: Integer): Boolean;
begin
  Result := ReadProcessBytes(FProcess, Addr, Buf, Size);
end;

function TDbgLocalTarget.WriteMem(Addr: TDbgAddr; const Buf; Size: Integer): Boolean;
var
  N: TBytesDone;
begin
  Result := False;
  if (FProcess = 0) or (Size <= 0) then Exit;
  N := 0;
  Result := WriteProcessMemory(FProcess, AddrPtr(Addr), @Buf, Size, N) and (Integer(N) = Size);
end;

function TDbgLocalTarget.WriteCode(Addr: TDbgAddr; const Buf; Size: Integer): Boolean;
var
  Old, Dummy: DWORD;
begin
  Result := False;
  if FProcess = 0 then Exit;
  Old := 0;
  if VirtualProtectEx(FProcess, AddrPtr(Addr), Size, PAGE_EXECUTE_READWRITE, Old) then
  begin
    Result := WriteMem(Addr, Buf, Size);
    VirtualProtectEx(FProcess, AddrPtr(Addr), Size, Old, Dummy);
  end
  else
    Result := WriteMem(Addr, Buf, Size);
  FlushInstructionCache(FProcess, AddrPtr(Addr), Size);
end;

function TDbgLocalTarget.AllocCode(const Buf; Size: Integer): TDbgAddr;
begin
  Result := 0;
  if FProcess = 0 then Exit;
  Result := TDbgPtrUInt(VirtualAllocEx(FProcess, nil, 4096, MEM_COMMIT, PAGE_EXECUTE_READWRITE));
  if Result = 0 then Exit;
  if not WriteMem(Result, Buf, Size) then
  begin
    Result := 0;
    Exit;
  end;
  FlushInstructionCache(FProcess, AddrPtr(Result), Size);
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

type
  { room for this program's machine's CONTEXT record aligned to 16 bytes, as Windows wants it (x64) }
  TNativeContextBuf = array[0..X64ContextSize + 15] of Byte;

function AlignedContext(var Buf: TNativeContextBuf): PContext;
begin
  Result := PContext((TDbgPtrUInt(@Buf) + 15) and not TDbgPtrUInt(15));
end;

function ThreadContext(H: THandle; var Ctx: TDbgContext): Boolean;
var
  Buf: TNativeContextBuf;
  P: PContext;
begin
  Ctx.Is64 := {$IFDEF CPUX64}True{$ELSE}False{$ENDIF};
  ContextToNative(Ctx);
  P := AlignedContext(Buf);
  Move(Ctx.Native[0], P^, NativeContextSize(Ctx));
  Result := (H <> 0) and Windows.GetThreadContext(H, P^);
  if not Result then Exit;
  Move(P^, Ctx.Native[0], NativeContextSize(Ctx));
  ContextFromNative(Ctx);
end;

{ the registers of this program's machine: an x64 thread's in the 64-bit agent, an x86 thread's here }
function TDbgLocalTarget.GetContext(Tid: Cardinal; var Ctx: TDbgContext): Boolean;
var
  H: THandle;
  Opened: Boolean;
begin
  H := UseThread(Tid, Opened);
  Result := ThreadContext(H, Ctx);
  if Opened and (H <> 0) then CloseHandle(H);
end;

function TDbgLocalTarget.SetContext(Tid: Cardinal; const Ctx: TDbgContext): Boolean;
var
  H: THandle;
  Opened: Boolean;
  Buf: TNativeContextBuf;
  P: PContext;
  C: TDbgContext;
begin
  C := Ctx;
  C.Is64 := {$IFDEF CPUX64}True{$ELSE}False{$ENDIF};
  ContextToNative(C);
  P := AlignedContext(Buf);
  Move(C.Native[0], P^, NativeContextSize(C));
  H := UseThread(Tid, Opened);
  Result := (H <> 0) and Windows.SetThreadContext(H, P^);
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
