{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdPersonalNoteDlg;

{ D6 Studio - the author's personal note, from Help | About: a heart on the left, the note beside
  it, OK in the band of the buttons. }

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls, ImgList, CommCtrl;

type
  TPersonalNoteDlg = class(TForm)
    pbHeart: TPaintBox;
    lblNote: TLabel;
    pnlFooter: TPanel;
    lnFooter: TShape;
    btnOK: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure pbHeartPaint(Sender: TObject);
  private
    FHeart: TImageList;
  public
    class procedure Execute(AOwner: TComponent);
  end;

var
  PersonalNoteDlg: TPersonalNoteDlg;

implementation

uses
  SdUI, SdIcons;

{$R *.dfm}

{ The note as wide as designed, scaled with the UI font; its height follows its text, the dialog's
  height the note's, the band under it a margin below. The heart is the 32 x 32 icon, beside the
  note's first line, a margin from the dialog's edge and from the note. }
procedure TPersonalNoteDlg.FormCreate(Sender: TObject);
var
  NoteW, FontH, Margin: Integer;
begin
  NoteW := lblNote.Width;
  FontH := Abs(Font.Height);
  UIPrepareForm(Self);
  Margin := pbHeart.Left;
  { 32-bit images: the icon has alpha (Delphi 6's TImageList has no ColorDepth) }
  FHeart := TImageList.CreateSize(32, 32);
  FHeart.Handle := ImageList_Create(32, 32, ILC_COLOR32 or ILC_MASK, 0, 1);
  AddLargeIcon(FHeart.Handle, iiHeart);
  pbHeart.SetBounds(Margin, lblNote.Top, 32, 32);
  lblNote.Left := Margin + 32 + Margin;
  if FontH > 0 then NoteW := MulDiv(NoteW, Abs(Font.Height), FontH);
  lblNote.Width := NoteW;
  { the label measures its wrapped text again for the new width }
  lblNote.AutoSize := False;
  lblNote.AutoSize := True;
  ClientWidth := lblNote.Left + NoteW + Margin;
  ClientHeight := lblNote.Top + lblNote.Height + Margin + pnlFooter.Height;
end;

procedure TPersonalNoteDlg.FormDestroy(Sender: TObject);
begin
  FHeart.Free;
end;

procedure TPersonalNoteDlg.pbHeartPaint(Sender: TObject);
begin
  if (FHeart <> nil) and (FHeart.Count > 0) then
    ImageList_Draw(FHeart.Handle, 0, pbHeart.Canvas.Handle, 0, 0, ILD_TRANSPARENT);
end;

class procedure TPersonalNoteDlg.Execute(AOwner: TComponent);
var
  D: TPersonalNoteDlg;
begin
  D := TPersonalNoteDlg.Create(AOwner);
  try
    D.ShowModal;
  finally
    D.Free;
  end;
end;

end.
