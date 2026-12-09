{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdNewTestDlg;

{ File | New | Other | Test Case: the unit to test, its class (or its own routines), the methods to write tests for
  and the name of the test unit. The IDE gives the units and, for a unit, its classes and their public methods
  (OnMembers); it writes the test unit (SdProject.NewTestCaseSource). }

interface

uses
  Windows, Messages, SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, CheckLst;

type
  { the classes of FileName - '' first for the unit's own routines - each with its public methods in a TStringList of
    their names (Objects; the dialog frees them) }
  TTestMembersEvent = procedure(const FileName: string; Classes: TStrings) of object;

  TNewTestDlg = class(TForm)
    lblUnit: TLabel;
    cbUnit: TComboBox;
    lblClass: TLabel;
    cbClass: TComboBox;
    lblMethods: TLabel;
    lbMethods: TCheckListBox;
    lblName: TLabel;
    edName: TEdit;
    pnlFooter: TPanel;
    lnFooter: TShape;
    btnOK: TButton;
    btnCancel: TButton;
    btnHelp: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure cbUnitChange(Sender: TObject);
    procedure cbClassChange(Sender: TObject);
    procedure btnOKClick(Sender: TObject);
  private
    FUnits: TStrings;
    FClasses: TStringList;
    FDir: string;
    FOnMembers: TTestMembersEvent;
    procedure ClearClasses;
  public
    { Units: the files of the units to choose from, Default the one chosen first; Dir: the test project's folder (the
      test unit must not be there yet). UnitFile, AClass ('' the unit's routines), Methods and TestUnit: the choice }
    class function Execute(AOwner: TComponent; Units: TStrings; Default: Integer; const Dir: string;
      OnMembers: TTestMembersEvent; out UnitFile, AClass, TestUnit: string; Methods: TStrings): Boolean;
  end;

var
  NewTestDlg: TNewTestDlg;

implementation

uses
  SdUI, SdDialogs;

{$R *.dfm}

const
  RoutinesCaption = '(the unit''s routines)';

procedure TNewTestDlg.FormCreate(Sender: TObject);
begin
  UIPrepareForm(Self);
  FClasses := TStringList.Create;
end;

procedure TNewTestDlg.FormDestroy(Sender: TObject);
begin
  ClearClasses;
  FClasses.Free;
end;

procedure TNewTestDlg.ClearClasses;
var
  I: Integer;
begin
  for I := 0 to FClasses.Count - 1 do FClasses.Objects[I].Free;
  FClasses.Clear;
end;

{ the unit's classes, the first one with methods chosen, and the test unit's name }
procedure TNewTestDlg.cbUnitChange(Sender: TObject);
var
  I, First: Integer;
begin
  ClearClasses;
  cbClass.Items.Clear;
  if cbUnit.ItemIndex < 0 then Exit;
  if Assigned(FOnMembers) then FOnMembers(FUnits[cbUnit.ItemIndex], FClasses);
  First := -1;
  for I := 0 to FClasses.Count - 1 do
  begin
    if FClasses[I] = '' then cbClass.Items.Add(RoutinesCaption) else cbClass.Items.Add(FClasses[I]);
    if (First < 0) and (TStringList(FClasses.Objects[I]).Count > 0) and (FClasses[I] <> '') then First := I;
  end;
  if (First < 0) and (FClasses.Count > 0) then First := 0;
  cbClass.ItemIndex := First;
  edName.Text := 'Test' + ChangeFileExt(ExtractFileName(FUnits[cbUnit.ItemIndex]), '');
  cbClassChange(nil);
end;

procedure TNewTestDlg.cbClassChange(Sender: TObject);
var
  I: Integer;
begin
  lbMethods.Items.Clear;
  if cbClass.ItemIndex < 0 then Exit;
  lbMethods.Items.Assign(TStringList(FClasses.Objects[cbClass.ItemIndex]));
  for I := 0 to lbMethods.Items.Count - 1 do lbMethods.Checked[I] := True;
end;

procedure TNewTestDlg.btnOKClick(Sender: TObject);
var
  Msg: string;
begin
  Msg := '';
  if cbUnit.ItemIndex < 0 then Msg := 'Choose the unit to test.'
  else if not IsValidIdent(edName.Text) then Msg := 'The test unit''s name must be an identifier.'
  else if FileExists(FDir + edName.Text + '.pas') then
    Msg := Format('%s.pas is in the test project''s folder already.', [edName.Text]);
  if DialogValid(Self, Msg, edName) then ModalResult := mrOk;
end;

class function TNewTestDlg.Execute(AOwner: TComponent; Units: TStrings; Default: Integer; const Dir: string;
  OnMembers: TTestMembersEvent; out UnitFile, AClass, TestUnit: string; Methods: TStrings): Boolean;
var
  D: TNewTestDlg;
  I: Integer;
begin
  D := TNewTestDlg.Create(AOwner);
  try
    D.FUnits := Units;
    D.FDir := Dir;
    D.FOnMembers := OnMembers;
    for I := 0 to Units.Count - 1 do D.cbUnit.Items.Add(ChangeFileExt(ExtractFileName(Units[I]), ''));
    D.cbUnit.ItemIndex := Default;
    D.cbUnitChange(nil);
    Result := D.ShowModal = mrOk;
    if not Result then Exit;
    UnitFile := Units[D.cbUnit.ItemIndex];
    if D.cbClass.ItemIndex >= 0 then AClass := D.FClasses[D.cbClass.ItemIndex] else AClass := '';
    TestUnit := D.edName.Text;
    Methods.Clear;
    for I := 0 to D.lbMethods.Items.Count - 1 do
      if D.lbMethods.Checked[I] then Methods.Add(D.lbMethods.Items[I]);
  finally
    D.Free;
  end;
end;

end.
