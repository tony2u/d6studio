{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiRemote;

{ What the harness's backends that talk to a model's HTTP API share (TAiRemoteBackend):
    * the HTTP client: the WinHTTP one, cancellable from any thread (a test gives its own);
    * the settings every such backend has: Model, Effort, Reasoning (what is shown of the
      model's reasoning), MaxTokens and BaseUrl;
    * Send's frame, PostStream: the request is POSTed and its answer streamed into the backend
      (Feed, FinishStream, then BuildMessage). Transport failures that may pass, rate limits,
      overloads, server errors and streams that end before their first part are tried again
      with backoff - the server's retry-after honoured -, and an error becomes a message that
      says what went wrong. Once a part of the answer came, nothing is tried again: another
      attempt would repeat it. }

interface

uses
  Windows, SysUtils, Classes, AiText, AiJson, AiCore, AiHttp;

type
  { adds the definition of one of the harness's own tools to the API's tool list Arr }
  TAiToolEntry = procedure(Tool: TAiTool; Arr: TJson) of object;

  TAiRemoteBackend = class(TAiBackend)
  private
    FHttp: TAiHttpClient;
    FSse: TAiSseParser;
    FToolsJson: string;           // the tool list as sent, for FToolsFrom of FToolsVersion, of FToolsKey
    FToolsFrom: TAiToolList;
    FToolsVersion: Integer;
    FToolsKey: Integer;
    FToolsModel: string;          // and of this model (the server tools' versions depend on it)
    procedure SseEvent(const EventName, Data: string);
  protected
    { what is known of the model of the settings (ModelInfo) }
    FInfoModel: string;           // the model FWindow describes
    FInfoAsked: Boolean;          // the server said what it knows of FInfoModel
    FWindow: Int64;               // its context window (0: unknown)
    { what the stream of the attempt that runs got (ResetStream clears it) }
    FEvents: TAiBackendEvents;    // where the stream reports; nil when nobody listens
    FGotContent: Boolean;         // a part of the answer came
    FComplete: Boolean;           // the stream ended as its protocol ends it
    FStreamError: string;         // UTF-8: an error the stream reported
    FStreamErrorType: string;     // UTF-8: its type or code
    FStreamErrorRetry: Boolean;   // it may pass: an attempt before any content is repeated
    { a new attempt's stream }
    procedure ResetStream; virtual;
    { a part of a 2xx answer's body, as it arrives: read as server-sent events }
    procedure Feed(const Data: string); virtual;
    { the body ended }
    procedure FinishStream; virtual;
    { an event of the stream: its name and data; an answer that came in one piece (a server that
      does not stream, an error) is one event of no name with the whole body }
    procedure HandleEvent(const EventName, Data: string); virtual; abstract;
    { before a recorded stream is read (ParseStream), what Send does before its request: nothing }
    procedure PrepareStream; virtual;
    { what is known of a model the settings name now, without asking (FWindow: the provider's list) }
    procedure ModelChanged(const Model: string); virtual;
    { asks the server about the model (the base: nothing to ask); FInfoAsked when it answered, or
      will not }
    procedure AskInfo(const Model: string); virtual;
    { what is known of the model of the settings - asked once per model when Ask }
    procedure ModelInfo(Ask: Boolean);
    { the tool list in the API's form, kept from the last request (Key: what else it depends on) }
    function CachedTools(Tools: TAiToolList; Key: Integer; out Json: string): Boolean;
    procedure StoreTools(Tools: TAiToolList; Key: Integer; const Json: string);
    { the definition of a tool the provider runs itself in the API's form (JSON); '' when the API has none: the base }
    function ServerToolJson(Tool: TAiServerTool): string; virtual;
    { the tool list in the API's form, kept from the last request of Key and the model: each of the harness's tools
      as Entry adds it, each the provider runs as ServerToolJson gives it (left out without one) }
    function BuildToolsJson(Tools: TAiToolList; Key: Integer; Entry: TAiToolEntry): string;
    { the message the stream gave (the caller owns it) }
    function BuildMessage: TAiMessage; virtual; abstract;
    { the error of an answer that is not 2xx: its type (or code) and message, UTF-8 }
    procedure ParseError(const Body: string; out ErrType, ErrMsg: string); virtual;
    { a message for it (an IDE string) }
    function ErrorText(Status: Integer; const ErrType, ErrMsg: string): string; virtual;
    { the request may be sent again: a rate limit, an overload, a server error }
    function Retryable(Resp: TAiHttpResponse): Boolean; virtual;
    { what to check when the server could not be reached ('': nothing to say) }
    function ConnectionHint: string; virtual;
    procedure SleepCancellable(Ms: Integer);
    { the wait before another attempt, reported to Events (Why: UTF-8) }
    procedure Backoff(Events: TAiBackendEvents; const Why: string; Seconds: Integer);
    { POSTs Body to Url with Headers and returns the streamed answer's message (the caller owns
      it), tried again as the unit's head says. Raises EAiCancelled after Cancel, else
      EAiBackendError. }
    function PostStream(const Url: string; Headers: TStrings; const Body: string;
      Events: TAiBackendEvents): TAiMessage;
    { GETs Url (a small answer); False when the server did not answer. Raises EAiCancelled. }
    function GetText(const Url: string; Headers: TStrings; out Status: Integer; out Body: string): Boolean;
    { GETs Url: the JSON object of an answer 200 (the caller frees it), else nil - Final then tells
      that asking again would get no other answer (a refusal: 4xx but 408 and 429; an answer 200
      that is no JSON object) }
    function GetJson(const Url: string; Headers: TStrings; out Final: Boolean): TJson;
    property Http: TAiHttpClient read FHttp;
  public
    constructor Create(ASettings: TAiSettings); override;
    destructor Destroy; override;
    function ModelName: string; override;
    { what the last request learned of the model's context window (no request here) }
    function ContextWindow: Int64; override;
    { asks about the model of the settings, as Send does before a model's first request (the tests) }
    procedure AskModelInfo;
    { a recorded stream read into a message (the tests) }
    function ParseStream(const Stream: string; Events: TAiBackendEvents): TAiMessage;
    procedure Cancel; override;
    procedure ResetCancel; override;
    { the settings' values }
    function Effort: string;
    function Reasoning: string;
    function MaxTokens: Integer;
    { the setting, else the default; without a trailing slash }
    function BaseUrl: string;
    { replaces the HTTP client (the tests); the backend owns it }
    procedure SetHttp(Client: TAiHttpClient);
  end;

const
  MaxRetries = 4;

{ a transport failure that may pass: a timeout, a refused or dropped connection, a bad response }
function TransientHttp(Code: DWORD): Boolean;

{ an API's error - an object with "message", "code", "type" and OpenRouter's "metadata.error_type"
  (the first of those three there names it), or a string (Ollama) -: its kind and message, UTF-8 }
procedure ErrorOf(E: TJson; out ErrType, ErrMsg: string);
{ the block is a summary of the server's own (a native block of type compaction) of the backend Owner }
function IsNativeCompaction(Blk: TAiBlock; const Owner: string): Boolean;
{ a tool call's input from the arguments the model sent: input that is not a JSON object is kept
  as text only, for the session's INVALID_JSON answer }
procedure SetCallInput(B: TAiBlock; const Args: string);
{ a tool call's arguments as a JSON text: the input, else the text the model sent }
function CallArguments(B: TAiBlock): string;

{ a stream's parts by their index, in a TList that owns its objects (nil where none came yet) }
{ the object at Index; nil outside the list }
function IndexedObject(List: TList; Index: Integer): TObject;
{ Obj put at Index, the list grown to it, the object there before freed; an Index below 0 frees Obj }
procedure SetIndexedObject(List: TList; Index: Integer; Obj: TObject);
{ the builder at Index; made there when Make, else nil when there is none }
function IndexedBuilder(List: TList; Index: Integer; Make: Boolean): TKitStringBuilder;
{ every object of List freed, the list emptied }
procedure ClearIndexed(List: TList);

implementation

function TransientHttp(Code: DWORD): Boolean;
begin
  Result := (Code = 12002) or (Code = 12029) or (Code = 12030) or (Code = 12152);
end;

procedure ErrorOf(E: TJson; out ErrType, ErrMsg: string);
var
  M, C: TJson;
begin
  ErrType := '';
  ErrMsg := '';
  if E = nil then Exit;
  if not E.IsObject then
  begin
    ErrMsg := E.AsString;
    Exit;
  end;
  ErrMsg := E.Str('message');
  M := E.Obj('metadata');
  if M <> nil then ErrType := M.Str('error_type');
  C := E.Get('code');
  if (ErrType = '') and (C <> nil) and not C.IsNull then ErrType := C.AsString;
  if ErrType = '' then ErrType := E.Str('type');
end;

function IsNativeCompaction(Blk: TAiBlock; const Owner: string): Boolean;
begin
  Result := (Blk <> nil) and (Blk.Native <> nil) and (Blk.NativeOwner = Owner) and
    (Blk.Native.Str('type') = 'compaction');
end;

procedure SetCallInput(B: TAiBlock; const Args: string);
var
  P: TJson;
begin
  if Trim(Args) = '' then
  begin
    B.Input := TJson.NewObject;
    B.InputText := '{}';
    Exit;
  end;
  P := TJson.TryParse(Args);
  if (P <> nil) and P.IsObject then B.Input := P
  else
  begin
    P.Free;
    B.Input := nil;
  end;
  B.InputText := Args;
end;

function CallArguments(B: TAiBlock): string;
begin
  if B.Input <> nil then Result := B.Input.ToJson
  else if Trim(B.InputText) <> '' then Result := B.InputText
  else Result := '{}';
end;

function IndexedObject(List: TList; Index: Integer): TObject;
begin
  if (Index >= 0) and (Index < List.Count) then Result := TObject(List[Index]) else Result := nil;
end;

procedure SetIndexedObject(List: TList; Index: Integer; Obj: TObject);
begin
  if Index < 0 then
  begin
    Obj.Free;
    Exit;
  end;
  while List.Count <= Index do List.Add(nil);
  if TObject(List[Index]) <> Obj then TObject(List[Index]).Free;
  List[Index] := Obj;
end;

function IndexedBuilder(List: TList; Index: Integer; Make: Boolean): TKitStringBuilder;
begin
  Result := nil;
  if Index < 0 then Exit;
  if Index < List.Count then Result := TKitStringBuilder(List[Index]);
  if (Result = nil) and Make then
  begin
    while List.Count <= Index do List.Add(nil);
    Result := TKitStringBuilder.Create;
    List[Index] := Result;
  end;
end;

procedure ClearIndexed(List: TList);
var
  I: Integer;
begin
  for I := 0 to List.Count - 1 do TObject(List[I]).Free;
  List.Clear;
end;

{ ---------------------------------------------------------------- TAiRemoteBackend }

constructor TAiRemoteBackend.Create(ASettings: TAiSettings);
begin
  inherited;
  FHttp := TAiWinHttpClient.Create('D6AiHarness/1.0');
  FSse := TAiSseParser.Create;
  FSse.OnEvent := SseEvent;
end;

destructor TAiRemoteBackend.Destroy;
begin
  FHttp.Free;
  FSse.Free;
  inherited;
end;

procedure TAiRemoteBackend.SseEvent(const EventName, Data: string);
begin
  HandleEvent(EventName, Data);
end;

procedure TAiRemoteBackend.Feed(const Data: string);
begin
  FSse.Feed(Data);
end;

procedure TAiRemoteBackend.PrepareStream;
begin
end;

function TAiRemoteBackend.ParseStream(const Stream: string; Events: TAiBackendEvents): TAiMessage;
begin
  PrepareStream;
  ResetStream;
  FEvents := Events;
  try
    Feed(Stream);
    FinishStream;
    Result := BuildMessage;
  finally
    FEvents := nil;
  end;
end;

procedure TAiRemoteBackend.ModelChanged(const Model: string);
var
  Info: TAiModelInfo;
begin
  FWindow := 0;
  if Provider.FindModel(Model, Info) then FWindow := Info.Window;
end;

procedure TAiRemoteBackend.AskInfo(const Model: string);
begin
  FInfoAsked := True;
end;

procedure TAiRemoteBackend.ModelInfo(Ask: Boolean);
var
  M: string;
begin
  M := ModelName;
  if M <> FInfoModel then
  begin
    FInfoModel := M;
    FInfoAsked := False;
    ModelChanged(M);
  end;
  if Ask and not FInfoAsked and (M <> '') then AskInfo(M);
end;

procedure TAiRemoteBackend.AskModelInfo;
begin
  ModelInfo(True);
end;

function TAiRemoteBackend.ContextWindow: Int64;
begin
  ModelInfo(False);
  Result := FWindow;
end;

function TAiRemoteBackend.CachedTools(Tools: TAiToolList; Key: Integer; out Json: string): Boolean;
begin
  Result := (Tools = FToolsFrom) and (Tools.Version = FToolsVersion) and (Key = FToolsKey) and (FToolsJson <> '') and
    (FToolsModel = ModelName);
  if Result then Json := FToolsJson else Json := '';
end;

procedure TAiRemoteBackend.StoreTools(Tools: TAiToolList; Key: Integer; const Json: string);
begin
  FToolsJson := Json;
  FToolsFrom := Tools;
  FToolsVersion := Tools.Version;
  FToolsKey := Key;
  FToolsModel := ModelName;
end;

function TAiRemoteBackend.ServerToolJson(Tool: TAiServerTool): string;
begin
  Result := '';
end;

function TAiRemoteBackend.BuildToolsJson(Tools: TAiToolList; Key: Integer; Entry: TAiToolEntry): string;
var
  Arr: TJson;
  I: Integer;
  S: string;
begin
  if CachedTools(Tools, Key, Result) then Exit;
  Arr := TJson.NewArray;
  try
    for I := 0 to Tools.Count - 1 do
      if Tools[I] is TAiServerTool then
      begin
        S := ServerToolJson(TAiServerTool(Tools[I]));
        if S <> '' then Arr.Add(TJson.NewRaw(S));
      end
      else
        Entry(Tools[I], Arr);
    Result := Arr.ToJson;
  finally
    Arr.Free;
  end;
  StoreTools(Tools, Key, Result);
end;

procedure TAiRemoteBackend.SetHttp(Client: TAiHttpClient);
begin
  if Client = FHttp then Exit;
  FHttp.Free;
  FHttp := Client;
end;

function TAiRemoteBackend.ModelName: string;
begin
  if ModelOverride <> '' then Result := ModelOverride else Result := Provider.ModelSetting(Settings);
end;

function TAiRemoteBackend.Effort: string;
begin
  Result := Provider.EffortSetting(Settings);
end;

function TAiRemoteBackend.Reasoning: string;
begin
  Result := Trim(Setting('Reasoning', DefaultReasoning));
end;

function TAiRemoteBackend.MaxTokens: Integer;
begin
  Result := SettingInt('MaxTokens', DefaultMaxTokens);
  if Result < 1024 then Result := 1024;
end;

function TAiRemoteBackend.BaseUrl: string;
begin
  Result := Trim(Setting('BaseUrl', Provider.DefaultBaseUrl));
  if Result = '' then Result := Provider.DefaultBaseUrl;
  Result := TrimUrl(Result);
end;

procedure TAiRemoteBackend.Cancel;
begin
  FHttp.Cancel;
end;

procedure TAiRemoteBackend.ResetCancel;
begin
  FHttp.ResetCancel;
end;

procedure TAiRemoteBackend.ResetStream;
begin
  FGotContent := False;
  FComplete := False;
  FStreamError := '';
  FStreamErrorType := '';
  FStreamErrorRetry := False;
  FSse.Reset;
end;

procedure TAiRemoteBackend.FinishStream;
begin
  FSse.Finish;
end;

function TAiRemoteBackend.ConnectionHint: string;
begin
  Result := '';
end;

procedure TAiRemoteBackend.SleepCancellable(Ms: Integer);
var
  Waited: Integer;
begin
  Waited := 0;
  while Waited < Ms do
  begin
    if FHttp.Cancelled then raise EAiCancelled.Create('Cancelled.');
    Sleep(100);
    Inc(Waited, 100);
  end;
  if FHttp.Cancelled then raise EAiCancelled.Create('Cancelled.');
end;

procedure TAiRemoteBackend.Backoff(Events: TAiBackendEvents; const Why: string; Seconds: Integer);
begin
  if Events <> nil then Events.Status(Format('%s - trying again in %d s.', [Why, Seconds]));
  SleepCancellable(Seconds * 1000);
end;

function TAiRemoteBackend.Retryable(Resp: TAiHttpResponse): Boolean;
begin
  case Resp.Status of
    408, 409, 429, 500, 502, 503, 504, 524, 529: Result := True;
  else
    Result := False;
  end;
  if Result and SameText(Resp.Header('x-should-retry'), 'false') then Result := False;
end;

(* an object with an "error" object (its "type", "code", "message", "metadata": Anthropic's,
   OpenAI's and OpenRouter's form), or with an "error" string (Ollama) *)
procedure TAiRemoteBackend.ParseError(const Body: string; out ErrType, ErrMsg: string);
var
  J, E: TJson;
begin
  ErrType := '';
  ErrMsg := '';
  J := TJson.TryParse(Body);
  if J = nil then
  begin
    ErrMsg := TruncateUtf8(SanitizeUtf8(Trim(Body)), 300);
    Exit;
  end;
  try
    E := J.Get('error');
    if (E <> nil) and (E.IsString or E.IsObject) then ErrorOf(E, ErrType, ErrMsg);
  finally
    J.Free;
  end;
end;

function TAiRemoteBackend.ErrorText(Status: Integer; const ErrType, ErrMsg: string): string;
var
  What: string;
begin
  case Status of
    400: What := 'The API rejected the request';
    401: What := 'The API key was not accepted';
    402: What := 'The account has no credit left for this';
    403: What := 'The API key may not use this';
    404: What := 'Not found (is the model name right?)';
    413: What := 'The request is too large';
    429: What := 'Rate limit reached';
    500, 502, 503, 504, 524: What := 'The API had a server error';
    529: What := 'The API is overloaded';
  else
    What := 'The API answered with an error';
  end;
  Result := Format('%s (HTTP %d', [What, Status]);
  if ErrType <> '' then Result := Result + ', ' + Utf8ToIde(ErrType);
  Result := Result + ')';
  if ErrMsg <> '' then Result := Result + ': ' + Utf8ToIde(ErrMsg);
end;

function TAiRemoteBackend.PostStream(const Url: string; Headers: TStrings; const Body: string;
  Events: TAiBackendEvents): TAiMessage;
var
  Resp: TAiHttpResponse;
  Attempt, Wait: Integer;
  ErrType, ErrMsg, Hint: string;
begin
  { Delphi 6 sees no result on every path (W1035); RAD Studio sees it is never read so (H2077) }
  {$IFNDEF UNICODE}
  Result := nil;
  {$ENDIF}
  Resp := TAiHttpResponse.Create;
  try
    Attempt := 0;
    repeat
      ResetStream;
      FEvents := Events;
      try
        FHttp.Post(Url, Headers, Body, Feed, Resp);
      except
        on Ex: EAiHttpError do
        begin
          if (Attempt < MaxRetries) and not FGotContent and TransientHttp(Ex.ErrorCode) then
          begin
            Backoff(Events, IdeToUtf8(Ex.Message), 1 shl Attempt);
            Inc(Attempt);
            Continue;
          end;
          Hint := '';
          if not FGotContent then Hint := ConnectionHint;
          if Hint <> '' then raise EAiBackendError.Create(Ex.Message + ' ' + Hint);
          raise EAiBackendError.Create(Ex.Message);
        end;
      end;
      if (Resp.Status >= 200) and (Resp.Status < 300) then
      begin
        FinishStream;
        if FStreamError <> '' then
        begin
          if not FGotContent and FStreamErrorRetry and (Attempt < MaxRetries) then
          begin
            Backoff(Events, FStreamErrorType + ': ' + FStreamError, 2 shl Attempt);
            Inc(Attempt);
            Continue;
          end;
          raise EAiBackendError.CreateFmt('The API stopped the answer (%s): %s',
            [Utf8ToIde(FStreamErrorType), Utf8ToIde(FStreamError)]);
        end;
        if not FComplete and FSse.PlainBody then
          { a body that is no stream: asking again gets the same }
          raise EAiBackendError.Create('The API answered without streaming the answer, which the assistant needs: ' +
            Utf8ToIde(TruncateUtf8(SanitizeUtf8(FSse.Plain), 300)));
        if not FComplete then
        begin
          if not FGotContent and (Attempt < MaxRetries) then
          begin
            Backoff(Events, 'The answer was cut off', 1 shl Attempt);
            Inc(Attempt);
            Continue;
          end;
          raise EAiBackendError.Create('The answer ended before it was complete (the connection was lost).');
        end;
        Result := BuildMessage;
        Exit;
      end;
      ParseError(Resp.Body, ErrType, ErrMsg);
      if Retryable(Resp) and (Attempt < MaxRetries) then
      begin
        Wait := StrToIntDef(Resp.Header('retry-after'), 0);
        if Wait <= 0 then Wait := 2 shl Attempt;
        if Wait > 60 then Wait := 60;
        Backoff(Events, IdeToUtf8(ErrorText(Resp.Status, ErrType, ErrMsg)), Wait);
        Inc(Attempt);
        Continue;
      end;
      raise EAiBackendError.Create(ErrorText(Resp.Status, ErrType, ErrMsg));
    until False;
  finally
    FEvents := nil;
    Resp.Free;
  end;
end;

function TAiRemoteBackend.GetText(const Url: string; Headers: TStrings; out Status: Integer;
  out Body: string): Boolean;
var
  Resp: TAiHttpResponse;
begin
  Status := 0;
  Body := '';
  Result := False;
  Resp := TAiHttpResponse.Create;
  try
    try
      FHttp.Get(Url, Headers, Resp);
    except
      on EAiCancelled do raise;
    else
      Exit;
    end;
    Status := Resp.Status;
    Body := Resp.Body;
    Result := True;
  finally
    Resp.Free;
  end;
end;

function TAiRemoteBackend.GetJson(const Url: string; Headers: TStrings; out Final: Boolean): TJson;
var
  Status: Integer;
  Body: string;
begin
  Result := nil;
  Final := False;
  if not GetText(Url, Headers, Status, Body) then Exit;
  if Status <> 200 then
  begin
    Final := (Status >= 400) and (Status < 500) and (Status <> 408) and (Status <> 429);
    Exit;
  end;
  Result := TJson.TryParse(Body);
  if (Result <> nil) and not Result.IsObject then FreeAndNil(Result);
  Final := Result = nil;
end;

end.