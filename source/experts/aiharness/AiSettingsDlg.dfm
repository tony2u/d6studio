object AiSettingsDialog: TAiSettingsDialog
  Left = 380
  Top = 220
  BorderStyle = bsDialog
  Caption = 'AI Assistant Settings'
  ClientHeight = 610
  ClientWidth = 916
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
    Width = 440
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
    object ModelLabel: TLabel
      Left = 9
      Top = 54
      Width = 37
      Height = 15
      Caption = '&Model:'
      FocusControl = ModelCombo
    end
    object EffortLabel: TLabel
      Left = 9
      Top = 85
      Width = 32
      Height = 15
      Caption = '&Effort:'
      FocusControl = EffortCombo
    end
    object ReasoningLabel: TLabel
      Left = 9
      Top = 116
      Width = 87
      Height = 15
      Caption = '&Show reasoning:'
      FocusControl = ReasoningCombo
    end
    object BackendCombo: TComboBox
      Left = 157
      Top = 20
      Width = 274
      Height = 23
      Style = csDropDownList
      ItemHeight = 15
      TabOrder = 0
      OnChange = BackendComboChange
    end
    object ModelCombo: TComboBox
      Left = 157
      Top = 51
      Width = 274
      Height = 23
      ItemHeight = 15
      TabOrder = 1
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
  object KeyGroup: TGroupBox
    Left = 12
    Top = 164
    Width = 440
    Height = 183
    Caption = 'Connection'
    TabOrder = 1
    object UrlLabel: TLabel
      Left = 9
      Top = 23
      Width = 51
      Height = 15
      Caption = '&Base URL:'
      FocusControl = UrlEdit
    end
    object ProtocolLabel: TLabel
      Left = 9
      Top = 54
      Width = 48
      Height = 15
      Caption = 'P&rotocol:'
      FocusControl = ProtocolCombo
    end
    object KeyLabel: TLabel
      Left = 9
      Top = 85
      Width = 22
      Height = 15
      Caption = '&Key:'
      FocusControl = KeyEdit
    end
    object KeyNote: TLabel
      Left = 157
      Top = 108
      Width = 274
      Height = 45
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
    object UrlEdit: TEdit
      Left = 157
      Top = 20
      Width = 274
      Height = 23
      TabOrder = 0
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
    object KeyEdit: TEdit
      Left = 157
      Top = 82
      Width = 274
      Height = 23
      PasswordChar = '*'
      TabOrder = 2
    end
    object ForgetKeyCheck: TCheckBox
      Left = 157
      Top = 156
      Width = 274
      Height = 19
      Caption = '&Forget the saved key'
      TabOrder = 3
    end
  end
  object ProvidersGroup: TGroupBox
    Left = 12
    Top = 353
    Width = 440
    Height = 54
    Caption = 'Providers'
    TabOrder = 2
    object ProvidersNote: TLabel
      Left = 9
      Top = 23
      Width = 302
      Height = 17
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
      Left = 319
      Top = 19
      Width = 112
      Height = 26
      Caption = 'Edit the &list...'
      TabOrder = 0
      OnClick = EditListButtonClick
    end
  end
  object LimitsGroup: TGroupBox
    Left = 464
    Top = 12
    Width = 440
    Height = 169
    Caption = 'Limits'
    TabOrder = 3
    object MaxTokensLabel: TLabel
      Left = 9
      Top = 23
      Width = 114
      Height = 15
      Caption = '&Output limit (tokens):'
      FocusControl = MaxTokensEdit
    end
    object RoundsLabel: TLabel
      Left = 9
      Top = 54
      Width = 135
      Height = 15
      Caption = '&Tool rounds per message:'
      FocusControl = RoundsEdit
    end
    object CompactLabel: TLabel
      Left = 9
      Top = 85
      Width = 121
      Height = 15
      Caption = 'Summarize &at (tokens):'
      FocusControl = CompactEdit
    end
    object CompactNote: TLabel
      Left = 305
      Top = 85
      Width = 126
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
    object CostLabel: TLabel
      Left = 9
      Top = 116
      Width = 131
      Height = 15
      Caption = '&Cost limit per chat (US$):'
      FocusControl = CostEdit
    end
    object CostNote: TLabel
      Left = 305
      Top = 116
      Width = 126
      Height = 15
      AutoSize = False
      Caption = '0: no limit'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clGrayText
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object MaxTokensEdit: TEdit
      Left = 157
      Top = 20
      Width = 140
      Height = 23
      TabOrder = 0
    end
    object RoundsEdit: TEdit
      Left = 157
      Top = 51
      Width = 140
      Height = 23
      TabOrder = 1
    end
    object CompactEdit: TEdit
      Left = 157
      Top = 82
      Width = 140
      Height = 23
      TabOrder = 2
    end
    object CostEdit: TEdit
      Left = 157
      Top = 113
      Width = 140
      Height = 23
      TabOrder = 3
    end
    object CheckBuildCheck: TCheckBox
      Left = 157
      Top = 142
      Width = 274
      Height = 19
      Caption = 'Co&mpile after the assistant changed code'
      TabOrder = 4
    end
  end
  object ToolsGroup: TGroupBox
    Left = 464
    Top = 187
    Width = 440
    Height = 160
    Caption = 'Tools'
    TabOrder = 4
    object SitesLabel: TLabel
      Left = 9
      Top = 95
      Width = 70
      Height = 15
      Caption = 'Allowe&d sites:'
      FocusControl = SitesEdit
    end
    object GitLabel: TLabel
      Left = 9
      Top = 126
      Width = 82
      Height = 15
      Caption = 'Git e&xecutable:'
      FocusControl = GitEdit
    end
    object SearchCheck: TCheckBox
      Left = 9
      Top = 18
      Width = 422
      Height = 19
      Caption = 'Search the &web (the provider'#39's own search)'
      TabOrder = 0
    end
    object FetchCheck: TCheckBox
      Left = 9
      Top = 42
      Width = 422
      Height = 19
      Caption = 'Read web pa&ges'
      TabOrder = 1
      OnClick = FetchCheckClick
    end
    object AskCheck: TCheckBox
      Left = 27
      Top = 66
      Width = 404
      Height = 19
      Caption = 'Ask before read&ing a page'
      TabOrder = 2
    end
    object SitesEdit: TEdit
      Left = 157
      Top = 92
      Width = 274
      Height = 23
      TabOrder = 3
    end
    object GitEdit: TEdit
      Left = 157
      Top = 123
      Width = 274
      Height = 23
      TabOrder = 4
    end
  end
  object AgentsGroup: TGroupBox
    Left = 464
    Top = 353
    Width = 440
    Height = 54
    Caption = 'Sub-agents'
    TabOrder = 5
    object AgentModelLabel: TLabel
      Left = 9
      Top = 23
      Width = 85
      Height = 15
      Caption = '&Use the model:'
      FocusControl = AgentModelCombo
    end
    object AgentModelCombo: TComboBox
      Left = 157
      Top = 20
      Width = 274
      Height = 23
      ItemHeight = 15
      TabOrder = 0
    end
  end
  object CompletionGroup: TGroupBox
    Left = 12
    Top = 413
    Width = 892
    Height = 76
    Caption = 'Inline completion (D6 Studio)'
    TabOrder = 6
    object CompletionModelLabel: TLabel
      Left = 461
      Top = 23
      Width = 37
      Height = 15
      Caption = 'Model:'
      FocusControl = CompletionModelCombo
    end
    object CompletionCheck: TCheckBox
      Left = 9
      Top = 22
      Width = 422
      Height = 19
      Caption = 'Complete code in the editor as you t&ype (Tab puts it in)'
      TabOrder = 0
      OnClick = CompletionCheckClick
    end
    object CompletionModelCombo: TComboBox
      Left = 609
      Top = 20
      Width = 274
      Height = 23
      ItemHeight = 15
      TabOrder = 1
    end
    object FimCheck: TCheckBox
      Left = 609
      Top = 49
      Width = 274
      Height = 19
      Caption = 'Fill in the middle (code models only)'
      TabOrder = 2
    end
  end
  object WindowGroup: TGroupBox
    Left = 12
    Top = 495
    Width = 892
    Height = 52
    Caption = 'Window'
    TabOrder = 7
    object ColoursLabel: TLabel
      Left = 9
      Top = 23
      Width = 82
      Height = 15
      Caption = 'Colour sc&heme:'
      FocusControl = ColoursCombo
    end
    object FontLabel: TLabel
      Left = 215
      Top = 23
      Width = 105
      Height = 15
      Caption = 'Con&versation font:'
      FocusControl = FontNameCombo
    end
    object ColoursCombo: TComboBox
      Left = 97
      Top = 20
      Width = 100
      Height = 23
      Style = csDropDownList
      ItemHeight = 15
      TabOrder = 0
      Items.Strings = (
        'Light theme'
        'Dark theme')
    end
    object FontNameCombo: TComboBox
      Left = 326
      Top = 20
      Width = 170
      Height = 23
      Style = csDropDownList
      DropDownCount = 16
      ItemHeight = 15
      TabOrder = 1
    end
    object FontSizeCombo: TComboBox
      Left = 502
      Top = 20
      Width = 84
      Height = 23
      Style = csDropDownList
      DropDownCount = 16
      ItemHeight = 15
      TabOrder = 2
    end
    object SoundCheck: TCheckBox
      Left = 604
      Top = 22
      Width = 279
      Height = 19
      Caption = 'Play a sou&nd when the assistant needs you'
      TabOrder = 3
    end
  end
  object Footer: TPanel
    Left = 0
    Top = 560
    Width = 916
    Height = 51
    Align = alBottom
    BevelOuter = bvNone
    TabOrder = 8
    object FooterLine: TShape
      Left = 0
      Top = 0
      Width = 916
      Height = 1
      Align = alTop
      Brush.Color = cl3DLight
      Pen.Color = cl3DLight
    end
    object OKButton: TButton
      Left = 720
      Top = 13
      Width = 88
      Height = 26
      Caption = 'OK'
      Default = True
      TabOrder = 0
      OnClick = OKButtonClick
    end
    object CancelButton: TButton
      Left = 816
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
