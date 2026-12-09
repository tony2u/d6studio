{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdPackageTools;

{ D6 Studio - the packages' work for the main window: a package's .bpl installed and uninstalled (SdDesignHost), a
  unit or a required package added to a package's source, and Delphi 6's package editors - one view of the dock for
  each open package (SdPackageViewFrame), made when a package first needs one and kept hidden for the next when it
  goes, their tree's handlers and commands. The main form (SdMain's TAppBuilder) owns one TSdPackageTools. }

interface

uses
  Windows, Classes, Controls, ComCtrls, Forms, SdDock, SdProject, SdDesignHost, SdPackageViewFrame;

type
  TSdPackageTools = class
  private
    FMain: TForm;                    // the main form (TAppBuilder: this unit's interface cannot name it)
    FViews: TList;                   // the package editors made (TSdPackageView): one for each open package, the free ones hidden
    FStatusShown: Boolean;           // ... their status lines ([Layout] PackageStatusBar)
    function NewView(const AName: string): TSdPackageView;
    procedure SetSearchPath(P: TSdProject; const SearchPath, Dir: string);
    procedure AddToPackage(P: TSdProject);
    procedure RemoveFromPackage(V: TSdPackageView);
    procedure TreeChange(Sender: TObject; Node: TTreeNode);
    procedure TreeDblClick(Sender: TObject);
    procedure TreeKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  public
    constructor Create(Main: TForm);
    destructor Destroy; override;
    { the first package editor, PackageEditor (CreatePanes) }
    procedure MakeViews;
    { the design package entry of the project's .bpl, nil when it is not installed }
    function Installed(P: TSdProject): TPackageEntry;
    { compiles a package and installs its .bpl, then says what it registered; installed already, it is compiled and
      loaded again }
    function Install(P: TSdProject): Boolean;
    { Project | Uninstall Package: P's .bpl out of the installed packages }
    procedure Uninstall(P: TSdProject);
    { a unit into the contains clause of package P with its form, and the search path; False (said) when no
      contains clause could be written or the package's folder cannot be written }
    function AddUnit(P: TSdProject; const UnitFile, SearchPath: string): Boolean;
    { the package editors an arrangement names (PackageEditor<n>) made before it is applied }
    procedure ReserveViews(Names: TStrings);
    { the package editor of package P (nil: P is none); Make: one is given to it when it has none }
    function ViewOf(P: TSdProject; Make: Boolean; const AName: string = ''): TSdPackageView;
    { the package editor of an action, a tree or a menu of one }
    function SenderView(Sender: TObject): TSdPackageView;
    { P's package editor shown; Focus: the keyboard to it too }
    procedure ShowEditor(P: TSdProject; Focus: Boolean = False);
    { P goes: its package editor is hidden and free for the next package }
    procedure Release(P: TSdProject);
    { a package editor brought up to date }
    procedure RefreshView(V: TSdPackageView);
    { every package's editor }
    procedure RefreshViews;
    { the dock hid Panel (OnPanelHide): a package beside the group closes with its editor }
    procedure PanelHidden(Sender: TObject; Panel: TSdDockPanel);
    { the editor of a package beside the group is still closed (WM_SDCLOSEBESIDE): the package closes }
    procedure CloseBeside(V: TSdPackageView);
    { a package editor's commands }
    procedure Act(Sender: TObject);
    property Views: TList read FViews;
    property StatusShown: Boolean read FStatusShown;
  end;

{ the form of a unit: the object its .dfm (text or binary) declares, '' without one }
function UnitFormName(const PasFile: string): string;
{ the folder of PackageFile can be written (its .dpk, .dof, .cfg): else said, naming the folder - under Program Files
  it takes administrator rights, which Delphi 6 itself works around through Windows' file virtualization }
function PackageFolderWritable(Wnd: HWND; const PackageFile: string): Boolean;

implementation

uses
  Messages, SysUtils, SdMain, SdSettings, SdFileNames, SdDialogs, SdDelphiDir, SdFormSrc, SdFormDesigner,
  SdPackageAddDlg;

function UnitFormName(const PasFile: string): string;
var
  N, C: string;
begin
  if ReadFormClass(ChangeFileExt(PasFile, '.dfm'), N, C) then Result := N else Result := '';
end;

function PackageFolderWritable(Wnd: HWND; const PackageFile: string): Boolean;
var
  Dir: string;
begin
  Dir := ExtractFileDir(PackageFile);
  Result := DirWritable(Dir);
  if not Result then
    MessageBox(Wnd, PChar(Format('D6 Studio cannot write to %s, the folder of %s.'#13#10#13#10'Choose a package in ' +
      'a folder you can write to (or a new package there), or run D6 Studio as administrator.',
      [Dir, ExtractFileName(PackageFile)])), AppTitle, MB_OK or MB_ICONERROR);
end;

constructor TSdPackageTools.Create(Main: TForm);
begin
  inherited Create;
  FMain := Main;
end;

destructor TSdPackageTools.Destroy;
begin
  FViews.Free;                     // the views themselves are the main form's
  inherited Destroy;
end;

procedure TSdPackageTools.MakeViews;
begin
  FViews := TList.Create;
  FStatusShown := Settings.ReadBool('Layout', 'PackageStatusBar', True);
  NewView('PackageEditor');
end;

{ (a design package is a 32-bit Delphi 6 package: a Win64 build never is one) }
function TSdPackageTools.Installed(P: TSdProject): TPackageEntry;
begin
  Result := nil;
  if (P <> nil) and P.IsPackage and (P.Platform = spWin32) then
    Result := DesignHost.FindPackage(P.ExeName);
end;

{ (its components appear in the Components view; Project | Install Package, Component | Install Component) }
function TSdPackageTools.Install(P: TSdProject): Boolean;
var
  E: TPackageEntry;
  Err: string;
begin
  Result := False;
  if P.IsRunOnly then
  begin
    MessageBox(FMain.Handle, PChar(Format('%s is a run-time only package ({$RUNONLY}): it cannot be installed.',
      [ExtractFileName(P.FileName)])), AppTitle, MB_OK or MB_ICONINFORMATION);
    Exit;
  end;
  if not TAppBuilder(FMain).CompileProject(P, False, False, False) then Exit;
  Screen.Cursor := crHourGlass;
  try
    E := DesignHost.InstallPackage(P.ExeName, Err);
  finally
    Screen.Cursor := crDefault;
  end;
  DesignHost.SavePackageList;
  Result := (E <> nil) and (Err = '');
  if not Result then
    MessageBox(FMain.Handle, PChar(Format('%s cannot be installed.'#13#10#13#10'%s', [ExtractFileName(P.ExeName),
      Err])), AppTitle, MB_OK or MB_ICONERROR)
  else
    MessageBox(FMain.Handle, PChar(DesignHost.InstallReport(E)), AppTitle, MB_OK or MB_ICONINFORMATION);
end;

{ as the Uninstall button of Delphi's package editor }
procedure TSdPackageTools.Uninstall(P: TSdProject);
var
  E: TPackageEntry;
  Err: string;
begin
  E := Installed(P);
  if E = nil then Exit;
  if not DesignHost.RemovePackage(E, Err) then
  begin
    { no Error: the user cancelled closing the forms that use it }
    if Err <> '' then
      MessageBox(FMain.Handle, PChar(Err), AppTitle, MB_OK or MB_ICONERROR);
    Exit;
  end;
  DesignHost.SavePackageList;
  MessageBox(FMain.Handle, PChar(Format('Package %s has been uninstalled.', [P.ExeName])), AppTitle,
    MB_OK or MB_ICONINFORMATION);
end;

{ P's search path: SearchPath (a dialog's), with Dir added when it is neither P's folder nor in the path already -
  Delphi adds the folder of a unit it installs to its library path, so that the unit's other units (or a required
  package's .dcp) are found }
procedure TSdPackageTools.SetSearchPath(P: TSdProject; const SearchPath, Dir: string);
var
  Dirs, D: string;
begin
  Dirs := SearchPath;
  D := ExcludeTrailingPathDelimiter(Dir);
  if (D <> '') and not SameText(D, ExcludeTrailingPathDelimiter(P.Dir)) and
    not PathHasDir(Dirs, D) then
  begin
    if Dirs <> '' then Dirs := Dirs + ';';
    Dirs := Dirs + D;
  end;
  if Dirs <> P.SearchPathList then
  begin
    P.SetOptStr('Directories', 'SearchPath', Dirs);
    P.OptionsChanged;
  end;
end;

{ (Install Component, the package editor's Add) }
function TSdPackageTools.AddUnit(P: TSdProject; const UnitFile, SearchPath: string): Boolean;
var
  App: TAppBuilder;
  UnitName, Src, Rel: string;
begin
  App := TAppBuilder(FMain);
  Result := PackageFolderWritable(App.Handle, P.FileName);
  if not Result then Exit;
  UnitName := ChangeFileExt(ExtractFileName(UnitFile), '');
  if P.FindUnitByName(UnitName) = nil then
  begin
    if not App.ProjectSourceName(P, UnitFile, Rel) then
    begin
      Result := False;
      Exit;
    end;
    Src := App.SourceOf(P.FileName);
    if not DprAddUnit(Src, UnitName, Rel, UnitFormName(UnitFile)) then
    begin
      MessageBox(App.Handle, PChar(Format('%s cannot be added to %s (no contains clause could be written).',
        [UnitName, ExtractFileName(P.FileName)])), AppTitle, MB_OK or MB_ICONERROR);
      Result := False;
      Exit;
    end;
    App.SetProjectSourceOf(P, Src);
  end;
  SetSearchPath(P, SearchPath, ExtractFilePath(UnitFile));
  { a project of the group or a package beside it: its units' nodes were made anew }
  if (App.OpenGroup.IndexOfProject(P) >= 0) or App.OpenGroup.IsBeside(P) then
  begin
    App.RefreshProjectTree;
    App.ConfigureCodeInsight;
  end;
end;

{ a package editor (Delphi 6's window of a package): a view of the dock named AName - PackageEditor, PackageEditor2
  ..., the name an arrangement keeps its place by -, floating at first as Delphi's window, hidden until a package
  takes it (ViewOf); its status line shows the chosen item's file }
function TSdPackageTools.NewView(const AName: string): TSdPackageView;
var
  App: TAppBuilder;
  Panel: TSdDockPanel;
begin
  App := TAppBuilder(FMain);
  Result := TSdPackageView.Create(App);
  App.WireViewMenu(Result.PkgPopup, Result.MenuActions, Act);
  App.PlaceView(Result, Result.PkgPopup);
  Result.Tree.Images := App.Icons;
  Result.Tree.PopupMenu := Result.PkgPopup;
  Result.Tree.OnChange := TreeChange;
  Result.Tree.OnDblClick := TreeDblClick;
  Result.Tree.OnKeyDown := TreeKeyDown;
  Result.Tree.OnMouseDown := App.PkgTreeMouseDown;
  Result.Bar.Images := App.Icons;
  Result.tbPkgCompile.Action := Result.aPkgCompile;
  Result.tbPkgAdd.Action := Result.aPkgAdd;
  Result.tbPkgRemove.Action := Result.aPkgRemove;
  Result.tbPkgInstall.Action := Result.aPkgInstall;
  Result.tbPkgOptions.Action := Result.aPkgOptions;
  Result.ColumnWidth := Settings.ReadInteger('Layout', 'PackageColumnWidth', Result.ColumnWidth);
  App.AddDockItems([Result.PkgPopup]);
  Panel := App.MainDock.AddPanel(Result, AName, 'Package', App.DockRightArea);
  Panel.ToolBar := Result.Bar;
  Panel.PopupMenu := Result.PkgPopup;
  Panel.FocusControl := Result.Tree;
  Panel.ShowStatus := FStatusShown;
  { Delphi's window is 368 x 244 in its font: a little larger, centred on the main window when it is first shown -
    each further one lower and to the right -, until the user moves it (a saved arrangement has its place) }
  App.MainDock.FloatPanel(Panel, Rect(0, 0, 380, 280), True, 24 * FViews.Count);
  App.MainDock.HidePanel(Panel);
  FViews.Add(Result);
end;

{ so that it places them }
procedure TSdPackageTools.ReserveViews(Names: TStrings);
var
  I: Integer;
begin
  for I := 0 to Names.Count - 1 do
    if SameText(Copy(Names[I], 1, Length('PackageEditor')), 'PackageEditor') and
      (TAppBuilder(FMain).MainDock.FindPanel(Names[I]) = nil) then
      NewView(Names[I]);
end;

{ the free one named AName (a desktop's), else the first free one, else a new one -, hidden until it is shown }
function TSdPackageTools.ViewOf(P: TSdProject; Make: Boolean; const AName: string): TSdPackageView;
var
  Dock: TSdDock;
  I, N: Integer;
  V, Free: TSdPackageView;
  NewName: string;
begin
  Result := nil;
  if (P = nil) or not P.IsPackage then Exit;
  Dock := TAppBuilder(FMain).MainDock;
  Free := nil;
  for I := 0 to FViews.Count - 1 do
  begin
    V := TSdPackageView(FViews[I]);
    if V.Project = P then
    begin
      Result := V;
      Exit;
    end;
    if (V.Project = nil) and ((Free = nil) or SameText(Dock.PanelOf(V).Name, AName)) then Free := V;
  end;
  if not Make then Exit;
  Result := Free;
  if Result = nil then
  begin
    NewName := AName;
    N := 1;
    while (NewName = '') or (Dock.FindPanel(NewName) <> nil) do
    begin
      Inc(N);
      NewName := 'PackageEditor' + IntToStr(N);
    end;
    Result := NewView(NewName);
  end;
  Result.Project := P;
  RefreshView(Result);
end;

{ (they belong to its frame) }
function TSdPackageTools.SenderView(Sender: TObject): TSdPackageView;
begin
  Result := TSdPackageView(TComponent(Sender).Owner);
end;

{ (one given to it when it has none): a package that opens, View | Package Editor, a package opened again
  (ViewDockPanel) }
procedure TSdPackageTools.ShowEditor(P: TSdProject; Focus: Boolean);
var
  App: TAppBuilder;
  V: TSdPackageView;
begin
  V := ViewOf(P, True);
  if V = nil then Exit;
  App := TAppBuilder(FMain);
  if Focus then App.ViewDockPanel(App.MainDock.PanelOf(V)) else App.ShowDockPanel(App.MainDock.PanelOf(V));
end;

{ (closed, out of the group, the group closed) - its package let go first, so that hiding it closes nothing
  (PanelHidden) }
procedure TSdPackageTools.Release(P: TSdProject);
var
  V: TSdPackageView;
begin
  V := ViewOf(P, False);
  if V = nil then Exit;
  V.Project := nil;
  RefreshView(V);
  TAppBuilder(FMain).MainDock.HidePanel(TAppBuilder(FMain).MainDock.PanelOf(V));
end;

{ its title (Delphi's "Package - X.dpk"; its tab the file's name, which tells several apart), its clauses, the chosen
  item's file in the status line }
procedure TSdPackageTools.RefreshView(V: TSdPackageView);
var
  Panel: TSdDockPanel;
begin
  Panel := TAppBuilder(FMain).MainDock.PanelOf(V);
  if V.Project = nil then
  begin
    Panel.Title := 'Package';
    Panel.TabText := '';
    Exit;
  end;
  Panel.Title := 'Package - ' + ExtractFileName(V.Project.FileName);
  Panel.TabText := ExtractFileName(V.Project.FileName);
  V.Fill(V.Project);
  Panel.StatusText := V.SelectedFile;
end;

{ (a package's units are new objects after a change of its source) }
procedure TSdPackageTools.RefreshViews;
var
  I: Integer;
begin
  for I := 0 to FViews.Count - 1 do
    if TSdPackageView(FViews[I]).Project <> nil then RefreshView(TSdPackageView(FViews[I]));
end;

{ The editor of a package open beside the group closed by the user (its close box, Close): the package closes too,
  as Delphi's TPackageManager.CanCloseEditor closes it - from the message loop, after the dock's work (its questions
  may keep it open: then the editor shows again). The editor of a package of the group only hides. }
procedure TSdPackageTools.PanelHidden(Sender: TObject; Panel: TSdDockPanel);
var
  App: TAppBuilder;
begin
  App := TAppBuilder(FMain);
  if not App.IsClosing and (Panel.Control is TSdPackageView) and App.OpenGroup.IsBeside(TSdPackageView(Panel.Control).Project) then
    PostMessage(App.Handle, WM_SDCLOSEBESIDE, 0, LPARAM(Panel.Control));
end;

procedure TSdPackageTools.CloseBeside(V: TSdPackageView);
var
  App: TAppBuilder;
  P: TSdProject;
  F: string;
begin
  App := TAppBuilder(FMain);
  { still that package's editor, still closed }
  if (FViews.IndexOf(V) < 0) or not App.OpenGroup.IsBeside(V.Project) or App.MainDock.PanelOf(V).Visible then Exit;
  P := V.Project;
  F := P.FileName;                     // P is freed when it goes
  if not App.ProjectLeaves(F, False, False, False, True) then ShowEditor(P);
end;

procedure TSdPackageTools.TreeChange(Sender: TObject; Node: TTreeNode);
var
  V: TSdPackageView;
begin
  V := SenderView(Sender);
  TAppBuilder(FMain).MainDock.PanelOf(V).StatusText := V.SelectedFile;
end;

procedure TSdPackageTools.TreeDblClick(Sender: TObject);
begin
  SenderView(Sender).aPkgOpen.Execute;
end;

procedure TSdPackageTools.TreeKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Shift <> [] then Exit;
  if Key = VK_RETURN then SenderView(Sender).aPkgOpen.Execute
  else if Key = VK_DELETE then SenderView(Sender).aPkgRemove.Execute
  else Exit;
  Key := 0;
end;

{ Add: Delphi's dialog - a unit, a required package, a new component or an ActiveX control's import into package P }
procedure TSdPackageTools.AddToPackage(P: TSdProject);
var
  App: TAppBuilder;
  Info: TPackageAddInfo;
  Classes, Pages, ImportPages, Added: TStringList;
  OK: Boolean;
  F, Src: string;
begin
  if P = nil then Exit;
  App := TAppBuilder(FMain);
  Classes := TStringList.Create;
  Pages := TStringList.Create;
  ImportPages := TStringList.Create;
  Added := TStringList.Create;
  try
    App.GetComponentClasses(Classes, Pages);
    Info.SearchPath := P.SearchPathList;
    Info.NewComp.Page := 'Samples';
    Info.NewComp.SearchPath := P.SearchPathList;
    App.LoadImportInfo(True, Info.Import, ImportPages, Added);
    Info.Import.SearchPath := P.SearchPathList;
    OK := PackageAddDialog(App, P.Dir, Classes, Pages, ImportPages, Added, Info);
    App.SaveImportInfo(True, Info.Import, Added, OK and (Info.Page = paActiveX));
    if not OK then Exit;
    case Info.Page of
      paUnit: AddUnit(P, Info.FileName, Info.SearchPath);
      paRequires:
        begin
          Src := App.SourceOf(P.FileName);
          if not DpkAddRequires(Src, Info.FileName) then
            MessageBox(App.Handle, PChar(Format('%s cannot be added to %s (no requires clause could be written).',
              [Info.FileName, ExtractFileName(P.FileName)])), AppTitle, MB_OK or MB_ICONERROR)
          else
          begin
            SetSearchPath(P, Info.SearchPath, Info.PackageDir);
            App.ProjectSourceChangedOf(P, Src);
          end;
        end;
      paNewComponent:
        begin
          App.WriteNewComponent(Info.NewComp);
          AddUnit(P, Info.NewComp.UnitFile, Info.NewComp.SearchPath);
        end;
      paActiveX:
        begin
          F := App.ImportTypeLibUnit(True, Info.Import);
          if F <> '' then AddUnit(P, F, Info.Import.SearchPath);
        end;
    end;
  finally
    Added.Free;
    ImportPages.Free;
    Pages.Free;
    Classes.Free;
  end;
end;

{ Remove: the unit chosen in package editor V out of the contains clause (its file stays), or the chosen package out
  of the requires clause - asked first }
procedure TSdPackageTools.RemoveFromPackage(V: TSdPackageView);
var
  App: TAppBuilder;
  P: TSdProject;
  U: TProjectUnit;
  Pkg, What, Src: string;
begin
  P := V.Project;
  if P = nil then Exit;
  App := TAppBuilder(FMain);
  U := V.SelectedUnit;
  Pkg := V.SelectedPackage;
  if U <> nil then What := ExtractFileName(U.FileName)
  else if Pkg <> '' then What := Pkg + '.dcp'
  else Exit;
  if MessageBox(App.Handle, PChar(Format('Remove %s from %s?', [What, ExtractFileName(P.FileName)])),
    'Confirm', MB_YESNO or MB_ICONQUESTION) <> IDYES then Exit;
  if U <> nil then App.RemoveProjectUnitOf(P, U)
  else
  begin
    Src := App.SourceOf(P.FileName);
    if DpkRemoveRequires(Src, Pkg) then App.ProjectSourceChangedOf(P, Src);
  end;
end;

{ its tool bar (Compile | Add, Remove | Install, Options) and its menu, on its own package - active, another one of
  the group or one beside it: the Project menu's routines for that package }
procedure TSdPackageTools.Act(Sender: TObject);
var
  App: TAppBuilder;
  V: TSdPackageView;
  P: TSdProject;
  I: Integer;
begin
  App := TAppBuilder(FMain);
  V := SenderView(Sender);
  P := V.Project;
  if Sender = V.aPkgStatusBar then
  begin
    { one setting for every package editor }
    FStatusShown := not App.MainDock.PanelOf(V).ShowStatus;
    for I := 0 to FViews.Count - 1 do App.MainDock.PanelOf(TSdPackageView(FViews[I])).ShowStatus := FStatusShown;
  end
  else if P = nil then
    Exit
  else if (Sender = V.aPkgCompile) or (Sender = V.aPkgBuild) then App.CompileProject(P, Sender = V.aPkgBuild, False, False)
  else if Sender = V.aPkgAdd then AddToPackage(P)
  else if Sender = V.aPkgRemove then RemoveFromPackage(V)
  else if Sender = V.aPkgInstall then
  begin
    if Installed(P) <> nil then Uninstall(P) else Install(P);
  end
  else if Sender = V.aPkgOptions then App.ShowProjectOptionsOf(P, 0)
  else if Sender = V.aPkgViewSource then App.ViewProjectSource(P)
  else if (Sender = V.aPkgOpen) and (V.SelectedUnit <> nil) then App.OpenProjectUnit(V.SelectedUnit);
end;

end.
