object AiChatWindow: TAiChatWindow
  Left = 300
  Top = 160
  Width = 826
  Height = 660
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
    object MainBar: TToolBar
      Left = 0
      Top = 1
      Width = 100
      Height = 22
      Align = alNone
      AutoSize = True
      Color = clBtnFace
      DisabledImages = IconsDisabled
      EdgeBorders = []
      Flat = True
      Images = Icons
      List = True
      ParentColor = False
      ParentShowHint = False
      ShowCaptions = True
      ShowHint = True
      TabOrder = 0
      Wrapable = False
      object NewChatButton: TToolButton
        Left = 0
        Top = 0
        Action = aNewChat
        AutoSize = True
      end
      object Sep0: TToolButton
        Left = 23
        Top = 0
        Width = 8
        Style = tbsSeparator
      end
      object ChatsButton: TToolButton
        Left = 23
        Top = 0
        Action = aChats
        AutoSize = True
      end
      object Sep1: TToolButton
        Left = 46
        Top = 0
        Width = 8
        Style = tbsSeparator
      end
      object ChangesButton: TToolButton
        Left = 54
        Top = 0
        Action = aChanges
        Caption = 'C&hanges'
        AutoSize = True
      end
      object Sep2: TToolButton
        Left = 77
        Top = 0
        Width = 8
        Style = tbsSeparator
      end
      object SettingsButton: TToolButton
        Left = 77
        Top = 0
        Action = aSettings
        Caption = 'Se&ttings'
        AutoSize = True
      end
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
    object FindPanel: TPanel
      Left = 0
      Top = 0
      Width = 590
      Height = 36
      Align = alTop
      BevelOuter = bvNone
      Color = clWindow
      TabOrder = 3
      Visible = False
      object FindLine: TShape
        Left = 0
        Top = 35
        Width = 590
        Height = 1
        Align = alBottom
        Pen.Color = clBtnShadow
      end
      object FindCountLabel: TLabel
        Left = 234
        Top = 10
        Width = 3
        Height = 15
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clGrayText
        Font.Height = -12
        Font.Name = 'Segoe UI'
        Font.Style = []
        ParentFont = False
      end
      object FindEdit: TEdit
        Left = 6
        Top = 6
        Width = 220
        Height = 23
        TabOrder = 0
        OnChange = FindEditChange
        OnKeyDown = FindEditKeyDown
      end
      object FindBar: TToolBar
        Left = 320
        Top = 7
        Width = 72
        Height = 22
        Align = alNone
        AutoSize = True
        Color = clWindow
        DisabledImages = IconsDisabled
        EdgeBorders = []
        Flat = True
        Images = Icons
        ParentColor = False
        ParentShowHint = False
        ShowHint = True
        TabOrder = 1
        Wrapable = False
        object FindPreviousButton: TToolButton
          Left = 0
          Top = 0
          Action = aFindPrevious
        end
        object FindNextButton: TToolButton
          Left = 23
          Top = 0
          Action = aFindNext
        end
        object FindCloseButton: TToolButton
          Left = 46
          Top = 0
          Action = aFindClose
        end
      end
    end
    object Splitter: TSplitter
      Left = 0
      Top = 366
      Width = 592
      Height = 4
      Cursor = crVSplit
      Align = alBottom
      MinSize = 40
    end
    object InputPanel: TPanel
      Left = 0
      Top = 370
      Width = 592
      Height = 111
      Align = alBottom
      BevelOuter = bvNone
      BorderWidth = 8
      Color = clWindow
      Ctl3D = False
      ParentCtl3D = False
      TabOrder = 1
      object Input: TMemo
        Left = 8
        Top = 8
        Width = 576
        Height = 95
        Align = alClient
        BorderStyle = bsNone
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clWindowText
        Font.Height = -13
        Font.Name = 'Consolas'
        Font.Style = []
        ParentFont = False
        PopupMenu = InputMenu
        TabOrder = 0
        OnChange = InputChange
        OnClick = InputClick
        OnKeyDown = InputKeyDown
        OnKeyPress = InputKeyPress
      end
      object ActionBar: TToolBar
        Left = 515
        Top = 81
        Width = 69
        Height = 22
        Align = alNone
        Anchors = [akRight, akBottom]
        AutoSize = True
        Color = clWindow
        DisabledImages = IconsDisabled
        EdgeBorders = []
        Flat = True
        Images = Icons
        ParentColor = False
        ParentShowHint = False
        ShowHint = True
        TabOrder = 1
        Wrapable = False
        object AttachButton: TToolButton
          Left = 0
          Top = 0
          Action = aAttach
          Caption = 'Atta&ch File'
        end
        object StopButton: TToolButton
          Left = 23
          Top = 0
          Action = aStop
        end
        object SendButton: TToolButton
          Left = 46
          Top = 0
          Action = aSend
        end
      end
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
    object aRenameChat: TAction
      Caption = '&Rename This Chat...'
      Hint = 'Give the chat shown a title of your own'
      OnExecute = aRenameChatExecute
      OnUpdate = aDeleteChatUpdate
    end
    object aRetitleChat: TAction
      Caption = 'Re&generate Title'
      Hint = 'Let the model write the chat'#39's title again'
      OnExecute = aRetitleChatExecute
      OnUpdate = aRetitleChatUpdate
    end
    object aPinChat: TAction
      Caption = '&Pin This Chat'
      Hint = 'Keep the chat shown at the top of Chats and of a new chat'
      OnExecute = aPinChatExecute
      OnUpdate = aPinChatUpdate
    end
    object aFollowProject: TAction
      Caption = 'Follow the &Active Project'
      Hint = 'Show the last chat of a project when it is opened or made active'
      OnExecute = aFollowProjectExecute
      OnUpdate = aFollowProjectUpdate
    end
    object aCleanChats: TAction
      Caption = 'Delete &Old Chats...'
      Hint = 'Delete the chats not saved for a while, or of projects that are no longer there'
      OnExecute = aCleanChatsExecute
    end
    object aAskMode: TAction
      Caption = '&Ask Mode'
      Hint = 'Ask mode: the assistant only reads, explains and plans; it changes nothing'
      ImageIndex = 9
      OnExecute = aAskModeExecute
      OnUpdate = aAskModeUpdate
    end
    object aForkChat: TAction
      Caption = '&Fork Chat'
      Hint = 'Go on in a copy of this chat; the chat as it is stays in Chats'
      OnExecute = aForkChatExecute
      OnUpdate = aForkChatUpdate
    end
    object aMode: TAction
      Caption = 'Agent'
      Hint = 
        'The mode of your next messages - Agent: the assistant changes co' +
        'de, each change shown to you first; Ask: it only reads, explains' +
        ' and plans'
      OnExecute = aModeExecute
      OnUpdate = aModeUpdate
    end
    object aModel: TAction
      Caption = 'Model'
      OnExecute = aModelExecute
      OnUpdate = aModelUpdate
    end
    object aEffort: TAction
      Caption = 'Effort'
      Hint = 'The effort of the next message: how much the model reasons (the provider''s Effort in Settings)'
      OnExecute = aEffortExecute
      OnUpdate = aEffortUpdate
    end
    object aAgentMode: TAction
      Caption = 'A&gent Mode'
      Hint = 'Agent mode: the assistant changes code, each change shown to you first'
      OnExecute = aAgentModeExecute
      OnUpdate = aAgentModeUpdate
    end
    object aAttach: TAction
      Caption = 'Atta&ch File...'
      Hint = 
        'Attach a picture to the next message, or name a file with @ (pas' +
        'te or drop them on the box too)'
      ImageIndex = 11
      OnExecute = aAttachExecute
      OnUpdate = aAttachUpdate
    end
    object aGoAhead: TAction
      Caption = '&Go Ahead'
      Hint = 'Leave Ask mode and let the assistant carry out what it proposed'
      ImageIndex = 10
      OnExecute = aGoAheadExecute
      OnUpdate = aGoAheadUpdate
    end
    object aFind: TAction
      Caption = '&Find...'
      Hint = 'Find text in the conversation (Ctrl+F)'
      OnExecute = aFindExecute
    end
    object aFindPrevious: TAction
      Caption = 'Previous Match'
      Hint = 'The match before (Shift+F3, Shift+Enter)'
      ImageIndex = 12
      OnExecute = aFindPreviousExecute
      OnUpdate = aFindMatchUpdate
    end
    object aFindNext: TAction
      Caption = 'Next Match'
      Hint = 'The next match (F3, Enter)'
      ImageIndex = 13
      OnExecute = aFindNextExecute
      OnUpdate = aFindMatchUpdate
    end
    object aFindClose: TAction
      Caption = 'Close'
      Hint = 'Close the find bar (Esc)'
      ImageIndex = 14
      OnExecute = aFindCloseExecute
    end
    object aInputUndo: TAction
      Caption = '&Undo'
      Hint = 'Undo the last change of the message'
      ShortCut = 16474
      OnExecute = InputEditExecute
      OnUpdate = InputEditUpdate
    end
    object aInputCut: TAction
      Caption = 'Cu&t'
      Hint = 'Cut the selected text of the message'
      ShortCut = 16472
      OnExecute = InputEditExecute
      OnUpdate = InputEditUpdate
    end
    object aInputCopy: TAction
      Caption = '&Copy'
      Hint = 'Copy the selected text of the message'
      ImageIndex = 5
      ShortCut = 16451
      OnExecute = InputEditExecute
      OnUpdate = InputEditUpdate
    end
    object aInputPaste: TAction
      Caption = '&Paste'
      Hint = 'Paste text into the message, or attach the picture on the clipboard (Ctrl+V, Shift+Insert)'
      ShortCut = 16470
      OnExecute = InputEditExecute
      OnUpdate = InputEditUpdate
    end
    object aInputDelete: TAction
      Caption = '&Delete'
      Hint = 'Delete the selected text of the message'
      OnExecute = InputEditExecute
      OnUpdate = InputEditUpdate
    end
    object aInputSelectAll: TAction
      Caption = 'Select &All'
      Hint = 'Select the whole message'
      ImageIndex = 6
      ShortCut = 16449
      OnExecute = InputEditExecute
      OnUpdate = InputEditUpdate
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
  object BarIcons: TImageList
    Left = 344
    Top = 64
  end
  object BarIconsDisabled: TImageList
    Left = 384
    Top = 64
  end
  object FadedIcons: TImageList
    Left = 424
    Top = 64
  end
  object ProviderMenu: TPopupMenu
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
    object miFind: TMenuItem
      Action = aFind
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
    object miContinue: TMenuItem
      Action = aContinue
    end
    object miSep2: TMenuItem
      Caption = '-'
    end
    object miAgentMode: TMenuItem
      Action = aAgentMode
      GroupIndex = 1
      RadioItem = True
    end
    object miAskMode: TMenuItem
      Action = aAskMode
      GroupIndex = 1
      RadioItem = True
    end
    object miGoAhead: TMenuItem
      Action = aGoAhead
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
  object EffortMenu: TPopupMenu
    Left = 304
    Top = 64
  end
  object ModeMenu: TPopupMenu
    Left = 264
    Top = 64
    object miModeAgent: TMenuItem
      Action = aAgentMode
      GroupIndex = 1
      RadioItem = True
    end
    object miModeAsk: TMenuItem
      Action = aAskMode
      GroupIndex = 1
      RadioItem = True
    end
  end
  object ChatsMenu: TPopupMenu
    Left = 224
    Top = 64
  end
  object InputMenu: TPopupMenu
    Images = Icons
    Left = 464
    Top = 64
    object miInputUndo: TMenuItem
      Action = aInputUndo
    end
    object miInputSep1: TMenuItem
      Caption = '-'
    end
    object miInputCut: TMenuItem
      Action = aInputCut
    end
    object miInputCopy: TMenuItem
      Action = aInputCopy
    end
    object miInputPaste: TMenuItem
      Action = aInputPaste
    end
    object miInputDelete: TMenuItem
      Action = aInputDelete
    end
    object miInputSep2: TMenuItem
      Caption = '-'
    end
    object miInputSelectAll: TMenuItem
      Action = aInputSelectAll
    end
  end
end
