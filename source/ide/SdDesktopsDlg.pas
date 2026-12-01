{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdDesktopsDlg;

{ D7 Studio - View | Desktops | Desktops... and the title bar's desktops box: the saved desktops in
  one list, the commands beside it acting on the one chosen.

  * the list: every saved desktop; the one on screen in bold and marked "(shown)", the debug
    desktop marked "(debug)"; the one shown is chosen when the dialog opens;
  * Apply (Enter, a double click): shows the chosen desktop and closes;
  * Save As...: the layout on screen under a new name - a name that is taken asks first;
  * Update: the layout on screen into the chosen desktop, after a question;
  * Rename...: the chosen desktop under another name; its roles follow it;
  * Delete...: removes the chosen desktop, after a question;
  * Reset Layout: D7 Studio's default layout on screen, no saved desktop shown; closes;
  * Use while debugging: the chosen desktop is (or is no longer) the one shown while the debugger
    runs - one at most;
  * the line under them says what is on screen.

  Every command is an action of the dialog; what they do is the owner's (the handlers given to
  Execute), and the list is read from the owner again after each one. }

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls, ActnList, SdDialogs;

type
  TDesktopsDlg = class(TForm)
    lblDesktops: TLabel;
    lblShown: TLabel;
    DesktopList: TListBox;
    btnApply: TButton;
    btnSaveAs: TButton;
    btnUpdate: TButton;
    btnRename: TButton;
    btnDelete: TButton;
    btnReset: TButton;
    cbDebug: TCheckBox;
    Actions: TActionList;
    aApply: TAction;
    aSaveAs: TAction;
    aUpdate: TAction;
    aRename: TAction;
    aDelete: TAction;
    aReset: TAction;
    aDebug: TAction;
    aClose: TAction;
    pnlFooter: TPanel;
    lnFooter: TShape;
    btnClose: TButton;
    procedure FormCreate(Sender: TObject);
    procedure aApplyExecute(Sender: TObject);
    procedure aChosenUpdate(Sender: TObject);
    procedure aSaveAsExecute(Sender: TObject);
    procedure aUpdateExecute(Sender: TObject);
    procedure aRenameExecute(Sender: TObject);
    procedure aDeleteExecute(Sender: TObject);
    procedure aResetExecute(Sender: TObject);
    procedure aDebugExecute(Sender: TObject);
    procedure aDebugUpdate(Sender: TObject);
    procedure aCloseExecute(Sender: TObject);
    procedure DesktopListDblClick(Sender: TObject);
    procedure DesktopListDrawItem(Control: TWinControl; Index: Integer; Rect: TRect;
      State: TOwnerDrawState);
  private
    FHandlers: TDesktopHandlers;
    FShown, FDebug: string;          // the owner's state as Fill read it
    function Chosen: string;
    function Ask(const Question: string): Boolean;
    function AskName(const ACaption: string; var Name: string): Boolean;
    function Taken(var Name: string): Boolean;
    procedure Fill(const Choose: string);
  public
    class procedure Execute(AOwner: TComponent; const Handlers: TDesktopHandlers);
  end;

implementation

{$R *.dfm}

uses
  SdUI;

procedure TDesktopsDlg.FormCreate(Sender: TObject);
begin
  UIPrepareForm(Self);
end;

