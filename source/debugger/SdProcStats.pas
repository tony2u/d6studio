{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdProcStats;

{ D6 Studio - a running program's use of the machine, read from outside (the Diagnostic Tools view): its processor
  time, its memory, threads, handles, GDI and USER objects, page faults and I/O, at each Sample. Each sample is a few
  calls of Windows on a handle that may only query the process and wait for its end: nothing in the program is
  stopped, read or changed, so the figures cost it nothing. A program with higher rights than the IDE is opened with
  the limited query right, which Windows grants for it too.

  The processor's share is of all the machine's processors since the sample before, as Task Manager shows it; a
  program stopped by the debugger uses none. Private bytes are the memory the program committed for itself (its
  commit charge), the working set what of its memory lies in RAM. A 64-bit program's sizes above 4 GB are cut, as
  the IDE is a 32-bit program.

  The session also keeps its events, by the time they came: the debugger's stops (each lasting until the program
  runs on), the exceptions and the program's debug strings. Samples and events can be written as CSV. }

interface

uses
  Windows, SysUtils, Classes;

type
  { what a sample holds }
  TProcSample = record
    Time: Cardinal;            // milliseconds since the session began
    Cpu: Single;               // the share of all processors since the sample before, 0 .. 100
    PrivateBytes: Int64;       // the memory committed for the program (its commit charge)
    WorkingSet: Int64;         // of its memory, what lies in RAM
  end;

  { the counters of the table beside the graphs }
  TProcCounter = (pcPrivate, pcWorkingSet, pcCpu, pcCpuTime, pcThreads, pcHandles, pcGdi, pcUser, pcPageFaults,
    pcIoRead, pcIoWrite);

  { an event of the session: a stop of the debugger (Paused until EndTime), an exception, a debug string }
  TProcEventKind = (peBreak, peException, peOutput);
  TProcEvent = record
    Kind: TProcEventKind;
    Time: Cardinal;            // milliseconds since the session began
    EndTime: Cardinal;         // a stop: when the program ran on (Open: it has not yet)
    Open: Boolean;
    Text: string;
  end;

  TSdProcStats = class
  private
    FProcessId: Cardinal;
    FName: string;
    FHandle: THandle;          // 0: Windows refused the process
    FStart: Cardinal;          // GetTickCount when the session began
    FEndTime: Cardinal;        // Elapsed when the program ended
    FEnded: Boolean;
    FSamples: array of TProcSample;
    FCount: Integer;
    FEvents: array of TProcEvent;
    FEventCount: Integer;
    FLastCpu: Int64;           // the processor time (100 ns) at the sample before
    FLastWall: Int64;          // QueryPerformanceCounter then
    FFreq: Int64;
    FProcessors: Integer;
    FRounds: Integer;
    FCpuSum: Double;           // the samples' shares added up (AverageCpu)
    FCurrent, FPeak: array[TProcCounter] of Int64;
    function ProcessorTime: Int64;
    procedure ReadCounters;
    procedure CountThreads;
    procedure SetCounter(C: TProcCounter; Value, Peak: Int64);
    procedure CloseBreak;
    function GetSample(I: Integer): TProcSample;
    function GetEvent(I: Integer): TProcEvent;
  public
    { a session of the program ProcessId (Name: what the view calls it), begun now }
    constructor Create(ProcessId: Cardinal; const Name: string);
    destructor Destroy; override;
    { one sample now; False when the program has ended (no sample then) or Windows refused it }
    function Sample: Boolean;
    { the debugger stopped the program (Text: why and where), it runs on, an exception, a debug string }
    procedure Stopped(const Text: string);
    procedure Resumed;
    procedure AddEvent(Kind: TProcEventKind; const Text: string);
    { milliseconds since the session began, until the program ended }
    function Elapsed: Cardinal;
    { a counter's value at the last sample, and its highest (Windows' own peak where it keeps one): bytes, a share in
      hundredths of a percent (pcCpu), 100 ns of processor time (pcCpuTime), a number }
    function Current(C: TProcCounter): Int64;
    function Peak(C: TProcCounter): Int64;
    { the samples' average share of all processors }
    function AverageCpu: Double;
    { the samples, then the events, as CSV (a header line each; times in seconds; '.' the decimal point) }
    function CsvText: string;
    property ProcessId: Cardinal read FProcessId;
    property Name: string read FName;
    { Windows let the process be queried }
    function Opened: Boolean;
    property Ended: Boolean read FEnded;
    property Count: Integer read FCount;
    property Samples[I: Integer]: TProcSample read GetSample; default;
    property EventCount: Integer read FEventCount;
    property Events[I: Integer]: TProcEvent read GetEvent;
  end;

const
  ProcCounterNames: array[TProcCounter] of string = ('Private bytes', 'Working set', 'CPU', 'CPU time', 'Threads',
    'Handles', 'GDI objects', 'USER objects', 'Page faults', 'I/O read', 'I/O written');
  ProcCounterHints: array[TProcCounter] of string = (
    'The memory the program committed for itself (its commit charge); Peak: the most it had committed',
    'Of the program''s memory, what lies in RAM; Peak: the most it held in RAM',
    'The program''s share of all the processors since the sample before; Peak: the highest share sampled',
    'The processor time the program used, its own code and Windows'' for it',
    'The threads the program has; Peak: the most it had while sampled',
    'The kernel objects the program has open: files, events, threads, registry keys ...',
    'The GDI objects of the program: bitmaps, brushes, fonts, pens, regions, device contexts (10,000 at most)',
    'The USER objects of the program: windows, menus, cursors, icons, hooks (10,000 at most)',
    'The times the program touched memory that was not in its working set',
    'The bytes the program read with file, device and network I/O',
    'The bytes the program wrote with file, device and network I/O');
  ProcEventNames: array[TProcEventKind] of string = ('Break', 'Exception', 'Output');

{ a counter's value as the table shows it }
function ProcCounterText(C: TProcCounter; Value: Int64): string;
{ bytes in KB, MB or GB }
function ProcBytesText(Bytes: Int64): string;
{ milliseconds as 12.3 s (whole seconds: 10 s), 1:23 or 1:02:03 }
function ProcTimeText(Ms: Cardinal): string;

implementation

uses
  PsAPI, WindowsEx, SdDbgTarget, SdHash;

const
  GUI_GDI = 0;
  GUI_USER = 1;
  GUI_GDI_PEAK = 2;
  GUI_USER_PEAK = 4;
  ThreadRounds = 4;            // the threads are counted every ThreadRounds samples (a snapshot of the processes)

type
  { PROCESS_MEMORY_COUNTERS_EX: PsAPI's record and the private bytes after it }
  TProcMemCountersEx = packed record
    Base: TProcessMemoryCounters;
    PrivateUsage: Cardinal;
  end;

function ProcBytesText(Bytes: Int64): string;
begin
  if Bytes < 1024 * 1024 then Result := Format('%d KB', [(Bytes + 512) div 1024])
  else if Bytes < Int64(1024) * 1024 * 1024 then Result := Format('%.1f MB', [Bytes / (1024 * 1024)])
  else Result := Format('%.2f GB', [Bytes / (1024.0 * 1024 * 1024)]);
end;

function ProcTimeText(Ms: Cardinal): string;
var
  S: Cardinal;
begin
  if (Ms < 60000) and (Ms mod 1000 = 0) then
    Result := Format('%d s', [Ms div 1000])
  else if Ms < 60000 then
    Result := Format('%.1f s', [Ms / 1000])
  else
  begin
    S := Ms div 1000;
    if S < 3600 then Result := Format('%d:%.2d', [S div 60, S mod 60])
    else Result := Format('%d:%.2d:%.2d', [S div 3600, S div 60 mod 60, S mod 60]);
  end;
end;

function ProcCounterText(C: TProcCounter; Value: Int64): string;
begin
  case C of
    pcPrivate, pcWorkingSet, pcIoRead, pcIoWrite: Result := ProcBytesText(Value);
    pcCpu: Result := Format('%.1f %%', [Value / 100]);
    pcCpuTime: Result := ProcTimeText(Value div 10000);
  else
    Result := Format('%.0n', [Value * 1.0]);
  end;
end;

constructor TSdProcStats.Create(ProcessId: Cardinal; const Name: string);
var
  SI: TSystemInfo;
begin
  inherited Create;
  FProcessId := ProcessId;
  FName := Name;
  FStart := GetTickCount;
  GetSystemInfo(SI);
  FProcessors := SI.dwNumberOfProcessors;
  if FProcessors < 1 then FProcessors := 1;
  QueryPerformanceFrequency(FFreq);
  if ProcessId <> 0 then FHandle := OpenToQuery(ProcessId, SYNCHRONIZE);
  if FHandle <> 0 then
  begin
    FLastCpu := ProcessorTime;
    QueryPerformanceCounter(FLastWall);
  end;
end;

destructor TSdProcStats.Destroy;
begin
  if FHandle <> 0 then CloseHandle(FHandle);
  inherited Destroy;
end;

function TSdProcStats.Opened: Boolean;
begin
  Result := FHandle <> 0;
end;

function TSdProcStats.ProcessorTime: Int64;
var
  Created, Exited, Kernel, User: TFileTime;
begin
  Result := 0;
  if GetProcessTimes(FHandle, Created, Exited, Kernel, User) then
    Result := Int64(Kernel) + Int64(User);
end;

function TSdProcStats.Elapsed: Cardinal;
begin
  if FEnded then Result := FEndTime else Result := GetTickCount - FStart;
end;

procedure TSdProcStats.SetCounter(C: TProcCounter; Value, Peak: Int64);
begin
  FCurrent[C] := Value;
  if Peak < Value then Peak := Value;
  if Peak > FPeak[C] then FPeak[C] := Peak;
end;

function TSdProcStats.Sample: Boolean;
var
  Cpu, Wall: Int64;
  Share: Double;
  S: TProcSample;
begin
  Result := False;
  if FEnded or (FHandle = 0) then Exit;
  if WaitForSingleObject(FHandle, 0) = WAIT_OBJECT_0 then
  begin
    FEndTime := GetTickCount - FStart;
    FEnded := True;
    CloseBreak;
    Exit;
  end;
  Cpu := ProcessorTime;
  QueryPerformanceCounter(Wall);
  if (Wall > FLastWall) and (FFreq > 0) then
    { 100 ns of processor time over the wall time of all the processors }
    Share := (Cpu - FLastCpu) / ((Wall - FLastWall) / FFreq * 1E7 * FProcessors) * 100
  else
    Share := 0;
  if Share < 0 then Share := 0;
  if Share > 100 then Share := 100;
  FLastCpu := Cpu;
  FLastWall := Wall;
  ReadCounters;
  S.Time := GetTickCount - FStart;
  S.Cpu := Share;
  S.PrivateBytes := FCurrent[pcPrivate];
  S.WorkingSet := FCurrent[pcWorkingSet];
  if FCount = Length(FSamples) then SetLength(FSamples, FCount * 2 + 256);
  FSamples[FCount] := S;
  Inc(FCount);
  FCpuSum := FCpuSum + Share;
  SetCounter(pcCpu, Round(Share * 100), 0);
  SetCounter(pcCpuTime, Cpu, 0);
  Result := True;
end;

procedure TSdProcStats.ReadCounters;
var
  M: TProcMemCountersEx;
  N: DWORD;
  IO: TIoCounters;
begin
  FillChar(M, SizeOf(M), 0);
  M.Base.cb := SizeOf(M);
  if GetProcessMemoryInfo(FHandle, @M.Base, SizeOf(M)) then
  begin
    SetCounter(pcPrivate, M.PrivateUsage, M.Base.PeakPagefileUsage);
    SetCounter(pcWorkingSet, M.Base.WorkingSetSize, M.Base.PeakWorkingSetSize);
    SetCounter(pcPageFaults, M.Base.PageFaultCount, 0);
  end;
  if GetProcessHandleCount(FHandle, N) then SetCounter(pcHandles, N, 0);
  SetCounter(pcGdi, GetGuiResources(FHandle, GUI_GDI), GetGuiResources(FHandle, GUI_GDI_PEAK));
  SetCounter(pcUser, GetGuiResources(FHandle, GUI_USER), GetGuiResources(FHandle, GUI_USER_PEAK));
  FillChar(IO, SizeOf(IO), 0);
  if GetProcessIoCounters(FHandle, IO) then
  begin
    SetCounter(pcIoRead, IO.ReadTransferCount, 0);
    SetCounter(pcIoWrite, IO.WriteTransferCount, 0);
  end;
  if FRounds mod ThreadRounds = 0 then CountThreads;
  Inc(FRounds);
end;

{ the program's threads: its entry in Windows' snapshot of the processes (the snapshot of the threads would list
  every thread of the machine) }
procedure TSdProcStats.CountThreads;
var
  Snap: TSnapProcesses;
  I: Integer;
begin
  Snap := SnapProcesses;
  for I := 0 to High(Snap) do
    if Snap[I].Pid = FProcessId then
    begin
      SetCounter(pcThreads, Snap[I].Threads, 0);
      Exit;
    end;
end;

function TSdProcStats.Current(C: TProcCounter): Int64;
begin
  Result := FCurrent[C];
end;

function TSdProcStats.Peak(C: TProcCounter): Int64;
begin
  Result := FPeak[C];
end;

function TSdProcStats.AverageCpu: Double;
begin
  if FCount = 0 then Result := 0 else Result := FCpuSum / FCount;
end;

function TSdProcStats.GetSample(I: Integer): TProcSample;
begin
  Result := FSamples[I];
end;

function TSdProcStats.GetEvent(I: Integer): TProcEvent;
begin
  Result := FEvents[I];
  if Result.Open then Result.EndTime := Elapsed;
end;

procedure TSdProcStats.AddEvent(Kind: TProcEventKind; const Text: string);
begin
  if FEnded then Exit;
  if FEventCount = Length(FEvents) then SetLength(FEvents, FEventCount * 2 + 32);
  FEvents[FEventCount].Kind := Kind;
  FEvents[FEventCount].Time := Elapsed;
  FEvents[FEventCount].EndTime := FEvents[FEventCount].Time;
  FEvents[FEventCount].Open := False;
  FEvents[FEventCount].Text := Text;
  Inc(FEventCount);
end;

{ the stop that lasts ends now }
procedure TSdProcStats.CloseBreak;
var
  I: Integer;
begin
  for I := FEventCount - 1 downto 0 do
    if FEvents[I].Open then
    begin
      FEvents[I].EndTime := Elapsed;
      FEvents[I].Open := False;
      Exit;
    end;
end;

procedure TSdProcStats.Stopped(const Text: string);
begin
  if FEnded then Exit;
  CloseBreak;
  AddEvent(peBreak, Text);
  FEvents[FEventCount - 1].Open := True;
end;

procedure TSdProcStats.Resumed;
begin
  CloseBreak;
end;

function TSdProcStats.CsvText: string;
var
  I: Integer;
  S: TProcSample;
  E: TProcEvent;
  L: TStringList;
  T: string;
begin
  L := TStringList.Create;
  try
    L.Capacity := FCount + FEventCount + 3;
    L.Add('Time (s),CPU (%),Private bytes (MB),Working set (MB)');
    for I := 0 to FCount - 1 do
    begin
      S := FSamples[I];
      L.Add(DotNumber(S.Time / 1000, 3) + ',' + DotNumber(S.Cpu, 1) + ',' +
        DotNumber(S.PrivateBytes / (1024 * 1024), 2) + ',' + DotNumber(S.WorkingSet / (1024 * 1024), 2));
    end;
    L.Add('');
    L.Add('Time (s),End (s),Event,Text');
    for I := 0 to FEventCount - 1 do
    begin
      E := GetEvent(I);
      T := DotNumber(E.Time / 1000, 3) + ',';
      if E.Kind = peBreak then T := T + DotNumber(E.EndTime / 1000, 3);
      L.Add(T + ',' + ProcEventNames[E.Kind] + ',' + CsvField(E.Text));
    end;
    Result := L.Text;
  finally
    L.Free;
  end;
end;

end.
