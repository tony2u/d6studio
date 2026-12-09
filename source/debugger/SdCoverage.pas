{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdCoverage;

{ D6 Studio's code coverage: which lines of chosen source files a run of a program executed.

  TSdCoverage starts the program under a debug loop of its own, in a thread (the debugger of a process is the thread
  that created it). When the process is made, before any of its code runs, a breakpoint (int 3) goes on the first
  byte of every line the program's debug information has for the files covered: the code read once, the bytes
  replaced in the copy, the copy written back at once. A breakpoint is one-shot:
  its hit is found by a binary search of the addresses, the byte put back and the thread sent back to it - no single
  step, nothing armed again -, so each line costs one debug event at most and the program then runs at full speed.
  Other exceptions go to the program as they would without a debugger.

  The modules and their debug information are TDbgProcessView's, as the debugger's and the profiler's; the process,
  its events, memory and threads a TDbgTarget's, as the debugger's: this machine's, or the 64-bit agent's for a 64-bit
  program (its lines from the program's detailed map). }

interface

uses
  Windows, SysUtils, Classes, SdDbgTD32, SdDbgModules, SdDbgTarget;

type
  { a routine of a covered file: its name ('TClass.Method'), its first line with code, its lines and those run }
  TSdCoverRoutine = record
    Name: string;
    Line: Integer;
    Total, Run: Integer;
  end;

  { the coverage of one source file: its lines with code (1-based, ascending), whether each ran, its routines }
  TSdFileCoverage = class
  public
    FileName: string;
    LineNos: array of Integer;
    LineRun: array of Boolean;
    Routines: array of TSdCoverRoutine;
    function Total: Integer;
    function RunCount: Integer;
  end;

  TSdCoverage = class(TDbgProcessView)
  private
    FExeName, FParams, FWorkDir, FEnv: string;
    FFiles: TStringList;               // the files covered (full names)
    FThread: TThread;
    FStartEvent: THandle;
    FStarted, FRunning, FStopWanted: Boolean;
    FStartError: Cardinal;
    FTarget: TDbgTarget;
    FProcessId: Cardinal;
    FExitCode: Cardinal;
    { the breakpoints, sorted by address (several lines may share one) }
    FAddr: array of TDbgAddr;
    FOrig: array of Byte;
    FHit: array of Boolean;
    FFile: array of Integer;           // index into FFiles
    FLine: array of Integer;
    FProcName: array of string;
    FCount: Integer;
    FOnEnded: TNotifyEvent;
    procedure Loop;
    procedure Instrument(Base: TDbgAddr; const Path: string);
    function CompareAddr(I, J: Integer): Integer;
    procedure SwapAddr(I, J: Integer);
    function Hit(ThreadId: Cardinal; Addr: TDbgAddr): Boolean;
    function FileIndexOf(M: TDbgModule; Src: Integer): Integer;
    procedure ThreadEnded(Sender: TObject);
  protected
    function ReadMemRaw(Addr: Cardinal; var Buf; Size: Integer): Boolean; override;
  public
    function ReadMemAt(Addr: TDbgAddr; var Buf; Size: Integer): Boolean; override;
    { ExeName run with Params in WorkDir and the environment block Env ('' the IDE's); Files: the sources whose lines
      are covered; SourceDirs: where the debug information's source names are looked for; Target: the machine the
      program runs on - the 64-bit agent's for a 64-bit program -, which the coverage frees; nil this one }
    constructor Create(const ExeName, Params, WorkDir, Env: string; Files, SourceDirs: TStrings;
      Target: TDbgTarget = nil);
    destructor Destroy; override;
    { starts the program; False (Error: Windows' error) when it cannot start }
    function Start(out Error: Cardinal): Boolean;
    { ends the program }
    procedure Stop;
    function Running: Boolean;
    { the coverage of the run, a TSdFileCoverage per covered file that has code in the program (the caller owns
      them) - after the program ended }
    procedure TakeResult(List: TList);
    property ProcessId: Cardinal read FProcessId;
    property ExitCode: Cardinal read FExitCode;
    { the program ended, in the thread that made the coverage }
    property OnEnded: TNotifyEvent read FOnEnded write FOnEnded;
  end;

implementation

uses
  SdEncoding, SdHash;

type
  TCoverThread = class(TThread)
  private
    FCoverage: TSdCoverage;
  protected
    procedure Execute; override;
  end;

procedure TCoverThread.Execute;
begin
  FCoverage.Loop;
end;

{ ---------------------------------------------------------------- TSdFileCoverage }

function TSdFileCoverage.Total: Integer;
begin
  Result := Length(LineNos);
end;

function TSdFileCoverage.RunCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(LineRun) do
    if LineRun[I] then Inc(Result);
end;

{ ---------------------------------------------------------------- TSdCoverage }

constructor TSdCoverage.Create(const ExeName, Params, WorkDir, Env: string; Files, SourceDirs: TStrings;
  Target: TDbgTarget);
begin
  inherited Create;
  FExeName := ExeName;
  FParams := Params;
  FWorkDir := WorkDir;
  FEnv := Env;
  FFiles := TStringList.Create;
  FFiles.Assign(Files);
  if SourceDirs <> nil then FSrcDirs.Assign(SourceDirs);
  FTarget := Target;
  if FTarget = nil then FTarget := TDbgLocalTarget.Create;
  FStartEvent := CreateEvent(nil, True, False, nil);
end;

destructor TSdCoverage.Destroy;
begin
  if FThread <> nil then
  begin
    Stop;
    FThread.OnTerminate := nil;
    FThread.WaitFor;
    FThread.Free;
  end;
  CloseHandle(FStartEvent);
  FTarget.Free;
  FFiles.Free;
  inherited;
end;

function TSdCoverage.ReadMemRaw(Addr: Cardinal; var Buf; Size: Integer): Boolean;
begin
  Result := FTarget.ReadMem(Addr, Buf, Size);
end;

function TSdCoverage.ReadMemAt(Addr: TDbgAddr; var Buf; Size: Integer): Boolean;
begin
  Result := FTarget.ReadMem(Addr, Buf, Size);
end;

function TSdCoverage.Start(out Error: Cardinal): Boolean;
var
  T: TCoverThread;
begin
  T := TCoverThread.Create(True);
  T.FCoverage := Self;
  T.OnTerminate := ThreadEnded;
  FThread := T;
  FRunning := True;
  T.Resume;
  WaitForSingleObject(FStartEvent, INFINITE);
  Result := FStarted;
  Error := FStartError;
end;

procedure TSdCoverage.Stop;
begin
  FStopWanted := True;
end;

function TSdCoverage.Running: Boolean;
begin
  Result := FRunning;
end;

procedure TSdCoverage.ThreadEnded(Sender: TObject);
begin
  FRunning := False;
  if Assigned(FOnEnded) then FOnEnded(Self);
end;

procedure TSdCoverage.Loop;
var
  E: TDbgEvent;
  Cont, Tid: Cardinal;
  Error: string;
  SystemBreak, Killed: Boolean;
begin
  FStarted := FTarget.StartProcess(ToWide('"' + FExeName + '" ' + FParams, CP_ACP), ToWide(FWorkDir, CP_ACP), FEnv,
    SHOW_NO_CONSOLE, False, FProcessId, Tid, Error);
  if not FStarted then FStartError := GetLastError;
  SetEvent(FStartEvent);
  if not FStarted then Exit;
  SystemBreak := False;
  Killed := False;
  try
    while True do
    begin
      { Stop: also while the program keeps the loop busy with events }
      if FStopWanted and not Killed then
      begin
        FTarget.Terminate;
        Killed := True;
      end;
      if not FTarget.WaitEvent(E, 100) then Continue;
      Cont := DBG_CONTINUE;
      case E.DE.dwDebugEventCode of
        CREATE_PROCESS_DEBUG_EVENT:
          Instrument(E.DE.CreateProcessInfo.lpBaseOfImage, FExeName);
        EXCEPTION_DEBUG_EVENT:
          if E.DE.Exception.ExceptionRecord.ExceptionCode = EXCEPTION_BREAKPOINT then
          begin
            if Hit(E.DE.dwThreadId, E.DE.Exception.ExceptionRecord.ExceptionAddress) then
              Cont := DBG_CONTINUE
            else if not SystemBreak then
              SystemBreak := True      // Windows' breakpoint as the process starts
            else
              Cont := DBG_EXCEPTION_NOT_HANDLED;
          end
          else
            Cont := DBG_EXCEPTION_NOT_HANDLED;
        EXIT_PROCESS_DEBUG_EVENT:
          begin
            FExitCode := E.DE.ExitProcess.dwExitCode;
            FTarget.ContinueEvent(E.DE.dwProcessId, E.DE.dwThreadId, DBG_CONTINUE);
            Break;
          end;
      end;
      FTarget.ContinueEvent(E.DE.dwProcessId, E.DE.dwThreadId, Cont);
    end;
  finally
    FTarget.EndDebugging;
    FTarget.ReleaseProcess;
  end;
end;

{ the index in FFiles of the debug information's source Src of M: by its resolved name, else by its file name;
  -1 not covered }
function TSdCoverage.FileIndexOf(M: TDbgModule; Src: Integer): Integer;
var
  Full, Name: string;
begin
  Full := ResolveSource(M, Src);
  if Full <> '' then
  begin
    Result := FFiles.IndexOf(Full);
    if Result >= 0 then Exit;
  end;
  Name := ExtractFileName(SystemToIde(M.Info.SrcName[Src]));
  for Result := 0 to FFiles.Count - 1 do
    if SameText(ExtractFileName(FFiles[Result]), Name) then Exit;
  Result := -1;
end;

{ the breakpoints' order by address and their exchange, every table along: QuickSort }
function TSdCoverage.CompareAddr(I, J: Integer): Integer;
begin
  if FAddr[I] < FAddr[J] then Result := -1
  else if FAddr[I] > FAddr[J] then Result := 1
  else Result := 0;
end;

procedure TSdCoverage.SwapAddr(I, J: Integer);
var
  T: TDbgAddr;
  TI: Integer;
  TS: string;
begin
  T := FAddr[I]; FAddr[I] := FAddr[J]; FAddr[J] := T;
  TI := FFile[I]; FFile[I] := FFile[J]; FFile[J] := TI;
  TI := FLine[I]; FLine[I] := FLine[J]; FLine[J] := TI;
  TS := FProcName[I]; FProcName[I] := FProcName[J]; FProcName[J] := TS;
end;

{ the breakpoints of the program's module: at every line of the covered files, sorted by address, written in one
  piece }
procedure TSdCoverage.Instrument(Base: TDbgAddr; const Path: string);
var
  Info: TTD32Info;
  M: TDbgModule;
  SrcFile: array of Integer;
  I, J, N, P: Integer;
  L: PTDLine;
  Lo, Hi: TDbgAddr;
  Code: string;
begin
  Info := DebugInfoOf(Path, True);
  if Info = nil then Exit;
  M := AddModule(Base, Path, Info, True);
  SetLength(SrcFile, Info.SrcCount);
  for I := 0 to Info.SrcCount - 1 do SrcFile[I] := FileIndexOf(M, I);
  N := 0;
  SetLength(FAddr, Info.LineCount);
  SetLength(FFile, Info.LineCount);
  SetLength(FLine, Info.LineCount);
  SetLength(FProcName, Info.LineCount);
  for I := 0 to Info.LineCount - 1 do
  begin
    L := Info.Lines[I];
    if (L.Src < 0) or (L.Src >= Info.SrcCount) or (SrcFile[L.Src] < 0) or (L.Line <= 0) then Continue;
    FAddr[N] := Base + L.Addr;
    FFile[N] := SrcFile[L.Src];
    FLine[N] := L.Line;
    P := Info.ProcByAddr(L.Addr);
    if P >= 0 then FProcName[N] := Info.ProcShortName(P) else FProcName[N] := '';
    Inc(N);
  end;
  FCount := N;
  SetLength(FAddr, N);
  SetLength(FFile, N);
  SetLength(FLine, N);
  SetLength(FProcName, N);
  SetLength(FOrig, N);
  SetLength(FHit, N);
  if N = 0 then Exit;
  QuickSort(0, N - 1, CompareAddr, SwapAddr);
  { the code from the first breakpoint to the last: read, an int 3 at each address, written back }
  Lo := FAddr[0];
  Hi := FAddr[N - 1] + 1;
  SetLength(Code, Integer(Hi - Lo));
  if not FTarget.ReadMem(Lo, Code[1], Length(Code)) then
  begin
    FCount := 0;
    Exit;
  end;
  for J := 0 to N - 1 do
  begin
    FOrig[J] := Byte(Code[Integer(FAddr[J] - Lo) + 1]);
    Code[Integer(FAddr[J] - Lo) + 1] := #$CC;
  end;
  if not FTarget.WriteCode(Lo, Code[1], Length(Code)) then FCount := 0;
end;

{ a breakpoint at Addr: the line marked run, its byte put back (once), the thread sent back to it }
function TSdCoverage.Hit(ThreadId: Cardinal; Addr: TDbgAddr): Boolean;
var
  A, B, I: Integer;
  Ctx: TDbgContext;
begin
  Result := False;
  A := 0;
  B := FCount - 1;
  I := -1;
  while A <= B do
  begin
    I := (A + B) shr 1;
    if FAddr[I] < Addr then A := I + 1
    else if FAddr[I] > Addr then B := I - 1
    else Break;
  end;
  if (FCount = 0) or (A > B) then Exit;
  while (I > 0) and (FAddr[I - 1] = Addr) do Dec(I);
  if not FHit[I] then
  begin
    FTarget.WriteCode(Addr, FOrig[I], 1);
    while (I < FCount) and (FAddr[I] = Addr) do
    begin
      FHit[I] := True;
      Inc(I);
    end;
  end;
  { the int 3 ran: the thread goes back to the instruction it replaced }
  FillChar(Ctx, SizeOf(Ctx), 0);
  Ctx.ContextFlags := CONTEXT_CONTROL;
  if FTarget.GetContext(ThreadId, Ctx) then
  begin
    Ctx.Ip := Addr;
    FTarget.SetContext(ThreadId, Ctx);
  end;
  Result := True;
end;

procedure TSdCoverage.TakeResult(List: TList);
var
  F, I, J, K, Lines, LI: Integer;
  C: TSdFileCoverage;
  ByLine: TStringList;
  R: Integer;
begin
  ByLine := TStringList.Create;
  try
    for F := 0 to FFiles.Count - 1 do
    begin
      { the file's lines: run when any of their addresses ran }
      ByLine.Clear;
      ByLine.Sorted := False;
      for I := 0 to FCount - 1 do
        if FFile[I] = F then ByLine.AddObject(Format('%.8d', [FLine[I]]), TObject(I));
      if ByLine.Count = 0 then Continue;
      ByLine.Sort;
      C := TSdFileCoverage.Create;
      C.FileName := FFiles[F];
      Lines := 0;
      SetLength(C.LineNos, ByLine.Count);
      SetLength(C.LineRun, ByLine.Count);
      for I := 0 to ByLine.Count - 1 do
      begin
        J := Integer(ByLine.Objects[I]);
        if (Lines = 0) or (C.LineNos[Lines - 1] <> FLine[J]) then
        begin
          C.LineNos[Lines] := FLine[J];
          C.LineRun[Lines] := FHit[J];
          Inc(Lines);
        end
        else if FHit[J] then
          C.LineRun[Lines - 1] := True;
      end;
      SetLength(C.LineNos, Lines);
      SetLength(C.LineRun, Lines);
      { its routines: their lines and those run (LI: the index of J's line in C's lines) }
      LI := -1;
      for I := 0 to ByLine.Count - 1 do
      begin
        J := Integer(ByLine.Objects[I]);
        if (LI < 0) or (C.LineNos[LI] <> FLine[J]) then Inc(LI);
        if FProcName[J] = '' then Continue;
        R := -1;
        for K := 0 to High(C.Routines) do
          if C.Routines[K].Name = FProcName[J] then R := K;
        if R < 0 then
        begin
          R := Length(C.Routines);
          SetLength(C.Routines, R + 1);
          C.Routines[R].Name := FProcName[J];
          C.Routines[R].Line := FLine[J];
        end;
        { a line counts once: its first address of the routine }
        if (I > 0) and (FLine[Integer(ByLine.Objects[I - 1])] = FLine[J]) and
          (FProcName[Integer(ByLine.Objects[I - 1])] = FProcName[J]) then Continue;
        Inc(C.Routines[R].Total);
        if C.LineRun[LI] then Inc(C.Routines[R].Run);
        if FLine[J] < C.Routines[R].Line then C.Routines[R].Line := FLine[J];
      end;
      List.Add(C);
    end;
  finally
    ByLine.Free;
  end;
end;

end.
