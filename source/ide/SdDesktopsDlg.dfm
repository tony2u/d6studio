object DesktopsDlg: TDesktopsDlg
  Left = 200
  Top = 120
  BorderStyle = bsDialog
  Caption = 'Desktops'
  ClientHeight = 357
  ClientWidth = 380
  Color = clWindow
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  OldCreateOrder = False
  Position = poOwnerFormCenter
  OnCreate = FormCreate
  PixelsPerInch = 96
  TextHeight = 15
  object lblDesktops: TLabel
    Left = 12
    Top = 12
    Width = 86
    Height = 15
    Caption = 'Saved &desktops:'
    FocusControl = DesktopList
  end
  object lblShown: TLabel
    Left = 12
    Top = 279
    Width = 356
    Height = 15
    AutoSize = False
  end
  object DesktopList: TListBox
    Left = 12
    Top = 30
    Width = 260
    Height = 212
    Style = lbOwnerDrawFixed
    ItemHeight = 15
    TabOrder = 0
    OnDblClick = DesktopListDblClick
    OnDrawItem = DesktopListDrawItem
  end
  object btnApply: TButton
    Left = 280
    Top = 30
    Width = 88
    Height = 26
    Action = aApply
    Default = True
    TabOrder = 1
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
  object btnRename: TButton
    Left = 280
    Top = 140
    Width = 88
    Height = 26
    Action = aRename
    TabOrder = 4
  end
  object btnDelete: TButton
    Left = 280
    Top = 174
    Width = 88
    Height = 26
    Action = aDelete
    TabOrder = 5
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
  object Actions: TActionList
    Left = 300
    Top = 260
    object aApply: TAction
      Caption = '&Apply'
      Hint = 'Show the chosen desktop and close'
      OnExecute = aApplyExecute
      OnUpdate = aChosenUpdate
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
    object aRename: TAction
      Caption = '&Rename...'
      Hint = 'Rename the chosen desktop'
      OnExecute = aRenameExecute
      OnUpdate = aChosenUpdate
    end
    object aDelete: TAction
      Caption = 'De&lete...'
      Hint = 'Delete the chosen desktop'
      OnExecute = aDeleteExecute
      OnUpdate = aChosenUpdate
    end
    object aReset: TAction
      Caption = 'Rese&t Layout'
      Hint = 'Show D7 Studio'#39's default layout and close'
      OnExecute = aResetExecute
    end
    object aDebug: TAction
      Caption = 'Use while debu&gging'
      Hint = 'Show the chosen desktop while the debugger runs'
      OnExecute = aDebugExecute
      OnUpdate = aDebugUpdate
    end
    object aClose: TAction
      Caption = 'Close'
      OnExecute = aCloseExecute
    end
  end
  object pnlFooter: TPanel
    Left = 0
    Top = 306
    Width = 380
    Height = 51
    BevelOuter = bvNone
    Color = clBtnFace
    ParentBackground = False
    TabOrder = 8
    object lnFooter: TShape
      Left = 0
      Top = 0
      Width = 380
      Height = 1
      Brush.Color = clBtnShadow
      Pen.Color = clBtnShadow
    end
    object btnClose: TButton
      Left = 280
      Top = 13
      Width = 88
      Height = 26
      Action = aClose
      Cancel = True
      TabOrder = 0
    end
  end
end
