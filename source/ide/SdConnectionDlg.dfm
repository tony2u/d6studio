object ConnectionDlg: TConnectionDlg
  Left = 200
  Top = 120
  ActiveControl = edName
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'New Connection'
  ClientHeight = 477
  ClientWidth = 480
  Color = clWindow
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  KeyPreview = True
  OldCreateOrder = False
  Position = poOwnerFormCenter
  PixelsPerInch = 96
  TextHeight = 15
  OnCreate = FormCreate
  object lblName: TLabel
    Left = 12
    Top = 15
    Width = 36
    Height = 15
    Caption = '&Name:'
    FocusControl = edName
  end
  object edName: TEdit
    Left = 128
    Top = 12
    Width = 340
    Height = 23
    TabOrder = 0
  end
  object lblKind: TLabel
    Left = 12
    Top = 46
    Width = 36
    Height = 15
    Caption = '&Kind:'
    FocusControl = cbKind
  end
  object cbKind: TComboBox
    Left = 128
    Top = 43
    Width = 340
    Height = 23
    Style = csDropDownList
    ItemHeight = 15
    TabOrder = 1
    OnChange = cbKindChange
  end
  object lblConnStr: TLabel
    Left = 12
    Top = 79
    Width = 114
    Height = 15
    Caption = '&Connection string:'
    FocusControl = edConnStr
  end
  object edConnStr: TEdit
    Left = 128
    Top = 76
    Width = 245
    Height = 23
    TabOrder = 2
  end
  object btnBuild: TButton
    Left = 380
    Top = 74
    Width = 88
    Height = 26
    Caption = '&Build...'
    TabOrder = 3
    OnClick = btnBuildClick
  end
  object lblDbxConn: TLabel
    Left = 12
    Top = 111
    Width = 72
    Height = 15
    Caption = 'C&onnection:'
    FocusControl = cbDbxConn
  end
  object cbDbxConn: TComboBox
    Left = 128
    Top = 108
    Width = 340
    Height = 23
    Style = csDropDownList
    ItemHeight = 15
    TabOrder = 4
    OnChange = cbDbxConnChange
  end
  object lblDbxDriver: TLabel
    Left = 12
    Top = 142
    Width = 48
    Height = 15
    Caption = '&Driver:'
    FocusControl = cbDbxDriver
  end
  object cbDbxDriver: TComboBox
    Left = 128
    Top = 139
    Width = 340
    Height = 23
    Style = csDropDownList
    ItemHeight = 15
    TabOrder = 5
    OnChange = cbDbxDriverChange
  end
  object lblDatabase: TLabel
    Left = 12
    Top = 175
    Width = 60
    Height = 15
    Caption = 'D&atabase:'
    FocusControl = edDatabase
  end
  object edDatabase: TEdit
    Left = 128
    Top = 172
    Width = 245
    Height = 23
    TabOrder = 6
  end
  object btnBrowse: TButton
    Left = 380
    Top = 170
    Width = 88
    Height = 26
    Caption = 'B&rowse...'
    TabOrder = 7
    OnClick = btnBrowseClick
  end
  object lblAlias: TLabel
    Left = 12
    Top = 207
    Width = 42
    Height = 15
    Caption = 'A&lias:'
    FocusControl = cbAlias
  end
  object cbAlias: TComboBox
    Left = 128
    Top = 204
    Width = 340
    Height = 23
    ItemHeight = 15
    TabOrder = 8
  end
  object lblParams: TLabel
    Left = 12
    Top = 238
    Width = 72
    Height = 15
    Caption = '&Parameters:'
    FocusControl = mmParams
  end
  object mmParams: TMemo
    Left = 128
    Top = 235
    Width = 340
    Height = 92
    ScrollBars = ssVertical
    WordWrap = False
    TabOrder = 9
  end
  object lblUser: TLabel
    Left = 12
    Top = 338
    Width = 66
    Height = 15
    Caption = '&User name:'
    FocusControl = edUser
  end
  object edUser: TEdit
    Left = 128
    Top = 335
    Width = 340
    Height = 23
    TabOrder = 10
  end
  object lblPassword: TLabel
    Left = 12
    Top = 369
    Width = 60
    Height = 15
    Caption = 'Pass&word:'
    FocusControl = edPassword
  end
  object edPassword: TEdit
    Left = 128
    Top = 366
    Width = 340
    Height = 23
    PasswordChar = '*'
    TabOrder = 11
  end
  object cbSavePassword: TCheckBox
    Left = 128
    Top = 395
    Width = 340
    Height = 19
    Caption = '&Save the password'
    TabOrder = 12
  end
  object pnlFooter: TPanel
    Left = 0
    Top = 426
    Width = 480
    Height = 51
    BevelOuter = bvNone
    Color = clBtnFace
    TabOrder = 13
    object lnFooter: TShape
      Left = 0
      Top = 0
      Width = 480
      Height = 1
      Brush.Color = cl3DLight
      Pen.Color = cl3DLight
    end
    object btnTest: TButton
      Left = 12
      Top = 13
      Width = 112
      Height = 26
      Caption = '&Test Connection'
      TabOrder = 0
      OnClick = btnTestClick
    end
    object btnOK: TButton
      Left = 188
      Top = 13
      Width = 88
      Height = 26
      Caption = 'OK'
      Default = True
      TabOrder = 1
      OnClick = btnOKClick
    end
    object btnCancel: TButton
      Left = 284
      Top = 13
      Width = 88
      Height = 26
      Cancel = True
      Caption = 'Cancel'
      ModalResult = 2
      TabOrder = 2
    end
    object btnHelp: TButton
      Left = 380
      Top = 13
      Width = 88
      Height = 26
      Caption = '&Help'
      TabOrder = 3
    end
  end
end
