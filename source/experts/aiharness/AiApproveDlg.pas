{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiApproveDlg;

{ The approval of a change the assistant wants to make: what changes (the tool's preview) as one
  list of lines - those at the start and the end that the text that goes and the text that comes
  share as context, between them the lines that go (red ground, '-') and the lines that come
  (green ground, '+') - and the user's answer: allow it, allow it and every later call of its
  kind (edits, file changes, builds and runs, debugger steps) in this chat, or deny it with words
  for the assistant. Edit Text shows the text the call proposes (an edit's new text, an insert's,
  a new file's content) in a box where the user may change it before allowing the call. There is
  no default button: Enter in the reason box must not allow a change. The look is a task dialog's, as D6 Studio's messages:
  the content on clWindow, the buttons in a footer below a flat line; the IDE's fonts, the lines in
  its editor's. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls, AiCore, AiAgent;

type
  TAiApproveDialog = class(TForm)
    TitleLabel: TLabel;
    NotesLabel: TLabel;
    DiffList: TListBox;
    EditMemo: TMemo;
    ReasonLabel: TLabel;
    ReasonEdit: TEdit;
    Footer: TPanel;
    FooterLine: TShape;
    EditButton: TButton;
    AllowButton: TButton;
    AllowAllButton: TButton;
    DenyButton: TButton;
    procedure DiffListDrawItem(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
    procedure EditButtonClick(Sender: TObject);
  private
    procedure LayoutButtons;
  protected
    procedure Loaded; override;
  public
    { Kind: what Allow all allows. Reason: UTF-8. The user's own text: Change.Edited, EditText }
    class function Execute(Tool: TAiTool; Change: TAiChangePreview; Kind: TAiApprovalKind;
      out Reason: string): TAiApproval;
  end;

{ the user's answer of the dialog's result }
function ApprovalOf(ModalResult: Integer): TAiApproval;

implementation

{$R *.dfm}

uses
  Menus, AiText, AiUI;

{ Allow all's result set here: a .dfm keeps a ModalResult as its number, and mrAll is 8 in Delphi 6 but 12 in RAD Studio,
  where 8 is mrClose - an Allow all there came back as a denial }
procedure TAiApproveDialog.Loaded;
begin
  inherited;
  AllowAllButton.ModalResult := mrAll;
end;

function ApprovalOf(ModalResult: Integer): TAiApproval;
begin
  case ModalResult of
    mrYes: Result := aaAllow;
    mrAll: Result := aaAllowAll;
  else
    Result := aaDeny;
  end;
end;

procedure TAiApproveDialog.DiffListDrawItem(Control: TWinControl; Index: Integer; Rect: TRect;
  State: TOwnerDrawState);
begin
  DrawDiffItem(DiffList, Index, Rect, State);
end;

{ the proposed text in its box, or the change's lines again }
procedure TAiApproveDialog.EditButtonClick(Sender: TObject);
begin
  EditMemo.Visible := not EditMemo.Visible;
  DiffList.Visible := not EditMemo.Visible;
  if EditMemo.Visible then
  begin
    EditButton.Caption := 'Show &Changes';
    EditMemo.SetFocus;
  end
  else
    EditButton.Caption := '&Edit Text';
end;

{ Allow all as wide as its caption (the kind's), the buttons that close the dialog right-aligned }
procedure TAiApproveDialog.LayoutButtons;
const
  Gap = 8;
var
  W: Integer;
begin
  Canvas.Font := AllowAllButton.Font;
  W := Canvas.TextWidth(StripHotkey(AllowAllButton.Caption)) + 32;
  if W < AllowButton.Width then W := AllowButton.Width;
  AllowAllButton.Width := W;
  AllowAllButton.Left := DenyButton.Left - Gap - W;
  AllowButton.Left := AllowAllButton.Left - Gap - AllowButton.Width;
end;

function Lines(N: Integer): string;
begin
  if N = 1 then Result := '1 line' else Result := Format('%d lines', [N]);
end;

class function TAiApproveDialog.Execute(Tool: TAiTool; Change: TAiChangePreview; Kind: TAiApprovalKind;
  out Reason: string): TAiApproval;
var
  D: TAiApproveDialog;
  Removed, Added: Integer;
  Notes, Counts, Shown, Typed: string;
begin
  D := TAiApproveDialog.Create(Application);
  try
    KitPrepareDialog(D);
    D.AllowAllButton.Caption := 'Allow a&ll ' + ApprovalKindText(Kind);
    D.AllowAllButton.Hint := 'Allows this call and every later one of its kind in this chat without asking.';
    D.AllowAllButton.ShowHint := True;
    D.LayoutButtons;
    D.EditButton.Visible := Change.EditName <> '';
    D.EditMemo.Font := D.DiffList.Font;
    { the proposed text in the IDE's strings with CR LF; read back in the line ends it came in }
    Shown := Utf8ToIde(NormalizeNewLines(Change.EditText, #13#10));
    D.EditMemo.Text := Shown;
    D.TitleLabel.Font.Color := KitAccent;
    PrepareDiffList(D.DiffList);
    D.TitleLabel.Caption := Change.Title;
    { the change's lines, all of them }
    ShowDiff(D.DiffList, Change.Before, Change.After, -1, Removed, Added);
    if Change.IsAction then Counts := ''
    else if Removed = 0 then Counts := Format('Adds %s.', [Lines(Added)])
    else if Added = 0 then Counts := Format('Removes %s.', [Lines(Removed)])
    else Counts := Format('Replaces %s with %d.', [Lines(Removed), Added]);
    if Counts <> '' then Counts := '  ' + Counts;
    if Change.Notes <> '' then Notes := Change.Notes + Counts + '  (' + Tool.Name + ')'
    else Notes := 'The assistant asks to use ' + Tool.Name + '.' + Counts;
    D.NotesLabel.Caption := Notes;
    Result := ApprovalOf(D.ShowModal);
    Reason := IdeToUtf8(Trim(D.ReasonEdit.Text));
    Typed := D.EditMemo.Text;
    if (Result <> aaDeny) and (Change.EditName <> '') and (Typed <> Shown) then
    begin
      Change.Edited := True;
      if Pos(#13, Change.EditText) > 0 then Change.EditText := IdeToUtf8(Typed)
      else Change.EditText := NormalizeNewLines(IdeToUtf8(Typed), #10);
    end;
  finally
    D.Free;
  end;
end;

end.