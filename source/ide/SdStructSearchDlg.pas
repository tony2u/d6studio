{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdStructSearchDlg;

{ D6 Studio - the Structural Search dialog (Search | Structural Search): a pattern of code with placeholders, where to
  look, and the library of saved patterns (choose one, save, delete, import, export); Structural Replace's (Search |
  Structural Replace) has the replacement's box too, which Structural Search hides. Editor Options | Inspections
  opens it on one saved pattern (Edit): its name, pattern, replacement and message, no place. }

interface

uses
  Classes, Controls, Forms, StdCtrls, ExtCtrls, SdDialogs, SdStructSearch;

type
  TStructSearchDlg = class(TForm)
    lblPattern: TLabel;
    lblReplace: TLabel;
    lblName: TLabel;
    lblMessage: TLabel;
    lblFolder: TLabel;
    memPattern: TMemo;
    memReplace: TMemo;
    cbName: TComboBox;
    btnSave: TButton;
    btnDelete: TButton;
    btnImport: TButton;
    btnExport: TButton;
    edMessage: TEdit;
    gbWhere: TGroupBox;
    rbProject: TRadioButton;
    rbGroup: TRadioButton;
    rbOpenFiles: TRadioButton;
    rbFolder: TRadioButton;
    chkRecurse: TCheckBox;
    edFolder: TEdit;
    pnlFooter: TPanel;
    lnFooter: TShape;
    btnOK: TButton;
    btnCancel: TButton;
    btnHelp: TButton;
    procedure FormCreate(Sender: TObject);
    procedure btnOKClick(Sender: TObject);
    procedure cbNameSelect(Sender: TObject);
    procedure btnSaveClick(Sender: TObject);
    procedure btnDeleteClick(Sender: TObject);
    procedure btnImportClick(Sender: TObject);
    procedure btnExportClick(Sender: TObject);
  private
    FLib: TStructLibrary;
    FReplace, FEditOnly: Boolean;
    FLibChanged: Boolean;            // a pattern saved, deleted or imported
    procedure FillNames;
    procedure HideRows(Controls: array of TControl; Below: Integer; Gap: Integer);
    function PatternValid(NeedName: Boolean): Boolean;
  public
    class function Execute(AOwner: TComponent; var Opts: TStructSearchRec; Lib: TStructLibrary;
      EditOnly: Boolean): Boolean;
  end;

var
  StructSearchDlg: TStructSearchDlg;

implementation

uses
  Windows, SysUtils, SdUI;

{$R *.dfm}

procedure TStructSearchDlg.FormCreate(Sender: TObject);
begin
  UIPrepareForm(Self);
  PathBox(edFolder, True);
end;

