object GitSettingsDialog: TGitSettingsDialog
  Left = 380
  Top = 240
  BorderStyle = bsDialog
  Caption = 'Git Settings'
  ClientHeight = 214
  ClientWidth = 472
  Color = clWindow
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  OldCreateOrder = False
  Position = poMainFormCenter
  PixelsPerInch = 96
  TextHeight = 15
  object GitGroup: TGroupBox
    Left = 12
    Top = 12
    Width = 448
    Height = 88
    Caption = 'Git'
    TabOrder = 0
    object PathLabel: TLabel
      Left = 9
      Top = 23
      Width = 41
      Height = 15
      Caption = '&git.exe:'
      FocusControl = PathEdit
    end
    object PathEdit: TEdit
      Left = 93
      Top = 20
      Width = 251
      Height = 23
      TabOrder = 0
      OnExit = PathEditExit
    end
    object BrowseButton: TButton
      Left = 351
      Top = 19
      Width = 88
      Height = 26
      Caption = '&Browse...'
      TabOrder = 1
      OnClick = BrowseButtonClick
    end
    object FoundLabel: TLabel
      Left = 93
      Top = 48
      Width = 346
      Height = 30
      AutoSize = False
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clGrayText
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      WordWrap = True
    end
  end
  object RefreshGroup: TGroupBox
    Left = 12
    Top = 106
    Width = 448
    Height = 45
    Caption = 'Refresh'
    TabOrder = 1
    object AutoRefreshBox: TCheckBox
      Left = 9
      Top = 18
      Width = 430
      Height = 19
      Caption = '&Read the status again when files of the work tree change'
      TabOrder = 0
    end
  end
  object Footer: TPanel
    Left = 0
    Top = 163
    Width = 472
    Height = 51
    Align = alBottom
    BevelOuter = bvNone
    Color = clBtnFace
    TabOrder = 2
    object FooterLine: TShape
      Left = 0
      Top = 0
      Width = 472
      Height = 1
      Align = alTop
      Brush.Color = clBtnShadow
      Pen.Color = clBtnShadow
    end
    object OKButton: TButton
      Left = 276
      Top = 13
      Width = 88
      Height = 26
      Caption = 'OK'
      Default = True
      TabOrder = 0
      OnClick = OKButtonClick
    end
    object CancelButton: TButton
      Left = 372
      Top = 13
      Width = 88
      Height = 26
      Cancel = True
      Caption = 'Cancel'
      ModalResult = 2
      TabOrder = 1
    end
  end
  object OpenDialog: TOpenDialog
    DefaultExt = 'exe'
    Filter = 'git.exe|git.exe|Programs (*.exe)|*.exe'
    Options = [ofHideReadOnly, ofFileMustExist, ofEnableSizing]
    Title = 'git.exe'
    Left = 24
    Top = 168
  end
end
