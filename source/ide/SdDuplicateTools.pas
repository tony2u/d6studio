{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit SdDuplicateTools;

{ D6 Studio - Project | Find Duplicate Code for the main window: the search of the active project, or of every project of
  the group together (SdDuplicateRun), its view (SdDuplicatesView), and a change taken over from one copy into another
  as a refactoring's change in the Refactorings view. The main form (SdMain's TAppBuilder) owns one
  TSdDuplicateTools. }

interface

uses
  Classes, Forms, SdDock, SdProject, SdProjectRun, SdDuplicateRun, SdDuplicatesView, SdTextDiff, SdBaselineTools, SdRefactor,
  SdDuplicates;

type
  TSdDuplicateTools = class(TSdBaselineTools)
  private
    FView: TDuplicatesView;
    procedure Commands(Command: TDupCommand; Node: TDupNode);
    function CanDo(Command: TDupCommand; Node: TDupNode): Boolean;
    procedure AcceptNode(Node: TDupNode);
    procedure TakeOver(Side: TDiffSide);
    { Merge into One Routine: its name asked for, the changes in the Refactorings view }
    procedure Merge(Node: TDupNode);
    { why the copies of G cannot be merged as they are: a file changed since, units of several programs ('': they can) }
    function MergeProblem(Run: TSdDuplicateRun; G: TDupGroup): string;
    { R's changes shown in the Refactorings view; once they are applied the search runs again }
    procedure ShowChanges(var R: TRefactoring);
    procedure Applied(Sender: TObject);
  protected
    function Title: string; override;
    function Noun: string; override;
    procedure ListProjects(Group: Boolean; Projects: TList); override;
    function CreateRun(P: TSdProject; Group: Boolean): TSdProjectRun; override;
    function DoRun(R: TSdProjectRun): Boolean; override;
    procedure ShowRuns(Runs: TList); override;
    function StateOf(R: TSdProjectRun): string; override;
  public
    { the Duplicate Code view, a tab of Group's in Dock, hidden }
    procedure MakeView(Dock: TSdDock; Group: TSdDockPanel);
    { Project | Find Duplicate Code }
    procedure FindDuplicates;
    { the search, then the copies of the routine around offset Ofs of FileName's text compared }
    procedure ShowCopiesAt(const FileName: string; Ofs: Integer);
    property View: TDuplicatesView read FView;
  end;

implementation

uses
  Windows, SysUtils, Controls, SdMain, SdProjectInspect, SdRefactorMerge, SdRefactorDlg, SdHash;

function M(F: TForm): TAppBuilder;
begin
  Result := TAppBuilder(F);
end;

procedure TSdDuplicateTools.MakeView(Dock: TSdDock; Group: TSdDockPanel);
begin
  FView := TDuplicatesView.Create(Main);
  FView.OnMenuPopup := M(Main).PaneMenuPopup;
  FView.OnOpen := M(Main).SearchOpen;
  FView.OnEncoding := M(Main).SourceEncoding;
  FView.OnZoom := M(Main).EditorZoomChanged;
  FView.OnCommand := Commands;
  FView.OnEnabled := CanDo;
  TakePanel(Dock.AddTab(FView, 'Duplicates', 'Duplicate Code', Group), Dock);
  Panel.ToolBar := FView.Bar;
  Panel.FocusControl := FView.CopyList;
  Panel.PopupMenu := FView.CopyPopup;
end;

function TSdDuplicateTools.Title: string;
begin
  Result := 'Find Duplicate Code';
end;

function TSdDuplicateTools.Noun: string;
begin
  Result := 'group';
end;

{ code copied from one project of the group into another is found too: one search, against the active one's baseline }
procedure TSdDuplicateTools.ListProjects(Group: Boolean; Projects: TList);
begin
  inherited ListProjects(False, Projects);
end;

function TSdDuplicateTools.CreateRun(P: TSdProject; Group: Boolean): TSdProjectRun;
var
  Projects: TList;
  I: Integer;
begin
  Result := TSdDuplicateRun.Create(M(Main).Builder, P);
  if not Group then Exit;
  Projects := TList.Create;
  try
    inherited ListProjects(True, Projects);
    for I := 0 to Projects.Count - 1 do Result.AddFiles(TSdProject(Projects[I]));
  finally
    Projects.Free;
  end;
end;

function TSdDuplicateTools.DoRun(R: TSdProjectRun): Boolean;
begin
  Result := TSdDuplicateRun(R).Run(DuplicatesLeast, Step);
end;

procedure TSdDuplicateTools.ShowRuns(Runs: TList);
begin
  FView.ShowRuns(Runs);
end;

function TSdDuplicateTools.StateOf(R: TSdProjectRun): string;
var
  F: TDupFinder;
begin
  F := TSdDuplicateRun(R).Finder;
  if R.Baseline = nil then
    Result := Format('%d that differ, %s of copies, no baseline yet', [F.CountOf(duDiffer, fsNew),
      CountText(F.CountOf(duCopies, fsNew), 'group')])
  else
  begin
    Result := R.Summary;
    if R.Baseline.LeastSize <> TSdDuplicateRun(R).Least then
      Result := Result + Format(' (the baseline is of copies of %d tokens or more)', [R.Baseline.LeastSize]);
  end;
  if F.Series + F.FormOnly > 0 then
    Result := Result + Format('; left out: %d series of alike lines, %d alike in form only', [F.Series, F.FormOnly]);
end;

function TSdDuplicateTools.CanDo(Command: TDupCommand; Node: TDupNode): Boolean;
begin
  case Command of
    dcRun, dcLeast: Result := CanRun;
    dcRunGroup: Result := CanRunGroup;
    dcAcceptAll: Result := Runs.Count > 0;
    dcAccept: Result := (Node <> nil) and (Node.NewCount > 0);
    dcMerge: Result := (Node <> nil) and (Node.Group <> nil) and (Node.Group.Kind = duCopies);
  else
    Result := False;
  end;
end;

procedure TSdDuplicateTools.Commands(Command: TDupCommand; Node: TDupNode);
begin
  case Command of
    dcRun: Run(False);
    dcRunGroup: Run(True);
    dcLeast: if Runs.Count > 0 then Again;
    dcAcceptAll: AcceptAll;
    dcAccept: if Node <> nil then AcceptNode(Node);
    dcMerge: if Node <> nil then Merge(Node);
    dcTakeLeft: TakeOver(dsOld);
    dcTakeRight: TakeOver(dsNew);
  end;
end;

procedure TSdDuplicateTools.FindDuplicates;
begin
  Run(False);
end;

{ a group, or every one below Node }
procedure TSdDuplicateTools.AcceptNode(Node: TDupNode);
var
  R: TSdDuplicateRun;
  B: TInspectBaseline;

  procedure Accept(N: TDupNode);
  var
    I: Integer;
  begin
    if N.Group <> nil then R.Finder.AcceptOnly(B, N.Group)
    else for I := 0 to N.Count - 1 do Accept(TDupNode(N.Items[I]));
  end;

begin
  R := Node.Run;
  if not Fresh(R) then Exit;
  B := R.NeedBaseline;
  Accept(Node);
  if Save(R) then R.Compare;
  Refresh;
end;

function TSdDuplicateTools.MergeProblem(Run: TSdDuplicateRun; G: TDupGroup): string;
var
  Projects: TList;
  Files: TStringList;
  I, J, N: Integer;
  Src: string;
begin
  Result := '';
  for I := 0 to G.Count - 1 do
    if not Run.SearchedSource(G[I].FileName, Src) then
    begin
      Result := G[I].Rel + ' has changed since the search: run it again.';
      Exit;
    end;
  { each program that has one of the units has to have all of them: the routine is in one, the others use it }
  Projects := TList.Create;
  try
    inherited ListProjects(CanRunGroup, Projects);
    for I := 0 to Projects.Count - 1 do
    begin
      Files := TStringList.Create;
      try
        TSdProjectRun.ListFiles(M(Main).Builder, TSdProject(Projects[I]), Files);
        N := 0;
        for J := 0 to G.Count - 1 do
          if Files.IndexOf(G[J].FileName) >= 0 then Inc(N);
        if (N > 0) and (N < G.Count) then
        begin
          Result := Format('Some of the copies are not in %s. Put the code into a unit that the projects share.',
            [TSdProject(Projects[I]).Name]);
          Exit;
        end;
      finally
        Files.Free;
      end;
    end;
  finally
    Projects.Free;
  end;
end;

procedure TSdDuplicateTools.Merge(Node: TDupNode);
var
  Run: TSdDuplicateRun;
  C: TCopyMerge;
  R: TRefactoring;
  D: TRefDlgData;
  Error: string;
  OK: Boolean;
begin
  Run := Node.Run;
  Error := MergeProblem(Run, Node.Group);
  R := nil;
  M(Main).Refactorings.RefBegin;
  C := TCopyMerge.Create(M(Main).CodeInsightEngine);
  try
    Screen.Cursor := crHourGlass;
    try
      OK := (Error = '') and C.Take(Run.Finder, Node.Group, M(Main).Refactorings.RefGetSource, Error);
    finally
      Screen.Cursor := crDefault;
    end;
    if OK then
    begin
      D := RefDlgData('Merge into One Routine', [rrName]);
      D.Name := 'NewRoutine';
      if C.ClassName <> '' then Include(D.Rows, rrAccess);
      if C.Params <> '' then
      begin
        Include(D.Rows, rrValue);
        D.ValueCaption := 'Differs:';
        D.Value := C.Params;
      end;
      if not TRefactorDlg.Execute(Main, D) then Exit;
      R := TRefactoring.Create(M(Main).Refactorings.RefGetSource);
      OK := C.Plan(R, D.Name, D.Access, Error);
    end;
    if OK then ShowChanges(R)
    else MessageBox(Main.Handle, PChar(Error), PChar(Title), MB_OK or MB_ICONINFORMATION);
  finally
    R.Free;
    C.Free;
    M(Main).Refactorings.RefEnd;
  end;
end;

procedure TSdDuplicateTools.ShowChanges(var R: TRefactoring);
var
  Error: string;
begin
  if M(Main).Refactorings.RefFinishAndShow(R, Error) then M(Main).Refactorings.OnApplied := Applied
  else MessageBox(Main.Handle, PChar(Error), PChar(Title), MB_OK or MB_ICONINFORMATION);
end;

procedure TSdDuplicateTools.Applied(Sender: TObject);
begin
  if Runs.Count > 0 then Again;
end;

procedure TSdDuplicateTools.ShowCopiesAt(const FileName: string; Ofs: Integer);
begin
  { Code Lens counts the copies in every project of the group }
  Run(CanRunGroup);
  if not FView.ChooseAt(FileName, Ofs) then
    M(Main).MainServices.ShowStatus('The routine has no copy of ' + IntToStr(DuplicatesLeast) + ' tokens or more.');
end;

procedure TSdDuplicateTools.TakeOver(Side: TDiffSide);
var
  R: TRefactoring;
  FileName, OldText, NewText: string;
begin
  if not FView.TakenOver(Side, FileName, OldText, NewText) then Exit;
  M(Main).Refactorings.RefBegin;
  R := TRefactoring.Create(M(Main).Refactorings.RefGetSource);
  try
    R.AddTextChange(FileName, OldText, NewText);
    R.Title := 'Take Over Change into ' + FView.ShownPlace(Side).Routine;
    ShowChanges(R);
  finally
    R.Free;
    M(Main).Refactorings.RefEnd;
  end;
end;

end.
