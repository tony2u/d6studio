{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiChangesDlg;

{ The review of a chat's changes: the files the assistant changed - from the chat's start, or
  from a turn on (Show) - and, for the one chosen, its text before them against its text now, the
  lines that differ with three around them. Revert File puts the chosen file back as it was before
  them, Revert All every file shown; the window does it (OnRevert), which knows the IDE, and tells
  the assistant. The changes that are no file's are listed after the files: one made through a tool
  that keeps its undoing call (a form's, a project option's) is put back by Revert Change and by Revert
  All, before the files; the others (a project made or closed ...) are to be undone in the IDE. The look is the approval's: the content on clWindow, the buttons
  in a footer below a flat line, the lines in the code editor's font. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls, AiCore, AiChats;

type
  { put back the change Change (a change of Others that can be undone), else FileName, else every change from
    turn FromTurn on, as it was before that turn; True when something was put back }
  TAiRevertEvent = function(FromTurn: Integer; const FileName: string; Change: TAiCheckpoint): Boolean of object;

  TAiChangesDialog = class(TForm)
    ScopeLabel: TLabel;
    ScopeBox: TComboBox;
    FileList: TListBox;
    DiffList: TListBox;
    NoteLabel: TLabel;
    Footer: TPanel;
    FooterLine: TShape;
    RevertFileButton: TButton;
    RevertAllButton: TButton;
    CloseButton: TButton;
    procedure ScopeBoxChange(Sender: TObject);
    procedure FileListClick(Sender: TObject);
    procedure DiffListDrawItem(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
    procedure RevertFileButtonClick(Sender: TObject);
    procedure RevertAllButtonClick(Sender: TObject);
  private
    FCheckpoints: TAiCheckpoints;
    FFiles: TAiTextAccess;
    FOnRevert: TAiRevertEvent;
    FPaths: TStringList;        // FileList's files (IDE strings); an item past them is a change of Others
    FOthers: TList;             // the changes that are no file's (TAiCheckpoint)
    function Chosen: TAiCheckpoint;
    function UndoableCount: Integer;
    function FromTurn: Integer;
    procedure FillScope;
    procedure FillFiles;
    procedure ShowChosen;
    procedure UpdateButtons;
  public
    destructor Destroy; override;
    { the review of Checkpoints, the files' texts now through Files }
    class procedure Execute(Checkpoints: TAiCheckpoints; Files: TAiTextAccess; OnRevert: TAiRevertEvent);
  end;

implementation

{$R *.dfm}

uses
  AiText, AiUI;

const
  ContextLines = 3;

destructor TAiChangesDialog.Destroy;
begin
  FPaths.Free;
  FOthers.Free;
  inherited;
end;

class procedure TAiChangesDialog.Execute(Checkpoints: TAiCheckpoints; Files: TAiTextAccess; OnRevert: TAiRevertEvent);
var
  D: TAiChangesDialog;
begin
  D := TAiChangesDialog.Create(Application);
  try
    KitPrepareDialog(D);
    D.FCheckpoints := Checkpoints;
    D.FFiles := Files;
    D.FOnRevert := OnRevert;
    D.FPaths := TStringList.Create;
    D.FOthers := TList.Create;
    PrepareDiffList(D.DiffList);
    D.FillScope;
    D.ShowModal;
  finally
    D.Free;
  end;
end;

function TAiChangesDialog.FromTurn: Integer;
begin
  if ScopeBox.ItemIndex < 0 then Result := 1
  else Result := Integer(ScopeBox.Items.Objects[ScopeBox.ItemIndex]);
end;

{ the chat's start, then every turn with changes; the choice kept where it can be }
procedure TAiChangesDialog.FillScope;
var
  Turns: TList;
  I, Was, T: Integer;
begin
  Was := FromTurn;
  Turns := TList.Create;
  try
    FCheckpoints.TurnsWithChanges(Turns);
    ScopeBox.Items.BeginUpdate;
    try
      ScopeBox.Items.Clear;
      ScopeBox.Items.AddObject('All changes of this chat', TObject(1));
      for I := 0 to Turns.Count - 1 do
      begin
        T := Integer(Turns[I]);
        ScopeBox.Items.AddObject(Format('From message %d on: %s', [T, Utf8ToIde(FCheckpoints.TurnLabel(T))]),
          TObject(T));
      end;
    finally
      ScopeBox.Items.EndUpdate;
    end;
  finally
    Turns.Free;
  end;
  ScopeBox.ItemIndex := 0;
  { the first entry of the turn chosen before: "All changes" before "From message 1 on" }
  for I := 0 to ScopeBox.Items.Count - 1 do
    if Integer(ScopeBox.Items.Objects[I]) = Was then
    begin
      ScopeBox.ItemIndex := I;
      Break;
    end;
  FillFiles;
end;

procedure TAiChangesDialog.FillFiles;
var
  I: Integer;
  First: TAiCheckpoint;
  S: string;
begin
  FCheckpoints.FilesFrom(FromTurn, FPaths);
  FCheckpoints.OthersFrom(FromTurn, FOthers);
  FileList.Items.BeginUpdate;
  try
    FileList.Items.Clear;
    for I := 0 to FPaths.Count - 1 do
    begin
      S := ExtractFileName(FPaths[I]);
      First := FCheckpoints.FirstFrom(FromTurn, FPaths[I]);
      if (First <> nil) and not First.Existed then S := S + '  (new)';
      FileList.Items.Add(S);
    end;
    for I := 0 to FOthers.Count - 1 do
      FileList.Items.Add(Utf8ToIde(TAiCheckpoint(FOthers[I]).Title));
  finally
    FileList.Items.EndUpdate;
  end;
  if FileList.Items.Count > 0 then FileList.ItemIndex := 0;
  ShowChosen;
end;

{ the chosen file's text before the changes against its text now }
procedure TAiChangesDialog.ShowChosen;
var
  I, Removed, Added: Integer;
  F, Now_, Note: string;
  First, Last: TAiCheckpoint;
  Exists: Boolean;
begin
  I := FileList.ItemIndex;
  if (I >= 0) and (I < FPaths.Count) then
  begin
    F := FPaths[I];
    First := FCheckpoints.FirstFrom(FromTurn, F);
    Last := FCheckpoints.LastFrom(FromTurn, F);
    Now_ := FFiles.ReadText(F, Exists);
    ShowDiff(DiffList, Utf8ToIde(First.Before), Utf8ToIde(Now_), ContextLines, Removed, Added);
    Note := Format('%s: %d lines removed, %d added.', [ExtractFileName(F), Removed, Added]);
    if not First.Existed then
      Note := ExtractFileName(F) + ': made by the assistant. Revert File deletes it (to the Recycle Bin).'
    else if not Exists then
      Note := ExtractFileName(F) + ' is gone. Revert File makes it again with its text of before.';
    if (Last <> nil) and ((Last.ExistsAfter <> Exists) or (Last.After <> Now_)) then
      Note := Note + ' Changed since the assistant''s last change: Revert File drops that too.';
  end
  else
  begin
    ShowDiff(DiffList, '', '', ContextLines, Removed, Added);
    if Chosen <> nil then
    begin
      if Chosen.CanUndo then
        Note := 'Revert Change puts this change back as it was before it.'
      else
        Note := 'This change cannot be put back here: undo it in the IDE (' + Chosen.Tool + ').';
    end
    else
      Note := 'The assistant has changed no file in this part of the chat.';
  end;
  NoteLabel.Caption := Note;
  NoteLabel.Hint := Note;
  UpdateButtons;
end;

{ the change of Others chosen; nil for a file or nothing }
function TAiChangesDialog.Chosen: TAiCheckpoint;
var
  I: Integer;
begin
  I := FileList.ItemIndex - FPaths.Count;
  if (FileList.ItemIndex >= 0) and (I >= 0) and (I < FOthers.Count) then Result := TAiCheckpoint(FOthers[I])
  else Result := nil;
end;

function TAiChangesDialog.UndoableCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FOthers.Count - 1 do
    if TAiCheckpoint(FOthers[I]).CanUndo then Inc(Result);
end;

{ the one Revert button for a file or for a change that can be put back }
procedure TAiChangesDialog.UpdateButtons;
begin
  if Chosen <> nil then RevertFileButton.Caption := 'Revert &Change' else RevertFileButton.Caption := 'Revert &File';
  RevertFileButton.Enabled := Assigned(FOnRevert) and (FileList.ItemIndex >= 0) and
    ((FileList.ItemIndex < FPaths.Count) or ((Chosen <> nil) and Chosen.CanUndo));
  RevertAllButton.Enabled := Assigned(FOnRevert) and (FPaths.Count + UndoableCount > 0);
end;

procedure TAiChangesDialog.ScopeBoxChange(Sender: TObject);
begin
  FillFiles;
end;

procedure TAiChangesDialog.FileListClick(Sender: TObject);
begin
  ShowChosen;
end;

procedure TAiChangesDialog.DiffListDrawItem(Control: TWinControl; Index: Integer; Rect: TRect;
  State: TOwnerDrawState);
begin
  DrawDiffItem(DiffList, Index, Rect, State);
end;

procedure TAiChangesDialog.RevertFileButtonClick(Sender: TObject);
var
  F: string;
begin
  if (Chosen <> nil) and Chosen.CanUndo then
  begin
    if MessageBox(Handle, PChar(Format('Put back "%s"?', [Utf8ToIde(Chosen.Title)])), 'AI Assistant',
      MB_YESNO or MB_ICONQUESTION) <> IDYES then Exit;
    if FOnRevert(FromTurn, '', Chosen) then FillScope;
    Exit;
  end;
  if (FileList.ItemIndex < 0) or (FileList.ItemIndex >= FPaths.Count) then Exit;
  F := FPaths[FileList.ItemIndex];
  if MessageBox(Handle, PChar(Format('Put %s back as it was before the assistant''s changes shown?',
    [ExtractFileName(F)])), 'AI Assistant', MB_YESNO or MB_ICONQUESTION) <> IDYES then Exit;
  if FOnRevert(FromTurn, F, nil) then FillScope;
end;

procedure TAiChangesDialog.RevertAllButtonClick(Sender: TObject);
var
  N: Integer;
begin
  N := FPaths.Count + UndoableCount;
  if N = 0 then Exit;
  if MessageBox(Handle, PChar(Format('Put the %d change(s) shown back as they were before the assistant made them?',
    [N])), 'AI Assistant', MB_YESNO or MB_ICONQUESTION) <> IDYES then Exit;
  if FOnRevert(FromTurn, '', nil) then FillScope;
end;

end.
