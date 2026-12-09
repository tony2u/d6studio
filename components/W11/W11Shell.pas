{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Shell;

{ The program in Windows' shell: TW11TaskbarProgress, TW11ThumbnailButtons,
  TW11JumpList, TW11TrayIcon and TW11DropArea.

  Class tree, and what to override in a descendant:

    TW11TaskbarProgress  progress and an overlay icon on the form's taskbar
                         button (ITaskbarList3): State, Position / Max,
                         OverlayIcon. Apply sends them; TaskbarWindow is the
                         window that owns the button (the main form with
                         Forms.MainFormOnTaskbar, else the application's).
    TW11ThumbnailButtons up to seven buttons under the button's thumbnail
                         (ITaskbarList3.ThumbBarAddButtons): glyphs of the
                         icon font, hints, OnClick. Apply sends them;
                         override ButtonIcon for icons of one's own, Click
                         for other reactions.
    TW11JumpList         the program's jump list (ICustomDestinationList):
                         Tasks (command lines of the program), Categories of
                         one's own, the Recent / Frequent lists Windows keeps.
                         Apply commits it; override CreateLink for links of
                         one's own, BuildList for another order.

    The taskbar's pieces are one per process (unit-private): the
    ITaskbarList3 object, the hook that hears Explorer's
    "TaskbarButtonCreated" (the button is made, or made again after
    Explorer restarted) and a retry once the program runs; the components
    above register with it and Apply when the button is made.
    TW11TrayIcon         an icon in the notification area: Icon, Hint, a
                         PopupMenu shown as a Windows 11 menu (W11ShowMenu),
                         clicks, balloons (ShowBalloon, OnBalloonClick,
                         OnBalloonClosed), MinimizeToTray. It
                         comes back after Explorer restarts (TaskbarCreated).
                         Override DoClick / DoDblClick / DoContextMenu for
                         other reactions.
    TW11Control (W11Controls)
    +- TW11DropArea      a dashed zone that takes files dragged from
                         Explorer (an OLE drop target: it shows when files
                         that it takes are over it) and a Browse button for
                         a file dialog; Filter's masks choose the files,
                         Multiple whether more than one. Override
                         FileMatches (which files), FilesDropped
                         (OnFilesDropped), Browse, LayoutParts or the
                         painting (PaintFrame, PaintParts).

  W11GlyphIcon makes an HICON of a glyph on a filled circle (the overlay
  icon), drawn by the painter with an alpha channel. }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, Menus, AppEvnts, ShellAPI, ShlObj,
  W11Paint, W11Theme, W11Visuals, W11Controls, W11Containers;

type
  TW11TaskbarState = (tpsNone, tpsIndeterminate, tpsNormal, tpsError, tpsPaused);

  TW11TaskbarProgress = class(TComponent)
  private
    FState: TW11TaskbarState;
    FPosition: Integer;
    FMax: Integer;
    FOverlayIcon: TW11Icon;
    FOverlayDescription: string;
    FLastResult: HRESULT;
    FRegistered: Boolean;
    procedure SetState(Value: TW11TaskbarState);
    procedure SetPosition(Value: Integer);
    procedure SetMax(Value: Integer);
    procedure SetOverlayIcon(Value: TW11Icon);
    procedure SetOverlayDescription(const Value: string);
    procedure Changed;
  protected
    procedure Loaded; override;
    { The taskbar's interface (one for the process), made on first use; nil when Windows has none. }
    function TaskbarList: ITaskbarList3;
    { The window that owns the form's taskbar button. }
    function TaskbarWindow: HWND; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Sends the state, the value and the overlay to the taskbar button. }
    procedure Apply; virtual;
    { The HRESULT of the last call to the taskbar (for diagnosis). }
    property LastResult: HRESULT read FLastResult;
  published
    property Max: Integer read FMax write SetMax default 100;
    { A glyph on the accent colour over the button's icon; none: no overlay. }
    property OverlayIcon: TW11Icon read FOverlayIcon write SetOverlayIcon default icoNone;
    { The overlay's text for screen readers. }
    property OverlayDescription: string read FOverlayDescription write SetOverlayDescription;
    property Position: Integer read FPosition write SetPosition default 0;
    property State: TW11TaskbarState read FState write SetState default tpsNone;
  end;

  TW11ThumbnailButtons = class;

  { A button under the taskbar thumbnail. }
  TW11ThumbButton = class(TCollectionItem)
  private
    FIcon: TW11Icon;
    FHint: string;
    FEnabled: Boolean;
    FVisible: Boolean;
    FDismissOnClick: Boolean;
    FTag: Integer;
    FOnClick: TNotifyEvent;
    procedure SetIcon(Value: TW11Icon);
    procedure SetHint(const Value: string);
    procedure SetBool(Index: Integer; Value: Boolean);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(Collection: TCollection); override;
    procedure Assign(Source: TPersistent); override;
  published
    { A glyph of the icon font, drawn in the taskbar's text colour. }
    property Icon: TW11Icon read FIcon write SetIcon default icoNone;
    { The tooltip. }
    property Hint: string read FHint write SetHint;
    property Enabled: Boolean index 0 read FEnabled write SetBool default True;
    property Visible: Boolean index 1 read FVisible write SetBool default True;
    { The thumbnail closes when the button is clicked. }
    property DismissOnClick: Boolean index 2 read FDismissOnClick write SetBool default False;
    property Tag: Integer read FTag write FTag default 0;
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

  TW11ThumbButtons = class(TOwnedCollection)
  private
    function GetItem(Index: Integer): TW11ThumbButton;
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    function Add: TW11ThumbButton;
    property Items[Index: Integer]: TW11ThumbButton read GetItem; default;
  end;

  TW11ThumbButtonEvent = procedure(Sender: TObject; Button: TW11ThumbButton) of object;

  { Up to seven buttons under the taskbar thumbnail of the form (Windows 7 and later): a media player's
    play / pause / next, a mail program's new message. Windows takes the buttons once per taskbar
    button: seven slots are added, the ones not used hidden, so Buttons may change later. }
  TW11ThumbnailButtons = class(TComponent)
  private
    FButtons: TW11ThumbButtons;
    FIcons: array[0..6] of HICON;
    FAddedTo: HWND;
    FRegistered: Boolean;
    FHooked: Boolean;
    FLastResult: HRESULT;
    FOnButtonClick: TW11ThumbButtonEvent;
    procedure SetButtons(Value: TW11ThumbButtons);
    procedure FreeIcons;
    procedure FormMessage(var Msg: TMessage; var Handled: Boolean);
    function HandleCommand(Wnd: HWND; Id: Integer): Boolean;
  protected
    procedure Loaded; override;
    { The window that owns the form's taskbar button. }
    function TaskbarWindow: HWND; virtual;
    { An icon Size pixels square for Button (the caller destroys it): its glyph in the taskbar's text
      colour (white on a dark taskbar, black on a light one). }
    function ButtonIcon(Button: TW11ThumbButton; Size: Integer): HICON; virtual;
    { Button was clicked: its OnClick, then OnButtonClick. }
    procedure Click(Button: TW11ThumbButton); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Sends the buttons to the taskbar (adds the seven slots the first time for a button window). }
    procedure Apply; virtual;
    { The HRESULT of the last call to the taskbar (for diagnosis). }
    property LastResult: HRESULT read FLastResult;
  published
    { At most seven; the ones after the seventh are not shown. }
    property Buttons: TW11ThumbButtons read FButtons write SetButtons;
    property OnButtonClick: TW11ThumbButtonEvent read FOnButtonClick write FOnButtonClick;
  end;

  { A link of the jump list: the program (or Path) started with Arguments. }
  TW11JumpTask = class(TCollectionItem)
  private
    FTitle: string;
    FArguments: string;
    FDescription: string;
    FPath: string;
    FIconFile: string;
    FIconIndex: Integer;
    FSeparator: Boolean;
  protected
    function GetDisplayName: string; override;
  public
    procedure Assign(Source: TPersistent); override;
  published
    property Title: string read FTitle write FTitle;
    { The command line given to the program (or to Path). }
    property Arguments: string read FArguments write FArguments;
    { The tooltip. }
    property Description: string read FDescription write FDescription;
    { The file started; empty: this program. }
    property Path: string read FPath write FPath;
    { The icon's file and index; empty: the started file's icon. }
    property IconFile: string read FIconFile write FIconFile;
    property IconIndex: Integer read FIconIndex write FIconIndex default 0;
    { A separator line instead of a link (tasks only). }
    property Separator: Boolean read FSeparator write FSeparator default False;
  end;

  TW11JumpTasks = class(TOwnedCollection)
  private
    function GetItem(Index: Integer): TW11JumpTask;
  public
    function Add: TW11JumpTask;
    property Items[Index: Integer]: TW11JumpTask read GetItem; default;
  end;

  { A category of one's own in the jump list: Title over its Items. }
  TW11JumpCategory = class(TCollectionItem)
  private
    FTitle: string;
    FItems: TW11JumpTasks;
    procedure SetItems(Value: TW11JumpTasks);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(Collection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
  published
    property Title: string read FTitle write FTitle;
    property Items: TW11JumpTasks read FItems write SetItems;
  end;

  TW11JumpCategories = class(TOwnedCollection)
  private
    function GetItem(Index: Integer): TW11JumpCategory;
  public
    function Add: TW11JumpCategory;
    property Items[Index: Integer]: TW11JumpCategory read GetItem; default;
  end;

  { The program's jump list on the taskbar and the Start menu (Windows 7 and later): Tasks at the
    bottom, Categories of one's own, and the Recent or Frequent files Windows keeps for the program
    (those list files opened through the shell or added with AddToRecent, of the file types the
    program is registered for). On Windows XP and Vista Apply does nothing and returns False. }
  TW11JumpList = class(TComponent)
  private
    FTasks: TW11JumpTasks;
    FCategories: TW11JumpCategories;
    FShowRecent: Boolean;
    FShowFrequent: Boolean;
    FAppUserModelID: string;
    FAutoApply: Boolean;
    FLastResult: HRESULT;
    procedure SetTasks(Value: TW11JumpTasks);
    procedure SetCategories(Value: TW11JumpCategories);
  protected
    procedure Loaded; override;
    { The shell link (an IShellLinkW, with its title in its property store) for Task; nil when it
      cannot be made. }
    function CreateLink(Task: TW11JumpTask): IUnknown; virtual;
    { Fills List between BeginList and CommitList: the categories, the known lists, the tasks.
      False stops the list (it is aborted). }
    function BuildList(const List: IUnknown): Boolean; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Commits the list; True when Windows took it. }
    function Apply: Boolean;
    { Removes the program's jump list (the tasks and categories; Windows' own lists stay). }
    procedure Clear;
    { Adds FileName to the program's Recent list (SHAddToRecentDocs). }
    class procedure AddToRecent(const FileName: string);
    { The HRESULT of the last call (for diagnosis). }
    property LastResult: HRESULT read FLastResult;
  published
    { The process's AppUserModelID, set when the component loads (before the form shows): the
      taskbar groups windows and keeps the jump list by it. Empty: Windows' own for the program. }
    property AppUserModelID: string read FAppUserModelID write FAppUserModelID;
    { Applies the list when the form loads. }
    property AutoApply: Boolean read FAutoApply write FAutoApply default True;
    property Categories: TW11JumpCategories read FCategories write SetCategories;
    property ShowFrequent: Boolean read FShowFrequent write FShowFrequent default False;
    property ShowRecent: Boolean read FShowRecent write FShowRecent default False;
    property Tasks: TW11JumpTasks read FTasks write SetTasks;
  end;

  TW11TrayIcon = class(TComponent)
  private
    FWnd: HWND;
    FIcon: TIcon;
    FHint: string;
    FVisible: Boolean;
    FShown: Boolean;
    FPopupMenu: TPopupMenu;
    FMinimizeToTray: Boolean;
    FHidden: Boolean;
    FEvents: TApplicationEvents;
    FLastResult: Boolean;
    FOnClick: TNotifyEvent;
    FOnDblClick: TNotifyEvent;
    FOnBalloonClick: TNotifyEvent;
    FOnBalloonClosed: TNotifyEvent;
    procedure SetIcon(Value: TIcon);
    procedure SetHint(const Value: string);
    procedure SetVisible(Value: Boolean);
    procedure SetPopupMenu(Value: TPopupMenu);
    procedure IconChanged(Sender: TObject);
    procedure AppMinimize(Sender: TObject);
    procedure WndProc(var Msg: TMessage);
    function Notify(Action: DWORD; Flags: UINT; const InfoTitle: string = ''; const Info: string = '';
      InfoFlags: DWORD = 0): Boolean;
    procedure UpdateIcon;
  protected
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { The icon was clicked (or chosen with the keyboard): OnClick; a form hidden
      in the tray comes back. }
    procedure DoClick; virtual;
    procedure DoDblClick; virtual;
    { The icon's menu at (X, Y) of the screen: PopupMenu as a Windows 11 menu. }
    procedure DoContextMenu(X, Y: Integer); virtual;
    { The icon handle shown: Icon's, else the application's. }
    function IconHandle: HICON; virtual;
    function Active: Boolean;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { A balloon notification from the icon, with Severity's icon. }
    procedure ShowBalloon(const Title, Text: string; Severity: TW11InfoSeverity = isInformational);
    { Shows the main form again (after MinimizeToTray hid it). }
    procedure RestoreMainForm;
    { The result of the last call to the notification area (for diagnosis). }
    property LastResult: Boolean read FLastResult;
  published
    property Hint: string read FHint write SetHint;
    property Icon: TIcon read FIcon write SetIcon;
    { Minimizing the main form hides it into the icon; a click brings it back. }
    property MinimizeToTray: Boolean read FMinimizeToTray write FMinimizeToTray default False;
    property PopupMenu: TPopupMenu read FPopupMenu write SetPopupMenu;
    property Visible: Boolean read FVisible write SetVisible default False;
    property OnBalloonClick: TNotifyEvent read FOnBalloonClick write FOnBalloonClick;
    { The balloon went without a click: closed, or its time ran out. }
    property OnBalloonClosed: TNotifyEvent read FOnBalloonClosed write FOnBalloonClosed;
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
    property OnDblClick: TNotifyEvent read FOnDblClick write FOnDblClick;
  end;

  TW11FilesEvent = procedure(Sender: TObject; Files: TStrings) of object;

  { Where TW11DropArea's parts lie: its icon, caption, description and Browse
    button (an empty rectangle for a part not shown). }
  TW11DropAreaParts = record
    Icon, Caption, Description, Browse: TRect;
  end;

  TW11DropArea = class(TW11Control)
  private
    FDescription: string;
    FIcon: TW11Icon;
    FBrowseCaption: string;
    FShowBrowse: Boolean;
    FMultiple: Boolean;
    FFilter: string;
    FDragOver: Boolean;
    FTarget: IUnknown;
    FTargetObject: TObject;
    FOnFilesDropped: TW11FilesEvent;
    procedure SetDescription(const Value: string);
    procedure SetIcon(Value: TW11Icon);
    procedure SetBrowseCaption(const Value: string);
    procedure SetShowBrowse(Value: Boolean);
    function BrowsePart: Integer;
  protected
    procedure CreateWnd; override;
    procedure DestroyWnd; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure PaintContent(P: TW11Painter); override;
    function CornerRadius: Single; override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;

    { ---- for descendants ---- }

    { True when the file Name is taken: it matches one of Filter's masks (all
      files and folders without a Filter). }
    function FileMatches(const Name: string): Boolean; virtual;
    { The files that were dropped or chosen, already filtered (one unless
      Multiple): OnFilesDropped. }
    procedure FilesDropped(Files: TStrings); virtual;
    { Keeps the files of Names that FileMatches takes - the first only unless
      Multiple; True when any is left. }
    function TakeFiles(Names: TStrings): Boolean;
    { Where the parts go in the client area. }
    procedure LayoutParts(var Parts: TW11DropAreaParts); virtual;
    { The zone's ground and its dashed border. }
    procedure PaintFrame(P: TW11Painter); virtual;
    { The icon, the texts and the Browse button. }
    procedure PaintParts(P: TW11Painter; const Parts: TW11DropAreaParts); virtual;
    { Files that it takes are being dragged over it (drives the highlight). }
    procedure SetFilesOver(Value: Boolean);
    property FilesOver: Boolean read FDragOver;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Shows a file dialog for Filter's files; the chosen ones go to FilesDropped. }
    procedure Browse; virtual;
  published
    property BrowseCaption: string read FBrowseCaption write SetBrowseCaption;
    property Caption;
    { A second line under the caption (the kinds of files, a size limit). }
    property Description: string read FDescription write SetDescription;
    { File masks separated by semicolons (*.png;*.jpg); empty: every file and folder. }
    property Filter: string read FFilter write FFilter;
    property Icon: TW11Icon read FIcon write SetIcon default icoUpload;
    { More than one file at once; without it the first file taken is kept. }
    property Multiple: Boolean read FMultiple write FMultiple default True;
    property ShowBrowse: Boolean read FShowBrowse write SetShowBrowse default True;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnClick;
    property OnFilesDropped: TW11FilesEvent read FOnFilesDropped write FOnFilesDropped;
  end;

{ An icon Size pixels square: Glyph in GlyphColor on a circle filled with Fill
  (no circle when Fill is 0), with an alpha channel. The caller destroys it. }
function W11GlyphIcon(Glyph: TW11Icon; Size: Integer; Fill, GlyphColor: TW11Color): HICON;

implementation

uses SysUtils, ExtCtrls, ActiveX, Dialogs, Masks, ShellScaling, W11Menus, W11Compat;

const
  WM_W11TRAY = WM_USER + 1;

var
  TaskbarButtonCreated: UINT;
  TaskbarCreated: UINT;

{ ---- the taskbar's pieces, one per process ---- }

type
  TW11TaskbarApply = procedure of object;
  TW11TaskbarCommand = function(Wnd: HWND; Id: Integer): Boolean of object;

  { The taskbar list, the hook that hears "TaskbarButtonCreated" (and the thumbnail buttons' clicks
    sent to the application's window) and a retry once the program runs; its clients Apply when the
    button is made. }
  TW11TaskbarHub = class
  private
    FList: ITaskbarList3;
    FTried: Boolean;
    FLastResult: HRESULT;
    FApplies: array of TMethod;
    FCommands: array of TMethod;
    FHooked: Boolean;
    FTimer: TTimer;
    function AppHook(var Msg: TMessage): Boolean;
    procedure TimerFired(Sender: TObject);
    procedure Remove(var List: array of TMethod; var Count: Integer; const M: TMethod);
  public
    destructor Destroy; override;
    function List: ITaskbarList3;
    { Calls Apply when the button is made, and once shortly after (the first show). }
    procedure AddClient(Apply: TW11TaskbarApply; Command: TW11TaskbarCommand);
    procedure RemoveClient(Apply: TW11TaskbarApply; Command: TW11TaskbarCommand);
    procedure ButtonCreated;
    function Command(Wnd: HWND; Id: Integer): Boolean;
    property LastResult: HRESULT read FLastResult;
  end;

var
  Hub: TW11TaskbarHub;
  { the unit's finalization ran: no hub is made again for a form freed after it }
  HubDone: Boolean;

function TaskbarHub: TW11TaskbarHub;
begin
  if (Hub = nil) and not HubDone then
    Hub := TW11TaskbarHub.Create;
  Result := Hub;
end;

destructor TW11TaskbarHub.Destroy;
begin
  if FHooked then
    Application.UnhookMainWindow(AppHook);
  FTimer.Free;
  FList := nil;
  inherited Destroy;
end;

function TW11TaskbarHub.List: ITaskbarList3;
var
  Unk: IUnknown;
begin
  if not FTried then
  begin
    FTried := True;
    CoInitialize(nil);
    FLastResult := CoCreateInstance(CLSID_TaskbarList, nil, CLSCTX_INPROC_SERVER, IUnknown, Unk);
    if Succeeded(FLastResult) and Supports(Unk, ITaskbarList3, FList) then
    begin
      FLastResult := FList.HrInit;
      if Failed(FLastResult) then FList := nil;
    end;
  end;
  Result := FList;
end;

procedure TW11TaskbarHub.AddClient(Apply: TW11TaskbarApply; Command: TW11TaskbarCommand);
begin
  if Assigned(Apply) then
  begin
    SetLength(FApplies, Length(FApplies) + 1);
    FApplies[High(FApplies)] := TMethod(Apply);
  end;
  if Assigned(Command) then
  begin
    SetLength(FCommands, Length(FCommands) + 1);
    FCommands[High(FCommands)] := TMethod(Command);
  end;
  if not FHooked then
  begin
    Application.HookMainWindow(AppHook);
    FHooked := True;
  end;
  { the button is made when the form first shows: a retry once the program runs }
  if FTimer = nil then
  begin
    FTimer := TTimer.Create(nil);
    FTimer.OnTimer := TimerFired;
  end;
  FTimer.Enabled := False;
  FTimer.Interval := 500;
  FTimer.Enabled := True;
end;

procedure TW11TaskbarHub.Remove(var List: array of TMethod; var Count: Integer; const M: TMethod);
var
  I, J: Integer;
begin
  for I := Count - 1 downto 0 do
    if (List[I].Code = M.Code) and (List[I].Data = M.Data) then
    begin
      for J := I to Count - 2 do
        List[J] := List[J + 1];
      Dec(Count);
    end;
end;

procedure TW11TaskbarHub.RemoveClient(Apply: TW11TaskbarApply; Command: TW11TaskbarCommand);
var
  N: Integer;
begin
  N := Length(FApplies);
  Remove(FApplies, N, TMethod(Apply));
  SetLength(FApplies, N);
  N := Length(FCommands);
  Remove(FCommands, N, TMethod(Command));
  SetLength(FCommands, N);
end;

procedure TW11TaskbarHub.ButtonCreated;
var
  I: Integer;
  Apply: TW11TaskbarApply;
begin
  { a copy: a client may go while it applies }
  for I := High(FApplies) downto 0 do
    if I <= High(FApplies) then
    begin
      TMethod(Apply) := FApplies[I];
      Apply;
    end;
end;

function TW11TaskbarHub.Command(Wnd: HWND; Id: Integer): Boolean;
var
  I: Integer;
  C: TW11TaskbarCommand;
begin
  Result := False;
  for I := 0 to High(FCommands) do
  begin
    TMethod(C) := FCommands[I];
    if C(Wnd, Id) then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

procedure TW11TaskbarHub.TimerFired(Sender: TObject);
begin
  FTimer.Enabled := False;
  ButtonCreated;
end;

function TW11TaskbarHub.AppHook(var Msg: TMessage): Boolean;
begin
  Result := False;
  if (TaskbarButtonCreated <> 0) and (Msg.Msg = TaskbarButtonCreated) then
    ButtonCreated
  else if (Msg.Msg = WM_COMMAND) and (HiWord(Msg.WParam) = THBN_CLICKED) then
    Result := Command(Application.Handle, LoWord(Msg.WParam));
end;

{ ---- the jump list's interfaces (ShObjIdl_core.h, propsys.h), Windows 7 ---- }

type
  IObjectArray = interface(IUnknown)
    ['{92CA9DCD-5622-4BBA-A805-5E9F541BD8C9}']
    function GetCount(out cObjects: UINT): HRESULT; stdcall;
    function GetAt(uiIndex: UINT; const riid: TIID; out ppv): HRESULT; stdcall;
  end;

  IObjectCollection = interface(IObjectArray)
    ['{5632B1A4-E38A-400A-928A-D4CD63230295}']
    function AddObject(const punk: IUnknown): HRESULT; stdcall;
    function AddFromArray(const poaSource: IObjectArray): HRESULT; stdcall;
    function RemoveObjectAt(uiIndex: UINT): HRESULT; stdcall;
    function Clear: HRESULT; stdcall;
  end;

  ICustomDestinationList = interface(IUnknown)
    ['{6332DEBF-87B5-4670-90C0-5E57B408A49E}']
    function SetAppID(pszAppID: PWideChar): HRESULT; stdcall;
    function BeginList(out pcMinSlots: UINT; const riid: TIID; out ppv): HRESULT; stdcall;
    function AppendCategory(pszCategory: PWideChar; const poa: IObjectArray): HRESULT; stdcall;
    function AppendKnownCategory(category: Integer): HRESULT; stdcall;
    function AddUserTasks(const poa: IObjectArray): HRESULT; stdcall;
    function CommitList: HRESULT; stdcall;
    function GetRemovedDestinations(const riid: TIID; out ppv): HRESULT; stdcall;
    function DeleteList(pszAppID: PWideChar): HRESULT; stdcall;
    function AbortList: HRESULT; stdcall;
  end;

  IPropertyStore = interface(IUnknown)
    ['{886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99}']
    function GetCount(out cProps: DWORD): HRESULT; stdcall;
    function GetAt(iProp: DWORD; out pkey: TPropertyKey): HRESULT; stdcall;
    function GetValue(const key: TPropertyKey; out pv: TPropVariant): HRESULT; stdcall;
    function SetValue(const key: TPropertyKey; const propvar: TPropVariant): HRESULT; stdcall;
    function Commit: HRESULT; stdcall;
  end;

const
  CLSID_DestinationList: TGUID = '{77F10CF0-3DB5-4966-B520-B7C54FD35ED6}';
  CLSID_EnumerableObjectCollection: TGUID = '{2D3468C1-36A7-43B6-AC24-D3F02FD9607A}';
  KDC_FREQUENT = 1;
  KDC_RECENT = 2;
  SHARD_PATHW = 3;
  PKEY_Title: TPropertyKey = (fmtid: '{F29F85E0-4FF9-1068-AB91-08002B27B3D9}'; pid: 2);
  PKEY_AppUserModel_IsDestListSeparator: TPropertyKey = (fmtid: '{9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3}'; pid: 6);

{ The window that owns a form's taskbar button. }
function ButtonWindow(Form: TCustomForm): HWND;
begin
  if MainFormOnTaskbar and (Application.MainForm <> nil) and Application.MainForm.HandleAllocated then
    Result := Application.MainForm.Handle
  else
    Result := Application.Handle;
  if (Form <> nil) and Form.HandleAllocated and (GetWindowLong(Form.Handle, GWL_EXSTYLE) and
    WS_EX_APPWINDOW <> 0) then
    Result := Form.Handle;
end;

function W11GlyphIcon(Glyph: TW11Icon; Size: Integer; Fill, GlyphColor: TW11Color): HICON;
var
  P: TW11Painter;
  Info: TBitmapInfo;
  Bits: Pointer;
  Color, Mask: HBITMAP;
  II: TIconInfo;
  Src, Dst: PCardinal;
  I: Integer;
  C, A: Cardinal;
begin
  Result := 0;
  P := TW11Painter.Create(Size, Size);
  try
    P.Clear(0);
    if Fill shr 24 <> 0 then
      P.FillEllipse(Rect(0, 0, Size, Size), Fill);
    P.Glyph(Glyph, Rect(0, 0, Size, Size), Size * 5 div 8, GlyphColor);
    P.Pixel(0, 0);
    FillChar(Info, SizeOf(Info), 0);
    Info.bmiHeader.biSize := SizeOf(Info.bmiHeader);
    Info.bmiHeader.biWidth := Size;
    Info.bmiHeader.biHeight := -Size;
    Info.bmiHeader.biPlanes := 1;
    Info.bmiHeader.biBitCount := 32;
    Color := CreateDIBSection(0, Info, DIB_RGB_COLORS, Bits, 0, 0);
    if Color = 0 then Exit;
    { an icon's alpha is straight, the painter's premultiplied }
    Src := P.Bits;
    Dst := Bits;
    for I := 0 to Size * Size - 1 do
    begin
      C := Src^;
      A := C shr 24;
      if A = 0 then
        Dst^ := 0
      else
        Dst^ := (A shl 24) or ((((C shr 16) and $FF) * 255 div A) shl 16) or
          ((((C shr 8) and $FF) * 255 div A) shl 8) or ((C and $FF) * 255 div A);
      Inc(Src);
      Inc(Dst);
    end;
    Mask := CreateBitmap(Size, Size, 1, 1, nil);
    II.fIcon := True;
    II.xHotspot := 0;
    II.yHotspot := 0;
    II.hbmMask := Mask;
    II.hbmColor := Color;
    Result := CreateIconIndirect(II);
    DeleteObject(Mask);
    DeleteObject(Color);
  finally
    P.Free;
  end;
end;

{ ---- TW11TaskbarProgress ---- }

type
  TRetryTimer = class(TTimer);

constructor TW11TaskbarProgress.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FMax := 100;
end;

destructor TW11TaskbarProgress.Destroy;
begin
  if FRegistered and (TaskbarHub <> nil) then
    TaskbarHub.RemoveClient(Apply, nil);
  inherited Destroy;
end;

procedure TW11TaskbarProgress.Loaded;
begin
  inherited Loaded;
  if csDesigning in ComponentState then Exit;
  { the button is made when the form first shows: sent again then }
  TaskbarHub.AddClient(Apply, nil);
  FRegistered := True;
end;

function TW11TaskbarProgress.TaskbarList: ITaskbarList3;
begin
  Result := TaskbarHub.List;
  if Result = nil then FLastResult := TaskbarHub.LastResult;
end;

function TW11TaskbarProgress.TaskbarWindow: HWND;
begin
  if Owner is TCustomForm then
    Result := ButtonWindow(TCustomForm(Owner))
  else
    Result := ButtonWindow(nil);
end;

procedure TW11TaskbarProgress.Apply;
const
  Flags: array[TW11TaskbarState] of Integer = (TBPF_NOPROGRESS, TBPF_INDETERMINATE, TBPF_NORMAL, TBPF_ERROR,
    TBPF_PAUSED);
var
  L: ITaskbarList3;
  Wnd: HWND;
  Icon: HICON;
  W: WideString;
  Dpi: Integer;
begin
  if (csDesigning in ComponentState) or (csLoading in ComponentState) then Exit;
  L := TaskbarList;
  Wnd := TaskbarWindow;
  if (L = nil) or (Wnd = 0) then Exit;
  FLastResult := L.SetProgressState(Wnd, Flags[FState]);
  if FState in [tpsNormal, tpsError, tpsPaused] then
    FLastResult := L.SetProgressValue(Wnd, FPosition, FMax);
  if FOverlayIcon <> icoNone then
  begin
    Dpi := GetWindowDpi(Wnd);
    Icon := W11GlyphIcon(FOverlayIcon, MulDiv(16, Dpi, 96), W11ThemeManager.Palette.Accent,
      W11ThemeManager.Palette.TextOnAccent);
    W := W11Wide(FOverlayDescription);
    FLastResult := L.SetOverlayIcon(Wnd, Icon, PWideChar(W));
    if Icon <> 0 then DestroyIcon(Icon);
  end
  else
    L.SetOverlayIcon(Wnd, 0, nil);
end;

procedure TW11TaskbarProgress.Changed;
begin
  Apply;
end;

procedure TW11TaskbarProgress.SetState(Value: TW11TaskbarState);
begin
  FState := Value;
  Changed;
end;

procedure TW11TaskbarProgress.SetPosition(Value: Integer);
begin
  if Value < 0 then Value := 0;
  if Value > FMax then Value := FMax;
  FPosition := Value;
  Changed;
end;

procedure TW11TaskbarProgress.SetMax(Value: Integer);
begin
  if Value < 1 then Value := 1;
  FMax := Value;
  if FPosition > FMax then FPosition := FMax;
  Changed;
end;

procedure TW11TaskbarProgress.SetOverlayIcon(Value: TW11Icon);
begin
  FOverlayIcon := Value;
  Changed;
end;

procedure TW11TaskbarProgress.SetOverlayDescription(const Value: string);
begin
  FOverlayDescription := Value;
  Changed;
end;

{ ---- TW11ThumbButton(s) ---- }

constructor TW11ThumbButton.Create(Collection: TCollection);
begin
  inherited Create(Collection);
  FEnabled := True;
  FVisible := True;
end;

procedure TW11ThumbButton.Assign(Source: TPersistent);
var
  S: TW11ThumbButton;
begin
  if Source is TW11ThumbButton then
  begin
    S := TW11ThumbButton(Source);
    FIcon := S.FIcon;
    FHint := S.FHint;
    FEnabled := S.FEnabled;
    FVisible := S.FVisible;
    FDismissOnClick := S.FDismissOnClick;
    FTag := S.FTag;
    FOnClick := S.FOnClick;
    Changed(False);
  end
  else
    inherited Assign(Source);
end;

function TW11ThumbButton.GetDisplayName: string;
begin
  Result := FHint;
  if Result = '' then Result := inherited GetDisplayName;
end;

procedure TW11ThumbButton.SetIcon(Value: TW11Icon);
begin
  FIcon := Value;
  Changed(False);
end;

procedure TW11ThumbButton.SetHint(const Value: string);
begin
  FHint := Value;
  Changed(False);
end;

procedure TW11ThumbButton.SetBool(Index: Integer; Value: Boolean);
begin
  case Index of
    0: FEnabled := Value;
    1: FVisible := Value;
    2: FDismissOnClick := Value;
  end;
  Changed(False);
end;

function TW11ThumbButtons.Add: TW11ThumbButton;
begin
  Result := TW11ThumbButton(inherited Add);
end;

function TW11ThumbButtons.GetItem(Index: Integer): TW11ThumbButton;
begin
  Result := TW11ThumbButton(inherited Items[Index]);
end;

procedure TW11ThumbButtons.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TW11ThumbnailButtons then
    TW11ThumbnailButtons(Owner).Apply;
end;

{ ---- TW11ThumbnailButtons ---- }

constructor TW11ThumbnailButtons.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FButtons := TW11ThumbButtons.Create(Self, TW11ThumbButton);
end;

destructor TW11ThumbnailButtons.Destroy;
begin
  if FRegistered and (TaskbarHub <> nil) then
    TaskbarHub.RemoveClient(Apply, HandleCommand);
  if FHooked then
    W11UnlistenWindow(TCustomForm(Owner), FormMessage);
  FButtons.Free;
  FreeIcons;
  inherited Destroy;
end;

procedure TW11ThumbnailButtons.SetButtons(Value: TW11ThumbButtons);
begin
  FButtons.Assign(Value);
end;

procedure TW11ThumbnailButtons.FreeIcons;
var
  I: Integer;
begin
  for I := 0 to High(FIcons) do
    if FIcons[I] <> 0 then
    begin
      DestroyIcon(FIcons[I]);
      FIcons[I] := 0;
    end;
end;

procedure TW11ThumbnailButtons.Loaded;
begin
  inherited Loaded;
  if csDesigning in ComponentState then Exit;
  TaskbarHub.AddClient(Apply, HandleCommand);
  FRegistered := True;
  { with the form's own taskbar button its window gets the clicks and "TaskbarButtonCreated" }
  if Owner is TCustomForm then
  begin
    W11ListenWindow(TCustomForm(Owner), FormMessage);
    FHooked := True;
  end;
end;

procedure TW11ThumbnailButtons.FormMessage(var Msg: TMessage; var Handled: Boolean);
begin
  if (TaskbarButtonCreated <> 0) and (Msg.Msg = TaskbarButtonCreated) then
  begin
    FAddedTo := 0;
    Apply;
  end
  else if (Msg.Msg = WM_COMMAND) and (HiWord(Msg.WParam) = THBN_CLICKED) then
    Handled := HandleCommand(TCustomForm(Owner).Handle, LoWord(Msg.WParam));
end;

function TW11ThumbnailButtons.TaskbarWindow: HWND;
begin
  if Owner is TCustomForm then
    Result := ButtonWindow(TCustomForm(Owner))
  else
    Result := ButtonWindow(nil);
end;

{ True when the taskbar is light (Windows' mode, not the program's). }
function TaskbarIsLight: Boolean;
var
  Key: HKEY;
  V, Size: DWORD;
begin
  Result := False;
  if RegOpenKeyEx(HKEY_CURRENT_USER, 'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize', 0,
    KEY_READ, Key) <> ERROR_SUCCESS then Exit;
  Size := SizeOf(V);
  if RegQueryValueEx(Key, 'SystemUsesLightTheme', nil, nil, @V, @Size) = ERROR_SUCCESS then
    Result := V <> 0;
  RegCloseKey(Key);
end;

function TW11ThumbnailButtons.ButtonIcon(Button: TW11ThumbButton; Size: Integer): HICON;
var
  Color: TW11Color;
begin
  if TaskbarIsLight then Color := $FF000000 else Color := $FFFFFFFF;
  Result := W11GlyphIcon(Button.Icon, Size, 0, Color);
end;

procedure TW11ThumbnailButtons.Apply;
var
  L: ITaskbarList3;
  Wnd: HWND;
  B: array[0..6] of TThumbButton;
  Old: array[0..6] of HICON;
  I, Size: Integer;
  Btn: TW11ThumbButton;
  W: WideString;
begin
  if (csDesigning in ComponentState) or (csLoading in ComponentState) then Exit;
  L := TaskbarHub.List;
  Wnd := TaskbarWindow;
  if (L = nil) or (Wnd = 0) then
  begin
    FLastResult := TaskbarHub.LastResult;
    Exit;
  end;
  Size := MulDiv(16, GetWindowDpi(Wnd), 96);
  Move(FIcons, Old, SizeOf(Old));
  FillChar(B, SizeOf(B), 0);
  for I := 0 to High(B) do
  begin
    B[I].iId := I + 1;
    B[I].dwMask := THB_FLAGS or THB_ICON or THB_TOOLTIP;
    FIcons[I] := 0;
    if I < FButtons.Count then
    begin
      Btn := FButtons[I];
      if Btn.Icon <> icoNone then
        FIcons[I] := ButtonIcon(Btn, Size);
      B[I].hIcon := FIcons[I];
      W := W11Wide(Btn.Hint);
      if Length(W) > High(B[I].szTip) then SetLength(W, High(B[I].szTip));
      if W <> '' then
        Move(PWideChar(W)^, B[I].szTip, Length(W) * 2);
      if not Btn.Visible then
        B[I].dwFlags := THBF_HIDDEN
      else
      begin
        if not Btn.Enabled then B[I].dwFlags := THBF_DISABLED;
        if Btn.DismissOnClick then B[I].dwFlags := B[I].dwFlags or THBF_DISMISSONCLICK;
      end;
    end
    else
      B[I].dwFlags := THBF_HIDDEN;
  end;
  { Windows takes the buttons once per taskbar button; afterwards they are updated }
  if FAddedTo <> Wnd then
  begin
    FLastResult := L.ThumbBarAddButtons(Wnd, Length(B), @B[0]);
    if Succeeded(FLastResult) then FAddedTo := Wnd;
  end
  else
    FLastResult := L.ThumbBarUpdateButtons(Wnd, Length(B), @B[0]);
  for I := 0 to High(Old) do
    if Old[I] <> 0 then DestroyIcon(Old[I]);
end;

function TW11ThumbnailButtons.HandleCommand(Wnd: HWND; Id: Integer): Boolean;
begin
  { only the window that owns the taskbar button gets the buttons' clicks }
  Result := (Wnd = TaskbarWindow) and (Id >= 1) and (Id <= FButtons.Count) and (Id <= 7);
  if Result then
    Click(FButtons[Id - 1]);
end;

procedure TW11ThumbnailButtons.Click(Button: TW11ThumbButton);
begin
  if Assigned(Button.OnClick) then Button.OnClick(Button);
  if Assigned(FOnButtonClick) then FOnButtonClick(Self, Button);
end;

{ ---- TW11JumpTask(s), TW11JumpCategory(ies) ---- }

procedure TW11JumpTask.Assign(Source: TPersistent);
var
  S: TW11JumpTask;
begin
  if Source is TW11JumpTask then
  begin
    S := TW11JumpTask(Source);
    FTitle := S.FTitle;
    FArguments := S.FArguments;
    FDescription := S.FDescription;
    FPath := S.FPath;
    FIconFile := S.FIconFile;
    FIconIndex := S.FIconIndex;
    FSeparator := S.FSeparator;
  end
  else
    inherited Assign(Source);
end;

function TW11JumpTask.GetDisplayName: string;
begin
  if FSeparator then Result := '-' else Result := FTitle;
  if Result = '' then Result := inherited GetDisplayName;
end;

function TW11JumpTasks.Add: TW11JumpTask;
begin
  Result := TW11JumpTask(inherited Add);
end;

function TW11JumpTasks.GetItem(Index: Integer): TW11JumpTask;
begin
  Result := TW11JumpTask(inherited Items[Index]);
end;

constructor TW11JumpCategory.Create(Collection: TCollection);
begin
  inherited Create(Collection);
  FItems := TW11JumpTasks.Create(Self, TW11JumpTask);
end;

destructor TW11JumpCategory.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

procedure TW11JumpCategory.Assign(Source: TPersistent);
begin
  if Source is TW11JumpCategory then
  begin
    FTitle := TW11JumpCategory(Source).FTitle;
    FItems.Assign(TW11JumpCategory(Source).FItems);
  end
  else
    inherited Assign(Source);
end;

function TW11JumpCategory.GetDisplayName: string;
begin
  Result := FTitle;
  if Result = '' then Result := inherited GetDisplayName;
end;

procedure TW11JumpCategory.SetItems(Value: TW11JumpTasks);
begin
  FItems.Assign(Value);
end;

function TW11JumpCategories.Add: TW11JumpCategory;
begin
  Result := TW11JumpCategory(inherited Add);
end;

function TW11JumpCategories.GetItem(Index: Integer): TW11JumpCategory;
begin
  Result := TW11JumpCategory(inherited Items[Index]);
end;

{ ---- TW11JumpList ---- }

constructor TW11JumpList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTasks := TW11JumpTasks.Create(Self, TW11JumpTask);
  FCategories := TW11JumpCategories.Create(Self, TW11JumpCategory);
  FAutoApply := True;
end;

destructor TW11JumpList.Destroy;
begin
  FCategories.Free;
  FTasks.Free;
  inherited Destroy;
end;

procedure TW11JumpList.SetTasks(Value: TW11JumpTasks);
begin
  FTasks.Assign(Value);
end;

procedure TW11JumpList.SetCategories(Value: TW11JumpCategories);
begin
  FCategories.Assign(Value);
end;

procedure TW11JumpList.Loaded;
var
  W: WideString;
begin
  inherited Loaded;
  if csDesigning in ComponentState then Exit;
  if FAppUserModelID <> '' then
  begin
    W := W11Wide(FAppUserModelID);
    FLastResult := SetCurrentProcessExplicitAppUserModelID(PWideChar(W));
  end;
  if FAutoApply then
    Apply;
end;

{ A string property value: the store copies it. }
function StringValue(const S: WideString): TPropVariant;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.vt := VT_LPWSTR;
  Result.pwszVal := PWideChar(S);
end;

function TW11JumpList.CreateLink(Task: TW11JumpTask): IUnknown;
var
  Link: IShellLinkW;
  Store: IPropertyStore;
  V: TPropVariant;
  W, Path: WideString;
begin
  Result := nil;
  if Failed(CoCreateInstance(CLSID_ShellLink, nil, CLSCTX_INPROC_SERVER, IShellLinkW, Link)) then Exit;
  if Task.Path <> '' then Path := W11Wide(Task.Path) else Path := W11Wide(ParamStr(0));
  Link.SetPath(PWideChar(Path));
  if not Supports(Link, IPropertyStore, Store) then Exit;
  if Task.Separator then
  begin
    FillChar(V, SizeOf(V), 0);
    V.vt := VT_BOOL;
    V.boolVal := True;
    Store.SetValue(PKEY_AppUserModel_IsDestListSeparator, V);
  end
  else
  begin
    W := W11Wide(Task.Arguments);
    Link.SetArguments(PWideChar(W));
    W := W11Wide(Task.Description);
    Link.SetDescription(PWideChar(W));
    if Task.IconFile <> '' then W := W11Wide(Task.IconFile) else W := Path;
    Link.SetIconLocation(PWideChar(W), Task.IconIndex);
    W := W11Wide(Task.Title);
    Store.SetValue(PKEY_Title, StringValue(W));
  end;
  Store.Commit;
  Result := Link;
end;

{ A collection of the links of Tasks (separators only when AllowSeparators); nil when none was made. }
function LinkCollection(JumpList: TW11JumpList; Tasks: TW11JumpTasks; AllowSeparators: Boolean): IObjectArray;
var
  C: IObjectCollection;
  I: Integer;
  Link: IUnknown;
  N: Integer;
begin
  Result := nil;
  if Failed(CoCreateInstance(CLSID_EnumerableObjectCollection, nil, CLSCTX_INPROC_SERVER, IObjectCollection,
    C)) then Exit;
  N := 0;
  for I := 0 to Tasks.Count - 1 do
    if AllowSeparators or not Tasks[I].Separator then
    begin
      Link := JumpList.CreateLink(Tasks[I]);
      if Link <> nil then
      begin
        C.AddObject(Link);
        Inc(N);
      end;
    end;
  if N > 0 then Result := C;
end;

function TW11JumpList.BuildList(const List: IUnknown): Boolean;
var
  L: ICustomDestinationList;
  A: IObjectArray;
  I: Integer;
  W: WideString;
begin
  Result := Supports(List, ICustomDestinationList, L);
  if not Result then Exit;
  { categories that fail (the user turned the lists off) are left out, the list goes on }
  for I := 0 to FCategories.Count - 1 do
  begin
    A := LinkCollection(Self, FCategories[I].Items, False);
    if A <> nil then
    begin
      W := W11Wide(FCategories[I].Title);
      L.AppendCategory(PWideChar(W), A);
    end;
  end;
  if FShowFrequent then L.AppendKnownCategory(KDC_FREQUENT);
  if FShowRecent then L.AppendKnownCategory(KDC_RECENT);
  A := LinkCollection(Self, FTasks, True);
  if A <> nil then
  begin
    FLastResult := L.AddUserTasks(A);
    Result := Succeeded(FLastResult);
  end;
end;

{ The destination list, with the AppUserModelID when one is set; nil before Windows 7. }
function DestinationList(const AppID: string; out Res: HRESULT): ICustomDestinationList;
var
  W: WideString;
begin
  CoInitialize(nil);
  Res := CoCreateInstance(CLSID_DestinationList, nil, CLSCTX_INPROC_SERVER, ICustomDestinationList, Result);
  if Failed(Res) then
  begin
    Result := nil;
    Exit;
  end;
  if AppID <> '' then
  begin
    W := W11Wide(AppID);
    Result.SetAppID(PWideChar(W));
  end;
end;

function TW11JumpList.Apply: Boolean;
var
  L: ICustomDestinationList;
  Slots: UINT;
  Removed: IObjectArray;
begin
  Result := False;
  if csDesigning in ComponentState then Exit;
  L := DestinationList(FAppUserModelID, FLastResult);
  if L = nil then Exit;
  FLastResult := L.BeginList(Slots, IObjectArray, Removed);
  if Failed(FLastResult) then Exit;
  if BuildList(L) then
  begin
    FLastResult := L.CommitList;
    Result := Succeeded(FLastResult);
  end
  else
    L.AbortList;
end;

procedure TW11JumpList.Clear;
var
  L: ICustomDestinationList;
  W: WideString;
begin
  L := DestinationList(FAppUserModelID, FLastResult);
  if L = nil then Exit;
  if FAppUserModelID <> '' then
  begin
    W := W11Wide(FAppUserModelID);
    FLastResult := L.DeleteList(PWideChar(W));
  end
  else
    FLastResult := L.DeleteList(nil);
end;

class procedure TW11JumpList.AddToRecent(const FileName: string);
var
  W: WideString;
begin
  W := W11Wide(FileName);
  SHAddToRecentDocs(SHARD_PATHW, PWideChar(W));
end;

{ ---- TW11TrayIcon ---- }

constructor TW11TrayIcon.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FIcon := TIcon.Create;
  FIcon.OnChange := IconChanged;
  if not (csDesigning in ComponentState) then
  begin
    FWnd := Classes.AllocateHWnd(WndProc);
    FEvents := TApplicationEvents.Create(Self);
    FEvents.OnMinimize := AppMinimize;
  end;
end;

destructor TW11TrayIcon.Destroy;
begin
  if FShown then
    Notify(NIM_DELETE, 0);
  if FWnd <> 0 then
    Classes.DeallocateHWnd(FWnd);
  FIcon.Free;
  inherited Destroy;
end;

function TW11TrayIcon.Active: Boolean;
begin
  Result := (FWnd <> 0) and not (csDesigning in ComponentState) and not (csLoading in ComponentState);
end;

procedure TW11TrayIcon.Loaded;
begin
  inherited Loaded;
  UpdateIcon;
end;

procedure TW11TrayIcon.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FPopupMenu) then
    FPopupMenu := nil;
end;

function TW11TrayIcon.IconHandle: HICON;
begin
  if not FIcon.Empty then
    Result := FIcon.Handle
  else
    Result := Application.Icon.Handle;
  if Result = 0 then
    Result := LoadIcon(0, IDI_APPLICATION);
end;

function TW11TrayIcon.Notify(Action: DWORD; Flags: UINT; const InfoTitle, Info: string;
  InfoFlags: DWORD): Boolean;
var
  D: TNotifyIconData4W;
  W: WideString;
begin
  FillChar(D, SizeOf(D), 0);
  D.cbSize := SizeOf(D);
  D.Wnd := FWnd;
  D.uID := 1;
  D.uFlags := Flags;
  D.uCallbackMessage := WM_W11TRAY;
  D.hIcon := IconHandle;
  W := W11Wide(FHint);
  if Length(W) > 127 then SetLength(W, 127);
  if W <> '' then Move(PWideChar(W)^, D.szTip, Length(W) * SizeOf(WideChar));
  if Flags and NIF_INFO <> 0 then
  begin
    W := W11Wide(Info);
    if Length(W) > 255 then SetLength(W, 255);
    if W <> '' then Move(PWideChar(W)^, D.szInfo, Length(W) * SizeOf(WideChar));
    W := W11Wide(InfoTitle);
    if Length(W) > 63 then SetLength(W, 63);
    if W <> '' then Move(PWideChar(W)^, D.szInfoTitle, Length(W) * SizeOf(WideChar));
    D.dwInfoFlags := InfoFlags;
  end;
  if Action = NIM_SETVERSION then
    D.uVersion := NOTIFYICON_VERSION_4;
  Result := Shell_NotifyIconW(Action, PNotifyIconDataW(@D));
  FLastResult := Result;
end;

procedure TW11TrayIcon.UpdateIcon;
const
  Flags = NIF_MESSAGE or NIF_ICON or NIF_TIP or NIF_SHOWTIP;
var
  Want: Boolean;
begin
  if not Active then Exit;
  { shown while Visible, and while the main form is hidden in it }
  Want := FVisible or FHidden;
  if Want and not FShown then
  begin
    FShown := Notify(NIM_ADD, Flags);
    if FShown then
      Notify(NIM_SETVERSION, 0);
  end
  else if Want then
    Notify(NIM_MODIFY, Flags)
  else if FShown then
  begin
    Notify(NIM_DELETE, 0);
    FShown := False;
  end;
end;

procedure TW11TrayIcon.SetIcon(Value: TIcon);
begin
  FIcon.Assign(Value);
end;

procedure TW11TrayIcon.IconChanged(Sender: TObject);
begin
  UpdateIcon;
end;

procedure TW11TrayIcon.SetHint(const Value: string);
begin
  FHint := Value;
  UpdateIcon;
end;

procedure TW11TrayIcon.SetVisible(Value: Boolean);
begin
  FVisible := Value;
  UpdateIcon;
end;

procedure TW11TrayIcon.SetPopupMenu(Value: TPopupMenu);
begin
  FPopupMenu := Value;
  if Value <> nil then Value.FreeNotification(Self);
end;

procedure TW11TrayIcon.ShowBalloon(const Title, Text: string; Severity: TW11InfoSeverity);
const
  Flags: array[TW11InfoSeverity] of DWORD = (NIIF_INFO, NIIF_INFO, NIIF_WARNING, NIIF_ERROR);
begin
  if not Active then Exit;
  if not FShown then
  begin
    { a balloon needs the icon: shown for it }
    FVisible := True;
    UpdateIcon;
  end;
  Notify(NIM_MODIFY, NIF_INFO, Title, Text, Flags[Severity]);
end;

procedure TW11TrayIcon.AppMinimize(Sender: TObject);
begin
  if not FMinimizeToTray or (Application.MainForm = nil) then Exit;
  { the main form goes into the icon: no taskbar button while it is there }
  FHidden := True;
  UpdateIcon;
  if MainFormOnTaskbar then
    ShowWindow(Application.MainForm.Handle, SW_HIDE)
  else
    ShowWindow(Application.Handle, SW_HIDE);
end;

procedure TW11TrayIcon.RestoreMainForm;
begin
  if Application.MainForm = nil then Exit;
  if not MainFormOnTaskbar then
    ShowWindow(Application.Handle, SW_SHOW);
  Application.Restore;
  if MainFormOnTaskbar and not IsWindowVisible(Application.MainForm.Handle) then
    ShowWindow(Application.MainForm.Handle, SW_RESTORE);
  SetForegroundWindow(Application.MainForm.Handle);
  FHidden := False;
  UpdateIcon;
end;

procedure TW11TrayIcon.DoClick;
begin
  if FHidden then
    RestoreMainForm;
  if Assigned(FOnClick) then
    FOnClick(Self);
end;

procedure TW11TrayIcon.DoDblClick;
begin
  if Assigned(FOnDblClick) then
    FOnDblClick(Self);
end;

procedure TW11TrayIcon.DoContextMenu(X, Y: Integer);
var
  OnIcon: TW11MenuIconEvent;
begin
  if FPopupMenu = nil then Exit;
  { the menu closes on a click elsewhere only while the program is in front }
  SetForegroundWindow(FWnd);
  if FPopupMenu is TW11PopupMenu then
    OnIcon := TW11PopupMenu(FPopupMenu).OnGetIcon
  else
    OnIcon := nil;
  FPopupMenu.PopupComponent := Self;
  W11ShowMenu(FPopupMenu.Items, Rect(X, Y, X, Y), Application.MainForm, True, FPopupMenu.Images, OnIcon);
  PostMessage(FWnd, WM_NULL, 0, 0);
end;

procedure TW11TrayIcon.WndProc(var Msg: TMessage);
begin
  if Msg.Msg = WM_W11TRAY then
  begin
    { NOTIFYICON_VERSION_4: the event in the low word, the point in WParam }
    case LoWord(Msg.LParam) of
      NIN_SELECT, NIN_KEYSELECT: DoClick;
      WM_LBUTTONDBLCLK: DoDblClick;
      WM_CONTEXTMENU: DoContextMenu(SmallInt(LoWord(Msg.WParam)), SmallInt(HiWord(Msg.WParam)));
      NIN_BALLOONUSERCLICK:
        if Assigned(FOnBalloonClick) then FOnBalloonClick(Self);
      NIN_BALLOONHIDE, NIN_BALLOONTIMEOUT:
        if Assigned(FOnBalloonClosed) then FOnBalloonClosed(Self);
    end;
    Msg.Result := 0;
  end
  else if (TaskbarCreated <> 0) and (Msg.Msg = TaskbarCreated) then
  begin
    { Explorer started again: the icon is added anew }
    FShown := False;
    UpdateIcon;
    Msg.Result := 0;
  end
  else
    Msg.Result := DefWindowProc(FWnd, Msg.Msg, Msg.WParam, Msg.LParam);
end;

{ ---- TW11DropArea ---- }

var
  { OLE is started once for the drop targets and left to the end of the process: the program's other
    OLE users on this thread share it }
  OleStarted: Boolean;

type
  { The drop area's OLE drop target: it reads the files of a drag (CF_HDROP)
    and asks the area whether it takes them. The area clears FArea when it
    goes; the drop target may live on in OLE until the window is revoked. }
  TW11DropTarget = class(TInterfacedObject, IDropTarget)
  private
    FArea: TW11DropArea;
    FAccept: Boolean;
    function Effect: Longint;
  public
    constructor Create(AArea: TW11DropArea);
    function DragEnter(const dataObj: IDataObject; grfKeyState: Longint; pt: TPoint;
      var dwEffect: Longint): HResult; stdcall;
    function DragOver(grfKeyState: Longint; pt: TPoint; var dwEffect: Longint): HResult; stdcall;
    function DragLeave: HResult; stdcall;
    function Drop(const dataObj: IDataObject; grfKeyState: Longint; pt: TPoint;
      var dwEffect: Longint): HResult; stdcall;
  end;

{ The files of a drag's data (CF_HDROP) into Names, in the program's code page;
  False when the data holds no files. }
function ReadDroppedFiles(const Data: IDataObject; Names: TStrings): Boolean;
var
  Fmt: TFormatEtc;
  Medium: TStgMedium;
  Drop: HDROP;
  I, Count, Len: Integer;
  W: WideString;
begin
  Result := False;
  Names.Clear;
  if Data = nil then Exit;
  Fmt.cfFormat := CF_HDROP;
  Fmt.ptd := nil;
  Fmt.dwAspect := DVASPECT_CONTENT;
  Fmt.lindex := -1;
  Fmt.tymed := TYMED_HGLOBAL;
  if Data.GetData(Fmt, Medium) <> S_OK then Exit;
  try
    Drop := HDROP(Medium.hGlobal);
    Count := DragQueryFileW(Drop, $FFFFFFFF, nil, 0);
    for I := 0 to Count - 1 do
    begin
      Len := DragQueryFileW(Drop, I, nil, 0);
      if Len = 0 then Continue;
      SetLength(W, Len);
      DragQueryFileW(Drop, I, PWideChar(W), Len + 1);
      Names.Add(W11Str(W));
    end;
    Result := Names.Count > 0;
  finally
    ReleaseStgMedium(Medium);
  end;
end;

constructor TW11DropTarget.Create(AArea: TW11DropArea);
begin
  inherited Create;
  FArea := AArea;
end;

function TW11DropTarget.Effect: Longint;
begin
  if FAccept and (FArea <> nil) then Result := DROPEFFECT_COPY else Result := DROPEFFECT_NONE;
end;

function TW11DropTarget.DragEnter(const dataObj: IDataObject; grfKeyState: Longint; pt: TPoint;
  var dwEffect: Longint): HResult;
var
  Names: TStringList;
begin
  Names := TStringList.Create;
  try
    FAccept := (FArea <> nil) and FArea.Enabled and ReadDroppedFiles(dataObj, Names) and
      FArea.TakeFiles(Names);
  finally
    Names.Free;
  end;
  if FArea <> nil then
    FArea.SetFilesOver(FAccept);
  dwEffect := Effect;
  Result := S_OK;
end;

function TW11DropTarget.DragOver(grfKeyState: Longint; pt: TPoint; var dwEffect: Longint): HResult;
begin
  dwEffect := Effect;
  Result := S_OK;
end;

function TW11DropTarget.DragLeave: HResult;
begin
  if FArea <> nil then
    FArea.SetFilesOver(False);
  Result := S_OK;
end;

function TW11DropTarget.Drop(const dataObj: IDataObject; grfKeyState: Longint; pt: TPoint;
  var dwEffect: Longint): HResult;
var
  Names: TStringList;
begin
  dwEffect := DROPEFFECT_NONE;
  Result := S_OK;
  if FArea = nil then Exit;
  FArea.SetFilesOver(False);
  Names := TStringList.Create;
  try
    if FAccept and ReadDroppedFiles(dataObj, Names) and FArea.TakeFiles(Names) then
    begin
      dwEffect := DROPEFFECT_COPY;
      FArea.FilesDropped(Names);
    end;
  finally
    Names.Free;
  end;
end;

constructor TW11DropArea.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle - [csSetCaption, csAcceptsControls];
  TabStop := True;
  FIcon := icoUpload;
  FShowBrowse := True;
  FMultiple := True;
  FBrowseCaption := 'Browse files';
  Caption := 'Drag files here';
  Width := 320;
  Height := 180;
end;

destructor TW11DropArea.Destroy;
begin
  { revoked here, as DestroyWnd is not reached once FTarget is gone; the target may outlive the
    area inside OLE, so it forgets the area }
  if (FTarget <> nil) and HandleAllocated then
    RevokeDragDrop(Handle);
  if FTargetObject <> nil then
    TW11DropTarget(FTargetObject).FArea := nil;
  FTarget := nil;
  inherited Destroy;
end;

procedure TW11DropArea.CreateWnd;
var
  T: TW11DropTarget;
begin
  inherited CreateWnd;
  if csDesigning in ComponentState then Exit;
  if not OleStarted then
    OleStarted := Succeeded(OleInitialize(nil));
  if FTarget = nil then
  begin
    T := TW11DropTarget.Create(Self);
    FTargetObject := T;
    FTarget := T as IDropTarget;
  end;
  RegisterDragDrop(Handle, FTarget as IDropTarget);
end;

procedure TW11DropArea.DestroyWnd;
begin
  if FTarget <> nil then
    RevokeDragDrop(Handle);
  inherited DestroyWnd;
end;

procedure TW11DropArea.SetDescription(const Value: string);
begin
  FDescription := Value;
  Invalidate;
end;

procedure TW11DropArea.SetIcon(Value: TW11Icon);
begin
  FIcon := Value;
  Invalidate;
end;

procedure TW11DropArea.SetBrowseCaption(const Value: string);
begin
  FBrowseCaption := Value;
  Invalidate;
end;

procedure TW11DropArea.SetShowBrowse(Value: Boolean);
begin
  FShowBrowse := Value;
  Invalidate;
end;

procedure TW11DropArea.SetFilesOver(Value: Boolean);
begin
  if Value = FDragOver then Exit;
  FDragOver := Value;
  Invalidate;
end;

function TW11DropArea.CornerRadius: Single;
begin
  Result := ScaleF(8);
end;

function TW11DropArea.FileMatches(const Name: string): Boolean;
var
  Masks, Mask: string;
  I: Integer;
begin
  Masks := Trim(FFilter);
  Result := Masks = '';
  while not Result and (Masks <> '') do
  begin
    I := Pos(';', Masks);
    if I = 0 then I := Length(Masks) + 1;
    Mask := Trim(Copy(Masks, 1, I - 1));
    Delete(Masks, 1, I);
    Result := (Mask <> '') and MatchesMask(ExtractFileName(Name), Mask);
  end;
end;

function TW11DropArea.TakeFiles(Names: TStrings): Boolean;
var
  I: Integer;
begin
  for I := Names.Count - 1 downto 0 do
    if not FileMatches(Names[I]) then
      Names.Delete(I);
  if not FMultiple then
    while Names.Count > 1 do
      Names.Delete(Names.Count - 1);
  Result := Names.Count > 0;
end;

procedure TW11DropArea.FilesDropped(Files: TStrings);
begin
  if Assigned(FOnFilesDropped) then
    FOnFilesDropped(Self, Files);
end;

procedure TW11DropArea.Browse;
var
  D: TOpenDialog;
begin
  D := TOpenDialog.Create(nil);
  try
    D.Options := [ofFileMustExist, ofPathMustExist, ofEnableSizing];
    if FMultiple then
      D.Options := D.Options + [ofAllowMultiSelect];
    if Trim(FFilter) <> '' then
      D.Filter := Trim(FFilter) + '|' + Trim(FFilter);
    if D.Execute and TakeFiles(D.Files) then
      FilesDropped(D.Files);
  finally
    D.Free;
  end;
end;

function TW11DropArea.BrowsePart: Integer;
begin
  Result := MakePart(-1, 1);
end;

procedure TW11DropArea.LayoutParts(var Parts: TW11DropAreaParts);
var
  IconH, CapH, DescH, BtnH, BtnW, Total, Y, CX: Integer;
  S: TSize;
begin
  IconH := Scale(32);
  CapH := W11TextExtent(CaptionW + 'Ag', TextFont(txBodyStrong)).cy;
  if FDescription <> '' then
    DescH := W11TextExtent(W11Wide(FDescription) + 'Ag', TextFont(txCaption)).cy
  else
    DescH := 0;
  if FShowBrowse then
  begin
    S := W11TextExtent(W11Wide(FBrowseCaption), TextFont(txBody));
    BtnW := S.cx + Scale(24);
    if BtnW < Scale(96) then BtnW := Scale(96);
    BtnH := Scale(32);
  end
  else
  begin
    BtnW := 0;
    BtnH := 0;
  end;
  Total := IconH + Scale(8) + CapH;
  if DescH > 0 then Inc(Total, Scale(2) + DescH);
  if BtnH > 0 then Inc(Total, Scale(16) + BtnH);
  Y := (ClientHeight - Total) div 2;
  CX := ClientWidth div 2;
  Parts.Icon := Rect(0, Y, ClientWidth, Y + IconH);
  Inc(Y, IconH + Scale(8));
  Parts.Caption := Rect(Scale(12), Y, ClientWidth - Scale(12), Y + CapH);
  Inc(Y, CapH);
  if DescH > 0 then
  begin
    Inc(Y, Scale(2));
    Parts.Description := Rect(Scale(12), Y, ClientWidth - Scale(12), Y + DescH);
    Inc(Y, DescH);
  end
  else
    Parts.Description := Rect(0, 0, 0, 0);
  if BtnH > 0 then
  begin
    Inc(Y, Scale(16));
    Parts.Browse := Rect(CX - BtnW div 2, Y, CX - BtnW div 2 + BtnW, Y + BtnH);
  end
  else
    Parts.Browse := Rect(0, 0, 0, 0);
end;

function TW11DropArea.PartAt(X, Y: Integer): Integer;
var
  Parts: TW11DropAreaParts;
begin
  LayoutParts(Parts);
  if PtInRect(Parts.Browse, Point(X, Y)) then
    Result := BrowsePart
  else
    Result := inherited PartAt(X, Y);
end;

procedure TW11DropArea.PartClick(Part: Integer);
begin
  if Part = BrowsePart then
    Browse
  else
    inherited PartClick(Part);
end;

procedure TW11DropArea.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if (Key in [VK_SPACE, VK_RETURN]) and (Shift = []) then
  begin
    Key := 0;
    Browse;
    Exit;
  end;
  inherited KeyDown(Key, Shift);
end;

procedure TW11DropArea.PaintFrame(P: TW11Painter);
var
  Pal: PW11Palette;
  Fill, Stroke: TW11Color;
  W: Single;
begin
  Pal := Palette;
  W := ScaleF(1);
  if not Enabled then
  begin
    Fill := 0;
    Stroke := Pal.ControlStrongStrokeDisabled;
  end
  else if FDragOver then
  begin
    Fill := ArgbFade(Pal.Accent, $1A);
    Stroke := Pal.Accent;
    W := ScaleF(2);
  end
  else if BodyState in [wsHover, wsPressed] then
  begin
    Fill := Pal.SubtleFillSecondary;
    Stroke := Pal.ControlStrongStroke;
  end
  else
  begin
    Fill := Pal.SubtleFillTertiary;
    Stroke := Pal.ControlStrongStroke;
  end;
  P.FillRoundRect(ClientRect, CornerRadius, Fill);
  P.StrokeDashedRoundRect(ClientRect, CornerRadius, W, ScaleF(6), ScaleF(4), Stroke);
end;

procedure TW11DropArea.PaintParts(P: TW11Painter; const Parts: TW11DropAreaParts);
var
  Pal: PW11Palette;
  IconColor, TextColor, SubColor: TW11Color;
  C: TW11FrameColors;
begin
  Pal := Palette;
  if not Enabled then
  begin
    IconColor := Pal.TextDisabled;
    TextColor := Pal.TextDisabled;
    SubColor := Pal.TextDisabled;
  end
  else
  begin
    if FDragOver then IconColor := Pal.AccentText else IconColor := Pal.TextSecondary;
    TextColor := Pal.TextPrimary;
    SubColor := Pal.TextSecondary;
  end;
  if FIcon <> icoNone then
    P.Glyph(FIcon, Parts.Icon, Scale(32), IconColor);
  P.Text(CaptionW, Parts.Caption, TextFont(txBodyStrong), TextColor, whCenter, wvCenter, [wtEllipsis]);
  if not IsRectEmpty(Parts.Description) then
    P.Text(W11Wide(FDescription), Parts.Description, TextFont(txCaption), SubColor, whCenter, wvCenter,
      [wtEllipsis]);
  if not IsRectEmpty(Parts.Browse) then
  begin
    C := W11ButtonColors(Pal^, bkStandard, PartState(BrowsePart));
    W11DrawFrame(P, Parts.Browse, ScaleF(4), C);
    P.Text(W11Wide(FBrowseCaption), Parts.Browse, TextFont(txBody), C.Text, whCenter, wvCenter, [wtEllipsis]);
  end;
end;

procedure TW11DropArea.PaintContent(P: TW11Painter);
var
  Parts: TW11DropAreaParts;
begin
  PaintFrame(P);
  LayoutParts(Parts);
  PaintParts(P, Parts);
end;
initialization
  TaskbarButtonCreated := RegisterWindowMessage('TaskbarButtonCreated');
  TaskbarCreated := RegisterWindowMessage('TaskbarCreated');
finalization
  HubDone := True;
  FreeAndNil(Hub);
end.
