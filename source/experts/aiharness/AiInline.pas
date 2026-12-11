{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiInline;

{ Inline completion in D6 Studio's code editor: the harness is D6 Studio's IKitCompletionProvider (the kit's
  KitStudio.inc) while the setting Completion.Enabled is on. After a pause in the typing D6 Studio asks for the
  code at the caret; a worker thread sends the code around it and what else D6 Studio knows of it (the unit's
  interface section, the declarations of the names near the caret, similar code of the other open files; the
  suggestions already shown, when another one is asked for) - a prompt of its own, no tools - to the chat's provider
  with its key and address, on the model of the setting <Id>.CompletionModel (none: the chat's), at the lowest
  effort, with a small answer and no summaries - or, with <Id>.CompletionFim on, to its fill-in-the-middle endpoint
  (a code model's: the code before the caret, what else is known as comments above it, and the code after it). The
  answer streams in: each line that is complete is shown at once
  (IKitStudioCompletion.ShowCompletion, not final), and the request is ended as soon as the answer has said enough -
  more lines than are shown, the code after the caret written again, a code fence closed -; the whole answer, cleaned,
  is the final one. One request at a time: a newer one cancels the one running and starts when it has ended. The
  requests share one backend - its HTTP session, so its connection and the proxy found - while the provider and the
  model stay the same; the settings changed, it is made again. None in Delphi 6's and RAD Studio's IDEs, which offer
  no such service. }

interface

uses
  Classes, AiCore;

{$I ..\kit\KitCompiler.inc}

const
  { the setting of a provider's fill-in-the-middle: '<Id>.' + it }
  InlineFimSetting = 'CompletionFim';
  { at most this many lines of an answer are shown }
  MaxCompletionLines = 12;
  { the answer that says nothing fits }
  NoCompletion = '<none>';
  { the setting that turns it on }
  InlineEnabledSetting = 'Completion.Enabled';

{ the provider registered with D6 Studio while the settings ask for it, taken away when they do not (main thread;
  again after the settings changed) }
procedure UpdateInlineCompletion;
{ taken away whatever the settings say, a request running ended (the package goes) }
procedure StopInlineCompletion;
{ the settings: on; the model of P's requests (<Id>.CompletionModel, else P's model of the chat); P's requests go to
  its fill-in-the-middle endpoint (<Id>.CompletionFim, where its class has one) }
function InlineEnabled: Boolean;
function InlineModel(P: TAiProvider): string;
function InlineFim(P: TAiProvider): Boolean;
{ the IDE lets an expert complete code inline (D6 Studio) }
function InlineAvailable: Boolean;
{ why the last request got no answer ('' none: it got one, or none was sent) }
function InlineProblem: string;
{ the settings of a request to P: Base's, with the model Base gives P's requests, a small answer, the lowest effort
  and no summaries of its own (the caller owns them) }
function InlineSettings(P: TAiProvider; Base: TAiSettings): TAiSettings;
{ the request (UTF-8): its system prompt, and the user's text of the code around the caret of FileName - Before
  and After, with Context what else the IDE knows of it and Shown the suggestions this one must differ from (each
  the IDE's text; '' none), IDE strings }
function InlineSystem: string;
function InlineRequest(const FileName, Before, After, Context: string; Shown: TStrings): string;
{ a model's answer as the text to put in at the caret, Before and After the code around it (IDE strings, the result
  too, its lines CR LF apart): a code fence, a repeat of the caret's line and the lines the code after the caret
  goes on with taken off, at most MaxCompletionLines lines; '' nothing. Ended: the answer has said all it will be
  shown of - it went on with the code after the caret, past the lines shown or out of its code fence }
function CleanCompletion(const Answer, Before, After: string): string;
function CleanAnswer(const Answer, Before, After: string; out Ended: Boolean): string;

implementation

uses
  Windows, Messages, SysUtils, SyncObjs, AiText, AiHttp, AiHost, AiStudioTools;

const
  InlineMaxTokens = 2048;
  { a fill-in-the-middle answer's tokens: no reasoning comes before it }
  FimTokens = 256;
  { the provider's window is told: a part of request WParam has come }
  WM_INLINEPART = WM_USER + 1;

type
  TInlineThread = class;

  { the answer of a request as it streams in (the worker thread's) }
  TInlineEvents = class(TAiBackendEvents)
  private
    FThread: TInlineThread;
  public
    procedure Delta(Index: Integer; Kind: TAiBlockKind; const Utf8: string); override;
  end;

  TInlineThread = class(TThread)
  private
    FBackend: TAiBackend;
    FEvents: TInlineEvents;
    FWnd: HWND;               // told of each part (WM_INLINEPART)
    FRequest: Integer;
    FPrompt, FBefore, FAfter: string;
    FFim, FVaried: Boolean;   // fill in the middle (FPrefix, FSuffix: UTF-8), an answer unlike the ones shown
    FPrefix, FSuffix: string;
    FText, FProblem: string;
    FStream: string;          // the answer's text so far (UTF-8)
    FLines: Integer;          // ... its complete lines shown
    FEnough: Boolean;         // ... it has said enough: the request was ended for it
    FLock: TCriticalSection;
    FPart: string;            // the part to show (the IDE's text; '' none waiting)
    procedure Streamed(const Utf8: string);
  protected
    procedure Execute; override;
  public
    { a request on ABackend (not owned; its cancel reset); runs at once, Done its OnTerminate, Wnd told of its parts }
    constructor Create(ABackend: TAiBackend; ARequest: Integer; const FileName, Before, After, Context: string;
      Shown: TStrings; Fim: Boolean; Wnd: HWND; Done: TNotifyEvent);
    destructor Destroy; override;
    procedure Cancel;
    { the part that has come, taken ('' none) }
    function TakePart: string;
    property Request: Integer read FRequest;
    property Text: string read FText;
    property Problem: string read FProblem;
  end;

  TInlineProvider = class(TInterfacedObject, IKitCompletionProvider)
  private
    FThread: TInlineThread;   // the request running (nil: none)
    FDone: TList;             // threads that have ended, freed later (not inside their own OnTerminate)
    FWanted: Integer;         // the request whose answer is wanted (0: none)
    FNext: Integer;           // a request waiting for the one running to end (0: none) ...
    FNextFile, FNextBefore, FNextAfter, FNextContext: string;
    FNextShown: TStringList;
    FBackend: TAiBackend;     // the requests' backend (nil: none yet) ...
    FSettings: TAiSettings;   // ... its settings ...
    FBackendOf: string;       // ... for this provider and model
    FWnd: HWND;               // the parts' messages
    function Backend(out Problem: string): TAiBackend;
    procedure DropBackend;
    procedure Start;
    procedure ThreadDone(Sender: TObject);
    procedure FreeDone;
    procedure WndProc(var Msg: TMessage);
  public
    constructor Create;
    destructor Destroy; override;
    { no request running or waiting any more, the backend gone (the settings may have changed) }
    procedure Stop;
    procedure CompletionRequested(const FileName, Before, After, Context: string; Avoid: TStrings; Request: Integer);
    procedure CompletionCancelled(Request: Integer);
  end;

var
  Provider: TInlineProvider;             // the one registered (nil: none) ...
  ProviderRef: IKitCompletionProvider;   // ... kept alive by this reference
  LastProblem: string;

function InlineEnabled: Boolean;
begin
  Result := HarnessSettings.ReadBool(InlineEnabledSetting, False);
end;

{ the model Settings give P's requests }
function ModelOf(P: TAiProvider; Settings: TAiSettings): string;
begin
  Result := P.CompletionModelSetting(Settings);
  if Result = '' then Result := P.ModelSetting(Settings);
end;

function InlineModel(P: TAiProvider): string;
begin
  Result := '';
  if P <> nil then Result := ModelOf(P, HarnessSettings);
end;

function InlineFim(P: TAiProvider): Boolean;
begin
  Result := (P <> nil) and P.BackendClass.FillsInMiddle and HarnessSettings.ReadBool(P.Id + '.' + InlineFimSetting, False);
end;

{ what else is known of the caret, as comments above the code of a fill-in-the-middle prompt }
function ContextComments(const Context: string): string;
var
  L: TStringList;
  I: Integer;
begin
  Result := '';
  if Trim(Context) = '' then Exit;
  L := TStringList.Create;
  try
    L.Text := Context;
    for I := 0 to L.Count - 1 do
      if KitStartsWith(L[I], '//') then Result := Result + L[I] + #13#10
      else Result := Result + '// ' + L[I] + #13#10;
  finally
    L.Free;
  end;
  Result := Result + #13#10;
end;

function InlineAvailable: Boolean;
var
  Services: IKitStudioCompletion;
begin
  Result := StudioCompletion(Services);
end;

function InlineProblem: string;
begin
  Result := LastProblem;
end;

function InlineSettings(P: TAiProvider; Base: TAiSettings): TAiSettings;
var
  S: TAiOverlaySettings;
  L: TStringList;
begin
  S := TAiOverlaySettings.Create(Base);
  S.WriteString(P.Id + '.Model', ModelOf(P, Base));
  S.WriteString(P.Id + '.MaxTokens', IntToStr(InlineMaxTokens));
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

function InlineSystem: string;
begin
  Result :=
    'You are the code completion of a Delphi 6 IDE. You see a Pascal source file around the cursor and write the ' +
    'code that most likely comes next at the cursor. Answer with that code only: no explanation, no Markdown, no ' +
    'code fences, nothing that is already before or after the cursor. Use the declarations you are given for the ' +
    'names, types, members and parameters, and invent none. Write a few lines at most - the rest of the ' +
    'statement, or the next statements of the block -, indented as the code around it, in Delphi 6''s language ' +
    '(no generics, no for-in loops, no inline variables). When nothing sensible comes next, answer exactly ' +
    NoCompletion + '.';
end;

{ the text of S after its last line break (all of it without one) }
function LastLine(const S: string): string;
var
  I: Integer;
begin
  I := Length(S);
  while (I > 0) and not (S[I] in [#10, #13]) do Dec(I);
  Result := Copy(S, I + 1, MaxInt);
end;

function InlineRequest(const FileName, Before, After, Context: string; Shown: TStrings): string;
var
  Known, Other: string;
  I: Integer;
begin
  Known := '';
  if Trim(Context) <> '' then
    Known := '<declarations>' + #13#10 + TrimRight(Context) + #13#10 + '</declarations>' + #13#10#13#10;
  Other := '';
  if (Shown <> nil) and (Shown.Count > 0) then
  begin
    for I := 0 to Shown.Count - 1 do
      Other := Other + '<suggestion>' + #13#10 + TrimRight(Shown[I]) + #13#10 + '</suggestion>' + #13#10;
    Other := #13#10#13#10 + 'These suggestions were shown already; write a different one:' + #13#10 + Other;
  end;
  Result := IdeToUtf8('File: ' + ExtractFileName(FileName) + #13#10#13#10 + Known +
    '<code_before_cursor>' + #13#10 + Before + '</code_before_cursor>' + #13#10 +
    '<code_after_cursor>' + After + #13#10 + '</code_after_cursor>' + #13#10#13#10 +
    'The cursor is at the end of the line "' + TrimLeft(LastLine(Before)) + '". Write what comes next.' + Other);
end;

{ the first line of S that is not blank, without its trailing blanks ('' none) }
function FirstTextLine(const S: string): string;
var
  I, J: Integer;
begin
  I := 1;
  while I <= Length(S) do
  begin
    J := I;
    while (J <= Length(S)) and not (S[J] in [#10, #13]) do Inc(J);
    Result := TrimRight(Copy(S, I, J - I));
    if Trim(Result) <> '' then Exit;
    I := J + 1;
  end;
  Result := '';
end;

function CleanAnswer(const Answer, Before, After: string; out Ended: Boolean): string;
var
  L: TStringList;
  Cur, Next: string;
  I: Integer;
begin
  Result := '';
  Ended := False;
  if (Trim(Answer) = '') or SameText(Trim(Answer), NoCompletion) then
  begin
    Ended := SameText(Trim(Answer), NoCompletion);
    Exit;
  end;
  L := TStringList.Create;
  try
    L.Text := TrimRight(Answer);
    { a code fence round it: its closing one ends the answer }
    if (L.Count > 0) and KitStartsWith(TrimLeft(L[0]), '```') then L.Delete(0);
    for I := 0 to L.Count - 1 do
      if KitStartsWith(Trim(L[I]), '```') then
      begin
        while L.Count > I do L.Delete(L.Count - 1);
        Ended := True;
        Break;
      end;
    if L.Count = 0 then Exit;
    { the caret's line written again in front of what follows it - its indentation alone too }
    Cur := LastLine(Before);
    if (Cur <> '') and KitStartsWith(L[0], Cur) then L[0] := Copy(L[0], Length(Cur) + 1, MaxInt)
    else if (Trim(Cur) <> '') and KitStartsWith(TrimLeft(L[0]), TrimLeft(Cur)) then
      L[0] := Copy(TrimLeft(L[0]), Length(TrimLeft(Cur)) + 1, MaxInt);
    { the code after the caret written again: from its first line on, as it stands there }
    Next := FirstTextLine(After);
    if Next <> '' then
      for I := 1 to L.Count - 1 do
        if TrimRight(L[I]) = Next then
        begin
          while L.Count > I do L.Delete(L.Count - 1);
          Ended := True;
          Break;
        end;
    while (L.Count > 0) and (Trim(L[L.Count - 1]) = '') do L.Delete(L.Count - 1);
    if L.Count > MaxCompletionLines then
    begin
      while L.Count > MaxCompletionLines do L.Delete(L.Count - 1);
      Ended := True;
    end;
    if L.Count = 0 then Exit;
    Result := L[0];
    for I := 1 to L.Count - 1 do Result := Result + #13#10 + TrimRight(L[I]);
    if Trim(Result) = '' then Result := '';
  finally
    L.Free;
  end;
end;

function CleanCompletion(const Answer, Before, After: string): string;
var
  Ended: Boolean;
begin
  Result := CleanAnswer(Answer, Before, After, Ended);
end;

{ ---------------------------------------------------------------- TInlineThread }

procedure TInlineEvents.Delta(Index: Integer; Kind: TAiBlockKind; const Utf8: string);
begin
  if Kind = abText then FThread.Streamed(Utf8);
end;

constructor TInlineThread.Create(ABackend: TAiBackend; ARequest: Integer; const FileName, Before, After,
  Context: string; Shown: TStrings; Fim: Boolean; Wnd: HWND; Done: TNotifyEvent);
begin
  FBackend := ABackend;
  FBackend.ResetCancel;
  FEvents := TInlineEvents.Create;
  FEvents.FThread := Self;
  FLock := TCriticalSection.Create;
  FWnd := Wnd;
  FRequest := ARequest;
  FBefore := Before;
  FAfter := After;
  FFim := Fim;
  FVaried := (Shown <> nil) and (Shown.Count > 0);
  if Fim then
  begin
    FPrefix := IdeToUtf8(ContextComments(Context) + Before);
    FSuffix := IdeToUtf8(After);
  end
  else FPrompt := InlineRequest(FileName, Before, After, Context, Shown);
  FreeOnTerminate := False;
  OnTerminate := Done;
  inherited Create(False);
end;

destructor TInlineThread.Destroy;
begin
  inherited;
  FEvents.Free;
  FLock.Free;
end;

procedure TInlineThread.Cancel;
begin
  FBackend.Cancel;
end;

function TInlineThread.TakePart: string;
begin
  FLock.Enter;
  try
    Result := FPart;
    FPart := '';
  finally
    FLock.Leave;
  end;
end;

{ more of the answer: a line that has become complete is shown; the request ended once the answer has said enough }
procedure TInlineThread.Streamed(const Utf8: string);
var
  N, I: Integer;
  Part: string;
  Ended: Boolean;
begin
  if FEnough then Exit;
  FStream := FStream + Utf8;
  N := 0;
  for I := 1 to Length(FStream) do
    if FStream[I] = #10 then Inc(N);
  if N <= FLines then Exit;
  FLines := N;
  I := Length(FStream);
  while FStream[I] <> #10 do Dec(I);
  Part := CleanAnswer(Utf8ToIde(Copy(FStream, 1, I)), FBefore, FAfter, Ended);
  if Part <> '' then
  begin
    FLock.Enter;
    try
      FPart := Part;
    finally
      FLock.Leave;
    end;
    PostMessage(FWnd, WM_INLINEPART, FRequest, 0);
  end;
  if Ended then
  begin
    FEnough := True;
    FBackend.Cancel;
  end;
end;

procedure TInlineThread.Execute;
var
  C: TAiConversation;
  M: TAiMessage;
begin
  C := TAiConversation.Create;
  try
    C.Add(TAiMessage.Create(arUser));
    C.Last.AddText(FPrompt);
    try
      if FFim then M := FBackend.FillInMiddle(FPrefix, FSuffix, FimTokens, FVaried, FEvents)
      else M := FBackend.Send(C, InlineSystem, nil, FEvents);
      try
        FText := CleanCompletion(Utf8ToIde(M.Text), FBefore, FAfter);
      finally
        M.Free;
      end;
    except
      { ended for having said enough: what has come is the answer }
      on E: EAiCancelled do
        if FEnough then FText := CleanCompletion(Utf8ToIde(FStream), FBefore, FAfter) else FText := '';
      on E: Exception do
      begin
        FText := '';
        FProblem := Utf8ToIde(E.Message);
      end;
    end;
  finally
    C.Free;
  end;
end;

{ ---------------------------------------------------------------- TInlineProvider }

constructor TInlineProvider.Create;
begin
  inherited Create;
  FDone := TList.Create;
  FNextShown := TStringList.Create;
  FWnd := AllocateHWnd(WndProc);
end;

destructor TInlineProvider.Destroy;
begin
  Stop;
  DeallocateHWnd(FWnd);
  FNextShown.Free;
  FDone.Free;
  inherited;
end;

procedure TInlineProvider.FreeDone;
var
  I: Integer;
begin
  for I := FDone.Count - 1 downto 0 do TObject(FDone[I]).Free;
  FDone.Clear;
end;

procedure TInlineProvider.Stop;
begin
  FNext := 0;
  FWanted := 0;
  if FThread <> nil then
  begin
    FThread.OnTerminate := nil;
    FThread.Cancel;
    FThread.WaitFor;
    FDone.Add(FThread);
    FThread := nil;
  end;
  FreeDone;
  DropBackend;
end;

procedure TInlineProvider.DropBackend;
begin
  FreeAndNil(FBackend);
  FreeAndNil(FSettings);
  FBackendOf := '';
end;

{ the backend of the chat's provider and the requests' model: the one made before while they are the same (no request
  runs on it), else a new one; nil with Problem when it cannot send }
function TInlineProvider.Backend(out Problem: string): TAiBackend;
var
  P: TAiProvider;
  Key: string;
begin
  Result := nil;
  P := SelectedProvider;
  if P = nil then
  begin
    Problem := 'No AI provider is registered.';
    Exit;
  end;
  Key := P.Id + #9 + InlineModel(P) + #9 + IntToStr(Ord(InlineFim(P)));
  if (FBackend = nil) or (Key <> FBackendOf) then
  begin
    DropBackend;
    FSettings := InlineSettings(P, HarnessSettings);
    try
      FBackend := P.NewBackend(FSettings);
    except
      on E: Exception do
      begin
        Problem := E.Message;
        DropBackend;
        Exit;
      end;
    end;
    FBackendOf := Key;
  end;
  if FBackend.Ready(Problem) then Result := FBackend;
end;

{ the request waiting, sent - when the chat's provider can send }
procedure TInlineProvider.Start;
var
  B: TAiBackend;
  Problem: string;
  R: Integer;
  Services: IKitStudioCompletion;
begin
  FreeDone;
  R := FNext;
  FNext := 0;
  if R = 0 then Exit;
  B := Backend(Problem);
  if B = nil then
  begin
    LastProblem := Problem;
    { the request is over: D6 Studio told, with nothing to show }
    if (R = FWanted) and StudioCompletion(Services) then Services.ShowCompletion(R, '', True);
    FWanted := 0;
    Exit;
  end;
  FThread := TInlineThread.Create(B, R, FNextFile, FNextBefore, FNextAfter, FNextContext, FNextShown,
    InlineFim(SelectedProvider), FWnd, ThreadDone);
end;

{ a part of the running request's answer, shown while the request is the one wanted }
procedure TInlineProvider.WndProc(var Msg: TMessage);
var
  S: string;
  Services: IKitStudioCompletion;
begin
  if Msg.Msg <> WM_INLINEPART then
  begin
    Msg.Result := DefWindowProc(FWnd, Msg.Msg, Msg.WParam, Msg.LParam);
    Exit;
  end;
  if (FThread = nil) or (FThread.Request <> Integer(Msg.WParam)) or (FThread.Request <> FWanted) or (FNext <> 0) then
    Exit;
  S := FThread.TakePart;
  if (S <> '') and StudioCompletion(Services) then Services.ShowCompletion(FWanted, S, False);
end;

procedure TInlineProvider.ThreadDone(Sender: TObject);
var
  T: TInlineThread;
  Services: IKitStudioCompletion;
begin
  T := TInlineThread(Sender);
  if T = FThread then FThread := nil;
  if T.Problem <> '' then LastProblem := T.Problem
  else if T.Request = FWanted then LastProblem := '';
  if (T.Request = FWanted) and (FNext = 0) then
  begin
    FWanted := 0;
    if StudioCompletion(Services) then Services.ShowCompletion(T.Request, T.Text, True);
  end;
  if FNext <> 0 then Start;
  { freed by the next Start or Stop: this is its own OnTerminate }
  FDone.Add(T);
end;

procedure TInlineProvider.CompletionRequested(const FileName, Before, After, Context: string; Avoid: TStrings;
  Request: Integer);
begin
  FWanted := Request;
  FNext := Request;
  FNextFile := FileName;
  FNextBefore := Before;
  FNextAfter := After;
  FNextContext := Context;
  FNextShown.Clear;
  if Avoid <> nil then FNextShown.Assign(Avoid);
  if FThread <> nil then FThread.Cancel else Start;
end;

procedure TInlineProvider.CompletionCancelled(Request: Integer);
begin
  if FWanted = Request then FWanted := 0;
  if FNext = Request then FNext := 0;
  if (FThread <> nil) and (FThread.Request = Request) then FThread.Cancel;
end;

{ ---------------------------------------------------------------- the registration }

procedure StopInlineCompletion;
var
  Services: IKitStudioCompletion;
begin
  if Provider = nil then Exit;
  if StudioCompletion(Services) then Services.SetCompletionProvider(nil);
  Provider.Stop;
  Provider := nil;
  ProviderRef := nil;
end;

procedure UpdateInlineCompletion;
var
  Services: IKitStudioCompletion;
begin
  if not StudioCompletion(Services) or not InlineEnabled then
  begin
    StopInlineCompletion;
    Exit;
  end;
  if Provider <> nil then
  begin
    { the settings may have changed: the next request makes its backend again }
    Provider.Stop;
    Exit;
  end;
  Provider := TInlineProvider.Create;
  ProviderRef := Provider;
  Services.SetCompletionProvider(ProviderRef);
end;

end.
