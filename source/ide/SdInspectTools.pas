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
  Forms, SdDock, SdProject, SdInspectView, SdInspectRun, SdProjectRun, SdProjectInspect, SdBaselineTools, Classes;

type
  TSdInspectTools = class(TSdBaselineTools)
  private
    FView: TInspectView;
    function RunOf(Node: TInspectNode): TSdInspectRun;
    procedure Commands(Command: TInspectCommand; Node: TInspectNode);
    function CanDo(Command: TInspectCommand; Node: TInspectNode): Boolean;
    procedure AcceptNode(Node: TInspectNode);
    procedure FixNode(Node: TInspectNode);
  protected
    function Title: string; override;
    function Noun: string; override;
    function CreateRun(P: TSdProject; Group: Boolean): TSdProjectRun; override;
    function DoRun(R: TSdProjectRun): Boolean; override;
    procedure ShowRuns(Runs: TList); override;
    function StateOf(R: TSdProjectRun): string; override;
  public
    { the Inspect Project view, a tab of Group's in Dock, hidden }
    procedure MakeView(Dock: TSdDock; Group: TSdDockPanel);
    { Project | Inspect Project }
    procedure InspectProject;
    property View: TInspectView read FView;
  end;

implementation

uses
  Windows, SysUtils, Controls, SdMain, SdUI, SdFileNames, SdEditorOptions, SdStructSearch, SdRefactor, SdInspectFix,
  SdHash;

function M(F: TForm): TAppBuilder;
begin
  Result := TAppBuilder(F);
end;

procedure TSdInspectTools.MakeView(Dock: TSdDock; Group: TSdDockPanel);
begin
  FView := TInspectView.Create(Main);
  FView.OnMenuPopup := M(Main).PaneMenuPopup;
  FView.OnOpen := M(Main).SearchOpen;
  FView.OnCommand := Commands;
  FView.OnEnabled := CanDo;
  TakePanel(Dock.AddTab(FView, 'Inspect', 'Inspect Project', Group), Dock);
  Panel.ToolBar := FView.Bar;
  Panel.FocusControl := FView.FindingList;
  Panel.PopupMenu := FView.InspectPopup;
end;

function TSdInspectTools.Title: string;
begin
  Result := 'Inspect Project';
end;

function TSdInspectTools.Noun: string;
begin
  Result := 'finding';
end;

function TSdInspectTools.CreateRun(P: TSdProject; Group: Boolean): TSdProjectRun;
begin
  Result := TSdInspectRun.Create(M(Main).Builder, P);
end;

{ with the rules of Editor Options, when the project's baseline has none }
function TSdInspectTools.DoRun(R: TSdProjectRun): Boolean;
var
  Rules: TInspectRules;
begin
  Rules := TInspectRules.Create;
  try
    Rules.SetOff(EditorOptions.InspectionsOff);
    Rules.TakePatterns(InspectPatterns);
    Result := TSdInspectRun(R).Run(Rules, Step);
  finally
    Rules.Free;
  end;
end;

procedure TSdInspectTools.ShowRuns(Runs: TList);
begin
  FView.ShowRuns(Runs);
end;

function TSdInspectTools.StateOf(R: TSdProjectRun): string;
begin
  if R.Baseline = nil then
  begin
    Result := CountText(TSdInspectRun(R).Inspection.Count, 'finding') + ', no baseline yet';
    Exit;
  end;
  Result := R.Summary;
  if not R.SameBuild then
    Result := Result + Format(' (the baseline is of %s, %s: fixed ones are not shown)', [R.Baseline.Config,
      R.Baseline.Platform]);
end;

{ the run a command without a chosen row is for: the row's, else the only one }
function TSdInspectTools.RunOf(Node: TInspectNode): TSdInspectRun;
begin
  if Node <> nil then Result := Node.Run
  else if Runs.Count = 1 then Result := TSdInspectRun(Runs[0])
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
    icRun: Result := CanRun;
    icRunGroup: Result := CanRunGroup;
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
    icAcceptAll: Result := Runs.Count > 0;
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
            M(Main).MainServices.ShowStatus('The baseline has the rules of Editor Options already.');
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
  Refresh;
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
  Prefix := 'Fixing, unit ';
  M(Main).Refactorings.RefBegin;
  M(Main).RunStepsBegin;
  Screen.Cursor := crHourGlass;
  try
    FView.CollectFindings(Node, Found);
    for I := Found.Count - 1 downto 0 do
      if not FindingHasFix(TFinding(Found[I]), Run.Inspection.Rules) then Found.Delete(I);
    Asked := Found.Count;
    if Asked = 0 then
    begin
      Screen.Cursor := crDefault;
      MessageBox(Main.Handle, 'None of the chosen findings has a quick fix.', 'Inspect Project',
        MB_OK or MB_ICONINFORMATION);
      Exit;
    end;
    Found.Sort(CompareFiles);
    R := TRefactoring.Create(M(Main).Refactorings.RefGetSource);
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
        Panel.StatusText := 'Stopped';
        Exit;
      end;
      if M(Main).Refactorings.RefGetSource(TFinding(Found[I]).FileName, Src) then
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
    if not M(Main).Refactorings.RefFinishAndShow(R, Error) then
    begin
      if Fixer.Notes.Count > 0 then Error := Fixer.Notes[0];
      MessageBox(Main.Handle, PChar('Nothing could be fixed: ' + Error), 'Inspect Project', MB_OK or MB_ICONINFORMATION);
    end;
  finally
    Screen.Cursor := crDefault;
    R.Free;
    M(Main).Refactorings.RefEnd;
    Fixer.Free;
    OfFile.Free;
    Found.Free;
  end;
end;

end.
