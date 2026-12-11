object AiTitleDialog: TAiTitleDialog
  Left = 400
  Top = 260
  BorderStyle = bsDialog
  Caption = 'Rename This Chat'
  ClientHeight = 98
  ClientWidth = 440
  Color = clWindow
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  OldCreateOrder = False
  Position = poMainFormCenter
  PixelsPerInch = 96
  TextHeight = 15
  object TitleLabel: TLabel
    Left = 12
    Top = 15
    Width = 25
    Height = 15
    Caption = '&Title:'
    FocusControl = TitleEdit
  end
  object TitleEdit: TEdit
    Left = 60
    Top = 12
    Width = 368
    Height = 23
    MaxLength = 100
    TabOrder = 0
  end
  object Footer: TPanel
    Left = 0
    Top = 47
    Width = 440
    Height = 51
    Align = alBottom
    BevelOuter = bvNone
    Color = clBtnFace
    TabOrder = 1
    object FooterLine: TShape
      Left = 0
      Top = 0
      Width = 440
      Height = 1
      Align = alTop
      Brush.Color = cl3DLight
      Pen.Color = cl3DLight
    end
    object OKButton: TButton
      Left = 244
      Top = 13
      Width = 88
      Height = 26
      Caption = 'OK'
      Default = True
      ModalResult = 1
      TabOrder = 0
    end
    object CancelButton: TButton
      Left = 340
      Top = 13
      Width = 88
      Height = 26
      Cancel = True
      Caption = 'Cancel'
      ModalResult = 2
      TabOrder = 1
    end
  end
end
