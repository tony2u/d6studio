object PersonalNoteDlg: TPersonalNoteDlg
  Left = 240
  Top = 160
  ActiveControl = btnOK
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'A Personal Note'
  ClientHeight = 266
  ClientWidth = 488
  Color = clWindow
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  KeyPreview = True
  OldCreateOrder = False
  Position = poOwnerFormCenter
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  PixelsPerInch = 96
  TextHeight = 15
  object pbHeart: TPaintBox
    Left = 12
    Top = 12
    Width = 32
    Height = 32
    OnPaint = pbHeartPaint
  end
  object lblNote: TLabel
    Left = 56
    Top = 12
    Width = 420
    Height = 191
    Caption =
      'It all began in 1990, with Turbo Pascal 5.0 and a blinking curso' +
      'r.'#13#10#13#10'Pascal became my language, and Delphi became my craf' +
      't. I used every version of it until 2015, and most of the applic' +
      'ations of my professional life were written in Delphi.'#13#10#13#10'O' +
      'f all of them, Delphi 7 stole my heart.'#13#10#13#10'I did not want i' +
      't to fade away, forgotten on an old CD. D6 Studio is my way of k' +
      'eeping it alive - a thank-you to Delphi 7, to the people at Borl' +
      'and who made it, and to everyone who still opens it with a smile' +
      '.'
    WordWrap = True
  end
  object pnlFooter: TPanel
    Left = 0
    Top = 215
    Width = 488
    Height = 51
    Anchors = [akLeft, akRight, akBottom]
    BevelOuter = bvNone
    Color = clBtnFace
    TabOrder = 0
    DesignSize = (
      488
      51)
    object lnFooter: TShape
      Left = 0
      Top = 0
      Width = 488
      Height = 1
      Anchors = [akLeft, akTop, akRight]
      Brush.Color = clBtnShadow
      Pen.Color = clBtnShadow
    end
    object btnOK: TButton
      Left = 388
      Top = 13
      Width = 88
      Height = 26
      Anchors = [akTop, akRight]
      Cancel = True
      Caption = 'OK'
      Default = True
      ModalResult = 1
      TabOrder = 0
    end
  end
end
