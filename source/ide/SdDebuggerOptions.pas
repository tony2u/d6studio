{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDebuggerOptions;

{ D6 Studio - the debugger's options (Tools | Debugger Options): Delphi 6's pages General, Event Log,
  Language Exceptions, OS Exceptions and
  Integrated debugging. Kept in [Debugger] and its sections of the settings; what they lack
  comes from the user's Delphi 6 (HKCU\Software\Borland\Delphi\7.0\Debugging, Delphi's names)
  and else from Delphi 6's defaults. }

interface

uses
  SysUtils, Classes, Graphics, IniFiles, SdDbgEval;

type
  { the kinds of the Event Log's messages: the Messages check boxes and the colours }
  TEventKind = (ekBreakpoint, ekProcess, ekThread, ekModule, ekOutput, ekWindow, ekComment);

  TEventColor = record
    Fore, Back: TColor;
  end;

  { an exception class of Language Exceptions: ignored while checked }
  TLangException = record
    Name: string;
    Ignored: Boolean;
  end;

  { a range of OS exception codes: who handles it, how the program goes on }
  TOSExceptionRule = record
    Low, High: Cardinal;
    Name: string;
    UserHandles: Boolean;            // Handled by: User program (no stop); else Debugger
    RunHandled: Boolean;             // On resume: Run handled; else Run unhandled
  end;
  TOSExceptionRules = array of TOSExceptionRule;

  TDebuggerOptions = record
    Integrated: Boolean;
    { General }
    TD32Keys, RearrangeMenu, MarkReadOnly, SideEffects, NoMultipleEvaluators,
      DebugSpawned, COMCrossProcess: Boolean;
    SymbolPath, DCUPath: string;
    InspShowInherited, InspQualifiedNames, InspSortByName: Boolean;
    { the values of the variables at the ends of the code editor's lines while the program is stopped, each
      cut to InlineValueLength characters }
    InlineValues: Boolean;
    InlineValueLength: Integer;
    { Edit and Continue: Run and the steps apply the code changed while the program stands first }
    ApplyOnRun: Boolean;
    { Visualizers: the ones the views show values with }
    Visualizers: array[TDbgVisualizer] of Boolean;
    { Event Log }
    LogClearOnRun, LogUnlimited, LogProcessInfo, LogUseColors: Boolean;
    { first chance exceptions raised in Windows' own modules, which Windows handles itself: logged too }
    LogSystemExceptions: Boolean;
    LogLength: Integer;
    LogKinds: array[TEventKind] of Boolean;
    LogColors: array[TEventKind] of TEventColor;
    { Language Exceptions }
    StopOnDelphi, StopOnCpp: Boolean;
    LangExceptions: array of TLangException;
    { OS Exceptions }
    OSExceptions: TOSExceptionRules;
  end;

const
  MinInlineValueLength = 10;        // an inline value cut shorter says nothing
  EventKindNames: array[TEventKind] of string = ('Breakpoint Message', 'Process Message',
    'Thread Message', 'Module Message', 'Output Message', 'Window Message', 'Comment');
  { the visualizers as the Visualizers page lists them, and what each shows }
  VisualizerNames: array[TDbgVisualizer] of string = (
    'Date and time (TDateTime, TDate, TTime, TFileTime, TSystemTime)', 'TColor', 'TStrings', 'Variant', 'Sets',
    'Components, controls, menu items and exceptions',
    'Lists and collections (TList, TObjectList, TCollection, TInterfaceList, TBits)',
    'Streams', 'Interfaces', 'TRect, TPoint, TSize', 'TGUID', 'HRESULT', 'TFont, TPen, TBrush, pictures', 'TThread',
    'Window handles (HWND)', 'Byte arrays', 'Datasets and fields', 'Event handlers', 'Tree and list items',
    'Window messages', 'Registry and ini files');
  VisualizerHints: array[TDbgVisualizer] of string = (
    'TDateTime, TDate and TTime values in Windows'' short date and long time formats, the number after them ' +
      'in brackets. The type is the one the source declares at the line the program stopped on, through its ' +
      'aliases (type TMyDate = TDateTime). A TFileTime ' +
      'as local time and as UTC, a TSystemTime as a date and time.',
    'TColor values by their names (clRed, clBtnFace), or as $00BBGGRR, with a swatch of the colour in the ' +
      'Watch List, Local Variables and the value tip.',
    'A TStringList''s number of lines and its first lines; opened, its lines come before its fields, a line''s ' +
      'object after it. Another TStrings shows its lines where function calls are allowed: Evaluate/Modify, the ' +
      'Debug Inspector, a watch with Allow Function Calls.',
    'A Variant''s type after its value (''text'' (varString)), a varDate as a date, a variant array''s element ' +
      'type and bounds; opened, a variant array''s elements - of more dimensions, its slices along the first.',
    'A set opens into its members: every value of an enumeration with True or False, as the Object Inspector ' +
      'shows a set; the members of another set.',
    'A component by its name and class (Button1: TButton), a control with its text, its place and size and ' +
      'whether it is hidden (Button1: TButton ''OK'' (10, 20, 75 x 25)), a menu item with its caption, an ' +
      'exception by its class and message (EConvertError(''...'')).',
    'A TList''s, TObjectList''s or TCollection''s number of items and its first items; opened, its items come ' +
      'before its fields. The items of a TObjectList and a TCollection are shown as objects, a TInterfaceList''s ' +
      'as the objects behind them. A TBits'' size and ' +
      'the bits that are set.',
    'A stream''s size and position (TMemoryStream(Size 1024, Position 16)), a file stream''s file too. Another ' +
      'stream shows them where function calls are allowed: Evaluate/Modify, the Debug Inspector, a watch with ' +
      'Allow Function Calls.',
    'The object behind an interface (IShape -> TSquare($...)); opened, the object''s fields. Only for ' +
      'interfaces a Delphi class implements.',
    'A TRect''s corners and size ((10, 20)-(110, 70) 100 x 50), a TPoint''s coordinates, a TSize''s width and ' +
      'height.',
    'A TGUID in its text form, with the name of the interface or class Windows'' registry has for it.',
    'An HRESULT by its name when it is a well-known one, its number and Windows'' message for it ' +
      '(E_NOINTERFACE ($80004002): No such interface supported).',
    'A font''s name, size, style and colour, a pen''s style, width and colour, a brush''s style and colour, with ' +
      'a swatch of the colour; a bitmap''s size and bits per pixel, an icon''s size, a picture''s graphic.',
    'A thread''s ID and whether it runs, is suspended, terminated or finished.',
    'A window handle''s window class and text ($0001A2B3 (Button ''OK'')), or (no window).',
    'An array of Byte in hexadecimal, then as text: 48 65 6C 6C 6F |Hello|.',
    'Where function calls are allowed: a dataset''s record and number of records - opened, its fields -, a ' +
      'field''s name and value (CustomerName = ''Smith'').',
    'An event (a method pointer) as its object''s method: Form1.Button1Click instead of the routine and an ' +
      'address.',
    'A tree node''s text and data (TTreeNode(''Root'', Data $00000007)), a list item''s caption, data and ' +
      'sub-items.',
    'TMessage, TMsg and the TWM... records by the message''s name and parameters: a mouse message''s place and ' +
      'keys (WM_LBUTTONDOWN (X 20, Y 16, MK_LBUTTON)), another''s WParam and LParam; the VCL''s CM_ and CN_ ' +
      'messages, registered messages by their names.',
    'A registry key''s root and path (TRegistry(HKEY_CURRENT_USER\Software\MyApp)), an HKEY by its name, an ini ' +
      'file''s name; a TMemIniFile''s sections, opened with their values.');

var
  DebuggerOptions: TDebuggerOptions;

procedure LoadDebuggerOptions(Ini: TCustomIniFile);
procedure SaveDebuggerOptions(Ini: TCustomIniFile);
{ the rule of an OS exception code; False: none }
function FindOSRule(Code: Cardinal; var Rule: TOSExceptionRule): Boolean;
{ a rule for the codes Lo..Hi at the end of Rules }
procedure AddOSRule(var Rules: TOSExceptionRules; Lo, Hi: Cardinal; const Name: string;
  UserHandles, RunHandled: Boolean);
{ the class names that do not stop the program (Language Exceptions, checked) }
procedure IgnoredExceptionNames(L: TStrings);
{ a length of an inline value that says something: N, at least MinInlineValueLength }
function ValidInlineValueLength(N: Integer): Integer;
{ the visualizers switched on (Debugger Options | Visualizers) }
function DebuggerVisualizers: TDbgVisualizers;

implementation

uses
  SdSettings;

const
  SecDebugger = 'Debugger';
  SecLang = 'Debugger Language Exceptions';
  SecOS = 'Debugger OS Exceptions';
  { the one key of an emptied list: a section without keys is no section, and the defaults would
    come back }
  EmptyListKey = '(none)';

{ the OS exceptions of Windows: the faults D6 Studio's debugger names stop (Debugger), the
  others go to the program; all run unhandled }
procedure FactoryOS(var O: TDebuggerOptions);

  procedure Add(Code: Cardinal; const Name: string; User: Boolean);
  begin
    AddOSRule(O.OSExceptions, Code, Code, Name, User, False);
  end;

begin
  SetLength(O.OSExceptions, 0);
  Add($C0000005, 'Access violation', False);
  Add($C000008C, 'Array bounds exceeded', False);
  Add($80000002, 'Datatype misalignment', True);
  Add($C000008D, 'Float denormal operand', False);
  Add($C000008E, 'Float divide by zero', False);
  Add($C000008F, 'Float inexact result', False);
  Add($C0000090, 'Float invalid operation', False);
  Add($C0000091, 'Float overflow', False);
  Add($C0000092, 'Float stack check', False);
  Add($C0000093, 'Float underflow', False);
  Add($80000001, 'Guard page violation', True);
  Add($C000001D, 'Illegal instruction', False);
  Add($C0000006, 'In page error', True);
  Add($C0000094, 'Integer divide by zero', False);
  Add($C0000095, 'Integer overflow', False);
  Add($C0000026, 'Invalid disposition', True);
  Add($C0000008, 'Invalid handle', True);
  Add($C0000025, 'Noncontinuable exception', True);
  Add($C0000096, 'Privileged instruction', False);
  Add($C00000FD, 'Stack overflow', False);
  Add($40010005, 'Control-C', True);
  Add($40010008, 'Control-Break', True);
end;

function DebuggerVisualizers: TDbgVisualizers;
var
  V: TDbgVisualizer;
begin
  Result := [];
  for V := Low(V) to High(V) do
    if DebuggerOptions.Visualizers[V] then Include(Result, V);
end;

function ValidInlineValueLength(N: Integer): Integer;
begin
  if N < MinInlineValueLength then Result := MinInlineValueLength else Result := N;
end;

procedure Factory(var O: TDebuggerOptions);
var
  K: TEventKind;
  V: TDbgVisualizer;
begin
  O.Integrated := True;
  O.TD32Keys := False;
  O.RearrangeMenu := True;
  O.MarkReadOnly := False;
  O.SideEffects := False;
  O.NoMultipleEvaluators := False;
  O.DebugSpawned := False;
  O.COMCrossProcess := False;
  O.SymbolPath := '';
  O.DCUPath := '$(DELPHI)\Lib\Debug';
  O.InspShowInherited := False;
  O.InspQualifiedNames := False;
  O.InspSortByName := False;
  O.InlineValues := True;
  O.InlineValueLength := 40;
  O.ApplyOnRun := True;
  for V := Low(V) to High(V) do O.Visualizers[V] := True;
  O.LogClearOnRun := False;
  O.LogUnlimited := False;
  O.LogProcessInfo := True;
  O.LogUseColors := False;
  O.LogSystemExceptions := False;
  O.LogLength := 100;
  for K := Low(K) to High(K) do
  begin
    O.LogKinds[K] := True;
    O.LogColors[K].Fore := clWindowText;
    O.LogColors[K].Back := clWindow;
  end;
  O.LogKinds[ekThread] := False;
  O.LogKinds[ekModule] := False;
  O.LogKinds[ekWindow] := False;
  O.StopOnDelphi := True;
  O.StopOnCpp := True;
  SetLength(O.LangExceptions, 1);
  O.LangExceptions[0].Name := 'EAbort';
  O.LangExceptions[0].Ignored := True;
  FactoryOS(O);
end;

{ the values of [Debugger] (Delphi's names): each key once, for reading and writing }
function DebuggerTable(var O: TDebuggerOptions): TSdOptions;
const
  VisualizerKeys: array[TDbgVisualizer] of string = ('Date Time', 'Color', 'Strings', 'Variant', 'Set', 'Objects',
    'Lists', 'Streams', 'Interfaces', 'Geometry', 'GUID', 'HRESULT', 'Graphics', 'Threads', 'Windows', 'Bytes',
    'Data', 'Events', 'Items', 'Messages', 'Settings');
var
  K: TEventKind;
  V: TDbgVisualizer;
begin
  Result := nil;
  AddOptions(Result, [
    OptBool('Integrated Debugging', O.Integrated),
    OptBool('Map TD32 Keystrokes', O.TD32Keys),
    OptBool('Rearrange Editor Local Menu', O.RearrangeMenu),
    OptBool('Mark Buffers Read Only', O.MarkReadOnly),
    OptBool('Allow Side Effects', O.SideEffects),
    OptBool('Disable Multiple Evaluators', O.NoMultipleEvaluators),
    OptBool('Debug Spawned Processes', O.DebugSpawned),
    OptBool('COM Cross Process', O.COMCrossProcess),
    OptStr('Debug Symbols Search Path', O.SymbolPath),
    OptStr('Debug DCUs Path', O.DCUPath),
    OptBool('Inspector Show Inherited', O.InspShowInherited),
    OptBool('Inspector Qualified Names', O.InspQualifiedNames),
    OptBool('Inspector Sort By Name', O.InspSortByName),
    OptBool('Show Values Inline', O.InlineValues),
    OptInt('Inline Value Length', O.InlineValueLength),
    OptBool('Apply Code Changes On Run', O.ApplyOnRun),
    OptBool('Clear Log On Run', O.LogClearOnRun),
    OptBool('Unlimited Log', O.LogUnlimited),
    OptBool('Log Process Info', O.LogProcessInfo),
    OptBool('Use Log Colors', O.LogUseColors),
    OptBool('Log System Exceptions', O.LogSystemExceptions),
    OptInt('Log Length', O.LogLength)]);
  for K := Low(K) to High(K) do
    AddOptions(Result, [
      OptBool('Log ' + EventKindNames[K], O.LogKinds[K]),
      OptColor(EventKindNames[K] + ' Foreground', O.LogColors[K].Fore),
      OptColor(EventKindNames[K] + ' Background', O.LogColors[K].Back)]);
  for V := Low(V) to High(V) do
    AddOptions(Result, [OptBool('Visualizer ' + VisualizerKeys[V], O.Visualizers[V])]);
  AddOptions(Result, [
    OptBool('Stop On Delphi Exceptions', O.StopOnDelphi),
    OptBool('Stop On C++ Exceptions', O.StopOnCpp)]);
end;

procedure LoadDebuggerOptions(Ini: TCustomIniFile);
var
  O: TDebuggerOptions;
  S: TDelphiValues;
  L, F: TStringList;
  I: Integer;
begin
  Factory(O);
  { the values of [Debugger] (Delphi's names) }
  S := TDelphiValues.Create(Ini, SecDebugger);
  try
    ReadOptions(DebuggerTable(O), Ini, SecDebugger, [S]);
    O.LogKinds[ekComment] := True;
  finally
    S.Free;
  end;
  if O.LogLength < 1 then O.LogLength := 100;
  L := TStringList.Create;
  F := TStringList.Create;
  try
    if Ini.SectionExists(SecLang) then
    begin
      Ini.ReadSection(SecLang, L);
      if L.IndexOf(EmptyListKey) >= 0 then L.Delete(L.IndexOf(EmptyListKey));
      SetLength(O.LangExceptions, L.Count);
      for I := 0 to L.Count - 1 do
      begin
        O.LangExceptions[I].Name := L[I];
        O.LangExceptions[I].Ignored := Ini.ReadBool(SecLang, L[I], True);
      end;
    end;
    if Ini.SectionExists(SecOS) then
    begin
      Ini.ReadSection(SecOS, L);
      SetLength(O.OSExceptions, 0);
      for I := 0 to L.Count - 1 do
      begin
        { Item=low,high,user,handled,name }
        F.CommaText := Ini.ReadString(SecOS, L[I], '');
        if F.Count < 5 then Continue;
        AddOSRule(O.OSExceptions, Cardinal(StrToInt64Def('$' + F[0], 0)), Cardinal(StrToInt64Def('$' + F[1], 0)),
          F[4], F[2] = '1', F[3] = '1');
      end;
    end;
  finally
    F.Free;
    L.Free;
  end;
  DebuggerOptions := O;
end;

procedure SaveDebuggerOptions(Ini: TCustomIniFile);
var
  I: Integer;
  F: TStringList;
begin
  WriteOptions(DebuggerTable(DebuggerOptions), Ini, SecDebugger);
  with DebuggerOptions do
  begin
    Ini.EraseSection(SecLang);
    for I := 0 to High(LangExceptions) do Ini.WriteBool(SecLang, LangExceptions[I].Name, LangExceptions[I].Ignored);
    if Length(LangExceptions) = 0 then Ini.WriteString(SecLang, EmptyListKey, '');
    Ini.EraseSection(SecOS);
    F := TStringList.Create;
    try
      for I := 0 to High(OSExceptions) do
      begin
        F.Clear;
        F.Add(IntToHex(OSExceptions[I].Low, 8));
        F.Add(IntToHex(OSExceptions[I].High, 8));
        F.Add(IntToStr(Ord(OSExceptions[I].UserHandles)));
        F.Add(IntToStr(Ord(OSExceptions[I].RunHandled)));
        F.Add(OSExceptions[I].Name);
        Ini.WriteString(SecOS, 'Item' + IntToStr(I), F.CommaText);
      end;
      if Length(OSExceptions) = 0 then Ini.WriteString(SecOS, EmptyListKey, '');    // read as no rule
    finally
      F.Free;
    end;
  end;
end;

procedure AddOSRule(var Rules: TOSExceptionRules; Lo, Hi: Cardinal; const Name: string;
  UserHandles, RunHandled: Boolean);
var
  N: Integer;
begin
  N := Length(Rules);
  SetLength(Rules, N + 1);
  Rules[N].Low := Lo;
  Rules[N].High := Hi;
  Rules[N].Name := Name;
  Rules[N].UserHandles := UserHandles;
  Rules[N].RunHandled := RunHandled;
end;

function FindOSRule(Code: Cardinal; var Rule: TOSExceptionRule): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(DebuggerOptions.OSExceptions) do
    if (Code >= DebuggerOptions.OSExceptions[I].Low) and (Code <= DebuggerOptions.OSExceptions[I].High) then
    begin
      Rule := DebuggerOptions.OSExceptions[I];
      Result := True;
      Exit;
    end;
  Result := False;
end;

procedure IgnoredExceptionNames(L: TStrings);
var
  I: Integer;
begin
  L.Clear;
  for I := 0 to High(DebuggerOptions.LangExceptions) do
    if DebuggerOptions.LangExceptions[I].Ignored then L.Add(DebuggerOptions.LangExceptions[I].Name);
end;

initialization
  Factory(DebuggerOptions);

end.