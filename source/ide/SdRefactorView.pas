{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdRefactorView;

{ D6 Studio - the Refactorings view: what a refactoring will change, before it changes it. A row
  per file with its changes below it (the line and what it becomes), what to know about them first;
  each file and each change with a check box - a change unchecked is left out, a file's box follows its
  changes';
  beside the tree the chosen file before and after the refactoring, compared in the code editor as the
  History tab compares (SdDiffPane) - inline or side by side (Side by Side) -, the chosen change in
  view. Apply makes the changes, Discard drops them. A view made once (TSdView: its controls in the .dfm),
  docked by the IDE. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ComCtrls, ExtCtrls,
  ToolWin, Menus, ActnList, ImgList,
  SdUI, SdIcons, SdRefactor, SdTextDiff, SdDiffView;

type
  TRefactoringsView = class(TSdDiffView)
    Bar: TToolBar;
    tbApply: TToolButton;
    tbDiscard: TToolButton;
    tbSep1: TToolButton;
    tbSideBySide: TToolButton;
    Tree: TTreeView;
    Splitter: TSplitter;
    DiffHost: TPanel;
    Actions: TActionList;
    aApply: TAction;
    aDiscard: TAction;
    aSideBySide: TAction;
    RefPopup: TPopupMenu;
    pmApply: TMenuItem;
    pmDiscard: TMenuItem;
    Checks: TImageList;
    procedure aApplyExecute(Sender: TObject);
    procedure aDiscardExecute(Sender: TObject);
    procedure aSideBySideExecute(Sender: TObject);
    procedure TreeChange(Sender: TObject; Node: TTreeNode);
    procedure TreeDblClick(Sender: TObject);
    procedure TreeMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure TreeKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure TreeKeyPress(Sender: TObject; var Key: Char);
  private
    FPlan: TRefactoring;
    FOnApply: TNotifyEvent;
    FOnDiscard: TNotifyEvent;
    FShownFile: string;                // the file the pane compares ('': none)
    procedure ShowChange(Node: TTreeNode);
    procedure Toggle(Node: TTreeNode);
  protected
    procedure OpenPaneLine; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure UpdateCommands; override;
    { a refactoring's changes to show (the view owns it from now on) }
    procedure ShowPlan(R: TRefactoring);
    { no changes any more }
    procedure Clear;
    { the changes shown (nil: none) }
    property Plan: TRefactoring read FPlan;
    { a summary for the status line: "n changes in m files" }
    function Summary: string;
    property OnApply: TNotifyEvent read FOnApply write FOnApply;
    property OnDiscard: TNotifyEvent read FOnDiscard write FOnDiscard;
  end;

implementation

uses
  SdCheckImages;

{$R *.dfm}

constructor TRefactoringsView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Tree.Images := IconList;
  UITreeNoDblClickToggle(Tree);
  MakePane(DiffHost, RefPopup);
  MakeCheckImages(Checks);
end;

destructor TRefactoringsView.Destroy;
begin
  FreeAndNil(FPlan);
  inherited Destroy;
end;

{ the first line of a text, trimmed, with how many more lines it has }
function FirstLine(const S: string): string;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    L.Text := S;
    if L.Count = 0 then Result := '' else Result := Trim(L[0]);
    if L.Count > 1 then Result := Result + Format('  (+%d lines)', [L.Count - 1]);
  finally
    L.Free;
  end;
end;

procedure TRefactoringsView.ShowPlan(R: TRefactoring);
const
  FileIcons: array[Boolean] of TSdIcon = (iiUnit, iiViewForm);   // a form file's
var
  Files: TStringList;
  I, J, N: Integer;
  FN, NN: TTreeNode;
  L: TRefLine;
  S: string;
begin
  Tree.Items.BeginUpdate;
  try
    Tree.Items.Clear;
    FreeAndNil(FPlan);
    FPlan := R;
    FShownFile := '';
    if R = nil then Exit;
    if R.Notes.Count > 0 then
    begin
      NN := Tree.Items.AddChild(nil, 'Before you apply');
      SetTreeIcon(NN, iiWarning);
      for I := 0 to R.Notes.Count - 1 do SetTreeIcon(Tree.Items.AddChild(NN, R.Notes[I]), iiNone);
      NN.Expand(True);
    end;
    Files := TStringList.Create;
    try
      R.GetFiles(Files);
      for I := 0 to Files.Count - 1 do
      begin
        N := 0;
        for J := 0 to R.Lines.Count - 1 do
          if SameText(TRefLine(R.Lines[J]).FileName, Files[I]) then Inc(N);
        S := ExtractFileName(Files[I]) + '  ' + ExtractFileDir(Files[I]);
        if N = 1 then S := S + '  (1 change)' else S := S + Format('  (%d changes)', [N]);
        FN := Tree.Items.AddChildObject(nil, S, nil);
        SetTreeIcon(FN, FileIcons[SameText(ExtractFileExt(Files[I]), '.dfm')]);
        FN.StateIndex := ciChecked;
        for J := 0 to R.Lines.Count - 1 do
        begin
          L := TRefLine(R.Lines[J]);
          if not SameText(L.FileName, Files[I]) then Continue;
          NN := Tree.Items.AddChildObject(FN, Format('%d:  %s', [L.Line, FirstLine(L.After)]), L);
          SetTreeIcon(NN, iiGotoLine);
          NN.StateIndex := ciChecked;
        end;
        FN.Expand(False);
      end;
    finally
      Files.Free;
    end;
    if Tree.Items.Count > 0 then Tree.Selected := Tree.Items[0];
  finally
    Tree.Items.EndUpdate;
  end;
  ShowChange(Tree.Selected);
end;

procedure TRefactoringsView.Clear;
begin
  Tree.Items.BeginUpdate;
  try
    Tree.Items.Clear;
    FreeAndNil(FPlan);
  finally
    Tree.Items.EndUpdate;
  end;
  FShownFile := '';
  Pane.Clear;
end;

function TRefactoringsView.Summary: string;
var
  Files: TStringList;
begin
  Result := '';
  if FPlan = nil then Exit;
  Files := TStringList.Create;
  try
    FPlan.GetFiles(Files);
    Result := FPlan.Title + ': ';
    if FPlan.Lines.Count = 1 then Result := Result + '1 change' else Result := Result + Format('%d changes', [FPlan.Lines.Count]);
    if Files.Count = 1 then Result := Result + ' in 1 file' else Result := Result + Format(' in %d files', [Files.Count]);
  finally
    Files.Free;
  end;
end;

{ the chosen change's file compared before and after the refactoring, the change in view; a file's row:
  its first change; the notes: nothing compared }
procedure TRefactoringsView.ShowChange(Node: TTreeNode);
var
  L: TRefLine;
  F: string;
begin
  L := nil;
  if (FPlan <> nil) and (Node <> nil) then
    if Node.Data <> nil then L := TRefLine(Node.Data)
    else if (Node.Parent = nil) and (Node.Count > 0) and (Node.Item[0].Data <> nil) then L := TRefLine(Node.Item[0].Data);
  if L = nil then
  begin
    FShownFile := '';
    Pane.Clear;
    Exit;
  end;
  F := L.FileName;
  { the layout switched: the file shown is laid out again, a new one is laid out by Compare }
  if Pane.SideBySide <> DiffSideBySide then
  begin
    Pane.SideBySide := DiffSideBySide;
    if SameText(F, FShownFile) then Pane.Render;
  end;
  if not SameText(F, FShownFile) then
  begin
    PrepareFile(F);
    Pane.Compare(FPlan.Source(F), FPlan.NewText(F), False);
    FShownFile := F;
  end;
  Pane.ShowLine(dsOld, L.Line - 1);
end;

{ that line of the file now }
procedure TRefactoringsView.OpenPaneLine;
var
  N: Integer;
begin
  if FShownFile = '' then Exit;
  N := Pane.CaretTextLine(dsOld);
  if N >= 0 then OpenCode(FShownFile, N + 1);
end;

procedure TRefactoringsView.TreeChange(Sender: TObject; Node: TTreeNode);
begin
  ShowChange(Node);
end;

procedure TRefactoringsView.TreeDblClick(Sender: TObject);
var
  N: TTreeNode;
begin
  N := Tree.Selected;
  if (N = nil) or (N.Data = nil) then Exit;
  OpenCode(TRefLine(N.Data).FileName, TRefLine(N.Data).Line);
end;

procedure TRefactoringsView.aApplyExecute(Sender: TObject);
begin
  if (FPlan <> nil) and Assigned(FOnApply) then FOnApply(Self);
end;

procedure TRefactoringsView.aDiscardExecute(Sender: TObject);
begin
  if Assigned(FOnDiscard) then FOnDiscard(Self);
end;

{ inline <-> side by side; the comparison shown is laid out again, the chosen change in view }
procedure TRefactoringsView.aSideBySideExecute(Sender: TObject);
begin
  DiffSideBySide := not DiffSideBySide;
  ShowChange(Tree.Selected);
end;

procedure TRefactoringsView.UpdateCommands;
begin
  aApply.Enabled := (FPlan <> nil) and (FPlan.EditCount > 0);
  aDiscard.Enabled := FPlan <> nil;
  aSideBySide.Checked := DiffSideBySide;
end;

{ a box of a file or a change: the changes below it made or left out; the comparison shows the file as it will be }
procedure TRefactoringsView.Toggle(Node: TTreeNode);
var
  N: TTreeNode;
begin
  if (Node = nil) or (FPlan = nil) or (Node.StateIndex < ciUnchecked) then Exit;
  ToggleCheck(Node);
  N := Tree.Items.GetFirstNode;
  while N <> nil do
  begin
    if N.Data <> nil then FPlan.SetIncluded(TRefLine(N.Data), N.StateIndex = ciChecked);
    N := N.GetNext;
  end;
  FShownFile := '';
  ShowChange(Tree.Selected);
end;

procedure TRefactoringsView.TreeMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
begin
  Toggle(CheckBoxAt(Tree, Button, X, Y));
end;

procedure TRefactoringsView.TreeKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  Toggle(CheckBoxKey(Tree, Key, Shift));
end;

procedure TRefactoringsView.TreeKeyPress(Sender: TObject; var Key: Char);
begin
  CheckBoxKeyPress(Key);
end;


end.
