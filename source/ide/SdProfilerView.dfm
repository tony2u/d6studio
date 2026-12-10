inherited ProfilerView: TProfilerView
  Left = 0
  Top = 0
  BorderStyle = bsNone
  Caption = 'Profiler'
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
    Caption = 'Profiler'
    EdgeBorders = []
    Flat = True
    List = True
    ParentShowHint = False
    ShowHint = True
    TabOrder = 0
    Wrapable = False
    Transparent = False
    object tbRun: TToolButton
      Left = 0
      Top = 0
      Action = aProfRun
    end
    object tbStop: TToolButton
      Left = 23
      Top = 0
      Action = aProfStop
    end
    object tbSnapshot: TToolButton
      Left = 46
      Top = 0
      Action = aProfSnapshot
    end
    object tbSep1: TToolButton
      Left = 69
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbRoutines: TToolButton
      Left = 77
      Top = 0
      Action = aProfRoutines
      Grouped = True
      Style = tbsCheck
    end
    object tbCallTree: TToolButton
      Left = 100
      Top = 0
      Action = aProfCallTree
      Grouped = True
      Style = tbsCheck
    end
    object tbCallers: TToolButton
      Left = 123
      Top = 0
      Action = aProfCallers
      Grouped = True
      Style = tbsCheck
    end
    object tbFlame: TToolButton
      Left = 146
      Top = 0
      Action = aProfFlame
      Grouped = True
      Style = tbsCheck
    end
    object tbSep2: TToolButton
      Left = 169
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbOpen: TToolButton
      Left = 177
      Top = 0
      Action = aProfOpen
      Caption = 'Open'
    end
    object tbCompare: TToolButton
      Left = 200
      Top = 0
      Action = aProfCompare
      Caption = 'Compare'
    end
    object tbSep3: TToolButton
      Left = 223
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbHeat: TToolButton
      Left = 231
      Top = 0
      Action = aProfHeat
      Style = tbsCheck
    end
  end
  object ProfList: TListView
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
    PopupMenu = ProfPopup
    TabOrder = 1
    ViewStyle = vsReport
    OnColumnClick = ProfListColumnClick
    OnCustomDrawSubItem = ProfListCustomDrawSubItem
    OnDblClick = ProfListDblClick
    OnKeyDown = ProfListKeyDown
    OnMouseDown = ProfListMouseDown
  end
  object Actions: TActionList
    OnUpdate = ActionsUpdate
    Left = 40
    Top = 80
    object aProfRun: TAction
      Category = 'Profiler'
      Caption = 'Profile'
      Hint = 'Build the active project and profile it as it runs'
      ImageIndex = 288
      OnExecute = Command
    end
    object aProfStop: TAction
      Category = 'Profiler'
      Caption = 'Stop'
      Hint = 'Stop profiling and show the profile (the program runs on)'
      ImageIndex = 28
      OnExecute = Command
    end
    object aProfSnapshot: TAction
      Category = 'Profiler'
      Caption = 'Snapshot'
      Hint = 'Show the profile so far and go on profiling'
      ImageIndex = 290
      OnExecute = Command
    end
    object aProfRoutines: TAction
      Category = 'Profiler'
      Caption = 'Routines'
      Checked = True
      GroupIndex = 1
      Hint = 'The routines, the hottest first'
      ImageIndex = 51
      OnExecute = Command
    end
    object aProfCallTree: TAction
      Category = 'Profiler'
      Caption = 'Call Tree'
      GroupIndex = 1
      Hint = 'The calls from the outermost routines in'
      ImageIndex = 275
      OnExecute = Command
    end
    object aProfCallers: TAction
      Category = 'Profiler'
      Caption = 'Callers'
      GroupIndex = 1
      Hint = 'The callers of the routines that ran'
      ImageIndex = 274
      OnExecute = Command
    end
    object aProfFlame: TAction
      Category = 'Profiler'
      Caption = 'Flame Graph'
      GroupIndex = 1
      Hint = 'The call tree as a flame graph'
      ImageIndex = 291
      OnExecute = Command
    end
    object aProfOpen: TAction
      Category = 'Profiler'
      Caption = 'Open...'
      Hint = 'Open a saved profile'
      ImageIndex = 1
      OnExecute = Command
    end
    object aProfCompare: TAction
      Category = 'Profiler'
      Caption = 'Compare...'
      Hint = 'Compare with a saved profile: how each routine'#39's share changed'
      ImageIndex = 220
      OnExecute = Command
    end
    object aProfNoCompare: TAction
      Category = 'Profiler'
      Caption = 'End Comparison'
      Hint = 'Compare with no profile any more'
      OnExecute = Command
    end
    object aProfHeat: TAction
      Category = 'Profiler'
      Caption = 'Show Heat in Editor'
      Hint = 'Show the share of each sampled line in the code editor'
      ImageIndex = 292
      OnExecute = Command
    end
    object aProfGoto: TAction
      Category = 'Profiler'
      Caption = '&Go to Code'
      Hint = 'Open the code of the routine'
      ImageIndex = 122
      OnExecute = Command
    end
    object aProfCopy: TAction
      Category = 'Profiler'
      Caption = '&Copy'
      Hint = 'Copy the name and the values of the row'
      ImageIndex = 10
      OnExecute = Command
    end
    object aProfExpand: TAction
      Category = 'Profiler'
      Caption = '&Expand All'
      Hint = 'Open every row'
      ImageIndex = 171
      OnExecute = Command
    end
    object aProfCollapse: TAction
      Category = 'Profiler'
      Caption = 'Co&llapse All'
      Hint = 'Close every row'
      ImageIndex = 172
      OnExecute = Command
    end
    object aProfZoomOut: TAction
      Category = 'Profiler'
      Caption = '&Zoom Out'
      Hint = 'Focus on the caller of the bar in focus (Backspace)'
      ImageIndex = 169
      OnExecute = Command
    end
  end
  object ProfTimer: TTimer
    Enabled = False
    Interval = 250
    OnTimer = ProfTimerTimer
    Left = 200
    Top = 80
  end
  object ProfPopup: TPopupMenu
    OnPopup = MenuPopup
    Left = 120
    Top = 80
    object pmGoto: TMenuItem
      Action = aProfGoto
      Default = True
    end
    object pmCopy: TMenuItem
      Action = aProfCopy
    end
    object pmSep1: TMenuItem
      Caption = '-'
    end
    object pmExpand: TMenuItem
      Action = aProfExpand
    end
    object pmCollapse: TMenuItem
      Action = aProfCollapse
    end
    object pmZoomOut: TMenuItem
      Action = aProfZoomOut
    end
    object pmSep2: TMenuItem
      Caption = '-'
    end
    object pmRoutines: TMenuItem
      Action = aProfRoutines
      GroupIndex = 1
      RadioItem = True
    end
    object pmCallTree: TMenuItem
      Action = aProfCallTree
      GroupIndex = 1
      RadioItem = True
    end
    object pmCallers: TMenuItem
      Action = aProfCallers
      GroupIndex = 1
      RadioItem = True
    end
    object pmFlame: TMenuItem
      Action = aProfFlame
      GroupIndex = 1
      RadioItem = True
    end
    object pmSep3: TMenuItem
      Caption = '-'
      GroupIndex = 1
    end
    object pmRun: TMenuItem
      Action = aProfRun
      GroupIndex = 1
    end
    object pmStop: TMenuItem
      Action = aProfStop
      GroupIndex = 1
    end
    object pmSnapshot: TMenuItem
      Action = aProfSnapshot
      GroupIndex = 1
    end
    object pmSep4: TMenuItem
      Caption = '-'
      GroupIndex = 1
    end
    object pmOpen: TMenuItem
      Action = aProfOpen
      GroupIndex = 1
    end
    object pmCompare: TMenuItem
      Action = aProfCompare
      GroupIndex = 1
    end
    object pmNoCompare: TMenuItem
      Action = aProfNoCompare
      GroupIndex = 1
    end
    object pmHeat: TMenuItem
      Action = aProfHeat
      GroupIndex = 1
    end
  end
end
