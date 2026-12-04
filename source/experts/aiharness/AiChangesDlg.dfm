object AiChangesDialog: TAiChangesDialog
  Left = 360
  Top = 200
  BorderIcons = [biSystemMenu, biMaximize]
  Caption = 'Changes of This Chat'
  ClientHeight = 533
  ClientWidth = 760
  Color = clWindow
  Constraints.MinHeight = 360
  Constraints.MinWidth = 560
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  OldCreateOrder = False
  Position = poMainFormCenter
  PixelsPerInch = 96
  TextHeight = 15
  object ScopeLabel: TLabel
    Left = 12
    Top = 15
    Width = 32
    Height = 15
    Caption = '&Show:'
    FocusControl = ScopeBox
  end
  object NoteLabel: TLabel
    Left = 12
    Top = 455
    Width = 736
    Height = 15
    Anchors = [akLeft, akRight, akBottom]
    AutoSize = False
    Caption = 'The assistant has changed no file in this part of the chat.'
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clGrayText
    Font.Height = -12
    Font.Name = 'Segoe UI'
    Font.Style = []
    ParentFont = False
    ParentShowHint = False
    ShowHint = True
  end
  object ScopeBox: TComboBox
    Left = 52
    Top = 12
    Width = 696
    Height = 23
    Style = csDropDownList
    Anchors = [akLeft, akTop, akRight]
    ItemHeight = 15
    TabOrder = 0
    OnChange = ScopeBoxChange
  end
  object FileList: TListBox
    Left = 12
    Top = 47
    Width = 220
    Height = 400
    Anchors = [akLeft, akTop, akBottom]
    ItemHeight = 15
    TabOrder = 1
    OnClick = FileListClick
  end
  object DiffList: TListBox
    Left = 240
    Top = 47
    Width = 508
    Height = 400
    Style = lbOwnerDrawFixed
    Anchors = [akLeft, akTop, akRight, akBottom]
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -12
    Font.Name = 'Consolas'
    Font.Style = []
    ItemHeight = 17
    ParentFont = False
    TabOrder = 2
    OnDrawItem = DiffListDrawItem
  end
  object Footer: TPanel
    Left = 0
    Top = 482
    Width = 760
    Height = 51
    Align = alBottom
    BevelOuter = bvNone
    Color = clBtnFace
    TabOrder = 3
    object FooterLine: TShape
      Left = 0
      Top = 0
      Width = 760
      Height = 1
      Align = alTop
      Brush.Color = clBtnShadow
      Pen.Color = clBtnShadow
    end
    object RevertFileButton: TButton
      Left = 12
      Top = 13
      Width = 100
      Height = 26
      Caption = 'Revert &File'
      TabOrder = 0
      OnClick = RevertFileButtonClick
    end
    object RevertAllButton: TButton
      Left = 120
      Top = 13
      Width = 100
      Height = 26
      Caption = 'Revert &All'
      TabOrder = 1
      OnClick = RevertAllButtonClick
    end
    object CloseButton: TButton
      Left = 660
      Top = 13
      Width = 88
      Height = 26
      Anchors = [akRight, akBottom]
      Cancel = True
      Caption = 'Close'
      ModalResult = 2
      TabOrder = 2
    end
  end
end
