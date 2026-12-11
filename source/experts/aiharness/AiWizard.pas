{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiWizard;

{ The AI harness as an IDE expert (a design-time package; install AiHarness.bpl with Component |
  Install Packages). It adds View | AI Assistant, after Window List (Delphi 6's item
  ViewWindowListItem in ViewsMenu, found by name as experts find their places), its action with the
  window's image added to the IDE's image list (ChatWindowImage) - also a button at the end of the
  standard tool bar, after a separator (the kit's TKitToolButtons) -, and the dockable
  window of TAiChatWindow, registered with the IDE's desktop. The code editor's local menu gets an AI
  Assistant submenu (the kit's TKitLocalMenu, in every edit window): Explain, Fix, Review, Document and Write
  Tests send the built-in slash commands (AiCommands) for the selection or the routine at the cursor, Ask
  About the Selection shows the window, Ask About the Exception - also at the Run menu's end, after a separator -
  sends the command exception while the debugger holds the program stopped; the Messages view's menu (Delphi 6's MsgViewPopupMenu, D6 Studio's
  MsgPopup) gets Fix with AI Assistant, the command fix-errors. In D6 Studio the harness also completes code inline
  in the editor while its settings ask for it (AiInline). With the environment variable
  AIHARNESS_SELFTEST_LOG set it also adds Tools | AI Harness Self-Test (AiSelfTest), and with
  AIHARNESS_SELFTEST_START set too it starts the self-test by itself once the IDE's main window has
  been shown for a while - in Delphi 6's and RAD Studio's IDEs, whose menus a script cannot reach. Removing the
  package takes all of it away (the destructor). }

interface

procedure Register;

implementation

uses
  Windows, SysUtils, Classes, Menus, ActnList, ExtCtrls, Forms, ToolsAPI, AiUI, AiIde, AiChatWin, AiHost, AiCommands,
  AiDebugTools, AiInline, AiSelfTest;

const
  ActionCategory = 'AI Harness';

type
  TAiExpert = class(TNotifierObject, IOTAWizard)
  private
    FShowAction: TAction;
    FShowItem: TMenuItem;
    FToolButtons: TKitToolButtons;  // AI Assistant's button at the end of the standard tool bar
    FTestAction: TAction;
    FTestItem: TMenuItem;
    FRunSeparator: TMenuItem;   // the Run menu's Ask AI Assistant About the Exception, after a separator
    FRunItem: TMenuItem;
    FActions: TList;            // the actions of the local menus
    FEditorMenu: TKitLocalMenu;
    FMessagesMenu: TKitLocalMenu;
    FStarter: TKitStarter;      // the self-test started by itself (AIHARNESS_SELFTEST_START)
    function NewAction(const ACaption, AName: string; Handler: TNotifyEvent): TAction;
    function MenuAction(const ACaption, AName: string; Handler, Update: TNotifyEvent): TAction;
    procedure EditorUpdate(Sender: TObject);
    procedure ProjectUpdate(Sender: TObject);
    procedure StoppedUpdate(Sender: TObject);
    procedure AskAboutException(Sender: TObject);
    procedure ExplainCode(Sender: TObject);
    procedure FixCode(Sender: TObject);
    procedure ReviewCode(Sender: TObject);
    procedure DocumentCode(Sender: TObject);
    procedure WriteTests(Sender: TObject);
    procedure FixErrors(Sender: TObject);
    procedure ShowWindow(Sender: TObject);
    procedure SelfTest(Sender: TObject);
  public
    constructor Create;
    destructor Destroy; override;
    function GetIDString: string;
    function GetName: string;
    function GetState: TWizardState;
    procedure Execute;
  end;

constructor TAiExpert.Create;
var
  NTA: INTAServices;
  After, Parent: TMenuItem;
begin
  inherited Create;
  NTA := BorlandIDEServices as INTAServices;
  RegisterChatWindow;
  FShowAction := NewAction('AI &Assistant', 'AiHarnessShowCommand', ShowWindow);
  FShowAction.ImageIndex := ChatWindowImage;
  FShowItem := TMenuItem.Create(nil);
  FShowItem.Name := 'AiHarnessShowItem';
  FShowItem.Action := FShowAction;
  After := KitFindMenuItem(NTA.MainMenu.Items, 'ViewWindowListItem');
  if After <> nil then After.Parent.Insert(After.MenuIndex + 1, FShowItem)
  else
  begin
    Parent := KitFindMenuItem(NTA.MainMenu.Items, 'ViewsMenu');
    if Parent <> nil then Parent.Add(FShowItem)
    else NTA.MainMenu.Items.Add(FShowItem);
  end;
  FToolButtons := TKitToolButtons.Create([FShowAction]);
  FActions := TList.Create;
  FEditorMenu := TKitLocalMenu.Create(['EditorLocalMenu'], 'AiEditorMenu', 'AI &Assistant', ChatWindowImage);
  FEditorMenu.Add(MenuAction('&Explain', 'AiExplainCommand', ExplainCode, EditorUpdate));
  FEditorMenu.Add(MenuAction('&Fix', 'AiFixCommand', FixCode, EditorUpdate));
  FEditorMenu.Add(MenuAction('&Review', 'AiReviewCommand', ReviewCode, EditorUpdate));
  FEditorMenu.Add(MenuAction('&Document', 'AiDocumentCommand', DocumentCode, EditorUpdate));
  FEditorMenu.Add(MenuAction('Write &Tests', 'AiTestsCommand', WriteTests, EditorUpdate));
  FEditorMenu.Add(nil);
  FEditorMenu.Add(MenuAction('&Ask About the Selection', 'AiAskCommand', ShowWindow, nil));
  FEditorMenu.Add(MenuAction('Ask About the E&xception', 'AiExceptionCommand', AskAboutException, StoppedUpdate));
  FEditorMenu.Install;
  Parent := KitFindMenuItem(NTA.MainMenu.Items, 'RunMenu');
  if Parent <> nil then
  begin
    FRunSeparator := TMenuItem.Create(nil);
    FRunSeparator.Caption := '-';
    Parent.Add(FRunSeparator);
    FRunItem := TMenuItem.Create(nil);
    FRunItem.Name := 'AiExceptionItem';
    FRunItem.Action := MenuAction('Ask AI Assistant About the E&xception', 'AiRunExceptionCommand', AskAboutException,
      StoppedUpdate);
    Parent.Add(FRunItem);
  end;
  FMessagesMenu := TKitLocalMenu.Create(['MsgViewPopupMenu', 'MsgPopup'], 'AiMessagesMenu', '', -1);
  FMessagesMenu.Add(MenuAction('Fix with AI Assistant', 'AiFixErrorsCommand', FixErrors, ProjectUpdate));
  FMessagesMenu.Install;
  UpdateConversationFontDefault;
  UpdateInlineCompletion;
  if GetEnvironmentVariable('AIHARNESS_SELFTEST_LOG') <> '' then
  begin
    FTestAction := NewAction('AI Harness Self-Test', 'AiHarnessSelfTestCommand', SelfTest);
    FTestItem := TMenuItem.Create(nil);
    FTestItem.Name := 'AiHarnessSelfTestItem';
    FTestItem.Action := FTestAction;
    Parent := KitFindMenuItem(NTA.MainMenu.Items, 'ToolsMenu');
    if Parent <> nil then Parent.Add(FTestItem) else NTA.MainMenu.Items.Add(FTestItem);
    if GetEnvironmentVariable('AIHARNESS_SELFTEST_START') <> '' then
    begin
      FStarter := TKitStarter.Create(StartSelfTest);
    end;
  end;
end;

destructor TAiExpert.Destroy;
var
  I: Integer;
begin
  FreeAndNil(FStarter);
  StopSelfTest;
  StopInlineCompletion;
  FreeAndNil(FToolButtons);
  FreeAndNil(FMessagesMenu);
  FreeAndNil(FEditorMenu);
  FreeAndNil(FRunItem);
  FreeAndNil(FRunSeparator);
  if FActions <> nil then
    for I := FActions.Count - 1 downto 0 do TObject(FActions[I]).Free;
  FreeAndNil(FActions);
  FTestItem.Free;
  FTestAction.Free;
  FShowItem.Free;
  FShowAction.Free;
  UnregisterChatWindow;
  inherited;
end;

function TAiExpert.NewAction(const ACaption, AName: string; Handler: TNotifyEvent): TAction;
begin
  Result := KitNewAction(ACaption, AName, ActionCategory, -1, Handler, nil);
end;

{ an action of the local menus, freed with the expert }
function TAiExpert.MenuAction(const ACaption, AName: string; Handler, Update: TNotifyEvent): TAction;
begin
  Result := KitNewAction(ACaption, AName, ActionCategory, -1, Handler, Update);
  FActions.Add(Result);
end;

{ the code editor's commands: while it shows a file }
procedure TAiExpert.EditorUpdate(Sender: TObject);
var
  V: IOTAEditView;
begin
  try
    V := TopView;
  except
    V := nil;
  end;
  TAction(Sender).Enabled := (V <> nil) and (V.Buffer <> nil) and (V.Buffer.FileName <> '');
end;

{ Fix with AI Assistant: while a project is open }
procedure TAiExpert.ProjectUpdate(Sender: TObject);
begin
  TAction(Sender).Enabled := ActiveProject <> nil;
end;

{ Ask About the Exception: while the debugger holds the program stopped }
procedure TAiExpert.StoppedUpdate(Sender: TObject);
begin
  TAction(Sender).Enabled := ProgramStopped;
end;

procedure TAiExpert.AskAboutException(Sender: TObject);
begin
  RunChatCommand(CmdException);
end;

procedure TAiExpert.ExplainCode(Sender: TObject);
begin
  RunChatCommand(CmdExplain);
end;

procedure TAiExpert.FixCode(Sender: TObject);
begin
  RunChatCommand(CmdFix);
end;

procedure TAiExpert.ReviewCode(Sender: TObject);
begin
  RunChatCommand(CmdReview);
end;

procedure TAiExpert.DocumentCode(Sender: TObject);
begin
  RunChatCommand(CmdDocument);
end;

procedure TAiExpert.WriteTests(Sender: TObject);
begin
  RunChatCommand(CmdTests);
end;

procedure TAiExpert.FixErrors(Sender: TObject);
begin
  RunChatCommand(CmdFixErrors);
end;

procedure TAiExpert.ShowWindow(Sender: TObject);
begin
  ShowChatWindow;
end;

procedure TAiExpert.SelfTest(Sender: TObject);
begin
  StartSelfTest;
end;

function TAiExpert.GetIDString: string;
begin
  Result := 'D6Studio.AiHarness';
end;

function TAiExpert.GetName: string;
begin
  Result := 'AI Harness';
end;

function TAiExpert.GetState: TWizardState;
begin
  Result := [wsEnabled];
end;

procedure TAiExpert.Execute;
begin
  ShowChatWindow;
end;

procedure Register;
begin
  RegisterPackageWizard(TAiExpert.Create);
end;

end.