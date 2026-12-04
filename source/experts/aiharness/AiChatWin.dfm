object AiChatWindow: TAiChatWindow
  Left = 300
  Top = 160
  Width = 600
  Height = 560
  Caption = 'AI Assistant'
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  OldCreateOrder = False
  PixelsPerInch = 96
  TextHeight = 15
  object TopBar: TPanel
    Left = 0
    Top = 0
    Width = 592
    Height = 24
    Align = alTop
    BevelOuter = bvNone
    Color = clBtnFace
    TabOrder = 0
    OnResize = TopBarResize
    object MainBar: TToolBar
      Left = 0
      Top = 1
      Width = 254
      Height = 22
      Align = alNone
      AutoSize = True
      Color = clBtnFace
      DisabledImages = IconsDisabled
      EdgeBorders = []
      Flat = True
      Images = Icons
      ParentColor = False
      ParentShowHint = False
      ShowHint = True
      TabOrder = 0
      Wrapable = False
      object NewChatButton: TToolButton
        Left = 0
        Top = 0
        Action = aNewChat
      end
      object ChatsButton: TToolButton
        Left = 23
        Top = 0
        Action = aChats
      end
      object Sep1: TToolButton
        Left = 46
        Top = 0
        Width = 8
        Style = tbsSeparator
      end
      object StopButton: TToolButton
        Left = 54
        Top = 0
        Action = aStop
      end
      object ContinueButton: TToolButton
        Left = 77
        Top = 0
        Action = aContinue
      end
      object Sep2: TToolButton
        Left = 100
        Top = 0
        Width = 8
        Style = tbsSeparator
      end
      object AskModeButton: TToolButton
        Left = 108
        Top = 0
        Action = aAskMode
        Style = tbsCheck
      end
      object GoAheadButton: TToolButton
        Left = 131
        Top = 0
        Action = aGoAhead
      end
      object FixErrorsButton: TToolButton
        Left = 154
        Top = 0
        Action = aFixErrors
      end
      object Sep3: TToolButton
        Left = 177
        Top = 0
        Width = 8
        Style = tbsSeparator
      end
      object ChangesButton: TToolButton
        Left = 185
        Top = 0
        Action = aChanges
      end
      object CopyButton: TToolButton
        Left = 208
        Top = 0
        Action = aCopy
      end
      object SettingsButton: TToolButton
        Left = 231
        Top = 0
        Action = aSettings
      end
    end
    object ProviderLabel: TLabel
      Left = 440
      Top = 0
      Width = 146
      Height = 22
      Cursor = crHandPoint
      Hint = 'The provider and the model of the next message'
      AutoSize = False
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clGrayText
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      ParentShowHint = False
      ShowHint = True
      Layout = tlCenter
      OnClick = ProviderLabelClick
      OnMouseEnter = ProviderLabelMouseEnter
      OnMouseLeave = ProviderLabelMouseLeave
    end
  end
  object Body: TPanel
    Left = 0
    Top = 24
    Width = 592
    Height = 483
    Align = alClient
    BevelOuter = bvNone
    BorderStyle = bsSingle
    Color = clWindow
    Ctl3D = False
    ParentCtl3D = False
    TabOrder = 1
    object Splitter: TSplitter
      Left = 0
      Top = 386
      Width = 592
      Height = 4
      Cursor = crVSplit
      Align = alBottom
      MinSize = 40
    end
    object InputPanel: TPanel
      Left = 0
      Top = 390
      Width = 592
      Height = 90
      Align = alBottom
      BevelOuter = bvNone
      BorderWidth = 6
      Color = clWindow
      Ctl3D = False
      ParentCtl3D = False
      TabOrder = 1
      object Input: TMemo
        Left = 6
        Top = 6
        Width = 580
        Height = 76
        Align = alClient
        BorderStyle = bsNone
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clWindowText
        Font.Height = -13
        Font.Name = 'Consolas'
        Font.Style = []
        ParentFont = False
        TabOrder = 0
        OnChange = InputChange
    OnClick = InputClick
        OnKeyDown = InputKeyDown
        OnKeyPress = InputKeyPress
      end
    end
  end
  object StatusPanel: TPanel
    Left = 0
    Top = 505
    Width = 592
    Height = 21
    Align = alBottom
    BevelOuter = bvNone
    Color = clBtnFace
    TabOrder = 2
    DesignSize = (
      592
      21)
    object StatusLabel: TLabel
      Left = 4
      Top = 3
      Width = 508
      Height = 15
      Anchors = [akLeft, akTop, akRight]
      AutoSize = False
      Caption = 'Ready'
    end
    object ContextMeter: TPaintBox
      Left = 520
      Top = 8
      Width = 64
      Height = 6
      Anchors = [akTop, akRight]
      ParentShowHint = False
      ShowHint = True
      Visible = False
      OnPaint = ContextMeterPaint
    end
  end
  object Actions: TActionList
    Images = Icons
    Left = 24
    Top = 64
    object aSend: TAction
      Caption = '&Send'
      Hint = 'Send the message (Enter; Ctrl+Enter or Shift+Enter starts a new line)'
      ImageIndex = 4
      OnExecute = aSendExecute
      OnUpdate = aSendUpdate
    end
    object aStop: TAction
      Caption = 'Sto&p'
      Hint = 'Stop the assistant (Esc)'
      ImageIndex = 1
      OnExecute = aStopExecute
      OnUpdate = aStopUpdate
    end
    object aContinue: TAction
      Caption = '&Continue'
      Hint = 'Send the conversation again after an error, a stop or the tool-round limit'
      ImageIndex = 2
      OnExecute = aContinueExecute
      OnUpdate = aContinueUpdate
    end
    object aNewChat: TAction
      Caption = '&New Chat'
      Hint = 'Start a new conversation'
      ImageIndex = 0
      OnExecute = aNewChatExecute
      OnUpdate = aNewChatUpdate
    end
    object aSettings: TAction
      Caption = 'Se&ttings...'
      Hint = 'The provider, the model and the API key'
      ImageIndex = 3
      OnExecute = aSettingsExecute
    end
    object aCopy: TAction
      Caption = '&Copy'
      Hint = 'Copy the selected text of the conversation'
      ImageIndex = 5
      OnExecute = aCopyExecute
      OnUpdate = aCopyUpdate
    end
    object aSelectAll: TAction
      Caption = 'Select &All'
      Hint = 'Select the whole conversation'
      ImageIndex = 6
      OnExecute = aSelectAllExecute
    end
    object aChats: TAction
      Caption = 'C&hats'
      Hint = 'Reopen a saved chat'
      ImageIndex = 7
      OnExecute = aChatsExecute
      OnUpdate = aChatsUpdate
    end
    object aChanges: TAction
      Caption = 'C&hanges...'
      Hint = 'Review the files the assistant changed in this chat, and put them back'
      ImageIndex = 8
      OnExecute = aChangesExecute
      OnUpdate = aChangesUpdate
    end
    object aDeleteChat: TAction
      Caption = '&Delete This Chat'
      Hint = 'Delete the saved chat shown and start a new one'
      OnExecute = aDeleteChatExecute
      OnUpdate = aDeleteChatUpdate
    end
    object aChatsFolder: TAction
      Caption = 'Open Chats &Folder'
      Hint = 'Show the folder of the saved chats in Explorer'
      OnExecute = aChatsFolderExecute
    end
    object aFixErrors: TAction
      Caption = '&Fix Compile Errors'
      Hint = 'Let the assistant compile the active project and fix its errors'
      ImageIndex = 9
      OnExecute = aFixErrorsExecute
      OnUpdate = aFixErrorsUpdate
    end
    object aAskMode: TAction
      Caption = '&Ask Mode'
      Hint = 'Ask mode: the assistant only reads, explains and plans; it changes nothing'
      ImageIndex = 10
      OnExecute = aAskModeExecute
      OnUpdate = aAskModeUpdate
    end
    object aForkChat: TAction
      Caption = '&Fork Chat'
      Hint = 'Go on in a copy of this chat; the chat as it is stays in Chats'
      OnExecute = aForkChatExecute
      OnUpdate = aForkChatUpdate
    end
    object aGoAhead: TAction
      Caption = '&Go Ahead'
      Hint = 'Leave Ask mode and let the assistant carry out what it proposed'
      ImageIndex = 11
      OnExecute = aGoAheadExecute
      OnUpdate = aGoAheadUpdate
    end
  end
  object Icons: TImageList
    Left = 64
    Top = 64
  end
  object IconsDisabled: TImageList
    Left = 104
    Top = 64
  end
  object ProviderMenu: TPopupMenu
    Alignment = paRight
    Left = 184
    Top = 64
  end
  object TranscriptMenu: TPopupMenu
    Images = Icons
    OnPopup = TranscriptMenuPopup
    Left = 144
    Top = 64
    object miCopy: TMenuItem
      Action = aCopy
    end
    object miSelectAll: TMenuItem
      Action = aSelectAll
    end
    object miSep1: TMenuItem
      Caption = '-'
    end
    object miNewChat: TMenuItem
      Action = aNewChat
    end
    object miChanges: TMenuItem
      Action = aChanges
    end
    object miSep2: TMenuItem
      Caption = '-'
    end
    object miAskMode: TMenuItem
      Action = aAskMode
    end
    object miGoAhead: TMenuItem
      Action = aGoAhead
    end
    object miFixErrors: TMenuItem
      Action = aFixErrors
    end
    object miSep3: TMenuItem
      Caption = '-'
    end
    object miEditResend: TMenuItem
      Caption = '&Edit and Resend'
      Hint = 'Change one of your messages and send it again, in a new chat that goes on from before it'
    end
    object miForkChat: TMenuItem
      Action = aForkChat
    end
  end
  object ChatsMenu: TPopupMenu
    Left = 224
    Top = 64
  end
end
