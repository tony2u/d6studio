{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit SdBaselineTools;

{ D6 Studio - TSdBaselineTools: what the main window's commands that look through a whole project against its baseline
  share - Project | Inspect Project (SdInspectTools), Project | Find Duplicate Code (SdDuplicateTools): the runs
  (SdProjectRun) of the active project or of the group's, their view and its status line, the baseline accepted, written
  and read again. A descendant has the run, the view and the commands. }

interface

uses
  Classes, Forms, SdDock, SdProject, SdProjectRun;

type
  TSdBaselineTools = class
  private
    FMain: TForm;                    // the main form (TAppBuilder: this unit's interface cannot name it)
    FPanel: TSdDockPanel;
    FRuns: TList;                    // TSdProjectRun
    FGroup: Boolean;                 // the last run was the group's
    function NewRun(P: TSdProject; var Problems: string): TSdProjectRun;
  protected
    Prefix: string;                  // Step's: the project of the group being looked at
    { the command's name: its message boxes' title }
    function Title: string; virtual; abstract;
    { one of the results, for a count }
    function Noun: string; virtual; abstract;
    { the projects a run looks at, one after another (by default: the group's, else the active one) }
    procedure ListProjects(Group: Boolean; Projects: TList); virtual;
    function CreateRun(P: TSdProject; Group: Boolean): TSdProjectRun; virtual; abstract;
    { False: stopped }
    function DoRun(R: TSdProjectRun): Boolean; virtual; abstract;
    procedure ShowRuns(Runs: TList); virtual; abstract;
    { R's part of the status line }
    function StateOf(R: TSdProjectRun): string; virtual; abstract;
    { the view docked: a tab of Group's in Dock, hidden }
    procedure TakePanel(Panel: TSdDockPanel; Dock: TSdDock);
    procedure Step(Done, Total: Integer; const UnitName: string; var Cancel: Boolean);
    procedure Run(Group: Boolean);
    { the runs shown made again }
    procedure Again;
    { the view's rows and the status line for the runs as they are }
    procedure ShowState;
    procedure Refresh;
    { R's baseline is the file's still: a command may change it (else it is read again, and said) }
    function Fresh(R: TSdProjectRun): Boolean;
    { R's baseline written; a file that cannot be written leaves what it holds }
    function Save(R: TSdProjectRun): Boolean;
    procedure ReadAgain(R: TSdProjectRun);
    procedure AcceptAll;
    function CanRun: Boolean;
    function CanRunGroup: Boolean;
    property Runs: TList read FRuns;
    property Main: TForm read FMain;
  public
    constructor Create(AMain: TForm);
    destructor Destroy; override;
    { another command of the IDE wrote the baseline file FileName }
    procedure BaselineWritten(const FileName: string);
    property Panel: TSdDockPanel read FPanel;
  end;

implementation

uses
  Windows, SysUtils, Controls, SdMain, SdProjectGroup, SdProjectInspect, SdRefactor, SdHash;

function M(F: TForm): TAppBuilder;
begin
  Result := TAppBuilder(F);
end;

constructor TSdBaselineTools.Create(AMain: TForm);
begin
  inherited Create;
  FMain := AMain;
  FRuns := TList.Create;
end;

destructor TSdBaselineTools.Destroy;
begin
  FreeObjects(FRuns);
  FRuns.Free;
  inherited Destroy;
end;

procedure TSdBaselineTools.TakePanel(Panel: TSdDockPanel; Dock: TSdDock);
begin
  FPanel := Panel;
  FPanel.ShowStatus := True;
  Dock.HidePanel(FPanel);
end;

procedure TSdBaselineTools.Step(Done, Total: Integer; const UnitName: string; var Cancel: Boolean);
begin
  Cancel := M(FMain).RunStep(FPanel, Format('%s%d of %d: %s - Esc stops', [Prefix, Done + 1, Total, UnitName]));
end;

function TSdBaselineTools.CanRun: Boolean;
begin
  Result := M(FMain).CurrentProject <> nil;
end;

function TSdBaselineTools.CanRunGroup: Boolean;
begin
  Result := (M(FMain).OpenGroup <> nil) and (M(FMain).OpenGroup.AllCount > 1);
end;

procedure TSdBaselineTools.ListProjects(Group: Boolean; Projects: TList);
var
  I: Integer;
begin
  if Group and (M(FMain).OpenGroup <> nil) then
    for I := 0 to M(FMain).OpenGroup.AllCount - 1 do
      if M(FMain).OpenGroup.AllProject(I) <> nil then Projects.Add(M(FMain).OpenGroup.AllProject(I));
  if Projects.Count = 0 then Projects.Add(M(FMain).CurrentProject);
end;

{ a run of P; nil - a line of Problems - when its baseline cannot be read: the project is left out, never looked at as
  if nothing had been accepted }
function TSdBaselineTools.NewRun(P: TSdProject; var Problems: string): TSdProjectRun;
begin
  Result := nil;
  try
    Result := CreateRun(P, FGroup);
  except
    on E: EInspectBaseline do
      Problems := Problems + Format('%s: %s'#13#10, [ChangeFileExt(P.FileName, BaselineExt), E.Message]);
    on E: EInOutError do Problems := Problems + E.Message + #13#10;
  end;
end;

procedure TSdBaselineTools.Run(Group: Boolean);
var
  Projects, Done: TList;
  I: Integer;
  R: TSdProjectRun;
  P: TSdProject;
  T0: Cardinal;
  Problems: string;
  Stopped: Boolean;
begin
  if M(FMain).CurrentProject = nil then Exit;
  FGroup := Group;
  Projects := TList.Create;
  Done := TList.Create;
  Problems := '';
  Stopped := False;
  T0 := GetTickCount;
  try
    ListProjects(Group, Projects);
    M(FMain).ViewDockPanel(FPanel);
    M(FMain).RunStepsBegin;
    Screen.Cursor := crHourGlass;
    try
      for I := 0 to Projects.Count - 1 do
      begin
        P := TSdProject(Projects[I]);
        if Projects.Count > 1 then Prefix := P.Name + ', unit ' else Prefix := 'Unit ';
        R := NewRun(P, Problems);
        if R = nil then Continue;
        Done.Add(R);
        R.CI.OnGetPendingUses := M(FMain).CodeInsightEngine.OnGetPendingUses;
        if not DoRun(R) then
        begin
          Stopped := True;
          Break;
        end;
      end;
    finally
      Screen.Cursor := crDefault;
    end;
    if Stopped then
    begin
      { the results of before stay }
      FreeObjects(Done);
      FPanel.StatusText := 'Stopped';
      Exit;
    end;
    { no project could be looked at (its baseline cannot be read): the results of before stay }
    if Done.Count > 0 then
    begin
      ShowRuns(Done);
      FreeObjects(FRuns);
      FRuns.Assign(Done);
    end;
    ShowState;
    if Done.Count > 0 then
      FPanel.StatusText := FPanel.StatusText + Format(' (%.1f s)', [(GetTickCount - T0) / 1000]);
  finally
    Done.Free;
    Projects.Free;
  end;
  if Problems <> '' then
    MessageBox(FMain.Handle, PChar('The baseline could not be read:'#13#10#13#10 + Problems), PChar(Title),
      MB_OK or MB_ICONWARNING);
end;

procedure TSdBaselineTools.Again;
begin
  Run(FGroup);
end;

procedure TSdBaselineTools.ShowState;
var
  I: Integer;
  S: string;
  R: TSdProjectRun;
begin
  S := '';
  for I := 0 to FRuns.Count - 1 do
  begin
    R := TSdProjectRun(FRuns[I]);
    if S <> '' then S := S + '; ';
    if FRuns.Count > 1 then S := S + R.ProjectName + ': ';
    S := S + StateOf(R);
  end;
  FPanel.StatusText := S;
end;

procedure TSdBaselineTools.Refresh;
begin
  ShowRuns(FRuns);
  ShowState;
end;

{ R's baseline as the file has it, and the results' states by it; a file that is no baseline: said, none }
procedure TSdBaselineTools.ReadAgain(R: TSdProjectRun);
begin
  try
    R.LoadBaseline;
  except
    on E: Exception do
    begin
      if not ((E is EInspectBaseline) or (E is EInOutError)) then raise;
      MessageBox(FMain.Handle, PChar(R.BaselineFile + ': ' + E.Message), PChar(Title), MB_OK or MB_ICONWARNING);
    end;
  end;
  R.Compare;
  Refresh;
end;

{ the user chooses again after a change from outside - an update from version control is never written over }
function TSdBaselineTools.Fresh(R: TSdProjectRun): Boolean;
begin
  Result := not R.BaselineChanged;
  if Result then Exit;
  ReadAgain(R);
  MessageBox(FMain.Handle, PChar(R.BaselineFile + ' has changed since it was read. The results are compared with it ' +
    'again: choose the command again.'), PChar(Title), MB_OK or MB_ICONINFORMATION);
end;

function TSdBaselineTools.Save(R: TSdProjectRun): Boolean;
begin
  Result := False;
  try
    R.SaveBaseline;
    Result := True;
  except
    on E: EInOutError do
    begin
      MessageBox(FMain.Handle, PChar(E.Message), PChar(Title), MB_OK or MB_ICONERROR);
      ReadAgain(R);
    end;
  end;
  if Result then M(FMain).BaselineWritten(Self, R.BaselineFile);
end;

procedure TSdBaselineTools.BaselineWritten(const FileName: string);
var
  I: Integer;
begin
  for I := 0 to FRuns.Count - 1 do
    if SameText(TSdProjectRun(FRuns[I]).BaselineFile, FileName) then ReadAgain(TSdProjectRun(FRuns[I]));
end;

procedure TSdBaselineTools.AcceptAll;
var
  I, N: Integer;
  S: string;
  R: TSdProjectRun;
begin
  if FRuns.Count = 0 then Exit;
  N := 0;
  S := '';
  for I := 0 to FRuns.Count - 1 do
    if not Fresh(TSdProjectRun(FRuns[I])) then Exit;
  for I := 0 to FRuns.Count - 1 do
  begin
    R := TSdProjectRun(FRuns[I]);
    Inc(N, R.CountNew);
    S := S + #13#10 + R.BaselineFile;
  end;
  if MessageBox(FMain.Handle, PChar(Format('Accept everything found as the baseline (%s)? From then on only what ' +
    'comes after it is new. It is written to:'#13#10'%s', [CountText(N, 'new ' + Noun), S])), PChar(Title),
    MB_YESNO or MB_ICONQUESTION) <> IDYES then Exit;
  for I := 0 to FRuns.Count - 1 do
  begin
    R := TSdProjectRun(FRuns[I]);
    R.AcceptAll;
    if Save(R) then R.Compare;
  end;
  Refresh;
end;

end.
