{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit SdInspectTools;

{ D6 Studio - Project | Inspect Project for the main window: the runs of the active project or of every project of the
  group (SdInspectRun), their view (SdInspectView), the baseline accepted and its rules, and the quick fixes of many
  findings as a refactoring's changes in the Refactorings view (SdInspectFix). The main form (SdMain's TAppBuilder)
  owns one TSdInspectTools. }

interface

uses
  Classes, Forms, SdDock, SdProject, SdInspectView, SdInspectRun, SdProjectInspect;

type
  TSdInspectTools = class
  private
    FMain: TForm;                    // the main form (TAppBuilder: this unit's interface cannot name it)
    FView: TInspectView;
    FPanel: TSdDockPanel;
    FRuns: TList;                    // TSdInspectRun
    FPrefix: string;                 // Step's: the project of the group being inspected
    procedure ClearRuns;
    procedure Step(Done, Total: Integer; const UnitName: string; var Cancel: Boolean);
    function RunOf(Node: TInspectNode): TSdInspectRun;
    procedure Commands(Command: TInspectCommand; Node: TInspectNode);
    function CanDo(Command: TInspectCommand; Node: TInspectNode): Boolean;
    function NewRun(P: TSdProject; var Problems: string): TSdInspectRun;
    procedure Run(Group: Boolean);
    procedure Again;
    procedure ShowState;
    function Fresh(R: TSdInspectRun): Boolean;
    function Save(R: TSdInspectRun): Boolean;
    procedure ReadAgain(R: TSdInspectRun);
    procedure AcceptAll;
    procedure AcceptNode(Node: TInspectNode);
    procedure FixNode(Node: TInspectNode);
  public
    constructor Create(Main: TForm);
    destructor Destroy; override;
    { the Inspect Project view, a tab of Group's in Dock, hidden }
    procedure MakeView(Dock: TSdDock; Group: TSdDockPanel);
    { Project | Inspect Project }
    procedure InspectProject;
    property View: TInspectView read FView;
    property Panel: TSdDockPanel read FPanel;
  end;

implementation

uses
  Windows, SysUtils, Controls, SdMain, SdUI, SdFileNames, SdProjectGroup, SdEditorOptions, SdStructSearch,
  SdRefactor, SdInspectFix, SdHash, SdDiag;

function M(F: TForm): TAppBuilder;
begin
  Result := TAppBuilder(F);
end;

constructor TSdInspectTools.Create(Main: TForm);
begin
  inherited Create;
  FMain := Main;
  FRuns := TList.Create;
end;

destructor TSdInspectTools.Destroy;
begin
  ClearRuns;
  FRuns.Free;
  inherited Destroy;
end;

procedure TSdInspectTools.ClearRuns;
begin
  FreeObjects(FRuns);
end;

procedure TSdInspectTools.MakeView(Dock: TSdDock; Group: TSdDockPanel);
begin
  FView := TInspectView.Create(FMain);
  FView.OnMenuPopup := M(FMain).PaneMenuPopup;
  FView.OnOpen := M(FMain).SearchOpen;
  FView.OnCommand := Commands;
  FView.OnEnabled := CanDo;
  FPanel := Dock.AddTab(FView, 'Inspect', 'Inspect Project', Group);
  FPanel.ToolBar := FView.Bar;
  FPanel.FocusControl := FView.FindingList;
  FPanel.PopupMenu := FView.InspectPopup;
  FPanel.ShowStatus := True;
  Dock.HidePanel(FPanel);
end;

procedure TSdInspectTools.Step(Done, Total: Integer; const UnitName: string; var Cancel: Boolean);
begin
  Cancel := M(FMain).RunStep(FPanel, Format('%s%d of %d: %s - Esc stops', [FPrefix, Done + 1, Total, UnitName]));
end;

{ the run a command without a chosen row is for: the row's, else the only one }
function TSdInspectTools.RunOf(Node: TInspectNode): TSdInspectRun;
begin
  if Node <> nil then Result := Node.Run
  else if FRuns.Count = 1 then Result := TSdInspectRun(FRuns[0])
  else Result := nil;
end;

function TSdInspectTools.CanDo(Command: TInspectCommand; Node: TInspectNode): Boolean;
var
  R: TSdInspectRun;
  L: TList;
  I: Integer;
begin
  Result := False;
  R := RunOf(Node);
  case Command of
    icRun: Result := M(FMain).CurrentProject <> nil;
    icRunGroup: Result := (M(FMain).OpenGroup <> nil) and (M(FMain).OpenGroup.AllCount > 1);
    icFix:
      begin
        if Node = nil then Exit;
        { a group of one inspection, or a finding, says it by its first; the others are asked when the command runs }
        if (Node.Finding = nil) and (Node.Key = '') then
        begin
          Result := Node.CountOf(fsNew) + Node.CountOf(fsKnown) > 0;
          Exit;
        end;
        L := TList.Create;
        try
          FView.CollectFindings(Node, L);
          for I := 0 to L.Count - 1 do
            if TFinding(L[I]).State <> fsFixed then
            begin
              Result := FindingHasFix(TFinding(L[I]), R.Inspection.Rules);
              Break;
            end;
        finally
          L.Free;
        end;
      end;
    icAccept: Result := (Node <> nil) and (Node.CountOf(fsNew) + Node.CountOf(fsFixed) > 0);
    icAcceptAll: Result := FRuns.Count > 0;
    icLeaveOut: Result := (Node <> nil) and (Node.Key <> '') and (R <> nil) and (R.Baseline <> nil);
    icTakeRules: Result := (R <> nil) and (R.Baseline <> nil);
  end;
end;

procedure TSdInspectTools.Commands(Command: TInspectCommand; Node: TInspectNode);
var
  R: TSdInspectRun;
  Own: TInspectRules;
begin
  R := RunOf(Node);
  case Command of
    icRun: Run(False);
    icRunGroup: Run(True);
    icFix: if Node <> nil then FixNode(Node);
    icAccept: if Node <> nil then AcceptNode(Node);
    icAcceptAll: AcceptAll;
    icLeaveOut:
      begin
        if (Node = nil) or (R = nil) or (R.Baseline = nil) or not Fresh(R) then Exit;
        R.Baseline.Rules.TurnOff(Node.Key);
        if Save(R) then Again;
      end;
    icTakeRules:
      begin
        if (R = nil) or (R.Baseline = nil) or not Fresh(R) then Exit;
        Own := TInspectRules.Create;
        try
          Own.SetOff(EditorOptions.InspectionsOff);
          Own.TakePatterns(InspectPatterns);
          { Editor Options has no choice of the unused hints: the baseline's stay }
          Own.Unused := R.Baseline.Rules.Unused;
          if Own.SameAs(R.Baseline.Rules) then
          begin
            M(FMain).MainServices.ShowStatus('The baseline has the rules of Editor Options already.');
            Exit;
          end;
          R.Baseline.Rules.Assign(Own);
        finally
          Own.Free;
        end;
        if Save(R) then Again;
      end;
  end;
end;

procedure TSdInspectTools.InspectProject;
begin
  Run(False);
end;

{ a run of P; nil - a line of Problems - when its baseline cannot be read: the project is left out, never inspected as
  if nothing had been accepted }
function TSdInspectTools.NewRun(P: TSdProject; var Problems: string): TSdInspectRun;
begin
  Result := nil;
  try
    Result := TSdInspectRun.Create(M(FMain).Builder, P);
  except
    on E: EInspectBaseline do
      Problems := Problems + Format('%s: %s'#13#10, [ChangeFileExt(P.FileName, BaselineExt), E.Message]);
    on E: EInOutError do Problems := Problems + E.Message + #13#10;
  end;
end;

procedure TSdInspectTools.Run(Group: Boolean);
var
  Projects, Done: TList;
  I: Integer;
  R: TSdInspectRun;
  P: TSdProject;
  Rules: TInspectRules;
  T0: Cardinal;
  Problems: string;
  Stopped: Boolean;
begin
  if M(FMain).CurrentProject = nil then Exit;
  Projects := TList.Create;
  Done := TList.Create;
  Rules := TInspectRules.Create;
  Problems := '';
  Stopped := False;
  T0 := GetTickCount;
  try
    if Group and (M(FMain).OpenGroup <> nil) then
      for I := 0 to M(FMain).OpenGroup.AllCount - 1 do
        if M(FMain).OpenGroup.AllProject(I) <> nil then Projects.Add(M(FMain).OpenGroup.AllProject(I));
    if Projects.Count = 0 then Projects.Add(M(FMain).CurrentProject);
    Rules.SetOff(EditorOptions.InspectionsOff);
    Rules.TakePatterns(InspectPatterns);
    M(FMain).ViewDockPanel(FPanel);
    M(FMain).RunStepsBegin;
    Screen.Cursor := crHourGlass;
    try
      for I := 0 to Projects.Count - 1 do
      begin
        P := TSdProject(Projects[I]);
        if Projects.Count > 1 then FPrefix := P.Name + ', unit ' else FPrefix := 'Unit ';
        R := NewRun(P, Problems);
        if R = nil then Continue;
        Done.Add(R);
        R.CI.OnGetPendingUses := M(FMain).CodeInsightEngine.OnGetPendingUses;
        if not R.Run(Rules, Step) then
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
    { no project could be inspected (its baseline cannot be read): the results of before stay }
    if Done.Count > 0 then
    begin
      FView.ShowRuns(Done);
      ClearRuns;
      FRuns.Assign(Done);
    end;
    ShowState;
    if Done.Count > 0 then
      FPanel.StatusText := FPanel.StatusText + Format(' (%.1f s)', [(GetTickCount - T0) / 1000]);
  finally
    Rules.Free;
    Done.Free;
    Projects.Free;
  end;
  if Problems <> '' then
    MessageBox(FMain.Handle, PChar('The baseline could not be read:'#13#10#13#10 + Problems), 'Inspect Project',
      MB_OK or MB_ICONWARNING);
end;

{ the runs shown made again with the rules their baselines have now }
procedure TSdInspectTools.Again;
begin
  Run(FRuns.Count > 1);
end;

{ the view's rows and the status line for the runs as they are }
procedure TSdInspectTools.ShowState;
var
  I: Integer;
  S: string;
  R: TSdInspectRun;
begin
  S := '';
  for I := 0 to FRuns.Count - 1 do
  begin
    R := TSdInspectRun(FRuns[I]);
    if S <> '' then S := S + '; ';
    if FRuns.Count > 1 then S := S + R.ProjectName + ': ';
    if R.Baseline = nil then S := S + CountText(R.Inspection.Count, 'finding') + ', no baseline yet'
    else
    begin
      S := S + R.Summary;
      if not R.SameBuild then
        S := S + Format(' (the baseline is of %s, %s: fixed ones are not shown)', [R.Baseline.Config, R.Baseline.Platform]);
    end;
  end;
  FPanel.StatusText := S;
end;

{ R's baseline as the file has it, and the findings' states by it; a file that is no baseline: said, none }
procedure TSdInspectTools.ReadAgain(R: TSdInspectRun);
begin
  try
    R.LoadBaseline;
  except
    on E: Exception do
    begin
      if not ((E is EInspectBaseline) or (E is EInOutError)) then raise;
      MessageBox(FMain.Handle, PChar(R.BaselineFile + ': ' + E.Message), 'Inspect Project', MB_OK or MB_ICONWARNING);
    end;
  end;
  R.Compare;
  FView.ShowRuns(FRuns);
  ShowState;
end;

{ the baseline file is still the one R has read: a command may change it. Else it is read again and the user chooses
  again - an update from version control is never written over }
function TSdInspectTools.Fresh(R: TSdInspectRun): Boolean;
begin
  Result := not R.BaselineChanged;
  if Result then Exit;
  ReadAgain(R);
  MessageBox(FMain.Handle, PChar(R.BaselineFile + ' has changed since it was read. The findings are compared with it ' +
    'again: choose the command again.'), 'Inspect Project', MB_OK or MB_ICONINFORMATION);
end;

{ R's baseline written; a file that cannot be written leaves what it holds }
function TSdInspectTools.Save(R: TSdInspectRun): Boolean;
begin
  Result := False;
  try
    R.SaveBaseline;
    Result := True;
  except
    on E: EInOutError do
    begin
      MessageBox(FMain.Handle, PChar(E.Message), 'Inspect Project', MB_OK or MB_ICONERROR);
      ReadAgain(R);
    end;
  end;
end;

procedure TSdInspectTools.AcceptAll;
var
  I, N: Integer;
  S: string;
  R: TSdInspectRun;
begin
  if FRuns.Count = 0 then Exit;
  N := 0;
  S := '';
  for I := 0 to FRuns.Count - 1 do
    if not Fresh(TSdInspectRun(FRuns[I])) then Exit;
  for I := 0 to FRuns.Count - 1 do
  begin
    R := TSdInspectRun(FRuns[I]);
    Inc(N, R.Inspection.CountOf(fsNew));
    S := S + #13#10 + R.BaselineFile;
  end;
  if MessageBox(FMain.Handle, PChar(Format('Accept everything found as the baseline (%s)? From then on only what ' +
    'comes after it is new. It is written to:'#13#10'%s', [CountText(N, 'new finding'), S])), 'Inspect Project',
    MB_YESNO or MB_ICONQUESTION) <> IDYES then Exit;
  for I := 0 to FRuns.Count - 1 do
  begin
    R := TSdInspectRun(FRuns[I]);
    R.Inspection.Accept(R.NeedBaseline);
    R.Baseline.Config := R.Config;
    R.Baseline.Platform := R.Platform;
    if Save(R) then R.Compare;
  end;
  FView.ShowRuns(FRuns);
  ShowState;
end;

procedure TSdInspectTools.AcceptNode(Node: TInspectNode);
var
  L: TList;
  R: TSdInspectRun;
begin
  R := Node.Run;
  if not Fresh(R) then Exit;
  L := TList.Create;
  try
    FView.CollectFindings(Node, L);
    R.Inspection.AcceptOnly(R.NeedBaseline, L);
  finally
    L.Free;
  end;
  if Save(R) then R.Compare;
  FView.ShowRuns(FRuns);
  ShowState;
end;

function CompareFiles(Item1, Item2: Pointer): Integer;
begin
  Result := AnsiCompareText(TFinding(Item1).FileName, TFinding(Item2).FileName);
end;

{ the quick fixes of the chosen findings, a file at a time, as the changes of one refactoring }
procedure TSdInspectTools.FixNode(Node: TInspectNode);
var
  Found, OfFile: TList;
  Fixer: TFindingFixer;
  R: TRefactoring;
  Run: TSdInspectRun;
  I, J, Asked: Integer;
  Src, NewSrc, Error: string;
  Cancel: Boolean;
begin
  Run := Node.Run;
  Found := TList.Create;
  OfFile := TList.Create;
  Fixer := TFindingFixer.Create(Run.CI);
  R := nil;
  Cancel := False;
  FPrefix := 'Fixing, unit ';
  M(FMain).Refactorings.RefBegin;
  M(FMain).RunStepsBegin;
  Screen.Cursor := crHourGlass;
  try
    FView.CollectFindings(Node, Found);
    for I := Found.Count - 1 downto 0 do
      if not FindingHasFix(TFinding(Found[I]), Run.Inspection.Rules) then Found.Delete(I);
    Asked := Found.Count;
    if Asked = 0 then
    begin
      Screen.Cursor := crDefault;
      MessageBox(FMain.Handle, 'None of the chosen findings has a quick fix.', 'Inspect Project',
        MB_OK or MB_ICONINFORMATION);
      Exit;
    end;
    Found.Sort(CompareFiles);
    R := TRefactoring.Create(M(FMain).Refactorings.RefGetSource);
    I := 0;
    while I < Found.Count do
    begin
      OfFile.Clear;
      J := I;
      while (J < Found.Count) and (CompareFiles(Found[J], Found[I]) = 0) do
      begin
        OfFile.Add(Found[J]);
        Inc(J);
      end;
      Step(I, Found.Count, ExtractFileName(TFinding(Found[I]).FileName), Cancel);
      if Cancel then
      begin
        FPanel.StatusText := 'Stopped';
        Exit;
      end;
      if M(FMain).Refactorings.RefGetSource(TFinding(Found[I]).FileName, Src) then
      begin
        NewSrc := Fixer.Fix(TFinding(Found[I]).FileName, Src, OfFile, Run.Inspection.Rules);
        if NewSrc <> Src then R.AddTextChange(TFinding(Found[I]).FileName, Src, NewSrc);
      end
      else Fixer.Notes.Add(ExtractFileName(TFinding(Found[I]).FileName) + ': could not be read');
      I := J;
    end;
    R.Notes.AddStrings(Fixer.Notes);
    R.Title := 'Fix ' + CountText(Fixer.Fixed, 'finding');
    ShowState;
    Screen.Cursor := crDefault;
    if not M(FMain).Refactorings.RefFinishAndShow(R, Error) then
    begin
      if Fixer.Notes.Count > 0 then Error := Fixer.Notes[0];
      MessageBox(FMain.Handle, PChar('Nothing could be fixed: ' + Error), 'Inspect Project', MB_OK or MB_ICONINFORMATION);
    end;
  finally
    Screen.Cursor := crDefault;
    R.Free;
    M(FMain).Refactorings.RefEnd;
    Fixer.Free;
    OfFile.Free;
    Found.Free;
  end;
end;

end.
