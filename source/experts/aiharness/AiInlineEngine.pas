{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit AiInlineEngine;

{ Inline completion in a code editor, as Visual Studio Code's inline suggestions, the same in every IDE: the engine
  decides, an editor bridge (TInlineBridge, AiEditorBridges: D6 Studio's, Delphi 6's, RAD Studio's) reports the
  editor's events and does what the engine asks of the editor.
  - When it asks: after a pause in the typing (at once after Enter, and on Alt+\), with the caret at the end of a line of
    Pascal code or before closing characters only, nothing selected; a request carries the 150 lines before the caret
    and the 40 after it, and what else the bridge knows of the caret (Context); the provider (AiInline's) answers.
  - What it shows: the answer laid out as the code around the caret - before closing characters its first line alone,
    without what repeats them; else one that begins a statement of its own on a line of its own, its lines at the
    code's indentation -, its first line at the caret, the others under it (the bridge draws them its way). An answer
    may come in parts, shown as they come.
  - Its keys: Tab puts it in, Ctrl+Right its next word, Esc takes it away, Alt+] and Alt+[ show the next and the
    previous one for the place - another asked for after the last, the ones shown named so that it differs.
  - The suggestions shown are kept: typing what one goes on with, deleting what was typed or putting a word of it in
    shows the rest at once, with no request; typing what the answer coming goes on with keeps it coming. }

interface

{$I ..\kit\KitCompiler.inc}

uses
  Windows, SysUtils, Classes, ExtCtrls;

type
  { what asks a model for a suggestion (AiInline's provider; the self-test's) }
  IInlineProvider = interface
    ['{B8BCF90A-BDA4-401E-BC7F-4CA9B9332038}']
    { the text to put in at the caret of FileName, Before and After the code before and after the caret (lines of it),
      Context what else is known of it (Pascal text with comments that say where each part comes from; '' none), Avoid
      the suggestions already shown there, which this one must differ from (nil: none; valid during the call only);
      answered later - from the main thread - by TInlineEngine.Answer with the same Request; it must not block }
    procedure CompletionRequested(const FileName, Before, After, Context: string; Avoid: TStrings; Request: Integer);
    { request Request is not wanted any more }
    procedure CompletionCancelled(Request: Integer);
  end;

  TInlineEngine = class;

  { an IDE's code editor - the one of the file shown - as the engine sees it. Lines are 1-based, a character's index in
    its line 0-based (past the line's end in an editor's virtual space); the caret is the editor's one caret. The
    bridge tells the engine of the editor's events (Changed, Typed, Placed, KeyDown, Trigger) while it is started }
  TInlineBridge = class
  private
    FEngine: TInlineEngine;
  public
    { the editor's events go to AEngine from now on / no longer }
    procedure Start(AEngine: TInlineEngine); virtual;
    procedure Stop; virtual;
    { the editor shown, when it may be completed inline now: its file; False none }
    function Current(out FileName: string): Boolean; virtual; abstract;
    procedure Caret(out Line, Ch: Integer); virtual; abstract;
    { text is selected (or the editor has carets more than one) }
    function Selected: Boolean; virtual; abstract;
    function LineCount: Integer; virtual; abstract;
    { line Line without its line break ('' past the end) }
    function LineText(Line: Integer): string; virtual; abstract;
    { Text put in at the caret, the caret after it, one undo step; the editor's events tell the engine of it }
    procedure Insert(const Text: string); virtual; abstract;
    { Text shown at the caret, line Line, character Ch - its first line inside the line, the others under it; ''
      takes it away }
    procedure ShowGhost(Line, Ch: Integer; const Text: string); virtual; abstract;
    { where a new line after line Line goes (the caret at Ch), and the last word of its code in lower case, or its
      last character when that is no word's ('' none): by default its indentation, one Block indent more after a
      word that opens a block - on a blank line the caret's place }
    function NewLineIndent(Line, Ch: Integer; out Last: string): Integer; virtual;
    { the tab width a suggestion's tabs are laid out with, the editor's line break }
    function TabWidth: Integer; virtual;
    function Eol: string; virtual;
    { what a request at the caret (Line, Ch) is told besides the lines First .. Last ('' none) }
    function Context(Line, Ch, First, Last: Integer): string; virtual;
    property Engine: TInlineEngine read FEngine;
  end;

  { a suggestion shown before: Full the text of its line up to its caret and the suggestion, Rest what followed the
    caret on that line }
  TInlineCacheEntry = record
    Line: Integer;
    Full, Rest: string;
  end;

  TInlineEngine = class
  private
    FBridge: TInlineBridge;
    FProvider: IInlineProvider;
    FTimer: TTimer;
    FNextId: Integer;
    FRequest: Integer;        // the request asked (0: none; -1: the test channel's answer)
    FFile: string;
    FLine, FCh: Integer;      // the place it is asked for and shown at: the caret's
    FHead: string;            // ... the caret's line up to it (spaces up to it in virtual space)
    FAskLine, FAskCh: Integer;   // the place it was asked at, and what followed the caret there
    FAskRest: string;
    FTyped: string;           // what was typed of the answer coming since it was asked
    FText: string;            // the suggestion shown ('' none)
    FGhost: Boolean;          // ... the bridge shows one
    FAlts: TStringList;       // the suggestions received for the place, in order; FAlt the one shown (-1: none)
    FAlt: Integer;
    FMore: Boolean;           // the request asks for another one than FAlts
    FCache: array of TInlineCacheEntry;   // newest first
    FRecheck: Boolean;        // the text changed: the cache looked at once the caret is placed
    FEditAsking: Boolean;     // the text changed while an answer comes: typed through or not, once the caret is placed
    FEnterAsking: Boolean;    // ... with a line break
    FAccepting: Boolean;      // a part of the suggestion goes in (Accept)
    FTrail: string;           // what it did last, for the self-test
    procedure Note(const S: string);
    procedure TimerTick(Sender: TObject);
    function Allowed(Line, Ch: Integer): Boolean;
    function Fits(Line, Ch: Integer): Boolean;
    function AtPlace: Boolean;
    function RestOfLine(Line, Ch: Integer): string;
    function HeadOf(Line, Ch: Integer): string;
    procedure Place(Line, Ch: Integer);
    procedure Show(const Text: string);
    procedure Ask(Request: Integer);
    procedure Request(More: Boolean);
    function TypedThrough: Boolean;
    procedure Accept(const Part: string);
    procedure Cycle(Delta: Integer);
    procedure AddToCache(const Text: string);
    function FromCache: Boolean;
    function Layout(const Text: string): string;
  public
    { the engine of ABridge's editor (owned, started) asking AProvider }
    constructor Create(ABridge: TInlineBridge; const AProvider: IInlineProvider);
    destructor Destroy; override;
    { the editor's events: its text changed (Inserted: text went in or out), a character typed (Enter: a line break),
      the caret or the text placed after a change of either (Changed: the text changed with it); a key - True: taken
      (Tab, Esc, Ctrl+Right, Alt+], Alt+[ while a suggestion is shown at the caret) }
    procedure Changed(Inserted: Boolean);
    procedure Typed(Enter: Boolean);
    procedure Placed(TextChanged: Boolean);
    function KeyDown(Key: Word; Shift: TShiftState): Boolean;
    { asked at the caret now (Alt+\) }
    procedure Trigger;
    { the provider's answer to request Request (its lines CR LF or #10 apart; '' none); Final: the whole of it }
    procedure Answer(Request: Integer; const Text: string; Final: Boolean);
    { Text shown at the caret as a whole answer would be (the test channel) }
    procedure ShowAnswer(const Text: string);
    { the suggestion, the pause and the request gone; AskAgain: a new pause begins }
    procedure Clear(AskAgain: Boolean);
    { the suggestion shown, as it would go in ('' none); a request runs }
    function Shown: string;
    function Working: Boolean;
    property Bridge: TInlineBridge read FBridge;
    property Provider: IInlineProvider read FProvider;
    property Trail: string read FTrail write FTrail;
  end;

{ the helpers of the layout, which the bridges share: a word's character; the leading spaces of a line; S with spaces
  up to N characters; S's lines into L (an empty first line when S begins with a line break); the last word of a
  line's code (a // comment left out) in lower case, or its last character when that is no word's ('' none); a line
  that ends with it opens a block; the IDE's Block indent (2 when it gives none); the editor's right margin (0: none) }
function IsWordChar(C: Char): Boolean;
function IndentOf(const S: string): string;
function PadTo(const S: string; N: Integer): string;
procedure SplitText(const S: string; L: TStrings);
function LastCodeWord(const Line: string): string;
function OpensBlock(const Last: string): Boolean;
function EditorBlockIndent: Integer;
function EditorRightMargin: Integer;
{ line S broken where it runs past column Width (from 1; the first part may start at column First): at a blank after a
  comma, a + or an and / or, outside strings and comments, the parts after it indented by Indent; S as it is when there is
  no such place }
function WrapLine(const S: string; First, Width, Indent: Integer): string;

implementation

uses
  ToolsAPI;

const
  { the pause after a character typed, and after Enter, in ms }
  AskPause = 250;
  EnterPause = 30;
  { the suggestions kept for the cache }
  CacheSize = 16;
  { the lines a request is sent of: before the caret, after it }
  LinesBefore = 150;
  LinesAfter = 40;
  { the tab width of a suggestion's tabs where the editor gives none }
  DefaultTabWidth = 2;
  VK_OEM_4 = $DB;    // [
  VK_OEM_6 = $DD;    // ]

{ ---------------------------------------------------------------- helpers }

function IsWordChar(C: Char): Boolean;
begin
  case C of
    'A'..'Z', 'a'..'z', '0'..'9', '_': Result := True;
  else
    Result := False;
  end;
end;

{ a character a suggestion may come before }
function IsClosingChar(C: Char): Boolean;
begin
  case C of
    ')', ']', '}', ';', ',', '''', '"', ' ', #9: Result := True;
  else
    Result := False;
  end;
end;

function IndentOf(const S: string): string;
var
  I: Integer;
begin
  I := 1;
  while (I <= Length(S)) and (S[I] = ' ') do Inc(I);
  Result := Copy(S, 1, I - 1);
end;

function PadTo(const S: string; N: Integer): string;
begin
  Result := S;
  if N > Length(Result) then Result := Result + StringOfChar(' ', N - Length(Result));
end;

procedure SplitText(const S: string; L: TStrings);
var
  I, Start: Integer;
  T: string;
begin
  L.Clear;
  T := StringReplace(S, #13#10, #10, [rfReplaceAll]);
  Start := 1;
  for I := 1 to Length(T) do
    if T[I] = #10 then
    begin
      L.Add(Copy(T, Start, I - Start));
      Start := I + 1;
    end;
  L.Add(Copy(T, Start, MaxInt));
end;

{ S with its tabs as spaces up to the next stop of Width }
function TabsToSpaces(const S: string; Width: Integer): string;
var
  I: Integer;
begin
  if Pos(#9, S) = 0 then
  begin
    Result := S;
    Exit;
  end;
  Result := '';
  for I := 1 to Length(S) do
    if S[I] = #9 then Result := Result + StringOfChar(' ', Width - Length(Result) mod Width)
    else Result := Result + S[I];
end;

function LastCodeWord(const Line: string): string;
var
  I: Integer;
  Quoted: Boolean;
  Head: string;
begin
  Result := '';
  { the code before a // comment that is not in a string }
  Head := Line;
  Quoted := False;
  for I := 1 to Length(Line) - 1 do
    if Line[I] = '''' then Quoted := not Quoted
    else if not Quoted and (Line[I] = '/') and (Line[I + 1] = '/') then
    begin
      Head := Copy(Line, 1, I - 1);
      Break;
    end;
  Head := TrimRight(Head);
  I := Length(Head);
  if I = 0 then Exit;
  if not IsWordChar(Head[I]) then
  begin
    Result := Head[I];
    Exit;
  end;
  while (I > 0) and IsWordChar(Head[I]) do Dec(I);
  Result := LowerCase(Copy(Head, I + 1, MaxInt));
end;

function OpensBlock(const Last: string): Boolean;
const
  Openers: array[0..21] of string = ('begin', 'then', 'do', 'else', 'of', 'try', 'repeat', 'except', 'finally',
    'record', 'class', 'object', 'interface', 'asm', 'var', 'const', 'type', 'uses', 'private', 'protected', 'public',
    'published');
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(Openers) do
    if Last = Openers[I] then Result := True;
end;

function EditorBlockIndent: Integer;
var
  ES: IOTAEditorServices;
begin
  Result := 2;
  if Supports(BorlandIDEServices, IOTAEditorServices, ES) and (ES.EditOptions <> nil) and
    (ES.EditOptions.BlockIndent > 0) then
    Result := ES.EditOptions.BlockIndent;
end;

function EditorRightMargin: Integer;
var
  ES: IOTAEditorServices;
begin
  Result := 0;
  if Supports(BorlandIDEServices, IOTAEditorServices, ES) and (ES.EditOptions <> nil) and
    (ES.EditOptions.BufferOptions <> nil) then
    Result := ES.EditOptions.BufferOptions.RightMargin;
end;

function WrapLine(const S: string; First, Width, Indent: Integer): string;
var
  Rest, Part: string;
  I, Cut, Room: Integer;
  Quoted: Boolean;
begin
  Result := '';
  Rest := S;
  Room := Width - First + 1;
  while (Width > 0) and (Length(Rest) > Room) do
  begin
    { the last place to break that leaves the part within the room: a blank after a comma, a + or an and / or, outside a
      string, before any comment }
    Cut := 0;
    Quoted := False;
    I := 1;
    while I <= Length(Rest) do
    begin
      if Rest[I] = '''' then Quoted := not Quoted
      else if not Quoted then
        if (Rest[I] = '{') or ((Rest[I] = '/') and (I < Length(Rest)) and (Rest[I + 1] = '/')) then Break
        else if (Rest[I] = ' ') and (I > 1) and (Trim(Copy(Rest, 1, I)) <> '') then
        begin
          if I - 1 > Room then Break;
          if (Rest[I - 1] = ',') or (Rest[I - 1] = '+') or SameText(Copy(' ' + Rest, I - 3, 5), ' and ') or
            SameText(Copy(' ' + Rest, I - 2, 4), ' or ') then
            Cut := I;
        end;
      Inc(I);
    end;
    if Cut = 0 then Break;
    Part := TrimRight(Copy(Rest, 1, Cut - 1));
    if Trim(Part) = '' then Break;
    Result := Result + Part + #13#10;
    Rest := StringOfChar(' ', Indent) + TrimLeft(Copy(Rest, Cut + 1, MaxInt));
    Room := Width;
  end;
  Result := Result + Rest;
end;

{ ---------------------------------------------------------------- TInlineBridge }

procedure TInlineBridge.Start(AEngine: TInlineEngine);
begin
  FEngine := AEngine;
end;

procedure TInlineBridge.Stop;
begin
  FEngine := nil;
end;

function TInlineBridge.NewLineIndent(Line, Ch: Integer; out Last: string): Integer;
var
  S: string;
begin
  S := LineText(Line);
  if Trim(S) = '' then
  begin
    Last := '';
    Result := Ch;
    Exit;
  end;
  S := TabsToSpaces(S, TabWidth);
  Last := LastCodeWord(S);
  Result := Length(IndentOf(S));
  if OpensBlock(Last) then Inc(Result, EditorBlockIndent);
end;

function TInlineBridge.TabWidth: Integer;
begin
  Result := DefaultTabWidth;
end;

function TInlineBridge.Eol: string;
begin
  Result := #13#10;
end;

function TInlineBridge.Context(Line, Ch, First, Last: Integer): string;
begin
  Result := '';
end;

{ ---------------------------------------------------------------- TInlineEngine }

constructor TInlineEngine.Create(ABridge: TInlineBridge; const AProvider: IInlineProvider);
begin
  inherited Create;
  FBridge := ABridge;
  FProvider := AProvider;
  FAlts := TStringList.Create;
  FAlt := -1;
  FTimer := TTimer.Create(nil);
  FTimer.Enabled := False;
  FTimer.Interval := AskPause;
  FTimer.OnTimer := TimerTick;
  FBridge.Start(Self);
end;

destructor TInlineEngine.Destroy;
begin
  FTimer.Enabled := False;
  if FBridge <> nil then
  begin
    if FGhost then FBridge.ShowGhost(FLine, FCh, '');
    FBridge.Stop;
    FreeAndNil(FBridge);
  end;
  if (FRequest > 0) and (FProvider <> nil) then FProvider.CompletionCancelled(FRequest);
  FProvider := nil;
  FTimer.Free;
  FAlts.Free;
  inherited;
end;

function TInlineEngine.RestOfLine(Line, Ch: Integer): string;
begin
  Result := Copy(FBridge.LineText(Line), Ch + 1, MaxInt);
end;

function TInlineEngine.HeadOf(Line, Ch: Integer): string;
begin
  Result := Copy(PadTo(FBridge.LineText(Line), Ch), 1, Ch);
end;

{ a request may be made at (Line, Ch): the editor shown may be completed, and a suggestion may be shown there }
function TInlineEngine.Allowed(Line, Ch: Integer): Boolean;
var
  F: string;
begin
  Result := FBridge.Current(F) and Fits(Line, Ch);
end;

{ a suggestion may be shown at (Line, Ch): nothing selected, only closing characters after it }
function TInlineEngine.Fits(Line, Ch: Integer): Boolean;
var
  Rest: string;
  I: Integer;
begin
  Result := False;
  if FBridge.Selected then Exit;
  Rest := RestOfLine(Line, Ch);
  for I := 1 to Length(Rest) do
    if not IsClosingChar(Rest[I]) then Exit;
  Result := True;
end;

{ the caret is where the suggestion goes on }
function TInlineEngine.AtPlace: Boolean;
var
  Line, Ch: Integer;
  F: string;
begin
  Result := FBridge.Current(F) and SameText(F, FFile);
  if not Result then Exit;
  FBridge.Caret(Line, Ch);
  Result := (Line = FLine) and (Ch = FCh);
end;

procedure TInlineEngine.Place(Line, Ch: Integer);
var
  F: string;
begin
  if FBridge.Current(F) then FFile := F;
  FLine := Line;
  FCh := Ch;
  FHead := HeadOf(Line, Ch);
end;

procedure TInlineEngine.Show(const Text: string);
begin
  FText := Text;
  if (Text = '') and not FGhost then Exit;
  FGhost := Text <> '';
  FBridge.ShowGhost(FLine, FCh, Text);
end;

function TInlineEngine.Working: Boolean;
begin
  Result := FRequest <> 0;
end;

function TInlineEngine.Shown: string;
begin
  Result := FText;
end;

procedure TInlineEngine.Note(const S: string);
begin
  FTrail := FTrail + S + ' ';
  if Length(FTrail) > 4000 then Delete(FTrail, 1, Length(FTrail) - 2000);
end;

procedure TInlineEngine.Clear(AskAgain: Boolean);
var
  R: Integer;
  F: string;
begin
  if FRequest > 0 then Note(Format('clear:%d:again %s', [FRequest, BoolToStr(AskAgain, True)]));
  FTimer.Enabled := False;
  Show('');
  FAlts.Clear;
  FAlt := -1;
  FTyped := '';
  FEditAsking := False;
  R := FRequest;
  FRequest := 0;
  if (R > 0) and (FProvider <> nil) then FProvider.CompletionCancelled(R);
  if AskAgain and FBridge.Current(F) then
  begin
    FTimer.Interval := AskPause;
    FTimer.Enabled := True;
  end;
end;

{ ---------------------------------------------------------------- the editor's events }

procedure TInlineEngine.Changed(Inserted: Boolean);
begin
  { while an answer comes and a part of it is shown: typed through or not, once the caret is placed }
  if (FRequest > 0) and (FText <> '') and Inserted then
  begin
    FEditAsking := True;
    FEnterAsking := False;
    Exit;
  end;
  if (FText = '') and (FRequest = 0) and not FTimer.Enabled and (Length(FCache) = 0) then Exit;
  Clear(False);
  FRecheck := Inserted;
end;

procedure TInlineEngine.Typed(Enter: Boolean);
var
  F: string;
begin
  if not FBridge.Current(F) then Exit;
  if FEditAsking then
  begin
    FEnterAsking := FEnterAsking or Enter;
    Exit;
  end;
  Clear(True);
  { a new line: asked at once (Smart indent has placed the caret) }
  if Enter then FTimer.Interval := EnterPause;
end;

procedure TInlineEngine.Placed(TextChanged: Boolean);
begin
  if FEditAsking then
  begin
    FEditAsking := False;
    if TypedThrough then Exit;
    { something else typed while it came: a new pause, unless the suggestion was put in }
    Clear(not FAccepting);
    if FEnterAsking and FTimer.Enabled then FTimer.Interval := EnterPause;
    FRecheck := True;
  end;
  if TextChanged then
  begin
    if FRecheck then
    begin
      FRecheck := False;
      if FromCache then FTimer.Enabled := False;
    end;
  end
  { the caret moved with no edit: the suggestion, its request and its pause end }
  else if ((FText <> '') or (FRequest <> 0) or FTimer.Enabled) and not AtPlace then
    Clear(False);
end;

{ the caret moved on along its line by what the answer coming goes on with: the rest stays shown }
function TInlineEngine.TypedThrough: Boolean;
var
  Line, Ch: Integer;
  S, X: string;
begin
  Result := False;
  FBridge.Caret(Line, Ch);
  if (FText = '') or (Line <> FLine) or (Ch <= FCh) then Exit;
  S := PadTo(FBridge.LineText(Line), Ch);
  if Copy(S, 1, FCh) <> FHead then Exit;
  X := Copy(S, FCh + 1, Ch - FCh);
  if (Copy(FText, 1, Length(X)) <> X) or (Length(X) >= Length(FText)) then Exit;
  FTyped := FTyped + X;
  FCh := Ch;
  FHead := Copy(S, 1, Ch);
  Show(Copy(FText, Length(X) + 1, MaxInt));
  Result := True;
end;

function TInlineEngine.KeyDown(Key: Word; Shift: TShiftState): Boolean;
var
  I: Integer;
begin
  Result := FText <> '';
  if not Result then Exit;
  { moved since it was shown, the bridge not yet told: it goes, the key is the editor's }
  if not AtPlace then
  begin
    Clear(False);
    Result := False;
    Exit;
  end;
  if (Key = VK_TAB) and (Shift = []) then Accept(FText)
  else if (Key = VK_ESCAPE) and (Shift = []) then Clear(False)
  else if (Key = VK_RIGHT) and (Shift = [ssCtrl]) then
  begin
    { the next word: line breaks and blanks before it, then a word, or one other character }
    I := 1;
    while (I <= Length(FText)) and ((FText[I] = ' ') or (FText[I] = #9) or (FText[I] = #13) or (FText[I] = #10)) do
      Inc(I);
    if (I <= Length(FText)) and IsWordChar(FText[I]) then
      while (I <= Length(FText)) and IsWordChar(FText[I]) do Inc(I)
    else if I <= Length(FText) then Inc(I);
    Accept(Copy(FText, 1, I - 1));
  end
  else if (Key = VK_OEM_6) and (Shift = [ssAlt]) then Cycle(1)
  else if (Key = VK_OEM_4) and (Shift = [ssAlt]) then Cycle(-1)
  else Result := False;
end;

{ Part of the suggestion put in at the caret, one undo step; the rest shown again (the cache, or the answer coming) }
procedure TInlineEngine.Accept(const Part: string);
begin
  if Part = '' then Exit;
  FAccepting := True;
  try
    FBridge.Insert(Part);
  finally
    FAccepting := False;
  end;
end;

{ the next (Delta 1) or the previous (-1) suggestion of the place; after the last, another asked for }
procedure TInlineEngine.Cycle(Delta: Integer);
begin
  if FAlts.Count = 0 then Exit;
  if (Delta > 0) and (FAlt >= FAlts.Count - 1) then
  begin
    if FRequest = 0 then Request(True);
    Exit;
  end;
  FAlt := (FAlt + Delta + FAlts.Count) mod FAlts.Count;
  Show(FAlts[FAlt]);
end;

{ ---------------------------------------------------------------- requests }

procedure TInlineEngine.TimerTick(Sender: TObject);
var
  Line, Ch: Integer;
begin
  FTimer.Enabled := False;
  FBridge.Caret(Line, Ch);
  if not Allowed(Line, Ch) then Exit;
  Place(Line, Ch);
  Request(False);
end;

procedure TInlineEngine.Trigger;
var
  Line, Ch: Integer;
begin
  FBridge.Caret(Line, Ch);
  if not Allowed(Line, Ch) then Exit;
  Clear(False);
  Place(Line, Ch);
  Request(False);
end;

{ the place asked for: its line and what follows the caret there, for the layout; request Request runs }
procedure TInlineEngine.Ask(Request: Integer);
begin
  FAskLine := FLine;
  FAskCh := FCh;
  FAskRest := Trim(RestOfLine(FLine, FCh));
  FTyped := '';
  FRequest := Request;
end;

{ a request at the place: the lines around it and what else the bridge knows of it; More: another than the ones
  received }
procedure TInlineEngine.Request(More: Boolean);
var
  First, Last, I: Integer;
  Before, After: string;
begin
  if FProvider = nil then Exit;
  First := FLine - LinesBefore;
  if First < 1 then First := 1;
  Last := FLine + LinesAfter;
  if Last > FBridge.LineCount then Last := FBridge.LineCount;
  Before := '';
  for I := First to FLine - 1 do Before := Before + FBridge.LineText(I) + #13#10;
  Before := Before + FHead;
  After := RestOfLine(FLine, FCh);
  for I := FLine + 1 to Last do After := After + #13#10 + FBridge.LineText(I);
  FMore := More;
  Inc(FNextId);
  Ask(FNextId);
  Note(Format('request:%d:%d,%d', [FNextId, FLine, FCh]));
  if More then
    FProvider.CompletionRequested(FFile, Before, After, FBridge.Context(FLine, FCh, First, Last), FAlts, FRequest)
  else FProvider.CompletionRequested(FFile, Before, After, FBridge.Context(FLine, FCh, First, Last), nil, FRequest);
end;

procedure TInlineEngine.Answer(Request: Integer; const Text: string; Final: Boolean);
var
  S: string;
begin
  if (Request = 0) or (Request <> FRequest) then
  begin
    Note(Format('stale:%d/%d', [Request, FRequest]));
    Exit;
  end;
  if Final then FRequest := 0;
  if not AtPlace or not Fits(FLine, FCh) then
  begin
    Note(Format('notplaced:%d:at %s fits %s', [Request, BoolToStr(AtPlace, True), BoolToStr(Fits(FLine, FCh), True)]));
    Exit;
  end;
  S := Layout(Text);
  Note(Format('answer:%d:final %s:text %d:laid %d:typed %d', [Request, BoolToStr(Final, True), Length(Text), Length(S), Length(FTyped)]));
  { what was typed of it since it was asked taken off }
  if FTyped <> '' then
    if Copy(S, 1, Length(FTyped)) = FTyped then S := Copy(S, Length(FTyped) + 1, MaxInt) else S := '';
  if S = '' then
  begin
    { the whole answer says nothing: the parts shown of it go }
    if Final then Show('');
    Exit;
  end;
  if FMore and (FAlts.IndexOf(S) >= 0) then Exit;
  Show(S);
  if Final then
  begin
    if FAlts.IndexOf(S) < 0 then FAlts.Add(S);
    FAlt := FAlts.IndexOf(S);
    AddToCache(S);
  end;
end;

procedure TInlineEngine.ShowAnswer(const Text: string);
var
  Line, Ch: Integer;
begin
  Clear(False);
  FBridge.Caret(Line, Ch);
  Place(Line, Ch);
  Ask(-1);
  FMore := False;
  Answer(-1, Text, True);
end;

{ ---------------------------------------------------------------- the cache }

procedure TInlineEngine.AddToCache(const Text: string);
var
  E: TInlineCacheEntry;
  I: Integer;
begin
  E.Line := FLine;
  E.Full := FHead + Text;
  E.Rest := RestOfLine(FLine, FCh);
  for I := 0 to High(FCache) do
    if (FCache[I].Line = E.Line) and (FCache[I].Full = E.Full) and (FCache[I].Rest = E.Rest) then Exit;
  if Length(FCache) < CacheSize then SetLength(FCache, Length(FCache) + 1);
  for I := High(FCache) downto 1 do FCache[I] := FCache[I - 1];
  FCache[0] := E;
end;

{ a suggestion shown before that goes on from the text before the caret - the same line, its text up to the caret a
  part of it, the same text after it -: what it still adds, shown; False none }
function TInlineEngine.FromCache: Boolean;
var
  Line, Ch, I: Integer;
  Cur, Rest: string;
begin
  Result := False;
  if Length(FCache) = 0 then Exit;
  FBridge.Caret(Line, Ch);
  if not Allowed(Line, Ch) then Exit;
  Cur := HeadOf(Line, Ch);
  Rest := RestOfLine(Line, Ch);
  for I := 0 to High(FCache) do
    if (FCache[I].Line = Line) and (FCache[I].Rest = Rest) and (Length(FCache[I].Full) > Length(Cur)) and
      (Copy(FCache[I].Full, 1, Length(Cur)) = Cur) then
    begin
      Place(Line, Ch);
      FAlts.Clear;
      FAlts.Add(Copy(FCache[I].Full, Length(Cur) + 1, MaxInt));
      FAlt := 0;
      Show(FAlts[0]);
      Result := True;
      Exit;
    end;
end;

{ ---------------------------------------------------------------- the layout }

{ a suggestion laid out as the code around the place it was asked at, its line breaks the editor's: tabs as spaces;
  before closing characters its first line alone, without what repeats them; else one that begins a new statement -
  after a line whose code ends a statement (';') or opens a block, or its first line indented - begins on a line of
  its own; the lines on rows of their own moved right together when the least indented of them lies left of where
  Smart indent would put a new line (the model counted from the margin) - lines the model indented further are kept }
function TInlineEngine.Layout(const Text: string): string;
var
  L, W: TStringList;
  Last, Brk, S: string;
  I, K, Base, Least, Indent, Tab, Margin: Integer;
begin
  Result := '';
  if Text = '' then Exit;
  Tab := FBridge.TabWidth;
  if Tab <= 0 then Tab := DefaultTabWidth;
  L := TStringList.Create;
  try
    SplitText(Text, L);
    for I := 0 to L.Count - 1 do L[I] := TabsToSpaces(L[I], Tab);
    if FAskRest <> '' then
    begin
      Result := TrimRight(L[0]);
      if (Length(Result) >= Length(FAskRest)) and
        (Copy(Result, Length(Result) - Length(FAskRest) + 1, MaxInt) = FAskRest) then
        Result := TrimRight(Copy(Result, 1, Length(Result) - Length(FAskRest)));
      if Trim(Result) = '' then Result := '';
      Exit;
    end;
    Base := FBridge.NewLineIndent(FAskLine, FAskCh, Last);
    if (Last <> '') and (L[0] <> '') and ((L[0][1] = ' ') or (Last = ';') or
      (Base > Length(IndentOf(TabsToSpaces(FBridge.LineText(FAskLine), Tab))))) then
      L.Insert(0, '');
    Least := MaxInt;
    for I := 1 to L.Count - 1 do
      if Trim(L[I]) <> '' then
      begin
        Indent := Length(L[I]) - Length(TrimLeft(L[I]));
        if Indent < Least then Least := Indent;
      end;
    if (Least <> MaxInt) and (Least < Base) then
      for I := 1 to L.Count - 1 do
        if Trim(L[I]) <> '' then L[I] := StringOfChar(' ', Base - Least) + L[I];
    { lines that run past the editor's right margin broken as code is: the rest one Block indent in from the line's
      statement }
    Margin := EditorRightMargin;
    if Margin > 0 then
      for I := L.Count - 1 downto 0 do
      begin
        if I = 0 then
        begin
          Indent := Length(IndentOf(FHead + L[0]));
          S := WrapLine(L[0], FCh + 1, Margin, Indent + EditorBlockIndent);
        end
        else S := WrapLine(L[I], 1, Margin, Length(IndentOf(L[I])) + EditorBlockIndent);
        if Pos(#13#10, S) > 0 then
        begin
          L.Delete(I);
          W := TStringList.Create;
          try
            SplitText(S, W);
            for K := W.Count - 1 downto 0 do L.Insert(I, W[K]);
          finally
            W.Free;
          end;
        end;
      end;
    Brk := FBridge.Eol;
    Result := L[0];
    for I := 1 to L.Count - 1 do Result := Result + Brk + L[I];
    if Trim(Result) = '' then Result := '';
  finally
    L.Free;
  end;
end;

end.
