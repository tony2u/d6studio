{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiAgents;

{ Sub-agents: the tool run_agents, with which the assistant hands one to MaxAgents tasks to assistants of their own that
  work at the same time. Each is a session (AiAgent's TAiSession) with a conversation of its own - the task as its one
  message -, a new backend of the chat's provider on the model the settings give sub-agents, else the chat's
  (TAiBackend.NewAgentBackend), and the harness's tools but
  run_agents (AiHost.NewAgentTools); only its last answer comes back, as the call's result, so its reading and its
  steps take no room in the chat's context. Its changes are asked about as the chat's own are (the window's approver,
  told the agent's number: TAiApprover.Agent), recorded in the chat's checkpoints (Changes puts them back), and Ask
  mode holds for it too. Its events go to the chat's OnEvent with their Agent set - the transcript shows each agent as a
  row under the call's, its calls under it -, its usage counts to the chat's (on another model, priced at its own
  prices: TAiSession.UsageForParent).
  The call runs in the chat's worker thread and waits there while the agents work: the main thread stays free for
  their events and questions. Stopped, it stops them and gives them to the chat's session, which frees them in the main
  thread (TAiSession.AdoptChild). }

interface

{$I ..\kit\KitCompiler.inc}

uses
  AiCore;

const
  RunAgentsToolName = 'run_agents';
  { the agents one call starts at most }
  MaxAgents = 4;

{ run_agents, added to List }
procedure AddAgentTools(List: TAiToolList);

implementation

uses
  Windows, SysUtils, Classes, AiJson, AiText, AiAgent, AiHost;

const
  { what an agent's system prompt adds to the chat's }
  AgentNote = #10#10'You are a sub-agent: the assistant of this chat handed you one task, the only message you get. ' +
    'Do it with your tools, without asking questions - nobody answers them. Your changes are shown to the user first, ' +
    'as the assistant''s are. When you are done, answer with a short report for the assistant: what you found or ' +
    'changed, with the files and lines that matter. Only that answer reaches it.';

type
  TAgentRun = class;

  { one agent of a run: its task, its session and how it ended }
  TAgentItem = class
  public
    Run: TAgentRun;
    Index: Integer;           // 1-based
    Description: string;      // UTF-8, the transcript's line
    Prompt: string;           // UTF-8, its task
    Session: TAiSession;
    Approver: TAiApprover;
    Ended: Boolean;
    Outcome: TAiTurnResult;
    Error: string;            // UTF-8, the last error it reported
    Answer: string;           // UTF-8, its last answer
    destructor Destroy; override;
    { the agent's event (main thread): to the chat, its usage counted, its end noted }
    procedure Event(Sender: TObject; E: TAiEvent);
  end;

  { the agents of one run_agents call }
  TAgentRun = class
  public
    Parent: TAiSession;
    Items: TList;
    Remaining: Integer;       // the agents still working (main thread writes, the worker reads)
    constructor Create(AParent: TAiSession);
    destructor Destroy; override;
    function Item(I: Integer): TAgentItem;
    { main thread: the sessions made and their tasks sent }
    procedure Start;
    { main thread: each agent's answer taken, its end told to the chat, its session freed }
    procedure Finish;
    { any thread: every agent stopped }
    procedure CancelAll;
    { the call's result: each agent's report }
    function Report: string;
    { the chat told of an agent (main thread): Text its line, Data its answer }
    procedure Tell(Kind: TAiEventKind; Item: TAgentItem; const Text, Data: string; IsError: Boolean);
  end;

  { asks the chat's approver about an agent's change, the agent named (TAiApprover.Agent) }
  TAgentApprover = class(TAiApprover)
  private
    FInner: TAiApprover;
  public
    constructor Create(AInner: TAiApprover; AAgent: Integer);
    function Approve(Tool: TAiTool; Change: TAiChangePreview; Kind: TAiApprovalKind;
      out Reason: string): TAiApproval; override;
  end;

  TAgentsTool = class(TAiTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function RunsInMainThread: Boolean; override;
    function Summarize(Input: TJson): string; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

procedure AddAgentTools(List: TAiToolList);
begin
  List.Add(TAgentsTool.Create);
end;

{ ---------------------------------------------------------------- TAgentApprover }

constructor TAgentApprover.Create(AInner: TAiApprover; AAgent: Integer);
begin
  inherited Create;
  FInner := AInner;
  Agent := AAgent;
end;

function TAgentApprover.Approve(Tool: TAiTool; Change: TAiChangePreview; Kind: TAiApprovalKind;
  out Reason: string): TAiApproval;
var
  Was: Integer;
begin
  Was := FInner.Agent;
  FInner.Agent := Agent;
  try
    Result := FInner.Approve(Tool, Change, Kind, Reason);
  finally
    FInner.Agent := Was;
  end;
end;

{ ---------------------------------------------------------------- TAgentItem }

destructor TAgentItem.Destroy;
begin
  Session.Free;
  Approver.Free;
  inherited;
end;

procedure TAgentItem.Event(Sender: TObject; E: TAiEvent);
begin
  E.Agent := Index;
  case E.Kind of
    aeUsage: Run.Parent.AddChildUsage(Session.UsageForParent(E.Usage));
    aeError: Error := E.Text;
  end;
  if Assigned(Run.Parent.OnEvent) then Run.Parent.OnEvent(Run.Parent, E);
  { counted last: the waiting call may end the run as soon as none remains }
  if (E.Kind = aeTurnFinished) and not Ended then
  begin
    Ended := True;
    Outcome := E.TurnResult;
    Dec(Run.Remaining);
  end;
end;

{ ---------------------------------------------------------------- TAgentRun }

constructor TAgentRun.Create(AParent: TAiSession);
begin
  inherited Create;
  Parent := AParent;
  Items := TList.Create;
end;

destructor TAgentRun.Destroy;
var
  I: Integer;
begin
  for I := 0 to Items.Count - 1 do TObject(Items[I]).Free;
  Items.Free;
  inherited;
end;

function TAgentRun.Item(I: Integer): TAgentItem;
begin
  Result := TAgentItem(Items[I]);
end;

procedure TAgentRun.Tell(Kind: TAiEventKind; Item: TAgentItem; const Text, Data: string; IsError: Boolean);
var
  E: TAiEvent;
begin
  if not Assigned(Parent.OnEvent) then Exit;
  E := TAiEvent.Create;
  try
    E.Kind := Kind;
    E.Agent := Item.Index;
    E.Text := Text;
    E.Data := Data;
    E.IsError := IsError;
    Parent.OnEvent(Parent, E);
  finally
    E.Free;
  end;
end;

procedure TAgentRun.Start;
var
  I: Integer;
  It: TAgentItem;
  S: TAiSession;
begin
  for I := 0 to Items.Count - 1 do
  begin
    It := Item(I);
    Tell(aeAgentStarted, It, It.Description, '', False);
    try
      S := TAiSession.Create(Parent.Backend.NewAgentBackend, NewAgentTools, Parent.System + AgentNote);
      It.Session := S;
      S.ShareCheckpoints(Parent.Checkpoints);
      S.ShareCost(Parent);
      S.Files := NewTextAccess;
      S.MaxRounds := Parent.MaxRounds;
      S.CheckCode := Parent.CheckCode;
      S.CostLimit := Parent.CostLimit;
      S.ReadOnly := Parent.ReadOnly;
      S.Allowed := Parent.Allowed;
      if Parent.Approver <> nil then
      begin
        It.Approver := TAgentApprover.Create(Parent.Approver, It.Index);
        S.Approver := It.Approver;
      end;
      S.OnEvent := It.Event;
      S.Send(It.Prompt, '');
      { its events come through the main thread, after this: none can end it before it is counted }
      Inc(Remaining);
    except
      on Ex: Exception do
      begin
        It.Ended := True;
        It.Outcome := atrError;
        It.Error := IdeToUtf8(Ex.Message);
      end;
    end;
  end;
end;

procedure TAgentRun.CancelAll;
var
  I: Integer;
begin
  for I := 0 to Items.Count - 1 do
    if Item(I).Session <> nil then Item(I).Session.Cancel;
end;

{ what an agent's end says, for the transcript and the report }
function OutcomeText(It: TAgentItem): string;
begin
  case It.Outcome of
    atrDone: Result := 'done';
    atrCancelled: Result := 'stopped';
    atrLimit: Result := 'paused at the tool-round limit';
    atrRefused: Result := 'the model declined';
  else
    if It.Error <> '' then Result := 'failed: ' + It.Error else Result := 'failed';
  end;
end;

procedure TAgentRun.Finish;
var
  I: Integer;
  It: TAgentItem;
begin
  for I := 0 to Items.Count - 1 do
  begin
    It := Item(I);
    if It.Session <> nil then It.Answer := It.Session.LastAnswer;
    Tell(aeAgentFinished, It, OutcomeText(It), It.Answer, It.Outcome <> atrDone);
    FreeAndNil(It.Session);
    FreeAndNil(It.Approver);
  end;
end;

function TAgentRun.Report: string;
var
  I: Integer;
  It: TAgentItem;
begin
  Result := '';
  for I := 0 to Items.Count - 1 do
  begin
    It := Item(I);
    if Result <> '' then Result := Result + #10#10;
    Result := Result + Format('Agent %d (%s), %s:', [It.Index, It.Description, OutcomeText(It)]);
    if It.Answer <> '' then Result := Result + #10 + It.Answer
    else Result := Result + #10'(no answer)';
  end;
end;

{ ---------------------------------------------------------------- TAgentsTool }

function TAgentsTool.Name: string;
begin
  Result := RunAgentsToolName;
end;

function TAgentsTool.Description: string;
begin
  Result := Format('Hands 1 to %d tasks to sub-agents that work at the same time, each an assistant with your tools ' +
    '(but this one) and a conversation of its own that starts with its task; each answers with a report, which is ' +
    'all you get back. Use it for independent work that would fill your context: searching or reviewing several ' +
    'parts of the project, or changes to separate files. Write each task so that it stands alone: the files, the ' +
    'goal, what to report. Their changes are shown to the user first, as yours are; do not give two of them the same ' +
    'file to change.', [MaxAgents]);
end;

procedure TAgentsTool.DefineInput(Schema: TJson);
var
  Items, Props, P, L: TJson;
begin
  SchemaArray(Schema, 'agents', 'object', Format('The sub-agents, 1 to %d.', [MaxAgents]), True);
  Items := Schema.Obj('properties').Obj('agents').Obj('items');
  Props := Items.PutObject('properties');
  P := Props.PutObject('description');
  P.PutStr('type', 'string');
  P.PutStr('description', 'What it does, in 3 to 6 words (the user sees it).');
  P := Props.PutObject('prompt');
  P.PutStr('type', 'string');
  P.PutStr('description', 'Its whole task: it knows nothing else of this chat.');
  L := Items.PutArray('required');
  L.AddString('description');
  L.AddString('prompt');
end;

function TAgentsTool.RunsInMainThread: Boolean;
begin
  Result := False;
end;

function TAgentsTool.Summarize(Input: TJson): string;
var
  L: TJson;
begin
  Result := '';
  if Input = nil then Exit;
  L := Input.Arr('agents');
  if L = nil then Exit;
  if L.Count = 1 then Result := '1 agent' else Result := Format('%d agents', [L.Count]);
end;

procedure TAgentsTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  Parent: TAiSession;
  Run: TAgentRun;
  L, T: TJson;
  I, Done: Integer;
  It: TAgentItem;
begin
  if not (Context.Session is TAiSession) then
  begin
    Res.Fail('run_agents runs only in a chat.');
    Exit;
  end;
  Parent := TAiSession(Context.Session);
  L := Input.Arr('agents');
  if (L = nil) or (L.Count = 0) or (L.Count > MaxAgents) then
  begin
    Res.Fail(Format('Give 1 to %d agents.', [MaxAgents]));
    Exit;
  end;
  Run := TAgentRun.Create(Parent);
  try
    for I := 0 to L.Count - 1 do
    begin
      T := L.Item(I);
      if not T.IsObject or (Trim(T.Str('prompt')) = '') then
      begin
        Res.Fail(Format('Agent %d needs a description and a prompt.', [I + 1]));
        Exit;
      end;
      It := TAgentItem.Create;
      It.Run := Run;
      It.Index := I + 1;
      It.Description := Trim(T.Str('description'));
      if It.Description = '' then It.Description := Format('Agent %d', [I + 1]);
      It.Prompt := T.Str('prompt');
      Run.Items.Add(It);
    end;
    Context.RunInMainThread(Run.Start);
    { the agents work in threads of their own; their events reach the main thread, which this thread leaves free }
    while (Run.Remaining > 0) and not Context.Cancelled do Sleep(100);
    if Context.Cancelled then
    begin
      Run.CancelAll;
      { their sessions are freed in the main thread, which this thread cannot call any more }
      Parent.AdoptChild(Run);
      Run := nil;
      Res.Fail('Not run to the end: the user stopped the assistant.');
      Exit;
    end;
    Context.RunInMainThread(Run.Finish);
    Done := 0;
    for I := 0 to Run.Items.Count - 1 do
      if Run.Item(I).Outcome = atrDone then Inc(Done);
    Res.Ok(Run.Report, Format('%d of %d agents done', [Done, Run.Items.Count]));
  finally
    Run.Free;
  end;
end;

end.
