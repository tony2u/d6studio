program LoadPkgs;

{ Loads the packages named on the command line, one at a time, and reports
  whether each one loads. Used by Run-LoadGate.ps1 to prove that the rebuilt
  rtl60/vcl60/... can still satisfy every package Borland ships.

  Usage:
    LoadPkgs [/log=<file>] <bpl> [<bpl> ...]

  Every step is written to the log file *before* it runs and flushed
  immediately, so if a package crashes the process hard (access violation in
  DllMain, finalization, ...) the log still shows which package it was.
  The default log is LoadPkgs.log next to the exe. Nothing is written to the
  log of a previous run unless /log points at it; each line is appended.

  Diagnostics, so that a failure such as "Out of memory" can be placed:
    - the exception class and message, the address it was raised at, and the
      module that address belongs to (VirtualQuery + GetModuleFileName);
    - GetLastError after a load that returned 0;
    - free/total physical and virtual memory, the process working set and
      private bytes, and the RTL heap, before and after every load;
    - the whole module list (exe, exe's dlls and bpls, with base addresses) on
      failure;
    - DELPHI and whether borlndmm.dll / FastMM_FullDebugMode.dll are loaded;
    - an exception raised outside a load (in the host itself) is logged too,
      and the exit code becomes 3, instead of leaving Delphi's runtime-error
      dialog up.

  Exit code: 0 = all loaded, 1 = at least one failed, 2 = bad usage,
             3 = the host itself failed. }

{$APPTYPE CONSOLE}

uses
  Windows, SysUtils, PsAPI;

const
  ExitAllOk      = 0;
  ExitLoadFailed = 1;
  ExitBadUsage   = 2;
  ExitHostError  = 3;

  MaxModules = 1024;

var
  LogPath: string;
  LogSink: Boolean;      { log file usable }

{ ---------------------------------------------------------------------- }

procedure LogRaw(const Line: string);
var
  F: Text;
begin
  if not LogSink then Exit;
  try
    AssignFile(F, LogPath);
    if FileExists(LogPath) then Append(F) else Rewrite(F);
    try
      Writeln(F, Line);
    finally
      CloseFile(F);
    end;
  except
    { logging must never be the reason we fail }
    LogSink := False;
  end;
end;

procedure Log(const S: string);
var
  Line: string;
begin
  try
    Line := FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now) + ' ' + S;
  except
    { never let a failing Format hide the message }
    Line := S;
  end;
  LogRaw(Line);
  try
    Writeln(S);
  except
  end;
end;

function EnvOr(const Name: string): string;
var
  Buf: array[0..1023] of Char;
