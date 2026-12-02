object AiSettingsDialog: TAiSettingsDialog
  Left = 380
  Top = 220
  BorderStyle = bsDialog
  Caption = 'AI Assistant Settings'
  ClientHeight = 585
  ClientWidth = 552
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
  object ModelGroup: TGroupBox
    Left = 12
    Top = 12
    Width = 528
    Height = 146
    Caption = 'Model'
    TabOrder = 0
    object BackendLabel: TLabel
      Left = 9
      Top = 23
      Width = 47
      Height = 15
      Caption = '&Provider:'
      FocusControl = BackendCombo
    end
    object BackendCombo: TComboBox
      Left = 157
      Top = 20
      Width = 362
      Height = 23
      Style = csDropDownList
      ItemHeight = 15
      TabOrder = 0
      OnChange = BackendComboChange
    end
    object ModelLabel: TLabel
      Left = 9
      Top = 54
      Width = 37
      Height = 15
      Caption = '&Model:'
      FocusControl = ModelCombo
    end
    object ModelCombo: TComboBox
      Left = 157
      Top = 51
      Width = 362
      Height = 23
      ItemHeight = 15
      TabOrder = 1
    end
    object EffortLabel: TLabel
      Left = 9
      Top = 85
      Width = 34
      Height = 15
      Caption = '&Effort:'
      FocusControl = EffortCombo
    end
    object EffortCombo: TComboBox
      Left = 157
      Top = 82
      Width = 140
      Height = 23
      Style = csDropDownList
      ItemHeight = 15
      TabOrder = 2
    end
    object ReasoningLabel: TLabel
      Left = 9
      Top = 116
      Width = 94
      Height = 15
      Caption = '&Show reasoning:'
      FocusControl = ReasoningCombo
    end
    object ReasoningCombo: TComboBox
      Left = 157
      Top = 113
      Width = 140
      Height = 23
      Style = csDropDownList
      ItemHeight = 15
      TabOrder = 3
    end
  end
  object LimitsGroup: TGroupBox
    Left = 12
    Top = 164
    Width = 528
    Height = 115
    Caption = 'Limits'
    TabOrder = 1
    object MaxTokensLabel: TLabel
      Left = 9
      Top = 23
      Width = 120
      Height = 15
      Caption = '&Output limit (tokens):'
      FocusControl = MaxTokensEdit
    end
    object MaxTokensEdit: TEdit
      Left = 157
      Top = 20
      Width = 140
      Height = 23
      TabOrder = 0
    end
    object RoundsLabel: TLabel
      Left = 9
      Top = 54
      Width = 138
      Height = 15
      Caption = '&Tool rounds per message:'
      FocusControl = RoundsEdit
    end
    object RoundsEdit: TEdit
      Left = 157
      Top = 51
      Width = 140
      Height = 23
      TabOrder = 1
    end
    object CompactLabel: TLabel
      Left = 9
      Top = 85
      Width = 128
      Height = 15
      Caption = 'Summarize &at (tokens):'
      FocusControl = CompactEdit
    end
    object CompactEdit: TEdit
      Left = 157
      Top = 82
      Width = 140
      Height = 23
      TabOrder = 2
    end
    object CompactNote: TLabel
      Left = 305
      Top = 85
      Width = 214
      Height = 15
      AutoSize = False
      Caption = '0: never'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clGrayText
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
  end
  object KeyGroup: TGroupBox
    Left = 12
    Top = 285
    Width = 528
    Height = 168
    Caption = 'Connection'
    TabOrder = 2
    object UrlLabel: TLabel
      Left = 9
      Top = 23
      Width = 54
      Height = 15
      Caption = '&Base URL:'
      FocusControl = UrlEdit
    end
    object UrlEdit: TEdit
      Left = 157
      Top = 20
      Width = 362
      Height = 23
      TabOrder = 0
    end
    object ProtocolLabel: TLabel
      Left = 9
      Top = 54
      Width = 49
      Height = 15
      Caption = 'P&rotocol:'
      FocusControl = ProtocolCombo
    end
    object ProtocolCombo: TComboBox
      Left = 157
      Top = 51
      Width = 140
      Height = 23
      Style = csDropDownList
      ItemHeight = 15
      TabOrder = 1
    end
    object KeyLabel: TLabel
      Left = 9
      Top = 85
      Width = 23
      Height = 15
      Caption = '&Key:'
      FocusControl = KeyEdit
    end
    object KeyEdit: TEdit
      Left = 157
      Top = 82
      Width = 362
      Height = 23
      PasswordChar = '*'
      TabOrder = 2
    end
    object KeyNote: TLabel
      Left = 157
      Top = 108
      Width = 362
      Height = 30
      AutoSize = False
      Caption = 'No key is saved.'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clGrayText
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      WordWrap = True
    end
    object ForgetKeyCheck: TCheckBox
      Left = 157
      Top = 141
      Width = 362
      Height = 19
      Caption = '&Forget the saved key'
      TabOrder = 3
    end
  end
  object ProvidersGroup: TGroupBox
    Left = 12
    Top = 459
    Width = 528
    Height = 63
    Caption = 'Providers'
    TabOrder = 3
    object ProvidersNote: TLabel
      Left = 9
      Top = 23
      Width = 390
      Height = 30
      AutoSize = False
      Caption = 'The list the assistant came with applies.'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clGrayText
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      ParentShowHint = False
      ShowHint = True
      WordWrap = True
    end
    object EditListButton: TButton
      Left = 407
      Top = 19
      Width = 112
      Height = 26
      Caption = 'Edit the &list...'
      TabOrder = 0
      OnClick = EditListButtonClick
    end
  end
  object Footer: TPanel
    Left = 0
    Top = 534
    Width = 552
    Height = 51
    Align = alBottom
    BevelOuter = bvNone
    Color = clBtnFace
    TabOrder = 4
    object FooterLine: TShape
      Left = 0
      Top = 0
      Width = 552
      Height = 1
      Align = alTop
      Brush.Color = clBtnShadow
      Pen.Color = clBtnShadow
    end
    object OKButton: TButton
      Left = 356
      Top = 13
      Width = 88
      Height = 26
      Caption = 'OK'
      Default = True
      TabOrder = 0
      OnClick = OKButtonClick
    end
    object CancelButton: TButton
      Left = 452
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
