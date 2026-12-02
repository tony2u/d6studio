inherited DesktopsDlg: TDesktopsDlg
  Caption = 'Desktops'
  PixelsPerInch = 96
  TextHeight = 15
  inherited lblList: TLabel
    Width = 86
    Caption = 'Saved &desktops:'
  end
  inherited btnRename: TButton
    Top = 140
    TabOrder = 4
  end
  inherited btnDelete: TButton
    Top = 174
    TabOrder = 5
  end
  inherited Actions: TActionList
    inherited aApply: TAction
      Hint = 'Show the chosen desktop and close'
    end
    inherited aRename: TAction
      Hint = 'Rename the chosen desktop'
    end
    inherited aDelete: TAction
      Hint = 'Delete the chosen desktop'
    end
    object aSaveAs: TAction
      Caption = '&Save As...'
      Hint = 'Save the layout on screen as a desktop'
      OnExecute = aSaveAsExecute
    end
    object aUpdate: TAction
      Caption = '&Update'
      Hint = 'Save the layout on screen into the chosen desktop'
      OnExecute = aUpdateExecute
      OnUpdate = aChosenUpdate
    end
    object aReset: TAction
      Caption = 'Rese&t Layout'
      Hint = 'Show D6 Studio'#39's default layout and close'
      OnExecute = aResetExecute
    end
    object aDebug: TAction
      Caption = 'Use while debu&gging'
      Hint = 'Show the chosen desktop while the debugger runs'
      OnExecute = aDebugExecute
      OnUpdate = aDebugUpdate
    end
  end
  inherited pnlFooter: TPanel
    TabOrder = 8
  end
  object btnSaveAs: TButton
    Left = 280
    Top = 72
    Width = 88
    Height = 26
    Action = aSaveAs
    TabOrder = 2
  end
  object btnUpdate: TButton
    Left = 280
    Top = 106
    Width = 88
    Height = 26
    Action = aUpdate
    TabOrder = 3
  end
  object btnReset: TButton
    Left = 280
    Top = 216
    Width = 88
    Height = 26
    Action = aReset
    TabOrder = 6
  end
  object cbDebug: TCheckBox
    Left = 12
    Top = 250
    Width = 260
    Height = 22
    Action = aDebug
    TabOrder = 7
  end
end
