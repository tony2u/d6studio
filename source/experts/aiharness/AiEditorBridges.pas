{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit AiEditorBridges;

{ The editor bridges of inline completion (AiInlineEngine's TInlineBridge), one for each IDE's code editor; the engine
  decides, a bridge reports the editor's events and does what the engine asks of the editor.
  - D6 Studio: TStudioBridge over D6 Studio's IKitStudioEditor (the kit's KitStudio.inc) - its editor's own events
    and keys, its Scintilla's ghost text, code insight's context.
  - RAD Studio and Delphi 6, whose editors offer no such service: TOtaBridge, through the Open Tools API. A timer reads
    the caret's file, line and column and the caret's line from the edit buffer itself (IOTAEditReader) and tells the
    engine of an edit - a character typed, Enter (a line more, or the line before split) - and of a move of the caret;
    its keys are a partial key binding of the IDE's keyboard (IOTAKeyboardBinding) - each goes on to the IDE when the
    engine does not take it -; a caret past a line's end (the editor's virtual space) counts as spaces up to it, as
    typing there puts them. The context: the unit's interface section, and the most similar lines of the other open
    files - windows of their lines compared by their words with the lines before the caret.
    Only the drawing differs - the first line in grey at the caret, the further lines and an answer that begins a
    statement of its own in a box over the lines below, which neither editor can move to make room:
    - RAD Studio (12 and later): TRadBridge, drawn by the editor's line events (ToolsAPI.Editor, INTACodeEditorEvents)
      after a line's own painting - GetCharacterPosPx counts columns as the caret does, from 1 -, the canvas given
      back as it was.
    - Delphi 6: TD7Bridge, drawn over its editor window (Delphi's TEditControl, the edit window's Editor) after each of
      its own paints, through a hook of the window's messages, at the caret's place as Windows has it (GetCaretPos),
      in the cells of the editor's font - a line's height measured as the caret moves to another line; the hook
      follows the window's end and is undone when no one hooked it after. }

interface

{$I ..\kit\KitCompiler.inc}

{ the hashes of the words wrap around }
{$Q-}

uses
  Windows, Messages, Classes, Controls, Graphics, ExtCtrls, ToolsAPI, {$IFDEF UNICODE}ToolsAPI.Editor,{$ENDIF}
  AiStudioTools, AiInlineEngine;

type
  { D6 Studio's code editor, through its IKitStudioEditor }
  TStudioBridge = class(TInlineBridge)
  private
    FEd: IKitStudioEditor;
    FSink: IKitEditorSink;
  public
    constructor Create(const AEd: IKitStudioEditor);
    procedure Start(AEngine: TInlineEngine); override;
    procedure Stop; override;
    function Current(out FileName: string): Boolean; override;
    procedure Caret(out Line, Ch: Integer); override;
    function Selected: Boolean; override;
    function LineCount: Integer; override;
    function LineText(Line: Integer): string; override;
    procedure Insert(const Text: string); override;
    procedure ShowGhost(Line, Ch: Integer; const Text: string); override;
    function NewLineIndent(Line, Ch: Integer; out Last: string): Integer; override;
    function TabWidth: Integer; override;
    function Eol: string; override;
    function Context(Line, Ch, First, Last: Integer): string; override;
  end;

  { an editor of the Open Tools API (RAD Studio's, Delphi 6's), polled; its drawing the descendant's }
  TOtaBridge = class(TInlineBridge)
  private
    FTimer: TTimer;
    FKeysIndex: Integer;
    FLastFile, FLastText: string;   // the caret and its line, the buffer's lines at the last tick
    FLastLine, FLastCol, FLastLines: Integer;
    FMissingSince: Cardinal;   // the editor not there since (0: it is)
    FWindows: TStringList;     // the other open files' windows of lines (TFileWindows), by file name
    FKeyTrace: string;
    procedure Tick(Sender: TObject);
    procedure Remember(const F: string; const P: TOTAEditPos; const S: string; Lines: Integer);
    procedure Trace(const S: string);
  protected
    { the ghost text drawn: its file, the caret's line and column (the editor's, from 1), the text ('' none) }
    FGhostFile: string;
    FGhostLine, FGhostCol: Integer;
    FGhostText: string;
    FPainted: Integer;
    { each tick, before the caret is read }
    procedure Polled; virtual;
    { the editor drawn again }
    procedure Repaint; virtual; abstract;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Start(AEngine: TInlineEngine); override;
    procedure Stop; override;
    function Current(out FileName: string): Boolean; override;
    procedure Caret(out Line, Ch: Integer); override;
    function Selected: Boolean; override;
    function LineCount: Integer; override;
    function LineText(Line: Integer): string; override;
    procedure Insert(const Text: string); override;
    procedure ShowGhost(Line, Ch: Integer; const Text: string); override;
    function Context(Line, Ch, First, Last: Integer): string; override;
    { a key of the binding: True when it was the suggestion's and was done (Tab, Esc, Ctrl+Right, Alt+], Alt+[,
      Alt+\) }
    function HandleKey(Key: TShortCut): Boolean;
    { the code editor's control of the view shown (nil: none) }
    function EditorControl: TWinControl; virtual; abstract;
    { the suggestion's lines drawn so far, and the keys the binding was given and what became of each, for the
      self-test }
    property Painted: Integer read FPainted;
    property KeyTrace: string read FKeyTrace write FKeyTrace;
  end;

  {$IFDEF UNICODE}
  TRadBridge = class(TOtaBridge)
  private
    FEvents: INTACodeEditorEvents;
    FEventsIndex: Integer;
    procedure PaintLine(const Rect: TRect; const Stage: TPaintLineStage; const BeforeEvent: Boolean;
      var AllowDefaultPainting: Boolean; const Context: INTACodeEditorPaintContext);
  protected
    procedure Repaint; override;
  public
    constructor Create;
    procedure Start(AEngine: TInlineEngine); override;
    procedure Stop; override;
    function EditorControl: TWinControl; override;
  end;
  {$ELSE}
  TD7Bridge = class(TOtaBridge)
  private
    FHook: TComponent;         // the hook of the editor window shown (TEditorHook)
    FCodeLeft, FRowTop: Integer;    // the editor's geometry as the caret showed it: column LeftColumn's left, TopRow's top
    FCalibrated: TWinControl;  // ... of this editor window
    FRowHeight: Integer;       // a line's height as the caret moved by it (0: not seen yet)
    FSeenLine, FSeenY, FSeenTop: Integer;   // the caret's line, its top and the view's top row when last seen
    procedure Calibrate(Editor: TWinControl);
    procedure HookEditor;
    procedure UnhookEditor;
    procedure EditorPainted(Editor: TWinControl);
  protected
    procedure Polled; override;
    procedure Repaint; override;
  public
    procedure Stop; override;
    function EditorControl: TWinControl; override;
    { the editor's cells - a line's height (as the caret moved by it once it has, else the font's height with the
      editor's spacing) and a character's width }
    procedure EditorCells(out LineHeight, CharWidth: Integer);
  end;
  {$ENDIF}

{ the bridge of the IDE's code editor (nil: the IDE lets an expert draw nothing in it - RAD Studio before 12 -, or a
  D6 Studio without IKitStudioEditor); there is one }
function NewEditorBridge: TInlineBridge;
function EditorBridgeAvailable: Boolean;

implementation

uses
  SysUtils, Menus, AiText, AiIde, AiUI;

const
  { how often the editor is looked at, ms }
  TickMs = 75;
  { how long the code editor may be away before the suggestion goes, ms }
  MissingMs = 600;
  { at most this many of a suggestion's lines are drawn }
  MaxShownLines = 12;
  { the longest line read from the buffer, bytes }
  MaxLineBytes = 8192;
  { the context: the interface section's lines at most; the windows of the other open files - their size and step,
    the files looked at, the windows taken and the least likeness (the words shared of all the words of both) -; its
    lines at most; the time it may take, ms }
  InterfaceLines = 150;
  SnippetLines = 10;
  SnippetStep = 5;
  MaxFiles = 10;
  MaxSnippets = 2;
  MinLikeness = 0.2;
  MaxContextLines = 250;
  ContextMs = 150;
  VK_OEM_4 = $DB;    // [
  VK_OEM_5 = $DC;    // \
  VK_OEM_6 = $DD;    // ]

type
  TStudioSink = class(TInterfacedObject, IKitEditorSink)
  private
    FBridge: TStudioBridge;
  public
    constructor Create(ABridge: TStudioBridge);
    procedure EditorChanged(Inserted: Boolean);
    procedure EditorTyped(Enter: Boolean);
    procedure EditorPlaced(Changed: Boolean);
    function EditorKey(Key: Word; Shift: TShiftState): Boolean;
    procedure EditorTrigger;
    procedure EditorAnswer(const Text: string);
  end;

  { the suggestion's keys, a partial binding of the IDE's keyboard }
  TInlineKeys = class(TNotifierObject, IOTAKeyboardBinding)
  private
    FBridge: TOtaBridge;
    procedure KeyProc(const Context: IOTAKeyContext; KeyCode: TShortCut; var BindingResult: TKeyBindingResult);
  public
    constructor Create(ABridge: TOtaBridge);
    function GetBindingType: TBindingType;
    function GetDisplayName: string;
    function GetName: string;
    procedure BindKeyboard(const BindingServices: IOTAKeyBindingServices);
  end;

  TCardinals = array of Cardinal;

  { a window of a file's lines: its first line (1-based), the hashes of the words in it, sorted, each once }
  TLineWindow = record
    Line: Integer;
    Words: TCardinals;
  end;

  { an open file's windows, made of its text as Key says (its length and hash) }
  TFileWindows = class
  public
    Key: string;
    Lines: TStringList;
    Windows: array of TLineWindow;
    constructor Create;
    destructor Destroy; override;
  end;

  { an open file's window found like the lines before the caret }
  TSnippet = record
    W: TFileWindows;           // nil: taken
    Name: string;
    Line: Integer;
    Score: Double;
  end;

  {$IFDEF UNICODE}
  { RAD Studio: the editor's events the bridge draws in - the end of a line's painting }
  TRadEditorEvents = class(TNTACodeEditorNotifier)
  public
    function AllowedEvents: TCodeEditorEvents; override;
    function AllowedLineStages: TPaintLineStages; override;
  end;
  {$ELSE}
  { Delphi 6: the hook of an editor window's messages - its own painting first, then the bridge's over it. It follows
    the window's end; undone, it gives the window its procedure back when no one hooked it after, else it stays,
    passing every message on (Bridge nil) }
  TEditorHook = class(TComponent)
  private
    FEditor: TWinControl;
    FOld: TWndMethod;
    procedure WndProc(var Message: TMessage);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    Bridge: TD7Bridge;
    constructor CreateFor(AEditor: TWinControl; ABridge: TD7Bridge);
    { False when it has to stay (hooked after) }
    function Undo: Boolean;
    property Editor: TWinControl read FEditor;
  end;
  {$ENDIF}

{ ---------------------------------------------------------------- helpers }

{ a Pascal file the editor shows }
function IsPascalFile(const F: string): Boolean;
var
  E: string;
begin
  E := LowerCase(ExtractFileExt(F));
  Result := (E = '.pas') or (E = '.dpr') or (E = '.dpk') or (E = '.inc') or (E = '.lpr');
end;

{ line Line of the view's buffer, read from the buffer itself, without its line break ('' none) }
function BufferLineText(V: IOTAEditView; Line: Integer): string;
var
  CP: TOTACharPos;
  R: IOTAEditReader;
  Buf: AnsiString;
  N, I: Integer;
begin
  Result := '';
  if (V = nil) or (V.Buffer = nil) or (Line < 1) or (Line > V.Buffer.GetLinesInBuffer) then Exit;
  CP.Line := Line;
  CP.CharIndex := 0;
  R := V.Buffer.CreateReader;
  SetLength(Buf, MaxLineBytes);
  N := R.GetText(V.CharPosToPos(CP), PAnsiChar(Buf), MaxLineBytes);
  SetLength(Buf, N);
  for I := 1 to Length(Buf) do
    if (Buf[I] = #13) or (Buf[I] = #10) then
    begin
      SetLength(Buf, I - 1);
      Break;
    end;
  {$IFDEF UNICODE}
  Result := UTF8ToString(RawByteString(Buf));
  {$ELSE}
  Result := Buf;
  {$ENDIF}
end;

{ the column Col of line Line (its text LineText) as the index of the caret's character, 0-based - a tab one character;
  past the line's end in the editor's virtual space, more than its length }
function CharIndexOf(V: IOTAEditView; Line, Col: Integer; const LineText: string): Integer;
var
  EP: TOTAEditPos;
  CP: TOTACharPos;
begin
  Result := Col - 1;
  if Pos(#9, LineText) = 0 then Exit;
  EP.Line := Line;
  EP.Col := Col;
  V.ConvertPos(True, EP, CP);
  Result := CP.CharIndex;
end;

{ character Ch of line Line (its text LineText) as the editor's column, from 1 }
function ColumnOf(V: IOTAEditView; Line, Ch: Integer; const LineText: string): Integer;
var
  EP: TOTAEditPos;
  CP: TOTACharPos;
  Past: Integer;
begin
  Result := Ch + 1;
  if Pos(#9, LineText) = 0 then Exit;
  Past := 0;
  if Ch > Length(LineText) then
  begin
    Past := Ch - Length(LineText);
    Ch := Length(LineText);
  end;
  CP.Line := Line;
  CP.CharIndex := Ch;
  V.ConvertPos(False, EP, CP);
  Result := EP.Col + Past;
end;

{ the grey of the suggestion: half way between the text's colour and the ground's }
function GhostColor(Fore, Back: TColor): TColor;
var
  F, B: Longint;
begin
  F := ColorToRGB(Fore);
  B := ColorToRGB(Back);
  Result := RGB((GetRValue(F) + GetRValue(B)) div 2, (GetGValue(F) + GetGValue(B)) div 2,
    (GetBValue(F) + GetBValue(B)) div 2);
end;

{ ---------------------------------------------------------------- words }

const
  { words that say nothing of what code is like: the reserved words, and names every unit has }
  CommonWords: array[0..86] of string = ('and', 'array', 'as', 'asm', 'begin', 'case', 'class', 'const',
    'constructor', 'destructor', 'div', 'do', 'downto', 'else', 'end', 'except', 'exports', 'file', 'finalization',
    'finally', 'for', 'function', 'goto', 'if', 'implementation', 'in', 'inherited', 'initialization', 'inline',
    'interface', 'is', 'label', 'library', 'mod', 'nil', 'not', 'object', 'of', 'or', 'out', 'packed', 'procedure',
    'program', 'property', 'raise', 'record', 'repeat', 'resourcestring', 'set', 'shl', 'shr', 'string', 'then',
    'threadvar', 'to', 'try', 'type', 'unit', 'until', 'uses', 'var', 'while', 'with', 'xor', 'private', 'protected',
    'public', 'published', 'override', 'virtual', 'result', 'self', 'exit', 'integer', 'cardinal', 'boolean', 'byte',
    'char', 'true', 'false', 'inc', 'dec', 'length', 'copy', 'pos', 'trim', 'create');

var
  CommonHashes: TCardinals;

{ a word's hash, its case ignored (FNV-1a) }
function WordHash(const S: string; A, N: Integer): Cardinal;
var
  I: Integer;
  C: Char;
begin
  Result := 2166136261;
  for I := A to A + N - 1 do
  begin
    C := S[I];
    if (C >= 'a') and (C <= 'z') then C := Chr(Ord(C) - 32);
    Result := (Result xor Ord(C)) * 16777619;
  end;
end;

procedure SortCardinals(var A: TCardinals; L, R: Integer);
var
  I, J: Integer;
  P, T: Cardinal;
begin
  while L < R do
  begin
    I := L;
    J := R;
    P := A[(L + R) shr 1];
    repeat
      while A[I] < P do Inc(I);
      while A[J] > P do Dec(J);
      if I <= J then
      begin
        T := A[I];
        A[I] := A[J];
        A[J] := T;
        Inc(I);
        Dec(J);
      end;
    until I > J;
    if L < J then SortCardinals(A, L, J);
    L := I;
  end;
end;

function HasHash(const A: TCardinals; H: Cardinal): Boolean;
var
  Lo, Hi, M: Integer;
begin
  Lo := 0;
  Hi := High(A);
  while Lo <= Hi do
  begin
    M := (Lo + Hi) shr 1;
    if A[M] = H then
    begin
      Result := True;
      Exit;
    end;
    if A[M] < H then Lo := M + 1 else Hi := M - 1;
  end;
  Result := False;
end;

{ the hashes of the words of S - not common ones, not one character -, sorted, each once }
function WordsOf(const S: string): TCardinals;
var
  I, K, N: Integer;
  H: Cardinal;
begin
  SetLength(Result, Length(S) div 2 + 1);
  N := 0;
  I := 1;
  while I <= Length(S) do
    if IsWordChar(S[I]) and not ((S[I] >= '0') and (S[I] <= '9')) then
    begin
      K := I;
      while (I <= Length(S)) and IsWordChar(S[I]) do Inc(I);
      if I - K > 1 then
      begin
        H := WordHash(S, K, I - K);
        if not HasHash(CommonHashes, H) then
        begin
          Result[N] := H;
          Inc(N);
        end;
      end;
    end
    else Inc(I);
  if N > 1 then SortCardinals(Result, 0, N - 1);
  K := 0;
  for I := 0 to N - 1 do
    if (I = 0) or (Result[I] <> Result[K - 1]) then
    begin
      Result[K] := Result[I];
      Inc(K);
    end;
  SetLength(Result, K);
end;

{ the share of the words of both that both have (0: none) }
function Likeness(const A, B: TCardinals): Double;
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

procedure MakeCommonHashes;
var
  I: Integer;
begin
  SetLength(CommonHashes, Length(CommonWords));
  for I := 0 to High(CommonWords) do CommonHashes[I] := WordHash(CommonWords[I], 1, Length(CommonWords[I]));
  SortCardinals(CommonHashes, 0, High(CommonHashes));
end;

constructor TFileWindows.Create;
begin
  inherited Create;
  Lines := TStringList.Create;
end;

destructor TFileWindows.Destroy;
begin
  Lines.Free;
  inherited;
end;

{ ---------------------------------------------------------------- TStudioBridge }

constructor TStudioSink.Create(ABridge: TStudioBridge);
begin
  inherited Create;
  FBridge := ABridge;
end;

procedure TStudioSink.EditorChanged(Inserted: Boolean);
begin
  if FBridge.Engine <> nil then FBridge.Engine.Changed(Inserted);
end;

procedure TStudioSink.EditorTyped(Enter: Boolean);
begin
  if FBridge.Engine <> nil then FBridge.Engine.Typed(Enter);
end;

procedure TStudioSink.EditorPlaced(Changed: Boolean);
begin
  if FBridge.Engine <> nil then FBridge.Engine.Placed(Changed);
end;

function TStudioSink.EditorKey(Key: Word; Shift: TShiftState): Boolean;
begin
  Result := (FBridge.Engine <> nil) and FBridge.Engine.KeyDown(Key, Shift);
end;

procedure TStudioSink.EditorTrigger;
begin
  if FBridge.Engine <> nil then FBridge.Engine.Trigger;
end;

procedure TStudioSink.EditorAnswer(const Text: string);
begin
  if FBridge.Engine <> nil then FBridge.Engine.ShowAnswer(Text);
end;

constructor TStudioBridge.Create(const AEd: IKitStudioEditor);
begin
  inherited Create;
  FEd := AEd;
end;

procedure TStudioBridge.Start(AEngine: TInlineEngine);
begin
  inherited;
  FSink := TStudioSink.Create(Self);
  FEd.SetEditorSink(FSink);
end;

procedure TStudioBridge.Stop;
begin
  FEd.SetEditorSink(nil);
  FSink := nil;
  inherited;
end;

function TStudioBridge.Current(out FileName: string): Boolean;
begin
  Result := FEd.EditorFile(FileName);
end;

procedure TStudioBridge.Caret(out Line, Ch: Integer);
begin
  FEd.EditorCaret(Line, Ch);
end;

function TStudioBridge.Selected: Boolean;
begin
  Result := FEd.EditorSelected;
end;

function TStudioBridge.LineCount: Integer;
begin
  Result := FEd.EditorLineCount;
end;

function TStudioBridge.LineText(Line: Integer): string;
begin
  Result := FEd.EditorLine(Line);
end;

procedure TStudioBridge.Insert(const Text: string);
begin
  FEd.EditorInsert(Text);
end;

procedure TStudioBridge.ShowGhost(Line, Ch: Integer; const Text: string);
begin
  FEd.EditorShowGhost(Text);
end;

function TStudioBridge.NewLineIndent(Line, Ch: Integer; out Last: string): Integer;
begin
  Result := FEd.EditorNewLineIndent(Line, Last);
end;

function TStudioBridge.TabWidth: Integer;
begin
  Result := FEd.EditorTabWidth;
end;

function TStudioBridge.Eol: string;
begin
  Result := FEd.EditorEol;
end;

function TStudioBridge.Context(Line, Ch, First, Last: Integer): string;
begin
  Result := FEd.EditorContext(First, Last);
end;

{ ---------------------------------------------------------------- the keys }

constructor TInlineKeys.Create(ABridge: TOtaBridge);
begin
  inherited Create;
  FBridge := ABridge;
end;

function TInlineKeys.GetBindingType: TBindingType;
begin
  Result := btPartial;
end;

function TInlineKeys.GetDisplayName: string;
begin
  Result := 'AI Assistant inline completion';
end;

function TInlineKeys.GetName: string;
begin
  Result := 'D7AiHarness.InlineCompletion';
end;

procedure TInlineKeys.BindKeyboard(const BindingServices: IOTAKeyBindingServices);
begin
  { each key alone (an array of them is a sequence), its shift state as it is }
  BindingServices.AddKeyBinding([ShortCut(VK_TAB, [])], KeyProc, nil, 0);
  BindingServices.AddKeyBinding([ShortCut(VK_ESCAPE, [])], KeyProc, nil, 0);
  BindingServices.AddKeyBinding([ShortCut(VK_RIGHT, [ssCtrl])], KeyProc, nil, 0);
  BindingServices.AddKeyBinding([ShortCut(VK_OEM_6, [ssAlt])], KeyProc, nil, 0);
  BindingServices.AddKeyBinding([ShortCut(VK_OEM_4, [ssAlt])], KeyProc, nil, 0);
  BindingServices.AddKeyBinding([ShortCut(VK_OEM_5, [ssAlt])], KeyProc, nil, 0);
end;

procedure TInlineKeys.KeyProc(const Context: IOTAKeyContext; KeyCode: TShortCut;
  var BindingResult: TKeyBindingResult);
begin
  if (FBridge <> nil) and FBridge.HandleKey(KeyCode) then BindingResult := krHandled
  else BindingResult := krUnhandled;
end;

{ ---------------------------------------------------------------- TOtaBridge }

constructor TOtaBridge.Create;
begin
  inherited Create;
  FKeysIndex := -1;
  FWindows := TStringList.Create;
  FTimer := TTimer.Create(nil);
  FTimer.Enabled := False;
  FTimer.Interval := TickMs;
  FTimer.OnTimer := Tick;
end;

destructor TOtaBridge.Destroy;
var
  I: Integer;
begin
  FTimer.Free;
  for I := 0 to FWindows.Count - 1 do FWindows.Objects[I].Free;
  FWindows.Free;
  inherited;
end;

procedure TOtaBridge.Trace(const S: string);
begin
  FKeyTrace := FKeyTrace + S;
  if Length(FKeyTrace) > 2000 then Delete(FKeyTrace, 1, Length(FKeyTrace) - 1000);
end;

procedure TOtaBridge.Start(AEngine: TInlineEngine);
var
  KS: IOTAKeyboardServices;
begin
  inherited;
  if (FKeysIndex < 0) and Supports(BorlandIDEServices, IOTAKeyboardServices, KS) then
    FKeysIndex := KS.AddKeyboardBinding(TInlineKeys.Create(Self));
  FLastFile := '';
  FTimer.Enabled := True;
end;

procedure TOtaBridge.Stop;
var
  KS: IOTAKeyboardServices;
begin
  FTimer.Enabled := False;
  if (FKeysIndex >= 0) and Supports(BorlandIDEServices, IOTAKeyboardServices, KS) then
    KS.RemoveKeyboardBinding(FKeysIndex);
  FKeysIndex := -1;
  inherited;
end;

procedure TOtaBridge.Polled;
begin
end;

function TOtaBridge.Current(out FileName: string): Boolean;
var
  V: IOTAEditView;
begin
  FileName := '';
  V := TopView;
  Result := (V <> nil) and (V.Buffer <> nil);
  if not Result then Exit;
  FileName := V.Buffer.FileName;
  Result := IsPascalFile(FileName);
end;

procedure TOtaBridge.Caret(out Line, Ch: Integer);
var
  V: IOTAEditView;
  P: TOTAEditPos;
begin
  Line := 0;
  Ch := 0;
  V := TopView;
  if (V = nil) or (V.Buffer = nil) then Exit;
  P := V.CursorPos;
  Line := P.Line;
  Ch := CharIndexOf(V, P.Line, P.Col, BufferLineText(V, P.Line));
end;

function TOtaBridge.Selected: Boolean;
var
  V: IOTAEditView;
begin
  V := TopView;
  Result := (V <> nil) and (V.Block <> nil) and V.Block.IsValid and (V.Block.Size > 0);
end;

function TOtaBridge.LineCount: Integer;
var
  V: IOTAEditView;
begin
  Result := 0;
  V := TopView;
  if (V <> nil) and (V.Buffer <> nil) then Result := V.Buffer.GetLinesInBuffer;
end;

function TOtaBridge.LineText(Line: Integer): string;
begin
  Result := BufferLineText(TopView, Line);
end;

procedure TOtaBridge.Remember(const F: string; const P: TOTAEditPos; const S: string; Lines: Integer);
begin
  FLastFile := F;
  FLastLine := P.Line;
  FLastCol := P.Col;
  FLastText := S;
  FLastLines := Lines;
end;

{ the editor looked at: an edit of the caret's line - a character typed, Enter (a line more, or the line before split),
  something deleted -, a move of the caret alone, the engine told of each }
procedure TOtaBridge.Tick(Sender: TObject);
var
  V: IOTAEditView;
  F, S: string;
  P: TOTAEditPos;
  Lines, OldLine, OldLines: Integer;
  OldText: string;
  SameFile, Edit, TextChanged, Opened: Boolean;
begin
  if Engine = nil then Exit;
  Polled;
  { the code editor shown not there - for a moment while the IDE is busy, or for good: another kind of file or window
    shown -; the suggestion goes only when that lasts (the keys check the caret themselves) }
  if not Current(F) then
  begin
    if FMissingSince = 0 then
    begin
      FMissingSince := GetTickCount;
      Trace('missing ');
    end
    else if (GetTickCount - FMissingSince >= MissingMs) and ((Engine.Shown <> '') or Engine.Working) then
    begin
      Trace('gone ');
      Engine.Clear(False);
      FLastFile := '';
    end;
    Exit;
  end;
  FMissingSince := 0;
  V := TopView;
  P := V.CursorPos;
  S := BufferLineText(V, P.Line);
  Lines := V.Buffer.GetLinesInBuffer;
  SameFile := SameText(F, FLastFile);
  if SameFile and (P.Line = FLastLine) and (P.Col = FLastCol) and (Lines = FLastLines) then
  begin
    if S = FLastText then Exit;
    { blanks after the code the editor dropped behind the caret (RAD Studio trims a line's end, the caret staying in
      its virtual space): the line up to the caret is the same - no change }
    if (TrimRight(S) = TrimRight(FLastText)) and (Length(TrimRight(S)) <= CharIndexOf(V, P.Line, P.Col, S)) then
    begin
      Trace('trimmed ');
      FLastText := S;
      Exit;
    end;
  end;
  OldLine := FLastLine;
  OldText := FLastText;
  OldLines := FLastLines;
  Edit := False;
  TextChanged := False;
  Opened := False;
  { text that went in is typed - also lines the editor put in itself with it (a block it completed after begin, a
    template Tab expanded); the caret on a later line with lines more, or on the next line after the line before was
    split, is Enter. Text that only went out is no typing }
  if SameFile then
    if P.Line = OldLine then
    begin
      TextChanged := (S <> OldText) or (Lines <> OldLines);
      Edit := ((S <> OldText) and (Length(S) > Length(OldText))) or (Lines > OldLines);
    end
    else if P.Line > OldLine then
    begin
      Edit := (Lines > OldLines) or ((P.Line = OldLine + 1) and (BufferLineText(V, OldLine) <> OldText));
      TextChanged := Edit or (Lines <> OldLines);
      { the caret moved, the text as it was, from a line that opens a block onto the blank line under it - a
        template's next field (RAD Studio's if ... then): as after Enter }
      Opened := not TextChanged and (P.Line = OldLine + 1) and (Trim(S) = '') and
        OpensBlock(LastCodeWord(OldText));
    end
    else TextChanged := Lines <> OldLines;
  Trace(Format('tick(%s %d:%d->%d:%d len %d->%d lines %d->%d) ', [ExtractFileName(F), OldLine, FLastCol, P.Line, P.Col,
    Length(OldText), Length(S), OldLines, Lines]));
  Remember(F, P, S, Lines);
  if TextChanged then
  begin
    Engine.Changed(True);
    if Edit then Engine.Typed(P.Line > OldLine);
    Engine.Placed(True);
  end
  else
  begin
    { the move first (it ends what was asked at the line before), then the new line's pause }
    Engine.Placed(False);
    if Opened then Engine.Typed(True);
  end;
end;

procedure TOtaBridge.Insert(const Text: string);
var
  V: IOTAEditView;
  E: IOTASourceEditor;
  L: TStringList;
  All, Ins, F, S: string;
  Off, Line, Len, Ln, Ch: Integer;
  P: TOTAEditPos;
begin
  V := TopView;
  if (V = nil) or not Supports(V.Buffer, IOTASourceEditor, E) then Exit;
  Caret(Ln, Ch);
  P := V.CursorPos;
  All := EditorText(E);
  { the start of the caret's line in the text as it is (CR LF or LF), and its length }
  Off := 0;
  Line := 1;
  while (Line < Ln) and (Off < Length(All)) do
  begin
    Inc(Off);
    if All[Off] = #10 then Inc(Line);
  end;
  if Line < Ln then Exit;
  Len := 0;
  while (Off + Len < Length(All)) and (All[Off + Len + 1] <> #13) and (All[Off + Len + 1] <> #10) do Inc(Len);
  { at the caret's character; in virtual space after spaces up to it, as typing there puts them }
  Ins := Text;
  if Ch > Len then
  begin
    Ins := StringOfChar(' ', Ch - Len) + Ins;
    Inc(Off, Len);
  end
  else Inc(Off, Ch);
  ReplaceText(E, Off, Off, Ins);
  { the caret after it }
  L := TStringList.Create;
  try
    SplitText(Text, L);
    if L.Count <= 1 then P.Col := P.Col + Length(Text)
    else
    begin
      P.Line := P.Line + L.Count - 1;
      P.Col := Length(L[L.Count - 1]) + 1;
    end;
  finally
    L.Free;
  end;
  V.CursorPos := P;
  V.MoveViewToCursor;
  V.Paint;
  { the engine told at once, the timer's next look at the editor the same }
  if Current(F) and (Engine <> nil) then
  begin
    P := V.CursorPos;
    S := BufferLineText(V, P.Line);
    Remember(F, P, S, V.Buffer.GetLinesInBuffer);
    Engine.Changed(True);
    Engine.Placed(True);
  end;
end;

procedure TOtaBridge.ShowGhost(Line, Ch: Integer; const Text: string);
var
  V: IOTAEditView;
begin
  FGhostText := Text;
  FGhostLine := Line;
  FGhostCol := Ch + 1;
  V := TopView;
  if (V <> nil) and (V.Buffer <> nil) then
  begin
    FGhostFile := V.Buffer.FileName;
    FGhostCol := ColumnOf(V, Line, Ch, BufferLineText(V, Line));
  end;
  Repaint;
end;

function TOtaBridge.HandleKey(Key: TShortCut): Boolean;
var
  VK: Word;
  Shift: TShiftState;
begin
  Result := False;
  Trace(ShortCutToText(Key) + ':');
  if Engine = nil then Exit;
  if Key = ShortCut(VK_OEM_5, [ssAlt]) then
  begin
    Engine.Trigger;
    Result := True;
    Exit;
  end;
  if Engine.Shown = '' then
  begin
    Trace('none ');
    Exit;
  end;
  ShortCutToKey(Key, VK, Shift);
  Result := Engine.KeyDown(VK, Shift);
  if Result then Trace('taken ') else Trace('moved ');
end;

{ the unit's interface section for a caret in its implementation, and the most similar lines of the other open Pascal
  files: their windows compared by their words with the lines before the caret }
function TOtaBridge.Context(Line, Ch, First, Last: Integer): string;
var
  F, Text, Key: string;
  Mine, Files, Res: TStringList;
  I, K, Intf, Impl, Best, BestFile: Integer;
  T0: Cardinal;
  Query: TCardinals;
  W: TFileWindows;
  Score, BestScore: Double;
  Found: array of TSnippet;

  { the windows of an open file, made again when its text changed }
  function WindowsOf(const FileName: string): TFileWindows;
  var
    E: IOTASourceEditor;
    S, K: string;
    N, J, A, B: Integer;
  begin
    Result := nil;
    E := FindSourceEditor(FileName);
    if E = nil then Exit;
    S := EditorText(E);
    K := IntToStr(Length(S)) + ':' + IntToStr(WordHash(S, 1, Length(S)));
    N := FWindows.IndexOf(FileName);
    if N >= 0 then
    begin
      Result := TFileWindows(FWindows.Objects[N]);
      if Result.Key = K then Exit;
    end
    else
    begin
      Result := TFileWindows.Create;
      FWindows.AddObject(FileName, Result);
    end;
    Result.Key := K;
    SplitText(S, Result.Lines);
    SetLength(Result.Windows, 0);
    A := 0;
    while A < Result.Lines.Count do
    begin
      B := A + SnippetLines - 1;
      if B >= Result.Lines.Count then B := Result.Lines.Count - 1;
      S := '';
      for J := A to B do S := S + Result.Lines[J] + ' ';
      SetLength(Result.Windows, Length(Result.Windows) + 1);
      Result.Windows[High(Result.Windows)].Line := A + 1;
      Result.Windows[High(Result.Windows)].Words := WordsOf(S);
      Inc(A, SnippetStep);
    end;
  end;

begin
  Result := '';
  if not Current(F) then Exit;
  T0 := GetTickCount;
  Mine := TStringList.Create;
  Files := TStringList.Create;
  Res := TStringList.Create;
  try
    Text := EditorText(FindSourceEditor(F));
    SplitText(Text, Mine);
    { the interface section: from its word to the line before implementation's, above the lines sent }
    Intf := 0;
    Impl := 0;
    for I := 0 to Mine.Count - 1 do
    begin
      K := Length(TrimLeft(Mine[I]));
      if (Intf = 0) and SameText(Trim(Mine[I]), 'interface') then Intf := I + 1
      else if (Intf > 0) and (K >= 14) and SameText(Copy(TrimLeft(Mine[I]), 1, 14), 'implementation') then
      begin
        Impl := I + 1;
        Break;
      end;
    end;
    if (Intf > 0) and (Impl > Intf) and (Line > Impl) and (Intf < First) then
    begin
      K := Impl - 1;
      if K >= First then K := First - 1;
      if K - Intf + 1 > InterfaceLines then K := Intf + InterfaceLines - 1;
      Res.Add('// The interface section of ' + ExtractFileName(F) + ':');
      for I := Intf to K do Res.Add(Mine[I - 1]);
    end;
    { the most similar lines of the other open Pascal files }
    K := Line - SnippetLines + 1;
    if K < 1 then K := 1;
    Key := '';
    for I := K to Line - 1 do Key := Key + Mine[I - 1] + ' ';
    if Line <= Mine.Count then Key := Key + Copy(Mine[Line - 1], 1, Ch);
    Query := WordsOf(Key);
    OpenFiles(Files);
    SetLength(Found, 0);
    for I := 0 to Files.Count - 1 do
    begin
      if (Length(Found) >= MaxFiles) or (GetTickCount - T0 >= ContextMs) then Break;
      if SameText(Files[I], F) or not IsPascalFile(Files[I]) then Continue;
      W := WindowsOf(Files[I]);
      if W = nil then Continue;
      Best := -1;
      BestScore := MinLikeness;
      for K := 0 to High(W.Windows) do
      begin
        Score := Likeness(Query, W.Windows[K].Words);
        if Score >= BestScore then
        begin
          BestScore := Score;
          Best := K;
        end;
      end;
      if Best >= 0 then
      begin
        SetLength(Found, Length(Found) + 1);
        Found[High(Found)].W := W;
        Found[High(Found)].Name := Files[I];
        Found[High(Found)].Line := W.Windows[Best].Line;
        Found[High(Found)].Score := BestScore;
      end;
    end;
    for K := 1 to MaxSnippets do
    begin
      BestFile := -1;
      for I := 0 to High(Found) do
        if (Found[I].W <> nil) and ((BestFile < 0) or (Found[I].Score > Found[BestFile].Score)) then BestFile := I;
      if BestFile < 0 then Break;
      W := Found[BestFile].W;
      Res.Add('// Similar code in ' + ExtractFileName(Found[BestFile].Name) + ', line ' +
        IntToStr(Found[BestFile].Line) + ':');
      for I := Found[BestFile].Line to Found[BestFile].Line + SnippetLines - 1 do
        if I <= W.Lines.Count then Res.Add(W.Lines[I - 1]);
      Found[BestFile].W := nil;
    end;
    while Res.Count > MaxContextLines do Res.Delete(Res.Count - 1);
    if Res.Count > 0 then Result := Res.Text;
  finally
    Res.Free;
    Files.Free;
    Mine.Free;
  end;
end;

{$IFDEF UNICODE}
{ ---------------------------------------------------------------- RAD Studio's drawing }

function EditorSvc(out S: INTACodeEditorServices): Boolean;
begin
  Result := (BorlandIDEServices <> nil) and Supports(BorlandIDEServices, INTACodeEditorServices, S);
end;

function TRadEditorEvents.AllowedEvents: TCodeEditorEvents;
begin
  Result := [cevPaintLineEvents];
end;

function TRadEditorEvents.AllowedLineStages: TPaintLineStages;
begin
  Result := [plsEndPaint];
end;

constructor TRadBridge.Create;
begin
  inherited Create;
  FEventsIndex := -1;
end;

procedure TRadBridge.Start(AEngine: TInlineEngine);
var
  Svc: INTACodeEditorServices;
  N: TRadEditorEvents;
begin
  if (FEventsIndex < 0) and EditorSvc(Svc) then
  begin
    N := TRadEditorEvents.Create;
    N.OnEditorPaintLine := PaintLine;
    FEvents := N;
    FEventsIndex := Svc.AddEditorEventsNotifier(FEvents);
  end;
  inherited;
end;

procedure TRadBridge.Stop;
var
  Svc: INTACodeEditorServices;
begin
  inherited;
  if (FEventsIndex >= 0) and EditorSvc(Svc) then Svc.RemoveEditorEventsNotifier(FEventsIndex);
  FEventsIndex := -1;
  FEvents := nil;
end;

function TRadBridge.EditorControl: TWinControl;
var
  V: IOTAEditView;
  Svc: INTACodeEditorServices;
begin
  Result := nil;
  V := TopView;
  if (V <> nil) and EditorSvc(Svc) then Result := Svc.GetEditorForView(V);
end;

procedure TRadBridge.Repaint;
var
  Svc: INTACodeEditorServices;
begin
  if EditorSvc(Svc) then Svc.InvalidateTopEditor;
end;

procedure TRadBridge.PaintLine(const Rect: TRect; const Stage: TPaintLineStage; const BeforeEvent: Boolean;
  var AllowDefaultPainting: Boolean; const Context: INTACodeEditorPaintContext);
var
  Svc: INTACodeEditorServices;
  L: TStringList;
  K, X: Integer;
  C: TCanvas;
  St: INTACodeEditorState;
  R: TRect;
  Back, OldBrushColor: TColor;
  OldFont: TFont;
  OldBrushStyle: TBrushStyle;
begin
  if (Stage <> plsEndPaint) or BeforeEvent or (FGhostText = '') or (Context = nil) or
    not SameText(Context.FileName, FGhostFile) or not EditorSvc(Svc) then Exit;
  K := Context.LogicalLineNum - FGhostLine;      // 0: the caret's line
  if (K < 0) or (K >= MaxShownLines) then Exit;
  L := TStringList.Create;
  try
    SplitText(FGhostText, L);
    if K >= L.Count then Exit;
    C := Context.Canvas;
    St := Context.EditorState;
    if (C = nil) or (St = nil) then Exit;
    Back := Svc.Options.BackgroundColor[atWhiteSpace];
    { the canvas given back as it was: the editor goes on painting with it }
    OldFont := TFont.Create;
    OldBrushColor := C.Brush.Color;
    OldBrushStyle := C.Brush.Style;
    try
      OldFont.Assign(C.Font);
      { the editor's font as it paints now (its zoom too), plain, grey }
      C.Font.Style := [];
      C.Font.Color := GhostColor(Svc.Options.FontColor[atWhiteSpace], Back);
      if K = 0 then X := St.GetCharacterPosPx(FGhostCol, Context.EditorLineNum).Left
      else
      begin
        { a line below: the box over its own text }
        X := St.GetCharacterPosPx(1, Context.EditorLineNum).Left;
        R := Rect;
        R.Left := St.GetCodeLeftEdge;
        C.Brush.Style := bsSolid;
        C.Brush.Color := Back;
        C.FillRect(R);
      end;
      C.Brush.Style := bsClear;
      if L[K] <> '' then
      begin
        C.TextOut(X, Rect.Top + (Rect.Bottom - Rect.Top - C.TextHeight('Wg')) div 2, L[K]);
        Inc(FPainted);
      end;
    finally
      C.Font.Assign(OldFont);
      C.Brush.Color := OldBrushColor;
      C.Brush.Style := OldBrushStyle;
      OldFont.Free;
    end;
  finally
    L.Free;
  end;
end;

{$ELSE}
{ ---------------------------------------------------------------- Delphi 6's drawing }

constructor TEditorHook.CreateFor(AEditor: TWinControl; ABridge: TD7Bridge);
begin
  inherited Create(nil);
  FEditor := AEditor;
  Bridge := ABridge;
  FOld := AEditor.WindowProc;
  AEditor.WindowProc := WndProc;
  AEditor.FreeNotification(Self);
end;

function TEditorHook.Undo: Boolean;
var
  Mine: TWndMethod;
begin
  Result := True;
  Bridge := nil;
  if FEditor = nil then Exit;
  Mine := WndProc;
  if (TMethod(FEditor.WindowProc).Code = TMethod(Mine).Code) and
    (TMethod(FEditor.WindowProc).Data = TMethod(Mine).Data) then
  begin
    FEditor.WindowProc := FOld;
    FEditor.RemoveFreeNotification(Self);
    FEditor := nil;
  end
  else Result := False;
end;

procedure TEditorHook.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (AComponent = FEditor) then
  begin
    FEditor := nil;
    if Bridge <> nil then Bridge.UnhookEditor;
  end;
end;

procedure TEditorHook.WndProc(var Message: TMessage);
begin
  FOld(Message);
  if (Message.Msg = WM_PAINT) and (Bridge <> nil) and (FEditor <> nil) then Bridge.EditorPainted(FEditor);
end;

function TD7Bridge.EditorControl: TWinControl;
var
  V: IOTAEditView;
  W: INTAEditWindow;
  C: TComponent;
begin
  Result := nil;
  V := TopView;
  if V = nil then Exit;
  W := V.GetEditWindow;
  if (W = nil) or (W.Form = nil) then Exit;
  C := W.Form.FindComponent('Editor');
  if C is TWinControl then Result := TWinControl(C);
end;

procedure TD7Bridge.Stop;
begin
  inherited;
  UnhookEditor;
end;

procedure TD7Bridge.Polled;
begin
  HookEditor;
  if FHook <> nil then Calibrate(TEditorHook(FHook).Editor);
end;

procedure TD7Bridge.Repaint;
var
  Ed: TWinControl;
begin
  if FHook <> nil then Ed := TEditorHook(FHook).Editor else Ed := nil;
  if (Ed <> nil) and Ed.HandleAllocated then InvalidateRect(Ed.Handle, nil, False);
end;

{ the editor window of the view shown hooked, the one before let go }
procedure TD7Bridge.HookEditor;
var
  Ed: TWinControl;
begin
  Ed := EditorControl;
  if (FHook <> nil) and (TEditorHook(FHook).Editor = Ed) then Exit;
  UnhookEditor;
  if Ed <> nil then FHook := TEditorHook.CreateFor(Ed, Self);
end;

procedure TD7Bridge.UnhookEditor;
var
  H: TEditorHook;
begin
  if FHook = nil then Exit;
  H := TEditorHook(FHook);
  FHook := nil;
  { one that has to stay is left passing every message on }
  if H.Undo then H.Free;
  FCalibrated := nil;
end;

procedure TD7Bridge.EditorCells(out LineHeight, CharWidth: Integer);
var
  ES: IOTAEditorServices;
  F: TFont;
  DC: HDC;
  Old: HGDIOBJ;
  TM: TTextMetric;
begin
  LineHeight := 16;
  CharWidth := 8;
  if not Supports(BorlandIDEServices, IOTAEditorServices, ES) or (ES.EditOptions = nil) then Exit;
  F := TFont.Create;
  DC := GetDC(0);
  try
    F.Name := ES.EditOptions.FontName;
    F.Size := ES.EditOptions.FontSize;
    Old := SelectObject(DC, F.Handle);
    GetTextMetrics(DC, TM);
    SelectObject(DC, Old);
    LineHeight := TM.tmHeight + TM.tmExternalLeading + 1;
    CharWidth := TM.tmAveCharWidth;
  finally
    ReleaseDC(0, DC);
    F.Free;
  end;
  if FRowHeight > 0 then LineHeight := FRowHeight;
end;

{ the editor's geometry from the caret, while the editor has the keyboard: a line's height from a move of the caret to
  another line of the same view, then column LeftColumn's left and row TopRow's top }
procedure TD7Bridge.Calibrate(Editor: TWinControl);
var
  V: IOTAEditView;
  Pt: TPoint;
  Cur: TOTAEditPos;
  LH, CW, D, N: Integer;
begin
  if (Editor = nil) or not Editor.HandleAllocated or (GetFocus <> Editor.Handle) or not GetCaretPos(Pt) then Exit;
  V := TopView;
  if V = nil then Exit;
  Cur := V.CursorPos;
  if (FCalibrated = Editor) and (V.TopRow = FSeenTop) and (Cur.Line <> FSeenLine) then
  begin
    D := Pt.Y - FSeenY;
    N := Cur.Line - FSeenLine;
    if (D mod N = 0) and (D div N > 0) then FRowHeight := D div N;
  end;
  FSeenLine := Cur.Line;
  FSeenY := Pt.Y;
  FSeenTop := V.TopRow;
  EditorCells(LH, CW);
  FCodeLeft := Pt.X - (Cur.Col - V.LeftColumn) * CW;
  FRowTop := Pt.Y - (Cur.Line - V.TopRow) * LH;
  FCalibrated := Editor;
end;

{ the suggestion drawn over the editor window after its own painting: its first line at the caret's place, its further
  lines in a box over the lines below; the place is the caret's as Windows has it while the editor has the keyboard,
  else as the caret showed the editor's geometry last }
procedure TD7Bridge.EditorPainted(Editor: TWinControl);
var
  V: IOTAEditView;
  L: TStringList;
  ES: IOTAEditorServices;
  F: TFont;
  DC: HDC;
  OldFont: HGDIOBJ;
  LH, CW, K, X, Y, X1: Integer;
  Back: TColor;
  Brush: HBRUSH;
  R: TRect;
begin
  if (FGhostText = '') or not Editor.HandleAllocated then Exit;
  V := TopView;
  if (V = nil) or (V.Buffer = nil) or not SameText(V.Buffer.FileName, FGhostFile) then Exit;
  Calibrate(Editor);
  if FCalibrated <> Editor then Exit;
  EditorCells(LH, CW);
  if (LH <= 0) or (CW <= 0) then Exit;
  X := FCodeLeft + (FGhostCol - V.LeftColumn) * CW;
  Y := FRowTop + (FGhostLine - V.TopRow) * LH;
  X1 := FCodeLeft + (1 - V.LeftColumn) * CW;
  if not Supports(BorlandIDEServices, IOTAEditorServices, ES) or (ES.EditOptions = nil) then Exit;
  L := TStringList.Create;
  F := TFont.Create;
  HideCaret(Editor.Handle);
  DC := GetDC(Editor.Handle);
  try
    SplitText(FGhostText, L);
    F.Name := ES.EditOptions.FontName;
    F.Size := ES.EditOptions.FontSize;
    { the ground as the editor painted it, right of the caret's line }
    Back := GetPixel(DC, Editor.ClientWidth - 3, Y + LH div 2);
    if Back = TColor(CLR_INVALID) then Back := clWindow;
    OldFont := SelectObject(DC, F.Handle);
    SetBkMode(DC, TRANSPARENT);
    { the text's colour as dark or light as the ground is not }
    if (GetRValue(Back) * 3 + GetGValue(Back) * 6 + GetBValue(Back)) div 10 > 128 then
      SetTextColor(DC, ColorToRGB(GhostColor(clBlack, Back)))
    else SetTextColor(DC, ColorToRGB(GhostColor(clWhite, Back)));
    { nothing over the gutter }
    IntersectClipRect(DC, FCodeLeft, 0, Editor.ClientWidth, Editor.ClientHeight);
    Brush := CreateSolidBrush(ColorToRGB(Back));
    try
      for K := 0 to L.Count - 1 do
      begin
        if K >= MaxShownLines then Break;
        if (Y + K * LH < 0) or (Y + K * LH >= Editor.ClientHeight) then Continue;
        if K > 0 then
        begin
          { a line below: the box over its own text }
          R := Rect(FCodeLeft, Y + K * LH, Editor.ClientWidth, Y + (K + 1) * LH);
          if R.Left < 0 then R.Left := 0;
          FillRect(DC, R, Brush);
        end;
        if L[K] <> '' then
        begin
          if K = 0 then TextOut(DC, X, Y, PChar(L[K]), Length(L[K]))
          else TextOut(DC, X1, Y + K * LH, PChar(L[K]), Length(L[K]));
          Inc(FPainted);
        end;
      end;
    finally
      DeleteObject(Brush);
      SelectObject(DC, OldFont);
    end;
  finally
    ReleaseDC(Editor.Handle, DC);
    ShowCaret(Editor.Handle);
    F.Free;
    L.Free;
  end;
end;
{$ENDIF}

{ ---------------------------------------------------------------- the bridge of the IDE }

function NewEditorBridge: TInlineBridge;
var
  S: IKitStudioEditor;
  {$IFDEF UNICODE}
  Svc: INTACodeEditorServices;
  {$ENDIF}
begin
  Result := nil;
  if BorlandIDEServices = nil then Exit;
  if StudioEditor(S) then Result := TStudioBridge.Create(S)
  { a D6 Studio without the service: its editor is no editor a bridge of the Open Tools API can draw in }
  else if KitInD7Studio then Exit
  {$IFDEF UNICODE}
  else if EditorSvc(Svc) then Result := TRadBridge.Create;
  {$ELSE}
  else Result := TD7Bridge.Create;
  {$ENDIF}
end;

function EditorBridgeAvailable: Boolean;
var
  S: IKitStudioEditor;
  {$IFDEF UNICODE}
  Svc: INTACodeEditorServices;
  {$ENDIF}
begin
  Result := False;
  if BorlandIDEServices = nil then Exit;
  if StudioEditor(S) then Result := True
  else if KitInD7Studio then Exit
  {$IFDEF UNICODE}
  else Result := EditorSvc(Svc);
  {$ELSE}
  else Result := True;
  {$ENDIF}
end;

initialization
  MakeCommonHashes;
end.
