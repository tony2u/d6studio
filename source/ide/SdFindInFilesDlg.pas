{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdFindInFilesDlg;

{ D6 Studio - the Find in Files dialog (Search | Find in Files), and Replace in Files' (Search | Replace in Files):
  the same dialog with the replacement's row, which Find in Files hides (the rows below it move up). }

interface

uses
  Classes, Controls, Forms, StdCtrls, ExtCtrls, SdDialogs;

type
  TFindInFilesDlg = class(TForm)
    lblFind: TLabel;
    lblDirectory: TLabel;
    lblMask: TLabel;
    lblReplace: TLabel;
    edFind: TEdit;
    edReplace: TEdit;
    gbOptions: TGroupBox;
    chkCase: TCheckBox;
    chkWholeWord: TCheckBox;
    chkRecurse: TCheckBox;
    chkRegExp: TCheckBox;
    gbWhere: TGroupBox;
    rbProject: TRadioButton;
    rbOpenFiles: TRadioButton;
    rbDirectories: TRadioButton;
    edDirectory: TEdit;
    edMask: TEdit;
    pnlFooter: TPanel;
    lnFooter: TShape;
    btnOK: TButton;
    btnCancel: TButton;
    btnHelp: TButton;
    procedure FormCreate(Sender: TObject);
  private
    procedure HideReplace;
  public
    class function Execute(AOwner: TComponent; var Opts: TFindInFilesRec): Boolean;
  end;

var
  FindInFilesDlg: TFindInFilesDlg;

implementation

uses
  SdUI;

{$R *.dfm}

procedure TFindInFilesDlg.FormCreate(Sender: TObject);
begin
  UIPrepareForm(Self);
  PathBox(edDirectory, True);
end;

{ Find in Files: no replacement's row; what lies below it moves up into its place }
procedure TFindInFilesDlg.HideReplace;
var
  I, D: Integer;
begin
  D := edReplace.Top - edFind.Top;
  lblReplace.Visible := False;
  edReplace.Visible := False;
  for I := 0 to ControlCount - 1 do
    if Controls[I].Top > edReplace.Top then Controls[I].Top := Controls[I].Top - D;
  ClientHeight := ClientHeight - D;
end;

class function TFindInFilesDlg.Execute(AOwner: TComponent; var Opts: TFindInFilesRec): Boolean;
var
  D: TFindInFilesDlg;
begin
  D := TFindInFilesDlg.Create(AOwner);
  try
    if Opts.Replace then
    begin
      D.Caption := 'Replace in Files';
      D.btnOK.Caption := 'Replace';
      D.edReplace.Text := Opts.ReplaceText;
    end
    else
      D.HideReplace;
    D.edFind.Text := Opts.FindText;
    D.chkCase.Checked := Opts.MatchCase;
    D.chkWholeWord.Checked := Opts.WholeWord;
    D.chkRegExp.Checked := Opts.RegExp;
    D.chkRecurse.Checked := Opts.Recurse;
    case Opts.Where of
      1: D.rbOpenFiles.Checked := True;
      2: D.rbDirectories.Checked := True;
    else
      D.rbProject.Checked := True;
    end;
    D.edDirectory.Text := Opts.Directory;
    D.edMask.Text := Opts.Mask;
    Result := (D.ShowModal = mrOk) and (D.edFind.Text <> '');
    if Result then
    begin
      Opts.FindText := D.edFind.Text;
      Opts.MatchCase := D.chkCase.Checked;
      Opts.WholeWord := D.chkWholeWord.Checked;
      Opts.RegExp := D.chkRegExp.Checked;
      if Opts.Replace then Opts.ReplaceText := D.edReplace.Text;
      Opts.Recurse := D.chkRecurse.Checked;
      if D.rbDirectories.Checked then Opts.Where := 2
      else if D.rbOpenFiles.Checked then Opts.Where := 1
      else Opts.Where := 0;
      Opts.Directory := D.edDirectory.Text;
      Opts.Mask := D.edMask.Text;
    end;
  finally
    D.Free;
  end;
end;

end.