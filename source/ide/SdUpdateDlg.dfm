object UpdateDlg: TUpdateDlg
  Left = 200
  Top = 120
  ActiveControl = btnUpdate
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Update D6 Studio'
  ClientHeight = 560
  ClientWidth = 720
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
  OnCloseQuery = FormCloseQuery
  OnCreate = FormCreate
  object lblStatus: TLabel
    Left = 12
    Top = 461
    Width = 696
    Height = 15
    AutoSize = False
    Enabled = False
  end
  object pnlNotes: TPanel
    Left = 12
    Top = 12
    Width = 696
    Height = 437
    BevelOuter = bvNone
    ParentColor = True
    TabOrder = 0
    object shNotes: TShape
      Left = 0
      Top = 0
      Width = 696
      Height = 437
      Align = alClient
      Brush.Style = bsClear
      Pen.Color = clBtnShadow
    end
  end
  object pbDownload: TProgressBar
    Left = 12
    Top = 481
    Width = 696
    Height = 16
    Enabled = False
    TabOrder = 1
  end
  object pnlFooter: TPanel
    Left = 0
    Top = 509
    Width = 720
    Height = 51
    BevelOuter = bvNone
    Color = clBtnFace
    TabOrder = 2
    object lnFooter: TShape
      Left = 0
      Top = 0
      Width = 720
      Height = 1
      Brush.Color = clBtnShadow
      Pen.Color = clBtnShadow
    end
    object btnReleasePage: TButton
      Left = 12
      Top = 13
      Width = 112
      Height = 26
      Hint = 'Open the release'#39's page on GitHub in the browser'
      Caption = '&Release Page'
      TabOrder = 0
      OnClick = btnReleasePageClick
    end
    object btnUpdate: TButton
      Left = 524
      Top = 13
      Width = 88
      Height = 26
      Caption = '&Update'
      Default = True
      TabOrder = 1
      OnClick = btnUpdateClick
    end
    object btnClose: TButton
      Left = 620
      Top = 13
      Width = 88
      Height = 26
      Cancel = True
      Caption = 'Close'
      TabOrder = 2
      OnClick = btnCloseClick
    end
  end
  object tmProgress: TTimer
    Enabled = False
    Interval = 100
    OnTimer = tmProgressTimer
    Left = 656
    Top = 455
  end
end