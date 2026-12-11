{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiTitleDlg;

{ Rename This Chat: the chat's title, which the model's titles do not replace afterwards. The look is the approval's:
  the content on clWindow, the buttons in a footer below a flat line (AiUI). }

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls;

type
  TAiTitleDialog = class(TForm)
    TitleLabel: TLabel;
    TitleEdit: TEdit;
    Footer: TPanel;
    FooterLine: TShape;
    OKButton: TButton;
    CancelButton: TButton;
  public
    { Title (UTF-8) shown and changed; False when cancelled or left empty }
    class function Execute(var Title: string): Boolean;
  end;

implementation

{$R *.dfm}

uses
  AiText, AiUI, AiTitle;

class function TAiTitleDialog.Execute(var Title: string): Boolean;
var
  D: TAiTitleDialog;
  S: string;
begin
  Result := False;
  D := TAiTitleDialog.Create(Application);
  try
    KitPrepareDialog(D);
    D.TitleEdit.Text := Utf8ToIde(Title);
    D.TitleEdit.SelectAll;
    if D.ShowModal <> mrOk then Exit;
    S := TruncateUtf8(Trim(IdeToUtf8(D.TitleEdit.Text)), MaxTitleBytes);
    if S = '' then Exit;
    Title := S;
    Result := True;
  finally
    D.Free;
  end;
end;

end.
