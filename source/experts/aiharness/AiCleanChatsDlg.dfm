object AiCleanChatsDialog: TAiCleanChatsDialog
  Left = 400
  Top = 260
  BorderStyle = bsDialog
  Caption = 'Delete Old Chats'
  ClientHeight = 162
  ClientWidth = 520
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
  object AgeLabel: TLabel
    Left = 12
    Top = 15
    Width = 206
    Height = 15
    Caption = 'Delete the chats last saved &more than:'
    FocusControl = AgeCombo
  end
  object CountLabel: TLabel
    Left = 12
    Top = 69
    Width = 496
    Height = 30
    AutoSize = False
    Caption = 'No saved chat is chosen.'
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clGrayText
    Font.Height = -12
    Font.Name = 'Segoe UI'
    Font.Style = []
    ParentFont = False
    WordWrap = True
  end
  object AgeCombo: TComboBox
    Left = 224
    Top = 12
    Width = 140
    Height = 23
    Style = csDropDownList
    ItemHeight = 15
    TabOrder = 0
    OnChange = ChoiceChange
    Items.Strings = (
      'a week ago'
      'a month ago'
      '3 months ago'
      '6 months ago'
      'a year ago')
  end
  object MissingCheck: TCheckBox
    Left = 12
    Top = 42
    Width = 496
    Height = 19
    Caption = '&And the chats of projects that are no longer there'
    TabOrder = 1
    OnClick = ChoiceChange
  end
  object Footer: TPanel
    Left = 0
    Top = 111
    Width = 520
    Height = 51
    Align = alBottom
    BevelOuter = bvNone
    Color = clBtnFace
    TabOrder = 2
    object FooterLine: TShape
      Left = 0
      Top = 0
      Width = 520
      Height = 1
      Align = alTop
      Brush.Color = cl3DLight
      Pen.Color = cl3DLight
    end
    object DeleteButton: TButton
      Left = 324
      Top = 13
      Width = 88
      Height = 26
      Caption = 'Delete'
      Default = True
      ModalResult = 1
      TabOrder = 0
    end
    object CancelButton: TButton
      Left = 420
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