{ the saved patterns' names in the box, its text kept }
procedure TStructSearchDlg.FillNames;
var
  I: Integer;
  S: string;
begin
  S := cbName.Text;
  cbName.Items.BeginUpdate;
  try
    cbName.Items.Clear;
    for I := 0 to FLib.Count - 1 do cbName.Items.Add(FLib[I].Name);
  finally
    cbName.Items.EndUpdate;
  end;
  cbName.Text := S;
  btnDelete.Enabled := FLib.Count > 0;
  btnExport.Enabled := FLib.Count > 0;
end;

{ Controls hidden; what lies below Below moves up by Gap, the dialog shrinks by it }
procedure TStructSearchDlg.HideRows(Controls: array of TControl; Below: Integer; Gap: Integer);
var
  I: Integer;
begin
  for I := 0 to High(Controls) do Controls[I].Visible := False;
  for I := 0 to ControlCount - 1 do
    if Self.Controls[I].Top > Below then Self.Controls[I].Top := Self.Controls[I].Top - Gap;
  ClientHeight := ClientHeight - Gap;
end;

{ the pattern compiles, the replacement names only its placeholders; NeedName: a name to save it under }
function TStructSearchDlg.PatternValid(NeedName: Boolean): Boolean;
var
  M: TStructMatcher;
  Missing: string;
begin
  Result := False;
  if not DialogValid(Self, Trim(memPattern.Text) <> '', 'Type the code to find, with placeholders: $X$.Free;',
    memPattern) then Exit;
  M := TStructMatcher.Create(memPattern.Text);
  try
    if not DialogValid(Self, M.Error, memPattern) then Exit;
    if memReplace.Visible or NeedName then
    begin
      Missing := StructMissingNames(memReplace.Text, M);
      if not DialogValid(Self, Missing = '', Format('The replacement names %s, which the pattern does not have.',
        [Missing]), memReplace) then Exit;
    end;
  finally
    M.Free;
  end;
  if NeedName and not DialogValid(Self, Trim(cbName.Text) <> '', 'Give the pattern a name.', cbName) then Exit;
  Result := True;
end;

procedure TStructSearchDlg.btnOKClick(Sender: TObject);
begin
  if not PatternValid(FEditOnly) then Exit;
  if FReplace and not FEditOnly and not DialogValid(Self, Trim(memReplace.Text) <> '',
    'Type what replaces each match, with the pattern''s placeholders: FreeAndNil($X$);', memReplace) then Exit;
  ModalResult := mrOk;
end;

{ a saved pattern chosen: its pattern, replacement and message in the boxes }
procedure TStructSearchDlg.cbNameSelect(Sender: TObject);
var
  P: TStructPattern;
begin
  if cbName.ItemIndex < 0 then Exit;
  P := FLib[cbName.ItemIndex];
  memPattern.Text := P.Pattern;
  memReplace.Text := P.Replace;
  edMessage.Text := P.Message;
end;

{ the boxes saved under the name: a pattern of that name changed, else a new one }
procedure TStructSearchDlg.btnSaveClick(Sender: TObject);
var
  I: Integer;
  P: TStructPattern;
begin
  if Trim(cbName.Text) = '' then cbName.Text := FLib.NewName;
  if not PatternValid(True) then Exit;
  I := FLib.IndexOfName(Trim(cbName.Text));
  if I >= 0 then P := FLib[I]
  else
  begin
    P := TStructPattern.Create;
    P.Name := Trim(cbName.Text);
    FLib.Insert(P, FLib.Count);
  end;
  P.Pattern := memPattern.Text;
  P.Replace := memReplace.Text;
  P.Message := Trim(edMessage.Text);
  FLibChanged := True;
  FillNames;
  cbName.ItemIndex := FLib.IndexOf(P);
end;

procedure TStructSearchDlg.btnDeleteClick(Sender: TObject);
var
  I: Integer;
begin
  I := FLib.IndexOfName(Trim(cbName.Text));
  if not DialogValid(Self, I >= 0, 'Choose the saved pattern to delete.', cbName) then Exit;
  if MessageBox(Handle, PChar(Format('Delete the pattern ''%s''?', [FLib[I].Name])), 'Delete Pattern',
    MB_YESNO or MB_ICONQUESTION) <> IDYES then Exit;
  FLib.Delete(I);
  FLibChanged := True;
  cbName.Text := '';
  FillNames;
end;

procedure TStructSearchDlg.btnImportClick(Sender: TObject);
var
  Files: TStringList;
  I, N: Integer;
begin
  Files := TStringList.Create;
  try
    if not BrowseFiles('Import Patterns', StructFileFilter, Files) then Exit;
    N := 0;
    for I := 0 to Files.Count - 1 do
      try
        Inc(N, FLib.ImportFile(Files[I]));
      except
        on E: Exception do MessageBox(Handle, PChar(Files[I] + ': ' + E.Message), 'Import Patterns', MB_OK or MB_ICONERROR);
      end;
    if N = 0 then
      MessageBox(Handle, 'No patterns were found in the files.', 'Import Patterns', MB_OK or MB_ICONINFORMATION);
    if N > 0 then FLibChanged := True;
    FillNames;
  finally
    Files.Free;
  end;
end;

{ every saved pattern into a file }
procedure TStructSearchDlg.btnExportClick(Sender: TObject);
var
  FileName: string;
  L: TList;
  I: Integer;
begin
  FileName := 'Patterns' + StructFileExt;
  if not BrowseFile('Export Patterns', StructFileFilter, FileName, bfSave, Copy(StructFileExt, 2, MaxInt)) then Exit;
  L := TList.Create;
  try
    for I := 0 to FLib.Count - 1 do L.Add(FLib[I]);
    try
      FLib.ExportFile(FileName, L);
    except
      on E: Exception do MessageBox(Handle, PChar(FileName + ': ' + E.Message), 'Export Patterns', MB_OK or MB_ICONERROR);
    end;
  finally
    L.Free;
  end;
end;

class function TStructSearchDlg.Execute(AOwner: TComponent; var Opts: TStructSearchRec; Lib: TStructLibrary;
  EditOnly: Boolean): Boolean;
var
  D: TStructSearchDlg;
  Gap: Integer;
begin
  D := TStructSearchDlg.Create(AOwner);
  try
    D.FLib := Lib;
    D.FReplace := Opts.Replace;
    D.FEditOnly := EditOnly;
    if not EditOnly then D.FillNames;
    D.cbName.Text := Opts.Name;
    D.memPattern.Text := Opts.Pattern;
    D.memReplace.Text := Opts.ReplaceText;
    D.edMessage.Text := Opts.Message;
    if EditOnly then
    begin
      { the name, pattern, replacement and message only: no library buttons, no place }
      D.Caption := 'Edit Pattern';
      D.HideRows([D.btnSave, D.btnDelete, D.btnImport, D.btnExport], D.cbName.Top, D.edMessage.Top - D.btnSave.Top);
      Gap := D.edFolder.Top + D.edFolder.Height - (D.edMessage.Top + D.edMessage.Height);
      D.HideRows([D.gbWhere, D.edFolder, D.lblFolder], D.edMessage.Top, Gap);
    end
    else
    begin
      if Opts.Replace then
      begin
        D.Caption := 'Structural Replace';
        D.btnOK.Caption := 'Replace';
      end
      else
        D.HideRows([D.lblReplace, D.memReplace], D.memPattern.Top, D.memReplace.Top - D.memPattern.Top);
      case Opts.Where of
        1: D.rbGroup.Checked := True;
        2: D.rbOpenFiles.Checked := True;
        3: D.rbFolder.Checked := True;
      else
        D.rbProject.Checked := True;
      end;
      D.chkRecurse.Checked := Opts.Recurse;
      D.edFolder.Text := Opts.Directory;
    end;
    Result := D.ShowModal = mrOk;
    Opts.LibChanged := D.FLibChanged;
    if Result then
    begin
      Opts.Pattern := D.memPattern.Text;
      Opts.ReplaceText := D.memReplace.Text;
      Opts.Message := Trim(D.edMessage.Text);
      Opts.Name := Trim(D.cbName.Text);
      if not EditOnly then
      begin
        if D.rbFolder.Checked then Opts.Where := 3
        else if D.rbOpenFiles.Checked then Opts.Where := 2
        else if D.rbGroup.Checked then Opts.Where := 1
        else Opts.Where := 0;
        Opts.Recurse := D.chkRecurse.Checked;
        Opts.Directory := D.edFolder.Text;
      end;
    end;
  finally
    D.Free;
  end;
end;

end.
