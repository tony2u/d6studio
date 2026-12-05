object ImportDelphiDlg: TImportDelphiDlg
  Left = 200
  Top = 120
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Import Delphi 6 Settings'
  ClientHeight = 531
  ClientWidth = 560
  Color = clWindow
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  OldCreateOrder = False
  Position = poOwnerFormCenter
  PixelsPerInch = 96
  TextHeight = 15
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  object lblNote: TLabel
    Left = 12
    Top = 438
    Width = 536
    Height = 30
    AutoSize = False
    Caption =
      'Delphi 6'#39's values replace D6 Studio'#39's; tools and history lists a' +
      're merged. Packages, experts, library, palette and templates are ' +
      'shared with Delphi 6.'
    WordWrap = True
  end
  object gbParts: TGroupBox
    Left = 12
    Top = 12
    Width = 536
    Height = 414
    Caption = 'Import'
    TabOrder = 0
    object tvParts: TTreeView
      Left = 9
      Top = 20
      Width = 518
      Height = 384
      Anchors = [akLeft, akTop, akRight, akBottom]
      HideSelection = False
      ReadOnly = True
      StateImages = Checks
      TabOrder = 0
      OnKeyDown = tvPartsKeyDown
      OnKeyPress = tvPartsKeyPress
      OnMouseDown = tvPartsMouseDown
    end
  end
  object mmReport: TMemo
    Left = 12
    Top = 274
    Width = 536
    Height = 152
    ReadOnly = True
    ScrollBars = ssBoth
    TabOrder = 1
    Visible = False
    WordWrap = False
  end
  object Checks: TImageList
    Width = 20
    Left = 12
    Top = 476
  end
  object pnlFooter: TPanel
    Left = 0
    Top = 480
    Width = 560
    Height = 51
    BevelOuter = bvNone
    Color = clBtnFace
    TabOrder = 2
    object lnFooter: TShape
      Left = 0
      Top = 0
      Width = 560
      Height = 1
      Brush.Color = cl3DLight
      Pen.Color = cl3DLight
    end
    object btnImport: TButton
      Left = 268
      Top = 13
      Width = 88
      Height = 26
      Caption = '&Import'
      Default = True
      TabOrder = 0
      OnClick = btnImportClick
    end
    object btnCancel: TButton
      Left = 364
      Top = 13
      Width = 88
      Height = 26
      Cancel = True
      Caption = 'Cancel'
      ModalResult = 2
      TabOrder = 1
    end
    object btnHelp: TButton
      Left = 460
      Top = 13
      Width = 88
      Height = 26
      Caption = '&Help'
      TabOrder = 2
    end
  end
end