object AttachDlg: TAttachDlg
  Left = 200
  Top = 120
  HorzScrollBar.Visible = False
  VertScrollBar.Visible = False
  ActiveControl = FilterEdit
  AutoScroll = False
  BorderIcons = [biSystemMenu]
  Caption = 'Attach to Process'
  ClientHeight = 470
  ClientWidth = 700
  Color = clWindow
  Constraints.MinHeight = 300
  Constraints.MinWidth = 560
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  OldCreateOrder = False
  Position = poOwnerFormCenter
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  DesignSize = (
    700
    470)
  PixelsPerInch = 96
  TextHeight = 15
  object xLabel1: TLabel
    Left = 12
    Top = 15
    Width = 57
    Height = 15
    Caption = '&Computer:'
    FocusControl = MachineName
  end
  object lblMachine: TLabel
    Left = 76
    Top = 42
    Width = 612
    Height = 15
    Anchors = [akLeft, akTop, akRight]
    AutoSize = False
    ShowAccelChar = False
  end
  object xLabel3: TLabel
    Left = 12
    Top = 72
    Width = 29
    Height = 15
    Caption = 'F&ilter:'
    FocusControl = FilterEdit
  end
  object MachineName: TComboBox
    Left = 76
    Top = 12
    Width = 516
    Height = 23
    Anchors = [akLeft, akTop, akRight]
    DropDownCount = 12
    ItemHeight = 15
    TabOrder = 0
    OnExit = MachineNameExit
    OnKeyPress = MachineNameKeyPress
    OnSelect = MachineNameSelect
  end
  object FindButton: TButton
    Left = 600
    Top = 11
    Width = 88
    Height = 26
    Action = aFind
    Anchors = [akTop, akRight]
    TabOrder = 1
  end
  object FilterEdit: TEdit
    Left = 76
    Top = 69
    Width = 612
    Height = 23
    Anchors = [akLeft, akTop, akRight]
    TabOrder = 2
    OnChange = FilterEditChange
    OnKeyDown = FilterEditKeyDown
  end
  object ProcessList: TListView
    Left = 12
    Top = 100
    Width = 676
    Height = 280
    Anchors = [akLeft, akTop, akRight, akBottom]
    Columns = <
      item
        Caption = 'Process'
        Width = 150
      end
      item
        Alignment = taRightJustify
        Caption = 'PID'
        Width = 60
      end
      item
        Caption = 'Title'
        Width = 180
      end
      item
        AutoSize = True
        Caption = 'Path'
      end>
    HideSelection = False
    ReadOnly = True
    RowSelect = True
    SmallImages = ProcessIcons
    TabOrder = 3
    ViewStyle = vsReport
    OnColumnClick = ProcessListColumnClick
    OnCompare = ProcessListCompare
    OnDblClick = ProcessListDblClick
  end
  object cbShowSystemProcs: TCheckBox
    Left = 12
    Top = 388
    Width = 187
    Height = 19
    Anchors = [akLeft, akBottom]
    Caption = '&Show System Processes'
    TabOrder = 4
    OnClick = cbShowSystemProcsClick
  end
  object pnlFooter: TPanel
    Left = 0
    Top = 419
    Width = 700
    Height = 51
    Anchors = [akLeft, akRight, akBottom]
    BevelOuter = bvNone
    TabOrder = 5
    DesignSize = (
      700
      51)
    object lnFooter: TShape
      Left = 0
      Top = 0
      Width = 700
      Height = 1
      Anchors = [akLeft, akTop, akRight]
      Brush.Color = clBtnShadow
      Pen.Color = clBtnShadow
    end
    object RefreshButton: TButton
      Left = 12
      Top = 13
      Width = 88
      Height = 26
      Action = aRefresh
      TabOrder = 0
    end
    object AttachButton: TButton
      Left = 408
      Top = 13
      Width = 88
      Height = 26
      Action = aAttach
      Anchors = [akTop, akRight]
      Default = True
      TabOrder = 1
    end
    object CancelButton: TButton
      Left = 504
      Top = 13
      Width = 88
      Height = 26
      Anchors = [akTop, akRight]
      Cancel = True
      Caption = 'Cancel'
      ModalResult = 2
      TabOrder = 2
    end
    object HelpButton: TButton
      Left = 600
      Top = 13
      Width = 88
      Height = 26
      Action = aHelp
      Anchors = [akTop, akRight]
      TabOrder = 3
    end
  end
  object Actions: TActionList
    Left = 24
    Top = 132
    object aRefresh: TAction
      Caption = 'Re&fresh'
      OnExecute = aRefreshExecute
    end
    object aAttach: TAction
      Caption = '&Attach'
      OnExecute = aAttachExecute
      OnUpdate = aAttachUpdate
    end
    object aFind: TAction
      Caption = 'Fi&nd...'
      Hint = 
        'Finds the computers of the network that run D6 Studio Remote Deb' +
        'ugger'
      OnExecute = aFindExecute
    end
    object aHelp: TAction
      Caption = '&Help'
      OnExecute = aHelpExecute
    end
  end
  object ProcessIcons: TImageList
    Left = 64
    Top = 132
  end
  object FindMenu: TPopupMenu
    AutoHotkeys = maManual
    Left = 104
    Top = 132
  end
end
