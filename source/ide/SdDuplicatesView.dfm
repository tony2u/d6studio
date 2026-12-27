inherited DuplicatesView: TDuplicatesView
  Left = 0
  Top = 0
  BorderStyle = bsNone
  Caption = 'Duplicate Code'
  ClientHeight = 160
  ClientWidth = 900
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
  object Splitter: TSplitter
    Left = 560
    Top = 24
    Height = 136
  end
  object Bar: TToolBar
    Left = 0
    Top = 0
    Width = 900
    Height = 24
    Align = alNone
    Caption = 'Duplicate Code'
    EdgeBorders = []
    Flat = True
    List = True
    ParentShowHint = False
    ShowHint = True
    TabOrder = 0
    Wrapable = False
    Transparent = False
    object tbDupRun: TToolButton
      Left = 0
      Top = 0
      Action = aDupRun
    end
    object tbDupRunGroup: TToolButton
      Left = 23
      Top = 0
      Action = aDupRunGroup
    end
    object tbDupSep1: TToolButton
      Left = 46
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbDupNewOnly: TToolButton
      Left = 54
      Top = 0
      Action = aDupNewOnly
    end
    object tbDupSmall: TToolButton
      Left = 77
      Top = 0
      Action = aDupSmall
    end
    object tbDupSideBySide: TToolButton
      Left = 100
      Top = 0
      Action = aDupSideBySide
    end
    object tbDupSep2: TToolButton
      Left = 123
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbDupMerge: TToolButton
      Left = 131
      Top = 0
      Action = aDupMerge
      Caption = 'Merge'
    end
    object tbDupAcceptAll: TToolButton
      Left = 154
      Top = 0
      Action = aDupAcceptAll
      Caption = 'Accept'
    end
    object tbDupExport: TToolButton
      Left = 177
      Top = 0
      Action = aDupExport
      Caption = 'Export'
    end
  end
  object CopyList: TListView
    Left = 0
    Top = 24
    Width = 560
    Height = 136
    Align = alLeft
    Columns = <
      item
        Caption = 'Copy'
        Width = 210
      end>
    HideSelection = False
    ReadOnly = True
    RowSelect = True
    PopupMenu = CopyPopup
    TabOrder = 1
    ViewStyle = vsReport
    OnChange = CopyListChange
    OnColumnClick = CopyListColumnClick
    OnCustomDrawItem = CopyListCustomDrawItem
    OnDblClick = CopyListDblClick
    OnKeyDown = CopyListKeyDown
    OnMouseDown = CopyListMouseDown
  end
  object DiffHost: TPanel
    Left = 563
    Top = 24
    Width = 337
    Height = 136
    Align = alClient
    BevelOuter = bvNone
    BorderWidth = 1
    Color = clBtnShadow
    TabOrder = 2
    object PairLabel: TPanel
      Left = 1
      Top = 1
      Width = 335
      Height = 20
      Align = alTop
      Alignment = taLeftJustify
      BevelOuter = bvNone
      BorderWidth = 2
      Color = clWindow
      TabOrder = 0
    end
    object PairLine: TPanel
      Left = 1
      Top = 21
      Width = 335
      Height = 1
      Align = alTop
      BevelOuter = bvNone
      Color = clBtnShadow
      TabOrder = 1
    end
  end
  object Actions: TActionList
    OnUpdate = ActionsUpdate
    Left = 40
    Top = 80
    object aDupRun: TAction
      Category = 'Duplicates'
      Caption = 'Run'
      Hint = 'Search the active project'
      ImageIndex = 353
      OnExecute = Command
    end
    object aDupRunGroup: TAction
      Category = 'Duplicates'
      Caption = 'Group'
      Hint = 'Search every project of the project group together'
      ImageIndex = 207
      OnExecute = Command
    end
    object aDupNewOnly: TAction
      Category = 'Duplicates'
      Caption = 'New Only'
      Hint = 'Show only the copies the baseline does not have'
      ImageIndex = 267
      OnExecute = Command
    end
    object aDupSmall: TAction
      Category = 'Duplicates'
      Caption = 'Small Copies'
      Hint = 
        'Find copies of 50 tokens - about seven lines - too, not on' +
        'ly of 75'
      ImageIndex = 168
      OnExecute = Command
    end
    object aDupSideBySide: TAction
      Category = 'Duplicates'
      Caption = 'Side by Side'
      Hint = 'The two texts side by side'
      ImageIndex = 218
      OnExecute = Command
    end
    object aDupMerge: TAction
      Category = 'Duplicates'
      Caption = 'Merge...'
      Hint = 
        'Make the copies one routine that each place calls: the cha' +
        'nges show in the Refactorings view first'
      ImageIndex = 354
      OnExecute = Command
    end
    object aDupAcceptAll: TAction
      Category = 'Duplicates'
      Caption = 'Accept...'
      Hint = 
        'Make every copy found the baseline: only what comes after ' +
        'it is new'
      ImageIndex = 293
      OnExecute = Command
    end
    object aDupExport: TAction
      Category = 'Duplicates'
      Caption = 'Export...'
      Hint = 'Write the copies as a CSV file'
      ImageIndex = 258
      OnExecute = Command
    end
    object aDupGoto: TAction
      Category = 'Duplicates'
      Caption = '&Go to Code'
      Hint = 'Open the code of the copy'
      ImageIndex = 98
      OnExecute = Command
    end
    object aDupCopy: TAction
      Category = 'Duplicates'
      Caption = '&Copy'
      Hint = 'Copy the chosen row'
      ImageIndex = 10
      OnExecute = Command
    end
    object aDupAccept: TAction
      Category = 'Duplicates'
      Caption = '&Accept as Baseline'
      Hint = 'Put the chosen copies into the baseline'
      ImageIndex = 293
      OnExecute = Command
    end
    object aDupTakeRight: TAction
      Category = 'Duplicates'
      Caption = 'Take Over Change'
      Hint = 
        'Make the change at the caret in the second copy as it is i' +
        'n the first'
      ImageIndex = 222
      OnExecute = Command
    end
    object aDupTakeLeft: TAction
      Category = 'Duplicates'
      Caption = 'Take Over Change'
      Hint = 
        'Make the change at the caret in the first copy as it is in' +
        ' the second'
      ImageIndex = 222
      OnExecute = Command
    end
    object aDupNextChange: TAction
      Category = 'Duplicates'
      Caption = '&Next Change'
      Hint = 'Go to the next change'
      ImageIndex = 217
      OnExecute = Command
    end
    object aDupPrevChange: TAction
      Category = 'Duplicates'
      Caption = '&Previous Change'
      Hint = 'Go to the previous change'
      ImageIndex = 216
      OnExecute = Command
    end
  end
  object CopyPopup: TPopupMenu
    OnPopup = MenuPopup
    Left = 120
    Top = 80
    object pmDupGoto: TMenuItem
      Action = aDupGoto
      Default = True
    end
    object pmDupCopy: TMenuItem
      Action = aDupCopy
    end
    object pmDupSep1: TMenuItem
      Caption = '-'
    end
    object pmDupMerge: TMenuItem
      Action = aDupMerge
      Caption = '&Merge into One Routine...'
    end
    object pmDupAccept: TMenuItem
      Action = aDupAccept
    end
    object pmDupSep2: TMenuItem
      Caption = '-'
    end
    object pmDupRun: TMenuItem
      Action = aDupRun
      Caption = '&Run on Project'
    end
    object pmDupRunGroup: TMenuItem
      Action = aDupRunGroup
      Caption = 'Run on Grou&p'
    end
    object pmDupAcceptAll: TMenuItem
      Action = aDupAcceptAll
      Caption = 'Accept &Everything as Baseline...'
    end
    object pmDupSep3: TMenuItem
      Caption = '-'
    end
    object pmDupNewOnly: TMenuItem
      Action = aDupNewOnly
      Caption = '&New Only'
    end
    object pmDupSmall: TMenuItem
      Action = aDupSmall
      Caption = '&Small Copies'
    end
    object pmDupExport: TMenuItem
      Action = aDupExport
      Caption = 'Expor&t...'
    end
  end
  object ComparePopup: TPopupMenu
    OnPopup = MenuPopup
    Left = 160
    Top = 80
    object pmCmpTakeRight: TMenuItem
      Action = aDupTakeRight
    end
    object pmCmpTakeLeft: TMenuItem
      Action = aDupTakeLeft
    end
    object pmCmpSep1: TMenuItem
      Caption = '-'
    end
    object pmCmpNext: TMenuItem
      Action = aDupNextChange
    end
    object pmCmpPrev: TMenuItem
      Action = aDupPrevChange
    end
    object pmCmpSideBySide: TMenuItem
      Action = aDupSideBySide
      Caption = '&Side by Side'
    end
  end
end
