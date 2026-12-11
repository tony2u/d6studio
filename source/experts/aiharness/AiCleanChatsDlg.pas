{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiCleanChatsDlg;

{ Delete Old Chats: the saved chats last saved more than an age ago, and with Also the chats of projects that are no
  longer there, counted as they are chosen (AiChats.ChatsToDelete: never a pinned one nor the chat shown). The look is
  the approval's: the content on clWindow, the buttons in a footer below a flat line (AiUI). }

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls, Contnrs;

type
  TAiCleanChatsDialog = class(TForm)
    AgeLabel: TLabel;
    AgeCombo: TComboBox;
    MissingCheck: TCheckBox;
    CountLabel: TLabel;
    Footer: TPanel;
    FooterLine: TShape;
    DeleteButton: TButton;
    CancelButton: TButton;
    procedure ChoiceChange(Sender: TObject);
  private
    FChats: TObjectList;
    FKeep: string;
    FFiles: TStringList;
  public
    destructor Destroy; override;
    { the files of the chats to delete into Files, the chat Keep (the one shown) never among them; False when
      cancelled or none is chosen }
    class function Execute(const Keep: string; Files: TStrings): Boolean;
  end;

implementation

{$R *.dfm}

uses
  AiUI, AiChats;

const
  { the ages AgeCombo offers, in days, in its order }
  AgeDays: array[0..4] of Integer = (7, 30, 91, 182, 365);

destructor TAiCleanChatsDialog.Destroy;
begin
  FChats.Free;
  FFiles.Free;
  inherited;
end;

{ the chats chosen, counted }
procedure TAiCleanChatsDialog.ChoiceChange(Sender: TObject);
var
  Days: Integer;
begin
  if (AgeCombo.ItemIndex >= 0) and (AgeCombo.ItemIndex <= High(AgeDays)) then Days := AgeDays[AgeCombo.ItemIndex]
  else Days := AgeDays[High(AgeDays)];
  ChatsToDelete(FChats, Date - Days, MissingCheck.Checked, FKeep, FFiles);
  if FFiles.Count = 0 then CountLabel.Caption := 'No saved chat is chosen.'
  else CountLabel.Caption := Format('%d of the %d saved chats will be deleted. Pinned chats and the chat shown are ' +
    'kept.', [FFiles.Count, FChats.Count]);
  DeleteButton.Enabled := FFiles.Count > 0;
end;

class function TAiCleanChatsDialog.Execute(const Keep: string; Files: TStrings): Boolean;
var
  D: TAiCleanChatsDialog;
begin
  Result := False;
  D := TAiCleanChatsDialog.Create(Application);
  try
    KitPrepareDialog(D);
    D.FChats := TObjectList.Create(True);
    D.FFiles := TStringList.Create;
    D.FKeep := Keep;
    ListChats(D.FChats);
    D.AgeCombo.ItemIndex := 2;
    D.ChoiceChange(nil);
    if D.ShowModal <> mrOk then Exit;
    Files.Assign(D.FFiles);
    Result := Files.Count > 0;
  finally
    D.Free;
  end;
end;

end.
