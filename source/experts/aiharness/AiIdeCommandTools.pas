{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit AiIdeCommandTools;

{ The harness's tools for the IDE's commands, in every IDE:
    list_ide_commands  every action and menu item of the IDE's forms and data modules - the IDE's own, and those the
                       design packages and experts add -, each with its place in the menus or its category, its
                       shortcut, its state and the module (package, expert) whose code runs it;
    run_ide_command    one of them run, as a click on its menu item or button runs it, asked first.
  A command is named by its owner's name and its own, 'Owner.Name' ('Owner.#index' for one without a name), which
  stay while the IDE runs. The harness's own commands are left out. }

interface

{$I ..\kit\KitCompiler.inc}

uses
  AiCore;

procedure AddIdeCommandTools(List: TAiToolList);

implementation

uses
  Windows, SysUtils, Classes, Forms, Menus, ActnList, AiJson, AiText;

const
  { the commands list_ide_commands lists at most }
  MaxListed = 400;

type
  TListIdeCommandsTool = class(TAiTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function Summarize(Input: TJson): string; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

  TRunIdeCommandTool = class(TAiTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function IsChange: Boolean; override;
    function ApprovalKind(Input: TJson): TAiApprovalKind; override;
    function Summarize(Input: TJson): string; override;
    function Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

procedure AddIdeCommandTools(List: TAiToolList);
begin
  List.Add(TListIdeCommandsTool.Create);
  List.Add(TRunIdeCommandTool.Create);
end;

{ ---------------------------------------------------------------- the commands }

{ the owners of the IDE's commands: its forms and data modules }
procedure CommandOwners(L: TList);
var
  I: Integer;
begin
  L.Clear;
  for I := 0 to Screen.FormCount - 1 do L.Add(Screen.Forms[I]);
  for I := 0 to Screen.DataModuleCount - 1 do L.Add(Screen.DataModules[I]);
end;

{ a command's name: its owner's and its own ('#' and its index for one without a name) }
function CommandId(C: TComponent): string;
begin
  if C.Name <> '' then Result := C.Owner.Name + '.' + C.Name
  else Result := C.Owner.Name + '.#' + IntToStr(C.ComponentIndex);
end;

{ the code that runs the command: its action's OnExecute, else the menu item's OnClick (nil: none) }
function CommandCode(C: TComponent): Pointer;
var
  A: TBasicAction;
begin
  Result := nil;
  A := nil;
  if C is TBasicAction then A := TBasicAction(C)
  else if C is TMenuItem then A := TMenuItem(C).Action;
  if (A <> nil) and Assigned(A.OnExecute) then Result := TMethod(A.OnExecute).Code
  else if (C is TMenuItem) and Assigned(TMenuItem(C).OnClick) then Result := TMethod(TMenuItem(C).OnClick).Code;
end;

{ the module of the command's code - its handler's, else its class's (a standard action's) -: its file's name }
function CommandModule(C: TComponent): string;
var
  H: HMODULE;
  Code: Pointer;
  Buf: array[0..MAX_PATH] of Char;
begin
  Code := CommandCode(C);
  if Code <> nil then H := FindHInstance(Code) else H := FindClassHInstance(C.ClassType);
  if H = 0 then
  begin
    Result := '';
    Exit;
  end;
  Buf[GetModuleFileName(H, Buf, MAX_PATH)] := #0;
  Result := ExtractFileName(Buf);
end;

{ the command is the harness's own: its code lies in this package }
function IsOwnCommand(C: TComponent): Boolean;
var
  Code: Pointer;
begin
  Code := CommandCode(C);
  Result := (Code <> nil) and (FindHInstance(Code) = HInstance);
end;

{ a menu item that runs something: not a separator, not a submenu's heading without a handler of its own }
function IsCommandItem(M: TMenuItem): Boolean;
begin
  Result := not M.IsLine and (M.Caption <> '') and ((M.Count = 0) or (CommandCode(M) <> nil));
end;

{ the captions from the menu's top down to the item: 'File|Open...' }
function MenuPath(M: TMenuItem): string;
begin
  Result := StripHotkey(M.Caption);
  M := M.Parent;
  while (M <> nil) and (M.Parent <> nil) do
  begin
    Result := StripHotkey(M.Caption) + '|' + Result;
    M := M.Parent;
  end;
end;

{ the action or menu item C as a list's line, its state updated first: 'id | path | category | shortcut | state |
  module' }
function CommandLine(C: TComponent): string;
var
  A: TCustomAction;
  M: TMenuItem;
  Text, Cat, Keys, State: string;
begin
  Text := '';
  Cat := '';
  Keys := '';
  State := '';
  A := nil;
  if C is TCustomAction then A := TCustomAction(C)
  else if (C is TMenuItem) and (TMenuItem(C).Action is TCustomAction) then A := TCustomAction(TMenuItem(C).Action);
  if A <> nil then
  try
    A.Update;
  except
    { an expert's update that fails: its state as it was }
  end;
  if C is TMenuItem then
  begin
    M := TMenuItem(C);
    Text := MenuPath(M);
    if M.ShortCut <> 0 then Keys := ShortCutToText(M.ShortCut);
    if not M.Enabled then State := 'disabled';
    if M.Checked then State := Trim(State + ' checked');
  end
  else if A <> nil then
  begin
    Text := StripHotkey(A.Caption);
    Cat := A.Category;
    if A.ShortCut <> 0 then Keys := ShortCutToText(A.ShortCut);
    if not A.Enabled then State := 'disabled';
    if A.Checked then State := Trim(State + ' checked');
    if not A.Visible then State := Trim(State + ' hidden');
  end;
  Result := CommandId(C) + ' | ' + Text + ' | ' + Cat + ' | ' + Keys + ' | ' + State + ' | ' + CommandModule(C);
end;

{ the IDE's commands, those whose line holds Filter and whose module holds Module (lower case; '' any), as 'line'
  with the component as the object }
procedure ListCommands(const Filter, Module: string; L: TStrings);
var
  Owners: TList;
  I, K: Integer;
  O, C: TComponent;
  Line: string;
begin
  L.Clear;
  Owners := TList.Create;
  try
    CommandOwners(Owners);
    for I := 0 to Owners.Count - 1 do
    begin
      O := TComponent(Owners[I]);
      for K := 0 to O.ComponentCount - 1 do
      begin
        C := O.Components[K];
        if not ((C is TCustomAction) or ((C is TMenuItem) and IsCommandItem(TMenuItem(C)))) then Continue;
        if IsOwnCommand(C) then Continue;
        Line := CommandLine(C);
        if (Filter <> '') and (Pos(Filter, LowerCase(Line)) = 0) then Continue;
        if (Module <> '') and (Pos(Module, LowerCase(CommandModule(C))) = 0) then Continue;
        L.AddObject(Line, C);
      end;
    end;
  finally
    Owners.Free;
  end;
end;

{ the command named Id ('Owner.Name' or 'Owner.#index'); nil when there is none }
function FindCommand(const Id: string): TComponent;
var
  Owners: TList;
  I, K, P: Integer;
  O: TComponent;
  OwnerName, Part: string;
begin
  Result := nil;
  P := Pos('.', Id);
  if P = 0 then Exit;
  OwnerName := Copy(Id, 1, P - 1);
  Part := Copy(Id, P + 1, MaxInt);
  Owners := TList.Create;
  try
    CommandOwners(Owners);
    for I := 0 to Owners.Count - 1 do
    begin
      O := TComponent(Owners[I]);
      if not SameText(O.Name, OwnerName) then Continue;
      if (Part <> '') and (Part[1] = '#') then
      begin
        K := StrToIntDef(Copy(Part, 2, MaxInt), -1);
        if (K >= 0) and (K < O.ComponentCount) then Result := O.Components[K];
      end
      else Result := O.FindComponent(Part);
      if (Result <> nil) and not ((Result is TCustomAction) or (Result is TMenuItem)) then Result := nil;
      if Result <> nil then Exit;
    end;
  finally
    Owners.Free;
  end;
end;

{ ---------------------------------------------------------------- list_ide_commands }

function TListIdeCommandsTool.Name: string;
begin
  Result := 'list_ide_commands';
end;

function TListIdeCommandsTool.Description: string;
begin
  Result := 'Lists the IDE''s commands - the actions and menu items of its windows, its own and those the installed ' +
    'packages and experts add (their menus, their package editors, their views) - as lines "id | menu path or ' +
    'caption | category | shortcut | state | module", the module the file (.bpl, .dll) whose code runs the ' +
    'command. Give filter to keep the lines that hold a text, module to keep one package''s or expert''s. Run one ' +
    'with run_ide_command. Read only.';
end;

procedure TListIdeCommandsTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'filter', 'string', 'Only the commands whose line holds this text (case does not matter).', False);
  SchemaProp(Schema, 'module', 'string', 'Only the commands of the modules whose file name holds this text, e.g. ' +
    '"dclusr" or "GExperts".', False);
end;

function TListIdeCommandsTool.Summarize(Input: TJson): string;
begin
  Result := Trim(Input.Str('filter') + ' ' + Input.Str('module'));
end;

procedure TListIdeCommandsTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  L, B: TStringList;
  I: Integer;
begin
  L := TStringList.Create;
  B := TStringList.Create;
  try
    ListCommands(LowerCase(Trim(Utf8ToIde(Input.Str('filter')))), LowerCase(Trim(Utf8ToIde(Input.Str('module')))), L);
    if L.Count = 0 then
    begin
      Res.Ok('No command matches.', 'none');
      Exit;
    end;
    B.Add('id | menu path or caption | category | shortcut | state | module');
    for I := 0 to L.Count - 1 do
    begin
      if I = MaxListed then
      begin
        B.Add(Format('... and %d more: give filter or module.', [L.Count - MaxListed]));
        Break;
      end;
      B.Add(L[I]);
    end;
    Res.Ok(IdeToUtf8(B.Text), Format('%d commands', [L.Count]));
  finally
    B.Free;
    L.Free;
  end;
end;

{ ---------------------------------------------------------------- run_ide_command }

function TRunIdeCommandTool.Name: string;
begin
  Result := 'run_ide_command';
end;

function TRunIdeCommandTool.Description: string;
begin
  Result := 'Runs one of the IDE''s commands that list_ide_commands lists, by its id, as a click on its menu item or ' +
    'button runs it - also a package''s or an expert''s. A command that opens a dialog waits until the developer ' +
    'closes it. A disabled command is not run. The user is asked to approve it.';
end;

procedure TRunIdeCommandTool.DefineInput(Schema: TJson);
begin
  SchemaProp(Schema, 'id', 'string', 'The command''s id, as list_ide_commands gives it ("Owner.Name").', True);
end;

function TRunIdeCommandTool.IsChange: Boolean;
begin
  Result := True;
end;

function TRunIdeCommandTool.ApprovalKind(Input: TJson): TAiApprovalKind;
begin
  Result := akIde;
end;

function TRunIdeCommandTool.Summarize(Input: TJson): string;
begin
  Result := Input.Str('id');
end;

{ the input's command, not the harness's own; False with Problem (UTF-8) }
function CommandArg(Input: TJson; out C: TComponent; out Problem: string): Boolean;
begin
  C := FindCommand(Trim(Utf8ToIde(Input.Str('id'))));
  if C = nil then Problem := 'The IDE has no command ' + Input.Str('id') + ': list_ide_commands gives the ids.'
  else if IsOwnCommand(C) then Problem := 'That is one of the AI Assistant''s own commands.'
  else Problem := '';
  Result := Problem = '';
end;

function TRunIdeCommandTool.Preview(Input: TJson; Change: TAiChangePreview; Res: TAiToolResult): Boolean;
var
  C: TComponent;
  Problem: string;
begin
  Result := CommandArg(Input, C, Problem);
  if not Result then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  Change.IsAction := True;
  Change.Title := 'Run the IDE command ' + CommandId(C);
  Change.After := CommandLine(C);
  Change.Notes := 'Its code is ' + CommandModule(C) + '''s.';
end;

procedure TRunIdeCommandTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  C: TComponent;
  A: TBasicAction;
  Problem, Line: string;
begin
  if not CommandArg(Input, C, Problem) then
  begin
    Res.Fail(Problem);
    Exit;
  end;
  Line := CommandLine(C);      // its state updated
  A := nil;
  if C is TBasicAction then A := TBasicAction(C)
  else if TMenuItem(C).Action <> nil then A := TMenuItem(C).Action;
  if ((A is TCustomAction) and not TCustomAction(A).Enabled) or ((A = nil) and not TMenuItem(C).Enabled) then
  begin
    Res.Fail(IdeToUtf8('The command is disabled now: ' + Line));
    Exit;
  end;
  try
    if A <> nil then A.Execute else TMenuItem(C).Click;
  except
    on E: Exception do
    begin
      Res.Fail(IdeToUtf8(Format('The command raised %s: %s', [E.ClassName, E.Message])));
      Exit;
    end;
  end;
  Res.Ok(IdeToUtf8('Ran ' + Line), 'ran');
end;

end.
