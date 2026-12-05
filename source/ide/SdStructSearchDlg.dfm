object StructSearchDlg: TStructSearchDlg
  Left = 200
  Top = 120
  ActiveControl = memPattern
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Structural Search'
  ClientHeight = 437
  ClientWidth = 509
  Color = clWindow
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  KeyPreview = True
  OldCreateOrder = False
  Position = poOwnerFormCenter
  ShowHint = True
  PixelsPerInch = 96
  TextHeight = 15
  OnCreate = FormCreate
  object lblPattern: TLabel
    Left = 12
    Top = 15
    Width = 44
    Height = 15
    Caption = '&Pattern:'
    FocusControl = memPattern
  end
  object lblReplace: TLabel
    Left = 12
    Top = 92
    Width = 72
    Height = 15
    Caption = 'Re&place with:'
    FocusControl = memReplace
  end
  object lblName: TLabel
    Left = 12
    Top = 169
    Width = 35
    Height = 15
    Caption = '&Name:'
    FocusControl = cbName
  end
  object lblMessage: TLabel
    Left = 12
    Top = 228
    Width = 49
    Height = 15
    Caption = '&Message:'
    FocusControl = edMessage
  end
  object lblFolder: TLabel
    Left = 12
    Top = 354
    Width = 36
    Height = 15
    Caption = 'Fold&er:'
    FocusControl = edFolder
  end
  object memPattern: TMemo
    Left = 103
    Top = 12
    Width = 394
    Height = 69
    Hint =
      'Code with placeholders: $X$ an expression, $X:ident$ a name, $X:s' +
      'tmt$ a statement, $X:stmts$ statements; $$ is a $'
    ScrollBars = ssVertical
    TabOrder = 0
    WordWrap = False
  end
  object memReplace: TMemo
    Left = 103
    Top = 89
    Width = 394
    Height = 69
    Hint = 'What replaces each match: code with the pattern'#39's placeholders'
    ScrollBars = ssVertical
    TabOrder = 1
    WordWrap = False
  end
  object cbName: TComboBox
    Left = 103
    Top = 166
    Width = 394
    Height = 23
    Hint = 'A saved pattern: choose one, or type a name and Save'
    ItemHeight = 15
    TabOrder = 2
    OnSelect = cbNameSelect
  end
  object btnSave: TButton
    Left = 102
    Top = 194
    Width = 88
    Height = 26
    Hint = 'Save the pattern under the name'
    Caption = '&Save'
    TabOrder = 3
    OnClick = btnSaveClick
  end
  object btnDelete: TButton
    Left = 198
    Top = 194
    Width = 88
    Height = 26
    Hint = 'Delete the saved pattern of the name'
    Caption = '&Delete'
    TabOrder = 4
    OnClick = btnDeleteClick
  end
  object btnImport: TButton
    Left = 294
    Top = 194
    Width = 88
    Height = 26
    Hint = 'Add the patterns of .d6patterns files'
    Caption = '&Import...'
    TabOrder = 5
    OnClick = btnImportClick
  end
  object btnExport: TButton
    Left = 390
    Top = 194
    Width = 88
    Height = 26
    Hint = 'Write the saved patterns into a .d6patterns file'
    Caption = 'E&xport...'
    TabOrder = 6
    OnClick = btnExportClick
  end
  object edMessage: TEdit
    Left = 103
    Top = 225
    Width = 394
    Height = 23
    Hint =
      'What the pattern'#39's warning says when it is a code inspection (E' +
      'ditor Options | Inspections)'
    TabOrder = 7
  end
  object gbWhere: TGroupBox
    Left = 12
    Top = 256
    Width = 485
    Height = 87
    Caption = 'Where'
    TabOrder = 8
    object rbProject: TRadioButton
      Left = 9
      Top = 18
      Width = 230
      Height = 19
      Caption = 'Active pro&ject'#39's units'
      Checked = True
      TabOrder = 0
      TabStop = True
    end
    object rbGroup: TRadioButton
      Left = 9
      Top = 39
      Width = 230
      Height = 19
      Caption = 'Project &group'#39's units'
      TabOrder = 1
    end
    object rbOpenFiles: TRadioButton
      Left = 9
      Top = 60
      Width = 230
      Height = 19
      Caption = 'Open &files'
      TabOrder = 2
    end
    object rbFolder: TRadioButton
      Left = 247
      Top = 18
      Width = 229
      Height = 19
      Caption = 'Units in a fo&lder'
      TabOrder = 3
    end
    object chkRecurse: TCheckBox
      Left = 247
      Top = 39
      Width = 229
      Height = 19
      Caption = 'Include s&ubfolders'
      TabOrder = 4
    end
  end
  object edFolder: TEdit
    Left = 103
    Top = 351
    Width = 394
    Height = 23
    TabOrder = 9
  end
  object pnlFooter: TPanel
    Left = 0
    Top = 386
    Width = 509
    Height = 51
    BevelOuter = bvNone
    Color = clBtnFace
    TabOrder = 10
    object lnFooter: TShape
      Left = 0
      Top = 0
      Width = 509
      Height = 1
      Brush.Color = cl3DLight
      Pen.Color = cl3DLight
    end
    object btnOK: TButton
      Left = 217
      Top = 13
      Width = 88
      Height = 26
      Caption = 'OK'
      Default = True
      TabOrder = 0
      OnClick = btnOKClick
    end
    object btnCancel: TButton
      Left = 313
      Top = 13
      Width = 88
      Height = 26
      Cancel = True
      Caption = 'Cancel'
      ModalResult = 2
      TabOrder = 1
    end
    object btnHelp: TButton
      Left = 409
      Top = 13
      Width = 88
      Height = 26
      Caption = '&Help'
      TabOrder = 2
    end
  end
end
