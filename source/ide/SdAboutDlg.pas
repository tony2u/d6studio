{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdAboutDlg;

{ D6 Studio - Help | About, laid out as Delphi 6's About box: a picture on the left - the logo and
  the name on the program icon's blue -; beside it the name and its line, the version, the copyright, the license and the source
  repository as a link, and under them, down to the picture's foot, the licenses of D6 Studio and of the parts
  made by others in a read-only box; in the band of the buttons Personal Note..., which shows the author's note,
  and Close. }

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls;

type
  TAboutDlg = class(TForm)
    lblTitle: TLabel;
    lblEdition: TLabel;
    lblVersion: TLabel;
    lblCopyright: TLabel;
    lblLicense: TLabel;
    lblRepo: TLabel;
    mmLicense: TMemo;
    pnlPicture: TPanel;
    pnlFooter: TPanel;
    lnFooter: TShape;
    btnClose: TButton;
    btnNote: TButton;
    procedure FormCreate(Sender: TObject);
    procedure btnNoteClick(Sender: TObject);
    procedure lblRepoClick(Sender: TObject);
    procedure lblRepoMouseEnter(Sender: TObject);
    procedure lblRepoMouseLeave(Sender: TObject);
  public
    class procedure Execute(AOwner: TComponent);
  end;

var
  AboutDlg: TAboutDlg;

implementation

uses
  SdUI, SdEncoding, SdSysInfo, SdPersonalNoteDlg;

{$R *.dfm}

const
  PhotoName = 'ABOUT';                    // the picture, RCDATA ABOUT (about.jpg)
  { the rows of the column beside the picture, from the name down; the last is the box of the licenses }
  ColumnRows = 7;
  BoxRow = 6;

{ The texts, then the layout: the picture at its own size whatever the UI font (scaled with the DPI
  only), the column beside it from the name down to the box of the licenses with the design's spaces -
  the name and its line grow with their fonts, a missing version leaves no space -, the box down to the
  picture's foot (it scrolls); the dialog as wide as designed, or as its widest row needs (the box and
  the band of the buttons, anchored to its sides, follow), the band under the picture. The column's
  spaces are read before UIPrepareForm, which gives the labels with a font of their own the UI font -
  the name one line of it high -, and are scaled from the design font's line height to the UI font's;
  the space above the band is read after it, which scaled it. }
procedure TAboutDlg.FormCreate(Sender: TObject);
var
  Column: array[0..ColumnRows - 1] of TControl;
  Gaps: array[0..ColumnRows - 1] of Integer;
  LineH, ColumnGap, PhotoW, PhotoH, Margin, BandGap, X, Y, W, I: Integer;
  Version: string;
begin
  Column[0] := lblTitle;     Column[1] := lblEdition;  Column[2] := lblVersion;
  Column[3] := lblCopyright; Column[4] := lblLicense;  Column[5] := lblRepo;
  Column[6] := mmLicense;
  for I := 1 to ColumnRows - 1 do
    Gaps[I] := Column[I].Top - Column[I - 1].Top - Column[I - 1].Height;
  ColumnGap := lblTitle.Left - pnlPicture.Left - pnlPicture.Width;
  PhotoW := pnlPicture.Width;
  PhotoH := pnlPicture.Height;
  LineH := lblVersion.Height;
  UIPrepareForm(Self);
  for I := 1 to ColumnRows - 1 do Gaps[I] := MulDiv(Gaps[I], lblVersion.Height, LineH);
  Margin := pnlPicture.Left;
  BandGap := pnlFooter.Top - pnlPicture.Top - pnlPicture.Height;
  pnlPicture.SetBounds(pnlPicture.Left, pnlPicture.Top, PhotoW, PhotoH);
  X := pnlPicture.Left + PhotoW + MulDiv(ColumnGap, lblVersion.Height, LineH);
  for I := 0 to ColumnRows - 1 do Column[I].Left := X;
  { the name three times the UI font's size, bold as the start-up screen's, and its line a third larger
    than the UI font }
  lblTitle.Font.Height := 3 * Font.Height;
  lblTitle.Font.Style := [fsBold];
  lblEdition.Font.Height := MulDiv(Font.Height, 4, 3);
  Version := ProgramVersion;
  lblVersion.Caption := 'Version ' + Version;
  lblVersion.Visible := Version <> '';
  { the copyright sign lies beyond ASCII: made in the IDE's encoding }
  lblCopyright.Caption := 'Copyright ' + WideToIde(WideChar($00A9)) + ' 2026 iznoguuud';
  lblRepo.Hint := RepositoryURL;
  { the .dfm's lines end with a line break, which would leave an empty line under the text }
  mmLicense.Text := TrimRight(mmLicense.Text);
  Y := lblTitle.Top + lblTitle.Height;
  for I := 1 to BoxRow do
    if Column[I].Visible then
    begin
      Column[I].Top := Y + Gaps[I];
      Y := Column[I].Top + Column[I].Height;
    end;
  W := ClientWidth;
  for I := 0 to BoxRow - 1 do
    if Column[I].Visible and (X + Column[I].Width + Margin > W) then W := X + Column[I].Width + Margin;
  ClientWidth := W;
  { the box down to the picture's foot, at least three lines high }
  Y := pnlPicture.Top + PhotoH;
  if Y < mmLicense.Top + 3 * lblVersion.Height then Y := mmLicense.Top + 3 * lblVersion.Height;
  mmLicense.SetBounds(X, mmLicense.Top, ClientWidth - Margin - X, Y - mmLicense.Top);
  ClientHeight := Y + BandGap + pnlFooter.Height;
  UIEmptyPhoto(pnlPicture, PhotoName);
end;

procedure TAboutDlg.lblRepoClick(Sender: TObject);
begin
  UIOpenUrl(RepositoryURL);
end;

procedure TAboutDlg.btnNoteClick(Sender: TObject);
begin
  TPersonalNoteDlg.Execute(Self);
end;

procedure TAboutDlg.lblRepoMouseEnter(Sender: TObject);
begin
  lblRepo.Font.Style := [fsUnderline];
end;

procedure TAboutDlg.lblRepoMouseLeave(Sender: TObject);
begin
  lblRepo.Font.Style := [];
end;

class procedure TAboutDlg.Execute(AOwner: TComponent);
var
  D: TAboutDlg;
begin
  D := TAboutDlg.Create(AOwner);
  try
    D.ShowModal;
  finally
    D.Free;
  end;
end;

end.