{ the saved desktops and the owner's state read again; Choose chosen in the list (else the first) }
procedure TDesktopsDlg.Fill(const Choose: string);
var
  L: TStringList;
  I: Integer;
begin
  L := TStringList.Create;
  try
    FHandlers.Names(L);
    FHandlers.State(FShown, FDebug);
    DesktopList.Items.BeginUpdate;
    try
      DesktopList.Items.Assign(L);
    finally
      DesktopList.Items.EndUpdate;
    end;
    I := L.IndexOf(Choose);
    if (I < 0) and (L.Count > 0) then I := 0;
    DesktopList.ItemIndex := I;
  finally
    L.Free;
  end;
  if FShown <> '' then lblShown.Caption := 'On screen: the desktop ' + FShown
  else lblShown.Caption := 'On screen: a layout that is not a saved desktop';
end;

function TDesktopsDlg.Chosen: string;
begin
  if DesktopList.ItemIndex >= 0 then Result := DesktopList.Items[DesktopList.ItemIndex] else Result := '';
end;

function TDesktopsDlg.Ask(const Question: string): Boolean;
begin
  Result := MessageBox(Handle, PChar(Question), 'Confirm', MB_OKCANCEL or MB_ICONQUESTION) = IDOK;
end;

{ a desktop's name typed in the input dialog, checked there (DesktopNameError), trimmed }
function TDesktopsDlg.AskName(const ACaption: string; var Name: string): Boolean;
begin
  Result := InputDialog(Self, ACaption, '&Name:', Name, DesktopNameError);
  if Result then Name := Trim(Name);
end;

{ Name is a saved desktop's (in any case): it becomes that desktop's name as it is written }
function TDesktopsDlg.Taken(var Name: string): Boolean;
var
  I: Integer;
begin
  I := DesktopList.Items.IndexOf(Name);
  Result := I >= 0;
  if Result then Name := DesktopList.Items[I];
end;

procedure TDesktopsDlg.aApplyExecute(Sender: TObject);
begin
  if Chosen = '' then Exit;
  FHandlers.Apply(Chosen);
  ModalResult := mrOk;
end;

{ the commands on the chosen desktop need one }
procedure TDesktopsDlg.aChosenUpdate(Sender: TObject);
begin
  (Sender as TAction).Enabled := Chosen <> '';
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
  if (S = '') or not Ask(Format('Save the layout on screen into the desktop ''%s''?', [S])) then Exit;
  FHandlers.Save(S);
  Fill(S);
end;

{ another name, asked again while it is another desktop's; the same name (or only its case
  changed) renames nothing or only the case }
procedure TDesktopsDlg.aRenameExecute(Sender: TObject);
var
  Old, S: string;
begin
  Old := Chosen;
  if Old = '' then Exit;
  S := Old;
  repeat
    if not AskName('Rename Desktop', S) then Exit;
    if S = Old then Exit;
    if SameText(S, Old) or not Taken(S) then Break;
    MessageBox(Handle, PChar(Format('A desktop named ''%s'' exists.', [S])), 'Rename Desktop',
      MB_OK or MB_ICONWARNING);
  until False;
  FHandlers.Rename(Old, S);
  Fill(S);
end;

procedure TDesktopsDlg.aDeleteExecute(Sender: TObject);
var
  S: string;
  I: Integer;
begin
  S := Chosen;
  if (S = '') or not Ask(Format('Delete the desktop ''%s''?', [S])) then Exit;
  I := DesktopList.ItemIndex;
  FHandlers.Delete(S);
  Fill('');
  { the one after it chosen, else the one before }
  if I >= DesktopList.Items.Count then I := DesktopList.Items.Count - 1;
  DesktopList.ItemIndex := I;
end;

procedure TDesktopsDlg.aResetExecute(Sender: TObject);
begin
  if not Ask('Replace the layout on screen with D6 Studio''s default layout?') then Exit;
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

procedure TDesktopsDlg.aCloseExecute(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TDesktopsDlg.DesktopListDblClick(Sender: TObject);
begin
  aApply.Execute;
end;

{ a desktop: its name - bold for the one on screen - and its roles at the row's right, paler }
procedure TDesktopsDlg.DesktopListDrawItem(Control: TWinControl; Index: Integer; Rect: TRect;
  State: TOwnerDrawState);
var
  C: TCanvas;
  Back, Fore: TColor;
  Name, Roles: string;
  T: TRect;
  Right: Integer;
begin
  C := DesktopList.Canvas;
  UIListRowColors(DesktopList, odSelected in State, Back, Fore);
  UIFill(C.Handle, Rect, Back);
  if (Index < 0) or (Index >= DesktopList.Items.Count) then Exit;
  Name := DesktopList.Items[Index];
  Roles := '';
  if SameText(Name, FShown) then Roles := 'shown';
  if SameText(Name, FDebug) then
    if Roles = '' then Roles := 'debug' else Roles := Roles + ', debug';
  if Roles <> '' then Roles := '(' + Roles + ')';
  T := Rect;
  Inc(T.Left, 2);
  Dec(T.Right, 4);
  Right := T.Right;
  C.Font := DesktopList.Font;
  if Roles <> '' then
  begin
    if odSelected in State then
      UIText(C.Handle, Roles, T, DT_SINGLELINE or DT_VCENTER or DT_RIGHT or DT_NOPREFIX, Fore)
    else
      UIText(C.Handle, Roles, T, DT_SINGLELINE or DT_VCENTER or DT_RIGHT or DT_NOPREFIX, UIBlend(Fore, Back, 55));
    T.Right := T.Right - UITextWidth(C.Handle, Roles) - 8;
  end;
  if SameText(Name, FShown) then C.Font.Style := [fsBold];
  UIText(C.Handle, Name, T, DT_SINGLELINE or DT_VCENTER or DT_END_ELLIPSIS or DT_NOPREFIX, Fore);
  if Roles <> '' then UIListRowWidth(DesktopList, Right)
  else UIListRowWidth(DesktopList, T.Left + UITextWidth(C.Handle, Name));
end;

class procedure TDesktopsDlg.Execute(AOwner: TComponent; const Handlers: TDesktopHandlers);
var
  D: TDesktopsDlg;
  Shown, Debug: string;
  I: Integer;
begin
  D := TDesktopsDlg.Create(AOwner);
  try
    D.FHandlers := Handlers;
    Handlers.State(Shown, Debug);
    D.Fill(Shown);
    { the states of the commands from the first frame on }
    for I := 0 to D.Actions.ActionCount - 1 do D.Actions[I].Update;
    D.ShowModal;
  finally
    D.Free;
  end;
end;

end.
