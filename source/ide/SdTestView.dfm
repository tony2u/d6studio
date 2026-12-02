inherited TestExplorerView: TTestExplorerView
  Left = 0
  Top = 0
  BorderStyle = bsNone
  Caption = 'Test Explorer'
  ClientHeight = 240
  ClientWidth = 420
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
    Width = 420
    Height = 24
    Align = alNone
    Caption = 'Test Explorer'
    EdgeBorders = []
    Flat = True
    ParentShowHint = False
    ShowHint = True
    TabOrder = 0
    Wrapable = False
    Transparent = False
    object tbRunAll: TToolButton
      Left = 0
      Top = 0
      Action = aTestRunAll
    end
    object tbRunFailed: TToolButton
      Left = 23
      Top = 0
      Action = aTestRunFailed
    end
    object tbRun: TToolButton
      Left = 46
      Top = 0
      Action = aTestRun
    end
    object tbDebug: TToolButton
      Left = 69
      Top = 0
      Action = aTestDebug
    end
    object tbCover: TToolButton
      Left = 92
      Top = 0
      Action = aTestCover
    end
    object tbStop: TToolButton
      Left = 115
      Top = 0
      Action = aTestStop
    end
    object tbSep1: TToolButton
      Left = 138
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbTests: TToolButton
      Left = 146
      Top = 0
      Action = aTestTests
      Grouped = True
      Style = tbsCheck
    end
    object tbCoverage: TToolButton
      Left = 169
      Top = 0
      Action = aTestCoverage
      Grouped = True
      Style = tbsCheck
    end
    object tbSep2: TToolButton
      Left = 192
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbFailedOnly: TToolButton
      Left = 200
      Top = 0
      Action = aTestFailedOnly
      Style = tbsCheck
    end
    object tbCoverShow: TToolButton
      Left = 223
      Top = 0
      Action = aTestCoverShow
      Style = tbsCheck
    end
    object tbRefresh: TToolButton
      Left = 246
      Top = 0
      Action = aTestRefresh
    end
  end
  object TestList: TListView
    Left = 0
    Top = 24
    Width = 420
    Height = 216
    Align = alClient
    Columns = <
      item
        Caption = 'Name'
        Width = 280
      end>
    HideSelection = False
    MultiSelect = True
    ReadOnly = True
    RowSelect = True
    PopupMenu = TestPopup
    TabOrder = 1
    ViewStyle = vsReport
    OnColumnClick = TestListColumnClick
    OnDblClick = TestListDblClick
    OnKeyDown = TestListKeyDown
    OnMouseDown = TestListMouseDown
  end
  object Actions: TActionList
    OnUpdate = ActionsUpdate
    Left = 40
    Top = 80
    object aTestRunAll: TAction
      Category = 'Test Explorer'
      Caption = 'Run &All Tests'
      Hint = 'Build the active test project'#39's test host and run all its tests'
      ImageIndex = 26
      OnExecute = Command
    end
    object aTestRunFailed: TAction
      Category = 'Test Explorer'
      Caption = 'Run &Failed Tests'
      Hint = 'Run the tests that failed in their last run'
      ImageIndex = 301
      OnExecute = Command
    end
    object aTestRun: TAction
      Category = 'Test Explorer'
      Caption = '&Run'
      Hint = 'Run the tests chosen'
      ImageIndex = 307
      OnExecute = Command
    end
    object aTestDebug: TAction
      Category = 'Test Explorer'
      Caption = '&Debug'
      Hint = 'Run the tests chosen under the debugger: their breakpoints stop'
      ImageIndex = 311
      OnExecute = Command
    end
    object aTestCover: TAction
      Category = 'Test Explorer'
      Caption = 'Run with &Coverage'
      Hint = 'Run the tests chosen and show which lines of the code they ran'
      ImageIndex = 302
      OnExecute = Command
    end
    object aTestStop: TAction
      Category = 'Test Explorer'
      Caption = '&Stop'
      Hint = 'End the test host'
      ImageIndex = 28
      OnExecute = Command
    end
    object aTestTests: TAction
      Category = 'Test Explorer'
      Caption = '&Tests'
      Checked = True
      GroupIndex = 1
      Hint = 'The tests and their last results'
      ImageIndex = 300
      OnExecute = Command
    end
    object aTestCoverage: TAction
      Category = 'Test Explorer'
      Caption = 'Co&verage'
      GroupIndex = 1
      Hint = 'The coverage of the last run with coverage: how many lines of each file and routine ran'
      ImageIndex = 303
      OnExecute = Command
    end
    object aTestFailedOnly: TAction
      Category = 'Test Explorer'
      Caption = 'Failed &Only'
      Hint = 'Show only the tests that failed and their groups'
      ImageIndex = 267
      OnExecute = Command
    end
    object aTestCoverShow: TAction
      Category = 'Test Explorer'
      Caption = 'Show Coverage in &Editor'
      Hint = 'Show the lines that ran and those that did not in the code editor'
      ImageIndex = 304
      OnExecute = Command
    end
    object aTestRefresh: TAction
      Category = 'Test Explorer'
      Caption = 'Re&fresh'
      Hint = 'Find the tests in the sources again'
      ImageIndex = 261
      OnExecute = Command
    end
    object aTestGoto: TAction
      Category = 'Test Explorer'
      Caption = '&Go to Code'
      Hint = 'Open the code of the test, class or routine'
      ImageIndex = 122
      OnExecute = Command
    end
    object aTestGotoFailure: TAction
      Category = 'Test Explorer'
      Caption = 'Go to Fai&lure'
      Hint = 'Open the line where the test failed'
      ImageIndex = 294
      OnExecute = Command
    end
    object aTestCopy: TAction
      Category = 'Test Explorer'
      Caption = '&Copy'
      Hint = 'Copy the name and the values of the row'
      ImageIndex = 10
      OnExecute = Command
    end
    object aTestExpand: TAction
      Category = 'Test Explorer'
      Caption = '&Expand All'
      Hint = 'Open every row'
      ImageIndex = 171
      OnExecute = Command
    end
    object aTestCollapse: TAction
      Category = 'Test Explorer'
      Caption = 'Co&llapse All'
      Hint = 'Close every row'
      ImageIndex = 172
      OnExecute = Command
    end
  end
  object RefreshTimer: TTimer
    Enabled = False
    Interval = 100
    OnTimer = RefreshTimerTimer
    Left = 200
    Top = 80
  end
  object TestPopup: TPopupMenu
    OnPopup = MenuPopup
    Left = 120
    Top = 80
    object pmGoto: TMenuItem
      Action = aTestGoto
      Default = True
    end
    object pmGotoFailure: TMenuItem
      Action = aTestGotoFailure
    end
    object pmCopy: TMenuItem
      Action = aTestCopy
    end
    object pmSep1: TMenuItem
      Caption = '-'
    end
    object pmRun: TMenuItem
      Action = aTestRun
    end
    object pmDebug: TMenuItem
      Action = aTestDebug
    end
    object pmCover: TMenuItem
      Action = aTestCover
    end
    object pmSep2: TMenuItem
      Caption = '-'
    end
    object pmExpand: TMenuItem
      Action = aTestExpand
    end
    object pmCollapse: TMenuItem
      Action = aTestCollapse
    end
    object pmSep3: TMenuItem
      Caption = '-'
    end
    object pmTests: TMenuItem
      Action = aTestTests
      GroupIndex = 1
      RadioItem = True
    end
    object pmCoverage: TMenuItem
      Action = aTestCoverage
      GroupIndex = 1
      RadioItem = True
    end
    object pmFailedOnly: TMenuItem
      Action = aTestFailedOnly
      GroupIndex = 1
    end
    object pmCoverShow: TMenuItem
      Action = aTestCoverShow
      GroupIndex = 1
    end
    object pmSep4: TMenuItem
      Caption = '-'
      GroupIndex = 1
    end
    object pmRunAll: TMenuItem
      Action = aTestRunAll
      GroupIndex = 1
    end
    object pmRunFailed: TMenuItem
      Action = aTestRunFailed
      GroupIndex = 1
    end
    object pmStop: TMenuItem
      Action = aTestStop
      GroupIndex = 1
    end
    object pmRefresh: TMenuItem
      Action = aTestRefresh
      GroupIndex = 1
    end
  end
end
