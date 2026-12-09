{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiAgent;

{ The harness's agent loop (TAiSession). A turn runs in a worker thread:
    1. the backend sends the conversation and streams the assistant's message back;
    2. the tool calls of the message are run - each one validated against its schema, a change
       first previewed and approved (TAiApprover, in the main thread), the IDE's tools executed
       in the main thread (TThread.Synchronize);
    3. the results go back as the next user message, and the loop repeats until the model ends
       its turn, the user stops it, or MaxRounds tool rounds have run.
  A change may be allowed for the rest of the chat by its kind (TAiApprovalKind), and the user may
  change the text a call proposes before allowing it: the call then runs with their text, and its
  result says so. Before a call that changes files the checkpoints (AiChats) keep their text, and
  after it what it made of them, so that a turn's changes can be reviewed and put back. A tool's
  result larger than a share of the model's context window is cut, with a note to the model.
  In Ask mode (ReadOnly) only the calls that read run; the others go back to the model unrun. A turn
  that changed code and did not compile it since ends with the harness's own compile (CheckCode): its
  errors go back to the model in a user message of their own, and the turn goes on, a few times at
  most. A chat that has cost CostLimit dollars stops before its next request (atrCostLimit).
  The conversation is only ever appended to: a message once sent is never changed, so the
  model's reasoning blocks stay valid and the prompt cache keeps its prefix. A refused, failed
  or cancelled response is not added; the conversation then ends with the user's message, and
  Retry sends it again (the next Send adds its text to that message).
  What happens is reported to OnEvent in the main thread: the worker queues TAiEvent objects
  and posts one message to a hidden window, which hands the queue to OnEvent; the deltas of a
  block that waited together are handed over as one. }

interface

uses
  Windows, Messages, SysUtils, Classes, SyncObjs, AiText, AiJson, AiCore, AiHttp, AiChats;

type
  TAiEventKind = (aeTurnStarted, aeBlockStarted, aeDelta, aeBlockFinished, aeToolStarted,
    aeToolFinished, aeStatus, aeUsage, aeTurnFinished, aeError,
    { a sub-agent of run_agents (AiAgents) began (Text: what it does) or ended (Text: its outcome, IsError) }
    aeAgentStarted, aeAgentFinished,
    { a message the user sent while the turn ran (SendWhileBusy) went to the model, one event for each (Text: the
      index of the conversation's message that holds it) }
    aeUserText);

  { atrLimit: the tool-round limit; atrCostLimit: the chat's cost limit }
  TAiTurnResult = (atrNone, atrDone, atrError, atrCancelled, atrRefused, atrLimit, atrCostLimit);

  TAiEvent = class
  public
    Kind: TAiEventKind;
    BlockKind: TAiBlockKind;
    Index: Integer;
    Text: string;            // UTF-8
    Detail: string;          // UTF-8; aeBlockFinished of an abSummary block: the summary; of an abServerCall /
                             // abServerResult block: its Text
    Data: string;            // UTF-8; aeToolStarted: the call's input (JSON); aeToolFinished: the result's text;
                             // aeBlockFinished of an abServerCall / abServerResult block: its Summary
    Diff: string;            // aeToolFinished: the change made (TAiToolResult.Diff; '' none)
    IsError: Boolean;        // aeBlockFinished of an abSummary block: no summary was written
    Usage: TAiUsage;
    ContextTokens: Int64;    // aeUsage: how full the context window is now
    ContextWindow: Int64;    // aeUsage: the window's size (0: unknown)
    CompactAt: Integer;      // aeUsage: the prompt's size that sets a summary off (0: never)
    CanCompact: Boolean;     // aeUsage: the model can summarize the conversation
    StopReason: TAiStopReason;
    TurnResult: TAiTurnResult;
    { 0: the session's own; n: its sub-agent n of the running run_agents call - that one's event, handed on }
    Agent: Integer;
  end;

  TAiEventHandler = procedure(Sender: TObject; Event: TAiEvent) of object;

  { aaAllowAll: this call and every later one of its kind in this chat; aaRemember: this call, which the approver had
    the tool remember as allowed (TAiTool.Remember) }
  TAiApproval = (aaAllow, aaAllowAll, aaDeny, aaRemember);

  { asks the user to allow a change (main thread) }
  TAiApprover = class
  public
    { 0: the session's own call asks; n: a call of its sub-agent n (run_agents), whose row asks }
    Agent: Integer;
    { Kind: the call's kind, which aaAllowAll allows from then on. The user may change the text of
      Change.EditName (Change.Edited, Change.EditText). Reason: what the user wants the model to
      know when they deny it (UTF-8) }
    function Approve(Tool: TAiTool; Change: TAiChangePreview; Kind: TAiApprovalKind;
      out Reason: string): TAiApproval; virtual; abstract;
    { the user asked a question (TAiToolContext.Ask, main thread); the base asks nobody (False) }
    function Ask(const Question: string; Answers: TStrings; out Answer: string; out Own: Boolean): Boolean; virtual;
  end;

const
  { the tags round the user message of the check after a turn: the compile's errors for the model }
  BuildCheckOpen = '<build_check>';
  BuildCheckClose = '</build_check>';
  { the same for a check of the host's after the turn (TAiTurnCheck: the project's afterTurn hooks) that failed }
  HookCheckOpen = '<hook_check>';
  HookCheckClose = '</hook_check>';

type
  { asked in the worker thread when a turn that changed something ends: '' when all is well, else what failed (UTF-8),
    which the model gets; Ran: how many checks ran }
  TAiTurnCheck = function(Context: TAiToolContext; out Ran: Integer): string of object;

{ what the transcript shows of a tool's result (UTF-8): its summary, else 'done', or the first line of
  a failure }
function ResultSummary(const Summary, Text: string; IsError: Boolean): string;

type
  TAiSession = class
  private
    FBackend: TAiBackend;
    FTools: TAiToolList;
    FSystem: string;
    FConversation: TAiConversation;
    FThread: TThread;
    FWnd: HWND;
    FLock: TCriticalSection;
    FQueue: TList;
    FPendingText: TStringList;  // the messages sent while the turn runs (UTF-8, under FLock) ...
    FPendingContext: TStringList; // ... and what goes with each
    FPosted: Boolean;
    FCancelled: Boolean;
    FOnEvent: TAiEventHandler;
    FApprover: TAiApprover;
    FAllowed: TAiApprovalKinds;
    FCheckpoints: TAiCheckpoints;
    FOwnsCheckpoints: Boolean;
    FAdopted: TList;          // what AdoptChild gave the session to free (main thread)
    FFiles: TAiTextAccess;
    FMaxRounds: Integer;
    FTotal: TAiUsage;
    FContextTokens: Int64;
    FContextWindow: Int64;
    FCompactAt: Integer;
    FCanCompact: Boolean;
    FLastResult: TAiTurnResult;
    FDestroying: Boolean;
    FReadOnly: Boolean;
    FCheckCode: Boolean;
    FCodeChanged: Boolean;      // a call changed code that no call compiled since
    FTurnChanged: Boolean;      // a call of this turn changed something (code, files, the repository, a command)
    FTurnCheck: TAiTurnCheck;
    FChecks: Integer;           // the harness's compiles in this turn
    FCostLimit: Double;
    FTurnBase: TAiUsage;        // the chat's usage when the turn began
    FTurnUsage: TAiUsage;       // the turn's own (worker thread)
    FChildTurn: TAiUsage;       // its sub-agents' in this turn (their worker threads, under FLock)
    FCostParent: TAiSession;    // a sub-agent's: the chat whose cost limit it shares
    { the tool call that runs in the main thread }
    FCurTool: TAiTool;
    FCurInput: TJson;
    FCurResult: TAiToolResult;
    FCurApproved: Boolean;
    FCurContext: TAiToolContext;
    FCurTitle: string;          // the approval's title of the call (UTF-8)
    FEditedInput: TJson;        // the call's input with the user's text (owned), else nil
    FEditNote: string;          // what the result says of the user's text
    FCurDiff: string;           // the approved change's lines for the transcript (AiChats.ChangeDiffText)
    FUndoTool: string;          // the call that undoes the running one (TAiToolContext.AddUndo)
    FUndoInput: string;
    procedure WndProc(var Msg: TMessage);
    procedure FreeAdopted;
    procedure Post(Event: TAiEvent);
    procedure PostSimple(Kind: TAiEventKind; const Text, Detail: string; IsError: Boolean);
    procedure HandOver(E: TAiEvent);
    procedure StartThread;
    procedure JoinThread;
    procedure RunTurn(Thread: TThread);
    procedure RunTool(Thread: TThread; Context: TAiToolContext; Call: TAiBlock; Res: TAiToolResult;
      var Budget: Integer);
    procedure DoApprove;
    procedure DoExecute;
    procedure SetSystem(const Value: string);
    function GetAllowAll: Boolean;
    procedure SetAllowAll(Value: Boolean);
    procedure SetFiles(Value: TAiTextAccess);
    function ResultBudget: Integer;
    function CheckAfterTurn(Thread: TThread; Context: TAiToolContext): Boolean;
    function CheckHooksAfterTurn(Context: TAiToolContext): Boolean;
    function CostReached(out Spent: Double): Boolean;
    function TakePending(Msg: TAiMessage; const Intro: string): Integer;
    procedure TellTaken(Count: Integer);
    { the usage the cost limit weighs: the chat's when the turn began, the turn's own and its sub-agents' }
    function TurnSpent: TAiUsage;
    { a sub-agent's request's usage added to the turn's (its worker thread) }
    procedure AddTurnChildUsage(const U: TAiUsage);
  public
    { the session owns ABackend and ATools }
    constructor Create(ABackend: TAiBackend; ATools: TAiToolList; const ASystem: string);
    destructor Destroy; override;
    { adds the user's text (UTF-8) - after Context, the IDE's state, when it is not empty - and the
      pictures that go with it (abImage blocks of Pictures, nil: none; the message owns them from now
      on), and starts a turn }
    procedure Send(const UserText, Context: string; Pictures: TAiMessage = nil);
    { a message of the user's (UTF-8; Context as Send's) while the turn runs: the model gets it with the next round's
      tool results, or as the next message when it ends its turn before (aeUserText says when); main thread }
    procedure SendWhileBusy(const UserText, Context: string);
    { the messages sent while the turn ran that it did not take - it stopped, failed or paused before -, joined by
      blank lines ('' none), and forgotten; main thread, after the turn }
    function TakeUnsent: string;
    { sends the conversation again after a turn that failed, was stopped or hit MaxRounds }
    procedure Retry;
    { a note (UTF-8) that goes to the model with the next message, before the IDE's state: what
      the user did meanwhile (put files back ...). It is in the conversation at once (a user message
      at its end, which the next message goes on), so a chat saved now keeps it }
    procedure AddNote(const Utf8: string);
    { the conversation and the checkpoints were read back (a saved chat): the counts taken from
      its messages, nothing allowed yet }
    procedure Reloaded;
    function CanRetry: Boolean;
    procedure Cancel;
    function Busy: Boolean;
    { a new, empty conversation (not while busy) }
    procedure Clear;
    { another backend for the next turns (not while busy; the session owns it) }
    procedure SetBackend(ABackend: TAiBackend);
    { hands the queued events to OnEvent now (main thread) }
    procedure DrainEvents;
    { the checkpoints of another session (a sub-agent's: its parent's) in place of its own; the session does not
      begin turns in them nor free them }
    procedure ShareCheckpoints(C: TAiCheckpoints);
    { Obj (a stopped run_agents call's sub-agents) freed by the session in the main thread when its turn ends or it is
      destroyed; from any thread }
    procedure AdoptChild(Obj: TObject);
    { a sub-agent's usage added to the chat's (main thread) }
    procedure AddChildUsage(const U: TAiUsage);
    { a sub-agent's: Parent's cost limit weighs its requests and Parent's together, and its requests count to Parent's
      turn (Parent outlives it) }
    procedure ShareCost(Parent: TAiSession);
    { a sub-agent's usage U as its chat counts it: on another model than the chat's, as side work priced at its own
      model's prices (UsageOnSide) }
    function UsageForParent(const U: TAiUsage): TAiUsage;
    { the text of the last answer (UTF-8), its text blocks one after the other; '' none }
    function LastAnswer: string;
    property Conversation: TAiConversation read FConversation;
    property Backend: TAiBackend read FBackend;
    property Tools: TAiToolList read FTools;
    { the system prompt (UTF-8): changed between turns only (the project's instruction files), not
      while busy }
    property System: string read FSystem write SetSystem;
    property OnEvent: TAiEventHandler read FOnEvent write FOnEvent;
    property Approver: TAiApprover read FApprover write FApprover;
    { the kinds of calls the user allowed for the rest of this conversation }
    property Allowed: TAiApprovalKinds read FAllowed write FAllowed;
    { the user allowed every kind }
    property AllowAll: Boolean read GetAllowAll write SetAllowAll;
    { the files' texts before and after the changes, turn by turn }
    property Checkpoints: TAiCheckpoints read FCheckpoints;
    { how the checkpoints read a file's text (the session owns it; nil: no checkpoints) }
    property Files: TAiTextAccess read FFiles write SetFiles;
    property MaxRounds: Integer read FMaxRounds write FMaxRounds;
    property TotalUsage: TAiUsage read FTotal;
    { how full the model's context window is after the last answer, and its size (0: unknown) }
    property ContextTokens: Int64 read FContextTokens;
    property ContextWindow: Int64 read FContextWindow;
    { as of the last answer: the prompt's size that sets a summary of the conversation off (0:
      never), and whether the model can summarize it }
    property CompactAt: Integer read FCompactAt;
    property CanCompact: Boolean read FCanCompact;
    property LastResult: TAiTurnResult read FLastResult;
    { Ask mode: only the calls that read run (TAiTool.ReadsOnly); set between turns }
    property ReadOnly: Boolean read FReadOnly write FReadOnly;
    { a turn that changed code ends with a compile of the active project (compile_project), its errors given to
      the model; set between turns }
    property CheckCode: Boolean read FCheckCode write FCheckCode;
    { the chat stops before a request once its estimated cost reaches this many US dollars (0: no limit; a
      provider whose prices are unknown has none); set between turns }
    property CostLimit: Double read FCostLimit write FCostLimit;
    { asked when a turn that changed something ends, after the compile's check (the project's afterTurn hooks); nil:
      nothing; set between turns }
    property TurnCheck: TAiTurnCheck read FTurnCheck write FTurnCheck;
  end;

implementation

const
  WM_AI_EVENTS = WM_APP + $3A1;
  SNotRun = 'Not run: the user stopped the assistant.';
  { the harness's compiles after a turn's changes, at most, before the model has the last word }
  MaxChecks = 3;
  { the tool the check runs }
  CheckTool = 'compile_project';

type
  TAiTurnThread = class(TThread)
  private
    FSession: TAiSession;
  protected
    procedure Execute; override;
  public
    constructor Create(ASession: TAiSession);
    procedure RunSync(Method: TThreadMethod);
  end;

  TAiSessionContext = class(TAiToolContext)
  private
    FSession: TAiSession;
    FThread: TAiTurnThread;
    FMethod: TThreadMethod;
    FSkipped: Boolean;
    { Ask's question and its answer, between the threads }
    FQuestion, FAnswer: string;
    FAnswers: TStrings;
    FOwn, FAnswered: Boolean;
    procedure RunMethod;
    procedure DoAsk;
  public
    constructor Create(ASession: TAiSession; AThread: TAiTurnThread);
    procedure RunInMainThread(Method: TThreadMethod); override;
    function Cancelled: Boolean; override;
    procedure Status(const Utf8: string); override;
    procedure AddUndo(const ToolName: string; Input: TJson); override;
    function Session: TObject; override;
    function Ask(const Question: string; Answers: TStrings; out Answer: string; out Own: Boolean): Boolean; override;
  end;

  TAiSessionEvents = class(TAiBackendEvents)
  private
    FSession: TAiSession;
  public
    constructor Create(ASession: TAiSession);
    procedure BlockStarted(Index: Integer; Kind: TAiBlockKind; const Name: string); override;
    procedure Delta(Index: Integer; Kind: TAiBlockKind; const Utf8: string); override;
    procedure BlockFinished(Index: Integer; Block: TAiBlock); override;
    procedure Status(const Utf8: string); override;
  end;

{ ---------------------------------------------------------------- TAiTurnThread }

constructor TAiTurnThread.Create(ASession: TAiSession);
begin
  FSession := ASession;
  FreeOnTerminate := False;
  inherited Create(False);
end;

procedure TAiTurnThread.Execute;
begin
  FSession.RunTurn(Self);
end;

procedure TAiTurnThread.RunSync(Method: TThreadMethod);
begin
  Synchronize(Method);
end;

{ ---------------------------------------------------------------- TAiSessionContext }

constructor TAiSessionContext.Create(ASession: TAiSession; AThread: TAiTurnThread);
begin
  inherited Create;
  FSession := ASession;
  FThread := AThread;
end;

{ not once the session is stopped (or ends with the IDE): checked before the call and again in
  the main thread, where a pending call also runs while the session waits for its thread }
procedure TAiSessionContext.RunInMainThread(Method: TThreadMethod);
begin
  if FSession.FCancelled then raise EAiCancelled.Create('Cancelled.');
  FMethod := Method;
  FSkipped := False;
  if GetCurrentThreadId = MainThreadID then RunMethod else FThread.RunSync(RunMethod);
  if FSkipped then raise EAiCancelled.Create('Cancelled.');
end;

procedure TAiSessionContext.RunMethod;
begin
  if FSession.FCancelled then
  begin
    FSkipped := True;
    Exit;
  end;
  { the events posted before - the call's own start among them - are shown first }
  FSession.DrainEvents;
  FMethod;
end;

function TAiSessionContext.Cancelled: Boolean;
begin
  Result := FSession.FCancelled;
end;

procedure TAiSessionContext.Status(const Utf8: string);
begin
  FSession.PostSimple(aeStatus, Utf8, '', False);
end;

function TAiSessionContext.Ask(const Question: string; Answers: TStrings; out Answer: string; out Own: Boolean): Boolean;
begin
  FQuestion := Question;
  FAnswers := Answers;
  FAnswer := '';
  FOwn := False;
  FAnswered := False;
  RunInMainThread(DoAsk);
  Answer := FAnswer;
  Own := FOwn;
  Result := FAnswered;
end;

procedure TAiSessionContext.DoAsk;
begin
  if FSession.FApprover <> nil then FAnswered := FSession.FApprover.Ask(FQuestion, FAnswers, FAnswer, FOwn);
end;

function TAiSessionContext.Session: TObject;
begin
  Result := FSession;
end;

procedure TAiSessionContext.AddUndo(const ToolName: string; Input: TJson);
begin
  FSession.FUndoTool := ToolName;
  FSession.FUndoInput := Input.ToJson;
end;

{ ---------------------------------------------------------------- TAiSessionEvents }

constructor TAiSessionEvents.Create(ASession: TAiSession);
begin
  inherited Create;
  FSession := ASession;
end;

function BlockEvent(Kind: TAiEventKind; Index: Integer; BlockKind: TAiBlockKind; const Text: string): TAiEvent;
begin
  Result := TAiEvent.Create;
  Result.Kind := Kind;
  Result.BlockKind := BlockKind;
  Result.Index := Index;
  Result.Text := Text;
end;

procedure TAiSessionEvents.BlockStarted(Index: Integer; Kind: TAiBlockKind; const Name: string);
begin
  FSession.Post(BlockEvent(aeBlockStarted, Index, Kind, Name));
end;

procedure TAiSessionEvents.Delta(Index: Integer; Kind: TAiBlockKind; const Utf8: string);
begin
  if Utf8 <> '' then FSession.Post(BlockEvent(aeDelta, Index, Kind, Utf8));
end;

procedure TAiSessionEvents.BlockFinished(Index: Integer; Block: TAiBlock);
var
  E: TAiEvent;
begin
  E := BlockEvent(aeBlockFinished, Index, Block.Kind, Block.Name);
  if Block.Kind = abSummary then
  begin
    E.Detail := Block.Text;
    E.IsError := Block.Text = '';
  end
  else if Block.Kind in [abServerCall, abServerResult] then
  begin
    E.Detail := Block.Text;
    E.Data := Block.Summary;
    E.IsError := Block.IsError;
  end;
  FSession.Post(E);
end;

procedure TAiSessionEvents.Status(const Utf8: string);
begin
  FSession.PostSimple(aeStatus, Utf8, '', False);
end;

{ ---------------------------------------------------------------- TAiSession }

constructor TAiSession.Create(ABackend: TAiBackend; ATools: TAiToolList; const ASystem: string);
begin
  inherited Create;
  FBackend := ABackend;
  FTools := ATools;
  if FTools = nil then FTools := TAiToolList.Create;
  FSystem := ASystem;
  FConversation := TAiConversation.Create;
  FCheckpoints := TAiCheckpoints.Create;
  FOwnsCheckpoints := True;
  FLock := TCriticalSection.Create;
  FQueue := TList.Create;
  FPendingText := TStringList.Create;
  FPendingContext := TStringList.Create;
  FAdopted := TList.Create;
  FMaxRounds := 60;
  FWnd := Classes.AllocateHWnd(WndProc);
end;

destructor TAiSession.Destroy;
var
  I: Integer;
begin
  FDestroying := True;
  FOnEvent := nil;
  Cancel;
  if FThread <> nil then
  begin
    FThread.WaitFor;
    FreeAndNil(FThread);
  end;
  FreeAdopted;
  FAdopted.Free;
  if FWnd <> 0 then Classes.DeallocateHWnd(FWnd);
  for I := 0 to FQueue.Count - 1 do TObject(FQueue[I]).Free;
  FQueue.Free;
  FPendingContext.Free;
  FPendingText.Free;
  FLock.Free;
  FConversation.Free;
  if FOwnsCheckpoints then FCheckpoints.Free;
  FFiles.Free;
  FEditedInput.Free;
  FTools.Free;
  FBackend.Free;
  inherited;
end;

procedure TAiSession.WndProc(var Msg: TMessage);
begin
  if Msg.Msg = WM_AI_EVENTS then DrainEvents
  else Msg.Result := DefWindowProc(FWnd, Msg.Msg, Msg.WParam, Msg.LParam);
end;

procedure TAiSession.Post(Event: TAiEvent);
var
  Wake: Boolean;
begin
  FLock.Enter;
  try
    FQueue.Add(Event);
    Wake := not FPosted;
    FPosted := True;
  finally
    FLock.Leave;
  end;
  if Wake and (FWnd <> 0) then PostMessage(FWnd, WM_AI_EVENTS, 0, 0);
end;

function TAiApprover.Ask(const Question: string; Answers: TStrings; out Answer: string; out Own: Boolean): Boolean;
begin
  Result := AskNobody(Answer, Own);
end;

function ResultSummary(const Summary, Text: string; IsError: Boolean): string;
var
  P: Integer;
begin
  Result := Summary;
  if Result <> '' then Exit;
  if not IsError then
  begin
    Result := 'done';
    Exit;
  end;
  Result := Text;
  P := Pos(#10, Result);
  if P > 0 then SetLength(Result, P - 1);
end;

function NewEvent(Kind: TAiEventKind): TAiEvent;
begin
  Result := TAiEvent.Create;
  Result.Kind := Kind;
end;

procedure TAiSession.PostSimple(Kind: TAiEventKind; const Text, Detail: string; IsError: Boolean);
var
  E: TAiEvent;
begin
  E := NewEvent(Kind);
  E.Text := Text;
  E.Detail := Detail;
  E.IsError := IsError;
  Post(E);
end;

{ an event handed to OnEvent, after the session's own bookkeeping }
procedure TAiSession.HandOver(E: TAiEvent);
begin
  case E.Kind of
    aeUsage:
      begin
        AddUsage(FTotal, E.Usage);
        FContextTokens := E.ContextTokens;
        FContextWindow := E.ContextWindow;
        FCompactAt := E.CompactAt;
        FCanCompact := E.CanCompact;
      end;
    aeTurnFinished:
      begin
        FLastResult := E.TurnResult;
        JoinThread;
        FreeAdopted;
      end;
  end;
  if Assigned(FOnEvent) and not FDestroying then
    try
      FOnEvent(Self, E);
    except
      { a failing handler must not lose the events after it; the IDE reports it }
      if Assigned(Classes.ApplicationHandleException) then Classes.ApplicationHandleException(Self);
    end;
end;

procedure TAiSession.DrainEvents;
var
  L: TList;
  I, J, K: Integer;
  E: TAiEvent;
  B: TKitStringBuilder;
begin
  L := TList.Create;
  B := TKitStringBuilder.Create;
  try
    FLock.Enter;
    try
      for I := 0 to FQueue.Count - 1 do L.Add(FQueue[I]);
      FQueue.Clear;
      FPosted := False;
    finally
      FLock.Leave;
    end;
    I := 0;
    while I < L.Count do
    begin
      { each event leaves the list before it is handed over: the list frees only the rest }
      E := TAiEvent(L[I]);
      L[I] := nil;
      J := I + 1;
      if E.Kind = aeDelta then
      begin
        { the deltas of one block that follow each other become one }
        while (J < L.Count) and (TAiEvent(L[J]).Kind = aeDelta) and (TAiEvent(L[J]).Index = E.Index) and
          (TAiEvent(L[J]).BlockKind = E.BlockKind) do Inc(J);
        if J > I + 1 then
        begin
          B.Clear;
          B.Append(E.Text);
          for K := I + 1 to J - 1 do
          begin
            B.Append(TAiEvent(L[K]).Text);
            TAiEvent(L[K]).Free;
            L[K] := nil;
          end;
          E.Text := B.Text;
        end;
      end;
      I := J;
      try
        HandOver(E);
      finally
        E.Free;
      end;
    end;
  finally
    for I := 0 to L.Count - 1 do TObject(L[I]).Free;
    L.Free;
    B.Free;
  end;
end;

procedure TAiSession.ShareCheckpoints(C: TAiCheckpoints);
begin
  if FOwnsCheckpoints then FCheckpoints.Free;
  FCheckpoints := C;
  FOwnsCheckpoints := False;
end;

procedure TAiSession.AdoptChild(Obj: TObject);
begin
  FLock.Enter;
  try
    FAdopted.Add(Obj);
  finally
    FLock.Leave;
  end;
end;

{ what AdoptChild gave the session, freed (main thread) }
procedure TAiSession.FreeAdopted;
var
  L: TList;
  I: Integer;
begin
  L := TList.Create;
  try
    FLock.Enter;
    try
      for I := 0 to FAdopted.Count - 1 do L.Add(FAdopted[I]);
      FAdopted.Clear;
    finally
      FLock.Leave;
    end;
    for I := 0 to L.Count - 1 do TObject(L[I]).Free;
  finally
    L.Free;
  end;
end;

procedure TAiSession.ShareCost(Parent: TAiSession);
begin
  FCostParent := Parent;
end;

function TAiSession.UsageForParent(const U: TAiUsage): TAiUsage;
begin
  if (FCostParent <> nil) and (FBackend.ModelName <> FCostParent.Backend.ModelName) then
    Result := UsageOnSide(FBackend, U)
  else
    Result := U;
end;

procedure TAiSession.AddTurnChildUsage(const U: TAiUsage);
begin
  FLock.Enter;
  try
    AddUsage(FChildTurn, U);
  finally
    FLock.Leave;
  end;
end;

function TAiSession.TurnSpent: TAiUsage;
begin
  Result := FTurnBase;
  AddUsage(Result, FTurnUsage);
  FLock.Enter;
  try
    AddUsage(Result, FChildTurn);
  finally
    FLock.Leave;
  end;
end;

procedure TAiSession.AddChildUsage(const U: TAiUsage);
begin
  AddUsage(FTotal, U);
end;

function TAiSession.LastAnswer: string;
var
  I, K: Integer;
  M: TAiMessage;
begin
  Result := '';
  for I := FConversation.Count - 1 downto 0 do
  begin
    M := FConversation[I];
    if M.Role <> arAssistant then Continue;
    for K := 0 to M.Count - 1 do
      if (M[K].Kind = abText) and (Trim(M[K].Text) <> '') then
      begin
        if Result <> '' then Result := Result + #10;
        Result := Result + M[K].Text;
      end;
    if Result <> '' then Exit;
  end;
end;

procedure TAiSession.JoinThread;
begin
  if FThread = nil then Exit;
  FThread.WaitFor;
  FreeAndNil(FThread);
end;

function TAiSession.Busy: Boolean;
begin
  Result := FThread <> nil;
end;

procedure TAiSession.StartThread;
begin
  FCancelled := False;
  FBackend.ResetCancel;
  FLastResult := atrNone;
  FChecks := 0;
  FTurnChanged := False;
  FTurnBase := FTotal;
  FillChar(FTurnUsage, SizeOf(FTurnUsage), 0);
  FLock.Enter;
  try
    FillChar(FChildTurn, SizeOf(FChildTurn), 0);
  finally
    FLock.Leave;
  end;
  FThread := TAiTurnThread.Create(Self);
end;

procedure TAiSession.Send(const UserText, Context: string; Pictures: TAiMessage);
var
  Msg: TAiMessage;
  I: Integer;
begin
  if Busy then raise Exception.Create('The assistant is still working on the last message.');
  Msg := FConversation.Last;
  if (Msg = nil) or (Msg.Role <> arUser) then
  begin
    Msg := TAiMessage.Create(arUser);
    FConversation.Add(Msg);
  end;
  if Context <> '' then Msg.AddText(Context).IsContext := True;
  Msg.AddText(UserText);
  if Pictures <> nil then
  begin
    for I := 0 to Pictures.Count - 1 do Msg.AddImage(Pictures[I].Name, Pictures[I].Text, Pictures[I].Summary);
    Pictures.DeleteFrom(0);
  end;
  if FOwnsCheckpoints then FCheckpoints.BeginTurn(UserText);
  StartThread;
end;

procedure TAiSession.SendWhileBusy(const UserText, Context: string);
begin
  FLock.Enter;
  try
    FPendingText.Add(UserText);
    FPendingContext.Add(Context);
  finally
    FLock.Leave;
  end;
end;

function TAiSession.TakeUnsent: string;
var
  I: Integer;
begin
  Result := '';
  FLock.Enter;
  try
    for I := 0 to FPendingText.Count - 1 do
    begin
      if Result <> '' then Result := Result + #10#10;
      Result := Result + FPendingText[I];
    end;
    FPendingText.Clear;
    FPendingContext.Clear;
  finally
    FLock.Leave;
  end;
end;

{ worker thread: the messages sent while the turn runs added to Msg - Intro (UTF-8; '' none) and each one's context
  as the harness's text, then its words -, and forgotten; how many }
function TAiSession.TakePending(Msg: TAiMessage; const Intro: string): Integer;
var
  I: Integer;
begin
  FLock.Enter;
  try
    Result := FPendingText.Count;
    for I := 0 to Result - 1 do
    begin
      if (I = 0) and (Intro <> '') then Msg.AddText(Intro).IsContext := True;
      if FPendingContext[I] <> '' then Msg.AddText(FPendingContext[I]).IsContext := True;
      Msg.AddText(FPendingText[I]);
    end;
    FPendingText.Clear;
    FPendingContext.Clear;
  finally
    FLock.Leave;
  end;
end;

{ worker thread: Count messages of the user's went to the model in the conversation's last message }
procedure TAiSession.TellTaken(Count: Integer);
var
  I: Integer;
begin
  for I := 1 to Count do PostSimple(aeUserText, IntToStr(FConversation.Count - 1), '', False);
end;

procedure TAiSession.AddNote(const Utf8: string);
var
  Msg: TAiMessage;
begin
  if Busy then raise Exception.Create('The assistant is still working.');
  Msg := FConversation.Last;
  if (Msg = nil) or (Msg.Role <> arUser) then
  begin
    Msg := TAiMessage.Create(arUser);
    FConversation.Add(Msg);
  end;
  Msg.AddText(Utf8).IsContext := True;
end;

procedure TAiSession.Reloaded;
var
  I: Integer;
  M: TAiMessage;
begin
  if Busy then raise Exception.Create('The assistant is still working.');
  FillChar(FTotal, SizeOf(FTotal), 0);
  FContextTokens := 0;
  for I := 0 to FConversation.Count - 1 do
  begin
    M := FConversation[I];
    if M.Role <> arAssistant then Continue;
    AddUsage(FTotal, M.Usage);
    if M.ContextTokens > 0 then FContextTokens := M.ContextTokens;
  end;
  FContextWindow := FBackend.ContextWindow;
  FAllowed := [];
  FLastResult := atrNone;
end;

function TAiSession.GetAllowAll: Boolean;
begin
  Result := FAllowed = [Low(TAiApprovalKind)..High(TAiApprovalKind)];
end;

procedure TAiSession.SetAllowAll(Value: Boolean);
begin
  if Value then FAllowed := [Low(TAiApprovalKind)..High(TAiApprovalKind)] else FAllowed := [];
end;

procedure TAiSession.SetFiles(Value: TAiTextAccess);
begin
  if Value = FFiles then Exit;
  FFiles.Free;
  FFiles := Value;
end;

{ the bytes the tools' results of one round may take: a quarter of the model's context window
  (some 3 bytes a token in code), else of 100,000 tokens; 16 KB at least }
function TAiSession.ResultBudget: Integer;
var
  Window: Int64;
begin
  Window := FBackend.ContextWindow;
  if Window <= 0 then Window := 100000;
  if Window > 2000000 then Window := 2000000;
  Result := Integer(Window div 4) * 3;
  if Result < 16384 then Result := 16384;
end;

function TAiSession.CanRetry: Boolean;
var
  Last: TAiMessage;
begin
  Last := FConversation.Last;
  { after the user's message, or an answer the server paused (sent again as it is, it goes on) }
  Result := not Busy and (Last <> nil) and ((Last.Role = arUser) or
    ((Last.Role = arAssistant) and (Last.StopReason = asPauseTurn)));
end;

procedure TAiSession.Retry;
begin
  if not CanRetry then Exit;
  StartThread;
end;

procedure TAiSession.Cancel;
begin
  FCancelled := True;
  if FBackend <> nil then FBackend.Cancel;
end;

procedure TAiSession.Clear;
begin
  if Busy then raise Exception.Create('The assistant is still working.');
  FConversation.Clear;
  FCheckpoints.Clear;
  FAllowed := [];
  FCodeChanged := False;
  FLastResult := atrNone;
  FillChar(FTotal, SizeOf(FTotal), 0);
  FContextTokens := 0;
end;

procedure TAiSession.SetSystem(const Value: string);
begin
  { the worker thread reads it during a turn }
  if Busy then raise Exception.Create('The assistant is still working.');
  FSystem := Value;
end;

procedure TAiSession.SetBackend(ABackend: TAiBackend);
begin
  if Busy then raise Exception.Create('The assistant is still working.');
  if ABackend = FBackend then Exit;
  FBackend.Free;
  FBackend := ABackend;
end;

{ the turn, in the worker thread }
procedure TAiSession.RunTurn(Thread: TThread);
var
  Msg, Results: TAiMessage;
  ResBlock: TAiBlock;
  Calls: TList;
  Rounds, I, Budget, N: Integer;
  Res: TAiToolResult;
  Events: TAiSessionEvents;
  Context: TAiSessionContext;
  Outcome: TAiTurnResult;
  E: TAiEvent;
  Spent: Double;
  Pics: TAiMessage;          // the round's pictures, which go after its results
begin
  Outcome := atrError;
  Events := TAiSessionEvents.Create(Self);
  Context := TAiSessionContext.Create(Self, TAiTurnThread(Thread));
  Calls := TList.Create;
  Pics := TAiMessage.Create(arUser);
  try
    try
      PostSimple(aeTurnStarted, FBackend.ModelName, '', False);
      Rounds := 0;
      repeat
        if FCancelled then raise EAiCancelled.Create('Cancelled.');
        if CostReached(Spent) then
        begin
          PostSimple(aeStatus, Format('This chat has cost about $%s, its limit is $%s (Settings): press Continue to ' +
            'allow as much again.', [DollarText(Spent), DollarText(FCostLimit)]), '', True);
          Outcome := atrCostLimit;
          Exit;
        end;
        Msg := FBackend.Send(FConversation, FSystem, FTools, Events);
        AddUsage(FTurnUsage, Msg.Usage);
        if FCostParent <> nil then FCostParent.AddTurnChildUsage(UsageForParent(Msg.Usage));
        E := NewEvent(aeUsage);
        E.Usage := Msg.Usage;
        E.ContextTokens := Msg.ContextTokens;
        E.ContextWindow := FBackend.ContextWindow;
        E.CompactAt := FBackend.CompactAt;
        E.CanCompact := FBackend.ModelCompacts;
        E.Text := Msg.Model;
        E.StopReason := Msg.StopReason;
        Post(E);
        if Msg.StopReason = asRefusal then
        begin
          if Msg.StopDetail <> '' then
            PostSimple(aeError, 'The model declined to answer (' + Msg.StopDetail + ').', '', True)
          else
            PostSimple(aeError, 'The model declined to answer.', '', True);
          Msg.Free;
          Outcome := atrRefused;
          Exit;
        end;
        FConversation.Add(Msg);
        if Msg.StopReason = asPauseTurn then
        begin
          { the server paused its own tool loop: send again (a round, so that it ends) }
          Inc(Rounds);
          if Rounds >= FMaxRounds then
          begin
            PostSimple(aeStatus, Format('Paused after %d rounds: press Continue to let the assistant go on.',
              [Rounds]), '', True);
            Outcome := atrLimit;
            Exit;
          end;
          Continue;
        end;
        Calls.Clear;
        for I := 0 to Msg.Count - 1 do
          if Msg[I].Kind = abToolCall then Calls.Add(Msg[I]);
        if Calls.Count = 0 then
        begin
          if Msg.StopReason = asMaxTokens then
            PostSimple(aeStatus, 'The answer reached the output token limit (max_tokens).', '', True)
          else
          begin
            { what the user sent meanwhile is the next message }
            Results := TAiMessage.Create(arUser);
            N := TakePending(Results, '');
            if N > 0 then
            begin
              FConversation.Add(Results);
              TellTaken(N);
              Continue;
            end;
            Results.Free;
            if CheckAfterTurn(Thread, Context) or CheckHooksAfterTurn(Context) then Continue;
          end;
          Outcome := atrDone;
          Exit;
        end;
        Results := TAiMessage.Create(arUser);
        Budget := ResultBudget;
        Pics.DeleteFrom(0);
        try
          for I := 0 to Calls.Count - 1 do
          begin
            Res := TAiToolResult.Create;
            try
              if FCancelled then Res.Fail(SNotRun)
              else if Msg.StopReason = asMaxTokens then
                Res.Fail('Not run: the response reached the output token limit (max_tokens) before ' +
                  'this tool call was complete. Repeat the call; split large content into smaller edits.')
              else
                RunTool(Thread, Context, TAiBlock(Calls[I]), Res, Budget);
              ResBlock := Results.AddToolResult(TAiBlock(Calls[I]).Id, Res.Text, Res.IsError);
              ResBlock.Summary := Res.Summary;
              ResBlock.Diff := Res.Diff;
              { a tool's picture goes after the results: the APIs take the results first }
              if Res.ImageData <> '' then Pics.AddImage(Res.ImageMime, Res.ImageData, Res.ImageText);
            finally
              Res.Free;
            end;
          end;
          for I := 0 to Pics.Count - 1 do Results.AddImage(Pics[I].Name, Pics[I].Text, Pics[I].Summary);
        except
          Results.Free;
          raise;
        end;
        { what the user sent meanwhile goes with the results, unless the turn stops here }
        if FCancelled then N := 0
        else N := TakePending(Results, 'The user wrote this while you were working. Read it before you go on:');
        FConversation.Add(Results);
        if N > 0 then TellTaken(N);
        if FCancelled then raise EAiCancelled.Create('Cancelled.');
        Inc(Rounds);
        if Rounds >= FMaxRounds then
        begin
          PostSimple(aeStatus, Format('Paused after %d tool rounds: press Continue to let the assistant go on.',
            [Rounds]), '', True);
          Outcome := atrLimit;
          Exit;
        end;
      until False;
    except
      on Ex: EAiCancelled do
      begin
        Outcome := atrCancelled;
        PostSimple(aeStatus, 'Stopped.', '', False);
      end;
      on Ex: Exception do
      begin
        Outcome := atrError;
        PostSimple(aeError, IdeToUtf8(Ex.Message), Ex.ClassName, True);
      end;
    end;
  finally
    Pics.Free;
    Calls.Free;
    Context.Free;
    Events.Free;
    E := NewEvent(aeTurnFinished);
    E.TurnResult := Outcome;
    Post(E);
  end;
end;

{ worker thread: the chat's estimated cost now reached its limit (Spent: that cost) - with its sub-agents' in this
  turn; a sub-agent weighs its chat's }
function TAiSession.CostReached(out Spent: Double): Boolean;
var
  U: TAiUsage;
begin
  Spent := 0;
  Result := False;
  if FCostLimit <= 0 then Exit;
  if FCostParent <> nil then U := FCostParent.TurnSpent else U := TurnSpent;
  Spent := FBackend.EstimateCost(U);
  Result := Spent >= FCostLimit;
end;

{ worker thread, the model ended its turn: when the turn changed code that no call compiled since, the
  harness compiles the active project itself (shown as the tool's call). True when the compile found
  errors: they went to the model as a user message of their own, and the turn goes on }
function TAiSession.CheckAfterTurn(Thread: TThread; Context: TAiToolContext): Boolean;
var
  Call: TAiBlock;
  Res: TAiToolResult;
  Msg: TAiMessage;
  Budget: Integer;
begin
  Result := False;
  if not FCheckCode or FReadOnly or not FCodeChanged or FCancelled or (FTools.Find(CheckTool) = nil) then Exit;
  if FChecks >= MaxChecks then
  begin
    PostSimple(aeStatus, Format('The project still does not compile after %d checks: the assistant stops here.',
      [MaxChecks]), '', True);
    Exit;
  end;
  Inc(FChecks);
  FCodeChanged := False;
  Call := TAiBlock.Create(abToolCall);
  Res := TAiToolResult.Create;
  try
    Call.Name := CheckTool;
    Call.Id := 'harness-check';
    Call.Input := TJson.NewObject;
    Budget := ResultBudget;
    RunTool(Thread, Context, Call, Res, Budget);
    if FCancelled then raise EAiCancelled.Create('Cancelled.');
    if Res.IsError then
    begin
      { no project to compile, or the compile could not run: nothing for the model to fix }
      PostSimple(aeStatus, 'The changes could not be compiled: ' + ResultSummary('', Res.Text, True), '', False);
      Exit;
    end;
    if not Res.Problems then
    begin
      PostSimple(aeStatus, 'The changes compile.', '', False);
      Exit;
    end;
    { the next check comes after the model changed code again: one that only answers is not asked twice }
    Msg := TAiMessage.Create(arUser);
    Msg.AddText(BuildCheckOpen + #10 + 'The harness compiled the active project after your changes in this turn, ' +
      'and the compile failed:'#10 + Res.Text + #10 + 'Fix the errors, compile again (compile_project), then ' +
      'finish. If an error cannot be fixed, say why.'#10 + BuildCheckClose).IsContext := True;
    FConversation.Add(Msg);
    PostSimple(aeStatus, 'The changes do not compile: the assistant gets the errors.', '', False);
    Result := True;
  finally
    Res.Free;
    Call.Free;
  end;
end;

{ worker thread, the model ended its turn and the compile's check had nothing to say: when the turn changed something,
  the host's check (TurnCheck). True when it failed: what it said went to the model as a user message of its own, and
  the turn goes on - at most MaxChecks checks in a turn, the compile's counted }
function TAiSession.CheckHooksAfterTurn(Context: TAiToolContext): Boolean;
var
  Msg: TAiMessage;
  Problem: string;
  Ran: Integer;
begin
  Result := False;
  if not Assigned(FTurnCheck) or FReadOnly or not FTurnChanged or FCancelled then Exit;
  FTurnChanged := False;
  if FChecks >= MaxChecks then
  begin
    PostSimple(aeStatus, Format('The project''s checks still fail after %d tries: the assistant stops here.',
      [MaxChecks]), '', True);
    Exit;
  end;
  Problem := FTurnCheck(Context, Ran);
  if FCancelled then raise EAiCancelled.Create('Cancelled.');
  if Problem = '' then
  begin
    if Ran > 0 then PostSimple(aeStatus, 'The project''s afterTurn hooks ran.', '', False);
    Exit;
  end;
  Inc(FChecks);
  Msg := TAiMessage.Create(arUser);
  Msg.AddText(HookCheckOpen + #10 + 'After your turn the harness ran the project''s afterTurn hooks, and one ' +
    'failed:'#10 + Problem + #10 + 'Fix what it reports, then finish. If it cannot be fixed, say why.'#10 +
    HookCheckClose).IsContext := True;
  FConversation.Add(Msg);
  PostSimple(aeStatus, 'The project''s afterTurn hook failed: the assistant gets its output.', '', False);
  Result := True;
end;

procedure TAiSession.RunTool(Thread: TThread; Context: TAiToolContext; Call: TAiBlock; Res: TAiToolResult;
  var Budget: Integer);
var
  Tool: TAiTool;
  Schema, Bad: TJson;
  Problem: string;
  E: TAiEvent;
  Limit, Cut, Total: Integer;
begin
  Tool := FTools.Find(Call.Name);
  E := NewEvent(aeToolStarted);
  E.Text := Call.Name;
  if (Tool <> nil) and (Call.Input <> nil) then
    try
      E.Detail := Tool.Summarize(Call.Input);
    except
      E.Detail := '';
    end;
  if Call.Input <> nil then E.Data := Call.Input.ToJson;
  Post(E);
  try
    if Tool = nil then
      Res.Fail('There is no tool called "' + Call.Name + '".')
    else if Call.Input = nil then
    begin
      { the input was not valid JSON: it goes back to the model as it came }
      Bad := TJson.NewObject;
      try
        Bad.PutStr('INVALID_JSON', Call.InputText);
        Res.Fail(Bad.ToJson);
      finally
        Bad.Free;
      end;
    end
    else
    begin
      Schema := Tool.Schema;
      try
        Problem := ValidateInput(Schema.Obj('input_schema'), Call.Input);
      finally
        Schema.Free;
      end;
      if Problem <> '' then Res.Fail('Invalid input: ' + Problem)
      else if FReadOnly and not Tool.ReadsOnly(Call.Input) then
      begin
        Res.Fail('Not run: the chat is in Ask mode, where you only read, explain and plan. Describe the change ' +
          'or the plan instead; the user switches to Agent mode to let you carry it out.');
        Res.Summary := 'not run: Ask mode';
      end
      else
      begin
        FCurTool := Tool;
        FCurInput := Call.Input;
        FCurResult := Res;
        FCurContext := Context;
        FCurTitle := '';
        FEditNote := '';
        FCurDiff := '';
        FCurApproved := not Tool.AsksFirst(Call.Input);
        try
          if not FCurApproved then TAiTurnThread(Thread).RunSync(DoApprove);
          if FCurApproved then
          begin
            if Tool.RunsInMainThread then TAiTurnThread(Thread).RunSync(DoExecute)
            else Tool.Execute(Context, FCurInput, Res);
            if FEditNote <> '' then Res.Text := Res.Text + #10#10 + FEditNote;
            if not Res.IsError then Res.Diff := FCurDiff;
            { what the session's check after the turn needs to know }
            if not Res.IsError then
              if Tool.ChecksCode then
              begin
                { a compile of another project says nothing of the active one's code }
                if not Res.OtherProject then FCodeChanged := FCodeChanged and Res.Problems;
              end
              else if Tool.ChangesCode(FCurInput) then FCodeChanged := True;
            if not Res.IsError and (Tool.ChangesCode(FCurInput) or Tool.ListsChange(FCurInput)) then
              FTurnChanged := True;
          end;
        finally
          FCurInput := nil;
          FreeAndNil(FEditedInput);
        end;
      end;
    end;
  except
    on Ex: EAiCancelled do Res.Fail(SNotRun);
    on Ex: Exception do Res.Fail('The tool failed: ' + IdeToUtf8(Ex.Message));
  end;
  { a result larger than what is left of the round's share of the context window is cut at a line,
    with a note on how to ask for less }
  Limit := Budget;
  if Limit < 4096 then Limit := 4096;
  Total := Length(Res.Text);
  if Total > Limit then
  begin
    Res.Text := TruncateUtf8(Res.Text, Limit);
    Cut := Length(Res.Text);
    while (Cut > Limit div 2) and (Res.Text[Cut] <> #10) do Dec(Cut);
    if Res.Text[Cut] = #10 then SetLength(Res.Text, Cut);
    Res.Text := Res.Text + Format(#10'[The result was cut here, at %d of its %d bytes, to fit the model''s ' +
      'context window. Ask for less: read_file with offset and limit, search_code with max_results, a narrower ' +
      'scope or filter.]', [Length(Res.Text), Total]);
    if Res.Summary <> '' then Res.Summary := Res.Summary + ' (cut)';
  end;
  Dec(Budget, Length(Res.Text));
  Res.Summary := ResultSummary(Res.Summary, Res.Text, Res.IsError);
  E := NewEvent(aeToolFinished);
  E.Text := Res.Summary;
  E.Detail := Call.Name;
  E.Data := Res.Text;
  E.Diff := Res.Diff;
  E.IsError := Res.IsError;
  Post(E);
end;

{ Change's lines for the question and the transcript (TAiChangePreview.Diff), made once per preview }
procedure PreviewDiff(Change: TAiChangePreview);
begin
  if Change.IsAction then Change.Diff := ''
  else Change.Diff := ChangeDiffText(Change.FileName, Change.Title, Change.Before, Change.After, 2);
end;

{ main thread: the change described and approved }
procedure TAiSession.DoApprove;
var
  Change: TAiChangePreview;
  Reason, Shown, Field: string;
  Kind: TAiApprovalKind;
begin
  FCurApproved := False;
  DrainEvents;
  if FCancelled then
  begin
    FCurResult.Fail(SNotRun);
    Exit;
  end;
  Change := TAiChangePreview.Create;
  try
    try
      if not FCurTool.Preview(FCurInput, Change, FCurResult) then Exit;
      PreviewDiff(Change);
      FCurTitle := IdeToUtf8(Change.Title);
      Kind := FCurTool.ApprovalKind(FCurInput);
      if (Kind in FAllowed) or Change.Allowed then
      begin
        FCurApproved := True;
        FCurDiff := Change.Diff;
        Exit;
      end;
      if FApprover = nil then
      begin
        FCurResult.Fail('Not run: changes cannot be approved here.');
        Exit;
      end;
      Reason := '';
      Shown := Change.EditText;
      case FApprover.Approve(FCurTool, Change, Kind, Reason) of
        aaAllowAll:
          begin
            Include(FAllowed, Kind);
            FCurApproved := True;
          end;
        aaAllow, aaRemember: FCurApproved := True;
      else
        if Trim(Reason) <> '' then
          FCurResult.Fail('The user denied this change and said: ' + Reason)
        else
          FCurResult.Fail('The user denied this change. Do not try it again; ask the user what to do instead.');
        FCurResult.Summary := 'denied by the user';
      end;
      { the user's own text in place of the proposed one: the call runs with it, if it still can }
      if FCurApproved and Change.Edited and (Change.EditName <> '') and (Change.EditText <> Shown) then
      begin
        Field := Change.EditName;
        FEditedInput := FCurInput.Clone;
        FEditedInput.PutStr(Field, Change.EditText);
        FCurInput := FEditedInput;
        Change.Clear;
        if not FCurTool.Preview(FCurInput, Change, FCurResult) then
        begin
          FCurApproved := False;
          FCurResult.Text := 'The user changed the proposed ' + Field + ' before allowing the call, and with ' +
            'their text it cannot be made: ' + FCurResult.Text;
          Exit;
        end;
        PreviewDiff(Change);
        FEditNote := 'Note: the user changed your proposed ' + Field + ' before allowing the call; what was ' +
          'applied is this:' + #10 + TruncateUtf8(FEditedInput.Str(Field), 8000);
      end;
      { the change as the transcript shows it once it is made }
      if FCurApproved then FCurDiff := Change.Diff;
    except
      on Ex: Exception do
      begin
        { a preview that failed after the approval (the user's text) runs nothing }
        FCurApproved := False;
        FCurResult.Fail('The tool failed: ' + IdeToUtf8(Ex.Message));
      end;
    end;
  finally
    Change.Free;
  end;
end;

{ main thread: the tool runs }
procedure TAiSession.DoExecute;
var
  Changed: TStringList;
  I: Integer;
  Exists: Boolean;
  Text: string;
begin
  if FCancelled then
  begin
    FCurResult.Fail(SNotRun);
    Exit;
  end;
  Changed := TStringList.Create;
  try
    { the files' texts before the call, kept at the turn's first change of each; a file that cannot
      be read is left out }
    if FFiles <> nil then
    begin
      try
        FCurTool.ChangedFiles(FCurInput, Changed);
      except
        Changed.Clear;
      end;
      for I := Changed.Count - 1 downto 0 do
        try
          Text := FFiles.ReadText(Changed[I], Exists);
          FCheckpoints.FileBefore(Changed[I], Exists, Text);
        except
          Changed.Delete(I);
        end;
    end;
    FUndoTool := '';
    FUndoInput := '';
    try
      FCurTool.Execute(FCurContext, FCurInput, FCurResult);
    except
      on Ex: EAiCancelled do FCurResult.Fail(SNotRun);
      on Ex: Exception do FCurResult.Fail('The tool failed: ' + IdeToUtf8(Ex.Message));
    end;
    { what the call made of them; a change asked for that cannot be put back is kept by its title }
    for I := 0 to Changed.Count - 1 do
      try
        Text := FFiles.ReadText(Changed[I], Exists);
        FCheckpoints.FileAfter(Changed[I], Exists, Text);
      except
      end;
    if (FUndoTool <> '') and not FCurResult.IsError then
      FCheckpoints.AddOther(FCurTool.Name, FCurTitle, FUndoTool, FUndoInput)
    else if (Changed.Count = 0) and (FCurTitle <> '') and not FCurResult.IsError and FCurTool.ListsChange(FCurInput) then
      FCheckpoints.AddOther(FCurTool.Name, FCurTitle);
  finally
    Changed.Free;
  end;
end;

end.