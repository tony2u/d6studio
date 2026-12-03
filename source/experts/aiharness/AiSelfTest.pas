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
  with a scripted backend (no network): a tool call, its result, the answer. Each check writes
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
  Windows, Messages, SysUtils, Classes, Forms, ExtCtrls, ToolsAPI, AiJson, AiText, AiCore, AiAgent, AiClaude,
  AiOpenAI, AiIde, AiHost, AiPrompt, AiApproveDlg, AiSettingsDlg, AiChatWin;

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
  protected
    procedure Run; override;
    procedure PrepareForPictures; override;
    procedure ShowDialogs; override;
  public
    destructor Destroy; override;
  end;

  TDirectContext = class(TAiToolContext)
  public
    procedure RunInMainThread(Method: TThreadMethod); override;
    function Cancelled: Boolean; override;
    procedure Status(const Utf8: string); override;
  end;

  TScriptBackend = class(TAiBackend)
  public
    Calls: Integer;
    class function Id: string; override;
    class function DisplayName: string; override;
    function Send(Conversation: TAiConversation; const System: string; Tools: TAiToolList;
      Events: TAiBackendEvents): TAiMessage; override;
    procedure Cancel; override;
    procedure ResetCancel; override;
  end;

  TYesApprover = class(TAiApprover)
  public
    Asked: Integer;
    function Approve(Tool: TAiTool; Change: TAiChangePreview; out Reason: string): TAiApproval; override;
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

procedure TDirectContext.RunInMainThread(Method: TThreadMethod);
begin
  Method;
end;

{ asked while a tool waits (dcc32, the debugger): the IDE goes on meanwhile, as it does while the worker
  thread waits }
function TDirectContext.Cancelled: Boolean;
begin
  Application.ProcessMessages;
  Result := False;
end;

procedure TDirectContext.Status(const Utf8: string);
begin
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
  if Calls = 1 then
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

function TYesApprover.Approve(Tool: TAiTool; Change: TAiChangePreview; out Reason: string): TAiApproval;
begin
  Inc(Asked);
  Reason := '';
  Result := aaAllow;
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
  TestTools;
  TestBuildAndDebug;
  TestProjectTools;
  TestSession;
end;

{ the assistant's window, whose picture the test takes with the dialogs' }
procedure TSelfTest.PrepareForPictures;
begin
  ShowChatWindow;
end;

{ the change approval, with a change of the scratch project's unit, and Settings }
procedure TSelfTest.ShowDialogs;
var
  Change: TAiChangePreview;
  Reason: string;
  EditList: Boolean;
begin
  Change := TAiChangePreview.Create;
  try
    Change.Title := 'Edit Unit1.pas, lines 27-29';
    Change.FileName := FDir + 'Unit1.pas';
    Change.Before := 'procedure TForm1.FormCreate(Sender: TObject);'#13#10'begin'#13#10'end;';
    Change.After := 'procedure TForm1.FormCreate(Sender: TObject);'#13#10'begin'#13#10 +
      '  Caption := ''Hello'';'#13#10'end;';
    if FTools = nil then FTools := NewTools;
    TAiApproveDialog.Execute(FTools.Find('edit_file'), Change, Reason);
  finally
    Change.Free;
  end;
  TAiSettingsDialog.Execute(HarnessSettings, EditList);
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
  Check(Tool('list_folder', '{}') and Has('Unit1.dfm'), 'list_folder');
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
procedure TSelfTest.TestSession;
var
  S: TAiSession;
  B: TScriptBackend;
  Ap: TYesApprover;
  Start: Cardinal;
  R: TAiMessage;
begin
  B := TScriptBackend.Create(nil);
  Ap := TYesApprover.Create;
  S := TAiSession.Create(B, NewTools, SystemPrompt(IdeName));
  try
    S.Approver := Ap;
    S.Send('What does Unit1 declare?', IdeContext);
    Start := GetTickCount;
    while S.Busy and (GetTickCount - Start < 20000) do
    begin
      Application.ProcessMessages;
      CheckSynchronize;
    end;
    S.DrainEvents;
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