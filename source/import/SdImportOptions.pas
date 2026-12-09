{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdImportOptions;

{ Tools | Import Delphi 6 Settings - Delphi 6's option values into D6Studio.ini: Environment,
  Editor and Debugger Options, the To-Do List's filters; the Tools menu; the history lists and the
  recent files.

  Where D6 Studio reads a value in Delphi 6's layout (TDelphiValues: [Editor], [Debugger],
  [Editor Source Options\<ID>], [ToDo List]) the key keeps Delphi's name and text; its own keys
  ([Environment], [Designer] ...) get the value converted - flags as 1 / 0. Delphi 6's editor
  colours become D6 Studio's colour theme in use (ImportColors, SdEditorThemes). A value of
  Delphi 6 replaces D6 Studio's; lists (tools, histories) are merged. D6 Studio reads none of these
  options from Delphi 6's key: a value its settings lack is its own default.

  Each procedure imports the parts of its group that the run takes (SdImportCore.Wanted); the tools
  are items that can be left out one by one (SdImportCore.ItemExcluded), which ListTools gives to
  SdImportCore.ListItems. }

interface

uses
  Classes;

procedure ImportEnvironment;
procedure ImportEditor;
procedure ImportDebugger;
procedure ImportTools;
procedure ImportHistory;

{ the items of the part tools (SdImportCore.ListItems) }
procedure ListTools(List: TStrings);

implementation

uses
  SysUtils, Graphics, SdDelphiDir, SdImportCore, SdEditorThemes;

type
  { how a value of Delphi 6 becomes D6 Studio's: as it is, a flag 1 / 0, a path ($(DELPHI)\...),
    a list of paths, a full file name (no macro) }
  TConv = (cvText, cvFlag, cvPath, cvPathList, cvFile);

