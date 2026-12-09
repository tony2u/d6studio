{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiRules;

{ The rules the user writes for the harness's calls, in its settings files: the user's
  (%LOCALAPPDATA%\D7AiHarness\settings.json) and the project's (.d7ai\settings.json in the active project's folder and
  in every folder above it; AiCore.HarnessPlaces). Their object "commands" holds two lists of patterns of
  run_command's command lines, "allow" and "deny"; every file's lists count. A command a deny pattern matches is
  refused, one the allow patterns allow runs without asking, any other is asked about.
  A pattern matches the whole command line, without regard to the case of ASCII letters or to runs of white space;
  '*' stands for any text - in an allow pattern never for a redirection ('<', '>') or cmd's escape ('^'). A line of
  several commands, joined by '&', '&&', '|', '||' or a line break outside double quotes, is allowed when each of
  them is, or when an allow pattern without '*' is the whole line; it is refused when the whole line or any of them is
  denied.
  Their object "hooks" holds the commands the harness runs itself, each a string, or an object of a "command" and its "files" (a mask):
  "afterSave" for each file saved (the mask: its name; $FILE in the command: its path), "beforeCommit" before a
  commit - one that fails stops it -, "afterTurn" when a turn that changed something ends - one that fails sends the
  model its output.
  Their object "tools" holds the project's own tools, which the model gets beside the harness's: each member a tool of
  its name, an object of its "description", its "command" - $NAME in it the value of the parameter name, in double
  quotes -, its "parameters" (each a description, or an object of a "description", "values" - the only ones allowed -
  and "optional"), "timeout_seconds", "ask" (approved first; default false) and "readOnly" (it may run in Ask mode). A
  tool runs in the folder that holds the file's .d7ai - the user's file's: the active project's -; a later file's tool
  of a name takes the place of an earlier one.
  A project's file comes with the project, as a repository's file may: its allow list, its hooks and its tools count only once the
  user trusted it as it is now (its content's hash among the trusted ones, IsTrusted); its deny list always counts. The
  user's own file is trusted. Without an IDE: the core's tests check it. }

interface

{$I ..\kit\KitCompiler.inc}

uses
  Classes, Contnrs, AiJson;

const
  { the name of the settings files, in the user's folder of the harness and in a project's .d7ai }
  SettingsFileName = 'settings.json';

type
  TAiRuleVerdict = (rvAsk, rvAllow, rvDeny);
  TAiHookEvent = (heAfterSave, heBeforeCommit, heAfterTurn);

  TAiHook = class
  public
    Event: TAiHookEvent;
    Command: string;          // UTF-8
    Files: string;            // a mask of the file's name (UTF-8; '' every file)
    Source: string;           // the settings file it comes from (IDE string)
  end;

  TAiToolParam = class
  public
    Name: string;             // as the schema has it (UTF-8)
    Description: string;      // UTF-8
    Values: string;           // the values allowed, joined by '|' ('' any; UTF-8)
    Optional: Boolean;
  end;

  { a tool of the project's own, from a settings file }
  TAiToolDef = class
  private
    FParams: TObjectList;     // TAiToolParam
  public
    Name: string;             // UTF-8
    Description: string;      // UTF-8
    Command: string;          // UTF-8, with $NAME of its parameters
    Timeout: Integer;         // seconds (0: the default)
    AskFirst: Boolean;
    ReadOnly: Boolean;
    Source: string;           // the settings file (IDE string)
    Dir: string;              // the folder it runs in (IDE string; '' the active project's)
    constructor Create;
    destructor Destroy; override;
    function ParamCount: Integer;
    function Param(Index: Integer): TAiToolParam;
    function AddParam: TAiToolParam;
    { the command line for Input's parameter values (UTF-8): each $NAME the value in double quotes ('' for an optional
      one not given); '' with Problem when a value is missing, not allowed, or holds what cmd.exe would read inside
      the quotes ('"', '%', a line break) }
    function CommandLine(Input: TJson; out Problem: string): string;
  end;

  TAiRules = class
  private
    FAllow: TStringList;      // the patterns, as written (UTF-8)
    FDeny: TStringList;
    FHooks: TObjectList;      // TAiHook
    FTools: TObjectList;      // TAiToolDef
    FFiles: TStringList;      // the files read (IDE strings)
    FProblems: TStringList;   // 'file: what is wrong'
    FUntrusted: TStringList;  // the project's files whose allow list or hooks wait for the user's trust
    procedure ReadFile(const FileName: string; Trusted: Boolean);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    { the user's file, then the project's of ProjectFile (an IDE string; '' none: the user's alone); Trusted: the
      trusted files' entries (IsTrusted), nil: every file trusted }
    procedure Load(const ProjectFile: string; Trusted: TStrings);
    procedure AddAllow(const Pattern: string);
    procedure AddDeny(const Pattern: string);
    { what the rules say of Command (UTF-8), and the pattern that decided it (UTF-8; '' for rvAsk, and for a line of
      several commands each allowed by its own) }
    function Verdict(const Command: string; out Rule: string): TAiRuleVerdict;
    { the hooks of Event into L (TAiHook, not owned): for FileName ('' none) those whose mask its name matches }
    procedure HooksOf(Event: TAiHookEvent; const FileName: string; L: TList);
    property Allow: TStringList read FAllow;
    property Deny: TStringList read FDeny;
    property Hooks: TObjectList read FHooks;
    { the project's own tools (TAiToolDef), each name once }
    property Tools: TObjectList read FTools;
    property Files: TStringList read FFiles;
    property Problems: TStringList read FProblems;
    property Untrusted: TStringList read FUntrusted;
  end;

{ a settings file's content as a short hash (8 hex digits); '' when it cannot be read }
function SettingsFileHash(const FileName: string): string;
{ Trusted (entries 'file*hash') trusts FileName as it is now }
function IsTrusted(Trusted: TStrings; const FileName: string): Boolean;
{ FileName as it is now trusted in Trusted (Trust), an earlier entry of it replaced; or its entry removed }
procedure TrustFile(Trusted: TStrings; const FileName: string; Trust: Boolean = True);
{ the name of a hook event as the settings files write it: afterSave, beforeCommit, afterTurn }
function HookEventName(Event: TAiHookEvent): string;
{ what a settings file lets the harness do without asking, for the user's question of trust (UTF-8): the commands it
  allows, the hooks it runs and the tools it adds; '' none }
function SettingsSummary(const FileName: string): string;

{ the user's settings file (an IDE string) }
function UserSettingsFile: string;
{ the settings file of the project folder Dir (an IDE string, with or without its trailing backslash) }
function ProjectSettingsFile(const Dir: string): string;
{ Command (UTF-8) as the rules compare it: trimmed, white space runs one space, ASCII letters lower case }
function NormalizeCommand(const Command: string): string;
{ Pattern matches the whole of Command (both normalized); Strict: '*' never stands for '<', '>' or '^' }
function CommandPatternMatches(const Pattern, Command: string; Strict: Boolean): Boolean;
{ the commands of a command line (UTF-8) into Parts (cleared first): split at '&', '|' and line breaks outside double
  quotes and not escaped by '^', each trimmed, the empty ones left out }
procedure SplitCommandLine(const Command: string; Parts: TStrings);
{ Command (UTF-8) added to the allow list of the settings file FileName (an IDE string; made, with its folder, when it
  is not there), unless the list has it already; '' when done, else what went wrong (UTF-8). A file that is no JSON
  is not written over }
function RememberAllowedCommand(const FileName, Command: string): string;

implementation

uses
  SysUtils, AiText, AiCore;

function UserSettingsFile: string;
begin
  Result := HarnessDataFolder + SettingsFileName;
end;

function ProjectSettingsFile(const Dir: string): string;
begin
  Result := IncludeTrailingPathDelimiter(Dir) + ProjectHarnessFolder + '\' + SettingsFileName;
end;

function NormalizeCommand(const Command: string): string;
var
  I, N: Integer;
  C: Char;
  Space: Boolean;
begin
  SetLength(Result, Length(Command));
  N := 0;
  Space := False;
  for I := 1 to Length(Command) do
  begin
    C := Command[I];
    if C in [#9, #10, #13, ' '] then
    begin
      Space := N > 0;
      Continue;
    end;
    if Space then
    begin
      Inc(N);
      Result[N] := ' ';
      Space := False;
    end;
    if C in ['A'..'Z'] then C := Chr(Ord(C) + 32);
    Inc(N);
    Result[N] := C;
  end;
  SetLength(Result, N);
end;

{ the normalized P matches the normalized S }
function WildMatch(const P, S: string; Strict: Boolean): Boolean;
var
  Pp, Sp, Star, Mark: Integer;

  function Wild(C: Char): Boolean;
  begin
    Result := not Strict or not (C in ['<', '>', '^']);
  end;

begin
  Pp := 1;
  Sp := 1;
  Star := 0;
  Mark := 0;
  while Sp <= Length(S) do
    if (Pp <= Length(P)) and (P[Pp] <> '*') and (P[Pp] = S[Sp]) then
    begin
      Inc(Pp);
      Inc(Sp);
    end
    else if (Pp <= Length(P)) and (P[Pp] = '*') then
    begin
      Star := Pp;
      Mark := Sp;
      Inc(Pp);
    end
    else if (Star > 0) and Wild(S[Mark]) then
    begin
      { the last '*' takes one character more }
      Inc(Mark);
      Sp := Mark;
      Pp := Star + 1;
    end
    else
    begin
      Result := False;
      Exit;
    end;
  while (Pp <= Length(P)) and (P[Pp] = '*') do Inc(Pp);
  Result := Pp > Length(P);
end;

function CommandPatternMatches(const Pattern, Command: string; Strict: Boolean): Boolean;
var
  P: string;
begin
  P := NormalizeCommand(Pattern);
  Result := (P <> '') and WildMatch(P, NormalizeCommand(Command), Strict);
end;

procedure SplitCommandLine(const Command: string; Parts: TStrings);
var
  I, Start: Integer;
  Quoted: Boolean;

  procedure Take(Upto: Integer);
  var
    S: string;
  begin
    S := Trim(Copy(Command, Start, Upto - Start));
    if S <> '' then Parts.Add(S);
    Start := Upto + 1;
  end;

begin
  Parts.Clear;
  Start := 1;
  Quoted := False;
  I := 1;
  while I <= Length(Command) do
  begin
    case Command[I] of
      '"': Quoted := not Quoted;
      '^': if not Quoted then Inc(I);          // the next character is taken as it is
      '&', '|', #10, #13: if not Quoted then Take(I);
    end;
    Inc(I);
  end;
  Take(Length(Command) + 1);
end;

{ the first pattern of L that matches S; '' none }
function FirstMatch(L: TStrings; const S: string; Strict: Boolean): string;
var
  I: Integer;
begin
  for I := 0 to L.Count - 1 do
    if CommandPatternMatches(L[I], S, Strict) then
    begin
      Result := L[I];
      Exit;
    end;
  Result := '';
end;

const
  HookEventNames: array[TAiHookEvent] of string = ('afterSave', 'beforeCommit', 'afterTurn');

{ a settings file's JSON object (the caller frees it); nil when it is not there or no object (Problem: why, else '') }
function ReadSettingsJson(const FileName: string; out Problem: string): TJson;
var
  Enc: TKitFileEncoding;
begin
  Result := nil;
  Problem := '';
  if not FileExists(FileName) then Exit;
  try
    Result := TJson.Parse(ReadTextFile(FileName, Enc));
  except
    on E: Exception do
    begin
      Problem := E.Message;
      Exit;
    end;
  end;
  if not Result.IsObject then
  begin
    FreeAndNil(Result);
    Problem := 'not a JSON object';
  end;
end;

{ the strings of the array Name of Obj (nil: none) into L }
procedure AddStrings(Obj: TJson; const Name: string; L: TStrings);
var
  A: TJson;
  I: Integer;
begin
  if Obj = nil then Exit;
  A := Obj.Arr(Name);
  if A <> nil then
    for I := 0 to A.Count - 1 do
      if A.Item(I).IsString and (Trim(A.Item(I).AsString) <> '') then L.Add(A.Item(I).AsString);
end;

{ the hooks of the object "hooks" of J into L (TAiHook, owned by L), from the file Source }
procedure ReadHooks(J: TJson; const Source: string; L: TObjectList);
var
  H, A, It: TJson;
  E: TAiHookEvent;
  I: Integer;
  Hook: TAiHook;
begin
  H := J.Obj('hooks');
  if H = nil then Exit;
  for E := Low(TAiHookEvent) to High(TAiHookEvent) do
  begin
    A := H.Arr(HookEventNames[E]);
    if A = nil then Continue;
    for I := 0 to A.Count - 1 do
    begin
      It := A.Item(I);
      Hook := TAiHook.Create;
      Hook.Event := E;
      Hook.Source := Source;
      if It.IsString then Hook.Command := It.AsString
      else if It.IsObject then
      begin
        Hook.Command := It.Str('command');
        Hook.Files := It.Str('files');
      end;
      if Trim(Hook.Command) = '' then Hook.Free else L.Add(Hook);
    end;
  end;
end;

{ a tool's name as the providers take it: letters, digits, '_' and '-', at most 64 }
function ValidToolName(const S: string): Boolean;
var
  I: Integer;
begin
  Result := (S <> '') and (Length(S) <= 64);
  for I := 1 to Length(S) do
    if not (S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-']) then Result := False;
end;

{ the tools of the object "tools" of J into L (TAiToolDef, owned by L), from the file Source; what is wrong with one
  into Problems }
procedure ReadTools(J: TJson; const Source: string; L: TObjectList; Problems: TStrings);
var
  T, It, Ps, P, V: TJson;
  I, K, N: Integer;
  D: TAiToolDef;
  Prm: TAiToolParam;
  Dir: string;
begin
  T := J.Obj('tools');
  if T = nil then Exit;
  { the folder that holds the file's .d7ai; the user's file has none }
  if SameText(ExtractFileName(ExtractFileDir(Source)), ProjectHarnessFolder) then
    Dir := ExtractFileDir(ExtractFileDir(Source))
  else
    Dir := '';
  for I := 0 to T.Count - 1 do
  begin
    It := T.Item(I);
    if not ValidToolName(T.Name(I)) then
    begin
      Problems.Add(Source + ': the tool "' + T.Name(I) + '" needs a name of letters, digits, _ and -');
      Continue;
    end;
    if not It.IsObject or (Trim(It.Str('command')) = '') then
    begin
      Problems.Add(Source + ': the tool "' + T.Name(I) + '" has no command');
      Continue;
    end;
    D := TAiToolDef.Create;
    D.Name := T.Name(I);
    D.Description := It.Str('description');
    D.Command := It.Str('command');
    D.Timeout := It.Int('timeout_seconds', 0);
    D.AskFirst := It.Bool('ask', False);
    D.ReadOnly := It.Bool('readOnly', False);
    D.Source := Source;
    D.Dir := Dir;
    Ps := It.Obj('parameters');
    if Ps <> nil then
      for K := 0 to Ps.Count - 1 do
      begin
        P := Ps.Item(K);
        Prm := D.AddParam;
        Prm.Name := Ps.Name(K);
        if P.IsString then Prm.Description := P.AsString
        else if P.IsObject then
        begin
          Prm.Description := P.Str('description');
          Prm.Optional := P.Bool('optional', False);
          V := P.Arr('values');
          if V <> nil then
            for N := 0 to V.Count - 1 do
              if V.Item(N).IsString then
              begin
                if Prm.Values <> '' then Prm.Values := Prm.Values + '|';
                Prm.Values := Prm.Values + V.Item(N).AsString;
              end;
        end;
      end;
    L.Add(D);
  end;
end;

{ ---------------------------------------------------------------- TAiToolDef }

constructor TAiToolDef.Create;
begin
  inherited Create;
  FParams := TObjectList.Create(True);
end;

destructor TAiToolDef.Destroy;
begin
  FParams.Free;
  inherited;
end;

function TAiToolDef.ParamCount: Integer;
begin
  Result := FParams.Count;
end;

function TAiToolDef.Param(Index: Integer): TAiToolParam;
begin
  Result := TAiToolParam(FParams[Index]);
end;

function TAiToolDef.AddParam: TAiToolParam;
begin
  Result := TAiToolParam.Create;
  FParams.Add(Result);
end;

function CompareParamLength(A, B: Pointer): Integer;
begin
  Result := Length(TAiToolParam(B).Name) - Length(TAiToolParam(A).Name);
end;

function TAiToolDef.CommandLine(Input: TJson; out Problem: string): string;
var
  Order: TList;
  I: Integer;
  P: TAiToolParam;
  V, Shown: string;
begin
  Result := Command;
  Problem := '';
  Order := TList.Create;
  try
    { the longer names first: $TARGET_DIR before $TARGET }
    for I := 0 to ParamCount - 1 do Order.Add(Param(I));
    Order.Sort(CompareParamLength);
    for I := 0 to Order.Count - 1 do
    begin
      P := TAiToolParam(Order[I]);
      V := '';
      if Input <> nil then V := Input.Str(P.Name);
      if V = '' then
      begin
        if not P.Optional then
        begin
          Problem := 'The parameter ' + P.Name + ' is missing.';
          Break;
        end;
        Shown := '';
      end
      else
      begin
        if (P.Values <> '') and (Pos('|' + V + '|', '|' + P.Values + '|') = 0) then
        begin
          Problem := 'The parameter ' + P.Name + ' must be one of: ' + StringReplace(P.Values, '|', ', ',
            [rfReplaceAll]) + '.';
          Break;
        end;
        if (Pos('"', V) > 0) or (Pos('%', V) > 0) or (Pos(#10, V) > 0) or (Pos(#13, V) > 0) or (Pos(#0, V) > 0) then
        begin
          Problem := 'The parameter ' + P.Name + ' may not hold double quotes, % or line breaks.';
          Break;
        end;
        Shown := '"' + V + '"';
      end;
      Result := StringReplace(Result, '$' + UpperCase(P.Name), Shown, [rfReplaceAll, rfIgnoreCase]);
    end;
  finally
    Order.Free;
  end;
  if Problem <> '' then Result := '';
end;

{ ---------------------------------------------------------------- TAiRules }

constructor TAiRules.Create;
begin
  inherited Create;
  FAllow := TStringList.Create;
  FDeny := TStringList.Create;
  FHooks := TObjectList.Create(True);
  FTools := TObjectList.Create(True);
  FFiles := TStringList.Create;
  FProblems := TStringList.Create;
  FUntrusted := TStringList.Create;
end;

destructor TAiRules.Destroy;
begin
  FUntrusted.Free;
  FProblems.Free;
  FFiles.Free;
  FTools.Free;
  FHooks.Free;
  FDeny.Free;
  FAllow.Free;
  inherited;
end;

procedure TAiRules.Clear;
begin
  FAllow.Clear;
  FDeny.Clear;
  FHooks.Clear;
  FTools.Clear;
  FFiles.Clear;
  FProblems.Clear;
  FUntrusted.Clear;
end;

procedure TAiRules.AddAllow(const Pattern: string);
begin
  if Trim(Pattern) <> '' then FAllow.Add(Pattern);
end;

procedure TAiRules.AddDeny(const Pattern: string);
begin
  if Trim(Pattern) <> '' then FDeny.Add(Pattern);
end;

procedure TAiRules.ReadFile(const FileName: string; Trusted: Boolean);
var
  J, C: TJson;
  Problem: string;
  Allows: TStringList;
  Hooks, Tools: TObjectList;
  I, K: Integer;
begin
  J := ReadSettingsJson(FileName, Problem);
  if Problem <> '' then FProblems.Add(FileName + ': ' + Problem);
  if J = nil then Exit;
  Allows := TStringList.Create;
  Hooks := TObjectList.Create(False);
  Tools := TObjectList.Create(False);
  try
    FFiles.Add(FileName);
    C := J.Obj('commands');
    AddStrings(C, 'deny', FDeny);
    AddStrings(C, 'allow', Allows);
    ReadHooks(J, FileName, Hooks);
    ReadTools(J, FileName, Tools, FProblems);
    if Trusted then
    begin
      FAllow.AddStrings(Allows);
      for I := 0 to Hooks.Count - 1 do FHooks.Add(Hooks[I]);
      { a tool of a name an earlier file has takes its place }
      for I := 0 to Tools.Count - 1 do
      begin
        for K := FTools.Count - 1 downto 0 do
          if SameText(TAiToolDef(FTools[K]).Name, TAiToolDef(Tools[I]).Name) then FTools.Delete(K);
        FTools.Add(Tools[I]);
      end;
    end
    else
    begin
      for I := 0 to Hooks.Count - 1 do Hooks[I].Free;
      for I := 0 to Tools.Count - 1 do Tools[I].Free;
      if (Allows.Count > 0) or (Hooks.Count > 0) or (Tools.Count > 0) then FUntrusted.Add(FileName);
    end;
  finally
    Tools.Free;
    Hooks.Free;
    Allows.Free;
    J.Free;
  end;
end;

procedure TAiRules.Load(const ProjectFile: string; Trusted: TStrings);
var
  Places: TStringList;
  I: Integer;
begin
  Clear;
  Places := TStringList.Create;
  try
    HarnessPlaces(ProjectFile, SettingsFileName, SettingsFileName, Places);
    { the first place is the user's own file }
    for I := 0 to Places.Count - 1 do
      ReadFile(Places[I], (I = 0) or (Trusted = nil) or IsTrusted(Trusted, Places[I]));
  finally
    Places.Free;
  end;
end;

procedure TAiRules.HooksOf(Event: TAiHookEvent; const FileName: string; L: TList);
var
  I: Integer;
  H: TAiHook;
begin
  for I := 0 to FHooks.Count - 1 do
  begin
    H := TAiHook(FHooks[I]);
    if H.Event <> Event then Continue;
    if (H.Files <> '') and (FileName <> '') and
      not CommandPatternMatches(H.Files, IdeToUtf8(ExtractFileName(FileName)), False) then Continue;
    L.Add(H);
  end;
end;

{ FNV-1a of the file's bytes }
function SettingsFileHash(const FileName: string): string;
var
  B: string;
  H: Cardinal;
  I: Integer;
begin
  Result := '';
  if not FileExists(FileName) then Exit;
  try
    B := ReadFileBytes(FileName);
  except
    Exit;
  end;
  H := 2166136261;
  for I := 1 to Length(B) do
  begin
    H := H xor Cardinal(Ord(B[I]));
    H := Cardinal((Int64(H) * 16777619) and $FFFFFFFF);
  end;
  Result := IntToHex(H, 8);
end;

{ the entry of FileName in Trusted, -1 none }
function TrustEntry(Trusted: TStrings; const FileName: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to Trusted.Count - 1 do
    if SameText(Copy(Trusted[I], 1, Pos('*', Trusted[I]) - 1), FileName) then
    begin
      Result := I;
      Exit;
    end;
end;

function IsTrusted(Trusted: TStrings; const FileName: string): Boolean;
var
  I: Integer;
begin
  I := TrustEntry(Trusted, FileName);
  Result := (I >= 0) and (Copy(Trusted[I], Pos('*', Trusted[I]) + 1, MaxInt) = SettingsFileHash(FileName));
end;

procedure TrustFile(Trusted: TStrings; const FileName: string; Trust: Boolean);
var
  I: Integer;
begin
  I := TrustEntry(Trusted, FileName);
  if I >= 0 then Trusted.Delete(I);
  if Trust then Trusted.Add(FileName + '*' + SettingsFileHash(FileName));
end;

function HookEventName(Event: TAiHookEvent): string;
begin
  Result := HookEventNames[Event];
end;

function SettingsSummary(const FileName: string): string;
var
  J: TJson;
  Problem: string;
  Allows, Problems: TStringList;
  Hooks, Tools: TObjectList;
  I: Integer;
begin
  Result := '';
  J := ReadSettingsJson(FileName, Problem);
  if J = nil then Exit;
  Allows := TStringList.Create;
  Problems := TStringList.Create;
  Hooks := TObjectList.Create(True);
  Tools := TObjectList.Create(True);
  try
    AddStrings(J.Obj('commands'), 'allow', Allows);
    ReadHooks(J, FileName, Hooks);
    ReadTools(J, FileName, Tools, Problems);
    if Allows.Count > 0 then
    begin
      Result := 'Commands it allows without asking:'#10;
      for I := 0 to Allows.Count - 1 do Result := Result + '  ' + Allows[I] + #10;
    end;
    if Hooks.Count > 0 then
    begin
      Result := Result + 'Hooks it runs:'#10;
      for I := 0 to Hooks.Count - 1 do
        Result := Result + '  ' + HookEventNames[TAiHook(Hooks[I]).Event] + ': ' + TAiHook(Hooks[I]).Command + #10;
    end;
    if Tools.Count > 0 then
    begin
      Result := Result + 'Tools it gives the assistant:'#10;
      for I := 0 to Tools.Count - 1 do
        Result := Result + '  ' + TAiToolDef(Tools[I]).Name + ': ' + TAiToolDef(Tools[I]).Command + #10;
    end;
  finally
    Tools.Free;
    Hooks.Free;
    Problems.Free;
    Allows.Free;
    J.Free;
  end;
end;

function TAiRules.Verdict(const Command: string; out Rule: string): TAiRuleVerdict;
var
  Parts: TStringList;
  I: Integer;
  Whole: string;
begin
  Result := rvAsk;
  Rule := '';
  Whole := NormalizeCommand(Command);
  if Whole = '' then Exit;
  Parts := TStringList.Create;
  try
    SplitCommandLine(Command, Parts);
    { denied: the whole line or any of its commands }
    Rule := FirstMatch(FDeny, Whole, False);
    for I := 0 to Parts.Count - 1 do
      if Rule = '' then Rule := FirstMatch(FDeny, Parts[I], False);
    if Rule <> '' then
    begin
      Result := rvDeny;
      Exit;
    end;
    { an allow entry without '*' that is the whole line }
    for I := 0 to FAllow.Count - 1 do
      if (Pos('*', FAllow[I]) = 0) and (NormalizeCommand(FAllow[I]) = Whole) then
      begin
        Rule := FAllow[I];
        Result := rvAllow;
        Exit;
      end;
    { each of its commands allowed }
    if Parts.Count = 0 then Exit;
    for I := 0 to Parts.Count - 1 do
      if FirstMatch(FAllow, Parts[I], True) = '' then Exit;
    Result := rvAllow;
    if Parts.Count = 1 then Rule := FirstMatch(FAllow, Parts[0], True);
  finally
    Parts.Free;
  end;
end;

function RememberAllowedCommand(const FileName, Command: string): string;
var
  J, C, A: TJson;
  I: Integer;
  Problem: string;
begin
  Result := '';
  J := nil;
  try
    try
      J := ReadSettingsJson(FileName, Problem);
      if Problem <> '' then
      begin
        Result := IdeToUtf8(FileName) + ' is not a JSON object: it was left as it is.';
        Exit;
      end;
      if J = nil then J := TJson.NewObject;
      C := J.Obj('commands');
      if C = nil then C := J.PutObject('commands');
      A := C.Arr('allow');
      if A = nil then A := C.PutArray('allow');
      for I := 0 to A.Count - 1 do
        if A.Item(I).IsString and (NormalizeCommand(A.Item(I).AsString) = NormalizeCommand(Command)) then Exit;
      A.AddString(Trim(Command));
      ForceDirectories(ExtractFileDir(FileName));
      WriteFileBytes(FileName, J.ToPrettyJson);
    except
      on E: Exception do Result := IdeToUtf8(E.Message);
    end;
  finally
    J.Free;
  end;
end;

end.
