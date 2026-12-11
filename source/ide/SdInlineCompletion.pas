{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdInlineCompletion;

{ An expert's inline completion in a page's code editor, as Visual Studio Code's inline suggestions. A page owns a
  TSdGhost and hands it its editor's events. It asks the IDE's services (TIDEServices.AskInlineCompletion: an
  expert's IKitCompletionProvider) after a pause in the typing - at once after Enter, and on Alt+\ - with the caret at
  the end of a line of Pascal code or before closing characters only; the answer is shown at the caret, laid out as
  the code around it: its first line inside the line (D6 Studio's Scintilla, SCI_GHOSTADD: the caret before it, the
  rest of the line after it), the others on rows under the line. An answer may come in parts, shown as they come.
  Tab puts it in, Ctrl+Right its next word, Esc takes it away, Alt+] and Alt+[ show the next and the previous one for
  the place - another asked for after the last, the ones shown named so that it differs. The suggestions shown are
  kept: typing what one goes on with, deleting what was typed or putting a word of it in shows the rest at once, with
  no request. A request carries what else the IDE knows of the caret (Context): the unit's interface section, code
  insight's declarations of the names near the caret - a type's whole declaration -, the most similar lines of the
  other open files. }

interface

uses
  Windows, SysUtils, Classes, ExtCtrls, SdSciEdit;

type
  TCardinalArray = array of Cardinal;

  { a window of a text's lines: its first line (0-based), the hashes of the names in it, sorted, each once }
  TGhostWindow = record
    Line: Integer;
    Names: TCardinalArray;
  end;

  { a suggestion shown before: Full the text of its line up to its caret and the suggestion, Rest what followed the
    caret on that line }
  TGhostCacheEntry = record
    Line: Integer;
    Full, Rest: string;
  end;

  TSdGhost = class
  private
    FPage: TObject;           // the TEditorPage
    FEditor: TSciEdit;
    FTimer: TTimer;
    FRequest: Integer;        // the request asked (0: none)
    FPos: Integer;            // the caret it is asked for, the suggestion's
    FText: string;            // the suggestion shown: the editor's text, its line ends the editor's ('' none)
    FAlts: TStringList;       // the suggestions received for FPos, in order; FAlt the one shown (-1: none)
    FAlt: Integer;
    FMore: Boolean;           // the request asks for another one than FAlts
    FCache: array of TGhostCacheEntry;   // newest first
    FRecheck: Boolean;        // the text changed: the cache looked at once the caret is placed
    FVersion: Integer;        // the text's version ...
    FWinVersion: Integer;     // ... and the one FWindows were made of (-1: none)
    FWindows: array of TGhostWindow;
    function Enabled: Boolean;
    function Allowed(P: Integer): Boolean;
    function Placed(P: Integer): Boolean;
    function RestOfLine(P: Integer): string;
    procedure Show(const Text: string);
    procedure AddToCache(const Text: string);
    function FromCache: Boolean;
    procedure Request(More: Boolean);
    procedure Accept(const Part: string);
    procedure Cycle(Delta: Integer);
    function Layout(const Text: string): string;
    procedure MakeWindows;
    procedure StateChanged;
  public
    constructor Create(APage: TObject; AEditor: TSciEdit; ATimer: TTimer);
    destructor Destroy; override;
    { the editor's events: a character typed, a change of the text, the caret or the text placed (ContentChanged:
      the text changed with it); a key - True: taken }
    procedure CharAdded(Ch: Integer);
    procedure Modified(ModType, Position, Len: Integer);
    procedure UpdateUI(ContentChanged: Boolean);
    function KeyDown(Key: Word; Shift: TShiftState): Boolean;
    { the pause is over: asked, when it may be (the page's timer); asked at once (Search | Trigger Inline
      Suggestion) }
    procedure TimerTick;
    procedure Trigger;
    { the provider's answer to request Request: the editor's text; Final: the whole of it }
    procedure Answer(Request: Integer; const Text: string; Final: Boolean);
    { Text shown at P as a whole answer would be (the test channel) }
    procedure ShowAt(P: Integer; const Text: string);
    { the suggestion, the pause and the request gone; AskAgain: a new pause begins }
    procedure Clear(AskAgain: Boolean);
    { what a request at P is told besides the lines First .. Last around it (0-based) }
    function Context(P, First, Last: Integer): string;
    { ... at the caret (the test channel); the suggestion shown as <line>: <text> (1-based, \n its line breaks; 0
      none), for the state dump }
    function ContextAtCaret: string;
    function Dump: string;
    { a request runs }
    function Working: Boolean;
    property Text: string read FText;
  end;

{ the lines a request at P is sent of Editor's text: the 150 before it, the 40 after it (0-based) }
procedure GhostWindow(Editor: TSciEdit; P: Integer; out First, Last: Integer);

implementation

uses
  Messages, SdSciDefs, SdPasLex, SdCodeInsight, SdDelphiDir, SdHash, SdEditorPage;

const
  { the pause after a character typed, and after Enter, in ms }
  AskPause = 250;
  EnterPause = 30;
  { the suggestions kept for the cache }
  CacheSize = 16;
  { the windows of the other open files compared with the lines before the caret: their size and step, the most
    taken and the least likeness (the names shared of all the names of both) }
  SnippetLines = 10;
  SnippetStep = 5;
  MaxSnippets = 2;
  MinLikeness = 0.2;
  MaxPages = 10;
  { the keys [ and ] of a US keyboard (Delphi 6's Windows unit has no names for them) }
  KeyOpenBracket = $DB;
  KeyCloseBracket = $DD;
  { the closing characters a suggestion may come before }
  ClosingChars = [')', ']', '}', ';', ',', '''', '"', ' ', #9];

type
  { an open file's window found like the lines before the caret }
  TGhostSnippet = record
    Ghost: TObject;   // its TSdGhost (nil: taken)
    Line: Integer;
    Score: Double;
  end;

var
  Ghosts: TList = nil;               // every page's, for the other open files
  KeywordHashes: TCardinalArray;     // the hashes of the reserved words and of names every unit has, sorted

const
  { names of every unit that say nothing of what code is like }
  CommonNames: array[0..21] of string = ('Result', 'Self', 'Exit', 'Integer', 'Cardinal', 'Boolean', 'Byte', 'Char',
    'True', 'False', 'Inc', 'Dec', 'Length', 'Copy', 'Pos', 'Trim', 'IntToStr', 'Format', 'Create', 'Free', 'Count',
    'Sender');

{ ---------------------------------------------------------------- names }

type
  { a table of hashes sorted and searched by SdHash's QuickSort and BinaryLast (the table is the caller's array) }
  THashTable = class
  private
    FA: TCardinalArray;
    FKey: Cardinal;
    function Compare(I, J: Integer): Integer;
    procedure Swap(I, J: Integer);
    function CompareKey(Index: Integer): Integer;
  public
    procedure Sort(const A: TCardinalArray; Count: Integer);
    function Has(const A: TCardinalArray; H: Cardinal): Boolean;
  end;

var
  Hashes: THashTable = nil;

function THashTable.Compare(I, J: Integer): Integer;
begin
  if FA[I] < FA[J] then Result := -1 else if FA[I] > FA[J] then Result := 1 else Result := 0;
end;

procedure THashTable.Swap(I, J: Integer);
var
  T: Cardinal;
begin
  T := FA[I];
  FA[I] := FA[J];
  FA[J] := T;
end;

function THashTable.CompareKey(Index: Integer): Integer;
begin
  if FA[Index] < FKey then Result := -1 else if FA[Index] > FKey then Result := 1 else Result := 0;
end;

procedure THashTable.Sort(const A: TCardinalArray; Count: Integer);
begin
  FA := A;
  try
    QuickSort(0, Count - 1, Compare, Swap);
  finally
    FA := nil;
  end;
end;

function THashTable.Has(const A: TCardinalArray; H: Cardinal): Boolean;
var
  I: Integer;
begin
  FA := A;
  FKey := H;
  try
    I := BinaryLast(Length(A), CompareKey);
    Result := (I >= 0) and (A[I] = H);
  finally
    FA := nil;
  end;
end;
{ the hashes of the names in S from A to B (1-based, B included) - not reserved words, not one character -, sorted,
  each once }
function NameHashes(const S: string; A, B: Integer): TCardinalArray;
var
  I, K, N: Integer;
  H: Cardinal;
begin
  SetLength(Result, 0);
  if B > Length(S) then B := Length(S);
  if B < A then Exit;
  { at most one name in two characters }
  SetLength(Result, (B - A) div 2 + 1);
  N := 0;
  I := A;
  while I <= B do
    if IdentTab[S[I]] and not (S[I] in ['0'..'9']) then
    begin
      K := I;
      while (I <= B) and IdentTab[S[I]] do Inc(I);
      if I - K > 1 then
      begin
        H := HashUpper(PChar(@S[K]), I - K);
        if not Hashes.Has(KeywordHashes, H) then
        begin
          Result[N] := H;
          Inc(N);
        end;
      end;
    end
    else Inc(I);
  if N > 1 then Hashes.Sort(Result, N);
  K := 0;
  for I := 0 to N - 1 do
    if (I = 0) or (Result[I] <> Result[K - 1]) then
    begin
      Result[K] := Result[I];
      Inc(K);
    end;
  SetLength(Result, K);
end;

{ the share of the names of both that both have (0: none) }
function Likeness(const A, B: array of Cardinal): Double;
var
  I, J, Both: Integer;
begin
  Result := 0;
  if (Length(A) = 0) or (Length(B) = 0) then Exit;
  I := 0;
  J := 0;
  Both := 0;
  while (I <= High(A)) and (J <= High(B)) do
    if A[I] = B[J] then
    begin
      Inc(Both);
      Inc(I);
      Inc(J);
    end
    else if A[I] < B[J] then Inc(I)
    else Inc(J);
  Result := Both / (Length(A) + Length(B) - Both);
end;

{ ---------------------------------------------------------------- the lines sent }

procedure GhostWindow(Editor: TSciEdit; P: Integer; out First, Last: Integer);
const
  LinesBefore = 150;
  LinesAfter = 40;
var
  Line: Integer;
begin
  Line := Editor.LineFromPos(P);
  First := Line - LinesBefore;
  if First < 0 then First := 0;
  Last := Line + LinesAfter;
  if Last > Editor.LineCount - 1 then Last := Editor.LineCount - 1;
end;

{ ---------------------------------------------------------------- TSdGhost }

constructor TSdGhost.Create(APage: TObject; AEditor: TSciEdit; ATimer: TTimer);
begin
  inherited Create;
  FPage := APage;
  FEditor := AEditor;
  FTimer := ATimer;
  FAlts := TStringList.Create;
  FAlt := -1;
  FWinVersion := -1;
  Ghosts.Add(Self);
end;

destructor TSdGhost.Destroy;
begin
  Ghosts.Remove(Self);
  if (FRequest <> 0) and (IDE <> nil) then IDE.CancelInlineCompletion(TEditorPage(FPage));
  FAlts.Free;
  inherited;
end;

function TSdGhost.Enabled: Boolean;
begin
  Result := (IDE <> nil) and IDE.InlineCompletionOn and TEditorPage(FPage).IsPascal;
end;

{ the text after P on its line }
function TSdGhost.RestOfLine(P: Integer): string;
begin
  Result := FEditor.GetRange(P, FEditor.LineEndPos(FEditor.LineFromPos(P)));
end;

{ a request may be made at P: an expert offers suggestions, and one may be shown there (Placed) }
function TSdGhost.Allowed(P: Integer): Boolean;
begin
  Result := Enabled and Placed(P);
end;

{ a suggestion may be shown at P: a page that lets it, one caret, nothing selected, only closing characters after it }
function TSdGhost.Placed(P: Integer): Boolean;
var
  Rest: string;
  I: Integer;
begin
  Result := False;
  if not TEditorPage(FPage).InlineAllowed or (FEditor.SelStart <> FEditor.SelEnd) or
    (FEditor.Sci(SCI_GETSELECTIONS) > 1) then
    Exit;
  Rest := RestOfLine(P);
  for I := 1 to Length(Rest) do
    if not (Rest[I] in ClosingChars) then Exit;
  Result := True;
end;

procedure TSdGhost.StateChanged;
begin
  if IDE <> nil then IDE.InlineStateChanged(TEditorPage(FPage));
end;

function TSdGhost.Working: Boolean;
begin
  Result := FRequest <> 0;
end;

procedure TSdGhost.Clear(AskAgain: Boolean);
var
  Was: Boolean;
begin
  FTimer.Enabled := False;
  FEditor.HideGhost;
  FText := '';
  FAlts.Clear;
  FAlt := -1;
  Was := FRequest <> 0;
  if Was then
  begin
    FRequest := 0;
    if IDE <> nil then IDE.CancelInlineCompletion(TEditorPage(FPage));
  end;
  if AskAgain and Enabled then
  begin
    FTimer.Interval := AskPause;
    FTimer.Enabled := True;
  end;
  if Was then StateChanged;
end;

procedure TSdGhost.Show(const Text: string);
begin
  FText := Text;
  if Text = '' then FEditor.HideGhost else FEditor.ShowGhost(FPos, Text);
end;

{ ---------------------------------------------------------------- the editor's events }

procedure TSdGhost.CharAdded(Ch: Integer);
begin
  if not Enabled then Exit;
  Clear(True);
  { a new line: asked at once (Smart indent has placed the caret) }
  if Ch in [10, 13] then FTimer.Interval := EnterPause;
end;

procedure TSdGhost.Modified(ModType, Position, Len: Integer);
begin
  Inc(FVersion);
  if (FText = '') and (FRequest = 0) and not FTimer.Enabled and (Length(FCache) = 0) then Exit;
  Clear(False);
  FRecheck := (ModType and (SC_MOD_INSERTTEXT or SC_MOD_DELETETEXT)) <> 0;
end;

procedure TSdGhost.UpdateUI(ContentChanged: Boolean);
begin
  if ContentChanged then
  begin
    if FRecheck then
    begin
      FRecheck := False;
      if FromCache then FTimer.Enabled := False;
    end;
  end
  { the caret moved with no edit: the suggestion, its request and its pause end }
  else if (FEditor.CaretPos <> FPos) and ((FText <> '') or (FRequest <> 0) or FTimer.Enabled) then
    Clear(False);
end;

function TSdGhost.KeyDown(Key: Word; Shift: TShiftState): Boolean;
var
  I: Integer;
begin
  Result := FText <> '';
  if not Result then Exit;
  if (Key = VK_TAB) and (Shift = []) then Accept(FText)
  else if (Key = VK_ESCAPE) and (Shift = []) then Clear(False)
  else if (Key = VK_RIGHT) and (Shift = [ssCtrl]) then
  begin
    { the next word: line breaks and blanks before it, then a name, or one other character }
    I := 1;
    while (I <= Length(FText)) and (FText[I] in [#9, #10, #13, ' ']) do Inc(I);
    if (I <= Length(FText)) and IdentTab[FText[I]] then
      while (I <= Length(FText)) and IdentTab[FText[I]] do Inc(I)
    else if I <= Length(FText) then Inc(I);
    Accept(Copy(FText, 1, I - 1));
  end
  else if (Key = KeyCloseBracket) and (Shift = [ssAlt]) then Cycle(1)
  else if (Key = KeyOpenBracket) and (Shift = [ssAlt]) then Cycle(-1)
  else Result := False;
end;

{ Part of the suggestion put in at the caret, one undo step; the rest shown again from the cache }
procedure TSdGhost.Accept(const Part: string);
begin
  if Part = '' then Exit;
  FEditor.ReplaceSel(Part);
end;

{ the next (Delta 1) or the previous (-1) suggestion of the place; after the last, another asked for }
procedure TSdGhost.Cycle(Delta: Integer);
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

procedure TSdGhost.Trigger;
begin
  if not Allowed(FEditor.CaretPos) then Exit;
  Clear(False);
  FPos := FEditor.CaretPos;
  Request(False);
end;

procedure TSdGhost.TimerTick;
var
  P: Integer;
begin
  FTimer.Enabled := False;
  P := FEditor.CaretPos;
  if not Allowed(P) then Exit;
  FPos := P;
  Request(False);
end;

{ a request at FPos: the lines around it and what else the IDE knows of it; More: another than the ones received }
procedure TSdGhost.Request(More: Boolean);
var
  First, Last: Integer;
  Before, After: string;
begin
  if IDE = nil then Exit;
  GhostWindow(FEditor, FPos, First, Last);
  Before := FEditor.GetRange(FEditor.PosFromLine(First), FPos);
  After := FEditor.GetRange(FPos, FEditor.LineEndPos(Last));
  FMore := More;
  if More then FRequest := IDE.AskInlineCompletion(TEditorPage(FPage), Before, After, Context(FPos, First, Last), FAlts)
  else FRequest := IDE.AskInlineCompletion(TEditorPage(FPage), Before, After, Context(FPos, First, Last), nil);
  StateChanged;
end;

procedure TSdGhost.Answer(Request: Integer; const Text: string; Final: Boolean);
var
  S: string;
begin
  if (Request = 0) or (Request <> FRequest) then Exit;
  if Final then
  begin
    FRequest := 0;
    if Request > 0 then StateChanged;
  end;
  if (FEditor.CaretPos <> FPos) or not Placed(FPos) then Exit;
  S := Layout(Text);
  if S = '' then Exit;
  if FMore and (FAlts.IndexOf(S) >= 0) then Exit;
  Show(S);
  if Final then
  begin
    if FAlts.IndexOf(S) < 0 then FAlts.Add(S);
    FAlt := FAlts.IndexOf(S);
    AddToCache(S);
  end;
end;

procedure TSdGhost.ShowAt(P: Integer; const Text: string);
begin
  Clear(False);
  FPos := P;
  FRequest := -1;
  Answer(-1, Text, True);
end;

{ ---------------------------------------------------------------- the cache }

procedure TSdGhost.AddToCache(const Text: string);
var
  E: TGhostCacheEntry;
  I, Line: Integer;
begin
  Line := FEditor.LineFromPos(FPos);
  E.Line := Line;
  E.Full := FEditor.GetRange(FEditor.PosFromLine(Line), FPos) + Text;
  E.Rest := RestOfLine(FPos);
  for I := 0 to High(FCache) do
    if (FCache[I].Line = E.Line) and (FCache[I].Full = E.Full) and (FCache[I].Rest = E.Rest) then Exit;
  if Length(FCache) < CacheSize then SetLength(FCache, Length(FCache) + 1);
  for I := High(FCache) downto 1 do FCache[I] := FCache[I - 1];
  FCache[0] := E;
end;

{ a suggestion shown before that goes on from the text before the caret - the same line, its text up to the caret a
  part of it, the same text after it -: what it still adds, shown; False none }
function TSdGhost.FromCache: Boolean;
var
  P, Line, I: Integer;
  Cur, Rest: string;
begin
  Result := False;
  if Length(FCache) = 0 then Exit;
  P := FEditor.CaretPos;
  if not Allowed(P) then Exit;
  Line := FEditor.LineFromPos(P);
  Cur := FEditor.GetRange(FEditor.PosFromLine(Line), P);
  Rest := RestOfLine(P);
  for I := 0 to High(FCache) do
    if (FCache[I].Line = Line) and (FCache[I].Rest = Rest) and (Length(FCache[I].Full) > Length(Cur)) and
      (Copy(FCache[I].Full, 1, Length(Cur)) = Cur) then
    begin
      FPos := P;
      FAlts.Clear;
      FAlts.Add(Copy(FCache[I].Full, Length(Cur) + 1, MaxInt));
      FAlt := 0;
      Show(FAlts[0]);
      Result := True;
      Exit;
    end;
end;

{ ---------------------------------------------------------------- the layout }

{ a suggestion laid out as the code around FPos, its line ends the editor's: tabs as spaces (the editor's tab width);
  before closing characters its first line alone, without what repeats them; else one that begins a new statement -
  after a line whose code ends a statement (';') or opens a block, or its first line indented - begins on a line of
  its own; the lines on rows of their own moved right together when the least indented of them lies left of where
  Smart indent would put a new line (the model counted from the margin) - lines the model indented further are kept }
function TSdGhost.Layout(const Text: string): string;
var
  L: TStringList;
  Last, Rest, Eol: string;
  I, Line, Base, Least, Indent, Tab: Integer;
begin
  Result := '';
  if Text = '' then Exit;
  Tab := FEditor.Sci(SCI_GETTABWIDTH);
  Line := FEditor.LineFromPos(FPos);
  Rest := Trim(RestOfLine(FPos));
  L := TStringList.Create;
  try
    L.Text := Text;
    for I := 0 to L.Count - 1 do L[I] := TabsToSpaces(L[I], Tab);
    if L.Count = 0 then Exit;
    if Rest <> '' then
    begin
      Result := TrimRight(L[0]);
      if (Length(Result) >= Length(Rest)) and (Copy(Result, Length(Result) - Length(Rest) + 1, MaxInt) = Rest) then
        Result := TrimRight(Copy(Result, 1, Length(Result) - Length(Rest)));
      if Trim(Result) = '' then Result := '';
      Exit;
    end;
    Base := FEditor.NewLineIndent(Line, Last);
    if (Last <> '') and (L[0] <> '') and ((L[0][1] = ' ') or (Last = ';') or
      (Base > FEditor.Sci(SCI_GETLINEINDENTATION, Line))) then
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
    Eol := FEditor.EolText;
    Result := L[0];
    for I := 1 to L.Count - 1 do Result := Result + Eol + L[I];
    if Trim(Result) = '' then Result := '';
  finally
    L.Free;
  end;
end;

{ ---------------------------------------------------------------- the context }

{ this page's text in windows of SnippetLines lines every SnippetStep lines, made again when the text changed }
procedure TSdGhost.MakeWindows;
var
  S: string;
  Starts: array of Integer;
  I, N, P, K: Integer;
begin
  if FWinVersion = FVersion then Exit;
  FWinVersion := FVersion;
  S := FEditor.GetRange(0, FEditor.TextLength);
  { the lines' starts (1-based), and one past the end }
  SetLength(Starts, 1);
  Starts[0] := 1;
  for P := 1 to Length(S) do
    if S[P] = #10 then
    begin
      SetLength(Starts, Length(Starts) + 1);
      Starts[High(Starts)] := P + 1;
    end;
  N := High(Starts);   // the lines
  if Length(S) >= Starts[N] then
  begin
    SetLength(Starts, Length(Starts) + 1);
    Starts[High(Starts)] := Length(S) + 1;
    Inc(N);
  end;
  SetLength(FWindows, 0);
  I := 0;
  while I < N do
  begin
    K := I + SnippetLines;
    if K > N then K := N;
    SetLength(FWindows, Length(FWindows) + 1);
    FWindows[High(FWindows)].Line := I;
    FWindows[High(FWindows)].Names := NameHashes(S, Starts[I], Starts[K] - 1);
    Inc(I, SnippetStep);
  end;
end;

{ the declaration on line Line (1-based) of a text, at most DeclLines lines: a class, object or interface its routines
  and properties - not of its private part - to its end (at the indentation of its first line), a record its fields
  too, another to its first ';' }
function DeclarationAt(Lines: TStrings; Line: Integer): string;
const
  DeclLines = 25;
var
  First, I, N, Indent: Integer;
  S: string;
  Block, Members, Private: Boolean;
begin
  Result := '';
  First := Line - 1;
  if (First < 0) or (First >= Lines.Count) then Exit;
  S := LowerCase(Lines[First]);
  Indent := Length(S) - Length(TrimLeft(S));
  I := Pos('=', S);
  Block := (I > 0) and ((Pos('class', S) > I) or (Pos('record', S) > I) or (Pos('object', S) > I) or
    (Pos('interface', S) > I)) and (Pos('class of', S) = 0) and (Pos(';', Copy(S, I, MaxInt)) = 0);
  Members := Block and (Pos('record', S) = 0);
  Private := False;
  Result := TrimRight(Lines[First]);
  N := 1;
  I := First + 1;
  if not Block and (Pos(';', S) > 0) then Exit;
  while (I < Lines.Count) and (N < DeclLines) do
  begin
    S := LowerCase(Trim(Lines[I]));
    if Block and (Copy(S, 1, 4) = 'end;') and (Length(Lines[I]) - Length(TrimLeft(Lines[I])) = Indent) then
    begin
      Result := Result + #13#10 + TrimRight(Lines[I]);
      Exit;
    end;
    if Members then
    begin
      if (S = 'private') or (S = 'strict private') then Private := True
      else if (S = 'protected') or (S = 'public') or (S = 'published') then Private := False;
      if not Private and ((Copy(S, 1, 9) = 'procedure') or (Copy(S, 1, 8) = 'function') or
        (Copy(S, 1, 11) = 'constructor') or (Copy(S, 1, 10) = 'destructor') or (Copy(S, 1, 8) = 'property') or
        (Copy(S, 1, 6) = 'class ')) then
      begin
        Result := Result + #13#10 + TrimRight(Lines[I]);
        Inc(N);
      end;
    end
    else
    begin
      Result := Result + #13#10 + TrimRight(Lines[I]);
      Inc(N);
      if not Block and (Pos(';', S) > 0) then Exit;
    end;
    Inc(I);
  end;
end;

function TSdGhost.Context(P, First, Last: Integer): string;
const
  ContextLines = 150;
  MaxContextLines = 250;
  NearLines = 30;
  MaxNames = 30;
  TimeLimit = 150;
var
  Source, Std, F, Place, Cls, FileText: string;
  Toks: TRawToks;
  L, Names, Places, Files, Pending, Units: TStringList;
  Items: TCIItemList;
  I, K, Intf, Impl, InFirst, InLast, Near, Indent, Best, Line: Integer;
  Item: TCIItem;
  T0: Cardinal;
  Query: TCardinalArray;
  G: TSdGhost;
  Score, BestScore: Double;
  Found: array of TGhostSnippet;

  procedure AddLines(A, B: Integer);
  var
    N: Integer;
  begin
    for N := A to B do L.Add(FEditor.GetLineText(N));
    InFirst := A;
    InLast := B;
  end;

  { the lines of a file as code insight reads it, kept for the next name of the file }
  function LinesOf(const FileName: string): TStrings;
  var
    N: Integer;
  begin
    N := Files.IndexOf(FileName);
    if N < 0 then
    begin
      Result := TStringList.Create;
      if IDE.CodeInsight.ReadText(FileName, FileText) then Result.Text := FileText;
      Files.AddObject(FileName, Result);
    end
    else Result := TStrings(Files.Objects[N]);
  end;

  { a declaration found, added once: a type's whole, else code insight's line }
  procedure AddDeclaration(const It: TCIItem; const FileName: string);
  var
    D: string;
  begin
    Place := ExtractFileName(FileName) + ', line ' + IntToStr(It.Line);
    if Places.IndexOf(Place) >= 0 then Exit;
    if It.Kind in [ckType, ckClass, ckInterface, ckRecord, ckEnum] then D := DeclarationAt(LinesOf(FileName), It.Line)
    else D := TrimRight(It.Decl);
    if Trim(D) = '' then Exit;
    Places.Add(Place);
    L.Add('// ' + It.Name + ', declared in ' + Place + ':');
    L.Add(D);
  end;

begin
  Result := '';
  if (IDE = nil) or (IDE.CodeInsight = nil) then Exit;
  T0 := GetTickCount;
  Source := TEditorPage(FPage).GetSource;
  Toks := TRawToks.Create(Source, False);
  L := TStringList.Create;
  Names := TStringList.Create;
  Places := TStringList.Create;
  Files := TStringList.Create;
  Pending := TStringList.Create;
  Units := TStringList.Create;
  Items := TCIItemList.Create;
  try
    { the interface section: from its word to the line before implementation's }
    InFirst := -1;
    InLast := -2;
    Intf := -1;
    Impl := -1;
    for I := 0 to Toks.N - 1 do
      if Toks.IsKw(I, kwInterface) and (Intf < 0) then Intf := I
      else if Toks.IsKw(I, kwImplementation) then
      begin
        Impl := I;
        Break;
      end;
    if (Intf >= 0) and (Impl > Intf) and (P > Toks.T[Impl].Start) and (Toks.T[Intf].Line - 1 < First) then
    begin
      K := Toks.T[Impl].Line - 2;
      if K >= First then K := First - 1;
      L.Add('// The interface section of ' + ExtractFileName(TEditorPage(FPage).FileName) + ':');
      if K - (Toks.T[Intf].Line - 1) < ContextLines then AddLines(Toks.T[Intf].Line - 1, K)
      else
      begin
        { the class of the method that holds the caret: the nearest heading Class.Method before it }
        Cls := '';
        I := Toks.N - 1;
        while (I > Impl) and (Toks.T[I].Start >= P) do Dec(I);
        while (I > Impl) and (Cls = '') do
        begin
          if (Toks.T[I].Keyword in [kwProcedure, kwFunction, kwConstructor, kwDestructor]) and Toks.IsIdent(I + 1) and
            Toks.IsSy(I + 2, syDot) then
            Cls := Toks.Txt(I + 1);
          Dec(I);
        end;
        { its declaration: Cls = ... to its end, at the indentation of its first line }
        I := Intf;
        while (I < Impl) and not ((Cls <> '') and Toks.IsId(I, Cls) and Toks.IsSy(I + 1, syEqual)) do Inc(I);
        if I < Impl then
        begin
          K := Toks.T[I].Line - 1;
          Indent := FEditor.Sci(SCI_GETLINEINDENTATION, K);
          I := K + 1;
          while (I < K + ContextLines) and (I < Toks.T[Impl].Line - 1) and
            not ((Trim(FEditor.GetLineText(I)) = 'end;') and (FEditor.Sci(SCI_GETLINEINDENTATION, I) = Indent)) do
            Inc(I);
          AddLines(K, I);
        end
        else L.Delete(L.Count - 1);
      end;
    end;
    { code insight's declarations of the names near the caret, nearest first; a type's whole }
    Std := IncludeTrailingPathDelimiter(DelphiRoot);
    Names.Sorted := True;
    Pending.Sorted := True;
    Pending.Duplicates := dupIgnore;
    Near := FEditor.LineFromPos(P) - NearLines;
    I := Toks.N - 1;
    while (I >= 0) and (Toks.T[I].Start >= P) do Dec(I);
    while (I >= 0) and (Toks.T[I].Line - 1 >= Near) and (Names.Count < MaxNames) and
      (GetTickCount - T0 < TimeLimit) do
    begin
      if Toks.IsIdent(I) and (Names.IndexOf(Toks.Txt(I)) < 0) then
      begin
        Names.Add(Toks.Txt(I));
        if IDE.CodeInsight.FindDeclaration(TEditorPage(FPage).FileName, Source, Toks.T[I].Start + Toks.T[I].Len,
          Item) and (Item.Line > 0) then
        begin
          F := Item.FileName;
          if F = '' then F := TEditorPage(FPage).FileName;
          if not (SameText(F, TEditorPage(FPage).FileName) and (((Item.Line - 1 >= First) and
            (Item.Line - 1 <= Last)) or ((Item.Line - 1 >= InFirst) and (Item.Line - 1 <= InLast)))) and
            not SameText(Copy(F, 1, Length(Std)), Std) then
            AddDeclaration(Item, F);
          { a variable's, parameter's or field's type: looked up below }
          if (Item.Kind in [ckVar, ckLocalVar, ckParam, ckField, ckProperty]) and IsValidIdent(Item.TypeName) then
            Pending.Add(Item.TypeName);
        end
        { not resolved where it stands - a type in a declaration -: looked up below }
        else Pending.Add(Toks.Txt(I));
      end;
      Dec(I);
    end;
    { the names left, looked up in the interfaces of the units this one uses (not Delphi's) }
    if (Pending.Count > 0) and (GetTickCount - T0 < TimeLimit) then
    begin
      for I := 0 to Toks.N - 1 do
        if Toks.IsKw(I, kwUses) then
        begin
          K := I + 1;
          while (K < Toks.N) and not Toks.IsSy(K, sySemicolon) do
          begin
            if Toks.IsIdent(K) and not Toks.IsKw(K - 1, kwIn) then
            begin
              F := IDE.CodeInsight.FindUnitFile(Toks.Txt(K), TEditorPage(FPage).FileName);
              if (F <> '') and not SameText(Copy(F, 1, Length(Std)), Std) and (Units.IndexOf(F) < 0) then
                Units.Add(F);
            end;
            Inc(K);
          end;
        end;
      for I := 0 to Units.Count - 1 do
      begin
        if (Pending.Count = 0) or (GetTickCount - T0 >= TimeLimit) then Break;
        Items.Clear;
        if not IDE.CodeInsight.UnitItems(Units[I], Items) then Continue;
        for K := 0 to Items.Count - 1 do
          if Pending.Find(Items[K].Name, Indent) then
          begin
            Pending.Delete(Indent);
            if Items[K].FileName = '' then AddDeclaration(Items[K]^, Units[I])
            else AddDeclaration(Items[K]^, Items[K].FileName);
          end;
      end;
    end;    { the most similar lines of the other open Pascal files: their windows compared with the lines before the caret }
    if GetTickCount - T0 < TimeLimit then
    begin
      Line := FEditor.LineFromPos(P);
      K := Line - SnippetLines + 1;
      if K < 0 then K := 0;
      Query := NameHashes(Source, FEditor.PosFromLine(K) + 1, P);
      SetLength(Found, 0);
      for I := 0 to Ghosts.Count - 1 do
      begin
        G := TSdGhost(Ghosts[I]);
        if (G = Self) or not TEditorPage(G.FPage).IsPascal or (Length(Found) >= MaxPages) then Continue;
        G.MakeWindows;
        Best := -1;
        BestScore := MinLikeness;
        for K := 0 to High(G.FWindows) do
        begin
          Score := Likeness(Query, G.FWindows[K].Names);
          if Score >= BestScore then
          begin
            BestScore := Score;
            Best := K;
          end;
        end;
        if Best >= 0 then
        begin
          SetLength(Found, Length(Found) + 1);
          Found[High(Found)].Ghost := G;
          Found[High(Found)].Line := G.FWindows[Best].Line;
          Found[High(Found)].Score := BestScore;
        end;
        if GetTickCount - T0 >= TimeLimit then Break;
      end;
      for K := 1 to MaxSnippets do
      begin
        Best := -1;
        for I := 0 to High(Found) do
          if (Found[I].Ghost <> nil) and ((Best < 0) or (Found[I].Score > Found[Best].Score)) then Best := I;
        if Best < 0 then Break;
        G := TSdGhost(Found[Best].Ghost);
        L.Add('// Similar code in ' + ExtractFileName(TEditorPage(G.FPage).FileName) + ', line ' +
          IntToStr(Found[Best].Line + 1) + ':');
        for I := Found[Best].Line to Found[Best].Line + SnippetLines - 1 do
          if I < G.FEditor.LineCount then L.Add(G.FEditor.GetLineText(I));
        Found[Best].Ghost := nil;
      end;
    end;
    while L.Count > MaxContextLines do L.Delete(L.Count - 1);
    if L.Count > 0 then Result := L.Text;
  finally
    for I := 0 to Files.Count - 1 do Files.Objects[I].Free;
    Items.Free;
    Units.Free;
    Pending.Free;
    Files.Free;
    Places.Free;
    Names.Free;
    L.Free;
    Toks.Free;
  end;
end;

function TSdGhost.ContextAtCaret: string;
var
  First, Last: Integer;
begin
  GhostWindow(FEditor, FEditor.CaretPos, First, Last);
  Result := Context(FEditor.CaretPos, First, Last);
end;

function TSdGhost.Dump: string;
begin
  Result := IntToStr(FEditor.GhostLine + 1);
  if FEditor.GhostLine >= 0 then
    Result := Result + ': ' + StringReplace(StringReplace(FEditor.GhostText, #13#10, '\n', [rfReplaceAll]), #10, '\n',
      [rfReplaceAll]);
end;

{ the reserved words' hashes, for the names }
procedure MakeKeywordHashes;
var
  K: TKeyword;
  N, I: Integer;
begin
  SetLength(KeywordHashes, Ord(High(TKeyword)) + Length(CommonNames));
  N := 0;
  for K := Succ(Low(TKeyword)) to High(TKeyword) do
  begin
    KeywordHashes[N] := HashUpper(PChar(KeywordNames[K]), Length(KeywordNames[K]));
    Inc(N);
  end;
  for I := 0 to High(CommonNames) do
  begin
    KeywordHashes[N] := HashUpper(PChar(CommonNames[I]), Length(CommonNames[I]));
    Inc(N);
  end;
  Hashes.Sort(KeywordHashes, Length(KeywordHashes));
end;

initialization
  Ghosts := TList.Create;
  Hashes := THashTable.Create;
  MakeKeywordHashes;
finalization
  FreeAndNil(Hashes);
  FreeAndNil(Ghosts);
end.
