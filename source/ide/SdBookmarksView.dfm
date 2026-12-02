inherited BookmarksView: TBookmarksView
  Caption = 'Bookmarks'
  ClientHeight = 160
  ClientWidth = 640
  object Bar: TToolBar
    Left = 0
    Top = 0
    Width = 640
    Height = 24
    Align = alNone
    Caption = 'Bookmarks'
    EdgeBorders = []
    Flat = True
    List = True
    ParentShowHint = False
    ShowHint = True
    TabOrder = 0
    Wrapable = False
    Transparent = False
    object tbToggle: TToolButton
      Left = 0
      Top = 0
      Action = aBmToggle
      Caption = 'Toggle'
    end
    object tbSep1: TToolButton
      Left = 23
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbPrev: TToolButton
      Left = 31
      Top = 0
      Action = aBmPrev
      Caption = 'Previous'
    end
    object tbNext: TToolButton
      Left = 54
      Top = 0
      Action = aBmNext
      Caption = 'Next'
    end
    object tbSep2: TToolButton
      Left = 77
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbRename: TToolButton
      Left = 85
      Top = 0
      Action = aBmRename
      Caption = 'Rename'
    end
    object tbDelete: TToolButton
      Left = 108
      Top = 0
      Action = aBmDelete
      Caption = 'Delete'
    end
  end
  object BookmarkList: TListView
    Left = 0
    Top = 24
    Width = 640
    Height = 136
    Align = alClient
    Columns = <
      item
        Caption = 'Name'
        Width = 140
      end
      item
        Caption = 'File'
        Width = 140
      end
      item
        Alignment = taRightJustify
        Caption = 'Line'
        Width = 50
      end
      item
        Caption = 'Text'
        Width = 300
      end>
    HideSelection = False
    RowSelect = True
    PopupMenu = BookmarkPopup
    TabOrder = 1
    ViewStyle = vsReport
    OnDblClick = BookmarkListDblClick
    OnEdited = BookmarkListEdited
    OnKeyDown = BookmarkListKeyDown
  end
  object Actions: TActionList
    OnUpdate = ActionsUpdate
    Left = 40
    Top = 80
    object aBmGoto: TAction
      Category = 'Bookmarks'
      Caption = '&Go To'
      Hint = 'Show the place of the bookmark'
      ImageIndex = 98
      OnExecute = Command
    end
    object aBmToggle: TAction
      Category = 'Bookmarks'
      Caption = '&Toggle Bookmark'
      Hint = 'Set a bookmark on the line of the caret, or take away its bookmarks'
      ImageIndex = 281
      OnExecute = Command
    end
    object aBmPrev: TAction
      Category = 'Bookmarks'
      Caption = '&Previous Bookmark'
      Hint = 'Go to the bookmark before the caret'
      ImageIndex = 216
      OnExecute = Command
    end
    object aBmNext: TAction
      Category = 'Bookmarks'
      Caption = '&Next Bookmark'
      Hint = 'Go to the bookmark after the caret'
      ImageIndex = 217
      OnExecute = Command
    end
    object aBmRename: TAction
      Category = 'Bookmarks'
      Caption = '&Rename'
      Hint = 'Give the bookmark a name'
      ImageIndex = 189
      OnExecute = Command
    end
    object aBmDelete: TAction
      Category = 'Bookmarks'
      Caption = '&Delete'
      Hint = 'Delete the bookmark'
      ImageIndex = 12
      OnExecute = Command
    end
    object aBmDeleteAll: TAction
      Category = 'Bookmarks'
      Caption = 'Delete &All'
      Hint = 'Delete the bookmarks of every open file'
      OnExecute = Command
    end
  end
  object BookmarkPopup: TPopupMenu
    OnPopup = MenuPopup
    Left = 120
    Top = 80
    object pmGoto: TMenuItem
      Action = aBmGoto
      Default = True
    end
    object pmSep1: TMenuItem
      Caption = '-'
    end
    object pmToggle: TMenuItem
      Action = aBmToggle
    end
    object pmPrev: TMenuItem
      Action = aBmPrev
    end
    object pmNext: TMenuItem
      Action = aBmNext
    end
    object pmSep2: TMenuItem
      Caption = '-'
    end
    object pmRename: TMenuItem
      Action = aBmRename
    end
    object pmDelete: TMenuItem
      Action = aBmDelete
    end
    object pmDeleteAll: TMenuItem
      Action = aBmDeleteAll
    end
  end
end