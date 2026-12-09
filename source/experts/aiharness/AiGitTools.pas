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

{ The harness's tools for the project's Git repository, read only: git_status, git_diff, git_log. They
  run git.exe of Git for Windows (the kit's KitFindGitExe: the Git expert's setting GitPath under the
  IDE's key when it names one, else the PATH, else Git for Windows' folder) in the active project's
  folder, as the Git expert runs it (KitRunGit), in the worker thread. Git reads the disk: unsaved
  changes in the editor are not in what it shows. An argument that begins with '-' is refused, so that
  nothing the model gives is taken as an option. }

interface

uses
  AiCore;

procedure AddGitTools(List: TAiToolList);

implementation

uses
  Windows, SysUtils, Classes, ToolsAPI, AiJson, AiText, AiHttp, AiIde, AiProcess;

const
  GitTimeout = 60 * 1000;
  DefaultLogCount = 20;
  MaxLogCount = 200;

type
  { what the git tools share: git.exe, the folder it runs in and the input's path, found in the main thread
    (Ready); a run of git there (Run) }
  TGitTool = class(TAiTool)
  private
    FExe: WideString;
    FDir: string;              // the active project's folder (UTF-8)
    FPath: string;             // the input's path against it, with '/' (UTF-8; '' none)
    FInput: TJson;
    FProblem: string;
    procedure Prepare;
  protected
    { git.exe, the folder and the path of Input; False with Res failed }
    function Ready(Context: TAiToolContext; Input: TJson; Res: TAiToolResult): Boolean;
    { git with Args in the project's folder: its output (LF), or Res failed }
    function Run(Context: TAiToolContext; const Args: array of string; Res: TAiToolResult; out Output: string): Boolean;
    { git with Args, then '--' and the input's path when it has one (Args gets them), as Run }
    function RunOnPath(Context: TAiToolContext; Args: TStrings; Res: TAiToolResult; out Output: string): Boolean;
    property Path: string read FPath;
  public
    function RunsInMainThread: Boolean; override;
    function Summarize(Input: TJson): string; override;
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

procedure AddGitTools(List: TAiToolList);
begin
  List.Add(TGitStatusTool.Create);
  List.Add(TGitDiffTool.Create);
  List.Add(TGitLogTool.Create);
end;

{ ---------------------------------------------------------------- TGitTool }

function TGitTool.RunsInMainThread: Boolean;
begin
  Result := False;
end;

function TGitTool.Summarize(Input: TJson): string;
begin
  Result := FileNamePart(Input.Str('path'));
end;

{ main thread: git.exe, the project's folder and the path }
procedure TGitTool.Prepare;
var
  P: IOTAProject;
  F: string;
begin
  FProblem := '';
  FExe := '';
  P := ActiveProject;
  if P = nil then
  begin
    FProblem := 'No project is open: git runs in the active project''s folder.';
    Exit;
  end;
  FDir := IdeToUtf8(ExcludeTrailingPathDelimiter(ProjectFolder(P)));
  FPath := '';
  if Trim(FInput.Str('path')) <> '' then
  begin
    F := ArgPath(FInput, 'path');
    { relative to the project's folder, as git takes it there }
    if SameText(Copy(F, 1, Length(ProjectFolder(P))), ProjectFolder(P)) then
      F := Copy(F, Length(ProjectFolder(P)) + 1, MaxInt);
    FPath := IdeToUtf8(StringReplace(F, '\', '/', [rfReplaceAll]));
  end;
  FExe := KitFindGitExe(CodePageToWide(KitReadRegString(KitIdeRegKey(KitGitSubKey, ''), 'GitPath', ''), CP_ACP));
  if FExe = '' then
    FProblem := 'git.exe was not found: install Git for Windows, or set its place in the Git expert''s settings.';
end;

function TGitTool.Ready(Context: TAiToolContext; Input: TJson; Res: TAiToolResult): Boolean;
begin
  FInput := Input;
  Context.RunInMainThread(Prepare);
  if (FProblem = '') and (FPath <> '') and (FPath[1] = '-') then FProblem := 'A path may not begin with "-".';
  Result := FProblem = '';
  if not Result then Res.Fail(FProblem);
end;

function TGitTool.Run(Context: TAiToolContext; const Args: array of string; Res: TAiToolResult;
  out Output: string): Boolean;
var
  Errors: string;
  Code: Integer;
begin
  Result := False;
  Code := KitRunGit(FExe, FDir, Args, Output, Errors, GitTimeout, Context.Cancelled);
  if Context.Cancelled then raise EAiCancelled.Create('Cancelled.');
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

function TGitTool.RunOnPath(Context: TAiToolContext; Args: TStrings; Res: TAiToolResult; out Output: string): Boolean;
var
  A: array of string;
  I: Integer;
begin
  if Path <> '' then
  begin
    Args.Add('--');
    Args.Add(Path);
  end;
  SetLength(A, Args.Count);
  for I := 0 to Args.Count - 1 do A[I] := Args[I];
  Result := Run(Context, A, Res, Output);
end;

{ Arg as an argument of git that the model gave: '' or one that does not begin with '-' }
function SafeArg(const Arg: string; out Problem: string): Boolean;
begin
  Result := (Arg = '') or (Arg[1] <> '-');
  if Result then Problem := '' else Problem := '"' + Arg + '": a revision may not begin with "-".';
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
    if not RunOnPath(Context, Args, Res, Output) then Exit;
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
    if not RunOnPath(Context, Args, Res, Output) then Exit;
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
    if not RunOnPath(Context, Args, Res, Output) then Exit;
  finally
    Args.Free;
  end;
  if Trim(Output) = '' then Output := '(no commits)'#10;
  Res.Ok(Output, Format('%d commits', [CountLines(Trim(Output))]));
end;

end.