{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit AiSelfTest;

{ The harness's self-test in the IDE: with AIHARNESS_SELFTEST_LOG set,
  Tools | AI Harness Self-Test opens the scratch project of AIHARNESS_SELFTEST_DIR (Project1.dpr
  with Unit1 and its form) and runs every tool on it through the Open Tools API, the changes
  previewed and executed as an approved call would be - the project's build, its program run on its own
  and under the debugger, new units and a new project among them; then a whole turn of the agent loop
  with a scripted backend (no network): a tool call, its result, the answer; at the end the links to files in a chat
  opened in the assistant's window, one clicked. Each check writes
  PASS or FAIL to the log, the last line is DONE. It starts from a timer, so that the menu
  command returns at once. A tool that raises is reported with the exception's class, message
  and code address (module and offset: the package's map, built with -Map, names the routine),
  and the test goes on. With AIHARNESS_SELFTEST_DIALOGS set it then opens the assistant's window
  and shows the dialogs - a change to approve, Settings - in turn (TKitSelfTest: the test that
  starts it takes the pictures and closes the dialogs). }

interface

procedure StartSelfTest;
procedure StopSelfTest;

implementation

uses
  Windows, Messages, SysUtils, Classes, Controls, Forms, ExtCtrls, StdCtrls, ToolsAPI, AiJson, AiText, AiCore, AiAgent, AiClaude,
  AiOpenAI, AiIde, AiHost, AiPrompt, AiApproveDlg, AiSettingsDlg, AiChatWin, AiChats, AiRegex, AiChangesDlg, Menus,
  Contnrs, AiCommands, AiProcess, AiStudioTools, AiImages, AiUI;

type
  TSelfTest = class(TKitSelfTest)
  private
    FTools: TAiToolList;
    FText: string;       // the last tool's result
    { a check whose detail, when it fails, is the last tool's result }
    procedure Check(Cond: Boolean; const Name: string);
    procedure CheckD(Cond: Boolean; const Name, Detail: string);
    { a tool call as the session makes it, the change approved; its result in FText }
    function Tool(const Name, InputJson: string): Boolean;
    { the last tool's result holds Sub }
    function Has(const Sub: string): Boolean;
    procedure TestTools;
    procedure TestBuildAndDebug;
    procedure TestProjectTools;
    procedure CheckRequest(const Body, Backend, ToolType, SchemaMember, HistoryMember: string);
    procedure TestSession;
    procedure TestCore;
    procedure TestChanges;
    procedure TestCap;
    procedure TestEntryPoints;
    procedure TestFormChanges;
    procedure TestGitTools;
    procedure TestStudioTools;
    procedure TestTranscriptLinks;
    { a tool called as Tool does, the call that undoes it in UndoTool / UndoInput ('' none) }
    function UndoableTool(const Name, InputJson: string; out UndoTool, UndoInput: string): Boolean;
    { the undoing call made, as Changes makes it }
    function RunUndo(const UndoTool, UndoInput: string): Boolean;
  protected
    procedure Run; override;
    procedure PrepareForPictures; override;
    procedure ShowDialogs; override;
  public
    destructor Destroy; override;
  end;

  TDirectContext = class(TAiDirectContext)
  public
    function Cancelled: Boolean; override;
  end;

  { keeps the undoing call a tool gives }
  TUndoContext = class(TDirectContext)
  public
    UndoTool, UndoInput: string;
    procedure AddUndo(const ToolName: string; Input: TJson); override;
  end;

  { the script: 0 reads Unit1.pas, 1 edits it, 2 calls self_test_big; then the answer ends }
  TScriptBackend = class(TAiBackend)
  public
    Calls: Integer;
    Mode: Integer;
    class function Id: string; override;
    class function DisplayName: string; override;
    function Send(Conversation: TAiConversation; const System: string; Tools: TAiToolList;
      Events: TAiBackendEvents): TAiMessage; override;
    procedure Cancel; override;
    procedure ResetCancel; override;
  end;

  { allows every change - with Answer, aaAllow by default -, the proposed text replaced by EditTo
    when that is set }
  TYesApprover = class(TAiApprover)
  public
    Asked: Integer;
    Answer: TAiApproval;
    EditTo: string;
    LastKind: TAiApprovalKind;
    function Approve(Tool: TAiTool; Change: TAiChangePreview; Kind: TAiApprovalKind;
      out Reason: string): TAiApproval; override;
  end;

  { a tool whose result is far larger than a round's share of the context window }
  TBigTool = class(TAiTool)
  public
    function Name: string; override;
    function Description: string; override;
    procedure DefineInput(Schema: TJson); override;
    function RunsInMainThread: Boolean; override;
    procedure Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult); override;
  end;

var
  Test: TSelfTest;

procedure StartSelfTest;
begin
  if Test <> nil then Exit;
  Test := TSelfTest.Create('AIHARNESS_SELFTEST');
end;

procedure StopSelfTest;
begin
  FreeAndNil(Test);
end;

{ ---------------------------------------------------------------- helpers }

{ asked while a tool waits (dcc32, the debugger): the IDE goes on meanwhile, as it does while the worker
  thread waits }
function TDirectContext.Cancelled: Boolean;
begin
  Application.ProcessMessages;
  Result := False;
end;

class function TScriptBackend.Id: string;
begin
  Result := 'SelfTest';
end;

class function TScriptBackend.DisplayName: string;
begin
  Result := 'Self-test script';
end;

function TScriptBackend.Send(Conversation: TAiConversation; const System: string; Tools: TAiToolList;
  Events: TAiBackendEvents): TAiMessage;
var
  B: TAiBlock;
begin
  Inc(Calls);
  Result := TAiMessage.Create(arAssistant);
  Result.Usage.InputTokens := 100;
  Result.Usage.OutputTokens := 10;
  if (Calls = 1) and (Mode = 1) then
  begin
    B := TAiBlock.Create(abToolCall);
    B.Id := 'call_edit';
    B.Name := 'edit_file';
    B.InputText := '{"path":"Unit1.pas","old_text":"// AI harness self-test","new_text":' +
      '"// AI harness self-test (by the assistant)"}';
    B.Input := TJson.Parse(B.InputText);
    Result.Add(B);
    Result.StopReason := asToolUse;
  end
  else if (Calls = 1) and (Mode = 2) then
  begin
    B := TAiBlock.Create(abToolCall);
    B.Id := 'call_big';
    B.Name := 'self_test_big';
    B.InputText := '{}';
    B.Input := TJson.Parse(B.InputText);
    Result.Add(B);
    Result.StopReason := asToolUse;
  end
  else if Calls = 1 then
  begin
    Result.AddText('I will read the unit.');
    if Events <> nil then
    begin
      Events.BlockStarted(0, abText, '');
      Events.Delta(0, abText, 'I will read the unit.');
    end;
    B := TAiBlock.Create(abToolCall);
    B.Id := 'call_1';
    B.Name := 'read_file';
    B.InputText := '{"path":"Unit1.pas","limit":5}';
    B.Input := TJson.Parse(B.InputText);
    Result.Add(B);
    Result.StopReason := asToolUse;
  end
  else
  begin
    Result.AddText('The unit declares TForm1.');
    Result.StopReason := asEndTurn;
  end;
end;

procedure TScriptBackend.Cancel;
begin
end;

procedure TScriptBackend.ResetCancel;
begin
end;

function TYesApprover.Approve(Tool: TAiTool; Change: TAiChangePreview; Kind: TAiApprovalKind;
  out Reason: string): TAiApproval;
begin
  Inc(Asked);
  Reason := '';
  LastKind := Kind;
  Result := Answer;
  if (EditTo <> '') and (Change.EditName <> '') then
  begin
    Change.Edited := True;
    Change.EditText := EditTo;
  end;
end;

function TBigTool.Name: string;
begin
  Result := 'self_test_big';
end;

function TBigTool.Description: string;
begin
  Result := 'A result of 5 MB.';
end;

procedure TBigTool.DefineInput(Schema: TJson);
begin
end;

function TBigTool.RunsInMainThread: Boolean;
begin
  Result := False;
end;

procedure TBigTool.Execute(Context: TAiToolContext; Input: TJson; Res: TAiToolResult);
var
  Line, S: string;
  I: Integer;
begin
  Line := StringOfChar('x', 99) + #10;
  SetLength(S, Length(Line) * 50000);
  for I := 0 to 49999 do Move(Line[1], S[I * Length(Line) + 1], Length(Line));
  Res.Ok(S, 'big');
end;

{ ---------------------------------------------------------------- TSelfTest }

destructor TSelfTest.Destroy;
begin
  FTools.Free;
  inherited;
end;

procedure TSelfTest.CheckD(Cond: Boolean; const Name, Detail: string);
begin
  inherited Check(Cond, Name, Detail);
end;

procedure TSelfTest.Check(Cond: Boolean; const Name: string);
begin
  inherited Check(Cond, Name, FText);
end;

function TSelfTest.Has(const Sub: string): Boolean;
begin
  Result := Pos(Sub, FText) > 0;
end;

function TSelfTest.Tool(const Name, InputJson: string): Boolean;
var
  T: TAiTool;
  Input, Schema: TJson;
  Res: TAiToolResult;
  Change: TAiChangePreview;
  Ctx: TDirectContext;
  Problem: string;
begin
  Result := False;
  FText := '';
  T := FTools.Find(Name);
  if T = nil then
  begin
    FText := 'no tool ' + Name;
    Exit;
  end;
  Input := nil;
  Res := TAiToolResult.Create;
  Change := TAiChangePreview.Create;
  Ctx := TDirectContext.Create;
  try
    try
      Input := TJson.Parse(InputJson);
      Schema := T.Schema;
      try
        Problem := ValidateInput(Schema.Obj('input_schema'), Input);
      finally
        Schema.Free;
      end;
      if Problem <> '' then
      begin
        FText := 'invalid input: ' + Problem;
        Exit;
      end;
      if T.AsksFirst(Input) and not T.Preview(Input, Change, Res) then
      begin
        FText := 'preview: ' + Utf8ToIde(Res.Text);
        Exit;
      end;
      T.Execute(Ctx, Input, Res);
      FText := Utf8ToIde(Res.Text);
      Result := not Res.IsError;
    except
      on E: Exception do
      begin
        FText := 'EXCEPTION ' + E.ClassName + ': ' + E.Message + ' at ' + KitAddrInfo(ExceptAddr);
        Result := False;
      end;
    end;
  finally
    Ctx.Free;
    Change.Free;
    Res.Free;
    Input.Free;
  end;
end;

function Contains(const S, Sub: string): Boolean;
begin
  Result := Pos(Sub, S) > 0;
end;

procedure TSelfTest.Run;
var
  Dpr: string;
begin
  Say('START ' + IdeName);
  Dpr := FDir + 'Project1.dpr';
  CheckD(FileExists(Dpr), 'scratch project', Dpr);
  if not FileExists(Dpr) then Exit;
  (BorlandIDEServices as IOTAActionServices).OpenProject(Dpr, True);
  CheckD((ActiveProject <> nil) and SameText(ActiveProject.FileName, Dpr), 'project open', Dpr);
  if ActiveProject = nil then Exit;
  FTools := NewTools;
  { Delphi 7's IDE says so of a project saved with $R *.res before its .res is there, and writes it;
    and its Project Manager's Remove asks once more }
  Expect('Cannot find resource file: ', mrOk);
  Expect('Confirm: Remove ', mrYes);
  Dpr := LowerCase(ExtractFilePath(ExcludeTrailingPathDelimiter(DelphiBinFolder)) + 'Lib');
  CheckD(Pos(Dpr, LowerCase(IdeLibraryPath)) > 0, 'the IDE''s library path holds Delphi''s Lib',
    Dpr + ' not in ' + IdeLibraryPath);
  Dpr := FDir + 'Project1.dpr';
  TestTools;
  TestBuildAndDebug;
  TestProjectTools;
  TestSession;
  TestCore;
  TestChanges;
  TestCap;
  TestEntryPoints;
  TestFormChanges;
  TestGitTools;
  TestStudioTools;
  TestTranscriptLinks;
end;

{ The transcript's links to files, in a chat opened in the assistant's window (written beside the scratch project,
  not listed among the user's chats): a tool call's file at its line, the places its result lists - each once, a file
  that is not there left out -, a file the answer names - one that is not there no link; then a click on the answer's
  link, as the mouse makes it, shows the file at its line }
procedure TSelfTest.TestTranscriptLinks;
var
  C: TAiConversation;
  B: TAiBlock;
  P: TAiCheckpoints;
  H: TAiChatHeader;
  F, Unit1, Lines, Detail: string;
  V: TKitRichView;
  I: Integer;
  Pt: TPoint;
  View: IOTAEditView;
  Parts: TStringList;
  Ok: Boolean;
begin
  Unit1 := FDir + 'Unit1.pas';
  F := FDir + 'links-chat.json';
  C := TAiConversation.Create;
  P := TAiCheckpoints.Create;
  try
    C.Add(TAiMessage.Create(arUser));
    C.Last.AddText('Where is the form made?');
    C.Add(TAiMessage.Create(arAssistant));
    C.Last.AddText('Reading the unit.');
    B := TAiBlock.Create(abToolCall);
    B.Id := 'l1';
    B.Name := 'read_file';
    B.InputText := '{"path":"Unit1.pas","offset":2}';
    B.Input := TJson.Parse(B.InputText);
    C.Last.Add(B);
    C.Add(TAiMessage.Create(arUser));
    C.Last.AddToolResult('l1', 'Unit1.pas(1): unit Unit1;'#10'Unit1.pas(3): interface'#10'Unit1.pas(1): again'#10 +
      'NoSuch.pas(4): x', False).Summary := '4 lines';
    C.Add(TAiMessage.Create(arAssistant));
    C.Last.AddText('It is in `Unit1.pas(3)`, not in NoSuch.pas.');
    H.Title := 'Links';
    H.Project := '';
    H.Provider := '';
    H.Model := '';
    H.Created := Now;
    H.AskMode := False;
    WriteChat(F, H, C, P, Now);
  finally
    P.Free;
    C.Free;
  end;
  ShowChatWindow;
  AiChatWindow.OpenChat(F);
  DeleteFile(F);
  V := AiChatWindow.Transcript;
  { each link's file and line: Unit1.pas at 2 (the call), 1 and 3 (the result), 3 (the answer) }
  Lines := '';
  Detail := '';
  Ok := V.LinkCount = 4;
  Parts := TStringList.Create;
  try
    for I := 0 to V.LinkCount - 1 do
    begin
      KitSplitFields(V.Links[I].Target, #9, Parts);
      Detail := Detail + V.Links[I].Target + ' | ';
      if (Parts.Count <> 3) or not SameText(Parts[0], Unit1) then Ok := False
      else Lines := Lines + Parts[1] + ' ';
    end;
  finally
    Parts.Free;
  end;
  CheckD(Ok and (Lines = '2 1 3 3 '), 'transcript: the links to files', Detail);
  if V.LinkCount = 0 then Exit;
  { a click in the middle of the answer's link, its first character's line }
  I := V.LinkCount - 1;
  Pt := Point(0, 0);
  V.Perform(EM_POSFROMCHAR, Integer(@Pt), V.Links[I].Start + 1);
  V.Perform(WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(Pt.X + 2, Pt.Y + 3));
  V.Perform(WM_LBUTTONUP, 0, MakeLParam(Pt.X + 2, Pt.Y + 3));
  View := TopView;
  CheckD((View <> nil) and SameText(View.Buffer.FileName, Unit1) and (View.CursorPos.Line = 3),
    'transcript: a link clicked shows its file at its line',
    Format('(%d,%d) ', [Pt.X, Pt.Y]) + Detail);
end;

{ the assistant's window, whose picture the test takes with the dialogs' }
procedure TSelfTest.PrepareForPictures;
begin
  ShowChatWindow;
end;

{ the change approval, with a change of the scratch project's unit, and Settings }
procedure TSelfTest.ShowDialogs;
const
  Change0 = 'unit Unit1;'#13#10#13#10'interface'#13#10;
var
  Change: TAiChangePreview;
  Reason: string;
  EditList: Boolean;
  Points: TAiCheckpoints;
  Files: TAiTextAccess;
begin
  Change := TAiChangePreview.Create;
  try
    Change.Title := 'Edit Unit1.pas, lines 27-29';
    Change.FileName := FDir + 'Unit1.pas';
    Change.Before := 'procedure TForm1.FormCreate(Sender: TObject);'#13#10'begin'#13#10'end;';
    Change.After := 'procedure TForm1.FormCreate(Sender: TObject);'#13#10'begin'#13#10 +
      '  Caption := ''Hello'';'#13#10'end;';
    Change.EditName := 'new_text';
    Change.EditText := '  Caption := ''Hello'';';
    if FTools = nil then FTools := NewTools;
    TAiApproveDialog.Execute(FTools.Find('edit_file'), Change, akEdit, Reason);
  finally
    Change.Free;
  end;
  TAiSettingsDialog.Execute(HarnessSettings, EditList);
  { the review of a chat's changes: a file changed in the first message, a form in the second }
  Points := TAiCheckpoints.Create;
  Files := NewTextAccess;
  try
    Points.BeginTurn('Make the form say hello');
    Points.FileBefore(FDir + 'Unit1.pas', True, IdeToUtf8(Change0));
    Points.BeginTurn('And give the button a caption');
    Points.AddOther('form_set_property', 'Set Button1.Caption of Form1', 'form_set_property',
      '{"path":"Unit1.pas","component":"Button1","property":"Caption","value":"Button1"}');
    Points.AddOther('close_project', 'Close the projects');
    TAiChangesDialog.Execute(Points, Files, nil);
  finally
    Files.Free;
    Points.Free;
  end;
end;

procedure TSelfTest.TestTools;
var
  Unit1, Buf, Disk, Expected: string;
  Line: Integer;
  E: IOTASourceEditor;
  B: TAiClaudeBackend;
  O: TAiOpenAIBackend;
  C: TAiConversation;
  Settings: TAiMemorySettings;
  Files: TStringList;
begin
  Unit1 := FDir + 'Unit1.pas';
  { reading }
  Check(Tool('get_ide_state', '{}') and Has('Active project: ' + FDir + 'Project1.dpr'), 'get_ide_state');
  Check(Tool('list_project_files', '{}') and Has('Unit1.pas') and Has('(form Form1)'), 'list_project_files');
  Check(Tool('read_file', '{"path":"Unit1.pas"}') and Has(#9'  TForm1 = class(TForm)') and
    (Has('from disk') or Has('from the editor)')), 'read_file');
  Check(Tool('read_file', '{"path":"Unit1.pas","offset":3,"limit":2}') and Has('lines 3-4 of') and
    Has('more lines: call read_file with offset 5'), 'read_file part');
  Check(not Tool('read_file', '{"path":"NoSuch.pas"}') and Has('There is no file'), 'read_file missing');
  Check(Tool('search_code', '{"text":"TForm1"}') and Has('Unit1.pas(') and Has('Project1.dpr('), 'search_code');
  Check(Tool('search_code', '{"text":"form1","whole_word":true,"case_sensitive":true}') and Has('No match'),
    'search_code whole word, case');
  Check(Tool('search_code', '{"text":"^\\s*TForm\\d+ = class","regex":true}') and Has('Unit1.pas('),
    'search_code regex');
  Check(Tool('search_code', '{"text":"orm\\d","regex":true,"whole_word":true}') and Has('No match'),
    'search_code regex whole word');
  Check(not Tool('search_code', '{"text":"(TForm","regex":true}') and Has('not valid'), 'search_code bad regex');
  Check(Tool('list_folder', '{}') and Has('Unit1.dfm'), 'list_folder');
  Check(Tool('list_folder', '{"mask":"Unit?.p*"}') and Has('Unit1.pas') and not Has('Unit1.dfm') and
    not Has('Project1.dpr'), 'list_folder with wildcards');
  Check(Tool('search_code', '{"text":"TForm1","file_mask":"Proj*.dpr"}') and Has('Project1.dpr(') and
    not Has('Unit1.pas('), 'search_code with wildcards');
  Check(Tool('open_file', '{"path":"Unit1.pas","line":9}') and (FindSourceEditor(Unit1) <> nil), 'open_file');
  { editing: in the buffer, not on disk }
  Check(Tool('edit_file', '{"path":"Unit1.pas","old_text":"    { Private declarations }","new_text":' +
    '"    { Private declarations }\n    FCount: Integer;"}') and Has('1 occurrence'), 'edit_file');
  E := FindSourceEditor(Unit1);
  Buf := EditorText(E);
  Disk := ReadFileBytes(Unit1);
  CheckD(Contains(Buf, '    { Private declarations }'#13#10'    FCount: Integer;'#13#10), 'edit_file in the buffer, CR LF', Buf);
  CheckD(not Contains(Disk, 'FCount'), 'edit_file not saved', Disk);
  CheckD(E.Modified, 'edit_file marks the buffer modified', '');
  Check(not Tool('edit_file', '{"path":"Unit1.pas","old_text":"end","new_text":"x"}') and Has('times in the file'),
    'edit_file ambiguous');
  Check(not Tool('edit_file', '{"path":"Unit1.pas","old_text":"no such text","new_text":"x"}') and Has('was not found'),
    'edit_file not found');
  Check(Tool('insert_text', '{"path":"Unit1.pas","line":1,"text":"// AI harness self-test\n"}'), 'insert_text');
  Buf := EditorText(E);
  CheckD(Copy(Buf, 1, 25) = '// AI harness self-test'#13#10, 'insert_text at line 1', Copy(Buf, 1, 60));
  { compiling what the editor holds }
  Check(Tool('compile_project', '{}') and Has('successfully') and Has('unsaved changes of 1 file(s) were compiled'),
    'compile_project with unsaved changes');
  Check(Tool('edit_file', '{"path":"Unit1.pas","old_text":"FCount: Integer;","new_text":"FCount: Intger;"}'),
    'edit_file error in');
  Buf := EditorText(E);
  Line := LineOfPos(Buf, Pos('FCount: Intger;', Buf));
  Expected := Format('Unit1.pas(%d): Error: Undeclared identifier: ''Intger''', [Line]);
  Check(Tool('compile_project', '{}') and Has('failed') and Has(Expected),
    Format('compile_project reports the error at line %d of Unit1.pas', [Line]));
  Check(Tool('edit_file', '{"path":"Unit1.pas","old_text":"FCount: Intger;","new_text":"FCount: Integer;"}'),
    'edit_file error out');
  { forms }
  Check(Tool('form_list_components', '{"path":"Unit1.pas"}') and Has('Button1: TButton'), 'form_list_components');
  Check(Tool('form_get_properties', '{"path":"Unit1.pas","component":"Button1","filter":"Cap"}') and
    Has('Caption: TCaption = Button1'), 'form_get_properties');
  Check(Tool('form_set_property', '{"path":"Unit1.pas","component":"Button1","property":"Caption","value":"Go"}'),
    'form_set_property');
  Check(Tool('form_get_properties', '{"path":"Unit1.pas","component":"Button1","filter":"Caption"}') and Has('= Go'),
    'form_set_property took');
  Check(Tool('form_set_property', '{"path":"Unit1.pas","component":"Button1","property":"Font.Style","value":"[fsBold]"}'),
    'form_set_property nested');
  Check(Tool('form_get_properties', '{"path":"Unit1.pas","component":"Button1","object":"Font","filter":"Style"}') and
    Has('[fsBold]'), 'form_set_property nested took');
  Check(not Tool('form_set_property', '{"path":"Unit1.pas","component":"Button1","property":"DragKind","value":"dkNowhere"}') and
    Has('not a value'), 'form_set_property bad value');
  Check(Tool('form_get_properties', '{"path":"Unit1.pas","component":"Button1"}') and Has('Anchors: TAnchors = [akLeft,akTop]') and
    Has('OnClick: TNotifyEvent = '), 'form_get_properties all');
  Check(Tool('form_add_component', '{"path":"Unit1.pas","class_name":"TLabel","name":"Label9","left":16,"top":60,' +
    '"properties":{"Caption":"Hello"}}') and Has('Added Label9: TLabel'), 'form_add_component');
  Check(Tool('form_list_components', '{"path":"Unit1.pas"}') and Has('Label9: TLabel') and Has('Caption=''Hello'''),
    'form_add_component listed');
  Check(Tool('form_delete_component', '{"path":"Unit1.pas","component":"Label9"}'), 'form_delete_component');
  Check(Tool('form_list_components', '{"path":"Unit1.pas"}') and not Has('Label9'), 'form_delete_component gone');
  Check(Tool('compile_project', '{}') and Has('successfully'), 'compile_project with the changed form');
  { settings: read, a project option set and set back }
  Check(Tool('get_settings', '{}') and Has('Project options of ' + FDir + 'Project1.dpr') and Has('    Defines = ') and
    Has('    LibraryPath = ') and Has('  BlockIndent = ') and Has('Warnings turned off: '), 'get_settings');
  Check(Tool('get_settings', '{"names":["defines","LibraryPath","NoSuchOption"]}') and
    Has('Defines = ') and Has('(project option)') and Has('LibraryPath = ') and Has('(environment option)') and
    Has('NoSuchOption: no such option'), 'get_settings names');
  Check(Tool('get_settings', '{"scope":"project","list_all":true}') and Has('  WarnUnsafeCode = ') and
    not Has('LibraryPath'), 'get_settings list_all');
  Check(Tool('set_project_option', '{"name":"Defines","value":"AITEST;TRACE"}') and Has('is now AITEST;TRACE'),
    'set_project_option text');
  Check(Tool('get_settings', '{"names":["Defines"]}') and Has('Defines = AITEST;TRACE'), 'set_project_option took');
  Check(Tool('set_project_option', '{"name":"RangeChecks","value":"on"}') and Has('is now 1 (it was '),
    'set_project_option switch');
  Check(Tool('set_project_option', '{"name":"IncludeVersionInfo","value":"True"}') and Has('is now True'),
    'set_project_option flag');
  Check(not Tool('set_project_option', '{"name":"RangeChecks","value":"maybe"}') and Has('takes a whole number'),
    'set_project_option bad value');
  Check(not Tool('set_project_option', '{"name":"NoSuchOption","value":"1"}') and Has('There is no project option'),
    'set_project_option unknown');
  Check(not Tool('set_project_option', '{"name":"Keys","value":"x"}') and Has('is a list or a set'),
    'set_project_option list');
  Check(Tool('set_project_option', '{"name":"Defines","value":""}') and Tool('set_project_option',
    '{"name":"RangeChecks","value":"0"}') and Tool('set_project_option', '{"name":"IncludeVersionInfo","value":"False"}'),
    'set_project_option back');
  { a new unit in the project }
  Check(Tool('create_file', '{"path":"Unit2.pas","add_to_project":true,"content":"unit Unit2;\n\ninterface\n\n' +
    'function Twice(X: Integer): Integer;\n\nimplementation\n\nfunction Twice(X: Integer): Integer;\nbegin\n' +
    '  Result := 2 * X;\nend;\n\nend.\n"}') and FileExists(FDir + 'Unit2.pas'), 'create_file');
  Check(not Tool('create_file', '{"path":"Unit2.pas","content":"x"}') and Has('exists already'), 'create_file existing');
  Check(not Tool('create_file', '{"path":"Other.dpr","content":"program Other;\n\nbegin\nend.\n"}') and
    Has('new_project') and not FileExists(FDir + 'Other.dpr'), 'create_file refuses a project file');
  Check(not Tool('create_file', '{"path":"Other.dfm","content":"object Form2: TForm2\nend\n"}') and
    Has('new_module') and not FileExists(FDir + 'Other.dfm'), 'create_file refuses a form file');
  Check(Tool('list_project_files', '{}') and Has('Unit2.pas'), 'create_file added to the project');
  Check(Tool('compile_project', '{}') and Has('successfully'), 'compile_project with the new unit');
  { saving }
  Check(Tool('save_files', '{}') and Has('Unit1.pas'), 'save_files');
  Disk := ReadFileBytes(Unit1);
  CheckD(Contains(Disk, 'FCount: Integer;') and Contains(Disk, '// AI harness self-test'), 'save_files on disk', Disk);
  Disk := ReadFileBytes(FDir + 'Unit1.dfm');
  CheckD(Contains(Disk, 'Go'), 'save_files wrote the form', Disk);
  Check(not Tool('save_files', '{}') and Has('None of these'), 'save_files nothing left');
  { the project's instruction files: found beside the project, in the system prompt, last of all
    (the folders above the scratch project may hold files of their own) }
  WriteFileBytes(FDir + 'AGENTS.md', '# Self-test'#13#10'Name every new unit Sample.'#13#10);
  Files := TStringList.Create;
  try
    Disk := SystemPrompt(IdeName, ProjectInstructions(FDir + 'Project1.dpr', Files));
    CheckD((Files.Count > 0) and SameText(Files[Files.Count - 1], FDir + 'AGENTS.md') and
      Contains(Disk, 'Name every new unit Sample.') and Contains(Disk, 'The project''s instructions'),
      'the project''s AGENTS.md in the system prompt', Files.Text);
  finally
    Files.Free;
    DeleteFile(FDir + 'AGENTS.md');
  end;
  { the tool definitions as the backends send them: Claude's custom tools, OpenAI's function tools
    (the Responses API) }
  Settings := TAiMemorySettings.Create;
  B := TAiClaudeBackend.Create(Settings);
  O := TAiOpenAIBackend.Create(Settings);
  C := TAiConversation.Create;
  try
    C.Add(TAiMessage.Create(arUser));
    C.Last.AddText(IdeContext);
    C.Last.AddText('Hello');
    CheckRequest(B.BuildRequest(C, SystemPrompt(IdeName), FTools), '', '', 'input_schema', 'messages');
    CheckRequest(O.BuildRequest(C, SystemPrompt(IdeName), FTools), ' (OpenAI)', 'function', 'parameters', 'input');
  finally
    C.Free;
    O.Free;
    B.Free;
    Settings.Free;
  end;
end;

{ ---------------------------------------------------------------- dialogs the IDE asks }

type
  { presses a button of the IDE's next message dialog (its caption, e.g. '&Yes') while a tool waits for it }
  TDialogAnswer = class
  private
    FTimer: TTimer;
    FButton: string;
    procedure Tick(Sender: TObject);
  public
    constructor Create(const AButton: string);
    destructor Destroy; override;
  end;

var
  AnswerButton: string;
  AnswerFound: HWND;

function FindAnswerButton(Wnd: HWND; Param: LPARAM): BOOL; stdcall;
var
  Buf: array[0..63] of Char;
begin
  Result := True;
  if (GetWindowText(Wnd, Buf, SizeOf(Buf)) > 0) and SameText(StrPas(Buf), AnswerButton) and IsWindowVisible(Wnd) then
  begin
    AnswerFound := Wnd;
    Result := False;
  end;
end;

function FindAnswerDialog(Wnd: HWND; Param: LPARAM): BOOL; stdcall;
begin
  Result := True;
  if IsWindowVisible(Wnd) then EnumChildWindows(Wnd, @FindAnswerButton, 0);
  if AnswerFound <> 0 then Result := False;
end;

constructor TDialogAnswer.Create(const AButton: string);
begin
  inherited Create;
  FButton := AButton;
  FTimer := TTimer.Create(nil);
  FTimer.Interval := 200;
  FTimer.OnTimer := Tick;
end;

destructor TDialogAnswer.Destroy;
begin
  FTimer.Free;
  inherited;
end;

procedure TDialogAnswer.Tick(Sender: TObject);
begin
  AnswerButton := FButton;
  AnswerFound := 0;
  EnumThreadWindows(GetCurrentThreadId, @FindAnswerDialog, 0);
  if AnswerFound <> 0 then PostMessage(AnswerFound, BM_CLICK, 0, 0);
end;

{ the number after Prefix in Text; 0 when there is none }
function NumberAfter(const Text, Prefix: string): Integer;
var
  P, Q: Integer;
begin
  Result := 0;
  P := Pos(Prefix, Text);
  if P = 0 then Exit;
  P := P + Length(Prefix);
  Q := P;
  while (Q <= Length(Text)) and (Text[Q] in ['0'..'9']) do Inc(Q);
  Result := StrToIntDef(Copy(Text, P, Q - P), 0);
end;

{ a path as a JSON string }
function JPath(const F: string): string;
begin
  Result := JsonQuote(IdeToUtf8(F));
end;

{ the project's resource file, its build into its own output, its program run on its own and under
  the debugger: a breakpoint, its stop, the state, an evaluation, a step, the end }
procedure TSelfTest.TestBuildAndDebug;
var
  Dpr, Unit1, Text: string;
  Line, Pid: Integer;
  H: THandle;
begin
  Dpr := FDir + 'Project1.dpr';
  Unit1 := FDir + 'Unit1.pas';
  Check(Tool('add_project_resource', '{}') and Has('links its resource file'), 'add_project_resource');
  CheckD(Contains(ReadFileBytes(Dpr), '{$R *.res}'), 'add_project_resource saved', ReadFileBytes(Dpr));
  Check(not Tool('add_project_resource', '{}') and Has('links its .res already'), 'add_project_resource twice');
  { the IDE's build into the project's folder }
  Check(Tool('build_project', '{}') and Has('Built ') and FileExists(FDir + 'Project1.exe'), 'build_project');
  CheckD(FileExists(FDir + 'Project1.res'), 'build_project wrote the .res', '');
  Check(Tool('edit_file', '{"path":"Unit1.pas","old_text":"FCount: Integer;","new_text":"FCount: Intger;"}'),
    'edit_file error in for the build');
  Check(not Tool('build_project', '{}') and Has('The IDE''s build failed') and Has('Undeclared identifier: ''Intger'''),
    'build_project reports the error');
  Check(Tool('edit_file', '{"path":"Unit1.pas","old_text":"FCount: Intger;","new_text":"FCount: Integer;"}') and
    Tool('save_files', '{}'), 'edit_file error out for the build');
  { without the debugger: waited for and ended at the time limit, then left running and ended here }
  Check(Tool('run_program', '{"wait_for_exit":true,"timeout_seconds":2}') and Has('did not end within 2 seconds'),
    'run_program waits');
  Check(Tool('run_program', '{}') and Has('is running (process id '), 'run_program');
  Pid := NumberAfter(FText, 'process id ');
  if Pid <> 0 then
  begin
    H := OpenProcess(PROCESS_TERMINATE, False, Pid);
    if H <> 0 then
    begin
      TerminateProcess(H, 0);
      CloseHandle(H);
    end;
  end;
  { under the debugger }
  Text := ReadFileBytes(Dpr);
  Line := LineOfPos(Text, Pos('Application.CreateForm', Text));
  Check(Tool('debug_breakpoint', Format('{"action":"add","path":"Project1.dpr","line":%d}', [Line])) and
    Has('Application.CreateForm'), 'debug_breakpoint add');
  Check(Tool('debug_breakpoint', '{"action":"list"}') and Has(Format('Project1.dpr(%d)', [Line])), 'debug_breakpoint list');
  Check(Tool('run_program', '{"debug":true,"timeout_seconds":60}') and Has(Format('Project1.dpr(%d)', [Line])) and
    Has('Call stack'), 'run_program under the debugger stops at the breakpoint');
  Check(Tool('debug_state', '{}') and Has('is stopped') and Has('runs next'), 'debug_state');
  Check(Tool('debug_evaluate', '{"expression":"Form1 = nil"}') and Has('= True'), 'debug_evaluate');
  Check(not Tool('debug_evaluate', '{"expression":"NoSuchName"}'), 'debug_evaluate error');
  Check(Tool('debug_control', '{"action":"step_over","timeout_seconds":30}') and Has(Format('Project1.dpr(%d)', [Line + 1])),
    'debug_control step_over');
  Check(not Tool('run_program', '{"debug":true}') and Has('already'), 'run_program while debugging');
  Check(Tool('debug_control', '{"action":"reset","timeout_seconds":30}') and Has('The program ended'), 'debug_control reset');
  Check(Tool('debug_state', '{}') and Has('runs no program'), 'debug_state after the end');
  Check(Tool('debug_breakpoint', Format('{"action":"remove","path":"Project1.dpr","line":%d}', [Line])) and
    Tool('debug_breakpoint', '{"action":"list"}') and Has('no source breakpoints'), 'debug_breakpoint remove');
end;

{ new units, renamed, taken out and deleted; a new project, the projects closed, one compiled from disk
  and opened again }
procedure TSelfTest.TestProjectTools;
var
  Dpr, NewDir: string;
  A: TDialogAnswer;
begin
  Dpr := FDir + 'Project1.dpr';
  Check(Tool('new_module', '{"path":"Unit3.pas","form_name":"Form3"}') and FileExists(FDir + 'Unit3.pas') and
    FileExists(FDir + 'Unit3.dfm'), 'new_module form');
  Check(Tool('list_project_files', '{}') and Has('Unit3.pas') and Has('(form Form3)'), 'new_module in the project');
  Check(Tool('new_module', '{"path":"Unit5.pas","kind":"unit"}') and FileExists(FDir + 'Unit5.pas') and
    not FileExists(FDir + 'Unit5.dfm'), 'new_module unit');
  Check(Tool('new_module', '{"path":"Unit6.pas","kind":"data_module"}') and FileExists(FDir + 'Unit6.dfm'),
    'new_module data module');
  CheckD(Contains(ReadFileBytes(FDir + 'Unit6.pas'), '= class(TDataModule)') and
    not Contains(ReadFileBytes(FDir + 'Unit6.dfm'), 'Caption'), 'new_module data module''s unit and form',
    ReadFileBytes(FDir + 'Unit6.pas') + ReadFileBytes(FDir + 'Unit6.dfm'));
  Check(Tool('new_module', '{"path":"Unit7.pas","kind":"frame","form_name":"Frame7"}') and
    FileExists(FDir + 'Unit7.dfm'), 'new_module frame');
  CheckD(Contains(ReadFileBytes(FDir + 'Unit7.pas'), 'TFrame7 = class(TFrame)'), 'new_module frame''s unit',
    ReadFileBytes(FDir + 'Unit7.pas'));
  Check(Tool('compile_project', '{}') and Has('successfully'), 'compile_project with the data module and the frame');
  Check(Tool('rename_file', '{"path":"Unit3.pas","new_path":"Unit4.pas"}') and FileExists(FDir + 'Unit4.pas') and
    FileExists(FDir + 'Unit4.dfm') and not FileExists(FDir + 'Unit3.pas') and not FileExists(FDir + 'Unit3.dfm'),
    'rename_file');
  CheckD(Contains(ReadFileBytes(FDir + 'Unit4.pas'), 'unit Unit4;'), 'rename_file renamed the unit',
    ReadFileBytes(FDir + 'Unit4.pas'));
  Check(Tool('list_project_files', '{}') and Has('Unit4.pas') and not Has('Unit3.pas'), 'rename_file in the project');
  Check(Tool('compile_project', '{}') and Has('successfully'), 'compile_project with the new units');
  Check(not Tool('delete_file', '{"path":"Unit4.pas"}') and Has('remove_from_project'),
    'delete_file refuses a unit of the project');
  A := TDialogAnswer.Create('&Yes');
  try
    Check(Tool('remove_from_project', '{"path":"Unit4.pas"}') and Has('Removed'), 'remove_from_project');
    Check(Tool('remove_from_project', '{"path":"Unit5.pas"}'), 'remove_from_project unit');
  finally
    A.Free;
  end;
  Check(Tool('list_project_files', '{}') and not Has('Unit4.pas') and not Has('Unit5.pas'), 'remove_from_project took');
  Check(Tool('delete_file', '{"path":"Unit4.pas","to_recycle_bin":false}') and not FileExists(FDir + 'Unit4.pas') and
    not FileExists(FDir + 'Unit4.dfm'), 'delete_file');
  Check(Tool('delete_file', '{"path":"Unit5.pas","to_recycle_bin":false}') and not FileExists(FDir + 'Unit5.pas'),
    'delete_file unit');
  Check(Tool('save_files', '{}') or Has('None of these'), 'save_files before the new project');
  { a new application with its main form, in a group of its own }
  NewDir := FDir + 'np\';
  Check(Tool('new_project', '{"path":' + JPath(NewDir + 'Hello.dpr') + '}') and FileExists(NewDir + 'Hello.dpr') and
    FileExists(NewDir + 'Unit1.pas') and FileExists(NewDir + 'Unit1.dfm'), 'new_project');
  CheckD(FileExists(NewDir + 'Hello.res'), 'new_project with its .res', '');
  CheckD((ActiveProject <> nil) and SameText(ActiveProject.FileName, NewDir + 'Hello.dpr'), 'new_project active', '');
  CheckD(Contains(ReadFileBytes(NewDir + 'Hello.dpr'), 'CreateForm'), 'new_project with its main form',
    ReadFileBytes(NewDir + 'Hello.dpr'));
  Check(Tool('compile_project', '{}') and Has('successfully'), 'compile_project of the new project');
  Check(not Tool('new_project', '{"path":' + JPath(NewDir + 'Hello.dpr') + '}') and Has('exists already'),
    'new_project existing');
  Check(Tool('close_project', '{}') and (ActiveProject = nil), 'close_project');
  Check(Tool('compile_project', '{"project":' + JPath(NewDir + 'Hello.dpr') + '}') and Has('successfully'),
    'compile_project of a project not open');
  Check(Tool('open_project', '{"path":' + JPath(Dpr) + '}') and (ActiveProject <> nil) and
    SameText(ActiveProject.FileName, Dpr), 'open_project');
  Check(Tool('open_project', '{"path":' + JPath(Dpr) + '}') and Has('open already'), 'open_project again');
end;
{ a backend's request (Body): every tool, with unique names, each of the type ToolType (''
  none) with an object schema in SchemaMember, and the IDE's state first in the history
  (HistoryMember); the checks' names end with Backend }
procedure TSelfTest.CheckRequest(const Body, Backend, ToolType, SchemaMember, HistoryMember: string);
var
  Req, T: TJson;
  Names: TStringList;
  I: Integer;
begin
  Req := TJson.Parse(Body);
  Names := TStringList.Create;
  try
    CheckD(Req.Arr('tools').Count = FTools.Count, 'every tool' + Backend, IntToStr(Req.Arr('tools').Count));
    for I := 0 to Req.Arr('tools').Count - 1 do
    begin
      T := Req.Arr('tools').Item(I);
      Names.Add(T.Str('name'));
      if ((ToolType <> '') and (T.Str('type') <> ToolType)) or (T.Obj(SchemaMember) = nil) or
        (T.Obj(SchemaMember).Str('type') <> 'object') then
        CheckD(False, 'tool schema' + Backend, T.ToJson);
    end;
    Names.Sorted := True;
    Names.Duplicates := dupIgnore;
    CheckD(Names.Count = FTools.Count, 'tool names unique' + Backend, Names.CommaText);
    CheckD(Contains(Req.Arr(HistoryMember).Item(0).Arr('content').Item(0).Str('text'), '<ide_context>'),
      'ide context in the request' + Backend, Req.Arr(HistoryMember).Item(0).ToJson);
  finally
    Names.Free;
    Req.Free;
  end;
end;

{ a whole turn: the scripted backend calls read_file, gets its result and answers }

{ a session's turn run to its end, the IDE's messages and the worker's calls handled meanwhile }
procedure WaitSession(S: TAiSession);
var
  Start: Cardinal;
begin
  Start := GetTickCount;
  while S.Busy and (GetTickCount - Start < 20000) do
  begin
    Application.ProcessMessages;
    CheckSynchronize;               // Delphi 6's takes no timeout (Delphi 7's does)
  end;
  S.DrainEvents;
end;

{ what needs no IDE: the regular expressions, the line diff, a chat as JSON, the checkpoints }
procedure TSelfTest.TestCore;
type
  TCase = record
    Pattern, Text: string;
    IgnoreCase, Match: Boolean;
  end;
const
  Cases: array[0..17] of TCase = (
    (Pattern: 'Form\d+'; Text: 'TForm1 = class'; IgnoreCase: False; Match: True),
    (Pattern: '^unit\s+\w+;$'; Text: 'unit Unit1;'; IgnoreCase: False; Match: True),
    (Pattern: '^unit'; Text: ' unit'; IgnoreCase: False; Match: False),
    (Pattern: '\bend\b'; Text: 'ending'; IgnoreCase: False; Match: False),
    (Pattern: '\bend\b'; Text: '  end;'; IgnoreCase: False; Match: True),
    (Pattern: 'colou?r'; Text: 'color'; IgnoreCase: False; Match: True),
    (Pattern: '(?:ab|cd){2}x'; Text: '--abcdx'; IgnoreCase: False; Match: True),
    (Pattern: '(?:ab|cd){2}x'; Text: 'abx'; IgnoreCase: False; Match: False),
    (Pattern: '[^a-z]'; Text: 'abc'; IgnoreCase: False; Match: False),
    (Pattern: '[A-Z]+'; Text: 'abc'; IgnoreCase: True; Match: True),
    (Pattern: '[A-Z]+'; Text: 'abc'; IgnoreCase: False; Match: False),
    (Pattern: 'a{2,3}b'; Text: 'xaab'; IgnoreCase: False; Match: True),
    (Pattern: '^a{2,3}b'; Text: 'ab'; IgnoreCase: False; Match: False),
    (Pattern: 'x*'; Text: ''; IgnoreCase: False; Match: True),
    (Pattern: '\.pas$'; Text: 'Unit1.pas'; IgnoreCase: False; Match: True),
    (Pattern: '(a*)*b'; Text: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaac'; IgnoreCase: False; Match: False),
    (Pattern: 'Begin|End'; Text: 'end;'; IgnoreCase: True; Match: True),
    (Pattern: '[\d_]x'; Text: 'a_x'; IgnoreCase: False; Match: True));
  Bad: array[0..4] of string = ('(abc', '[a-', 'a{3,1}', '\q', '*a');
var
  I, Removed, Added: Integer;
  Re: TAiRegex;
  Failed: string;
  L: TStringList;
  C, C2: TAiConversation;
  J: TJson;
  B: TAiBlock;
  P, P2: TAiCheckpoints;
begin
  Failed := '';
  for I := Low(Cases) to High(Cases) do
  begin
    Re := TAiRegex.Create(Cases[I].Pattern, Cases[I].IgnoreCase);
    try
      if Re.Matches(Cases[I].Text) <> Cases[I].Match then Failed := Failed + ' ' + Cases[I].Pattern;
    finally
      Re.Free;
    end;
  end;
  CheckD(Failed = '', 'regular expressions', Failed);
  Failed := '';
  for I := Low(Bad) to High(Bad) do
    try
      TAiRegex.Create(Bad[I], False).Free;
      Failed := Failed + ' ' + Bad[I];
    except
      on EAiRegexError do ;
    end;
  { nesting: refused before the parser's recursion runs out of stack; 50 groups still taken }
  for I := 0 to 1 do
    try
      if I = 0 then TAiRegex.Create(StringOfChar('(', 5000) + 'a' + StringOfChar(')', 5000), False).Free
      else TAiRegex.Create('a' + StringOfChar('*', 5000), False).Free;
      Failed := Failed + ' nesting ' + IntToStr(I);
    except
      on EAiRegexError do ;
    end;
  Re := TAiRegex.Create(StringOfChar('(', 50) + 'a' + StringOfChar(')', 50), False);
  try
    if not Re.Matches('xa') then Failed := Failed + ' 50 groups';
  finally
    Re.Free;
  end;
  CheckD(Failed = '', 'regular expressions refused', Failed);
  { the line diff }
  L := TStringList.Create;
  try
    DiffTexts('a'#13#10'b'#13#10'c'#13#10'd', 'a'#13#10'x'#13#10'c'#13#10'd'#13#10'e', -1, L, Removed, Added);
    CheckD((Removed = 1) and (Added = 2) and (L.Count = 6) and (Integer(L.Objects[1]) = DiffRemoved) and
      (Integer(L.Objects[2]) = DiffAdded), 'DiffTexts', L.Text);
    DiffTexts('1'#13#10'2'#13#10'3'#13#10'4'#13#10'5'#13#10'6'#13#10'7'#13#10'8'#13#10'9',
      '1'#13#10'2'#13#10'3'#13#10'4'#13#10'5'#13#10'6'#13#10'7'#13#10'8'#13#10'X', 1, L, Removed, Added);
    CheckD((L.Count = 4) and (L[0] = '...') and (L[1] = '8'), 'DiffTexts context', L.Text);
  finally
    L.Free;
  end;
  { a chat as JSON and back }
  C := TAiConversation.Create;
  C2 := TAiConversation.Create;
  try
    C.Add(TAiMessage.Create(arUser));
    C.Last.AddText('Active project: x').IsContext := True;
    C.Last.AddText('Hello');
    C.Add(TAiMessage.Create(arAssistant));
    C.Last.Usage.InputTokens := 123;
    C.Last.Usage.Cost := 0.25;
    C.Last.StopReason := asToolUse;
    B := C.Last.AddText('Reading.');
    B.Native := TJson.Parse('{"type":"text","text":"Reading.","x":[1,2.50]}');
    B.NativeOwner := 'Claude';
    B := TAiBlock.Create(abToolCall);
    B.Id := 'c1';
    B.Name := 'read_file';
    B.InputText := '{"path":"a.pas"}';
    B.Input := TJson.Parse(B.InputText);
    C.Last.Add(B);
    C.Add(TAiMessage.Create(arUser));
    C.Last.AddToolResult('c1', 'unit a;', False).Summary := 'lines 1-1 of 1';
    J := TJson.Parse(ConversationToJson(C).ToJson);
    try
      ConversationFromJson(J, C2);
    finally
      J.Free;
    end;
    CheckD((C2.Count = 3) and C2[0][0].IsContext and not C2[0][1].IsContext and (C2[0][1].Text = 'Hello') and
      (C2[1].Usage.InputTokens = 123) and (Abs(C2[1].Usage.Cost - 0.25) < 1E-9) and (C2[1].StopReason = asToolUse) and
      (C2[1][0].Native <> nil) and (C2[1][0].Native.ToJson = C[1][0].Native.ToJson) and
      (C2[1][0].NativeOwner = 'Claude') and (C2[1][1].Kind = abToolCall) and (C2[1][1].Input.Str('path') = 'a.pas') and
      (C2[2][0].Summary = 'lines 1-1 of 1') and (C2[2][0].Id = 'c1'), 'a chat as JSON', ConversationToJson(C2).ToJson);
  finally
    C2.Free;
    C.Free;
  end;
  { the checkpoints }
  P := TAiCheckpoints.Create;
  P2 := TAiCheckpoints.Create;
  L := TStringList.Create;
  try
    P.BeginTurn('first');
    P.FileBefore('a.pas', True, 'x');
    P.FileBefore('a.pas', True, 'not kept');
    P.FileAfter('a.pas', True, 'y');
    P.BeginTurn('second'#10'line');
    P.FileBefore('b.pas', False, '');
    P.FileAfter('b.pas', True, 'new');
    P.FileBefore('c.pas', True, 'same');
    P.FileAfter('c.pas', True, 'same');
    P.FileBefore('a.pas', True, 'y');
    P.FileAfter('a.pas', True, 'z');
    P.AddOther('form_set_property', 'Set Caption');
    P.FilesFrom(1, L);
    CheckD((L.Count = 2) and (L[0] = 'a.pas') and (L[1] = 'b.pas'), 'checkpoints: the files', L.Text);
    CheckD((P.FirstFrom(1, 'a.pas').Before = 'x') and (P.LastFrom(1, 'a.pas').After = 'z') and
      (P.FirstFrom(2, 'a.pas').Before = 'y') and (P.TurnLabel(2) = 'second ...'), 'checkpoints: before and after', '');
    J := TJson.NewObject;
    try
      P.WriteTo(J);
      P2.ReadFrom(J);
    finally
      J.Free;
    end;
    CheckD((P2.Count = P.Count) and (P2.Turn = 2) and (P2.FirstFrom(2, 'b.pas') <> nil) and
      not P2.FirstFrom(2, 'b.pas').Existed, 'checkpoints as JSON', '');
    P.Forget(2, 'a.pas');
    CheckD((P.FirstFrom(1, 'a.pas') <> nil) and (P.LastFrom(1, 'a.pas').After = 'y'), 'checkpoints: a file put back', '');
  finally
    L.Free;
    P2.Free;
    P.Free;
  end;
end;

{ an edit allowed for all edits of the chat with the user's own text, kept by the checkpoints and
  put back as it was }
procedure TSelfTest.TestChanges;
var
  S: TAiSession;
  B: TScriptBackend;
  Ap: TYesApprover;
  Unit1, Text, Problem: string;
  C: TAiCheckpoint;
  E: IOTASourceEditor;
begin
  Unit1 := FDir + 'Unit1.pas';
  B := TScriptBackend.Create(nil);
  B.Mode := 1;
  Ap := TYesApprover.Create;
  Ap.Answer := aaAllowAll;
  Ap.EditTo := '// AI harness self-test (by the user)';
  S := TAiSession.Create(B, NewTools, SystemPrompt(IdeName));
  try
    S.Approver := Ap;
    S.Files := NewTextAccess;
    S.Send('Mark the unit.', IdeContext);
    WaitSession(S);
    CheckD(S.LastResult = atrDone, 'edit session done', IntToStr(Ord(S.LastResult)));
    CheckD((Ap.Asked = 1) and (Ap.LastKind = akEdit) and (S.Allowed = [akEdit]), 'allowed: all edits',
      IntToStr(Ap.Asked));
    E := FindSourceEditor(Unit1);
    if E <> nil then Text := EditorText(E) else Text := '';
    CheckD(Contains(Text, '(by the user)') and not Contains(Text, '(by the assistant)'), 'the user''s own text',
      Text);
    if S.Conversation.Count >= 3 then
      CheckD(Contains(S.Conversation[2][0].Text, 'the user changed your proposed new_text'),
        'the model told of the user''s text', S.Conversation[2][0].Text);
    C := S.Checkpoints.FirstFrom(1, Unit1);
    CheckD((S.Checkpoints.Count = 1) and (C <> nil) and C.Existed and Contains(C.Before, '// AI harness self-test') and
      not Contains(C.Before, '(by the user)') and Contains(C.After, '(by the user)'), 'the checkpoint of the edit', '');
    if C <> nil then
    begin
      CheckD(PutBackFile(Unit1, C, Problem), 'PutBackFile', Problem);
      if E <> nil then Text := EditorText(E);
      CheckD(Contains(Text, '// AI harness self-test') and not Contains(Text, '(by the user)'), 'the file put back',
        Text);
    end;
  finally
    S.Free;
    Ap.Free;
  end;
end;

{ a result far larger than the round's share of the context window: cut, with the note }
procedure TSelfTest.TestCap;
var
  S: TAiSession;
  B: TScriptBackend;
  T: TAiToolList;
  R: TAiBlock;
begin
  B := TScriptBackend.Create(nil);
  B.Mode := 2;
  T := NewTools;
  T.Add(TBigTool.Create);
  S := TAiSession.Create(B, T, SystemPrompt(IdeName));
  try
    S.Send('Get the big result.', '');
    WaitSession(S);
    CheckD(S.LastResult = atrDone, 'cap session done', IntToStr(Ord(S.LastResult)));
    if (S.Conversation.Count >= 3) and (S.Conversation[2].Count = 1) then
    begin
      R := S.Conversation[2][0];
      CheckD((Length(R.Text) < 100000) and Contains(R.Text, 'The result was cut here') and
        (R.Summary = 'big (cut)'), 'a large result cut', Format('%d bytes, %s', [Length(R.Text), R.Summary]));
    end
    else
      CheckD(False, 'a large result cut', IntToStr(S.Conversation.Count));
  finally
    S.Free;
  end;
end;

{ the IDE's local menus, the files @ names, the slash commands, and what Ask mode and the check after a turn ask
  of the real tools }
procedure TSelfTest.TestEntryPoints;
var
  I, Menus_, Sub, Msgs: Integer;
  M: TComponent;
  Notes: TStringList;
  L: TObjectList;
  S, Note: string;
  T: TAiTool;
  Input: TJson;
  Res: TAiToolResult;
  Ctx: TDirectContext;

  function ReadsOnly(const Name, Json: string): Boolean;
  var
    J: TJson;
  begin
    J := TJson.Parse(Json);
    try
      Result := FTools.Find(Name).ReadsOnly(J);
    finally
      J.Free;
    end;
  end;

  function ChangesCode(const Name, Json: string): Boolean;
  var
    J: TJson;
  begin
    J := TJson.Parse(Json);
    try
      Result := FTools.Find(Name).ChangesCode(J);
    finally
      J.Free;
    end;
  end;

begin
  { the AI Assistant submenu in every edit window's local menu; Fix with AI Assistant in the Messages view's,
    where the IDE made it (Delphi 7 makes its view when it is first shown) }
  Menus_ := 0;
  Sub := 0;
  Msgs := 0;
  for I := 0 to Screen.FormCount - 1 do
  begin
    M := Screen.Forms[I].FindComponent('EditorLocalMenu');
    if M is TPopupMenu then
    begin
      Inc(Menus_);
      if (M.FindComponent('AiEditorMenu') is TMenuItem) and (TMenuItem(M.FindComponent('AiEditorMenu')).Count = 7) then
        Inc(Sub);
    end;
    M := Screen.Forms[I].FindComponent('MsgViewPopupMenu');
    if M = nil then M := Screen.Forms[I].FindComponent('MsgPopup');
    if (M is TPopupMenu) and (M.FindComponent('AiMessagesMenu0') is TMenuItem) then Inc(Msgs);
  end;
  CheckD((Menus_ > 0) and (Sub = Menus_), 'the editor''s AI Assistant submenu', Format('%d of %d', [Sub, Menus_]));
  if Pos('D6 Studio', IdeName) > 0 then CheckD(Msgs = 1, 'Fix with AI Assistant in the Messages view', IntToStr(Msgs))
  else Say(Format('the Messages view''s menus with Fix with AI Assistant: %d', [Msgs]));

  { @ names: a project file by its name, punctuation after it no part of it; another by a path; an unknown
    name nothing }
  Notes := TStringList.Create;
  try
    S := MentionContext('Look at @Unit1.pas, then at @' + FDir + 'Project1.dpr and @NoSuch.pas.', Notes);
    CheckD(Contains(S, '<file mentioned="@Unit1.pas,">') and Contains(S, 'unit Unit1;') and
      Contains(S, 'program Project1;') and (Notes.Count = 2) and Contains(Notes[0], 'Attached: Unit1.pas'),
      'files named with @ attached', S + ' | ' + Notes.Text);
    Notes.Clear;
    CheckD((MentionContext('mail me@Unit1.pas', Notes) = '') and (Notes.Count = 0), '@ inside a word names nothing',
      Notes.Text);
    { a path with a space: quoted }
    ForceDirectories(FDir + 'with space');
    Notes.Text := 'a note of the test';
    Notes.SaveToFile(FDir + 'with space\note.txt');
    Notes.Clear;
    S := MentionContext('See @' + MentionWord(FDir + 'with space\note.txt') + ' now.', Notes);
    CheckD(Contains(S, 'a note of the test') and (Notes.Count = 1) and
      (MentionWord('a b.txt') = '"a b.txt"') and (MentionWord('ab.txt') = 'ab.txt'), 'a quoted @ path with a space',
      S + ' | ' + Notes.Text);
  finally
    Notes.Free;
  end;

  { a built-in slash command's prompt, with its arguments }
  L := TObjectList.Create(True);
  try
    ListCommands(FDir + 'Project1.dpr', L);
    S := CommandContext(L, '/explain the loop', Note);
    CheckD(Contains(S, '<command name="explain" source="built in">') and Contains(S, 'the loop') and
      Contains(Note, '/explain'), 'a slash command''s prompt', S);
    CheckD(CommandContext(L, 'no command', Note) = '', 'no slash command', Note);
  finally
    L.Free;
  end;

  { Ask mode runs what reads; the check after a turn follows what changes code and what compiles it }
  if FTools = nil then FTools := NewTools;
  CheckD(ReadsOnly('read_file', '{}') and ReadsOnly('compile_project', '{}') and ReadsOnly('debug_state', '{}') and
    ReadsOnly('debug_breakpoint', '{"action":"list"}') and ReadsOnly('debug_control', '{"action":"pause"}') and
    ReadsOnly('debug_evaluate', '{"expression":"X"}'), 'Ask mode: the tools that read', '');
  CheckD(not ReadsOnly('edit_file', '{}') and not ReadsOnly('build_project', '{}') and not ReadsOnly('save_files', '{}') and
    not ReadsOnly('debug_breakpoint', '{"action":"add"}') and not ReadsOnly('debug_control', '{"action":"continue"}') and
    not ReadsOnly('debug_evaluate', '{"expression":"X","allow_side_effects":true}') and
    not ReadsOnly('form_set_property', '{}') and not ReadsOnly('new_project', '{}'), 'Ask mode: the tools that change', '');
  CheckD(ChangesCode('edit_file', '{}') and ChangesCode('form_set_property', '{}') and ChangesCode('set_project_option', '{}') and
    ChangesCode('delete_file', '{}') and not ChangesCode('save_files', '{}') and not ChangesCode('close_project', '{}') and
    not ChangesCode('read_file', '{}'), 'the check: the tools that change code', '');
  CheckD(FTools.Find('compile_project').ChecksCode and FTools.Find('build_project').ChecksCode and
    FTools.Find('run_program').ChecksCode and not FTools.Find('debug_control').ChecksCode, 'the check: the tools that compile', '');
  { the real compile tells a project that compiles from one that does not }
  T := FTools.Find('compile_project');
  Input := TJson.Parse('{"show_in_ide":false}');
  Res := TAiToolResult.Create;
  Ctx := TDirectContext.Create;
  try
    T.Execute(Ctx, Input, Res);
    CheckD(not Res.IsError and not Res.Problems, 'compile_project: no problems', Res.Text);
  finally
    Ctx.Free;
    Res.Free;
    Input.Free;
  end;
end;

procedure TUndoContext.AddUndo(const ToolName: string; Input: TJson);
begin
  UndoTool := ToolName;
  UndoInput := Input.ToJson;
end;

function TSelfTest.UndoableTool(const Name, InputJson: string; out UndoTool, UndoInput: string): Boolean;
var
  Ctx: TUndoContext;
begin
  Ctx := TUndoContext.Create;
  try
    Result := FTools.RunDirect(Name, InputJson, Ctx, FText);
    UndoTool := Ctx.UndoTool;
    UndoInput := Ctx.UndoInput;
  finally
    Ctx.Free;
  end;
end;

function TSelfTest.RunUndo(const UndoTool, UndoInput: string): Boolean;
var
  Ctx: TDirectContext;
begin
  Ctx := TDirectContext.Create;
  try
    Result := FTools.RunDirect(UndoTool, UndoInput, Ctx, FText);
  finally
    Ctx.Free;
  end;
end;

{ event handlers made through the designer; each change of a form or an option undone by the call it gives, as
  Changes does; the form's picture }
{ the component Name of FileName's form, as the designer has it (nil: none) }
function FormComponent(const FileName, Name: string): TComponent;
var
  M: IOTAModule;
  FE: IOTAFormEditor;
  C: IOTAComponent;
begin
  Result := nil;
  M := FindModuleOf(FileName);
  if M = nil then Exit;
  FE := FormEditorOf(M);
  if FE = nil then Exit;
  C := FE.FindComponent(Name);
  if C <> nil then Result := TComponent(C.GetComponentHandle);
end;

procedure TSelfTest.TestFormChanges;
var
  UT, UI, Unit1: string;
  E: IOTASourceEditor;
  T: TAiTool;
  Input: TJson;
  Res: TAiToolResult;
  Ctx: TDirectContext;
  Png, Problem: string;
  Comp: TComponent;
  Pic: TFileStream;
  Image: TAiImage;
begin
  if FTools = nil then FTools := NewTools;
  Unit1 := FDir + 'Unit1.pas';
  { a new handler: the method made in the unit }
  Check(UndoableTool('form_set_property', '{"path":"Unit1.pas","component":"Button1","property":"OnClick",' +
    '"value":"Button1Click"}', UT, UI) and Has('a new method'), 'an event handler made');
  E := FindSourceEditor(Unit1);
  CheckD((E <> nil) and Contains(EditorText(E), 'procedure TForm1.Button1Click(Sender: TObject);'),
    'the handler in the unit', '');
  Check(Tool('form_get_properties', '{"path":"Unit1.pas","component":"Button1","filter":"OnClick"}') and
    Has('Button1Click'), 'the handler assigned');
  CheckD((UT = 'form_set_property') and Contains(UI, '"value":""'), 'the handler''s undo: none', UT + ' ' + UI);
  Check(RunUndo(UT, UI) and Tool('form_get_properties', '{"path":"Unit1.pas","component":"Button1","filter":' +
    '"OnClick"}') and not Has('Button1Click'), 'the handler taken away again');
  Check(Tool('form_set_property', '{"path":"Unit1.pas","component":"Button1","property":"OnClick","value":' +
    '"Button1Click"}') and not Has('a new method'), 'an existing method assigned');
  Check(not Tool('form_set_property', '{"path":"Unit1.pas","component":"Button1","property":"OnClick","value":' +
    '"not a name"}') and Has('not a method name'), 'a handler''s name checked');
  { a property put back }
  Check(UndoableTool('form_set_property', '{"path":"Unit1.pas","component":"Button1","property":"Caption",' +
    '"value":"Undo me"}', UT, UI) and RunUndo(UT, UI) and Tool('form_get_properties', '{"path":"Unit1.pas",' +
    '"component":"Button1","filter":"Caption"}') and not Has('Undo me'), 'a property put back');
  { a component added, deleted again }
  Check(UndoableTool('form_add_component', '{"path":"Unit1.pas","class_name":"TLabel","name":"Label7"}', UT, UI) and
    (UT = 'form_delete_component') and RunUndo(UT, UI) and Tool('form_list_components', '{"path":"Unit1.pas"}') and
    not Has('Label7'), 'a component added taken away');
  { a component deleted, made again with its handler }
  Check(UndoableTool('form_delete_component', '{"path":"Unit1.pas","component":"Button1"}', UT, UI) and
    (UT = 'form_restore_component'), 'a deleted component''s undo');
  Check(Tool('form_list_components', '{"path":"Unit1.pas"}') and not Has('Button1'), 'the component deleted');
  Check(RunUndo(UT, UI) and Tool('form_list_components', '{"path":"Unit1.pas"}') and Has('Button1: TButton'),
    'the component made again');
  Check(Tool('form_get_properties', '{"path":"Unit1.pas","component":"Button1","filter":"OnClick"}') and
    Has('Button1Click'), 'its handler set again');
  Check(Tool('compile_project', '{}') and Has('successfully'), 'the form compiles after it');
  { a project option put back }
  Check(UndoableTool('set_project_option', '{"name":"Defines","value":"AITEST_UNDO"}', UT, UI) and RunUndo(UT, UI) and
    Tool('get_settings', '{"names":["Defines"]}') and not Has('AITEST_UNDO'), 'a project option put back');
  CheckD(Contains(UI, '"value":""'), 'an empty option put back empty', UI);
  { a list's text put back as it was, a backslash-n in a line kept }
  Check(Tool('form_add_component', '{"path":"Unit1.pas","class_name":"TMemo","name":"Memo7"}') and
    RunUndo('form_set_property', '{"path":"Unit1.pas","component":"Memo7","property":"Lines","value":"C:\\new\\data",' +
    '"raw":true}'), 'a memo with a backslash-n in its line (raw: only the undoing call''s)');
  Check(UndoableTool('form_set_property', '{"path":"Unit1.pas","component":"Memo7","property":"Lines","value":"other"}',
    UT, UI) and Contains(UI, '"raw":true') and RunUndo(UT, UI), 'its lines changed and put back');
  Comp := FormComponent(Unit1, 'Memo7');
  CheckD((Comp is TMemo) and (TMemo(Comp).Lines.Count = 1) and (TMemo(Comp).Lines[0] = 'C:\new\data'),
    'the line as it was', '');
  Check(Tool('form_delete_component', '{"path":"Unit1.pas","component":"Memo7"}'), 'the memo deleted');
  { a deleted control's references and the handlers of what it held made again }
  { the label first: Delphi 7's IDE puts a new component into the container chosen last }
  Check(Tool('form_add_component', '{"path":"Unit1.pas","class_name":"TLabel","name":"Label8"}') and
    Tool('form_add_component', '{"path":"Unit1.pas","class_name":"TPanel","name":"Panel7"}') and
    Tool('form_add_component', '{"path":"Unit1.pas","class_name":"TButton","name":"Button7","parent":"Panel7"}') and
    Tool('form_set_property', '{"path":"Unit1.pas","component":"Button7","property":"OnClick","value":"Button1Click"}') and
    Tool('form_set_property', '{"path":"Unit1.pas","component":"Label8","property":"FocusControl","value":"Panel7"}'),
    'a panel with a button, a label that refers to it');
  Check(UndoableTool('form_delete_component', '{"path":"Unit1.pas","component":"Panel7"}', UT, UI), 'the panel deleted');
  CheckD(Contains(UI, 'Button7.OnClick=Button1Click') and Contains(UI, 'Label8.FocusControl=Panel7'),
    'the panel''s undo: its button''s handler, the label''s reference', UI);
  Check(RunUndo(UT, UI) and Tool('form_get_properties', '{"path":"Unit1.pas","component":"Button7","filter":"OnClick"}') and
    Has('Button1Click') and Tool('form_get_properties', '{"path":"Unit1.pas","component":"Label8","filter":' +
    '"FocusControl"}') and Has('Panel7'), 'the panel made again: the handler and the reference set again');
  Check(Tool('form_delete_component', '{"path":"Unit1.pas","component":"Label8"}') and
    Tool('form_delete_component', '{"path":"Unit1.pas","component":"Panel7"}'), 'the test''s components deleted');
  { the form's picture: a PNG }
  T := FTools.Find('form_screenshot');
  Input := TJson.Parse('{"path":"Unit1.pas"}');
  Res := TAiToolResult.Create;
  Ctx := TDirectContext.Create;
  try
    T.Execute(Ctx, Input, Res);
    Png := Base64Decode(Res.ImageData);
    CheckD(not Res.IsError and (Res.ImageMime = 'image/png') and (Copy(Png, 1, 4) = #137'PNG') and
      Contains(Res.Text, 'Form1'), 'the form''s picture', Res.Text);
  finally
    Ctx.Free;
    Res.Free;
    Input.Free;
  end;
  { a PNG named .jpg goes as what its bytes are }
  Pic := TFileStream.Create(FDir + 'shot.jpg', fmCreate);
  try
    if Png <> '' then Pic.WriteBuffer(Png[1], Length(Png));
  finally
    Pic.Free;
  end;
  CheckD(FileImage(FDir + 'shot.jpg', Image, Problem) and (Image.Mime = 'image/png'), 'a picture''s type from its bytes',
    Image.Mime + ' ' + Problem);
end;

{ the git tools on a repository made in the scratch project's folder (skipped without git.exe) }
procedure TSelfTest.TestGitTools;
var
  Exe: WideString;
  Dir, Output, Errors: string;
begin
  Exe := KitFindGitExe('');
  if Exe = '' then
  begin
    Say('git.exe not found: the git tools not checked');
    Exit;
  end;
  if FTools = nil then FTools := NewTools;
  Dir := IdeToUtf8(ExcludeTrailingPathDelimiter(FDir));
  KitRunGit(Exe, Dir, ['init', '-q'], Output, Errors, 30000, nil);
  KitRunGit(Exe, Dir, ['add', '.'], Output, Errors, 30000, nil);
  CheckD(KitRunGit(Exe, Dir, ['-c', 'user.name=AI Test', '-c', 'user.email=ai@test.invalid', 'commit', '-q', '-m',
    'First commit'], Output, Errors, 30000, nil) = 0, 'a scratch repository', Errors);
  Check(Tool('git_status', '{}') and Has('## '), 'git_status');
  Check(Tool('git_log', '{}') and Has('First commit'), 'git_log');
  Check(Tool('git_log', '{"path":"Unit1.pas","max_count":5}') and Has('First commit'), 'git_log of a file');
  Check(Tool('git_diff', '{"commit":"HEAD","stat":true}') and Has('Unit1.pas'), 'git_diff of a commit');
  Check(not Tool('git_log', '{"revision":"--all"}') and Has('may not begin'), 'git: no options from the model');
end;

{ the line (1-based) of Text that holds Sub; 0 none }
function LineHolding(const Text, Sub: string): Integer;
var
  L: TStringList;
  I: Integer;
begin
  Result := 0;
  L := TStringList.Create;
  try
    L.Text := Text;
    for I := 0 to L.Count - 1 do
      if Pos(Sub, L[I]) > 0 then
      begin
        Result := I + 1;
        Exit;
      end;
  finally
    L.Free;
  end;
end;

{ D6 Studio's own tools (code insight, Error Insight, Rename, the Test Explorer); none in Delphi 7's IDE }
procedure TSelfTest.TestStudioTools;
var
  S: IKitStudioServices;
  E: IOTASourceEditor;
  Line: Integer;
  Place: string;
begin
  if FTools = nil then FTools := NewTools;
  if not StudioServices(S) then
  begin
    CheckD((FTools.Find('find_declaration') = nil) and (FTools.Find('run_tests') = nil),
      'no D6 Studio tools in this IDE', '');
    Exit;
  end;
  E := FindSourceEditor(FDir + 'Unit1.pas');
  if E = nil then E := OpenSourceEditor(FDir + 'Unit1.pas');
  Line := 0;
  if E <> nil then Line := LineHolding(EditorText(E), 'Form1: TForm1;');
  CheckD(Line > 0, 'the line of Form1', '');
  if Line = 0 then Exit;
  Place := Format('"path":"Unit1.pas","line":%d,"name":"TForm1"', [Line]);
  Check(Tool('find_declaration', '{' + Place + '}') and Has('Declared at Unit1.pas(') and Has('TForm1'),
    'find_declaration');
  Check(not Tool('find_declaration', '{"path":"Unit1.pas","line":1,"name":"NoSuchName"}') and Has('has no name'),
    'find_declaration: no such name on the line');
  Check(Tool('find_references', '{' + Place + '}') and Has('[declaration]') and Has('places'), 'find_references');
  Check(Tool('get_diagnostics', '{"path":"Unit1.pas"}') and Has('Unit1.pas'), 'get_diagnostics');
  Check(not Tool('get_diagnostics', '{"path":"Unit1.dfm"}') and Has('no unit, program or package'),
    'get_diagnostics: a form file');
  Check(not Tool('get_diagnostics', '{"path":"Unit1.inc"}') and Has('no unit, program or package'),
    'get_diagnostics: an include file');
  Check(not Tool('rename_symbol', '{' + Place + ',"new_name":"not a name"}'), 'rename_symbol: a bad name refused');
  Check(Tool('rename_symbol', '{' + Place + ',"new_name":"TMainForm"}') and Has('Refactorings view'),
    'rename_symbol: shown in the Refactorings view');
  CheckD(Contains(EditorText(E), 'TForm1 = class'), 'rename_symbol changes nothing itself', '');
  Check(not Tool('run_tests', '{}') and Has('no DUnit tests'), 'run_tests: a project without tests');
  { the scratch DUnit project (run.ps1): one test passes, one fails }
  Place := FDir + 'tests\TestProject1.dpr';
  if not FileExists(Place) then
  begin
    Say('no DUnit test project: run_tests not run');
    Exit;
  end;
  Check(Tool('open_project', '{"path":' + JPath(Place) + ',"add_to_group":true}'), 'the test project in the group');
  Check(Tool('run_tests', '{"project":' + JPath(Place) + '}') and Has('2 tests: 1 passed, 1 failed') and
    Has('passed ') and Has('TTestSample.TestPass') and Has('failed ') and Has('TTestSample.TestFail'),
    'run_tests: the results');
  Check(Tool('run_tests', '{"project":' + JPath(Place) + ',"test":"TTestSample.TestPass"}') and
    Has('1 tests: 1 passed, 0 failed'), 'run_tests: one test');
  Check(Tool('run_tests', '{"project":' + JPath(Place) + ',"test":"TestUnit1.TTestSample.TestPass"}') and
    Has('1 tests: 1 passed, 0 failed'), 'run_tests: one test by the name the results give');
  Check(Tool('run_tests', '{"project":' + JPath(Place) + ',"test":"TTestSample"}') and
    Has('2 tests: 1 passed, 1 failed') and not Has('not run'), 'run_tests: a class');
end;

procedure TSelfTest.TestSession;
var
  S: TAiSession;
  B: TScriptBackend;
  Ap: TYesApprover;
  R: TAiMessage;
begin
  B := TScriptBackend.Create(nil);
  Ap := TYesApprover.Create;
  S := TAiSession.Create(B, NewTools, SystemPrompt(IdeName));
  try
    S.Approver := Ap;
    S.Send('What does Unit1 declare?', IdeContext);
    WaitSession(S);
    CheckD(not S.Busy, 'session ended', '');
    CheckD(S.LastResult = atrDone, 'session done', IntToStr(Ord(S.LastResult)));
    CheckD(S.Conversation.Count = 4, 'session conversation', IntToStr(S.Conversation.Count));
    if S.Conversation.Count >= 3 then
    begin
      R := S.Conversation[2];
      if R.Count = 1 then
        CheckD((R[0].Kind = abToolResult) and not R[0].IsError and Contains(R[0].Text, 'unit Unit1;'),
          'session tool result', R[0].Text)
      else
        CheckD(False, 'session tool result', Format('%d blocks', [R.Count]));
    end;
    CheckD(B.Calls = 2, 'session backend calls', IntToStr(B.Calls));
    CheckD(S.TotalUsage.InputTokens = 200, 'session usage', IntToStr(S.TotalUsage.InputTokens));
  finally
    S.Free;
    Ap.Free;
  end;
end;

initialization
finalization
  FreeAndNil(Test);
end.