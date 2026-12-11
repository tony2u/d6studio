{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiChats;

{ What a chat keeps besides its conversation, and the chats kept on disk:
    * TAiCheckpoints: the files the assistant changed, turn by turn - each file's text before a
      turn's first change and after its last -, and the changes that cannot be put back (a form's,
      a project's). A turn is a message of the user's with all the rounds of tools it set off. A
      file is put back to what it was before a turn by the window (AiChatWin), which knows the IDE;
      this unit only keeps the texts. A change of a form or an option keeps the call that undoes it
      (UndoTool, UndoInput), which the window makes to put it back;
    * the chats on disk: %LOCALAPPDATA%\D7AiHarness\Chats\<created>.json - the conversation
      (every block as its provider sent it, so that the chat goes on where it was), the checkpoints
      and what the list of chats shows -, and index.json, that list, so that it is shown without
      reading every chat;
    * DiffTexts: two texts compared line by line, for the review of a chat's changes;
    * a chat's title: who wrote it (TAiTitleBy) and a saved chat named again (RetitleChat);
    * the list's order and choices: pinned chats (the index's pinned), a project's newest chat (LastChatOf), the
      chats an empty chat offers (PickChats), the list's groups by date (ChatAgeOf) and the chats of a clean-up
      (ChatsToDelete, DeleteChats).
  Nothing here knows the IDE. Text is UTF-8, file names are IDE strings. }

interface

uses
  Windows, SysUtils, Classes, Types, Contnrs, AiText, AiJson, AiCore;

