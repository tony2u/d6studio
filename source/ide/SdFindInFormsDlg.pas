{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdFindInFormsDlg;

{ D6 Studio - the Find in Forms dialog (Search | Find in Forms): which components of which forms - their class, name,
  a property and its value -, and Replace in Forms' (Search | Replace in Forms): the same dialog with the action's
  rows, which Find in Forms hides. }

interface

uses
  Classes, Controls, Forms, StdCtrls, ExtCtrls, SdDialogs;

type
  TFindInFormsDlg = class(TForm)
    lblClass: TLabel;
    lblName: TLabel;
    lblProp: TLabel;
    lblValue: TLabel;
    lblFolder: TLabel;
    lblAction: TLabel;
    lblTarget: TLabel;
    lblNewValue: TLabel;
    edClass: TEdit;
    chkDescendants: TCheckBox;
    edName: TEdit;
    edProp: TEdit;
    edValue: TEdit;
    gbOptions: TGroupBox;
    chkCase: TCheckBox;
    chkWholeValue: TCheckBox;
    chkRegExp: TCheckBox;
    chkRecurse: TCheckBox;
    gbWhere: TGroupBox;
    rbProject: TRadioButton;
    rbGroup: TRadioButton;
    rbOpenForms: TRadioButton;
    rbFolder: TRadioButton;
    edFolder: TEdit;
    cbAction: TComboBox;
    edTarget: TEdit;
    edNewValue: TEdit;
    pnlFooter: TPanel;
    lnFooter: TShape;
    btnOK: TButton;
    btnCancel: TButton;
    btnHelp: TButton;
    procedure FormCreate(Sender: TObject);
    procedure cbActionChange(Sender: TObject);
    procedure btnOKClick(Sender: TObject);
  private
    FReplace: Boolean;
    procedure HideAction;
  public
    class function Execute(AOwner: TComponent; var Opts: TFindInFormsRec): Boolean;
  end;

var
  FindInFormsDlg: TFindInFormsDlg;

implementation

uses
  SysUtils, SdUI, SdDfmText;

{$R *.dfm}

const
  TargetCaptions: array[TFormReplaceAction] of string = ('P&roperty:', 'P&roperty:', 'Ne&w class:', 'Ne&w names:');

procedure TFindInFormsDlg.FormCreate(Sender: TObject);
begin
  UIPrepareForm(Self);
  PathBox(edFolder, True);
end;

{ Find in Forms: no action's rows; the dialog ends above them }
procedure TFindInFormsDlg.HideAction;
var
  D: Integer;
begin
  D := pnlFooter.Top - (edFolder.Top + edFolder.Height + 12);
  lblAction.Visible := False;
  cbAction.Visible := False;
  lblTarget.Visible := False;
  edTarget.Visible := False;
  lblNewValue.Visible := False;
  edNewValue.Visible := False;
  pnlFooter.Top := pnlFooter.Top - D;
  ClientHeight := ClientHeight - D;
end;

{ the action's rows: what its target is, a new value only for Set }
procedure TFindInFormsDlg.cbActionChange(Sender: TObject);
var
  A: TFormReplaceAction;
begin
  A := TFormReplaceAction(cbAction.ItemIndex);
  lblTarget.Caption := TargetCaptions[A];
  lblNewValue.Enabled := A = fraSetValue;
  edNewValue.Enabled := A = fraSetValue;
end;

{ Replace in Forms needs its target: a property, a class, a pattern of names that makes identifiers }
procedure TFindInFormsDlg.btnOKClick(Sender: TObject);
var
  T: string;
begin
  if FReplace then
  begin
    T := Trim(edTarget.Text);
    case TFormReplaceAction(cbAction.ItemIndex) of
      fraSetValue, fraRemoveProp:
        if not DialogValid(Self, DfmIsName(T),
          'Name the property, as the form file names it (Font.Name).', edTarget) then Exit;
      fraReplaceClass:
        if not DialogValid(Self, IsValidIdent(T), 'Name the class that replaces the components'' (TW11TextBox).',
          edTarget) then Exit;
      fraRename:
        if not DialogValid(Self, IsValidIdent(StringReplace(T, '*', 'X', [])) and (Pos('*', Copy(T, Pos('*', T) + 1, MaxInt)) = 0),
          'Give the pattern of the new names: a name, its * standing for what the * of Name matched (ed*).', edTarget) then Exit;
    end;
  end;
  ModalResult := mrOk;
end;

class function TFindInFormsDlg.Execute(AOwner: TComponent; var Opts: TFindInFormsRec): Boolean;
var
  D: TFindInFormsDlg;
begin
  D := TFindInFormsDlg.Create(AOwner);
  try
    D.FReplace := Opts.Replace;
    if Opts.Replace then
    begin
      D.Caption := 'Replace in Forms';
      D.btnOK.Caption := 'Replace';
      D.cbAction.ItemIndex := Ord(Opts.Action);
      D.edTarget.Text := Opts.Target;
      D.edNewValue.Text := Opts.NewValue;
      D.cbActionChange(nil);
    end
    else
      D.HideAction;
    D.edClass.Text := Opts.ClassMask;
    D.chkDescendants.Checked := Opts.Descendants;
    D.edName.Text := Opts.NameMask;
    D.edProp.Text := Opts.PropMask;
    D.edValue.Text := Opts.ValueText;
    D.chkCase.Checked := Opts.MatchCase;
    D.chkWholeValue.Checked := Opts.WholeValue;
    D.chkRegExp.Checked := Opts.RegExp;
    D.chkRecurse.Checked := Opts.Recurse;
    case Opts.Where of
      1: D.rbGroup.Checked := True;
      2: D.rbOpenForms.Checked := True;
      3: D.rbFolder.Checked := True;
    else
      D.rbProject.Checked := True;
    end;
    D.edFolder.Text := Opts.Directory;
    Result := D.ShowModal = mrOk;
    if Result then
    begin
      Opts.ClassMask := Trim(D.edClass.Text);
      Opts.Descendants := D.chkDescendants.Checked;
      Opts.NameMask := Trim(D.edName.Text);
      Opts.PropMask := Trim(D.edProp.Text);
      Opts.ValueText := D.edValue.Text;
      Opts.MatchCase := D.chkCase.Checked;
      Opts.WholeValue := D.chkWholeValue.Checked;
      Opts.RegExp := D.chkRegExp.Checked;
      Opts.Recurse := D.chkRecurse.Checked;
      if D.rbFolder.Checked then Opts.Where := 3
      else if D.rbOpenForms.Checked then Opts.Where := 2
      else if D.rbGroup.Checked then Opts.Where := 1
      else Opts.Where := 0;
      Opts.Directory := D.edFolder.Text;
      if Opts.Replace then
      begin
        Opts.Action := TFormReplaceAction(D.cbAction.ItemIndex);
        Opts.Target := Trim(D.edTarget.Text);
        Opts.NewValue := D.edNewValue.Text;
      end;
    end;
  finally
    D.Free;
  end;
end;

end.
