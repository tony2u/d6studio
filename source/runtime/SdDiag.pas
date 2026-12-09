{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDiag;

{ D6 Studio - what a program can tell about itself when something goes wrong: shared by D6 Studio
  (its crash log, the debugger's stack walk, Help | About, the bug report, the remote debugger's
  agent) and the programs it builds with exception reports (D6StudioExceptions), into which D6 Studio
  links this unit. It depends on the RTL, MultiMon and the modernized RTL's WindowsEx and ShellScaling
  only.

  - The stack captures: a vectored exception handler copies the top of the stack of every Delphi
    exception and every hardware exception, in every thread, into a ring of captures - allocating no
    memory, as it may run while the heap's lock is held. FindStackCapture finds an exception's own.
  - A return address: the bytes before it end with a call (RelCallBefore, IndirectCallBefore - the
    debugger reads them from another process, IsOwnReturnAddr from this one); ReturnAddrsIn finds
    them in a copy of a stack.
  - The walk of a stack (TStackWalker): the frame pointers, the prologues, and the return addresses
    whose call leads to the routine of the frame above - one walk for the debugger and the profiler
    (another process: TDbgProcessView), the crash log and the programs' reports (this process,
    TOwnStackWalker, a capture's copy of the stack: WalkCapture).
  - A frame as a line: StackFrameFormat, the module and the offset from its base.
  - The symbol table of a program (SymSectionName): its routines and lines, which D6 Studio makes
    from the build's detailed map (TTD32Info.SymbolTable) and adds to the program as a section of its
    own (AddProgramSection); ModuleSymbol names an address with it.
  - A loaded module's imports: RedirectImport points its calls of a routine of another module
    elsewhere.
  - The system: WindowsDescription, FileVersionOf, MonitorsDescription.
  Compiled by RAD Studio's dcc64 into a Win64 program (CPUX64) a capture keeps the frames of the exception's stack, from
  its context unwound by the module's unwind data (UnwindFrames: RtlLookupFunctionEntry, RtlVirtualUnwind) - x64 code
  has no frame pointers to follow -; the x86 walk, the return addresses' tests and RedirectImport are Win32's only. }

interface

uses
  Windows;

const
  { a frame of a stack as a log or a report writes it: the module padded to 18, the offset from its
    base in 8 hexadecimal digits }
  StackFrameFormat = '%-18s %.8x';
  { the code of a Delphi exception (System's raise) }
  cDelphiException = $0EEDFADE;
  { stack DWORDs kept per capture (12 KB); Win64: frames }
  MaxCaptureRaw = {$IFDEF CPUX64}256{$ELSE}3072{$ENDIF};
  MaxStackCaptures = 8;
  MaxCaptureMsg = 160;           // characters of a Delphi exception's message kept

  { the symbol table: a section of this name, its data a TSymHeader and what it points to (offsets
    from the section's start) }
  SymSectionName = '.d7ssym';
  SymMagic = $53533744;          // 'D7SS'
  SymVersion = 1;
  SymLineBits = 20;              // TSymLine.LineFile: the line in its low 20 bits, the file above
  SymMaxLine = 1 shl SymLineBits - 1;
  SymMaxFiles = 1 shl (32 - SymLineBits);

type
  { an address as a number: 32-bit in D6 Studio and the Win32 programs, 64-bit when dcc64 compiles this unit for a
    Win64 program }
  TCodeAddr = {$IFDEF CPUX64}NativeUInt{$ELSE}Cardinal{$ENDIF};
  PCodeAddr = ^TCodeAddr;

  TSymHeader = packed record
    Magic, Version: Cardinal;
    ProcCount, ProcOfs: Cardinal;      // TSymProc, by RVA
    LineCount, LineOfs: Cardinal;      // TSymLine, by RVA
    FileCount, FileOfs: Cardinal;      // Cardinal each: a string's offset
    StrOfs, StrSize: Cardinal;         // the names, each ending with #0
  end;
  PSymHeader = ^TSymHeader;
  { a routine from RVA on, Name its offset in the strings }
  TSymProc = packed record
    RVA, Name: Cardinal;
  end;
  { a line's code from RVA on }
  TSymLine = packed record
    RVA, LineFile: Cardinal;
  end;

  { an exception as the vectored handler saw it }
  TStackCapture = record
    Seq: Integer;                // the order of the captures; 0: empty, or being written
    Thread: Cardinal;
    Time: TSystemTime;           // local time
    Code: Cardinal;              // the exception's code
    Addr: Pointer;               // where it was raised
    Obj: Pointer;                // a Delphi exception's object
    Cls: TClass;                 // its class
    Info0, Info1: TCodeAddr;     // a hardware exception's first two parameters (an access violation's
                                 // kind and address)
    MsgLen: Integer;
    Msg: array[0..MaxCaptureMsg - 1] of Char;
    { where the walk of its stack begins: Addr, the frame pointer and the stack pointer there -
      a Delphi exception's of the routine that raised it (Addr then a return address: AfterCall), a
      hardware exception's of the faulting instruction }
    Ebp, Esp: TCodeAddr;
    AfterCall: Boolean;
    StackTop: TCodeAddr;         // the thread's stack ends below it
    Count: Integer;              // DWORDs in Raw, the stack from Esp on - Win64: the frames' addresses in Raw
    Raw: array[0..MaxCaptureRaw - 1] of TCodeAddr;
  end;
  PStackCapture = ^TStackCapture;

{$IFNDEF CPUX64}
  { a code address of a stack and the ones after it }
  TAddrArray = array of Cardinal;

  { the 8 bytes before an address }
  TCallBytes = array[0..7] of Byte;
  PCallBytes = ^TCallBytes;

  { a frame of a walked stack: its code address, its frame pointer, its stack pointer, where its
    return address lies (0: the last frame) }
  TFrameEx = record
    Addr: Cardinal;
    EBP: Cardinal;
    ESP: Cardinal;
    RetLoc: Cardinal;
  end;
  TFrameExArray = array of TFrameEx;

  { The walk of a thread's stack: through the frame pointers, the prologues and the stack's return
    addresses checked against their calls - a call that leads to the routine of the frame above
    (followed through jump thunks) picks its return address out of the stale ones a stack holds. A
    descendant gives the reads, what is code and where a routine begins. }
  TStackWalker = class
  private
    FCopy: Pointer;              // WalkCopy: the stack read from a copy of it ...
    FCopyLo, FCopyHi: Cardinal;  // ... of these addresses ...
    FCopyTop: Cardinal;          // ... of a stack that ends below this one
  protected
    { Size bytes of the process at Addr as they are: False when not all of them can be read }
    function ReadMemRaw(Addr: Cardinal; var Buf; Size: Integer): Boolean; virtual; abstract;
    { ReadMemRaw, but the stack WalkCopy walks from its copy, and nothing of it the copy lacks }
    function ReadMem(Addr: Cardinal; var Buf; Size: Integer): Boolean;
    { the start of the routine that holds Addr by the symbols; False when they know none }
    function ProcAt(Addr: Cardinal; out Start: Cardinal): Boolean; virtual;
    { the instruction at Addr returns (ret, ret n) }
    function IsRetInstr(Addr: Cardinal): Boolean; virtual;
  public
    { Size bytes of code at Addr as the program has them (the debugger hides its breakpoints) }
    function ReadCode(Addr: Cardinal; var Buf; Size: Integer): Boolean; virtual;
    function IsCodeAddr(Addr: Cardinal): Boolean; virtual; abstract;
    { a call ends before Addr; CallTarget where it leads when that can be read, else 0 }
    function IsReturnAddr(Addr: Cardinal; out CallTarget: Cardinal): Boolean;
    { where the jump at Addr leads (jmp rel, jmp [abs]), 0 when no jump is there }
    function ThunkTarget(Addr: Cardinal): Cardinal;
    { the routine of Addr by ProcAt; Framed: it begins with push ebp; mov ebp, esp }
    function FindProcStart(Addr: Cardinal; out ProcStart: Cardinal; out Framed: Boolean): Boolean;
    { the frames of a thread's stack from EIP, EBP, ESP, at most Max. TLB: the thread's information
      block (its stack's top), 0 unknown }
    function WalkFrames(TLB, EIP, EBP, ESP: Cardinal; Max: Integer): TFrameExArray;
    { the same below StackTop (0 unknown); FirstAfterCall: EIP is a return address - the frame of the
      routine that called on, ESP right above its return address }
    function WalkStack(StackTop, EIP, EBP, ESP: Cardinal; Max: Integer; FirstAfterCall: Boolean): TFrameExArray;
    { WalkStack over a copy of the stack: Count DWORDs at Raw, from ESP on; Raw nil: the stack itself }
    function WalkCopy(Raw: Pointer; Count: Integer; StackTop, EIP, EBP, ESP: Cardinal; Max: Integer;
      FirstAfterCall: Boolean): TFrameExArray;
  end;

  { this process: its memory read in place, its code the modules' executable pages, its routines
    by the modules' symbol tables }
  TOwnStackWalker = class(TStackWalker)
  protected
    function ReadMemRaw(Addr: Cardinal; var Buf; Size: Integer): Boolean; override;
    function ProcAt(Addr: Cardinal; out Start: Cardinal): Boolean; override;
  public
    function IsCodeAddr(Addr: Cardinal): Boolean; override;
  end;
{$ELSE}
  { a CONTEXT record with room to align it to 16 bytes, as Windows' calls on it want it (AlignContext) }
  TContextBuf = array[0..SizeOf(TContext) + 15] of Byte;
{$ENDIF}

var
  { called by the vectored handler after each capture, in the thread of the exception: it must not
    allocate memory }
  StackCaptureHook: procedure(C: PStackCapture);

{ the vectored handler on and off; InstallStackCaptures again does nothing }
procedure InstallStackCaptures;
procedure RemoveStackCaptures;
{ the capture in slot Index (0 .. MaxStackCaptures - 1) of the ring, empty or not }
function StackCapture(Index: Integer): PStackCapture;
{ the capture of an exception of this thread: the one of its object Obj, else the newest hardware
  exception at Addr (Addr nil: the newest hardware exception); nil when none is kept }
function FindStackCapture(Obj: TObject; Addr: Pointer): PStackCapture;
{ the message of a Delphi exception's capture, at most MaxCaptureMsg characters; '' for another }
function StackCaptureMsg(C: PStackCapture): string;
{ "EConvertError: '' is not a valid integer value", "Access violation (read of address 00000000)" }
function StackCaptureTitle(C: PStackCapture): string;

{$IFNDEF CPUX64}
{ Whether the bytes B before Addr end with a call. RelCallBefore: call rel32, Target its destination;
  IndirectCallBefore: call r/m32 (FF /2) in its lengths, AbsSlot the address of the pointer for call
  dword ptr [abs32] (an import slot), else 0 }
function RelCallBefore(const B: TCallBytes; Addr: Cardinal; out Target: Cardinal): Boolean;
function IndirectCallBefore(const B: TCallBytes; out AbsSlot: Cardinal): Boolean;
{$ENDIF}
{ Addr is code of a module of this process: AllocBase the module's base, RegionBase the start of the
  region of pages that holds it }
function OwnCodeRegion(Addr: TCodeAddr; out AllocBase, RegionBase: TCodeAddr): Boolean;
{$IFNDEF CPUX64}
{ Addr is a return address in this process: a call ends before it - a relative one into code }
function IsOwnReturnAddr(Addr: Cardinal): Boolean;
{ the return addresses among the Count DWORDs of a stack's copy at Raw, at most MaxCount, Skip left
  out (the address of the exception, which a caller lists first) }
function ReturnAddrsIn(Raw: PCardinal; Count, MaxCount: Integer; Skip: Cardinal): TAddrArray;
{$ENDIF}
{ Size bytes of this process at Addr, when all of them are committed and readable - checked
  first, as an exception here would be captured as the program's own }
function ReadOwnMem(Addr: TCodeAddr; var Buf; Size: Integer): Boolean;
{$IFNDEF CPUX64}
{ the DWORDs of a stack of this process from Esp up to Top into Buf, at most MaxCount: their count.
  Nothing is allocated (the vectored handler copies with it) }
function CopyStack(Esp, Top: Cardinal; Buf: Pointer; MaxCount: Integer): Integer;
{ the frames of a capture's stack, at most Max, walked by W over the capture's copy }
function WalkCapture(W: TStackWalker; C: PStackCapture; Max: Integer): TFrameExArray;
{$ELSE}
{ Buf's CONTEXT record, aligned to 16 bytes }
function AlignContext(var Buf: TContextBuf): PContext;
{ the code addresses of a stack from the context Ctx on, into Buf, at most Max: their count. Each frame is unwound
  by its module's unwind data (a routine without it is a leaf: its return address on the top of the stack); Ctx is
  changed. The walk ends at an address 0, a stack pointer that does not grow, or one at or above StackTop (0
  unknown). Nothing is allocated (the vectored handler walks with it) }
function UnwindFrames(Ctx: PContext; Buf: PCodeAddr; Max: Integer; StackTop: TCodeAddr): Integer;
{ the frames of the stack of the routine that calls it, from that routine on, at most Max, into Buf: their count }
function CurrentFrames(Buf: PCodeAddr; Max: Integer): Integer;
{ where this thread's stack ends (its information block's StackBase) }
function ThreadStackTop: TCodeAddr;
{$ENDIF}

{ the address of a loaded module's NT headers ('PE'#0#0 and the headers after it) }
function ModuleNtHeaders(Module: HMODULE): TCodeAddr;
{ the symbol table of a loaded module (SymSectionName), nil when it has none }
function ModuleSymbols(Module: HMODULE): PSymHeader;
{ the start of the routine of Addr by Module's symbol table; False when it has none }
function SymbolProcStart(Module: HMODULE; Addr: TCodeAddr; out Start: TCodeAddr): Boolean;
{ Addr of a loaded module by its symbol table: "Unit1.TForm1.Button1Click (Unit1.pas, line 42)", without a
  line "Controls.TControl.Click + $6A"; '' when the module has no table or Addr no routine. AfterCall: Addr is
  a return address - the call before it is named }
function ModuleSymbol(Module: HMODULE; Addr: TCodeAddr; AfterCall: Boolean): string;

{ Module's imports of Target made calls of Replacement: the number of its import slots changed (0 when
  Module is 0, Target nil or Module does not import it) }
function RedirectImport(Module: HMODULE; Target, Replacement: Pointer): Integer;

{ "Windows 11 25H2 (build 26200.7171), x64": the real version (no manifest's compatibility
  answer), Windows 11 being 10.0 from build 22000 on, and the machine Windows runs on }
function WindowsDescription: string;
{ the file version of a program file's version resource, "1.0.0.0"; '' when it has none }
function FileVersionOf(const FileName: string): string;
{ the monitors, one a line: "1920 x 1080 at (0, 0), 144 dpi (150 %), primary" }
function MonitorsDescription: string;

type
  TErrorReportProc = procedure(const Context, Text: string; E: TObject);

var
  { the program's error log, when it keeps one (D6 Studio's error.log); nil: errors reported go nowhere
    (a console test, a program D6 Studio built) }
  ErrorReportProc: TErrorReportProc = nil;

{ An error caught and not raised again, into the program's error log (ErrorReportProc): E, or without
  E and Text the exception being handled; Text describes an error that has no exception. Every place
  that catches an error it does not expect reports it here. }
procedure ReportCaughtError(const Context: string; E: TObject = nil; const Text: string = '');

implementation

uses
  SysUtils, MultiMon, WindowsEx, ShellScaling;

var
  Captures: array[0..MaxStackCaptures - 1] of TStackCapture;
  CaptureSeq: Integer;
  HandlerHandle: Pointer;

{ ---------------------------------------------------------------- the stack captures }

function Tracked(Code: Cardinal): Boolean;
begin
  case Code of
    cDelphiException,
    $C0000005,                   // access violation
    $C0000006,                   // in-page error
    $C000001D,                   // illegal instruction
    $C000008C .. $C0000096,      // array bounds, floating point, integer divide and overflow, privileged
    $C00000FD:                   // stack overflow
      Result := True;
  else
    Result := False;
  end;
end;

function VectoredHandler(Info: PExceptionPointers): Longint; stdcall;
var
  C: PStackCapture;
  Rec: Windows.PExceptionRecord;
  N, Seq: Integer;
  S: PChar;
{$IFDEF CPUX64}
  CtxBuf: TContextBuf;
  Ctx: PContext;
  I: Integer;
{$ELSE}
  StackPtr, Top: Cardinal;
{$ENDIF}
begin
  Result := 0;                   // EXCEPTION_CONTINUE_SEARCH
  Rec := Info^.ExceptionRecord;
  if not Tracked(Rec^.ExceptionCode) then Exit;
  Seq := InterlockedIncrement(CaptureSeq);
  C := @Captures[Seq mod MaxStackCaptures];
  C^.Seq := 0;
  C^.Thread := GetCurrentThreadId;
  GetLocalTime(C^.Time);
  C^.Code := Rec^.ExceptionCode;
  C^.Obj := nil;
  C^.Cls := nil;
  C^.MsgLen := 0;
  C^.Info0 := 0;
  C^.Info1 := 0;
{$IFDEF CPUX64}
  C^.Ebp := Info^.ContextRecord^.Rbp;
  C^.Esp := Info^.ContextRecord^.Rsp;
{$ELSE}
  C^.Ebp := Info^.ContextRecord^.Ebp;
  StackPtr := Info^.ContextRecord^.Esp;
{$ENDIF}
  C^.AfterCall := C^.Code = cDelphiException;
  if (C^.Code = cDelphiException) and (Rec^.NumberParameters >= 2) then
  begin
{$IFNDEF CPUX64}
    { System's raise passes the raising routine's EBP and its ESP after the call (_RaiseExcept's
      seven arguments): the walk begins there, below it lie only the raise's own frames }
    if (Rec^.NumberParameters >= 7) and (Rec^.ExceptionInformation[6] >= Info^.ContextRecord^.Esp) then
    begin
      C^.Ebp := Rec^.ExceptionInformation[5];
      StackPtr := Rec^.ExceptionInformation[6];
    end;
{$ENDIF}
    C^.Addr := Pointer(Rec^.ExceptionInformation[0]);
    C^.Obj := Pointer(Rec^.ExceptionInformation[1]);
    if C^.Obj <> nil then
    begin
      C^.Cls := TObject(C^.Obj).ClassType;
      if TObject(C^.Obj) is Exception then
      begin
        S := Pointer(Exception(C^.Obj).Message);
        if S <> nil then
        begin
          N := PInteger(TCodeAddr(S) - 4)^;
          if N > MaxCaptureMsg then N := MaxCaptureMsg;
          Move(S^, C^.Msg[0], N * SizeOf(Char));
          C^.MsgLen := N;
        end;
      end;
    end;
  end
  else
  begin
    C^.Addr := Rec^.ExceptionAddress;
    if Rec^.NumberParameters >= 2 then
    begin
      C^.Info0 := Rec^.ExceptionInformation[0];
      C^.Info1 := Rec^.ExceptionInformation[1];
    end;
  end;
{$IFDEF CPUX64}
  C^.StackTop := ThreadStackTop;
  Ctx := AlignContext(CtxBuf);
  Ctx^ := Info^.ContextRecord^;
  C^.Count := UnwindFrames(Ctx, @C^.Raw[0], MaxCaptureRaw, C^.StackTop);
  { a Delphi exception's frames begin at the raising routine: the raise's own, and RaiseException's, are left out }
  if C^.Code = cDelphiException then
    for I := 0 to C^.Count - 1 do
      if C^.Raw[I] = TCodeAddr(C^.Addr) then
      begin
        if I > 0 then
        begin
          Move(C^.Raw[I], C^.Raw[0], (C^.Count - I) * SizeOf(TCodeAddr));
          Dec(C^.Count, I);
        end;
        Break;
      end;
{$ELSE}
  StackPtr := StackPtr and not 3;
  C^.Esp := StackPtr;
  asm
    mov eax, fs:[4]
    mov Top, eax
  end;
  C^.StackTop := Top;
  C^.Count := CopyStack(StackPtr, Top, @C^.Raw[0], MaxCaptureRaw);
{$ENDIF}
  C^.Seq := Seq;
  if Assigned(StackCaptureHook) then StackCaptureHook(C);
end;

procedure InstallStackCaptures;
begin
  if HandlerHandle = nil then HandlerHandle := AddVectoredExceptionHandler(1, VectoredHandler);
end;

procedure RemoveStackCaptures;
begin
  if HandlerHandle <> nil then RemoveVectoredExceptionHandler(HandlerHandle);
  HandlerHandle := nil;
end;

function StackCapture(Index: Integer): PStackCapture;
begin
  Result := @Captures[Index];
end;

function FindStackCapture(Obj: TObject; Addr: Pointer): PStackCapture;
var
  I, Best: Integer;
  C: PStackCapture;
begin
  Result := nil;
  Best := 0;
  for I := 0 to MaxStackCaptures - 1 do
  begin
    C := @Captures[I];
    if (C^.Seq <= Best) or (C^.Thread <> GetCurrentThreadId) then Continue;
    if ((Obj <> nil) and (C^.Obj = Pointer(Obj))) or
       ((C^.Code <> cDelphiException) and ((Addr = nil) or (C^.Addr = Addr))) then
    begin
      Result := C;
      Best := C^.Seq;
    end;
  end;
end;

function HardwareText(C: PStackCapture): string;
begin
  case C^.Code of
    $C0000005:
      begin
        Result := 'Access violation';
        case C^.Info0 of
          0: Result := Result + Format(' (read of address %.8x)', [C^.Info1]);
          1: Result := Result + Format(' (write of address %.8x)', [C^.Info1]);
          8: Result := Result + Format(' (execution of address %.8x)', [C^.Info1]);
        end;
      end;
    $C0000006: Result := 'In-page error';
    $C000001D: Result := 'Illegal instruction';
    $C000008C: Result := 'Array bounds exceeded';
    $C000008D .. $C0000093: Result := 'Floating point exception';
    $C0000094: Result := 'Integer divide by zero';
    $C0000095: Result := 'Integer overflow';
    $C0000096: Result := 'Privileged instruction';
    $C00000FD: Result := 'Stack overflow';
  else
    Result := Format('Exception %.8x', [C^.Code]);
  end;
end;

function StackCaptureMsg(C: PStackCapture): string;
begin
  SetString(Result, C^.Msg, C^.MsgLen);
end;

function StackCaptureTitle(C: PStackCapture): string;
var
  Msg: string;
begin
  if C^.Code <> cDelphiException then
  begin
    Result := HardwareText(C);
    Exit;
  end;
  if C^.Cls <> nil then Result := C^.Cls.ClassName else Result := 'Exception';
  Msg := StackCaptureMsg(C);
  if Msg <> '' then Result := Result + ': ' + StringReplace(Msg, #13#10, ' ', [rfReplaceAll]);
end;

{ ---------------------------------------------------------------- return addresses }

{$IFNDEF CPUX64}
function RelCallBefore(const B: TCallBytes; Addr: Cardinal; out Target: Cardinal): Boolean;
begin
  Result := B[3] = $E8;
  if Result then Target := Addr + Cardinal(PInteger(@B[4])^) else Target := 0;
end;

function IndirectCallBefore(const B: TCallBytes; out AbsSlot: Cardinal): Boolean;
var
  Md, Rm: Byte;
begin
  Result := False;
  AbsSlot := 0;
  if (B[6] = $FF) and ((B[7] and $38) = $10) then
  begin
    Md := B[7] shr 6;
    Rm := B[7] and 7;
    if (Md = 3) or ((Md = 0) and (Rm <> 4) and (Rm <> 5)) then Result := True;
  end;
  if not Result and (B[5] = $FF) and ((B[6] and $38) = $10) then
  begin
    Md := B[6] shr 6;
    Rm := B[6] and 7;
    if ((Md = 1) and (Rm <> 4)) or ((Md = 0) and (Rm = 4) and ((B[7] and 7) <> 5)) then Result := True;
  end;
  if not Result and (B[4] = $FF) and ((B[5] and $38) = $10) then
  begin
    Md := B[5] shr 6;
    Rm := B[5] and 7;
    if (Md = 1) and (Rm = 4) then Result := True;
  end;
  if not Result and (B[2] = $FF) and ((B[3] and $38) = $10) then
  begin
    Md := B[3] shr 6;
    Rm := B[3] and 7;
    if ((Md = 2) and (Rm <> 4)) or ((Md = 0) and (Rm = 5)) then Result := True;
    if Result and (Md = 0) and (Rm = 5) then AbsSlot := PCardinal(@B[4])^;
  end;
  if not Result and (B[1] = $FF) and ((B[2] and $38) = $10) then
  begin
    Md := B[2] shr 6;
    Rm := B[2] and 7;
    if ((Md = 2) and (Rm = 4)) or ((Md = 0) and (Rm = 4) and ((B[3] and 7) = 5)) then Result := True;
  end;
end;
{$ENDIF}

function OwnCodeRegion(Addr: TCodeAddr; out AllocBase, RegionBase: TCodeAddr): Boolean;
var
  MBI: TMemoryBasicInformation;
begin
  Result := False;
  AllocBase := 0;
  RegionBase := 0;
  if Addr < $10000 then Exit;
  if VirtualQuery(Pointer(Addr), MBI, SizeOf(MBI)) = 0 then Exit;
  if (MBI.State <> MEM_COMMIT) or (MBI.Type_9 <> MEM_IMAGE) then Exit;
  if MBI.Protect and (PAGE_EXECUTE or PAGE_EXECUTE_READ or PAGE_EXECUTE_READWRITE or
    PAGE_EXECUTE_WRITECOPY) = 0 then Exit;
  AllocBase := TCodeAddr(MBI.AllocationBase);
  RegionBase := TCodeAddr(MBI.BaseAddress);
  Result := True;
end;

{$IFNDEF CPUX64}
function IsOwnReturnAddr(Addr: Cardinal): Boolean;
var
  Base, Region, Target, Slot: Cardinal;
begin
  Result := False;
  if not OwnCodeRegion(Addr, Base, Region) or (Addr - SizeOf(TCallBytes) < Region) then Exit;
  if RelCallBefore(PCallBytes(Addr - SizeOf(TCallBytes))^, Addr, Target) then
    Result := OwnCodeRegion(Target, Base, Region)
  else
    Result := IndirectCallBefore(PCallBytes(Addr - SizeOf(TCallBytes))^, Slot);
end;

function ReturnAddrsIn(Raw: PCardinal; Count, MaxCount: Integer; Skip: Cardinal): TAddrArray;
var
  I, N: Integer;
  A: Cardinal;
begin
  SetLength(Result, MaxCount);
  N := 0;
  for I := 0 to Count - 1 do
  begin
    if N >= MaxCount then Break;
    A := Raw^;
    Inc(Raw);
    if (A < $10000) or (A = Skip) or not IsOwnReturnAddr(A) then Continue;
    Result[N] := A;
    Inc(N);
  end;
  SetLength(Result, N);
end;
{$ENDIF}

function ReadOwnMem(Addr: TCodeAddr; var Buf; Size: Integer): Boolean;
var
  MBI: TMemoryBasicInformation;
  P, Last: TCodeAddr;
begin
  Result := False;
  if (Size <= 0) or (Addr < $10000) then Exit;
  Last := Addr + TCodeAddr(Size);
  if Last < Addr then Exit;
  P := Addr;
  while P < Last do
  begin
    if VirtualQuery(Pointer(P), MBI, SizeOf(MBI)) = 0 then Exit;
    if (MBI.State <> MEM_COMMIT) or (MBI.Protect = 0) or
       (MBI.Protect and (PAGE_NOACCESS or PAGE_GUARD) <> 0) then Exit;
    P := TCodeAddr(MBI.BaseAddress) + MBI.RegionSize;
  end;
  Move(Pointer(Addr)^, Buf, Size);
  Result := True;
end;

{$IFNDEF CPUX64}
function CopyStack(Esp, Top: Cardinal; Buf: Pointer; MaxCount: Integer): Integer;
begin
  Result := 0;
  if (Esp = 0) or (Top <= Esp) then Exit;
  Result := (Top - Esp) div 4;
  if Result > MaxCount then Result := MaxCount;
  Move(Pointer(Esp)^, Buf^, Result * 4);
end;

function WalkCapture(W: TStackWalker; C: PStackCapture; Max: Integer): TFrameExArray;
begin
  Result := W.WalkCopy(@C^.Raw[0], C^.Count, C^.StackTop, Cardinal(C^.Addr), C^.Ebp, C^.Esp, Max,
    C^.AfterCall);
end;

{ ---------------------------------------------------------------- the walk of a stack }

function TStackWalker.ReadMem(Addr: Cardinal; var Buf; Size: Integer): Boolean;
begin
  if (FCopy <> nil) and (Addr < FCopyTop) and (Addr + Cardinal(Size) > FCopyLo) then
  begin
    Result := (Size > 0) and (Addr >= FCopyLo) and (Addr + Cardinal(Size) <= FCopyHi);
    if Result then Move(Pointer(Cardinal(FCopy) + (Addr - FCopyLo))^, Buf, Size);
  end
  else
    Result := ReadMemRaw(Addr, Buf, Size);
end;

function TStackWalker.ProcAt(Addr: Cardinal; out Start: Cardinal): Boolean;
begin
  Start := 0;
  Result := False;
end;

function TStackWalker.IsRetInstr(Addr: Cardinal): Boolean;
var
  B: Byte;
begin
  Result := ReadCode(Addr, B, 1) and ((B = $C3) or (B = $C2));
end;

function TStackWalker.ReadCode(Addr: Cardinal; var Buf; Size: Integer): Boolean;
begin
  Result := ReadMemRaw(Addr, Buf, Size);
end;

function TStackWalker.IsReturnAddr(Addr: Cardinal; out CallTarget: Cardinal): Boolean;
var
  B: TCallBytes;
  Tgt, Slot: Cardinal;
begin
  Result := False;
  CallTarget := 0;
  if (Addr < $10008) or not IsCodeAddr(Addr) then Exit;
  if not ReadCode(Addr - 8, B, 8) then Exit;
  // call rel32 into code
  if RelCallBefore(B, Addr, Tgt) and IsCodeAddr(Tgt) then
  begin
    CallTarget := Tgt;
    Result := True;
    Exit;
  end;
  // call r/m32; through an import slot the target can be read
  Result := IndirectCallBefore(B, Slot);
  if Result and (Slot <> 0) then
    if ReadMem(Slot, Tgt, 4) and IsCodeAddr(Tgt) then CallTarget := Tgt;
end;

function TStackWalker.ThunkTarget(Addr: Cardinal): Cardinal;
var
  B: array[0..5] of Byte;
  P: Cardinal;
begin
  Result := 0;
  if not ReadCode(Addr, B, 6) then Exit;
  if (B[0] = $FF) and (B[1] = $25) then
  begin
    P := PCardinal(@B[2])^;
    if not ReadMem(P, Result, 4) then Result := 0;
  end
  else if B[0] = $E9 then
    Result := Addr + 5 + Cardinal(PInteger(@B[1])^)
  else if B[0] = $EB then
    Result := Addr + 2 + Cardinal(Integer(ShortInt(B[1])));
end;

function TStackWalker.FindProcStart(Addr: Cardinal; out ProcStart: Cardinal; out Framed: Boolean): Boolean;
var
  B: array[0..2] of Byte;
begin
  Framed := False;
  Result := ProcAt(Addr, ProcStart);
  if Result and ReadCode(ProcStart, B, 3) then
    Framed := (B[0] = $55) and (B[1] = $8B) and (B[2] = $EC);
end;

function TStackWalker.WalkFrames(TLB, EIP, EBP, ESP: Cardinal; Max: Integer): TFrameExArray;
var
  StackTop: Cardinal;
begin
  StackTop := 0;
  if TLB <> 0 then ReadMem(TLB + 4, StackTop, 4);
  Result := WalkStack(StackTop, EIP, EBP, ESP, Max, False);
end;

function TStackWalker.WalkCopy(Raw: Pointer; Count: Integer; StackTop, EIP, EBP, ESP: Cardinal; Max: Integer;
  FirstAfterCall: Boolean): TFrameExArray;
begin
  if Count < 0 then Count := 0;
  FCopy := Raw;
  FCopyLo := ESP;
  FCopyHi := ESP + Cardinal(Count) * 4;
  FCopyTop := StackTop;
  if FCopyTop < FCopyHi then FCopyTop := FCopyHi;
  try
    Result := WalkStack(StackTop, EIP, EBP, ESP, Max, FirstAfterCall);
  finally
    FCopy := nil;
  end;
end;

function TStackWalker.WalkStack(StackTop, EIP, EBP, ESP: Cardinal; Max: Integer;
  FirstAfterCall: Boolean): TFrameExArray;
var
  N: Integer;
  RetLoc, Ret, CallerEBP, ProcStart, Tgt, Best, A, V, LookAddr: Cardinal;
  HaveProc, Framed, Found, EbpOK, EbpExact, BestExact, Exact: Boolean;
  Chunk: array[0..1023] of Cardinal;
  ChunkBase: Cardinal;
  ChunkValid: Boolean;
  ScanEnd: Cardinal;
  ExtraAfterBest: Integer;
  Res: TFrameExArray;

  function StackWord(Addr: Cardinal; out W: Cardinal): Boolean;
  begin
    if not ChunkValid or (Addr < ChunkBase) or (Addr + 4 > ChunkBase + SizeOf(Chunk)) then
    begin
      ChunkBase := Addr;
      ChunkValid := ReadMem(ChunkBase, Chunk, SizeOf(Chunk));
      if not ChunkValid then
      begin
        Result := ReadMem(Addr, W, 4);
        Exit;
      end;
    end;
    W := Chunk[(Addr - ChunkBase) shr 2];
    Result := True;
  end;

  function TargetMatches(Target: Cardinal): Boolean;
  begin
    Result := (Target = ProcStart) or (ThunkTarget(Target) = ProcStart);
  end;

  { no symbols for the code at Addr: a call is taken to be the one that entered it when its
    target (followed through jump thunks) lies shortly before Addr }
  function CalleeNear(Target, Addr: Cardinal): Boolean;
  var
    Hop: Integer;
    Next: Cardinal;
  begin
    for Hop := 1 to 3 do
    begin
      Next := ThunkTarget(Target);
      if (Next = 0) or not IsCodeAddr(Next) then Break;
      Target := Next;
    end;
    Result := (Target <= Addr) and (Addr - Target < $4000);
  end;

begin
  Res := nil;
  N := 0;
  if (StackTop <= ESP) or (StackTop - ESP > $4000000) then StackTop := ESP + $100000;
  ChunkValid := False;
  ChunkBase := 0;
  while N < Max do
  begin
    SetLength(Res, N + 1);
    Res[N].Addr := EIP;
    Res[N].EBP := EBP;
    Res[N].ESP := ESP;
    Res[N].RetLoc := 0;
    if (ESP >= StackTop) or (EIP < $10000) then Break;
    { the first frame's EIP is the instruction itself, unless it is a return address too }
    Exact := (N = 0) and not FirstAfterCall;
    if Exact then LookAddr := EIP else LookAddr := EIP - 1;
    HaveProc := FindProcStart(LookAddr, ProcStart, Framed);
    Found := False;
    RetLoc := 0;
    CallerEBP := EBP;
    if Exact then
    begin
      // exact instruction pointer: prologue / return instruction special cases
      if HaveProc and Framed then
      begin
        if EIP = ProcStart then
        begin
          RetLoc := ESP;
          CallerEBP := EBP;
          Found := True;
        end
        else if EIP = ProcStart + 1 then
        begin
          RetLoc := ESP + 4;
          if not ReadMem(ESP, CallerEBP, 4) then CallerEBP := EBP;
          Found := True;
        end;
      end;
      { a return, or a call through a bad pointer into what is no code: the return address is on top }
      if not Found and (not IsCodeAddr(EIP) or IsRetInstr(EIP)) then
      begin
        RetLoc := ESP;
        CallerEBP := EBP;
        Found := True;
      end;
      if Found and not (ReadMem(RetLoc, Ret, 4) and IsReturnAddr(Ret, Tgt)) then Found := False;
    end;
    // candidate through the EBP chain
    EbpOK := False;
    EbpExact := False;
    if not Found and (EBP >= ESP) and (EBP + 8 <= StackTop) and ((EBP and 3) = 0) and
      ReadMem(EBP + 4, Ret, 4) and IsReturnAddr(Ret, Tgt) then
    begin
      EbpOK := True;
      EbpExact := not HaveProc or (Tgt = 0) or TargetMatches(Tgt);
    end;
    if not Found and EbpOK and EbpExact and HaveProc and Framed then
    begin
      RetLoc := EBP + 4;
      if not ReadMem(EBP, CallerEBP, 4) then CallerEBP := 0;
      Found := True;
    end;
    if not Found then
    begin
      // scan the stack for a plausible return address
      Best := 0;
      BestExact := False;
      ExtraAfterBest := 0;
      A := (ESP + 3) and not Cardinal(3);
      ScanEnd := A + $8000;
      if ScanEnd > StackTop then ScanEnd := StackTop;
      if EbpOK and (EBP + 8 < ScanEnd) and (Framed or not HaveProc) then ScanEnd := EBP + 8;
      while A + 4 <= ScanEnd do
      begin
        if not StackWord(A, V) then Break;
        if (V >= $10000) and IsCodeAddr(V) and IsReturnAddr(V, Tgt) then
        begin
          if not HaveProc then
          begin
            // module without symbols (system DLL, runtime package)
            if (Tgt <> 0) and CalleeNear(Tgt, LookAddr) then
            begin
              Best := A;
              BestExact := True;
              Break;
            end;
            if (Tgt = 0) and (Best = 0) and not EbpOK then Best := A;

          end
          else if (Tgt <> 0) and TargetMatches(Tgt) then
          begin
            Best := A;
            BestExact := True;
            Break;
          end;
          if HaveProc and (Tgt = 0) and (Best = 0) then Best := A;     // indirect call: possible
        end;
        if Best <> 0 then
        begin
          Inc(ExtraAfterBest);
          if ExtraAfterBest > 96 then Break;
        end;
        Inc(A, 4);
      end;
      if (Best <> 0) and EbpOK and not BestExact and (Best >= EBP) then Best := 0;
      if (Best <> 0) and EbpOK and (Best = EBP + 4) then Best := 0;    // that is the frame pointer's own slot
      if Best <> 0 then
      begin
        RetLoc := Best;
        Found := True;
        CallerEBP := EBP;
        if HaveProc and Framed and (RetLoc >= ESP + 4) and (not Exact or (EIP >= ProcStart + 3)) then
        begin
          // a framed routine saved the caller's EBP right below its return address, and its
          // own frame pointer is the address of that slot
          if ReadMem(RetLoc - 4, V, 4) and (V > RetLoc) and (V < StackTop) and ((V and 3) = 0) then
          begin
            CallerEBP := V;
            Res[N].EBP := RetLoc - 4;
          end;
        end;
      end
      else if EbpOK then
      begin
        // nothing better: trust the frame pointer
        RetLoc := EBP + 4;
        if not ReadMem(EBP, CallerEBP, 4) then CallerEBP := 0;
        Found := True;
      end;
    end;
    if not Found or not ReadMem(RetLoc, Ret, 4) then Break;
    Res[N].RetLoc := RetLoc;
    // frames must move up the stack (which also keeps the walk from running in circles)
    if RetLoc + 4 <= ESP then Break;
    ESP := RetLoc + 4;
    EBP := CallerEBP;
    EIP := Ret;
    Inc(N);
  end;
  Result := Res;
end;

function TOwnStackWalker.ReadMemRaw(Addr: Cardinal; var Buf; Size: Integer): Boolean;
begin
  Result := ReadOwnMem(Addr, Buf, Size);
end;

function TOwnStackWalker.IsCodeAddr(Addr: Cardinal): Boolean;
var
  Base, Region: Cardinal;
begin
  Result := OwnCodeRegion(Addr, Base, Region);
end;

function TOwnStackWalker.ProcAt(Addr: Cardinal; out Start: Cardinal): Boolean;
var
  Base, Region: Cardinal;
begin
  Start := 0;
  Result := OwnCodeRegion(Addr, Base, Region) and SymbolProcStart(Base, Addr, Start);
end;
{$ELSE}
type
  PRuntimeFunction = Pointer;

function RtlLookupFunctionEntry(ControlPc: TCodeAddr; out ImageBase: TCodeAddr;
  HistoryTable: Pointer): PRuntimeFunction; stdcall; external kernel32;
function RtlVirtualUnwind(HandlerType: DWORD; ImageBase, ControlPc: TCodeAddr; FunctionEntry: PRuntimeFunction;
  ContextRecord: PContext; out HandlerData: Pointer; out EstablisherFrame: TCodeAddr;
  ContextPointers: Pointer): Pointer; stdcall; external kernel32;
procedure RtlCaptureContext(ContextRecord: PContext); stdcall; external kernel32;

function AlignContext(var Buf: TContextBuf): PContext;
begin
  Result := PContext((TCodeAddr(@Buf) + 15) and not TCodeAddr(15));
end;

{ Ctx unwound to its caller's frame: False when the stack cannot be read or its pointer does not grow, or reaches
  StackTop (0 unknown) }
function UnwindStep(Ctx: PContext; StackTop: TCodeAddr): Boolean;
var
  Fn: PRuntimeFunction;
  ImageBase, Frame, Sp: TCodeAddr;
  Data: Pointer;
begin
  Result := False;
  Sp := Ctx^.Rsp;
  Fn := RtlLookupFunctionEntry(Ctx^.Rip, ImageBase, nil);
  if Fn <> nil then
    RtlVirtualUnwind(0, ImageBase, Ctx^.Rip, Fn, Ctx, Data, Frame, nil)    // UNW_FLAG_NHANDLER
  else
  begin
    { a leaf routine: its return address on the top of the stack }
    if not ReadOwnMem(Ctx^.Rsp, Ctx^.Rip, SizeOf(TCodeAddr)) then Exit;
    Inc(Ctx^.Rsp, SizeOf(TCodeAddr));
  end;
  Result := (Ctx^.Rsp > Sp) and ((StackTop = 0) or (Ctx^.Rsp < StackTop));
end;

function UnwindFrames(Ctx: PContext; Buf: PCodeAddr; Max: Integer; StackTop: TCodeAddr): Integer;
begin
  Result := 0;
  while (Result < Max) and (Ctx^.Rip <> 0) do
  begin
    Buf^ := Ctx^.Rip;
    Inc(Buf);
    Inc(Result);
    if not UnwindStep(Ctx, StackTop) then Break;
  end;
end;

function CurrentFrames(Buf: PCodeAddr; Max: Integer): Integer;
var
  CtxBuf: TContextBuf;
  Ctx: PContext;
  Top: TCodeAddr;
begin
  Result := 0;
  Ctx := AlignContext(CtxBuf);
  RtlCaptureContext(Ctx);
  Top := ThreadStackTop;
  { the context is this routine's own: its frame is left out }
  if UnwindStep(Ctx, Top) then Result := UnwindFrames(Ctx, Buf, Max, Top);
end;
function ThreadStackTop: TCodeAddr;
asm
  mov rax, gs:[8]
end;
{$ENDIF}
{ ---------------------------------------------------------------- a module's imports }

type
  PImportDescriptor = ^TImportDescriptor;
  TImportDescriptor = packed record
    OriginalFirstThunk: DWORD;
    TimeDateStamp: DWORD;
    ForwarderChain: DWORD;
    Name: DWORD;
    FirstThunk: DWORD;
  end;

function RedirectImport(Module: HMODULE; Target, Replacement: Pointer): Integer;
var
  Nt: PImageNtHeaders;
  Dir: TImageDataDirectory;
  Desc: PImportDescriptor;
  Slot: ^Pointer;
  Old: DWORD;
begin
  Result := 0;
  if (Module = 0) or (Target = nil) or (PImageDosHeader(Module).e_magic <> IMAGE_DOS_SIGNATURE) then Exit;
  Nt := PImageNtHeaders(ModuleNtHeaders(Module));
  if Nt.Signature <> IMAGE_NT_SIGNATURE then Exit;
  Dir := Nt.OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT];
  if Dir.VirtualAddress = 0 then Exit;
  Desc := PImportDescriptor(TCodeAddr(Module) + Dir.VirtualAddress);
  while Desc.Name <> 0 do
  begin
    if Desc.FirstThunk <> 0 then
    begin
      Slot := Pointer(TCodeAddr(Module) + Desc.FirstThunk);
      while Slot^ <> nil do
      begin
        if (Slot^ = Target) and VirtualProtect(Slot, SizeOf(Pointer), PAGE_READWRITE, Old) then
        begin
          Slot^ := Replacement;
          VirtualProtect(Slot, SizeOf(Pointer), Old, Old);
          Inc(Result);
        end;
        Inc(Slot);
      end;
    end;
    Inc(Desc);
  end;
end;

{ ---------------------------------------------------------------- the symbol table }

function ModuleNtHeaders(Module: HMODULE): TCodeAddr;
begin
  Result := Module + PCardinal(Module + $3C)^;
end;

function ModuleSymbols(Module: HMODULE): PSymHeader;
const
  SecName: array[0..7] of AnsiChar = SymSectionName + #0;
var
  PE, Sec: TCodeAddr;
  I, N: Integer;
  VSize: Cardinal;
  H: PSymHeader;

  { Count records of Size at Ofs lie in the section }
  function Fits(Ofs, Count, Size: Cardinal): Boolean;
  begin
    Result := (Ofs <= VSize) and (Count <= (VSize - Ofs) div Size);
  end;

begin
  Result := nil;
  if Module = 0 then Exit;
  try
    if PWord(Module)^ <> $5A4D then Exit;                          // 'MZ'
    PE := ModuleNtHeaders(Module);
    if PCardinal(PE)^ <> $00004550 then Exit;                      // 'PE'#0#0
    N := PWord(PE + 6)^;
    Sec := PE + 24 + PWord(PE + 20)^;
    for I := 0 to N - 1 do
    begin
      if CompareMem(Pointer(Sec), @SecName, SizeOf(SecName)) then
      begin
        VSize := PCardinal(Sec + 8)^;
        H := PSymHeader(Module + PCardinal(Sec + 12)^);
        if (VSize >= SizeOf(TSymHeader)) and (H^.Magic = SymMagic) and (H^.Version = SymVersion) and
           Fits(H^.ProcOfs, H^.ProcCount, SizeOf(TSymProc)) and Fits(H^.LineOfs, H^.LineCount, SizeOf(TSymLine)) and
           Fits(H^.FileOfs, H^.FileCount, 4) and Fits(H^.StrOfs, H^.StrSize, 1) then
          Result := H;
        Exit;
      end;
      Inc(Sec, 40);
    end;
  except
    Result := nil;
  end;
end;

{ the last of Count 8-byte records at Ofs of the symbol table H whose RVA (their first DWORD) is at
  most R; -1 none }
function SymLastAtMost(H: PSymHeader; Ofs, Count, R: Cardinal): Integer;
var
  Lo, Hi, Mid: Integer;
begin
  Result := -1;
  Lo := 0;
  Hi := Integer(Count) - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if PCardinal(TCodeAddr(H) + Ofs + Cardinal(Mid) * 8)^ <= R then
    begin
      Result := Mid;
      Lo := Mid + 1;
    end
    else
      Hi := Mid - 1;
  end;
end;

function SymbolProcStart(Module: HMODULE; Addr: TCodeAddr; out Start: TCodeAddr): Boolean;
var
  H: PSymHeader;
  P: Integer;
begin
  Start := 0;
  Result := False;
  H := ModuleSymbols(Module);
  if (H = nil) or (Addr <= Module) then Exit;
  P := SymLastAtMost(H, H^.ProcOfs, H^.ProcCount, Cardinal(Addr - Module));
  if P < 0 then Exit;
  Start := Module + PCardinal(TCodeAddr(H) + H^.ProcOfs + Cardinal(P) * SizeOf(TSymProc))^;
  Result := True;
end;

function ModuleSymbol(Module: HMODULE; Addr: TCodeAddr; AfterCall: Boolean): string;
var
  H: PSymHeader;
  Procs: ^TSymProc;
  Lines: ^TSymLine;
  R: Cardinal;
  Base, Region: TCodeAddr;
  P, L: Integer;

  function Str(Ofs: Cardinal): string;
  begin
    if Ofs < H^.StrSize then Result := string(PAnsiChar(TCodeAddr(H) + H^.StrOfs + Ofs)) else Result := '?';
  end;

begin
  Result := '';
  H := ModuleSymbols(Module);
  if (H = nil) or (Addr <= Module) then Exit;
  R := Cardinal(Addr - Module);
  if AfterCall then Dec(R);
  { code only: an address of the module's data names no routine }
  if not OwnCodeRegion(Module + R, Base, Region) then Exit;
  try
    P := SymLastAtMost(H, H^.ProcOfs, H^.ProcCount, R);
    if P < 0 then Exit;
    Procs := Pointer(TCodeAddr(H) + H^.ProcOfs + Cardinal(P) * SizeOf(TSymProc));
    Result := Str(Procs^.Name);
    L := SymLastAtMost(H, H^.LineOfs, H^.LineCount, R);
    if L >= 0 then
    begin
      Lines := Pointer(TCodeAddr(H) + H^.LineOfs + Cardinal(L) * SizeOf(TSymLine));
      { a line of this routine only }
      if (Lines^.RVA >= Procs^.RVA) and (Lines^.LineFile shr SymLineBits < H^.FileCount) then
      begin
        Result := Format('%s (%s, line %d)', [Result,
          Str(PCardinal(TCodeAddr(H) + H^.FileOfs + (Lines^.LineFile shr SymLineBits) * 4)^),
          Lines^.LineFile and SymMaxLine]);
        Exit;
      end;
    end;
    Result := Format('%s + $%x', [Result, Cardinal(Addr - Module) - Procs^.RVA]);
  except
    Result := '';
  end;
end;

{ ---------------------------------------------------------------- the system }

{ Windows' version key, read in the 64-bit view on 64-bit Windows: its DisplayVersion ("25H2") and
  UBR (the update build revision); '' / -1 when a value is missing (Windows before 10) }
procedure ReadWindowsRelease(out DisplayVersion: string; out Revision: Integer);
var
  Key: HKEY;
  Kind, Size, Value: DWORD;
  Buf: array[0..63] of Char;
begin
  DisplayVersion := '';
  Revision := -1;
  if RegOpenKeyEx(HKEY_LOCAL_MACHINE, 'SOFTWARE\Microsoft\Windows NT\CurrentVersion', 0,
    KEY_READ or KEY_WOW64_64KEY, Key) <> ERROR_SUCCESS then Exit;
  try
    Size := SizeOf(Buf) - SizeOf(Char);
    if (RegQueryValueEx(Key, 'DisplayVersion', nil, @Kind, @Buf, @Size) = ERROR_SUCCESS) and
      (Kind = REG_SZ) then
    begin
      Buf[Size div SizeOf(Char)] := #0;
      DisplayVersion := Trim(Buf);
    end;
    Size := SizeOf(Value);
    if (RegQueryValueEx(Key, 'UBR', nil, @Kind, @Value, @Size) = ERROR_SUCCESS) and
      (Kind = REG_DWORD) then Revision := Value;
  finally
    RegCloseKey(Key);
  end;
end;

function WindowsDescription: string;
var
  Major, Minor, Build: Cardinal;
  Release, Name: string;
  Revision: Integer;
  ProcessMachine, NativeMachine: Word;
begin
  if not GetRealWindowsVersion(Major, Minor, Build) then
  begin
    Result := 'Windows';
    Exit;
  end;
  if (Major = 10) and (Build >= 22000) then Name := 'Windows 11'
  else if Major = 10 then Name := 'Windows 10'
  else if (Major = 6) and (Minor = 3) then Name := 'Windows 8.1'
  else if (Major = 6) and (Minor = 2) then Name := 'Windows 8'
  else if (Major = 6) and (Minor = 1) then Name := 'Windows 7'
  else if (Major = 6) and (Minor = 0) then Name := 'Windows Vista'
  else if (Major = 5) and (Minor = 2) then Name := 'Windows XP x64 / Server 2003'
  else if (Major = 5) and (Minor = 1) then Name := 'Windows XP'
  else if (Major = 5) and (Minor = 0) then Name := 'Windows 2000'
  else Name := Format('Windows %d.%d', [Major, Minor]);
  ReadWindowsRelease(Release, Revision);
  if Release <> '' then Name := Name + ' ' + Release;
  if Revision >= 0 then
    Result := Format('%s (build %d.%d)', [Name, Build, Revision])
  else
    Result := Format('%s (build %d)', [Name, Build]);
  if IsWow64Process2(GetCurrentProcess, ProcessMachine, @NativeMachine) then
    case NativeMachine of
      IMAGE_FILE_MACHINE_AMD64: Result := Result + ', x64';
      IMAGE_FILE_MACHINE_ARM64: Result := Result + ', ARM64';
      IMAGE_FILE_MACHINE_I386: Result := Result + ', x86';
    end;
end;

function FileVersionOf(const FileName: string): string;
var
  Size, Dummy: DWORD;
  Buf: string;
  Fixed: PVSFixedFileInfo;
  Len: UINT;
begin
  Result := '';
  Size := GetFileVersionInfoSize(PChar(FileName), Dummy);
  if Size = 0 then Exit;
  SetLength(Buf, Size);
  if not GetFileVersionInfo(PChar(FileName), 0, Size, PChar(Buf)) then Exit;
  if not VerQueryValue(PChar(Buf), '\', Pointer(Fixed), Len) or (Len < SizeOf(TVSFixedFileInfo)) then Exit;
  if Fixed^.dwSignature <> $FEEF04BD then Exit;
  Result := Format('%d.%d.%d.%d', [HiWord(Fixed^.dwFileVersionMS), LoWord(Fixed^.dwFileVersionMS),
    HiWord(Fixed^.dwFileVersionLS), LoWord(Fixed^.dwFileVersionLS)]);
end;

function MonitorLine(Monitor: HMONITOR; DC: HDC; R: PRect; Data: LPARAM): BOOL; stdcall;
var
  Info: TMonitorInfo;
  Dpi: Integer;
  S: string;
begin
  Result := True;
  FillChar(Info, SizeOf(Info), 0);
  Info.cbSize := SizeOf(Info);
  { MultiMon's GetMonitorInfo loads a name user32 does not export: its A function }
  if not GetMonitorInfoA(Monitor, @Info) then Exit;
  Dpi := GetDpiForMonitorHandle(Monitor);
  with Info.rcMonitor do
    S := Format('%d x %d at (%d, %d), %d dpi (%d %%)', [Right - Left, Bottom - Top, Left, Top, Dpi,
      MulDiv(Dpi, 100, 96)]);
  if Info.dwFlags and MONITORINFOF_PRIMARY <> 0 then S := S + ', primary';
  PString(Data)^ := PString(Data)^ + S + #13#10;
end;

function MonitorsDescription: string;
begin
  Result := '';
  EnumDisplayMonitors(0, nil, @MonitorLine, LPARAM(@Result));
end;

procedure ReportCaughtError(const Context: string; E: TObject; const Text: string);
begin
  if not Assigned(ErrorReportProc) then Exit;
  if (E = nil) and (Text = '') then E := ExceptObject;
  try
    ErrorReportProc(Context, Text, E);
  except
    { the log never adds an error of its own }
  end;
end;

initialization

finalization
  RemoveStackCaptures;

end.