type
  TAiCheckpoint = class
  public
    Turn: Integer;
    FileName: string;       // '' for a change that cannot be put back (Title says what it was)
    Existed: Boolean;       // the file was there before the turn's first change
    Before: string;         // its text then
    Encoding: TKitFileEncoding;  // its encoding on disk then (a file put back that is gone is written in it)
    ExistsAfter: Boolean;
    After: string;          // its text after the turn's last change
    Tool: string;
    Title: string;          // UTF-8: what the approval called the change
    { a change that is no file's: the call that undoes it - a tool (UndoTool, '' none: it cannot be put
      back here) and its input as JSON }
    UndoTool: string;
    UndoInput: string;
    function CanUndo: Boolean;
  end;

  TAiCheckpoints = class
  private
    FItems: TObjectList;
    FTurns: TStringList;    // the turns' labels (UTF-8), turn N at N - 1
    function GetItem(Index: Integer): TAiCheckpoint;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    { a new turn, labelled by the user's message (its first line) }
    procedure BeginTurn(const UserText: string);
    { the turn under way (0: none yet) }
    function Turn: Integer;
    function TurnLabel(ATurn: Integer): string;
    function Count: Integer;
    function Find(ATurn: Integer; const FileName: string): TAiCheckpoint;
    { FileName's text before a change of this turn: kept at the turn's first change only }
    procedure FileBefore(const FileName: string; Existed: Boolean; const Text: string);
    { its text after the change; a file the turn left as it found it is no change }
    procedure FileAfter(const FileName: string; Exists: Boolean; const Text: string);
    { a change of this turn that is no file's: the call that undoes it, '' when it cannot be put back }
    procedure AddOther(const Tool, Title: string; const UndoTool: string = ''; const UndoInput: string = '');
    { a change put back: its checkpoint dropped }
    procedure Remove(C: TAiCheckpoint);
    { the turns from FromTurn on dropped, with their checkpoints: a new chat goes on from before them }
    procedure Truncate(FromTurn: Integer);
    { the files changed from turn FromTurn on, in the order of their first change }
    procedure FilesFrom(FromTurn: Integer; Files: TStrings);
    { FileName's first checkpoint from turn FromTurn on (its Before), and its last (its After) }
    function FirstFrom(FromTurn: Integer; const FileName: string): TAiCheckpoint;
    function LastFrom(FromTurn: Integer; const FileName: string): TAiCheckpoint;
    { the changes that are no file's, from turn FromTurn on, in their order }
    procedure OthersFrom(FromTurn: Integer; L: TList);
    { the turns with changes, oldest first }
    procedure TurnsWithChanges(L: TList);
    { FileName's checkpoints from turn FromTurn on dropped: the file was put back }
    procedure Forget(FromTurn: Integer; const FileName: string);
    procedure WriteTo(J: TJson);
    procedure ReadFrom(J: TJson);
    property Items[Index: Integer]: TAiCheckpoint read GetItem; default;
  end;

  { a chat on disk, as the list shows it }
  TAiChatInfo = class
  public
    FileName: string;       // its full path
    Title: string;          // UTF-8
    Project: string;        // the project it was about (IDE string; '' none)
    Updated: TDateTime;
    Pinned: Boolean;        // kept at the top of the list (Pin This Chat), never deleted by a clean-up
  end;

  { the groups of the list by the day a chat was last saved: today, yesterday, the 7 days before, older }
  TAiChatAge = (caToday, caYesterday, caThisWeek, caOlder);

  { who named a chat: its first message, cut (until the model writes a title), the model, the user (Rename This
    Chat: the model's titles never replace it unasked) }
  TAiTitleBy = (tbMessage, tbModel, tbUser);

  { what a chat file holds besides the conversation and the checkpoints }
  TAiChatHeader = record
    Title: string;          // UTF-8
    TitleBy: TAiTitleBy;
    Project: string;        // IDE string
    Provider: string;
    Model: string;
    Created: TDateTime;
    AskMode: Boolean;       // the chat was left in Ask mode
  end;

{ the folder of the chats }
function ChatFolder: string;
{ a new chat's file name (not made yet) }
function NewChatFile: string;
{ the chat written to FileName, and its line in the list }
procedure SaveChat(const FileName: string; const Header: TAiChatHeader; Conversation: TAiConversation;
  Checkpoints: TAiCheckpoints);
{ the chat's file alone, as SaveChat writes it, written Updated: not in the list }
procedure WriteChat(const FileName: string; const Header: TAiChatHeader; Conversation: TAiConversation;
  Checkpoints: TAiCheckpoints; Updated: TDateTime);
{ the chat of FileName read into Conversation and Checkpoints (both emptied first) }
procedure LoadChat(const FileName: string; out Header: TAiChatHeader; Conversation: TAiConversation;
  Checkpoints: TAiCheckpoints);
{ the chat's file deleted and its line taken out of the list; DeleteChats: several, the list written once }
procedure DeleteChat(const FileName: string);
procedure DeleteChats(Files: TStrings);
{ the saved chat FileName pinned or not (the list's pinned); ChatPinned: whether it is }
procedure SetChatPinned(const FileName: string; Pinned: Boolean);
function ChatPinned(const FileName: string): Boolean;
{ the saved chat of FileName given the title Title (UTF-8) by By, in its file and its line of the list; the rest of the
  chat and its time in the list as they were. KeepUserTitle: not when the user named it. False when the file is not a
  chat that can be read, or keeps the user's title }
function RetitleChat(const FileName, Title: string; By: TAiTitleBy; KeepUserTitle: Boolean = False): Boolean;
{ the chats (TAiChatInfo, owned by L), the newest first }
procedure ListChats(L: TObjectList);
{ the file of the newest saved chat about the project Project (an IDE string, case ignored); '' none, and for '' }
function LastChatOf(const Project: string): string;
{ L (ListChats', the newest first) reduced to what an empty chat offers: the pinned chats first - of Project only when
  it is not '' -, then the newest others - of Project only, likewise - while L holds fewer than Max }
procedure PickChats(L: TObjectList; const Project: string; Max: Integer);
{ the group of a chat last saved at When, on the day of Today; its heading }
function ChatAgeOf(When, Today: TDateTime): TAiChatAge;
function ChatAgeText(Age: TAiChatAge): string;
{ the files of the chats of L (ListChats') a clean-up deletes, into Files: last saved before Before, or about a project
  that is no longer there with MissingProjects; never a pinned one nor Keep (the chat shown) }
procedure ChatsToDelete(L: TObjectList; Before: TDateTime; MissingProjects: Boolean; const Keep: string;
  Files: TStrings);

{ B holds words the user typed (a text block that is not the IDE's context the harness added) }
function IsTyped(B: TAiBlock): Boolean;
{ the words the user typed in M, UTF-8, its blocks a line apart }
function TypedText(M: TAiMessage): string;

{ the conversation as JSON and back }
function ConversationToJson(C: TAiConversation): TJson;
procedure ConversationFromJson(J: TJson; C: TAiConversation);

const
  { the kinds of DiffTexts' lines (KitDiffSame, KitDiffRemoved, KitDiffAdded); a gap between the
    parts shown is a line '...' of DiffSame }
  DiffSame = 0;
  DiffRemoved = 1;
  DiffAdded = 2;

{ Before and After (IDE strings) compared line by line into Lines (their kinds as the items'
  objects): the lines that go and come, with Context lines that stay around them (-1: all of
  them); Removed and Added count them }
procedure DiffTexts(const Before, After: string; Context: Integer; Lines: TStrings; out Removed, Added: Integer);

const
  { the lines of a change the transcript keeps at most (ChangeDiffText) }
  MaxChangeDiffLines = 400;

{ A change the transcript shows (TAiBlock.Diff), UTF-8, its lines ended by #10: the file (FileName, an IDE string) and
  the change's title (an IDE string) separated by #9, then the lines of Before against After (IDE strings) with
  Context lines around the changes, each after its mark - ' ' kept, '-' removed, '+' added, '@' a gap between the parts
  shown (its text the number of lines left out after the last, else empty). '' when nothing differs }
function ChangeDiffText(const FileName, Title, Before, After: string; Context: Integer): string;

implementation


const
  ChatFormat = 1;
  IndexName = 'index.json';
  { the values of a chat file's titleBy (none: tbMessage) }
  TitleByNames: array[TAiTitleBy] of string = ('', 'model', 'user');
  { the largest middle part compared line by line (lines before x lines after); a larger one is
    shown as replaced whole }
  MaxDiffCells = 4000000;

{ ---------------------------------------------------------------- TAiCheckpoints }

constructor TAiCheckpoints.Create;
begin
  inherited Create;
  FItems := TObjectList.Create(True);
  FTurns := TStringList.Create;
end;

destructor TAiCheckpoints.Destroy;
begin
  FTurns.Free;
  FItems.Free;
  inherited;
end;

procedure TAiCheckpoints.Clear;
begin
  FItems.Clear;
  FTurns.Clear;
end;

function TAiCheckpoints.GetItem(Index: Integer): TAiCheckpoint;
begin
  Result := TAiCheckpoint(FItems[Index]);
end;

function TAiCheckpoints.Count: Integer;
begin
  Result := FItems.Count;
end;

procedure TAiCheckpoints.BeginTurn(const UserText: string);
var
  S: string;
  P: Integer;
begin
  S := Trim(NormalizeNewLines(UserText, #10));
  P := Pos(#10, S);
  if P > 0 then S := TrimRight(Copy(S, 1, P - 1)) + ' ...';
  FTurns.Add(TruncateUtf8(S, 120));
end;

function TAiCheckpoints.Turn: Integer;
begin
  Result := FTurns.Count;
end;

function TAiCheckpoints.TurnLabel(ATurn: Integer): string;
begin
  if (ATurn >= 1) and (ATurn <= FTurns.Count) then Result := FTurns[ATurn - 1] else Result := '';
end;

{ C is a checkpoint of FileName, of turn ATurn (Exact) or from it on }
function IsFileFrom(C: TAiCheckpoint; ATurn: Integer; Exact: Boolean; const FileName: string): Boolean;
begin
  Result := ((C.Turn = ATurn) or (not Exact and (C.Turn > ATurn))) and (C.FileName <> '') and
    SameText(C.FileName, FileName);
end;

function TAiCheckpoints.Find(ATurn: Integer; const FileName: string): TAiCheckpoint;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
  begin
    Result := Items[I];
    if IsFileFrom(Result, ATurn, True, FileName) then Exit;
  end;
  Result := nil;
end;

procedure TAiCheckpoints.FileBefore(const FileName: string; Existed: Boolean; const Text: string);
var
  C: TAiCheckpoint;
begin
  if (FileName = '') or (Find(Turn, FileName) <> nil) then Exit;
  C := TAiCheckpoint.Create;
  C.Turn := Turn;
  C.FileName := FileName;
  C.Existed := Existed;
  C.Before := Text;
  C.Encoding := feAnsi;
  if Existed and FileExists(FileName) then
    try
      ReadTextFile(FileName, C.Encoding);
    except
      C.Encoding := feAnsi;
    end;
  C.ExistsAfter := Existed;
  C.After := Text;
  FItems.Add(C);
end;

procedure TAiCheckpoints.FileAfter(const FileName: string; Exists: Boolean; const Text: string);
var
  C: TAiCheckpoint;
begin
  C := Find(Turn, FileName);
  if C = nil then Exit;
  C.ExistsAfter := Exists;
  C.After := Text;
  if (C.Existed = Exists) and (not Exists or (C.Before = Text)) then FItems.Remove(C);
end;

procedure TAiCheckpoints.AddOther(const Tool, Title, UndoTool, UndoInput: string);
var
  C: TAiCheckpoint;
begin
  C := TAiCheckpoint.Create;
  C.Turn := Turn;
  C.Tool := Tool;
  C.Title := Title;
  C.UndoTool := UndoTool;
  C.UndoInput := UndoInput;
  FItems.Add(C);
end;

procedure TAiCheckpoints.Remove(C: TAiCheckpoint);
begin
  FItems.Remove(C);
end;

procedure TAiCheckpoints.Truncate(FromTurn: Integer);
var
  I: Integer;
begin
  for I := Count - 1 downto 0 do
    if Items[I].Turn >= FromTurn then FItems.Delete(I);
  while FTurns.Count >= FromTurn do FTurns.Delete(FTurns.Count - 1);
end;

function TAiCheckpoint.CanUndo: Boolean;
begin
  Result := (FileName = '') and (UndoTool <> '');
end;

procedure TAiCheckpoints.FilesFrom(FromTurn: Integer; Files: TStrings);
var
  I, J: Integer;
  Found: Boolean;
begin
  Files.Clear;
  for I := 0 to Count - 1 do
    if (Items[I].Turn >= FromTurn) and (Items[I].FileName <> '') then
    begin
      Found := False;
      for J := 0 to Files.Count - 1 do
        if SameText(Files[J], Items[I].FileName) then Found := True;
      if not Found then Files.Add(Items[I].FileName);
    end;
end;

function TAiCheckpoints.FirstFrom(FromTurn: Integer; const FileName: string): TAiCheckpoint;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
  begin
    Result := Items[I];
    if IsFileFrom(Result, FromTurn, False, FileName) then Exit;
  end;
  Result := nil;
end;

function TAiCheckpoints.LastFrom(FromTurn: Integer; const FileName: string): TAiCheckpoint;
var
  I: Integer;
begin
  for I := Count - 1 downto 0 do
  begin
    Result := Items[I];
    if IsFileFrom(Result, FromTurn, False, FileName) then Exit;
  end;
  Result := nil;
end;

procedure TAiCheckpoints.OthersFrom(FromTurn: Integer; L: TList);
var
  I: Integer;
begin
  L.Clear;
  for I := 0 to Count - 1 do
    if (Items[I].Turn >= FromTurn) and (Items[I].FileName = '') then L.Add(Items[I]);
end;

procedure TAiCheckpoints.TurnsWithChanges(L: TList);
var
  I: Integer;
begin
  L.Clear;
  for I := 0 to Count - 1 do
    if L.IndexOf(Pointer(Items[I].Turn)) < 0 then L.Add(Pointer(Items[I].Turn));
end;

procedure TAiCheckpoints.Forget(FromTurn: Integer; const FileName: string);
var
  I: Integer;
begin
  for I := Count - 1 downto 0 do
    if IsFileFrom(Items[I], FromTurn, False, FileName) then FItems.Delete(I);
end;

procedure TAiCheckpoints.WriteTo(J: TJson);
var
  A, O: TJson;
  I: Integer;
  C: TAiCheckpoint;
begin
  A := J.PutArray('turns');
  for I := 0 to FTurns.Count - 1 do A.AddString(FTurns[I]);
  A := J.PutArray('checkpoints');
  for I := 0 to Count - 1 do
  begin
    C := Items[I];
    O := A.AddObject;
    O.PutInt('turn', C.Turn);
    if C.FileName <> '' then
    begin
      O.PutStr('file', IdeToUtf8(C.FileName));
      O.PutBool('existed', C.Existed);
      O.PutStr('before', C.Before);
      if C.Encoding <> feAnsi then O.PutInt('encoding', Ord(C.Encoding));
      O.PutBool('existsAfter', C.ExistsAfter);
      O.PutStr('after', C.After);
    end;
    if C.Tool <> '' then O.PutStr('tool', C.Tool);
    if C.Title <> '' then O.PutStr('title', C.Title);
    if C.UndoTool <> '' then
    begin
      O.PutStr('undoTool', C.UndoTool);
      O.PutStr('undoInput', C.UndoInput);
    end;
  end;
end;

procedure TAiCheckpoints.ReadFrom(J: TJson);
var
  A, O: TJson;
  I, K: Integer;
  C: TAiCheckpoint;
begin
  Clear;
  A := J.Arr('turns');
  if A <> nil then
    for I := 0 to A.Count - 1 do FTurns.Add(A.Item(I).AsString);
  A := J.Arr('checkpoints');
  if A = nil then Exit;
  for I := 0 to A.Count - 1 do
  begin
    O := A.Item(I);
    if not O.IsObject then Continue;
    C := TAiCheckpoint.Create;
    C.Turn := O.Int('turn', 0);
    C.FileName := Utf8ToIde(O.Str('file'));
    C.Existed := O.Bool('existed', True);
    C.Before := O.Str('before');
    K := O.Int('encoding', 0);
    if (K >= Ord(Low(TKitFileEncoding))) and (K <= Ord(High(TKitFileEncoding))) then C.Encoding := TKitFileEncoding(K);
    C.ExistsAfter := O.Bool('existsAfter', True);
    C.After := O.Str('after');
    C.Tool := O.Str('tool');
    C.Title := O.Str('title');
    C.UndoTool := O.Str('undoTool');
    C.UndoInput := O.Str('undoInput');
    FItems.Add(C);
  end;
end;

{ ---------------------------------------------------------------- the conversation as JSON }

const
  BlockKindNames: array[TAiBlockKind] of string = ('text', 'reasoning', 'tool_call', 'tool_result', 'summary',
    'other', 'image', 'server_call', 'server_result');

function BlockKindOf(const S: string): TAiBlockKind;
var
  K: TAiBlockKind;
begin
  Result := abOther;
  for K := Low(TAiBlockKind) to High(TAiBlockKind) do
    if BlockKindNames[K] = S then Result := K;
end;

function ConversationToJson(C: TAiConversation): TJson;
var
  I, K: Integer;
  M: TAiMessage;
  B: TAiBlock;
  O, U, Bs, BO: TJson;
begin
  Result := TJson.NewArray;
  for I := 0 to C.Count - 1 do
  begin
    M := C[I];
    O := Result.AddObject;
    if M.Role = arUser then O.PutStr('role', 'user') else O.PutStr('role', 'assistant');
    if M.Model <> '' then O.PutStr('model', M.Model);
    if M.StopReason <> asNone then O.PutStr('stop', StopReasonText(M.StopReason));
    if M.StopDetail <> '' then O.PutStr('stopDetail', M.StopDetail);
    if M.ContextTokens <> 0 then O.PutInt('context', M.ContextTokens);
    if M.Role = arAssistant then
    begin
      U := O.PutObject('usage');
      U.PutInt('in', M.Usage.InputTokens);
      U.PutInt('out', M.Usage.OutputTokens);
      U.PutInt('cacheRead', M.Usage.CacheReadTokens);
      U.PutInt('cacheWrite', M.Usage.CacheWriteTokens);
      U.PutInt('costMicro', Round(M.Usage.Cost * 1000000));
      if M.Usage.WebSearches <> 0 then U.PutInt('searches', M.Usage.WebSearches);
      if M.Turn.Seconds > 0 then
      begin
        U := O.PutObject('turn');
        U.PutInt('seconds', M.Turn.Seconds);
        U.PutInt('in', M.Turn.InTokens);
        U.PutInt('cached', M.Turn.CachedTokens);
        U.PutInt('out', M.Turn.OutTokens);
        U.PutInt('costMicro', Round(M.Turn.Cost * 1000000));
      end;
    end;
    Bs := O.PutArray('blocks');
    for K := 0 to M.Count - 1 do
    begin
      B := M[K];
      BO := Bs.AddObject;
      BO.PutStr('kind', BlockKindNames[B.Kind]);
      if B.Text <> '' then BO.PutStr('text', B.Text);
      if B.Id <> '' then BO.PutStr('id', B.Id);
      if B.Name <> '' then BO.PutStr('name', B.Name);
      if B.Input <> nil then BO.Put('input', B.Input.Clone);
      if B.InputText <> '' then BO.PutStr('inputText', B.InputText);
      if B.IsError then BO.PutBool('error', True);
      if B.Native <> nil then
      begin
        BO.Put('native', B.Native.Clone);
        BO.PutStr('nativeOwner', B.NativeOwner);
      end;
      if B.Summary <> '' then BO.PutStr('summary', B.Summary);
      if B.Diff <> '' then BO.PutStr('diff', B.Diff);
      if B.IsContext then BO.PutBool('context', True);
    end;
  end;
end;

procedure ConversationFromJson(J: TJson; C: TAiConversation);
var
  I, K: Integer;
  M: TAiMessage;
  B: TAiBlock;
  O, U, Bs, BO, V: TJson;
  R: TAiStopReason;
  S: string;
begin
  C.Clear;
  if (J = nil) or not J.IsArray then Exit;
  for I := 0 to J.Count - 1 do
  begin
    O := J.Item(I);
    if not O.IsObject then Continue;
    if O.Str('role') = 'assistant' then M := TAiMessage.Create(arAssistant) else M := TAiMessage.Create(arUser);
    C.Add(M);
    M.Model := O.Str('model');
    S := O.Str('stop');
    for R := Low(TAiStopReason) to High(TAiStopReason) do
      if StopReasonText(R) = S then M.StopReason := R;
    M.StopDetail := O.Str('stopDetail');
    M.ContextTokens := JsonInt64(O, 'context');
    U := O.Obj('usage');
    if U <> nil then
    begin
      M.Usage.InputTokens := JsonInt64(U, 'in');
      M.Usage.OutputTokens := JsonInt64(U, 'out');
      M.Usage.CacheReadTokens := JsonInt64(U, 'cacheRead');
      M.Usage.CacheWriteTokens := JsonInt64(U, 'cacheWrite');
      M.Usage.Cost := JsonInt64(U, 'costMicro') / 1000000;
      M.Usage.WebSearches := JsonInt64(U, 'searches');
    end;
    U := O.Obj('turn');
    if U <> nil then
    begin
      M.Turn.Seconds := U.Int('seconds', 0);
      M.Turn.InTokens := JsonInt64(U, 'in');
      M.Turn.CachedTokens := JsonInt64(U, 'cached');
      M.Turn.OutTokens := JsonInt64(U, 'out');
      M.Turn.Cost := JsonInt64(U, 'costMicro') / 1000000;
    end;
    Bs := O.Arr('blocks');
    if Bs = nil then Continue;
    for K := 0 to Bs.Count - 1 do
    begin
      BO := Bs.Item(K);
      if not BO.IsObject then Continue;
      B := TAiBlock.Create(BlockKindOf(BO.Str('kind')));
      M.Add(B);
      B.Text := BO.Str('text');
      B.Id := BO.Str('id');
      B.Name := BO.Str('name');
      V := BO.Get('input');
      if (V <> nil) and V.IsObject then B.Input := V.Clone;
      B.InputText := BO.Str('inputText');
      B.IsError := BO.Bool('error', False);
      V := BO.Get('native');
      if (V <> nil) and not V.IsNull then
      begin
        B.Native := V.Clone;
        B.NativeOwner := BO.Str('nativeOwner');
      end;
      B.Summary := BO.Str('summary');
      B.Diff := BO.Str('diff');
      B.IsContext := BO.Bool('context', False);
    end;
    { what a backend serialized before is not kept: a message read back is serialized anew }
    M.Cache := '';
    M.CacheOwner := '';
  end;
end;

{ ---------------------------------------------------------------- the chats on disk }

function ChatFolder: string;
begin
  Result := HarnessDataFolder + 'Chats\';
end;

function NewChatFile: string;
var
  Base: string;
  N: Integer;
begin
  Base := ChatFolder + FormatDateTime('yyyymmdd"-"hhnnss', Now);
  Result := Base + '.json';
  N := 2;
  while FileExists(Result) do
  begin
    Result := Base + '-' + IntToStr(N) + '.json';
    Inc(N);
  end;
end;

function DateText(D: TDateTime): string;
begin
  Result := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', D);
end;

function DateOf(const S: string): TDateTime;
var
  Y, Mo, D, H, Mi, Se: Integer;
begin
  Result := 0;
  if Length(S) < 19 then Exit;
  Y := StrToIntDef(Copy(S, 1, 4), 0);
  Mo := StrToIntDef(Copy(S, 6, 2), 0);
  D := StrToIntDef(Copy(S, 9, 2), 0);
  H := StrToIntDef(Copy(S, 12, 2), 0);
  Mi := StrToIntDef(Copy(S, 15, 2), 0);
  Se := StrToIntDef(Copy(S, 18, 2), 0);
  try
    Result := EncodeDate(Y, Mo, D) + EncodeTime(H, Mi, Se, 0);
  except
    Result := 0;
  end;
end;

function ReadJsonFile(const FileName: string): TJson;
begin
  Result := nil;
  if FileExists(FileName) then
    try
      Result := TJson.TryParse(ReadFileBytes(FileName));
    except
      Result := nil;
    end;
end;

{ the list of chats: index.json read (an empty array when there is none) }
function ReadIndex: TJson;
var
  J: TJson;
begin
  { Delphi 6 sees no result on every path (W1035); RAD Studio sees it is never read so (H2077) }
  {$IFNDEF UNICODE}
  Result := nil;
  {$ENDIF}
  J := ReadJsonFile(ChatFolder + IndexName);
  try
    if (J <> nil) and J.IsObject and (J.Arr('chats') <> nil) then
    begin
      Result := J.Arr('chats').Clone;
      Exit;
    end;
  finally
    J.Free;
  end;
  Result := TJson.NewArray;
end;

procedure WriteIndex(Chats: TJson);
var
  J: TJson;
begin
  J := TJson.NewObject;
  try
    J.PutInt('format', ChatFormat);
    J.Put('chats', Chats.Clone);
    ForceDirectories(ChatFolder);
    WriteFileBytes(ChatFolder + IndexName, J.ToJson);
  finally
    J.Free;
  end;
end;

function IndexOfChat(Chats: TJson; const Name: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to Chats.Count - 1 do
    if SameText(Chats.Item(I).Str('file'), Name) then
    begin
      Result := I;
      Exit;
    end;
end;

procedure SaveChat(const FileName: string; const Header: TAiChatHeader; Conversation: TAiConversation;
  Checkpoints: TAiCheckpoints);
var
  Chats, E: TJson;
  Updated: TDateTime;
  I: Integer;
  Name: string;
begin
  Updated := Now;
  WriteChat(FileName, Header, Conversation, Checkpoints, Updated);
  { its line in the list, the newest first }
  Name := ExtractFileName(FileName);
  Chats := ReadIndex;
  try
    I := IndexOfChat(Chats, Name);
    if I >= 0 then
    begin
      E := Chats.Item(I);
      E.PutStr('title', Header.Title);
      E.PutStr('project', IdeToUtf8(Header.Project));
      E.PutStr('updated', DateText(Updated));
    end
    else
    begin
      E := Chats.AddObject;
      E.PutStr('file', Name);
      E.PutStr('title', Header.Title);
      E.PutStr('project', IdeToUtf8(Header.Project));
      E.PutStr('updated', DateText(Updated));
    end;
    WriteIndex(Chats);
  finally
    Chats.Free;
  end;
end;

procedure WriteChat(const FileName: string; const Header: TAiChatHeader; Conversation: TAiConversation;
  Checkpoints: TAiCheckpoints; Updated: TDateTime);
var
  J: TJson;
begin
  J := TJson.NewObject;
  try
    J.PutInt('format', ChatFormat);
    J.PutStr('title', Header.Title);
    if Header.TitleBy <> tbMessage then J.PutStr('titleBy', TitleByNames[Header.TitleBy]);
    J.PutStr('project', IdeToUtf8(Header.Project));
    J.PutStr('provider', Header.Provider);
    J.PutStr('model', Header.Model);
    J.PutStr('created', DateText(Header.Created));
    if Header.AskMode then J.PutBool('askMode', True);
    J.PutStr('updated', DateText(Updated));
    J.Put('messages', ConversationToJson(Conversation));
    Checkpoints.WriteTo(J);
    ForceDirectories(ExtractFilePath(FileName));
    WriteFileBytes(FileName, J.ToJson);
  finally
    J.Free;
  end;
end;

function TitleByOf(const Name: string): TAiTitleBy;
var
  B: TAiTitleBy;
begin
  Result := tbMessage;
  for B := Succ(Low(TAiTitleBy)) to High(TAiTitleBy) do
    if Name = TitleByNames[B] then Result := B;
end;

procedure LoadChat(const FileName: string; out Header: TAiChatHeader; Conversation: TAiConversation;
  Checkpoints: TAiCheckpoints);
var
  J: TJson;
begin
  J := ReadJsonFile(FileName);
  if (J = nil) or not J.IsObject then
  begin
    J.Free;
    raise Exception.CreateFmt('The chat %s cannot be read.', [FileName]);
  end;
  try
    if J.Int('format', 0) <> ChatFormat then
      raise Exception.CreateFmt('The chat %s is of another format.', [FileName]);
    Header.Title := J.Str('title');
    Header.TitleBy := TitleByOf(J.Str('titleBy'));
    Header.Project := Utf8ToIde(J.Str('project'));
    Header.Provider := J.Str('provider');
    Header.Model := J.Str('model');
    Header.Created := DateOf(J.Str('created'));
    Header.AskMode := J.Bool('askMode', False);
    ConversationFromJson(J.Arr('messages'), Conversation);
    Checkpoints.ReadFrom(J);
  finally
    J.Free;
  end;
end;

procedure DeleteChat(const FileName: string);
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    L.Add(FileName);
    DeleteChats(L);
  finally
    L.Free;
  end;
end;

procedure DeleteChats(Files: TStrings);
var
  Chats, Kept: TJson;
  Names: TStringList;
  I: Integer;
begin
  Names := TStringList.Create;
  try
    Names.Sorted := True;
    Names.CaseSensitive := False;
    for I := 0 to Files.Count - 1 do
    begin
      if FileExists(Files[I]) then DeleteFile(Files[I]);
      Names.Add(ExtractFileName(Files[I]));
    end;
    Chats := ReadIndex;
    try
      { the array made again without them }
      Kept := TJson.NewArray;
      try
        for I := 0 to Chats.Count - 1 do
          if Names.IndexOf(Chats.Item(I).Str('file')) < 0 then Kept.Add(Chats.Item(I).Clone);
        if Kept.Count < Chats.Count then WriteIndex(Kept);
      finally
        Kept.Free;
      end;
    finally
      Chats.Free;
    end;
  finally
    Names.Free;
  end;
end;

procedure SetChatPinned(const FileName: string; Pinned: Boolean);
var
  Chats: TJson;
  I: Integer;
begin
  Chats := ReadIndex;
  try
    I := IndexOfChat(Chats, ExtractFileName(FileName));
    if I < 0 then Exit;
    if Pinned then Chats.Item(I).PutBool('pinned', True) else Chats.Item(I).Remove('pinned');
    WriteIndex(Chats);
  finally
    Chats.Free;
  end;
end;

function ChatPinned(const FileName: string): Boolean;
var
  Chats: TJson;
  I: Integer;
begin
  Chats := ReadIndex;
  try
    I := IndexOfChat(Chats, ExtractFileName(FileName));
    Result := (I >= 0) and Chats.Item(I).Bool('pinned', False);
  finally
    Chats.Free;
  end;
end;

function RetitleChat(const FileName, Title: string; By: TAiTitleBy; KeepUserTitle: Boolean): Boolean;
var
  J, Chats: TJson;
  I: Integer;
begin
  Result := False;
  J := ReadJsonFile(FileName);
  try
    if (J = nil) or not J.IsObject or (J.Int('format', 0) <> ChatFormat) then Exit;
    if KeepUserTitle and (TitleByOf(J.Str('titleBy')) = tbUser) then Exit;
    J.PutStr('title', Title);
    if By = tbMessage then J.Remove('titleBy') else J.PutStr('titleBy', TitleByNames[By]);
    WriteFileBytes(FileName, J.ToJson);
  finally
    J.Free;
  end;
  Chats := ReadIndex;
  try
    I := IndexOfChat(Chats, ExtractFileName(FileName));
    if I >= 0 then
    begin
      Chats.Item(I).PutStr('title', Title);
      WriteIndex(Chats);
    end;
  finally
    Chats.Free;
  end;
  Result := True;
end;

function IsTyped(B: TAiBlock): Boolean;
begin
  Result := (B.Kind = abText) and not B.IsContext;
end;

function TypedText(M: TAiMessage): string;
var
  K: Integer;
begin
  Result := '';
  for K := 0 to M.Count - 1 do
    if IsTyped(M[K]) then
    begin
      if Result <> '' then Result := Result + #10;
      Result := Result + M[K].Text;
    end;
end;

function CompareChats(A, B: Pointer): Integer;
begin
  if TAiChatInfo(A).Updated > TAiChatInfo(B).Updated then Result := -1
  else if TAiChatInfo(A).Updated < TAiChatInfo(B).Updated then Result := 1
  else Result := 0;
end;

procedure ListChats(L: TObjectList);
var
  Chats, E: TJson;
  I: Integer;
  Info: TAiChatInfo;
  F: string;
begin
  L.Clear;
  Chats := ReadIndex;
  try
    for I := 0 to Chats.Count - 1 do
    begin
      E := Chats.Item(I);
      if not E.IsObject then Continue;
      F := ChatFolder + E.Str('file');
      { a chat deleted outside the harness is not listed }
      if (E.Str('file') = '') or not FileExists(F) then Continue;
      Info := TAiChatInfo.Create;
      Info.FileName := F;
      Info.Title := E.Str('title');
      Info.Project := Utf8ToIde(E.Str('project'));
      Info.Updated := DateOf(E.Str('updated'));
      Info.Pinned := E.Bool('pinned', False);
      L.Add(Info);
    end;
  finally
    Chats.Free;
  end;
  L.Sort(CompareChats);
end;

{ ---------------------------------------------------------------- DiffTexts }

procedure DiffTexts(const Before, After: string; Context: Integer; Lines: TStrings; out Removed, Added: Integer);
var
  B, A, Kinds: TStringList;
  Head, Tail, NB, NA, I, J, W: Integer;
  L: array of array of Integer;   // L[I][J]: the longest common lines of B's middle from I and A's from J
  Show: array of Boolean;

  procedure Put(const S: string; Kind: Integer);
  begin
    Kinds.AddObject(S, TObject(Kind));
  end;

begin
  Removed := 0;
  Added := 0;
  B := TStringList.Create;
  A := TStringList.Create;
  Kinds := TStringList.Create;
  try
    B.Text := NormalizeNewLines(Before, #13#10);
    A.Text := NormalizeNewLines(After, #13#10);
    Head := 0;
    while (Head < B.Count) and (Head < A.Count) and (B[Head] = A[Head]) do Inc(Head);
    Tail := 0;
    while (Tail < B.Count - Head) and (Tail < A.Count - Head) and (B[B.Count - 1 - Tail] = A[A.Count - 1 - Tail]) do
      Inc(Tail);
    for I := 0 to Head - 1 do Put(B[I], DiffSame);
    NB := B.Count - Head - Tail;
    NA := A.Count - Head - Tail;
    if (NB > 0) and (NA > 0) and (Int64(NB + 1) * (NA + 1) <= MaxDiffCells) then
    begin
      { the longest common subsequence of the middles, then walked from its start }
      SetLength(L, NB + 1, NA + 1);
      for I := NB - 1 downto 0 do
        for J := NA - 1 downto 0 do
          if B[Head + I] = A[Head + J] then L[I][J] := L[I + 1][J + 1] + 1
          else if L[I + 1][J] >= L[I][J + 1] then L[I][J] := L[I + 1][J]
          else L[I][J] := L[I][J + 1];
      I := 0;
      J := 0;
      while (I < NB) or (J < NA) do
        if (I < NB) and (J < NA) and (B[Head + I] = A[Head + J]) then
        begin
          Put(B[Head + I], DiffSame);
          Inc(I);
          Inc(J);
        end
        else if (J >= NA) or ((I < NB) and (L[I + 1][J] >= L[I][J + 1])) then
        begin
          Put(B[Head + I], DiffRemoved);
          Inc(I);
        end
        else
        begin
          Put(A[Head + J], DiffAdded);
          Inc(J);
        end;
    end
    else
    begin
      for I := Head to B.Count - 1 - Tail do Put(B[I], DiffRemoved);
      for I := Head to A.Count - 1 - Tail do Put(A[I], DiffAdded);
    end;
    for I := B.Count - Tail to B.Count - 1 do Put(B[I], DiffSame);
    for I := 0 to Kinds.Count - 1 do
      case Integer(Kinds.Objects[I]) of
        DiffRemoved: Inc(Removed);
        DiffAdded: Inc(Added);
      end;
    { the lines shown: all of them, or the changes with Context lines around them, a gap '...' between }
    SetLength(Show, Kinds.Count);
    for I := 0 to Kinds.Count - 1 do
      if Context < 0 then Show[I] := True
      else if Integer(Kinds.Objects[I]) <> DiffSame then
        for W := I - Context to I + Context do
          if (W >= 0) and (W < Kinds.Count) then Show[W] := True;
    Lines.BeginUpdate;
    try
      Lines.Clear;
      for I := 0 to Kinds.Count - 1 do
        if Show[I] then Lines.AddObject(Kinds[I], Kinds.Objects[I])
        else if (I = 0) or Show[I - 1] then Lines.AddObject('...', TObject(DiffSame));
    finally
      Lines.EndUpdate;
    end;
  finally
    Kinds.Free;
    A.Free;
    B.Free;
  end;
end;

function ChangeDiffText(const FileName, Title, Before, After: string; Context: Integer): string;
const
  Marks: array[DiffSame..DiffAdded] of Char = (' ', '-', '+');
var
  L: TStringList;
  Removed, Added, I, Kind: Integer;
begin
  Result := '';
  L := TStringList.Create;
  try
    DiffTexts(Before, After, Context, L, Removed, Added);
    if Removed + Added = 0 then Exit;
    Result := IdeToUtf8(FileName) + #9 + IdeToUtf8(Title) + #10;
    for I := 0 to L.Count - 1 do
    begin
      if I = MaxChangeDiffLines then
      begin
        Result := Result + '@' + IntToStr(L.Count - I) + #10;
        Break;
      end;
      Kind := Integer(L.Objects[I]);
      { DiffTexts' gap between the parts it shows }
      if (Kind = DiffSame) and (L[I] = '...') and (Context >= 0) then Result := Result + '@'#10
      else Result := Result + Marks[Kind] + IdeToUtf8(L[I]) + #10;
    end;
  finally
    L.Free;
  end;
end;

function LastChatOf(const Project: string): string;
var
  L: TObjectList;
  I: Integer;
begin
  Result := '';
  if Project = '' then Exit;
  L := TObjectList.Create(True);
  try
    ListChats(L);
    for I := 0 to L.Count - 1 do
      if SameText(TAiChatInfo(L[I]).Project, Project) then
      begin
        Result := TAiChatInfo(L[I]).FileName;
        Break;
      end;
  finally
    L.Free;
  end;
end;

procedure PickChats(L: TObjectList; const Project: string; Max: Integer);
var
  Pinned, Others: TList;
  I: Integer;
  Info: TAiChatInfo;
begin
  Pinned := TList.Create;
  Others := TList.Create;
  try
    L.OwnsObjects := False;
    try
      for I := 0 to L.Count - 1 do
      begin
        Info := TAiChatInfo(L[I]);
        if (Project <> '') and not SameText(Info.Project, Project) then Info.Free
        else if Info.Pinned then Pinned.Add(Info)
        else Others.Add(Info);
      end;
      L.Clear;
      for I := 0 to Pinned.Count - 1 do L.Add(Pinned[I]);
      for I := 0 to Others.Count - 1 do
        if L.Count < Max then L.Add(Others[I]) else TObject(Others[I]).Free;
    finally
      L.OwnsObjects := True;
    end;
  finally
    Others.Free;
    Pinned.Free;
  end;
end;

function ChatAgeOf(When, Today: TDateTime): TAiChatAge;
var
  Days: Integer;
begin
  Days := Trunc(Today) - Trunc(When);
  if Days <= 0 then Result := caToday
  else if Days = 1 then Result := caYesterday
  else if Days < 7 then Result := caThisWeek
  else Result := caOlder;
end;

function ChatAgeText(Age: TAiChatAge): string;
const
  Texts: array[TAiChatAge] of string = ('Today', 'Yesterday', 'This week', 'Older');
begin
  Result := Texts[Age];
end;

procedure ChatsToDelete(L: TObjectList; Before: TDateTime; MissingProjects: Boolean; const Keep: string;
  Files: TStrings);
var
  I: Integer;
  Info: TAiChatInfo;
begin
  Files.Clear;
  for I := 0 to L.Count - 1 do
  begin
    Info := TAiChatInfo(L[I]);
    if Info.Pinned or SameText(Info.FileName, Keep) then Continue;
    if (Info.Updated < Before) or (MissingProjects and (Info.Project <> '') and not FileExists(Info.Project)) then
      Files.Add(Info.FileName);
  end;
end;

end.
