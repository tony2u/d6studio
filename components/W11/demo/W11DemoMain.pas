{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11DemoMain;

{ The gallery of the Windows 11 components: a form with a Mica backdrop and a
  title bar of its own, a navigation pane, and a page per group of controls.
  Everything is laid out in the .dfm; the code below only reacts to events. }

interface

uses Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, Menus, W11Theme, W11Visuals, W11Controls,
  W11Buttons, W11Text, W11Range, W11Edits, W11Lists, W11Navigation, W11Containers, W11Window, W11Menus,
  W11Status, W11Pickers, W11Collections, W11Layout, W11Dialogs, W11Charts, W11Color, W11Tokens, W11Flyouts,
  W11Shell, W11Panels, W11Media, W11DataGrid, W11TextInput, W11DateRange, W11Paging, W11StatusBar, W11Split,
  W11Commands, W11FontPicker, W11Masked, W11Duration, W11TreeList, W11Timeline, W11PropertyGrid, W11Accordion,
  W11Feedback, W11Metrics, W11Glyphs, W11Adaptive, W11Paint, W11Search, W11Sample, W11Toasts, StdCtrls, ComCtrls,
  ExtCtrls;

type
  TW11DemoForm = class(TForm)
    TitleBar: TW11TitleBar;
    Nav: TW11NavigationView;
    ContentHost: TW11Card;
    PageHome: TW11Card;
    tbHomeTitle: TW11TextBlock;
    tbHomeText: TW11TextBlock;
    ibHome: TW11InfoBar;
    cardHome1: TW11Card;
    tbHome1Title: TW11TextBlock;
    tbHome1Text: TW11TextBlock;
    cardHome2: TW11Card;
    tbHome2Title: TW11TextBlock;
    tbHome2Text: TW11TextBlock;
    cardHome3: TW11Card;
    tbHome3Title: TW11TextBlock;
    tbHome3Text: TW11TextBlock;
    PageInput: TW11Card;
    tbInputTitle: TW11TextBlock;
    cardButtons: TW11Card;
    tbButtons: TW11TextBlock;
    btnStandard: TW11Button;
    btnAccent: TW11Button;
    btnSubtle: TW11Button;
    btnLink: TW11Button;
    btnIcon: TW11Button;
    tbClicks: TW11TextBlock;
    cardChecks: TW11Card;
    tbChecks: TW11TextBlock;
    cbTwoState: TW11CheckBox;
    cbThreeState: TW11CheckBox;
    rbOption1: TW11RadioButton;
    rbOption2: TW11RadioButton;
    rbOption3: TW11RadioButton;
    cardToggles: TW11Card;
    tbToggles: TW11TextBlock;
    tsWifi: TW11ToggleSwitch;
    tsOnOff: TW11ToggleSwitch;
    tsDisabled: TW11ToggleSwitch;
    cardSlider: TW11Card;
    tbSliderTitle: TW11TextBlock;
    Slider1: TW11Slider;
    tbSlider: TW11TextBlock;
    PageText: TW11Card;
    tbTextTitle: TW11TextBlock;
    cardFields: TW11Card;
    txtName: TW11TextBox;
    txtPassword: TW11PasswordBox;
    numQuantity: TW11NumberBox;
    cbColour: TW11ComboBox;
    txtDisabled: TW11TextBox;
    cbPlaceholder: TW11ComboBox;
    cardType: TW11Card;
    tbCaption: TW11TextBlock;
    tbBody: TW11TextBlock;
    tbBodyStrong: TW11TextBlock;
    tbBodyLarge: TW11TextBlock;
    tbSubtitle: TW11TextBlock;
    tbTitle: TW11TextBlock;
    tbAccentText: TW11TextBlock;
    PageProgress: TW11Card;
    tbProgressTitle: TW11TextBlock;
    cardProgress: TW11Card;
    tbBars: TW11TextBlock;
    pbValue: TW11ProgressBar;
    SliderProgress: TW11Slider;
    pbIndeterminate: TW11ProgressBar;
    pbPaused: TW11ProgressBar;
    pbError: TW11ProgressBar;
    tbRings: TW11TextBlock;
    prValue: TW11ProgressRing;
    prIndeterminate: TW11ProgressRing;
    prLarge: TW11ProgressRing;
    PageNav: TW11Card;
    tbNavTitle: TW11TextBlock;
    CommandBar1: TW11CommandBar;
    tbCommand: TW11TextBlock;
    TabView1: TW11TabView;
    TabPage1: TW11Card;
    tbTab1: TW11TextBlock;
    TabPage2: TW11Card;
    tbTab2: TW11TextBlock;
    TabPage3: TW11Card;
    tbTab3: TW11TextBlock;
    tsTabSetting: TW11ToggleSwitch;
    PageLayout: TW11Card;
    tbLayoutTitle: TW11TextBlock;
    LayoutStack: TW11Card;
    Expander1: TW11Expander;
    tsExpander: TW11ToggleSwitch;
    Spacer1: TW11Card;
    Expander2: TW11Expander;
    tbExpander2: TW11TextBlock;
    ibInfo: TW11InfoBar;
    ibSuccess: TW11InfoBar;
    ibWarning: TW11InfoBar;
    ibError: TW11InfoBar;
    PageSettings: TW11Card;
    tbSettingsTitle: TW11TextBlock;
    cardTheme: TW11Card;
    tbTheme: TW11TextBlock;
    rbSystem: TW11RadioButton;
    rbLight: TW11RadioButton;
    rbDark: TW11RadioButton;
    cardBackdrop: TW11Card;
    tbBackdrop: TW11TextBlock;
    cbBackdrop: TW11ComboBox;
    cardAccent: TW11Card;
    tbAccent: TW11TextBlock;
    cbAccent: TW11ComboBox;
    cardEngine: TW11Card;
    tbEngine: TW11TextBlock;
    cbEngine: TW11ComboBox;
    cardAbout: TW11Card;
    tbAbout: TW11TextBlock;
    PageMore: TW11Card;
    tbMoreTitle: TW11TextBlock;
    cardMenuButtons: TW11Card;
    tbMenuButtons: TW11TextBlock;
    ddbOptions: TW11DropDownButton;
    sbSave: TW11SplitButton;
    tgBold: TW11ToggleButton;
    tgItalic: TW11ToggleButton;
    tbMenuHint: TW11TextBlock;
    cardRating: TW11Card;
    tbRating: TW11TextBlock;
    Rating1: TW11RatingControl;
    Rating2: TW11RatingControl;
    cardSuggest: TW11Card;
    Suggest1: TW11AutoSuggestBox;
    tbSuggest: TW11TextBlock;
    cardSelectors: TW11Card;
    Breadcrumb1: TW11BreadcrumbBar;
    Selector1: TW11SelectorBar;
    Segmented1: TW11Segmented;
    cardPeople: TW11Card;
    Badge1: TW11InfoBadge;
    Badge2: TW11InfoBadge;
    Badge3: TW11InfoBadge;
    Person1: TW11PersonPicture;
    Person2: TW11PersonPicture;
    tbPeople: TW11TextBlock;
    PagePickers: TW11Card;
    tbPickersTitle: TW11TextBlock;
    cardCalendar: TW11Card;
    tbCalendar: TW11TextBlock;
    Calendar1: TW11CalendarView;
    cardDateTime: TW11Card;
    tbDateTime: TW11TextBlock;
    DatePicker1: TW11CalendarDatePicker;
    TimePicker1: TW11TimePicker;
    TimePicker24: TW11TimePicker;
    tbPicked: TW11TextBlock;
    PageCollections: TW11Card;
    tbCollectionsTitle: TW11TextBlock;
    cardList: TW11Card;
    tbList: TW11TextBlock;
    ListView1: TW11ListView;
    tsMultiple: TW11ToggleSwitch;
    cardTree: TW11Card;
    tbTree: TW11TextBlock;
    TreeView1: TW11TreeView;
    tbCollectionsStatus: TW11TextBlock;
    PageLayout2: TW11Card;
    tbLayout2Title: TW11TextBlock;
    ScrollLayout: TW11ScrollViewer;
    scSound: TW11SettingsCard;
    tsSound: TW11ToggleSwitch;
    scLanguage: TW11SettingsCard;
    cbLanguage: TW11ComboBox;
    scAbout2: TW11SettingsCard;
    seNotify: TW11SettingsExpander;
    tsNotify: TW11ToggleSwitch;
    scBanners: TW11SettingsCard;
    tsBanners: TW11ToggleSwitch;
    scSoundRow: TW11SettingsCard;
    tsSoundRow: TW11ToggleSwitch;
    dvPanes: TW11Divider;
    Split1: TW11SplitView;
    tbSplitContent: TW11TextBlock;
    btnPane: TW11Button;
    Split1Pane: TW11Card;
    tbPaneTitle: TW11TextBlock;
    W11PopupMenu1: TW11PopupMenu;
    miCut: TMenuItem;
    miCopy: TMenuItem;
    miPaste: TMenuItem;
    miSep1: TMenuItem;
    miWrap: TMenuItem;
    miSort: TMenuItem;
    miSortName: TMenuItem;
    miSortDate: TMenuItem;
    miSortSize: TMenuItem;
    PageDialogs: TW11Card;
    tbDialogsTitle: TW11TextBlock;
    cardDialogs: TW11Card;
    tbDialogs: TW11TextBlock;
    btnContentDialog: TW11Button;
    btnMessageDialog: TW11Button;
    tbDialogResult: TW11TextBlock;
    cardTips: TW11Card;
    tbTips: TW11TextBlock;
    btnTip: TW11Button;
    btnTipTarget: TW11Button;
    DialogContent: TW11Card;
    tbDialogContent: TW11TextBlock;
    txtDialogName: TW11TextBox;
    ContentDialog1: TW11ContentDialog;
    TeachingTip1: TW11TeachingTip;
    W11Window1: TW11Window;
    W11Theme1: TW11Theme;
    PageExtras: TW11Card;
    tbExtrasTitle: TW11TextBlock;
    cardMenuBar: TW11Card;
    MenuBar1: TW11MenuBar;
    cardRanges: TW11Card;
    tbRanges: TW11TextBlock;
    Range1: TW11RangeSelector;
    tbRange: TW11TextBlock;
    VSlider1: TW11Slider;
    Pips1: TW11PipsPager;
    cardRadios: TW11Card;
    Radios1: TW11RadioButtons;
    Skeleton1: TW11Skeleton;
    cardCharts: TW11Card;
    Chart1: TW11Chart;
    Chart2: TW11Chart;
    Spark1: TW11Sparkline;
    Spark2: TW11Sparkline;
    PageGrids: TW11Card;
    tbGridsTitle: TW11TextBlock;
    cardGridView: TW11Card;
    GridView1: TW11GridView;
    cardFlip: TW11Card;
    FlipView1: TW11FlipView;
    cardDataGrid: TW11Card;
    DataGrid1: TW11DataGrid;
    PageColorTokens: TW11Card;
    tbColorTokensTitle: TW11TextBlock;
    cardColorPicker: TW11Card;
    tbColorPicker: TW11TextBlock;
    ColorPicker1: TW11ColorPicker;
    cardColorButton: TW11Card;
    tbColorButton: TW11TextBlock;
    ColorButton1: TW11ColorPickerButton;
    tbColorChosen: TW11TextBlock;
    cardTokens: TW11Card;
    Tokens1: TW11TokenizingTextBox;
    tbTokens: TW11TextBlock;
    PageFlyouts: TW11Card;
    tbFlyoutsTitle: TW11TextBlock;
    cardFlyout: TW11Card;
    tbFlyout: TW11TextBlock;
    btnFlyout: TW11Button;
    tbFlyoutResult: TW11TextBlock;
    cardNotes: TW11Card;
    tbNotes: TW11TextBlock;
    btnNoteInfo: TW11Button;
    btnNoteSuccess: TW11Button;
    btnNoteWarning: TW11Button;
    btnNoteError: TW11Button;
    cardShell: TW11Card;
    tbShell: TW11TextBlock;
    cbTaskbar: TW11ComboBox;
    tsTray: TW11ToggleSwitch;
    tsMinimizeToTray: TW11ToggleSwitch;
    FlyoutContent: TW11Card;
    tbFlyoutContent: TW11TextBlock;
    txtFlyoutName: TW11TextBox;
    btnFlyoutOk: TW11Button;
    PagePanels: TW11Card;
    tbPanelsTitle: TW11TextBlock;
    cardStack: TW11Card;
    tbStack: TW11TextBlock;
    Stack1: TW11StackPanel;
    btnStack1: TW11Button;
    btnStack2: TW11Button;
    btnStack3: TW11Button;
    cardWrap: TW11Card;
    tbWrap: TW11TextBlock;
    Wrap1: TW11WrapPanel;
    btnWrap1: TW11Button;
    btnWrap2: TW11Button;
    btnWrap3: TW11Button;
    btnWrap4: TW11Button;
    btnWrap5: TW11Button;
    btnWrap6: TW11Button;
    cardUniform: TW11Card;
    tbUniform: TW11TextBlock;
    Uniform1: TW11UniformGrid;
    btnUni1: TW11Button;
    btnUni2: TW11Button;
    btnUni3: TW11Button;
    btnUni4: TW11Button;
    btnUni5: TW11Button;
    btnUni6: TW11Button;
    cardGrid: TW11Card;
    tbGridTitle: TW11TextBlock;
    Grid1: TW11Grid;
    tbGridName: TW11TextBlock;
    txtGrid1: TW11TextBox;
    txtGrid2: TW11TextBox;
    btnGridWide: TW11Button;
    Headered1: TW11HeaderedContent;
    txtHeadered: TW11TextBox;
    Viewbox1: TW11Viewbox;
    cardScaled: TW11Card;
    tbScaled: TW11TextBlock;
    btnScaled: TW11Button;
    Image1: TW11Image;
    Shadow1: TW11ShadowPanel;
    tbShadow: TW11TextBlock;
    MainMenu1: TMainMenu;
    miFile: TMenuItem;
    miNew: TMenuItem;
    miOpen: TMenuItem;
    miSep2: TMenuItem;
    miExit: TMenuItem;
    miEdit: TMenuItem;
    miUndo: TMenuItem;
    miRedo: TMenuItem;
    miView: TMenuItem;
    miZoomIn: TMenuItem;
    miZoomOut: TMenuItem;
    Flyout1: TW11Flyout;
    Notification1: TW11Notification;
    TaskbarProgress1: TW11TaskbarProgress;
    TrayIcon1: TW11TrayIcon;
    PageTextInput: TW11Card;
    tbTextInputTitle: TW11TextBlock;
    cardTextArea: TW11Card;
    TextArea1: TW11TextArea;
    TextArea2: TW11TextArea;
    tbLines: TW11TextBlock;
    cardHotkey: TW11Card;
    Hotkey1: TW11HotkeyBox;
    Hotkey2: TW11HotkeyBox;
    tbHotkey: TW11TextBlock;
    cardDateRange: TW11Card;
    DateRange1: TW11DateRangePicker;
    tbDateRange: TW11TextBlock;
    cardEditCombo: TW11Card;
    EditCombo1: TW11EditableComboBox;
    tbEditCombo: TW11TextBlock;
    PageCommands: TW11Card;
    tbCommandsTitle: TW11TextBlock;
    TabbedBar1: TW11TabbedCommandBar;
    cardPalette: TW11Card;
    tbPalette: TW11TextBlock;
    btnPalette: TW11Button;
    tbCommandResult: TW11TextBlock;
    CommandPalette1: TW11CommandPalette;
    PagePaging: TW11Card;
    tbPagingTitle: TW11TextBlock;
    cardPager: TW11Card;
    Pager1: TW11Pager;
    Pager2: TW11Pager;
    tbPage: TW11TextBlock;
    cardChips: TW11Card;
    Chips1: TW11ChipGroup;
    Chips2: TW11ChipGroup;
    cardStepper: TW11Card;
    Stepper1: TW11Stepper;
    btnStepBack: TW11Button;
    btnStepNext: TW11Button;
    StatusBar1: TW11StatusBar;
    PageSplit: TW11Card;
    tbSplitTitle: TW11TextBlock;
    Dock1: TW11DockPanel;
    cardDockTop: TW11Card;
    tbDockTop: TW11TextBlock;
    cardDockLeft: TW11Card;
    tbDockLeft: TW11TextBlock;
    Splitter1: TW11Splitter;
    cardDockFill: TW11Card;
    tbDockFill: TW11TextBlock;
    Drop1: TW11DropArea;
    ListDetails1: TW11ListDetailsView;
    cardMailDetails: TW11Card;
    tbMailFolder: TW11TextBlock;
    tbMailInfo: TW11TextBlock;
    PageGauges: TW11Card;
    tbGaugesTitle: TW11TextBlock;
    cardPie: TW11Card;
    Pie1: TW11Chart;
    cardDonut: TW11Card;
    Donut1: TW11Chart;
    cardGauges: TW11Card;
    Gauge1: TW11RadialGauge;
    Gauge2: TW11RadialGauge;
    tbGauge: TW11TextBlock;
    PageOverview: TW11Card;
    tbOverviewTitle: TW11TextBlock;
    cardOvButtons: TW11Card;
    ovAccent: TW11Button;
    ovStandard: TW11Button;
    ovToggle: TW11ToggleSwitch;
    ovCheck: TW11CheckBox;
    ovRadioLight: TW11RadioButton;
    ovRadioDark: TW11RadioButton;
    ovHyperlink: TW11Button;
    cardOvText: TW11Card;
    ovName: TW11TextBox;
    ovRole: TW11ComboBox;
    ovCopies: TW11NumberBox;
    cardOvValues: TW11Card;
    ovSlider: TW11Slider;
    ovRating: TW11RatingControl;
    ovProgress: TW11ProgressBar;
    ovRing: TW11ProgressRing;
    ovRing2: TW11ProgressRing;
    ovBadge: TW11InfoBadge;
    ovBadge2: TW11InfoBadge;
    ovInfo: TW11InfoBar;
    cardOvChips: TW11Card;
    ovSelector: TW11SelectorBar;
    ovChips: TW11ChipGroup;
    cardOvPerson: TW11Card;
    ovPerson: TW11PersonPicture;
    ovGauge: TW11RadialGauge;
    cardOvChart: TW11Card;
    ovChart: TW11Chart;
    cardOvSteps: TW11Card;
    ovStepper: TW11Stepper;
    ovPager: TW11Pager;
    PageFonts: TW11Card;
    tbFontsTitle: TW11TextBlock;
    cardFonts: TW11Card;
    fnPicker: TW11FontPicker;
    fnPicker2: TW11FontPicker;
    fnSample: TW11TextBlock;
    cardMasks: TW11Card;
    fnPhone: TW11MaskedTextBox;
    fnDate: TW11MaskedTextBox;
    fnPostal: TW11MaskedTextBox;
    fnPhoneState: TW11TextBlock;
    cardDurations: TW11Card;
    fnTimer: TW11DurationPicker;
    fnBreak: TW11DurationPicker;
    fnTimerText: TW11TextBlock;
    PageTreeList: TW11Card;
    tbTreeListTitle: TW11TextBlock;
    cardTreeList: TW11Card;
    tlFiles: TW11TreeList;
    tbTreeListInfo: TW11TextBlock;
    cardTimeline: TW11Card;
    tmActivity: TW11Timeline;
    PageProps: TW11Card;
    tbPropsTitle: TW11TextBlock;
    cardProps: TW11Card;
    pgSettings: TW11PropertyGrid;
    accFaq: TW11Accordion;
    expFaq1: TW11Expander;
    tbFaq1: TW11TextBlock;
    expFaq2: TW11Expander;
    tbFaq2: TW11TextBlock;
    expFaq3: TW11Expander;
    tbFaq3: TW11TextBlock;
    tbPropsInfo: TW11TextBlock;
    tbFeedbackTitle: TW11TextBlock;
    cardFbWork: TW11Card;
    fbSave: TW11Button;
    fbRemember: TW11CheckBox;
    fbName: TW11TextBox;
    btnFbBusy: TW11Button;
    btnFbBusyForm: TW11Button;
    fbEmpty: TW11EmptyState;
    fbTile1: TW11MetricTile;
    fbTile2: TW11MetricTile;
    fbTile3: TW11MetricTile;
    fbHeatMap: TW11HeatMap;
    PageSystem: TW11Card;
    tbSystemTitle: TW11TextBlock;
    cardSwatches: TW11Card;
    tbSwatches: TW11TextBlock;
    swAccent: TW11ColorSwatches;
    cardGlyphs: TW11Card;
    tbGlyphs: TW11TextBlock;
    tbrGlyphs: TToolBar;
    tbtSave: TToolButton;
    tbtCopy: TToolButton;
    tbtCut: TToolButton;
    tbtPaste: TToolButton;
    tbtUndo: TToolButton;
    tbtRedo: TToolButton;
    tbGlyphInfo: TW11TextBlock;
    cardAdaptive: TW11Card;
    tbAdaptive: TW11TextBlock;
    cardAlways: TW11Card;
    tbAlways: TW11TextBlock;
    cardWideOnly: TW11Card;
    tbWideOnly: TW11TextBlock;
    BusyOverlay1: TW11BusyOverlay;
    BusyOverlay2: TW11BusyOverlay;
    tmFbBusy: TTimer;
    ThumbnailButtons1: TW11ThumbnailButtons;
    JumpList1: TW11JumpList;
    GlyphImageList1: TW11GlyphImageList;
    AdaptiveTrigger1: TW11AdaptiveTrigger;
    btnSysNote: TW11Button;
    btnSysProgress: TW11Button;
    tbSysNote: TW11TextBlock;
    SystemNotification1: TW11SystemNotification;
    SystemNotification2: TW11SystemNotification;
    tmSysProgress: TTimer;
    btnJumpList: TW11Button;
    tbJumpList: TW11TextBlock;
    PageStandard: TW11Card;
    tbStdTitle: TW11TextBlock;
    tbStdIntro: TW11TextBlock;
    tsCompose: TW11ToggleSwitch;
    tbrStd: TToolBar;
    tbtStdSave: TToolButton;
    tbtStdCopy: TToolButton;
    tbtStdCut: TToolButton;
    btnStd: TButton;
    cbStd: TCheckBox;
    rbStdOne: TRadioButton;
    rbStdTwo: TRadioButton;
    lblStd: TLabel;
    edStd: TEdit;
    cmbStd: TComboBox;
    grpStd: TGroupBox;
    rbStdInside: TRadioButton;
    cbStdInside: TCheckBox;
    pnlStd: TPanel;
    cardStd: TW11Card;
    lbStd: TListBox;
    mmStd: TMemo;
    lvStd: TListView;
    tvStd: TTreeView;
    trbStd: TTrackBar;
    pbStd: TProgressBar;
    dtpStd: TDateTimePicker;
    stStd: TStaticText;
    SearchBox: TW11SearchBox;
    PageSample: TW11Card;
    tbSampleTitle: TW11TextBlock;
    tbSampleIntro: TW11TextBlock;
    tbSampleLog: TW11TextBlock;
    WrapSample: TW11WrapPanel;
    chipDelphi: TW11SampleChip;
    chipPascal: TW11SampleChip;
    chipWindows: TW11SampleChip;
    chipNoClose: TW11SampleChip;
    chipDisabled: TW11SampleChip;
    btnSampleBack: TW11Button;
    procedure FormCreate(Sender: TObject);
    procedure ButtonClick(Sender: TObject);
    procedure Slider1Change(Sender: TObject);
    procedure SliderProgressChange(Sender: TObject);
    procedure CommandBar1ItemClick(Sender: TObject; Item: TW11Item);
    procedure TabView1AddTab(Sender: TObject);
    procedure ibSuccessAction(Sender: TObject);
    procedure ThemeRadioChange(Sender: TObject);
    procedure cbBackdropChange(Sender: TObject);
    procedure cbAccentChange(Sender: TObject);
    procedure cbEngineChange(Sender: TObject);
    procedure W11PopupMenu1GetIcon(Sender: TObject; Item: TMenuItem; var Icon: TW11Icon);
    procedure Suggest1QuerySubmitted(Sender: TObject; const QueryText: string; SuggestionIndex: Integer);
    procedure Breadcrumb1ItemClick(Sender: TObject; Item: TW11Item);
    procedure Calendar1Change(Sender: TObject);
    procedure DatePicker1Change(Sender: TObject);
    procedure ListView1Change(Sender: TObject);
    procedure tsMultipleChange(Sender: TObject);
    procedure scAbout2Click(Sender: TObject);
    procedure btnPaneClick(Sender: TObject);
    procedure btnContentDialogClick(Sender: TObject);
    procedure btnMessageDialogClick(Sender: TObject);
    procedure btnTipClick(Sender: TObject);
    procedure Range1Change(Sender: TObject);
    procedure ColorPicker1ColorChanged(Sender: TObject);
    procedure ColorButton1ColorChanged(Sender: TObject);
    procedure Tokens1Change(Sender: TObject);
    procedure btnFlyoutClick(Sender: TObject);
    procedure btnFlyoutOkClick(Sender: TObject);
    procedure btnNoteClick(Sender: TObject);
    procedure cbTaskbarChange(Sender: TObject);
    procedure tsTrayChange(Sender: TObject);
    procedure TextArea1Change(Sender: TObject);
    procedure Hotkey1Change(Sender: TObject);
    procedure DateRange1Change(Sender: TObject);
    procedure EditCombo1TextSubmitted(Sender: TObject; const QueryText: string; SuggestionIndex: Integer);
    procedure btnPaletteClick(Sender: TObject);
    procedure TabbedBar1ItemClick(Sender: TObject; Item: TW11Item);
    procedure CommandPalette1Execute(Sender: TObject; Command: TW11PaletteCommand; var Handled: Boolean);
    procedure Pager1Change(Sender: TObject);
    procedure Pager2Change(Sender: TObject);
    procedure btnStepBackClick(Sender: TObject);
    procedure btnStepNextClick(Sender: TObject);
    procedure Drop1FilesDropped(Sender: TObject; Files: TStrings);
    procedure ListDetails1SelectionChanged(Sender: TObject);
    procedure Gauge1Change(Sender: TObject);
    procedure fnPickerChange(Sender: TObject);
    procedure fnPhoneChange(Sender: TObject);
    procedure fnTimerChange(Sender: TObject);
    procedure tlFilesChange(Sender: TObject);
    procedure tlFilesSort(Sender: TObject; ACol: Integer; Ascending: Boolean; var Handled: Boolean);
    procedure tmActivityItemClick(Sender: TObject; Item: TW11TimelineItem);
    procedure pgSettingsChange(Sender: TObject; Prop: TW11GridProperty);
    procedure btnFbBusyClick(Sender: TObject);
    procedure btnFbBusyFormClick(Sender: TObject);
    procedure tmFbBusyTimer(Sender: TObject);
    procedure BusyOverlay1Cancel(Sender: TObject);
    procedure fbEmptyAction(Sender: TObject);
    procedure fbHeatMapDayClick(Sender: TObject; Date: TDateTime; Value: Double);
    procedure btnJumpListClick(Sender: TObject);
    procedure ThumbnailButtons1ButtonClick(Sender: TObject; Button: TW11ThumbButton);
    procedure swAccentChange(Sender: TObject);
    procedure AdaptiveTrigger1StateChanged(Sender: TObject);
    procedure tsComposeChange(Sender: TObject);
    procedure SampleChipChange(Sender: TObject);
    procedure SampleChipClose(Sender: TObject; var Hide: Boolean);
    procedure btnSampleBackClick(Sender: TObject);
    procedure btnSysNoteClick(Sender: TObject);
    procedure btnSysProgressClick(Sender: TObject);
    procedure SystemNotification1Click(Sender: TObject; const Arguments, Input: string);
    procedure SystemNotification1ButtonClick(Sender: TObject; Button: TW11ToastButton; const Input: string);
    procedure SystemNotification2ButtonClick(Sender: TObject; Button: TW11ToastButton; const Input: string);
    procedure tmSysProgressTimer(Sender: TObject);
  private
    FClicks: Integer;
    FTabs: Integer;
    FShowingEngine: Boolean;
    { the engine the painters draw with, and the engine's choice on the Settings page }
    procedure ShowEngine;
    procedure SetEngine(Value: TW11RenderEngine);
    { the search box in the title bar: it finds the gallery's pages }
    procedure FillSearchSuggestions;
    procedure SearchBoxQuerySubmitted(Sender: TObject; const QueryText: string; SuggestionIndex: Integer);
    { the image's picture and the data grid's rows: a form file holds neither }
    procedure MakeDemoPicture;
    procedure FillDataGrid;
    procedure FillHeatMap;
    procedure ShowPageFromCommandLine;
    procedure FillStandardPage;
    { the sample chips that are shown and chosen, in tbSampleLog }
    procedure ShowSampleChips;
  end;

var
  W11DemoForm: TW11DemoForm;

implementation

{$R *.dfm}

const
  { the accent colours of the Settings page, after the first entry (Windows') }
  AccentColors: array[1..5] of TColor = ($00D47800, $00107C10, $00B86487, $001050CA, $001C2BC4);

procedure TW11DemoForm.FormCreate(Sender: TObject);
begin
  FTabs := TabView1.Items.Count;
  TreeView1.FullExpand;
  MakeDemoPicture;
  FillDataGrid;
  FillHeatMap;
  FillStandardPage;
  FillSearchSuggestions;
  ShowSampleChips;
  ShowEngine;
  ShowPageFromCommandLine;
  { Windows 11 tooltips for every hint of the program }
  W11UseStyledHints(True);
end;

procedure TW11DemoForm.ButtonClick(Sender: TObject);
begin
  Inc(FClicks);
  if FClicks = 1 then
    tbClicks.Caption := 'Clicked once'
  else
    tbClicks.Caption := Format('Clicked %d times', [FClicks]);
end;

procedure TW11DemoForm.Slider1Change(Sender: TObject);
begin
  tbSlider.Caption := Format('Value: %d', [Slider1.Position]);
end;

procedure TW11DemoForm.SliderProgressChange(Sender: TObject);
begin
  pbValue.Position := SliderProgress.Position;
  prValue.Position := SliderProgress.Position;
end;

procedure TW11DemoForm.CommandBar1ItemClick(Sender: TObject; Item: TW11Item);
begin
  tbCommand.Caption := Format('You clicked %s.', [Item.Caption]);
end;

procedure TW11DemoForm.TabView1AddTab(Sender: TObject);
var
  Page: TW11Card;
  Text: TW11TextBlock;
  Item: TW11Item;
begin
  { a new tab with a page of its own, made like the pages of the .dfm }
  Inc(FTabs);
  Page := TW11Card.Create(Self);
  Page.Surface := sfSolid;
  Page.BoundsRect := TabPage1.BoundsRect;
  Page.Visible := False;
  Page.Parent := TabPage1.Parent;
  Text := TW11TextBlock.Create(Self);
  Text.SetBounds(24, 24, 700, 20);
  Text.Caption := Format('Document %d, added at run time.', [FTabs]);
  Text.Parent := Page;
  Item := TabView1.Items.Add;
  Item.Caption := Format('Document %d', [FTabs]);
  Item.Icon := TabView1.Items[0].Icon;
  Item.Page := Page;
  TabView1.ItemIndex := Item.Index;
end;

procedure TW11DemoForm.ibSuccessAction(Sender: TObject);
begin
  ibSuccess.Message := 'Undone.';
  ibSuccess.ActionCaption := '';
end;

procedure TW11DemoForm.ThemeRadioChange(Sender: TObject);
begin
  if not TW11RadioButton(Sender).Checked then Exit;
  if rbLight.Checked then
    W11Theme1.Mode := tmLight
  else if rbDark.Checked then
    W11Theme1.Mode := tmDark
  else
    W11Theme1.Mode := tmSystem;
end;

procedure TW11DemoForm.cbBackdropChange(Sender: TObject);
begin
  W11Window1.Backdrop := TW11Backdrop(cbBackdrop.ItemIndex);
end;

procedure TW11DemoForm.cbAccentChange(Sender: TObject);
begin
  if cbAccent.ItemIndex <= 0 then
    W11Theme1.AccentColor := clDefault
  else
    W11Theme1.AccentColor := AccentColors[cbAccent.ItemIndex];
end;

procedure TW11DemoForm.ShowEngine;
var
  InUse: string;
begin
  if W11RenderEngineInUse = reDirect2D then
    InUse := 'Direct2D and DirectWrite'
  else
    InUse := 'GDI+';
  tbEngine.Caption := 'Drawing engine (in use: ' + InUse + ')';
  FShowingEngine := True;
  try
    cbEngine.ItemIndex := Ord(W11Theme1.RenderEngine);
  finally
    FShowingEngine := False;
  end;
end;

procedure TW11DemoForm.SetEngine(Value: TW11RenderEngine);
begin
  if FShowingEngine then Exit;
  W11Theme1.RenderEngine := Value;
  ShowEngine;
end;

procedure TW11DemoForm.cbEngineChange(Sender: TObject);
begin
  SetEngine(TW11RenderEngine(cbEngine.ItemIndex));
end;

procedure TW11DemoForm.FillSearchSuggestions;
var
  I: Integer;
begin
  { the pages of the navigation view, each with its item's index: a form file cannot hold the
    indexes, so the list is made here }
  for I := 0 to Nav.Items.Count - 1 do
    if (Nav.Items[I].Page <> nil) and Nav.Items[I].Visible and not Nav.Items[I].Separator then
      SearchBox.Suggestions.AddObject(Nav.Items[I].Caption, TObject(I));
  SearchBox.OnQuerySubmitted := SearchBoxQuerySubmitted;
end;

procedure TW11DemoForm.SearchBoxQuerySubmitted(Sender: TObject; const QueryText: string;
  SuggestionIndex: Integer);
begin
  if SuggestionIndex < 0 then
  begin
    { nothing matches: the text stays selected to be typed over }
    MessageBeep(MB_OK);
    SearchBox.SelectAll;
    Exit;
  end;
  Nav.ItemIndex := Integer(SearchBox.Suggestions.Objects[SuggestionIndex]);
  SearchBox.Text := '';
end;

procedure TW11DemoForm.ShowSampleChips;
var
  I: Integer;
  C: TW11SampleChip;
  S: string;
begin
  S := '';
  for I := 0 to WrapSample.ControlCount - 1 do
    if WrapSample.Controls[I] is TW11SampleChip then
    begin
      C := TW11SampleChip(WrapSample.Controls[I]);
      if C.Visible and C.Checked then
      begin
        if S <> '' then S := S + ', ';
        S := S + C.Caption;
      end;
    end;
  if S = '' then S := 'none';
  tbSampleLog.Caption := 'Chosen: ' + S;
end;

procedure TW11DemoForm.SampleChipChange(Sender: TObject);
begin
  ShowSampleChips;
end;

procedure TW11DemoForm.SampleChipClose(Sender: TObject; var Hide: Boolean);
begin
  { hidden here rather than after the event, so that the list of the chosen chips leaves it out }
  Hide := False;
  TControl(Sender).Visible := False;
  ShowSampleChips;
end;

procedure TW11DemoForm.btnSampleBackClick(Sender: TObject);
var
  I: Integer;
begin
  for I := 0 to WrapSample.ControlCount - 1 do
    WrapSample.Controls[I].Visible := True;
  ShowSampleChips;
end;

procedure TW11DemoForm.W11PopupMenu1GetIcon(Sender: TObject; Item: TMenuItem; var Icon: TW11Icon);
begin
  { the menu items keep their glyph in Tag }
  Icon := TW11Icon(Item.Tag);
end;

procedure TW11DemoForm.Suggest1QuerySubmitted(Sender: TObject; const QueryText: string;
  SuggestionIndex: Integer);
begin
  if SuggestionIndex >= 0 then
    tbSuggest.Caption := Format('You chose %s.', [QueryText])
  else
    tbSuggest.Caption := Format('You searched for "%s".', [QueryText]);
end;

procedure TW11DemoForm.Breadcrumb1ItemClick(Sender: TObject; Item: TW11Item);
begin
  { going back up the path drops what lay below }
  Breadcrumb1.TrimAfter(Item.Index);
end;

procedure TW11DemoForm.Calendar1Change(Sender: TObject);
begin
  DatePicker1.Date := Calendar1.Date;
end;

procedure TW11DemoForm.DatePicker1Change(Sender: TObject);
begin
  if DatePicker1.Date = 0 then
    tbPicked.Caption := 'Pick a date'
  else
    tbPicked.Caption := 'Picked ' + DateToStr(DatePicker1.Date);
end;

procedure TW11DemoForm.ListView1Change(Sender: TObject);
begin
  if ListView1.SelectionMode = smMultiple then
    tbCollectionsStatus.Caption := Format('%d selected.', [ListView1.SelectedCount])
  else if ListView1.ItemIndex >= 0 then
    tbCollectionsStatus.Caption := Format('You picked %s.', [ListView1.Items[ListView1.ItemIndex].Caption]);
end;

procedure TW11DemoForm.tsMultipleChange(Sender: TObject);
begin
  if tsMultiple.IsOn then
    ListView1.SelectionMode := smMultiple
  else
    ListView1.SelectionMode := smSingle;
end;

procedure TW11DemoForm.scAbout2Click(Sender: TObject);
begin
  scAbout2.Description := 'Windows 11 Components for Delphi 6';
end;

procedure TW11DemoForm.btnPaneClick(Sender: TObject);
begin
  Split1.IsPaneOpen := not Split1.IsPaneOpen;
end;

procedure TW11DemoForm.btnContentDialogClick(Sender: TObject);
const
  Results: array[TW11DialogResult] of string = ('Cancelled', 'Saved', 'Not saved');
begin
  tbDialogResult.Caption := Results[ContentDialog1.Execute];
end;

procedure TW11DemoForm.btnMessageDialogClick(Sender: TObject);
begin
  if W11MessageDialog(Self, 'Delete the file?',
    'The file will be moved to the recycle bin. You can restore it from there.', 'Delete') = drPrimary then
    tbDialogResult.Caption := 'Deleted'
  else
    tbDialogResult.Caption := 'Kept';
end;

procedure TW11DemoForm.btnTipClick(Sender: TObject);
begin
  TeachingTip1.Show;
end;


procedure TW11DemoForm.MakeDemoPicture;
var
  Bmp: TBitmap;
  X, Y: Integer;
begin
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf24bit;
    Bmp.Width := 240;
    Bmp.Height := 150;
    for Y := 0 to Bmp.Height - 1 do
      for X := 0 to Bmp.Width - 1 do
        Bmp.Canvas.Pixels[X, Y] := RGB(X * 255 div Bmp.Width, Y * 255 div Bmp.Height, 200);
    Bmp.Canvas.Brush.Color := clYellow;
    Bmp.Canvas.Ellipse(90, 45, 150, 105);
    Image1.Picture.Assign(Bmp);
  finally
    Bmp.Free;
  end;
end;

procedure TW11DemoForm.FillDataGrid;
const
  Kinds: array[0..3] of string = ('Document', 'Picture', 'Music', 'Folder');
var
  I: Integer;
begin
  for I := 1 to 40 do
    DataGrid1.AddRow([Format('File %.2d', [I]), Kinds[I mod 4], IntToStr((I * 7919) mod 1000) + ' KB',
      DateToStr(Date - I), 'Ada']);
end;

procedure TW11DemoForm.Range1Change(Sender: TObject);
begin
  tbRange.Caption := Format('From %d to %d', [Range1.RangeStart, Range1.RangeEnd]);
end;

procedure TW11DemoForm.ColorPicker1ColorChanged(Sender: TObject);
begin
  ColorButton1.Color := ColorPicker1.Color;
end;

procedure TW11DemoForm.ColorButton1ColorChanged(Sender: TObject);
begin
  tbColorChosen.Caption := Format('Alpha %d', [ColorButton1.Alpha]);
end;

procedure TW11DemoForm.Tokens1Change(Sender: TObject);
begin
  tbTokens.Caption := Format('%d recipients', [Tokens1.Tokens.Count]);
end;

procedure TW11DemoForm.btnFlyoutClick(Sender: TObject);
begin
  Flyout1.ShowAt(btnFlyout);
end;

procedure TW11DemoForm.btnFlyoutOkClick(Sender: TObject);
begin
  tbFlyoutResult.Caption := Format('Renamed to %s.', [txtFlyoutName.Text]);
  Flyout1.Hide;
end;

procedure TW11DemoForm.btnNoteClick(Sender: TObject);
const
  Titles: array[TW11InfoSeverity] of string = ('Information', 'Saved', 'Disk almost full', 'Upload failed');
  Texts: array[TW11InfoSeverity] of string = ('A new version is available.', 'The document was saved.',
    'Less than 1 GB is left on drive C.', 'The connection was lost.');
var
  S: TW11InfoSeverity;
begin
  S := TW11InfoSeverity(TComponent(Sender).Tag);
  Notification1.ShowNotice(Titles[S], Texts[S], S);
end;

procedure TW11DemoForm.cbTaskbarChange(Sender: TObject);
begin
  { the items are in TW11TaskbarState's order }
  TaskbarProgress1.State := TW11TaskbarState(cbTaskbar.ItemIndex);
  TaskbarProgress1.Position := 40;
end;

procedure TW11DemoForm.tsTrayChange(Sender: TObject);
begin
  TrayIcon1.Visible := tsTray.IsOn;
  TrayIcon1.MinimizeToTray := tsMinimizeToTray.IsOn;
end;
procedure TW11DemoForm.TextArea1Change(Sender: TObject);
begin
  tbLines.Caption := Format('%d lines', [TextArea1.Lines.Count]);
end;

procedure TW11DemoForm.Hotkey1Change(Sender: TObject);
begin
  if Hotkey1.ShortCut = 0 then
    tbHotkey.Caption := 'No shortcut'
  else
    tbHotkey.Caption := 'Shortcut: ' + Hotkey1.ShortCutText;
end;

procedure TW11DemoForm.DateRange1Change(Sender: TObject);
begin
  tbDateRange.Caption := Format('%d days', [DateRange1.DayCount]);
end;

procedure TW11DemoForm.EditCombo1TextSubmitted(Sender: TObject; const QueryText: string;
  SuggestionIndex: Integer);
begin
  if SuggestionIndex >= 0 then
    tbEditCombo.Caption := Format('Size %s, from the list', [QueryText])
  else
    tbEditCombo.Caption := Format('Size %s, typed', [QueryText]);
end;

procedure TW11DemoForm.btnPaletteClick(Sender: TObject);
begin
  CommandPalette1.Execute;
end;

procedure TW11DemoForm.TabbedBar1ItemClick(Sender: TObject; Item: TW11Item);
begin
  tbCommandResult.Caption := Format('%s on the %s tab', [Item.Caption, TabbedBar1.CurrentTab.Caption]);
end;

procedure TW11DemoForm.CommandPalette1Execute(Sender: TObject; Command: TW11PaletteCommand;
  var Handled: Boolean);
begin
  tbCommandResult.Caption := 'Ran: ' + string(Command.Caption);
  if Command.Source is TW11Item then
    case TW11Item(Command.Source).Tag of
      1: W11Theme1.Mode := tmDark;
      2: W11Theme1.Mode := tmLight;
      3: Nav.ItemIndex := 0;
    end;
end;

procedure TW11DemoForm.Pager1Change(Sender: TObject);
begin
  Pager2.SelectedPageIndex := Pager1.SelectedPageIndex;
  tbPage.Caption := Format('Page %d of %d', [Pager1.SelectedPageIndex + 1, Pager1.NumberOfPages]);
end;

procedure TW11DemoForm.Pager2Change(Sender: TObject);
begin
  Pager1.SelectedPageIndex := Pager2.SelectedPageIndex;
end;

procedure TW11DemoForm.btnStepBackClick(Sender: TObject);
begin
  Stepper1.Previous;
end;

procedure TW11DemoForm.btnStepNextClick(Sender: TObject);
begin
  if not Stepper1.Next then
    StatusBar1.Panels[1].Text := 'All steps done';
end;

procedure TW11DemoForm.Drop1FilesDropped(Sender: TObject; Files: TStrings);
begin
  Drop1.Description := Format('%d file(s): %s', [Files.Count, ExtractFileName(Files[0])]);
end;

procedure TW11DemoForm.ListDetails1SelectionChanged(Sender: TObject);
begin
  if ListDetails1.SelectedItem <> nil then
    tbMailFolder.Caption := ListDetails1.SelectedItem.Caption;
end;

procedure TW11DemoForm.Gauge1Change(Sender: TObject);
begin
  Gauge2.Position := Gauge1.Position;
end;

procedure TW11DemoForm.ShowPageFromCommandLine;
var
  I, J: Integer;
begin
  { the jump list's tasks start the gallery with /page <name>: the navigation item whose page is
    Page<name> is selected }
  for I := 1 to ParamCount - 1 do
    if SameText(ParamStr(I), '/page') then
      for J := 0 to Nav.Items.Count - 1 do
        if (Nav.Items[J].Page <> nil) and SameText(Nav.Items[J].Page.Name, 'Page' + ParamStr(I + 1)) then
          Nav.ItemIndex := J;
end;

procedure TW11DemoForm.FillHeatMap;
var
  I: Integer;
begin
  RandSeed := 7;
  for I := 0 to 370 do
    if Random(10) > 2 then
      fbHeatMap.SetValue(Date - I, Random(12));
end;

procedure TW11DemoForm.fnPickerChange(Sender: TObject);
begin
  fnSample.Font.Name := fnPicker.FontName;
  fnSample.Font.Height := -20;
end;

procedure TW11DemoForm.fnPhoneChange(Sender: TObject);
begin
  if fnPhone.IsComplete then
    fnPhoneState.Caption := 'Complete: ' + fnPhone.Text
  else
    fnPhoneState.Caption := 'Type a phone number';
end;

procedure TW11DemoForm.fnTimerChange(Sender: TObject);
begin
  fnTimerText.Caption := Format('%d seconds', [fnTimer.Duration]);
end;

procedure TW11DemoForm.tlFilesChange(Sender: TObject);
begin
  if tlFiles.Selected <> nil then
    tbTreeListInfo.Caption := Format('%s - %s', [tlFiles.Selected.Text, tlFiles.Cells[tlFiles.Selected, 2]]);
end;

procedure TW11DemoForm.tlFilesSort(Sender: TObject; ACol: Integer; Ascending: Boolean; var Handled: Boolean);
const
  Directions: array[Boolean] of string = ('descending', 'ascending');
begin
  { the nodes keep their order; the header shows the column and the direction }
  tbTreeListInfo.Caption := Format('Sort by %s, %s', [tlFiles.Columns[ACol].Caption, Directions[Ascending]]);
end;

procedure TW11DemoForm.tmActivityItemClick(Sender: TObject; Item: TW11TimelineItem);
begin
  tbTreeListInfo.Caption := Item.Title;
end;

procedure TW11DemoForm.pgSettingsChange(Sender: TObject; Prop: TW11GridProperty);
begin
  tbPropsInfo.Caption := Format('%s is now %s', [Prop.Name, Prop.Value]);
end;

procedure TW11DemoForm.btnFbBusyClick(Sender: TObject);
begin
  BusyOverlay1.Show;
  tmFbBusy.Enabled := True;
end;

procedure TW11DemoForm.btnFbBusyFormClick(Sender: TObject);
begin
  BusyOverlay2.Show;
  tmFbBusy.Enabled := True;
end;

procedure TW11DemoForm.tmFbBusyTimer(Sender: TObject);
begin
  tmFbBusy.Enabled := False;
  BusyOverlay1.Hide;
  BusyOverlay2.Hide;
end;

procedure TW11DemoForm.BusyOverlay1Cancel(Sender: TObject);
begin
  tmFbBusy.Enabled := False;
  BusyOverlay1.Hide;
end;

procedure TW11DemoForm.fbEmptyAction(Sender: TObject);
begin
  fbEmpty.Title := 'Message sent';
  fbEmpty.ActionCaption := '';
end;

procedure TW11DemoForm.fbHeatMapDayClick(Sender: TObject; Date: TDateTime; Value: Double);
begin
  fbEmpty.Text := Format('%s: %g', [DateToStr(Date), Value]);
end;

procedure TW11DemoForm.btnJumpListClick(Sender: TObject);
begin
  if JumpList1.Apply then
    tbJumpList.Caption := 'Jump list set: right-click the program on the taskbar'
  else
    tbJumpList.Caption := Format('The jump list was refused ($%.8x)', [JumpList1.LastResult]);
end;

procedure TW11DemoForm.ThumbnailButtons1ButtonClick(Sender: TObject; Button: TW11ThumbButton);
begin
  tbJumpList.Caption := 'Thumbnail button: ' + Button.Hint;
end;

procedure TW11DemoForm.swAccentChange(Sender: TObject);
begin
  W11Theme1.AccentColor := swAccent.Color;
end;

procedure TW11DemoForm.AdaptiveTrigger1StateChanged(Sender: TObject);
begin
  if AdaptiveTrigger1.CurrentState >= 0 then
    tbAdaptive.Caption := Format('Adaptive layout: the %s state (make the window narrower than 1100 pixels, or wider)',
      [AdaptiveTrigger1.States[AdaptiveTrigger1.CurrentState].Caption]);
end;

procedure TW11DemoForm.FillStandardPage;
var
  Item: TListItem;
  Root: TTreeNode;
begin
  Item := lvStd.Items.Add;
  Item.Caption := 'Report.docx';
  Item.SubItems.Add('24 KB');
  Item := lvStd.Items.Add;
  Item.Caption := 'Photo.jpg';
  Item.SubItems.Add('3.1 MB');
  Item := lvStd.Items.Add;
  Item.Caption := 'Notes.txt';
  Item.SubItems.Add('2 KB');
  Root := tvStd.Items.Add(nil, 'Documents');
  tvStd.Items.AddChild(Root, 'Report.docx');
  tvStd.Items.AddChild(Root, 'Notes.txt');
  tvStd.Items.Add(nil, 'Pictures');
  Root.Expand(False);
end;

procedure TW11DemoForm.tsComposeChange(Sender: TObject);
begin
  W11Window1.ComposeStandardControls := tsCompose.IsOn;
end;

procedure TW11DemoForm.btnSysNoteClick(Sender: TObject);
begin
  if SystemNotification1.Show then
    tbSysNote.Caption := 'Reply in the notification, or click it'
  else
    tbSysNote.Caption := Format('The notification was not shown ($%.8x)', [SystemNotification1.LastResult]);
end;

procedure TW11DemoForm.SystemNotification1Click(Sender: TObject; const Arguments, Input: string);
begin
  tbSysNote.Caption := 'The notification was clicked';
end;

procedure TW11DemoForm.SystemNotification1ButtonClick(Sender: TObject; Button: TW11ToastButton;
  const Input: string);
begin
  if Button.Index = 0 then
    tbSysNote.Caption := Format('Replied: %s', [Input])
  else
    tbSysNote.Caption := 'Marked as read';
end;

procedure TW11DemoForm.btnSysProgressClick(Sender: TObject);
begin
  tmSysProgress.Enabled := False;
  SystemNotification2.Progress.Value := 0;
  SystemNotification2.Progress.Status := 'Downloading...';
  if SystemNotification2.Show then
  begin
    tmSysProgress.Enabled := True;
    tbSysNote.Caption := 'The bar moves in the notification';
  end
  else
    tbSysNote.Caption := Format('The notification was not shown ($%.8x)', [SystemNotification2.LastResult]);
end;

procedure TW11DemoForm.tmSysProgressTimer(Sender: TObject);
var
  P: TW11ToastProgress;
begin
  { each change of the progress updates the notification shown }
  P := SystemNotification2.Progress;
  P.Value := P.Value + 5;
  if P.Value >= 100 then
  begin
    tmSysProgress.Enabled := False;
    P.Status := 'Done';
    tbSysNote.Caption := 'Downloaded';
  end;
end;

procedure TW11DemoForm.SystemNotification2ButtonClick(Sender: TObject; Button: TW11ToastButton;
  const Input: string);
begin
  tmSysProgress.Enabled := False;
  SystemNotification2.Hide;
  tbSysNote.Caption := 'The download was cancelled';
end;

end.