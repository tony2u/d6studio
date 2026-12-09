{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiCommands;

{ The chat's slash commands: a message that begins with /name sends the command's prompt with the
  rest of the message as its arguments. The commands come built in (explain, fix, review, document,
  tests, fix-errors, agents, commit, init, exception, help) and from Markdown files of the harness's own folders - the user's
  (%LOCALAPPDATA%\D7AiHarness\Commands\*.md) and the project's (.d7ai\commands\*.md in the active
  project's folder and every folder above it) -, a file's name without .md the command's name. A
  later one of a name takes the place of an earlier: built in, the user's, the outermost folder's,
  ..., the project's own folder's. A file may begin with a front matter between two lines '---'
  whose line 'description: ...' says what the command does; the rest is the prompt, $ARGUMENTS in
  it replaced by the arguments (without it they follow the prompt), $HELP by the assistant's guide (HelpGuide). The code editor's local menu
  sends the built-in ones.
  Skills are Markdown files of the same kind, read the same way from the folders Skills (the user's) and
  .d7ai\skills (the project's): instructions for a kind of work that the system prompt lists by name and description
  and that the model reads with use_skill when a task needs one (SkillsPrompt). }

interface

{$I ..\kit\KitCompiler.inc}

uses
  Classes, Contnrs, AiCore;

type
  { a command, or a skill (Prompt: its instructions) }
  TAiCommand = class
  public
    Name: string;          // without the slash, lower case
    Description: string;   // UTF-8, one line
    Prompt: string;        // UTF-8
    FileName: string;      // IDE string; '' when built in
  end;

const
  { the project's folder of command files, under its folder and the folders above it }
  ProjectCommandFolder = ProjectHarnessFolder + '\commands';
  { the built-in commands the IDE's menus send }
  CmdExplain = 'explain';
  CmdFix = 'fix';
  CmdReview = 'review';
  CmdDocument = 'document';
  CmdTests = 'tests';
  CmdFixErrors = 'fix-errors';
  CmdAgents = 'agents';
  CmdCommit = 'commit';
  CmdInit = 'init';
  CmdException = 'exception';
  CmdHelp = 'help';

{ the user's folder of command files: %LOCALAPPDATA%\D7AiHarness\Commands\ }
function UserCommandFolder: string;
{ the commands for the project ProjectFile (an IDE string; '' for none) in L (TAiCommand, owned by
  L), sorted by name }
procedure ListCommands(const ProjectFile: string; L: TObjectList);
{ the user's folder of skill files: %LOCALAPPDATA%\D7AiHarness\Skills\ }
function UserSkillFolder: string;
{ the skills for the project ProjectFile in L, as ListCommands lists the commands (no built-in ones) }
procedure ListSkills(const ProjectFile: string; L: TObjectList);
{ the system prompt's part that lists the skills of L (UTF-8; '' none) }
function SkillsPrompt(L: TObjectList): string;
{ the command of L called Name (without the slash; any case); nil when there is none }
function FindCommand(L: TObjectList; const Name: string): TAiCommand;
{ Text (UTF-8) as a command: '/name', then the arguments after white space; False when it does not
  begin so or L has no such command }
function ParseCommand(L: TObjectList; const Text: string; out Cmd: TAiCommand; out Args: string): Boolean;
{ the command's prompt (UTF-8) with Args (UTF-8) in place of $ARGUMENTS, else after it }
function ExpandCommand(Cmd: TAiCommand; const Args: string): string;
{ the assistant's guide (UTF-8 Markdown): D6 Studio's help topics of it, which the package links (AIHELP); '' none }
function HelpGuide: string;
{ a command file's text (UTF-8) as its description and prompt }
procedure ParseCommandFile(const Text: string; out Description, Prompt: string);

implementation

uses
  SysUtils, AiText;

const
  ArgumentsMark = '$ARGUMENTS';
  HelpMark = '$HELP';
  { the most of a command file read, as a prompt }
  MaxCommandBytes = 65536;

type
  TBuiltIn = record
    Name: string;
    Description: string;
    Prompt: string;
  end;

const
  BuiltIns: array[0..10] of TBuiltIn = (
    (Name: CmdExplain; Description: 'Explain the selected code or the routine at the cursor';
     Prompt: 'Explain the code of the selection in the code editor - without a selection, the routine at the cursor: ' +
       'what it does, how it does it, and anything in it that may surprise a reader. Read what you need around it. ' +
       'Change nothing.'),
    (Name: CmdFix; Description: 'Find and fix bugs in the selected code or the routine at the cursor';
     Prompt: 'Find the bugs in the selection in the code editor - without a selection, in the routine at the cursor - ' +
       'and fix them. Say what is wrong before you change it, keep the changes small, and compile the project ' +
       'afterwards.'),
    (Name: CmdReview; Description: 'Review the selected code or the file in the code editor';
     Prompt: 'Review the selection in the code editor - without a selection, the whole file in it - for bugs, ' +
       'resource leaks, unhandled errors and risky code. List what you find with its line numbers, the most serious ' +
       'first, each with a short fix. Change nothing.'),
    (Name: CmdDocument; Description: 'Write documentation comments for the selected declarations';
     Prompt: 'Write documentation comments for the declarations in the selection in the code editor - without a ' +
       'selection, for the routine at the cursor - in the style the unit''s comments already have. Change nothing ' +
       'but the comments.'),
    (Name: CmdTests; Description: 'Write DUnit tests for the selected code or the routine at the cursor';
     Prompt: 'Write DUnit tests for the selection in the code editor - without a selection, for the routine at the ' +
       'cursor. Put them into the project group''s test project when it has one; otherwise propose where they go and ' +
       'ask before you make a test project.'),
    (Name: CmdFixErrors; Description: 'Compile the active project and fix its errors';
     Prompt: 'The active project does not compile. Compile it with compile_project, fix the errors it reports, and ' +
       'compile again until it compiles. Change only what the errors need.'),
    (Name: CmdAgents; Description: 'Split a piece of work among sub-agents that work at the same time';
     Prompt: 'Do the work below with sub-agents: split it into one to four independent tasks - separate parts of the ' +
       'project to read, separate files to change -, write each so that it stands alone, and hand them to sub-agents ' +
       'with run_agents in one call. Then check what they report and sum it up. Without work given below, review the ' +
       'active project''s units for bugs, resource leaks and risky code, the units shared out among the agents, and ' +
       'change nothing.'),
    (Name: CmdCommit; Description: 'Commit the work in the project''s Git repository';
     Prompt: 'Commit the work in the active project''s Git repository. Read git_status, the diffs (git_diff, staged ' +
       'and not), and git_log for the style of the messages, with the project''s instructions on commits. Group the ' +
       'changes into commits of related changes; for each, stage its files with git_stage and commit with git_commit ' +
       'and a concise message. Leave out build output and files that may hold secrets, and ask with ask_user where ' +
       'it is unclear what belongs. Never push.'),
    (Name: CmdInit; Description: 'Write the project''s AGENTS.md: what an assistant should know of it';
     Prompt: 'Write AGENTS.md in the active project''s folder: the instructions you and other assistants get with every ' +
       'message. Read the project first - its files (list_project_files), the project and package sources, its ' +
       'options (get_settings), its build scripts and README - and write, short and in Markdown: what the project is; ' +
       'how to build, run and test it; its folders and main units; the conventions its code follows (naming, ' +
       'layout, comments, compiler directives); what not to touch. Only what you found, nothing generic. When ' +
       'AGENTS.md exists, read it and change only what is missing or wrong. The user approves the file.'),
    (Name: CmdException; Description: 'Explain why the program stopped in the debugger: its exception, or the state at a breakpoint';
     Prompt: 'The program I am debugging has stopped in the debugger. Read where and why with debug_state: the ' +
       'exception it raised, if any, the call stack and the source around the stop. Look at the values that matter ' +
       'with debug_evaluate and at the code of the frames with read_file. Then explain what went wrong and why - at ' +
       'a breakpoint, what the state there shows - and propose a fix. Do not change code, step, continue or end the ' +
       'program until I ask.'),
    (Name: CmdHelp; Description: 'Show the assistant''s guide; with a question, the assistant answers it from the guide';
     Prompt: 'Answer my question about the AI Assistant below from its guide, which follows in <guide>. Say where in ' +
       'the guide the answer is (the section''s heading) and keep to what it says; when the guide does not answer it, ' +
       'say so. Do not call tools.'#10'<guide>'#10 + HelpMark + #10'</guide>'#10#10'My question: ' + ArgumentsMark));

const
  UserCommandName = 'Commands';
  UserSkillName = 'Skills';

function UserCommandFolder: string;
begin
  Result := HarnessDataFolder + UserCommandName + '\';
end;

function UserSkillFolder: string;
begin
  Result := HarnessDataFolder + UserSkillName + '\';
end;

function CompareCommands(A, B: Pointer): Integer;
begin
  Result := CompareText(TAiCommand(A).Name, TAiCommand(B).Name);
end;

function FindCommand(L: TObjectList; const Name: string): TAiCommand;
var
  I: Integer;
begin
  for I := 0 to L.Count - 1 do
  begin
    Result := TAiCommand(L[I]);
    if SameText(Result.Name, Name) then Exit;
  end;
  Result := nil;
end;

{ the command of Name in L, made when there is none }
function CommandOf(L: TObjectList; const Name: string): TAiCommand;
begin
  Result := FindCommand(L, Name);
  if Result <> nil then Exit;
  Result := TAiCommand.Create;
  Result.Name := LowerCase(Name);
  L.Add(Result);
end;

{ a command's name: letters, digits, '-', '_' and '.' }
function ValidName(const S: string): Boolean;
var
  I: Integer;
begin
  Result := S <> '';
  for I := 1 to Length(S) do
    if not (S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.']) then
    begin
      Result := False;
      Exit;
    end;
end;

procedure ParseCommandFile(const Text: string; out Description, Prompt: string);
var
  S, Line: string;
  P: Integer;
begin
  Description := '';
  S := NormalizeNewLines(Text, #10);
  { a UTF-8 byte order mark is gone already (DecodeText); a front matter between two lines '---' }
  if KitStartsWith(S, '---'#10) then
  begin
    P := Pos(#10'---', S);
    if P > 0 then
    begin
      Line := Copy(S, 5, P - 4);
      Delete(S, 1, P + 4);
      if (S <> '') and (S[1] = #10) then Delete(S, 1, 1);
      while Line <> '' do
      begin
        P := Pos(#10, Line);
        if P = 0 then P := Length(Line) + 1;
        if SameText(Trim(Copy(Line, 1, Pos(':', Line + ':') - 1)), 'description') then
          Description := Trim(Copy(Line, Pos(':', Line) + 1, P - Pos(':', Line) - 1));
        Delete(Line, 1, P);
      end;
    end;
  end;
  Prompt := Trim(S);
  if Description = '' then
  begin
    { the prompt's first line stands for it, a heading's marks left out }
    Description := Prompt;
    P := Pos(#10, Description);
    if P > 0 then SetLength(Description, P - 1);
    while (Description <> '') and (Description[1] = '#') do Delete(Description, 1, 1);
    Description := TruncateUtf8(Trim(Description), 80);
  end;
end;

{ the command files of Dir (an IDE string, with its trailing backslash) into L }
procedure ReadFolder(const Dir: string; L: TObjectList);
var
  SR: TSearchRec;
  Name, Text: string;
  Enc: TKitFileEncoding;
  C: TAiCommand;
begin
  if not DirectoryExists(Dir) then Exit;
  if FindFirst(Dir + '*.md', faAnyFile and not faDirectory, SR) <> 0 then Exit;
  try
    repeat
      Name := ChangeFileExt(SR.Name, '');
      if not ValidName(Name) then Continue;
      try
        Text := ReadTextFile(Dir + SR.Name, Enc);
      except
        Continue;   { a file that cannot be read is left out }
      end;
      if Length(Text) > MaxCommandBytes then Text := TruncateUtf8(Text, MaxCommandBytes);
      C := CommandOf(L, Name);
      ParseCommandFile(Text, C.Description, C.Prompt);
      C.FileName := Dir + SR.Name;
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;

{ the files of the harness's folders UserName (the user's) and .d7ai\ProjectName (the project's) added to L, a later one
  of a name in place of an earlier, then L sorted }
procedure ReadPlaces(const ProjectFile, UserName, ProjectName: string; L: TObjectList);
var
  I: Integer;
  Dirs: TStringList;
begin
  Dirs := TStringList.Create;
  try
    HarnessPlaces(ProjectFile, UserName, ProjectName, Dirs);
    for I := 0 to Dirs.Count - 1 do
      ReadFolder(Dirs[I] + '\', L);
  finally
    Dirs.Free;
  end;
  L.Sort(CompareCommands);
end;

procedure ListCommands(const ProjectFile: string; L: TObjectList);
var
  I: Integer;
  C: TAiCommand;
begin
  L.Clear;
  for I := Low(BuiltIns) to High(BuiltIns) do
  begin
    C := CommandOf(L, BuiltIns[I].Name);
    C.Description := BuiltIns[I].Description;
    C.Prompt := BuiltIns[I].Prompt;
  end;
  ReadPlaces(ProjectFile, UserCommandName, 'commands', L);
end;

procedure ListSkills(const ProjectFile: string; L: TObjectList);
begin
  L.Clear;
  ReadPlaces(ProjectFile, UserSkillName, 'skills', L);
end;

function SkillsPrompt(L: TObjectList): string;
var
  I: Integer;
begin
  Result := '';
  if L.Count = 0 then Exit;
  Result := 'Skills'#10 +
    '- The developer keeps instructions for kinds of work as skills. When a task matches a skill''s description, ' +
    'read the skill with use_skill before you begin it, and follow it. The skills:'#10;
  for I := 0 to L.Count - 1 do
    Result := Result + '  - ' + TAiCommand(L[I]).Name + ': ' + TAiCommand(L[I]).Description + #10;
end;

function ParseCommand(L: TObjectList; const Text: string; out Cmd: TAiCommand; out Args: string): Boolean;
var
  S: string;
  P: Integer;
begin
  Result := False;
  Cmd := nil;
  Args := '';
  S := TrimLeft(Text);
  if (Length(S) < 2) or (S[1] <> '/') then Exit;
  P := 2;
  while (P <= Length(S)) and not (S[P] in [#0..' ']) do Inc(P);
  Cmd := FindCommand(L, Copy(S, 2, P - 2));
  if Cmd = nil then Exit;
  Args := Trim(Copy(S, P, MaxInt));
  Result := True;
end;

function ExpandCommand(Cmd: TAiCommand; const Args: string): string;
begin
  if Pos(ArgumentsMark, Cmd.Prompt) > 0 then
    Result := StringReplace(Cmd.Prompt, ArgumentsMark, Args, [rfReplaceAll])
  else if Args <> '' then
    Result := Cmd.Prompt + #10#10 + Args
  else
    Result := Cmd.Prompt;
  if Pos(HelpMark, Result) > 0 then Result := StringReplace(Result, HelpMark, HelpGuide, [rfReplaceAll]);
end;

function HelpGuide: string;
begin
  Result := LinkedResource('AIHELP');
end;

end.
