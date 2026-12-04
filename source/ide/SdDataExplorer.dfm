inherited DataExplorerView: TDataExplorerView
  Left = 0
  Top = 0
  BorderStyle = bsNone
  Caption = 'Data Explorer'
  ClientHeight = 300
  ClientWidth = 232
  Color = clBtnFace
  DefaultMonitor = dmDesktop
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  OldCreateOrder = False
  PixelsPerInch = 96
  TextHeight = 15
  object Bar: TToolBar
    Left = 0
    Top = 0
    Width = 232
    Height = 24
    Align = alNone
    Caption = 'Data Explorer'
    EdgeBorders = []
    Flat = True
    ParentShowHint = False
    ShowHint = True
    TabOrder = 0
    Wrapable = False
    Transparent = False
    object tbNew: TToolButton
      Left = 0
      Top = 0
      Action = aDxNew
      Caption = 'New'
    end
    object tbEdit: TToolButton
      Left = 23
      Top = 0
      Action = aDxEdit
      Caption = 'Edit'
    end
    object tbDelete: TToolButton
      Left = 46
      Top = 0
      Action = aDxDelete
      Caption = 'Delete'
    end
    object tbSep1: TToolButton
      Left = 69
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbConnect: TToolButton
      Left = 77
      Top = 0
      Action = aDxConnect
      Caption = 'Connect'
    end
    object tbDisconnect: TToolButton
      Left = 100
      Top = 0
      Action = aDxDisconnect
      Caption = 'Disconnect'
    end
    object tbSep2: TToolButton
      Left = 123
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbRefresh: TToolButton
      Left = 131
      Top = 0
      Action = aDxRefresh
      Caption = 'Refresh'
    end
  end
  object Tree: TTreeView
    Left = 0
    Top = 24
    Width = 232
    Height = 276
    Align = alClient
    HideSelection = False
    Indent = 19
    PopupMenu = DxPopup
    ReadOnly = True
    RightClickSelect = True
    TabOrder = 1
    OnChange = TreeChange
    OnDblClick = TreeDblClick
    OnExpanding = TreeExpanding
    OnKeyDown = TreeKeyDown
  end
  object Actions: TActionList
    OnUpdate = ActionsUpdate
    Left = 40
    Top = 104
    object aDxNew: TAction
      Category = 'Data Explorer'
      Caption = '&New Connection...'
      Hint = 'Add a connection to a database'
      ImageIndex = 317
      OnExecute = Command
    end
    object aDxEdit: TAction
      Category = 'Data Explorer'
      Caption = '&Edit Connection...'
      Hint = 'Change the connection'
      ImageIndex = 318
      OnExecute = Command
    end
    object aDxDelete: TAction
      Category = 'Data Explorer'
      Caption = '&Delete Connection'
      Hint = 'Delete the connection'
      ImageIndex = 12
      OnExecute = Command
    end
    object aDxConnect: TAction
      Category = 'Data Explorer'
      Caption = '&Connect'
      Hint = 'Open the connection and show its tables'
      ImageIndex = 319
      OnExecute = Command
    end
    object aDxDisconnect: TAction
      Category = 'Data Explorer'
      Caption = 'D&isconnect'
      Hint = 'Close the connection'
      ImageIndex = 320
      OnExecute = Command
    end
    object aDxRefresh: TAction
      Category = 'Data Explorer'
      Caption = '&Refresh'
      Hint = 'Read the project'#39's connections and what is chosen again'
      ImageIndex = 261
      OnExecute = Command
    end
    object aDxCopyName: TAction
      Category = 'Data Explorer'
      Caption = 'C&opy Name'
      Hint = 'Copy the name to the clipboard'
      ImageIndex = 10
      OnExecute = Command
    end
    object aDxCollapseAll: TAction
      Category = 'Data Explorer'
      Caption = 'Co&llapse All'
      Hint = 'Close every node'
      ImageIndex = 172
      OnExecute = Command
    end
    object aDxNewSqlFile: TAction
      Category = 'Data Explorer'
      Caption = 'New &SQL File'
      Hint = 'A new SQL file on the connection'
      ImageIndex = 324
      OnExecute = Command
    end
    object aDxSelectRows: TAction
      Category = 'Data Explorer'
      Caption = 'Select &Rows'
      Hint = 'Show the rows of the table'
      ImageIndex = 327
      OnExecute = Command
    end
  end
  object DxPopup: TPopupMenu
    OnPopup = MenuPopup
    Left = 120
    Top = 104
    object pmConnect: TMenuItem
      Action = aDxConnect
      Default = True
    end
    object pmDisconnect: TMenuItem
      Action = aDxDisconnect
    end
    object pmSep1: TMenuItem
      Caption = '-'
    end
    object pmNew: TMenuItem
      Action = aDxNew
    end
    object pmEdit: TMenuItem
      Action = aDxEdit
    end
    object pmDelete: TMenuItem
      Action = aDxDelete
    end
    object pmSep2: TMenuItem
      Caption = '-'
    end
    object pmCopyName: TMenuItem
      Action = aDxCopyName
    end
    object pmSep3: TMenuItem
      Caption = '-'
    end
    object pmNewSqlFile: TMenuItem
      Action = aDxNewSqlFile
    end
    object pmSelectRows: TMenuItem
      Action = aDxSelectRows
    end
    object pmSep4: TMenuItem
      Caption = '-'
    end
    object pmCollapseAll: TMenuItem
      Action = aDxCollapseAll
    end
    object pmRefresh: TMenuItem
      Action = aDxRefresh
    end
  end
end