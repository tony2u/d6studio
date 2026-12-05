object FindInFormsDlg: TFindInFormsDlg
  Left = 200
  Top = 120
  ActiveControl = edClass
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Find in Forms'
  ClientHeight = 431
  ClientWidth = 413
  Color = clWindow
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  KeyPreview = True
  ShowHint = True
  OldCreateOrder = False
  Position = poOwnerFormCenter
  PixelsPerInch = 96
  TextHeight = 15
  OnCreate = FormCreate
  object lblClass: TLabel
    Left = 12
    Top = 15
    Width = 30
    Height = 15
    Caption = '&Class:'
    FocusControl = edClass
  end
  object lblName: TLabel
    Left = 12
    Top = 46
    Width = 35
    Height = 15
    Caption = '&Name:'
    FocusControl = edName
  end
  object lblProp: TLabel
    Left = 12
    Top = 77
    Width = 50
    Height = 15
    Caption = '&Property:'
    FocusControl = edProp
  end
  object lblValue: TLabel
    Left = 12
    Top = 108
    Width = 31
    Height = 15
    Caption = '&Value:'
    FocusControl = edValue
  end
  object lblFolder: TLabel
    Left = 12
    Top = 255
    Width = 36
    Height = 15
    Caption = 'Fold&er:'
    FocusControl = edFolder
  end
  object lblAction: TLabel
    Left = 12
    Top = 286
    Width = 38
    Height = 15
    Caption = 'Ac&tion:'
    FocusControl = cbAction
  end
  object lblTarget: TLabel
    Left = 12
    Top = 317
    Width = 50
    Height = 15
    Caption = 'P&roperty:'
    FocusControl = edTarget
  end
  object lblNewValue: TLabel
    Left = 12
    Top = 348
    Width = 57
    Height = 15
    Caption = 'New val&ue:'
    FocusControl = edNewValue
  end
  object edClass: TEdit
    Left = 103
    Top = 12
    Width = 190
    Height = 23
    Hint = 'The class of the components: a name, or a mask with * and ?'
    TabOrder = 0
  end
  object chkDescendants: TCheckBox
    Left = 301
    Top = 14
    Width = 100
    Height = 19
    Hint = 'Classes derived from it count too'
    Caption = '&Descendants'
    TabOrder = 1
  end
  object edName: TEdit
    Left = 103
    Top = 43
    Width = 298
    Height = 23
    Hint = 'The name of the components: a name, or a mask with * and ?'
    TabOrder = 2
  end
  object edProp: TEdit
    Left = 103
    Top = 74
    Width = 298
    Height = 23
    Hint =
      'A property set in the form file (Font.Name), or a mask; empty: an' +
      'y property'
    TabOrder = 3
  end
  object edValue: TEdit
    Left = 103
    Top = 105
    Width = 298
    Height = 23
    Hint = 'The text its value holds; empty: any value'
    TabOrder = 4
  end
  object gbOptions: TGroupBox
    Left = 12
    Top = 136
    Width = 191
    Height = 108
    Caption = 'Options'
    TabOrder = 5
    object chkCase: TCheckBox
      Left = 9
      Top = 18
      Width = 173
      Height = 19
      Caption = 'Match c&ase'
      TabOrder = 0
    end
    object chkWholeValue: TCheckBox
      Left = 9
      Top = 39
      Width = 173
      Height = 19
      Caption = 'W&hole value'
      TabOrder = 1
    end
    object chkRegExp: TCheckBox
      Left = 9
      Top = 60
      Width = 173
      Height = 19
      Caption = 'Regular e&xpression'
      TabOrder = 2
    end
    object chkRecurse: TCheckBox
      Left = 9
      Top = 81
      Width = 173
      Height = 19
      Caption = 'Include &subfolders'
      TabOrder = 3
    end
  end
  object gbWhere: TGroupBox
    Left = 210
    Top = 136
    Width = 191
    Height = 108
    Caption = 'Where'
    TabOrder = 6
    object rbProject: TRadioButton
      Left = 9
      Top = 18
      Width = 173
      Height = 19
      Caption = 'Active pro&ject'#39's forms'
      Checked = True
      TabOrder = 0
      TabStop = True
    end
    object rbGroup: TRadioButton
      Left = 9
      Top = 39
      Width = 173
      Height = 19
      Caption = 'Project &group'#39's forms'
      TabOrder = 1
    end
    object rbOpenForms: TRadioButton
      Left = 9
      Top = 60
      Width = 173
      Height = 19
      Caption = 'Open &forms'
      TabOrder = 2
    end
    object rbFolder: TRadioButton
      Left = 9
      Top = 81
      Width = 173
      Height = 19
      Caption = 'Forms in a fo&lder'
      TabOrder = 3
    end
  end
  object edFolder: TEdit
    Left = 103
    Top = 252
    Width = 298
    Height = 23
    TabOrder = 7
  end
  object cbAction: TComboBox
    Left = 103
    Top = 283
    Width = 298
    Height = 23
    Style = csDropDownList
    ItemHeight = 15
    TabOrder = 8
    OnChange = cbActionChange
    Items.Strings = (
      'Set a property'#39's value'
      'Remove a property'
      'Replace the class'
      'Rename the components')
  end
  object edTarget: TEdit
    Left = 103
    Top = 314
    Width = 298
    Height = 23
    TabOrder = 9
  end
  object edNewValue: TEdit
    Left = 103
    Top = 345
    Width = 298
    Height = 23
    Hint = 'As the Object Inspector takes it: a string without quotes'
    TabOrder = 10
  end
  object pnlFooter: TPanel
    Left = 0
    Top = 380
    Width = 413
    Height = 51
    BevelOuter = bvNone
    Color = clBtnFace
    TabOrder = 11
    object lnFooter: TShape
      Left = 0
      Top = 0
      Width = 413
      Height = 1
      Brush.Color = cl3DLight
      Pen.Color = cl3DLight
    end
    object btnOK: TButton
      Left = 121
      Top = 13
      Width = 88
      Height = 26
      Caption = 'OK'
      Default = True
      TabOrder = 0
      OnClick = btnOKClick
    end
    object btnCancel: TButton
      Left = 217
      Top = 13
      Width = 88
      Height = 26
      Cancel = True
      Caption = 'Cancel'
      ModalResult = 2
      TabOrder = 1
    end
    object btnHelp: TButton
      Left = 313
      Top = 13
      Width = 88
      Height = 26
      Caption = 'Help'
      TabOrder = 2
    end
  end
end
