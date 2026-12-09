{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiProjectTools;

{ The harness's tools for projects and files, through the Open Tools API:
    open_project, close_project     a project, package or project group opened as File | Open Project
                                    opens it; the open ones closed as File | Close All closes them;
    new_project, new_module         made by the IDE's own creators (IOTAModuleServices.CreateModule) as
                                    File | New makes them - the IDE writes the project's source, its
                                    options and a form's .dfm - and saved;
    add_project_resource            the directive $R *.res put into a project file that lacks it, the
                                    project saved: the IDE writes the .res (icon, version information);
    remove_from_project, delete_file,
    rename_file                     a file taken out of its project, deleted (to the Recycle Bin), or
                                    renamed with its form - a unit as the IDE's Save As renames it, the
                                    project's uses clause following.
  open_project only opens what the developer could open; every other tool is shown to the developer
  and approved first. They run in the main thread. }

interface

uses
  Classes, AiCore;

procedure AddProjectTools(List: TAiToolList);
{ Files (IDE strings) deleted - to the Recycle Bin, else for good; Failed gets those still there }
procedure DeleteFiles(Files: TStrings; Recycle: Boolean; Failed: TStrings);
{ the module of F closed - its unsaved changes lost -; True when F has none open }
function CloseModuleOf(const F: string): Boolean;

implementation

uses
  Windows, SysUtils, ShellAPI, ToolsAPI, AiJson, AiText, AiIde, AiCompileCore;

type
  { a tool that makes, closes, removes, deletes or renames files and projects: allowed by its kind }
  TAiFileChangeTool = class(TAiChangeTool)
  public
    function ApprovalKind(Input: TJson): TAiApprovalKind; override;
  end;

  TOpenProjectTool = class(TAiPathTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TCloseProjectTool = class(TAiFileChangeTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function ChangesCode(Input: TJson): Boolean; override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  { the files a new project or module makes, from its input }
  TNewTool = class(TAiFileChangeTool)
  protected
    { the files (IDE strings) the call makes, its first the one the creator names; False with Problem }
    function Plan(Input: TJson; Files: TStrings; out Problem: string): Boolean; virtual; abstract;
    { the IDE's module made; nil when the IDE made none }
    function Create_(Input: TJson; Files: TStrings): IOTAModule; virtual; abstract;
    function What(Input: TJson): string; virtual; abstract;
  public
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TNewProjectTool = class(TNewTool)
  protected
    function Plan(Input: TJson; Files: TStrings; out Problem: string): Boolean; override;
    function Create_(Input: TJson; Files: TStrings): IOTAModule; override;
    function What(Input: TJson): string; override;
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
  end;

  TNewModuleTool = class(TNewTool)
  protected
    function Plan(Input: TJson; Files: TStrings; out Problem: string): Boolean; override;
    function Create_(Input: TJson; Files: TStrings): IOTAModule; override;
    function What(Input: TJson): string; override;
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
  end;

  TProjectResTool = class(TAiFileChangeTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function Summarize(Input: TJson): string; override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TRemoveFromProjectTool = class(TAiFileChangeTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TDeleteFileTool = class(TAiFileChangeTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TRenameFileTool = class(TAiFileChangeTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  { a creator's text: none - the IDE's default text for the creator's type. RAD Studio: Delphi's personality, the VCL for
    an application, Win32 and Win64 - without them a new project got RAD Studio's defaults (the manifest, version
    information, unit scope names) for Win64 alone, and its Win32 program no manifest }
  TAiProjectCreator = class(TInterfacedObject, IOTACreator, IOTAProjectCreator, IOTAProjectCreator50
    {$IFDEF UNICODE}, IOTAProjectCreator80, IOTAProjectCreator160{$ENDIF})
  private
    FKind: string;
    FFileName: string;
    FOwner: IOTAModule;
    FFormUnit: string;       // the main form's unit made with it; '' none
  public
    constructor Create(const AKind, AFileName, AFormUnit: string; const AOwner: IOTAModule);
    function GetCreatorType: string;
    function GetExisting: Boolean;
    function GetFileSystem: string;
    function GetOwner: IOTAModule;
    function GetUnnamed: Boolean;
    function GetFileName: string;
    function GetOptionFileName: string;
    function GetShowSource: Boolean;
    procedure NewDefaultModule;
    function NewOptionSource(const ProjectName: string): IOTAFile;
    procedure NewProjectResource(const Project: IOTAProject);
    function NewProjectSource(const ProjectName: string): IOTAFile;
    procedure NewDefaultProjectModule(const Project: IOTAProject);
    {$IFDEF UNICODE}
    function GetProjectPersonality: string;
    function GetFrameworkType: string;
    function GetPlatforms: TArray<string>;
    function GetPreferredPlatform: string;
    procedure SetInitialOptions(const NewProject: IOTAProject);
    {$ENDIF}
  end;

  TAiModuleCreator = class(TInterfacedObject, IOTACreator, IOTAModuleCreator)
  private
    FFileName: string;
    FFormName: string;
    FAncestor: string;       // '' a unit without a form
    FOwner: IOTAModule;
    FMainForm: Boolean;
  public
    constructor Create(const AFileName, AFormName, AAncestor: string; const AOwner: IOTAModule; AMainForm: Boolean);
    function GetCreatorType: string;
    function GetExisting: Boolean;
    function GetFileSystem: string;
    function GetOwner: IOTAModule;
    function GetUnnamed: Boolean;
    function GetAncestorName: string;
    function GetImplFileName: string;
    function GetIntfFileName: string;
    function GetFormName: string;
    function GetMainForm: Boolean;
    function GetShowForm: Boolean;
    function GetShowSource: Boolean;
    function NewFormFile(const FormIdent, AncestorIdent: string): IOTAFile;
    function NewImplSource(const ModuleIdent, FormIdent, AncestorIdent: string): IOTAFile;
    function NewIntfSource(const ModuleIdent, FormIdent, AncestorIdent: string): IOTAFile;
    procedure FormCreated(const FormEditor: IOTAFormEditor);
  end;

procedure AddProjectTools(List: TAiToolList);
begin
  List.Add(TOpenProjectTool.Create);
  List.Add(TCloseProjectTool.Create);
  List.Add(TNewProjectTool.Create);
  List.Add(TNewModuleTool.Create);
  List.Add(TProjectResTool.Create);
  List.Add(TRemoveFromProjectTool.Create);
  List.Add(TDeleteFileTool.Create);
  List.Add(TRenameFileTool.Create);
end;

{ ---------------------------------------------------------------- helpers }

function IsUnitFile(const F: string): Boolean;
begin
  Result := SameText(ExtractFileExt(F), '.pas');
end;


{ the open project that lists F among its files (the group's projects, then the active one) }
function ProjectHolding(const F: string): IOTAProject;
var
  G: IOTAProjectGroup;
  I: Integer;
begin
  Result := nil;
  G := ProjectGroup;
  if G <> nil then
    for I := 0 to G.ProjectCount - 1 do
      if ProjectHasFile(G.Projects[I], F) then
      begin
        Result := G.Projects[I];
        Exit;
      end;
  if (ActiveProject <> nil) and ProjectHasFile(ActiveProject, F) then Result := ActiveProject;
end;

{ F is the form file of a unit that is there (on disk or open): it goes with its unit, never alone; the problem
  (UTF-8) or '' }
function FormOfUnit(const F, Action: string): string;
var
  U: string;
begin
  Result := '';
  U := UnitFileOf(F);
  if (U <> F) and (FileExists(U) or (FindModuleOf(U) <> nil)) then
    Result := Format('%s is the form of the unit %s: %s the unit, and its form goes with it.', [IdeToUtf8(F),
      IdeToUtf8(U), Action]);
end;

{ a unit's files: the unit, and its form file when there is one; any other file alone }
procedure FilesOf(const F: string; L: TStrings);
begin
  L.Add(F);
  if IsUnitFile(F) and FileExists(ChangeFileExt(F, '.dfm')) then L.Add(ChangeFileExt(F, '.dfm'));
end;

{ the file names of L, one a line, for the model }
function ListText(L: TStrings): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to L.Count - 1 do Result := Result + '  ' + IdeToUtf8(L[I]) + #10;
end;

function TAiFileChangeTool.ApprovalKind(Input: TJson): TAiApprovalKind;
begin
  Result := akFiles;
end;

procedure DeleteFiles(Files: TStrings; Recycle: Boolean; Failed: TStrings);
var
  I: Integer;
  W: WideString;
  Op: TSHFileOpStructW;
begin
  for I := 0 to Files.Count - 1 do
  begin
    W := CodePageToWide(Files[I], CP_ACP);
    if Recycle then
    begin
      { pFrom is a list that ends with an empty name: two nulls }
      W := W + WideChar(0);
      FillChar(Op, SizeOf(Op), 0);
      Op.wFunc := FO_DELETE;
      Op.pFrom := PWideChar(W);
      Op.fFlags := FOF_ALLOWUNDO or FOF_NOCONFIRMATION or FOF_SILENT or FOF_NOERRORUI;
      SHFileOperationW(Op);
    end
    else
      DeleteFileW(PWideChar(W));
    if FileExists(Files[I]) then Failed.Add(Files[I]);
  end;
end;

function CloseModuleOf(const F: string): Boolean;
var
  M: IOTAModule;
begin
  M := FindModuleOf(F);
  Result := (M = nil) or M.CloseModule(True);
end;

{ the source editor of a project's file; nil when the IDE gives none }
function ProjectSourceEditor(P: IOTAProject): IOTASourceEditor;
begin
  Result := SourceEditorOf(P, KitProjectFile(P));
end;

{ ---------------------------------------------------------------- creators }

constructor TAiProjectCreator.Create(const AKind, AFileName, AFormUnit: string; const AOwner: IOTAModule);
begin
  inherited Create;
  FKind := AKind;
  FFileName := AFileName;
  FFormUnit := AFormUnit;
  FOwner := AOwner;
end;

function TAiProjectCreator.GetCreatorType: string; begin Result := FKind; end;
function TAiProjectCreator.GetExisting: Boolean; begin Result := False; end;
function TAiProjectCreator.GetFileSystem: string; begin Result := ''; end;
function TAiProjectCreator.GetOwner: IOTAModule; begin Result := FOwner; end;
function TAiProjectCreator.GetUnnamed: Boolean; begin Result := False; end;
function TAiProjectCreator.GetFileName: string; begin Result := FFileName; end;
function TAiProjectCreator.GetOptionFileName: string; begin Result := ''; end;
function TAiProjectCreator.GetShowSource: Boolean; begin Result := False; end;
procedure TAiProjectCreator.NewDefaultModule; begin end;
function TAiProjectCreator.NewOptionSource(const ProjectName: string): IOTAFile; begin Result := nil; end;
procedure TAiProjectCreator.NewProjectResource(const Project: IOTAProject); begin end;
function TAiProjectCreator.NewProjectSource(const ProjectName: string): IOTAFile; begin Result := nil; end;
{$IFDEF UNICODE}
function TAiProjectCreator.GetProjectPersonality: string; begin Result := sDelphiPersonality; end;

function TAiProjectCreator.GetFrameworkType: string;
begin
  if FKind = sApplication then Result := sFrameworkTypeVCL else Result := sFrameworkTypeNone;
end;

function TAiProjectCreator.GetPlatforms: TArray<string>;
begin
  SetLength(Result, 2);
  Result[0] := 'Win32';
  Result[1] := 'Win64';
end;

{ the IDE's own platform: the 64-bit IDE's new project is a Win64 one }
function TAiProjectCreator.GetPreferredPlatform: string;
begin
  {$IFDEF WIN64}
  Result := 'Win64';
  {$ELSE}
  Result := 'Win32';
  {$ENDIF}
end;

procedure TAiProjectCreator.SetInitialOptions(const NewProject: IOTAProject); begin end;
{$ENDIF}

{ the main form, a module of the project }
procedure TAiProjectCreator.NewDefaultProjectModule(const Project: IOTAProject);
begin
  if FFormUnit <> '' then
    ModuleServices.CreateModule(TAiModuleCreator.Create(FFormUnit, '', 'Form', Project, True));
end;

{$IFDEF UNICODE}
{ a form of an open module is called Name }
function FormNameUsed(const Name: string): Boolean;
var
  S: IOTAModuleServices;
  I: Integer;
  FE: IOTAFormEditor;
  N: INTAComponent;
begin
  Result := True;
  S := ModuleServices;
  for I := 0 to S.ModuleCount - 1 do
  begin
    FE := FormEditorOf(S.Modules[I]);
    if (FE <> nil) and Supports(FE.GetRootComponent, INTAComponent, N) and (N.GetComponent <> nil) and
      SameText(N.GetComponent.Name, Name) then Exit;
  end;
  Result := False;
end;

{ the first of Ancestor1, Ancestor2 ... that no open form is called }
function FreeFormName(const Ancestor: string): string;
var
  K: Integer;
begin
  K := 1;
  repeat
    Result := Ancestor + IntToStr(K);
    Inc(K);
  until not FormNameUsed(Result);
end;
{$ENDIF}

constructor TAiModuleCreator.Create(const AFileName, AFormName, AAncestor: string; const AOwner: IOTAModule;
  AMainForm: Boolean);
begin
  inherited Create;
  FFileName := AFileName;
  FFormName := AFormName;
  FAncestor := AAncestor;
  {$IFDEF UNICODE}
  { RAD Studio names a form, data module or frame without a name after its ancestor's class (TForm = class(TForm)):
    it gets the next free name, as Delphi 6 gives it }
  if (FFormName = '') and (FAncestor <> '') then FFormName := FreeFormName(FAncestor);
  {$ENDIF}
  FOwner := AOwner;
  FMainForm := AMainForm;
end;

function TAiModuleCreator.GetCreatorType: string;
begin
  if FAncestor = '' then Result := sUnit else Result := sForm;
end;

function TAiModuleCreator.GetExisting: Boolean; begin Result := False; end;
function TAiModuleCreator.GetFileSystem: string; begin Result := ''; end;
function TAiModuleCreator.GetOwner: IOTAModule; begin Result := FOwner; end;
function TAiModuleCreator.GetUnnamed: Boolean; begin Result := False; end;
function TAiModuleCreator.GetAncestorName: string; begin Result := FAncestor; end;
function TAiModuleCreator.GetImplFileName: string; begin Result := FFileName; end;
function TAiModuleCreator.GetIntfFileName: string; begin Result := ''; end;
function TAiModuleCreator.GetFormName: string; begin Result := FFormName; end;
function TAiModuleCreator.GetMainForm: Boolean; begin Result := FMainForm; end;
function TAiModuleCreator.GetShowForm: Boolean; begin Result := FAncestor <> ''; end;
function TAiModuleCreator.GetShowSource: Boolean; begin Result := True; end;
function TAiModuleCreator.NewFormFile(const FormIdent, AncestorIdent: string): IOTAFile; begin Result := nil; end;
{$IFDEF UNICODE}
{ RAD Studio's text of a new unit: a unit alone, or the class of a form, data module or frame (AncestorIdent: Form,
  DataModule, Frame) - its File | New's }
function RadModuleSource(const ModuleIdent, FormIdent, AncestorIdent: string): string;
const
  NL = #13#10;
var
  UsesList: string;
begin
  if AncestorIdent = '' then
  begin
    Result := 'unit ' + ModuleIdent + ';' + NL + NL + 'interface' + NL + NL + 'implementation' + NL + NL + 'end.' + NL;
    Exit;
  end;
  if SameText(AncestorIdent, 'DataModule') then UsesList := 'System.SysUtils, System.Classes'
  else UsesList := 'Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,' +
    NL + '  Vcl.Controls, Vcl.Forms, Vcl.Dialogs';
  Result := 'unit ' + ModuleIdent + ';' + NL + NL + 'interface' + NL + NL + 'uses' + NL + '  ' + UsesList + ';' + NL + NL +
    'type' + NL + '  T' + FormIdent + ' = class(T' + AncestorIdent + ')' + NL + '  private' + NL +
    '    { Private declarations }' + NL + '  public' + NL + '    { Public declarations }' + NL + '  end;' + NL + NL;
  { a frame has no variable of its own }
  if not SameText(AncestorIdent, 'Frame') then
    Result := Result + 'var' + NL + '  ' + FormIdent + ': T' + FormIdent + ';' + NL + NL;
  Result := Result + 'implementation' + NL + NL + '{$R *.dfm}' + NL + NL + 'end.' + NL;
end;
{$ENDIF}

{ the IDE's own text (nil) in Delphi 6; RAD Studio writes none for a creator that gives none - it refuses a unit and
  declares no class of a form -, so it gets its File | New's }
function TAiModuleCreator.NewImplSource(const ModuleIdent, FormIdent, AncestorIdent: string): IOTAFile;
begin
  Result := nil;
  {$IFDEF UNICODE}
  Result := KitSourceFile(RadModuleSource(ModuleIdent, FormIdent, AncestorIdent));
  {$ENDIF}
end;
function TAiModuleCreator.NewIntfSource(const ModuleIdent, FormIdent, AncestorIdent: string): IOTAFile;
begin
  Result := nil;
end;
procedure TAiModuleCreator.FormCreated(const FormEditor: IOTAFormEditor); begin end;

{ ---------------------------------------------------------------- open_project }

function TOpenProjectTool.Name: string;
begin
  Result := 'open_project';
end;

function TOpenProjectTool.Description: string;
begin
  Result := 'Opens a project (.dpr), package (.dpk) or project group (.bpg) in the IDE as File | Open Project does; ' +
    'it becomes the active project, which compile_project, build_project, run_program and the other tools work ' +
    'on. By default the project group open now is closed first (the IDE asks the developer to save what has ' +
    'unsaved changes); with add_to_group a project or package joins the open group instead. A project file open ' +
    'as text in the editor is opened as the project.';
end;

procedure TOpenProjectTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'path', 'string', 'The project, package or project group file.', True);
  SchemaProp(Schema, 'add_to_group', 'boolean', 'Add a project or package to the open project group instead of ' +
    'closing it (default false).', False);
end;

procedure TOpenProjectTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  F: string;
  M: IOTAModule;
  P: IOTAProject;
  G: IOTAProjectGroup;
  NewGroup: Boolean;
begin
  F := ArgPath(Input, 'path');
  if not KitIsProjectFile(F) then
  begin
    Res.Fail(IdeToUtf8(F) + ' is no project file (.dpr, .dpk, .bpg): open other files with open_file.');
    Exit;
  end;
  if not FileExists(F) then
  begin
    Res.Fail('There is no file ' + IdeToUtf8(F) + '.');
    Exit;
  end;
  M := FindModuleOf(F);
  if KitAsProject(M, P) then
  begin
    G := ProjectGroup;
    if (G <> nil) and (ActiveProject <> P) then G.ActiveProject := P;
    Res.Ok(Format('%s is open already; it is the active project.', [IdeToUtf8(F)]), 'active');
    Exit;
  end;
  if (M <> nil) and not Supports(M, IOTAProjectGroup) then
  begin
    { open as its text: the project takes its place }
    if ModuleModified(M) then
    begin
      Res.Fail(IdeToUtf8(F) + ' is open as text with unsaved changes: save it first (save_files).');
      Exit;
    end;
    M.CloseModule(True);
  end;
  NewGroup := not Input.Bool('add_to_group', False) or SameText(ExtractFileExt(F), '.bpg');
  (BorlandIDEServices as IOTAActionServices).OpenProject(F, NewGroup);
  P := ActiveProject;
  if (P <> nil) and (SameText(KitProjectFile(P), F) or SameText(ExtractFileExt(F), '.bpg')) then
    Res.Ok(Format('Opened %s. The active project is %s (%d files).', [IdeToUtf8(F), IdeToUtf8(KitProjectFile(P)),
      P.GetModuleCount + 1]), 'opened')
  else
    Res.Fail(IdeToUtf8(F) + ' was not opened: the developer may have cancelled closing the project open before.');
end;

{ ---------------------------------------------------------------- close_project }

{ closing changes no code: nothing is left to compile }
function TCloseProjectTool.ChangesCode(Input: TJson): Boolean;
begin
  Result := False;
end;

function TCloseProjectTool.Name: string;
begin
  Result := 'close_project';
end;

function TCloseProjectTool.Description: string;
begin
  Result := 'Closes the open projects - the project group, and packages open beside it - as File | Close All does. ' +
    'Files with unsaved changes: the IDE asks the developer whether to save them, or with discard_changes their ' +
    'changes are lost. The user is asked to approve it.';
end;

procedure TCloseProjectTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'discard_changes', 'boolean', 'Close without saving unsaved changes (default false: the IDE ' +
    'asks).', False);
end;

function TCloseProjectTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
var
  Changed: TStringList;
begin
  Result := ActiveProject <> nil;
  if not Result then
  begin
    Res.Fail('No project is open.');
    Exit;
  end;
  Change.IsAction := True;
  if (ProjectGroup <> nil) and (ProjectGroup.FileName <> '') then
    Change.Title := 'Close the project group ' + ExtractFileName(ProjectGroup.FileName)
  else Change.Title := 'Close ' + ExtractFileName(KitProjectFile(ActiveProject));
  Changed := TStringList.Create;
  try
    ModifiedFiles(Changed);
    if Changed.Count = 0 then Change.Notes := 'No file has unsaved changes.'
    else if Input.Bool('discard_changes', False) then Change.Notes := 'The unsaved changes of these files are lost.'
    else Change.Notes := 'The IDE asks whether to save these files.';
    Change.After := Changed.Text;
  finally
    Changed.Free;
  end;
end;

procedure TCloseProjectTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  I: Integer;
  M: IOTAModule;
  Discard: Boolean;
  {$IFDEF UNICODE}
  G: IOTAProjectGroup;
  {$ENDIF}
begin
  Discard := Input.Bool('discard_changes', False);
  {$IFDEF UNICODE}
  { RAD Studio asks to save a group it made for a new project and that was never saved (Delphi 6 does not): its
    projects are closed first, asking as ever, then the group without asking }
  G := ProjectGroup;
  if (G <> nil) and not FileExists(G.FileName) then
  begin
    for I := G.ProjectCount - 1 downto 0 do
      if not G.Projects[I].CloseModule(Discard) then Break;
    if G.ProjectCount = 0 then G.CloseModule(True);
  end;
  {$ENDIF}
  { the group first, then what stays active (a package beside it) }
  for I := 1 to 20 do
  begin
    if ActiveProject = nil then Break;
    if (I = 1) and (ProjectGroup <> nil) then M := ProjectGroup else M := ActiveProject;
    if not M.CloseModule(Discard) then Break;
  end;
  if ActiveProject = nil then Res.Ok('The projects are closed. No project is open.', 'closed')
  else Res.Fail('The projects were not all closed: the developer may have cancelled. The active project is ' +
    IdeToUtf8(KitProjectFile(ActiveProject)) + '.');
end;

{ ---------------------------------------------------------------- new_project, new_module }

function TNewTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
var
  Files: TStringList;
  Problem: string;
begin
  Files := TStringList.Create;
  try
    Result := Plan(Input, Files, Problem);
    if not Result then
    begin
      Res.Fail(Problem);
      Exit;
    end;
    Change.IsAction := True;
    Change.FileName := Files[0];
    Change.Title := What(Input) + ' ' + DisplayPath(Files[0]);
    Change.After := Files.Text;
    Change.Notes := 'The IDE makes these files and they are saved.';
  finally
    Files.Free;
  end;
end;

procedure TNewTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  Files, Made: TStringList;
  Problem, Text, Missing: string;
  M: IOTAModule;
  I: Integer;
begin
  Files := TStringList.Create;
  Made := TStringList.Create;
  try
    if not Plan(Input, Files, Problem) then
    begin
      Res.Fail(Problem);
      Exit;
    end;
    M := Create_(Input, Files);
    if M = nil then
    begin
      Res.Fail('The IDE made no ' + What(Input) + '.');
      Exit;
    end;
    { saved: the project saves its options, a unit its form }
    M.Save(False, True);
    for I := 1 to Files.Count - 1 do
      if IsUnitFile(Files[I]) then
      begin
        M := FindModuleOf(Files[I]);
        if M <> nil then M.Save(False, True);
      end;
    Missing := '';
    for I := 0 to Files.Count - 1 do
      if FileExists(Files[I]) then Made.Add(Files[I])
      else Missing := Missing + '  ' + IdeToUtf8(Files[I]) + #10;
    Text := Format('Made %s and opened it. On disk:', [IdeToUtf8(Files[0])]) + #10 + ListText(Made);
    if Missing <> '' then
      Text := Text + 'Not on disk yet (the IDE writes a project''s .res and options when it builds or saves the ' +
        'project):'#10 + Missing;
    if ActiveProject <> nil then Text := Text + 'The active project is ' + IdeToUtf8(KitProjectFile(ActiveProject)) + '.';
    Res.Ok(Text, Format('%d files', [Made.Count]));
  finally
    Made.Free;
    Files.Free;
  end;
end;

function KindOfProject(Input: TJson): string;
begin
  Result := Input.Str('kind');
  if Result = '' then
    if SameText(ExtractFileExt(Input.Str('path')), '.dpk') then Result := 'package' else Result := 'application';
end;

{ a unit name the folder and the IDE do not have yet: Unit1, Unit2 ... }
function FreeUnitFile(const Folder: string): string;
var
  N: Integer;
begin
  N := 1;
  repeat
    Result := IncludeTrailingPathDelimiter(Folder) + 'Unit' + IntToStr(N) + '.pas';
    Inc(N);
  until not FileExists(Result) and (FindModuleOf(Result) = nil);
end;

function TNewProjectTool.Name: string;
begin
  Result := 'new_project';
end;

function TNewProjectTool.Description: string;
begin
  Result := 'Makes a new project with the IDE''s own wizard, as File | New does - the project source, its options ' +
    '(.dof, .cfg) and resource file (.res, with the icon and version information) as the IDE writes them -, saves ' +
    'it under path and opens it as the active project. An application gets a main form (a unit with its .dfm, ' +
    'Unit1.pas or the next free name). Then change the units with edit_file and the forms with the form tools. By ' +
    'default the project group open now is closed first. The user is asked to approve it.';
end;

procedure TNewProjectTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'path', 'string', 'The new project file: a .dpr (application, console, library) or a .dpk ' +
    '(package). Its folder is made when needed.', True);
  SchemaEnum(Schema, 'kind', 'application|console|library|package', 'The kind of project (default application; ' +
    'package for a .dpk).', False);
  SchemaProp(Schema, 'main_form', 'boolean', 'An application gets a main form (default true).', False);
  SchemaProp(Schema, 'add_to_group', 'boolean', 'Add the project to the open project group instead of closing it ' +
    '(default false).', False);
end;

function TNewProjectTool.What(Input: TJson): string;
begin
  Result := 'New ' + KindOfProject(Input);
end;

function TNewProjectTool.Plan(Input: TJson; Files: TStrings; out Problem: string): Boolean;
var
  F, Kind, Ext: string;
begin
  Result := False;
  Problem := '';
  F := ArgPath(Input, 'path');
  Kind := KindOfProject(Input);
  Ext := LowerCase(ExtractFileExt(F));
  if ((Kind = 'package') and (Ext <> '.dpk')) or ((Kind <> 'package') and (Ext <> '.dpr')) then
  begin
    Problem := 'A package''s file ends with .dpk, any other project''s with .dpr.';
    Exit;
  end;
  if not IsValidIdent(ChangeFileExt(ExtractFileName(F), '')) then
  begin
    Problem := 'The project''s name must be a Pascal identifier: ' + IdeToUtf8(ExtractFileName(F));
    Exit;
  end;
  if FileExists(F) or (FindModuleOf(F) <> nil) then
  begin
    Problem := IdeToUtf8(F) + ' exists already: open it with open_project.';
    Exit;
  end;
  Files.Add(F);
  { a console application's source links no .res (Delphi 6's) }
  if Kind <> 'console' then Files.Add(ChangeFileExt(F, '.res'));
  Files.Add(KitProjectOptionsFile(F));
  if (Kind = 'application') and Input.Bool('main_form', True) then
  begin
    Files.Add(FreeUnitFile(ExtractFilePath(F)));
    Files.Add(ChangeFileExt(Files[Files.Count - 1], '.dfm'));
  end;
  Result := True;
end;

{$IFDEF UNICODE}
{ V as 2 and 4 bytes, least significant first (strings of bytes) }
function ResWord(V: Integer): string;
begin
  Result := Char(V and $FF) + Char((V shr 8) and $FF);
end;

function ResDWord(V: Cardinal): string;
begin
  Result := ResWord(V and $FFFF) + ResWord(V shr 16);
end;

{ a resource's type or name in its header: a number as $FFFF and the number, else the name in UTF-16 and a 0 }
function ResId(Id: Integer; const Name: string): string;
var
  I: Integer;
begin
  if Name = '' then
  begin
    Result := ResWord($FFFF) + ResWord(Id);
    Exit;
  end;
  Result := '';
  for I := 1 to Length(Name) do Result := Result + ResWord(Ord(Name[I]));
  Result := Result + ResWord(0);
end;

{ an entry of a .res file (a string of bytes): Data of the type ResType (a number) under the number Id or the name Name,
  with the memory flags Flags, its header and its data each filled to whole double words }
function ResEntry(ResType, Id: Integer; const Name, Data: string; Flags: Integer = $0030): string;
var
  Head: string;
begin
  Head := ResId(ResType, '') + ResId(Id, Name);
  while Length(Head) mod 4 <> 0 do Head := Head + #0;
  { the data version, the memory flags ($0030: moveable, pure), the language (neutral), the version, the
    characteristics }
  Head := Head + ResDWord(0) + ResWord(Flags) + ResWord(0) + ResDWord(0) + ResDWord(0);
  Result := ResDWord(Length(Data)) + ResDWord(8 + Length(Head)) + Head + Data;
  while Length(Result) mod 4 <> 0 do Result := Result + #0;
end;

{ the icon file Ico (a string of bytes) as its images (RT_ICON, numbered from 1) and their group (RT_GROUP_ICON) Name;
  '' when it is no icon file }
function ResIcons(const Ico, Name: string): string;

  function W(At: Integer): Integer;
  begin
    Result := Ord(Ico[At]) or (Ord(Ico[At + 1]) shl 8);
  end;

  function D(At: Integer): Cardinal;
  begin
    Result := Cardinal(W(At)) or (Cardinal(W(At + 2)) shl 16);
  end;

var
  N, I, E: Integer;
  Group: string;
begin
  Result := '';
  if (Length(Ico) < 6) or (W(3) <> 1) then Exit;
  N := W(5);
  if Length(Ico) < 6 + 16 * N then Exit;
  Group := ResWord(0) + ResWord(1) + ResWord(N);
  for I := 0 to N - 1 do
  begin
    E := 7 + 16 * I;
    if Integer(D(E + 12)) + Integer(D(E + 8)) > Length(Ico) then
    begin
      Result := '';
      Exit;
    end;
    Result := Result + ResEntry(3, I + 1, '', Copy(Ico, D(E + 12) + 1, D(E + 8)));
    { width, height, colours, reserved, planes, bits, size - then the image's number in place of its offset }
    Group := Group + Copy(Ico, E, 12) + ResWord(I + 1);
  end;
  Result := Result + ResEntry(14, 0, Name, Group);
end;

{ the file Name of RAD Studio's bin folder (a string of bytes); '' when it has none }
function RadBinFile(const Name: string): string;
var
  F: string;
begin
  F := ExpandIdeMacros('$(BDS)\bin\' + Name);
  if FileExists(F) then Result := ReadFileBytes(F) else Result := '';
end;

{ the manifest RAD Studio gives a new VCL application, from its template (Manifest_File of the .dproj): Windows'
  common controls 6 (the visual styles), run as the user, per-monitor DPI awareness; '' without the template }
function RadAppManifest: string;
begin
  Result := RadBinFile('default_app.manifest');
  if Result = '' then Exit;
  Result := StringReplace(Result, '<DEFAULT>', '', []);
  Result := StringReplace(Result, '$(dependency)', '<dependency><dependentAssembly><assemblyIdentity type="win32" ' +
    'name="Microsoft.Windows.Common-Controls" version="6.0.0.0" processorArchitecture="*" ' +
    'publicKeyToken="6595b64144ccf1df" language="*"/></dependentAssembly></dependency>', []);
  Result := StringReplace(Result, '$(trustInfo)', '<trustInfo xmlns="urn:schemas-microsoft-com:asm.v3"><security>' +
    '<requestedPrivileges><requestedExecutionLevel level="asInvoker" uiAccess="false"/></requestedPrivileges>' +
    '</security></trustInfo>', []);
  Result := StringReplace(Result, '$(asmv3_application)', '<asmv3:application><asmv3:windowsSettings>' +
    '<dpiAware xmlns="http://schemas.microsoft.com/SMI/2005/WindowsSettings">true/pm</dpiAware>' +
    '<dpiAwareness xmlns="http://schemas.microsoft.com/SMI/2016/WindowsSettings">PerMonitorV2</dpiAwareness>' +
    '</asmv3:windowsSettings></asmv3:application>', []);
end;

{ a new project's .res (a string of bytes): its header of 32 bytes - an empty entry -, then for an application the
  resources RAD Studio's own wizard gives one: its manifest (visual styles) and its main icon, MAINICON. RAD Studio
  writes them only at its wizard's creation, and replaces them with its own when it writes the project's resources }
function NewProjectResFile(Application: Boolean): string;
var
  Manifest, Icon: string;
begin
  { the empty entry that makes it a 32-bit resource file: all 0 but its header's size }
  Result := ResEntry(0, 0, '', '', 0);
  if not Application then Exit;
  Manifest := RadAppManifest;
  if Manifest <> '' then Result := Result + ResEntry(24, 1, '', Manifest);
  Icon := RadBinFile('delphi_PROJECTICON.ico');
  if Icon <> '' then Result := Result + ResIcons(Icon, 'MAINICON');
end;
{$ENDIF}
function TNewProjectTool.Create_(Input: TJson; Files: TStrings): IOTAModule;
const
  Kinds: array[0..3] of string = ('application', 'console', 'library', 'package');
  Types: array[0..3] of string = (sApplication, sConsole, sLibrary, sPackage);
var
  Kind, CreatorType, FormUnit: string;
  Owner: IOTAModule;
  I: Integer;
begin
  Kind := KindOfProject(Input);
  CreatorType := sApplication;
  for I := 0 to High(Kinds) do
    if Kind = Kinds[I] then CreatorType := Types[I];
  if (Files.Count > 3) and IsUnitFile(Files[3]) then FormUnit := Files[3] else FormUnit := '';
  Owner := nil;
  if Input.Bool('add_to_group', False) then Owner := ProjectGroup;
  ForceDirectories(ExtractFilePath(Files[0]));
  Result := ModuleServices.CreateModule(TAiProjectCreator.Create(CreatorType, Files[0], FormUnit, Owner));
  {$IFDEF UNICODE}
  { RAD Studio writes a new project's .res at its own wizard's creation only: the harness's, so that its source's
    $R *.res compiles and an application has its manifest and icon (NewProjectResFile) }
  if (Result <> nil) and (Kind <> 'console') and not FileExists(ChangeFileExt(Files[0], '.res')) then
    WriteFileBytes(ChangeFileExt(Files[0], '.res'), NewProjectResFile(Kind = 'application'));
  {$ENDIF}
end;

const
  ModuleKinds: array[0..3] of string = ('form', 'data_module', 'frame', 'unit');
  ModuleAncestors: array[0..3] of string = ('Form', 'DataModule', 'Frame', '');

function KindOfModule(Input: TJson): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(ModuleKinds) do
    if Input.Str('kind') = ModuleKinds[I] then Result := I;
end;

function TNewModuleTool.Name: string;
begin
  Result := 'new_module';
end;

function TNewModuleTool.Description: string;
begin
  Result := 'Makes a new unit with the IDE''s own wizard, as File | New does: a form, data module or frame (the ' +
    'unit and its .dfm, the class declared, the form open in the designer) or a unit without a form; saves it ' +
    'under path and, by default, adds it to the active project (its uses clause; a form also to the forms ' +
    'created at start-up as the project''s options say). Then change the unit with edit_file and the form with ' +
    'the form tools. The user is asked to approve it.';
end;

procedure TNewModuleTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'path', 'string', 'The new unit (.pas); its name is the unit''s name.', True);
  SchemaEnum(Schema, 'kind', 'form|data_module|frame|unit', 'What to make (default form).', False);
  SchemaProp(Schema, 'form_name', 'string', 'The form''s, data module''s or frame''s name (default: the IDE''s, ' +
    'e.g. Form2).', False);
  SchemaProp(Schema, 'add_to_project', 'boolean', 'Add it to the active project (default true).', False);
end;

function TNewModuleTool.What(Input: TJson): string;
begin
  Result := 'New ' + StringReplace(ModuleKinds[KindOfModule(Input)], '_', ' ', []);
end;

function TNewModuleTool.Plan(Input: TJson; Files: TStrings; out Problem: string): Boolean;
var
  F: string;
begin
  Result := False;
  F := ArgPath(Input, 'path');
  if not IsUnitFile(F) or not IsValidIdent(ChangeFileExt(ExtractFileName(F), '')) then
    Problem := 'The path must name a unit: a Pascal identifier with .pas.'
  else if FileExists(F) or (FindModuleOf(F) <> nil) then
    Problem := IdeToUtf8(F) + ' exists already.'
  else if (Input.Str('form_name') <> '') and not IsValidIdent(Input.Str('form_name')) then
    Problem := 'form_name must be a Pascal identifier.'
  else if Input.Bool('add_to_project', True) and (ActiveProject = nil) then
    Problem := 'No project is open to add the unit to: open one, or set add_to_project to false.'
  else
  begin
    Files.Add(F);
    if ModuleAncestors[KindOfModule(Input)] <> '' then Files.Add(ChangeFileExt(F, '.dfm'));
    Result := True;
  end;
end;

function TNewModuleTool.Create_(Input: TJson; Files: TStrings): IOTAModule;
var
  Owner: IOTAModule;
  FormName, Ancestor: string;
begin
  Owner := nil;
  if Input.Bool('add_to_project', True) then Owner := ActiveProject;
  ForceDirectories(ExtractFilePath(Files[0]));
  FormName := ArgIde(Input, 'form_name');
  Ancestor := ModuleAncestors[KindOfModule(Input)];
  Result := ModuleServices.CreateModule(TAiModuleCreator.Create(Files[0], FormName, Ancestor, Owner, False));
end;

{ ---------------------------------------------------------------- add_project_resource }

function TProjectResTool.Name: string;
begin
  Result := 'add_project_resource';
end;

function TProjectResTool.Description: string;
begin
  Result := 'Gives a project its resource file (<project>.res: the program''s icon and version information) when ' +
    'its project file does not link one: the directive {$R *.res} goes into the project file after its uses ' +
    'clause, the project is saved, and the IDE writes the .res - at once, or when it builds the project. Then the ' +
    'version information is set with set_project_option (IncludeVersionInfo). The user is asked to approve it.';
end;

procedure TProjectResTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'project', 'string', 'The project''s file or name (default: the active project).', False);
end;

function TProjectResTool.Summarize(Input: TJson): string;
begin
  Result := Input.Str('project');
end;

{ the project of the input, its source editor and where the directive goes; False with Problem }
function ResPlan(Input: TJson; out P: IOTAProject; out E: IOTASourceEditor; out Place: Integer;
  out Problem: string): Boolean;
var
  Linked: Boolean;
begin
  Result := False;
  E := nil;
  Place := 0;
  if not ProjectArg(Input, 'project', P, Problem) then
  begin
    Problem := IdeToUtf8(Problem);
    Exit;
  end;
  E := ProjectSourceEditor(P);
  if E = nil then
  begin
    Problem := 'The IDE gives no editor of ' + IdeToUtf8(KitProjectFile(P)) + '.';
    Exit;
  end;
  Place := ProjectResPlace(EditorText(E), Linked);
  if Linked then Problem := IdeToUtf8(ExtractFileName(KitProjectFile(P))) + ' links its .res already.'
  else if Place = 0 then Problem := 'The project file has no header (program X;) to put {$R *.res} after.'
  else Result := True;
end;

function TProjectResTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
var
  P: IOTAProject;
  E: IOTASourceEditor;
  Place: Integer;
  Problem: string;
begin
  Result := ResPlan(Input, P, E, Place, Problem);
  if not Result then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  Change.FileName := KitProjectFile(P);
  Change.Title := Format('Link %s, line %d of %s', [ExtractFileName(ChangeFileExt(KitProjectFile(P), '.res')),
    LineOfPos(EditorText(E), Place), DisplayPath(KitProjectFile(P))]);
  Change.After := '{$R *.res}';
  Change.Notes := 'The project is saved; the IDE writes the .res.';
end;

procedure TProjectResTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  P: IOTAProject;
  E: IOTASourceEditor;
  Place: Integer;
  Problem, ResFile, Text: string;
begin
  if not ResPlan(Input, P, E, Place, Problem) then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  ReplaceText(E, Place - 1, Place - 1, #13#10'{$R *.res}'#13#10);
  P.Save(False, True);
  ResFile := ChangeFileExt(KitProjectFile(P), '.res');
  Text := Format('%s links its resource file now ({$R *.res} after its uses clause), and it is saved.',
    [IdeToUtf8(KitProjectFile(P))]);
  if FileExists(ResFile) then Text := Text + ' ' + IdeToUtf8(ResFile) + ' is there.'
  else Text := Text + ' The IDE writes ' + IdeToUtf8(ResFile) + ' when it builds the project (build_project).';
  Res.Ok(Text, 'linked');
end;

{ ---------------------------------------------------------------- remove_from_project }

function TRemoveFromProjectTool.Name: string;
begin
  Result := 'remove_from_project';
end;

function TRemoveFromProjectTool.Description: string;
begin
  Result := 'Takes a file out of a project (the active one by default) as the Project Manager''s Remove does: a ' +
    'unit leaves the project file''s uses clause (and its form the forms created at start-up). The file stays on ' +
    'disk: delete_file deletes it. The IDE may ask the developer to confirm, as Delphi 6 does. The user is asked ' +
    'to approve it.';
end;

procedure TRemoveFromProjectTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'path', 'string', 'The file (a unit: its .pas).', True);
  SchemaProp(Schema, 'project', 'string', 'The project''s file or name (default: the active project).', False);
end;

{ the project and the file of the input, the file one of the project's; False with Problem (UTF-8) }
function RemovePlan(Input: TJson; out P: IOTAProject; out F, Problem: string): Boolean;
begin
  Result := False;
  F := UnitFileOf(ArgPath(Input, 'path'));
  if not ProjectArg(Input, 'project', P, Problem) then
  begin
    Problem := IdeToUtf8(Problem);
    Exit;
  end;
  if not ProjectHasFile(P, F) then
    Problem := Format('%s is not one of the files of %s.', [IdeToUtf8(F), IdeToUtf8(ExtractFileName(KitProjectFile(P)))])
  else Result := True;
end;

function TRemoveFromProjectTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
var
  P: IOTAProject;
  F, Problem: string;
begin
  Result := RemovePlan(Input, P, F, Problem);
  if not Result then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  Change.IsAction := True;
  Change.FileName := KitProjectFile(P);
  Change.Title := Format('Remove %s from %s', [DisplayPath(F), ExtractFileName(KitProjectFile(P))]);
  Change.After := F;
  Change.Notes := 'The file stays on disk.';
end;

procedure TRemoveFromProjectTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  P: IOTAProject;
  F, Problem: string;
begin
  if not RemovePlan(Input, P, F, Problem) then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  P.RemoveFile(F);
  if RemovePlan(Input, P, F, Problem) then
    Res.Fail(IdeToUtf8(F) + ' is still in the project: the developer may have said no.')
  else
    Res.Ok(Format('Removed %s from %s. The file is still on disk; units that name it in their uses clauses do ' +
      'not compile without it on the search path.', [IdeToUtf8(F), IdeToUtf8(KitProjectFile(P))]), 'removed');
end;

{ ---------------------------------------------------------------- delete_file }

function TDeleteFileTool.Name: string;
begin
  Result := 'delete_file';
end;

function TDeleteFileTool.Description: string;
begin
  Result := 'Deletes a file - a unit with its form file (.dfm) - to the Recycle Bin, or for good with ' +
    'to_recycle_bin false. A file open in the IDE is closed first, its unsaved changes lost. A unit of an open ' +
    'project is taken out of it first with remove_from_project; a project file is closed with close_project. The ' +
    'user is asked to approve it.';
end;

procedure TDeleteFileTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'path', 'string', 'The file.', True);
  SchemaProp(Schema, 'to_recycle_bin', 'boolean', 'Into the Recycle Bin (default true); false deletes it for good.',
    False);
end;

{ the files to delete; False with Problem (UTF-8) }
function DeletePlan(Input: TJson; Files: TStrings; out Problem: string): Boolean;
var
  F: string;
  P: IOTAProject;
begin
  Result := False;
  F := ArgPath(Input, 'path');
  if not FileExists(F) then Problem := 'There is no file ' + IdeToUtf8(F) + '.'
  else if FormOfUnit(F, 'delete') <> '' then Problem := FormOfUnit(F, 'delete')
  else if Supports(FindModuleOf(F), IOTAProject) or Supports(FindModuleOf(F), IOTAProjectGroup) then
    Problem := IdeToUtf8(F) + ' is an open project: close it first (close_project).'
  else
  begin
    P := ProjectHolding(F);
    if P <> nil then
      Problem := Format('%s is a file of %s: take it out first (remove_from_project).', [IdeToUtf8(F),
        IdeToUtf8(ExtractFileName(KitProjectFile(P)))])
    else
    begin
      FilesOf(F, Files);
      Result := True;
    end;
  end;
end;

function TDeleteFileTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
var
  Files: TStringList;
  Problem, Text: string;
  FromEditor, Modified: Boolean;
begin
  Files := TStringList.Create;
  try
    Result := DeletePlan(Input, Files, Problem);
    if not Result then
    begin
      Res.Fail(Problem);
      Exit;
    end;
    Change.FileName := Files[0];
    if Input.Bool('to_recycle_bin', True) then Change.Title := 'Delete ' + DisplayPath(Files[0]) + ' (to the Recycle Bin)'
    else Change.Title := 'Delete ' + DisplayPath(Files[0]) + ' for good';
    Text := ReadFileUtf8(Files[0], FromEditor, Modified);
    { what is lost, shown when it is text and not too much to compare }
    if not IsBinary(Text) and (Length(Text) <= 1000000) then Change.Before := Utf8ToIde(Text)
    else Change.IsAction := True;
    Modified := ModuleModified(FindModuleOf(Files[0]));
    Change.Notes := 'Deletes ' + Trim(StringReplace(Files.Text, #13#10, ', ', [rfReplaceAll]));
    if Modified then Change.Notes := Change.Notes + ' Its unsaved changes in the editor are lost.';
  finally
    Files.Free;
  end;
end;

procedure TDeleteFileTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  Files, Failed: TStringList;
  Problem: string;
begin
  Files := TStringList.Create;
  Failed := TStringList.Create;
  try
    if not DeletePlan(Input, Files, Problem) then
    begin
      Res.Fail(Problem);
      Exit;
    end;
    if not CloseModuleOf(Files[0]) then
    begin
      Res.Fail('The IDE did not close ' + IdeToUtf8(Files[0]) + '.');
      Exit;
    end;
    DeleteFiles(Files, Input.Bool('to_recycle_bin', True), Failed);
    if Failed.Count > 0 then Res.Fail('These files could not be deleted:'#10 + ListText(Failed))
    else Res.Ok('Deleted:'#10 + ListText(Files), Format('%d deleted', [Files.Count]));
  finally
    Failed.Free;
    Files.Free;
  end;
end;

{ ---------------------------------------------------------------- rename_file }

function TRenameFileTool.Name: string;
begin
  Result := 'rename_file';
end;

function TRenameFileTool.Description: string;
begin
  Result := 'Renames or moves a file. A unit is renamed as the IDE''s Save As renames it: the unit''s name in its ' +
    'first line, its form file with it, and the uses clause of the open projects that hold it; then the files ' +
    'under the old name are deleted. Other units that name it in their uses clauses are not ' +
    'changed: find them with search_code. Any other file is renamed on disk (an open one through the IDE). The ' +
    'user is asked to approve it.';
end;

procedure TRenameFileTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'path', 'string', 'The file.', True);
  SchemaProp(Schema, 'new_path', 'string', 'Its new name: a full path, or relative to the active project''s folder.',
    True);
end;

{ the old and the new name; False with Problem (UTF-8) }
function RenamePlan(Input: TJson; out F, NewF, Problem: string): Boolean;
begin
  Result := False;
  F := ArgPath(Input, 'path');
  NewF := ArgPath(Input, 'new_path');
  if (FindModuleOf(F) = nil) and not FileExists(F) then Problem := 'There is no file ' + IdeToUtf8(F) + '.'
  else if KitIsProjectFile(F) then Problem := 'A project file is not renamed by rename_file.'
  else if FormOfUnit(F, 'rename') <> '' then Problem := FormOfUnit(F, 'rename')
  else if SameText(F, NewF) then Problem := 'The new name is the old one.'
  else if FileExists(NewF) or (FindModuleOf(NewF) <> nil) then Problem := IdeToUtf8(NewF) + ' exists already.'
  else if IsUnitFile(F) and not (IsUnitFile(NewF) and IsValidIdent(ChangeFileExt(ExtractFileName(NewF), ''))) then
    Problem := 'A unit''s new name must be a Pascal identifier with .pas.'
  else if IsUnitFile(F) and FileExists(ChangeFileExt(F, '.dfm')) and FileExists(ChangeFileExt(NewF, '.dfm')) then
    Problem := IdeToUtf8(ChangeFileExt(NewF, '.dfm')) + ' exists already: the unit''s form would take its name.'
  else Result := True;
end;

function TRenameFileTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
var
  F, NewF, Problem: string;
begin
  Result := RenamePlan(Input, F, NewF, Problem);
  if not Result then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  Change.IsAction := True;
  Change.FileName := F;
  Change.Title := Format('Rename %s to %s', [DisplayPath(F), DisplayPath(NewF)]);
  Change.Before := F;
  Change.After := NewF;
  if IsUnitFile(F) then Change.Notes := 'The unit, its form and the projects'' uses clauses follow.';
end;

procedure TRenameFileTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  F, NewF, Problem: string;
  M: IOTAModule;
  P: IOTAProject;
  Old, Failed: TStringList;
begin
  if not RenamePlan(Input, F, NewF, Problem) then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  Old := TStringList.Create;
  Failed := TStringList.Create;
  try
    FilesOf(F, Old);
    ForceDirectories(ExtractFilePath(NewF));
    { a unit through the IDE, so that its name and the projects follow }
    if IsUnitFile(F) then OpenSourceEditor(F);
    M := FindModuleOf(F);
    if M = nil then
    begin
      if not MoveFileW(PWideChar(CodePageToWide(F, CP_ACP)), PWideChar(CodePageToWide(NewF, CP_ACP))) then
      begin
        Res.Fail(Format('%s could not be renamed: %s', [IdeToUtf8(F), IdeToUtf8(SysErrorMessage(GetLastError))]));
        Exit;
      end;
      Res.Ok(Format('Renamed %s to %s.', [IdeToUtf8(F), IdeToUtf8(NewF)]), 'renamed');
      Exit;
    end;
    P := ProjectHolding(F);
    M.FileName := NewF;
    if not M.Save(False, True) or not FileExists(NewF) then
    begin
      Res.Fail(Format('The IDE did not save %s under its new name %s.', [IdeToUtf8(F), IdeToUtf8(NewF)]));
      Exit;
    end;
    if P <> nil then P.Save(False, True);
    { the old files: their text is under the new name now }
    DeleteFiles(Old, False, Failed);
    Problem := Format('Renamed %s to %s and saved it', [IdeToUtf8(F), IdeToUtf8(NewF)]);
    if P <> nil then Problem := Problem + '; ' + IdeToUtf8(ExtractFileName(KitProjectFile(P))) + ' names it so now';
    Problem := Problem + '.';
    if IsUnitFile(F) then
      Problem := Problem + ' Units that use ' + IdeToUtf8(ChangeFileExt(ExtractFileName(F), '')) +
        ' must name ' + IdeToUtf8(ChangeFileExt(ExtractFileName(NewF), '')) + ' instead (search_code finds them).';
    if Failed.Count > 0 then Problem := Problem + #10'The old files could not be deleted:'#10 + ListText(Failed);
    Res.Ok(Problem, 'renamed');
  finally
    Failed.Free;
    Old.Free;
  end;
end;

end.
