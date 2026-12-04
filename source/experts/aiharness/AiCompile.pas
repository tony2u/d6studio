{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit AiCompile;

{ The harness's compile tool (compile_project): the project compiled by Delphi's command-line
  compiler, dcc32, with what the editor holds - unsaved changes included - and its messages
  returned with file and line.

  The project's own output is not touched: everything goes to a scratch folder
  (AiCompileCore.ScratchFolder) -
    src\<project file>  a copy of the project file whose "in" paths are absolute and name the
                        scratch copies (src\m<n>\) of the units with unsaved changes (text or
                        form) and of the units dcc32 cannot read as they are (a BOM, UTF-16);
    src\<project>.cfg   the project's .cfg (written by the IDE when the project is saved): the
                        project's folder and the copied units' own folders first on the unit,
                        include, resource and object paths, then the .cfg's own, then the IDE's
                        library path (Delphi 7 writes the .cfg without it); the output folders
                        replaced;
    dcp\                copies of the .dcp files of the run-time packages the .cfg builds with
                        (-LU), first on the paths: Delphi 7's IDE holds the packages it compiled
                        with open for writing, and dcc32, which opens a .dcp denying writes, then
                        reports "Required package ... not found" for the original. A copy is
                        refreshed when its package's time or size changes;
    out\, dcu\          what the compiler writes.
  It makes the project (-M) like the IDE: units whose .dcu is up to date are not compiled again.
  The .dcu of every unit copied, this time or the last time, is deleted first, so that one
  compiled from changes that were undone since is not used. dcc32 runs in the project's folder,
  so the relative paths of the .cfg stay right. dcc32 reads its files and arguments in the
  system code page: the paths it gets are the short (8.3) ones when they hold other characters
  (the IDE's strings are UTF-8 in D6 Studio), and the files written for it are in the system
  code page; the names it prints are mapped back. Files with unsaved changes that the project
  file does not name (include files, units found on the search path) are compiled from disk; the
  result says so.
  The compiler runs in the worker thread (the IDE stays responsive); the IDE's parts run in the
  main thread. The messages also go to the IDE's Messages view, in the group "AI Harness".
  A project file that is not open is compiled from disk the same way.

  build_project builds an open project with the IDE's own compiler into the project's own output
  (Project | Compile, Project | Build); when that fails, the compile above gives the messages with
  file and line, which the IDE's builder does not hand to an expert. }

interface

uses
  ToolsAPI, AiJson, AiCore;

procedure AddCompileTools(List: TAiToolList);

{ builds P with the IDE's compiler into its own output - a make, or with Full a build of every unit -
  as Project | Compile and Project | Build do; True when it succeeded. Output: the file the build
  writes; Note: what became of it. Main thread. }
function BuildInIde(P: IOTAProject; Full: Boolean; out Output, Note: string): Boolean;
{ the project of a tool's input member 'project' that the IDE can build now - none runs under the debugger
  (Debugging: what to say then); False with Problem (UTF-8). Main thread. }
function BuildableProject(Input: TJson; const Debugging: string; out P: IOTAProject; out Problem: string): Boolean;

implementation

uses
  Windows, SysUtils, Classes, AiText, AiIde, AiCompileCore, AiProcess;

const
  GroupName = 'AI Harness';
  MaxListed = 100;
  MirroredList = 'mirrored.txt';
  CompileTimeout = 10 * 60;    // seconds dcc32 may take

type
  TCompileTool = class(TAiTool)
  private
    FInput: TJson;
    FProblem: string;
    FDcc: string;
    FCmd: string;
    FDir: string;              // the project's folder
    FRunDir: string;           // the same as dcc32 names it
    FProjFile: string;
    FOther: Boolean;          // FProjFile is not the active project (IsOtherProject)
    FScratch: string;
    FCompileFile: string;
    FMap: TStringList;         // original=scratch copy (IDE strings)
    FBack: TStringList;        // a scratch copy as dcc32 names it=original
    FFound: TStringList;       // the project file's units (originals)
    FNotIncluded: TStringList;
    FIncluded: Integer;
    FOutput: string;
    FExitCode: Integer;
    FEnded: TKitRunEnd;
    FResultText: string;
    FSummary: string;
    procedure Mirror(const F, Text: string; FE: IOTAFormEditor);
    procedure Prepare;
    procedure Report;
    function OriginalOf(const FileName: string): string;
  public
    constructor Create;
    destructor Destroy; override;
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function Summarize(Input: TJson): string; override;
    function RunsInMainThread: Boolean; override;
    function ChecksCode: Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  { the IDE's build into the project's output; the compile tool's messages when it fails }
  TBuildTool = class(TCompileTool)
  private
    FBuilt: Boolean;
    FOutputFile: string;
    FOutputNote: string;
    procedure Build;
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function IsChange: Boolean; override;
    function ApprovalKind(Input: TJson): TAiApprovalKind; override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

procedure AddCompileTools(List: TAiToolList);
begin
  List.Add(TCompileTool.Create);
  List.Add(TBuildTool.Create);
end;

function BuildInIde(P: IOTAProject; Full: Boolean; out Output, Note: string): Boolean;
var
  Before: Integer;
  Mode: TOTACompileMode;
begin
  Output := ProjectOutputFile(P);
  Before := FileAge(Output);
  if Full then Mode := cmOTABuild else Mode := cmOTAMake;
  Result := P.ProjectBuilder.BuildProject(Mode, False, True);
  if not FileExists(Output) then Note := 'it is not there'
  else if FileAge(Output) <> Before then Note := 'written now'
  else Note := 'up to date, not written again';
end;

procedure DeleteTree(const Dir: string);
var
  SR: TSearchRec;
  D: string;
begin
  D := IncludeTrailingPathDelimiter(Dir);
  if FindFirst(D + '*', faAnyFile, SR) = 0 then
    try
      repeat
        if (SR.Name = '.') or (SR.Name = '..') then Continue;
        if (SR.Attr and faDirectory) <> 0 then
        begin
          DeleteTree(D + SR.Name);
          RemoveDir(D + SR.Name);
        end
        else DeleteFile(D + SR.Name);
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
end;

function GetShortPathNameW_(lpszLongPath, lpszShortPath: PWideChar; cchBuffer: DWORD): DWORD; stdcall;
  external kernel32 name 'GetShortPathNameW';
function GetLongPathNameW_(lpszShortPath, lpszLongPath: PWideChar; cchBuffer: DWORD): DWORD; stdcall;
  external kernel32 name 'GetLongPathNameW';

{ a path as dcc32 can read it (an IDE string): itself when it is ASCII, else its short (8.3)
  form when the volume has one }
function CompilerPath(const P: string): string;
var
  Buf: array[0..1023] of WideChar;
  N: DWORD;
begin
  Result := P;
  if not HasHighBytes(P) then Exit;
  N := GetShortPathNameW_(PWideChar(CodePageToWide(P, CP_ACP)), Buf, Length(Buf));
  if (N > 0) and (N < DWORD(Length(Buf))) then Result := WideToCodePage(PWideChar(@Buf[0]), CP_ACP);
end;

{ a path for a file dcc32 reads: the compiler's form in the system code page }
function CompilerText(const P: string): string;
begin
  Result := IdeToSystem(CompilerPath(P));
end;

{ the long form of a path (an IDE string) that may hold short (8.3) names }
function LongPath(const P: string): string;
var
  Buf: array[0..1023] of WideChar;
  N: DWORD;
begin
  Result := P;
  if Pos('~', P) = 0 then Exit;
  N := GetLongPathNameW_(PWideChar(CodePageToWide(P, CP_ACP)), Buf, Length(Buf));
  if (N > 0) and (N < DWORD(Length(Buf))) then Result := WideToCodePage(PWideChar(@Buf[0]), CP_ACP);
end;

function NoSlash(const Dir: string): string;
begin
  Result := ExcludeTrailingPathDelimiter(Dir);
  if (Length(Result) = 2) and (Result[2] = ':') then Result := Result + '\';
end;

{ each folder of a ';' list (an IDE string) in the compiler's form and code page }
function CompilerList(const Dirs: string): string;
var
  L: TStringList;
  I: Integer;
begin
  Result := '';
  L := TStringList.Create;
  try
    KitSplitList(Dirs, L);
    for I := 0 to L.Count - 1 do
    begin
      if Result <> '' then Result := Result + ';';
      Result := Result + CompilerText(NoSlash(L[I]));
    end;
  finally
    L.Free;
  end;
end;

{ a path of the system code page (a unit's in the project file) in the one form CompilerText gives every
  path - its long names made short where it has characters beyond ASCII -, so that two spellings of one
  file compare equal }
function CompilerForm(const SysPath: string): string;
begin
  Result := CompilerText(LongPath(SystemToIde(SysPath)));
end;

{ the project's .cfg for the scratch build: Front (the project's folder and the copied units'
  folders) first on the paths, then the .cfg's own, then LibPath (the IDE's library path); the
  outputs replaced. Front, LibPath and Scratch are in the system code page already. }
function ScratchCfg(const CfgFile, Front, LibPath, Scratch: string): string;
var
  L, R: TStringList;
  I, K: Integer;
  S, Flag, Value, Tail: string;
  Seen: array[0..3] of Boolean;
const
  PathFlags: array[0..3] of string = ('-U', '-I', '-R', '-O');
begin
  L := TStringList.Create;
  R := TStringList.Create;
  try
    if FileExists(CfgFile) then L.Text := ReadFileBytes(CfgFile);
    if LibPath <> '' then Tail := ';' + LibPath else Tail := '';
    for K := 0 to 3 do Seen[K] := False;
    for I := 0 to L.Count - 1 do
    begin
      S := Trim(L[I]);
      if S = '' then Continue;
      Flag := UpperCase(Copy(S, 1, 3));
      if (Flag = '-LE') or (Flag = '-LN') or (UpperCase(Copy(S, 1, 2)) = '-E') or (UpperCase(Copy(S, 1, 2)) = '-N') then
        Continue;
      Flag := UpperCase(Copy(S, 1, 2));
      for K := 0 to 3 do
        if (Flag = PathFlags[K]) and not ((K = 2) and (UpperCase(Copy(S, 1, 3)) = '-R+')) then
        begin
          Value := Copy(S, 3, MaxInt);
          if (Length(Value) >= 2) and (Value[1] = '"') and (Value[Length(Value)] = '"') then
            Value := Copy(Value, 2, Length(Value) - 2);
          S := PathFlags[K] + '"' + Front + ';' + Value + Tail + '"';
          Seen[K] := True;
          Break;
        end;
      R.Add(S);
    end;
    for K := 0 to 3 do
      if not Seen[K] then R.Add(PathFlags[K] + '"' + Front + Tail + '"');
    R.Add('-E"' + NoSlash(Scratch + 'out') + '"');
    R.Add('-N"' + NoSlash(Scratch + 'dcu') + '"');
    R.Add('-LE"' + NoSlash(Scratch + 'out') + '"');
    R.Add('-LN"' + NoSlash(Scratch + 'out') + '"');
    Result := R.Text;
  finally
    R.Free;
    L.Free;
  end;
end;

{ the form of a form editor as a form file, as INTAFormEditor.GetFormResource gives it - in the
  form file's format: its text, or the binary form file (the resource header before the TPF0
  stream; RLINK32 cannot open the stream alone); '' when there is none }
function FormFile(FE: IOTAFormEditor): string;
var
  N: INTAFormEditor;
  S: TStringStream;
begin
  Result := '';
  if not Supports(FE, INTAFormEditor, N) then Exit;
  S := TStringStream.Create('');
  try
    N.GetFormResource(S);
    Result := S.DataString;
  finally
    S.Free;
  end;
end;

{ the file starts with a byte order mark: dcc32 cannot read it as it is }
function HasBom(const FileName: string): Boolean;
var
  F: TFileStream;
  Head: string;
  Enc: TKitFileEncoding;
begin
  Result := False;
  try
    F := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
    try
      SetLength(Head, 3);
      SetLength(Head, F.Read(Head[1], 3));
    finally
      F.Free;
    end;
  except
    Exit;
  end;
  Result := KitBomEncoding(Head, Enc);
end;

{ a file's text in the system code page, the encoding it has on disk converted }
function SystemText(const FileName: string): string;
var
  Enc: TKitFileEncoding;
begin
  Result := EncodeText(ReadTextFile(FileName, Enc), feAnsi);
end;

{ ---------------------------------------------------------------- TCompileTool }

constructor TCompileTool.Create;
begin
  inherited Create;
  FMap := TStringList.Create;
  FBack := TStringList.Create;
  FFound := TStringList.Create;
  FNotIncluded := TStringList.Create;
end;

destructor TCompileTool.Destroy;
begin
  FMap.Free;
  FBack.Free;
  FFound.Free;
  FNotIncluded.Free;
  inherited;
end;

function TCompileTool.Name: string;
begin
  Result := 'compile_project';
end;

function TCompileTool.Description: string;
begin
  Result := 'Compiles a project (the active one by default) with Delphi 6''s command-line compiler and returns its ' +
    'errors, warnings and hints with file and line. It compiles what the editor holds, unsaved changes included, ' +
    'and writes the program and the .dcu files to a scratch folder: the project''s own output folders and files ' +
    'are not touched. A project file that is not open in the IDE is compiled from disk. Call it after you change ' +
    'code to check the change, and fix what it reports. To make the program itself, use build_project.';
end;

procedure TCompileTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'project', 'string', 'The project''s file or name, for a project of the group that is not the ' +
    'active one, or the path of a project file (.dpr, .dpk) that is not open.', False);
  SchemaProp(Schema, 'show_in_ide', 'boolean', 'Also list the messages in the IDE''s Messages view (default true).', False);
end;

function TCompileTool.Summarize(Input: TJson): string;
begin
  Result := Input.Str('project');
end;

function TCompileTool.RunsInMainThread: Boolean;
begin
  Result := False;
end;

function TCompileTool.ChecksCode: Boolean;
begin
  Result := True;
end;

procedure TCompileTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
begin
  FInput := Input;
  FProblem := '';
  Context.RunInMainThread(Prepare);
  Res.OtherProject := FOther;
  if FProblem <> '' then
  begin
    Res.Fail(FProblem);
    Exit;
  end;
  Context.Status('Compiling ' + IdeToUtf8(ExtractFileName(FProjFile)) + ' ...');
  FExitCode := RunConsole(FCmd, FRunDir, FOutput, CompileTimeout * 1000, Context.Cancelled, FEnded);
  if Context.Cancelled or (FEnded = reCancelled) then
  begin
    Res.Fail('The compile was stopped.');
    Exit;
  end;
  Context.RunInMainThread(Report);
  Res.Ok(FResultText, FSummary);
  Res.Problems := FExitCode <> 0;
end;

{ a scratch copy of the unit F with Text (the system code page) and its form: the designer's
  when it has unsaved changes, else the file's }
procedure TCompileTool.Mirror(const F, Text: string; FE: IOTAFormEditor);
var
  Copy_, Form, Dfm: string;
begin
  Copy_ := FScratch + 'src\m' + IntToStr(FMap.Count + 1) + '\' + ExtractFileName(F);
  ForceDirectories(ExtractFilePath(Copy_));
  WriteFileBytes(Copy_, Text);
  Form := ChangeFileExt(F, '.dfm');
  Dfm := '';
  if (FE <> nil) and (FE.Modified or not FileExists(Form)) then Dfm := FormFile(FE);
  if Dfm <> '' then WriteFileBytes(ChangeFileExt(Copy_, '.dfm'), Dfm)
  else if FileExists(Form) then CopyFile(PChar(Form), PChar(ChangeFileExt(Copy_, '.dfm')), False);
  FMap.Add(F + '=' + Copy_);
end;

{ the run-time packages a .cfg builds with: the names of its -LU option, ';' between them ('' none) }
function CfgPackages(const CfgFile: string): string;
var
  L: TStringList;
  I: Integer;
  S: string;
begin
  Result := '';
  if not FileExists(CfgFile) then Exit;
  L := TStringList.Create;
  try
    L.Text := ReadFileBytes(CfgFile);
    for I := 0 to L.Count - 1 do
    begin
      S := Trim(L[I]);
      if UpperCase(Copy(S, 1, 3)) = '-LU' then Result := StringReplace(Copy(S, 4, MaxInt), '"', '', [rfReplaceAll]);
    end;
  finally
    L.Free;
  end;
end;

{ Src copied to Dst, Src opened sharing reading and writing (an IDE may hold it open for writing),
  Dst given Src's time }
procedure CopyShared(const Src, Dst: string);
var
  S, D: TFileStream;
  Age: Integer;
begin
  Age := FileAge(Src);
  S := TFileStream.Create(Src, fmOpenRead or fmShareDenyNone);
  try
    D := TFileStream.Create(Dst, fmCreate);
    try
      D.CopyFrom(S, 0);
      if Age <> -1 then FileSetDate(D.Handle, Age);
    finally
      D.Free;
    end;
  finally
    S.Free;
  end;
end;

function FileSizeOf(const F: string): Int64;
var
  SR: TSearchRec;
begin
  Result := -1;
  if FindFirst(F, faAnyFile, SR) = 0 then
  begin
    Result := SR.Size;
    FindClose(SR);
  end;
end;

{ Folder given a copy of the .dcp of each package of Packages (';' between them), the first found along
  Dirs (';' between them): one there already stays while its package's time and size are the same.
  True when Folder holds one }
function CopyPackages(const Packages, Dirs, Folder: string): Boolean;
var
  Names, Paths: TStringList;
  I, K: Integer;
  Src, Dst: string;
begin
  Result := False;
  Names := TStringList.Create;
  Paths := TStringList.Create;
  try
    KitSplitList(Packages, Names);
    KitSplitList(Dirs, Paths);
    for I := 0 to Names.Count - 1 do
    begin
      for K := 0 to Paths.Count - 1 do
      begin
        Src := IncludeTrailingPathDelimiter(Paths[K]) + Names[I] + '.dcp';
        if not FileExists(Src) then Continue;
        ForceDirectories(Folder);
        Dst := Folder + Names[I] + '.dcp';
        try
          if not FileExists(Dst) or (FileAge(Dst) <> FileAge(Src)) or (FileSizeOf(Dst) <> FileSizeOf(Src)) then
            CopyShared(Src, Dst);
          Result := True;
        except
          { not read: dcc32 is left to the original, and says so }
          DeleteFile(Dst);
        end;
        Break;
      end;
    end;
  finally
    Paths.Free;
    Names.Free;
  end;
end;

{ main thread: the scratch folder, the copies, the command line }
procedure TCompileTool.Prepare;
var
  P: IOTAProject;
  E: IOTASourceEditor;
  Open, Units, SysMap, Gone: TStringList;
  I: Integer;
  F, Ext, Copy_, ProjText, SysDir, Front, Dcu: string;
begin
  FMap.Clear;
  FBack.Clear;
  FFound.Clear;
  FNotIncluded.Clear;
  FIncluded := 0;
  P := FindProject(ArgIde(FInput, 'project'));
  if P <> nil then FProjFile := P.FileName
  else
  begin
    { a project file that is not open: compiled from disk }
    FProjFile := ArgPath(FInput, 'project');
    if FProjFile = '' then
    begin
      FProblem := 'No project is open: give the path of a project file (project), or open it with open_project.';
      Exit;
    end;
    if not FileExists(FProjFile) then
    begin
      FProblem := 'No such project is open, and there is no project file ' + IdeToUtf8(FProjFile) + '.';
      Exit;
    end;
  end;
  FOther := IsOtherProject(FProjFile);
  Ext := LowerCase(ExtractFileExt(FProjFile));
  if (Ext <> '.dpr') and (Ext <> '.dpk') then
  begin
    FProblem := 'Only Delphi projects (.dpr) and packages (.dpk) can be compiled: ' + IdeToUtf8(FProjFile);
    Exit;
  end;
  FDcc := DelphiBinFolder + 'dcc32.exe';
  if not FileExists(FDcc) then
  begin
    FProblem := 'Delphi''s compiler was not found (' + IdeToUtf8(FDcc) + ').';
    Exit;
  end;
  FDir := ExtractFilePath(FProjFile);
  FScratch := ScratchFolder(FProjFile);
  ForceDirectories(FScratch + 'src');
  ForceDirectories(FScratch + 'out');
  ForceDirectories(FScratch + 'dcu');
  DeleteTree(FScratch + 'src');
  { the project file's text in the system code page }
  E := FindSourceEditor(FProjFile);
  if E <> nil then ProjText := IdeToSystem(EditorText(E)) else ProjText := SystemText(FProjFile);
  SysDir := CompilerText(NoSlash(FDir));
  Open := TStringList.Create;
  Units := TStringList.Create;
  SysMap := TStringList.Create;
  Gone := TStringList.Create;
  try
    { the units the project file names, as dcc32 will look for them }
    RewriteUnitPaths(ProjText, SysDir, '', Units, CompilerForm);
    for I := 0 to Units.Count - 1 do Units[I] := LongPath(SystemToIde(Units[I]));
    { the open units with unsaved changes (text or form) }
    OpenFiles(Open);
    for I := 0 to Open.Count - 1 do
    begin
      F := Open[I];
      if (Open.Objects[I] = nil) or SameText(F, FProjFile) then Continue;
      Ext := LowerCase(ExtractFileExt(F));
      if (Ext <> '.pas') and (Ext <> '.inc') then Continue;
      E := FindSourceEditor(F);
      if E <> nil then Mirror(F, IdeToSystem(EditorText(E)), FormEditorOf(FindModuleOf(F)));
    end;
    { the project's units dcc32 cannot read as they are }
    for I := 0 to Units.Count - 1 do
    begin
      F := Units[I];
      if (FMap.IndexOfName(F) < 0) and FileExists(F) and HasBom(F) then Mirror(F, SystemText(F), nil);
    end;
    { the project file again, its units' paths absolute and the copies named; the copies' folders
      first on the include and resource paths ($I and $R look next to the unit first) }
    Front := SysDir;
    for I := 0 to FMap.Count - 1 do
    begin
      F := FMap.Names[I];
      Copy_ := Copy(FMap[I], Length(F) + 2, MaxInt);
      SysMap.Add(CompilerText(F) + '=' + CompilerText(Copy_));
      FBack.Add(CompilerPath(Copy_) + '=' + F);
      if Pos(';' + CompilerText(NoSlash(ExtractFilePath(F))) + ';', ';' + Front + ';') = 0 then
        Front := Front + ';' + CompilerText(NoSlash(ExtractFilePath(F)));
    end;
    FCompileFile := FScratch + 'src\' + ExtractFileName(FProjFile);
    WriteFileBytes(FCompileFile, RewriteUnitPaths(ProjText, SysDir, SysMap.Text, FFound, CompilerForm));
    for I := 0 to FMap.Count - 1 do
      if FFound.IndexOf(SysMap.Names[I]) >= 0 then Inc(FIncluded)
      else FNotIncluded.Add(FMap.Names[I]);
    for I := 0 to FFound.Count - 1 do FFound[I] := LongPath(SystemToIde(FFound[I]));
    { no .dcu of a unit copied the last time or now: it may hold changes undone since }
    if FileExists(FScratch + MirroredList) then Gone.Text := ReadFileBytes(FScratch + MirroredList);
    for I := 0 to FMap.Count - 1 do Gone.Add(ChangeFileExt(ExtractFileName(FMap.Names[I]), ''));
    for I := 0 to Gone.Count - 1 do
    begin
      Dcu := FScratch + 'dcu\' + Trim(Gone[I]) + '.dcu';
      if (Trim(Gone[I]) <> '') and FileExists(Dcu) then DeleteFile(Dcu);
    end;
    Gone.Clear;
    for I := 0 to FMap.Count - 1 do Gone.Add(ChangeFileExt(ExtractFileName(FMap.Names[I]), ''));
    WriteFileBytes(FScratch + MirroredList, Gone.Text);
  finally
    Gone.Free;
    SysMap.Free;
    Units.Free;
    Open.Free;
  end;
  { the run-time packages' .dcp files: copies first on the paths }
  if CopyPackages(CfgPackages(ChangeFileExt(FProjFile, '.cfg')), IdeLibraryPath + ';' +
    ExtractFilePath(ExcludeTrailingPathDelimiter(DelphiBinFolder)) + 'Lib', FScratch + 'dcp\') then
    Front := CompilerText(NoSlash(FScratch + 'dcp')) + ';' + Front;
  WriteFileBytes(ChangeFileExt(FCompileFile, '.cfg'),
    ScratchCfg(ChangeFileExt(FProjFile, '.cfg'), Front, CompilerList(IdeLibraryPath), CompilerText(FScratch)));
  if FileExists(ChangeFileExt(FProjFile, '.res')) then
    CopyFile(PChar(ChangeFileExt(FProjFile, '.res')), PChar(ChangeFileExt(FCompileFile, '.res')), False);
  FCmd := Format('"%s" -Q -M "%s"', [CompilerPath(FDcc), CompilerPath(FCompileFile)]);
  FRunDir := CompilerPath(FDir);
end;

{ the original file of a name the compiler printed (a name it printed without a folder stays
  so when it is not one of the project's units: the search path found it) }
function TCompileTool.OriginalOf(const FileName: string): string;
var
  I: Integer;
  F: string;
begin
  F := FileName;
  Result := F;
  if F = '' then Exit;
  if SameText(F, CompilerPath(FCompileFile)) or SameText(LongPath(F), FCompileFile) or
    SameText(F, ExtractFileName(FCompileFile)) then
  begin
    Result := FProjFile;
    Exit;
  end;
  I := FBack.IndexOfName(F);
  if I >= 0 then
  begin
    Result := Copy(FBack[I], Length(FBack.Names[I]) + 2, MaxInt);
    Exit;
  end;
  if KitIsAbsolutePath(F) then
  begin
    Result := LongPath(F);
    Exit;
  end;
  for I := 0 to FFound.Count - 1 do
    if SameText(ExtractFileName(FFound[I]), F) then
    begin
      Result := FFound[I];
      Exit;
    end;
  if FileExists(FDir + F) then Result := FDir + F;
end;

{ main thread: the messages read, shown in the IDE, and the result written }
procedure TCompileTool.Report;
var
  Msgs: TAiCompilerMessages;
  Services: IOTAMessageServices;
  B: TStringList;
  I, Errors, Warnings, Hints: Integer;
  M: TAiCompilerMessage;
  Ref: Pointer;
  Tail, ResFile: string;
begin
  Msgs := TAiCompilerMessages.Create;
  B := TStringList.Create;
  try
    ParseCompilerOutput(SystemToIde(FOutput), Msgs);
    for I := 0 to Msgs.Count - 1 do Msgs[I].FileName := OriginalOf(Msgs[I].FileName);
    Errors := Msgs.CountOf('Error') + Msgs.CountOf('Fatal');
    Warnings := Msgs.CountOf('Warning');
    Hints := Msgs.CountOf('Hint');
    if FInput.Bool('show_in_ide', True) then
    begin
      { Delphi 6's three Tools API has no message groups: its tool messages are cleared and
        written as they come (Delphi 7's GetGroup/AddMessageGroup/ClearMessageGroup are not
        here) }
      Services := BorlandIDEServices as IOTAMessageServices;
      Services.ClearToolMessages;
      if (FExitCode = 0) and (Msgs.Count = 0) then
        Services.AddTitleMessage('AI Harness: ' + ExtractFileName(FProjFile) + ' compiled without messages.')
      else
        for I := 0 to Msgs.Count - 1 do
        begin
          M := Msgs[I];
          Services.AddToolMessage(M.FileName, M.Kind + ': ' + M.Text, 'AI', M.Line, 1);
        end;
    end;
    if FExitCode = 0 then
      B.Add(Format('Compiled %s successfully: %d errors, %d warnings, %d hints.', [FProjFile, Errors, Warnings, Hints]))
    else
      B.Add(Format('The compile of %s failed: %d errors, %d warnings, %d hints.', [FProjFile, Errors, Warnings, Hints]));
    if FIncluded > 0 then B.Add(Format('The unsaved changes of %d file(s) were compiled.', [FIncluded]));
    for I := 0 to FNotIncluded.Count - 1 do
      B.Add('Unsaved changes in ' + FNotIncluded[I] + ' were not compiled (the project file does not name it): ' +
        'save it first (save_files) to include them.');
    for I := 0 to Msgs.Count - 1 do
    begin
      if I >= MaxListed then
      begin
        B.Add(Format('... and %d more messages.', [Msgs.Count - MaxListed]));
        Break;
      end;
      M := Msgs[I];
      if M.FileName <> '' then B.Add(Format('%s(%d): %s: %s', [DisplayPath(M.FileName), M.Line, M.Kind, M.Text]))
      else B.Add(M.Kind + ': ' + M.Text);
    end;
    ResFile := ChangeFileExt(FProjFile, '.res');
    if (FExitCode <> 0) and not FileExists(ResFile) and
      (Pos(LowerCase(ExtractFileName(ResFile)), LowerCase(SystemToIde(FOutput))) > 0) then
      B.Add(ExtractFileName(ResFile) + ' is missing: the IDE writes it when it builds the project (build_project).');
    if (FExitCode <> 0) and (Msgs.Count = 0) then
    begin
      Tail := Trim(SystemToIde(FOutput));
      if Length(Tail) > 3000 then Tail := '...' + Copy(Tail, Length(Tail) - 3000, MaxInt);
      if FEnded = reTimedOut then
        B.Add(Format('dcc32 did not end within %d minutes and was stopped. Its output:', [CompileTimeout div 60]))
      else
        B.Add(Format('dcc32 ended with exit code %d. Its output:', [FExitCode]));
      B.Add(Tail);
    end;
    FResultText := IdeToUtf8(B.Text);
    if FExitCode = 0 then FSummary := Format('compiled: %d warnings, %d hints', [Warnings, Hints])
    else FSummary := Format('%d errors', [Errors]);
  finally
    B.Free;
    Msgs.Free;
  end;
end;

{ ---------------------------------------------------------------- build_project }

function TBuildTool.ApprovalKind(Input: TJson): TAiApprovalKind;
begin
  Result := akRun;
end;

function TBuildTool.Name: string;
begin
  Result := 'build_project';
end;

function TBuildTool.Description: string;
begin
  Result := 'Builds a project open in the IDE (the active one by default) with the IDE''s own compiler, as Project | ' +
    'Compile (mode make) and Project | Build (mode build) do: unsaved changes included, into the project''s own ' +
    'output folder - its program (.exe), library (.dll) or package (.bpl). Returns whether it succeeded and the ' +
    'file it wrote; when it fails, the errors with file and line. Use it when the developer wants the program ' +
    'itself; run_program builds before it runs. To check a change, compile_project is enough. The user is asked ' +
    'to approve it.';
end;

procedure TBuildTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'project', 'string', 'The project''s file or name, for a project of the group that is not the ' +
    'active one.', False);
  SchemaEnum(Schema, 'mode', 'make|build', 'make (default): the units changed since the last build; build: every ' +
    'unit.', False);
end;

function TBuildTool.IsChange: Boolean;
begin
  Result := True;
end;

function TBuildTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
var
  P: IOTAProject;
begin
  Result := ProjectArgOrFail(Input, Res, P);
  if not Result then Exit;
  Change.IsAction := True;
  Change.FileName := P.FileName;
  if Input.Str('mode') = 'build' then Change.Title := 'Build ' + DisplayPath(P.FileName) + ' (every unit)'
  else Change.Title := 'Compile ' + DisplayPath(P.FileName);
  Change.After := 'Writes ' + ProjectOutputFile(P);
end;

{ main thread: the IDE's build }
function BuildableProject(Input: TJson; const Debugging: string; out P: IOTAProject; out Problem: string): Boolean;
begin
  Result := ProjectArg(Input, 'project', P, Problem);
  if not Result then Problem := IdeToUtf8(Problem)
  else if DebugProcess <> nil then
  begin
    Problem := Debugging;
    Result := False;
  end;
end;

procedure TBuildTool.Build;
var
  P: IOTAProject;
begin
  FBuilt := False;
  if not BuildableProject(FInput, 'The program runs under the debugger: end it first (debug_control with action ' +
    'reset).', P, FProblem) then Exit;
  FProjFile := P.FileName;
  FOther := IsOtherProject(FProjFile);
  FBuilt := BuildInIde(P, FInput.Str('mode') = 'build', FOutputFile, FOutputNote);
end;

procedure TBuildTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  Head: string;
begin
  FInput := Input;
  FProblem := '';
  Context.Status('Building the project ...');
  Context.RunInMainThread(Build);
  Res.OtherProject := FOther;
  if FProblem <> '' then
  begin
    Res.Fail(FProblem);
    Exit;
  end;
  if FBuilt then
  begin
    Res.Ok(IdeToUtf8(Format('Built %s. Its output: %s (%s).', [FProjFile, FOutputFile, FOutputNote])), 'built');
    Exit;
  end;
  { the IDE's builder hands an expert no messages: the same sources compiled in the scratch folder give them }
  inherited Execute(Context, Input, Res);
  if not Res.IsError and (FExitCode = 0) then
    Head := 'The IDE''s build failed, but the same sources compile in a scratch folder: the output file may be in ' +
      'use (is the program running?) or its folder cannot be written. The IDE''s Messages view shows why.'#10
  else
    Head := 'The IDE''s build failed.'#10;
  Res.Fail(Head + Res.Text);
  Res.Summary := 'build failed';
end;

end.
