object RemoteDebuggerForm: TRemoteDebuggerForm
  Left = 300
  Top = 200
  BorderIcons = [biSystemMenu, biMinimize]
  BorderStyle = bsSingle
  Caption = 'D6 Studio Remote Debugger'
  ClientHeight = 452
  ClientWidth = 480
  Color = clWindow
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  OldCreateOrder = False
  Position = poScreenCenter
  OnCloseQuery = FormCloseQuery
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  PixelsPerInch = 96
  TextHeight = 15
  object lblAddress: TLabel
    Left = 12
    Top = 15
    Width = 54
    Height = 15
    Caption = '&Listen on:'
    FocusControl = cbAddress
  end
  object lblPort: TLabel
    Left = 318
    Top = 15
    Width = 25
    Height = 15
    Caption = '&Port:'
    FocusControl = edPort
  end
  object lblTrust: TLabel
    Left = 12
    Top = 78
    Width = 456
    Height = 30
    AutoSize = False
    Caption =
      'Whoever reaches this port can debug programs on this machine with' +
      ' this program'#39's rights, as with Delphi 7'#39's Remote Debug Server: u' +
      'se it on a network you trust.'
    WordWrap = True
  end
  object lblState: TLabel
    Left = 12
    Top = 118
    Width = 456
    Height = 15
    AutoSize = False
    Caption = 'Not listening'
  end
  object lblAdmin: TLabel
    Left = 12
    Top = 138
    Width = 456
    Height = 15
    AutoSize = False
    Caption = 'Not running as administrator: programs that run elevated cannot be debugged.'
    Visible = False
  end
  object lblLog: TLabel
    Left = 12
    Top = 166
    Width = 23
    Height = 15
    Caption = 'L&og:'
    FocusControl = lbLog
  end
  object cbAddress: TComboBox
    Left = 96
    Top = 12
    Width = 210
    Height = 23
    Style = csDropDownList
    ItemHeight = 15
    TabOrder = 0
  end
  object edPort: TEdit
    Left = 356
    Top = 12
    Width = 112
    Height = 23
    TabOrder = 1
  end
  object cbAutoStart: TCheckBox
    Left = 96
    Top = 47
    Width = 372
    Height = 17
    Caption = 'Start with &Windows (in the notification area)'
    TabOrder = 2
    OnClick = cbAutoStartClick
  end
  object lbLog: TListBox
    Left = 12
    Top = 184
    Width = 456
    Height = 205
    ItemHeight = 15
    TabOrder = 3
  end
  object pnlFooter: TPanel
    Left = 0
    Top = 401
    Width = 480
    Height = 51
    BevelOuter = bvNone
    Color = clBtnFace
    TabOrder = 4
    object lnFooter: TShape
      Left = 0
      Top = 0
      Width = 480
      Height = 1
      Pen.Color = clBtnShadow
    end
    object btnApply: TButton
      Left = 12
      Top = 13
      Width = 88
      Height = 26
      Caption = '&Apply'
      TabOrder = 0
      OnClick = btnApplyClick
    end
    object btnHide: TButton
      Left = 284
      Top = 13
      Width = 88
      Height = 26
      Caption = '&Hide'
      TabOrder = 1
      OnClick = btnHideClick
    end
    object btnExit: TButton
      Left = 380
      Top = 13
      Width = 88
      Height = 26
      Caption = 'E&xit'
      TabOrder = 2
      OnClick = btnExitClick
    end
  end
  object TrayMenu: TPopupMenu
    Left = 420
    Top = 220
    object miShow: TMenuItem
      Caption = '&Show'
      Default = True
      OnClick = miShowClick
    end
    object miExit: TMenuItem
      Caption = 'E&xit'
      OnClick = btnExitClick
    end
  end
end
