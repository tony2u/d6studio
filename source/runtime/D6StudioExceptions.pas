{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit D6StudioExceptions;

{ Exception reports of a program. D6 Studio links this unit and SdDiag into a program whose project has
  Project | Options | Linker | Report unhandled exceptions; the program's own sources do not name them.
  D6S_VCL is defined when the program uses Forms.

  SdDiag's stack captures keep the stacks of the latest exceptions of every thread. When an exception
  reaches the top - the VCL's Application.HandleException with no handler of the program's own, or
  System's ExceptProc (a console program's main block, a thread of BeginThread, a GUI program's main
  block outside Application.Run) - the report is made:
  - its stack: its capture walked as the debugger walks a stack (SdDiag's TOwnStackWalker), which keeps
    a return address only when its call leads to the routine of the frame above, where it can tell;
  - the exceptions before it (the other captures), newest first;
  - every other thread's stack, each thread suspended while its stack is copied;
  - the modules with their base, size, file version and PE checksum;
  - the system: Windows, the code pages, the memory, the monitors, the program's running time.
  An address is written as its module and its offset from the module's base (SdDiag.StackFrameFormat),
  which a detailed map file of the same build resolves into a routine and a line.
  In a Win64 program (dcc64, CPUX64) a stack is the frames its context unwinds to by the modules' unwind data
  (SdDiag.UnwindFrames): a capture's, another thread's while it is suspended, the current one's.

  The report is appended to <program>.crash.txt beside the program (UTF-8 with a byte order mark),
  else to <local application data>\<program>\<program>.crash.txt; each report begins with ReportHeader.
  A program with a window shows the error in a task dialog - the stack under its details, Copy Report,
  a link to the file -, a console program writes the error and the report's file to its standard
  error. An exception that ends the program ends it with exit code 1, as SysUtils' handler does.

  The VCL's Application.OnException is this unit's while the program sets none: one the program sets
  later, and a TApplicationEvents with an OnException, handle their exceptions themselves (the unit
  takes them back when no TApplicationEvents has an OnException). A TThread's exception stays in its
  FatalException, as the VCL keeps it. }

interface

const
  { the first line of every report in the file }
  ReportHeader = '==== D6 Studio exception report ====';

implementation

uses
  Windows, SysUtils, TlHelp32, CommCtrl, ShellAPI, ShlObj, WindowsEx, SdDiag
  {$IFDEF UNICODE}, KnownFolders{$ENDIF}
  {$IFDEF D6S_VCL}, Classes, Forms, AppEvnts{$ENDIF};

const
  MaxFrames = 48;                // frames of the reported exception's stack and of a thread's
  MaxFramesBefore = 12;          // frames of an exception before it
  MaxBefore = 5;
  MaxThreadRaw = 4096;           // stack DWORDs read of another thread (16 KB)
  CopyButtonId = 100;

type
  TModuleInfo = record
    Base: TCodeAddr;
    Size: Cardinal;
    Name, Path: string;
  end;

  { what the dialog's callback needs }
  TDialogData = record
    Report: WideString;
    FilePath: WideString;
  end;
  PDialogData = ^TDialogData;

{$IFDEF D6S_VCL}
  { takes Application.OnException while the program has none of its own }
  TAppHook = class
  private
    FPrevious: TExceptionEvent;
    FInPrevious: Boolean;        // FPrevious is running: a call from it is its chaining to the handler it replaced
  public
    procedure AppException(Sender: TObject; E: Exception);
  end;

  TAppEventsAccess = class(TCustomApplicationEvents);
{$ENDIF}

var
  Modules: array of TModuleInfo;
  Reporting: Integer;            // reports being made (InterlockedIncrement)
  OldExceptProc: Pointer;
{$IFDEF D6S_VCL}
  AppHook: TAppHook;
{$ENDIF}

{ ---------------------------------------------------------------- modules and frames }

{ a field of a loaded module's PE header: Offset from the start of its NT headers (80 the image's
  size, 88 its checksum) }
function PeField(Base: TCodeAddr; Offset: Integer): Cardinal;
begin
  Result := PCardinal(ModuleNtHeaders(Base) + TCodeAddr(Offset))^;
end;

{ the loaded modules; when the system gives no list, the program alone }
procedure ReadModules;
const
  Tries = 10;
var
  Snap: THandle;
  M: TModuleEntry32;
  N, Attempt: Integer;
  Buf: array[0..MAX_PATH] of Char;
begin
  Modules := nil;
  { the snapshot fails with ERROR_BAD_LENGTH while another thread loads or unloads a module: again }
  for Attempt := 1 to Tries do
  begin
    Snap := CreateToolhelp32Snapshot(TH32CS_SNAPMODULE, GetCurrentProcessId);
    if Snap <> INVALID_HANDLE_VALUE then
    try
      M.dwSize := SizeOf(M);
      if Module32First(Snap, M) then
        repeat
          N := Length(Modules);
          SetLength(Modules, N + 1);
          Modules[N].Base := TCodeAddr(M.modBaseAddr);
          Modules[N].Size := M.modBaseSize;
          Modules[N].Name := M.szModule;
          Modules[N].Path := M.szExePath;
        until not Module32Next(Snap, M);
    finally
      CloseHandle(Snap);
    end;
    if Modules <> nil then Exit;
    Sleep(10);
  end;
  SetLength(Modules, 1);
  Modules[0].Base := HInstance;
  Modules[0].Size := PeField(HInstance, 80);
  SetString(Modules[0].Path, Buf, GetModuleFileName(HInstance, Buf, Length(Buf)));
  Modules[0].Name := ExtractFileName(Modules[0].Path);
end;

{ a frame: its module, its offset, and the routine and line when the module has a symbol table.
  AfterCall: Addr is a return address }
function FrameLine(Addr: TCodeAddr; AfterCall: Boolean): string;
var
  I: Integer;
  Sym: string;
begin
  for I := 0 to High(Modules) do
    if (Addr >= Modules[I].Base) and (Addr - Modules[I].Base < Modules[I].Size) then
    begin
      Result := Format(StackFrameFormat, [Modules[I].Name, Addr - Modules[I].Base]);
      Sym := ModuleSymbol(Modules[I].Base, Addr, AfterCall);
      if Sym <> '' then Result := Result + '  ' + Sym;
      Exit;
    end;
  Result := Format(StackFrameFormat, ['?', Addr]);
end;

{$IFDEF CPUX64}
{ Count frames at Buf, one a line; FirstAfterCall: the first is a return address too }
function FramesText(Buf: PCodeAddr; Count: Integer; FirstAfterCall: Boolean; const Indent: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Count - 1 do
  begin
    Result := Result + Indent + FrameLine(Buf^, (I > 0) or FirstAfterCall) + #13#10;
    Inc(Buf);
  end;
end;

function CaptureText(C: PStackCapture; MaxCount: Integer; const Indent: string): string;
var
  N: Integer;
begin
  N := C^.Count;
  if N > MaxCount then N := MaxCount;
  Result := FramesText(@C^.Raw[0], N, C^.AfterCall, Indent);
end;
{$ELSE}
{ the frames of a walked stack, one a line; FirstAfterCall: the first is a return address too }
function FramesText(const F: TFrameExArray; FirstAfterCall: Boolean; const Indent: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(F) do Result := Result + Indent + FrameLine(F[I].Addr, (I > 0) or FirstAfterCall) + #13#10;
end;

{ the frames of a stack's copy - Count DWORDs at Raw from Esp on, below StackTop; Raw nil: the stack
  itself - walked from Eip and Ebp as the debugger walks a stack (AfterCall: Eip is a return address);
  a capture's: CaptureText }
function WalkText(Raw: Pointer; Count: Integer; StackTop, Eip, Ebp, Esp: Cardinal; AfterCall: Boolean;
  MaxCount: Integer; const Indent: string): string;
var
  W: TOwnStackWalker;
  F: TFrameExArray;
begin
  W := TOwnStackWalker.Create;
  try
    F := W.WalkCopy(Raw, Count, StackTop, Eip, Ebp, Esp, MaxCount, AfterCall);
  finally
    W.Free;
  end;
  Result := FramesText(F, AfterCall, Indent);
end;

function CaptureText(C: PStackCapture; MaxCount: Integer; const Indent: string): string;
begin
  Result := WalkText(@C^.Raw[0], C^.Count, C^.StackTop, Cardinal(C^.Addr), C^.Ebp, C^.Esp, C^.AfterCall,
    MaxCount, Indent);
end;
{$ENDIF}
{ the address of a capture's exception is a return address for a Delphi exception (System's raise
  calls on), the faulting instruction for a hardware one; without a capture taken for the first }
function RaisedAfterCall(C: PStackCapture): Boolean;
begin
  Result := (C = nil) or C^.AfterCall;
end;

{ ---------------------------------------------------------------- the report's parts }

function TimeText(const T: TSystemTime): string;
begin
  Result := Format('%.2d:%.2d:%.2d.%.3d', [T.wHour, T.wMinute, T.wSecond, T.wMilliseconds]);
end;

{ the exceptions captured before Current (nil: all of them), newest first; a capture of the object E
  with E's class and message is E raised again }
function BeforeText(Current: PStackCapture; E: TObject): string;
var
  Done: array[0..MaxStackCaptures - 1] of Boolean;
  I, K, Best, Limit: Integer;
  C: PStackCapture;
begin
  Result := '';
  FillChar(Done, SizeOf(Done), 0);
  if Current <> nil then Limit := Current^.Seq else Limit := MaxInt;
  for K := 1 to MaxBefore do
  begin
    Best := -1;
    for I := 0 to MaxStackCaptures - 1 do
    begin
      C := StackCapture(I);
      if Done[I] or (C^.Seq <= 0) or (C^.Seq >= Limit) then Continue;
      if (E is Exception) and (C^.Obj = Pointer(E)) and (C^.Cls = E.ClassType) and
         (Copy(Exception(E).Message, 1, MaxCaptureMsg) = StackCaptureMsg(C)) then Continue;
      if (Best < 0) or (C^.Seq > StackCapture(Best)^.Seq) then Best := I;
    end;
    if Best < 0 then Break;
    Done[Best] := True;
    C := StackCapture(Best);
    Result := Result + Format('  %s  thread %d  %s'#13#10, [TimeText(C^.Time), C^.Thread, StackCaptureTitle(C)]) +
      CaptureText(C, MaxFramesBefore, '    ');
  end;
end;

{ the stack of every other thread of the process, each suspended while it is copied }
function ThreadsText: string;
var
  Snap, H: THandle;
  T: TThreadEntry32;
  MBI: TMemoryBasicInformation;
  N: Integer;
{$IFDEF CPUX64}
  CtxBuf: TContextBuf;
  Ctx: PContext;
  Raw: array of TCodeAddr;
{$ELSE}
  Ctx: TContext;
  Raw: TAddrArray;
  Eip, Ebp, Top, Esp: Cardinal;
{$ENDIF}
begin
  Result := '';
{$IFDEF CPUX64}
  SetLength(Raw, MaxFrames);
{$ELSE}
  SetLength(Raw, MaxThreadRaw);
{$ENDIF}
  Snap := CreateToolhelp32Snapshot(TH32CS_SNAPTHREAD, 0);
  if Snap = INVALID_HANDLE_VALUE then Exit;
  try
    T.dwSize := SizeOf(T);
    if not Thread32First(Snap, T) then Exit;
    repeat
      if (T.th32OwnerProcessID <> GetCurrentProcessId) or (T.th32ThreadID = GetCurrentThreadId) then Continue;
      H := OpenThread(THREAD_SUSPEND_RESUME or THREAD_GET_CONTEXT or THREAD_QUERY_INFORMATION, False,
        T.th32ThreadID);
      if H = 0 then Continue;
      N := 0;
{$IFNDEF CPUX64}
      Eip := 0;
      Ebp := 0;
      Esp := 0;
      Top := 0;
{$ENDIF}
      try
        if SuspendThread(H) = $FFFFFFFF then Continue;
        try
          { nothing is allocated while the thread is suspended: it may hold the heap's lock }
{$IFDEF CPUX64}
          Ctx := AlignContext(CtxBuf);
          FillChar(Ctx^, SizeOf(TContext), 0);
          Ctx^.ContextFlags := CONTEXT_FULL;
          if GetThreadContext(H, Ctx^) and (VirtualQuery(Pointer(Ctx^.Rsp), MBI, SizeOf(MBI)) <> 0) then
            N := UnwindFrames(Ctx, @Raw[0], MaxFrames, TCodeAddr(MBI.BaseAddress) + MBI.RegionSize);
{$ELSE}
          FillChar(Ctx, SizeOf(Ctx), 0);
          Ctx.ContextFlags := CONTEXT_CONTROL;
          if GetThreadContext(H, Ctx) then
          begin
            Eip := Ctx.Eip;
            Ebp := Ctx.Ebp;
            Esp := Ctx.Esp and not 3;
            if VirtualQuery(Pointer(Esp), MBI, SizeOf(MBI)) <> 0 then
            begin
              Top := Cardinal(MBI.BaseAddress) + MBI.RegionSize;
              N := CopyStack(Esp, Top, @Raw[0], MaxThreadRaw);
            end;
          end;
{$ENDIF}
        finally
          ResumeThread(H);
        end;
      finally
        CloseHandle(H);
      end;
      Result := Result + Format('  Thread %d'#13#10, [T.th32ThreadID]);
{$IFDEF CPUX64}
      if N > 0 then Result := Result + FramesText(@Raw[0], N, False, '    ')
{$ELSE}
      if N > 0 then Result := Result + WalkText(@Raw[0], N, Top, Eip, Ebp, Esp, False, MaxFrames, '    ')
{$ENDIF}
      else Result := Result + '    (its stack could not be read)'#13#10;
    until not Thread32Next(Snap, T);
  finally
    CloseHandle(Snap);
  end;
end;

function ModulesText: string;
var
  I: Integer;
  V: string;
begin
  Result := '';
  for I := 0 to High(Modules) do
  begin
    V := FileVersionOf(Modules[I].Path);
    if V = '' then V := '-';
    Result := Result + Format('  %.8x %.8x %-18s %-14s checksum %.8x  %s'#13#10, [Modules[I].Base,
      Modules[I].Size, Modules[I].Name, V, PeField(Modules[I].Base, 88), Modules[I].Path]);
  end;
end;

function SystemText: string;
const
  MB = 1024 * 1024;
  Indent = #13#10'             ';
var
  M: TMemoryStatusEx;
  Created, Exited, Kernel, User: TFileTime;
  Secs: Int64;
  Mons: string;
begin
  Result := '  Windows:   ' + WindowsDescription + #13#10 +
    Format('  Code page: %d (ANSI), %d (OEM)'#13#10, [GetACP, GetOEMCP]);
  FillChar(M, SizeOf(M), 0);
  M.dwLength := SizeOf(M);
  if GlobalMemoryStatusEx(M) then
    Result := Result + Format('  Memory:    %d MB, %d MB free; address space %d MB, %d MB free'#13#10,
      [M.ullTotalPhys div MB, M.ullAvailPhys div MB, M.ullTotalVirtual div MB, M.ullAvailVirtual div MB]);
  Mons := TrimRight(MonitorsDescription);
  if Mons <> '' then Result := Result + '  Monitors:  ' + StringReplace(Mons, #13#10, Indent, [rfReplaceAll]) + #13#10;
  if GetProcessTimes(GetCurrentProcess, Created, Exited, Kernel, User) then
  begin
    GetSystemTimeAsFileTime(Exited);
    Secs := (Int64(Exited) - Int64(Created)) div 10000000;
    Result := Result + Format('  Running:   %d:%.2d:%.2d'#13#10, [Secs div 3600, Secs div 60 mod 60, Secs mod 60]);
  end;
end;

{ ---------------------------------------------------------------- the report }

function ProgramPath: WideString;
var
  Buf: array[0..1023] of WideChar;
begin
  SetString(Result, Buf, GetModuleFileNameW(0, Buf, Length(Buf)));
end;

function ProgramTitle: string;
begin
{$IFDEF D6S_VCL}
  if (Application <> nil) and (Application.Title <> '') then
  begin
    Result := Application.Title;
    Exit;
  end;
{$ENDIF}
  Result := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
end;

function ExceptionTitle(E: TObject): string;
begin
  if E = nil then Result := 'Exception'
  else if E is Exception then Result := E.ClassName + ': ' + Exception(E).Message
  else Result := E.ClassName;
end;

function MakeReport(E: TObject; Addr: Pointer; Fatal: Boolean; out Stack: string): string;
const
  Outcomes: array[Boolean] of string = ('continued', 'ended');
var
  C: PStackCapture;
{$IFDEF CPUX64}
  Frames: array[0..MaxFrames] of TCodeAddr;
  N: Integer;
{$ELSE}
  Frame, Top: Cardinal;
{$ENDIF}
  ThreadName, Version: string;
begin
  ReadModules;
  C := FindStackCapture(E, Addr);
  if C <> nil then
    Stack := CaptureText(C, MaxFrames, '  ')
  else
  begin
    { no capture of it: its address, then the stack as it is now from this routine's caller on - the
      handlers' frames }
{$IFDEF CPUX64}
    N := CurrentFrames(@Frames[0], Length(Frames));
    Stack := '  ' + FrameLine(TCodeAddr(Addr), RaisedAfterCall(C)) + #13#10;
    if N > 1 then Stack := Stack + FramesText(@Frames[1], N - 1, True, '  ');
{$ELSE}
    asm
      mov Frame, ebp
      mov eax, fs:[4]
      mov Top, eax
    end;
    Stack := '  ' + FrameLine(Cardinal(Addr), RaisedAfterCall(C)) + #13#10 +
      WalkText(nil, 0, Top, PCardinal(Frame + 4)^, PCardinal(Frame)^, Frame + 8, True, MaxFrames - 1, '  ');
{$ENDIF}
  end;
  if GetCurrentThreadId = MainThreadID then ThreadName := ' (main)' else ThreadName := '';
  Version := FileVersionOf(ParamStr(0));
  if Version = '' then Version := '-';
  Result := ReportHeader + #13#10 +
    'Time:      ' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + #13#10 +
    'Program:   ' + ParamStr(0) + #13#10 +
    'Version:   ' + Version + #13#10 +
    Format('Build:     checksum %.8x, size %.8x', [PeField(HInstance, 88), PeField(HInstance, 80)]) + #13#10 +
    'Exception: ' + StringReplace(ExceptionTitle(E), #13#10, ' ', [rfReplaceAll]) + #13#10 +
    'Address:   ' + FrameLine(TCodeAddr(Addr), RaisedAfterCall(C)) + #13#10 +
    Format('Thread:    %d%s', [GetCurrentThreadId, ThreadName]) + #13#10 +
    'Outcome:   ' + Outcomes[Fatal] + #13#10 +
    #13#10'Stack:'#13#10 + Stack +
    #13#10'Exceptions before it:'#13#10 + BeforeText(C, E) +
    #13#10'Threads:'#13#10 + ThreadsText +
    #13#10'Modules:'#13#10 + ModulesText +
    #13#10'System:'#13#10 + SystemText;
end;

function AppendTo(const Path: WideString; const Text: string): Boolean;
const
  Bom: array[0..2] of Byte = ($EF, $BB, $BF);
var
  H: THandle;
  Done: Cardinal;
  Bytes: {$IFDEF UNICODE}UTF8String{$ELSE}string{$ENDIF};
begin
  Result := False;
  H := CreateFileW(PWideChar(Path), GENERIC_WRITE, FILE_SHARE_READ, nil, OPEN_ALWAYS,
    FILE_ATTRIBUTE_NORMAL, 0);
  if H = INVALID_HANDLE_VALUE then Exit;
  try
    Bytes := UTF8Encode(WideString(Text)) + #13#10;
    if GetFileSize(H, nil) = 0 then WriteFile(H, Bom, SizeOf(Bom), Done, nil)
    else
    begin
      SetFilePointer(H, 0, nil, FILE_END);
      Bytes := #13#10 + Bytes;
    end;
    Result := WriteFile(H, Bytes[1], Length(Bytes), Done, nil) and (Done = Cardinal(Length(Bytes)));
  finally
    CloseHandle(H);
  end;
end;

{ the report appended to its file: beside the program, else in the user's local application data;
  the file's path, '' when neither could be written }
function SaveReport(const Report: string): WideString;
var
  Exe, Folder, Name, Dir: WideString;
  I: Integer;
begin
  Exe := ProgramPath;
  I := Length(Exe);
  while (I > 0) and (Exe[I] <> '\') do Dec(I);
  Folder := Copy(Exe, 1, I);
  Name := Copy(Exe, I + 1, MaxInt);
  I := Length(Name);
  while (I > 0) and (Name[I] <> '.') do Dec(I);
  if I > 0 then Name := Copy(Name, 1, I - 1);
  Result := Folder + Name + '.crash.txt';
  if AppendTo(Result, Report) then Exit;
  Dir := GetKnownFolderPath(FOLDERID_LocalAppData);
  if Dir <> '' then
  begin
    Dir := Dir + '\' + Name;
    CreateDirectoryW(PWideChar(Dir), nil);
    Result := Dir + '\' + Name + '.crash.txt';
    if AppendTo(Result, Report) then Exit;
  end;
  Result := '';
end;

procedure CopyToClipboard(Wnd: HWND; const Text: WideString);
var
  H: HGLOBAL;
  Size: Integer;
begin
  if not OpenClipboard(Wnd) then Exit;
  try
    EmptyClipboard;
    Size := (Length(Text) + 1) * SizeOf(WideChar);
    H := GlobalAlloc(GMEM_MOVEABLE, Size);
    if H = 0 then Exit;
    Move(PWideChar(Text)^, GlobalLock(H)^, Size);
    GlobalUnlock(H);
    if SetClipboardData(CF_UNICODETEXT, H) = 0 then GlobalFree(H);
  finally
    CloseClipboard;
  end;
end;

function DialogCallback(Wnd: HWND; Msg: UINT; WParam: WPARAM; LParam: LPARAM; Data: LONG_PTR): HRESULT; stdcall;
var
  D: PDialogData;
  Select: WideString;
begin
  Result := S_OK;
  D := PDialogData(Data);
  case Msg of
    TDN_BUTTON_CLICKED:
      if WParam = CopyButtonId then
      begin
        CopyToClipboard(Wnd, D^.Report);
        Result := S_FALSE;       // the dialog stays open
      end;
    TDN_HYPERLINK_CLICKED:
      begin
        Select := '/select,"' + D^.FilePath + '"';
        ShellExecuteW(Wnd, 'open', 'explorer.exe', PWideChar(Select), nil, SW_SHOWNORMAL);
      end;
  end;
end;

{ the error in a task dialog: what happened, the stack under its details, Copy Report, the report's
  file as a link; a message box where the task dialog is not available }
procedure ShowReport(E: TObject; Fatal: Boolean; const Report, Stack: string; const FilePath: WideString);
var
  Config: TTaskDialogConfig;
  Button: TTaskDialogButton;
  Data: TDialogData;
  Title, Instruction, Content, Details, Footer, CopyText: WideString;
  Plain: string;
begin
  Title := ProgramTitle;
  if Fatal then Instruction := Title + ' met an error and must close'
  else Instruction := Title + ' met an unexpected error';
  Content := ExceptionTitle(E);
  Details := Stack;
  if FilePath <> '' then Footer := 'A report was saved to <a href="file">' + FilePath + '</a>.'
  else Footer := 'The report could not be saved: Copy Report puts it on the clipboard.';
  Data.Report := Report;
  Data.FilePath := FilePath;
  CopyText := 'Copy Report';
  Button.nButtonID := CopyButtonId;
  Button.pszButtonText := PWideChar(CopyText);
  FillChar(Config, SizeOf(Config), 0);
  Config.cbSize := SizeOf(Config);
  Config.hwndParent := GetActiveWindow;
  Config.dwFlags := TDF_ENABLE_HYPERLINKS or TDF_ALLOW_DIALOG_CANCELLATION or TDF_POSITION_RELATIVE_TO_WINDOW;
  Config.dwCommonButtons := TDCBF_CLOSE_BUTTON;
  Config.pszWindowTitle := PWideChar(Title);
  Config.pszMainIcon := TD_ERROR_ICON;
  Config.pszMainInstruction := PWideChar(Instruction);
  Config.pszContent := PWideChar(Content);
  Config.cButtons := 1;
  Config.pButtons := @Button;
  Config.nDefaultButton := IDCLOSE;
  Config.pszExpandedInformation := PWideChar(Details);
  Config.pszFooter := PWideChar(Footer);
  Config.pfCallback := DialogCallback;
  Config.lpCallbackData := LONG_PTR(@Data);
  if TaskDialogIndirect(Config, nil, nil, nil) = S_OK then Exit;
  Plain := Instruction + '.'#13#10#13#10 + Content + #13#10#13#10;
  if FilePath <> '' then Plain := Plain + 'A report was saved to ' + FilePath + '.'
  else Plain := Plain + Report;
  MessageBoxW(GetActiveWindow, PWideChar(WideString(Plain)), PWideChar(Title), MB_OK or MB_ICONERROR);
end;

{ the report of E, raised at Addr: made, saved and shown. Fatal: the program ends after it }
procedure ReportException(E: TObject; Addr: Pointer; Fatal: Boolean);
var
  Report, Stack: string;
  FilePath: WideString;
begin
  if InterlockedIncrement(Reporting) > 1 then
  begin
    { a report of another exception is being made: this one goes as the RTL would show it }
    InterlockedDecrement(Reporting);
    ShowException(E, Addr);
    Exit;
  end;
  try
    try
      Report := MakeReport(E, Addr, Fatal, Stack);
      FilePath := SaveReport(Report);
      if IsConsole then
      begin
        ShowException(E, Addr);
        if FilePath <> '' then WriteLn(ErrOutput, 'A report was saved to ', string(FilePath), '.');
      end
      else
      begin
{$IFDEF D6S_VCL}
        if Application <> nil then Application.NormalizeTopMosts;
        try
{$ENDIF}
          ShowReport(E, Fatal, Report, Stack, FilePath);
{$IFDEF D6S_VCL}
        finally
          if Application <> nil then Application.RestoreTopMosts;
        end;
{$ENDIF}
      end;
    except
      ShowException(E, Addr);
    end;
  finally
    InterlockedDecrement(Reporting);
  end;
end;

{ System's handler of an exception nothing handled: the report, then the end of the program with exit
  code 1, as SysUtils' handler ends it }
procedure FatalHandler(ExceptObject: TObject; ExceptAddr: Pointer);
begin
  if not (ExceptObject is EAbort) then ReportException(ExceptObject, ExceptAddr, True);
  Halt(1);
end;

{$IFDEF D6S_VCL}

{ a TApplicationEvents of the application, a form or a data module has an OnException }
function AppEventsHandleExceptions: Boolean;

  function Has(Owner: TComponent): Boolean;
  var
    I: Integer;
  begin
    Result := False;
    if Owner = nil then Exit;
    for I := 0 to Owner.ComponentCount - 1 do
      if (Owner.Components[I] is TCustomApplicationEvents) and
         Assigned(TAppEventsAccess(Owner.Components[I]).OnException) then
      begin
        Result := True;
        Exit;
      end;
  end;

var
  I: Integer;
begin
  Result := Has(Application);
  if Screen = nil then Exit;
  for I := 0 to Screen.FormCount - 1 do Result := Result or Has(Screen.Forms[I]);
  for I := 0 to Screen.DataModuleCount - 1 do Result := Result or Has(Screen.DataModules[I]);
end;

{ the program's own handler is called; TApplicationEvents' only when one of them has an OnException
  (it shows the exception itself otherwise). A handler that calls the one it replaced - this one - gets
  the report, as it would get the VCL's message }
procedure TAppHook.AppException(Sender: TObject; E: Exception);
var
  Prev: TObject;
begin
  if Assigned(FPrevious) and not FInPrevious then
  begin
    Prev := TObject(TMethod(FPrevious).Data);
    if (Prev = nil) or (Prev.ClassName <> 'TMultiCaster') or AppEventsHandleExceptions then
    begin
      FInPrevious := True;
      try
        FPrevious(Sender, E);
      finally
        FInPrevious := False;
      end;
      Exit;
    end;
  end;
  if not (E is EAbort) then ReportException(E, ExceptAddr, False);
end;

{ Application.OnException made this unit's again when the program has set another one since: its
  handler is kept and called first (TAppHook.AppException). SdDiag's StackCaptureHook: in the thread of
  the exception, inside the vectored handler - nothing is allocated }
procedure EnsureAppHook(C: PStackCapture);
begin
  if (C^.Thread <> MainThreadID) or (Application = nil) or (AppHook = nil) then Exit;
  if TMethod(Application.OnException).Code = @TAppHook.AppException then Exit;
  AppHook.FPrevious := Application.OnException;
  Application.OnException := AppHook.AppException;
end;

{$ENDIF}

initialization
  InstallStackCaptures;
  OldExceptProc := ExceptProc;
  ExceptProc := @FatalHandler;
{$IFDEF D6S_VCL}
  AppHook := TAppHook.Create;
  StackCaptureHook := EnsureAppHook;
  if Application <> nil then
  begin
    AppHook.FPrevious := Application.OnException;
    Application.OnException := AppHook.AppException;
  end;
{$ENDIF}

finalization
  RemoveStackCaptures;
  if ExceptProc = @FatalHandler then ExceptProc := OldExceptProc;
{$IFDEF D6S_VCL}
  StackCaptureHook := nil;
  if (Application <> nil) and (TMethod(Application.OnException).Code = @TAppHook.AppException) then
    Application.OnException := AppHook.FPrevious;
  FreeAndNil(AppHook);
{$ENDIF}

end.
