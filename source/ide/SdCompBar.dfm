object ComponentBar: TSdComponentBar
  Left = 0
  Top = 0
  BorderStyle = bsNone
  Caption = 'Components'
  ClientHeight = 424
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
    Left = 1
    Top = 3
    Width = 230
    Height = 24
    Align = alNone
    Caption = 'Components'
    EdgeBorders = []
    Flat = True
    ParentShowHint = False
    ShowHint = True
    TabOrder = 0
    Transparent = False
    Visible = False
    Wrapable = False
    object tbSortName: TToolButton
      Left = 0
      Top = 0
      Action = aCompSortName
      Grouped = True
      Style = tbsCheck
    end
    object tbSortRecent: TToolButton
      Left = 23
      Top = 0
      Action = aCompSortRecent
      Grouped = True
      Style = tbsCheck
    end
    object tbSortMost: TToolButton
      Left = 46
      Top = 0
      Action = aCompSortMost
      Grouped = True
      Style = tbsCheck
    end
    object tbSortPalette: TToolButton
      Left = 69
      Top = 0
      Action = aCompSortPalette
      Grouped = True
      Style = tbsCheck
    end
    object tbSep1: TToolButton
      Left = 92
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbMatchAnywhere: TToolButton
      Left = 100
      Top = 0
      Action = aCompMatchAnywhere
      Style = tbsCheck
    end
    object tbLetterBar: TToolButton
      Left = 123
      Top = 0
      Action = aCompLetterBar
      Style = tbsCheck
    end
    object tbSep2: TToolButton
      Left = 146
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbFavourites: TToolButton
      Left = 154
      Top = 0
      Action = aCompShowFavourites
      Style = tbsCheck
    end
    object tbSep4: TToolButton
      Left = 177
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbProperties: TToolButton
      Left = 185
      Top = 0
      Action = aCompProperties
    end
  end
  object Header: TPanel
    Left = 1
    Top = 28
    Width = 230
    Height = 24
    BevelOuter = bvNone
    FullRepaint = False
    TabOrder = 1
    object CategoryLabel: TLabel
      Left = 4
      Top = 0
      Width = 153
      Height = 24
      Hint = 'Choose a category'
      Anchors = [akLeft, akTop, akRight, akBottom]
      AutoSize = False
      Caption = 'All Components'
      ParentShowHint = False
      ShowHint = True
      Layout = tlCenter
      OnMouseDown = CategoryLabelMouseDown
      OnMouseEnter = CategoryLabelMouseEnter
      OnMouseLeave = CategoryLabelMouseLeave
    end
    object CategoryBar: TToolBar
      Left = 161
      Top = 1
      Width = 69
      Height = 22
      Align = alNone
      Anchors = [akTop, akRight]
      Caption = 'Categories'
      EdgeBorders = []
      Flat = True
      ParentShowHint = False
      ShowHint = True
      TabOrder = 0
      Transparent = False
      Wrapable = False
      object tbShowAll: TToolButton
        Left = 0
        Top = 0
        Action = aCompAll
      end
      object tbPrevCategory: TToolButton
        Left = 23
        Top = 0
        Action = aCompPrevCategory
      end
      object tbNextCategory: TToolButton
        Left = 46
        Top = 0
        Action = aCompNextCategory
      end
    end
  end
  object List: TListBox
    Left = 22
    Top = 53
    Width = 209
    Height = 370
    Style = lbOwnerDrawFixed
    BorderStyle = bsNone
    ItemHeight = 32
    TabOrder = 2
    OnClick = ListClick
    OnDrawItem = ListDrawItem
    OnKeyDown = ListKeyDown
    OnKeyPress = ListKeyPress
    OnMouseDown = ListMouseDown
    OnMouseMove = ListMouseMove
    OnMouseUp = ListMouseUp
  end
  object MenuActions: TActionList
    OnUpdate = MenuActionsUpdate
    Left = 24
    Top = 80
    object aCompAdd: TAction
      Category = 'Components'
      Caption = '&Add to Form'
      Hint = 'Add the component to the form being designed (Shift+Enter: beside the one added before)'
    end
    object aCompShowCategory: TAction
      Category = 'Components'
      Caption = '&Jump to Category'
      Hint = 'Show the components of the category of this one'
    end
    object aCompFavourite: TAction
      Category = 'Components'
      Caption = 'Add to &Favourites'
      Hint = 'Add the component to the Favourites category, or take it out of it'
      ImageIndex = 287
    end
    object aCompShowFavourites: TAction
      Category = 'Components'
      Caption = 'Show &Favourites'
      Hint = 'Show your favourite components (again: all of them)'
      ImageIndex = 287
    end
    object aCompAll: TAction
      Category = 'Components'
      Caption = 'All C&omponents'
      Hint = 'Show all the components (Esc)'
      ImageIndex = 286
    end
    object aCompPrevCategory: TAction
      Category = 'Components'
      Caption = 'P&revious Category'
      Hint = 'Show the previous category (Shift+Up)'
      ImageIndex = 173
    end
    object aCompNextCategory: TAction
      Category = 'Components'
      Caption = 'Ne&xt Category'
      Hint = 'Show the next category (Shift+Down)'
      ImageIndex = 174
    end
    object aCompSortName: TAction
      Category = 'Components'
      Caption = 'By &Name'
      GroupIndex = 1
      Hint = 'Sort the list: By Name'
      ImageIndex = 244
    end
    object aCompSortRecent: TAction
      Tag = 1
      Category = 'Components'
      Caption = 'Last &Used First'
      GroupIndex = 1
      Hint = 'Sort the list: Last Used First'
      ImageIndex = 215
    end
    object aCompSortMost: TAction
      Tag = 2
      Category = 'Components'
      Caption = '&Most Used First'
      GroupIndex = 1
      Hint = 'Sort the list: Most Used First'
      ImageIndex = 282
    end
    object aCompSortPalette: TAction
      Tag = 3
      Category = 'Components'
      Caption = 'In &Palette Order'
      GroupIndex = 1
      Hint = 'Sort the list: In Palette Order'
      ImageIndex = 283
    end
    object aCompMatchAnywhere: TAction
      Category = 'Components'
      Caption = 'Match &Anywhere'
      Hint = 'Filter: the names that hold the text anywhere (off: those that begin with it)'
      ImageIndex = 267
    end
    object aCompToolBar: TAction
      Category = 'Components'
      Caption = '&Tool Bar'
      Hint = 'Show the tool bar at the top of the view'
    end
    object aCompLetterBar: TAction
      Category = 'Components'
      Caption = 'Letter &Bar'
      Hint = 'The letters A to Z beside the list: a click shows the components that begin with one'
      ImageIndex = 285
    end
    object aCompClassic: TAction
      Category = 'Components'
      Caption = '&Classic Look'
      Hint = 'Component Bar''s look: the icons on raised tiles, on the dialog colour'
    end
    object aCompLettersLeft: TAction
      Category = 'Components'
      Caption = '&Left Alignment'
      GroupIndex = 2
      Hint = 'The letter bar at the list''s left'
    end
    object aCompLettersRight: TAction
      Category = 'Components'
      Caption = '&Right Alignment'
      GroupIndex = 2
      Hint = 'The letter bar at the list''s right'
    end
    object aCompResetUsage: TAction
      Category = 'Components'
      Caption = 'Reset &Usage Statistics...'
      Hint = 'Forget how often and when the components were added'
      ImageIndex = 284
    end
    object aCompProperties: TAction
      Category = 'Components'
      Caption = 'Properties'
      Hint = 'The options of the Components view'
      ImageIndex = 16
    end
  end
  object CategoryActions: TActionList
    Left = 24
    Top = 128
  end
  object CompPopup: TPopupMenu
    Left = 72
    Top = 80
    object pmComp1: TMenuItem
      Action = aCompAdd
      Default = True
    end
    object pmComp2: TMenuItem
      Action = aCompShowCategory
    end
    object pmCompFavourite: TMenuItem
      Action = aCompFavourite
    end
    object pmComp3: TMenuItem
      Action = aCompAll
    end
    object pmComp4: TMenuItem
      Caption = '-'
    end
    object pmCompSort: TMenuItem
      Caption = '&Sort'
      object pmCompSort0: TMenuItem
        Action = aCompSortName
        GroupIndex = 1
        RadioItem = True
      end
      object pmCompSort1: TMenuItem
        Action = aCompSortRecent
        GroupIndex = 1
        RadioItem = True
      end
      object pmCompSort2: TMenuItem
        Action = aCompSortMost
        GroupIndex = 1
        RadioItem = True
      end
      object pmCompSort3: TMenuItem
        Action = aCompSortPalette
        GroupIndex = 1
        RadioItem = True
      end
      object pmCompSort4: TMenuItem
        Caption = '-'
        GroupIndex = 1
      end
      object pmCompSort5: TMenuItem
        Action = aCompMatchAnywhere
        GroupIndex = 1
      end
    end
    object pmCompToolBar: TMenuItem
      Action = aCompToolBar
    end
    object pmCompLetters: TMenuItem
      Action = aCompLetterBar
    end
    object pmCompClassic: TMenuItem
      Action = aCompClassic
    end
    object pmCompReset: TMenuItem
      Action = aCompResetUsage
    end
    object pmComp7: TMenuItem
      Caption = '-'
    end
    object pmComp5: TMenuItem
    end
    object pmComp11: TMenuItem
      Action = aCompProperties
    end
  end
  object LetterPopup: TPopupMenu
    Left = 120
    Top = 128
    object pmLettersLeft: TMenuItem
      Action = aCompLettersLeft
      GroupIndex = 2
      RadioItem = True
    end
    object pmLettersRight: TMenuItem
      Action = aCompLettersRight
      GroupIndex = 2
      RadioItem = True
    end
  end
  object LetterTimer: TTimer
    Enabled = False
    Interval = 400
    OnTimer = LetterTimerTimer
    Left = 168
    Top = 128
  end
  object CategoryPopup: TPopupMenu
    AutoHotkeys = maManual
    OnPopup = CategoryPopupPopup
    Left = 72
    Top = 128
    object pmCatAll: TMenuItem
      Action = aCompAll
    end
    object pmCatSep1: TMenuItem
      Caption = '-'
    end
    object pmCatSep2: TMenuItem
      Caption = '-'
    end
    object pmCatPalette: TMenuItem
    end
  end
end
