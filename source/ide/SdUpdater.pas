{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdUpdater;

{ D6 Studio - its updates for the main window: the check for a newer release (SdUpdate's thread) at start-up and by
  Help | Check for Updates, the newer release's dialog (SdUpdateDlg) - shown at once for the command, once D6 Studio
  is active and free for the check at start-up -, the setup it downloaded, which D6Studio.dpr starts once D6 Studio
  has closed, and the release notes at a newer version's first start. The main form (SdMain's TAppBuilder) owns one
  TSdUpdater. }

interface

uses
  Classes, Forms, SdUpdate;

type
  TSdUpdater = class
  private
    FMain: TForm;                  // the main form (TAppBuilder: this unit's interface cannot name it)
    FCheck: TSdUpdateCheck;        // the check that runs, nil when none
    FFound: Boolean;               // it found a newer release: its dialog shows once the window is idle and enabled
    FRelease: TSdRelease;          // ... that release
    FShowing: Boolean;             // its dialog is open: a second WM_SDSHOWUPDATE is dropped
    FSetup: string;                // closing to run this release's setup: D6Studio.dpr starts it
    procedure CheckEnded(Sender: TObject);
    procedure CheckFailed(const Error: string);   // Help | Check for Updates could not check
  public
    constructor Create(Main: TForm);
    { the check in the background: Manual (Help | Check for Updates) reports every result, else it runs only when it
      is due (SdUpdate.UpdateCheckDue) and reports only a newer release }
    procedure Check(Manual: Boolean);
    { the main window is idle: a newer release the check at start-up found gets its dialog once D6 Studio is the
      active program and no dialog of its own is open }
    procedure Idle;
    { the newer release's dialog (WM_SDSHOWUPDATE) }
    procedure ShowRelease;
    { the first start of a version newer than the one that last ran with these settings: its release notes }
    procedure ShowNotesAfterUpdate;
    { the main window did not close: no setup starts }
    procedure CloseCancelled;
    property Setup: string read FSetup;
  end;

implementation

uses
  Windows, Messages, SysUtils, SdMain, SdUI, SdSettings, SdFileNames, SdEnvOptions, SdEditorPage, SdUpdateDlg;

constructor TSdUpdater.Create(Main: TForm);
begin
  inherited Create;
  FMain := Main;
end;

procedure TSdUpdater.Check(Manual: Boolean);
var
  App: TAppBuilder;
begin
  if FCheck <> nil then Exit;
  App := TAppBuilder(FMain);
  if not HasUpdateChannel then
  begin
    { a build with no feed of its own (D6 Studio): nothing to ask, and no silent failure }
    if Manual then
      MessageBox(FMain.Handle, PChar(Format('%s has no update feed of its own.'#13#10#13#10 +
        'Get a new build from where this one came from.', [AppTitle])), AppTitle,
        MB_OK or MB_ICONINFORMATION);
    Exit;
  end;
  if not Manual then
  begin
    if not UpdateCheckDue then Exit;
    { a setup that a former update downloaded has run by now }
    RemoveUpdateFolder;
  end
  else if IDE <> nil then
    IDE.ShowStatus('Checking for updates...');
  App.aCheckUpdates.Enabled := False;
  try
    FCheck := TSdUpdateCheck.Create(Manual, CheckEnded);
  except
    { no thread: the command reports it, the check at start-up says nothing (as when it fails) }
    on E: Exception do
    begin
      App.aCheckUpdates.Enabled := True;
      if not Manual then Exit;
      if IDE <> nil then IDE.ShowStatus('');
      CheckFailed(E.Message);
    end;
  end;
end;

procedure TSdUpdater.CheckFailed(const Error: string);
begin
  MessageBox(FMain.Handle, PChar('D6 Studio could not check for updates.'#13#10#13#10 + Error), AppTitle,
    MB_OK or MB_ICONERROR);
end;

{ the check's OnTerminate, in the main thread. An automatic check that failed says nothing and runs again at the
  next start }
procedure TSdUpdater.CheckEnded(Sender: TObject);
var
  C: TSdUpdateCheck;
  Msg: string;
begin
  C := Sender as TSdUpdateCheck;
  FCheck := nil;
  TAppBuilder(FMain).aCheckUpdates.Enabled := True;
  if C.Manual and (IDE <> nil) then IDE.ShowStatus('');
  if TAppBuilder(FMain).IsClosing then Exit;
  if C.Error <> '' then
  begin
    if C.Manual then CheckFailed(C.Error);
    Exit;
  end;
  if C.HasRelease and IsNewerRelease(C.Release) then
  begin
    FRelease := C.Release;
    { Help | Check for Updates answers at once; the automatic check waits until Idle finds D6 Studio active and free.
      The check is not marked done: a release still to install is looked for again at the next start, so its
      dialog comes back until the release is installed }
    if C.Manual then PostMessage(FMain.Handle, WM_SDSHOWUPDATE, 0, 0)
    else FFound := True;
  end
  else
  begin
    if not C.Manual then UpdateCheckDone;
    if C.Manual then
    begin
      { nothing newer: the running version is the latest release's, or a build newer than it }
      if not C.HasRelease then Msg := 'No release of D6 Studio with a setup was found.'
      else if CompareVersions(CurrentVersion, C.Release.Version) > 0 then
        Msg := Format('This D6 Studio (%s) is newer than the latest release (%s).', [CurrentVersion, C.Release.Version])
      else
        Msg := Format('You have the latest version of D6 Studio (%s).', [CurrentVersion]);
      MessageBox(FMain.Handle, PChar(Msg), AppTitle, MB_OK or MB_ICONINFORMATION);
    end;
  end;
end;

procedure TSdUpdater.Idle;
begin
  if FFound and not TAppBuilder(FMain).IsClosing and Application.Active and IsWindowEnabled(FMain.Handle) then
  begin
    FFound := False;
    PostMessage(FMain.Handle, WM_SDSHOWUPDATE, 0, 0);
  end;
end;

{ with its setup downloaded and checked, D6 Studio closes as File | Exit does (modified files are asked about) and
  D6Studio.dpr starts the setup. The dialog shows once for both checks: a release the automatic check still holds is
  dropped with it }
procedure TSdUpdater.ShowRelease;
var
  Setup: string;
  OK: Boolean;
begin
  FFound := False;
  if TAppBuilder(FMain).IsClosing or FShowing then Exit;
  FShowing := True;
  try
    OK := TUpdateDlg.Execute(FMain, FRelease, Setup);
  finally
    FShowing := False;
  end;
  if OK then
  begin
    FSetup := Setup;
    PostMessage(FMain.Handle, WM_CLOSE, 0, 0);
  end;
end;

{ ([Updates] LastVersion; none: a new installation's first start): the release notes beside the EXE on their Preview
  tab at the version's heading, while Environment Options asks for it. Never in the test instance, nor when the start
  ends in a restart: the next start shows them }
procedure TSdUpdater.ShowNotesAfterUpdate;
const
  Key = 'LastVersion';
var
  App: TAppBuilder;
  Version, Last, Notes: string;
begin
  App := TAppBuilder(FMain);
  if UITestMode or App.RestartWanted or Application.Terminated then Exit;
  Version := CurrentVersion;
  Last := Settings.ReadString(UpdateSection, Key, '');
  if Last = Version then Exit;
  Settings.WriteString(UpdateSection, Key, Version);
  SaveSettings;
  { an older version (a setup of one run over this one) is remembered, not announced }
  if (Last <> '') and (CompareVersions(Version, Last) < 0) then Exit;
  if not EnvOptions.ShowReleaseNotes then Exit;
  Notes := App.ReleaseNotesFile;
  if FileExistsU(Notes) then App.ShowReleaseNotes(Notes, Version);
end;

procedure TSdUpdater.CloseCancelled;
begin
  FSetup := '';
end;

end.
