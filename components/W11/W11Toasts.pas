{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Toasts;

{ System notifications: TW11SystemNotification shows Windows' own toast
  notifications - the ones that pop up at the corner of the screen and stay in
  Notification Center - from a desktop program that is not packaged.

  Class tree, and what to override in a descendant:

    TW11ToastButton(s)      a button of the toast: Caption, Arguments, an
                            ImageFile, NextToInput (beside the text box), Tag,
                            OnClick.
    TW11ToastProgress       the toast's progress bar: Visible, Title, Value
                            (-1: indeterminate), ValueText, Status. A change
                            while the toast is shown updates it in place.
    TW11SystemNotification  the toast: texts, images, buttons, a text box or a
                            choice, the progress bar, the sound, the scenario,
                            Tag / Group; Show, Hide, Remove, ClearAll. Override
                            BuildXml for a layout of one's own (the toast
                            schema's XML), DoClick / DoButtonClick /
                            DoDismissed / DoFailed for other reactions,
                            ShowFallback for another way where Windows has no
                            toasts, RegisterApp for another registration.

  Windows 10 and later: the toast goes through WinRT's
  ToastNotificationManager, whose interfaces are declared below (combase.dll,
  bound at first use). Windows shows a toast of a program that is not packaged
  under an AppUserModelID registered in
  HKCU\Software\Classes\AppUserModelId\<id> with a display name and an icon:
  the first Show of the process writes it (UnregisterApp takes it away again).
  Windows reports the events on a thread of its own; the component posts them
  to its window, so OnClick, OnButtonClick, OnDismissed and OnFailed run on the
  main thread. They come while the program runs: a click on a toast of a
  program that has ended starts nothing.

  Before Windows 10, or when Windows refuses the toast, the title and the
  text show as a balloon of the notification area (FallbackToBalloon): from
  TrayIcon when one is set, else from an icon the component shows for the
  balloon and removes when it closes. }

interface

uses Windows, Messages, SysUtils, Classes, Forms, W11Shell;

type
  { The kind of toast: reminders and alarms stay on screen until the user acts (they need a button),
    an incoming call shows as a call, an urgent one breaks through Do Not Disturb (Windows 11). }
  TW11ToastScenario = (tscDefault, tscReminder, tscAlarm, tscIncomingCall, tscUrgent);
  { Windows' notification sounds; the looping alarm and call loop only with those scenarios. }
  TW11ToastSound = (tsoDefault, tsoSilent, tsoIM, tsoMail, tsoReminder, tsoSMS, tsoAlarm, tsoCall);
  { What the user may enter in the toast: nothing, a line of text, one of Choices. }
  TW11ToastInput = (tinNone, tinText, tinChoice);
  { Why a toast went: the user closed it, the program hid it, its time on screen ran out (it stays in
    Notification Center then). }
  TW11ToastDismissal = (tdUserCanceled, tdApplicationHidden, tdTimedOut);
  { Whether Windows shows the program's toasts (Settings > System > Notifications). }
  TW11ToastSetting = (tstEnabled, tstDisabledForApp, tstDisabledForUser, tstDisabledByPolicy,
    tstDisabledByManifest, tstUnavailable);

  TW11SystemNotification = class;

  { A button of the toast (at most five are shown). }
  TW11ToastButton = class(TCollectionItem)
  private
    FCaption: string;
    FArguments: string;
    FImageFile: string;
    FNextToInput: Boolean;
    FTag: Integer;
    FOnClick: TNotifyEvent;
  protected
    function GetDisplayName: string; override;
  public
    procedure Assign(Source: TPersistent); override;
  published
    { Given to OnButtonClick with the button. }
    property Arguments: string read FArguments write FArguments;
    property Caption: string read FCaption write FCaption;
    { An icon on the button: a .png file (16 x 16 at 100 %). }
    property ImageFile: string read FImageFile write FImageFile;
    { Beside the text box instead of under it (a Send button); with Input tinText only. }
    property NextToInput: Boolean read FNextToInput write FNextToInput default False;
    property Tag: Integer read FTag write FTag default 0;
    { The button was clicked (Sender: the button), before the component's OnButtonClick. }
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

  TW11ToastButtons = class(TOwnedCollection)
  private
    function GetItem(Index: Integer): TW11ToastButton;
  public
    function Add: TW11ToastButton;
    property Items[Index: Integer]: TW11ToastButton read GetItem; default;
  end;

  { The progress bar of the toast. }
  TW11ToastProgress = class(TPersistent)
  private
    FOwner: TW11SystemNotification;
    FVisible: Boolean;
    FTitle: string;
    FStatus: string;
    FValueText: string;
    FValue: Integer;
    procedure SetVisible(Value: Boolean);
    procedure SetTitle(const Value: string);
    procedure SetStatus(const Value: string);
    procedure SetValueText(const Value: string);
    procedure SetValue(Value: Integer);
    procedure Changed;
  protected
    function GetOwner: TPersistent; override;
  public
    constructor Create(AOwner: TW11SystemNotification);
    procedure Assign(Source: TPersistent); override;
  published
    { Under the bar at the left ("Downloading..."). }
    property Status: string read FStatus write SetStatus;
    { Above the bar. }
    property Title: string read FTitle write SetTitle;
    { 0 .. 100; -1: indeterminate (dots that run). }
    property Value: Integer read FValue write SetValue default 0;
    { Under the bar at the right ("3 of 10 files"); empty: the percentage. }
    property ValueText: string read FValueText write SetValueText;
    { The toast has a progress bar. Shown before the toast, not added to a toast already shown. }
    property Visible: Boolean read FVisible write SetVisible default False;
  end;

  TW11ToastClickEvent = procedure(Sender: TObject; const Arguments, Input: string) of object;
  TW11ToastButtonEvent = procedure(Sender: TObject; Button: TW11ToastButton; const Input: string) of object;
  TW11ToastDismissEvent = procedure(Sender: TObject; Reason: TW11ToastDismissal) of object;
  TW11ToastFailEvent = procedure(Sender: TObject; ErrorCode: HRESULT) of object;

  TW11SystemNotification = class(TComponent)
  private
    FAppUserModelID: string;
    FAppName: string;
    FAppIconFile: string;
    FTitle: string;
    FMessage: string;
    FDetail: string;
    FAttribution: string;
    FLogoFile: string;
    FLogoCircle: Boolean;
    FHeroImageFile: string;
    FImageFile: string;
    FArguments: string;
    FButtons: TW11ToastButtons;
    FInput: TW11ToastInput;
    FInputTitle: string;
    FInputPlaceholder: string;
    FChoices: TStrings;
    FDefaultChoice: Integer;
    FProgress: TW11ToastProgress;
    FScenario: TW11ToastScenario;
    FSound: TW11ToastSound;
    FLongDuration: Boolean;
    FTag: string;
    FGroup: string;
    FExpiresAfter: Integer;
    FSuppressPopup: Boolean;
    FActivateOnClick: Boolean;
    FFallbackToBalloon: Boolean;
    FTrayIcon: TW11TrayIcon;
    FOwnIcon: TW11TrayIcon;
    FWnd: HWND;
    FNotifier: IUnknown;
    FNotifierID: string;
    FShownList: TList;
    FLast: TObject;
    FShownTag: string;
    FShownGroup: string;
    FSequence: Cardinal;
    FChoiceIndex: Integer;
    FLastResult: HRESULT;
    FOnClick: TW11ToastClickEvent;
    FOnButtonClick: TW11ToastButtonEvent;
    FOnDismissed: TW11ToastDismissEvent;
    FOnFailed: TW11ToastFailEvent;
    procedure SetButtons(Value: TW11ToastButtons);
    procedure SetChoices(Value: TStrings);
    procedure SetProgress(Value: TW11ToastProgress);
    procedure SetTrayIcon(Value: TW11TrayIcon);
    procedure WndProc(var Msg: TMessage);
    procedure HandleEvent(P: Pointer);
    procedure OwnBalloonClick(Sender: TObject);
    procedure OwnBalloonClosed(Sender: TObject);
    function Notifier: IUnknown;
    function ShowToast: Boolean;
    function ProgressData: IUnknown;
    function FindShown(Id: Integer): Integer;
    procedure DropShown(Index: Integer);
    function GetShown: Boolean;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { The toast's XML (the schema of Windows' toast content, template ToastGeneric) from the
      properties: override for a layout of one's own. Buttons report "#w11button:<index>" as their
      arguments, the text box is "w11text", the choice "w11choice" with the items "c<index>"; the
      progress bar binds progressTitle, progressValue, progressValueString and progressStatus
      (each in braces). }
    function BuildXml: WideString; virtual;
    { Registers AppID with AppDisplayName and the icon for Windows' notifications (once per process
      and ID). }
    procedure RegisterApp; virtual;
    { Shows the notification where Windows has no toasts or refused it: a balloon of the
      notification area. True when it was shown. }
    function ShowFallback: Boolean; virtual;
    { The toast's body was clicked (or the balloon): brings the program forward with
      ActivateOnClick, then OnClick. }
    procedure DoClick(const Arguments, Input: string); virtual;
    { A button of the toast was clicked: the button's OnClick, then OnButtonClick. }
    procedure DoButtonClick(Button: TW11ToastButton; const Input: string); virtual;
    procedure DoDismissed(Reason: TW11ToastDismissal); virtual;
    procedure DoFailed(ErrorCode: HRESULT); virtual;
    { Brings the main form forward after a click. }
    procedure ActivateProgram; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Shows the notification: a toast on Windows 10 and later, else (FallbackToBalloon) a balloon.
      True when it was shown; LastResult tells why not. A toast with the Tag (and Group) of one
      shown before replaces it. }
    function Show: Boolean;
    { Takes the last toast shown off the screen and out of Notification Center. }
    procedure Hide;
    { Removes the program's toast of ATag (in AGroup; empty: the toasts without a Group) from Notification
      Center; with ATag empty, every toast of AGroup. }
    procedure Remove(const ATag: string; const AGroup: string = '');
    { Removes every toast of the program from Notification Center. }
    procedure ClearAll;
    { Sends Progress to the toast shown (Progress's setters call it). True when Windows took it. }
    function UpdateProgress: Boolean;
    { Takes the program's registration (and the icon written for it) away. }
    procedure UnregisterApp;
    { Whether Windows shows the program's toasts; tstUnavailable where Windows has no toasts or cannot tell
      (a program it knows by its registration only, before its first toast). }
    function Setting: TW11ToastSetting;
    { Windows has toasts (Windows 10 and later). }
    class function Supported: Boolean;
    { The AppUserModelID used: AppUserModelID, else the process's explicit one, else the program's
      file name. }
    function AppID: string;
    { The name the toasts show: AppName, else the application's title. }
    function AppDisplayName: string;
    { The choice made in the last click (an index of Choices; -1: none). }
    property ChoiceIndex: Integer read FChoiceIndex;
    { The HRESULT of the last call to Windows (for diagnosis). }
    property LastResult: HRESULT read FLastResult;
    { A toast of this component is on screen or in Notification Center. }
    property Shown: Boolean read GetShown;
  published
    { Brings the program forward when the toast or one of its buttons is clicked. }
    property ActivateOnClick: Boolean read FActivateOnClick write FActivateOnClick default True;
    { The icon of the program's toasts: a .png or .ico file; empty: the application's icon. }
    property AppIconFile: string read FAppIconFile write FAppIconFile;
    { The name the toasts show; empty: the application's title. }
    property AppName: string read FAppName write FAppName;
    { Windows keeps the program's notifications under it; empty: the process's (TW11JumpList's
      AppUserModelID), else the program's file name. }
    property AppUserModelID: string read FAppUserModelID write FAppUserModelID;
    { Given to OnClick when the toast's body is clicked. }
    property Arguments: string read FArguments write FArguments;
    { A small line at the foot ("via Mail"). }
    property Attribution: string read FAttribution write FAttribution;
    property Buttons: TW11ToastButtons read FButtons write SetButtons;
    { The items of a choice (Input tinChoice; at most five are shown). }
    property Choices: TStrings read FChoices write SetChoices;
    { The item chosen at first. }
    property DefaultChoice: Integer read FDefaultChoice write FDefaultChoice default 0;
    { A third line of text. }
    property Detail: string read FDetail write FDetail;
    { Minutes after which Windows removes the toast from Notification Center; 0: Windows' default
      (three days). }
    property ExpiresAfter: Integer read FExpiresAfter write FExpiresAfter default 0;
    { Where Windows has no toasts, or refuses them, a balloon of the notification area instead. }
    property FallbackToBalloon: Boolean read FFallbackToBalloon write FFallbackToBalloon default True;
    { Toasts of one group are removed together (Remove with no tag); empty: the component's group of
      toasts without one. }
    property Group: string read FGroup write FGroup;
    { A large picture across the top: a file (.png, .jpg). }
    property HeroImageFile: string read FHeroImageFile write FHeroImageFile;
    { A picture under the text: a file (.png, .jpg). }
    property ImageFile: string read FImageFile write FImageFile;
    property Input: TW11ToastInput read FInput write FInput default tinNone;
    { The text box's grey text. }
    property InputPlaceholder: string read FInputPlaceholder write FInputPlaceholder;
    { A line above the text box or the choice. }
    property InputTitle: string read FInputTitle write FInputTitle;
    { The picture in place of the program's icon: a file (.png, .jpg). }
    property LogoFile: string read FLogoFile write FLogoFile;
    { The logo cut to a circle (a person's picture). }
    property LogoCircle: Boolean read FLogoCircle write FLogoCircle default False;
    { About 25 seconds on screen instead of about 7. }
    property LongDuration: Boolean read FLongDuration write FLongDuration default False;
    property Message: string read FMessage write FMessage;
    property Progress: TW11ToastProgress read FProgress write SetProgress;
    property Scenario: TW11ToastScenario read FScenario write FScenario default tscDefault;
    property Sound: TW11ToastSound read FSound write FSound default tsoDefault;
    { Straight into Notification Center, with no toast on screen. }
    property SuppressPopup: Boolean read FSuppressPopup write FSuppressPopup default False;
    { A toast shown with the Tag of one shown before replaces it; Remove and the progress use it.
      Empty: one of the component's own. }
    property Tag: string read FTag write FTag;
    property Title: string read FTitle write FTitle;
    { The icon whose balloon the fallback shows; nil: an icon of the component's, shown for the
      balloon only. A TrayIcon's balloon clicks are its OnBalloonClick's. }
    property TrayIcon: TW11TrayIcon read FTrayIcon write SetTrayIcon;
    property OnButtonClick: TW11ToastButtonEvent read FOnButtonClick write FOnButtonClick;
    property OnClick: TW11ToastClickEvent read FOnClick write FOnClick;
    property OnDismissed: TW11ToastDismissEvent read FOnDismissed write FOnDismissed;
    property OnFailed: TW11ToastFailEvent read FOnFailed write FOnFailed;
  end;

implementation

uses ActiveX, ShlObj, Registry, Graphics, W11Paint;

{ ---- WinRT: the part of it the toasts use ---- }

type
  HSTRING = type Pointer;

  IInspectable = interface(IUnknown)
    ['{AF86E2E0-B12D-4C6A-9C5A-D7AA65101E90}']
    function GetIids(out IidCount: Cardinal; out Iids: Pointer): HRESULT; stdcall;
    function GetRuntimeClassName(out ClassName: HSTRING): HRESULT; stdcall;
    function GetTrustLevel(out TrustLevel: Integer): HRESULT; stdcall;
  end;

  { Windows.Data.Xml.Dom }
  IXmlDocument = interface(IInspectable)
    ['{F7F3A506-1E87-42D6-BCFB-B8C809FA5494}']
  end;

  IXmlDocumentIO = interface(IInspectable)
    ['{6CD0E74E-EE65-4489-9EBF-CA43E87BA637}']
    function LoadXml(Xml: HSTRING): HRESULT; stdcall;
  end;

  { Windows.Foundation }
  IPropertyValue = interface(IInspectable)
    ['{4BD682DD-7554-40E9-9A9B-82654EDE7E62}']
    function get_Type(out Value: Integer): HRESULT; stdcall;
    function get_IsNumericScalar(out Value: Byte): HRESULT; stdcall;
    function GetUInt8(out Value: Byte): HRESULT; stdcall;
    function GetInt16(out Value: SmallInt): HRESULT; stdcall;
    function GetUInt16(out Value: Word): HRESULT; stdcall;
    function GetInt32(out Value: Integer): HRESULT; stdcall;
    function GetUInt32(out Value: Cardinal): HRESULT; stdcall;
    function GetInt64(out Value: Int64): HRESULT; stdcall;
    function GetUInt64(out Value: Int64): HRESULT; stdcall;
    function GetSingle(out Value: Single): HRESULT; stdcall;
    function GetDouble(out Value: Double): HRESULT; stdcall;
    function GetChar16(out Value: WideChar): HRESULT; stdcall;
    function GetBoolean(out Value: Byte): HRESULT; stdcall;
    function GetString(out Value: HSTRING): HRESULT; stdcall;
  end;

  IPropertyValueStatics = interface(IInspectable)
    ['{629BDBC8-D932-4FF4-96B9-8D96C5C1E858}']
    function CreateEmpty(out Value: IInspectable): HRESULT; stdcall;
    function CreateUInt8(V: Byte; out Value: IInspectable): HRESULT; stdcall;
    function CreateInt16(V: SmallInt; out Value: IInspectable): HRESULT; stdcall;
    function CreateUInt16(V: Word; out Value: IInspectable): HRESULT; stdcall;
    function CreateInt32(V: Integer; out Value: IInspectable): HRESULT; stdcall;
    function CreateUInt32(V: Cardinal; out Value: IInspectable): HRESULT; stdcall;
    function CreateInt64(V: Int64; out Value: IInspectable): HRESULT; stdcall;
    function CreateUInt64(V: Int64; out Value: IInspectable): HRESULT; stdcall;
    function CreateSingle(V: Single; out Value: IInspectable): HRESULT; stdcall;
    function CreateDouble(V: Double; out Value: IInspectable): HRESULT; stdcall;
    function CreateChar16(V: WideChar; out Value: IInspectable): HRESULT; stdcall;
    function CreateBoolean(V: Byte; out Value: IInspectable): HRESULT; stdcall;
    function CreateString(V: HSTRING; out Value: IInspectable): HRESULT; stdcall;
    function CreateInspectable(const V: IInspectable; out Value: IInspectable): HRESULT; stdcall;
    function CreateGuid(const V: TGUID; out Value: IInspectable): HRESULT; stdcall;
    { a DateTime: 100 ns units since 1601-01-01 UTC, as a FILETIME }
    function CreateDateTime(V: Int64; out Value: IInspectable): HRESULT; stdcall;
  end;

  { Windows.Foundation.Collections: IMap<String, String> and IMap<String, Object> }
  IStringMap = interface(IInspectable)
    ['{F6D1F700-49C2-52AE-8154-826F9908773C}']
    function Lookup(Key: HSTRING; out Value: HSTRING): HRESULT; stdcall;
    function get_Size(out Size: Cardinal): HRESULT; stdcall;
    function HasKey(Key: HSTRING; out Found: Byte): HRESULT; stdcall;
    function GetView(out View: IInspectable): HRESULT; stdcall;
    function Insert(Key, Value: HSTRING; out Replaced: Byte): HRESULT; stdcall;
    function Remove(Key: HSTRING): HRESULT; stdcall;
    function Clear: HRESULT; stdcall;
  end;

  IObjectMap = interface(IInspectable)
    ['{1B0D3570-0877-5EC2-8A2C-3B9539506ACA}']
    function Lookup(Key: HSTRING; out Value: IInspectable): HRESULT; stdcall;
  end;

  { Windows.UI.Notifications }
  INotificationData = interface(IInspectable)
    ['{9FFD2312-9D6A-4AAF-B6AC-FF17F0C1F280}']
    function get_Values(out Values: IStringMap): HRESULT; stdcall;
    function get_SequenceNumber(out Value: Cardinal): HRESULT; stdcall;
    function put_SequenceNumber(Value: Cardinal): HRESULT; stdcall;
  end;

  { the delegates' shape: IUnknown and Invoke(sender, args) }
  IToastHandler = interface(IUnknown)
    function Invoke(Sender, Args: Pointer): HRESULT; stdcall;
  end;

  IToastNotification = interface(IInspectable)
    ['{997E2675-059E-4E60-8B06-1760917C8B80}']
    function get_Content(out Value: IXmlDocument): HRESULT; stdcall;
    { an IReference<DateTime> }
    function put_ExpirationTime(const Value: IInspectable): HRESULT; stdcall;
    function get_ExpirationTime(out Value: IInspectable): HRESULT; stdcall;
    function add_Dismissed(const Handler: IToastHandler; out Token: Int64): HRESULT; stdcall;
    function remove_Dismissed(Token: Int64): HRESULT; stdcall;
    function add_Activated(const Handler: IToastHandler; out Token: Int64): HRESULT; stdcall;
    function remove_Activated(Token: Int64): HRESULT; stdcall;
    function add_Failed(const Handler: IToastHandler; out Token: Int64): HRESULT; stdcall;
    function remove_Failed(Token: Int64): HRESULT; stdcall;
  end;

  IToastNotification2 = interface(IInspectable)
    ['{9DFB9FD1-143A-490E-90BF-B9FBA7132DE7}']
    function put_Tag(Value: HSTRING): HRESULT; stdcall;
    function get_Tag(out Value: HSTRING): HRESULT; stdcall;
    function put_Group(Value: HSTRING): HRESULT; stdcall;
    function get_Group(out Value: HSTRING): HRESULT; stdcall;
    function put_SuppressPopup(Value: Byte): HRESULT; stdcall;
    function get_SuppressPopup(out Value: Byte): HRESULT; stdcall;
  end;

  IToastNotification4 = interface(IInspectable)
    ['{15154935-28EA-4727-88E9-C58680E2D118}']
    function get_Data(out Value: INotificationData): HRESULT; stdcall;
    function put_Data(const Value: INotificationData): HRESULT; stdcall;
    function get_Priority(out Value: Integer): HRESULT; stdcall;
    function put_Priority(Value: Integer): HRESULT; stdcall;
  end;

  IToastNotificationFactory = interface(IInspectable)
    ['{04124B20-82C6-4229-B109-FD9ED4662B53}']
    function CreateToastNotification(const Content: IXmlDocument; out Toast: IToastNotification): HRESULT; stdcall;
  end;

  IToastNotifier = interface(IInspectable)
    ['{75927B93-03F3-41EC-91D3-6E5BAC1B38E7}']
    function Show(const Toast: IToastNotification): HRESULT; stdcall;
    function Hide(const Toast: IToastNotification): HRESULT; stdcall;
    function get_Setting(out Value: Integer): HRESULT; stdcall;
  end;

  IToastNotifier2 = interface(IInspectable)
    ['{354389C6-7C01-4BD5-9C20-604340CD2B74}']
    function UpdateWithTagAndGroup(const Data: INotificationData; Tag, Group: HSTRING;
      out Res: Integer): HRESULT; stdcall;
    function UpdateWithTag(const Data: INotificationData; Tag: HSTRING; out Res: Integer): HRESULT; stdcall;
  end;

  IToastNotificationHistory = interface(IInspectable)
    ['{5CADDC63-01D3-4C97-986F-0533483FEE14}']
    function RemoveGroup(Group: HSTRING): HRESULT; stdcall;
    function RemoveGroupWithId(Group, AppId: HSTRING): HRESULT; stdcall;
    function RemoveGroupedTagWithId(Tag, Group, AppId: HSTRING): HRESULT; stdcall;
    function RemoveGroupedTag(Tag, Group: HSTRING): HRESULT; stdcall;
    function Remove(Tag: HSTRING): HRESULT; stdcall;
    function Clear: HRESULT; stdcall;
    function ClearWithId(AppId: HSTRING): HRESULT; stdcall;
  end;

  IToastNotificationManagerStatics = interface(IInspectable)
    ['{50AC103F-D235-4598-BBEF-98FE4D1A3AD4}']
    function CreateToastNotifier(out Notifier: IToastNotifier): HRESULT; stdcall;
    function CreateToastNotifierWithId(AppId: HSTRING; out Notifier: IToastNotifier): HRESULT; stdcall;
  end;

  IToastNotificationManagerStatics2 = interface(IInspectable)
    ['{7AB93C52-0E48-4750-BA9D-1A4113981847}']
    function get_History(out History: IToastNotificationHistory): HRESULT; stdcall;
  end;

  IToastActivatedEventArgs = interface(IInspectable)
    ['{E3BF92F3-C197-436F-8265-0625824F8DAC}']
    function get_Arguments(out Value: HSTRING): HRESULT; stdcall;
  end;

  IToastActivatedEventArgs2 = interface(IInspectable)
    ['{AB7DA512-CC61-568E-81BE-304AC31038FA}']
    { an IPropertySet: an IMap<String, Object> }
    function get_UserInput(out Value: IInspectable): HRESULT; stdcall;
  end;

  IToastDismissedEventArgs = interface(IInspectable)
    ['{3F89D935-D9CB-4538-A0F0-FFE7659938F8}']
    function get_Reason(out Value: Integer): HRESULT; stdcall;
  end;

  IToastFailedEventArgs = interface(IInspectable)
    ['{35176862-CFD4-44F8-AD64-F500FD896C3B}']
    function get_ErrorCode(out Value: HRESULT): HRESULT; stdcall;
  end;

const
  { TypedEventHandler<ToastNotification, Object>, <..., ToastDismissedEventArgs>, <..., ToastFailedEventArgs> }
  IID_ActivatedHandler: TGUID = '{AB54DE2D-97D9-5528-B6AD-105AFE156530}';
  IID_DismissedHandler: TGUID = '{61C2402F-0ED0-5A18-AB69-59F4AA99A368}';
  IID_FailedHandler: TGUID = '{95E3E803-C969-5E3A-9753-EA2AD22A9A33}';
  IID_ReferenceDateTime: TGUID = '{5541D8A7-497C-5AA4-86FC-7713ADBF2A2C}';
  { a delegate that answers IAgileObject is called on Windows' thread as it is, not marshalled }
  IID_AgileObject: TGUID = '{94EA2B94-E9CC-49E0-C0FF-EE64CA8F5B90}';

  ToastManagerClass = 'Windows.UI.Notifications.ToastNotificationManager';
  ToastClass = 'Windows.UI.Notifications.ToastNotification';
  NotificationDataClass = 'Windows.UI.Notifications.NotificationData';
  XmlDocumentClass = 'Windows.Data.Xml.Dom.XmlDocument';
  PropertyValueClass = 'Windows.Foundation.PropertyValue';

  ButtonPrefix = '#w11button:';
  { Windows removes a toast from Notification Center by tag and group only: one without a group of its
    own is in this one }
  DefaultGroup = 'w11toasts';
  TextInputId = 'w11text';
  ChoiceInputId = 'w11choice';
  AppIdKey = 'Software\Classes\AppUserModelId\';

  WM_W11TOAST = WM_APP + $711;

  EventActivated = 0;
  EventDismissed = 1;
  EventFailed = 2;

var
  RtState: Integer;   { 0: not tried, 1: bound, -1: not there }
  WindowsCreateString: function(Source: PWideChar; Length: Cardinal; out Str: HSTRING): HRESULT; stdcall;
  WindowsDeleteString: function(Str: HSTRING): HRESULT; stdcall;
  WindowsGetStringRawBuffer: function(Str: HSTRING; Length: PCardinal): PWideChar; stdcall;
  RoGetActivationFactory: function(ClassId: HSTRING; const IID: TGUID; out Factory): HRESULT; stdcall;
  RoActivateInstance: function(ClassId: HSTRING; out Instance: IInspectable): HRESULT; stdcall;
  ComStarted: Boolean;
  { the AppUserModelIDs this process registered }
  RegisteredIDs: TStringList;
  ToastSerial: Integer;

{ Windows' real major version (GetVersionEx answers by the manifest). }
function WindowsMajor: Cardinal;
type
  TRtlGetVersion = function(var Info: TOSVersionInfoW): Longint; stdcall;
var
  P: TRtlGetVersion;
  Info: TOSVersionInfoW;
begin
  Result := 0;
  P := GetProcAddress(GetModuleHandle('ntdll.dll'), 'RtlGetVersion');
  if not Assigned(P) then Exit;
  FillChar(Info, SizeOf(Info), 0);
  Info.dwOSVersionInfoSize := SizeOf(Info);
  if P(Info) = 0 then Result := Info.dwMajorVersion;
end;

function BindWinRT: Boolean;
var
  Lib: HMODULE;
begin
  if RtState = 0 then
  begin
    RtState := -1;
    if WindowsMajor >= 10 then
    begin
      Lib := LoadLibrary('combase.dll');
      if Lib <> 0 then
      begin
        @WindowsCreateString := GetProcAddress(Lib, 'WindowsCreateString');
        @WindowsDeleteString := GetProcAddress(Lib, 'WindowsDeleteString');
        @WindowsGetStringRawBuffer := GetProcAddress(Lib, 'WindowsGetStringRawBuffer');
        @RoGetActivationFactory := GetProcAddress(Lib, 'RoGetActivationFactory');
        @RoActivateInstance := GetProcAddress(Lib, 'RoActivateInstance');
        if Assigned(WindowsCreateString) and Assigned(WindowsDeleteString) and
          Assigned(WindowsGetStringRawBuffer) and Assigned(RoGetActivationFactory) and
          Assigned(RoActivateInstance) then
          RtState := 1;
      end;
    end;
  end;
  Result := RtState = 1;
  if Result and not ComStarted then
  begin
    { the main thread's apartment, if the program has none yet }
    CoInitialize(nil);
    ComStarted := True;
  end;
end;

type
  { An HSTRING freed with the interface: NewHString(...).Value lives to the end of the routine that
    made it. }
  IHString = interface
    function Value: HSTRING;
  end;

  THString = class(TInterfacedObject, IHString)
  private
    FValue: HSTRING;
  public
    constructor Create(const S: WideString);
    destructor Destroy; override;
    function Value: HSTRING;
  end;

constructor THString.Create(const S: WideString);
begin
  inherited Create;
  if S <> '' then
    WindowsCreateString(PWideChar(S), Length(S), FValue);
end;

destructor THString.Destroy;
begin
  if FValue <> nil then WindowsDeleteString(FValue);
  inherited Destroy;
end;

function THString.Value: HSTRING;
begin
  Result := FValue;
end;

function NewHString(const S: WideString): IHString;
begin
  Result := THString.Create(S);
end;

{ The text of H, which is freed. }
function TakeHString(H: HSTRING): WideString;
var
  P: PWideChar;
  Len: Cardinal;
begin
  Result := '';
  if H = nil then Exit;
  P := WindowsGetStringRawBuffer(H, @Len);
  if (P <> nil) and (Len > 0) then SetString(Result, P, Len);
  WindowsDeleteString(H);
end;

function RtFactory(const ClassName: WideString; const IID: TGUID; out Factory): HRESULT;
begin
  Result := RoGetActivationFactory(NewHString(ClassName).Value, IID, Factory);
end;

function RtInstance(const ClassName: WideString; const IID: TGUID; out Obj): HRESULT;
var
  I: IInspectable;
begin
  Result := RoActivateInstance(NewHString(ClassName).Value, I);
  if Succeeded(Result) then
    Result := I.QueryInterface(IID, Obj);
end;

{ ---- the delegates ---- }

type
  { What a delegate saw, posted to the component's window. }
  PToastEvent = ^TToastEvent;
  TToastEvent = record
    Id: Integer;
    Kind: Integer;
    Code: Integer;
    Arguments: WideString;
    Text: WideString;
    Choice: WideString;
  end;

  { A handler of one of a toast's events. Windows calls it on a thread of its own: it reads the
    event's arguments there and posts them to the component's window (the window may be gone by
    then: the post fails and the record is freed). }
  TToastSink = class(TObject, IToastHandler)
  private
    FRefCount: Integer;
    FIID: TGUID;
    FKind: Integer;
    FId: Integer;
    FWnd: HWND;
  public
    constructor Create(Kind, Id: Integer; Wnd: HWND);
    function QueryInterface(const IID: TGUID; out Obj): HResult; stdcall;
    function _AddRef: Integer; stdcall;
    function _Release: Integer; stdcall;
    function Invoke(Sender, Args: Pointer): HRESULT; stdcall;
  end;

constructor TToastSink.Create(Kind, Id: Integer; Wnd: HWND);
begin
  inherited Create;
  FKind := Kind;
  FId := Id;
  FWnd := Wnd;
  case Kind of
    EventActivated: FIID := IID_ActivatedHandler;
    EventDismissed: FIID := IID_DismissedHandler;
  else
    FIID := IID_FailedHandler;
  end;
end;

function TToastSink.QueryInterface(const IID: TGUID; out Obj): HResult;
begin
  if IsEqualGUID(IID, FIID) or IsEqualGUID(IID, IUnknown) or IsEqualGUID(IID, IID_AgileObject) then
  begin
    Pointer(Obj) := Pointer(IToastHandler(Self));
    _AddRef;
    Result := S_OK;
  end
  else
  begin
    Pointer(Obj) := nil;
    Result := E_NOINTERFACE;
  end;
end;

function TToastSink._AddRef: Integer;
begin
  Result := InterlockedIncrement(FRefCount);
end;

function TToastSink._Release: Integer;
begin
  Result := InterlockedDecrement(FRefCount);
  if Result = 0 then Destroy;
end;

{ The text of the user input Key (a boxed string), '' when there is none. }
function InputValue(const Map: IObjectMap; const Key: WideString): WideString;
var
  V: IInspectable;
  PV: IPropertyValue;
  H: HSTRING;
begin
  Result := '';
  if Failed(Map.Lookup(NewHString(Key).Value, V)) or (V = nil) then Exit;
  if Supports(V, IPropertyValue, PV) and Succeeded(PV.GetString(H)) then
    Result := TakeHString(H);
end;

function TToastSink.Invoke(Sender, Args: Pointer): HRESULT;
var
  E: PToastEvent;
  A: IInspectable;
  Activated: IToastActivatedEventArgs;
  Activated2: IToastActivatedEventArgs2;
  Dismissed: IToastDismissedEventArgs;
  Failure: IToastFailedEventArgs;
  UserInput: IInspectable;
  Map: IObjectMap;
  H: HSTRING;
  R: Integer;
  Code: HRESULT;
begin
  Result := S_OK;
  try
    New(E);
    E^.Id := FId;
    E^.Kind := FKind;
    E^.Code := 0;
    if Args <> nil then
    begin
      A := IInspectable(Args);
      case FKind of
        EventActivated:
          begin
            if Supports(A, IToastActivatedEventArgs, Activated) and Succeeded(Activated.get_Arguments(H)) then
              E^.Arguments := TakeHString(H);
            if Supports(A, IToastActivatedEventArgs2, Activated2) and Succeeded(Activated2.get_UserInput(UserInput)) and
              Supports(UserInput, IObjectMap, Map) then
            begin
              E^.Text := InputValue(Map, TextInputId);
              E^.Choice := InputValue(Map, ChoiceInputId);
            end;
          end;
        EventDismissed:
          if Supports(A, IToastDismissedEventArgs, Dismissed) and Succeeded(Dismissed.get_Reason(R)) then
            E^.Code := R;
        EventFailed:
          if Supports(A, IToastFailedEventArgs, Failure) and Succeeded(Failure.get_ErrorCode(Code)) then
            E^.Code := Code;
      end;
    end;
    if not PostMessage(FWnd, WM_W11TOAST, 0, LPARAM(E)) then
      Dispose(E);
  except
    { nothing may leave a delegate: Windows' thread would end }
  end;
end;

type
  { A toast shown by the component: kept while it may still report events. }
  TShownToast = class
  public
    Id: Integer;
    Toast: IToastNotification;
    Tokens: array[EventActivated..EventFailed] of Int64;
    destructor Destroy; override;
  end;

destructor TShownToast.Destroy;
begin
  if Toast <> nil then
  begin
    Toast.remove_Activated(Tokens[EventActivated]);
    Toast.remove_Dismissed(Tokens[EventDismissed]);
    Toast.remove_Failed(Tokens[EventFailed]);
  end;
  inherited Destroy;
end;

{ ---- XML ---- }

function XmlText(const S: string): WideString;
var
  W: WideString;
  I: Integer;
begin
  W := W11Wide(S);
  Result := '';
  for I := 1 to Length(W) do
    case W[I] of
      '&': Result := Result + '&amp;';
      '<': Result := Result + '&lt;';
      '>': Result := Result + '&gt;';
      '"': Result := Result + '&quot;';
      '''': Result := Result + '&apos;';
    else
      Result := Result + W[I];
    end;
end;

function XmlAttr(const Name: WideString; const Value: string): WideString;
begin
  Result := ' ' + Name + '="' + XmlText(Value) + '"';
end;

{ A file's URI for the toast's images. }
function FileUri(const FileName: string): string;
var
  I: Integer;
begin
  Result := ExpandFileName(FileName);
  for I := 1 to Length(Result) do
    if Result[I] = '\' then Result[I] := '/';
  Result := 'file:///' + StringReplace(Result, ' ', '%20', [rfReplaceAll]);
end;

{ ---- TW11ToastButton ---- }

procedure TW11ToastButton.Assign(Source: TPersistent);
var
  B: TW11ToastButton;
begin
  if Source is TW11ToastButton then
  begin
    B := TW11ToastButton(Source);
    FCaption := B.FCaption;
    FArguments := B.FArguments;
    FImageFile := B.FImageFile;
    FNextToInput := B.FNextToInput;
    FTag := B.FTag;
    FOnClick := B.FOnClick;
  end
  else
    inherited Assign(Source);
end;

function TW11ToastButton.GetDisplayName: string;
begin
  Result := FCaption;
  if Result = '' then Result := inherited GetDisplayName;
end;

{ ---- TW11ToastButtons ---- }

function TW11ToastButtons.Add: TW11ToastButton;
begin
  Result := TW11ToastButton(inherited Add);
end;

function TW11ToastButtons.GetItem(Index: Integer): TW11ToastButton;
begin
  Result := TW11ToastButton(inherited Items[Index]);
end;

{ ---- TW11ToastProgress ---- }

constructor TW11ToastProgress.Create(AOwner: TW11SystemNotification);
begin
  inherited Create;
  FOwner := AOwner;
end;

function TW11ToastProgress.GetOwner: TPersistent;
begin
  Result := FOwner;
end;

procedure TW11ToastProgress.Assign(Source: TPersistent);
var
  P: TW11ToastProgress;
begin
  if Source is TW11ToastProgress then
  begin
    P := TW11ToastProgress(Source);
    FVisible := P.FVisible;
    FTitle := P.FTitle;
    FStatus := P.FStatus;
    FValueText := P.FValueText;
    FValue := P.FValue;
    Changed;
  end
  else
    inherited Assign(Source);
end;

procedure TW11ToastProgress.Changed;
begin
  if FVisible and (FOwner <> nil) and FOwner.Shown then
    FOwner.UpdateProgress;
end;

procedure TW11ToastProgress.SetVisible(Value: Boolean);
begin
  FVisible := Value;
end;

procedure TW11ToastProgress.SetTitle(const Value: string);
begin
  if Value = FTitle then Exit;
  FTitle := Value;
  Changed;
end;

procedure TW11ToastProgress.SetStatus(const Value: string);
begin
  if Value = FStatus then Exit;
  FStatus := Value;
  Changed;
end;

procedure TW11ToastProgress.SetValueText(const Value: string);
begin
  if Value = FValueText then Exit;
  FValueText := Value;
  Changed;
end;

procedure TW11ToastProgress.SetValue(Value: Integer);
begin
  if Value < -1 then Value := -1;
  if Value > 100 then Value := 100;
  if Value = FValue then Exit;
  FValue := Value;
  Changed;
end;

{ ---- TW11SystemNotification ---- }

constructor TW11SystemNotification.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FButtons := TW11ToastButtons.Create(Self, TW11ToastButton);
  FChoices := TStringList.Create;
  FProgress := TW11ToastProgress.Create(Self);
  FShownList := TList.Create;
  FActivateOnClick := True;
  FFallbackToBalloon := True;
  FChoiceIndex := -1;
  if not (csDesigning in ComponentState) then
    FWnd := Classes.AllocateHWnd(WndProc);
end;

destructor TW11SystemNotification.Destroy;
var
  I: Integer;
begin
  { the toasts stay in Notification Center; their handlers go with the component }
  for I := FShownList.Count - 1 downto 0 do
    TObject(FShownList[I]).Free;
  FShownList.Free;
  FNotifier := nil;
  if FWnd <> 0 then
    Classes.DeallocateHWnd(FWnd);
  FProgress.Free;
  FChoices.Free;
  FButtons.Free;
  inherited Destroy;
end;

procedure TW11SystemNotification.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation = opRemove then
  begin
    if AComponent = FTrayIcon then FTrayIcon := nil;
    if AComponent = FOwnIcon then FOwnIcon := nil;
  end;
end;

procedure TW11SystemNotification.SetButtons(Value: TW11ToastButtons);
begin
  FButtons.Assign(Value);
end;

procedure TW11SystemNotification.SetChoices(Value: TStrings);
begin
  FChoices.Assign(Value);
end;

procedure TW11SystemNotification.SetProgress(Value: TW11ToastProgress);
begin
  FProgress.Assign(Value);
end;

procedure TW11SystemNotification.SetTrayIcon(Value: TW11TrayIcon);
begin
  FTrayIcon := Value;
  if Value <> nil then Value.FreeNotification(Self);
end;

class function TW11SystemNotification.Supported: Boolean;
begin
  Result := BindWinRT;
end;

function TW11SystemNotification.AppID: string;
var
  P: PWideChar;
  I: Integer;
begin
  Result := FAppUserModelID;
  if (Result = '') and Succeeded(GetCurrentProcessExplicitAppUserModelID(P)) and (P <> nil) then
  begin
    Result := W11Str(WideString(P));
    CoTaskMemFree(P);
  end;
  if Result = '' then
  begin
    Result := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
    for I := Length(Result) downto 1 do
      if Result[I] = ' ' then Delete(Result, I, 1);
  end;
end;

function TW11SystemNotification.AppDisplayName: string;
begin
  Result := FAppName;
  if Result = '' then Result := Application.Title;
  if Result = '' then Result := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
end;

{ The icon file written for the registration when AppIconFile is empty. }
function OwnIconFile(const ID: string): string;
var
  Buf: array[0..MAX_PATH] of Char;
begin
  SetString(Result, Buf, GetTempPath(MAX_PATH, Buf));
  Result := IncludeTrailingPathDelimiter(Result) + ID + '.toast.ico';
end;

procedure TW11SystemNotification.RegisterApp;
var
  ID, Icon: string;
  Reg: TRegistry;
begin
  ID := AppID;
  if RegisteredIDs = nil then RegisteredIDs := TStringList.Create;
  if RegisteredIDs.IndexOf(ID) >= 0 then Exit;
  Icon := FAppIconFile;
  if Icon <> '' then
    Icon := ExpandFileName(Icon)
  else if not Application.Icon.Empty then
  begin
    Icon := OwnIconFile(ID);
    try
      Application.Icon.SaveToFile(Icon);
    except
      Icon := '';
    end;
  end;
  Reg := TRegistry.Create;
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKey(AppIdKey + ID, True) then
    begin
      Reg.WriteString('DisplayName', AppDisplayName);
      if Icon <> '' then
        Reg.WriteString('IconUri', Icon)
      else if Reg.ValueExists('IconUri') then
        Reg.DeleteValue('IconUri');
      Reg.CloseKey;
    end;
  finally
    Reg.Free;
  end;
  RegisteredIDs.Add(ID);
end;

procedure TW11SystemNotification.UnregisterApp;
var
  ID: string;
  Reg: TRegistry;
begin
  ID := AppID;
  Reg := TRegistry.Create;
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    Reg.DeleteKey(AppIdKey + ID);
  finally
    Reg.Free;
  end;
  SysUtils.DeleteFile(OwnIconFile(ID));
  if RegisteredIDs <> nil then
    while RegisteredIDs.IndexOf(ID) >= 0 do
      RegisteredIDs.Delete(RegisteredIDs.IndexOf(ID));
  FNotifier := nil;
end;

function TW11SystemNotification.Notifier: IUnknown;
var
  Manager: IToastNotificationManagerStatics;
  N: IToastNotifier;
  ID: string;
begin
  Result := nil;
  if not BindWinRT then Exit;
  ID := AppID;
  if (FNotifier = nil) or (ID <> FNotifierID) then
  begin
    FNotifier := nil;
    RegisterApp;
    FLastResult := RtFactory(ToastManagerClass, IToastNotificationManagerStatics, Manager);
    if Failed(FLastResult) then Exit;
    FLastResult := Manager.CreateToastNotifierWithId(NewHString(W11Wide(ID)).Value, N);
    if Failed(FLastResult) then Exit;
    FNotifier := N;
    FNotifierID := ID;
  end;
  Result := FNotifier;
end;

function TW11SystemNotification.Setting: TW11ToastSetting;
var
  N: IToastNotifier;
  V: Integer;
begin
  Result := tstUnavailable;
  if (csDesigning in ComponentState) or not Supports(Notifier, IToastNotifier, N) then Exit;
  FLastResult := N.get_Setting(V);
  if Succeeded(FLastResult) and (V >= 0) and (V <= Ord(tstDisabledByManifest)) then
    Result := TW11ToastSetting(V);
end;

function TW11SystemNotification.BuildXml: WideString;
const
  Scenarios: array[TW11ToastScenario] of string = ('', 'reminder', 'alarm', 'incomingCall', 'urgent');
  Sounds: array[TW11ToastSound] of string = ('', '', 'Notification.IM', 'Notification.Mail',
    'Notification.Reminder', 'Notification.SMS', 'Notification.Looping.Alarm', 'Notification.Looping.Call');
  MaxButtons = 5;
  MaxChoices = 5;
var
  X: WideString;
  I, N: Integer;
  B: TW11ToastButton;
  Lines: array[0..2] of string;
begin
  X := '<toast';
  if FArguments <> '' then X := X + XmlAttr('launch', FArguments);
  if Scenarios[FScenario] <> '' then X := X + XmlAttr('scenario', Scenarios[FScenario]);
  if FLongDuration then X := X + ' duration="long"';
  X := X + '><visual><binding template="ToastGeneric">';
  { the first text is the title; a toast needs one }
  N := 0;
  if FTitle <> '' then begin Lines[N] := FTitle; Inc(N); end;
  if FMessage <> '' then begin Lines[N] := FMessage; Inc(N); end;
  if FDetail <> '' then begin Lines[N] := FDetail; Inc(N); end;
  if N = 0 then begin Lines[0] := AppDisplayName; N := 1; end;
  for I := 0 to N - 1 do
    X := X + '<text>' + XmlText(Lines[I]) + '</text>';
  if FAttribution <> '' then
    X := X + '<text placement="attribution">' + XmlText(FAttribution) + '</text>';
  if FLogoFile <> '' then
  begin
    X := X + '<image placement="appLogoOverride"' + XmlAttr('src', FileUri(FLogoFile));
    if FLogoCircle then X := X + ' hint-crop="circle"';
    X := X + '/>';
  end;
  if FHeroImageFile <> '' then
    X := X + '<image placement="hero"' + XmlAttr('src', FileUri(FHeroImageFile)) + '/>';
  if FImageFile <> '' then
    X := X + '<image' + XmlAttr('src', FileUri(FImageFile)) + '/>';
  if FProgress.Visible then
    X := X + '<progress title="{progressTitle}" value="{progressValue}" ' +
      'valueStringOverride="{progressValueString}" status="{progressStatus}"/>';
  X := X + '</binding></visual>';
  if (FInput <> tinNone) or (FButtons.Count > 0) then
  begin
    X := X + '<actions>';
    case FInput of
      tinText:
        begin
          X := X + '<input type="text"' + XmlAttr('id', TextInputId);
          if FInputPlaceholder <> '' then X := X + XmlAttr('placeHolderContent', FInputPlaceholder);
          if FInputTitle <> '' then X := X + XmlAttr('title', FInputTitle);
          X := X + '/>';
        end;
      tinChoice:
        begin
          X := X + '<input type="selection"' + XmlAttr('id', ChoiceInputId);
          if FInputTitle <> '' then X := X + XmlAttr('title', FInputTitle);
          if (FDefaultChoice >= 0) and (FDefaultChoice < FChoices.Count) then
            X := X + XmlAttr('defaultInput', 'c' + IntToStr(FDefaultChoice));
          X := X + '>';
          for I := 0 to FChoices.Count - 1 do
            if I < MaxChoices then
              X := X + '<selection' + XmlAttr('id', 'c' + IntToStr(I)) + XmlAttr('content', FChoices[I]) + '/>';
          X := X + '</input>';
        end;
    end;
    for I := 0 to FButtons.Count - 1 do
      if I < MaxButtons then
      begin
        B := FButtons[I];
        X := X + '<action activationType="foreground"' + XmlAttr('content', B.Caption) +
          XmlAttr('arguments', ButtonPrefix + IntToStr(I));
        if B.ImageFile <> '' then X := X + XmlAttr('imageUri', FileUri(B.ImageFile));
        if B.NextToInput and (FInput = tinText) then X := X + XmlAttr('hint-inputId', TextInputId);
        X := X + '/>';
      end;
    X := X + '</actions>';
  end;
  case FSound of
    tsoDefault: ;
    tsoSilent: X := X + '<audio silent="true"/>';
  else
    X := X + '<audio' + XmlAttr('src', 'ms-winsoundevent:' + Sounds[FSound]);
    if FSound in [tsoAlarm, tsoCall] then X := X + ' loop="true"';
    X := X + '/>';
  end;
  Result := X + '</toast>';
end;

{ The progress bar's values as the toast's data, its sequence number raised. }
function TW11SystemNotification.ProgressData: IUnknown;
var
  Data: INotificationData;
  Values: IStringMap;
  Replaced: Byte;
  V, VT: string;

  procedure Put(const Key, Value: string);
  begin
    Values.Insert(NewHString(Key).Value, NewHString(W11Wide(Value)).Value, Replaced);
  end;

begin
  Result := nil;
  FLastResult := RtInstance(NotificationDataClass, INotificationData, Data);
  if Failed(FLastResult) then Exit;
  FLastResult := Data.get_Values(Values);
  if Failed(FLastResult) then Exit;
  VT := FProgress.ValueText;
  if FProgress.Value < 0 then
    V := 'indeterminate'
  else
  begin
    { 0 .. 1, with a point whatever the locale }
    if FProgress.Value >= 100 then V := '1' else V := Format('0.%.2d', [FProgress.Value]);
    if VT = '' then VT := IntToStr(FProgress.Value) + ' %';
  end;
  Put('progressValue', V);
  Put('progressValueString', VT);
  Put('progressTitle', FProgress.Title);
  { the status is required: a space when there is none }
  if FProgress.Status <> '' then Put('progressStatus', FProgress.Status) else Put('progressStatus', ' ');
  Inc(FSequence);
  Data.put_SequenceNumber(FSequence);
  Result := Data;
end;

function TW11SystemNotification.ShowToast: Boolean;
var
  N: IToastNotifier;
  Doc: IXmlDocument;
  DocIO: IXmlDocumentIO;
  Factory: IToastNotificationFactory;
  Toast: IToastNotification;
  Toast2: IToastNotification2;
  Toast4: IToastNotification4;
  Values: IPropertyValueStatics;
  Box, Expiry: IInspectable;
  Data: INotificationData;
  Item: TShownToast;
  Kind: Integer;
  Stamp: Int64;
begin
  Result := False;
  if not Supports(Notifier, IToastNotifier, N) then Exit;
  { the delegates run on Windows' threads and allocate there }
  IsMultiThread := True;
  FLastResult := RtInstance(XmlDocumentClass, IXmlDocumentIO, DocIO);
  if Failed(FLastResult) then Exit;
  FLastResult := DocIO.LoadXml(NewHString(BuildXml).Value);
  if Failed(FLastResult) then Exit;
  FLastResult := DocIO.QueryInterface(IXmlDocument, Doc);
  if Failed(FLastResult) then Exit;
  FLastResult := RtFactory(ToastClass, IToastNotificationFactory, Factory);
  if Failed(FLastResult) then Exit;
  FLastResult := Factory.CreateToastNotification(Doc, Toast);
  if Failed(FLastResult) then Exit;
  Inc(ToastSerial);
  FShownTag := FTag;
  if FShownTag = '' then FShownTag := 'w11toast' + IntToStr(ToastSerial);
  FShownGroup := FGroup;
  if FShownGroup = '' then FShownGroup := DefaultGroup;
  if Supports(Toast, IToastNotification2, Toast2) then
  begin
    Toast2.put_Tag(NewHString(W11Wide(FShownTag)).Value);
    Toast2.put_Group(NewHString(W11Wide(FShownGroup)).Value);
    if FSuppressPopup then Toast2.put_SuppressPopup(1);
  end;
  if (FExpiresAfter > 0) and Succeeded(RtFactory(PropertyValueClass, IPropertyValueStatics, Values)) then
  begin
    GetSystemTimeAsFileTime(TFileTime(Stamp));
    if Succeeded(Values.CreateDateTime(Stamp + Int64(FExpiresAfter) * 600000000, Box)) and
      Succeeded(Box.QueryInterface(IID_ReferenceDateTime, Expiry)) then
      Toast.put_ExpirationTime(Expiry);
  end;
  if FProgress.Visible and Supports(Toast, IToastNotification4, Toast4) and
    Supports(ProgressData, INotificationData, Data) then
    Toast4.put_Data(Data);
  Item := TShownToast.Create;
  Item.Id := ToastSerial;
  Item.Toast := Toast;
  for Kind := EventActivated to EventFailed do
  begin
    case Kind of
      EventActivated: Toast.add_Activated(TToastSink.Create(Kind, Item.Id, FWnd), Item.Tokens[Kind]);
      EventDismissed: Toast.add_Dismissed(TToastSink.Create(Kind, Item.Id, FWnd), Item.Tokens[Kind]);
    else
      Toast.add_Failed(TToastSink.Create(Kind, Item.Id, FWnd), Item.Tokens[Kind]);
    end;
  end;
  FLastResult := N.Show(Toast);
  Result := Succeeded(FLastResult);
  if Result then
  begin
    FShownList.Add(Item);
    FLast := Item;
  end
  else
    Item.Free;
end;

function TW11SystemNotification.Show: Boolean;
begin
  Result := False;
  if csDesigning in ComponentState then Exit;
  FLastResult := E_NOTIMPL;
  if BindWinRT then
    Result := ShowToast;
  if not Result and FFallbackToBalloon then
    Result := ShowFallback;
end;

function TW11SystemNotification.ShowFallback: Boolean;
var
  Icon: TW11TrayIcon;
  Text: string;
begin
  Icon := FTrayIcon;
  if Icon = nil then
  begin
    if FOwnIcon = nil then
    begin
      FOwnIcon := TW11TrayIcon.Create(Self);
      FOwnIcon.Hint := AppDisplayName;
      FOwnIcon.OnBalloonClick := OwnBalloonClick;
      FOwnIcon.OnBalloonClosed := OwnBalloonClosed;
    end;
    Icon := FOwnIcon;
  end;
  Text := FMessage;
  if FDetail <> '' then
    if Text <> '' then Text := Text + #13#10 + FDetail else Text := FDetail;
  Icon.ShowBalloon(FTitle, Text);
  Result := Icon.LastResult;
end;

procedure TW11SystemNotification.OwnBalloonClick(Sender: TObject);
begin
  if FOwnIcon <> nil then FOwnIcon.Visible := False;
  DoClick(FArguments, '');
end;

procedure TW11SystemNotification.OwnBalloonClosed(Sender: TObject);
begin
  if FOwnIcon <> nil then FOwnIcon.Visible := False;
end;

procedure TW11SystemNotification.Hide;
var
  N: IToastNotifier;
begin
  if FOwnIcon <> nil then FOwnIcon.Visible := False;
  if (FLast = nil) or not Supports(Notifier, IToastNotifier, N) then Exit;
  FLastResult := N.Hide(TShownToast(FLast).Toast);
end;

procedure TW11SystemNotification.Remove(const ATag, AGroup: string);
var
  Manager: IToastNotificationManagerStatics2;
  History: IToastNotificationHistory;
  G: string;
begin
  G := AGroup;
  if G = '' then G := DefaultGroup;
  if not BindWinRT then Exit;
  FLastResult := RtFactory(ToastManagerClass, IToastNotificationManagerStatics2, Manager);
  if Succeeded(FLastResult) then FLastResult := Manager.get_History(History);
  if Failed(FLastResult) then Exit;
  if ATag = '' then
    FLastResult := History.RemoveGroupWithId(NewHString(W11Wide(G)).Value, NewHString(W11Wide(AppID)).Value)
  else
    FLastResult := History.RemoveGroupedTagWithId(NewHString(W11Wide(ATag)).Value, NewHString(W11Wide(G)).Value,
      NewHString(W11Wide(AppID)).Value);
end;

procedure TW11SystemNotification.ClearAll;
var
  Manager: IToastNotificationManagerStatics2;
  History: IToastNotificationHistory;
begin
  if FOwnIcon <> nil then FOwnIcon.Visible := False;
  if not BindWinRT then Exit;
  FLastResult := RtFactory(ToastManagerClass, IToastNotificationManagerStatics2, Manager);
  if Succeeded(FLastResult) then FLastResult := Manager.get_History(History);
  if Succeeded(FLastResult) then
    FLastResult := History.ClearWithId(NewHString(W11Wide(AppID)).Value);
end;

function TW11SystemNotification.UpdateProgress: Boolean;
var
  N: IToastNotifier2;
  Data: INotificationData;
  Res: Integer;
begin
  Result := False;
  if (FLast = nil) or not FProgress.Visible or not Supports(Notifier, IToastNotifier2, N) or
    not Supports(ProgressData, INotificationData, Data) then Exit;
  FLastResult := N.UpdateWithTagAndGroup(Data, NewHString(W11Wide(FShownTag)).Value,
    NewHString(W11Wide(FShownGroup)).Value, Res);
  { NotificationUpdateResult: 0 succeeded, 1 failed, 2 the toast is not there }
  Result := Succeeded(FLastResult) and (Res = 0);
end;

function TW11SystemNotification.GetShown: Boolean;
begin
  Result := FLast <> nil;
end;

function TW11SystemNotification.FindShown(Id: Integer): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to FShownList.Count - 1 do
    if TShownToast(FShownList[I]).Id = Id then
    begin
      Result := I;
      Exit;
    end;
end;

procedure TW11SystemNotification.DropShown(Index: Integer);
var
  Item: TObject;
begin
  Item := FShownList[Index];
  FShownList.Delete(Index);
  if Item = FLast then FLast := nil;
  Item.Free;
end;

procedure TW11SystemNotification.WndProc(var Msg: TMessage);
begin
  if Msg.Msg = WM_W11TOAST then
  begin
    HandleEvent(Pointer(Msg.LParam));
    Msg.Result := 0;
  end
  else
    Msg.Result := DefWindowProc(FWnd, Msg.Msg, Msg.WParam, Msg.LParam);
end;

procedure TW11SystemNotification.HandleEvent(P: Pointer);
var
  E: PToastEvent;
  Index, Button: Integer;
  Args, Entered: string;
begin
  E := P;
  try
    Index := FindShown(E^.Id);
    case E^.Kind of
      EventActivated:
        begin
          Args := W11Str(E^.Arguments);
          FChoiceIndex := -1;
          Entered := W11Str(E^.Text);
          if (Length(E^.Choice) > 1) and (E^.Choice[1] = 'c') then
          begin
            FChoiceIndex := StrToIntDef(Copy(W11Str(E^.Choice), 2, MaxInt), -1);
            if (FChoiceIndex >= 0) and (FChoiceIndex < FChoices.Count) then
              Entered := FChoices[FChoiceIndex];
          end;
          if Copy(Args, 1, Length(ButtonPrefix)) = ButtonPrefix then
          begin
            Button := StrToIntDef(Copy(Args, Length(ButtonPrefix) + 1, MaxInt), -1);
            if (Button >= 0) and (Button < FButtons.Count) then
              DoButtonClick(FButtons[Button], Entered);
          end
          else
            DoClick(Args, Entered);
        end;
      EventDismissed:
        begin
          { a toast whose time ran out is still in Notification Center: it may be clicked there }
          if (Index >= 0) and (E^.Code <> Ord(tdTimedOut)) then DropShown(Index);
          if (E^.Code >= 0) and (E^.Code <= Ord(tdTimedOut)) then
            DoDismissed(TW11ToastDismissal(E^.Code));
        end;
      EventFailed:
        begin
          if Index >= 0 then DropShown(Index);
          DoFailed(E^.Code);
        end;
    end;
  finally
    Dispose(E);
  end;
end;

procedure TW11SystemNotification.ActivateProgram;
begin
  if Application.MainForm = nil then Exit;
  Application.Restore;
  if not IsWindowVisible(Application.MainForm.Handle) then
    ShowWindow(Application.MainForm.Handle, SW_RESTORE);
  SetForegroundWindow(Application.MainForm.Handle);
end;

procedure TW11SystemNotification.DoClick(const Arguments, Input: string);
begin
  if FActivateOnClick then ActivateProgram;
  if Assigned(FOnClick) then FOnClick(Self, Arguments, Input);
end;

procedure TW11SystemNotification.DoButtonClick(Button: TW11ToastButton; const Input: string);
begin
  if FActivateOnClick then ActivateProgram;
  if Assigned(Button.OnClick) then Button.OnClick(Button);
  if Assigned(FOnButtonClick) then FOnButtonClick(Self, Button, Input);
end;

procedure TW11SystemNotification.DoDismissed(Reason: TW11ToastDismissal);
begin
  if Assigned(FOnDismissed) then FOnDismissed(Self, Reason);
end;

procedure TW11SystemNotification.DoFailed(ErrorCode: HRESULT);
begin
  if Assigned(FOnFailed) then FOnFailed(Self, ErrorCode);
end;

initialization

finalization
  RegisteredIDs.Free;
end.
