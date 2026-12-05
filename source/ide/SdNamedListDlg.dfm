object NamedListDlg: TNamedListDlg
  Left = 200
  Top = 120
  BorderStyle = bsDialog
  Caption = 'Items'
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
  object lblList: TLabel
    Left = 12
    Top = 12
    Width = 32
    Height = 15
    Caption = '&Items:'
    FocusControl = NameList
  end
  object lblStatus: TLabel
    Left = 12
    Top = 279
    Width = 356
    Height = 15
    AutoSize = False
  end
  object NameList: TListBox
    Left = 12
    Top = 30
    Width = 260
    Height = 212
    Style = lbOwnerDrawFixed
    ItemHeight = 15
    TabOrder = 0
    OnDblClick = NameListDblClick
    OnDrawItem = NameListDrawItem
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
  object btnRename: TButton
    Left = 280
    Top = 72
    Width = 88
    Height = 26
    Action = aRename
    TabOrder = 2
  end
  object btnDelete: TButton
    Left = 280
    Top = 106
    Width = 88
    Height = 26
    Action = aDelete
    TabOrder = 3
  end
  object Actions: TActionList
    Left = 300
    Top = 260
    object aApply: TAction
      Caption = '&Apply'
      Hint = 'Apply the chosen item'
      OnExecute = aApplyExecute
      OnUpdate = aApplyUpdate
    end
    object aRename: TAction
      Caption = '&Rename...'
      Hint = 'Rename the chosen item'
      OnExecute = aRenameExecute
      OnUpdate = aChosenUpdate
    end
    object aDelete: TAction
      Caption = 'De&lete...'
      Hint = 'Delete the chosen item'
      OnExecute = aDeleteExecute
      OnUpdate = aDeleteUpdate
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
    TabOrder = 4
    object lnFooter: TShape
      Left = 0
      Top = 0
      Width = 380
      Height = 1
      Brush.Color = cl3DLight
      Pen.Color = cl3DLight
    end
    object btnClose: TButton
      Left = 184
      Top = 13
      Width = 88
      Height = 26
      Action = aClose
      Cancel = True
      TabOrder = 0
    end
    object btnHelp: TButton
      Left = 280
      Top = 13
      Width = 88
      Height = 26
      Caption = '&Help'
      TabOrder = 1
    end
  end
end
