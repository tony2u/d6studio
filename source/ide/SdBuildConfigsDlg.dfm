inherited BuildConfigsDlg: TBuildConfigsDlg
  Caption = 'Configuration Manager'
  PixelsPerInch = 96
  TextHeight = 15
  inherited lblList: TLabel
    Width = 117
    Caption = 'Build &configurations:'
  end
  inherited lblStatus: TLabel
    Top = 250
    Height = 45
    WordWrap = True
  end
  inherited btnRename: TButton
    Top = 106
    TabOrder = 3
  end
  inherited btnDelete: TButton
    Top = 140
    TabOrder = 4
  end
  inherited Actions: TActionList
    inherited aApply: TAction
      Caption = '&Activate'
      Hint = 'Make the chosen configuration'#39's options the project'#39's'
    end
    inherited aRename: TAction
      Hint = 'Rename the chosen configuration'
    end
    inherited aDelete: TAction
      Hint = 'Delete the chosen configuration (not the active one)'
    end
    object aNew: TAction
      Caption = '&New...'
      Hint = 'A new configuration with the options of the chosen one'
      OnExecute = aNewExecute
    end
  end
  inherited pnlFooter: TPanel
    TabOrder = 5
  end
  object btnNew: TButton
    Left = 280
    Top = 72
    Width = 88
    Height = 26
    Action = aNew
    TabOrder = 2
  end
end
