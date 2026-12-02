{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit AiIde;

{ The AI harness's access to the IDE: the Open Tools API helpers shared with the other experts
  (..\kit\KitIde.inc: projects, open modules, editor buffers, the state of the code editor), and
  the paths of the model's tools - relative paths against the active project's folder - and of
  the compiler. Call it in the IDE's main thread. }

interface

uses
  Windows, SysUtils, Classes, Forms, ExtCtrls, ActnList, ToolsAPI, AiText, AiJson, AiCore;

{$DEFINE KIT_INTERFACE}
{$I ..\kit\KitIde.inc}
{$UNDEF KIT_INTERFACE}

{ the project called NameOrFile (its file, its file name or its name without extension); the
  active project when NameOrFile is empty; nil when there is none }
function FindProject(const NameOrFile: string): IOTAProject;

{ the open project a tool's input member Name names (FindProject; none: the active one); False with
  Problem (an IDE string) when there is none }
function ProjectArg(Input: TJson; const Name: string; out P: IOTAProject; out Problem: string): Boolean;
{ ProjectArg of the input member 'project'; False with Res failed, the problem given, when there is none }
function ProjectArgOrFail(Input: TJson; Res: TAiToolResult; out P: IOTAProject): Boolean;

{ a path the model gave (IDE string): relative paths against the active project's folder }
function ResolvePath(const Path: string): string;
{ a tool's input member Name as an IDE string, and as a path resolved }
function ArgIde(Input: TJson; const Name: string): string;
function ArgPath(Input: TJson; const Name: string): string;
{ FileName relative to the active project's folder when it lies inside it }
function DisplayPath(const FileName: string): string;

{ the lines around the lines First..Last of Text, numbered }
function Snippet(const Text: string; First, Last: Integer): string;

{ Delphi's folder, $(DELPHI) in paths }
function DelphiRootFolder: string;
{ Delphi's Bin folder (dcc32) }
function DelphiBinFolder: string;
{ S with $(DELPHI) - Delphi's folder - and any other $(NAME) - an environment variable - expanded }
function ExpandIdeMacros(const S: string): string;
{ the IDE's library path (Environment Options), $(DELPHI) and $(variables) expanded }
function IdeLibraryPath: string;

{ the options of the IDE and of a project; nil when the IDE gives none }
function EnvironmentOptions: IOTAEnvironmentOptions;
function ProjectOptionsOf(P: IOTAProject): IOTAProjectOptions;
{ the option Name of Options as text; '' when there is none }
function OptionText(const Options: IOTAOptions; const Name: string): string;

{ the file a build of P writes: its program (.exe) or library (.dll) in its output folder, its
  package (.bpl) in its package output folder (the IDE's when it names none); '' for no project }
function ProjectOutputFile(P: IOTAProject): string;

{ the process the IDE's debugger runs (its current one); nil when it runs none }
function DebugProcess: IOTAProcess;

{ the IDE's action Name - Delphi 7's component names, which D6 Studio's actions have too
  (RunRunCommand ...); nil when the IDE has none of that name }
function IdeAction(const Name: string): TContainedAction;

implementation

uses
  Variants, AiCompileCore;

{$I ..\kit\KitIde.inc}

function FindProject(const NameOrFile: string): IOTAProject;
var
  G: IOTAProjectGroup;
  I: Integer;
  P: IOTAProject;
  N: string;
begin
  Result := nil;
  N := Trim(NameOrFile);
  if N = '' then
  begin
    Result := ActiveProject;
    Exit;
  end;
  G := ProjectGroup;
  if G <> nil then
    for I := 0 to G.ProjectCount - 1 do
    begin
      P := G.Projects[I];
      if SameText(P.FileName, N) or SameText(ExtractFileName(P.FileName), N) or
        SameText(ChangeFileExt(ExtractFileName(P.FileName), ''), N) or SameText(P.FileName, ResolvePath(N)) then
      begin
        Result := P;
        Exit;
      end;
    end;
  P := ActiveProject;
  if (P <> nil) and (SameText(ChangeFileExt(ExtractFileName(P.FileName), ''), ChangeFileExt(ExtractFileName(N), '')) or
    SameText(P.FileName, ResolvePath(N))) then Result := P;
end;

function ProjectArg(Input: TJson; const Name: string; out P: IOTAProject; out Problem: string): Boolean;
begin
  P := FindProject(ArgIde(Input, Name));
  Result := P <> nil;
  if Result then Problem := ''
  else if Input.Str(Name) = '' then Problem := 'No project is open: open one with open_project, or make one with new_project.'
  else Problem := 'No such project is open: ' + ArgIde(Input, Name) + '. Open it with open_project.';
end;

function ProjectArgOrFail(Input: TJson; Res: TAiToolResult; out P: IOTAProject): Boolean;
var
  Problem: string;
begin
  Result := ProjectArg(Input, 'project', P, Problem);
  if not Result then Res.Fail(IdeToUtf8(Problem));
end;

function ResolvePath(const Path: string): string;
var
  P, Base: string;
begin
  P := Trim(StringReplace(Path, '/', '\', [rfReplaceAll]));
  if (Length(P) >= 2) and (P[1] = '"') and (P[Length(P)] = '"') then P := Copy(P, 2, Length(P) - 2);
  if P = '' then
  begin
    Result := '';
    Exit;
  end;
  if (Length(P) > 1) and ((P[2] = ':') or (Copy(P, 1, 2) = '\\')) then Result := ExpandFileName(P)
  else
  begin
    Base := ProjectFolder(ActiveProject);
    if Base = '' then Base := GetCurrentDir;
    Result := ExpandFileName(IncludeTrailingPathDelimiter(Base) + P);
  end;
end;

function ArgIde(Input: TJson; const Name: string): string;
begin
  Result := Utf8ToIde(Input.Str(Name));
end;

function ArgPath(Input: TJson; const Name: string): string;
begin
  Result := ResolvePath(ArgIde(Input, Name));
end;

function DisplayPath(const FileName: string): string;
var
  Base: string;
begin
  Base := ProjectFolder(ActiveProject);
  if (Base <> '') and SameText(Copy(FileName, 1, Length(Base)), Base) then
    Result := Copy(FileName, Length(Base) + 1, MaxInt)
  else
    Result := FileName;
end;

function Snippet(const Text: string; First, Last: Integer): string;
var
  Shown, Total, From: Integer;
begin
  From := First - 3;
  if From < 1 then From := 1;
  Result := NumberedLines(Text, From, Last - From + 4, Shown, Total);
end;

function ExpandIdeMacros(const S: string): string;
var
  Name, Value, Root: string;
  P, Q: Integer;
begin
  Result := S;
  P := Pos('$(', Result);
  if P = 0 then Exit;
  Root := ExcludeTrailingPathDelimiter(DelphiRootFolder);
  while P > 0 do
  begin
    Q := P + 2;
    while (Q <= Length(Result)) and (Result[Q] <> ')') do Inc(Q);
    if Q > Length(Result) then Break;
    Name := Copy(Result, P + 2, Q - P - 2);
    if SameText(Name, 'DELPHI') then Value := Root else Value := GetEnvironmentVariable(Name);
    Result := Copy(Result, 1, P - 1) + Value + Copy(Result, Q + 1, MaxInt);
    P := PosFrom('$(', Result, P + Length(Value));
  end;
end;

function IdeLibraryPath: string;
begin
  Result := ExpandIdeMacros(OptionText(EnvironmentOptions, 'LibraryPath'));
end;

function EnvironmentOptions: IOTAEnvironmentOptions;
begin
  try
    Result := (BorlandIDEServices as IOTAServices).GetEnvironmentOptions;
  except
    Result := nil;
  end;
end;

function ProjectOptionsOf(P: IOTAProject): IOTAProjectOptions;
begin
  Result := nil;
  if P = nil then Exit;
  try
    Result := P.ProjectOptions;
  except
    Result := nil;
  end;
end;

function OptionText(const Options: IOTAOptions; const Name: string): string;
var
  V: Variant;
begin
  Result := '';
  if Options = nil then Exit;
  try
    V := Options.Values[Name];
    if not VarIsEmpty(V) and not VarIsNull(V) then Result := V;
  except
    Result := '';
  end;
end;

{ the first word of a project's text: program, library or package }
function ProjectWord(const Text: string): string;
var
  I, Start: Integer;
  T: TAiPasToken;
begin
  I := 1;
  repeat
    Start := I;
    T := NextPasToken(Text, I);
  until T in [ptWord, ptEnd];
  if T = ptWord then Result := LowerCase(Copy(Text, Start, I - Start)) else Result := '';
end;

function ProjectOutputFile(P: IOTAProject): string;
var
  Dir, Ext, Text: string;
  FromEditor, Modified: Boolean;
begin
  Result := '';
  if P = nil then Exit;
  if SameText(ExtractFileExt(P.FileName), '.dpk') then
  begin
    Ext := '.bpl';
    Dir := OptionText(ProjectOptionsOf(P), 'PkgDllDir');
    if Dir = '' then Dir := OptionText(EnvironmentOptions, 'PackageDPLOutput');
  end
  else
  begin
    Text := '';
    try
      Text := ReadFileUtf8(P.FileName, FromEditor, Modified);
    except
      on Exception do ;
    end;
    if ProjectWord(Text) = 'library' then Ext := '.dll' else Ext := '.exe';
    Dir := OptionText(ProjectOptionsOf(P), 'OutputDir');
  end;
  Dir := ExpandIdeMacros(Dir);
  if (Dir = '') or not ((Length(Dir) > 1) and ((Dir[2] = ':') or (Copy(Dir, 1, 2) = '\\'))) then
    Dir := ProjectFolder(P) + Dir;
  Result := ExpandFileName(IncludeTrailingPathDelimiter(Dir) + ChangeFileExt(ExtractFileName(P.FileName), Ext));
end;

function DebugProcess: IOTAProcess;
var
  D: IOTADebuggerServices;
begin
  Result := nil;
  if not Supports(BorlandIDEServices, IOTADebuggerServices, D) or (D.ProcessCount = 0) then Exit;
  Result := D.CurrentProcess;
  if Result = nil then Result := D.Processes[0];
end;

function IdeAction(const Name: string): TContainedAction;
var
  L: TCustomActionList;
  I: Integer;
begin
  Result := nil;
  try
    L := (BorlandIDEServices as INTAServices).ActionList;
  except
    Exit;
  end;
  if L = nil then Exit;
  for I := 0 to L.ActionCount - 1 do
    if SameText(L.Actions[I].Name, Name) then
    begin
      Result := L.Actions[I];
      Exit;
    end;
end;

function DelphiRootFolder: string;
var
  M: array[0..MAX_PATH] of Char;
  Dir: string;
begin
  { Delphi 7's IOTAServices had GetRootDirectory; Delphi 6's has not, so the registry's
    RootDir (the IDE's own key), else the IDE's EXE in <Delphi>\Bin }
  Result := ExcludeTrailingPathDelimiter(DelphiRootFromRegistry);
  if Result <> '' then Exit;
  if GetModuleFileName(0, M, SizeOf(M)) > 0 then
  begin
    Dir := ExcludeTrailingPathDelimiter(ExtractFilePath(M));
    if SameText(ExtractFileName(Dir), 'Bin') then Result := ExtractFileDir(Dir);
  end;
end;

function DelphiBinFolder: string;
begin
  Result := DelphiRootFolder;
  if Result <> '' then Result := IncludeTrailingPathDelimiter(Result) + 'Bin';
  if (Result = '') or not FileExists(IncludeTrailingPathDelimiter(Result) + 'dcc32.exe') then
  begin
    Result := DelphiRootFromRegistry;
    if Result <> '' then Result := Result + 'Bin';
  end;
  if Result <> '' then Result := IncludeTrailingPathDelimiter(Result);
end;

end.
