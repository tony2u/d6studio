{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDbgRemote;

{ D6 Studio debugger - a program debugged on another machine. TDbgRemoteTarget is the TDbgTarget
  whose calls are requests to the remote debugger agent there (D6RemoteDebugger.exe, SdRdAgent)
  over SdRdProto's connection.

  One request at a time: the debug thread's calls and the IDE thread's (Pause, Program Reset, the
  views' reads) wait for each other under one lock, which is taken last - the target calls nothing
  of the engine. While the program stands at a debug event its memory changes only by the
  debugger's own writes, so what is read then is kept by pages until it goes on (fewer round trips
  for the stack walk, the views and the evaluator). A lost connection makes every call fail and
  ProcessEnded say the program has ended, which ends the session; the agent lets the program go. }

interface

uses
  Windows, SysUtils, SdDbgTarget, SdRdProto;

type
  TDbgRemoteTarget = class(TDbgTarget)
  private
    FLock: TRTLCriticalSection;
    FWaiting: Integer;                   // threads waiting for the lock (Lock)
    FChannel: TRdChannel;
    FHost: string;
    FPort: Word;
    FNextId: Cardinal;
    FHasProcess: Boolean;
    FLost: Boolean;
    FLostError: string;
    FAgentName, FAgentWindows: string;
    FFrozen: Boolean;                    // the program stands at a debug event
    FOnThisMachine: Boolean;
    FPageBase: array of TDbgAddr;        // the pages read while it stands ...
    FPageData: array of string;          // ... and their bytes
    { the connection to oneself, one request at a time; WaitEvent's polling lets a waiting thread go first }
    procedure Lock;
    procedure Unlock;
    procedure Lose(const Why: string);
    { Op with Args (RdWriter's text) answered: R its results (nil when the connection failed);
      False when the operation failed or the connection did. Windows' last error is the agent's }
    function Call(Op: Byte; const Args: string; out R: IRdReader): Boolean; overload;
    function Call(Op: Byte; const Args: string): Boolean; overload;
    { the program goes on or another one comes: what was read of it is old }
    procedure Thaw;
    procedure ForgetRange(Addr: TDbgAddr; Size: Integer);
    function ReadDirect(Addr: TDbgAddr; var Buf; Size: Integer): Boolean;
    function PageOf(Base: TDbgAddr; out Data: string): Boolean;
  public
    { the agent at Host:Port; Connect makes the connection }
    constructor Create(const Host: string; Port: Word);
    destructor Destroy; override;
    function Connect(out Error: string): Boolean;
    { the agent at HostText ('host', 'host:port'; the port 64711 when none is given), connected: nil, with
      Error, when it cannot be reached }
    class function ConnectTo(const HostText: string; out Error: string): TDbgRemoteTarget;
    { HostText of this agent: is it the one at HostText? }
    function IsAt(const HostText: string): Boolean;
    { the agent answers still (an agent that was restarted no longer knows this connection) }
    function Alive: Boolean;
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
    procedure KeepOnDetach(Addr: TDbgAddr; const Buf; Size: Integer); override;
    procedure KeepCallOnDetach(const Kept: TDbgCall); override;
    function IsRemote: Boolean; override;
    { the agent runs on this computer - the 64-bit one D6 Studio starts for a Win64 program: the program's files are this
      machine's, and IsRemote says no }
    property OnThisMachine: Boolean read FOnThisMachine write FOnThisMachine;
    { the file Path of the agent's machine: whether it is there, its size and its contents' hash (SdHash.TextHash) }
    function FileInfo(const Path: WideString; out Exists: Boolean; out Size: Int64; out Hash: Cardinal): Boolean;
    { Data written there as Path (its folder made); False with Error - a file in use there, a folder that cannot be
      written }
    function PutFile(const Path: WideString; const Data: string; out Error: string): Boolean;
    { the profiler: the agent starts the program - as StartProcess, without the debugger - and samples it every
      IntervalMs (False, with Error, when it cannot: an agent of 32 bits samples none); its batches; the program's
      memory; the sampling ended, the program runs on }
    function ProfileStart(const CmdLine, WorkDir: WideString; const Environment: TDbgBytes; ShowCmd: Integer;
      IntervalMs: Integer; out Pid: Cardinal; out Error: string): Boolean;
    function ProfileTake(out B: TDbgProfileBatch): Boolean;
    function ProfileRead(Addr: TDbgAddr; var Buf; Size: Integer): Boolean;
    function ProfileStop: Boolean;
    property Host: string read FHost;
    property Port: Word read FPort;
    { the agent's machine and its Windows release (after Connect) }
    property AgentName: string read FAgentName;
    property AgentWindows: string read FAgentWindows;
    { "MPC, Windows 11 25H2 (build 26200.9445), x64 (192.168.1.99:64711)": the agent's machine, its Windows and
      where it was reached }
    function Description: string;
    { the connection was lost (LostError: why) }
    property Lost: Boolean read FLost;
    property LostError: string read FLostError;
  end;

implementation

uses
  WinSock2;

const
  PageSize = 4096;
  MaxCachedRead = 16 * PageSize;      // a longer read goes in one request, past the pages
  ReplyTimeout = 30000;               // ms: an agent that does not answer by then is gone

{ ---------------------------------------------------------------- TDbgRemoteTarget }

constructor TDbgRemoteTarget.Create(const Host: string; Port: Word);
begin
  inherited Create;
  InitializeCriticalSection(FLock);
  FHost := Host;
  FPort := Port;
end;

destructor TDbgRemoteTarget.Destroy;
begin
  FChannel.Free;
  DeleteCriticalSection(FLock);
  inherited Destroy;
end;

class function TDbgRemoteTarget.ConnectTo(const HostText: string; out Error: string): TDbgRemoteTarget;
var
  H: string;
  P: Word;
begin
  RdSplitHost(HostText, RdDefaultPort, H, P);
  Result := TDbgRemoteTarget.Create(H, P);
  if not Result.Connect(Error) then FreeAndNil(Result);
end;

function TDbgRemoteTarget.IsAt(const HostText: string): Boolean;
var
  H: string;
  P: Word;
begin
  RdSplitHost(HostText, RdDefaultPort, H, P);
  Result := SameText(H, FHost) and (P = FPort);
end;

function TDbgRemoteTarget.Alive: Boolean;
var
  R: IRdReader;
begin
  Result := Call(rdHello, '', R);
end;

function TDbgRemoteTarget.Connect(out Error: string): Boolean;
var
  S: TSocket;
  R: IRdReader;
begin
  Result := False;
  Lock;
  try
    FreeAndNil(FChannel);
    FLost := False;
    FLostError := '';
    if not RdConnect(FHost, FPort, S, Error) then Exit;
    FChannel := TRdChannel.Create(S);
    FChannel.SetReceiveTimeout(ReplyTimeout);
    if not FChannel.HandshakeClient(Error) then
    begin
      FreeAndNil(FChannel);
      Exit;
    end;
  finally
    Unlock;
  end;
  if not Call(rdHello, '', R) then
  begin
    Error := FLostError;
    if Error = '' then Error := 'the agent did not answer';
    Exit;
  end;
  FAgentName := R.Txt;
  FAgentWindows := R.Txt;
  Result := True;
end;

procedure TDbgRemoteTarget.Lock;
begin
  InterlockedIncrement(FWaiting);
  EnterCriticalSection(FLock);
  InterlockedDecrement(FWaiting);
end;

procedure TDbgRemoteTarget.Unlock;
begin
  LeaveCriticalSection(FLock);
end;

procedure TDbgRemoteTarget.Lose(const Why: string);
begin
  if not FLost then
  begin
    FLost := True;
    FLostError := Why;
  end;
  FHasProcess := False;
  Thaw;
  if FChannel <> nil then FChannel.Close;
end;

function TDbgRemoteTarget.Call(Op: Byte; const Args: string; out R: IRdReader): Boolean;
var
  Reply: string;
  Err: Cardinal;
begin
  Result := False;
  R := nil;
  Lock;
  try
    if FLost or (FChannel = nil) then
    begin
      SetLastError(ERROR_NOT_CONNECTED);
      Exit;
    end;
    Inc(FNextId);
    if not FChannel.Send(RdWriter.Byte_(Op).Card(FNextId).Text + Args) or not FChannel.Receive(Reply) then
    begin
      Lose(Format('the connection to %s was lost', [FHost]));
      SetLastError(ERROR_NOT_CONNECTED);
      Exit;
    end;
    R := RdReader(Reply);
    try
      if R.Card <> FNextId then raise ERdProto.Create('an answer to another request');
      Result := R.Bool;
      Err := R.Card;
      FHasProcess := R.Bool;
    except
      on E: Exception do
      begin
        R := nil;
        Result := False;
        Lose(E.Message);
        SetLastError(ERROR_NOT_CONNECTED);
        Exit;
      end;
    end;
    SetLastError(Err);
  finally
    Unlock;
  end;
end;

function TDbgRemoteTarget.Call(Op: Byte; const Args: string): Boolean;
var
  R: IRdReader;
begin
  Result := Call(Op, Args, R);
end;

procedure TDbgRemoteTarget.Thaw;
begin
  FFrozen := False;
  FPageBase := nil;
  FPageData := nil;
end;

procedure TDbgRemoteTarget.ForgetRange(Addr: TDbgAddr; Size: Integer);
var
  I, N: Integer;
  Lo, Hi: TDbgAddr;
begin
  if Size <= 0 then Exit;
  Lo := Addr and not TDbgAddr(PageSize - 1);
  Hi := Addr + Size - 1;
  I := 0;
  while I < Length(FPageBase) do
    if (FPageBase[I] >= Lo) and (FPageBase[I] <= Hi) then
    begin
      N := High(FPageBase);
      FPageBase[I] := FPageBase[N];
      FPageData[I] := FPageData[N];
      SetLength(FPageBase, N);
      SetLength(FPageData, N);
    end
    else
      Inc(I);
end;

function TDbgRemoteTarget.ReadDirect(Addr: TDbgAddr; var Buf; Size: Integer): Boolean;
var
  R: IRdReader;
  S: string;
begin
  Result := Call(rdReadMem, RdWriter.Int64_(Addr).Card(Size).Text, R);
  if not Result then Exit;
  S := R.Str;
  Result := Length(S) = Size;
  if Result then Move(S[1], Buf, Size);
end;

function TDbgRemoteTarget.PageOf(Base: TDbgAddr; out Data: string): Boolean;
var
  I, N: Integer;
begin
  for I := 0 to High(FPageBase) do
    if FPageBase[I] = Base then
    begin
      Data := FPageData[I];
      Result := True;
      Exit;
    end;
  SetLength(Data, PageSize);
  Result := ReadDirect(Base, Data[1], PageSize);
  if not Result then Exit;
  N := Length(FPageBase);
  SetLength(FPageBase, N + 1);
  SetLength(FPageData, N + 1);
  FPageBase[N] := Base;
  FPageData[N] := Data;
end;

function TDbgRemoteTarget.ReadMem(Addr: TDbgAddr; var Buf; Size: Integer): Boolean;
var
  P: PChar;
  A, Base: TDbgAddr;
  Left, Ofs, N: Integer;
  Data: string;
begin
  Result := False;
  if Size <= 0 then Exit;
  Lock;
  try
    if not FFrozen or (Size > MaxCachedRead) then
    begin
      Result := ReadDirect(Addr, Buf, Size);
      Exit;
    end;
    { page by page; a page that cannot be read whole: the bytes asked for, read as they are }
    P := @Buf;
    A := Addr;
    Left := Size;
    while Left > 0 do
    begin
      Base := A and not TDbgAddr(PageSize - 1);
      Ofs := A - Base;
      N := PageSize - Ofs;
      if N > Left then N := Left;
      if not PageOf(Base, Data) then
      begin
        Result := ReadDirect(Addr, Buf, Size);
        Exit;
      end;
      Move(Data[Ofs + 1], P^, N);
      Inc(P, N);
      Inc(A, N);
      Dec(Left, N);
    end;
    Result := True;
  finally
    Unlock;
  end;
end;

function TDbgRemoteTarget.WriteMem(Addr: TDbgAddr; const Buf; Size: Integer): Boolean;
begin
  Result := False;
  if Size <= 0 then Exit;
  Lock;
  try
    ForgetRange(Addr, Size);
    Result := Call(rdWriteMem, RdWriter.Int64_(Addr).Bytes(Buf, Size).Text);
  finally
    Unlock;
  end;
end;

function TDbgRemoteTarget.WriteCode(Addr: TDbgAddr; const Buf; Size: Integer): Boolean;
begin
  Result := False;
  if Size <= 0 then Exit;
  Lock;
  try
    ForgetRange(Addr, Size);
    Result := Call(rdWriteCode, RdWriter.Int64_(Addr).Bytes(Buf, Size).Text);
  finally
    Unlock;
  end;
end;

function TDbgRemoteTarget.AllocCode(const Buf; Size: Integer): TDbgAddr;
var
  R: IRdReader;
begin
  Result := 0;
  if Call(rdAllocCode, RdWriter.Bytes(Buf, Size).Text, R) then Result := R.Int64_;
end;

{ the error text of a failed start or attach: the agent's, or why the connection is gone }
function FailText(const R: IRdReader; const Lost: string): string;
begin
  if R = nil then Result := Lost else Result := R.Txt;
end;

function TDbgRemoteTarget.StartProcess(const CmdLine, WorkDir: WideString; const Environment: TDbgBytes; ShowCmd: Integer;
  DebugSpawned: Boolean; out Pid, Tid: Cardinal; out Error: string): Boolean;
var
  R: IRdReader;
begin
  Pid := 0;
  Tid := 0;
  Error := '';
  Thaw;
  Result := Call(rdStart, RdWriter.WStr(CmdLine).WStr(WorkDir).Str(Environment).Card(Cardinal(ShowCmd)).
    Bool(DebugSpawned).Text, R);
  if Result then
  begin
    Pid := R.Card;
    Tid := R.Card;
  end
  else
    Error := FailText(R, FLostError);
end;

function TDbgRemoteTarget.AttachProcess(Pid: Cardinal; out Error: string): Boolean;
var
  R: IRdReader;
begin
  Error := '';
  Thaw;
  Result := Call(rdAttach, RdWriter.Card(Pid).Text, R);
  if not Result then Error := FailText(R, FLostError);
end;

function TDbgRemoteTarget.WaitEvent(out E: TDbgEvent; Timeout: Cardinal): Boolean;
var
  R: IRdReader;
begin
  Result := False;
  FillChar(E.DE, SizeOf(E.DE), 0);
  E.FilePath := '';
  E.Text := '';
  { the debug thread asks again at once after each timeout: a request of another thread (Pause, Program
    Reset, a view's read) waiting for the connection goes first, or a critical section would starve it }
  while FWaiting > 0 do Sleep(1);
  Lock;
  try
    Thaw;
    if not Call(rdWaitEvent, RdWriter.Card(Timeout).Text, R) then Exit;
    Result := R.Bool;
    if not Result then Exit;
    RdReadEvent(R, E);
    FFrozen := True;
  finally
    Unlock;
  end;
end;

function TDbgRemoteTarget.ContinueEvent(Pid, Tid, Status: Cardinal): Boolean;
begin
  Lock;
  try
    Thaw;
    Result := Call(rdContinue, RdWriter.Card(Pid).Card(Tid).Card(Status).Text);
  finally
    Unlock;
  end;
end;

function TDbgRemoteTarget.ProcessEnded(out ExitCode: Cardinal): Boolean;
var
  R: IRdReader;
begin
  ExitCode := 0;
  Result := Call(rdProcessEnded, '', R);
  if Result then ExitCode := R.Card;
  if FLost then Result := True;
end;

procedure TDbgRemoteTarget.DetachProcess(Pid: Cardinal);
begin
  Call(rdDetach, RdWriter.Card(Pid).Text);
end;

procedure TDbgRemoteTarget.EndDebugging;
begin
  Call(rdEndDebugging, '');
end;

procedure TDbgRemoteTarget.ReleaseProcess;
begin
  Lock;
  try
    Thaw;
    Call(rdRelease, '');
    FHasProcess := False;
  finally
    Unlock;
  end;
end;

function TDbgRemoteTarget.HasProcess: Boolean;
begin
  Result := FHasProcess;
end;

function TDbgRemoteTarget.GetContext(Tid: Cardinal; var Ctx: TDbgContext): Boolean;
var
  R: IRdReader;
  W: IRdWriter;
begin
  W := RdWriter.Card(Tid);
  RdWriteContext(W, Ctx);
  Result := Call(rdGetContext, W.Text, R);
  if Result then RdReadContext(R, Ctx);
end;

function TDbgRemoteTarget.SetContext(Tid: Cardinal; const Ctx: TDbgContext): Boolean;
var
  W: IRdWriter;
begin
  W := RdWriter.Card(Tid);
  RdWriteContext(W, Ctx);
  Result := Call(rdSetContext, W.Text);
end;

function TDbgRemoteTarget.SuspendThread(Tid: Cardinal): Boolean;
begin
  Result := Call(rdSuspend, RdWriter.Card(Tid).Text);
end;

function TDbgRemoteTarget.ResumeThread(Tid: Cardinal): Boolean;
begin
  Result := Call(rdResume, RdWriter.Card(Tid).Text);
end;

function TDbgRemoteTarget.BreakIn: Boolean;
begin
  Result := Call(rdBreakIn, '');
end;

procedure TDbgRemoteTarget.Terminate;
begin
  Call(rdTerminate, '');
end;

function TDbgRemoteTarget.HandleFile(Handle: Cardinal; out Path: WideString; out Size, Position: Int64): Boolean;
var
  R: IRdReader;
begin
  Path := '';
  Size := 0;
  Position := 0;
  Result := Call(rdHandleFile, RdWriter.Card(Handle).Text, R);
  if not Result then Exit;
  Path := R.WStr;
  Size := R.Int64_;
  Position := R.Int64_;
end;

function TDbgRemoteTarget.ProcessImage(Pid: Cardinal): WideString;
var
  R: IRdReader;
begin
  Result := '';
  if Call(rdProcessImage, RdWriter.Card(Pid).Text, R) then Result := R.WStr;
end;

function TDbgRemoteTarget.ListProcesses: TDbgProcessList;
var
  R: IRdReader;
begin
  Result := nil;
  if Call(rdListProcesses, '', R) then Result := RdReadProcesses(R);
end;

function TDbgRemoteTarget.FileInfo(const Path: WideString; out Exists: Boolean; out Size: Int64;
  out Hash: Cardinal): Boolean;
var
  R: IRdReader;
begin
  Exists := False;
  Size := 0;
  Hash := 0;
  Result := Call(rdFileInfo, RdWriter.WStr(Path).Text, R);
  if not Result then Exit;
  Exists := R.Bool;
  Size := R.Int64_;
  Hash := R.Card;
end;

function TDbgRemoteTarget.PutFile(const Path: WideString; const Data: string; out Error: string): Boolean;
var
  R: IRdReader;
begin
  Error := '';
  Result := Call(rdPutFile, RdWriter.WStr(Path).Str(Data).Text, R);
  if not Result then Error := FailText(R, FLostError);
end;

function TDbgRemoteTarget.ProfileStart(const CmdLine, WorkDir: WideString; const Environment: TDbgBytes;
  ShowCmd: Integer; IntervalMs: Integer; out Pid: Cardinal; out Error: string): Boolean;
var
  R: IRdReader;
begin
  Pid := 0;
  Error := '';
  Result := Call(rdProfStart, RdWriter.WStr(CmdLine).WStr(WorkDir).Str(Environment).Card(Cardinal(ShowCmd)).
    Card(Cardinal(IntervalMs)).Text, R);
  if Result then Pid := R.Card else Error := FailText(R, FLostError);
end;

function TDbgRemoteTarget.ProfileTake(out B: TDbgProfileBatch): Boolean;
var
  R: IRdReader;
begin
  Result := Call(rdProfTake, '', R);
  if Result then RdReadBatch(R, B);
end;

function TDbgRemoteTarget.ProfileRead(Addr: TDbgAddr; var Buf; Size: Integer): Boolean;
var
  R: IRdReader;
  S: string;
begin
  Result := (Size > 0) and Call(rdProfRead, RdWriter.Int64_(Addr).Card(Size).Text, R);
  if not Result then Exit;
  S := R.Str;
  Result := Length(S) = Size;
  if Result then Move(S[1], Buf, Size);
end;

function TDbgRemoteTarget.ProfileStop: Boolean;
begin
  Result := Call(rdProfStop, '');
end;

function TDbgRemoteTarget.IsRemote: Boolean;
begin
  Result := not FOnThisMachine;
end;

function TDbgRemoteTarget.Description: string;
begin
  Result := Format('%s, %s (%s:%d)', [FAgentName, FAgentWindows, FHost, FPort]);
end;

procedure TDbgRemoteTarget.KeepCallOnDetach(const Kept: TDbgCall);
var
  W: IRdWriter;
begin
  W := RdWriter;
  RdWriteCall(W, Kept);
  Call(rdKeepCall, W.Text);
end;

procedure TDbgRemoteTarget.KeepOnDetach(Addr: TDbgAddr; const Buf; Size: Integer);
begin
  if Size > 0 then Call(rdKeepOnDetach, RdWriter.Int64_(Addr).Bytes(Buf, Size).Text);
end;

end.
