inherited QueryResultsView: TQueryResultsView
  Left = 0
  Top = 0
  BorderStyle = bsNone
  Caption = 'Query Results'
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
    Caption = 'Query Results'
    EdgeBorders = []
    Flat = True
    List = True
    ParentShowHint = False
    ShowHint = True
    TabOrder = 0
    Wrapable = False
    Transparent = False
    object tbFirst: TToolButton
      Left = 0
      Top = 0
      Action = aQrFirst
      Caption = 'First Page'
    end
    object tbPrev: TToolButton
      Left = 23
      Top = 0
      Action = aQrPrev
      Caption = 'Previous Page'
    end
    object tbNext: TToolButton
      Left = 46
      Top = 0
      Action = aQrNext
      Caption = 'Next Page'
    end
    object tbLast: TToolButton
      Left = 69
      Top = 0
      Action = aQrLast
      Caption = 'Last Page'
    end
    object tbSep1: TToolButton
      Left = 92
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbCopy: TToolButton
      Left = 100
      Top = 0
      Action = aQrCopy
      Caption = 'Copy'
    end
    object tbExport: TToolButton
      Left = 123
      Top = 0
      Action = aQrExport
      Caption = 'Export CSV'
    end
  end
  object ResultList: TListView
    Left = 0
    Top = 24
    Width = 640
    Height = 136
    Align = alClient
    Columns = <
      item
        Caption = '#'
        Width = 56
      end>
    HideSelection = False
    MultiSelect = True
    ReadOnly = True
    RowSelect = True
    PopupMenu = ResultsPopup
    TabOrder = 1
    ViewStyle = vsReport
    OnColumnClick = ResultListColumnClick
    OnKeyDown = ResultListKeyDown
    OnMouseDown = ResultListMouseDown
  end
  object Actions: TActionList
    OnUpdate = ActionsUpdate
    Left = 40
    Top = 80
    object aQrFirst: TAction
      Category = 'Query Results'
      Caption = '&First Page'
      Hint = 'Show the first 1000 rows'
      ImageIndex = 328
      OnExecute = Command
    end
    object aQrPrev: TAction
      Category = 'Query Results'
      Caption = '&Previous Page'
      Hint = 'Show the 1000 rows before these'
      ImageIndex = 329
      OnExecute = Command
    end
    object aQrNext: TAction
      Category = 'Query Results'
      Caption = '&Next Page'
      Hint = 'Show the next 1000 rows, fetched when they are not there yet'
      ImageIndex = 325
      OnExecute = Command
    end
    object aQrLast: TAction
      Category = 'Query Results'
      Caption = '&Last Page'
      Hint = 'Fetch every row that is left and show the last page'
      ImageIndex = 326
      OnExecute = Command
    end
    object aQrCopy: TAction
      Category = 'Query Results'
      Caption = '&Copy'
      Hint = 'Copy the rows chosen, or all of them, tab-separated'
      ImageIndex = 10
      OnExecute = Command
    end
    object aQrExport: TAction
      Category = 'Query Results'
      Caption = '&Export CSV...'
      Hint = 'Write the rows as a CSV file'
      ImageIndex = 258
      OnExecute = Command
    end
  end
  object ResultsPopup: TPopupMenu
    OnPopup = MenuPopup
    Left = 120
    Top = 80
    object pmCopy: TMenuItem
      Action = aQrCopy
    end
    object pmExport: TMenuItem
      Action = aQrExport
    end
    object pmSep1: TMenuItem
      Caption = '-'
    end
    object pmFirst: TMenuItem
      Action = aQrFirst
    end
    object pmPrev: TMenuItem
      Action = aQrPrev
    end
    object pmNext: TMenuItem
      Action = aQrNext
    end
    object pmLast: TMenuItem
      Action = aQrLast
    end
  end
end