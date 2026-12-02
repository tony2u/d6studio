inherited LeaksView: TLeaksView
  Left = 0
  Top = 0
  BorderStyle = bsNone
  Caption = 'Memory Leaks'
  ClientHeight = 160
  ClientWidth = 640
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
    Width = 640
    Height = 24
    Align = alNone
    Caption = 'Memory Leaks'
    EdgeBorders = []
    Flat = True
    List = True
    ParentShowHint = False
    ShowHint = True
    TabOrder = 0
    Wrapable = False
    Transparent = False
    object tbGoto: TToolButton
      Left = 0
      Top = 0
      Action = aLeakGoto
    end
    object tbStacks: TToolButton
      Left = 23
      Top = 0
      Action = aLeakStacks
    end
    object tbSep1: TToolButton
      Left = 46
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbExpand: TToolButton
      Left = 54
      Top = 0
      Action = aLeakExpand
    end
    object tbCollapse: TToolButton
      Left = 77
      Top = 0
      Action = aLeakCollapse
    end
    object tbSep2: TToolButton
      Left = 100
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbCopy: TToolButton
      Left = 108
      Top = 0
      Action = aLeakCopy
    end
    object tbClear: TToolButton
      Left = 131
      Top = 0
      Action = aLeakClear
    end
  end
  object LeakList: TListView
    Left = 0
    Top = 24
    Width = 640
    Height = 136
    Align = alClient
    Columns = <
      item
        Caption = 'Name'
        Width = 280
      end>
    HideSelection = False
    ReadOnly = True
    RowSelect = True
    PopupMenu = LeakPopup
    TabOrder = 1
    ViewStyle = vsReport
    OnColumnClick = LeakListColumnClick
    OnDblClick = LeakListDblClick
    OnKeyDown = LeakListKeyDown
    OnMouseDown = LeakListMouseDown
  end
  object Actions: TActionList
    OnUpdate = ActionsUpdate
    Left = 40
    Top = 80
    object aLeakGoto: TAction
      Category = 'Memory Leaks'
      Caption = '&Go to Code'
      Hint = 'Open the line that allocated the block'
      ImageIndex = 122
      OnExecute = Command
    end
    object aLeakStacks: TAction
      Category = 'Memory Leaks'
      Caption = '&Record Stacks'
      Hint = 'Record where each block was allocated: FastMM4 in FullDebugMode, then run the program again'
      ImageIndex = 109
      OnExecute = Command
    end
    object aLeakExpand: TAction
      Category = 'Memory Leaks'
      Caption = 'Expand'
      Hint = 'Open every row'
      ImageIndex = 171
      OnExecute = Command
    end
    object aLeakCollapse: TAction
      Category = 'Memory Leaks'
      Caption = 'Collapse'
      Hint = 'Close every row'
      ImageIndex = 172
      OnExecute = Command
    end
    object aLeakCopy: TAction
      Category = 'Memory Leaks'
      Caption = '&Copy'
      Hint = 'Copy the row chosen and the rows below it as text'
      ImageIndex = 10
      OnExecute = Command
    end
    object aLeakClear: TAction
      Category = 'Memory Leaks'
      Caption = 'C&lear'
      Hint = 'Remove the reports'
      ImageIndex = 12
      OnExecute = Command
    end
  end
  object LeakPopup: TPopupMenu
    OnPopup = MenuPopup
    Left = 120
    Top = 80
    object pmGoto: TMenuItem
      Action = aLeakGoto
      Default = True
    end
    object pmStacks: TMenuItem
      Action = aLeakStacks
    end
    object pmCopy: TMenuItem
      Action = aLeakCopy
    end
    object pmSep1: TMenuItem
      Caption = '-'
    end
    object pmExpand: TMenuItem
      Action = aLeakExpand
      Caption = '&Expand All'
    end
    object pmCollapse: TMenuItem
      Action = aLeakCollapse
      Caption = 'Co&llapse All'
    end
    object pmSep2: TMenuItem
      Caption = '-'
    end
    object pmClear: TMenuItem
      Action = aLeakClear
    end
  end
end
