{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDesktops;

{ D6 Studio - the desktops for the main window: the arrangement of the dock's views saved under a name ([Desktops],
  [Desktop:<name>]), the current one and the one shown, the debug desktop shown while the debugger runs and the
  arrangement it gives way to, D6 Studio's two desktops (the Default Layout and the Debug Layout) and Reset Layout,
  the title bar's box of the desktops and its Save Current Desktop button (TSdCaptionButtons of SdCaptionBar), the desktops'
  menu, and View | Desktops' commands. The main form
  (SdMain's TAppBuilder) owns one TSdDesktops. }

interface

uses
  Classes, Forms, IniFiles, SdCaptionBar;

type
  TSdDesktops = class
  private
    FMain: TForm;                  // the main form (TAppBuilder: this unit's interface cannot name it)
    FBox: TSdCaptionButton;        // the current desktop on the title bar, its menu DesktopsMenu
    FSaveBox: TSdCaptionButton;    // right of it: Save Current Desktop
    FDebugShown: Boolean;          // the debug desktop is shown
    FShown: string;                // the saved desktop shown, as the title bar's box says ('': none)
    FBeforeDebug: string;          // ... before the debug desktop was shown, shown again after it
    FDefault: TMemIniFile;         // D6 Studio's own layout, [Default], and its Debug Layout, [Debug] (Reset Layout)
    { a saved desktop shown - the debug desktop and the way back from it: the current one stays what the user chose
      (False: no such desktop) }
    function ShowNamed(const Name: string): Boolean;
    { the saved desktop shown is Name ('': none): the title bar's box and the menu's check follow }
    procedure ShowName(const Name: string);
    { the Desktops dialog's handlers: the desktop shown and the debug desktop }
    procedure State(out Shown, Debug: string);
    procedure WritePresets(Always: Boolean);
    procedure Execute(Sender: TObject);
  public
    constructor Create(Main: TForm);
    destructor Destroy; override;
    { the title bar's box of the desktops, showing the current one }
    procedure MakeBox;
    { D6 Studio's own layout as the dock has it now, before a saved one replaces it, and the Debug Layout made from
      it (TAppBuilder.ArrangeForDebugging); D6 Studio's two desktops written where they are not yet }
    procedure MakePresets;
    { the dock's arrangement saved as the desktop Name, the current one from now on ('.' first: D6 Studio's own) }
    procedure Save(const Name: string);
    { the user's choice (the Desktops dialog, the menu, IDE Insight): the desktop shown and the current one from now
      on }
    procedure Load(const Name: string);
    { a saved desktop goes; it is no longer the current one, nor the debug desktop }
    procedure Delete(const Name: string);
    { the desktop shown while the debugger runs ('': none) }
    procedure SetDebug(const Name: string);
    { a saved desktop under another name: its arrangement and its roles go with it }
    procedure Rename(const OldName, NewName: string);
    { D6 Studio's default layout on screen, and its two desktops D6 Studio's again }
    procedure Reset;
    { the saved desktops, sorted }
    procedure Names(L: TStringList);
    { View | Desktops | Desktops... and the title bar's box: the dialog of the saved desktops }
    procedure Dialog;
    { the menu of the desktops (DesktopsMenu's OnPopup) }
    procedure MenuPopup;
    { an arrangement that is no saved desktop shown (a project's desktop file): the title bar's box and the menu name
      none; the current desktop stays the user's }
    procedure ShowUnnamed;
    { the debugger runs (Active) or stopped: the debug desktop shown, or the arrangement before it }
    procedure DebugChanged(Active: Boolean);
    { View | Desktops' commands: Desktops..., Reset Layout, Save Desktop, Delete Saved Desktop, Select Debug
      Desktop (Sender) }
    procedure Act(Sender: TObject);
  end;

implementation

uses
  SysUtils, Menus, ActnList, SdMain, SdUI, SdSettings, SdDialogs;

const
  DefaultLayoutName = 'Default Layout';
  DebugLayoutName = 'Debug Layout';

constructor TSdDesktops.Create(Main: TForm);
begin
  inherited Create;
  FMain := Main;
end;

destructor TSdDesktops.Destroy;
begin
  FDefault.Free;                   // the box is the main form's
  inherited Destroy;
end;

procedure TSdDesktops.MakeBox;
var
  App: TAppBuilder;
begin
  App := TAppBuilder(FMain);
  { left of the caption buttons: its menu takes another }
  FBox := TSdCaptionButton.CreateFor(App);
  FBox.Menu := App.DesktopsMenu;
  FBox.DropArrow := True;
  FBox.MinWidth := 7;
  FBox.MaxWidth := 16;
  FBox.EmptyText := NoDesktopName;
  { between the box and the caption buttons: the icon font's Download - a line glyph, as the caption
    buttons' are, that stays sharp at their 10 px where its floppy disk does not -, else the word }
  FSaveBox := TSdCaptionButton.CreateFor(App, -1);
  FSaveBox.Glyph := WideChar($E896);
  FSaveBox.Action := App.aSaveCurrentDesktop;
  if UIIconFontFace = '' then FSaveBox.Text := 'Save';
  ShowName(Settings.ReadString('Desktops', '.Current', ''));
end;

procedure TSdDesktops.MakePresets;
var
  App: TAppBuilder;
begin
  App := TAppBuilder(FMain);
  FDefault := TMemIniFile.Create('');
  App.MainDock.Save(FDefault, 'Default');
  App.ArrangeForDebugging;
  App.MainDock.Save(FDefault, 'Debug');
  App.MainDock.Load(FDefault, 'Default');
  WritePresets(False);
end;

procedure TSdDesktops.Save(const Name: string);
begin
  TAppBuilder(FMain).MainDock.Save(Settings, 'Desktop:' + Name);
  Settings.WriteString('Desktops', Name, '1');
  if Copy(Name, 1, 1) = '.' then Exit;      // D6 Studio's own: the layout before debugging
  Settings.WriteString('Desktops', '.Current', Name);
  ShowName(Name);
end;

procedure TSdDesktops.Load(const Name: string);
begin
  if not ShowNamed(Name) or (Copy(Name, 1, 1) = '.') then Exit;
  Settings.WriteString('Desktops', '.Current', Name);
  ShowName(Name);
end;

function TSdDesktops.ShowNamed(const Name: string): Boolean;
begin
  Result := (Name <> '') and Settings.ValueExists('Desktops', Name);
  if Result then TAppBuilder(FMain).LoadArrangement('Desktop:' + Name);
end;

procedure TSdDesktops.Delete(const Name: string);
begin
  Settings.DeleteKey('Desktops', Name);
  Settings.EraseSection('Desktop:' + Name);
  if SameText(Settings.ReadString('Desktops', '.Current', ''), Name) then Settings.DeleteKey('Desktops', '.Current');
  if SameText(Settings.ReadString('Desktops', '.Debug', ''), Name) then Settings.DeleteKey('Desktops', '.Debug');
  if SameText(FBeforeDebug, Name) then FBeforeDebug := '';
  if SameText(FShown, Name) then ShowName('');
end;

procedure TSdDesktops.SetDebug(const Name: string);
begin
  if Name = '' then Settings.DeleteKey('Desktops', '.Debug')
  else Settings.WriteString('Desktops', '.Debug', Name);
end;

procedure TSdDesktops.Dialog;
var
  H: TDesktopHandlers;
begin
  H.Names := Names;
  H.State := State;
  H.Apply := Load;
  H.Save := Save;
  H.Delete := Delete;
  H.SetDebug := SetDebug;
  H.Rename := Rename;
  H.Reset := Reset;
  DesktopsDialog(FMain, H);
end;

procedure TSdDesktops.State(out Shown, Debug: string);
begin
  Shown := FShown;
  Debug := Settings.ReadString('Desktops', '.Debug', '');
end;

{ (one not taken, or the same in another case): the current one, the debug desktop, the one shown }
procedure TSdDesktops.Rename(const OldName, NewName: string);
begin
  if (NewName = '') or not Settings.ValueExists('Desktops', OldName) then Exit;
  { a name that differs only in case is the same section and key }
  CopyIniSection(Settings, 'Desktop:' + OldName, Settings, 'Desktop:' + NewName);
  if not SameText(OldName, NewName) then Settings.EraseSection('Desktop:' + OldName);
  Settings.DeleteKey('Desktops', OldName);
  Settings.WriteString('Desktops', NewName, '1');
  if SameText(Settings.ReadString('Desktops', '.Current', ''), OldName) then
    Settings.WriteString('Desktops', '.Current', NewName);
  if SameText(Settings.ReadString('Desktops', '.Debug', ''), OldName) then
    Settings.WriteString('Desktops', '.Debug', NewName);
  if SameText(FBeforeDebug, OldName) then FBeforeDebug := NewName;
  if SameText(FShown, OldName) then ShowName(NewName);
end;

{ D6 Studio's own layout (as it is when there are no settings), on screen and at the next start: the layout saved
  last ([Panes]) goes - the start without Autosave Desktop would show it -, and the Default Layout desktop, which
  is that layout, becomes the desktop shown and the current one. While the debug desktop is shown, the layout it
  gives way to when the debugger stops is the default as well; otherwise the one kept from before a debug session
  goes. The named desktops stay, and the Default Layout and the Debug Layout are D6 Studio's again }
procedure TSdDesktops.Reset;
begin
  TAppBuilder(FMain).LoadArrangement('Default', FDefault);
  Settings.EraseSection(PaneSection);
  if FDebugShown then
  begin
    Save('.Saved');
    FBeforeDebug := DefaultLayoutName;
  end
  else
    Delete('.Saved');
  WritePresets(True);
  Settings.WriteString('Desktops', '.Current', DefaultLayoutName);
  ShowName(DefaultLayoutName);
end;

{ D6 Studio's two desktops, ordinary saved ones: the Default Layout, its own layout ([Default]), and the Debug Layout
  (ArrangeForDebugging, [Debug]) - made once, at the first start that has them (a desktop of the user's of that name
  stays as it is), and made again by Reset Layout (Always). The Debug Layout made becomes the debug desktop where
  none is chosen; the Default Layout made becomes the current desktop where none is and no layout was saved last
  ([Panes]) - a new installation, which starts with the default layout then, names it (FormCreate shows the current
  desktop after CreatePanes) }
procedure TSdDesktops.WritePresets(Always: Boolean);

  function Put(const Name, Section: string): Boolean;
  begin
    Result := Always or not Settings.ValueExists('Desktops', Name);
    if not Result then Exit;
    CopyIniSection(FDefault, Section, Settings, 'Desktop:' + Name);
    Settings.WriteString('Desktops', Name, '1');
  end;

begin
  if not Always and Settings.ValueExists('Desktops', '.Layouts') then Exit;
  if Put(DefaultLayoutName, 'Default') and (Settings.ReadString('Desktops', '.Current', '') = '') and
    not Settings.SectionExists(PaneSection) then
    Settings.WriteString('Desktops', '.Current', DefaultLayoutName);
  if Put(DebugLayoutName, 'Debug') and (Settings.ReadString('Desktops', '.Debug', '') = '') then
    SetDebug(DebugLayoutName);
  Settings.WriteString('Desktops', '.Layouts', '1');
end;

{ the title bar's box's menu: the saved desktops, the one shown checked (the debug desktop while the debugger runs) - choosing one is the Desktops dialog's Load: shown, and
  the current desktop from now on -, then View | Desktops' commands }
procedure TSdDesktops.MenuPopup;
var
  App: TAppBuilder;
  L: TStringList;
  I: Integer;
  A: TAction;
begin
  App := TAppBuilder(FMain);
  App.DesktopsMenu.Items.Clear;
  App.ClearActions(App.DesktopActions);
  L := TStringList.Create;
  try
    Names(L);
    for I := 0 to L.Count - 1 do
    begin
      A := App.NewAction(App.DesktopActions, UINoAccel(L[I]), L[I], I, Execute);
      A.Checked := SameText(L[I], FShown);
      App.NewActionItem(App.DesktopsMenu.Items, A);
    end;
    { as Run's drop-down says it: nothing to choose }
    if L.Count = 0 then App.NewNoteItem(App.DesktopsMenu.Items, App.DesktopActions, '(none)', Execute);
  finally
    L.Free;
  end;
  App.DesktopsMenu.Items.Add(NewLine);
  App.NewActionItem(App.DesktopsMenu.Items, App.aDesktops);
  App.NewActionItem(App.DesktopsMenu.Items, App.ViewSaveDesktopCommand);
  App.NewActionItem(App.DesktopsMenu.Items, App.aSaveCurrentDesktop);
  App.NewActionItem(App.DesktopsMenu.Items, App.ViewDeleteDesktopCommand);
  App.NewActionItem(App.DesktopsMenu.Items, App.ViewRuntimeDesktopCommand);
  App.DesktopsMenu.Items.Add(NewLine);
  App.NewActionItem(App.DesktopsMenu.Items, App.aResetLayout);
end;

procedure TSdDesktops.ShowName(const Name: string);
begin
  FShown := Name;
  if FBox <> nil then FBox.Text := Name;
  { Save Current Desktop needs a saved desktop shown }
  TAppBuilder(FMain).aSaveCurrentDesktop.Enabled := Name <> '';
end;

procedure TSdDesktops.ShowUnnamed;
begin
  ShowName('');
end;

procedure TSdDesktops.Execute(Sender: TObject);
begin
  Load(TAction(Sender).Hint);
end;

{ ([Desktops]; .Current and .Debug are not desktops) }
procedure TSdDesktops.Names(L: TStringList);
var
  I: Integer;
begin
  Settings.ReadSection('Desktops', L);
  for I := L.Count - 1 downto 0 do
    if Copy(L[I], 1, 1) = '.' then L.Delete(I);
  L.Sort;
end;

{ View | Desktops | Set Debug Desktop: that arrangement while the debugger runs, then the one before }
procedure TSdDesktops.DebugChanged(Active: Boolean);
var
  D: string;
begin
  if Active and not FDebugShown then
  begin
    D := Settings.ReadString('Desktops', '.Debug', '');
    if (D <> '') and Settings.ValueExists('Desktops', D) then
    begin
      Save('.Saved');
      ShowNamed(D);               // the current desktop stays the user's ([Desktops] .Current)
      FDebugShown := True;
      FBeforeDebug := FShown;
      ShowName(D);
    end;
  end
  else if not Active and FDebugShown then
  begin
    ShowNamed('.Saved');
    FDebugShown := False;
    ShowName(FBeforeDebug);
  end;
end;

procedure TSdDesktops.Act(Sender: TObject);
var
  App: TAppBuilder;
  L, Sel: TStringList;
  I: Integer;
  S: string;
begin
  App := TAppBuilder(FMain);
  if Sender = App.aDesktops then Dialog
  else if Sender = App.aSaveCurrentDesktop then
  begin
    { the Desktops dialog's Update for the desktop shown }
    if (FShown <> '') and ConfirmUpdateDesktop(App.Handle, FShown) then Save(FShown);
  end
  else if Sender = App.aResetLayout then
  begin
    if ConfirmResetLayout(App.Handle) then Reset;
  end
  else if (Sender = App.ViewSaveDesktopCommand) or (Sender = App.ViewDeleteDesktopCommand) or
    (Sender = App.ViewRuntimeDesktopCommand) then
  begin
    { Delphi's Save Desktop, Delete Saved Desktop and Select debug desktop }
    L := TStringList.Create;
    try
      Names(L);
      if Sender = App.ViewSaveDesktopCommand then
      begin
        S := Settings.ReadString('Desktops', '.Current', '');
        if DesktopDialog(App, False, L, S) and (Copy(S, 1, 1) <> '.') then Save(S);
      end
      else if Sender = App.ViewRuntimeDesktopCommand then
      begin
        S := Settings.ReadString('Desktops', '.Debug', '');
        if DesktopDialog(App, True, L, S) then SetDebug(S);
      end
      else if L.Count > 0 then
      begin
        { Delphi's Delete Saved Desktop: every desktop selected there }
        Sel := TStringList.Create;
        try
          if DesktopDeleteDialog(App, L, Sel) then
            for I := 0 to Sel.Count - 1 do Delete(Sel[I]);
        finally
          Sel.Free;
        end;
      end;
    finally
      L.Free;
    end;
  end;
end;

end.