begin
  if (GetEnvironmentVariable(PChar(Name), Buf, SizeOf(Buf)) > 0) and (Buf[0] <> #0) then
    Result := PChar(@Buf[0])
  else
    Result := '<not set>';
end;

{ one line of memory counters: the process's own figures plus the system's }
function DescribeMemory: string;
var
  MS: TMemoryStatus;
  PM: TProcessMemoryCounters;
begin
  MS.dwLength := SizeOf(MS);
  GlobalMemoryStatus(MS);
  Result := Format('phys %d/%d MB free, virt %d/%d MB free, load %d%%',
    [MS.dwAvailPhys div 1048576, MS.dwTotalPhys div 1048576,
     MS.dwAvailVirtual div 1048576, MS.dwTotalVirtual div 1048576,
     MS.dwMemoryLoad]);
  PM.cb := SizeOf(PM);
  if GetProcessMemoryInfo(GetCurrentProcess, @PM, SizeOf(PM)) then
    Result := Result + Format(', ws %d KB, private %d KB',
      [PM.WorkingSetSize div 1024, PM.PagefileUsage div 1024])
  else
    Result := Result + Format(', GetProcessMemoryInfo error %d', [GetLastError]);
end;

{ the host's RTL heap - with a package that uses FastMM this stays near zero,
  which is itself worth knowing }
function DescribeHeap: string;
var
  HS: THeapStatus;
begin
  try
    HS := GetHeapStatus;
    Result := Format('heap %d KB allocated, %d KB free, %d KB committed',
      [HS.TotalAllocated div 1024, HS.TotalFree div 1024,
       HS.TotalCommitted div 1024]);
  except
    Result := 'heap: GetHeapStatus failed';
  end;
end;

function DescribeAddress(Addr: Pointer): string;
var
  MBI: TMemoryBasicInformation;
  Base: HMODULE;
  Buf: array[0..MAX_PATH] of Char;
begin
  if Addr = nil then
  begin
    Result := 'at nil';
    Exit;
  end;
  Result := 'at ' + IntToHex(Cardinal(Addr), 8);
  Base := 0;
  if VirtualQuery(Addr, MBI, SizeOf(MBI)) = SizeOf(MBI) then
    Base := HMODULE(MBI.AllocationBase);
  if (Base <> 0) and (GetModuleFileName(Base, Buf, SizeOf(Buf)) > 0) then
    Result := Result + Format(' (%s+%s)', [ExtractFileName(Buf),
      IntToHex(Cardinal(Addr) - Cardinal(Base), 8)])
  else
    Result := Result + ' (outside any module)';
end;

function FileDesc(const Path: string): string;
var
  SR: TSearchRec;
begin
  if FindFirst(Path, faAnyFile, SR) = 0 then
  begin
    try
      Result := Format('%d bytes, %s', [SR.Size, DateTimeToStr(FileDateToDateTime(SR.Time))]);
    finally
      FindClose(SR);
    end;
  end
  else
    Result := 'MISSING';
end;

{ log every module the process has mapped; on a failed load this shows which
  dependencies did get in and which one was missing, and on an out-of-memory
  it shows how much the process had loaded already }
procedure LogLoadedModules;
var
  Mods: array[0..MaxModules - 1] of HMODULE;
  Needed, Count: DWORD;
  I: Integer;
  Buf: array[0..MAX_PATH] of Char;
begin
  Log('  loaded modules:');
  Needed := 0;
  if not EnumProcessModules(GetCurrentProcess, LPDWORD(@Mods[0]),
    SizeOf(Mods), Needed) then
  begin
    Log('    (EnumProcessModules failed, error ' + IntToStr(GetLastError) + ')');
    Exit;
  end;
  Count := Needed div SizeOf(HMODULE);
  if Count > DWORD(Length(Mods)) then Count := Length(Mods);
  for I := 0 to Integer(Count) - 1 do
    if GetModuleFileNameEx(GetCurrentProcess, Mods[I], Buf, MAX_PATH) > 0 then
      Log(Format('    %s @%s', [ExtractFileName(Buf),
        IntToHex(Cardinal(Mods[I]), 8)]));
  Log(Format('    (%d module(s))', [Count]));
end;

{ ---------------------------------------------------------------------- }

function ParseLogArg: Boolean;
var
  I: Integer;
  A: string;
begin
  Result := True;
  for I := 1 to ParamCount do
  begin
    A := ParamStr(I);
    if CompareText(Copy(A, 1, 5), '/log=') = 0 then
      LogPath := Copy(A, 6, MaxInt)
    else if A = '/?' then
    begin
      Writeln('usage: LoadPkgs [/log=<file>] <bpl> [<bpl> ...]');
      Result := False;
    end;
  end;
end;

function IsLogArg(const A: string): Boolean;
begin
  Result := (CompareText(Copy(A, 1, 5), '/log=') = 0) or (A = '/?');
end;

{ ---------------------------------------------------------------------- }

var
  I, N, Loaded, Failed: Integer;
  Bpl: string;
  H: HMODULE;

begin
  { no "runtime error" dialogs: a crashing package must not hang the gate }
  SetErrorMode(SEM_FAILCRITICALERRORS or SEM_NOGPFAULTERRORBOX or
    SEM_NOOPENFILEERRORBOX);

  LogPath := ExtractFileDir(ParamStr(0)) + '\LoadPkgs.log';
  LogSink := True;
  if not ParseLogArg then Halt(ExitBadUsage);

  if ParamCount = 0 then
  begin
    Writeln('usage: LoadPkgs [/log=<file>] <bpl> [<bpl> ...]');
    Halt(ExitBadUsage);
  end;

  try
    Log('');
    Log('==== LoadPkgs start ====');
    Log('  exe  : ' + ParamStr(0));
    Log('  cwd  : ' + GetCurrentDir);
    Log('  log  : ' + LogPath);
    Log('  args : ' + IntToStr(ParamCount));
    Log(Format('  os   : Windows %d.%d build %d',
      [Win32MajorVersion, Win32MinorVersion, Win32BuildNumber]));
    Log('  DELPHI: ' + EnvOr('DELPHI'));
    Log(Format('  borlndmm.dll loaded: %d, FastMM_FullDebugMode.dll loaded: %d',
      [Ord(GetModuleHandle('borlndmm.dll') <> 0),
       Ord(GetModuleHandle('FastMM_FullDebugMode.dll') <> 0)]));
    Log('  mem  : ' + DescribeMemory);
    Log('  ' + DescribeHeap);

    N := 0;
    Loaded := 0;
    Failed := 0;
    for I := 1 to ParamCount do
    begin
      if IsLogArg(ParamStr(I)) then Continue;
      Inc(N);
      Bpl := ParamStr(I);
      Log('');
      Log(Format('[%d] %s (%s)', [N, Bpl, FileDesc(Bpl)]));
      Log('    before: ' + DescribeMemory);
      try
        Log('    calling LoadPackage ...');
        H := LoadPackage(Bpl);
        if H = 0 then
        begin
          Inc(Failed);
          Log(Format('    FAIL load returned 0 (GetLastError=%d)', [GetLastError]));
          Log('    after : ' + DescribeMemory + ' | ' + DescribeHeap);
          LogLoadedModules;
        end
        else
        begin
          Inc(Loaded);
          Log('    OK base=' + IntToHex(Cardinal(H), 8));
          Log('    after : ' + DescribeMemory + ' | ' + DescribeHeap);
        end;
      except
        on E: Exception do
        begin
          Inc(Failed);
          Log(Format('    FAIL %s: %s %s', [E.ClassName, E.Message,
            DescribeAddress(ExceptAddr)]));
          Log('    after : ' + DescribeMemory + ' | ' + DescribeHeap);
          try
            LogLoadedModules;
          except
          end;
        end;
      end;
    end;

    Log('');
    Log(Format('==== LoadPkgs done: %d ok, %d failed ====', [Loaded, Failed]));
    if Failed > 0 then ExitCode := ExitLoadFailed else ExitCode := ExitAllOk;
  except
    { an exception outside a load: log it rather than leaving Delphi's
      runtime-error dialog (the gate would see that as a timeout) }
    on E: Exception do
    begin
      Log('');
      Log(Format('HOST FAIL %s: %s %s', [E.ClassName, E.Message,
        DescribeAddress(ExceptAddr)]));
      Log('  mem  : ' + DescribeMemory);
      Log('  ' + DescribeHeap);
      try
        LogLoadedModules;
      except
      end;
      ExitCode := ExitHostError;
    end;
  end;

  Log('==== exiting with code ' + IntToStr(ExitCode) + ' ====');
end.
