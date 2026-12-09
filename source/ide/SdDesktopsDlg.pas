{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDesktopsDlg;

{ D6 Studio - View | Desktops | Desktops... and the title bar's desktops box: the saved desktops in
  one list, the commands beside it acting on the one chosen (the list, Apply, Rename... and
  Delete... are TNamedListDlg's).

  * the list: every saved desktop; the one on screen in bold and marked "(shown)", the debug
    desktop marked "(debug)"; the one shown is chosen when the dialog opens;
  * Apply (Enter, a double click): shows the chosen desktop and closes;
  * Save As...: the layout on screen under a new name - a name that is taken asks first;
  * Update: the layout on screen into the chosen desktop, after a question;
  * Rename...: the chosen desktop under another name; its roles follow it;
  * Delete...: removes the chosen desktop, after a question;
  * Reset Layout: D6 Studio's default layout on screen, no saved desktop shown; closes;
  * Use while debugging: the chosen desktop is (or is no longer) the one shown while the debugger
    runs - one at most;
  * the line under them says what is on screen.

  What the commands do is the owner's (the handlers given to Execute). }

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls, ActnList, SdDialogs,
  SdInputDlg, SdNamedListDlg;

type
  TDesktopsDlg = class(TNamedListDlg)
    btnSaveAs: TButton;
    btnUpdate: TButton;
    btnReset: TButton;
    cbDebug: TCheckBox;
    aSaveAs: TAction;
    aUpdate: TAction;
    aReset: TAction;
    aDebug: TAction;
    procedure aSaveAsExecute(Sender: TObject);
    procedure aUpdateExecute(Sender: TObject);
    procedure aResetExecute(Sender: TObject);
    procedure aDebugExecute(Sender: TObject);
    procedure aDebugUpdate(Sender: TObject);
  private
    FHandlers: TDesktopHandlers;
    FShown, FDebug: string;          // the owner's state as ReadNames read it
  protected
    function ItemWord: string; override;
    procedure ReadNames(Names: TStringList); override;
    function CurrentName: string; override;
    function NameMarks(const Name: string): string; override;
    function StatusText: string; override;
    procedure ApplyName(const Name: string); override;
    procedure RenameName(const OldName, NewName: string); override;
    procedure DeleteName(const Name: string); override;
  public
    class procedure Execute(AOwner: TComponent; const Handlers: TDesktopHandlers);
  end;

implementation

{$R *.dfm}

function TDesktopsDlg.ItemWord: string;
begin
  Result := 'desktop';
end;

procedure TDesktopsDlg.ReadNames(Names: TStringList);
begin
  FHandlers.Names(Names);
  FHandlers.State(FShown, FDebug);
end;

function TDesktopsDlg.CurrentName: string;
begin
  Result := FShown;
end;

function TDesktopsDlg.NameMarks(const Name: string): string;
begin
  Result := '';
  if SameText(Name, FShown) then Result := 'shown';
  if SameText(Name, FDebug) then
    if Result = '' then Result := 'debug' else Result := Result + ', debug';
end;

function TDesktopsDlg.StatusText: string;
begin
  if FShown <> '' then Result := 'On screen: the desktop ' + FShown
  else Result := 'On screen: a layout that is not a saved desktop';
end;

procedure TDesktopsDlg.ApplyName(const Name: string);
begin
  FHandlers.Apply(Name);
end;

procedure TDesktopsDlg.RenameName(const OldName, NewName: string);
begin
  FHandlers.Rename(OldName, NewName);
end;

procedure TDesktopsDlg.DeleteName(const Name: string);
begin
  FHandlers.Delete(Name);
end;

{ a new name, asked again while the one typed is taken and replacing it is declined }
procedure TDesktopsDlg.aSaveAsExecute(Sender: TObject);
var
  S: string;
begin
  S := '';
  repeat
    if not AskName('Save Desktop As', S) then Exit;
  until not Taken(S) or
    Ask(Format('A desktop named ''%s'' exists. Replace it with the layout on screen?', [S]));
  FHandlers.Save(S);
  Fill(S);
end;

procedure TDesktopsDlg.aUpdateExecute(Sender: TObject);
var
  S: string;
begin
  S := Chosen;
  if (S = '') or not ConfirmUpdateDesktop(Handle, S) then Exit;
  FHandlers.Save(S);
  Fill(S);
end;

procedure TDesktopsDlg.aResetExecute(Sender: TObject);
begin
  if not ConfirmResetLayout(Handle) then Exit;
  FHandlers.Reset;
  ModalResult := mrOk;
end;

{ the chosen desktop becomes the debug desktop, or no longer is one }
procedure TDesktopsDlg.aDebugExecute(Sender: TObject);
var
  S: string;
begin
  S := Chosen;
  if S = '' then Exit;
  if SameText(S, FDebug) then FHandlers.SetDebug('') else FHandlers.SetDebug(S);
  Fill(S);
end;

procedure TDesktopsDlg.aDebugUpdate(Sender: TObject);
begin
  aDebug.Enabled := Chosen <> '';
  aDebug.Checked := aDebug.Enabled and SameText(Chosen, FDebug);
end;

class procedure TDesktopsDlg.Execute(AOwner: TComponent; const Handlers: TDesktopHandlers);
var
  D: TDesktopsDlg;
  Shown, Debug: string;
begin
  D := TDesktopsDlg.Create(AOwner);
  try
    D.FHandlers := Handlers;
    D.FNameCheck := DesktopNameError;
    Handlers.State(Shown, Debug);
    D.Run(Shown);
  finally
    D.Free;
  end;
end;

end.
