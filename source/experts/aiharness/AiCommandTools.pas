{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiCommandTools;

{ The harness's command lines: run_command runs one through cmd.exe of the system folder in a folder - the active
  project's, else the one the call names - and reads its output as it is written (the kit's RunProcessEx: no window,
  no stdin, a job object that Stop or the time limit ends with every program it started). The rules of the settings
  files (AiRules, the project's files with the user's trust) refuse a command, let it run without asking, or leave it to
  the user's approval, whose choice Always Allow writes it into the project's .d7ai\settings.json (the user's own file
  without a project).
  The same runner runs the settings files' hooks (RunHooks): afterSave after the harness saved files (SaveWithHooks,
  which save_files and the git tools' staging use), beforeCommit before git_commit, afterTurn at a turn's end (the
  session's TurnCheck). Also what run_program shares with run_command: the time limit of a call's input and the words of
  a program's end with its output (ProcessOutcome). }

interface

uses
  Classes, AiCore, AiJson, AiProcess, AiRules;

procedure AddCommandTools(List: TAiToolList);
{ main thread, between turns: List's tools of the project's own (the settings files' "tools") replaced by those the
  settings files give now - the project's files with the user's trust -; a tool whose name the harness's has is left
  out with a line in Problems (may be nil) }
procedure UpdateProjectTools(List: TAiToolList; Problems: TStrings);

{ the input's timeout_seconds, Default without one, between 1 and 600 }
function TimeoutArg(Input: TJson; Default: Integer): Integer;
{ what a run of Name (UTF-8: 'Project1.exe', 'The command') says that ended as Ended after at most Seconds, with exit
  code Code and Output (UTF-8; its start and its end when it is long); Summary: the transcript's line }
function ProcessOutcome(const Name: string; Code: Integer; Ended: TKitRunEnd; Seconds: Integer; const Output: string;
  out Summary: string): string;

{ main thread: the rules of the settings files of the active project - of the folder Dir without one (an IDE string;
  '' none) -, the project's files with the user's trust; ProjectFile: the active project's ('' none) }
procedure LoadProjectRules(Rules: TAiRules; const Dir: string; out ProjectFile: string);
{ the hooks of Event run, one after the other, in the active project's folder - for FileName (an IDE string; '' none)
  those whose files match it, $FILE in their command its path -: '' when each succeeded or there was none, else what
  the first that failed said (UTF-8); Ran: how many ran. Any thread but the main one (Context runs there) }
function RunHooks(Context: TAiToolContext; Event: TAiHookEvent; const FileName: string; out Ran: Integer): string;
{ Files (IDE strings) saved in the main thread, then the afterSave hooks run for each file saved, and the files read
  again when a hook ran; Saved gets the names saved (UTF-8); '' when all went well, else what did not (UTF-8) }
function SaveWithHooks(Context: TAiToolContext; Files, Saved: TStrings): string;

implementation

uses
  Windows, SysUtils, ToolsAPI, AiText, AiIde, AiHost;

const
  DefaultCommandTimeout = 120;
  HookTimeout = 120;
  { the output a result keeps: its first and its last bytes }
  OutputHead = 8000;
  OutputTail = 12000;

type
  TRunCommandTool = class(TAiTool)
  private
    FInput: TJson;
    FCommand: string;          // the command line of the call (UTF-8)
    FDir: string;              // the folder it runs in (IDE string)
    FProject: string;          // the active project's file ('' none)
    FProblem: string;          // UTF-8
    FVerdict: TAiRuleVerdict;
    FRule: string;             // the pattern that decided it (UTF-8)
    FRememberFile: string;     // where Always Allow writes (IDE string)
    procedure Prepare;
    function Ready(Context: TAiToolContext; Input: TJson; Res: TAiToolResult): Boolean;
  protected
    { the call's command line (UTF-8); '' with Problem when there is none }
    function CommandOf(Input: TJson; out Problem: string): string; virtual;
    { the folder it runs in without a folder in the input (an IDE string; '' the active project's) }
    function DefaultFolder: string; virtual;
    { how long it may run }
    function Seconds(Input: TJson): Integer; virtual;
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function IsChange: Boolean; override;
    function RunsInMainThread: Boolean; override;
    function ApprovalKind(Input: TJson): TAiApprovalKind; override;
    function ListsChange(Input: TJson): Boolean; override;
    function Summarize(Input: TJson): string; override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    function Remember(Change: TAiChangePreview): string; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  { a tool of the project's own (a settings file's "tools"): its command line run as run_command runs one, the deny
    lists checked; without asking unless the file asks for it }
  TProjectTool = class(TRunCommandTool)
  private
    FDef: TAiToolDef;
  protected
    function CommandOf(Input: TJson; out Problem: string): string; override;
    function DefaultFolder: string; override;
    function Seconds(Input: TJson): Integer; override;
  public
    constructor Create(Def: TAiToolDef);
    destructor Destroy; override;
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function AsksFirst(Input: TJson): Boolean; override;
    function ReadsOnly(Input: TJson): Boolean; override;
    function ListsChange(Input: TJson): Boolean; override;
    function Summarize(Input: TJson): string; override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
  end;

  { a run of hooks: what the main thread finds (the project's folder, the hooks' commands), then the worker runs them }
  THookRun = class
  public
    Event: TAiHookEvent;
    FileName: string;          // IDE string
    Dir: string;               // the project's folder (IDE string)
    Commands: TStringList;     // UTF-8, $FILE replaced; Objects: nothing
    Sources: TStringList;      // the settings file of each (IDE string)
    constructor Create;
    destructor Destroy; override;
    procedure Prepare;
  end;

  { a save of files with its hooks: the main thread's parts }
  TSaveRun = class
  public
    Files, Saved, Failed: TStrings;
    procedure Save;
    procedure Reload;
  end;

procedure AddCommandTools(List: TAiToolList);
begin
  List.Add(TRunCommandTool.Create);
end;

procedure UpdateProjectTools(List: TAiToolList; Problems: TStrings);
var
  Rules: TAiRules;
  I: Integer;
  ProjectFile: string;
  Def: TAiToolDef;
begin
  for I := List.Count - 1 downto 0 do
    if List[I] is TProjectTool then List.Remove(List[I]);
  Rules := TAiRules.Create;
  try
    LoadProjectRules(Rules, '', ProjectFile);
    { the definitions pass to the tools }
    Rules.Tools.OwnsObjects := False;
    for I := 0 to Rules.Tools.Count - 1 do
    begin
      Def := TAiToolDef(Rules.Tools[I]);
      if List.FindAny(Def.Name) <> nil then
      begin
        if Problems <> nil then
          Problems.Add(Def.Source + ': the tool "' + Def.Name + '" has the name of one of the assistant''s own');
        Def.Free;
      end
      else
        List.Add(TProjectTool.Create(Def));
    end;
  finally
    Rules.Free;
  end;
end;

function TimeoutArg(Input: TJson; Default: Integer): Integer;
begin
  Result := Input.Int('timeout_seconds', Default);
  if Result < 1 then Result := 1;
  if Result > 600 then Result := 600;
end;

{ Output's first and last bytes when it is longer than they are, the bytes left out said between them }
function HeadAndTail(const Output: string): string;
var
  Head, Tail: string;
  Cut: Integer;
begin
  if Length(Output) <= OutputHead + OutputTail then
  begin
    Result := Output;
    Exit;
  end;
  Head := TruncateUtf8(Output, OutputHead);
  { the tail from a character's first byte on }
  Cut := Length(Output) - OutputTail + 1;
  while (Cut <= Length(Output)) and (Ord(Output[Cut]) and $C0 = $80) do Inc(Cut);
  Tail := Copy(Output, Cut, MaxInt);
  Result := Head + Format(#10'[... %d bytes of the output left out ...]'#10, [Length(Output) - Length(Head) -
    Length(Tail)]) + Tail;
end;

function ProcessOutcome(const Name: string; Code: Integer; Ended: TKitRunEnd; Seconds: Integer; const Output: string;
  out Summary: string): string;
var
  Shown: string;
begin
  Shown := HeadAndTail(Output);
  if Trim(Shown) = '' then Shown := '(no output)';
  case Ended of
    reCancelled:
      begin
        Result := Format('The user stopped the assistant, and %s was ended. Its output:', [Name]);
        Summary := 'stopped';
      end;
    reTimedOut:
      begin
        Result := Format('%s did not end within %d seconds and was ended. Its output:', [Name, Seconds]);
        Summary := 'ended after the time limit';
      end;
  else
    Result := Format('%s ended with exit code %d. Its output:', [Name, Code]);
    Summary := Format('exit code %d', [Code]);
  end;
  Result := Result + #10 + Shown;
end;

{ a command's output as UTF-8: as it is when it is UTF-8, else in the console's code page (cmd's own commands and most
  console programs write to a pipe in it) }
function CommandOutputText(const Output: string): string;
begin
  if IsValidUtf8(Output) then Result := Output
  else Result := WideToUtf8(CodePageToWide(Output, GetOEMCP));
end;

{ cmd.exe of the system folder: never one the project's folder or the PATH puts first }
function CmdExe: WideString;
var
  Buf: array[0..MAX_PATH] of WideChar;
begin
  Buf[GetSystemDirectoryW(Buf, MAX_PATH)] := #0;
  Result := WideString(PWideChar(@Buf[0])) + '\cmd.exe';
end;

{ Command (UTF-8) run by cmd.exe in Dir (an IDE string) for at most Seconds: its exit code, how it ended and its output
  (UTF-8, LF). Raises EOSError when cmd.exe cannot be started }
function RunCommandLine(Context: TAiToolContext; const Command, Dir: string; Seconds: Integer; out Ended: TKitRunEnd;
  out Output: string): Integer;
var
  Errors: string;
begin
  Result := RunProcessEx(KitQuoteArg(CmdExe) + ' /d /s /c "' + Utf8ToWide(Command) + '"', CodePageToWide(Dir, CP_ACP),
    nil, True, Output, Errors, Cardinal(Seconds) * 1000, Context.Cancelled, Ended);
  Output := NormalizeNewLines(CommandOutputText(Output), #10);
end;

procedure LoadProjectRules(Rules: TAiRules; const Dir: string; out ProjectFile: string);
var
  P: IOTAProject;
  Trusted: TStringList;
begin
  P := ActiveProject;
  if P <> nil then ProjectFile := KitProjectFile(P) else ProjectFile := '';
  Trusted := TStringList.Create;
  try
    ReadTrustedSettings(Trusted);
    if ProjectFile <> '' then Rules.Load(ProjectFile, Trusted)
    else if Dir <> '' then Rules.Load(IncludeTrailingPathDelimiter(Dir), Trusted)
    else Rules.Load('', Trusted);
  finally
    Trusted.Free;
  end;
end;

{ ---------------------------------------------------------------- hooks }

constructor THookRun.Create;
begin
  inherited Create;
  Commands := TStringList.Create;
  Sources := TStringList.Create;
end;

destructor THookRun.Destroy;
begin
  Sources.Free;
  Commands.Free;
  inherited;
end;

procedure THookRun.Prepare;
var
  Rules: TAiRules;
  L: TList;
  I: Integer;
  H: TAiHook;
  ProjectFile: string;
begin
  Rules := TAiRules.Create;
  L := TList.Create;
  try
    LoadProjectRules(Rules, '', ProjectFile);
    if ProjectFile = '' then Exit;
    Dir := ExtractFileDir(ProjectFile);
    Rules.HooksOf(Event, FileName, L);
    for I := 0 to L.Count - 1 do
    begin
      H := TAiHook(L[I]);
      Commands.Add(StringReplace(H.Command, '$FILE', '"' + IdeToUtf8(FileName) + '"', [rfReplaceAll]));
      Sources.Add(H.Source);
    end;
  finally
    L.Free;
    Rules.Free;
  end;
end;

function RunHooks(Context: TAiToolContext; Event: TAiHookEvent; const FileName: string; out Ran: Integer): string;
var
  Run: THookRun;
  I, Code: Integer;
  Ended: TKitRunEnd;
  Output, Summary: string;
begin
  Result := '';
  Ran := 0;
  Run := THookRun.Create;
  try
    Run.Event := Event;
    Run.FileName := FileName;
    Context.RunInMainThread(Run.Prepare);
    for I := 0 to Run.Commands.Count - 1 do
    begin
      Context.Status('Running the ' + HookEventName(Event) + ' hook ' + ShortLine(Run.Commands[I], 60) + ' ...');
      try
        Code := RunCommandLine(Context, Run.Commands[I], Run.Dir, HookTimeout, Ended, Output);
        Inc(Ran);
        if (Code <> 0) or (Ended <> reExited) then
          Result := Format('The %s hook of %s failed: ', [HookEventName(Event), IdeToUtf8(Run.Sources[I])]) +
            ProcessOutcome('"' + Run.Commands[I] + '"', Code, Ended, HookTimeout, Output, Summary);
      except
        on E: Exception do
          Result := Format('The %s hook "%s" could not be started: %s', [HookEventName(Event), Run.Commands[I],
            IdeToUtf8(E.Message)]);
      end;
      if Result <> '' then Exit;
    end;
  finally
    Run.Free;
  end;
end;

procedure TSaveRun.Save;
begin
  SaveFiles(Files, Saved, Failed);
end;

procedure TSaveRun.Reload;
var
  I: Integer;
begin
  for I := 0 to Files.Count - 1 do KitReloadModule(FindModuleOf(Files[I]));
end;

function SaveWithHooks(Context: TAiToolContext; Files, Saved: TStrings): string;
var
  Run: TSaveRun;
  I, N, Total: Integer;
  Problem: string;
begin
  Result := '';
  Run := TSaveRun.Create;
  try
    Run.Files := Files;
    Run.Saved := Saved;
    Run.Failed := TStringList.Create;
    try
      Context.RunInMainThread(Run.Save);
      if Run.Failed.Count > 0 then Result := 'Not saved:'#10 + Run.Failed.Text;
    finally
      Run.Failed.Free;
    end;
    Total := 0;
    for I := 0 to Saved.Count - 1 do
    begin
      Problem := RunHooks(Context, heAfterSave, Utf8ToIde(Saved[I]), N);
      Inc(Total, N);
      if Problem <> '' then Result := Result + Problem + #10;
    end;
    { what a hook changed on disk (a formatter) reaches the editor }
    if Total > 0 then Context.RunInMainThread(Run.Reload);
  finally
    Run.Free;
  end;
end;

{ ---------------------------------------------------------------- run_command }

function TRunCommandTool.Name: string;
begin
  Result := 'run_command';
end;

function TRunCommandTool.Description: string;
begin
  Result := 'Runs a command line with cmd.exe in a folder (default: the active project''s folder) and returns its ' +
    'exit code and output (stdout and stderr together; a long output''s start and end). Use it for what the other ' +
    'tools do not do: build scripts, generators, console test runners, command-line tools. The command runs ' +
    'without a window and without input: nothing may wait for a key or a prompt. cmd''s syntax: && between ' +
    'commands, "powershell -NoProfile -File x.ps1" for a script. It is ended after timeout_seconds. The user ' +
    'approves each command unless their rules allow it; a command their rules deny is refused. Prefer the IDE''s ' +
    'tools (compile_project, build_project, run_program, run_tests, the git tools) where they do the work.';
end;

procedure TRunCommandTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'command', 'string', 'The command line, as typed at a cmd prompt.', True);
  SchemaProp(Schema, 'folder', 'string', 'The folder to run it in: absolute, or relative to the active project''s ' +
    'folder (default: that folder).', False);
  SchemaProp(Schema, 'timeout_seconds', 'integer', Format('How long it may run (default %d, at most 600).',
    [DefaultCommandTimeout]), False);
end;

function TRunCommandTool.IsChange: Boolean;
begin
  Result := True;
end;

function TRunCommandTool.RunsInMainThread: Boolean;
begin
  Result := False;
end;

function TRunCommandTool.ApprovalKind(Input: TJson): TAiApprovalKind;
begin
  Result := akCommand;
end;

{ what a command changed cannot be put back: the review lists it }
function TRunCommandTool.ListsChange(Input: TJson): Boolean;
begin
  Result := True;
end;

function TRunCommandTool.Summarize(Input: TJson): string;
begin
  Result := ShortLine(Input.Str('command'), 80);
end;

function TRunCommandTool.CommandOf(Input: TJson; out Problem: string): string;
begin
  Result := Input.Str('command');
  if Trim(Result) = '' then Problem := 'The command is empty.' else Problem := '';
end;

function TRunCommandTool.DefaultFolder: string;
begin
  Result := '';
end;

function TRunCommandTool.Seconds(Input: TJson): Integer;
begin
  Result := TimeoutArg(Input, DefaultCommandTimeout);
end;

{ main thread: the folder, the project, and what the rules say of the command }
procedure TRunCommandTool.Prepare;
var
  Rules: TAiRules;
begin
  FProblem := '';
  FVerdict := rvAsk;
  FRule := '';
  FProject := KitProjectFile(ActiveProject);
  if Trim(FInput.Str('folder')) <> '' then FDir := ArgPath(FInput, 'folder')
  else if DefaultFolder <> '' then FDir := DefaultFolder
  else if FProject <> '' then FDir := ExtractFilePath(FProject)
  else
  begin
    FProblem := 'No project is open: name the folder to run the command in.';
    Exit;
  end;
  FDir := ExcludeTrailingPathDelimiter(FDir);
  if not DirectoryExists(FDir) then
  begin
    FProblem := 'There is no folder ' + IdeToUtf8(FDir) + '.';
    Exit;
  end;
  Rules := TAiRules.Create;
  try
    LoadProjectRules(Rules, FDir, FProject);
    FVerdict := Rules.Verdict(FCommand, FRule);
  finally
    Rules.Free;
  end;
  if FProject <> '' then FRememberFile := ProjectSettingsFile(ExtractFilePath(FProject))
  else FRememberFile := UserSettingsFile;
end;

function TRunCommandTool.Ready(Context: TAiToolContext; Input: TJson; Res: TAiToolResult): Boolean;
begin
  FInput := Input;
  FCommand := CommandOf(Input, FProblem);
  if FProblem = '' then
    if Context <> nil then Context.RunInMainThread(Prepare) else Prepare;
  if (FProblem = '') and (FVerdict = rvDeny) then
    FProblem := Format('Refused: the user''s rules deny this command (the pattern "%s" of a settings.json). Do not ' +
      'try it in another form; ask the user if it is needed.', [FRule]);
  Result := FProblem = '';
  if not Result then Res.Fail(FProblem);
end;

function TRunCommandTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
begin
  Result := Ready(nil, Input, Res);
  if not Result then Exit;
  Change.Title := 'Run ' + Utf8ToIde(Summarize(Input));
  Change.IsAction := True;
  Change.Before := Utf8ToIde(FCommand);
  Change.After := 'in ' + FDir;
  Change.Notes := Format('It runs with your rights, for at most %d seconds.', [Seconds(Input)]);
  Change.EditName := 'command';
  Change.EditText := Input.Str('command');
  Change.Allowed := FVerdict = rvAllow;
  if FProject <> '' then Change.RememberText := 'Always Allow in This Project'
  else Change.RememberText := 'Always Allow';
end;

{ the command written into the settings file; a file the user trusted (or a new one) stays trusted with it, one they
  did not trust yet stays so }
function TRunCommandTool.Remember(Change: TAiChangePreview): string;
var
  Problem: string;
  WasTrusted: Boolean;
begin
  WasTrusted := not FileExists(FRememberFile) or SettingsTrusted(FRememberFile) or
    SameText(FRememberFile, UserSettingsFile);
  Problem := RememberAllowedCommand(FRememberFile, Change.EditText);
  if Problem <> '' then
    Result := 'The command could not be remembered: ' + Problem
  else if WasTrusted then
  begin
    TrustSettings(FRememberFile, True);
    Result := 'This command runs without asking from now on (' + IdeToUtf8(FRememberFile) + ').';
  end
  else
    Result := 'The command was added to ' + IdeToUtf8(FRememberFile) + ', which you have not trusted yet: it is ' +
      'asked about until you trust the file.';
end;

procedure TRunCommandTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  Limit, Code: Integer;
  Ended: TKitRunEnd;
  Output, Summary: string;
begin
  if not Ready(Context, Input, Res) then Exit;
  Limit := Seconds(Input);
  Context.Status('Running ' + Summarize(Input) + ' ...');
  try
    Code := RunCommandLine(Context, FCommand, FDir, Limit, Ended, Output);
  except
    on E: Exception do
    begin
      Res.Fail('cmd.exe could not be started: ' + IdeToUtf8(E.Message));
      Exit;
    end;
  end;
  Res.Ok(ProcessOutcome('The command', Code, Ended, Limit, Output, Summary), Summary);
end;

{ ---------------------------------------------------------------- the project's tools }

constructor TProjectTool.Create(Def: TAiToolDef);
begin
  inherited Create;
  FDef := Def;
end;

destructor TProjectTool.Destroy;
begin
  FDef.Free;
  inherited;
end;

function TProjectTool.Name: string;
begin
  Result := FDef.Name;
end;

function TProjectTool.Description: string;
begin
  Result := FDef.Description;
  if Result <> '' then Result := Result + ' ';
  Result := Result + '(The project''s own tool: runs a command line and returns its exit code and output.)';
end;

procedure TProjectTool.DefineInput(Schema: TJson);
var
  I: Integer;
  P: TAiToolParam;
begin
  for I := 0 to FDef.ParamCount - 1 do
  begin
    P := FDef.Param(I);
    if P.Values <> '' then SchemaEnum(Schema, P.Name, P.Values, P.Description, not P.Optional)
    else SchemaProp(Schema, P.Name, 'string', P.Description, not P.Optional);
  end;
end;

function TProjectTool.CommandOf(Input: TJson; out Problem: string): string;
begin
  Result := FDef.CommandLine(Input, Problem);
end;

function TProjectTool.DefaultFolder: string;
begin
  Result := FDef.Dir;
end;

function TProjectTool.Seconds(Input: TJson): Integer;
begin
  Result := FDef.Timeout;
  if Result <= 0 then Result := DefaultCommandTimeout;
  if Result > 3600 then Result := 3600;
end;

function TProjectTool.AsksFirst(Input: TJson): Boolean;
begin
  Result := FDef.AskFirst;
end;

function TProjectTool.ReadsOnly(Input: TJson): Boolean;
begin
  Result := FDef.ReadOnly;
end;

function TProjectTool.ListsChange(Input: TJson): Boolean;
begin
  Result := not FDef.ReadOnly;
end;

function TProjectTool.Summarize(Input: TJson): string;
var
  Problem: string;
begin
  Result := ShortLine(FDef.CommandLine(Input, Problem), 80);
  if Result = '' then Result := FDef.Name;
end;

{ the file asked for its approval: the command line as it runs, not changed in the approval, not remembered }
function TProjectTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
begin
  Result := inherited Preview(Input, Change, Res);
  if not Result then Exit;
  Change.Title := 'Run the project''s tool ' + Utf8ToIde(FDef.Name);
  Change.EditName := '';
  Change.EditText := '';
  Change.Allowed := False;
  Change.RememberText := '';
end;

end.