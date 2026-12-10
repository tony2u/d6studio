inherited HeapView: THeapView
  Left = 0
  Top = 0
  BorderStyle = bsNone
  Caption = 'Heap Snapshots'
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
    Caption = 'Heap Snapshots'
    EdgeBorders = []
    Flat = True
    List = True
    ParentShowHint = False
    ShowHint = True
    TabOrder = 0
    Wrapable = False
    Transparent = False
    object tbTake: TToolButton
      Left = 0
      Top = 0
      Action = aHeapTake
    end
    object tbSep1: TToolButton
      Left = 23
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbTypes: TToolButton
      Left = 31
      Top = 0
      Action = aHeapTypes
    end
    object tbPlaces: TToolButton
      Left = 54
      Top = 0
      Action = aHeapPlaces
    end
    object tbSep2: TToolButton
      Left = 77
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbOpen: TToolButton
      Left = 85
      Top = 0
      Action = aHeapOpen
      Caption = '&Open'
    end
    object tbCompare: TToolButton
      Left = 108
      Top = 0
      Action = aHeapCompare
      Caption = 'Co&mpare'
    end
    object tbSep3: TToolButton
      Left = 131
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbGoto: TToolButton
      Left = 139
      Top = 0
      Action = aHeapGoto
    end
    object tbCopy: TToolButton
      Left = 162
      Top = 0
      Action = aHeapCopy
    end
    object tbClear: TToolButton
      Left = 185
      Top = 0
      Action = aHeapClear
    end
  end
  object HeapList: TListView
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
    PopupMenu = HeapPopup
    TabOrder = 1
    ViewStyle = vsReport
    OnColumnClick = HeapListColumnClick
    OnCustomDrawSubItem = HeapListCustomDrawSubItem
    OnDblClick = HeapListDblClick
    OnKeyDown = HeapListKeyDown
    OnMouseDown = HeapListMouseDown
  end
  object Actions: TActionList
    OnUpdate = ActionsUpdate
    Left = 40
    Top = 80
    object aHeapTake: TAction
      Category = 'Heap Snapshots'
      Caption = '&Take Snapshot'
      Hint = 'Take a snapshot of the heap of the program the debugger runs'
      ImageIndex = 290
      OnExecute = Command
    end
    object aHeapTypes: TAction
      Category = 'Heap Snapshots'
      Caption = 'By &Type'
      GroupIndex = 1
      Hint = 'The blocks by what they hold: a class, AnsiString, other memory'
      ImageIndex = 46
      OnExecute = Command
    end
    object aHeapPlaces: TAction
      Category = 'Heap Snapshots'
      Caption = 'By &Place'
      GroupIndex = 1
      Hint = 'The blocks by the line that allocated them (FullDebugMode)'
      ImageIndex = 275
      OnExecute = Command
    end
    object aHeapOpen: TAction
      Category = 'Heap Snapshots'
      Caption = '&Open...'
      Hint = 'Show a saved snapshot'
      ImageIndex = 1
      OnExecute = Command
    end
    object aHeapCompare: TAction
      Category = 'Heap Snapshots'
      Caption = 'Co&mpare...'
      Hint = 'Compare the snapshot shown with a saved one'
      ImageIndex = 220
      OnExecute = Command
    end
    object aHeapNoCompare: TAction
      Category = 'Heap Snapshots'
      Caption = '&End Comparison'
      Hint = 'Show the snapshot without the changes'
      OnExecute = Command
    end
    object aHeapGoto: TAction
      Category = 'Heap Snapshots'
      Caption = '&Go to Code'
      Hint = 'Open the line that allocated the blocks'
      ImageIndex = 122
      OnExecute = Command
    end
    object aHeapCopy: TAction
      Category = 'Heap Snapshots'
      Caption = '&Copy'
      Hint = 'Copy the row chosen and the rows below it as text'
      ImageIndex = 10
      OnExecute = Command
    end
    object aHeapExpand: TAction
      Category = 'Heap Snapshots'
      Caption = '&Expand All'
      Hint = 'Open every place'
      ImageIndex = 171
      OnExecute = Command
    end
    object aHeapCollapse: TAction
      Category = 'Heap Snapshots'
      Caption = 'Co&llapse All'
      Hint = 'Close every place'
      ImageIndex = 172
      OnExecute = Command
    end
    object aHeapClear: TAction
      Category = 'Heap Snapshots'
      Caption = 'C&lear'
      Hint = 'Remove the snapshot shown'
      ImageIndex = 12
      OnExecute = Command
    end
  end
  object HeapPopup: TPopupMenu
    OnPopup = MenuPopup
    Left = 120
    Top = 80
    object pmGoto: TMenuItem
      Action = aHeapGoto
      Default = True
    end
    object pmCopy: TMenuItem
      Action = aHeapCopy
    end
    object pmSep1: TMenuItem
      Caption = '-'
    end
    object pmTake: TMenuItem
      Action = aHeapTake
    end
    object pmTypes: TMenuItem
      Action = aHeapTypes
      RadioItem = True
    end
    object pmPlaces: TMenuItem
      Action = aHeapPlaces
      RadioItem = True
    end
    object pmSep2: TMenuItem
      Caption = '-'
    end
    object pmOpen: TMenuItem
      Action = aHeapOpen
    end
    object pmCompare: TMenuItem
      Action = aHeapCompare
    end
    object pmNoCompare: TMenuItem
      Action = aHeapNoCompare
    end
    object pmSep3: TMenuItem
      Caption = '-'
    end
    object pmExpand: TMenuItem
      Action = aHeapExpand
    end
    object pmCollapse: TMenuItem
      Action = aHeapCollapse
    end
    object pmSep4: TMenuItem
      Caption = '-'
    end
    object pmClear: TMenuItem
      Action = aHeapClear
    end
  end
end
