{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiCore;

{ The provider-neutral core of the AI harness:
    * the conversation (TAiConversation of TAiMessage of TAiBlock): text, reasoning, tool calls
      and tool results. A block keeps its provider's native form (TAiBlock.Native) so that the
      provider gets it back byte for byte - reasoning blocks carry signatures that must not
      change;
    * TAiBackend, the abstract model backend: it sends the conversation with the tools and
      returns the next assistant message, streaming its parts to TAiBackendEvents. Backends
      register their class (RegisterAiBackend);
    * TAiProvider, what the harness offers: a registered class's provider, or one a provider
      catalog defines for an existing class; its models with their windows and prices come from
      the catalogs (SetAiProviderLoader). A backend is made for a provider from the settings;
    * context management, which every backend offers the same way: how full the model's
      context window is after a message (TAiMessage.ContextTokens, TAiBackend.ContextWindow),
      and the summary of a long conversation (compaction): once a request's prompt reaches
      TAiBackend.CompactAt tokens, the backend summarizes what came before - its provider's
      server, or the backend itself - and returns the summary as an abSummary block at the
      start of the message; the requests after it start there (TAiConversation.LastSummary).
      A provider may keep a summary encrypted - an abSummary block without text, its Native
      form readable only by that provider: the provider's backend starts its requests there
      itself, and the others send the conversation before it as it is;
    * TAiTool, the abstract tool: name, description, input schema, whether it changes something
      (then the session asks for approval first, with the preview the tool gives), and Execute;
    * TAiSettings, where backends and the harness keep their values.
  Text in the core is UTF-8. Nothing here knows the IDE. }

interface

uses
  Windows, SysUtils, Classes, Contnrs, AiJson;

type
  TAiRole = (arUser, arAssistant);

  { abSummary: a summary of the conversation before it, which it stands for in the requests
    after it; abImage: a picture in a user message (pasted, or a tool's: after the results) }
  { abServerCall / abServerResult: a call of a tool its provider runs itself (TAiServerTool: web_search) and its
    result, which the transcript shows and the provider gets back as they came (Native); the harness runs nothing }
  TAiBlockKind = (abText, abReasoning, abToolCall, abToolResult, abSummary, abOther, abImage, abServerCall,
    abServerResult);

  TAiStopReason = (asNone, asEndTurn, asToolUse, asMaxTokens, asRefusal, asPauseTurn,
    asStopSequence, asOther);

  TAiUsage = record
    InputTokens: Int64;
    OutputTokens: Int64;
    CacheReadTokens: Int64;
    CacheWriteTokens: Int64;
    Cost: Double;             // what the provider charged, in US dollars, when it says (0: it does not)
    WebSearches: Int64;       // the searches of the provider's web_search (WebSearchPrice each)
    { the work of another model - sub-agents on the agents' model (TAiBackend.NewAgentBackend) -, priced at its own
      prices where it was done (UsageOnSide): its tokens, which the fields above leave out, and their cost }
    SideTokens: Int64;
    SideCost: Double;
  end;

  { what a turn of the chat took, kept with its last answer for the line under it in the transcript }
  TAiTurnStats = record
    Seconds: Integer;         // 0: none kept
    InTokens: Int64;          // what its requests read that was not cached, its sub-agents' included
    CachedTokens: Int64;      // what they read from the prompt cache or wrote to it
    OutTokens: Int64;
    Cost: Double;             // US dollars, estimated; negative: unknown
  end;

  TAiBlock = class
  private
    FKind: TAiBlockKind;
    FText: string;
    FId: string;
    FName: string;
    FInput: TJson;
    FInputText: string;
    FIsError: Boolean;
    FNative: TJson;
    FNativeOwner: string;
    FSummary: string;
    FDiff: string;
    FIsContext: Boolean;
    procedure SetInput(Value: TJson);
    procedure SetNative(Value: TJson);
  public
    constructor Create(AKind: TAiBlockKind);
    destructor Destroy; override;
    function Clone: TAiBlock;
    property Kind: TAiBlockKind read FKind write FKind;
    { abText: the text; abReasoning: what is shown of it (may be empty); abToolResult: the
      result; abSummary: the summary (empty: none could be written, or its provider keeps it
      encrypted in Native); abOther: a description; abImage: the picture's bytes in Base64; abServerCall: what it
      looks for (a search's words, an address); abServerResult: its lines (the pages found) }
    property Text: string read FText write FText;
    { abToolCall / abToolResult, abServerCall / abServerResult: the call's id }
    property Id: string read FId write FId;
    { abToolCall, abServerCall: the tool's name; abImage: the picture's media type (image/png ...) }
    property Name: string read FName write FName;
    { abToolCall: the input object (owned); nil when the model's input was not valid JSON }
    property Input: TJson read FInput write SetInput;
    { abToolCall: the input as the model sent it }
    property InputText: string read FInputText write FInputText;
    { abToolResult, abServerCall / abServerResult: the tool failed or was not run }
    property IsError: Boolean read FIsError write FIsError;
    { the block in its provider's format (owned), echoed unchanged to that provider }
    property Native: TJson read FNative write SetNative;
    { the id of the backend whose format Native is }
    property NativeOwner: string read FNativeOwner write FNativeOwner;
    { abToolResult, abServerResult: the short line the transcript shows of it; abServerCall: the same when the call is
      its own result ('' when an abServerResult follows) }
    property Summary: string read FSummary write FSummary;
    { abToolResult of a change that was made: its lines as the transcript shows them (AiChats.ChangeDiffText; '' none).
      Kept with the chat, never sent to a model }
    property Diff: string read FDiff write FDiff;
    { abText of a user message: what the harness added (the IDE's state, a note), not what the
      user typed }
    property IsContext: Boolean read FIsContext write FIsContext;
  end;

  TAiMessage = class
  private
    FRole: TAiRole;
    FBlocks: TObjectList;
    function GetBlock(Index: Integer): TAiBlock;
  public
    StopReason: TAiStopReason;
    StopDetail: string;       // e.g. the category of a refusal
    Model: string;            // the model that wrote it
    Usage: TAiUsage;          // what it cost, a summarization of the context included
    { how full the context window is after this answer: the request's prompt and the answer, in
      tokens (0: unknown) }
    ContextTokens: Int64;
    { the turn it ended, when it was a turn's last answer (Turn.Seconds 0: none) }
    Turn: TAiTurnStats;
    { the message as a backend serialized it (Cache, the JSON text; CacheOwner, the backend's
      id): a message sent never changes, and adding a block clears it }
    Cache: string;
    CacheOwner: string;
    constructor Create(ARole: TAiRole);
    destructor Destroy; override;
    function Add(Block: TAiBlock): TAiBlock;
    function AddText(const Utf8: string): TAiBlock;
    function AddToolResult(const CallId, Utf8: string; IsError: Boolean): TAiBlock;
    { a picture: its media type and its bytes in Base64; Description the transcript's line of it }
    function AddImage(const Mime, Base64, Description: string): TAiBlock;
    { the blocks from Index on dropped }
    procedure DeleteFrom(Index: Integer);
    { the block Index dropped }
    procedure Delete(Index: Integer);
    function Count: Integer;
    { the text blocks joined }
    function Text: string;
    { its summary of the conversation before it: an abSummary block with text (nil: none) }
    function Summary: TAiBlock;
    function HasSummary: Boolean;
    property Role: TAiRole read FRole;
    property Blocks[Index: Integer]: TAiBlock read GetBlock; default;
  end;

  TAiConversation = class
  private
    FMessages: TObjectList;
    function GetMessage(Index: Integer): TAiMessage;
  public
    constructor Create;
    destructor Destroy; override;
    { appends Msg (owned from now on) }
    procedure Add(Msg: TAiMessage);
    procedure Clear;
    { the messages from Index on dropped: a new chat goes on from those before it (an edited message, a fork) }
    procedure Truncate(Index: Integer);
    function Count: Integer;
    function Last: TAiMessage;
    { the last message with a summary of the conversation before it (HasSummary); -1: none.
      A request leaves out what the summary stands for: a backend starts it with that message,
      in the form its API takes }
    function LastSummary: Integer;
    property Messages[Index: Integer]: TAiMessage read GetMessage; default;
  end;

  { values of the harness and its backends; strings are IDE strings }
  TAiSettings = class
  public
    function ReadString(const Name, Default: string): string; virtual; abstract;
    procedure WriteString(const Name, Value: string); virtual; abstract;
    function ReadInteger(const Name: string; Default: Integer): Integer;
    procedure WriteInteger(const Name: string; Value: Integer);
    function ReadBool(const Name: string; Default: Boolean): Boolean;
    procedure WriteBool(const Name: string; Value: Boolean);
    { kept encrypted for the Windows user (DPAPI) }
    function ReadSecret(const Name: string): string;
    procedure WriteSecret(const Name, Value: string);
  end;

  TAiMemorySettings = class(TAiSettings)
  private
    FValues: TStringList;
  public
    constructor Create;
    destructor Destroy; override;
    function ReadString(const Name, Default: string): string; override;
    procedure WriteString(const Name, Value: string); override;
  end;

  { values of their own over another settings object's, which gives the rest (it is not owned): what is written
    stays here }
  TAiOverlaySettings = class(TAiMemorySettings)
  private
    FBase: TAiSettings;
  public
    constructor Create(ABase: TAiSettings);
    function ReadString(const Name, Default: string): string; override;
  end;

  TAiTool = class;
  TAiToolList = class;

  { what a backend reports while a message streams in (called in the worker thread). A summary
    of the conversation is an abSummary block too: BlockStarted when the summarizing begins,
    BlockFinished with the block (its Text, the summary) when it ends }
  TAiBackendEvents = class
  public
    procedure BlockStarted(Index: Integer; Kind: TAiBlockKind; const Name: string); virtual;
    procedure Delta(Index: Integer; Kind: TAiBlockKind; const Utf8: string); virtual;
    procedure BlockFinished(Index: Integer; Block: TAiBlock); virtual;
    procedure Status(const Utf8: string); virtual;
  end;

  EAiBackendError = class(Exception);

  { what a provider knows of a model: its context window (the largest prompt in tokens; 0:
    unknown) and its prices in US dollars per million tokens (negative: unknown) }
  TAiModelInfo = record
    Window: Int64;
    InputPrice: Double;
    CachedPrice: Double;      // a cache read
    WritePrice: Double;       // a cache write
    OutputPrice: Double;
  end;

  TAiProvider = class;

  { A model backend: the code that speaks a provider's API. Its settings are its provider's,
    '<Id>.<Name>' (Provider.Id): Model, Effort, MaxTokens, Reasoning (what is shown of the
    model's reasoning), ApiKey (a secret) and BaseUrl; the settings dialog offers the choices
    the class and its provider list. }
  TAiBackend = class
  private
    FSettings: TAiSettings;
    FProvider: TAiProvider;
    FModelOverride: string;
  protected
    { the backend's value Name (stored as '<Id>.<Name>') }
    function Setting(const Name, Default: string): string;
    function SettingInt(const Name: string; Default: Integer): Integer;
    function Secret(const Name: string): string;
  public
    { a backend of the provider its class registered (TAiProvider.NewBackend: of another one) }
    constructor Create(ASettings: TAiSettings); virtual;
    { the built-in provider of the class: a short id - the prefix of its settings, the owner of
      its native blocks - and its name. The models are the provider catalog's (AiCatalog) }
    class function Id: string; virtual; abstract;
    class function DisplayName: string; virtual; abstract;
    { the provider comes after those a catalog defines (a server of the user's own) }
    class function ListedLast: Boolean; virtual;
    { the choices of the settings dialog and the defaults }
    class procedure ListEfforts(L: TStrings); virtual;
    class procedure ListReasoning(L: TStrings); virtual;
    class function DefaultEffort: string; virtual;
    class function DefaultReasoning: string; virtual;
    class function DefaultMaxTokens: Integer; virtual;
    class function DefaultBaseUrl: string; virtual;
    { context management (see the unit's head). The backend summarizes a long conversation
      (with some of its models at least): the settings dialog offers CompactAt, the prompt's
      size in tokens that sets a summary off - 0 never, else at least MinCompactAt }
    class function SupportsCompaction: Boolean; virtual;
    { a fill-in-the-middle request, a code model's completion (inline completion's): the text between Prefix and Suffix
      (UTF-8), at most Tokens, streamed as a message's text (Events: its deltas); Varied: an answer less like the
      likeliest one. FillsInMiddle: the class has such an endpoint - else FillInMiddle raises EAiBackendError }
    class function FillsInMiddle: Boolean; virtual;
    function FillInMiddle(const Prefix, Suffix: string; Tokens: Integer; Varied: Boolean;
      Events: TAiBackendEvents): TAiMessage; virtual;
    class function DefaultCompactAt: Integer; virtual;
    class function MinCompactAt: Integer; virtual;
    { the class's provider: the environment variable that holds the API key when the settings
      have none (a backend reads its Provider's) }
    class function KeyVariable: string; virtual;
    { the class's provider cannot send without a key (a local server needs none) }
    class function KeyRequired: Boolean; virtual;
    { the wire protocols the settings dialog offers for the class's provider (the setting
      Protocol); none: the backend speaks one, DefaultProtocol, which the dialog shows }
    class procedure ListProtocols(L: TStrings); virtual;
    class function DefaultProtocol: string; virtual;
    { the API key: the settings', else the environment variable's }
    function ApiKey: string;
    { why a request cannot be sent for want of a key - its provider needs one and there is none -,
      naming where it goes; '' when nothing is missing }
    function KeyProblem: string;
    { False with a reason when it cannot send (a missing key ...) }
    function Ready(out Problem: string): Boolean; virtual;
    { the model a request uses }
    function ModelName: string; virtual;
    { the model's context window in tokens, as far as the backend knows it (0: unknown). Cheap:
      no request - a backend learns it in Send }
    function ContextWindow: Int64; virtual;
    { the model of the settings can summarize the conversation (the base: SupportsCompaction) }
    function ModelCompacts: Boolean; virtual;
    { a new backend of the same provider and settings, for a conversation of its own (a sub-agent's; the caller owns it) }
    function NewOfKind: TAiBackend; virtual;
    { NewOfKind on the model the settings give sub-agents (the provider's AgentModelSetting), else on this one's }
    function NewAgentBackend: TAiBackend;
    { the model its requests use in place of the settings' ('' none: ModelName the settings') }
    property ModelOverride: string read FModelOverride write FModelOverride;
    { the prompt's size in tokens at which Send summarizes the conversation first: the setting
      CompactAt (at least MinCompactAt); 0 when never, or when the model cannot }
    function CompactAt: Integer; virtual;
    { sends the conversation and returns the next assistant message (the caller owns it).
      Runs in the worker thread. Raises EAiCancelled after Cancel, EAiBackendError otherwise. }
    function Send(Conversation: TAiConversation; const System: string; Tools: TAiToolList;
      Events: TAiBackendEvents): TAiMessage; virtual; abstract;
    { from any thread }
    procedure Cancel; virtual; abstract;
    procedure ResetCancel; virtual; abstract;
    { a cost estimate of Usage in US dollars: at the provider's prices of the model, else what
      the provider charged (Usage.Cost); negative when unknown }
    function EstimateCost(const Usage: TAiUsage): Double; virtual;
    property Settings: TAiSettings read FSettings;
    { the provider it serves: its id, name, address, key variable, protocol and models }
    property Provider: TAiProvider read FProvider;
  end;

  TAiBackendClass = class of TAiBackend;

  { A provider the harness offers: who it is - the id that prefixes its settings, its name, its
    server's address, the environment variable of its key, its wire protocol - and the models it
    lists with what is known of them. A registered backend class is a provider (Create: what the
    class says); a provider catalog gives the providers their models - and may rename them or
    move them elsewhere - and defines others by data alone, served by an existing class
    (CreateDefined). A provider in the list does not change
    any more: a new catalog makes new ones (ReloadAiProviders), and a backend keeps the one it was
    made for. }
  TAiProvider = class
  private
    FBackendClass: TAiBackendClass;
    FDefined: Boolean;
    FId: string;
    FDisplayName: string;
    FBaseUrl: string;
    FKeyVariable: string;
    FKeyRequired: Boolean;
    FProtocol: string;
    FDefaultModel: string;
    FModels: TStringList;
  public
    constructor Create(C: TAiBackendClass);
    constructor CreateDefined(C: TAiBackendClass; const AId, AName, ABaseUrl, AKeyVariable,
      AProtocol: string; AKeyRequired: Boolean);
    destructor Destroy; override;
    { the models, while the provider is made }
    procedure ClearModels;
    procedure AddModel(const Model: string; const Info: TAiModelInfo);
    { the models the settings offer }
    procedure ListModels(L: TStrings);
    { what is known of Model; False (Info unknown) when it is not listed }
    function FindModel(const Model: string; out Info: TAiModelInfo): Boolean;
    { the wire protocols the settings offer (the setting Protocol): the class's; none when the
      provider speaks one, DefaultProtocol - a defined one always }
    procedure ListProtocols(L: TStrings);
    { a backend of this provider (the caller owns it) }
    function NewBackend(Settings: TAiSettings): TAiBackend;
    { the model and the effort Settings give this provider ('<Id>.Model', '<Id>.Effort'), trimmed; the
      defaults when they give none (Settings nil too) }
    function ModelSetting(Settings: TAiSettings): string;
    function EffortSetting(Settings: TAiSettings): string;
    { the model of sub-agents ('<Id>.AgentModel', trimmed) and of the inline completion ('<Id>.CompletionModel');
      '' the chat's }
    function AgentModelSetting(Settings: TAiSettings): string;
    function CompletionModelSetting(Settings: TAiSettings): string;
    property BackendClass: TAiBackendClass read FBackendClass;
    { made from a catalog's data, not from its class }
    property Defined: Boolean read FDefined;
    property Id: string read FId;
    { what may be written is written only while the list is made (a catalog's entry) }
    property DisplayName: string read FDisplayName write FDisplayName;
    property DefaultBaseUrl: string read FBaseUrl write FBaseUrl;
    { the environment variable that holds the API key when the settings have none }
    property KeyVariable: string read FKeyVariable write FKeyVariable;
    { a request cannot be sent without a key (a local server needs none) }
    property KeyRequired: Boolean read FKeyRequired write FKeyRequired;
    property DefaultProtocol: string read FProtocol write FProtocol;
    property DefaultModel: string read FDefaultModel write FDefaultModel;
  end;

  { fills the providers being made - the registered classes' (TAiProvider objects) - from the
    provider catalogs: models, and the providers they define added }
  TAiProviderLoader = procedure(Providers: TList);

  { the kinds of calls the user may allow for the rest of a chat at once: edits of text, forms,
    options and saves; files and projects made, closed, removed, deleted, renamed; builds and
    runs; the debugger's steps and evaluations that run code; command lines (run_command); changes of the
    Git repository (staging, commits, branches, stashes); web pages read (fetch_url, when the settings ask first) }
  TAiApprovalKind = (akEdit, akFiles, akRun, akDebug, akCommand, akGit, akWeb, akIde);
  TAiApprovalKinds = set of TAiApprovalKind;

  { what a change will do, for the approval }
  TAiChangePreview = class
  public
    Title: string;       // one line: 'Edit Unit1.pas, lines 40-42'
    FileName: string;
    Before: string;      // the text that goes (may be empty)
    After: string;       // the text that comes (may be empty)
    Notes: string;
    IsAction: Boolean;   // an action (build, run, close ...): Before / After describe it, no lines are counted
    { the member of the call's input the user may change before allowing it ('': none), its
      value (UTF-8), and whether the user changed it (EditText then the new value) }
    EditName: string;
    EditText: string;
    Edited: Boolean;
    { the change's lines as the transcript shows them (AiChats.ChangeDiffText; '' for an action): the session makes
      them once after the preview }
    Diff: string;
    { a rule the user wrote allows the call: it runs without asking (Preview sets it) }
    Allowed: Boolean;
    { the caption of a choice that allows the call and remembers it, so that such calls run without asking from
      then on (TAiTool.Remember); '' none }
    RememberText: string;
    procedure Clear;
  end;

  { the text of a file as the IDE has it - its editor buffer, else the disk - for the checkpoints
    of a chat's changes }
  TAiTextAccess = class
  public
    { UTF-8; Exists False (and '') when there is no such file }
    function ReadText(const FileName: string; out Exists: Boolean): string; virtual; abstract;
  end;

  TAiToolResult = class
  public
    Text: string;        // what the model gets
    IsError: Boolean;
    Summary: string;     // a short line for the transcript
    Diff: string;        // the change made, as the transcript shows it (the session sets it; '' none)
    { a picture that goes to the model after the round's results (the designed form): its media type,
      its bytes in Base64 ('' none) and the transcript's line of it }
    ImageMime: string;
    ImageData: string;
    ImageText: string;
    { the call ran and found problems in the code (a compile with errors): it did not check it as good }
    Problems: Boolean;
    { the call checked another project than the active one: it says nothing of the active project's code }
    OtherProject: Boolean;
    procedure Ok(const AText, ASummary: string);
    procedure Fail(const AText: string);
  end;

  { runs a method in the IDE's main thread, from the worker thread }
  TAiToolContext = class
  public
    procedure RunInMainThread(Method: TThreadMethod); virtual; abstract;
    function Cancelled: Boolean; virtual; abstract;
    procedure Status(const Utf8: string); virtual; abstract;
    { the call that undoes the one that runs (main thread, from its Execute): the tool's name and its input
      (copied), for Changes to put the change back; the base keeps nothing }
    procedure AddUndo(const ToolName: string; Input: TJson); virtual;
    { the session the call runs in (AiAgent's TAiSession; nil: none - a call outside a session) }
    function Session: TObject; virtual;
    { the user asked Question (UTF-8) with Answers to choose from (UTF-8, the recommended first), from the worker thread:
      Answer the one chosen, or the user's own text (Own); False when nobody can answer here (a sub-agent, a call
      outside a chat) or the user stopped instead (Cancelled then) - the base asks nobody }
    function Ask(const Question: string; Answers: TStrings; out Answer: string; out Own: Boolean): Boolean; virtual;
  end;

  { a context that runs everything at once in the calling thread (the main thread): a call made outside
    a session - Changes putting a change back, the self-test }
  TAiDirectContext = class(TAiToolContext)
  public
    procedure RunInMainThread(Method: TThreadMethod); override;
    function Cancelled: Boolean; override;
    procedure Status(const Utf8: string); override;
  end;

  TAiTool = class
  public
    function Name: string; virtual; abstract;
    function Description: string; virtual; abstract;
    { fills the schema's "properties" and "required" (it is an object schema already) }
    procedure DefineInput(Schema: TJson); virtual; abstract;
    { True: changes code or files - the session asks for approval with Preview first }
    function IsChange: Boolean; virtual;
    { True: this call is approved first (Preview, then the user); the base: IsChange. A tool whose
      calls differ - one runs code, another only reads - answers by its input }
    function AsksFirst(Input: TJson): Boolean; virtual;
    { True: Execute is called in the main thread (the IDE's tools); False: in the worker thread }
    function RunsInMainThread: Boolean; virtual;
    { the kind of a call that asks first, for "allow all of this kind" (the base: akEdit) }
    function ApprovalKind(Input: TJson): TAiApprovalKind; virtual;
    { the files (IDE strings) whose text the call changes and that a chat's checkpoints can put
      back; the base: none. Called in the main thread before Execute }
    procedure ChangedFiles(Input: TJson; Files: TStrings); virtual;
    { the review of a chat's changes lists the call as a change that cannot be put back, when it
      has no ChangedFiles; the base: a change (IsChange) of the kinds akEdit and akFiles }
    function ListsChange(Input: TJson): Boolean; virtual;
    { the call changes what a compile reads - code, forms, options, files of a project - so that the session's
      check after a turn compiles the project; the base: ListsChange }
    function ChangesCode(Input: TJson): Boolean; virtual;
    { a call that succeeds without Problems has checked the code: it compiled it (the base: False) }
    function ChecksCode: Boolean; virtual;
    { the call only reads: it runs in Ask mode, where nothing may change; the base: no change, and not asked
      first }
    function ReadsOnly(Input: TJson): Boolean; virtual;
    { a short description of a call for the transcript ('Unit1.pas, lines 1-200') }
    function Summarize(Input: TJson): string; virtual;
    { describes the change for the approval; False with Res filled when the call cannot be done
      (then nobody is asked). Called in the main thread. }
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; virtual;
    { the user chose Change.RememberText: the call is remembered as allowed (main thread); the result is the
      transcript's note of it (UTF-8), or of why it could not be remembered. The base remembers nothing }
    function Remember(Change: TAiChangePreview): string; virtual;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); virtual; abstract;
    { the tool's definition: name, description, input_schema }
    function Schema: TJson;
  end;

  { a tool its provider runs on its side (web_search): a backend whose API has it declares it in that API's form
    (TAiRemoteBackend.ServerToolJson), the others leave it out; its calls and results come as abServerCall /
    abServerResult blocks, and the harness never runs it }
  TAiServerTool = class(TAiTool)
  private
    FSites: TStringList;
  public
    constructor Create;
    destructor Destroy; override;
    procedure DefineInput(Schema: TJson); override;
    function RunsInMainThread: Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
    { the sites, when it has some, as the array Member of Obj (a declaration's allowed_domains) }
    procedure PutSites(Obj: TJson; const Member: string);
    { the sites it may look at: host names (UTF-8); none: any }
    property Sites: TStringList read FSites;
  end;

  { a tool that works on the file of its input's "path": the transcript names it }
  TAiPathTool = class(TAiTool)
  public
    function Summarize(Input: TJson): string; override;
  end;

  { a tool that changes something: asked first }
  TAiChangeTool = class(TAiPathTool)
  public
    function IsChange: Boolean; override;
  end;

  { the tools of a session: those the model gets (Count, Tools, Find) and hidden ones only the harness
    calls (FindAny: the calls that put a change back) }
  TAiToolList = class
  private
    FTools: TObjectList;
    FHidden: TObjectList;
    FVersion: Integer;
    function GetTool(Index: Integer): TAiTool;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(Tool: TAiTool);
    procedure AddHidden(Tool: TAiTool);
    { Tool taken out of the list and freed (between turns: a project's tools that changed) }
    procedure Remove(Tool: TAiTool);
    { raised by each Add and Remove: a backend's tool list as sent is the list's of a version }
    property Version: Integer read FVersion;
    function Count: Integer;
    function Find(const Name: string): TAiTool;
    { a tool the model gets or a hidden one }
    function FindAny(const Name: string): TAiTool;
    { the tool Name (FindAny) run at once in the calling thread - the main thread - with the input InputJson, outside
      a session (Changes putting a change back, the self-test): True when it did what it was asked; Text its result
      or why it failed (an IDE string). Context nil: a TAiDirectContext }
    function RunDirect(const Name, InputJson: string; Context: TAiToolContext; out Text: string): Boolean;
    property Tools[Index: Integer]: TAiTool read GetTool; default;
  end;

{ an amount in US dollars as the harness writes it: two decimals after a point, whatever the locale's separator }
function DollarText(Value: Double): string;
{ Value with Decimals decimals after a point, whatever the locale's separator }
function PointNumber(Value: Double; Decimals: Integer): string;
{ an amount the user typed: a point or a comma, an optional leading $; False when it is not a number of 0 or more }
function ParseDollars(const S: string; out Value: Double): Boolean;

const
  { what a summary of the conversation keeps: the instructions of a request that summarizes it }
  SummaryInstructions =
    'Summarize the conversation so far, so that the work can go on from the summary alone. Do not call ' +
    'any tools. Keep: what the user asked for and decided; the project and the files involved, with their ' +
    'full paths; what was read, found and changed in them, with line numbers where they matter; the results ' +
    'of the last compiles that are still open; code that will be needed again; and the plan with its next ' +
    'steps. Write the summary inside <summary></summary> tags.';
  { what goes before a summary that a model gets as a message of its own }
  SummaryIntro = 'The conversation before this point, summarized:'#10#10;

{ the summary in a model's answer to SummaryInstructions: the text inside <summary></summary>,
  else the whole answer }
function SummaryOfAnswer(const Utf8: string): string;

procedure RegisterAiBackend(C: TAiBackendClass);
function AiBackendCount: Integer;
function AiBackendClass(Index: Integer): TAiBackendClass;
function FindAiBackend(const Id: string): TAiBackendClass;

{ the providers the harness offers, in their order: the registered classes' - those ListedLast
  at the end - with the providers the catalogs define before those; made at the first call, with
  the loader's catalogs }
function AiProviderCount: Integer;
function AiProvider(Index: Integer): TAiProvider;
function FindAiProvider(const Id: string): TAiProvider;
{ the provider of a backend class made by its constructor: its registered one (else one of its own) }
function ProviderOfClass(C: TAiBackendClass): TAiProvider;
{ the catalogs read again into new providers at the next call (those of before stay valid for the
  backends made for them) }
procedure ReloadAiProviders;
procedure SetAiProviderLoader(Loader: TAiProviderLoader);
{ a model record of a provider's table }
function ModelInfoOf(Window: Int64; InputPrice, CachedPrice, WritePrice, OutputPrice: Double): TAiModelInfo;
{ the settings of a small request of P's own beside the chat (inline completion's, a chat's title): Base's, with
  Model, at most MaxTokens in the answer, the effort 'low' where P's class offers it and no summaries (the caller
  owns them) }
function SmallRequestSettings(P: TAiProvider; Base: TAiSettings; const Model: string;
  MaxTokens: Integer): TAiSettings;

{ the input checked against the tool's schema: required members present, members of the
  declared types (string, integer, number, boolean, array, object) and enum values; '' when it
  is valid, else the problems }
function ValidateInput(Schema, Input: TJson): string;

{ schema helpers for DefineInput }
procedure SchemaProp(Schema: TJson; const Name, JsonType, Description: string; Required: Boolean);
procedure SchemaEnum(Schema: TJson; const Name, Values, Description: string; Required: Boolean);
procedure SchemaArray(Schema: TJson; const Name, ItemType, Description: string; Required: Boolean);

const
  { a search of the providers' web_search in US dollars: Claude's and OpenAI's 10 per 1,000 }
  WebSearchPrice = 0.01;

procedure AddUsage(var Total: TAiUsage; const U: TAiUsage);
{ the tokens of U's model: in, out, read from the cache and written to it }
function UsageTokens(const U: TAiUsage): Int64;
{ what Total holds beyond Before (an earlier state of it) }
function UsageSince(const Total, Before: TAiUsage): TAiUsage;
{ U of Backend's model as the side work of a chat on another model: its tokens in SideTokens, its cost at Backend's
  prices in SideCost; U itself when that cost is unknown (then priced at the chat's) }
function UsageOnSide(Backend: TAiBackend; const U: TAiUsage): TAiUsage;
{ what Usage costs in US dollars at prices per million tokens: input, cache reads, cache writes,
  output; and its web searches }
function UsageCost(const Usage: TAiUsage; InputPrice, CachedPrice, WritePrice, OutputPrice: Double): Double;
function StopReasonText(R: TAiStopReason): string;
{ what "allow all" of a kind allows, for its button: 'edits', 'file changes' ... }
function ApprovalKindText(K: TAiApprovalKind): string;
{ 'a|b|c' as lines }
procedure SplitBars(const S: string; L: TStrings);
{ Utf8 for a line of the transcript: at most MaxBytes, cut at a character with '...' when longer }
function ShortLine(const Utf8: string; MaxBytes: Integer): string;
{ the instruction file's text Text (Markdown, UTF-8) with Note as the last item of its section '## Notes', which is made
  at its end when it has none; in the text's line ends (CR LF for an empty text) }
function AddMemoryNote(const Text, Note: string): string;
{ the answer of a question nobody can answer (TAiToolContext.Ask, TAiApprover.Ask): none, False }
function AskNobody(out Answer: string; out Own: Boolean): Boolean;
{ the harness's folder of its files (the user's provider list, the chats): %LOCALAPPDATA%\D7AiHarness\, else
  under %TEMP% }
function HarnessDataFolder: string;
{ the bytes of the RCDATA resource Name the harness's module links (its provider catalog, its guide); '' none }
function LinkedResource(const Name: string): string;
{ the places of one of the harness's own files or folders, in the order where a later one takes the place of an
  earlier (IDE strings, added to L): the user's - HarnessDataFolder + UserName -, then the project's -
  .d7ai\ProjectName in the folder of ProjectFile and in every folder above it, the outermost first (none for '') -;
  whether they are there or not }
procedure HarnessPlaces(const ProjectFile, UserName, ProjectName: string; L: TStrings);

const
  { the folder of the harness's files in a project's folder and the folders above it }
  ProjectHarnessFolder = '.d7ai';

implementation

uses
  AiText;

var
  Backends: TList;
  Providers: TList;          // the providers offered (TAiProvider, owned); nil until made
  Retired: TList;            // providers of before and of unregistered classes: freed at the end
  ProviderLoader: TAiProviderLoader;

procedure RegisterAiBackend(C: TAiBackendClass);
begin
  if Backends = nil then Backends := TList.Create;
  if Backends.IndexOf(C) >= 0 then Exit;
  Backends.Add(C);
  ReloadAiProviders;
end;

procedure RetireProvider(P: TAiProvider);
begin
  if Retired = nil then Retired := TList.Create;
  Retired.Add(P);
end;

procedure ReloadAiProviders;
var
  I: Integer;
begin
  if Providers = nil then Exit;
  for I := 0 to Providers.Count - 1 do RetireProvider(TAiProvider(Providers[I]));
  FreeAndNil(Providers);
end;

procedure SetAiProviderLoader(Loader: TAiProviderLoader);
begin
  ProviderLoader := Loader;
  ReloadAiProviders;
end;

{ the list made whole before it is offered: a loader that fails leaves none, to be made again }
procedure MakeProviders;
var
  I: Integer;
  List, Last: TList;
begin
  List := TList.Create;
  Last := TList.Create;
  try
    try
      for I := 0 to AiBackendCount - 1 do List.Add(TAiProvider.Create(AiBackendClass(I)));
      if Assigned(ProviderLoader) then ProviderLoader(List);
    except
      for I := 0 to List.Count - 1 do TObject(List[I]).Free;
      List.Free;
      raise;
    end;
    { the classes listed last after everything else, in their order }
    for I := List.Count - 1 downto 0 do
      with TAiProvider(List[I]) do
        if not Defined and BackendClass.ListedLast then
        begin
          Last.Insert(0, List[I]);
          List.Delete(I);
        end;
    for I := 0 to Last.Count - 1 do List.Add(Last[I]);
  finally
    Last.Free;
  end;
  Providers := List;
end;

function AiProviderCount: Integer;
begin
  if Providers = nil then MakeProviders;
  Result := Providers.Count;
end;

function AiProvider(Index: Integer): TAiProvider;
begin
  if Providers = nil then MakeProviders;
  Result := TAiProvider(Providers[Index]);
end;

function FindAiProvider(const Id: string): TAiProvider;
var
  I: Integer;
begin
  for I := 0 to AiProviderCount - 1 do
  begin
    Result := AiProvider(I);
    if SameText(Result.Id, Id) then Exit;
  end;
  Result := nil;
end;

function ProviderOfClass(C: TAiBackendClass): TAiProvider;
var
  I: Integer;
begin
  for I := 0 to AiProviderCount - 1 do
  begin
    Result := AiProvider(I);
    if not Result.Defined and (Result.BackendClass = C) then Exit;
  end;
  if Retired <> nil then
    for I := 0 to Retired.Count - 1 do
    begin
      Result := TAiProvider(Retired[I]);
      if not Result.Defined and (Result.BackendClass = C) and ((Backends = nil) or (Backends.IndexOf(C) < 0)) then Exit;
    end;
  Result := TAiProvider.Create(C);
  RetireProvider(Result);
end;

function ModelInfoOf(Window: Int64; InputPrice, CachedPrice, WritePrice, OutputPrice: Double): TAiModelInfo;
begin
  Result.Window := Window;
  Result.InputPrice := InputPrice;
  Result.CachedPrice := CachedPrice;
  Result.WritePrice := WritePrice;
  Result.OutputPrice := OutputPrice;
end;

procedure FreeProviders;
var
  I: Integer;
begin
  ReloadAiProviders;
  if Retired <> nil then
    for I := 0 to Retired.Count - 1 do TObject(Retired[I]).Free;
  FreeAndNil(Retired);
end;

function AiBackendCount: Integer;
begin
  if Backends = nil then Result := 0 else Result := Backends.Count;
end;

function AiBackendClass(Index: Integer): TAiBackendClass;
begin
  Result := TAiBackendClass(Backends[Index]);
end;

function FindAiBackend(const Id: string): TAiBackendClass;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to AiBackendCount - 1 do
    if SameText(AiBackendClass(I).Id, Id) then
    begin
      Result := AiBackendClass(I);
      Exit;
    end;
end;

procedure AddUsage(var Total: TAiUsage; const U: TAiUsage);
begin
  Inc(Total.InputTokens, U.InputTokens);
  Inc(Total.OutputTokens, U.OutputTokens);
  Inc(Total.CacheReadTokens, U.CacheReadTokens);
  Inc(Total.CacheWriteTokens, U.CacheWriteTokens);
  Total.Cost := Total.Cost + U.Cost;
  Inc(Total.WebSearches, U.WebSearches);
  Inc(Total.SideTokens, U.SideTokens);
  Total.SideCost := Total.SideCost + U.SideCost;
end;

function UsageTokens(const U: TAiUsage): Int64;
begin
  Result := U.InputTokens + U.OutputTokens + U.CacheReadTokens + U.CacheWriteTokens;
end;

function UsageSince(const Total, Before: TAiUsage): TAiUsage;
begin
  Result.InputTokens := Total.InputTokens - Before.InputTokens;
  Result.OutputTokens := Total.OutputTokens - Before.OutputTokens;
  Result.CacheReadTokens := Total.CacheReadTokens - Before.CacheReadTokens;
  Result.CacheWriteTokens := Total.CacheWriteTokens - Before.CacheWriteTokens;
  Result.Cost := Total.Cost - Before.Cost;
  Result.WebSearches := Total.WebSearches - Before.WebSearches;
  Result.SideTokens := Total.SideTokens - Before.SideTokens;
  Result.SideCost := Total.SideCost - Before.SideCost;
end;

function UsageOnSide(Backend: TAiBackend; const U: TAiUsage): TAiUsage;
var
  Cost: Double;
begin
  Cost := Backend.EstimateCost(U);
  if Cost < 0 then
  begin
    Result := U;
    Exit;
  end;
  FillChar(Result, SizeOf(Result), 0);
  Result.SideTokens := UsageTokens(U) + U.SideTokens;
  Result.SideCost := Cost;
end;

function UsageCost(const Usage: TAiUsage; InputPrice, CachedPrice, WritePrice, OutputPrice: Double): Double;
begin
  Result := (Usage.InputTokens * InputPrice + Usage.CacheReadTokens * CachedPrice +
    Usage.CacheWriteTokens * WritePrice + Usage.OutputTokens * OutputPrice) / 1000000 +
    Usage.WebSearches * WebSearchPrice + Usage.SideCost;
end;

function SummaryOfAnswer(const Utf8: string): string;
var
  P, Q: Integer;
begin
  Result := Utf8;
  P := Pos('<summary>', Result);
  if P = 0 then Exit;
  Delete(Result, 1, P + Length('<summary>') - 1);
  Q := Pos('</summary>', Result);
  if Q > 0 then SetLength(Result, Q - 1);
end;

function StopReasonText(R: TAiStopReason): string;
const
  Names: array[TAiStopReason] of string = ('none', 'end_turn', 'tool_use', 'max_tokens',
    'refusal', 'pause_turn', 'stop_sequence', 'other');
begin
  Result := Names[R];
end;

function ApprovalKindText(K: TAiApprovalKind): string;
const
  Names: array[TAiApprovalKind] of string = ('edits', 'file changes', 'builds and runs', 'debugger steps',
    'commands', 'Git changes', 'web pages', 'IDE commands');
begin
  Result := Names[K];
end;

{ ---------------------------------------------------------------- TAiBlock }

constructor TAiBlock.Create(AKind: TAiBlockKind);
begin
  inherited Create;
  FKind := AKind;
end;

destructor TAiBlock.Destroy;
begin
  FInput.Free;
  FNative.Free;
  inherited;
end;

procedure TAiBlock.SetInput(Value: TJson);
begin
  if Value = FInput then Exit;
  FInput.Free;
  FInput := Value;
end;

procedure TAiBlock.SetNative(Value: TJson);
begin
  if Value = FNative then Exit;
  FNative.Free;
  FNative := Value;
end;

function TAiBlock.Clone: TAiBlock;
begin
  Result := TAiBlock.Create(FKind);
  Result.FText := FText;
  Result.FId := FId;
  Result.FName := FName;
  if FInput <> nil then Result.FInput := FInput.Clone;
  Result.FInputText := FInputText;
  Result.FIsError := FIsError;
  if FNative <> nil then Result.FNative := FNative.Clone;
  Result.FNativeOwner := FNativeOwner;
  Result.FSummary := FSummary;
  Result.FDiff := FDiff;
  Result.FIsContext := FIsContext;
end;

{ ---------------------------------------------------------------- TAiMessage }

constructor TAiMessage.Create(ARole: TAiRole);
begin
  inherited Create;
  FRole := ARole;
  FBlocks := TObjectList.Create(True);
end;

destructor TAiMessage.Destroy;
begin
  FBlocks.Free;
  inherited;
end;

function TAiMessage.Add(Block: TAiBlock): TAiBlock;
begin
  FBlocks.Add(Block);
  Cache := '';
  CacheOwner := '';
  Result := Block;
end;

{ the text of the user and of the tools is made valid UTF-8 as it enters the conversation: a
  request with one invalid byte is refused, and the conversation is sent again every turn }
function TAiMessage.AddText(const Utf8: string): TAiBlock;
begin
  Result := Add(TAiBlock.Create(abText));
  Result.Text := SanitizeUtf8(Utf8);
end;

function TAiMessage.AddToolResult(const CallId, Utf8: string; IsError: Boolean): TAiBlock;
begin
  Result := Add(TAiBlock.Create(abToolResult));
  Result.Id := CallId;
  Result.Text := SanitizeUtf8(Utf8);
  Result.IsError := IsError;
end;

function TAiMessage.AddImage(const Mime, Base64, Description: string): TAiBlock;
begin
  Result := Add(TAiBlock.Create(abImage));
  Result.Name := Mime;
  Result.Text := Base64;
  Result.Summary := Description;
end;

procedure TAiMessage.DeleteFrom(Index: Integer);
begin
  if Index < 0 then Index := 0;
  while FBlocks.Count > Index do FBlocks.Delete(FBlocks.Count - 1);
  Cache := '';
  CacheOwner := '';
end;

procedure TAiMessage.Delete(Index: Integer);
begin
  FBlocks.Delete(Index);
  Cache := '';
  CacheOwner := '';
end;

function TAiMessage.Count: Integer;
begin
  Result := FBlocks.Count;
end;

function TAiMessage.GetBlock(Index: Integer): TAiBlock;
begin
  Result := TAiBlock(FBlocks[Index]);
end;

function TAiMessage.Text: string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Count - 1 do
    if Blocks[I].Kind = abText then Result := Result + Blocks[I].Text;
end;

function TAiMessage.Summary: TAiBlock;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
  begin
    Result := Blocks[I];
    if (Result.Kind = abSummary) and (Trim(Result.Text) <> '') then Exit;
  end;
  Result := nil;
end;

function TAiMessage.HasSummary: Boolean;
begin
  Result := Summary <> nil;
end;

{ ---------------------------------------------------------------- TAiConversation }

constructor TAiConversation.Create;
begin
  inherited Create;
  FMessages := TObjectList.Create(True);
end;

destructor TAiConversation.Destroy;
begin
  FMessages.Free;
  inherited;
end;

procedure TAiConversation.Add(Msg: TAiMessage);
begin
  FMessages.Add(Msg);
end;

procedure TAiConversation.Clear;
begin
  FMessages.Clear;
end;

procedure TAiConversation.Truncate(Index: Integer);
begin
  if Index < 0 then Index := 0;
  while FMessages.Count > Index do FMessages.Delete(FMessages.Count - 1);
end;

function TAiConversation.Count: Integer;
begin
  Result := FMessages.Count;
end;

function TAiConversation.Last: TAiMessage;
begin
  if Count = 0 then Result := nil else Result := Messages[Count - 1];
end;

function TAiConversation.LastSummary: Integer;
begin
  Result := Count - 1;
  while (Result >= 0) and not Messages[Result].HasSummary do Dec(Result);
end;

function TAiConversation.GetMessage(Index: Integer): TAiMessage;
begin
  Result := TAiMessage(FMessages[Index]);
end;

{ ---------------------------------------------------------------- TAiSettings }

function TAiSettings.ReadInteger(const Name: string; Default: Integer): Integer;
begin
  Result := StrToIntDef(ReadString(Name, IntToStr(Default)), Default);
end;

procedure TAiSettings.WriteInteger(const Name: string; Value: Integer);
begin
  WriteString(Name, IntToStr(Value));
end;

function TAiSettings.ReadBool(const Name: string; Default: Boolean): Boolean;
begin
  Result := ReadInteger(Name, Ord(Default)) <> 0;
end;

procedure TAiSettings.WriteBool(const Name: string; Value: Boolean);
begin
  WriteInteger(Name, Ord(Value));
end;

function TAiSettings.ReadSecret(const Name: string): string;
var
  S: string;
begin
  S := ReadString(Name, '');
  if S = '' then Result := '' else Result := UnprotectSecret(S);
end;

procedure TAiSettings.WriteSecret(const Name, Value: string);
begin
  if Value = '' then WriteString(Name, '') else WriteString(Name, ProtectSecret(Value));
end;

constructor TAiMemorySettings.Create;
begin
  inherited Create;
  FValues := TStringList.Create;
end;

destructor TAiMemorySettings.Destroy;
begin
  FValues.Free;
  inherited;
end;

function TAiMemorySettings.ReadString(const Name, Default: string): string;
var
  I: Integer;
begin
  I := FValues.IndexOfName(Name);
  if I < 0 then Result := Default else Result := Copy(FValues[I], Length(Name) + 2, MaxInt);
end;

procedure TAiMemorySettings.WriteString(const Name, Value: string);
var
  I: Integer;
begin
  I := FValues.IndexOfName(Name);
  if I >= 0 then FValues[I] := Name + '=' + Value else FValues.Add(Name + '=' + Value);
end;

{ ---------------------------------------------------------------- TAiOverlaySettings }

constructor TAiOverlaySettings.Create(ABase: TAiSettings);
begin
  inherited Create;
  FBase := ABase;
end;

function TAiOverlaySettings.ReadString(const Name, Default: string): string;
begin
  if FValues.IndexOfName(Name) >= 0 then Result := inherited ReadString(Name, Default)
  else if FBase <> nil then Result := FBase.ReadString(Name, Default)
  else Result := Default;
end;

{ ---------------------------------------------------------------- TAiBackendEvents }

procedure TAiBackendEvents.BlockStarted(Index: Integer; Kind: TAiBlockKind; const Name: string);
begin
end;

procedure TAiBackendEvents.Delta(Index: Integer; Kind: TAiBlockKind; const Utf8: string);
begin
end;

procedure TAiBackendEvents.BlockFinished(Index: Integer; Block: TAiBlock);
begin
end;

procedure TAiBackendEvents.Status(const Utf8: string);
begin
end;

{ ---------------------------------------------------------------- TAiBackend }

constructor TAiBackend.Create(ASettings: TAiSettings);
begin
  inherited Create;
  FSettings := ASettings;
  FProvider := ProviderOfClass(TAiBackendClass(ClassType));
end;

class function TAiBackend.ListedLast: Boolean;
begin
  Result := False;
end;

class procedure TAiBackend.ListEfforts(L: TStrings);
begin
end;

class procedure TAiBackend.ListReasoning(L: TStrings);
begin
end;

class function TAiBackend.DefaultEffort: string;
begin
  Result := '';
end;

class function TAiBackend.DefaultReasoning: string;
begin
  Result := '';
end;

class function TAiBackend.DefaultMaxTokens: Integer;
begin
  Result := 16000;
end;

class function TAiBackend.DefaultBaseUrl: string;
begin
  Result := '';
end;

class function TAiBackend.SupportsCompaction: Boolean;
begin
  Result := False;
end;

class function TAiBackend.FillsInMiddle: Boolean;
begin
  Result := False;
end;

function TAiBackend.FillInMiddle(const Prefix, Suffix: string; Tokens: Integer; Varied: Boolean;
  Events: TAiBackendEvents): TAiMessage;
begin
  raise EAiBackendError.Create(Provider.DisplayName + ' has no fill-in-the-middle endpoint.');
end;

class function TAiBackend.DefaultCompactAt: Integer;
begin
  Result := 0;
end;

class function TAiBackend.MinCompactAt: Integer;
begin
  Result := 0;
end;

function TAiBackend.NewOfKind: TAiBackend;
begin
  if FProvider <> nil then Result := FProvider.NewBackend(FSettings)
  else Result := TAiBackendClass(ClassType).Create(FSettings);
  Result.ModelOverride := FModelOverride;
end;

function TAiBackend.NewAgentBackend: TAiBackend;
begin
  Result := NewOfKind;
  if (FProvider <> nil) and (FProvider.AgentModelSetting(FSettings) <> '') then
    Result.ModelOverride := FProvider.AgentModelSetting(FSettings);
end;

function TAiBackend.ModelCompacts: Boolean;
begin
  Result := SupportsCompaction;
end;

function TAiBackend.CompactAt: Integer;
begin
  Result := 0;
  if not SupportsCompaction then Exit;
  Result := SettingInt('CompactAt', DefaultCompactAt);
  if Result <= 0 then Result := 0
  else if not ModelCompacts then Result := 0
  else if Result < MinCompactAt then Result := MinCompactAt;
end;

class function TAiBackend.KeyVariable: string;
begin
  Result := '';
end;

class function TAiBackend.KeyRequired: Boolean;
begin
  Result := True;
end;

class procedure TAiBackend.ListProtocols(L: TStrings);
begin
end;

class function TAiBackend.DefaultProtocol: string;
begin
  Result := '';
end;

function TAiBackend.ContextWindow: Int64;
begin
  Result := 0;
end;

function TAiBackend.ApiKey: string;
begin
  Result := Trim(Secret('ApiKey'));
  if (Result = '') and (FProvider.KeyVariable <> '') then Result := Trim(GetEnvironmentVariable(FProvider.KeyVariable));
end;

function TAiBackend.KeyProblem: string;
begin
  Result := '';
  if not FProvider.KeyRequired or (ApiKey <> '') then Exit;
  Result := Format('There is no API key for %s: enter one in the AI Assistant''s settings', [FProvider.DisplayName]);
  if FProvider.KeyVariable <> '' then Result := Result + ', or set the environment variable ' + FProvider.KeyVariable;
  Result := Result + '.';
end;

function TAiBackend.Setting(const Name, Default: string): string;
begin
  if FSettings = nil then Result := Default
  else Result := FSettings.ReadString(FProvider.Id + '.' + Name, Default);
end;

function TAiBackend.SettingInt(const Name: string; Default: Integer): Integer;
begin
  Result := StrToIntDef(Setting(Name, IntToStr(Default)), Default);
end;

function TAiBackend.Secret(const Name: string): string;
begin
  if FSettings = nil then Result := '' else Result := FSettings.ReadSecret(FProvider.Id + '.' + Name);
end;

function TAiBackend.Ready(out Problem: string): Boolean;
begin
  Problem := '';
  Result := True;
end;

function TAiBackend.ModelName: string;
begin
  Result := FModelOverride;
end;

function TAiBackend.EstimateCost(const Usage: TAiUsage): Double;
var
  Info: TAiModelInfo;
begin
  if FProvider.FindModel(ModelName, Info) and (Info.InputPrice >= 0) and (Info.OutputPrice >= 0) and
    (Info.CachedPrice >= 0) and (Info.WritePrice >= 0) then
    Result := UsageCost(Usage, Info.InputPrice, Info.CachedPrice, Info.WritePrice, Info.OutputPrice)
  else if Usage.Cost > 0 then
    Result := Usage.Cost + Usage.SideCost
  else
    Result := -1;
end;

{ ---------------------------------------------------------------- TAiProvider }

type
  { a model of a provider's list }
  TAiModelEntry = class
  public
    Info: TAiModelInfo;
  end;

constructor TAiProvider.Create(C: TAiBackendClass);
begin
  CreateDefined(C, C.Id, C.DisplayName, C.DefaultBaseUrl, C.KeyVariable, C.DefaultProtocol, C.KeyRequired);
  FDefined := False;
end;

constructor TAiProvider.CreateDefined(C: TAiBackendClass; const AId, AName, ABaseUrl, AKeyVariable,
  AProtocol: string; AKeyRequired: Boolean);
begin
  inherited Create;
  FBackendClass := C;
  FDefined := True;
  FId := AId;
  FDisplayName := AName;
  FBaseUrl := ABaseUrl;
  FKeyVariable := AKeyVariable;
  FProtocol := AProtocol;
  FKeyRequired := AKeyRequired;
  FModels := TStringList.Create;
end;

destructor TAiProvider.Destroy;
begin
  if FModels <> nil then ClearModels;
  FModels.Free;
  inherited;
end;

procedure TAiProvider.ClearModels;
var
  I: Integer;
begin
  for I := 0 to FModels.Count - 1 do FModels.Objects[I].Free;
  FModels.Clear;
end;

procedure TAiProvider.AddModel(const Model: string; const Info: TAiModelInfo);
var
  E: TAiModelEntry;
  I: Integer;
begin
  I := FModels.IndexOf(Model);
  if I < 0 then
  begin
    E := TAiModelEntry.Create;
    FModels.AddObject(Model, E);
  end
  else E := TAiModelEntry(FModels.Objects[I]);
  E.Info := Info;
end;

procedure TAiProvider.ListModels(L: TStrings);
begin
  L.AddStrings(FModels);
end;

function TAiProvider.FindModel(const Model: string; out Info: TAiModelInfo): Boolean;
var
  I: Integer;
begin
  I := FModels.IndexOf(Model);
  Result := I >= 0;
  if Result then Info := TAiModelEntry(FModels.Objects[I]).Info
  else Info := ModelInfoOf(0, -1, -1, -1, -1);
end;

procedure TAiProvider.ListProtocols(L: TStrings);
begin
  if not FDefined then FBackendClass.ListProtocols(L);
end;

function TAiProvider.ModelSetting(Settings: TAiSettings): string;
begin
  Result := '';
  if Settings <> nil then Result := Trim(Settings.ReadString(FId + '.Model', FDefaultModel));
  if Result = '' then Result := FDefaultModel;
end;

{ a model of the settings for a side use of this provider (Key: '<Id>.' + Key, trimmed); '' the chat's }
function ModelOfUse(Settings: TAiSettings; const Id, Key: string): string;
begin
  Result := '';
  if Settings <> nil then Result := Trim(Settings.ReadString(Id + '.' + Key, ''));
end;

function TAiProvider.AgentModelSetting(Settings: TAiSettings): string;
begin
  Result := ModelOfUse(Settings, FId, 'AgentModel');
end;

function TAiProvider.CompletionModelSetting(Settings: TAiSettings): string;
begin
  Result := ModelOfUse(Settings, FId, 'CompletionModel');
end;

function TAiProvider.EffortSetting(Settings: TAiSettings): string;
begin
  Result := FBackendClass.DefaultEffort;
  if Settings <> nil then Result := Trim(Settings.ReadString(FId + '.Effort', Result));
end;

function TAiProvider.NewBackend(Settings: TAiSettings): TAiBackend;
begin
  Result := FBackendClass.Create(Settings);
  Result.FProvider := Self;
end;

function SmallRequestSettings(P: TAiProvider; Base: TAiSettings; const Model: string;
  MaxTokens: Integer): TAiSettings;
var
  S: TAiOverlaySettings;
  L: TStringList;
begin
  S := TAiOverlaySettings.Create(Base);
  S.WriteString(P.Id + '.Model', Model);
  S.WriteString(P.Id + '.MaxTokens', IntToStr(MaxTokens));
  S.WriteString(P.Id + '.CompactAt', '0');
  L := TStringList.Create;
  try
    P.BackendClass.ListEfforts(L);
    if L.IndexOf('low') >= 0 then S.WriteString(P.Id + '.Effort', 'low');
  finally
    L.Free;
  end;
  Result := S;
end;

{ ---------------------------------------------------------------- previews, results }

procedure TAiChangePreview.Clear;
begin
  Title := '';
  FileName := '';
  Before := '';
  After := '';
  Notes := '';
  IsAction := False;
  EditName := '';
  EditText := '';
  Edited := False;
  Diff := '';
  Allowed := False;
  RememberText := '';
end;

procedure TAiToolResult.Ok(const AText, ASummary: string);
begin
  Text := AText;
  Summary := ASummary;
  IsError := False;
  Problems := False;
  ImageData := '';
end;

procedure TAiToolResult.Fail(const AText: string);
begin
  Text := AText;
  Summary := AText;
  IsError := True;
  Problems := False;
  ImageData := '';
end;

{ ---------------------------------------------------------------- TAiTool }

function TAiTool.IsChange: Boolean;
begin
  Result := False;
end;

function TAiTool.AsksFirst(Input: TJson): Boolean;
begin
  Result := IsChange;
end;

function TAiPathTool.Summarize(Input: TJson): string;
begin
  Result := FileNamePart(Input.Str('path'));
end;

function TAiChangeTool.IsChange: Boolean;
begin
  Result := True;
end;

function TAiTool.RunsInMainThread: Boolean;
begin
  Result := True;
end;

function TAiTool.ApprovalKind(Input: TJson): TAiApprovalKind;
begin
  Result := akEdit;
end;

procedure TAiTool.ChangedFiles(Input: TJson; Files: TStrings);
begin
end;

function TAiTool.ListsChange(Input: TJson): Boolean;
begin
  Result := IsChange and (ApprovalKind(Input) in [akEdit, akFiles]);
end;

function TAiTool.ChangesCode(Input: TJson): Boolean;
begin
  Result := ListsChange(Input);
end;

function TAiTool.ChecksCode: Boolean;
begin
  Result := False;
end;

function TAiTool.ReadsOnly(Input: TJson): Boolean;
begin
  Result := not IsChange and not AsksFirst(Input);
end;

function TAiTool.Summarize(Input: TJson): string;
begin
  Result := '';
end;

function TAiTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
begin
  Change.Title := Name;
  Result := True;
end;

function TAiTool.Remember(Change: TAiChangePreview): string;
begin
  Result := '';
end;

{ ---------------------------------------------------------------- TAiServerTool }

constructor TAiServerTool.Create;
begin
  inherited Create;
  FSites := TStringList.Create;
end;

destructor TAiServerTool.Destroy;
begin
  FSites.Free;
  inherited;
end;

procedure TAiServerTool.DefineInput(Schema: TJson);
begin
end;

function TAiServerTool.RunsInMainThread: Boolean;
begin
  Result := False;
end;

procedure TAiServerTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
begin
  Res.Fail(Name + ' runs on the provider''s side, and this provider has none.');
end;

procedure TAiServerTool.PutSites(Obj: TJson; const Member: string);
var
  A: TJson;
  I: Integer;
begin
  if FSites.Count = 0 then Exit;
  A := Obj.PutArray(Member);
  for I := 0 to FSites.Count - 1 do A.AddString(FSites[I]);
end;

function TAiTool.Schema: TJson;
var
  S: TJson;
begin
  Result := TJson.NewObject;
  Result.PutStr('name', Name);
  Result.PutStr('description', Description);
  S := Result.PutObject('input_schema');
  S.PutStr('type', 'object');
  S.PutObject('properties');
  DefineInput(S);
end;

{ ---------------------------------------------------------------- schema helpers }

function ShortLine(const Utf8: string; MaxBytes: Integer): string;
begin
  if Length(Utf8) <= MaxBytes then Result := Utf8
  else Result := TruncateUtf8(Utf8, MaxBytes - 3) + '...';
end;

function AddMemoryNote(const Text, Note: string): string;
const
  Heading = '## Notes';
var
  L: TStringList;
  NL, Item: string;
  I, At: Integer;
begin
  if HasCrLf(Text) or (Pos(#10, Text) = 0) then NL := #13#10 else NL := #10;
  Item := '- ' + Trim(StringReplace(StringReplace(Note, #13, ' ', [rfReplaceAll]), #10, ' ', [rfReplaceAll]));
  L := TStringList.Create;
  try
    L.Text := NormalizeNewLines(Text, #10);
    while (L.Count > 0) and (Trim(L[L.Count - 1]) = '') do L.Delete(L.Count - 1);
    At := -1;
    for I := 0 to L.Count - 1 do
      if SameText(TrimRight(L[I]), Heading) then At := I;
    if At < 0 then
    begin
      if L.Count > 0 then L.Add('');
      L.Add(Heading);
      L.Add('');
      L.Add(Item);
    end
    else
    begin
      { after the section's last line that is not empty, before the next heading }
      I := At + 1;
      while (I < L.Count) and not KitStartsWith(L[I], '#') do Inc(I);
      while (I > At + 1) and (Trim(L[I - 1]) = '') do Dec(I);
      if I = At + 1 then
      begin
        L.Insert(I, '');
        Inc(I);
      end;
      L.Insert(I, Item);
    end;
    Result := '';
    for I := 0 to L.Count - 1 do Result := Result + L[I] + NL;
  finally
    L.Free;
  end;
end;

procedure SplitBars(const S: string; L: TStrings);
var
  P: Integer;
  Rest: string;
begin
  L.Clear;
  Rest := S;
  while Rest <> '' do
  begin
    P := Pos('|', Rest);
    if P = 0 then P := Length(Rest) + 1;
    L.Add(Copy(Rest, 1, P - 1));
    Delete(Rest, 1, P);
  end;
end;

{ the schema's property Name of JsonType (with its description; listed as required when it is) }
function NewProperty(Schema: TJson; const Name, JsonType, Description: string; Required: Boolean): TJson;
var
  Props, R: TJson;
begin
  Props := Schema.Obj('properties');
  if Props = nil then Props := Schema.PutObject('properties');
  Result := Props.PutObject(Name);
  Result.PutStr('type', JsonType);
  if Description <> '' then Result.PutStr('description', Description);
  if Required then
  begin
    R := Schema.Arr('required');
    if R = nil then R := Schema.PutArray('required');
    R.AddString(Name);
  end;
end;

procedure SchemaProp(Schema: TJson; const Name, JsonType, Description: string; Required: Boolean);
begin
  NewProperty(Schema, Name, JsonType, Description, Required);
end;

procedure SchemaEnum(Schema: TJson; const Name, Values, Description: string; Required: Boolean);
var
  E: TJson;
  L: TStringList;
  I: Integer;
begin
  E := NewProperty(Schema, Name, 'string', Description, Required).PutArray('enum');
  L := TStringList.Create;
  try
    SplitBars(Values, L);
    for I := 0 to L.Count - 1 do E.AddString(L[I]);
  finally
    L.Free;
  end;
end;

procedure SchemaArray(Schema: TJson; const Name, ItemType, Description: string; Required: Boolean);
begin
  NewProperty(Schema, Name, 'array', Description, Required).PutObject('items').PutStr('type', ItemType);
end;

function KindMatches(V: TJson; const JsonType: string): Boolean;
var
  S: string;
begin
  if JsonType = 'string' then Result := V.Kind = jkString
  else if JsonType = 'integer' then
  begin
    S := V.AsString;
    Result := ((V.Kind = jkNumber) and (Pos('.', S) = 0) and (Pos('e', LowerCase(S)) = 0)) or
      ((V.Kind = jkString) and (StrToIntDef(Trim(S), MaxInt) <> MaxInt));
  end
  else if JsonType = 'number' then Result := V.Kind = jkNumber
  else if JsonType = 'boolean' then
    Result := (V.Kind in [jkTrue, jkFalse]) or
      ((V.Kind = jkString) and (SameText(V.AsString, 'true') or SameText(V.AsString, 'false')))
  else if JsonType = 'array' then Result := V.Kind = jkArray
  else if JsonType = 'object' then Result := V.Kind = jkObject
  else Result := True;
end;

function ValidateInput(Schema, Input: TJson): string;
var
  Props, Req, P, V, E: TJson;
  I, J: Integer;
  Name, T: string;
  Found: Boolean;
begin
  Result := '';
  if (Input = nil) or not Input.IsObject then
  begin
    Result := 'The input must be a JSON object.';
    Exit;
  end;
  Req := Schema.Arr('required');
  if Req <> nil then
    for I := 0 to Req.Count - 1 do
    begin
      Name := Req.Item(I).AsString;
      V := Input.Get(Name);
      if (V = nil) or V.IsNull then Result := Result + Format('"%s" is required. ', [Name]);
    end;
  Props := Schema.Obj('properties');
  if Props <> nil then
    for I := 0 to Input.Count - 1 do
    begin
      Name := Input.Name(I);
      V := Input.Item(I);
      P := Props.Obj(Name);
      if P = nil then
      begin
        Result := Result + Format('"%s" is not a parameter of this tool. ', [Name]);
        Continue;
      end;
      if V.IsNull then Continue;
      T := P.Str('type');
      if (T <> '') and not KindMatches(V, T) then
        Result := Result + Format('"%s" must be of type %s. ', [Name, T]);
      E := P.Arr('enum');
      if (E <> nil) and (V.Kind = jkString) then
      begin
        Found := False;
        for J := 0 to E.Count - 1 do
          if E.Item(J).AsString = V.AsString then Found := True;
        if not Found then Result := Result + Format('"%s" must be one of %s. ', [Name, E.ToJson]);
      end;
    end;
  Result := TrimRightText(Result);
end;

{ ---------------------------------------------------------------- contexts }

function AskNobody(out Answer: string; out Own: Boolean): Boolean;
begin
  Answer := '';
  Own := False;
  Result := False;
end;

function TAiToolContext.Ask(const Question: string; Answers: TStrings; out Answer: string; out Own: Boolean): Boolean;
begin
  Result := AskNobody(Answer, Own);
end;

function TAiToolContext.Session: TObject;
begin
  Result := nil;
end;

procedure TAiToolContext.AddUndo(const ToolName: string; Input: TJson);
begin
end;

procedure TAiDirectContext.RunInMainThread(Method: TThreadMethod);
begin
  Method;
end;

function TAiDirectContext.Cancelled: Boolean;
begin
  Result := False;
end;

procedure TAiDirectContext.Status(const Utf8: string);
begin
end;

{ ---------------------------------------------------------------- TAiToolList }

constructor TAiToolList.Create;
begin
  inherited Create;
  FTools := TObjectList.Create(True);
  FHidden := TObjectList.Create(True);
end;

destructor TAiToolList.Destroy;
begin
  FTools.Free;
  FHidden.Free;
  inherited;
end;

procedure TAiToolList.Add(Tool: TAiTool);
begin
  FTools.Add(Tool);
  Inc(FVersion);
end;

procedure TAiToolList.Remove(Tool: TAiTool);
var
  I: Integer;
begin
  I := FTools.IndexOf(Tool);
  if I >= 0 then FTools.Delete(I);
  Inc(FVersion);
end;

procedure TAiToolList.AddHidden(Tool: TAiTool);
begin
  FHidden.Add(Tool);
end;

function TAiToolList.FindAny(const Name: string): TAiTool;
var
  I: Integer;
begin
  Result := Find(Name);
  if Result <> nil then Exit;
  for I := 0 to FHidden.Count - 1 do
    if TAiTool(FHidden[I]).Name = Name then
    begin
      Result := TAiTool(FHidden[I]);
      Exit;
    end;
end;

function TAiToolList.RunDirect(const Name, InputJson: string; Context: TAiToolContext; out Text: string): Boolean;
var
  Tool: TAiTool;
  Input: TJson;
  Res: TAiToolResult;
  Own: TAiToolContext;
begin
  Result := False;
  Tool := FindAny(Name);
  if Tool = nil then
  begin
    Text := 'no tool ' + Name;
    Exit;
  end;
  Own := nil;
  if Context = nil then
  begin
    Own := TAiDirectContext.Create;
    Context := Own;
  end;
  Input := nil;
  Res := TAiToolResult.Create;
  try
    try
      Input := TJson.Parse(InputJson);
      Tool.Execute(Context, Input, Res);
      Text := Utf8ToIde(Res.Text);
      Result := not Res.IsError;
    except
      on E: Exception do Text := E.ClassName + ': ' + E.Message + ' at ' + KitAddrInfo(ExceptAddr);
    end;
  finally
    Own.Free;
    Res.Free;
    Input.Free;
  end;
end;

{ ---------------------------------------------------------------- amounts }

function DollarText(Value: Double): string;
begin
  Result := PointNumber(Value, 2);
end;

function PointNumber(Value: Double; Decimals: Integer): string;
begin
  Result := StringReplace(FormatFloat('0.' + StringOfChar('0', Decimals), Value), AiDecimalSeparator, '.', []);
end;

function ParseDollars(const S: string; out Value: Double): Boolean;
var
  T: string;
  Code: Integer;
begin
  T := StringReplace(Trim(S), ',', '.', []);
  if (T <> '') and (T[1] = '$') then Delete(T, 1, 1);
  Val(T, Value, Code);
  Result := (T <> '') and (Code = 0) and (Value >= 0);
end;

function TAiToolList.Count: Integer;
begin
  Result := FTools.Count;
end;

function TAiToolList.Find(const Name: string): TAiTool;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to Count - 1 do
    if Tools[I].Name = Name then
    begin
      Result := Tools[I];
      Exit;
    end;
end;

function TAiToolList.GetTool(Index: Integer): TAiTool;
begin
  Result := TAiTool(FTools[Index]);
end;

function LinkedResource(const Name: string): string;
var
  R: HRSRC;
  G: HGLOBAL;
begin
  Result := '';
  R := FindResource(HInstance, PChar(Name), RT_RCDATA);
  if R = 0 then Exit;
  G := LoadResource(HInstance, R);
  if G = 0 then Exit;
  Result := KitWidenBuf(LockResource(G), SizeofResource(HInstance, R));
end;

function HarnessDataFolder: string;
begin
  Result := GetEnvironmentVariable('LOCALAPPDATA');
  if Result = '' then Result := GetEnvironmentVariable('TEMP');
  Result := IncludeTrailingPathDelimiter(Result) + 'D7AiHarness\';
end;

procedure HarnessPlaces(const ProjectFile, UserName, ProjectName: string; L: TStrings);
var
  Dirs: TStringList;
  I: Integer;
begin
  L.Add(HarnessDataFolder + UserName);
  Dirs := TStringList.Create;
  try
    AiFolderChain(ProjectFile, Dirs);
    for I := 0 to Dirs.Count - 1 do
      L.Add(IncludeTrailingPathDelimiter(Dirs[I]) + ProjectHarnessFolder + '\' + ProjectName);
  finally
    Dirs.Free;
  end;
end;

initialization
finalization
  FreeProviders;
  Backends.Free;
end.