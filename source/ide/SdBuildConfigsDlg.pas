{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdBuildConfigsDlg;

{ D6 Studio - Project | Configuration Manager: the build configurations of the active project
  (SdBuildConfigs) in one list, the commands beside it acting on the one chosen (the list, Apply,
  Rename... and Delete... are TNamedListDlg's).

  * the list: every configuration; the active one in bold and marked "(active)", chosen when the
    dialog opens;
  * Activate (Enter, a double click): the chosen configuration's options become the project's; the
    dialog stays open;
  * New...: a configuration of a new name with the options of the chosen one - as they are, for
    debugging or for a release -, with output folders of its own unless they are declined;
  * Rename...: the chosen configuration under another name;
  * Delete...: removes the chosen configuration, after a question - not the active one;
  * the line under them names the active configuration and the options a configuration has.

  Every change is saved into the project's .dof at once. }

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls, ActnList, SdInputDlg,
  SdNamedListDlg, SdProject;

type
  TBuildConfigsDlg = class(TNamedListDlg)
    btnNew: TButton;
    aNew: TAction;
    procedure aNewExecute(Sender: TObject);
  private
    FProject: TSdProject;
    FActive: string;                 // the active configuration as ReadNames read it
  protected
    function ItemWord: string; override;
    procedure ReadNames(Names: TStringList); override;
    function CurrentName: string; override;
    function NameMarks(const Name: string): string; override;
    function StatusText: string; override;
    function CanApply(const Name: string): Boolean; override;
    procedure ApplyName(const Name: string); override;
    function ApplyCloses: Boolean; override;
    procedure RenameName(const OldName, NewName: string); override;
    function CanDelete(const Name: string): Boolean; override;
    procedure DeleteName(const Name: string); override;
    procedure ChangeFailed(E: Exception); override;
  public
    class procedure Execute(AOwner: TComponent; Project: TSdProject);
  end;

implementation

{$R *.dfm}

uses
  SdBuildConfigs, SdRefactorDlg, SdDialogs;

function TBuildConfigsDlg.ItemWord: string;
begin
  Result := 'configuration';
end;

procedure TBuildConfigsDlg.ReadNames(Names: TStringList);
begin
  BuildConfigNames(FProject, Names);
  FActive := ActiveBuildConfig(FProject);
end;

function TBuildConfigsDlg.CurrentName: string;
begin
  Result := FActive;
end;

function TBuildConfigsDlg.NameMarks(const Name: string): string;
begin
  if SameText(Name, FActive) then Result := 'active' else Result := '';
end;

function TBuildConfigsDlg.StatusText: string;
begin
  Result := Format('Active: %s. Each configuration has its own Compiler, Compiler Messages, Linker and ' +
    'Directories/Conditionals options (Project | Options).', [FActive]);
end;

procedure TBuildConfigsDlg.ApplyName(const Name: string);
begin
  ActivateBuildConfig(FProject, Name);
end;

{ the active configuration is neither activated again nor deleted }
function TBuildConfigsDlg.CanApply(const Name: string): Boolean;
begin
  Result := not SameText(Name, FActive);
end;

function TBuildConfigsDlg.ApplyCloses: Boolean;
begin
  Result := False;
end;

procedure TBuildConfigsDlg.RenameName(const OldName, NewName: string);
begin
  RenameBuildConfig(FProject, OldName, NewName);
end;

function TBuildConfigsDlg.CanDelete(const Name: string): Boolean;
begin
  Result := CanApply(Name);
end;

procedure TBuildConfigsDlg.DeleteName(const Name: string);
begin
  DeleteBuildConfig(FProject, Name);
end;

{ the .dof or the .cfg could not be written (TSdProject.SaveOptions): the change is in the options held }
procedure TBuildConfigsDlg.ChangeFailed(E: Exception);
begin
  OptionsNotSaved(Self, E);
end;

{ a new name - asked again while it is another configuration's -, and how the chosen
  configuration's options are made into the new one's }
procedure TBuildConfigsDlg.aNewExecute(Sender: TObject);
var
  D: TRefDlgData;
  P: TSdConfigPreset;
  From, S: string;
begin
  From := Chosen;
  if From = '' then From := FActive;
  D := RefDlgData('New Configuration', [rrName, rrChoice, rrValue, rrCheck]);
  D.NameCheck := BuildConfigNameError;
  D.ChoiceCaption := '&Options:';
  for P := Low(TSdConfigPreset) to High(TSdConfigPreset) do D.Choices := D.Choices + ConfigPresetTexts[P] + #13#10;
  D.ValueCaption := 'Copied from:';
  D.Value := From;
  D.CheckCaption := 'Output &folders of its own';
  D.Checked := True;
  repeat
    if not TRefactorDlg.Execute(Self, D) then Exit;
    S := D.Name;
    if not Taken(S) then Break;
    MessageBox(Handle, PChar(Format('A configuration named ''%s'' exists.', [S])), 'New Configuration',
      MB_OK or MB_ICONWARNING);
  until False;
  try
    AddBuildConfig(FProject, D.Name, From, TSdConfigPreset(D.Choice), D.Checked);
  except
    on E: EInOutError do ChangeFailed(E);
  end;
  Fill(D.Name);
end;

class procedure TBuildConfigsDlg.Execute(AOwner: TComponent; Project: TSdProject);
var
  D: TBuildConfigsDlg;
begin
  D := TBuildConfigsDlg.Create(AOwner);
  try
    D.FProject := Project;
    D.FNameCheck := BuildConfigNameError;
    D.Caption := 'Configuration Manager - ' + ExtractFileName(Project.FileName);
    D.Run(ActiveBuildConfig(Project));
  finally
    D.Free;
  end;
end;

end.