const
  { the values of [Editor] in Delphi's names: Editor\Options, Code Insight (its colours are the
    theme's: ImportColors) }
  EditorNames = 'Insert|Cursor Through Tabs|Group Undo|Cursor Beyond EOF|Undo After Save|' +
    'BRIEF RegEx|Persistent Blocks|Overwrite Blocks|Double Click Line|Find Text At Cursor|' +
    'Force Cut Copy Enabled|Preserve Line Ends|Find AutoCompletes|Undo Limit|BRIEF Cursor Shapes|' +
    'Create Backup File|Sort Pages Menu|Visible Right Margin|Right Margin|Visible Gutter|' +
    'Gutter Width|Editor Font|Font Size';
  InsightNames = 'Auto Code Completions|Auto Code Parameters|Declaration Information|' +
    'Code Complete Delay';
  { the keymappings of D6 Studio (SdKeymaps), Delphi 6's names }
  KeymapNames = 'Default|IDE Classic|BRIEF Emulation|Epsilon|Visual Studio Emulation|' +
    'Visual Basic Emulation|New IDE Emacs';
  { the theme Delphi 6's colours make when they are no built-in theme's }
  Delphi7ThemeName = 'Delphi 6';
  { D6 Studio's colours before themes: [Editor Highlight] and these keys of [Editor] }
  OldHighlightSection = 'Editor Highlight';
  OldScrollBarKey = 'ScrollBarColor';
  { a file type's values ([Editor Source Options\<ID>], Editor\Source Options\<ID>) }
  FileTypeNames = 'Source Option Name|File Extensions|Syntax Highlighter ID|Auto Indent|' +
    'Backspace Unindents|Keep Trailing Blanks|Optimal Fill|Smart Tab|Tab Character|' +
    'Use Syntax Highlight|Show tab character|Show space character|Block Indent|Tab Stops';
  { the values of [Debugger] in Delphi's names (Debugging), without the event log's }
  DebuggerNames = 'Integrated Debugging|Map TD32 Keystrokes|Rearrange Editor Local Menu|' +
    'Mark Buffers Read Only|Allow Side Effects|Disable Multiple Evaluators|Debug Spawned Processes|' +
    'COM Cross Process|Inspector Show Inherited|Inspector Qualified Names|Inspector Sort By Name|' +
    'Stop On Delphi Exceptions|Stop On C++ Exceptions';
  { ... the event log's (Debugger Options | Event Log), without its kinds' }
  EventLogNames = 'Clear Log On Run|Unlimited Log|Log Process Info|Use Log Colors|Log Length';
  { the kinds of the event log: Log <kind>, <kind> Foreground, <kind> Background }
  LogKinds = 'Breakpoint Message|Process Message|Thread Message|Module Message|Output Message|' +
    'Window Message|Comment';
  { the Object Inspector's colours of Delphi 6 (D6 Studio's OIColor0, 2 .. 7: Gutter has none) }
  OIColorValues: array[0..6] of string = ('Background Color', 'Category Color', 'Column Name Color',
    'Column Value Color', 'Non Default Color', 'Reference Color', 'Readonly Property Color');
  OIColorKeys: array[0..6] of string = ('OIColor0', 'OIColor2', 'OIColor3', 'OIColor4', 'OIColor5',
    'OIColor6', 'OIColor7');
  { ... their defaults (Environment Options | Object Inspector | Default colors and settings) }
  OIColorDefaults: array[0..6] of string = ('clBtnFace', 'clMaroon', 'clBtnText', 'clNavy', 'clNavy',
    'clMaroon', 'clGrayText');

procedure Split(const S: string; List: TStrings);
begin
  List.Text := StringReplace(S, '|', #13#10, [rfReplaceAll]);
end;

function InList(const S, Names: string): Boolean;
begin
  Result := Pos('|' + LowerCase(S) + '|', '|' + LowerCase(Names) + '|') > 0;
end;

function FlagText(const V: string): string;
begin
  if SameText(V, 'True') or SameText(V, 'Yes') or (StrToIntDef(V, 0) <> 0) then Result := '1'
  else Result := '0';
end;

function Convert(const V: string; Conv: TConv): string;
begin
  case Conv of
    cvFlag: Result := FlagText(V);
    cvPath: Result := StudioPath(V);
    cvPathList: Result := StudioPathList(V);
    cvFile: Result := ExpandDelphiMacros(V);
  else
    Result := V;
  end;
end;

{ the values Names ('|' separated) of Delphi's key SubKey into Section, under the same names }
procedure CopySame(const SubKey, Section, Names: string);
var
  L: TStringList;
  I: Integer;
  V: string;
begin
  L := TStringList.Create;
  try
    Split(Names, L);
    for I := 0 to L.Count - 1 do
      if FindDelphiValue(SubKey, L[I], V) then SetSetting(Section, L[I], V);
  finally
    L.Free;
  end;
end;

{ Pairs: Delphi's name, D6 Studio's key, ... }
procedure CopyMapped(const SubKey, Section: string; const Pairs: array of string; Conv: TConv);
var
  I: Integer;
  V: string;
begin
  I := 0;
  while I < High(Pairs) do
  begin
    if FindDelphiValue(SubKey, Pairs[I], V) then SetSetting(Section, Pairs[I + 1], Convert(V, Conv));
    Inc(I, 2);
  end;
end;

{ a choice of Delphi's as text: the index of the first of Choices the text contains }
procedure CopyChoice(const SubKey, Name, Section, Key: string; const Choices: array of string);
var
  I: Integer;
  V: string;
begin
  if not FindDelphiValue(SubKey, Name, V) then Exit;
  for I := 0 to High(Choices) do
    if Pos(UpperCase(Choices[I]), UpperCase(V)) > 0 then
    begin
      SetSetting(Section, Key, IntToStr(I));
      Exit;
    end;
end;

{ --- the library --- }

{ Current with the folders of Delphi's list added that it lacks }
function MergeFolders(const Current, Delphi: string): string;
var
  Cur, Add: TStringList;
  I, K: Integer;
  P: string;
  Found: Boolean;
begin
  Cur := TStringList.Create;
  Add := TStringList.Create;
  try
    SplitList(Current, Cur);
    SplitList(Delphi, Add);
    for I := 0 to Add.Count - 1 do
    begin
      P := StudioPath(Add[I]);
      Found := False;
      for K := 0 to Cur.Count - 1 do
        if SamePath(Cur[K], P) then Found := True;
      if not Found then Cur.Add(P);
    end;
    Result := JoinList(Cur);
  finally
    Add.Free;
    Cur.Free;
  end;
end;

{ --- Environment, Editor and Debugger Options --- }

{ a flag of Delphi 6's key (True, Yes, 1); False when it is not there }
function DelphiFlag(const SubKey, Name: string): Boolean;
var
  V: string;
begin
  Result := FindDelphiValue(SubKey, Name, V) and (FlagText(V) = '1');
end;

{ D6 Studio's colours of before themes go: Delphi 6's take their place }
procedure DropOldColors;
var
  E: TEditorElement;

  procedure Drop(const Key: string);
  begin
    if not StudioSettings.ValueExists('Editor', Key) then Exit;
    StudioSettings.DeleteKey('Editor', Key);
    Inc(SettingsChanged);
    Say(Format('[Editor] %s removed (a colour of before themes)', [Key]));
  end;

begin
  if StudioSettings.SectionExists(OldHighlightSection) then
  begin
    StudioSettings.EraseSection(OldHighlightSection);
    Inc(SettingsChanged);
    Say(Format('[%s] removed (the colours of before themes)', [OldHighlightSection]));
  end;
  Drop(OldScrollBarKey);
  Drop(DelphiInsightBackKey);
  for E := Low(DelphiSymbolKeys) to High(DelphiSymbolKeys) do Drop(DelphiSymbolKeys[E]);
end;

{ Delphi 6's editor colours - its Color page's elements (Editor\Highlight: a colour's text,
  "Use defaults for" as Delphi 6's factory colour) and its completion list's (Code Insight) - as D6
  Studio's colour theme in use: the built-in theme that has the same colours (Delphi 6's Classic is
  D6 Studio's), else the user's theme "Delphi 6", made anew. What Delphi 6 has no element for - the
  frame, the highlights - is the theme's Default. }
procedure ImportColors;
var
  D: TDelphiColors;
  DE: TDelphiElement;
  C, B: TEditorColors;
  E: TEditorElement;
  K, Fore, Back, V, Name: string;
  Lines: TStringList;
  Same: Boolean;
begin
  if not DelphiKeyExists('Editor\Highlight') then
  begin
    Say('Delphi 6 has no editor colours');
    Exit;
  end;
  for DE := Low(DE) to High(DE) do
  begin
    FillChar(D[DE], SizeOf(D[DE]), 0);
    K := 'Editor\Highlight\' + DelphiElementKeys[DE];
    if not FindDelphiValue(K, 'Foreground Color New', Fore) or not FindDelphiValue(K, 'Background Color New', Back) then
      Continue;
    D[DE].Fore := ThemeTextColor(Fore);
    D[DE].Back := ThemeTextColor(Back);
    D[DE].Bold := DelphiFlag(K, 'Bold');
    D[DE].Italic := DelphiFlag(K, 'Italic');
    D[DE].Underline := DelphiFlag(K, 'Underline');
    D[DE].DefaultFore := DelphiFlag(K, 'Default Foreground');
    D[DE].DefaultBack := DelphiFlag(K, 'Default Background');
    D[DE].Present := (D[DE].Fore <> clDefault) and (D[DE].Back <> clDefault);
  end;
  { the completion list starts as Delphi 6's defaults (Light's): its own colours, where it has them }
  BuiltinThemeColors(DefaultThemeName, B);
  DefaultColors(C);
  for E := eeCompletion to eeCompAbstract do C[E] := B[E];
  ColorsFromDelphi(D, C);
  for E := Low(DelphiSymbolKeys) to High(DelphiSymbolKeys) do
    if FindDelphiValue('Code Insight', DelphiSymbolKeys[E], V) and (ThemeTextColor(V) <> clDefault) then
      C[E].Fore := ThemeTextColor(V);
  if FindDelphiValue('Code Insight', DelphiInsightBackKey, V) and (ThemeTextColor(V) <> clDefault) then
    C[eeCompletion].Back := ThemeTextColor(V);
  DropOldColors;
  Name := BuiltinThemeOf(C);
  if Name <> '' then
    Say(Format('Delphi 6''s colours are D6 Studio''s theme %s', [Name]))
  else
  begin
    { Delphi 6's colours are the editor's own defaults - nothing was set there: no theme of them
      (a theme with no colours would leave the editor without syntax colours) }
    DefaultColors(B);
    Same := True;
    for E := Low(E) to High(E) do
      if (C[E].Fore <> B[E].Fore) or (C[E].Back <> B[E].Back) or (C[E].Bold <> B[E].Bold) or
        (C[E].Italic <> B[E].Italic) or (C[E].Underline <> B[E].Underline) then Same := False;
    if Same then
    begin
      Say('Delphi 6 has no colours of its own to import');
      Exit;
    end;
    Name := Delphi7ThemeName;
    Lines := TStringList.Create;
    try
      Lines.Add(ThemeNameKey + '=' + Name);
      for E := Low(E) to High(E) do Lines.Add(ElementKeys[E] + '=' + ElementText(C[E]));
      if ReplaceSection('Editor Theme\' + Name, Lines) then
        Say(Format('[Editor Theme\%s]: Delphi 6''s colours as a theme', [Name]))
      else
        Say(Format('the theme %s has Delphi 6''s colours already', [Name]));
    finally
      Lines.Free;
    end;
  end;
  SetSetting('Editor', 'Color SpeedSetting', Name);
end;

procedure ImportFileTypes;
var
  IDs, Types: TStringList;
  I: Integer;
begin
  IDs := TStringList.Create;
  Types := TStringList.Create;
  try
    DelphiSubKeys('Editor\Source Options', IDs);
    { a list in the settings is the whole list (D6 Studio drops what it does not name) }
    if StudioSettings.ValueExists('Editor Source Options', 'Types') then
    begin
      Types.CommaText := StudioSettings.ReadString('Editor Source Options', 'Types', '');
      for I := 0 to IDs.Count - 1 do
        if Types.IndexOf(IDs[I]) < 0 then Types.Add(IDs[I]);
      SetSetting('Editor Source Options', 'Types', Types.CommaText);
    end;
    for I := 0 to IDs.Count - 1 do
      CopySame('Editor\Source Options\' + IDs[I], 'Editor Source Options\' + IDs[I], FileTypeNames);
  finally
    Types.Free;
    IDs.Free;
  end;
end;

procedure ImportEditor;
var
  V: string;
begin
  Part('Editor Options');
  if Wanted('editor.settings') then
  begin
    CopySame('Editor\Options', 'Editor', EditorNames);
    CopySame('Code Insight', 'Editor', InsightNames);
    CopySame('Debugging', 'Editor', 'ToolTip Watches');
  end;
  if Wanted('editor.keymapping') and FindDelphiValue('Editor\Options', 'Editor Keymapping', V) then
    if InList(V, KeymapNames) then SetSetting('Editor', 'Editor Keymapping', V)
    else Warn(Format('the keymapping "%s" is not one of D6 Studio''s: not imported', [V]));
  if Wanted('editor.colors') then ImportColors;
  if Wanted('editor.filetypes') then ImportFileTypes;
end;

procedure ImportDebugger;
var
  L: TStringList;
  I: Integer;
  Names: string;
begin
  Part('Debugger Options');
  if Wanted('debugger.settings') then
  begin
    CopySame('Debugging', 'Debugger', DebuggerNames);
    CopyMapped('Debugging', 'Debugger', ['Debug DCUs Path', 'Debug DCUs Path',
      'Debug Symbols Search Path', 'Debug Symbols Search Path'], cvPathList);
  end;
  if Wanted('debugger.eventlog') then
  begin
    Names := EventLogNames;
    L := TStringList.Create;
    try
      Split(LogKinds, L);
      for I := 0 to L.Count - 1 do
        Names := Names + '|Log ' + L[I] + '|' + L[I] + ' Foreground|' + L[I] + ' Background';
    finally
      L.Free;
    end;
    CopySame('Debugging', 'Debugger', Names);
  end;
end;

procedure ImportObjectInspector;
var
  I: Integer;
  V: string;
  Custom, Any: Boolean;
begin
  CopyMapped('Object Inspector', 'Environment', ['Show Instance List', 'OIShowInstanceList',
    'Show Classname in Instance List', 'OIShowClassNames', 'Show Status Bar', 'OIShowStatusBar',
    'Show Grid Lines', 'OIRenderGrid', 'Integral Height', 'OIIntegralHeight',
    'Show Read Only Properties', 'OIShowReadOnly', 'Bold Non Default Values', 'OIBoldNonDefault',
    'Reference Expandable', 'OIRefExpand', 'Reference On Events Page', 'OIRefOnEvents'], cvFlag);
  Custom := False;
  Any := False;
  for I := 0 to High(OIColorValues) do
    if FindDelphiValue('Object Inspector', OIColorValues[I], V) then
    begin
      Any := True;
      SetSetting('Environment', OIColorKeys[I], V);
      if not SameText(V, OIColorDefaults[I]) then Custom := True;
    end;
  { the Colors box: Custom colors and settings (0), else Default colors and settings (1) }
  if Any then
    if Custom then SetSetting('Environment', 'OISpeedSetting', '0')
    else SetSetting('Environment', 'OISpeedSetting', '1');
end;

procedure ImportTypeLibrary;
var
  V, U: string;
begin
  CopyMapped('Type Library', 'Environment', ['IgnoreSpecialFlags', 'TLIgnoreFlags',
    'IgnorePreDeclId', 'TLFlag0', 'IgnoreReserved', 'TLFlag1', 'IgnoreHidden', 'TLFlag2',
    'IgnoreCanCreate', 'TLFlag3'], cvFlag);
  { Safecall function mapping: All v-table interfaces (0), Only dual interfaces (1), Do not map (2) }
  if FindDelphiValue('Type Library', 'SafeCallMapping', V) then
  begin
    U := UpperCase(V);
    if Pos('DUAL', U) > 0 then SetSetting('Environment', 'TLSafeCall', '1')
    else if (Pos('NOT ', U) > 0) or (Pos('N''T', U) > 0) then SetSetting('Environment', 'TLSafeCall', '2')
    else if (Pos('V-TABLE', U) > 0) or (Pos('ALL ', U) > 0) then SetSetting('Environment', 'TLSafeCall', '0')
    else Warn(Format('Type Library | SafeCallMapping "%s" is not known: not imported', [V]));
  end;
  { the folder of imported units: set unless it is D6 Studio's default (<settings>\Imports) }
  if FindDelphiValue('ActiveX Controls', 'UnitDirName', V) and (V <> '') then
  begin
    V := ExpandDelphiMacros(V);
    if StudioSettings.ValueExists('Import Type Library', 'UnitDir') or not SamePath(V, SettingsDir + '\Imports') then
      SetSetting('Import Type Library', 'UnitDir', V);
  end;
end;

{ Environment Options | Explorer, and Class Completion's "Finish incomplete properties" }
procedure ImportExplorer;
const
  { the Code Explorer's categories: Delphi's keys (SdEnvOptions' ExpCategoryKeys) }
  ExplorerKeys: array[0..16] of string = ('Private', 'Protected', 'Public', 'Published', 'Fields',
    'Properties', 'Methods', 'Classes', 'Interfaces', 'Procedures', 'Types', 'Variables', 'Uses',
    'Virtuals', 'Statics', 'Inherited', 'Introduced');
var
  I: Integer;
begin
  CopyMapped('Code Explorer', 'Environment', ['Show Mod Exp', 'ExAutoShow',
    'Highlight incomplete', 'ExHighlightIncomplete', 'DeclarationSyntax', 'ExShowSyntax'], cvFlag);
  CopyChoice('Code Explorer', 'Sorting', 'Environment', 'ExSortAlpha', ['Source', 'Alpha']);
  CopyChoice('Code Explorer', 'Initial View', 'Environment', 'ExBrowserView', ['Classes', 'Units', 'Globals']);
  CopyChoice('Code Explorer', 'Symbol Scope', 'Environment', 'ExBrowserScope', ['Project', 'All']);
  { the categories: their order, folders and open folders (SdEnvOptions' ExCategorySort, ExVisible,
    ExExpand - Delphi's keys) }
  CopyMapped('Code Explorer', 'Environment', ['CategorySort', 'ExCategorySort'], cvText);
  for I := Low(ExplorerKeys) to High(ExplorerKeys) do
    CopyMapped('Code Explorer', 'Environment', [ExplorerKeys[I] + 'Visible', 'Ex' + ExplorerKeys[I] + 'Visible',
      ExplorerKeys[I] + 'Expand', 'Ex' + ExplorerKeys[I] + 'Expand'], cvFlag);
  CopyMapped('Class Completion', 'Environment', ['Finish properties', 'ExFinishProperties'], cvFlag);
end;

procedure ImportEnvironment;
begin
  Part('Environment Options');
  if Wanted('environment.preferences') then
  begin
    CopyMapped('Auto Save', 'Environment', ['Editor Files', 'AutosaveEditor', 'Desktop', 'AutosaveDesktop',
      'Symbols', 'DesktopSymbols'], cvFlag);
    CopyMapped('Main Window', 'Environment', ['Auto Drag Docking', 'AutoDragDocking'], cvFlag);
    CopyMapped('Compiling', 'Environment', ['Show Compiler Progress', 'ShowCompilerProgress',
      'Warn on Package Rebuild', 'WarnPackageRebuild'], cvFlag);
    CopyMapped('Debugging', 'Environment', ['Minimize On Run', 'MinimizeOnRun'], cvFlag);
    CopyMapped('Repository', 'Environment', ['Repository Dir', 'RepositoryDir'], cvFile);
  end;
  if Wanted('environment.designer') then
  begin
    CopyMapped('Form Design', 'Environment', ['Show Designer Hints', 'ShowDesignerHints',
      'Show Extended Control Hints', 'ShowExtendedHints', 'DFM As Text', 'NewFormsAsText',
      'Auto Create Forms', 'AutoCreateForms'], cvFlag);
    CopyMapped('Form Design', 'Designer', ['Display Grid', 'ShowGrid', 'Snap to Grid', 'SnapToGrid',
      'Show Component Captions', 'ShowCaptions'], cvFlag);
    CopyMapped('Form Design', 'Designer', ['Grid Size X', 'GridX', 'Grid Size Y', 'GridY'], cvText);
  end;
  if Wanted('environment.inspector') then ImportObjectInspector;
  if Wanted('environment.explorer') then ImportExplorer;
  if Wanted('environment.typelibrary') then ImportTypeLibrary;
  if Wanted('environment.todo') then CopySame('ToDo List', 'ToDo List', 'HiddenCategories|HiddenOwners|HiddenItems');
end;

{ --- the Tools menu --- }

{ a menu item's caption without its accelerator: "&&" is "&", a single "&" goes }
function MenuText(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] = '&' then Inc(I);
    if I <= Length(S) then Result := Result + S[I];
    Inc(I);
  end;
end;

procedure ListTools(List: TStrings);
var
  S, T: string;
  I: Integer;
begin
  if not FindDelphiValue('Transfer', 'Count', S) then Exit;
  for I := 0 to StrToIntDef(S, 0) - 1 do
    if FindDelphiValue('Transfer', 'Title' + IntToStr(I), T) then AddItem(List, 'tools', T, MenuText(T));
end;

procedure ImportTools;
var
  Cur: TStringList;
  Lines: TStringList;
  I, K, N, M: Integer;
  T, P, W, A, S: string;
begin
  Part('Tools menu (Tools | Configure Tools)');
  if not FindDelphiValue('Transfer', 'Count', S) then
  begin
    Say('Delphi 6 has no tools');
    Exit;
  end;
  N := StrToIntDef(S, 0);
  { D6 Studio's list as Title|Path|WorkingDir|Params lines }
  Cur := TStringList.Create;
  Lines := TStringList.Create;
  try
    M := StudioSettings.ReadInteger('Transfer', 'Count', 0);
    for I := 0 to M - 1 do
    begin
      S := IntToStr(I);
      Cur.Add(StudioSettings.ReadString('Transfer', 'Title' + S, '') + #9 + StudioSettings.ReadString('Transfer', 'Path' + S, '') +
        #9 + StudioSettings.ReadString('Transfer', 'WorkingDir' + S, '') + #9 + StudioSettings.ReadString('Transfer', 'Params' + S, ''));
    end;
    for I := 0 to N - 1 do
    begin
      S := IntToStr(I);
      if not FindDelphiValue('Transfer', 'Title' + S, T) then Continue;
      if ItemExcluded('tools', T) then
      begin
        Say(Format('left out: the tool "%s"', [T]));
        Continue;
      end;
      if not FindDelphiValue('Transfer', 'Path' + S, P) then P := '';
      if not FindDelphiValue('Transfer', 'WorkingDir' + S, W) then W := '';
      if not FindDelphiValue('Transfer', 'Params' + S, A) then A := '';
      { D6 Studio does not expand $(DELPHI) in a tool's program and folder: full names }
      P := ExpandDelphiMacros(P);
      W := ExpandDelphiMacros(W);
      { the same title: Delphi 6's tool takes its place }
      M := -1;
      for K := 0 to Cur.Count - 1 do
        if SameText(Copy(Cur[K], 1, Pos(#9, Cur[K]) - 1), T) then M := K;
      if M >= 0 then Cur[M] := T + #9 + P + #9 + W + #9 + A
      else
      begin
        Cur.Add(T + #9 + P + #9 + W + #9 + A);
        Say(Format('+ the tool "%s" (%s)', [T, P]));
      end;
    end;
    if Cur.Count = 0 then Exit;
    Lines.Add('Count=' + IntToStr(Cur.Count));
    for I := 0 to Cur.Count - 1 do
    begin
      S := Cur[I];
      for K := 0 to 3 do
      begin
        M := Pos(#9, S);
        if M = 0 then M := Length(S) + 1;
        case K of
          0: Lines.Add('Title' + IntToStr(I) + '=' + Copy(S, 1, M - 1));
          1: Lines.Add('Path' + IntToStr(I) + '=' + Copy(S, 1, M - 1));
          2: Lines.Add('WorkingDir' + IntToStr(I) + '=' + Copy(S, 1, M - 1));
          3: Lines.Add('Params' + IntToStr(I) + '=' + Copy(S, 1, M - 1));
        end;
        Delete(S, 1, M);
      end;
    end;
    if ReplaceSection('Transfer', Lines) then Say(Format('[Transfer]: %d tools', [Cur.Count]))
    else Say('the tools are in D6 Studio already');
  finally
    Lines.Free;
    Cur.Free;
  end;
end;

{ --- history lists and recent files --- }

const
  { Delphi's history lists D6 Studio keeps: Delphi's name=D6 Studio's }
  HistoryNames: array[0..12] of string = ('hlSearchText=hlFindText', 'hlReplaceText=hlReplaceText',
    'hlLibraryPath=hlLibraryPath', 'hlDPLOutput=hlDPLOutput', 'hlDCPOutput=hlDCPOutput',
    'hIBrowsingPath=hIBrowsingPath', 'hlAddModule=hlAddModule', 'hlBreakFileName=hlBreakFileName',
    'hlBreakCondition=hlBreakCondition', 'hlWatchExpression=hlWatchExpression',
    'hlWatchGroup=hlWatchGroup', 'hlErrorAddress=hlErrorAddress', 'hlBrowseSymbol=hlBrowseSymbol');
  HistoryMax = 20;
  RecentMax = 10;

{ S added to Items unless it is empty, there already (any case) or Items holds Max entries }
procedure AddDistinct(Items: TStrings; const S: string; Max: Integer);
var
  K: Integer;
begin
  if S = '' then Exit;
  for K := 0 to Items.Count - 1 do
    if SameText(Items[K], S) then Exit;
  if Items.Count < Max then Items.Add(S);
end;

{ a history list: D6 Studio's entries, then Delphi's it lacks (any case), at most HistoryMax }
procedure ImportHistoryList(const DelphiName, StudioName: string; Paths: Boolean);
var
  Sec, V: string;
  Items, Lines: TStringList;
  I, N: Integer;

begin
  if not FindDelphiValue('History Lists\' + DelphiName, 'Count', V) then Exit;
  Sec := 'HistoryLists\' + StudioName;
  Items := TStringList.Create;
  Lines := TStringList.Create;
  try
    N := StudioSettings.ReadInteger(Sec, 'Count', 0);
    for I := 0 to N - 1 do AddDistinct(Items, StudioSettings.ReadString(Sec, 'Item' + IntToStr(I), ''), HistoryMax);
    N := StrToIntDef(V, 0);
    for I := 0 to N - 1 do
      if FindDelphiValue('History Lists\' + DelphiName, 'Item' + IntToStr(I), V) then
        if Paths then AddDistinct(Items, MergeFolders('', V), HistoryMax) else AddDistinct(Items, V, HistoryMax);
    Lines.Add('Count=' + IntToStr(Items.Count));
    for I := 0 to Items.Count - 1 do Lines.Add('Item' + IntToStr(I) + '=' + Items[I]);
    if ReplaceSection(Sec, Lines) then Say(Format('[%s]: %d entries', [Sec, Items.Count]));
  finally
    Lines.Free;
    Items.Free;
  end;
end;

{ Closed Files / Closed Projects (File_0=SourceModule,'<file>',...): the files that exist, after
  D6 Studio's own ([RecentFiles] / [RecentProjects] File0.., newest first) }
procedure ImportRecent(const SubKey, Section: string);
var
  Vals, Items, Lines: TStringList;
  I, A, B: Integer;
  S, F: string;

begin
  Vals := TStringList.Create;
  Items := TStringList.Create;
  Lines := TStringList.Create;
  try
    ReadDelphiValues(SubKey, Vals);
    if Vals.Count = 0 then Exit;
    for I := 0 to RecentMax - 1 do AddDistinct(Items, StudioSettings.ReadString(Section, 'File' + IntToStr(I), ''), RecentMax);
    for I := 0 to RecentMax - 1 do
    begin
      S := Vals.Values['File_' + IntToStr(I)];
      A := Pos(',''', S);
      if A = 0 then Continue;
      F := Copy(S, A + 2, MaxInt);
      B := Pos(''',', F);
      if B = 0 then B := Length(F) + 1;
      F := Copy(F, 1, B - 1);
      if FileExists(F) then AddDistinct(Items, F, RecentMax);
    end;
    for I := 0 to Items.Count - 1 do Lines.Add('File' + IntToStr(I) + '=' + Items[I]);
    if ReplaceSection(Section, Lines) then Say(Format('[%s]: %d files', [Section, Items.Count]));
  finally
    Lines.Free;
    Items.Free;
    Vals.Free;
  end;
end;

procedure ImportHistory;
var
  I, E: Integer;
  D: string;
begin
  Part('History lists and recent files');
  if Wanted('history.lists') then
    for I := 0 to High(HistoryNames) do
    begin
      E := Pos('=', HistoryNames[I]);
      D := Copy(HistoryNames[I], 1, E - 1);
      ImportHistoryList(D, Copy(HistoryNames[I], E + 1, MaxInt),
        InList(D, 'hlLibraryPath|hlDPLOutput|hlDCPOutput|hIBrowsingPath'));
    end;
  if Wanted('history.projects') then ImportRecent('Closed Projects', 'RecentProjects');
  if Wanted('history.files') then ImportRecent('Closed Files', 'RecentFiles');
end;

end.