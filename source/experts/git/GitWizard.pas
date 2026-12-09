{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit GitWizard;

{ The Git expert (a design-time package; install GitExpert.bpl with Component | Install Packages).
  It adds View | Git and View | Git History after Window List (Delphi 6's item ViewWindowListItem in
  ViewsMenu, found by name as experts find their places), the dockable views of GitChanges,
  GitHistory and GitDiff, registered with the IDE's desktop, and a Git submenu at the end of
  the code editor's local menu (EditorLocalMenu of every edit window, the kit's TKitLocalMenu: put there
  again when a window appears - a file opened, View | New Edit Window): Diff with HEAD and Blame of the editor's text -
  also when it is not saved -, and the file's History. The actions and the submenu show their images
  of GitIcons.bmp, added to the IDE's image list (KitIdeImage); Git and Git History also have buttons at
  the end of the standard tool bar, after a separator (the kit's TKitToolButtons). Its IDE notifier also tells the host
  (GitHost) of projects opened, closed or made active. With the environment variable
  GITEXPERT_SELFTEST_LOG set it also adds Tools | Git Self-Test (GitSelfTest), and with GITEXPERT_SELFTEST_START set too
  it starts the self-test by itself once the IDE's main window has been shown for a while - in Delphi 6's and RAD
  Studio's IDEs, whose menus a script cannot reach. Removing the package takes all of it away (the destructor). }

interface

procedure Register;

implementation

uses
  Windows, SysUtils, Classes, Menus, ActnList, ToolsAPI, GitUI, GitHost, GitIde, GitChanges, GitHistory,
  GitDiff, GitSelfTest, GitViews;

const
  ActionCategory = 'Git';

type
  TGitExpert = class;

  { the IDE's file notifications: a project opened, closed or made active moves the host's repository }
  TGitIdeNotifier = class(TNotifierObject, IOTAIDENotifier)
  private
    Expert: TGitExpert;
  public
    procedure FileNotification(NotifyCode: TOTAFileNotification; const FileName: string; var Cancel: Boolean);
    procedure BeforeCompile(const Project: IOTAProject; var Cancel: Boolean); overload;
    procedure AfterCompile(Succeeded: Boolean); overload;
  end;

  TGitExpert = class(TNotifierObject, IOTAWizard)
  private
    FActions: TList;            // the expert's actions in the IDE's action list
    FItems: TList;              // its items in the IDE's main menu
    FEdDiff, FEdHistory, FEdBlame: TAction;
    FEditorMenu: TKitLocalMenu; // the Git submenu of the code editor's local menus
    FToolButtons: TKitToolButtons;  // Git's and Git History's buttons at the end of the standard tool bar
    FNotifier: Integer;
    FStarter: TKitStarter;      // the self-test started by itself (GITEXPERT_SELFTEST_START)
    { an action in the IDE's action list, with the cell Cell of GitIcons.bmp (-1: none) as its image }
    function NewAction(const ACaption, AName: string; Cell: Integer; Handler, Update: TNotifyEvent): TAction;
    procedure AddMenuItem(A: TAction; const AName: string; Parent, After: TMenuItem);
    procedure ShowView(Sender: TObject);
    procedure ShowHistory(Sender: TObject);
    procedure SelfTest(Sender: TObject);
    procedure EditorUpdate(Sender: TObject);
    procedure EditorDiff(Sender: TObject);
    procedure EditorHistory(Sender: TObject);
    procedure EditorBlame(Sender: TObject);
    { the code editor's file: its name in the IDE and its repository path (UTF-8); False, after
      saying why, when it is not in the active project's repository }
    function EditorFile(out FileName, Path: string): Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    function GetIDString: string;
    function GetName: string;
    function GetState: TWizardState;
    procedure Execute;
  end;

{ ---------------------------------------------------------------- TGitIdeNotifier }

procedure TGitIdeNotifier.FileNotification(NotifyCode: TOTAFileNotification; const FileName: string;
  var Cancel: Boolean);
begin
  if Expert = nil then Exit;
  { the host is there once a view or a command of the editor asked for it }
  if (NotifyCode in [ofnActiveProjectChanged, ofnFileOpened, ofnFileClosing]) and (GitHostIfAny <> nil) then
    GitHostIfAny.ProjectChanged;
end;

procedure TGitIdeNotifier.BeforeCompile(const Project: IOTAProject; var Cancel: Boolean);
begin
end;

procedure TGitIdeNotifier.AfterCompile(Succeeded: Boolean);
begin
end;

{ ---------------------------------------------------------------- TGitExpert }

{ the cell Cell of GitIcons.bmp in the IDE's image list (one entry per cell, kept when the package is
  loaded again); -1 for -1 }
function IdeImage(Cell: Integer): Integer;
begin
  if Cell < 0 then Result := -1
  else Result := KitIdeImage(GitIconsResource, Cell, 'D6Studio.GitExpert.Image' + IntToStr(Cell));
end;

constructor TGitExpert.Create;
var
  NTA: INTAServices;
  After, Views, Tools: TMenuItem;
  N: TGitIdeNotifier;
  A, ShowAction: TAction;
begin
  inherited Create;
  FActions := TList.Create;
  FItems := TList.Create;
  RegisterGitView;
  RegisterGitHistoryView;
  RegisterGitDiffView;
  NTA := BorlandIDEServices as INTAServices;
  After := KitFindMenuItem(NTA.MainMenu.Items, 'ViewWindowListItem');
  Views := KitFindMenuItem(NTA.MainMenu.Items, 'ViewsMenu');
  ShowAction := NewAction('&Git', 'GitShowCommand', giGit, ShowView, nil);
  AddMenuItem(ShowAction, 'GitShowItem', Views, After);
  A := NewAction('Git &History', 'GitHistoryCommand', giHistory, ShowHistory, nil);
  AddMenuItem(A, 'GitHistoryItem', Views, TMenuItem(FItems[FItems.Count - 1]));
  FToolButtons := TKitToolButtons.Create([ShowAction, A]);
  FEdDiff := NewAction('&Diff with HEAD', 'GitEditorDiffCommand', giDiff, EditorDiff, EditorUpdate);
  FEdHistory := NewAction('&History', 'GitEditorHistoryCommand', giHistory, EditorHistory, EditorUpdate);
  FEdBlame := NewAction('&Blame', 'GitEditorBlameCommand', giBlame, EditorBlame, EditorUpdate);
  if GetEnvironmentVariable('GITEXPERT_SELFTEST_LOG') <> '' then
  begin
    A := NewAction('Git Self-Test', 'GitSelfTestCommand', -1, SelfTest, nil);
    Tools := KitFindMenuItem(NTA.MainMenu.Items, 'ToolsMenu');
    AddMenuItem(A, 'GitSelfTestItem', Tools, nil);
    if GetEnvironmentVariable('GITEXPERT_SELFTEST_START') <> '' then FStarter := TKitStarter.Create(StartGitSelfTest);
  end;
  N := TGitIdeNotifier.Create;
  N.Expert := Self;
  FNotifier := (BorlandIDEServices as IOTAServices).AddNotifier(N);
  FEditorMenu := TKitLocalMenu.Create(['EditorLocalMenu'], 'GitEditorMenu', '&Git', IdeImage(giBranch));
  FEditorMenu.Add(FEdDiff);
  FEditorMenu.Add(FEdBlame);
  FEditorMenu.Add(FEdHistory);
  FEditorMenu.Install;
end;

destructor TGitExpert.Destroy;
var
  I: Integer;
begin
  FreeAndNil(FStarter);
  StopGitSelfTest;
  if FNotifier >= 0 then (BorlandIDEServices as IOTAServices).RemoveNotifier(FNotifier);
  FreeAndNil(FToolButtons);
  FreeAndNil(FEditorMenu);
  for I := FItems.Count - 1 downto 0 do TObject(FItems[I]).Free;
  FItems.Free;
  for I := FActions.Count - 1 downto 0 do TObject(FActions[I]).Free;
  FActions.Free;
  UnregisterGitDiffView;
  UnregisterGitHistoryView;
  UnregisterGitView;
  FreeGitHost;
  inherited;
end;

function TGitExpert.NewAction(const ACaption, AName: string; Cell: Integer; Handler, Update: TNotifyEvent): TAction;
begin
  Result := KitNewAction(ACaption, AName, ActionCategory, IdeImage(Cell), Handler, Update);
  FActions.Add(Result);
end;

{ an item of A after After (else at the end of Parent, else of the menu bar) }
procedure TGitExpert.AddMenuItem(A: TAction; const AName: string; Parent, After: TMenuItem);
var
  Item: TMenuItem;
begin
  Item := TMenuItem.Create(nil);
  Item.Name := AName;
  Item.Action := A;
  if After <> nil then After.Parent.Insert(After.MenuIndex + 1, Item)
  else if Parent <> nil then Parent.Add(Item)
  else (BorlandIDEServices as INTAServices).MainMenu.Items.Add(Item);
  FItems.Add(Item);
end;

procedure TGitExpert.ShowView(Sender: TObject);
begin
  ShowGitView;
end;

procedure TGitExpert.ShowHistory(Sender: TObject);
begin
  if GitHostInstance.EnsureRepo then ShowGitHistory('')
  else ShowGitView;
end;

procedure TGitExpert.SelfTest(Sender: TObject);
begin
  StartGitSelfTest;
end;

procedure TGitExpert.EditorUpdate(Sender: TObject);
var
  V: IOTAEditView;
begin
  V := nil;
  try
    V := TopView;
  except
    V := nil;
  end;
  TAction(Sender).Enabled := (V <> nil) and (V.Buffer <> nil) and (V.Buffer.FileName <> '');
end;

function TGitExpert.EditorFile(out FileName, Path: string): Boolean;
var
  V: IOTAEditView;
  H: TGitHost;
begin
  Result := False;
  FileName := '';
  Path := '';
  V := TopView;
  if (V = nil) or (V.Buffer = nil) then Exit;
  FileName := V.Buffer.FileName;
  H := GitHostInstance;
  if not H.GitFound then
  begin
    GitInform('git.exe was not found: View | Git tells how to set it.');
    Exit;
  end;
  if H.EnsureRepo then Path := H.PathOf(FileName);
  if Path = '' then
  begin
    GitInform(Format('%s is not in the Git repository of the active project.', [ExtractFileName(FileName)]));
    Exit;
  end;
  Result := True;
end;

procedure TGitExpert.EditorDiff(Sender: TObject);
var
  FileName, Path: string;
begin
  if EditorFile(FileName, Path) then ShowGitDiff(gkText, Path, '', '', FileName, 'editor against HEAD');
end;

procedure TGitExpert.EditorBlame(Sender: TObject);
var
  FileName, Path: string;
begin
  if EditorFile(FileName, Path) then ShowGitBlame(Path, FileName);
end;

procedure TGitExpert.EditorHistory(Sender: TObject);
var
  FileName, Path: string;
begin
  if EditorFile(FileName, Path) then ShowGitHistory(Path);
end;

function TGitExpert.GetIDString: string;
begin
  Result := 'D6Studio.GitExpert';
end;

function TGitExpert.GetName: string;
begin
  Result := 'Git';
end;

function TGitExpert.GetState: TWizardState;
begin
  Result := [wsEnabled];
end;

procedure TGitExpert.Execute;
begin
  ShowGitView;
end;

procedure Register;
begin
  RegisterPackageWizard(TGitExpert.Create);
end;

end.