object W11DemoForm: TW11DemoForm
  Left = 200
  Top = 120
  Width = 1116
  Height = 719
  Caption = 'Windows 11 Components'
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -14
  Font.Name = 'Segoe UI'
  Font.Style = []
  OldCreateOrder = False
  Position = poScreenCenter
  OnCreate = FormCreate
  PixelsPerInch = 96
  TextHeight = 19
  object TitleBar: TW11TitleBar
    Left = 0
    Top = 0
    Width = 1100
    Height = 48
    Subtitle = 'Delphi 6'
    object cbTitleEngine: TW11ComboBox
      Left = 772
      Top = 8
      Width = 170
      Height = 32
      Hint = 'The drawing engine of the whole gallery: switch it on any page'
      Anchors = [akTop, akRight]
      ItemIndex = 0
      Items.Strings = (
        'Engine: Automatic'
        'Engine: GDI+'
        'Engine: Direct2D')
      ParentShowHint = False
      ShowHint = True
      TabOrder = 0
      OnChange = cbTitleEngineChange
    end
  end
  object Nav: TW11NavigationView
    Left = 0
    Top = 48
    Width = 280
    Height = 632
    ParentShowHint = False
    ShowHint = True
    Caption = 'Gallery'
    ItemIndex = 0
    Items = <
      item
        Caption = 'Home'
        Icon = 59407
        Page = PageHome
      end
      item
        Caption = 'Overview'
        Icon = 59402
        Page = PageOverview
      end
      item
        Caption = 'Basic input'
        Icon = 59198
        Page = PageInput
      end
      item
        Caption = 'More input'
        Icon = 59188
        Page = PageMore
      end
      item
        Caption = 'Text and input'
        Icon = 59602
        Page = PageText
      end
      item
        Caption = 'Date and time'
        Icon = 59271
        Page = PagePickers
      end
      item
        Caption = 'Progress'
        Icon = 59541
        Page = PageProgress
      end
      item
        Caption = 'Collections'
        Icon = 59575
        Page = PageCollections
      end
      item
        Caption = 'Navigation and commands'
        Icon = 59645
        Page = PageNav
      end
      item
        Caption = 'Layout'
        Icon = 59633
        Page = PageLayout
      end
      item
        Caption = 'Settings and panes'
        Icon = 59561
        Page = PageLayout2
      end
      item
        Caption = 'Dialogs and tips'
        Icon = 59581
        Page = PageDialogs
      end
      item
        Caption = 'Ranges, pages and charts'
        Icon = 59858
        Page = PageExtras
      end
      item
        Caption = 'Grids'
        Icon = 61666
        Page = PageGrids
      end
      item
        Caption = 'Colours and tokens'
        Icon = 61244
        Page = PageColorTokens
      end
      item
        Caption = 'Flyouts and notifications'
        Icon = 60047
        Page = PageFlyouts
      end
      item
        Caption = 'Panels'
        Icon = 60581
        Page = PagePanels
      end
      item
        Caption = 'More text input'
        Icon = 59694
        Page = PageTextInput
      end
      item
        Caption = 'Commands'
        Icon = 59222
        Page = PageCommands
      end
      item
        Caption = 'Pages, chips and steps'
        Icon = 59551
        Page = PagePaging
      end
      item
        Caption = 'Docking and splitting'
        Icon = 59268
        Page = PageSplit
      end
      item
        Caption = 'Gauges and pie charts'
        Icon = 60490
        Page = PageGauges
      end
      item
        Caption = 'Fonts, masks and durations'
        Icon = 57733
        Page = PageFonts
      end
      item
        Caption = 'Tree list and timeline'
        Icon = 59164
        Page = PageTreeList
      end
      item
        Caption = 'Properties and accordion'
        Icon = 57694
        Page = PageProps
      end
      item
        Caption = 'Busy, empty and metrics'
        Icon = 59891
        Page = PageFeedback
      end
      item
        Caption = 'Swatches, glyphs and layouts'
        Icon = 59249
        Page = PageSystem
      end
      item
        Caption = 'Standard VCL controls'
        Icon = 59331
        Page = PageStandard
      end
      item
        Caption = 'Settings'
        Group = igSecondary
        Icon = 59155
        Page = PageSettings
      end>
    TabOrder = 0
  end
  object ContentHost: TW11Card
    Left = 280
    Top = 48
    Width = 820
    Height = 632
    Align = alClient
    Surface = sfLayer
    object PageInput: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbInputTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Basic input'
        TextStyle = txTitle
      end
      object cardButtons: TW11Card
        Left = 32
        Top = 80
        Width = 760
        Height = 100
        object tbButtons: TW11TextBlock
          Left = 16
          Top = 12
          Width = 300
          Height = 20
          Caption = 'Buttons'
          TextStyle = txBodyStrong
        end
        object btnStandard: TW11Button
          Left = 16
          Top = 48
          Width = 120
          Height = 32
          Caption = 'Standard'
          TabOrder = 0
          OnClick = ButtonClick
        end
        object btnAccent: TW11Button
          Left = 148
          Top = 48
          Width = 120
          Height = 32
          Caption = 'Accent'
          Kind = bkAccent
          TabOrder = 1
          OnClick = ButtonClick
        end
        object btnSubtle: TW11Button
          Left = 280
          Top = 48
          Width = 120
          Height = 32
          Caption = 'Subtle'
          Icon = 59155
          Kind = bkSubtle
          TabOrder = 2
          OnClick = ButtonClick
        end
        object btnLink: TW11Button
          Left = 412
          Top = 48
          Width = 120
          Height = 32
          Caption = 'Hyperlink'
          Kind = bkHyperlink
          TabOrder = 3
          OnClick = ButtonClick
        end
        object btnIcon: TW11Button
          Left = 544
          Top = 48
          Width = 40
          Height = 32
          Hint = 'Add'
          ParentShowHint = False
          ShowHint = True
          Icon = 59152
          TabOrder = 4
          OnClick = ButtonClick
        end
        object tbClicks: TW11TextBlock
          Left = 600
          Top = 54
          Width = 144
          Height = 20
          Caption = 'No clicks yet'
          Foreground = tcSecondary
        end
      end
      object cardChecks: TW11Card
        Left = 32
        Top = 196
        Width = 370
        Height = 168
        object tbChecks: TW11TextBlock
          Left = 16
          Top = 12
          Width = 300
          Height = 20
          Caption = 'Check boxes and radio buttons'
          TextStyle = txBodyStrong
        end
        object cbTwoState: TW11CheckBox
          Left = 16
          Top = 44
          Width = 330
          Height = 32
          Caption = 'Two-state check box'
          Checked = True
          State = cbChecked
          TabOrder = 0
        end
        object cbThreeState: TW11CheckBox
          Left = 16
          Top = 76
          Width = 330
          Height = 32
          AllowGrayed = True
          Caption = 'Three-state check box'
          State = cbGrayed
          TabOrder = 1
        end
        object rbOption1: TW11RadioButton
          Left = 16
          Top = 120
          Width = 110
          Height = 32
          Caption = 'Option 1'
          Checked = True
          TabOrder = 2
        end
        object rbOption2: TW11RadioButton
          Left = 130
          Top = 120
          Width = 110
          Height = 32
          Caption = 'Option 2'
          TabOrder = 3
        end
        object rbOption3: TW11RadioButton
          Left = 244
          Top = 120
          Width = 110
          Height = 32
          Enabled = False
          Caption = 'Disabled'
          TabOrder = 4
        end
      end
      object cardToggles: TW11Card
        Left = 422
        Top = 196
        Width = 370
        Height = 168
        object tbToggles: TW11TextBlock
          Left = 16
          Top = 12
          Width = 300
          Height = 20
          Caption = 'Toggle switches'
          TextStyle = txBodyStrong
        end
        object tsWifi: TW11ToggleSwitch
          Left = 16
          Top = 44
          Width = 330
          Height = 32
          Caption = 'Wi-Fi'
          IsOn = True
          TabOrder = 0
        end
        object tsOnOff: TW11ToggleSwitch
          Left = 16
          Top = 80
          Width = 330
          Height = 32
          OnText = 'On'
          OffText = 'Off'
          TabOrder = 1
        end
        object tsDisabled: TW11ToggleSwitch
          Left = 16
          Top = 116
          Width = 330
          Height = 32
          Enabled = False
          Caption = 'Disabled'
          IsOn = True
          TabOrder = 2
        end
      end
      object cardSlider: TW11Card
        Left = 32
        Top = 380
        Width = 760
        Height = 100
        object tbSliderTitle: TW11TextBlock
          Left = 16
          Top = 12
          Width = 300
          Height = 20
          Caption = 'Slider'
          TextStyle = txBodyStrong
        end
        object Slider1: TW11Slider
          Left = 16
          Top = 44
          Width = 400
          Height = 40
          Position = 40
          TabOrder = 0
          TickFrequency = 10
          OnChange = Slider1Change
        end
        object tbSlider: TW11TextBlock
          Left = 432
          Top = 52
          Width = 200
          Height = 20
          Caption = 'Value: 40'
          Foreground = tcSecondary
        end
      end
    end
    object PageText: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbTextTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Text and input'
        TextStyle = txTitle
      end
      object cardFields: TW11Card
        Left = 32
        Top = 80
        Width = 760
        Height = 252
        object txtName: TW11TextBox
          Left = 16
          Top = 16
          Width = 344
          Height = 60
          Header = 'Name'
          PlaceholderText = 'Your name'
          TabOrder = 0
        end
        object txtPassword: TW11PasswordBox
          Left = 400
          Top = 16
          Width = 344
          Height = 60
          Header = 'Password'
          PlaceholderText = 'Password'
          TabOrder = 1
        end
        object numQuantity: TW11NumberBox
          Left = 16
          Top = 96
          Width = 344
          Height = 60
          Header = 'Quantity'
          Maximum = 99.000000000000000000
          SmallChange = 1.000000000000000000
          TabOrder = 2
          Value = 1.000000000000000000
        end
        object cbColour: TW11ComboBox
          Left = 400
          Top = 96
          Width = 344
          Height = 60
          Header = 'Colour'
          ItemIndex = 1
          Items.Strings = (
            'Red'
            'Green'
            'Blue'
            'Yellow')
          TabOrder = 3
        end
        object txtDisabled: TW11TextBox
          Left = 16
          Top = 176
          Width = 344
          Height = 60
          Enabled = False
          Header = 'Disabled'
          TabOrder = 4
          Text = 'Not editable'
        end
        object cbPlaceholder: TW11ComboBox
          Left = 400
          Top = 176
          Width = 344
          Height = 60
          Header = 'Placeholder'
          Items.Strings = (
            'First'
            'Second')
          PlaceholderText = 'Pick one'
          TabOrder = 5
        end
      end
      object cardType: TW11Card
        Left = 32
        Top = 348
        Width = 760
        Height = 236
        object tbCaption: TW11TextBlock
          Left = 16
          Top = 16
          Width = 700
          Height = 16
          Caption = 'Caption - 12 px'
          TextStyle = txCaption
        end
        object tbBody: TW11TextBlock
          Left = 16
          Top = 40
          Width = 700
          Height = 20
          Caption = 'Body - 14 px'
        end
        object tbBodyStrong: TW11TextBlock
          Left = 16
          Top = 66
          Width = 700
          Height = 20
          Caption = 'Body strong - 14 px semibold'
          TextStyle = txBodyStrong
        end
        object tbBodyLarge: TW11TextBlock
          Left = 16
          Top = 92
          Width = 700
          Height = 24
          Caption = 'Body large - 18 px'
          TextStyle = txBodyLarge
        end
        object tbSubtitle: TW11TextBlock
          Left = 16
          Top = 124
          Width = 700
          Height = 28
          Caption = 'Subtitle - 20 px'
          TextStyle = txSubtitle
        end
        object tbTitle: TW11TextBlock
          Left = 16
          Top = 160
          Width = 700
          Height = 40
          Caption = 'Title - 28 px'
          TextStyle = txTitle
        end
        object tbAccentText: TW11TextBlock
          Left = 16
          Top = 204
          Width = 700
          Height = 20
          Caption = 'Accent text'
          Foreground = tcAccent
        end
      end
    end
    object PageProgress: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbProgressTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Progress'
        TextStyle = txTitle
      end
      object cardProgress: TW11Card
        Left = 32
        Top = 80
        Width = 760
        Height = 300
        object tbBars: TW11TextBlock
          Left = 16
          Top = 12
          Width = 300
          Height = 20
          Caption = 'Progress bars'
          TextStyle = txBodyStrong
        end
        object pbValue: TW11ProgressBar
          Left = 16
          Top = 52
          Width = 480
          Height = 8
          Position = 40
        end
        object SliderProgress: TW11Slider
          Left = 528
          Top = 36
          Width = 216
          Height = 40
          Position = 40
          TabOrder = 0
          OnChange = SliderProgressChange
        end
        object pbIndeterminate: TW11ProgressBar
          Left = 16
          Top = 92
          Width = 480
          Height = 8
          Indeterminate = True
        end
        object pbPaused: TW11ProgressBar
          Left = 16
          Top = 124
          Width = 480
          Height = 8
          Position = 60
          ProgressState = wpPaused
        end
        object pbError: TW11ProgressBar
          Left = 16
          Top = 156
          Width = 480
          Height = 8
          Position = 80
          ProgressState = wpError
        end
        object tbRings: TW11TextBlock
          Left = 16
          Top = 188
          Width = 300
          Height = 20
          Caption = 'Progress rings'
          TextStyle = txBodyStrong
        end
        object prValue: TW11ProgressRing
          Left = 16
          Top = 228
          Width = 40
          Height = 40
          Position = 40
        end
        object prIndeterminate: TW11ProgressRing
          Left = 80
          Top = 228
          Width = 40
          Height = 40
          Indeterminate = True
        end
        object prLarge: TW11ProgressRing
          Left = 144
          Top = 220
          Width = 56
          Height = 56
          Indeterminate = True
        end
      end
    end
    object PageNav: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbNavTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Navigation and commands'
        TextStyle = txTitle
      end
      object CommandBar1: TW11CommandBar
        Left = 32
        Top = 80
        Width = 760
        Height = 48
        Align = alNone
        ParentShowHint = False
        ShowHint = True
        Items = <
          item
            Caption = 'Add'
            Icon = 59152
          end
          item
            Caption = 'Edit'
            Icon = 59151
          end
          item
            Caption = 'Delete'
            Icon = 59213
          end
          item
            Separator = True
          end
          item
            Caption = 'Share'
            Icon = 59181
          end
          item
            Caption = 'Copy'
            Group = igSecondary
            Icon = 59592
          end
          item
            Caption = 'Print'
            Group = igSecondary
            Icon = 59209
          end>
        TabOrder = 0
        OnItemClick = CommandBar1ItemClick
      end
      object tbCommand: TW11TextBlock
        Left = 32
        Top = 136
        Width = 760
        Height = 20
        Caption = 'Click a command; the ... button holds the rest.'
        Foreground = tcSecondary
      end
      object TabView1: TW11TabView
        Left = 32
        Top = 168
        Width = 760
        Height = 40
        Align = alNone
        ParentShowHint = False
        ShowHint = True
        ItemIndex = 0
        Items = <
          item
            Caption = 'Document 1'
            Icon = 59557
            Page = TabPage1
          end
          item
            Caption = 'Document 2'
            Icon = 59557
            Page = TabPage2
          end
          item
            Caption = 'Settings'
            Icon = 59155
            Page = TabPage3
          end>
        TabOrder = 1
        OnAddTab = TabView1AddTab
      end
      object TabPage2: TW11Card
        Left = 32
        Top = 208
        Width = 760
        Height = 280
        Visible = False
        Surface = sfSolid
        object tbTab2: TW11TextBlock
          Left = 24
          Top = 24
          Width = 700
          Height = 20
          Caption = 'The second document.'
        end
      end
      object TabPage3: TW11Card
        Left = 32
        Top = 208
        Width = 760
        Height = 280
        Visible = False
        Surface = sfSolid
        object tbTab3: TW11TextBlock
          Left = 24
          Top = 24
          Width = 700
          Height = 20
          Caption = 'A page of settings.'
        end
        object tsTabSetting: TW11ToggleSwitch
          Left = 24
          Top = 60
          Width = 300
          Height = 32
          Caption = 'Some setting'
          TabOrder = 0
        end
      end
      object TabPage1: TW11Card
        Left = 32
        Top = 208
        Width = 760
        Height = 280
        Surface = sfSolid
        object tbTab1: TW11TextBlock
          Left = 24
          Top = 24
          Width = 700
          Height = 20
          Caption = 'The first document. The + button adds tabs, the x closes one.'
        end
      end
    end
    object PageLayout: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbLayoutTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Layout'
        TextStyle = txTitle
      end
      object LayoutStack: TW11Card
        Left = 32
        Top = 80
        Width = 760
        Height = 260
        ShowBorder = False
        Surface = sfTransparent
        object Expander1: TW11Expander
          Left = 0
          Top = 0
          Width = 760
          Height = 64
          Align = alTop
          Caption = 'Expander'
          Description = 'Opens to show more content'
          ExpandedHeight = 140
          Icon = 59155
          TabOrder = 0
          object tsExpander: TW11ToggleSwitch
            Left = 52
            Top = 84
            Width = 300
            Height = 32
            Caption = 'A setting inside the expander'
            TabOrder = 0
          end
        end
        object Spacer1: TW11Card
          Left = 0
          Top = 64
          Width = 760
          Height = 8
          Align = alTop
          ShowBorder = False
          Surface = sfTransparent
        end
        object Expander2: TW11Expander
          Left = 0
          Top = 72
          Width = 760
          Height = 64
          Align = alTop
          Caption = 'Another expander'
          ExpandedHeight = 120
          TabOrder = 1
          object tbExpander2: TW11TextBlock
            Left = 16
            Top = 80
            Width = 700
            Height = 20
            Caption = 'Content of the second expander.'
          end
        end
      end
      object ibInfo: TW11InfoBar
        Left = 32
        Top = 356
        Width = 760
        Height = 48
        Message = 'This is an informational message.'
        Title = 'Information'
      end
      object ibSuccess: TW11InfoBar
        Left = 32
        Top = 412
        Width = 760
        Height = 48
        ActionCaption = 'Undo'
        Message = 'The file was saved.'
        Severity = isSuccess
        Title = 'Success'
        OnAction = ibSuccessAction
      end
      object ibWarning: TW11InfoBar
        Left = 32
        Top = 468
        Width = 760
        Height = 48
        Message = 'The disk is almost full.'
        Severity = isWarning
        Title = 'Warning'
      end
      object ibError: TW11InfoBar
        Left = 32
        Top = 524
        Width = 760
        Height = 48
        Message = 'The connection failed.'
        Severity = isError
        Title = 'Error'
      end
    end
    object PageSettings: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbSettingsTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Settings'
        TextStyle = txTitle
      end
      object cardTheme: TW11Card
        Left = 32
        Top = 80
        Width = 760
        Height = 92
        object tbTheme: TW11TextBlock
          Left = 16
          Top = 12
          Width = 300
          Height = 20
          Caption = 'App theme'
          TextStyle = txBodyStrong
        end
        object rbSystem: TW11RadioButton
          Left = 16
          Top = 44
          Width = 200
          Height = 32
          Caption = 'Use system setting'
          Checked = True
          TabOrder = 0
          OnChange = ThemeRadioChange
        end
        object rbLight: TW11RadioButton
          Left = 232
          Top = 44
          Width = 120
          Height = 32
          Caption = 'Light'
          TabOrder = 1
          OnChange = ThemeRadioChange
        end
        object rbDark: TW11RadioButton
          Left = 368
          Top = 44
          Width = 120
          Height = 32
          Caption = 'Dark'
          TabOrder = 2
          OnChange = ThemeRadioChange
        end
      end
      object cardBackdrop: TW11Card
        Left = 32
        Top = 188
        Width = 760
        Height = 72
        object tbBackdrop: TW11TextBlock
          Left = 16
          Top = 26
          Width = 300
          Height = 20
          Caption = 'Window backdrop'
        end
        object cbBackdrop: TW11ComboBox
          Left = 504
          Top = 20
          Width = 240
          Height = 32
          ItemIndex = 1
          Items.Strings = (
            'None'
            'Mica'
            'Mica Alt'
            'Acrylic')
          TabOrder = 0
          OnChange = cbBackdropChange
        end
      end
      object cardAccent: TW11Card
        Left = 32
        Top = 276
        Width = 760
        Height = 72
        object tbAccent: TW11TextBlock
          Left = 16
          Top = 26
          Width = 300
          Height = 20
          Caption = 'Accent colour'
        end
        object cbAccent: TW11ComboBox
          Left = 504
          Top = 20
          Width = 240
          Height = 32
          ItemIndex = 0
          Items.Strings = (
            'Windows'#39' accent'
            'Blue'
            'Green'
            'Purple'
            'Orange'
            'Red')
          TabOrder = 0
          OnChange = cbAccentChange
        end
      end
      object cardEngine: TW11Card
        Left = 32
        Top = 364
        Width = 760
        Height = 72
        object tbEngine: TW11TextBlock
          Left = 16
          Top = 26
          Width = 460
          Height = 20
          Caption = 'Drawing engine'
        end
        object cbEngine: TW11ComboBox
          Left = 504
          Top = 20
          Width = 240
          Height = 32
          ItemIndex = 0
          Items.Strings = (
            'Automatic'
            'GDI+'
            'Direct2D')
          TabOrder = 0
          OnChange = cbEngineChange
        end
      end
      object cardAbout: TW11Card
        Left = 32
        Top = 452
        Width = 760
        Height = 72
        object tbAbout: TW11TextBlock
          Left = 16
          Top = 16
          Width = 700
          Height = 40
          Caption = 
            'Windows 11 Components for Delphi 6, part of D6 Studio. MIT licen' +
            'se.'
          Foreground = tcSecondary
          WordWrap = True
        end
      end
    end
    object PageMore: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbMoreTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'More input'
        TextStyle = txTitle
      end
      object cardMenuButtons: TW11Card
        Left = 32
        Top = 80
        Width = 760
        Height = 100
        PopupMenu = W11PopupMenu1
        object tbMenuButtons: TW11TextBlock
          Left = 16
          Top = 12
          Width = 300
          Height = 20
          Caption = 'Menu and toggle buttons'
          TextStyle = txBodyStrong
        end
        object ddbOptions: TW11DropDownButton
          Left = 16
          Top = 48
          Width = 140
          Height = 32
          Caption = 'Options'
          DropDownMenu = W11PopupMenu1
          TabOrder = 0
        end
        object sbSave: TW11SplitButton
          Left = 172
          Top = 48
          Width = 140
          Height = 32
          Caption = 'Save'
          DropDownMenu = W11PopupMenu1
          Icon = 59214
          Kind = bkAccent
          TabOrder = 1
          OnClick = ButtonClick
        end
        object tgBold: TW11ToggleButton
          Left = 328
          Top = 48
          Width = 96
          Height = 32
          Caption = 'Bold'
          Checked = True
          TabOrder = 2
        end
        object tgItalic: TW11ToggleButton
          Left = 432
          Top = 48
          Width = 96
          Height = 32
          Caption = 'Italic'
          TabOrder = 3
        end
        object tbMenuHint: TW11TextBlock
          Left = 544
          Top = 54
          Width = 200
          Height = 20
          Caption = 'Right-click this card for a menu'
          Foreground = tcSecondary
        end
      end
      object cardRating: TW11Card
        Left = 32
        Top = 196
        Width = 370
        Height = 132
        object tbRating: TW11TextBlock
          Left = 16
          Top = 12
          Width = 300
          Height = 20
          Caption = 'Rating'
          TextStyle = txBodyStrong
        end
        object Rating1: TW11RatingControl
          Left = 16
          Top = 44
          Width = 330
          Height = 32
          Caption = '(128 reviews)'
          TabOrder = 0
          Value = 3
        end
        object Rating2: TW11RatingControl
          Left = 16
          Top = 84
          Width = 330
          Height = 32
          Caption = 'Not rated yet'
          PlaceholderValue = 4
          TabOrder = 1
        end
      end
      object cardSuggest: TW11Card
        Left = 422
        Top = 196
        Width = 370
        Height = 132
        object Suggest1: TW11AutoSuggestBox
          Left = 16
          Top = 16
          Width = 338
          Height = 60
          Header = 'Find a fruit'
          PlaceholderText = 'Type ap, be, ch ...'
          Suggestions.Strings = (
            'Apple'
            'Apricot'
            'Banana'
            'Blackberry'
            'Blueberry'
            'Cherry'
            'Grape'
            'Peach'
            'Pear')
          TabOrder = 0
          OnQuerySubmitted = Suggest1QuerySubmitted
        end
        object tbSuggest: TW11TextBlock
          Left = 16
          Top = 92
          Width = 338
          Height = 20
          Caption = 'Pick a suggestion or press Enter'
          Foreground = tcSecondary
        end
      end
      object cardSelectors: TW11Card
        Left = 32
        Top = 344
        Width = 760
        Height = 168
        object Breadcrumb1: TW11BreadcrumbBar
          Left = 8
          Top = 8
          Width = 744
          Height = 40
          Align = alNone
          ParentShowHint = False
          ShowHint = True
          Items = <
            item
              Caption = 'Home'
            end
            item
              Caption = 'Documents'
            end
            item
              Caption = 'Projects'
            end
            item
              Caption = 'Delphi 6'
            end>
          TabOrder = 0
          OnItemClick = Breadcrumb1ItemClick
        end
        object Selector1: TW11SelectorBar
          Left = 8
          Top = 60
          Width = 744
          Height = 40
          Align = alNone
          ParentShowHint = False
          ShowHint = True
          ItemIndex = 0
          Items = <
            item
              Caption = 'Recent'
            end
            item
              Caption = 'Shared'
              Icon = 59181
            end
            item
              Caption = 'Favorites'
              Icon = 59188
            end>
          TabOrder = 1
        end
        object Segmented1: TW11Segmented
          Left = 16
          Top = 116
          Width = 320
          Height = 36
          ParentShowHint = False
          ShowHint = True
          ItemIndex = 1
          Items = <
            item
              Caption = 'Day'
            end
            item
              Caption = 'Week'
            end
            item
              Caption = 'Month'
            end>
          TabOrder = 2
        end
      end
      object cardPeople: TW11Card
        Left = 32
        Top = 528
        Width = 760
        Height = 104
        object Badge1: TW11InfoBadge
          Left = 16
          Top = 44
          Width = 6
          Height = 6
        end
        object Badge2: TW11InfoBadge
          Left = 40
          Top = 39
          Width = 16
          Height = 16
          Value = 8
        end
        object Badge3: TW11InfoBadge
          Left = 72
          Top = 39
          Width = 31
          Height = 16
          Severity = bsCritical
          Value = 120
        end
        object Person1: TW11PersonPicture
          Left = 136
          Top = 12
          Width = 80
          Height = 80
          Badge = 3
          DisplayName = 'Ada Lovelace'
        end
        object Person2: TW11PersonPicture
          Left = 236
          Top = 12
          Width = 80
          Height = 80
        end
        object tbPeople: TW11TextBlock
          Left = 340
          Top = 42
          Width = 400
          Height = 20
          Caption = 'Info badges and person pictures'
          Foreground = tcSecondary
        end
      end
    end
    object PagePickers: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbPickersTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Date and time'
        TextStyle = txTitle
      end
      object cardCalendar: TW11Card
        Left = 32
        Top = 80
        Width = 340
        Height = 400
        object tbCalendar: TW11TextBlock
          Left = 16
          Top = 12
          Width = 300
          Height = 20
          Caption = 'Calendar view'
          TextStyle = txBodyStrong
        end
        object Calendar1: TW11CalendarView
          Left = 20
          Top = 44
          Width = 300
          Height = 340
          TabOrder = 0
          OnChange = Calendar1Change
        end
      end
      object cardDateTime: TW11Card
        Left = 392
        Top = 80
        Width = 400
        Height = 400
        object tbDateTime: TW11TextBlock
          Left = 16
          Top = 12
          Width = 360
          Height = 20
          Caption = 'Pickers'
          TextStyle = txBodyStrong
        end
        object DatePicker1: TW11CalendarDatePicker
          Left = 16
          Top = 44
          Width = 260
          Height = 60
          Header = 'Date'
          TabOrder = 0
          OnChange = DatePicker1Change
        end
        object TimePicker1: TW11TimePicker
          Left = 16
          Top = 124
          Width = 260
          Height = 60
          Header = 'Time'
          TabOrder = 1
        end
        object TimePicker24: TW11TimePicker
          Left = 16
          Top = 204
          Width = 260
          Height = 60
          ClockIdentifier = ci24Hour
          Header = 'Time, 24 hours, 5 minute steps'
          MinuteIncrement = 5
          TabOrder = 2
        end
        object tbPicked: TW11TextBlock
          Left = 16
          Top = 288
          Width = 360
          Height = 20
          Caption = 'Pick a date'
          Foreground = tcSecondary
        end
      end
    end
    object PageCollections: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbCollectionsTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Collections'
        TextStyle = txTitle
      end
      object cardList: TW11Card
        Left = 32
        Top = 80
        Width = 370
        Height = 420
        object tbList: TW11TextBlock
          Left = 16
          Top = 12
          Width = 330
          Height = 20
          Caption = 'List view'
          TextStyle = txBodyStrong
        end
        object ListView1: TW11ListView
          Left = 8
          Top = 40
          Width = 354
          Height = 300
          ItemIndex = 0
          Items = <
            item
              Badge = 12
              Caption = 'Inbox'
              Description = 'Twelve new messages'
              Icon = 59157
            end
            item
              Badge = 0
              Caption = 'Calendar'
              Description = 'Meeting at 10:00'
              Icon = 59271
            end
            item
              Caption = 'Contacts'
              Description = 'Everyone you know'
              Icon = 59259
            end
            item
              Caption = 'Documents'
              Description = 'Edited today'
              Icon = 59557
            end
            item
              Caption = 'Pictures'
              Description = 'Holidays, family'
              Icon = 59675
            end
            item
              Caption = 'Music'
              Description = 'Playlists'
              Icon = 59606
            end
            item
              Caption = 'Settings'
              Description = 'Not available'
              Enabled = False
              Icon = 59155
            end>
          Pictures = <>
          TabOrder = 0
          OnChange = ListView1Change
        end
        object tsMultiple: TW11ToggleSwitch
          Left = 16
          Top = 356
          Width = 330
          Height = 32
          Caption = 'Multiple selection'
          TabOrder = 1
          OnChange = tsMultipleChange
        end
      end
      object cardTree: TW11Card
        Left = 422
        Top = 80
        Width = 370
        Height = 420
        object tbTree: TW11TextBlock
          Left = 16
          Top = 12
          Width = 330
          Height = 20
          Caption = 'Tree view'
          TextStyle = txBodyStrong
        end
        object TreeView1: TW11TreeView
          Left = 8
          Top = 40
          Width = 354
          Height = 340
          Lines.Strings = (
            'Documents|Folder'
            #9'Work|Folder'
            #9#9'Report.docx|Document'
            #9#9'Plan.xlsx|Document'
            #9'Personal|Folder'
            'Pictures|Photo'
            #9'Holidays|Folder'
            #9'Family|Folder'
            'Music|Music'
            #9'Playlists|List')
          TabOrder = 0
        end
      end
      object tbCollectionsStatus: TW11TextBlock
        Left = 32
        Top = 516
        Width = 760
        Height = 20
        Caption = 'Pick an item.'
        Foreground = tcSecondary
      end
    end
    object PageLayout2: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      DesignSize = (
        820
        632)
      object tbLayout2Title: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Settings and panes'
        TextStyle = txTitle
      end
      object ScrollLayout: TW11ScrollViewer
        Left = 32
        Top = 80
        Width = 776
        Height = 540
        Anchors = [akLeft, akTop, akRight, akBottom]
        object scSound: TW11SettingsCard
          Left = 0
          Top = 0
          Width = 760
          Height = 68
          Description = 'Volume and output device'
          Header = 'Sound'
          Icon = 59239
          TabOrder = 0
          object tsSound: TW11ToggleSwitch
            Left = 640
            Top = 18
            Width = 104
            Height = 32
            IsOn = True
            OnText = 'On'
            OffText = 'Off'
            TabOrder = 0
          end
        end
        object scLanguage: TW11SettingsCard
          Left = 0
          Top = 76
          Width = 760
          Height = 68
          Description = 'The language of the program'
          Header = 'Language'
          Icon = 59252
          TabOrder = 1
          object cbLanguage: TW11ComboBox
            Left = 584
            Top = 18
            Width = 160
            Height = 32
            ItemIndex = 0
            Items.Strings = (
              'English'
              'Greek')
            TabOrder = 0
          end
        end
        object scAbout2: TW11SettingsCard
          Left = 0
          Top = 152
          Width = 760
          Height = 68
          Description = 'Version and licence'
          Header = 'About'
          Icon = 59718
          IsClickEnabled = True
          TabOrder = 2
          OnClick = scAbout2Click
        end
        object seNotify: TW11SettingsExpander
          Left = 0
          Top = 228
          Width = 760
          Height = 68
          Caption = 'Notifications'
          Description = 'Alerts from apps and the system'
          ExpandedHeight = 181
          Icon = 59581
          TabOrder = 3
          HeaderControl = tsNotify
          object tsNotify: TW11ToggleSwitch
            Left = 600
            Top = 18
            Width = 104
            Height = 32
            IsOn = True
            OnText = 'On'
            OffText = 'Off'
            TabOrder = 0
          end
          object scBanners: TW11SettingsCard
            Left = 0
            Top = 68
            Width = 760
            Height = 56
            Header = 'Show banners'
            TabOrder = 1
            object tsBanners: TW11ToggleSwitch
              Left = 600
              Top = 12
              Width = 104
              Height = 32
              IsOn = True
              TabOrder = 0
            end
          end
          object scSoundRow: TW11SettingsCard
            Left = 0
            Top = 124
            Width = 760
            Height = 56
            Header = 'Play a sound'
            TabOrder = 2
            object tsSoundRow: TW11ToggleSwitch
              Left = 600
              Top = 12
              Width = 104
              Height = 32
              TabOrder = 0
            end
          end
        end
        object dvPanes: TW11Divider
          Left = 0
          Top = 312
          Width = 760
          Height = 20
          Caption = 'Split view'
        end
        object Split1: TW11SplitView
          Left = 0
          Top = 340
          Width = 760
          Height = 220
          DisplayMode = sdCompactOverlay
          Pane = Split1Pane
          PaneWidth = 280
          object tbSplitContent: TW11TextBlock
            Left = 64
            Top = 16
            Width = 680
            Height = 20
            Caption = 'The content: the pane opens over it.'
          end
          object btnPane: TW11Button
            Left = 64
            Top = 52
            Width = 140
            Height = 32
            Caption = 'Toggle pane'
            TabOrder = 0
            OnClick = btnPaneClick
          end
          object Split1Pane: TW11Card
            Left = 0
            Top = 0
            Width = 48
            Height = 220
            ShowBorder = False
            Surface = sfTransparent
            object tbPaneTitle: TW11TextBlock
              Left = 16
              Top = 16
              Width = 240
              Height = 28
              Caption = 'Pane'
              TextStyle = txSubtitle
            end
          end
        end
      end
    end
    object PageDialogs: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbDialogsTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Dialogs and tips'
        TextStyle = txTitle
      end
      object cardDialogs: TW11Card
        Left = 32
        Top = 80
        Width = 760
        Height = 100
        object tbDialogs: TW11TextBlock
          Left = 16
          Top = 12
          Width = 400
          Height = 20
          Caption = 'Content dialogs'
          TextStyle = txBodyStrong
        end
        object btnContentDialog: TW11Button
          Left = 16
          Top = 48
          Width = 160
          Height = 32
          Caption = 'Content dialog'
          TabOrder = 0
          OnClick = btnContentDialogClick
        end
        object btnMessageDialog: TW11Button
          Left = 188
          Top = 48
          Width = 160
          Height = 32
          Caption = 'Message dialog'
          TabOrder = 1
          OnClick = btnMessageDialogClick
        end
        object tbDialogResult: TW11TextBlock
          Left = 364
          Top = 54
          Width = 380
          Height = 20
          Caption = 'No dialog shown yet'
          Foreground = tcSecondary
        end
      end
      object cardTips: TW11Card
        Left = 32
        Top = 196
        Width = 760
        Height = 100
        object tbTips: TW11TextBlock
          Left = 16
          Top = 12
          Width = 400
          Height = 20
          Caption = 'Teaching tip'
          TextStyle = txBodyStrong
        end
        object btnTip: TW11Button
          Left = 16
          Top = 48
          Width = 160
          Height = 32
          Caption = 'Show the tip'
          TabOrder = 0
          OnClick = btnTipClick
        end
        object btnTipTarget: TW11Button
          Left = 300
          Top = 48
          Width = 120
          Height = 32
          Caption = 'Save'
          Icon = 59214
          TabOrder = 1
        end
      end
      object DialogContent: TW11Card
        Left = 32
        Top = 312
        Width = 400
        Height = 110
        ShowBorder = False
        Surface = sfTransparent
        object tbDialogContent: TW11TextBlock
          Left = 0
          Top = 0
          Width = 400
          Height = 40
          Caption = 'Do you want to save the changes to Document 1?'
          WordWrap = True
        end
        object txtDialogName: TW11TextBox
          Left = 0
          Top = 44
          Width = 400
          Height = 60
          Header = 'File name'
          PlaceholderText = 'Document 1'
          TabOrder = 0
        end
      end
    end
    object PageExtras: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbExtrasTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Ranges, pages and charts'
        TextStyle = txTitle
      end
      object cardMenuBar: TW11Card
        Left = 32
        Top = 80
        Width = 760
        Height = 56
        object MenuBar1: TW11MenuBar
          Left = 8
          Top = 8
          Width = 744
          Height = 40
          Align = alNone
          Menu = MainMenu1
        end
      end
      object cardRanges: TW11Card
        Left = 32
        Top = 152
        Width = 370
        Height = 232
        object tbRanges: TW11TextBlock
          Left = 16
          Top = 12
          Width = 300
          Height = 20
          Caption = 'Range selector and vertical slider'
          TextStyle = txBodyStrong
        end
        object Range1: TW11RangeSelector
          Left = 16
          Top = 44
          Width = 260
          Height = 40
          RangeEnd = 70
          RangeStart = 20
          TabOrder = 0
          OnChange = Range1Change
        end
        object tbRange: TW11TextBlock
          Left = 16
          Top = 92
          Width = 260
          Height = 20
          Caption = '20 - 70'
          Foreground = tcSecondary
        end
        object VSlider1: TW11Slider
          Left = 300
          Top = 40
          Width = 40
          Height = 176
          Orientation = orVertical
          Position = 60
          TabOrder = 1
          TickFrequency = 20
        end
        object Pips1: TW11PipsPager
          Left = 16
          Top = 172
          Width = 240
          Height = 32
          ButtonVisibility = pbVisible
          NumberOfPages = 8
          SelectedPageIndex = 2
          TabOrder = 2
        end
      end
      object cardRadios: TW11Card
        Left = 422
        Top = 152
        Width = 370
        Height = 232
        object Radios1: TW11RadioButtons
          Left = 16
          Top = 12
          Width = 338
          Height = 140
          ParentShowHint = False
          ShowHint = True
          Header = 'Pick a colour'
          ItemIndex = 1
          Items = <
            item
              Caption = 'Red'
            end
            item
              Caption = 'Green'
            end
            item
              Caption = 'Blue'
            end
            item
              Caption = 'Yellow'
            end
            item
              Caption = 'Purple'
            end>
          MaxColumns = 2
          TabOrder = 0
        end
        object Skeleton1: TW11Skeleton
          Left = 16
          Top = 160
          Width = 338
          Height = 56
        end
      end
      object cardCharts: TW11Card
        Left = 32
        Top = 400
        Width = 760
        Height = 260
        object Chart1: TW11Chart
          Left = 8
          Top = 8
          Width = 400
          Height = 244
          ParentShowHint = False
          ShowHint = True
          Categories.Strings = (
            'Jan'
            'Feb'
            'Mar'
            'Apr'
            'May'
            'Jun')
          Kind = ckArea
          Series = <
            item
              Caption = 'Sales'
              Data = '12, 19, 15, 25, 22, 30'
            end
            item
              Caption = 'Costs'
              Data = '8, 11, 13, 14, 18, 17'
            end>
        end
        object Chart2: TW11Chart
          Left = 416
          Top = 8
          Width = 336
          Height = 180
          ParentShowHint = False
          ShowHint = True
          Categories.Strings = (
            'Q1'
            'Q2'
            'Q3'
            'Q4')
          Kind = ckBar
          Series = <
            item
              Caption = '2025'
              Data = '40, 55, 48, 70'
            end
            item
              Caption = '2026'
              Data = '45, 60, 62, 80'
            end>
        end
        object Spark1: TW11Sparkline
          Left = 424
          Top = 204
          Width = 150
          Height = 40
          Data = '3, 5, 4, 8, 6, 9, 7, 11'
        end
        object Spark2: TW11Sparkline
          Left = 592
          Top = 204
          Width = 150
          Height = 40
          Data = '9, 7, 8, 5, 6, 4, 5, 3'
          Kind = ckArea
        end
      end
    end
    object PageGrids: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbGridsTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Grids'
        TextStyle = txTitle
      end
      object cardGridView: TW11Card
        Left = 32
        Top = 80
        Width = 470
        Height = 280
        object GridView1: TW11GridView
          Left = 8
          Top = 8
          Width = 454
          Height = 264
          ItemIndex = 0
          Items = <
            item
              Caption = 'Mail'
              Description = 'Twelve new'
              Icon = 59157
            end
            item
              Caption = 'Calendar'
              Description = 'Two events'
              Icon = 59271
            end
            item
              Caption = 'People'
              Icon = 59259
            end
            item
              Caption = 'Documents'
              Icon = 59557
            end
            item
              Caption = 'Photos'
              Icon = 59675
            end
            item
              Caption = 'Music'
              Icon = 59606
            end>
          Pictures = <>
          TabOrder = 0
          TileHeight = 120
          TileWidth = 140
        end
      end
      object cardFlip: TW11Card
        Left = 522
        Top = 80
        Width = 270
        Height = 280
        object FlipView1: TW11FlipView
          Left = 8
          Top = 8
          Width = 254
          Height = 264
          Items = <
            item
              Caption = 'Welcome'
              Description = 'Swipe through the pages with the arrows or the wheel.'
              Icon = 59407
            end
            item
              Caption = 'Pictures'
              Description = 'Give the items pictures (Pictures) and they fill the page.'
              Icon = 59675
            end
            item
              Caption = 'Done'
              Description = 'The pips at the bottom jump to a page.'
              Icon = 59198
            end>
          Pictures = <>
          TabOrder = 0
        end
      end
      object cardDataGrid: TW11Card
        Left = 32
        Top = 376
        Width = 760
        Height = 280
        object DataGrid1: TW11DataGrid
          Left = 8
          Top = 8
          Width = 744
          Height = 264
          AlternatingRows = True
          Columns = <
            item
              Caption = 'Name'
              Width = 220
            end
            item
              Caption = 'Kind'
              Width = 140
            end
            item
              Alignment = taRightJustify
              Caption = 'Size'
              Width = 100
            end
            item
              Caption = 'Modified'
              Width = 140
            end
            item
              Caption = 'Owner'
              ReadOnly = True
              Width = 140
            end>
          TabOrder = 0
        end
      end
    end
    object PageColorTokens: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbColorTokensTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Colours and tokens'
        TextStyle = txTitle
      end
      object cardColorPicker: TW11Card
        Left = 32
        Top = 80
        Width = 370
        Height = 560
        object tbColorPicker: TW11TextBlock
          Left = 16
          Top = 12
          Width = 330
          Height = 20
          Caption = 'Colour picker'
          TextStyle = txBodyStrong
        end
        object ColorPicker1: TW11ColorPicker
          Left = 16
          Top = 44
          Width = 338
          Height = 500
          Color = 13924352
          TabOrder = 0
          OnColorChanged = ColorPicker1ColorChanged
        end
      end
      object cardColorButton: TW11Card
        Left = 422
        Top = 80
        Width = 370
        Height = 180
        object tbColorButton: TW11TextBlock
          Left = 16
          Top = 12
          Width = 330
          Height = 20
          Caption = 'Colour picker button'
          TextStyle = txBodyStrong
        end
        object ColorButton1: TW11ColorPickerButton
          Left = 16
          Top = 44
          Width = 338
          Height = 60
          Color = clNavy
          Header = 'Accent'
          IsAlphaEnabled = True
          TabOrder = 0
          OnColorChanged = ColorButton1ColorChanged
        end
        object tbColorChosen: TW11TextBlock
          Left = 16
          Top = 124
          Width = 338
          Height = 20
          Caption = 'Pick a colour'
          Foreground = tcSecondary
        end
      end
      object cardTokens: TW11Card
        Left = 422
        Top = 276
        Width = 370
        Height = 200
        object Tokens1: TW11TokenizingTextBox
          Left = 16
          Top = 16
          Width = 338
          Height = 87
          Header = 'Recipients'
          PlaceholderText = 'Type a name, then Enter or a comma'
          Suggestions.Strings = (
            'Ada Lovelace'
            'Alan Turing'
            'Grace Hopper'
            'Guido van Rossum'
            'Linus Torvalds'
            'Margaret Hamilton'
            'Niklaus Wirth')
          TabOrder = 0
          OnChange = Tokens1Change
          Tokens.Strings = (
            'Ada Lovelace'
            'Niklaus Wirth')
        end
        object tbTokens: TW11TextBlock
          Left = 16
          Top = 160
          Width = 338
          Height = 20
          Caption = '2 recipients'
          Foreground = tcSecondary
        end
      end
    end
    object PageFlyouts: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbFlyoutsTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Flyouts and notifications'
        TextStyle = txTitle
      end
      object cardFlyout: TW11Card
        Left = 32
        Top = 80
        Width = 760
        Height = 100
        object tbFlyout: TW11TextBlock
          Left = 16
          Top = 12
          Width = 400
          Height = 20
          Caption = 'Flyout'
          TextStyle = txBodyStrong
        end
        object btnFlyout: TW11Button
          Left = 16
          Top = 48
          Width = 160
          Height = 32
          Caption = 'Rename...'
          TabOrder = 0
          OnClick = btnFlyoutClick
        end
        object tbFlyoutResult: TW11TextBlock
          Left = 192
          Top = 54
          Width = 540
          Height = 20
          Caption = 'The flyout holds a designed card'
          Foreground = tcSecondary
        end
      end
      object cardNotes: TW11Card
        Left = 32
        Top = 196
        Width = 760
        Height = 100
        object tbNotes: TW11TextBlock
          Left = 16
          Top = 12
          Width = 400
          Height = 20
          Caption = 'Notifications'
          TextStyle = txBodyStrong
        end
        object btnNoteInfo: TW11Button
          Left = 16
          Top = 48
          Width = 130
          Height = 32
          Caption = 'Information'
          TabOrder = 0
          OnClick = btnNoteClick
        end
        object btnNoteSuccess: TW11Button
          Tag = 1
          Left = 156
          Top = 48
          Width = 130
          Height = 32
          Caption = 'Success'
          TabOrder = 1
          OnClick = btnNoteClick
        end
        object btnNoteWarning: TW11Button
          Tag = 2
          Left = 296
          Top = 48
          Width = 130
          Height = 32
          Caption = 'Warning'
          TabOrder = 2
          OnClick = btnNoteClick
        end
        object btnNoteError: TW11Button
          Tag = 3
          Left = 436
          Top = 48
          Width = 130
          Height = 32
          Caption = 'Error'
          TabOrder = 3
          OnClick = btnNoteClick
        end
      end
      object cardShell: TW11Card
        Left = 32
        Top = 312
        Width = 760
        Height = 196
        object tbShell: TW11TextBlock
          Left = 16
          Top = 12
          Width = 400
          Height = 20
          Caption = 'Taskbar and notification area'
          TextStyle = txBodyStrong
        end
        object cbTaskbar: TW11ComboBox
          Left = 16
          Top = 44
          Width = 220
          Height = 32
          ItemIndex = 0
          Items.Strings = (
            'No progress'
            'Indeterminate'
            'Normal, 40 %'
            'Error'
            'Paused')
          TabOrder = 0
          OnChange = cbTaskbarChange
        end
        object tsTray: TW11ToggleSwitch
          Left = 260
          Top = 44
          Width = 300
          Height = 32
          Caption = 'Icon in the notification area'
          TabOrder = 1
          OnChange = tsTrayChange
        end
        object tsMinimizeToTray: TW11ToggleSwitch
          Left = 260
          Top = 88
          Width = 300
          Height = 32
          Caption = 'Minimize to the notification area'
          TabOrder = 2
          OnChange = tsTrayChange
        end
        object btnJumpList: TW11Button
          Left = 16
          Top = 140
          Width = 220
          Height = 32
          Caption = 'Apply the jump list'
          TabOrder = 3
          OnClick = btnJumpListClick
        end
        object tbJumpList: TW11TextBlock
          Left = 260
          Top = 146
          Width = 480
          Height = 20
          Caption = 
            'Right-click the program on the taskbar; hover it for the thumbna' +
            'il buttons'
          Foreground = tcSecondary
        end
      end
      object FlyoutContent: TW11Card
        Left = 32
        Top = 472
        Width = 300
        Height = 140
        ShowBorder = False
        Surface = sfTransparent
        object tbFlyoutContent: TW11TextBlock
          Left = 0
          Top = 0
          Width = 300
          Height = 20
          Caption = 'Rename the file'
          TextStyle = txBodyStrong
        end
        object txtFlyoutName: TW11TextBox
          Left = 0
          Top = 28
          Width = 300
          Height = 60
          Header = 'Name'
          TabOrder = 0
          Text = 'Report.docx'
        end
        object btnFlyoutOk: TW11Button
          Left = 180
          Top = 100
          Width = 120
          Height = 32
          Caption = 'Rename'
          Kind = bkAccent
          TabOrder = 1
          OnClick = btnFlyoutOkClick
        end
      end
    end
    object PagePanels: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbPanelsTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Panels'
        TextStyle = txTitle
      end
      object cardStack: TW11Card
        Left = 32
        Top = 80
        Width = 240
        Height = 200
        object tbStack: TW11TextBlock
          Left = 12
          Top = 8
          Width = 216
          Height = 20
          Caption = 'Stack panel'
          TextStyle = txBodyStrong
        end
        object Stack1: TW11StackPanel
          Left = 12
          Top = 36
          Width = 216
          Height = 152
          object btnStack1: TW11Button
            Left = 0
            Top = 0
            Width = 216
            Height = 32
            Caption = 'First'
            TabOrder = 0
          end
          object btnStack2: TW11Button
            Left = 0
            Top = 40
            Width = 216
            Height = 32
            Caption = 'Second'
            TabOrder = 1
          end
          object btnStack3: TW11Button
            Left = 0
            Top = 80
            Width = 216
            Height = 32
            Caption = 'Third'
            TabOrder = 2
          end
        end
      end
      object cardWrap: TW11Card
        Left = 288
        Top = 80
        Width = 240
        Height = 200
        object tbWrap: TW11TextBlock
          Left = 12
          Top = 8
          Width = 216
          Height = 20
          Caption = 'Wrap panel'
          TextStyle = txBodyStrong
        end
        object Wrap1: TW11WrapPanel
          Left = 12
          Top = 36
          Width = 216
          Height = 152
          object btnWrap1: TW11Button
            Left = 0
            Top = 0
            Width = 64
            Height = 32
            Caption = 'Red'
            TabOrder = 0
          end
          object btnWrap2: TW11Button
            Left = 72
            Top = 0
            Width = 80
            Height = 32
            Caption = 'Orange'
            TabOrder = 1
          end
          object btnWrap3: TW11Button
            Left = 160
            Top = 0
            Width = 56
            Height = 32
            Caption = 'Tan'
            TabOrder = 2
          end
          object btnWrap4: TW11Button
            Left = 0
            Top = 40
            Width = 72
            Height = 32
            Caption = 'Green'
            TabOrder = 3
          end
          object btnWrap5: TW11Button
            Left = 80
            Top = 40
            Width = 64
            Height = 32
            Caption = 'Blue'
            TabOrder = 4
          end
          object btnWrap6: TW11Button
            Left = 0
            Top = 80
            Width = 80
            Height = 32
            Caption = 'Purple'
            TabOrder = 5
          end
        end
      end
      object cardUniform: TW11Card
        Left = 544
        Top = 80
        Width = 248
        Height = 200
        object tbUniform: TW11TextBlock
          Left = 12
          Top = 8
          Width = 224
          Height = 20
          Caption = 'Uniform grid'
          TextStyle = txBodyStrong
        end
        object Uniform1: TW11UniformGrid
          Left = 12
          Top = 36
          Width = 224
          Height = 152
          Columns = 3
          object btnUni1: TW11Button
            Left = 0
            Top = 0
            Width = 69
            Height = 72
            Caption = '1'
            TabOrder = 0
          end
          object btnUni2: TW11Button
            Left = 77
            Top = 0
            Width = 70
            Height = 72
            Caption = '2'
            TabOrder = 1
          end
          object btnUni3: TW11Button
            Left = 155
            Top = 0
            Width = 69
            Height = 72
            Caption = '3'
            TabOrder = 2
          end
          object btnUni4: TW11Button
            Left = 0
            Top = 80
            Width = 69
            Height = 72
            Caption = '4'
            TabOrder = 3
          end
          object btnUni5: TW11Button
            Left = 77
            Top = 80
            Width = 70
            Height = 72
            Caption = '5'
            TabOrder = 4
          end
          object btnUni6: TW11Button
            Left = 155
            Top = 80
            Width = 69
            Height = 72
            Caption = '6'
            TabOrder = 5
          end
        end
      end
      object cardGrid: TW11Card
        Left = 32
        Top = 296
        Width = 480
        Height = 160
        object tbGridTitle: TW11TextBlock
          Left = 12
          Top = 8
          Width = 456
          Height = 20
          Caption = 'Grid: Auto | * | 2*'
          TextStyle = txBodyStrong
        end
        object Grid1: TW11Grid
          Left = 12
          Top = 36
          Width = 456
          Height = 112
          Cells = <
            item
              ColumnSpan = 3
              Control = btnGridWide
              HorzAlign = chCenter
              Row = 1
              VertAlign = cvCenter
            end>
          ColumnDefinitions = <
            item
              Kind = gsAuto
            end
            item
            end
            item
              Value = 2
            end>
          ColumnSpacing = 8
          RowDefinitions = <
            item
              Kind = gsAuto
            end
            item
            end>
          RowSpacing = 8
          object tbGridName: TW11TextBlock
            Left = 0
            Top = 0
            Width = 44
            Height = 20
            Caption = 'Name'
          end
          object txtGrid1: TW11TextBox
            Left = 52
            Top = 0
            Width = 132
            Height = 32
            PlaceholderText = 'One star'
            TabOrder = 0
          end
          object txtGrid2: TW11TextBox
            Left = 192
            Top = 0
            Width = 264
            Height = 32
            PlaceholderText = 'Two stars'
            TabOrder = 1
          end
          object btnGridWide: TW11Button
            Left = 168
            Top = 60
            Width = 120
            Height = 32
            Caption = 'Spans three'
            TabOrder = 2
          end
        end
      end
      object Headered1: TW11HeaderedContent
        Left = 528
        Top = 296
        Width = 264
        Height = 160
        Padding.Left = 12
        Padding.Top = 12
        Padding.Right = 12
        ShowBorder = True
        Surface = sfCard
        Header = 'Headered content'
        object txtHeadered: TW11TextBox
          Left = 12
          Top = 39
          Width = 240
          Height = 32
          Align = alTop
          PlaceholderText = 'The content'
          TabOrder = 0
        end
      end
      object Viewbox1: TW11Viewbox
        Left = 32
        Top = 472
        Width = 240
        Height = 160
        ShowBorder = True
        Surface = sfCardSecondary
        object cardScaled: TW11Card
          Left = 0
          Top = 0
          Width = 160
          Height = 80
          object tbScaled: TW11TextBlock
            Left = 12
            Top = 8
            Width = 136
            Height = 20
            Caption = 'Scaled to fit'
            SystemFont = False
          end
          object btnScaled: TW11Button
            Left = 12
            Top = 38
            Width = 100
            Height = 30
            Caption = 'Button'
            SystemFont = False
            TabOrder = 0
          end
        end
      end
      object Image1: TW11Image
        Left = 288
        Top = 472
        Width = 240
        Height = 160
        Radius = 8
        Stretch = isUniformToFill
      end
      object Shadow1: TW11ShadowPanel
        Left = 544
        Top = 456
        Width = 248
        Height = 180
        object tbShadow: TW11TextBlock
          Left = 32
          Top = 28
          Width = 180
          Height = 20
          Caption = 'A card with a shadow'
        end
      end
    end
    object PageTextInput: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbTextInputTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'More text input'
        TextStyle = txTitle
      end
      object cardTextArea: TW11Card
        Left = 32
        Top = 80
        Width = 370
        Height = 420
        object TextArea1: TW11TextArea
          Left = 16
          Top = 16
          Width = 338
          Height = 200
          Header = 'Notes'
          Lines.Strings = (
            'A text area holds several lines.'
            
              'Long lines wrap at the edge, and when there are more lines than ' +
              'fit, Windows 11'#39's thin scroll bar appears at the right.'
            ''
            'Enter starts a new line; Tab moves to the next control.')
          TabOrder = 0
          OnChange = TextArea1Change
        end
        object TextArea2: TW11TextArea
          Left = 16
          Top = 232
          Width = 338
          Height = 140
          Header = 'Description'
          PlaceholderText = 'Write a few lines about the item'
          TabOrder = 1
        end
        object tbLines: TW11TextBlock
          Left = 16
          Top = 384
          Width = 338
          Height = 20
          Caption = '4 lines'
          Foreground = tcSecondary
        end
      end
      object cardHotkey: TW11Card
        Left = 422
        Top = 80
        Width = 370
        Height = 200
        object Hotkey1: TW11HotkeyBox
          Left = 16
          Top = 16
          Width = 338
          Height = 60
          Header = 'Save shortcut'
          PlaceholderText = 'Press a shortcut'
          ShortCut = 24659
          TabOrder = 0
          OnChange = Hotkey1Change
        end
        object Hotkey2: TW11HotkeyBox
          Left = 16
          Top = 88
          Width = 338
          Height = 60
          Header = 'Open shortcut'
          PlaceholderText = 'Press a shortcut'
          TabOrder = 1
        end
        object tbHotkey: TW11TextBlock
          Left = 16
          Top = 160
          Width = 338
          Height = 20
          Caption = 'Click a box and press keys'
          Foreground = tcSecondary
        end
      end
      object cardDateRange: TW11Card
        Left = 422
        Top = 296
        Width = 370
        Height = 132
        object DateRange1: TW11DateRangePicker
          Left = 16
          Top = 16
          Width = 338
          Height = 60
          Header = 'Stay'
          TabOrder = 0
          OnChange = DateRange1Change
        end
        object tbDateRange: TW11TextBlock
          Left = 16
          Top = 92
          Width = 338
          Height = 20
          Caption = 'Pick the first and the last day'
          Foreground = tcSecondary
        end
      end
      object cardEditCombo: TW11Card
        Left = 422
        Top = 444
        Width = 370
        Height = 132
        object EditCombo1: TW11EditableComboBox
          Left = 16
          Top = 16
          Width = 338
          Height = 60
          Header = 'Font size (type or pick)'
          ItemIndex = 4
          Items.Strings = (
            '8'
            '9'
            '10'
            '11'
            '12'
            '14'
            '16'
            '18'
            '24'
            '36')
          TabOrder = 0
          Text = '12'
          OnTextSubmitted = EditCombo1TextSubmitted
        end
        object tbEditCombo: TW11TextBlock
          Left = 16
          Top = 92
          Width = 338
          Height = 20
          Caption = 'Type a size and press Enter'
          Foreground = tcSecondary
        end
      end
    end
    object PageCommands: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbCommandsTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Commands'
        TextStyle = txTitle
      end
      object TabbedBar1: TW11TabbedCommandBar
        Left = 32
        Top = 80
        Width = 760
        Height = 96
        Align = alNone
        Tabs = <
          item
            Caption = 'Home'
            Items = <
              item
                Caption = 'Paste'
                Icon = 59263
              end
              item
                Caption = 'Cut'
                Icon = 59590
              end
              item
                Caption = 'Copy'
                Icon = 59592
              end
              item
                Separator = True
              end
              item
                Caption = 'Undo'
                Icon = 59303
              end
              item
                Caption = 'Redo'
                Icon = 59302
              end>
          end
          item
            Caption = 'Insert'
            Items = <
              item
                Caption = 'Picture'
                Icon = 59315
              end
              item
                Caption = 'Link'
                Icon = 59163
              end>
          end
          item
            Caption = 'View'
            Items = <
              item
                Caption = 'Font'
                Icon = 59602
              end
              item
                Caption = 'Print'
                Icon = 59209
              end>
          end>
        OnItemClick = TabbedBar1ItemClick
      end
      object cardPalette: TW11Card
        Left = 32
        Top = 192
        Width = 760
        Height = 120
        object tbPalette: TW11TextBlock
          Left = 16
          Top = 12
          Width = 600
          Height = 20
          Caption = 'Command palette: press Ctrl+Shift+P, or the button'
          TextStyle = txBodyStrong
        end
        object btnPalette: TW11Button
          Left = 16
          Top = 48
          Width = 200
          Height = 32
          Caption = 'Open the command palette'
          Kind = bkAccent
          TabOrder = 0
          OnClick = btnPaletteClick
        end
        object tbCommandResult: TW11TextBlock
          Left = 232
          Top = 54
          Width = 500
          Height = 20
          Caption = 'No command run yet'
          Foreground = tcSecondary
        end
      end
    end
    object PagePaging: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbPagingTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Pages, chips and steps'
        TextStyle = txTitle
      end
      object cardPager: TW11Card
        Left = 32
        Top = 80
        Width = 760
        Height = 160
        object Pager1: TW11Pager
          Left = 16
          Top = 12
          Width = 728
          Height = 40
          ParentShowHint = False
          ShowHint = True
          NumberOfPages = 20
          PrefixText = 'Page'
          SelectedPageIndex = 9
          SuffixText = 'of %d'
          TabOrder = 0
          OnChange = Pager1Change
        end
        object Pager2: TW11Pager
          Left = 16
          Top = 60
          Width = 728
          Height = 40
          ParentShowHint = False
          ShowHint = True
          DisplayMode = pdNumberBox
          NumberOfPages = 20
          PrefixText = 'Page'
          SelectedPageIndex = 9
          SuffixText = 'of %d'
          TabOrder = 1
          OnChange = Pager2Change
        end
        object tbPage: TW11TextBlock
          Left = 16
          Top = 116
          Width = 728
          Height = 20
          Caption = 'Page 10 of 20'
          Foreground = tcSecondary
        end
      end
      object cardChips: TW11Card
        Left = 32
        Top = 256
        Width = 760
        Height = 120
        object Chips1: TW11ChipGroup
          Left = 16
          Top = 12
          Width = 728
          Height = 36
          ParentShowHint = False
          ShowHint = True
          ItemIndex = 0
          Items = <
            item
              Caption = 'All'
            end
            item
              Caption = 'Documents'
            end
            item
              Caption = 'Pictures'
            end
            item
              Caption = 'Music'
            end
            item
              Caption = 'Videos'
            end>
          TabOrder = 0
        end
        object Chips2: TW11ChipGroup
          Left = 16
          Top = 60
          Width = 728
          Height = 36
          ParentShowHint = False
          ShowHint = True
          Items = <
            item
              Caption = 'Starred'
              Icon = 59188
            end
            item
              Caption = 'Recent'
              Icon = 59671
            end
            item
              Caption = 'Large files'
            end
            item
              Caption = 'Edited by me'
            end>
          SelectionMode = smMultiple
          TabOrder = 1
        end
      end
      object cardStepper: TW11Card
        Left = 32
        Top = 392
        Width = 760
        Height = 168
        object Stepper1: TW11Stepper
          Left = 16
          Top = 12
          Width = 728
          Height = 96
          ParentShowHint = False
          ShowHint = True
          Items = <
            item
              Caption = 'Account'
              Description = 'Sign in or create one'
            end
            item
              Caption = 'Plan'
              Description = 'Choose what you need'
            end
            item
              Caption = 'Payment'
              Description = 'Card or invoice'
            end
            item
              Caption = 'Review'
            end>
          StepIndex = 1
          TabOrder = 0
        end
        object btnStepBack: TW11Button
          Left = 492
          Top = 120
          Width = 120
          Height = 32
          Caption = 'Back'
          TabOrder = 1
          OnClick = btnStepBackClick
        end
        object btnStepNext: TW11Button
          Left = 624
          Top = 120
          Width = 120
          Height = 32
          Caption = 'Next'
          Kind = bkAccent
          TabOrder = 2
          OnClick = btnStepNextClick
        end
      end
      object StatusBar1: TW11StatusBar
        Left = 0
        Top = 600
        Width = 820
        ParentShowHint = False
        ShowHint = True
        Panels = <
          item
            AutoSize = True
            Text = 'Ln 12, Col 40'
          end
          item
            Spring = True
            Text = 'Ready'
          end
          item
            Position = 60
            Style = spProgress
            Width = 140
          end
          item
            Alignment = taRightJustify
            Text = '100 %'
            Width = 64
          end
          item
            AutoSize = True
            Icon = 59252
            Text = 'UTF-8'
          end>
      end
    end
    object PageSplit: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbSplitTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Docking, splitting and dropping'
        TextStyle = txTitle
      end
      object Dock1: TW11DockPanel
        Left = 32
        Top = 80
        Width = 370
        Height = 240
        ShowBorder = True
        Surface = sfCard
        Spacing = 4
        object cardDockTop: TW11Card
          Left = 0
          Top = 0
          Width = 370
          Height = 40
          Align = alTop
          Surface = sfCardSecondary
          object tbDockTop: TW11TextBlock
            Left = 12
            Top = 10
            Width = 200
            Height = 20
            Caption = 'Top'
          end
        end
        object cardDockLeft: TW11Card
          Left = 0
          Top = 44
          Width = 110
          Height = 196
          Align = alLeft
          Surface = sfCardSecondary
          object tbDockLeft: TW11TextBlock
            Left = 12
            Top = 10
            Width = 90
            Height = 20
            Caption = 'Left'
          end
        end
        object Splitter1: TW11Splitter
          Left = 114
          Top = 44
          Width = 8
          Height = 196
          Cursor = crSizeWE
          MinSize = 60
        end
        object cardDockFill: TW11Card
          Left = 126
          Top = 44
          Width = 244
          Height = 196
          Align = alClient
          Surface = sfCardSecondary
          object tbDockFill: TW11TextBlock
            Left = 12
            Top = 10
            Width = 200
            Height = 20
            Caption = 'The rest (alClient)'
          end
        end
      end
      object Drop1: TW11DropArea
        Left = 422
        Top = 80
        Width = 370
        Height = 240
        BrowseCaption = 'Browse files'
        Caption = 'Drag files here'
        Description = 'Text and pictures'
        Filter = '*.txt;*.png;*.jpg'
        TabOrder = 1
        OnFilesDropped = Drop1FilesDropped
      end
      object ListDetails1: TW11ListDetailsView
        Left = 32
        Top = 336
        Width = 760
        Height = 300
        Details = cardMailDetails
        Items = <
          item
            Caption = 'Inbox'
            Description = 'Three new'
            Icon = 59581
          end
          item
            Caption = 'Drafts'
            Description = 'Two'
            Icon = 59581
          end
          item
            Caption = 'Sent items'
            Icon = 59581
          end>
        Pictures = <>
        TabOrder = 2
        OnSelectionChanged = ListDetails1SelectionChanged
        object cardMailDetails: TW11Card
          Left = 288
          Top = 0
          Width = 472
          Height = 300
          object tbMailFolder: TW11TextBlock
            Left = 16
            Top = 12
            Width = 420
            Height = 28
            Caption = 'Inbox'
            TextStyle = txSubtitle
          end
          object tbMailInfo: TW11TextBlock
            Left = 16
            Top = 48
            Width = 420
            Height = 20
            Caption = 
              'Drop files on the zone above; make the window narrow to see one ' +
              'pane at a time.'
            Foreground = tcSecondary
            WordWrap = True
          end
        end
      end
    end
    object PageGauges: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbGaugesTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Gauges and pie charts'
        TextStyle = txTitle
      end
      object cardPie: TW11Card
        Left = 32
        Top = 80
        Width = 370
        Height = 300
        object Pie1: TW11Chart
          Left = 8
          Top = 8
          Width = 354
          Height = 284
          ParentShowHint = False
          ShowHint = True
          Categories.Strings = (
            'Desktop'
            'Mobile'
            'Tablet'
            'Other')
          Kind = ckPie
          Series = <
            item
              Caption = 'Visits'
              Data = '52, 31, 12, 5'
            end>
        end
      end
      object cardDonut: TW11Card
        Left = 422
        Top = 80
        Width = 370
        Height = 300
        object Donut1: TW11Chart
          Left = 8
          Top = 8
          Width = 354
          Height = 284
          ParentShowHint = False
          ShowHint = True
          Categories.Strings = (
            'Rent'
            'Food'
            'Travel'
            'Fun'
            'Savings')
          Kind = ckDonut
          Series = <
            item
              Caption = 'Budget'
              Data = '900, 400, 250, 150, 300'
            end>
        end
      end
      object cardGauges: TW11Card
        Left = 32
        Top = 396
        Width = 760
        Height = 250
        object Gauge1: TW11RadialGauge
          Left = 16
          Top = 16
          Width = 220
          Height = 220
          Position = 68
          IsInteractive = True
          Units = 'km/h'
          TabOrder = 0
          TabStop = True
          OnChange = Gauge1Change
        end
        object Gauge2: TW11RadialGauge
          Left = 260
          Top = 40
          Width = 170
          Height = 170
          Position = 30
          TickFrequency = 0
          ShowNeedle = False
          Units = '%'
          TabOrder = 1
        end
        object tbGauge: TW11TextBlock
          Left = 460
          Top = 100
          Width = 280
          Height = 40
          Caption = 'Drag on the first gauge, or use the arrow keys'
          Foreground = tcSecondary
          WordWrap = True
        end
      end
    end
    object PageOverview: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbOverviewTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Overview'
        TextStyle = txTitle
      end
      object cardOvButtons: TW11Card
        Left = 32
        Top = 80
        Width = 244
        Height = 224
        object ovAccent: TW11Button
          Left = 16
          Top = 16
          Width = 102
          Height = 32
          Caption = 'Accent'
          Kind = bkAccent
          TabOrder = 0
        end
        object ovStandard: TW11Button
          Left = 126
          Top = 16
          Width = 102
          Height = 32
          Caption = 'Standard'
          TabOrder = 1
        end
        object ovToggle: TW11ToggleSwitch
          Left = 16
          Top = 64
          Width = 212
          Height = 32
          Caption = 'Wi-Fi'
          IsOn = True
          TabOrder = 2
        end
        object ovCheck: TW11CheckBox
          Left = 16
          Top = 104
          Width = 212
          Height = 32
          Caption = 'Remember me'
          Checked = True
          State = cbChecked
          TabOrder = 3
        end
        object ovRadioLight: TW11RadioButton
          Left = 16
          Top = 144
          Width = 96
          Height = 32
          Caption = 'Light'
          Checked = True
          TabOrder = 4
        end
        object ovRadioDark: TW11RadioButton
          Left = 120
          Top = 144
          Width = 96
          Height = 32
          Caption = 'Dark'
          TabOrder = 5
        end
        object ovHyperlink: TW11Button
          Left = 10
          Top = 182
          Width = 140
          Height = 32
          Caption = 'Learn more'
          Kind = bkHyperlink
          TabOrder = 6
        end
      end
      object cardOvText: TW11Card
        Left = 292
        Top = 80
        Width = 244
        Height = 224
        object ovName: TW11TextBox
          Left = 16
          Top = 8
          Width = 212
          Height = 60
          Header = 'Name'
          TabOrder = 0
          Text = 'Ada Lovelace'
        end
        object ovRole: TW11ComboBox
          Left = 16
          Top = 76
          Width = 212
          Height = 60
          Header = 'Role'
          ItemIndex = 1
          Items.Strings = (
            'Reader'
            'Editor'
            'Owner')
          TabOrder = 1
        end
        object ovCopies: TW11NumberBox
          Left = 16
          Top = 144
          Width = 212
          Height = 60
          Header = 'Copies'
          Maximum = 99.000000000000000000
          SmallChange = 1.000000000000000000
          TabOrder = 2
          Value = 2.000000000000000000
        end
      end
      object cardOvValues: TW11Card
        Left = 552
        Top = 80
        Width = 244
        Height = 224
        object ovSlider: TW11Slider
          Left = 16
          Top = 12
          Width = 212
          Height = 40
          Position = 60
          TabOrder = 0
        end
        object ovRating: TW11RatingControl
          Left = 16
          Top = 60
          Width = 212
          Height = 32
          Caption = '(128)'
          TabOrder = 1
          Value = 4
        end
        object ovProgress: TW11ProgressBar
          Left = 16
          Top = 112
          Width = 212
          Height = 8
          Position = 70
        end
        object ovRing: TW11ProgressRing
          Left = 16
          Top = 140
          Width = 40
          Height = 40
          Position = 65
        end
        object ovRing2: TW11ProgressRing
          Left = 72
          Top = 140
          Width = 40
          Height = 40
          Position = 30
        end
        object ovBadge: TW11InfoBadge
          Left = 132
          Top = 150
          Width = 16
          Height = 16
          Value = 5
        end
        object ovBadge2: TW11InfoBadge
          Left = 162
          Top = 150
          Width = 16
          Height = 16
          Severity = bsCritical
          Value = 12
        end
      end
      object ovInfo: TW11InfoBar
        Left = 32
        Top = 320
        Width = 764
        Height = 48
        Message = 'Your changes are stored in the cloud.'
        Severity = isSuccess
        Title = 'Saved'
      end
      object cardOvChips: TW11Card
        Left = 32
        Top = 384
        Width = 504
        Height = 120
        object ovSelector: TW11SelectorBar
          Left = 8
          Top = 8
          Width = 488
          Height = 40
          Align = alNone
          ParentShowHint = False
          ShowHint = True
          ItemIndex = 0
          Items = <
            item
              Caption = 'Recent'
              Icon = 59671
            end
            item
              Caption = 'Shared'
              Icon = 59181
            end
            item
              Caption = 'Favorites'
              Icon = 59188
            end>
          TabOrder = 0
        end
        object ovChips: TW11ChipGroup
          Left = 16
          Top = 64
          Width = 472
          Height = 36
          ParentShowHint = False
          ShowHint = True
          ItemIndex = 1
          Items = <
            item
              Caption = 'All'
            end
            item
              Caption = 'Documents'
            end
            item
              Caption = 'Pictures'
            end
            item
              Caption = 'Music'
            end>
          TabOrder = 1
        end
      end
      object cardOvPerson: TW11Card
        Left = 552
        Top = 384
        Width = 244
        Height = 120
        object ovPerson: TW11PersonPicture
          Left = 16
          Top = 20
          Width = 80
          Height = 80
          Badge = 3
          DisplayName = 'Ada Lovelace'
        end
        object ovGauge: TW11RadialGauge
          Left = 128
          Top = 8
          Width = 104
          Height = 104
          Position = 72
          TrackWidth = 8
          TickFrequency = 0
          Units = '%'
          TabOrder = 1
        end
      end
      object cardOvChart: TW11Card
        Left = 32
        Top = 520
        Width = 372
        Height = 140
        object ovChart: TW11Chart
          Left = 8
          Top = 8
          Width = 356
          Height = 124
          ParentShowHint = False
          ShowHint = True
          Categories.Strings = (
            'Mon'
            'Tue'
            'Wed'
            'Thu'
            'Fri'
            'Sat'
            'Sun')
          Kind = ckArea
          Series = <
            item
              Caption = 'Visits'
              Data = '12, 19, 15, 25, 22, 30, 27'
            end>
          ShowLegend = False
        end
      end
      object cardOvSteps: TW11Card
        Left = 420
        Top = 520
        Width = 376
        Height = 140
        object ovStepper: TW11Stepper
          Left = 16
          Top = 8
          Width = 344
          Height = 80
          ParentShowHint = False
          ShowHint = True
          Items = <
            item
              Caption = 'Account'
            end
            item
              Caption = 'Plan'
            end
            item
              Caption = 'Payment'
            end
            item
              Caption = 'Review'
            end>
          StepIndex = 2
          TabOrder = 0
        end
        object ovPager: TW11Pager
          Left = 16
          Top = 92
          Width = 344
          Height = 40
          ParentShowHint = False
          ShowHint = True
          NumberOfPages = 5
          PrefixText = 'Page'
          SelectedPageIndex = 1
          ShowFirstLast = False
          SuffixText = 'of %d'
          TabOrder = 1
        end
      end
    end
    object PageFonts: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbFontsTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Fonts, masks and durations'
        TextStyle = txTitle
      end
      object cardFonts: TW11Card
        Left = 32
        Top = 80
        Width = 370
        Height = 260
        object fnPicker: TW11FontPicker
          Left = 16
          Top = 16
          Width = 338
          Height = 60
          FontName = 'Georgia'
          Header = 'Font'
          TabOrder = 0
          OnChange = fnPickerChange
        end
        object fnPicker2: TW11FontPicker
          Left = 16
          Top = 88
          Width = 338
          Height = 60
          Header = 'Heading font'
          PlaceholderText = 'Pick a font'
          TabOrder = 1
        end
        object fnSample: TW11TextBlock
          Left = 16
          Top = 164
          Width = 338
          Height = 80
          Caption = 'The quick brown fox jumps over the lazy dog'
          SystemFont = False
          WordWrap = True
        end
      end
      object cardMasks: TW11Card
        Left = 422
        Top = 80
        Width = 370
        Height = 260
        object fnPhone: TW11MaskedTextBox
          Left = 16
          Top = 16
          Width = 338
          Height = 60
          EditMask = '(000) 000-0000'
          Header = 'Phone'
          TabOrder = 0
          OnChange = fnPhoneChange
        end
        object fnDate: TW11MaskedTextBox
          Left = 16
          Top = 88
          Width = 338
          Height = 60
          EditMask = '00/00/0000'
          Header = 'Date'
          TabOrder = 1
        end
        object fnPostal: TW11MaskedTextBox
          Left = 16
          Top = 160
          Width = 338
          Height = 60
          EditMask = 'LL00 LLL'
          Header = 'Postal code'
          TabOrder = 2
        end
        object fnPhoneState: TW11TextBlock
          Left = 16
          Top = 228
          Width = 338
          Height = 20
          Caption = 'Type a phone number'
          Foreground = tcSecondary
        end
      end
      object cardDurations: TW11Card
        Left = 32
        Top = 356
        Width = 760
        Height = 120
        object fnTimer: TW11DurationPicker
          Left = 16
          Top = 16
          Width = 300
          Height = 60
          Duration = 5025
          Header = 'Timer'
          TabOrder = 0
          OnChange = fnTimerChange
        end
        object fnBreak: TW11DurationPicker
          Left = 336
          Top = 16
          Width = 240
          Height = 60
          Duration = 330
          Header = 'Break'
          TabOrder = 1
          ShowHours = False
        end
        object fnTimerText: TW11TextBlock
          Left = 16
          Top = 88
          Width = 560
          Height = 20
          Caption = '5025 seconds'
          Foreground = tcSecondary
        end
      end
    end
    object PageTreeList: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbTreeListTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Tree list and timeline'
        TextStyle = txTitle
      end
      object cardTreeList: TW11Card
        Left = 32
        Top = 80
        Width = 450
        Height = 560
        object tlFiles: TW11TreeList
          Left = 8
          Top = 8
          Width = 434
          Height = 506
          Columns = <
            item
              Caption = 'Name'
              Width = 190
            end
            item
              Alignment = taRightJustify
              Caption = 'Size'
              Width = 80
            end
            item
              Caption = 'Type'
              Width = 110
            end
            item
              Caption = 'Modified'
              Width = 100
            end>
          Lines.Strings = (
            'Documents|Folder||Folder|28/11/2026'
            #9'Report.docx|Document|24 KB|Word document|27/11/2026'
            #9'Budget.xlsx|Document|118 KB|Spreadsheet|26/11/2026'
            #9'Archive|Folder||Folder|02/11/2026'
            #9#9'2025.zip|Document|4.2 MB|Archive|31/12/2025'
            #9#9'2024.zip|Document|3.8 MB|Archive|31/12/2024'
            'Pictures|Folder||Folder|29/11/2026'
            #9'Holiday.jpg|Photo|2.4 MB|JPEG image|15/08/2026'
            #9'Family.png|Photo|1.1 MB|PNG image|01/09/2026'
            'Music|Folder||Folder|20/10/2026'
            #9'Concerto.mp3|Music|8.7 MB|MP3 audio|20/10/2026')
          TabOrder = 0
          OnChange = tlFilesChange
          OnSort = tlFilesSort
        end
        object tbTreeListInfo: TW11TextBlock
          Left = 16
          Top = 524
          Width = 418
          Height = 20
          Caption = 'Click a header to sort; drag a header'#39's edge to size a column'
          Foreground = tcSecondary
        end
      end
      object cardTimeline: TW11Card
        Left = 498
        Top = 80
        Width = 298
        Height = 560
        object tmActivity: TW11Timeline
          Left = 8
          Top = 8
          Width = 282
          Height = 544
          Items = <
            item
              Date = 46355.620000000000000000
              Icon = 59322
              Severity = isWarning
              Text = 'Less than 1 GB is left on drive C.'
              Title = 'Disk almost full'
            end
            item
              Date = 46355.550000000000000000
              Title = 'Pull request merged'
            end
            item
              Date = 46355.400000000000000000
              Icon = 59198
              Severity = isSuccess
              Text = 'Linked in 4.2 s with no warnings.'
              Title = 'Build succeeded'
            end
            item
              Date = 46354.700000000000000000
              Icon = 59267
              Severity = isError
              Text = 'Three of 752 checks failed.'
              Title = 'Tests failed'
            end
            item
              Date = 46354.300000000000000000
              Text = 'Published on GitHub.'
              Title = 'Release 1.0.9.3'
            end
            item
              Date = 46352.500000000000000000
              Icon = 59152
              Text = 'A new project, its first unit and form.'
              Title = 'Project created'
            end>
          TabOrder = 0
          OnItemClick = tmActivityItemClick
        end
      end
    end
    object PageProps: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbPropsTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Properties and accordion'
        TextStyle = txTitle
      end
      object cardProps: TW11Card
        Left = 32
        Top = 80
        Width = 370
        Height = 560
        object pgSettings: TW11PropertyGrid
          Left = 8
          Top = 8
          Width = 354
          Height = 544
          Properties = <
            item
              Category = 'Appearance'
              Name = 'Title'
              Value = 'My document'
              Hint = 'The title of the window'
            end
            item
              Category = 'Appearance'
              Name = 'Accent'
              Kind = pkColor
              Value = '#0078D4'
              Hint = 'The colour of the highlights'
            end
            item
              Category = 'Appearance'
              Name = 'Theme'
              Kind = pkChoice
              Value = 'System'
              Choices.Strings = (
                'System'
                'Light'
                'Dark')
              Hint = 'Light, dark, or as Windows'
            end
            item
              Category = 'Behaviour'
              Name = 'Autosave'
              Kind = pkBoolean
              Value = 'True'
              Hint = 'Saves the document as you type'
            end
            item
              Category = 'Behaviour'
              Name = 'Interval (minutes)'
              Kind = pkNumber
              Value = '5'
              Hint = 'How often a copy is kept'
              Maximum = 60.000000000000000000
            end
            item
              Category = 'Behaviour'
              Name = 'Expires'
              Kind = pkDate
              Value = '2026-12-31'
              Hint = 'The last day of the licence'
            end
            item
              Category = 'About'
              Name = 'Version'
              Value = '1.0'
              ReadOnly = True
              Hint = 'The program'#39's version'
            end>
          TabOrder = 0
          OnChange = pgSettingsChange
        end
      end
      object accFaq: TW11Accordion
        Left = 422
        Top = 80
        Width = 370
        Height = 420
        object expFaq1: TW11Expander
          Left = 0
          Top = 0
          Width = 370
          Height = 64
          Caption = 'What is an accordion?'
          Description = 'Expanders that take turns'
          ExpandedHeight = 140
          Icon = 59718
          TabOrder = 0
          object tbFaq1: TW11TextBlock
            Left = 52
            Top = 76
            Width = 300
            Height = 52
            Caption = 'A stack of expanders where opening one closes the others.'
            WordWrap = True
          end
        end
        object expFaq2: TW11Expander
          Left = 0
          Top = 68
          Width = 370
          Height = 64
          Caption = 'Can several stay open?'
          Description = 'ExpandMode'
          ExpandedHeight = 140
          Icon = 59718
          TabOrder = 1
          object tbFaq2: TW11TextBlock
            Left = 52
            Top = 76
            Width = 300
            Height = 52
            Caption = 'With ExpandMode emMultiple each one opens and closes by itself.'
            WordWrap = True
          end
        end
        object expFaq3: TW11Expander
          Left = 0
          Top = 136
          Width = 370
          Height = 64
          Caption = 'Who gets the room?'
          Description = 'FillOpen'
          ExpandedHeight = 140
          Icon = 59718
          TabOrder = 2
          object tbFaq3: TW11TextBlock
            Left = 52
            Top = 76
            Width = 300
            Height = 52
            Caption = 'With FillOpen the open one takes the room the others leave.'
            WordWrap = True
          end
        end
      end
      object tbPropsInfo: TW11TextBlock
        Left = 422
        Top = 516
        Width = 370
        Height = 44
        Caption = 'Change a value at the left: Enter or F2 edits the selected one'
        Foreground = tcSecondary
        WordWrap = True
      end
    end
    object PageFeedback: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbFeedbackTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Busy, empty and metrics'
        TextStyle = txTitle
      end
      object cardFbWork: TW11Card
        Left = 32
        Top = 80
        Width = 370
        Height = 216
        object fbSave: TW11Button
          Left = 16
          Top = 16
          Width = 120
          Height = 32
          Caption = 'Save'
          TabOrder = 0
        end
        object fbRemember: TW11CheckBox
          Left = 16
          Top = 60
          Width = 200
          Height = 32
          Caption = 'Remember me'
          Checked = True
          State = cbChecked
          TabOrder = 1
        end
        object fbName: TW11TextBox
          Left = 16
          Top = 104
          Width = 338
          Height = 60
          Header = 'Name'
          TabOrder = 2
          Text = 'Ada Lovelace'
        end
      end
      object btnFbBusy: TW11Button
        Left = 32
        Top = 308
        Width = 170
        Height = 32
        Caption = 'Busy card, 3 s'
        Kind = bkAccent
        TabOrder = 1
        OnClick = btnFbBusyClick
      end
      object btnFbBusyForm: TW11Button
        Left = 214
        Top = 308
        Width = 170
        Height = 32
        Caption = 'Busy window, 3 s'
        TabOrder = 2
        OnClick = btnFbBusyFormClick
      end
      object fbEmpty: TW11EmptyState
        Left = 422
        Top = 80
        Width = 370
        Height = 260
        ActionCaption = 'Write a message'
        TabOrder = 3
        Text = 'When people write to you, their messages show here.'
        Title = 'No messages yet'
        OnAction = fbEmptyAction
      end
      object fbTile1: TW11MetricTile
        Left = 32
        Top = 356
        Width = 244
        Height = 150
        Caption = 'Monthly visitors'
        Change = 12.500000000000000000
        Data = '3, 5, 4, 6, 8, 7, 9, 11, 10, 13'
        Value = '12,845'
      end
      object fbTile2: TW11MetricTile
        Left = 292
        Top = 356
        Width = 244
        Height = 150
        Caption = 'Error rate'
        Change = 8.300000000000001000
        Data = '2, 2, 3, 2, 4, 3, 5, 4, 6, 5'
        GoodWhenLower = True
        SparkColor = clRed
        Value = '0.42 %'
      end
      object fbTile3: TW11MetricTile
        Left = 552
        Top = 356
        Width = 240
        Height = 150
        Caption = 'Revenue'
        Change = -3.100000000000000000
        Data = '9, 8, 9, 7, 8, 6, 7, 6, 5, 6'
        Value = '48.2 k'
      end
      object fbHeatMap: TW11HeatMap
        Left = 32
        Top = 522
        Width = 760
        Height = 140
        ParentShowHint = False
        OnDayClick = fbHeatMapDayClick
      end
    end
    object PageSystem: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object tbSystemTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Swatches, glyphs and layouts'
        TextStyle = txTitle
      end
      object cardSwatches: TW11Card
        Left = 32
        Top = 80
        Width = 370
        Height = 230
        object tbSwatches: TW11TextBlock
          Left = 16
          Top = 12
          Width = 330
          Height = 20
          Caption = 'Colour swatches: the accent colour'
          TextStyle = txBodyStrong
        end
        object swAccent: TW11ColorSwatches
          Left = 16
          Top = 44
          Width = 338
          Height = 144
          CellSize = 24
          TabOrder = 0
          OnChange = swAccentChange
        end
      end
      object cardGlyphs: TW11Card
        Left = 422
        Top = 80
        Width = 370
        Height = 230
        Surface = sfSolid
        object tbGlyphs: TW11TextBlock
          Left = 16
          Top = 12
          Width = 330
          Height = 20
          Caption = 'Glyph image list in a standard tool bar'
          TextStyle = txBodyStrong
        end
        object tbrGlyphs: TToolBar
          Left = 16
          Top = 52
          Width = 338
          Height = 29
          Align = alNone
          Caption = 'tbrGlyphs'
          EdgeBorders = []
          Flat = True
          Images = GlyphImageList1
          TabOrder = 0
          object tbtSave: TToolButton
            Left = 0
            Top = 0
            Hint = 'Save'
            ImageIndex = 0
          end
          object tbtCopy: TToolButton
            Left = 23
            Top = 0
            Hint = 'Copy'
            ImageIndex = 1
          end
          object tbtCut: TToolButton
            Left = 46
            Top = 0
            Hint = 'Cut'
            ImageIndex = 2
          end
          object tbtPaste: TToolButton
            Left = 69
            Top = 0
            Hint = 'Paste'
            ImageIndex = 3
          end
          object tbtUndo: TToolButton
            Left = 92
            Top = 0
            Hint = 'Undo'
            ImageIndex = 4
          end
          object tbtRedo: TToolButton
            Left = 115
            Top = 0
            Hint = 'Redo'
            ImageIndex = 5
          end
        end
        object tbGlyphInfo: TW11TextBlock
          Left = 16
          Top = 100
          Width = 338
          Height = 80
          Caption = 
            'Segoe Fluent icons by name in a TImageList, drawn in the theme'#39's' +
            ' colours and at every scale of the monitors: a VCL tool bar, men' +
            'u or list view takes them as they are.'
          Foreground = tcSecondary
          WordWrap = True
        end
      end
      object cardAdaptive: TW11Card
        Left = 32
        Top = 326
        Width = 760
        Height = 200
        object tbAdaptive: TW11TextBlock
          Left = 16
          Top = 12
          Width = 728
          Height = 20
          Caption = 'Adaptive layout: make the window narrower than 1100 pixels'
          TextStyle = txBodyStrong
        end
        object cardAlways: TW11Card
          Left = 16
          Top = 52
          Width = 352
          Height = 132
          Surface = sfCardSecondary
          object tbAlways: TW11TextBlock
            Left = 16
            Top = 12
            Width = 320
            Height = 20
            Caption = 'Always shown'
          end
        end
        object cardWideOnly: TW11Card
          Left = 392
          Top = 52
          Width = 352
          Height = 132
          Surface = sfCardSecondary
          object tbWideOnly: TW11TextBlock
            Left = 16
            Top = 12
            Width = 320
            Height = 20
            Caption = 'Only while the window is wide'
          end
        end
      end
    end
    object PageStandard: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      Visible = False
      ShowBorder = False
      Surface = sfTransparent
      object lblStd: TLabel
        Left = 32
        Top = 252
        Width = 170
        Height = 16
        AutoSize = False
        Caption = 'A TLabel on the backdrop'
        Transparent = True
      end
      object tbStdTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 40
        Caption = 'Standard VCL controls'
        TextStyle = txTitle
      end
      object tbStdIntro: TW11TextBlock
        Left = 32
        Top = 70
        Width = 760
        Height = 40
        Caption = 
          'The VCL'#39's own controls on the backdrop: TW11Window composes them' +
          ' (ComposeStandardControls), their text and fills opaque, their t' +
          'ransparent parts showing the backdrop. Turn it off to see them w' +
          'ithout.'
        Foreground = tcSecondary
        WordWrap = True
      end
      object tsCompose: TW11ToggleSwitch
        Left = 32
        Top = 116
        Width = 360
        Height = 32
        Caption = 'Compose the standard controls'
        IsOn = True
        TabOrder = 0
        OnChange = tsComposeChange
      end
      object tbrStd: TToolBar
        Left = 32
        Top = 164
        Width = 320
        Height = 26
        Align = alNone
        ButtonHeight = 25
        ButtonWidth = 59
        Caption = 'tbrStd'
        EdgeBorders = []
        Flat = True
        Images = GlyphImageList1
        List = True
        ShowCaptions = True
        TabOrder = 1
        Transparent = True
        object tbtStdSave: TToolButton
          Left = 0
          Top = 0
          Caption = 'Save'
          ImageIndex = 0
        end
        object tbtStdCopy: TToolButton
          Left = 59
          Top = 0
          Caption = 'Copy'
          ImageIndex = 1
        end
        object tbtStdCut: TToolButton
          Left = 118
          Top = 0
          Caption = 'Cut'
          ImageIndex = 2
        end
      end
      object btnStd: TButton
        Left = 32
        Top = 204
        Width = 110
        Height = 30
        Caption = 'Button'
        TabOrder = 2
      end
      object cbStd: TCheckBox
        Left = 160
        Top = 210
        Width = 120
        Height = 20
        Caption = 'Check box'
        Checked = True
        State = cbChecked
        TabOrder = 3
      end
      object rbStdOne: TRadioButton
        Left = 290
        Top = 210
        Width = 100
        Height = 20
        Caption = 'Radio one'
        Checked = True
        TabOrder = 4
        TabStop = True
      end
      object rbStdTwo: TRadioButton
        Left = 400
        Top = 210
        Width = 100
        Height = 20
        Caption = 'Radio two'
        TabOrder = 5
      end
      object edStd: TEdit
        Left = 220
        Top = 248
        Width = 170
        Height = 27
        TabOrder = 6
        Text = 'Edit text'
      end
      object cmbStd: TComboBox
        Left = 410
        Top = 248
        Width = 170
        Height = 27
        ItemHeight = 19
        TabOrder = 7
        Text = 'Combo box'
        Items.Strings = (
          'Combo box'
          'Second item'
          'Third item')
      end
      object grpStd: TGroupBox
        Left = 32
        Top = 290
        Width = 260
        Height = 90
        Caption = 'Group box'
        TabOrder = 8
        object rbStdInside: TRadioButton
          Left = 16
          Top = 30
          Width = 220
          Height = 20
          Caption = 'Inside the group'
          Checked = True
          TabOrder = 0
          TabStop = True
        end
        object cbStdInside: TCheckBox
          Left = 16
          Top = 56
          Width = 220
          Height = 20
          Caption = 'And a check box'
          TabOrder = 1
        end
      end
      object pnlStd: TPanel
        Left = 310
        Top = 290
        Width = 270
        Height = 90
        Caption = 'Panel'
        TabOrder = 9
      end
      object cardStd: TW11Card
        Left = 32
        Top = 396
        Width = 760
        Height = 250
        object lbStd: TListBox
          Left = 16
          Top = 16
          Width = 160
          Height = 110
          ItemHeight = 19
          Items.Strings = (
            'List box'
            'Second item'
            'Third item')
          TabOrder = 0
        end
        object mmStd: TMemo
          Left = 192
          Top = 16
          Width = 180
          Height = 110
          Lines.Strings = (
            'A memo: type here'
            'Second line')
          ScrollBars = ssVertical
          TabOrder = 1
        end
        object lvStd: TListView
          Left = 388
          Top = 16
          Width = 356
          Height = 110
          Columns = <
            item
              Caption = 'Name'
              Width = 180
            end
            item
              Caption = 'Size'
              Width = 120
            end>
          TabOrder = 2
          ViewStyle = vsReport
        end
        object tvStd: TTreeView
          Left = 16
          Top = 136
          Width = 160
          Height = 100
          Indent = 19
          TabOrder = 3
        end
        object trbStd: TTrackBar
          Left = 192
          Top = 140
          Width = 180
          Height = 30
          Position = 4
          TabOrder = 4
        end
        object pbStd: TProgressBar
          Left = 192
          Top = 184
          Width = 180
          Height = 16
          Position = 60
          TabOrder = 5
        end
        object dtpStd: TDateTimePicker
          Left = 388
          Top = 140
          Width = 160
          Height = 24
          Date = 46355.909031574080000000
          Time = 46355.909031574080000000
          TabOrder = 6
        end
        object stStd: TStaticText
          Left = 388
          Top = 184
          Width = 200
          Height = 18
          AutoSize = False
          Caption = 'A TStaticText'
          TabOrder = 7
        end
      end
    end
    object PageHome: TW11Card
      Left = 0
      Top = 0
      Width = 820
      Height = 632
      Align = alClient
      ShowBorder = False
      Surface = sfTransparent
      object tbHomeTitle: TW11TextBlock
        Left = 32
        Top = 24
        Width = 760
        Height = 56
        Caption = 'Windows 11 for Delphi 6'
        TextStyle = txTitleLarge
      end
      object tbHomeText: TW11TextBlock
        Left = 32
        Top = 88
        Width = 760
        Height = 48
        Caption = 
          'Controls drawn in the style of Windows 11: Mica, the theme of Wi' +
          'ndows, the accent colour, rounded corners, crisp at every scale.' +
          ' Pick a page at the left.'
        Foreground = tcSecondary
        WordWrap = True
      end
      object ibHome: TW11InfoBar
        Left = 32
        Top = 148
        Width = 760
        Height = 48
        Message = 
          'Settings, at the bottom of the pane, switches the theme, the acc' +
          'ent and the backdrop.'
        Title = 'Tip'
      end
      object cardHome1: TW11Card
        Left = 32
        Top = 216
        Width = 240
        Height = 140
        object tbHome1Title: TW11TextBlock
          Left = 16
          Top = 16
          Width = 208
          Height = 20
          Caption = 'Native'
          TextStyle = txBodyStrong
        end
        object tbHome1Text: TW11TextBlock
          Left = 16
          Top = 44
          Width = 208
          Height = 80
          Caption = 'Real windowed VCL controls, no runtime to deploy.'
          Foreground = tcSecondary
          WordWrap = True
        end
      end
      object cardHome2: TW11Card
        Left = 292
        Top = 216
        Width = 240
        Height = 140
        object tbHome2Title: TW11TextBlock
          Left = 16
          Top = 16
          Width = 208
          Height = 20
          Caption = 'Themed'
          TextStyle = txBodyStrong
        end
        object tbHome2Text: TW11TextBlock
          Left = 16
          Top = 44
          Width = 208
          Height = 80
          Caption = 'Light and dark follow Windows; the accent colour too.'
          Foreground = tcSecondary
          WordWrap = True
        end
      end
      object cardHome3: TW11Card
        Left = 552
        Top = 216
        Width = 240
        Height = 140
        object tbHome3Title: TW11TextBlock
          Left = 16
          Top = 16
          Width = 208
          Height = 20
          Caption = 'Extensible'
          TextStyle = txBodyStrong
        end
        object tbHome3Text: TW11TextBlock
          Left = 16
          Top = 44
          Width = 208
          Height = 80
          Caption = 'Derive from TW11Control and paint with the same painter.'
          Foreground = tcSecondary
          WordWrap = True
        end
      end
    end
  end
  object W11Window1: TW11Window
    ExtendTitleBar = True
    Left = 1040
    Top = 8
  end
  object W11Theme1: TW11Theme
    Left = 1072
    Top = 8
  end
  object W11PopupMenu1: TW11PopupMenu
    OnGetIcon = W11PopupMenu1GetIcon
    Left = 1008
    Top = 8
    object miCut: TMenuItem
      Tag = 59590
      Caption = 'Cut'
      ShortCut = 16472
    end
    object miCopy: TMenuItem
      Tag = 59592
      Caption = 'Copy'
      ShortCut = 16451
    end
    object miPaste: TMenuItem
      Tag = 59263
      Caption = 'Paste'
      ShortCut = 16470
    end
    object miSep1: TMenuItem
      Caption = '-'
    end
    object miWrap: TMenuItem
      AutoCheck = True
      Caption = 'Word wrap'
      Checked = True
    end
    object miSort: TMenuItem
      Tag = 59595
      Caption = 'Sort by'
      object miSortName: TMenuItem
        AutoCheck = True
        Caption = 'Name'
        Checked = True
        GroupIndex = 1
        RadioItem = True
      end
      object miSortDate: TMenuItem
        AutoCheck = True
        Caption = 'Date'
        GroupIndex = 1
        RadioItem = True
      end
      object miSortSize: TMenuItem
        AutoCheck = True
        Caption = 'Size'
        GroupIndex = 1
        RadioItem = True
      end
    end
  end
  object ContentDialog1: TW11ContentDialog
    CloseButtonText = 'Cancel'
    Content = DialogContent
    DefaultButton = dbPrimary
    PrimaryButtonText = 'Save'
    SecondaryButtonText = 'Don'#39't save'
    Title = 'Save your work?'
    Left = 976
    Top = 8
  end
  object TeachingTip1: TW11TeachingTip
    ActionButtonText = 'Turn on'
    CloseButtonText = 'Not now'
    Icon = 59214
    Subtitle = 'Turn on AutoSave and your changes are saved as you type.'
    Target = btnTipTarget
    Title = 'Save automatically'
    Left = 944
    Top = 8
  end
  object MainMenu1: TMainMenu
    Left = 912
    Top = 8
    object miFile: TMenuItem
      Caption = '&File'
      object miNew: TMenuItem
        Caption = 'New'
        ShortCut = 16462
      end
      object miOpen: TMenuItem
        Caption = 'Open...'
        ShortCut = 16463
      end
      object miSep2: TMenuItem
        Caption = '-'
      end
      object miExit: TMenuItem
        Caption = 'Exit'
      end
    end
    object miEdit: TMenuItem
      Caption = '&Edit'
      object miUndo: TMenuItem
        Caption = 'Undo'
        ShortCut = 16474
      end
      object miRedo: TMenuItem
        Caption = 'Redo'
        ShortCut = 16473
      end
    end
    object miView: TMenuItem
      Caption = '&View'
      object miZoomIn: TMenuItem
        Caption = 'Zoom in'
      end
      object miZoomOut: TMenuItem
        Caption = 'Zoom out'
      end
    end
  end
  object Flyout1: TW11Flyout
    Content = FlyoutContent
    Target = btnFlyout
    Left = 880
    Top = 8
  end
  object Notification1: TW11Notification
    ActionCaption = 'Undo'
    Left = 848
    Top = 8
  end
  object TaskbarProgress1: TW11TaskbarProgress
    Left = 816
    Top = 8
  end
  object TrayIcon1: TW11TrayIcon
    Hint = 'Windows 11 Components'
    PopupMenu = W11PopupMenu1
    Left = 784
    Top = 8
  end
  object CommandPalette1: TW11CommandPalette
    Items = <
      item
        Caption = 'Switch to the dark theme'
        Description = 'Theme'
        Tag = 1
      end
      item
        Caption = 'Switch to the light theme'
        Description = 'Theme'
        Tag = 2
      end
      item
        Caption = 'Go to Home'
        Description = 'Navigation'
        Icon = 59407
        Tag = 3
      end>
    PlaceholderText = 'Type a command'
    OnExecute = CommandPalette1Execute
    Left = 750
    Top = 8
  end
  object BusyOverlay1: TW11BusyOverlay
    Message = 'Uploading 3 files...'
    ShowCancel = True
    Target = cardFbWork
    OnCancel = BusyOverlay1Cancel
    Left = 718
    Top = 8
  end
  object BusyOverlay2: TW11BusyOverlay
    Message = 'Signing in'
    Left = 686
    Top = 8
  end
  object tmFbBusy: TTimer
    Enabled = False
    Interval = 3000
    OnTimer = tmFbBusyTimer
    Left = 654
    Top = 8
  end
  object ThumbnailButtons1: TW11ThumbnailButtons
    Buttons = <
      item
        Icon = 59538
        Hint = 'Previous'
      end
      item
        Icon = 59240
        Hint = 'Play'
      end
      item
        Icon = 59539
        Hint = 'Next'
      end>
    OnButtonClick = ThumbnailButtons1ButtonClick
    Left = 720
    Top = 8
  end
  object JumpList1: TW11JumpList
    AutoApply = False
    Categories = <>
    Tasks = <
      item
        Title = 'Flyouts and notifications'
        Arguments = '/page flyouts'
        Description = 'Opens the gallery at the flyouts'
      end
      item
        Separator = True
      end
      item
        Title = 'Settings'
        Arguments = '/page settings'
      end>
    Left = 688
    Top = 8
  end
  object GlyphImageList1: TW11GlyphImageList
    Glyphs.Strings = (
      'Save'
      'Copy'
      'Cut'
      'Paste'
      'Undo'
      'Redo')
    Left = 624
    Top = 8
    Bitmap = {
      494C010106000800080010001000FFFFFFFFFE00FFFFFFFFFFFFFFFF424D3600
      0000000000003600000028000000400000002000000001002000000000000020
      0000000000000000000000000000000000000000000000000000000000000000
      00220000002E0000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000220000
      0022000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0022000000E40000004600000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000046000000E40000
      0022000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      000000000022000000AE0000006D000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000006D000000AE000000220000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000B0000009C0000008B0000000B00000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      000000000000000000000000000B0000008B0000009C0000000B000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      00000000000000000000000000000000007C000000AE00000016000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000B000000AE0000007C0000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      00000000000000000000000000000000000000000046000000E4000000220000
      0000000000000000000000000000000000000000000000000000000000000000
      000000000022000000E400000052000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000039000000E40000
      0046000000000000000000000000000000000000000000000000000000000000
      0046000000C30000003900000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000220000
      00C3000000600000000000000000000000000000000000000000000000600000
      00C3000000220000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      000B000000AE0000006000000000000000000000000000000060000000AE0000
      000B000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      00000000000B000000E4000000160000000000000016000000E40000000B0000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000022000000600000
      0060000000600000006000000060000000220000000000000000000000000000
      0000000000000000007C0000005200000000000000520000007C000000000000
      0000000000000000000000000000000000220000006000000060000000600000
      0060000000600000002200000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000060000000E40000
      00AE000000600000006000000060000000220000000000000000000000000000
      0000000000000000006000000060000000000000006000000060000000000000
      0000000000000000000000000000000000220000006000000060000000600000
      00AE000000E40000006000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      00000000000000000000000000000000000000000000000000600000008B0000
      00E4000000520000000000000000000000000000000000000000000000000000
      0000000000000000007C0000005200000000000000520000007C000000000000
      0000000000000000000000000000000000000000000000000000000000520000
      00E40000008B0000006000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000060000000600000
      000B000000AE0000007C00000000000000000000000000000000000000000000
      00000000000B000000E4000000160000000000000016000000E40000000B0000
      000000000000000000000000000000000000000000000000007C000000AE0000
      000B000000600000006000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000060000000600000
      00000000000B0000007C000000AE0000000B0000000000000000000000000000
      000B000000AE0000006000000000000000000000000000000060000000AE0000
      000B0000000000000000000000000000000B000000AE0000007C0000000B0000
      0000000000600000006000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000060000000600000
      0000000000000000000000000060000000E40000007C000000600000007C0000
      00E4000000600000000000000000000000000000000000000000000000600000
      00E40000007C000000600000007C000000E40000006000000000000000000000
      0000000000600000006000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000000000000000000000000000000000000000000000390000
      0060000000390000000000000000000000000000000000000000000000390000
      0060000000390000000000000000000000000000000000000046000000600000
      0060000000600000002200000000000000460000006000000060000000600000
      006000000060000000460000000000000000000000000000002E000000600000
      0060000000600000006000000060000000600000006000000060000000600000
      0060000000600000002E0000000000000000000000000000000B000000520000
      0060000000600000006000000060000000520000000B00000000000000000000
      000000000000000000000000000000000000000000000000007C0000009C0000
      00600000009C0000007C0000000000000000000000000000007C0000009C0000
      00600000009C0000008B000000000000000000000046000000AE000000600000
      0060000000600000002200000046000000AE0000006000000060000000600000
      006000000060000000AE00000046000000000000002E000000E40000009C0000
      009C000000600000006000000060000000600000006000000060000000600000
      009C0000009C000000E40000002E000000000000000B000000E40000007C0000
      00600000006000000060000000600000007C000000E40000000B000000000000
      000000000000000000000000000000000000000000390000009C000000000000
      0000000000000000009C0000004600000000000000460000009C000000000000
      0000000000000000009C00000039000000000000006000000060000000000000
      0000000000000000000000000060000000600000000000000000000000000000
      0000000000000000006000000060000000000000006000000060000000600000
      0060000000000000000000000000000000000000000000000000000000000000
      006000000060000000600000006000000000000000520000007C000000000000
      0000000000000000000000000000000000000000004600000022000000000000
      0000000000000000000000000000000000000000006000000060000000000000
      0000000000000000006000000060000000000000006000000060000000000000
      0000000000000000006000000060000000000000006000000060000000000000
      0000000000000000000000000060000000600000000000000000000000000000
      0000000000000000006000000060000000000000006000000060000000600000
      0060000000000000000000000000000000000000000000000000000000000000
      0060000000600000006000000060000000000000006000000060000000000000
      000000000000000000000000000B000000520000006000000060000000600000
      0060000000520000000B0000000000000000000000460000009C000000000000
      0000000000000000009C0000003900000000000000390000009C000000000000
      0000000000000000009C00000039000000000000006000000060000000000000
      0000000000000000000000000060000000600000000000000000000000000000
      0000000000000000006000000060000000000000006000000060000000600000
      0060000000000000000000000000000000000000000000000000000000000000
      0060000000600000006000000060000000000000006000000060000000000000
      0000000000000000000B000000E40000007C0000006000000060000000600000
      00600000007C000000E40000000B00000000000000000000007C0000009C0000
      00600000009C000000C3000000000000000000000000000000C30000009C0000
      00600000009C0000008B00000000000000000000006000000060000000000000
      0000000000000000000000000060000000600000000000000000000000000000
      0000000000000000006000000060000000000000006000000060000000600000
      0060000000000000000000000000000000000000000000000000000000000000
      0060000000600000006000000060000000000000006000000060000000000000
      000000000000000000520000007C000000000000000000000000000000000000
      0000000000000000007C00000052000000000000000000000000000000460000
      0060000000390000009C0000005200000000000000520000009C000000390000
      0060000000460000000000000000000000000000006000000060000000000000
      0000000000000000000000000060000000600000000000000000000000000000
      0000000000000000006000000060000000000000006000000060000000460000
      00AE000000600000006000000060000000600000006000000060000000600000
      00AE000000460000006000000060000000000000006000000060000000000000
      0000000000000000006000000060000000000000000000000000000000000000
      0000000000000000006000000060000000000000000000000000000000000000
      00000000000000000016000000C30000002E000000C300000016000000000000
      0000000000000000000000000000000000000000006000000060000000000000
      0000000000000000000000000060000000600000000000000000000000000000
      0000000000000000006000000060000000000000006000000060000000000000
      0046000000600000006000000060000000600000006000000060000000600000
      0046000000000000006000000060000000000000006000000060000000000000
      0000000000000000006000000060000000000000000000000000000000000000
      0000000000000000006000000060000000000000000000000000000000000000
      0000000000000000000000000060000000E40000006000000000000000000000
      0000000000000000000000000000000000000000006000000060000000000000
      0000000000000000000000000060000000600000000000000000000000000000
      0000000000000000006000000060000000000000006000000060000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0000000000000000006000000060000000000000006000000060000000000000
      0000000000000000006000000060000000000000000000000000000000000000
      0000000000000000006000000060000000000000000000000000000000000000
      0000000000000000000000000039000000AE0000000000000000000000000000
      0000000000000000000000000000000000000000006000000060000000000000
      0000000000000000000000000060000000600000000000000000000000000000
      0000000000000000006000000060000000000000006000000060000000000000
      0000000000460000006000000060000000600000006000000046000000000000
      000000000000000000600000006000000000000000520000007C000000000000
      0000000000000000006000000060000000000000000000000000000000000000
      0000000000000000006000000060000000000000000000000000000000000000
      0000000000000000000B000000E4000000220000007C0000000B000000000000
      0000000000000000000000000000000000000000006000000060000000000000
      0000000000000000000000000046000000AE0000006000000060000000600000
      006000000060000000AE00000046000000000000006000000060000000000000
      0046000000AE00000060000000600000006000000060000000AE000000460000
      0000000000000000006000000060000000000000000B000000E40000007C0000
      00600000002E0000006000000060000000000000000000000000000000000000
      0000000000000000006000000060000000000000000000000000000000000000
      0000000000000000008B0000006000000000000000600000008B000000000000
      0000000000000000000000000000000000000000006000000060000000000000
      0000000000000000000000000000000000460000006000000060000000600000
      0060000000600000004600000000000000000000006000000060000000000000
      0060000000600000000000000000000000000000000000000060000000600000
      000000000022000000C30000001600000000000000000000000B000000520000
      00600000002E0000006000000060000000000000000000000000000000000000
      0000000000000000006000000060000000000000000000000000000000000000
      000000000039000000C3000000000000000000000000000000C3000000390000
      0000000000000000000000000000000000000000006000000060000000000000
      0000000000000000000000000000000000000000000000000000000000000000
      0022000000220000000000000000000000000000006000000060000000000000
      0060000000600000000000000000000000000000000000000060000000600000
      0022000000C30000002200000000000000000000000000000000000000000000
      000000000000000000520000007C000000000000000000000000000000000000
      0000000000000000007C00000052000000000000000000000000000000000000
      000B000000E40000002E0000000000000000000000000000002E000000E40000
      000B000000000000000000000000000000000000006000000060000000000000
      0000000000460000006000000060000000600000004600000000000000000000
      0060000000600000000000000000000000000000002E000000E4000000600000
      009C0000009C000000600000006000000060000000600000009C0000009C0000
      00C3000000220000000000000000000000000000000000000000000000000000
      0000000000000000000B000000E40000007C0000006000000060000000600000
      00600000007C000000E40000000B000000000000000000000000000000000000
      007C0000006D00000000000000000000000000000000000000000000006D0000
      007C0000000000000000000000000000000000000046000000AE000000600000
      007C000000AE000000600000006000000060000000AE0000007C000000600000
      00AE00000046000000000000000000000000000000000000002E000000600000
      0060000000600000006000000060000000600000006000000060000000600000
      0016000000000000000000000000000000000000000000000000000000000000
      000000000000000000000000000B000000520000006000000060000000600000
      0060000000520000000B000000000000000000000000000000000000002E0000
      00C30000000B00000000000000000000000000000000000000000000000B0000
      00C30000002E0000000000000000000000000000000000000046000000600000
      007C000000AE000000600000006000000060000000AE0000007C000000600000
      004600000000000000000000000000000000}
  end
  object AdaptiveTrigger1: TW11AdaptiveTrigger
    States = <
      item
        Caption = 'Narrow'
        Setters = <
          item
            Control = cardWideOnly
            Visible = svHide
          end>
      end
      item
        Caption = 'Wide'
        MinWidth = 1100
        Setters = <>
      end>
    OnStateChanged = AdaptiveTrigger1StateChanged
    Left = 592
    Top = 8
  end
end
