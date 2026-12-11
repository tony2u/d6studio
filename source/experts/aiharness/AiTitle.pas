{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiTitle;

{ A chat's title written by its model: after the chat's first answer, and on Regenerate Title, the user's messages
  and the last answer go to the chat's provider and model in a request of their own - no tools, the effort 'low', a
  small answer, no summaries (AiCore.SmallRequestSettings) - in a worker thread, and the answer, cleaned
  (CleanTitle), names the chat; the window saves it (AiChats.RetitleChat). Nothing here knows the IDE. Text is
  UTF-8. }

interface

uses
  Classes, AiCore;

const
  { a title's bytes at most (UTF-8) }
  MaxTitleBytes = 100;

{ the request: its system prompt, and its text - the user's messages of C (the first MaxTitleMessages, each cut) and
  its last answer (cut); '' when C has no message of the user's }
function TitleSystem: string;
function TitleRequest(C: TAiConversation): string;
{ a model's answer as a title: its first line that says something, without Markdown, a label ("Title:"), quotes
  around it or a full stop at its end, its spaces single, at most MaxTitleBytes; '' nothing }
function CleanTitle(const Answer: string): string;

type
  { the request of a chat's title, running from its start; Done (its OnTerminate, in the main thread) reads Title
    or Problem. It owns its backend and settings }
  TAiTitleThread = class(TThread)
  private
    FBackend: TAiBackend;
    FSettings: TAiSettings;
    FEvents: TAiBackendEvents;
    FPrompt: string;
    FChatFile: string;
    FTitle: string;
    FProblem: string;
  protected
    procedure Execute; override;
  public
    { the request of Prompt (UTF-8) on ABackend made with ASettings (both owned) }
    constructor Create(ABackend: TAiBackend; ASettings: TAiSettings; const Prompt, AChatFile: string;
      Done: TNotifyEvent);
    destructor Destroy; override;
    { the request ended at once (the thread then ends) }
    procedure Cancel;
    { the file of the chat it names (IDE string) }
    property ChatFile: string read FChatFile;
    { the title (UTF-8; '' none), else why there is none (UTF-8) }
    property Title: string read FTitle;
    property Problem: string read FProblem;
  end;

{ the title of the chat C, saved in ChatFile, asked of P's model Model with Base's settings (its key, address and
  connection): the thread running, Done its OnTerminate; nil with Problem (UTF-8) when it cannot be sent - no
  message of the user's, no key ... }
function NewTitleThread(P: TAiProvider; Base: TAiSettings; const Model: string; C: TAiConversation;
  const ChatFile: string; Done: TNotifyEvent; out Problem: string): TAiTitleThread;

implementation

uses
  SysUtils, AiText, AiHttp, AiChats;

const
  { the answer's tokens at most: room for a reasoning model's thoughts before the few words }
  TitleMaxTokens = 1024;
  { the user's messages the request holds at most, the bytes of each and of the answer at most }
  MaxTitleMessages = 6;
  MaxTitleMessageBytes = 800;
  MaxTitleAnswerBytes = 1500;

function TitleSystem: string;
begin
  Result :=
    'You name the conversations of a developer with an AI assistant in a Delphi IDE. Read the conversation you are ' +
    'given and answer with its title only: 3 to 8 words that say what it is about - the task, the code, the ' +
    'question -, in the language of the user''s messages, in sentence case, with no quotes, no Markdown, no full ' +
    'stop at the end and nothing else.';
end;

{ S cut at MaxBytes, '...' after it when it was longer }
function CutText(const S: string; MaxBytes: Integer): string;
begin
  Result := TruncateUtf8(S, MaxBytes);
  if Length(Result) < Length(S) then Result := Result + ' ...';
end;

function TitleRequest(C: TAiConversation): string;
var
  I, N: Integer;
  S, Answer: string;
begin
  Result := '';
  N := 0;
  Answer := '';
  for I := 0 to C.Count - 1 do
    if C[I].Role = arUser then
    begin
      S := Trim(TypedText(C[I]));
      if (S = '') or (N >= MaxTitleMessages) then Continue;
      Inc(N);
      Result := Result + '<user>'#10 + CutText(S, MaxTitleMessageBytes) + #10'</user>'#10;
    end
    else if (C[I].Role = arAssistant) and (Trim(C[I].Text) <> '') then Answer := Trim(C[I].Text);
  if Result = '' then Exit;
  if Answer <> '' then
    Result := Result + '<assistant>'#10 + CutText(Answer, MaxTitleAnswerBytes) + #10'</assistant>'#10;
  Result := 'The conversation to name:'#10#10 + Result + #10'Answer with its title only.';
end;

{ S without Prefix at its start (ASCII case ignored); True when it had it }
function TakePrefix(var S: string; const Prefix: string): Boolean;
begin
  Result := SameText(Copy(S, 1, Length(Prefix)), Prefix);
  if Result then S := TrimLeft(Copy(S, Length(Prefix) + 1, MaxInt));
end;

{ S without one of the pairs of quotes around it: ASCII's, and in UTF-8 the typographic double and single quotes
  and the guillemets }
function Unquote(const S: string): string;
const
  Opens: array[0..5] of string = ('"', '''', #$00E2#$0080#$009C, #$00E2#$0080#$0098, #$00C2#$00AB, '`');
  Closes: array[0..5] of string = ('"', '''', #$00E2#$0080#$009D, #$00E2#$0080#$0099, #$00C2#$00BB, '`');
var
  I: Integer;
begin
  Result := S;
  for I := Low(Opens) to High(Opens) do
    if (Length(Result) > Length(Opens[I]) + Length(Closes[I])) and
      (Copy(Result, 1, Length(Opens[I])) = Opens[I]) and
      (Copy(Result, Length(Result) - Length(Closes[I]) + 1, MaxInt) = Closes[I]) then
    begin
      Result := Trim(Copy(Result, Length(Opens[I]) + 1, Length(Result) - Length(Opens[I]) - Length(Closes[I])));
      Exit;
    end;
end;

function CleanTitle(const Answer: string): string;
var
  L: TStringList;
  I: Integer;
  S, T: string;
begin
  Result := '';
  L := TStringList.Create;
  try
    L.Text := NormalizeNewLines(Answer, #13#10);
    S := '';
    for I := 0 to L.Count - 1 do
    begin
      S := Trim(L[I]);
      { a code fence, a heading's or a list's marks alone say nothing }
      if (S <> '') and (Copy(S, 1, 3) <> '```') and (Trim(StringReplace(S, '#', '', [rfReplaceAll])) <> '') then
        Break;
      S := '';
    end;
  finally
    L.Free;
  end;
  { the Markdown's marks: a heading's, a list item's, emphasis }
  while (S <> '') and (Pos(S[1], '#-*>') > 0) do S := TrimLeft(Copy(S, 2, MaxInt));
  S := StringReplace(S, '**', '', [rfReplaceAll]);
  S := StringReplace(S, '__', '', [rfReplaceAll]);
  if not TakePrefix(S, 'Title:') then TakePrefix(S, 'Chat title:');
  S := Unquote(Trim(S));
  { a full stop at its end, not an ellipsis }
  if (Length(S) > 1) and (S[Length(S)] = '.') and (S[Length(S) - 1] <> '.') then SetLength(S, Length(S) - 1);
  { its spaces single, tabs as spaces }
  T := '';
  for I := 1 to Length(S) do
    if (S[I] = #9) or (S[I] = ' ') then
    begin
      if (T <> '') and (T[Length(T)] <> ' ') then T := T + ' ';
    end
    else T := T + S[I];
  Result := Trim(TruncateUtf8(Trim(T), MaxTitleBytes));
end;

{ ---------------------------------------------------------------- TAiTitleThread }

function NewTitleThread(P: TAiProvider; Base: TAiSettings; const Model: string; C: TAiConversation;
  const ChatFile: string; Done: TNotifyEvent; out Problem: string): TAiTitleThread;
var
  Prompt: string;
  S: TAiSettings;
  B: TAiBackend;
begin
  Result := nil;
  Prompt := TitleRequest(C);
  if Prompt = '' then
  begin
    Problem := 'The chat has no message to name it by.';
    Exit;
  end;
  S := SmallRequestSettings(P, Base, Model, TitleMaxTokens);
  B := nil;
  try
    B := P.NewBackend(S);
    if not B.Ready(Problem) then
    begin
      B.Free;
      S.Free;
      Exit;
    end;
  except
    on E: Exception do
    begin
      Problem := E.Message;
      B.Free;
      S.Free;
      Exit;
    end;
  end;
  Result := TAiTitleThread.Create(B, S, Prompt, ChatFile, Done);
end;

constructor TAiTitleThread.Create(ABackend: TAiBackend; ASettings: TAiSettings; const Prompt, AChatFile: string;
  Done: TNotifyEvent);
begin
  FBackend := ABackend;
  FSettings := ASettings;
  FEvents := TAiBackendEvents.Create;
  FPrompt := Prompt;
  FChatFile := AChatFile;
  FreeOnTerminate := False;
  OnTerminate := Done;
  inherited Create(False);
end;

destructor TAiTitleThread.Destroy;
begin
  inherited;
  FBackend.Free;
  FSettings.Free;
  FEvents.Free;
end;

procedure TAiTitleThread.Cancel;
begin
  Terminate;
  if FBackend <> nil then FBackend.Cancel;
end;

procedure TAiTitleThread.Execute;
var
  C: TAiConversation;
  M: TAiMessage;
begin
  C := TAiConversation.Create;
  try
    C.Add(TAiMessage.Create(arUser));
    C.Last.AddText(FPrompt);
    try
      M := FBackend.Send(C, TitleSystem, nil, FEvents);
      try
        FTitle := CleanTitle(M.Text);
      finally
        M.Free;
      end;
      if FTitle = '' then FProblem := 'The model gave no title.';
    except
      on E: EAiCancelled do
      begin
        FTitle := '';
        FProblem := 'Stopped.';
      end;
      on E: Exception do
      begin
        FTitle := '';
        FProblem := E.Message;
      end;
    end;
  finally
    C.Free;
  end;
end;

end.
