inherited ProjectManagerView: TProjectManagerView
  Left = 0
  Top = 0
  BorderStyle = bsNone
  Caption = 'Project Manager'
  ClientHeight = 200
  ClientWidth = 232
  Color = clBtnFace
  DefaultMonitor = dmDesktop
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  OldCreateOrder = False
  PixelsPerInch = 96
  TextHeight = 15
  object Bar: TToolBar
    Left = 0
    Top = 0
    Width = 232
    Height = 24
    Caption = 'Project Manager'
    EdgeBorders = []
    Flat = True
    List = True
    ParentShowHint = False
    ShowHint = True
    TabOrder = 0
    Wrapable = False
    Transparent = False
    object tbPMNew: TToolButton
      Left = 0
      Top = 0
      Caption = 'New'
    end
    object tbPMRemove: TToolButton
      Left = 23
      Top = 0
      Action = aRemoveProject
      Caption = 'Remove'
    end
    object tbPMSep1: TToolButton
      Left = 46
      Top = 0
      Width = 8
      Style = tbsSeparator
    end
    object tbPMActivate: TToolButton
      Left = 54
      Top = 0
      Action = aActivateProject
      Caption = 'Activate'
    end
  end
  object Tree: TTreeView
    Left = 0
    Top = 24
    Width = 232
    Height = 176
    Align = alClient
    HideSelection = False
    Indent = 19
    PopupMenu = ProjPopup
    ReadOnly = True
    TabOrder = 1
    OnChange = TreeChange
    OnCustomDrawItem = TreeCustomDrawItem
    OnDblClick = TreeDblClick
    OnKeyDown = TreeKeyDown
  end
  object Actions: TActionList
    Left = 24
    Top = 24
    object aSaveGroup: TAction
      Category = 'Project'
      Caption = '&Save Project Group'
      Hint = 'Save the project group'
      OnExecute = CommandExecute
    end
    object aSaveGroupAs: TAction
      Category = 'Project'
      Caption = 'Save Project Group &As...'
      Hint = 'Save the project group under another name'
      OnExecute = CommandExecute
    end
    object aActivateProject: TAction
      Category = 'Project'
      Caption = 'Ac&tivate'
      Hint = 'Make the selected project the active one'
      ImageIndex = 40
      OnExecute = CommandExecute
    end
    object aRemoveProject: TAction
      Category = 'Project'
      Caption = '&Remove Project'
      Hint = 'Take the selected project out of the group'
      ImageIndex = 12
      OnExecute = CommandExecute
    end
    object aPMSave: TAction
      Category = 'Project'
      Caption = '&Save'
      Hint = 'Save the selected project'
      ImageIndex = 2
      OnExecute = CommandExecute
    end
    object aPMOptions: TAction
      Category = 'Project'
      Caption = '&Options...'
      Hint = 'Options of the selected project'
      ImageIndex = 16
      OnExecute = CommandExecute
    end
    object aPMCompile: TAction
      Category = 'Project'
      Caption = '&Compile'
      Hint = 'Compile the selected project'
      ImageIndex = 33
      OnExecute = CommandExecute
    end
    object aPMBuild: TAction
      Category = 'Project'
      Caption = '&Build'
      Hint = 'Build the selected project'
      ImageIndex = 34
      OnExecute = CommandExecute
    end
    object aPMBuildConfigs: TAction
      Category = 'Project'
      Caption = 'Configuration &Manager...'
      Hint = 'The build configurations of the selected project'
      ImageIndex = 313
      OnExecute = CommandExecute
    end
    object aPMBuildAllConfigs: TAction
      Category = 'Project'
      Caption = 'Buil&d All Configurations'
      Hint = 'Build the selected project in each of its build configurations'
      ImageIndex = 127
      OnExecute = CommandExecute
    end
    object aPMViewSource: TAction
      Category = 'Project'
      Caption = '&View Source'
      Hint = 'View the source of the selected project'
      ImageIndex = 122
      OnExecute = CommandExecute
    end
    object aPMPackageEditor: TAction
      Category = 'Project'
      Caption = 'Pac&kage Editor'
      Hint = 'Show the package editor of the selected package'
      ImageIndex = 146
      OnExecute = CommandExecute
    end
    object aPMInstall: TAction
      Category = 'Project'
      Caption = '&Install'
      Hint = 'Compile the selected package and install its components'
      ImageIndex = 146
      OnExecute = CommandExecute
    end
    object aPMUninstall: TAction
      Category = 'Project'
      Caption = 'U&ninstall'
      Hint = 'Remove the components of the selected package'
      OnExecute = CommandExecute
    end
    object aPMOpenFile: TAction
      Category = 'Project'
      Caption = '&Open'
      Hint = 'Open the selected file'
      ImageIndex = 1
      OnExecute = CommandExecute
    end
    object aPMRemoveFile: TAction
      Category = 'Project'
      Caption = '&Remove From Project'
      Hint = 'Take the selected file out of its project'
      ImageIndex = 6
      OnExecute = CommandExecute
    end
    object aPMSaveFile: TAction
      Category = 'Project'
      Caption = '&Save'
      Hint = 'Save the selected file'
      ImageIndex = 2
      OnExecute = CommandExecute
    end
    object aPMSaveFileAs: TAction
      Category = 'Project'
      Caption = 'Save &As...'
      Hint = 'Save the selected unit under another name'
      ImageIndex = 82
      OnExecute = CommandExecute
    end
    object aPMStatusBar: TAction
      Category = 'Project'
      Caption = 'Stat&us Bar'
      Hint = 'Show the status bar of the Project Manager'
      OnExecute = StatusBarExecute
    end
  end
  object ProjPopup: TPopupMenu
    OnPopup = MenuPopup
    Left = 72
    Top = 24
    object pmProjU1: TMenuItem
      Action = aPMOpenFile
    end
    object pmProjU2: TMenuItem
      Action = aPMRemoveFile
    end
    object pmProjU3: TMenuItem
      Action = aPMSaveFile
    end
    object pmProjU4: TMenuItem
      Action = aPMSaveFileAs
    end
    object pmProjU5: TMenuItem
      Caption = '-'
    end
    object pmProjG1: TMenuItem
    end
    object pmProjG2: TMenuItem
    end
    object pmProjG3: TMenuItem
      Action = aSaveGroup
    end
    object pmProjG4: TMenuItem
      Action = aSaveGroupAs
    end
    object pmProjG9: TMenuItem
      Caption = '-'
    end
    object pmProjG10: TMenuItem
    end
    object pmProjG11: TMenuItem
    end
    object pmProjG5: TMenuItem
      Caption = '-'
    end
    object pmProjP1: TMenuItem
      Action = aPMSave
    end
    object pmProjP2: TMenuItem
      Action = aPMOptions
    end
    object pmProjConfigSep: TMenuItem
      Caption = '-'
    end
    object pmProjConfigs: TMenuItem
      Caption = 'Build Confi&guration'
      ImageIndex = 313
    end
    object pmProjConfigManager: TMenuItem
      Action = aPMBuildConfigs
    end
    object pmProjP3: TMenuItem
      Caption = '-'
    end
    object pmProjG6: TMenuItem
      Action = aActivateProject
    end
    object pmProjP4: TMenuItem
      Action = aPMCompile
    end
    object pmProjP5: TMenuItem
      Action = aPMBuild
    end
    object pmProjBuildAllConfigs: TMenuItem
      Action = aPMBuildAllConfigs
    end
    object pmProjP6: TMenuItem
      Action = aPMViewSource
    end
    object pmProjP7: TMenuItem
      Action = aPMPackageEditor
    end
    object pmProjInstall: TMenuItem
      Action = aPMInstall
    end
    object pmProjUninstall: TMenuItem
      Action = aPMUninstall
    end
    object pmProjG7: TMenuItem
      Action = aRemoveProject
    end
    object pmProjG8: TMenuItem
      Caption = '-'
    end
    object pmProj1: TMenuItem
      Action = aPMStatusBar
    end
  end
end