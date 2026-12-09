{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiGitTools;

{ The harness's tools for the project's Git repository: git_status, git_diff and git_log read it; git_stage,
  git_unstage, git_commit, git_branch and git_stash change it, each approved first (Git changes) - no push, pull,
  fetch, reset of the work tree, rebase, merge or clean. They run git.exe of Git for Windows (HarnessGitExe: the
  harness's setting GitPath when it names one, else the PATH, else Git for Windows' folder) in the active project's
  folder, as the kit runs it (KitRunGit), in the worker thread. Git reads the disk: staging saves the files there with
  unsaved changes first; a branch switched or a stash pushed or popped is refused while files there hold unsaved
  changes, and the open files are read again afterwards. An argument that begins with '-' is refused, so that nothing
  the model gives is taken as an option. }

interface

uses
  AiCore;

const
  { the harness's setting of git.exe ('': found) }
  GitPathSetting = 'GitPath';

procedure AddGitTools(List: TAiToolList);
{ git.exe as the harness finds it; '' when there is none }
function HarnessGitExe: WideString;

implementation

uses
  Windows, SysUtils, Classes, ToolsAPI, AiJson, AiText, AiHttp, AiIde, AiProcess, AiHost, AiRules, AiCommandTools;

const
  GitTimeout = 60 * 1000;
  DefaultLogCount = 20;
  MaxLogCount = 200;

type
  { what the git tools share: git.exe, the folder it runs in and the input's paths, found in the main thread
    (Ready); a run of git there (Run) }
  TGitTool = class(TAiTool)
  private
    FExe: WideString;
    FDir: string;              // the active project's folder (UTF-8)
    FIdeDir: string;           // the same as an IDE string, with its trailing backslash
    FPaths: TStringList;       // the input's path or paths against it, with '/' (UTF-8)
    FInput: TJson;
    FProblem: string;
    procedure Prepare;
  protected
    { git.exe, the folder and the paths of Input; False with Res failed. Context nil: in the main thread already }
    function Ready(Context: TAiToolContext; Input: TJson; Res: TAiToolResult): Boolean;
    { Method in the main thread (Context nil: there already) }
    procedure InMain(Context: TAiToolContext; Method: TThreadMethod);
    { git with Args in the project's folder: its output (LF), or Res failed }
    function Run(Context: TAiToolContext; const Args: array of string; Res: TAiToolResult; out Output: string): Boolean;
    { git with Args, then '--' and the input's paths when it has some (Args gets them), as Run }
    function RunOnPaths(Context: TAiToolContext; Args: TStrings; Res: TAiToolResult; out Output: string): Boolean;
    property Paths: TStringList read FPaths;
  public
    constructor Create;
    destructor Destroy; override;
    function RunsInMainThread: Boolean; override;
    function Summarize(Input: TJson): string; override;
  end;

  { a git tool that changes the repository: asked first as a Git change, which the chat's Changes cannot put back }
  TGitChangeTool = class(TGitTool)
  private
    FToSave: TStringList;      // the files SaveFirst saves (IDE strings)
    procedure CollectRepoFiles;
    procedure CheckSaved;
    procedure ReloadRepoFiles;
  protected
    { the files with unsaved changes in the repository's folder saved, the afterSave hooks run (worker thread); False
      with Res failed }
    function SaveFirst(Context: TAiToolContext; Res: TAiToolResult): Boolean;
    { none of them holds unsaved changes (any thread); False with Res failed }
    function NothingUnsaved(Context: TAiToolContext; Res: TAiToolResult): Boolean;
    { the open files read again from disk, after git changed them }
    procedure Reload(Context: TAiToolContext);
  public
    function IsChange: Boolean; override;
    function ApprovalKind(Input: TJson): TAiApprovalKind; override;
    function ListsChange(Input: TJson): Boolean; override;
    function ChangesCode(Input: TJson): Boolean; override;
  end;

  TGitStatusTool = class(TGitTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TGitDiffTool = class(TGitTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TGitLogTool = class(TGitTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  { git_stage and git_unstage: paths, or all }
  TGitStageTool = class(TGitChangeTool)
  private
    FUnstage: Boolean;
  public
    constructor Create(Unstage: Boolean);
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function Summarize(Input: TJson): string; override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TGitCommitTool = class(TGitChangeTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function Summarize(Input: TJson): string; override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  { git_branch and git_stash: an action; 'list' only reads }
  TGitActionTool = class(TGitChangeTool)
  protected
    { the action's git arguments (Args filled), or a problem (UTF-8) }
    function ActionArgs(Input: TJson; Args: TStrings): string; virtual; abstract;
    { the action changes the work tree's files }
    function ChangesFiles(Input: TJson): Boolean; virtual; abstract;
  public
    function AsksFirst(Input: TJson): Boolean; override;
    function ReadsOnly(Input: TJson): Boolean; override;
    function ChangesCode(Input: TJson): Boolean; override;
    function Summarize(Input: TJson): string; override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TGitBranchTool = class(TGitActionTool)
  protected
    function ActionArgs(Input: TJson; Args: TStrings): string; override;
    function ChangesFiles(Input: TJson): Boolean; override;
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
  end;

  TGitStashTool = class(TGitActionTool)
  protected
    function ActionArgs(Input: TJson; Args: TStrings): string; override;
    function ChangesFiles(Input: TJson): Boolean; override;
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
  end;

procedure AddGitTools(List: TAiToolList);
begin
  List.Add(TGitStatusTool.Create);
  List.Add(TGitDiffTool.Create);
  List.Add(TGitLogTool.Create);
  List.Add(TGitStageTool.Create(False));
  List.Add(TGitStageTool.Create(True));
  List.Add(TGitCommitTool.Create);
  List.Add(TGitBranchTool.Create);
  List.Add(TGitStashTool.Create);
end;

function HarnessGitExe: WideString;
begin
  Result := KitFindGitExe(CodePageToWide(HarnessSettings.ReadString(GitPathSetting, ''), CP_ACP));
end;

{ Arg as an argument of git that the model gave: '' or one that does not begin with '-' }
function SafeArg(const Arg: string; out Problem: string): Boolean;
begin
  Result := (Arg = '') or (Arg[1] <> '-');
  if Result then Problem := '' else Problem := '"' + Arg + '": an argument may not begin with "-".';
end;

{ the first line of S }
function FirstLineOf(const S: string): string;
var
  P: Integer;
begin
  P := Pos(#10, S);
  if P = 0 then Result := S else Result := Copy(S, 1, P - 1);
  Result := TrimRight(Result);
end;

{ ---------------------------------------------------------------- TGitTool }

constructor TGitTool.Create;
begin
  inherited Create;
  FPaths := TStringList.Create;
end;

destructor TGitTool.Destroy;
begin
  FPaths.Free;
  inherited;
end;

function TGitTool.RunsInMainThread: Boolean;
begin
  Result := False;
end;

function TGitTool.Summarize(Input: TJson): string;
begin
  Result := FileNamePart(Input.Str('path'));
end;

{ main thread: git.exe, the project's folder and the paths }
procedure TGitTool.Prepare;
var
  P: IOTAProject;
  F, Base: string;
  A: TJson;
  I: Integer;

  procedure AddPath(const Utf8: string);
  begin
    if Trim(Utf8) = '' then Exit;
    F := ResolvePath(Utf8ToIde(Utf8));
    { relative to the project's folder, as git takes it there }
    if SameText(Copy(F, 1, Length(Base)), Base) then F := Copy(F, Length(Base) + 1, MaxInt);
    if F = '' then F := '.';
    FPaths.Add(IdeToUtf8(StringReplace(F, '\', '/', [rfReplaceAll])));
  end;

begin
  FProblem := '';
  FExe := '';
  FPaths.Clear;
  P := ActiveProject;
  if P = nil then
  begin
    FProblem := 'No project is open: git runs in the active project''s folder.';
    Exit;
  end;
  Base := ProjectFolder(P);
  FIdeDir := IncludeTrailingPathDelimiter(Base);
  FDir := IdeToUtf8(ExcludeTrailingPathDelimiter(Base));
  AddPath(FInput.Str('path'));
  A := FInput.Arr('paths');
  if A <> nil then
    for I := 0 to A.Count - 1 do
      if A.Item(I).IsString then AddPath(A.Item(I).AsString);
  FExe := HarnessGitExe;
  if FExe = '' then
    FProblem := 'git.exe was not found: install Git for Windows, or set its place in the assistant''s settings.';
end;

function TGitTool.Ready(Context: TAiToolContext; Input: TJson; Res: TAiToolResult): Boolean;
var
  I: Integer;
begin
  FInput := Input;
  InMain(Context, Prepare);
  for I := 0 to FPaths.Count - 1 do
    if (FProblem = '') and (FPaths[I][1] = '-') then FProblem := 'A path may not begin with "-".';
  Result := FProblem = '';
  if not Result then Res.Fail(FProblem);
end;

procedure TGitTool.InMain(Context: TAiToolContext; Method: TThreadMethod);
begin
  if Context <> nil then Context.RunInMainThread(Method) else Method;
end;

function TGitTool.Run(Context: TAiToolContext; const Args: array of string; Res: TAiToolResult;
  out Output: string): Boolean;
var
  Errors: string;
  Code: Integer;
  Cancel: TKitCancelQuery;
begin
  Result := False;
  if Context <> nil then Cancel := Context.Cancelled else Cancel := nil;
  Code := KitRunGit(FExe, FDir, Args, Output, Errors, GitTimeout, Cancel);
  if (Context <> nil) and Context.Cancelled then raise EAiCancelled.Create('Cancelled.');
  if Code <> 0 then
  begin
    Errors := Trim(Errors);
    if Errors = '' then Errors := Trim(Output);
    if Errors = '' then Errors := Format('git ended with the exit code %d.', [Code]);
    Res.Fail(NormalizeNewLines(Errors, #10));
    Exit;
  end;
  Output := NormalizeNewLines(Output, #10);
  Result := True;
end;

function TGitTool.RunOnPaths(Context: TAiToolContext; Args: TStrings; Res: TAiToolResult; out Output: string): Boolean;
var
  A: array of string;
  I: Integer;
begin
  if FPaths.Count > 0 then
  begin
    Args.Add('--');
    Args.AddStrings(FPaths);
  end;
  SetLength(A, Args.Count);
  for I := 0 to Args.Count - 1 do A[I] := Args[I];
  Result := Run(Context, A, Res, Output);
end;

{ ---------------------------------------------------------------- TGitChangeTool }

function TGitChangeTool.IsChange: Boolean;
begin
  Result := True;
end;

function TGitChangeTool.ApprovalKind(Input: TJson): TAiApprovalKind;
begin
  Result := akGit;
end;

function TGitChangeTool.ListsChange(Input: TJson): Boolean;
begin
  Result := True;
end;

{ the index and the history are no code: the base changes no file a compile reads }
function TGitChangeTool.ChangesCode(Input: TJson): Boolean;
begin
  Result := False;
end;

procedure TGitChangeTool.CollectRepoFiles;
begin
  ModifiedFilesIn(FIdeDir, FToSave);
end;

procedure TGitChangeTool.CheckSaved;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    ModifiedFilesIn(FIdeDir, L);
    if L.Count > 0 then
      FProblem := 'These files hold unsaved changes, which git would write over: save them first (save_files), or ' +
        'ask the user.'#10 + IdeToUtf8(L.Text);
  finally
    L.Free;
  end;
end;

procedure TGitChangeTool.ReloadRepoFiles;
begin
  ReloadFilesIn(FIdeDir);
end;

function TGitChangeTool.SaveFirst(Context: TAiToolContext; Res: TAiToolResult): Boolean;
var
  Saved: TStringList;
  Problem: string;
begin
  FToSave := TStringList.Create;
  Saved := TStringList.Create;
  try
    InMain(Context, CollectRepoFiles);
    Problem := SaveWithHooks(Context, FToSave, Saved);
  finally
    Saved.Free;
    FreeAndNil(FToSave);
  end;
  Result := Problem = '';
  if not Result then Res.Fail('Git would not see these files'' changes, so nothing was staged:'#10 + Problem);
end;

function TGitChangeTool.NothingUnsaved(Context: TAiToolContext; Res: TAiToolResult): Boolean;
begin
  FProblem := '';
  InMain(Context, CheckSaved);
  Result := FProblem = '';
  if not Result then Res.Fail(FProblem);
end;

procedure TGitChangeTool.Reload(Context: TAiToolContext);
begin
  InMain(Context, ReloadRepoFiles);
end;

{ ---------------------------------------------------------------- git_status }

function TGitStatusTool.Name: string;
begin
  Result := 'git_status';
end;

function TGitStatusTool.Description: string;
begin
  Result := 'Shows the state of the Git repository of the active project''s folder: the branch, how far it is ' +
    'ahead of or behind its upstream, and the changed, staged and untracked files (git status --short --branch). ' +
    'Git reads the disk: unsaved changes in the editor are not in it. Read only.';
end;

procedure TGitStatusTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'path', 'string', 'Only this file or folder (relative to the project''s folder).', False);
end;

procedure TGitStatusTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  Output: string;
  N: Integer;
  Args: TStringList;
begin
  if not Ready(Context, Input, Res) then Exit;
  Args := TStringList.Create;
  try
    Args.Add('status');
    Args.Add('--short');
    Args.Add('--branch');
    if not RunOnPaths(Context, Args, Res, Output) then Exit;
  finally
    Args.Free;
  end;
  { the first line is the branch's }
  N := CountLines(Trim(Output)) - 1;
  if N <= 0 then Output := Output + '(no changes)'#10;
  if N < 0 then N := 0;
  Res.Ok(Output, Format('%d changed', [N]));
end;

{ ---------------------------------------------------------------- git_diff }

function TGitDiffTool.Name: string;
begin
  Result := 'git_diff';
end;

function TGitDiffTool.Description: string;
begin
  Result := 'Shows changes of the active project''s Git repository as a unified diff: by default the work tree''s ' +
    'changes against the index (what is not staged); with staged true, the index against HEAD; with commit, ' +
    'what that commit changed (git show); with base, the work tree against that revision. Optionally for one ' +
    'file or folder. Git reads the disk: unsaved changes in the editor are not in it. Read only.';
end;

procedure TGitDiffTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'path', 'string', 'Only this file or folder (relative to the project''s folder).', False);
  SchemaProp(Schema, 'staged', 'boolean', 'The staged changes (the index against HEAD).', False);
  SchemaProp(Schema, 'commit', 'string', 'A commit (hash, HEAD~1, a tag): what it changed.', False);
  SchemaProp(Schema, 'base', 'string', 'A revision to compare the work tree with (HEAD, a branch, a hash).', False);
  SchemaProp(Schema, 'stat', 'boolean', 'Only the files changed and their counts of lines (--stat).', False);
end;

procedure TGitDiffTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  Args: TStringList;
  Output, Problem: string;
begin
  if not SafeArg(Input.Str('commit'), Problem) or not SafeArg(Input.Str('base'), Problem) then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  if not Ready(Context, Input, Res) then Exit;
  Args := TStringList.Create;
  try
    if Input.Str('commit') <> '' then
    begin
      Args.Add('show');
      Args.Add('--format=commit %H%nAuthor: %an <%ae>%nDate:   %ad%n%n%w(0,4,4)%B');
      Args.Add(Input.Str('commit'));
    end
    else
    begin
      Args.Add('diff');
      if Input.Bool('staged', False) then Args.Add('--cached');
      if Input.Str('base') <> '' then Args.Add(Input.Str('base'));
    end;
    if Input.Bool('stat', False) then Args.Add('--stat');
    if not RunOnPaths(Context, Args, Res, Output) then Exit;
  finally
    Args.Free;
  end;
  if Trim(Output) = '' then Output := '(no differences)'#10;
  Res.Ok(Output, Format('%d lines', [CountLines(Output)]));
end;

{ ---------------------------------------------------------------- git_log }

function TGitLogTool.Name: string;
begin
  Result := 'git_log';
end;

function TGitLogTool.Description: string;
begin
  Result := 'Lists the commits of the active project''s Git repository, the newest first: hash, date, author and ' +
    'subject; optionally only those that changed a file or folder, or those of a revision range. Read only.';
end;

procedure TGitLogTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'path', 'string', 'Only the commits that changed this file or folder.', False);
  SchemaProp(Schema, 'revision', 'string', 'A revision or range (main, HEAD~10..HEAD); default: HEAD.', False);
  SchemaProp(Schema, 'max_count', 'integer', 'How many commits at most (default 20, at most 200).', False);
end;

procedure TGitLogTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  Args: TStringList;
  Count: Integer;
  Output, Problem: string;
begin
  if not SafeArg(Input.Str('revision'), Problem) then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  if not Ready(Context, Input, Res) then Exit;
  Count := Input.Int('max_count', DefaultLogCount);
  if Count < 1 then Count := 1;
  if Count > MaxLogCount then Count := MaxLogCount;
  Args := TStringList.Create;
  try
    Args.Add('log');
    Args.Add('-n');
    Args.Add(IntToStr(Count));
    Args.Add('--date=short');
    Args.Add('--format=%h %ad %an: %s');
    if Input.Str('revision') <> '' then Args.Add(Input.Str('revision'));
    if not RunOnPaths(Context, Args, Res, Output) then Exit;
  finally
    Args.Free;
  end;
  if Trim(Output) = '' then Output := '(no commits)'#10;
  Res.Ok(Output, Format('%d commits', [CountLines(Trim(Output))]));
end;

{ ---------------------------------------------------------------- git_stage / git_unstage }

constructor TGitStageTool.Create(Unstage: Boolean);
begin
  inherited Create;
  FUnstage := Unstage;
end;

function TGitStageTool.Name: string;
begin
  if FUnstage then Result := 'git_unstage' else Result := 'git_stage';
end;

function TGitStageTool.Description: string;
begin
  if FUnstage then
    Result := 'Takes files out of the index of the active project''s Git repository (git reset -- <paths>): their ' +
      'changes stay in the work tree, they are no longer staged. Asked first.'
  else
    Result := 'Stages files of the active project''s Git repository for the next commit (git add -A -- <paths>), ' +
      'new and deleted files too; files with unsaved changes in the editor are saved first. Stage only what belongs ' +
      'to the commit; never build output or files that hold secrets. Asked first.';
end;

procedure TGitStageTool.DefineInput(Schema: TJson);
begin
  SchemaArray(Schema, 'paths', 'string', 'The files or folders (relative to the project''s folder).', False);
  if FUnstage then SchemaProp(Schema, 'all', 'boolean', 'Everything that is staged.', False)
  else SchemaProp(Schema, 'all', 'boolean', 'Every change of the repository, new files included.', False);
end;

function TGitStageTool.Summarize(Input: TJson): string;
begin
  if Input.Bool('all', False) then Result := 'everything'
  else if Input.Arr('paths') = nil then Result := ''
  else if Input.Arr('paths').Count = 1 then Result := FileNamePart(Input.Arr('paths').Item(0).AsString)
  else Result := Format('%d paths', [Input.Arr('paths').Count]);
end;

function TGitStageTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
begin
  Result := Ready(nil, Input, Res);
  if not Result then Exit;
  if (Paths.Count = 0) and not Input.Bool('all', False) then
  begin
    Res.Fail('Name the paths, or all.');
    Result := False;
    Exit;
  end;
  Change.IsAction := True;
  if FUnstage then Change.Title := 'Unstage ' + Utf8ToIde(Summarize(Input))
  else Change.Title := 'Stage ' + Utf8ToIde(Summarize(Input));
  if Paths.Count > 0 then Change.Before := Utf8ToIde(Paths.Text)
  else if FUnstage then Change.Before := 'Everything that is staged'
  else Change.Before := 'Every change of the repository, new files included';
  if not FUnstage then Change.Notes := 'Files with unsaved changes there are saved first.';
end;

procedure TGitStageTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  Args: TStringList;
  Output: string;
begin
  if not Ready(Context, Input, Res) then Exit;
  if (Paths.Count = 0) and not Input.Bool('all', False) then
  begin
    Res.Fail('Name the paths, or all.');
    Exit;
  end;
  if not FUnstage and not SaveFirst(Context, Res) then Exit;
  Args := TStringList.Create;
  try
    if FUnstage then
    begin
      Args.Add('reset');
      Args.Add('-q');
    end
    else
    begin
      Args.Add('add');
      Args.Add('-A');
    end;
    if not RunOnPaths(Context, Args, Res, Output) then Exit;
  finally
    Args.Free;
  end;
  if not Run(Context, ['status', '--short'], Res, Output) then Exit;
  if Trim(Output) = '' then Output := '(no changes)'#10;
  if FUnstage then Res.Ok('Unstaged. The state now:'#10 + Output, 'unstaged')
  else Res.Ok('Staged. The state now:'#10 + Output, 'staged');
end;

{ ---------------------------------------------------------------- git_commit }

function TGitCommitTool.Name: string;
begin
  Result := 'git_commit';
end;

function TGitCommitTool.Description: string;
begin
  Result := 'Commits what is staged in the active project''s Git repository with a message (git commit -m): a ' +
    'subject line of at most about 72 characters in the style git_log shows, then, after an empty line, what and why ' +
    'when it needs saying. Nothing is pushed. The user sees the message first and may change it.';
end;

procedure TGitCommitTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'message', 'string', 'The commit message.', True);
end;

function TGitCommitTool.Summarize(Input: TJson): string;
begin
  Result := ShortLine(FirstLineOf(Input.Str('message')), 72);
end;

function TGitCommitTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
var
  Stat: string;
begin
  Result := Ready(nil, Input, Res) and Run(nil, ['diff', '--cached', '--stat'], Res, Stat);
  if not Result then Exit;
  if Trim(Input.Str('message')) = '' then
  begin
    Res.Fail('The message is empty.');
    Result := False;
    Exit;
  end;
  if Trim(Stat) = '' then
  begin
    Res.Fail('Nothing is staged: stage the files of the commit first (git_stage).');
    Result := False;
    Exit;
  end;
  Change.IsAction := True;
  Change.Title := 'Commit: ' + Utf8ToIde(Summarize(Input));
  Change.Before := Utf8ToIde(Input.Str('message'));
  Change.After := Utf8ToIde('Staged:'#10 + TrimRight(Stat));
  Change.EditName := 'message';
  Change.EditText := Input.Str('message');
end;

procedure TGitCommitTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  Output, Problem: string;
  Ran: Integer;
begin
  if not Ready(Context, Input, Res) then Exit;
  Problem := RunHooks(Context, heBeforeCommit, '', Ran);
  if Problem <> '' then
  begin
    Res.Fail('Nothing was committed: ' + Problem);
    Exit;
  end;
  if not Run(Context, ['commit', '-q', '-m', Input.Str('message')], Res, Output) then Exit;
  if not Run(Context, ['log', '-1', '--format=%h %s'], Res, Output) then Exit;
  Res.Ok('Committed ' + Trim(Output) + '. Nothing was pushed.', 'committed ' + Copy(Output, 1, Pos(' ', Output) - 1));
end;

{ ---------------------------------------------------------------- git_branch / git_stash }

function TGitActionTool.AsksFirst(Input: TJson): Boolean;
begin
  Result := Input.Str('action') <> 'list';
end;

function TGitActionTool.ReadsOnly(Input: TJson): Boolean;
begin
  Result := not AsksFirst(Input);
end;

function TGitActionTool.ChangesCode(Input: TJson): Boolean;
begin
  Result := ChangesFiles(Input);
end;

function TGitActionTool.Summarize(Input: TJson): string;
begin
  Result := Trim(Input.Str('action') + ' ' + Input.Str('name') + Input.Str('message'));
end;

function TGitActionTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
var
  Args: TStringList;
  Problem: string;
begin
  Result := Ready(nil, Input, Res);
  if not Result then Exit;
  Args := TStringList.Create;
  try
    Problem := ActionArgs(Input, Args);
  finally
    Args.Free;
  end;
  if Problem <> '' then
  begin
    Res.Fail(Problem);
    Result := False;
    Exit;
  end;
  if ChangesFiles(Input) and not NothingUnsaved(nil, Res) then
  begin
    Result := False;
    Exit;
  end;
  Change.IsAction := True;
  Change.Title := 'git ' + Copy(Name, 5, MaxInt) + ' ' + Utf8ToIde(Summarize(Input));
  Change.Before := Utf8ToIde('git ' + Copy(Name, 5, MaxInt) + ' ' + Summarize(Input));
  if ChangesFiles(Input) then Change.Notes := 'The files open in the editor are read again afterwards.';
end;

procedure TGitActionTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  Args: TStringList;
  Output, Problem: string;
begin
  if not Ready(Context, Input, Res) then Exit;
  Args := TStringList.Create;
  try
    Problem := ActionArgs(Input, Args);
    if Problem <> '' then
    begin
      Res.Fail(Problem);
      Exit;
    end;
    if ChangesFiles(Input) and not NothingUnsaved(Context, Res) then Exit;
    if not RunOnPaths(Context, Args, Res, Output) then Exit;
  finally
    Args.Free;
  end;
  if ChangesFiles(Input) then Reload(Context);
  if Trim(Output) = '' then Output := '(done)'#10;
  Res.Ok(Output, Input.Str('action'));
end;

function TGitBranchTool.Name: string;
begin
  Result := 'git_branch';
end;

function TGitBranchTool.Description: string;
begin
  Result := 'The branches of the active project''s Git repository: list them (read only), create one and switch to ' +
    'it (git switch -c, the changes kept), or switch to another (git switch; refused while files hold unsaved ' +
    'changes). Asked first, but list.';
end;

procedure TGitBranchTool.DefineInput(Schema: TJson);
begin
  SchemaEnum(Schema, 'action', 'list|create|switch', 'What to do.', True);
  SchemaProp(Schema, 'name', 'string', 'The branch (create, switch).', False);
end;

function TGitBranchTool.ActionArgs(Input: TJson; Args: TStrings): string;
var
  Action, BranchName: string;
begin
  Action := Input.Str('action');
  BranchName := Trim(Input.Str('name'));
  if not SafeArg(BranchName, Result) then Exit;
  if Action = 'list' then
  begin
    Args.Add('branch');
    Args.Add('--list');
    Exit;
  end;
  if BranchName = '' then
  begin
    Result := 'Name the branch.';
    Exit;
  end;
  Args.Add('switch');
  if Action = 'create' then Args.Add('-c');
  Args.Add(BranchName);
end;

function TGitBranchTool.ChangesFiles(Input: TJson): Boolean;
begin
  Result := Input.Str('action') = 'switch';
end;

function TGitStashTool.Name: string;
begin
  Result := 'git_stash';
end;

function TGitStashTool.Description: string;
begin
  Result := 'The stashes of the active project''s Git repository: list them (read only), push the work tree''s ' +
    'changes onto a stash (with a message), or pop the last one back. Push and pop are refused while files hold ' +
    'unsaved changes; asked first, but list.';
end;

procedure TGitStashTool.DefineInput(Schema: TJson);
begin
  SchemaEnum(Schema, 'action', 'list|push|pop', 'What to do.', True);
  SchemaProp(Schema, 'message', 'string', 'The stash''s message (push).', False);
end;

function TGitStashTool.ActionArgs(Input: TJson; Args: TStrings): string;
var
  Action: string;
begin
  Result := '';
  Action := Input.Str('action');
  Args.Add('stash');
  if Action = 'list' then Args.Add('list')
  else if Action = 'pop' then Args.Add('pop')
  else
  begin
    Args.Add('push');
    if Trim(Input.Str('message')) <> '' then
    begin
      Args.Add('-m');
      Args.Add(Input.Str('message'));
    end;
  end;
end;

function TGitStashTool.ChangesFiles(Input: TJson): Boolean;
begin
  Result := Input.Str('action') <> 'list';
end;

end.
