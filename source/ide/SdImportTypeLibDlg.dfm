inherited ImportTypeLibDlg: TImportTypeLibDlg
  Left = 243
  Top = 176
  Caption = 'Import Type Library'
  ClientHeight = 504
  ClientWidth = 400
  OnDestroy = FormDestroy
  PixelsPerInch = 96
  TextHeight = 15
  object Location: TLabel
    Left = 12
    Top = 201
    Width = 376
    Height = 15
    AutoSize = False
    ShowAccelChar = False
  end
  object Label2: TLabel
    Left = 12
    Top = 261
    Width = 66
    Height = 15
    Caption = 'Class &names:'
    FocusControl = ClassNames
  end
  object Label3: TLabel
    Left = 12
    Top = 329
    Width = 70
    Height = 15
    Caption = '&Palette page:'
    FocusControl = PageNames
  end
  object Label4: TLabel
    Left = 12
    Top = 360
    Width = 79
    Height = 15
    Caption = '&Unit dir name:'
    FocusControl = UnitDirName
  end
  object Label5: TLabel
    Left = 12
    Top = 391
    Width = 67
    Height = 15
    Caption = '&Search path:'
    FocusControl = SearchPath
  end
  inherited edFilter: TEdit
    Width = 376
  end
  inherited lbItems: TListBox
    Width = 376
    Height = 154
    OnClick = ListClick
  end
  inherited Actions: TActionList
    inherited aOK: TAction
      Caption = 'Create &Unit'
      OnExecute = aCreateUnitExecute
      OnUpdate = aChosenUpdate
    end
    object aAdd: TAction
      Caption = '&Add...'
      OnExecute = aAddExecute
    end
    object aRemove: TAction
      Caption = '&Remove'
      OnExecute = aRemoveExecute
      OnUpdate = aRemoveUpdate
    end
    object aBrowse: TAction
      Caption = '...'
      OnExecute = aBrowseExecute
    end
    object aInstall: TAction
      Caption = '&Install...'
      OnExecute = aInstallExecute
      OnUpdate = aChosenUpdate
    end
  end
  inherited pnlFooter: TPanel
    Top = 453
    Width = 400
    TabOrder = 10
    inherited lnFooter: TShape
      Width = 400
    end
    inherited btnOK: TButton
      Left = 108
      TabOrder = 1
    end
    inherited btnCancel: TButton
      Left = 204
      TabOrder = 2
    end
    object InstallButton: TButton
      Left = 12
      Top = 13
      Width = 88
      Height = 26
      Action = aInstall
      TabOrder = 0
    end
    object btnHelp: TButton
      Left = 300
      Top = 13
      Width = 88
      Height = 26
      Caption = '&Help'
      TabOrder = 3
    end
  end
  object AddButton: TButton
    Left = 205
    Top = 222
    Width = 88
    Height = 26
    Action = aAdd
    TabOrder = 2
  end
  object RemoveButton: TButton
    Left = 300
    Top = 222
    Width = 88
    Height = 26
    Action = aRemove
    TabOrder = 3
  end
  object ClassNames: TMemo
    Left = 108
    Top = 258
    Width = 280
    Height = 58
    ReadOnly = True
    ScrollBars = ssVertical
    TabOrder = 4
    WordWrap = False
  end
  object PageNames: TComboBox
    Left = 108
    Top = 326
    Width = 280
    Height = 23
    ItemHeight = 15
    TabOrder = 5
  end
  object UnitDirName: TEdit
    Left = 108
    Top = 357
    Width = 249
    Height = 23
    TabOrder = 6
  end
  object BrowseButton: TButton
    Left = 363
    Top = 357
    Width = 25
    Height = 23
    Action = aBrowse
    TabOrder = 7
  end
  object SearchPath: TEdit
    Left = 108
    Top = 388
    Width = 280
    Height = 23
    TabOrder = 8
  end
  object MakeComponentBox: TCheckBox
    Left = 12
    Top = 422
    Width = 260
    Height = 19
    Caption = '&Generate Component Wrapper'
    Checked = True
    State = cbChecked
    TabOrder = 9
    OnClick = WrapperClick
  end
end
