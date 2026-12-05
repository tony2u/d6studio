object NewTestDlg: TNewTestDlg
  Left = 200
  Top = 120
  ActiveControl = cbUnit
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'New Test Case'
  ClientHeight = 410
  ClientWidth = 400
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
  OnDestroy = FormDestroy
  object lblUnit: TLabel
    Left = 12
    Top = 12
    Width = 72
    Height = 15
    Caption = '&Unit to test:'
    FocusControl = cbUnit
  end
  object lblClass: TLabel
    Left = 12
    Top = 67
    Width = 30
    Height = 15
    Caption = '&Class:'
    FocusControl = cbClass
  end
  object lblMethods: TLabel
    Left = 12
    Top = 122
    Width = 97
    Height = 15
    Caption = '&Methods to test:'
    FocusControl = lbMethods
  end
  object lblName: TLabel
    Left = 12
    Top = 304
    Width = 55
    Height = 15
    Caption = '&Test unit:'
    FocusControl = edName
  end
  object cbUnit: TComboBox
    Left = 12
    Top = 32
    Width = 376
    Height = 23
    Style = csDropDownList
    ItemHeight = 15
    TabOrder = 0
    OnChange = cbUnitChange
  end
  object cbClass: TComboBox
    Left = 12
    Top = 87
    Width = 376
    Height = 23
    Style = csDropDownList
    ItemHeight = 15
    TabOrder = 1
    OnChange = cbClassChange
  end
  object lbMethods: TCheckListBox
    Left = 12
    Top = 142
    Width = 376
    Height = 150
    ItemHeight = 15
    TabOrder = 2
  end
  object edName: TEdit
    Left = 12
    Top = 324
    Width = 376
    Height = 23
    TabOrder = 3
  end
  object pnlFooter: TPanel
    Left = 0
    Top = 359
    Width = 400
    Height = 51
    BevelOuter = bvNone
    Color = clBtnFace
    TabOrder = 4
    object lnFooter: TShape
      Left = 0
      Top = 0
      Width = 400
      Height = 1
      Brush.Color = cl3DLight
      Pen.Color = cl3DLight
    end
    object btnOK: TButton
      Left = 108
      Top = 13
      Width = 88
      Height = 26
      Caption = 'OK'
      Default = True
      TabOrder = 0
      OnClick = btnOKClick
    end
    object btnCancel: TButton
      Left = 204
      Top = 13
      Width = 88
      Height = 26
      Cancel = True
      Caption = 'Cancel'
      ModalResult = 2
      TabOrder = 1
    end
    object btnHelp: TButton
      Left = 300
      Top = 13
      Width = 88
      Height = 26
      Caption = '&Help'
      TabOrder = 2
    end
  end
end
