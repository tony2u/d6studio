inherited SdTypeHierarchy: TSdTypeHierarchy
  object TypeTree: TTreeView
    Left = 1
    Top = 25
    Width = 480
    Height = 100
    BorderStyle = bsNone
    HideSelection = False
    ReadOnly = True
    RightClickSelect = True
    TabOrder = 1
    OnChange = TypeTreeChange
    OnDblClick = ViewDblClick
    OnEnter = ViewEnter
    OnExpanding = TypeTreeExpanding
    OnKeyDown = ViewKeyDown
    OnMouseDown = ViewMouseDown
  end
  object MemberTree: TTreeView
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
    Caption = 'Type Hierarchy'
    EdgeBorders = []
    Flat = True
    List = True
    ParentShowHint = False
    ShowHint = True
    TabOrder = 0
    Wrapable = False
    Transparent = False
    object tbHierarchy: TToolButton
      Left = 0
      Top = 0
      Action = aThHierarchy
      Grouped = True
      Style = tbsCheck
    end
    object tbSupertypes: TToolButton
      Left = 23
      Top = 0
      Action = aThSupertypes
      Grouped = True
      Style = tbsCheck
    end
    object tbSubtypes: TToolButton
      Left = 46
      Top = 0
      Action = aThSubtypes
      Grouped = True
      Style = tbsCheck
    end
    object tbSep1: TToolButton
      Left = 69
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbRefresh: TToolButton
      Left = 77
      Top = 0
      Action = aThRefresh
    end
  end
  object MenuActions: TActionList
    Left = 24
    Top = 40
    object aThGoto: TAction
      Category = 'Type Hierarchy'
      Caption = '&Go to Declaration'
      Hint = 'Show the type (or the member) in the editor'
    end
    object aThHierarchy: TAction
      Category = 'Type Hierarchy'
      Caption = 'Class &Hierarchy'
      GroupIndex = 1
      Hint = 'Class Hierarchy|Its ancestors down to it, and the types derived from it'
      ImageIndex = 277
    end
    object aThSupertypes: TAction
      Category = 'Type Hierarchy'
      Caption = '&Supertypes'
      GroupIndex = 1
      Hint = 'Supertypes|Its ancestor and the interfaces it names, and theirs'
      ImageIndex = 274
    end
    object aThSubtypes: TAction
      Category = 'Type Hierarchy'
      Caption = 'Su&btypes'
      GroupIndex = 1
      Hint = 'Subtypes|The types derived from it, and the classes that implement an interface'
      ImageIndex = 275
    end
    object aThRefresh: TAction
      Category = 'Type Hierarchy'
      Caption = '&Refresh'
      Hint = 'Refresh|Read the types again'
      ImageIndex = 261
    end
    object aThDetails: TAction
      Category = 'Type Hierarchy'
      Caption = 'De&tails'
      Hint = 'Show the members of the chosen type'
    end
  end
  object TypePopup: TPopupMenu
    Left = 72
    Top = 40
    object pmTh1: TMenuItem
      Action = aThGoto
    end
    object pmTh2: TMenuItem
      Caption = '-'
    end
    object pmTh3: TMenuItem
      Action = aThHierarchy
      GroupIndex = 1
      RadioItem = True
    end
    object pmTh4: TMenuItem
      Action = aThSupertypes
      GroupIndex = 1
      RadioItem = True
    end
    object pmTh5: TMenuItem
      Action = aThSubtypes
      GroupIndex = 1
      RadioItem = True
    end
    object pmTh6: TMenuItem
      Action = aThRefresh
      GroupIndex = 1
    end
    object pmTh7: TMenuItem
      Caption = '-'
      GroupIndex = 1
    end
    object pmTh8: TMenuItem
      Action = aThDetails
      GroupIndex = 1
    end
  end
end