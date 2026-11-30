object InsightForm: TInsightForm
  Left = 200
  Top = 120
  ActiveControl = edSearch
  BorderIcons = []
  BorderStyle = bsNone
  Caption = 'IDE Insight'
  ClientHeight = 420
  ClientWidth = 600
  Color = clWindow
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  KeyPreview = True
  OldCreateOrder = False
  PixelsPerInch = 96
  TextHeight = 15
  OnCreate = FormCreate
  OnKeyDown = FormKeyDown
  OnKeyPress = FormKeyPress
  object edSearch: TEdit
    Left = 8
    Top = 8
    Width = 584
    Height = 23
    Anchors = [akLeft, akTop, akRight]
    TabOrder = 0
    OnChange = edSearchChange
  end
  object lbItems: TListBox
    Left = 8
    Top = 37
    Width = 584
    Height = 375
    Style = lbOwnerDrawVariable
    Anchors = [akLeft, akTop, akRight]
    ItemHeight = 23
    TabOrder = 1
    TabStop = False
    OnDrawItem = lbItemsDrawItem
    OnMeasureItem = lbItemsMeasureItem
    OnMouseUp = lbItemsMouseUp
  end
end
