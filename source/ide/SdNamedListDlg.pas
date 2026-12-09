{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdNamedListDlg;

{ D6 Studio - the base of the dialogs that keep named items in a list and act on the one chosen
  (the saved desktops, a project's build configurations):

  * the list: every item, the current one in bold, the marks of each at its row's right, paler;
    the current one is chosen when the dialog opens;
  * Apply (Enter, a double click): the chosen item's command, when CanApply allows it - the dialog
    closes after it when ApplyCloses says so;
  * Rename...: the chosen item under another name, asked again while the name is another item's;
  * Delete...: removes the chosen item, after a question, when CanDelete allows it;
  * Close in the band; the line under the list says what is current (StatusText);
  * a change the owner cannot save (EInOutError) is said by ChangeFailed.

  A dialog derived from it says what its items are and does (the virtual methods), adds its own
  commands beside the list in its .dfm and gives the commands their captions and hints there; the
  list and the state are read again after every command (Fill). }

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls, ActnList, SdInputDlg;

type
  { the commands of the base that change the owner's items }
  TNameChange = (ncApply, ncRename, ncDelete);

  TNamedListDlg = class(TForm)
    lblList: TLabel;
    lblStatus: TLabel;
    NameList: TListBox;
    btnApply: TButton;
    btnRename: TButton;
    btnDelete: TButton;
    Actions: TActionList;
    aApply: TAction;
    aRename: TAction;
    aDelete: TAction;
    aClose: TAction;
    pnlFooter: TPanel;
    lnFooter: TShape;
    btnClose: TButton;
    btnHelp: TButton;
    procedure FormCreate(Sender: TObject);
    procedure aApplyExecute(Sender: TObject);
    procedure aChosenUpdate(Sender: TObject);
    procedure aApplyUpdate(Sender: TObject);
    procedure aRenameExecute(Sender: TObject);
    procedure aDeleteExecute(Sender: TObject);
    procedure aDeleteUpdate(Sender: TObject);
    procedure aCloseExecute(Sender: TObject);
    procedure NameListDblClick(Sender: TObject);
    procedure NameListDrawItem(Control: TWinControl; Index: Integer; Rect: TRect;
      State: TOwnerDrawState);
  protected
    { what is wrong with a name typed for an item ('' nothing): set by the derived dialog before Run }
    FNameCheck: TInputCheck;
    { what an item is, as the questions and messages name it: 'desktop', 'configuration' }
    function ItemWord: string; virtual; abstract;
    { the items in their order, and the owner's state that the other methods read - once per Fill }
    procedure ReadNames(Names: TStringList); virtual; abstract;
    { the item in bold ('' none) }
    function CurrentName: string; virtual; abstract;
    { the marks of an item, separated by commas ('' none) }
    function NameMarks(const Name: string): string; virtual;
    { the line under the list }
    function StatusText: string; virtual; abstract;
    procedure ApplyName(const Name: string); virtual; abstract;
    { Apply can act on the item (not on the one that is current already, say) }
    function CanApply(const Name: string): Boolean; virtual;
    { the dialog closes after Apply }
    function ApplyCloses: Boolean; virtual;
    procedure RenameName(const OldName, NewName: string); virtual; abstract;
    function CanDelete(const Name: string): Boolean; virtual;
    procedure DeleteName(const Name: string); virtual; abstract;
    { a change could not be saved (E: why, an EInOutError): an error box with its message by default }
    procedure ChangeFailed(E: Exception); virtual;
    { ApplyName, RenameName or DeleteName - a failure goes to ChangeFailed (False) }
    function Change(Kind: TNameChange; const Name: string; const NewName: string = ''): Boolean;
    { the chosen item's name, '' none }
    function Chosen: string;
    { OK on Question }
    function Ask(const Question: string): Boolean;
    { a name typed in the input dialog, checked there (FNameCheck), trimmed }
    function AskName(const ACaption: string; var Name: string): Boolean;
    { Name is an item's (in any case): it becomes that item's name as it is written }
    function Taken(var Name: string): Boolean;
    { ItemWord with a capital: 'Desktop' }
    function ItemTitle: string;
    { the items and the state read again; Choose chosen in the list (else the first) }
    procedure Fill(const Choose: string);
    { the list read, Choose chosen, the commands' states from the first frame on, shown }
    procedure Run(const Choose: string);
  end;

implementation

{$R *.dfm}

uses
  SdUI, SdDialogs;

procedure TNamedListDlg.FormCreate(Sender: TObject);
begin
  UIPrepareForm(Self);
end;

function TNamedListDlg.NameMarks(const Name: string): string;
begin
  Result := '';
end;

function TNamedListDlg.CanApply(const Name: string): Boolean;
begin
  Result := True;
end;

function TNamedListDlg.ApplyCloses: Boolean;
begin
  Result := True;
end;

function TNamedListDlg.CanDelete(const Name: string): Boolean;
begin
  Result := True;
end;

procedure TNamedListDlg.ChangeFailed(E: Exception);
begin
  MessageBox(Handle, PChar(E.Message), PChar(Caption), MB_OK or MB_ICONERROR);
end;

function TNamedListDlg.Change(Kind: TNameChange; const Name: string; const NewName: string = ''): Boolean;
begin
  Result := True;
  try
    case Kind of
      ncApply: ApplyName(Name);
      ncRename: RenameName(Name, NewName);
      ncDelete: DeleteName(Name);
    end;
  except
    on E: EInOutError do
    begin
      Result := False;
      ChangeFailed(E);
    end;
  end;
end;

function TNamedListDlg.ItemTitle: string;
begin
  Result := ItemWord;
  if Result <> '' then Result[1] := UpCase(Result[1]);
end;

procedure TNamedListDlg.Fill(const Choose: string);
var
  L: TStringList;
  I: Integer;
begin
  L := TStringList.Create;
  try
    ReadNames(L);
    NameList.Items.BeginUpdate;
    try
      NameList.Items.Assign(L);
    finally
      NameList.Items.EndUpdate;
    end;
    I := L.IndexOf(Choose);
    if (I < 0) and (L.Count > 0) then I := 0;
    NameList.ItemIndex := I;
  finally
    L.Free;
  end;
  lblStatus.Caption := StatusText;
end;

procedure TNamedListDlg.Run(const Choose: string);
var
  I: Integer;
begin
  Fill(Choose);
  for I := 0 to Actions.ActionCount - 1 do Actions[I].Update;
  ShowModal;
end;

function TNamedListDlg.Chosen: string;
begin
  if NameList.ItemIndex >= 0 then Result := NameList.Items[NameList.ItemIndex] else Result := '';
end;

function TNamedListDlg.Ask(const Question: string): Boolean;
begin
  Result := MessageBox(Handle, PChar(Question), 'Confirm', MB_OKCANCEL or MB_ICONQUESTION) = IDOK;
end;

function TNamedListDlg.AskName(const ACaption: string; var Name: string): Boolean;
begin
  Result := InputDialog(Self, ACaption, '&Name:', Name, FNameCheck);
  if Result then Name := Trim(Name);
end;

function TNamedListDlg.Taken(var Name: string): Boolean;
var
  I: Integer;
begin
  I := NameList.Items.IndexOf(Name);
  Result := I >= 0;
  if Result then Name := NameList.Items[I];
end;

procedure TNamedListDlg.aApplyExecute(Sender: TObject);
var
  S: string;
begin
  S := Chosen;
  if (S = '') or not CanApply(S) then Exit;
  if Change(ncApply, S) and ApplyCloses then ModalResult := mrOk else Fill(S);
end;

procedure TNamedListDlg.aApplyUpdate(Sender: TObject);
begin
  aApply.Enabled := (Chosen <> '') and CanApply(Chosen);
end;

{ the commands on the chosen item need one }
procedure TNamedListDlg.aChosenUpdate(Sender: TObject);
begin
  (Sender as TAction).Enabled := Chosen <> '';
end;

{ another name, asked again while it is another item's; the same name (or only its case changed)
  renames nothing or only the case }
procedure TNamedListDlg.aRenameExecute(Sender: TObject);
var
  Old, S: string;
begin
  Old := Chosen;
  if Old = '' then Exit;
  S := Old;
  repeat
    if not AskName('Rename ' + ItemTitle, S) then Exit;
    if S = Old then Exit;
    if SameText(S, Old) or not Taken(S) then Break;
    MessageBox(Handle, PChar(Format('A %s named ''%s'' exists.', [ItemWord, S])), PChar('Rename ' + ItemTitle),
      MB_OK or MB_ICONWARNING);
  until False;
  if Change(ncRename, Old, S) then Fill(S) else Fill(Old);
end;

procedure TNamedListDlg.aDeleteExecute(Sender: TObject);
var
  S: string;
  I: Integer;
begin
  S := Chosen;
  if (S = '') or not CanDelete(S) or not Ask(Format('Delete the %s ''%s''?', [ItemWord, S])) then Exit;
  I := NameList.ItemIndex;
  Change(ncDelete, S);
  Fill('');
  { the one after it chosen, else the one before }
  if I >= NameList.Items.Count then I := NameList.Items.Count - 1;
  NameList.ItemIndex := I;
end;

procedure TNamedListDlg.aDeleteUpdate(Sender: TObject);
begin
  aDelete.Enabled := (Chosen <> '') and CanDelete(Chosen);
end;

procedure TNamedListDlg.aCloseExecute(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TNamedListDlg.NameListDblClick(Sender: TObject);
begin
  aApply.Execute;
end;

{ an item: its name - bold for the current one - and its marks at the row's right, paler }
procedure TNamedListDlg.NameListDrawItem(Control: TWinControl; Index: Integer; Rect: TRect;
  State: TOwnerDrawState);
var
  C: TCanvas;
  Back, Fore: TColor;
  Name, Marks: string;
  T: TRect;
  Right: Integer;
begin
  C := NameList.Canvas;
  UIListRowColors(NameList, odSelected in State, Back, Fore);
  UIFill(C.Handle, Rect, Back);
  if (Index < 0) or (Index >= NameList.Items.Count) then Exit;
  Name := NameList.Items[Index];
  Marks := NameMarks(Name);
  if Marks <> '' then Marks := '(' + Marks + ')';
  T := Rect;
  Inc(T.Left, 2);
  Dec(T.Right, 4);
  Right := T.Right;
  C.Font := NameList.Font;
  if Marks <> '' then
  begin
    if odSelected in State then
      UIText(C.Handle, Marks, T, DT_SINGLELINE or DT_VCENTER or DT_RIGHT or DT_NOPREFIX, Fore)
    else
      UIText(C.Handle, Marks, T, DT_SINGLELINE or DT_VCENTER or DT_RIGHT or DT_NOPREFIX, UIBlend(Fore, Back, 55));
    T.Right := T.Right - UITextWidth(C.Handle, Marks) - 8;
  end;
  if SameText(Name, CurrentName) then C.Font.Style := [fsBold];
  UIText(C.Handle, Name, T, DT_SINGLELINE or DT_VCENTER or DT_END_ELLIPSIS or DT_NOPREFIX, Fore);
  if Marks <> '' then UIListRowWidth(NameList, Right)
  else UIListRowWidth(NameList, T.Left + UITextWidth(C.Handle, Name));
end;

end.
