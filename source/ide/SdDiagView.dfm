inherited DiagToolsView: TDiagToolsView
  Left = 0
  Top = 0
  BorderStyle = bsNone
  Caption = 'Diagnostic Tools'
  ClientHeight = 460
  ClientWidth = 320
  Color = clBtnFace
  DefaultMonitor = dmDesktop
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  OldCreateOrder = False
  OnResize = FormResize
  PixelsPerInch = 96
  TextHeight = 15
  object Bar: TToolBar
    Left = 0
    Top = 0
    Width = 320
    Height = 24
    Align = alNone
    Caption = 'Diagnostic Tools'
    EdgeBorders = []
    Flat = True
    ParentShowHint = False
    PopupMenu = DiagPopup
    ShowHint = True
    TabOrder = 0
    Wrapable = False
    Transparent = False
    object tbPause: TToolButton
      Left = 0
      Top = 0
      Action = aDiagPause
      Style = tbsCheck
    end
    object tbClear: TToolButton
      Left = 23
      Top = 0
      Action = aDiagClear
    end
    object tbSep1: TToolButton
      Left = 46
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbCopy: TToolButton
      Left = 54
      Top = 0
      Action = aDiagCopy
    end
    object tbExport: TToolButton
      Left = 77
      Top = 0
      Action = aDiagExport
      Caption = '&Export CSV'
    end
  end
  object CounterList: TListView
    Left = 0
    Top = 236
    Width = 320
    Height = 224
    BorderStyle = bsNone
    Columns = <
      item
        Caption = 'Counter'
        Width = 110
      end>
    HideSelection = False
    ReadOnly = True
    RowSelect = True
    PopupMenu = DiagPopup
    TabOrder = 1
    ViewStyle = vsReport
  end
  object Actions: TActionList
    OnUpdate = ActionsUpdate
    Left = 40
    Top = 80
    object aDiagPause: TAction
      Category = 'Diagnostic Tools'
      Caption = '&Pause Collection'
      Hint = 'Stop sampling the program for now; choose it again to go on'
      ImageIndex = 27
      OnExecute = Command
    end
    object aDiagClear: TAction
      Category = 'Diagnostic Tools'
      Caption = 'C&lear'
      Hint = 'Remove what was collected; a program that runs on is sampled from now'
      ImageIndex = 12
      OnExecute = Command
    end
    object aDiagCopy: TAction
      Category = 'Diagnostic Tools'
      Caption = '&Copy'
      Hint = 'Copy the samples and the events as CSV'
      ImageIndex = 10
      OnExecute = Command
    end
    object aDiagExport: TAction
      Category = 'Diagnostic Tools'
      Caption = '&Export CSV...'
      Hint = 'Save the samples and the events as a CSV file'
      ImageIndex = 258
      OnExecute = Command
    end
  end
  object DiagPopup: TPopupMenu
    OnPopup = MenuPopup
    Left = 120
    Top = 80
    object pmPause: TMenuItem
      Action = aDiagPause
    end
    object pmClear: TMenuItem
      Action = aDiagClear
    end
    object pmSep1: TMenuItem
      Caption = '-'
    end
    object pmCopy: TMenuItem
      Action = aDiagCopy
    end
    object pmExport: TMenuItem
      Action = aDiagExport
    end
  end
  object DiagTimer: TTimer
    Enabled = False
    Interval = 250
    OnTimer = DiagTimerTimer
    Left = 200
    Top = 80
  end
end