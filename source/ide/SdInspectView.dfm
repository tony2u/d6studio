inherited InspectView: TInspectView
  Left = 0
  Top = 0
  BorderStyle = bsNone
  Caption = 'Inspect Project'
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
    Caption = 'Inspect Project'
    EdgeBorders = []
    Flat = True
    List = True
    ParentShowHint = False
    ShowHint = True
    TabOrder = 0
    Wrapable = False
    Transparent = False
    object tbInsRun: TToolButton
      Left = 0
      Top = 0
      Action = aInsRun
    end
    object tbInsRunGroup: TToolButton
      Left = 23
      Top = 0
      Action = aInsRunGroup
    end
    object tbInsSep1: TToolButton
      Left = 46
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbInsNewOnly: TToolButton
      Left = 54
      Top = 0
      Action = aInsNewOnly
    end
    object tbInsExpand: TToolButton
      Left = 77
      Top = 0
      Action = aInsExpand
    end
    object tbInsCollapse: TToolButton
      Left = 100
      Top = 0
      Action = aInsCollapse
    end
    object tbInsSep2: TToolButton
      Left = 123
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbInsFix: TToolButton
      Left = 131
      Top = 0
      Action = aInsFix
      Caption = 'Fix'
    end
    object tbInsAcceptAll: TToolButton
      Left = 154
      Top = 0
      Action = aInsAcceptAll
      Caption = 'Accept'
    end
    object tbInsExport: TToolButton
      Left = 177
      Top = 0
      Action = aInsExport
      Caption = 'Export'
    end
  end
  object FindingList: TListView
    Left = 0
    Top = 24
    Width = 640
    Height = 136
    Align = alClient
    Columns = <
      item
        Caption = 'Finding'
        Width = 420
      end>
    HideSelection = False
    ReadOnly = True
    RowSelect = True
    PopupMenu = InspectPopup
    TabOrder = 1
    ViewStyle = vsReport
    OnColumnClick = FindingListColumnClick
    OnCustomDrawItem = FindingListCustomDrawItem
    OnDblClick = FindingListDblClick
    OnKeyDown = FindingListKeyDown
    OnMouseDown = FindingListMouseDown
  end
  object Actions: TActionList
    OnUpdate = ActionsUpdate
    Left = 40
    Top = 80
    object aInsRun: TAction
      Category = 'Inspect'
      Caption = 'Run'
      Hint = 'Inspect the active project'
      ImageIndex = 352
      OnExecute = Command
    end
    object aInsRunGroup: TAction
      Category = 'Inspect'
      Caption = 'Group'
      Hint = 'Inspect every project of the project group'
      ImageIndex = 207
      OnExecute = Command
    end
    object aInsNewOnly: TAction
      Category = 'Inspect'
      Caption = 'New Only'
      Hint = 'Show only what the baseline does not have'
      ImageIndex = 267
      OnExecute = Command
    end
    object aInsFix: TAction
      Category = 'Inspect'
      Caption = 'Fix...'
      Hint = 
        'Fix the chosen findings that have a quick fix: the changes s' +
        'how in the Refactorings view first'
      ImageIndex = 273
      OnExecute = Command
    end
    object aInsAcceptAll: TAction
      Category = 'Inspect'
      Caption = 'Accept...'
      Hint = 
        'Make everything found the baseline: only what comes after it' +
        ' is new'
      ImageIndex = 293
      OnExecute = Command
    end
    object aInsExpand: TAction
      Category = 'Inspect'
      Caption = 'Expand'
      Hint = 'Open every row'
      ImageIndex = 171
      OnExecute = Command
    end
    object aInsCollapse: TAction
      Category = 'Inspect'
      Caption = 'Collapse'
      Hint = 'Close every row'
      ImageIndex = 172
      OnExecute = Command
    end
    object aInsExport: TAction
      Category = 'Inspect'
      Caption = 'Export...'
      Hint = 'Write the findings as a CSV file'
      ImageIndex = 258
      OnExecute = Command
    end
    object aInsGoto: TAction
      Category = 'Inspect'
      Caption = '&Go to Code'
      Hint = 'Open the code of the finding'
      ImageIndex = 122
      OnExecute = Command
    end
    object aInsCopy: TAction
      Category = 'Inspect'
      Caption = '&Copy'
      Hint = 'Copy the chosen findings'
      ImageIndex = 10
      OnExecute = Command
    end
    object aInsAccept: TAction
      Category = 'Inspect'
      Caption = '&Accept as Baseline'
      Hint = 
        'Put the chosen new findings into the baseline and take the c' +
        'hosen fixed ones out'
      ImageIndex = 293
      OnExecute = Command
    end
    object aInsLeaveOut: TAction
      Category = 'Inspect'
      Caption = '&Leave Out This Inspection'
      Hint = 'Turn the inspection off in the baseline'
      ImageIndex = 12
      OnExecute = Command
    end
    object aInsTakeRules: TAction
      Category = 'Inspect'
      Caption = '&Take Rules from Editor Options'
      Hint = 
        'Use the inspections and patterns of Editor Options in the ba' +
        'seline'
      ImageIndex = 148
      OnExecute = Command
    end
    object aInsByInspection: TAction
      Category = 'Inspect'
      Caption = 'By &Inspection'
      Hint = 'Group the findings by inspection'
      OnExecute = Command
    end
    object aInsByUnit: TAction
      Category = 'Inspect'
      Caption = 'By &Unit'
      Hint = 'Group the findings by unit'
      OnExecute = Command
    end
    object aInsByFolder: TAction
      Category = 'Inspect'
      Caption = 'By &Folder'
      Hint = 'Group the findings by folder and unit'
      OnExecute = Command
    end
  end
  object InspectPopup: TPopupMenu
    OnPopup = MenuPopup
    Left = 120
    Top = 80
    object pmInsGoto: TMenuItem
      Action = aInsGoto
      Default = True
    end
    object pmInsCopy: TMenuItem
      Action = aInsCopy
    end
    object pmInsSep1: TMenuItem
      Caption = '-'
    end
    object pmInsFix: TMenuItem
      Action = aInsFix
      Caption = '&Fix...'
    end
    object pmInsAccept: TMenuItem
      Action = aInsAccept
    end
    object pmInsLeaveOut: TMenuItem
      Action = aInsLeaveOut
    end
    object pmInsSep2: TMenuItem
      Caption = '-'
    end
    object pmInsRun: TMenuItem
      Action = aInsRun
      Caption = '&Run on Project'
    end
    object pmInsRunGroup: TMenuItem
      Action = aInsRunGroup
      Caption = 'Run on Grou&p'
    end
    object pmInsAcceptAll: TMenuItem
      Action = aInsAcceptAll
      Caption = 'Accept &Everything as Baseline...'
    end
    object pmInsTakeRules: TMenuItem
      Action = aInsTakeRules
    end
    object pmInsSep3: TMenuItem
      Caption = '-'
    end
    object pmInsNewOnly: TMenuItem
      Action = aInsNewOnly
      Caption = '&New Only'
    end
    object pmInsByInspection: TMenuItem
      Action = aInsByInspection
    end
    object pmInsByUnit: TMenuItem
      Action = aInsByUnit
    end
    object pmInsByFolder: TMenuItem
      Action = aInsByFolder
    end
    object pmInsExpand: TMenuItem
      Action = aInsExpand
      Caption = 'E&xpand All'
    end
    object pmInsCollapse: TMenuItem
      Action = aInsCollapse
      Caption = 'C&ollapse All'
    end
    object pmInsSep4: TMenuItem
      Caption = '-'
    end
    object pmInsExport: TMenuItem
      Action = aInsExport
      Caption = 'Expor&t...'
    end
  end
end
