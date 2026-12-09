{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdResTools;

{ D6 Studio - the resources' work for the main window: View | Project Windows | Resources (SdResourceViewFrame), the
  active project's .res, its commands - Add, Import, Edit, Edit as Hex, Delete, Properties, Export - and the
  resources' pages of the file area (SdResPage): opened, saved into the .res, what a compile takes of the unsaved
  ones. The main form (SdMain's TAppBuilder) owns one TSdResTools and gives it its commands. }

interface

uses
  Windows, SysUtils, Classes, Controls, ComCtrls, Forms, SdDock, SdResources, SdResPage, SdResourceViewFrame;

type
  TSdResTools = class
  private
    FMain: TForm;                    // the main form (TAppBuilder: this unit's interface cannot name it)
    FView: TSdResourceView;          // View | Project Windows | Resources: the active project's .res
    FPanel: TSdDockPanel;            // ... its view of the dock
    FNote: string;                   // what its status line says without a chosen resource
    FPropsKey: string;               // the resource of the open Properties dialog (PropsCheck)
    procedure TreeChange(Sender: TObject; Node: TTreeNode);
    procedure TreeDblClick(Sender: TObject);
    procedure TreeKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    { after a command: the view again with Key's resource chosen }
    procedure Done(const Key: string);
    { a command that failed: E in a box titled Title, and in error.log unless it is the user's file's (Report) }
    procedure Failed(E: Exception; const Title: string; Report: Boolean = True);
    function MakePage(R: TSdResources; It: TSdResItem; Hex: Boolean; Language: Integer): TSdResPage;
    function OpenNewStringTable(R: TSdResources; Language: Integer): TSdResPage;
    procedure AddResource(Kind: TSdResKind);
    procedure ImportResource;
    procedure EditResource(Hex: Boolean);
    procedure DeleteResource;
    procedure RenameResource;
    procedure ExportResource;
    function PropsCheck(const AType, AName: string; Language: Integer; var Bad: Integer): string;
  public
    constructor Create(Main: TForm);
    { the view, a tab of Group's in Dock (hidden: the main form hides it after the arrangement) }
    procedure MakeView(Dock: TSdDock; Group: TSdDockPanel);
    { the resources of the active project's .res, Key's chosen ('' the one chosen before); the title names the
      file, the status line the chosen resource or what is special about the file }
    procedure Refresh(const Key: string = '');
    procedure UpdateActions;
    { the resources of a project's .res: the view's (the active project's), else made for the call (Own: the caller
      frees them) }
    function ResourcesOf(const ProjectFile: string; out Own: Boolean): TSdResources;
    function FindPage(const ProjectFile, Key: string): TSdResPage;
    { a resource in its page of the file area (Hex: its bytes); raises what keeps the page from being made }
    function OpenPage(R: TSdResources; It: TSdResItem; Hex: Boolean): TSdResPage;
    { Save: a resource page's edits into its project's .res }
    function SavePage(P: TSdResPage): Boolean;
    { a compile of a project whose resources have unsaved pages: its .res as it would be with them ('' none) }
    function Unsaved(const ProjectFile: string; Warnings: TStrings): string;
    { the view's commands (ActResources) }
    procedure Act(Sender: TObject);
    property View: TSdResourceView read FView;
    property Panel: TSdDockPanel read FPanel;
  end;

implementation

uses
  Graphics, ToolsAPI, SdMain, SdSettings, SdDiag, SdFileNames, SdDialogs, SdProject, SdResImage, SdOtaModules;

constructor TSdResTools.Create(Main: TForm);
begin
  inherited Create;
  FMain := Main;
end;

procedure TSdResTools.MakeView(Dock: TSdDock; Group: TSdDockPanel);
var
  App: TAppBuilder;
begin
  App := TAppBuilder(FMain);
  FView := TSdResourceView.Create(App);
  App.WireViewMenu(FView.ResPopup, FView.MenuActions, App.ActResources);
  FView.ResAddMenu.Images := App.Icons;           // the Add button's drop-down (Act)
  App.PlaceView(FView, FView.ResPopup);
  FView.Tree.Images := App.Icons;
  FView.Tree.PopupMenu := FView.ResPopup;
  FView.Tree.OnChange := TreeChange;
  FView.Tree.OnDblClick := TreeDblClick;
  FView.Tree.OnKeyDown := TreeKeyDown;
  FView.Tree.OnMouseDown := App.PkgTreeMouseDown;
  FView.Bar.Images := App.Icons;
  FView.tbResAdd.Action := App.aResAdd;
  FView.tbResEdit.Action := FView.aResEdit;
  FView.tbResDelete.Action := FView.aResDelete;
  FView.tbResExport.Action := FView.aResExport;
  FView.ColumnWidth := Settings.ReadInteger('Layout', 'ResourceColumnWidth', FView.ColumnWidth);
  FPanel := Dock.AddTab(FView, 'Resources', 'Resources', Group);
  FPanel.ToolBar := FView.Bar;
  FPanel.PopupMenu := FView.ResPopup;
  FPanel.FocusControl := FView.Tree;
  FPanel.ShowStatus := Settings.ReadBool('Layout', 'ResourceStatusBar', True);
end;

procedure TSdResTools.Refresh(const Key: string);
var
  R: TSdResources;
begin
  FView.Fill(TAppBuilder(FMain).CurrentProject, Key);
  R := FView.Resources;
  FNote := '';
  if R <> nil then
  begin
    FPanel.Title := 'Resources - ' + ExtractFileName(R.ResFile);
    FNote := ExtractFileName(R.ResFile);
    if not R.CanWrite then FNote := FNote + ' is no 32-bit resource file: it is not changed'
    else if not FileExists(R.ResFile) then FNote := FNote + ': none yet (Add makes it)'
    else if not LinksProjectRes(TAppBuilder(FMain).ProjectSource) then
      FNote := FNote + ' is not linked: the project source has no $R *.res';
  end
  else
    FPanel.Title := 'Resources';
  FPanel.TabText := 'Resources';
  TreeChange(FView.Tree, FView.Tree.Selected);
end;

procedure TSdResTools.TreeChange(Sender: TObject; Node: TTreeNode);
var
  It: TSdResItem;
begin
  It := FView.Selected;
  if It = nil then FPanel.StatusText := FNote
  else if It.Size = 1 then FPanel.StatusText := ResourceTitle(It) + ': 1 byte'
  else FPanel.StatusText := Format('%s: %s bytes', [ResourceTitle(It), FormatFloat('#,##0', It.Size)]);
end;

procedure TSdResTools.TreeDblClick(Sender: TObject);
begin
  if FView.Selected <> nil then FView.aResEdit.Execute;
end;

procedure TSdResTools.TreeKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Shift <> [] then Exit;
  if (Key = VK_RETURN) and (FView.Selected <> nil) then FView.aResEdit.Execute
  else if Key = VK_DELETE then FView.aResDelete.Execute
  else if Key = VK_F2 then FView.aResRename.Execute
  else Exit;
  Key := 0;
end;

procedure TSdResTools.UpdateActions;
var
  R: TSdResources;
  It: TSdResItem;
  Can: Boolean;
begin
  R := FView.Resources;
  It := FView.Selected;
  Can := (R <> nil) and R.CanWrite and not TAppBuilder(FMain).ProjectCompiler.Running;
  TAppBuilder(FMain).aResAdd.Enabled := Can;
  FView.aResNewBitmap.Enabled := Can;
  FView.aResNewIcon.Enabled := Can;
  FView.aResNewCursor.Enabled := Can;
  FView.aResNewStrings.Enabled := Can and (R.FindKind(rkStrings, 0) = nil);
  FView.aResNewManifest.Enabled := Can and (R.FindKind(rkManifest) = nil);
  FView.aResImport.Enabled := Can;
  FView.aResEdit.Enabled := Can and (It <> nil);
  FView.aResEditHex.Enabled := Can and (It <> nil) and (It.Kind in [rkData, rkManifest]) and not It.IdeManifest;
  FView.aResDelete.Enabled := Can and (It <> nil);
  FView.aResRename.Enabled := Can and (It <> nil) and (It.Kind <> rkVersion) and not It.IdeManifest;
  FView.aResExport.Enabled := (It <> nil) and (It.Kind <> rkStrings);
end;

procedure TSdResTools.Done(const Key: string);
begin
  Refresh(Key);
  UpdateActions;
end;

procedure TSdResTools.Failed(E: Exception; const Title: string; Report: Boolean);
begin
  if Report then ReportCaughtError('resources: ' + Title, E);
  MessageBox(FMain.Handle, PChar(E.Message), PChar(Title), MB_OK or MB_ICONERROR);
end;

function TSdResTools.ResourcesOf(const ProjectFile: string; out Own: Boolean): TSdResources;
begin
  Own := False;
  Result := FView.Resources;
  if (Result <> nil) and SameText(Result.ProjectFile, ProjectFile) then Exit;
  Result := TSdResources.Create(ProjectFile);
  Own := True;
  Result.Refresh;
end;

function TSdResTools.FindPage(const ProjectFile, Key: string): TSdResPage;
var
  App: TAppBuilder;
  I: Integer;
begin
  App := TAppBuilder(FMain);
  for I := 0 to App.DocCount - 1 do
    if App.Docs[I] is TSdResPage then
    begin
      Result := TSdResPage(App.Docs[I]);
      if SameText(Result.ProjectFile, ProjectFile) and (Result.Key = Key) then Exit;
    end;
  Result := nil;
end;

{ Edit shows the page open already as it is; Edit as Hex shows its bytes - a page with another editor of it goes
  first, its changes saved or let go (Cancel: it stays) }
function TSdResTools.OpenPage(R: TSdResources; It: TSdResItem; Hex: Boolean): TSdResPage;
var
  App: TAppBuilder;
  Key: string;
begin
  App := TAppBuilder(FMain);
  Key := It.Key;
  Result := FindPage(R.ProjectFile, Key);
  if Result <> nil then
  begin
    if not Hex or (Result.EditorKind = reHex) or not App.ConfirmSave(Result) then
    begin
      App.ActivatePage(Result);
      Exit;
    end;
    App.LeavePage(Result, False);
    { a save refreshed the resources' items: the item again }
    It := R.FindKey(Key);
    if It = nil then
    begin
      Result := nil;
      Exit;
    end;
  end;
  Result := MakePage(R, It, Hex, 0);
  App.ActivatePage(Result);
end;

{ New String Table: the page of a table the file does not have yet - written when it is saved with strings }
function TSdResTools.OpenNewStringTable(R: TSdResources; Language: Integer): TSdResPage;
begin
  Result := FindPage(R.ProjectFile, StringTableKey(Language));
  if Result = nil then Result := MakePage(R, nil, False, Language);
  TAppBuilder(FMain).ActivatePage(Result);
end;

{ a new page of a resource, with its tab: It's editor (Hex: its bytes), or with It nil the new string table of
  Language; raises what keeps it from being made (the page goes again) }
function TSdResTools.MakePage(R: TSdResources; It: TSdResItem; Hex: Boolean; Language: Integer): TSdResPage;
var
  App: TAppBuilder;
begin
  App := TAppBuilder(FMain);
  Result := TSdResPage.Create(App);
  App.AddPageTab(Result);
  try
    if It <> nil then Result.Open(R, It, Hex) else Result.OpenStrings(R, Language);
  except
    FreeAndNil(Result);
    raise;
  end;
  App.AddDoc(Result);
end;

{ what keeps them from the .res is said, the editor shows the place; the Resources view shows them }
function TSdResTools.SavePage(P: TSdResPage): Boolean;
var
  App: TAppBuilder;
  R: TSdResources;
  Own: Boolean;
  Msg, Key: string;
begin
  Result := False;
  App := TAppBuilder(FMain);
  Msg := P.CheckSave(True);
  if Msg <> '' then
  begin
    if P.ResKind = rkManifest then
      Msg := Format('The manifest is not saved - %s.'#13#10#13#10'Windows does not start a program whose ' +
        'manifest it cannot read.', [Msg])
    else
      Msg := Format('%s is not saved: %s', [P.Title, Msg]);
    MessageBox(App.Handle, PChar(Msg), 'Save', MB_OK or MB_ICONWARNING);
    Exit;
  end;
  R := ResourcesOf(P.ProjectFile, Own);
  try
    if not R.CanWrite then
      raise EInOutError.CreateFmt('%s is no 32-bit resource file: it is not changed.', [ExtractFileName(R.ResFile)]);
    Key := P.ApplyTo(R, True);
    P.Saved(Key);
    App.UpdateProgramIcons;
    Result := True;
  except
    on E: Exception do Failed(E, P.Title);
  end;
  if Own then R.Free;
  App.UpdatePageTab(P);
  App.UpdateStatus;
  if (App.CurrentProject <> nil) and SameText(P.ProjectFile, App.CurrentProject.FileName) then Done(P.Key);
end;

{ a copy of the file's entries, which is not written (the scratch build takes it). What would keep a page from being
  saved is a warning of the compile (a manifest Windows cannot read) }
function TSdResTools.Unsaved(const ProjectFile: string; Warnings: TStrings): string;
var
  App: TAppBuilder;
  I: Integer;
  P: TSdResPage;
  ResCopy: IOTAProjectResource;
  R: TSdResources;
  Msg: string;
begin
  Result := '';
  App := TAppBuilder(FMain);
  ResCopy := nil;
  R := nil;
  try
    for I := 0 to App.DocCount - 1 do
    begin
      if not (App.Docs[I] is TSdResPage) then Continue;
      P := TSdResPage(App.Docs[I]);
      if not SameText(P.ProjectFile, ProjectFile) or not P.Modified then Continue;
      if R = nil then
      begin
        ResCopy := OtaModules.ProjectResourceCopy(ProjectFile);
        if ResCopy = nil then Exit;
        R := TSdResources.CreateOn(ProjectFile, ResCopy);
        R.Refresh;
        if not R.CanWrite then Exit;
      end;
      Msg := P.CheckSave(False);
      if Msg <> '' then
        Warnings.Add(Format('[Warning] %s: %s - %s', [ExtractFileName(P.ResFile), P.Title, Msg]));
      P.ApplyTo(R, False);
    end;
    if R <> nil then Result := (ResCopy as ISdResFile).ResFileBytes;
  finally
    R.Free;
  end;
end;

{ Add: a new bitmap, icon or cursor (its size and colours asked; written, then its page), string table (its page:
  written when it is saved with strings), manifest (the one Project Options would write, as the project's own;
  written, then its page) }
procedure TSdResTools.AddResource(Kind: TSdResKind);
const
  IconSet: array[0..4] of Integer = (16, 24, 32, 48, 256);
var
  R: TSdResources;
  Bits, I: Integer;
  Sizes: TSdSizes;
  Scale: Boolean;
  Img: TSdImage;
  Images: TList;
  Key: string;
begin
  R := FView.Resources;
  if R = nil then Exit;
  Key := '';
  try
    case Kind of
      rkBitmap, rkIcon, rkCursor:
        begin
          { a bitmap 32 x 32 at 24 bits, an icon the usual sizes, a cursor 32 x 32 - at first }
          if Kind = rkIcon then
          begin
            SetLength(Sizes, Length(IconSet));
            for I := 0 to High(IconSet) do Sizes[I] := Point(IconSet[I], IconSet[I]);
          end
          else
          begin
            SetLength(Sizes, 1);
            Sizes[0] := Point(32, 32);
          end;
          if Kind = rkBitmap then Bits := 24 else Bits := 32;
          Scale := False;
          if not NewImageDialog(FMain, ResImageKind(Kind), Sizes, Bits, False, Scale) then Exit;
          Images := TList.Create;
          try
            for I := 0 to High(Sizes) do
            begin
              Img := TSdImage.Create(Sizes[I].X, Sizes[I].Y, Bits);
              Images.Add(Img);
              if Kind = rkBitmap then
                FillChar(Img.Pixels[0], Length(Img.Pixels) * 4, $FF)     // white
              else
                Img.Png := (Img.Width >= 256) and (Img.Height >= 256) and (Bits = 32);
            end;
            if Kind = rkBitmap then Key := R.AddBitmap(R.NewName(rkBitmap), TSdImage(Images[0]))
            else Key := R.AddImages(Kind, R.NewName(Kind), Images);
          finally
            for I := 0 to Images.Count - 1 do TObject(Images[I]).Free;
            Images.Free;
          end;
          Done(Key);
          EditResource(False);
          Exit;
        end;
      rkStrings:
        begin
          { its page: the table is written when it is saved with strings }
          OpenNewStringTable(R, 0);
          Exit;
        end;
      rkManifest:
        begin
          Key := R.AddData(RT_MANIFEST_ID, '', '1', OwnManifestText(TAppBuilder(FMain).CurrentProject));
          Done(Key);
          EditResource(False);
          Exit;
        end;
    end;
  except
    on E: Exception do Failed(E, 'Resources');
  end;
  Done(Key);
end;

procedure TSdResTools.ImportResource;
var
  R: TSdResources;
  FileName, Key: string;
begin
  R := FView.Resources;
  if R = nil then Exit;
  FileName := '';
  if not BrowseFile('Import Resource', 'Resource files (*.bmp;*.ico;*.cur;*.manifest;*.png)|' +
    '*.bmp;*.ico;*.cur;*.manifest;*.png|All files (*.*)|*.*', FileName) then Exit;
  Key := '';
  try
    Key := R.Import(FileName, ReadFileU(FileName));
  except
    on E: Exception do Failed(E, 'Import Resource', False);
  end;
  Done(Key);
end;

{ Edit: the chosen resource in its page of the file area (SdResPage) - a bitmap, an icon or a cursor in the image
  editor, a string table in its editor, a manifest of the project's own and data that is text in the text editor,
  other data (and with Hex any data or such a manifest) in the hex editor; what Project Options writes (the version
  information, D6 Studio's manifest) in Project Options }
procedure TSdResTools.EditResource(Hex: Boolean);
var
  R: TSdResources;
  It: TSdResItem;
  Title: string;
begin
  R := FView.Resources;
  It := FView.Selected;
  if (R = nil) or (It = nil) then Exit;
  if not Hex then
    case It.Kind of
      rkVersion:
        begin
          TAppBuilder(FMain).ShowProjectOptions(ProjOptionsVersionPage);
          Exit;
        end;
      rkManifest:
        if It.IdeManifest then
        begin
          TAppBuilder(FMain).ShowProjectOptions(ProjOptionsApplicationPage);
          Exit;
        end;
    end;
  Title := ResourceTitle(It);
  try
    OpenPage(R, It, Hex);
  except
    on E: Exception do Failed(E, Title);
  end;
end;

{ Delete, asked first. The version information is taken out by switching Project | Options | Version Info off, D6
  Studio's manifest by switching off what it is for - else the next compile would write them again. The resource's
  page closes with it }
procedure TSdResTools.DeleteResource;
var
  App: TAppBuilder;
  Prj: TSdProject;
  R: TSdResources;
  It: TSdResItem;
  Msg, Key: string;
  Page: TSdResPage;
begin
  App := TAppBuilder(FMain);
  Prj := App.CurrentProject;
  R := FView.Resources;
  It := FView.Selected;
  if (R = nil) or (It = nil) or (Prj = nil) then Exit;
  Key := It.Key;
  if It.Kind = rkVersion then
    Msg := 'Delete the version information? Project | Options | Version Info | Include version information is ' +
      'switched off.'
  else if It.IdeManifest then
    Msg := 'Delete the manifest? Project | Options | Application: the runtime themes and the DPI awareness are ' +
      'switched off, and Target Windows takes the system code page.'
  else if It.Kind in [rkIcon, rkCursor] then
    Msg := Format('Delete %s with its images?', [ResourceTitle(It)])
  else
    Msg := Format('Delete %s?', [ResourceTitle(It)]);
  if MessageBox(App.Handle, PChar(Msg), 'Confirm', MB_YESNO or MB_ICONQUESTION) <> IDYES then Exit;
  { the items are made anew when the view is refreshed (an activation of the IDE while the box was shown): the item
    again by its key }
  It := R.FindKey(Key);
  if It = nil then
  begin
    Done('');
    Exit;
  end;
  try
    if It.Kind = rkVersion then
    begin
      { the .res changes at once: the options follow it as a record (RecordChanged) }
      Prj.SetOptInt('Version Info', 'IncludeVerInfo', 0);
      Prj.RecordChanged;
      UpdateVersionInfo(Prj, False);
    end
    else
    begin
      if It.IdeManifest then
      begin
        Prj.SetOptInt(ThemeSection, ThemeKey, 0);
        if Prj.TargetWindows = twWindows10Utf8 then Prj.SetTargetWindows(twVista);
        Prj.SetDpiAwareness(daUnaware);
        Prj.SetExecutionLevel(elAsInvoker);
        Prj.RecordChanged;
      end;
      R.Delete(It);
    end;
  except
    on E: Exception do Failed(E, 'Resources');
  end;
  Page := FindPage(R.ProjectFile, Key);
  if Page <> nil then App.CloseDoc(Page, False);
  Done('');
end;

{ Properties: the type (data only), the name, the language }
function TSdResTools.PropsCheck(const AType, AName: string; Language: Integer; var Bad: Integer): string;
var
  R: TSdResources;
  It, Other: TSdResItem;
begin
  Result := '';
  R := FView.Resources;
  if R = nil then Exit;
  It := R.FindKey(FPropsKey);
  if It = nil then Exit;
  if It.Kind = rkStrings then
  begin
    Other := R.FindKind(rkStrings, Language);
    Bad := 2;
    if (Other <> nil) and (Other <> It) then Result := 'There is a string table in that language already.';
    Exit;
  end;
  if It.Kind = rkData then
  begin
    Bad := 0;
    Result := R.CheckType(AType);
    if Result <> '' then Exit;
  end;
  Bad := 1;
  Result := R.CheckName(AName, 'The name');
  if (Result = '') and R.Taken(It, AType, AName, Language) then
    Result := Format('There is a resource %s %s in that language already.', [It.TypeText, UpperCase(AName)]);
end;

procedure TSdResTools.RenameResource;
var
  R: TSdResources;
  It: TSdResItem;
  T, N, Key, OldKey: string;
  Lang: Integer;
  Page: TSdResPage;
begin
  R := FView.Resources;
  It := FView.Selected;
  if (R = nil) or (It = nil) then Exit;
  T := It.TypeText;
  N := It.NameText;
  if It.Kind = rkStrings then N := '';
  Lang := It.Language;
  { the items are made anew when the view is refreshed (an activation of the IDE while the dialog is shown): the
    item by its key, during the dialog and after it }
  OldKey := It.Key;
  FPropsKey := OldKey;
  try
    if not ResPropsDialog(FMain, 'Properties of ' + ResourceTitle(It), It.Kind = rkData, It.Kind <> rkStrings,
      T, N, Lang, PropsCheck) then Exit;
  finally
    FPropsKey := '';
  end;
  It := R.FindKey(OldKey);
  if It = nil then Exit;
  Key := OldKey;
  try
    Key := R.Rename(It, T, N, Lang);
  except
    on E: Exception do Failed(E, 'Resources');
  end;
  Done(Key);
  { its page has its new name }
  Page := FindPage(R.ProjectFile, OldKey);
  It := R.FindKey(Key);
  if (Page <> nil) and (It <> nil) and (Key <> OldKey) then
  begin
    Page.Renamed(It);
    TAppBuilder(FMain).UpdatePageTab(Page);
  end;
end;

{ Export: the resource as a file - a bitmap .bmp, an icon .ico, a cursor .cur, a manifest .manifest, data as it is }
procedure TSdResTools.ExportResource;
var
  R: TSdResources;
  It: TSdResItem;
  Bytes, Ext, FileName: string;
begin
  R := FView.Resources;
  It := FView.Selected;
  if (R = nil) or (It = nil) then Exit;
  try
    Bytes := R.ExportData(It, Ext);
    FileName := It.NameText + Ext;
    if not BrowseFile('Export ' + ResourceTitle(It), Format('%s files (*%s)|*%s|All files (*.*)|*.*',
      [UpperCase(Copy(Ext, 2, MaxInt)), Ext, Ext]), FileName, bfSave, Copy(Ext, 2, MaxInt)) then Exit;
    WriteFileU(FileName, Bytes);
  except
    on E: Exception do Failed(E, 'Export', False);
  end;
end;

{ its tool bar (Add | Edit, Delete | Export), its menu and the Add menu }
procedure TSdResTools.Act(Sender: TObject);
var
  P: TPoint;
begin
  if Sender = TAppBuilder(FMain).aResAdd then
  begin
    { the kinds to add, under the tool button (from the view's menu: its Add submenu) }
    P := FView.tbResAdd.ClientToScreen(Point(0, FView.tbResAdd.Height));
    FView.ResAddMenu.Popup(P.X, P.Y);
  end
  else if Sender = FView.aResNewBitmap then AddResource(rkBitmap)
  else if Sender = FView.aResNewIcon then AddResource(rkIcon)
  else if Sender = FView.aResNewCursor then AddResource(rkCursor)
  else if Sender = FView.aResNewStrings then AddResource(rkStrings)
  else if Sender = FView.aResNewManifest then AddResource(rkManifest)
  else if Sender = FView.aResImport then ImportResource
  else if Sender = FView.aResEdit then EditResource(False)
  else if Sender = FView.aResEditHex then EditResource(True)
  else if Sender = FView.aResDelete then DeleteResource
  else if Sender = FView.aResRename then RenameResource
  else if Sender = FView.aResExport then ExportResource
  else if Sender = FView.aResStatusBar then FPanel.ShowStatus := not FPanel.ShowStatus;
end;

end.
