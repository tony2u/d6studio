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

  Exit code: 0 = all loaded, 1 = at least one failed, 2 = bad usage. }

{$APPTYPE CONSOLE}

uses
  Windows, SysUtils, PsAPI;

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
begin
  LogRaw(FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now) + ' ' + S);
  try
    Writeln(S);
  except
  end;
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

{ log every *.bpl the loader has mapped; on a failed load this shows which
  dependencies did get in and which one was missing }
procedure LogLoadedModules;
var
  Mods: array[0..1023] of HMODULE;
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
    if (GetModuleFileNameEx(GetCurrentProcess, Mods[I], Buf, MAX_PATH) > 0) and
       (CompareText(ExtractFileExt(Buf), '.bpl') = 0) then
      Log('    ' + ExtractFileName(Buf) + ' @' + IntToHex(Cardinal(Mods[I]), 8));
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
  if not ParseLogArg then Halt(2);

  if ParamCount = 0 then
  begin
    Writeln('usage: LoadPkgs [/log=<file>] <bpl> [<bpl> ...]');
    Halt(2);
  end;

  Log('');
  Log('==== LoadPkgs start ====');
  Log('  exe  : ' + ParamStr(0));
  Log('  cwd  : ' + GetCurrentDir);
  Log('  log  : ' + LogPath);
  Log('  args : ' + IntToStr(ParamCount));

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
    try
      Log('    calling LoadPackage ...');
      H := LoadPackage(Bpl);
      if H = 0 then
      begin
        Inc(Failed);
        Log('    FAIL load returned 0');
        LogLoadedModules;
      end
      else
      begin
        Inc(Loaded);
        Log('    OK base=' + IntToHex(Cardinal(H), 8));
      end;
    except
      on E: Exception do
      begin
        Inc(Failed);
        Log(Format('    FAIL %s: %s (addr %p)', [E.ClassName, E.Message,
          Pointer(ExceptAddr)]));
        LogLoadedModules;
      end;

    end;
  end;

  Log('');
  Log(Format('==== LoadPkgs done: %d ok, %d failed ====', [Loaded, Failed]));
  ExitCode := Ord(Failed > 0);
  Log('==== exiting with code ' + IntToStr(ExitCode) + ' ====');
end.
