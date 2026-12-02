inherited SdCallHierarchy: TSdCallHierarchy
  object CallTree: TTreeView
    Left = 1
    Top = 25
    Width = 480
    Height = 100
    BorderStyle = bsNone
    HideSelection = False
    ReadOnly = True
    RightClickSelect = True
    TabOrder = 1
    OnChange = CallTreeChange
    OnDblClick = ViewDblClick
    OnDeletion = CallTreeDeletion
    OnEnter = ViewEnter
    OnExpanding = CallTreeExpanding
    OnKeyDown = ViewKeyDown
    OnMouseDown = ViewMouseDown
  end
  object SiteTree: TTreeView
    Left = 490
    Top = 25
    Width = 380
    Height = 100
    BorderStyle = bsNone
    HideSelection = False
    ReadOnly = True
    RightClickSelect = True
    ShowButtons = False
    ShowLines = False
    ShowRoot = False
    TabOrder = 2
    OnDblClick = ViewDblClick
    OnEnter = ViewEnter
    OnKeyDown = ViewKeyDown
    OnMouseDown = ViewMouseDown
  end
  object Bar: TToolBar
    Left = 0
    Top = 0
    Width = 880
    Height = 24
    Align = alNone
    Caption = 'Call Hierarchy'
    EdgeBorders = []
    Flat = True
    List = True
    ParentShowHint = False
    ShowHint = True
    TabOrder = 0
    Wrapable = False
    Transparent = False
    object tbCallers: TToolButton
      Left = 0
      Top = 0
      Action = aChCallers
      Grouped = True
      Style = tbsCheck
    end
    object tbCallees: TToolButton
      Left = 23
      Top = 0
      Action = aChCallees
      Grouped = True
      Style = tbsCheck
    end
    object tbSep1: TToolButton
      Left = 46
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbRefresh: TToolButton
      Left = 54
      Top = 0
      Action = aChRefresh
    end
  end
  object MenuActions: TActionList
    Left = 24
    Top = 40
    object aChGoto: TAction
      Category = 'Call Hierarchy'
      Caption = '&Go to Routine'
      Hint = 'Show the routine (or the call) in the editor'
    end
    object aChGotoCall: TAction
      Category = 'Call Hierarchy'
      Caption = 'Go to &Call'
      Hint = 'Show the first call of the chosen routine in the editor'
      ImageIndex = 98
    end
    object aChCallers: TAction
      Category = 'Call Hierarchy'
      Caption = 'C&allers'
      GroupIndex = 1
      Hint = 'Callers|The routines that call it, and those that call them'
      ImageIndex = 274
    end
    object aChCallees: TAction
      Category = 'Call Hierarchy'
      Caption = 'Call&ees'
      GroupIndex = 1
      Hint = 'Callees|The routines it calls, and those they call'
      ImageIndex = 275
    end
    object aChRefresh: TAction
      Category = 'Call Hierarchy'
      Caption = '&Refresh'
      Hint = 'Refresh|Look for the calls again'
      ImageIndex = 261
    end
    object aChDetails: TAction
      Category = 'Call Hierarchy'
      Caption = 'De&tails'
      Hint = 'Show the calls of the chosen routine'
    end
  end
  object CallPopup: TPopupMenu
    Left = 72
    Top = 40
    object pmCh1: TMenuItem
      Action = aChGoto
    end
    object pmCh2: TMenuItem
      Action = aChGotoCall
    end
    object pmCh3: TMenuItem
      Caption = '-'
    end
    object pmCh4: TMenuItem
      Action = aChCallers
      GroupIndex = 1
      RadioItem = True
    end
    object pmCh5: TMenuItem
      Action = aChCallees
      GroupIndex = 1
      RadioItem = True
    end
    object pmCh6: TMenuItem
      Action = aChRefresh
      GroupIndex = 1
    end
    object pmCh7: TMenuItem
      Caption = '-'
      GroupIndex = 1
    end
    object pmCh8: TMenuItem
      Action = aChDetails
      GroupIndex = 1
    end
  end
end