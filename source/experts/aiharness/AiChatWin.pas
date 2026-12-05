{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit AiChatWin;

{ The harness's window: a dockable tool window of the IDE (DockForm.TDockableForm, registered
  with designide's desktop as the OTA demo's window is), laid out as a view of D6 Studio (AiUI):
  on the view's ground a tool bar - New Chat, Stop, Continue (after an error, a stop or the
  tool-round limit), Copy, Settings - in its own images (AiIcons.bmp:
  IntelliJ's), and at the row's right end the provider
  box (a drop-down list of the registered backends, each with its model: the next turn goes to the
  one chosen, with the whole conversation, and the transcript says so; not while the assistant
  works); the conversation and the input box - both in the code editor's font and size; Enter sends
  (aSend), Ctrl+Enter or Shift+Enter starts a new line -, each in a flat frame; the rest in the UI font.
  Esc in the window stops the assistant while it works, as Stop. The effort of the next turn (the
  provider's setting), the chat's tokens, its estimated cost and how full the model's context window is
  go into the status line of D6 Studio's view (SdOtaViews' ExpertStatusMessage), or, in an IDE
  without one, into the window's own status line with a meter; at 80% the transcript says so once
  (until it is less full again). The conversation's events are written into the transcript as
  they stream in, in formats: the turns' headings, the answer's Markdown (AiMarkdown), the
  reasoning, the tool calls and their outcome, notes and errors. The files they name are links that open the file
  in the IDE, at the line they give: the file a tool call works on, the places a tool's result lists (a line of them
  under its outcome) and the files the answer names that are there (AiMarkdown's NextTextPlace). Changes the assistant asks for
  are approved in TAiApproveDialog. Every chat is saved after each turn (AiChats); Chats lists the
  saved ones and reopens one - its transcript drawn again from its conversation, which goes on
  where it was. Changes reviews the files the assistant changed (TAiChangesDialog) and puts them
  back as they were before a message: their editor buffers given the old text (an edit the IDE can
  undo), a file it made deleted, a file deleted made again; the assistant is told with the next
  message.
  The input box completes slash commands (AiCommands) and files named with @ (AiCompletion); a message
  that begins with a command sends its prompt, and every file it names with @ goes with it, read as
  read_file reads it. Ask mode (the tool bar's eye) lets the assistant only read and plan - its other
  calls are not run (TAiSession.ReadOnly) - and Go Ahead leaves it with a message to carry the plan out.
  Fix Compile Errors sends the command fix-errors, as the Messages view's menu does (AiWizard).
  A picture pasted into the input box (Ctrl+V, Shift+Insert) or a picture file dropped on it goes with the
  next message (AiImages); another file dropped on it is named with @. Edit and Resend (the transcript's
  menu) goes on from before one of your messages in a new chat, the message in the input box to change,
  and Fork Chat in a copy of the whole chat; the chat of before stays in Chats. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls, ComCtrls,
  ToolWin, ImgList, Menus, ActnList, Contnrs, DockForm, AiCore, AiAgent, AiUI, AiMarkdown, AiChats, AiCompletion,
  AiImages;

const
  ChatWindowSection = 'AiHarnessChat';

type
  { the formats of the transcript }
  TChatKind = (ckYou, ckAssistant, ckBody, ckBold, ckInline, ckBlock, ckHeading, ckReasoning,
    ckTool, ckToolName, ckResult, ckOkMark, ckFailMark, ckFailed, ckNote, ckError, ckPlaces);

  TAiChatWindow = class(TDockableForm)
    TopBar: TPanel;
    Body: TPanel;
    MainBar: TToolBar;
    NewChatButton: TToolButton;
    ChatsButton: TToolButton;
    Sep1: TToolButton;
    StopButton: TToolButton;
    ContinueButton: TToolButton;
    Sep2: TToolButton;
    AskModeButton: TToolButton;
    GoAheadButton: TToolButton;
    FixErrorsButton: TToolButton;
    Sep3: TToolButton;
    ChangesButton: TToolButton;
    CopyButton: TToolButton;
    SettingsButton: TToolButton;
    ProviderLabel: TLabel;
    Splitter: TSplitter;
    InputPanel: TPanel;
    Input: TMemo;
    StatusPanel: TPanel;
    StatusLabel: TLabel;
    ContextMeter: TPaintBox;
    Actions: TActionList;
    aSend: TAction;
    aStop: TAction;
    aContinue: TAction;
    aNewChat: TAction;
    aSettings: TAction;
    aCopy: TAction;
    aSelectAll: TAction;
    aChats: TAction;
    aChanges: TAction;
    aDeleteChat: TAction;
    aChatsFolder: TAction;
    aFixErrors: TAction;
    aAskMode: TAction;
    aGoAhead: TAction;
    aForkChat: TAction;
    Icons: TImageList;
    IconsDisabled: TImageList;
    ProviderMenu: TPopupMenu;
    TranscriptMenu: TPopupMenu;
    miCopy: TMenuItem;
    miSelectAll: TMenuItem;
    miSep1: TMenuItem;
    miNewChat: TMenuItem;
    miChanges: TMenuItem;
    miSep2: TMenuItem;
    miAskMode: TMenuItem;
    miGoAhead: TMenuItem;
    miFixErrors: TMenuItem;
    miSep3: TMenuItem;
    miEditResend: TMenuItem;
    miForkChat: TMenuItem;
    ChatsMenu: TPopupMenu;
    procedure aSendExecute(Sender: TObject);
    procedure aSendUpdate(Sender: TObject);
    procedure aStopExecute(Sender: TObject);
    procedure aStopUpdate(Sender: TObject);
    procedure aContinueExecute(Sender: TObject);
    procedure aContinueUpdate(Sender: TObject);
    procedure aNewChatExecute(Sender: TObject);
    procedure aNewChatUpdate(Sender: TObject);
    procedure aSettingsExecute(Sender: TObject);
    procedure aCopyExecute(Sender: TObject);
    procedure aCopyUpdate(Sender: TObject);
    procedure aSelectAllExecute(Sender: TObject);
    procedure aChatsExecute(Sender: TObject);
    procedure aChatsUpdate(Sender: TObject);
    procedure aChangesExecute(Sender: TObject);
    procedure aChangesUpdate(Sender: TObject);
    procedure aDeleteChatExecute(Sender: TObject);
    procedure aDeleteChatUpdate(Sender: TObject);
    procedure aChatsFolderExecute(Sender: TObject);
    procedure aFixErrorsExecute(Sender: TObject);
    procedure aFixErrorsUpdate(Sender: TObject);
    procedure aAskModeExecute(Sender: TObject);
    procedure aAskModeUpdate(Sender: TObject);
    procedure aGoAheadExecute(Sender: TObject);
    procedure aGoAheadUpdate(Sender: TObject);
    procedure aForkChatExecute(Sender: TObject);
    procedure aForkChatUpdate(Sender: TObject);
    procedure TranscriptMenuPopup(Sender: TObject);
    procedure InputChange(Sender: TObject);
    procedure InputClick(Sender: TObject);
    procedure InputKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure InputKeyPress(Sender: TObject; var Key: Char);
    procedure ContextMeterPaint(Sender: TObject);
    procedure TopBarResize(Sender: TObject);
    procedure ProviderLabelClick(Sender: TObject);
    procedure ProviderLabelMouseEnter(Sender: TObject);
    procedure ProviderLabelMouseLeave(Sender: TObject);
    procedure ChatKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  private
    FProviderText: string;        // the provider label's whole text and its hint
    FProviderHint: string;
    FTranscript: TKitRichView;
    FMarkdown: TAiMarkdown;
    FSession: TAiSession;
    FApprover: TAiApprover;
    FAtLineStart: Boolean;
    FEatReturn: Boolean;
    FWorking: Boolean;
    FContextWarned: Boolean;
    FContextPercent: Integer;     // -1: not known
    FInstructionFiles: string;    // the project's instruction files the chat was last told of, a line each
    FChatFile: string;            // where the chat is saved ('' until its first turn ends)
    FChatHeader: TAiChatHeader;   // its title, project and start
    FChatList: TObjectList;       // the saved chats the Chats menu lists (TAiChatInfo)
    FSaveFailed: Boolean;         // the transcript said once that the chat could not be saved
    FCompletion: TAiCompletionList;  // the input box's list of commands and files
    FCommands: TObjectList;       // the slash commands (TAiCommand), read when a list or a message needs them
    FAskMode: Boolean;            // the next messages in Ask mode
    FCostRaises: Integer;         // how often Continue let the chat go past its cost limit
    FPictures: TAiMessage;        // the pictures that go with the next message (its abImage blocks)
    FAnswerLine: WideString;      // the answer's line the Markdown has put so far, whose files are not linked yet
    FAnswerStart: Integer;        // ... where it begins in the transcript
    procedure AddPicture(const Image: TAiImage);
    procedure FreePictures;
    function PastePicture: Boolean;
    procedure DropFiles(Drop: THandle);
    procedure EditItemClick(Sender: TObject);
    procedure GoOnFrom(Index: Integer);
    procedure FillCompletion(Trigger: Char; const Word: string; Values, Shown: TStrings);
    procedure ReadCommands;
    function CommandContext(const Utf8: string): string;
    function MentionContext(const Text: string): string;
    procedure SetAskMode(Value: Boolean);
    procedure InitLook;
    procedure UpdateInstructions;
    procedure LayoutProviderLabel;
    procedure InitIcons;
    procedure FillProviders;
    function CurrentProvider: TAiProvider;
    function ProviderItem(P: TAiProvider): TMenuItem;
    procedure ProviderItemClick(Sender: TObject);
    procedure ProviderChanged;
    procedure TakeSelectedProvider;
    function ReadyToSend: Boolean;
    procedure ProvidersReloaded(Sender: TObject);
    procedure EditProviderList;
    function EscapeStops: Boolean;
    procedure ShowStatus(const S: string);
    procedure CMShowingChanged(var Message: TMessage); message CM_SHOWINGCHANGED;
    procedure CheckContext;
    procedure NeedSession;
    procedure SessionEvent(Sender: TObject; Event: TAiEvent);
    procedure MarkdownRun(const Text: WideString; Style: TAiMdStyle);
    procedure Put(const Text: WideString; Kind: TChatKind);
    procedure PutLine(const Text: WideString; Kind: TChatKind);
    procedure PutUtf8Line(const Utf8: string; Kind: TChatKind);
    procedure PutToolCall(const Name, Detail: string; const FileName: WideString; const Target: string);
    procedure PutToolResult(const Text: string; IsError: Boolean; const Output: string);
    procedure PutResultPlaces(const Output: string);
    procedure LinkPlaces(Start: Integer; const S: WideString);
    procedure LinkAnswerLine;
    procedure TranscriptLinkClick(Sender: TObject; const Target: string);
    procedure EnsureLineStart;
    procedure UpdateInfo;
    procedure ClearChat;
    procedure SaveCurrentChat;
    procedure ChatItemClick(Sender: TObject);
    procedure RenderConversation;
    function UndoChange(C: TAiCheckpoint; out Problem: string): Boolean;
    function RevertChanges(FromTurn: Integer; const FileName: string; Change: TAiCheckpoint): Boolean;
  protected
    procedure CreateWnd; override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { sends Text (an IDE string) as the user's message; False when it was not sent }
    function SendText(const Text: string): Boolean;
    { the slash command Name (without the slash) sent as a message, as if typed }
    function RunCommand(const Name: string): Boolean;
    { the saved chat FileName in place of the one shown, as Chats opens it; not while the assistant works }
    procedure OpenChat(const FileName: string);
    property Session: TAiSession read FSession;
    property Transcript: TKitRichView read FTranscript;
  end;

var
  AiChatWindow: TAiChatWindow;

{ the window's class and variable told to the IDE's desktop }
procedure RegisterChatWindow;
{ the window freed, its variable no longer known to the desktop }
procedure UnregisterChatWindow;
procedure ShowChatWindow;
{ the window shown and the slash command Name (without the slash) sent: the IDE's menus' commands }
procedure RunChatCommand(const Name: string);
{ the window's image added to the IDE's image list (KitIdeImage), for View | AI Assistant's action:
  its index there, -1 without it }
function ChatWindowImage: Integer;
{ FileName put back as it was before the changes C begins (C.Before, C.Existed): an existing file's
  editor buffer given its text then (the IDE can undo it), a file deleted since made again, a file
  the assistant made taken out of the open projects, closed and deleted to the Recycle Bin; False
  with Problem when it could not be done }
function PutBackFile(const FileName: string; C: TAiCheckpoint; out Problem: string): Boolean;

implementation

{$R *.dfm}

uses
  ShellAPI, ToolsAPI, DeskUtil, AiText, AiHost, AiCatalog, AiIde, AiPrompt, AiApproveDlg, AiSettingsDlg,
  AiChangesDlg, AiProjectTools, AiCommands, AiJson, Clipbrd;

const
  { the window's images: IntelliJ's, the cells of the resource AiIconsResource (AiIcons.bmp,
    linked by AiHarness.dpk through AiIcons.rc), in the order of the constants ai... below }
  AiIconsResource = 'AIICONS';
  aiNewChat = 0;
  aiStop = 1;
  aiContinue = 2;
  aiSettings = 3;
  aiSend = 4;
  aiCopy = 5;
  aiSelectAll = 6;
  aiChatList = 7;                 // aiChats: Delphi 6 refuses a name a used unit has (AiChats)
  aiChanges = 8;
  aiAssistant = 9;                // View | AI Assistant, in the IDE's image list (ChatWindowImage)
  aiFixErrors = 10;
  aiAskMode = 11;
  aiGoAhead = 12;

  { the commands' images (AiIcons.bmp's cells), in the order of the actions' ImageIndex in the .dfm }
  IconCells: array[0..11] of Integer = (aiNewChat, aiStop, aiContinue, aiSettings, aiSend, aiCopy,
    aiSelectAll, aiChatList, aiChanges, aiFixErrors, aiAskMode, aiGoAhead);

  { the files the @ list offers at most }
  MaxMentionChoices = 40;
  { the user's messages Edit and Resend lists at most }
  MaxEditListed = 20;

  { what a message in Ask mode tells the model }
  AskModeNote = '<mode>Ask mode: the user wants answers, explanations and plans now, not changes. Only the ' +
    'tools that read run; do not call the others. When a change is wanted, describe it or lay out a plan; the ' +
    'user leaves Ask mode (Go Ahead) to let you carry it out.</mode>';

  { the most chats the Chats menu lists }
  MaxChatsListed = 30;
  { the places of a tool's result shown as links under it at most, the names looked for at most to find them, the
    result's lines read at most }
  MaxPlacesShown = 10;
  MaxPlacesTried = 50;
  MaxPlaceLines = 5000;

  MarkOk = WideChar($2713);       // check mark
  MarkFail = WideChar($2715);     // multiplication x
  MarkTool = WideChar($203A);     // single right-pointing angle quotation mark

type
  TChatApprover = class(TAiApprover)
  private
    FWindow: TAiChatWindow;
  public
    function Approve(Tool: TAiTool; Change: TAiChangePreview; Kind: TAiApprovalKind;
      out Reason: string): TAiApproval; override;
  end;

  { OnKeyDown of the transcript, which TKitRichView does not publish }
  TWinControlAccess = class(TWinControl);

  { files dropped on the input box: the window takes them (a window made again takes drops again) }
  TInputDropHook = class(TKitWindowHook)
  private
    FWindow: TAiChatWindow;
  protected
    procedure Hook(var Message: TMessage); override;
  public
    constructor Create(AControl: TWinControl);
  end;

constructor TInputDropHook.Create(AControl: TWinControl);
begin
  inherited Create(AControl);
  if AControl.HandleAllocated then DragAcceptFiles(AControl.Handle, True);
end;

procedure TInputDropHook.Hook(var Message: TMessage);
begin
  if (Message.Msg = WM_DROPFILES) and (FWindow <> nil) then
  begin
    FWindow.DropFiles(THandle(Message.WParam));
    Message.Result := 0;
    Exit;
  end;
  CallOld(Message);
  if Message.Msg = WM_CREATE then DragAcceptFiles(Control.Handle, True);
end;
{ the answer, and in the transcript what Allow all allows from now on }
function TChatApprover.Approve(Tool: TAiTool; Change: TAiChangePreview; Kind: TAiApprovalKind;
  out Reason: string): TAiApproval;
begin
  Result := TAiApproveDialog.Execute(Tool, Change, Kind, Reason);
  if (Result = aaAllowAll) and (FWindow <> nil) then
    FWindow.PutLine('All ' + ApprovalKindText(Kind) + ' are allowed without asking for the rest of this chat.',
      ckNote);
end;

procedure RegisterChatWindow;
begin
  RegisterDesktopFormClass(TAiChatWindow, ChatWindowSection, ChatWindowSection);
  if Assigned(RegisterFieldAddress) then RegisterFieldAddress(ChatWindowSection, @AiChatWindow);
end;

procedure UnregisterChatWindow;
begin
  { TDesktopForm.FormDestroy sets AiChatWindow to nil through DeskUtil.GetFieldAddress }
  AiChatWindow.Free;
  if Assigned(UnregisterFieldAddress) then UnregisterFieldAddress(@AiChatWindow);
  AiChatWindow := nil;
end;

procedure ShowChatWindow;
begin
  if AiChatWindow = nil then AiChatWindow := TAiChatWindow.Create(nil);
  FocusWindow(AiChatWindow);
  if AiChatWindow.Input.CanFocus then AiChatWindow.Input.SetFocus;
end;

procedure RunChatCommand(const Name: string);
begin
  ShowChatWindow;
  AiChatWindow.RunCommand(Name);
end;

function ChatWindowImage: Integer;
begin
  Result := KitIdeImage(AiIconsResource, aiAssistant, 'D7Studio.AiHarness.Assistant');
end;

{ UTF-8 as the transcript's text: UTF-16 with #13 line ends (Rich Edit's paragraphs) }
function Wide(const Utf8: string): WideString;
begin
  Result := Utf8ToWide(NormalizeNewLines(Utf8, #13));
end;

function FirstLine(const S: WideString; MaxLen: Integer): WideString;
var
  P: Integer;
begin
  Result := S;
  P := Pos(WideString(#13), Result);
  if P > 0 then Result := TrimRight(Copy(Result, 1, P - 1)) + ' ...';
  if Length(Result) > MaxLen then Result := Copy(Result, 1, MaxLen) + '...';
end;

function Thousands(N: Int64): string;
begin
  Result := FormatFloat('#,##0', N);
end;

{ how full the model's context window is, in percent (the window known) }
function ContextPercent(S: TAiSession): Int64;
begin
  Result := S.ContextTokens * 100 div S.ContextWindow;
end;

function KindFormat(Kind: TChatKind): TKitTextFormat;
const
  Body = 12;         // the turns' text, in from their heading
  Nested = 26;       // code blocks, a tool's outcome
var
  Shade: TColor;
begin
  { the whole transcript in the code editor's font and size, as the input box: Mono text follows the
    editor's font when it changes }
  Result := KitFormat(clDefault);
  Result.Mono := True;
  Result.Indent := Body;
  Shade := KitBlend(clWindowText, clWindow, 6);
  case Kind of
    ckYou, ckAssistant:
      begin
        Result.Bold := True;
        Result.Indent := 0;
        Result.SpaceBefore := 14;
        if Kind = ckAssistant then Result.Color := KitAccent;
      end;
    ckBold: Result.Bold := True;
    ckInline: Result.Back := Shade;
    ckBlock:
      begin
        Result.Back := Shade;
        Result.Indent := Nested;
      end;
    ckHeading:
      begin
        Result.Bold := True;
        Result.SizeDelta := 1;
        Result.SpaceBefore := 6;
      end;
    ckReasoning:
      begin
        Result.Italic := True;
        Result.Color := clGrayText;
      end;
    ckTool: Result.Color := clGrayText;
    ckToolName: Result.Color := clGrayText;
    ckResult:
      begin
        Result.Color := clGrayText;
        Result.Indent := Nested;
      end;
    ckOkMark:
      begin
        Result.Color := KitBlend(clGreen, clGrayText, 80);
        Result.Indent := Nested;
      end;
    ckFailMark, ckFailed:
      begin
        Result.Color := KitBlend(clRed, clWindowText, 75);
        Result.Indent := Nested;
      end;
    ckNote:
      begin
        Result.Italic := True;
        Result.Color := clGrayText;
      end;
    ckError: Result.Color := KitBlend(clRed, clWindowText, 75);
    { under a result's text, past its mark }
    ckPlaces:
      begin
        Result.Color := clGrayText;
        Result.Indent := Nested + 16;
      end;
  end;
end;

{ ---------------------------------------------------------------- TAiChatWindow }

constructor TAiChatWindow.Create(AOwner: TComponent);
begin
  inherited;
  { before OnCreate (OldCreateOrder is False): TDockableForm.FormCreate reads Dockable from this
    section of DeskUtil.IDEIniFile }
  DeskSection := ChatWindowSection;
  AutoSave := True;
  FApprover := TChatApprover.Create;
  TChatApprover(FApprover).FWindow := Self;
  FChatList := TObjectList.Create(True);
  FCommands := TObjectList.Create(True);
  FPictures := TAiMessage.Create(arUser);
  FMarkdown := TAiMarkdown.Create;
  FMarkdown.OnRun := MarkdownRun;
  FAtLineStart := True;
  FContextPercent := -1;
  InitLook;
  UpdateInfo;
  AddProvidersListener(ProvidersReloaded);
  WatchProviderFile;
end;

destructor TAiChatWindow.Destroy;
begin
  RemoveProvidersListener(ProvidersReloaded);
  FreeAndNil(FSession);
  FreeAndNil(FApprover);
  FreeAndNil(FMarkdown);
  FreeAndNil(FChatList);
  FreeAndNil(FCompletion);
  FreeAndNil(FCommands);
  FreeAndNil(FPictures);
  inherited;
end;

{ the IDE's fonts (the form laid out for the UI font), the transcript (not a standard control: made
  here, not in the .dfm), the icons, the tool bars' look, the providers, the input's frame and hint }
procedure TAiChatWindow.InitLook;
var
  CodeName: string;
  CodeSize: Integer;
begin
  KitUseIdeFont(Self);
  FTranscript := TKitRichView.Create(Self);
  FTranscript.Align := alClient;
  FTranscript.PopupMenu := TranscriptMenu;
  KitCodeFont(CodeName, CodeSize);
  FTranscript.CodeFontName := CodeName;
  FTranscript.CodeFontSize := CodeSize;
  FTranscript.NewTextCaption := 'New lines';
  FTranscript.OnLinkClick := TranscriptLinkClick;
  TWinControlAccess(FTranscript).OnKeyDown := ChatKeyDown;
  FTranscript.Framed := False;
  FTranscript.Parent := Body;
  InitIcons;
  { the bar does not wrap (Wrapable False): laid out for a smaller UI font (Delphi 7's), the form
    makes it narrower than its buttons, which would wrap into rows the top bar hides }
  KitFrameView(TopBar, MainBar, Body, [Splitter]);
  FillProviders;
  KitCueText(Input, 'Ask the assistant about your code; / for a command, @ for a file');
  FCompletion := TAiCompletionList.Create(Input, Body);
  FCompletion.OnFill := FillCompletion;
  TInputDropHook.Create(Input).FWindow := Self;
end;

{ P's text in the provider label and menu: the provider and the model its settings give it }
function ProviderText(P: TAiProvider): string;
var
  Model: string;
begin
  Result := P.DisplayName;
  Model := P.ModelSetting(HarnessSettings);
  if Model <> '' then Result := Result + ' ' + KitMiddleDot + ' ' + Model;
end;

{ the effort P's settings give the requests (read at each one, so the next turn's): '' when its
  backend offers no levels }
function ProviderEffort(P: TAiProvider): string;
var
  L: TStringList;
begin
  Result := '';
  if P = nil then Exit;
  L := TStringList.Create;
  try
    P.BackendClass.ListEfforts(L);
    if L.Count = 0 then Exit;
  finally
    L.Free;
  end;
  Result := P.EffortSetting(HarnessSettings);
end;

{ the provider menu made anew - again after Settings and when the provider catalog changed: every provider with its
  model (radio items, the provider of the chat checked by UpdateInfo), then Settings, where the model is chosen }
procedure TAiChatWindow.FillProviders;
var
  I: Integer;
  Item: TMenuItem;
begin
  ProviderMenu.Items.Clear;
  for I := 0 to AiProviderCount - 1 do
  begin
    Item := TMenuItem.Create(ProviderMenu);
    Item.Caption := StringReplace(ProviderText(AiProvider(I)), '&', '&&', [rfReplaceAll]);
    Item.Tag := Integer(AiProvider(I));
    Item.RadioItem := True;
    Item.GroupIndex := 1;
    Item.OnClick := ProviderItemClick;
    ProviderMenu.Items.Add(Item);
  end;
  if ProviderMenu.Items.Count > 0 then ProviderMenu.Items.Add(NewLine);
  Item := TMenuItem.Create(ProviderMenu);
  Item.Action := aSettings;
  ProviderMenu.Items.Add(Item);
end;

{ the provider label at the right end of the tool bar's row, inside the frame round the row (KitFrameBar), 6 px from
  its right edge, cut with an ellipsis where the row is short (KitLayoutBarLabel), and as wide as its text: only the
  text takes the click }
procedure TAiChatWindow.LayoutProviderLabel;
var
  W, Right: Integer;
begin
  KitLayoutBarLabel(ProviderLabel, MainBar, FProviderText, '', FProviderHint);
  W := ProviderLabel.Canvas.TextWidth(ProviderLabel.Caption);
  Right := ProviderLabel.Left + ProviderLabel.Width;
  ProviderLabel.SetBounds(Right - W, ProviderLabel.Top, W, ProviderLabel.Height);
end;

{ the provider menu under the label, its right edge on the label's; not while the assistant works (the label greyed) }
procedure TAiChatWindow.ProviderLabelClick(Sender: TObject);
var
  P: TPoint;
begin
  if FWorking then Exit;
  P := ProviderLabel.ClientToScreen(Point(ProviderLabel.Width, ProviderLabel.Height));
  ProviderMenu.Popup(P.X, P.Y);
end;

{ the label underlined under the pointer while it can be clicked, as a link }
procedure TAiChatWindow.ProviderLabelMouseEnter(Sender: TObject);
begin
  if not FWorking then ProviderLabel.Font.Style := [fsUnderline];
end;

procedure TAiChatWindow.ProviderLabelMouseLeave(Sender: TObject);
begin
  ProviderLabel.Font.Style := [];
end;

{ a provider chosen in the menu: the next turns go to it }
procedure TAiChatWindow.ProviderItemClick(Sender: TObject);
var
  P: TAiProvider;
begin
  P := TAiProvider(TMenuItem(Sender).Tag);
  { a choice while the assistant works, or of the provider the chat has, changes nothing }
  if FWorking or (ProviderItem(CurrentProvider) = Sender) then
  begin
    UpdateInfo;
    Exit;
  end;
  HarnessSettings.WriteString('Backend', P.Id);
  ProviderChanged;
end;

{ the provider of the chat: the session's backend's, else the one the settings name }
function TAiChatWindow.CurrentProvider: TAiProvider;
begin
  if FSession <> nil then Result := FSession.Backend.Provider
  else Result := SelectedProvider;
end;

{ P's item of the provider menu, by its id (a session's provider may be of a catalog read before); nil without one }
function TAiChatWindow.ProviderItem(P: TAiProvider): TMenuItem;
var
  I: Integer;
begin
  Result := nil;
  if P <> nil then
    for I := 0 to ProviderMenu.Items.Count - 1 do
      if (ProviderMenu.Items[I].Tag <> 0) and SameText(TAiProvider(ProviderMenu.Items[I].Tag).Id, P.Id) then
      begin
        Result := ProviderMenu.Items[I];
        Exit;
      end;
end;

{ the provider the settings name for the next turns: the session's backend made anew, and the
  transcript says which provider and model answer from here on - and what keeps them from it }
procedure TAiChatWindow.ProviderChanged;
var
  B: TAiBackend;
  Problem, S: string;
begin
  { a session at work keeps its backend (the provider label shows it) until its next turn: TakeSelectedProvider }
  if (FSession <> nil) and FSession.Busy then
  begin
    UpdateInfo;
    Exit;
  end;
  B := NewBackend;
  try
    S := 'Provider: ' + ProviderText(B.Provider);
    PutLine(Wide(IdeToUtf8(S)), ckNote);
    if not B.Ready(Problem) then PutUtf8Line(Problem, ckNote);
  finally
    { the session owns the backend from here on }
    if FSession <> nil then FSession.SetBackend(B) else B.Free;
  end;
  FTranscript.ScrollToEnd;
  UpdateInfo;
end;

{ a provider that Settings chose while the assistant worked, taken before the session's next turn;
  the same provider of a catalog read since then is taken without a word }
procedure TAiChatWindow.TakeSelectedProvider;
var
  P: TAiProvider;
begin
  if (FSession = nil) or FSession.Busy then Exit;
  P := SelectedProvider;
  if (P = nil) or (FSession.Backend.Provider = P) then Exit;
  if SameText(FSession.Backend.Provider.Id, P.Id) then FSession.SetBackend(NewBackend)
  else ProviderChanged;
end;

{ before a turn (Send, Continue): the provider chosen, the settings of now and the project's instructions
  taken; False, with the reason shown, when the backend cannot send (no key ...) }
function TAiChatWindow.ReadyToSend: Boolean;
var
  Problem: string;
begin
  TakeSelectedProvider;
  Result := FSession.Backend.Ready(Problem);
  if not Result then
  begin
    PutUtf8Line(Problem, ckError);
    Exit;
  end;
  ApplySessionSettings(FSession, FCostRaises + 1);
  FSession.ReadOnly := FAskMode;
  UpdateInstructions;
end;

{ the provider catalog changed: the providers, their models and what the chat's backend knows }
procedure TAiChatWindow.ProvidersReloaded(Sender: TObject);
begin
  FillProviders;
  TakeSelectedProvider;
  UpdateInfo;
end;

{ Esc stops the assistant while it works, as Stop does; True when it did }
function TAiChatWindow.EscapeStops: Boolean;
begin
  aStop.Update;
  Result := aStop.Enabled;
  if Result then aStop.Execute;
end;

{ the keys of the transcript and of the input box }
procedure TAiChatWindow.ChatKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_ESCAPE) and (Shift = []) and EscapeStops then Key := 0;
end;

{ the commands in the window's own images (not the IDE's);
  without the resource, captions }
procedure TAiChatWindow.InitIcons;
begin
  KitBitmapIcons(Actions, [MainBar], [TranscriptMenu, ProviderMenu, ChatsMenu], AiIconsResource, IconCells, Icons,
    IconsDisabled);
end;

procedure TAiChatWindow.NeedSession;
begin
  if FSession <> nil then Exit;
  FSession := NewSession;
  FSession.OnEvent := SessionEvent;
  FSession.Approver := FApprover;
end;

procedure TAiChatWindow.Put(const Text: WideString; Kind: TChatKind);
begin
  if Text = '' then Exit;
  FTranscript.AddText(Text, KindFormat(Kind));
  FAtLineStart := Text[Length(Text)] = #13;
end;

procedure TAiChatWindow.EnsureLineStart;
begin
  if not FAtLineStart and (FTranscript.TextLength > 0) then Put(#13, ckBody);
  FAtLineStart := True;
end;

procedure TAiChatWindow.PutLine(const Text: WideString; Kind: TChatKind);
begin
  EnsureLineStart;
  Put(Text + #13, Kind);
end;

procedure TAiChatWindow.PutUtf8Line(const Utf8: string; Kind: TChatKind);
begin
  PutLine(Wide(Utf8), Kind);
end;

{ ---------------------------------------------------------------- links to files }

{ what a link of the transcript opens (TranscriptLinkClick): a file, at a line and column (0: none) }
function PlaceTarget(const FileName: string; Line, Column: Integer): string;
begin
  Result := FileName + #9 + IntToStr(Line) + #9 + IntToStr(Column);
end;

{ the file a name in the transcript means: the path as the tools take it (against the active project's folder), else
  - a name alone - the active project's or an open file of that name; '' when none is there. No network path is looked
  at (it could keep the IDE waiting) }
function PlaceFile(const Name: WideString): string;
var
  N: string;
  L: TStringList;
  I: Integer;
begin
  Result := '';
  try
    N := Utf8ToIde(WideToUtf8(Name));
    if (N = '') or (Copy(StringReplace(N, '/', '\', [rfReplaceAll]), 1, 2) = '\\') then Exit;
    Result := ResolvePath(N);
    if (Result <> '') and (FileExists(Result) or (FindModuleOf(Result) <> nil)) then Exit;
    Result := '';
    if (Pos('\', N) > 0) or (Pos('/', N) > 0) then Exit;
    L := TStringList.Create;
    try
      if ActiveProject <> nil then ProjectFiles(ActiveProject, L);
      OpenFiles(L);
      for I := 0 to L.Count - 1 do
        if SameText(ExtractFileName(L[I]), N) and (FileExists(L[I]) or (FindModuleOf(L[I]) <> nil)) then
        begin
          Result := L[I];
          Exit;
        end;
    finally
      L.Free;
    end;
  except
    Result := '';
  end;
end;

{ a tool call's file: the name its line shows (the path's last part, as the tools' Summarize show it) and the link to
  it - the file found as PlaceFile finds one (a chat opened again may have another active project), else the path
  resolved as the tools resolve it (a file the call makes), its line (read_file's offset); '' without a path }
procedure ToolPlace(Input: TJson; out FileName: WideString; out Target: string);
var
  Line: Integer;
  F: string;
begin
  FileName := '';
  Target := '';
  if (Input = nil) or (Input.Str('path') = '') then Exit;
  try
    FileName := Utf8ToWide(FileNamePart(Input.Str('path')));
    Line := Input.Int('line', 0);
    if Line <= 0 then Line := Input.Int('offset', 0);
    if Line < 0 then Line := 0;
    F := PlaceFile(Utf8ToWide(Input.Str('path')));
    if F = '' then F := ArgPath(Input, 'path');
    Target := PlaceTarget(F, Line, 0);
  except
    FileName := '';
    Target := '';
  end;
end;

{ the name of a file without its folders }
function WideFileName(const Path: WideString): WideString;
var
  I: Integer;
begin
  for I := Length(Path) downto 1 do
    if (Path[I] = '\') or (Path[I] = '/') then
    begin
      Result := Copy(Path, I + 1, MaxInt);
      Exit;
    end;
  Result := Path;
end;

{ a tool call's line: the mark, the tool's name and what it works on - the name of its file there (FileName) a link
  to Target }
procedure TAiChatWindow.PutToolCall(const Name, Detail: string; const FileName: WideString; const Target: string);
var
  Shown: WideString;
  Start, P: Integer;
begin
  EnsureLineStart;
  Put(WideString(MarkTool) + ' ', ckTool);
  Put(Wide(Name), ckToolName);
  if Detail <> '' then
  begin
    Put('  ', ckTool);
    Start := FTranscript.TextLength;
    Shown := FirstLine(Wide(Detail), 120);
    Put(Shown, ckTool);
    P := 0;
    if (FileName <> '') and (Target <> '') then P := Pos(FileName, Shown);
    if P > 0 then FTranscript.AddLink(Start + P - 1, Start + P - 1 + Length(FileName), Target);
  end;
  Put(#13, ckTool);
end;

{ a tool call's outcome under it, and the places its result lists (Output: the result's text) }
procedure TAiChatWindow.PutToolResult(const Text: string; IsError: Boolean; const Output: string);
begin
  EnsureLineStart;
  if IsError then
  begin
    Put(WideString(MarkFail) + ' ', ckFailMark);
    Put(FirstLine(Wide(Text), 200) + #13, ckFailed);
  end
  else
  begin
    Put(WideString(MarkOk) + ' ', ckOkMark);
    Put(FirstLine(Wide(Text), 200) + #13, ckResult);
  end;
  PutResultPlaces(Output);
end;

{ One line of links under a tool's outcome: the places the lines of its result begin with (Name(12): ... - search
  hits, references, diagnostics, compiler messages), each once, as Name(12) - the first MaxPlacesShown files that are
  there -, then how many more there are }
procedure TAiChatWindow.PutResultPlaces(const Output: string);
var
  Lines, Seen: TStringList;
  Place: TAiTextPlace;
  Files, Labels: array[0..MaxPlacesShown - 1] of string;
  Shown, Tried, More, I, Start: Integer;
  F, Key: string;
  Text: WideString;
begin
  if Output = '' then Exit;
  Shown := 0;
  Tried := 0;
  More := 0;
  Lines := TStringList.Create;
  Seen := TStringList.Create;
  try
    Seen.Sorted := True;
    Lines.Text := Output;
    for I := 0 to Lines.Count - 1 do
    begin
      if I >= MaxPlaceLines then Break;
      if not LineStartPlace(Utf8ToWide(Lines[I]), Place) or (Pos(WideString(#9), Place.Name) > 0) then Continue;
      Key := LowerCase(WideToUtf8(Place.Name)) + '(' + IntToStr(Place.Line) + ')';
      if Seen.IndexOf(Key) >= 0 then Continue;
      if Shown = MaxPlacesShown then
      begin
        Seen.Add(Key);
        Inc(More);
        Continue;
      end;
      if Tried = MaxPlacesTried then Continue;
      Inc(Tried);
      F := PlaceFile(Place.Name);
      if F = '' then Continue;
      Seen.Add(Key);
      Files[Shown] := PlaceTarget(F, Place.Line, Place.Column);
      Labels[Shown] := WideToUtf8(WideFileName(Place.Name)) + '(' + IntToStr(Place.Line) + ')';
      Inc(Shown);
    end;
  finally
    Seen.Free;
    Lines.Free;
  end;
  if Shown = 0 then Exit;
  EnsureLineStart;
  for I := 0 to Shown - 1 do
  begin
    if I > 0 then Put('  ', ckPlaces);
    Start := FTranscript.TextLength;
    Text := Utf8ToWide(Labels[I]);
    Put(Text, ckPlaces);
    FTranscript.AddLink(Start, Start + Length(Text), Files[I]);
  end;
  if More > 0 then Put(WideString(Format(' ... and %d more', [More])), ckPlaces);
  Put(#13, ckPlaces);
end;

{ the files S names that are there made links: S lies in the transcript from Start on }
procedure TAiChatWindow.LinkPlaces(Start: Integer; const S: WideString);
var
  From: Integer;
  Place: TAiTextPlace;
  F: string;
begin
  From := 1;
  while NextTextPlace(S, From, Place) do
  begin
    F := PlaceFile(Place.Name);
    if F <> '' then
      FTranscript.AddLink(Start + Place.Start - 1, Start + Place.Start - 1 + Place.Len,
        PlaceTarget(F, Place.Line, Place.Column));
  end;
end;

{ the answer's line put so far: its files linked, the line done }
procedure TAiChatWindow.LinkAnswerLine;
begin
  if FAnswerLine <> '' then LinkPlaces(FAnswerStart, FAnswerLine);
  FAnswerLine := '';
end;

{ a link clicked: its file shown in the editor at its line - another file (a form's) opened as the IDE opens it }
procedure TAiChatWindow.TranscriptLinkClick(Sender: TObject; const Target: string);
var
  Parts: TStringList;
  F: string;
  Line, Column: Integer;
begin
  Parts := TStringList.Create;
  try
    KitSplitFields(Target, #9, Parts);
    if Parts.Count < 3 then Exit;
    F := Parts[0];
    Line := StrToIntDef(Parts[1], 0);
    Column := StrToIntDef(Parts[2], 0);
  finally
    Parts.Free;
  end;
  if not FileExists(F) and (FindModuleOf(F) = nil) then
  begin
    ShowStatus(Format('There is no file %s.', [DisplayPath(F)]));
    Exit;
  end;
  try
    ShowFileAt(F, Line, Column);
  except
    KitOpenFile(F);
  end;
end;

{ The answer's text, its files linked a line at a time: a name may come in pieces. The text the transcript has must
  be the runs' (FAnswerStart + the line's length): text put between them (a note) ends the line there, and a run
  whose length the transcript does not count alike leaves its line unlinked }
procedure TAiChatWindow.MarkdownRun(const Text: WideString; Style: TAiMdStyle);
const
  Kinds: array[TAiMdStyle] of TChatKind = (ckBody, ckBold, ckInline, ckBlock, ckHeading);
var
  N, P: Integer;
begin
  N := FTranscript.TextLength;
  if (FAnswerLine <> '') and (FAnswerStart + Length(FAnswerLine) <> N) then LinkAnswerLine;
  if FAnswerLine = '' then FAnswerStart := N;
  Put(Text, Kinds[Style]);
  if FTranscript.TextLength - N <> Length(Text) then
  begin
    FAnswerLine := '';
    Exit;
  end;
  FAnswerLine := FAnswerLine + Text;
  P := Pos(WideString(#13), FAnswerLine);
  while P > 0 do
  begin
    LinkPlaces(FAnswerStart, Copy(FAnswerLine, 1, P - 1));
    Inc(FAnswerStart, P);
    FAnswerLine := Copy(FAnswerLine, P + 1, MaxInt);
    P := Pos(WideString(#13), FAnswerLine);
  end;
end;

procedure TAiChatWindow.UpdateInfo;
var
  S, E: string;
  U: TAiUsage;
  Cost: Double;
  I: Integer;
  Item: TMenuItem;
begin
  { the provider label shows the chat's backend and model, its item checked in the menu; it cannot change while the
    assistant works }
  Item := ProviderItem(CurrentProvider);
  for I := 0 to ProviderMenu.Items.Count - 1 do
    if ProviderMenu.Items[I].Tag <> 0 then ProviderMenu.Items[I].Checked := ProviderMenu.Items[I] = Item;
  if Item <> nil then
  begin
    FProviderText := ProviderText(CurrentProvider);
    FProviderHint := 'The next message goes to ' + FProviderText + '. Click to choose another provider; ' +
      'Settings chooses the model and the API key.';
  end
  else
  begin
    FProviderText := 'No provider';
    FProviderHint := 'No AI provider is registered.';
  end;
  { the text in the colour of the Git expert's bar labels; not clickable while the assistant works }
  if FWorking then
  begin
    ProviderLabel.Font.Style := [];
    ProviderLabel.Cursor := crDefault;
  end
  else
    ProviderLabel.Cursor := crHandPoint;
  LayoutProviderLabel;
  if FWorking then S := 'Working ...' else S := 'Ready';
  if FAskMode then S := S + KitDot + 'Ask mode';
  E := ProviderEffort(CurrentProvider);
  if E <> '' then S := S + KitDot + 'effort ' + E;
  FContextPercent := -1;
  if FSession <> nil then
  begin
    U := FSession.TotalUsage;
    if U.InputTokens + U.OutputTokens + U.CacheReadTokens + U.CacheWriteTokens > 0 then
    begin
      S := S + KitDot + Format('%s in, %s out, %s cached', [Thousands(U.InputTokens), Thousands(U.OutputTokens),
        Thousands(U.CacheReadTokens + U.CacheWriteTokens)]);
      Cost := FSession.Backend.EstimateCost(U);
      if Cost >= 0 then S := S + KitDot + Format('about $%s', [DollarText(Cost)]);
    end;
    StatusLabel.Hint := Format('Tokens of this chat: %s in, %s out, %s read from the cache, %s written to it',
      [Thousands(U.InputTokens), Thousands(U.OutputTokens), Thousands(U.CacheReadTokens), Thousands(U.CacheWriteTokens)]);
    if FSession.ContextTokens > 0 then
    begin
      if FSession.ContextWindow > 0 then
      begin
        FContextPercent := ContextPercent(FSession);
        S := S + KitDot + Format('context %d%%', [FContextPercent]);
        ContextMeter.Hint := Format('The model''s context window: %s of %s tokens (%d%%)',
          [Thousands(FSession.ContextTokens), Thousands(FSession.ContextWindow), FContextPercent]);
      end
      else
        S := S + KitDot + 'context ' + Thousands(FSession.ContextTokens);
    end;
  end;
  StatusLabel.ShowHint := (FSession <> nil) and (FSession.TotalUsage.InputTokens > 0);
  ContextMeter.Visible := FContextPercent >= 0;
  ContextMeter.Invalidate;
  ShowStatus(S);
end;

{ S in the status line of D6 Studio's view, which the form fills; in another IDE in the window's
  own }
procedure TAiChatWindow.ShowStatus(const S: string);
begin
  StatusLabel.Caption := S;
  StatusPanel.Visible := not KitViewStatus(Self, S);
end;

{ the input box at most a third of the window (a view docked low), the splitter moves it within }
procedure TAiChatWindow.Resize;
var
  Most: Integer;
begin
  inherited;
  if InputPanel = nil then Exit;
  Most := ClientHeight div 3;
  if Most < 48 then Most := 48;
  if InputPanel.Height > Most then InputPanel.Height := Most;
  Splitter.MinSize := 40;
end;

{ a new window: in a new parent, which may show the status line (ShowStatus) }
procedure TAiChatWindow.CreateWnd;
begin
  inherited;
  { not while the .dfm is read (its handle is made for the text height): InitLook comes after }
  if FTranscript <> nil then UpdateInfo;
end;

procedure TAiChatWindow.CMShowingChanged(var Message: TMessage);
begin
  inherited;
  if Showing then UpdateInfo;
end;

procedure TAiChatWindow.TopBarResize(Sender: TObject);
begin
  LayoutProviderLabel;
end;

{ a flat bar: a 1 px border, filled as far as the context window is full - in the accent colour,
  orange from 80% }
procedure TAiChatWindow.ContextMeterPaint(Sender: TObject);
var
  C: TCanvas;
  R: TRect;
  W: Integer;
begin
  C := ContextMeter.Canvas;
  R := ContextMeter.ClientRect;
  C.Brush.Color := clBtnShadow;
  C.FrameRect(R);
  InflateRect(R, -1, -1);
  W := (R.Right - R.Left) * FContextPercent div 100;
  if W > R.Right - R.Left then W := R.Right - R.Left;
  if W < 0 then W := 0;
  if FContextPercent >= 80 then C.Brush.Color := $0000A5FF else C.Brush.Color := clHighlight;
  C.FillRect(Rect(R.Left, R.Top, R.Left + W, R.Bottom));
  C.Brush.Color := clWindow;
  C.FillRect(Rect(R.Left + W, R.Top, R.Right, R.Bottom));
end;

{ the transcript says once when the context window is 80% full, and what comes next: a summary
  of the conversation, or New Chat }
procedure TAiChatWindow.CheckContext;
var
  Percent: Int64;
  S: string;
begin
  if (FSession = nil) or (FSession.ContextWindow <= 0) then Exit;
  Percent := ContextPercent(FSession);
  if Percent < 70 then FContextWarned := False;
  if (Percent < 80) or FContextWarned then Exit;
  FContextWarned := True;
  S := Format('The conversation fills %d%% of the model''s context window', [Percent]);
  if (FSession.CompactAt > 0) and (FSession.CompactAt < FSession.ContextWindow) then
    S := S + Format('. It is summarized when the prompt reaches %s tokens; New Chat starts over.',
      [Thousands(FSession.CompactAt)])
  else if FSession.CanCompact then
    S := S + ': start a New Chat soon, or let it be summarized earlier - Settings, Summarize at.'
  else
    S := S + ': start a New Chat soon.';
  PutLine(S, ckNote);
end;

procedure TAiChatWindow.SessionEvent(Sender: TObject; Event: TAiEvent);
var
  Input: TJson;
  FileName: WideString;
  Target: string;
begin
  case Event.Kind of
    aeTurnStarted:
      PutLine('Assistant', ckAssistant);
    aeBlockStarted:
      case Event.BlockKind of
        abReasoning: EnsureLineStart;
        abText:
          begin
            EnsureLineStart;
            FMarkdown.Reset;
            FAnswerLine := '';
          end;
        abSummary: PutLine('Summarizing the conversation to fit the context window ...', ckNote);
      end;
    aeDelta:
      if Event.BlockKind = abText then FMarkdown.Add(Wide(Event.Text))
      else if Event.BlockKind = abReasoning then Put(Wide(Event.Text), ckReasoning);
    aeBlockFinished:
      if Event.BlockKind = abText then
      begin
        FMarkdown.Finish;
        LinkAnswerLine;
        EnsureLineStart;
      end
      else if Event.BlockKind = abReasoning then EnsureLineStart
      else if Event.BlockKind = abSummary then
      begin
        if Event.IsError then PutLine('The conversation could not be summarized; it goes on as it is.', ckNote)
        else PutLine('The conversation was summarized: the assistant goes on from the summary.', ckNote);
      end;
    aeToolStarted:
      begin
        Input := nil;
        if Event.Data <> '' then
          try
            Input := TJson.Parse(Event.Data);
          except
            Input := nil;
          end;
        try
          ToolPlace(Input, FileName, Target);
        finally
          Input.Free;
        end;
        PutToolCall(Event.Text, Event.Detail, FileName, Target);
      end;
    aeToolFinished:
      PutToolResult(Event.Text, Event.IsError, Event.Data);
    aeStatus:
      PutLine(FirstLine(Wide(Event.Text), 300), ckNote);
    aeUsage:
      begin
        UpdateInfo;
        CheckContext;
      end;
    aeError:
      PutUtf8Line(Event.Text, ckError);
    aeTurnFinished:
      begin
        FWorking := False;
        EnsureLineStart;
        SaveCurrentChat;
        UpdateInfo;
      end;
  end;
end;

{ the chat written to its file (made at its first save), after every turn and every change put back }
procedure TAiChatWindow.SaveCurrentChat;
begin
  if (FSession = nil) or (FSession.Conversation.Count = 0) then Exit;
  try
    if FChatFile = '' then FChatFile := NewChatFile;
    FChatHeader.Provider := FSession.Backend.Provider.Id;
    FChatHeader.Model := FSession.Backend.ModelName;
    FChatHeader.AskMode := FAskMode;
    SaveChat(FChatFile, FChatHeader, FSession.Conversation, FSession.Checkpoints);
    FSaveFailed := False;
  except
    on E: Exception do
      if not FSaveFailed then
      begin
        FSaveFailed := True;
        PutUtf8Line('The chat could not be saved: ' + IdeToUtf8(E.Message), ckNote);
      end;
  end;
end;

{ the window as for a new chat: no transcript, no file; the session's conversation as it is }
procedure TAiChatWindow.ClearChat;
begin
  FTranscript.Clear;
  FMarkdown.Reset;
  FAnswerLine := '';
  FAtLineStart := True;
  FContextWarned := False;
  { the new transcript says again which instruction files the assistant follows }
  FInstructionFiles := '';
  FChatFile := '';
  FChatHeader.Created := 0;
  FChatHeader.Title := '';
  FChatHeader.Project := '';
  FChatHeader.Provider := '';
  FChatHeader.Model := '';
  FChatHeader.AskMode := False;
  FSaveFailed := False;
  FAskMode := False;
  FCostRaises := 0;
  FCompletion.Hide;
  FreePictures;
end;

{ a block of the words the user typed: a text block that is no context the harness added - one a message sent
  (TAiSession.Send), and so one a turn }
function IsTyped(B: TAiBlock): Boolean;
begin
  Result := (B.Kind = abText) and not B.IsContext;
end;

{ the words the user typed in M, UTF-8 }
function TypedText(M: TAiMessage): string;
var
  K: Integer;
begin
  Result := '';
  for K := 0 to M.Count - 1 do
    if IsTyped(M[K]) then
    begin
      if Result <> '' then Result := Result + #10;
      Result := Result + M[K].Text;
    end;
end;

{ the transcript of a conversation read back:
 the user's own words (not the IDE's state the harness
  added), the answers, the reasoning shown, the tools with their outcomes and the summaries }
procedure TAiChatWindow.RenderConversation;
var
  C: TAiConversation;
  M: TAiMessage;
  B, R: TAiBlock;
  I, K, J: Integer;
  Text, Detail, Target: string;
  FileName: WideString;
  Heading: Boolean;
  Tool: TAiTool;
begin
  C := FSession.Conversation;
  Heading := True;
  for I := 0 to C.Count - 1 do
  begin
    M := C[I];
    if M.Role = arUser then
    begin
      Text := TypedText(M);
      if Text <> '' then
      begin
        PutLine('You', ckYou);
        Put(Wide(Text) + #13, ckBody);
        Heading := True;
      end;
      for K := 0 to M.Count - 1 do
        if (M[K].Kind = abText) and M[K].IsContext and KitStartsWith(M[K].Text, BuildCheckOpen) then
          PutLine('The changes did not compile: the assistant got the errors.', ckNote)
        else if M[K].Kind = abImage then PutUtf8Line('Picture: ' + M[K].Summary, ckNote);
      Continue;
    end;
    if Heading then
    begin
      PutLine('Assistant', ckAssistant);
      Heading := False;
    end;
    for K := 0 to M.Count - 1 do
    begin
      B := M[K];
      case B.Kind of
        abReasoning:
          if B.Text <> '' then
          begin
            EnsureLineStart;
            Put(Wide(B.Text), ckReasoning);
            EnsureLineStart;
          end;
        abText:
          begin
            EnsureLineStart;
            FMarkdown.Reset;
            FAnswerLine := '';
            FMarkdown.Add(Wide(B.Text));
            FMarkdown.Finish;
            LinkAnswerLine;
            EnsureLineStart;
          end;
        abSummary:
          PutLine('The conversation was summarized here: the assistant went on from the summary.', ckNote);
        abToolCall:
          begin
            Detail := '';
            Tool := FSession.Tools.Find(B.Name);
            if (Tool <> nil) and (B.Input <> nil) then
              try
                Detail := Tool.Summarize(B.Input);
              except
                Detail := '';
              end;
            ToolPlace(B.Input, FileName, Target);
            PutToolCall(B.Name, Detail, FileName, Target);
            { its result: in the next user message }
            R := nil;
            if (I + 1 < C.Count) and (C[I + 1].Role = arUser) then
              for J := 0 to C[I + 1].Count - 1 do
                if (C[I + 1][J].Kind = abToolResult) and (C[I + 1][J].Id = B.Id) then R := C[I + 1][J];
            if R <> nil then PutToolResult(ResultSummary(R.Summary, R.Text, R.IsError), R.IsError, R.Text);
          end;
      end;
    end;
  end;
end;

{ a saved chat in place of the one shown (which is saved already): its conversation and checkpoints
  in the session, its transcript drawn again; the next message goes on from it }
procedure TAiChatWindow.OpenChat(const FileName: string);
var
  Header: TAiChatHeader;
  S: string;
begin
  NeedSession;
  if FSession.Busy or SameText(FileName, FChatFile) then Exit;
  FSession.Clear;
  ClearChat;
  try
    LoadChat(FileName, Header, FSession.Conversation, FSession.Checkpoints);
  except
    on E: Exception do
    begin
      FSession.Clear;
      PutUtf8Line(IdeToUtf8(E.Message), ckError);
      UpdateInfo;
      Exit;
    end;
  end;
  FSession.Reloaded;
  FChatFile := FileName;
  FChatHeader := Header;
  FAskMode := Header.AskMode;
  RenderConversation;
  S := 'This chat of ' + FormatDateTime('ddddd t', Header.Created) + ' goes on from here';
  if (Header.Provider <> '') and not SameText(Header.Provider, FSession.Backend.Provider.Id) then
    S := S + ', with ' + ProviderText(FSession.Backend.Provider) + ' (it was held with ' + Header.Provider + ' ' +
      KitMiddleDot + ' ' + Header.Model + ')';
  PutLine(Wide(IdeToUtf8(S + '.')), ckNote);
  FTranscript.ScrollToEnd;
  UpdateInfo;
end;

procedure TAiChatWindow.ChatItemClick(Sender: TObject);
var
  I: Integer;
begin
  I := TMenuItem(Sender).Tag;
  if (I >= 0) and (I < FChatList.Count) then OpenChat(TAiChatInfo(FChatList[I]).FileName);
end;

{ the saved chats under the button, the newest first, the one shown checked; then Delete This Chat
  and Open Chats Folder }
procedure TAiChatWindow.aChatsExecute(Sender: TObject);
var
  I: Integer;
  Item: TMenuItem;
  Info: TAiChatInfo;
  S: string;
  P: TPoint;
begin
  ListChats(FChatList);
  ChatsMenu.Items.Clear;
  for I := 0 to FChatList.Count - 1 do
  begin
    if I >= MaxChatsListed then Break;
    Info := TAiChatInfo(FChatList[I]);
    { cut at a character, not inside one }
    S := Utf8ToIde(TruncateUtf8(Info.Title, 60));
    if Length(Info.Title) > 60 then S := S + '...';
    if S = '' then S := '(untitled)';
    if Info.Project <> '' then S := S + KitDot + ExtractFileName(Info.Project);
    S := S + KitDot + FormatDateTime('ddddd t', Info.Updated);
    Item := TMenuItem.Create(ChatsMenu);
    Item.Caption := StringReplace(S, '&', '&&', [rfReplaceAll]);
    Item.Tag := I;
    Item.RadioItem := True;
    Item.Checked := SameText(Info.FileName, FChatFile);
    Item.OnClick := ChatItemClick;
    ChatsMenu.Items.Add(Item);
  end;
  if ChatsMenu.Items.Count = 0 then
  begin
    Item := TMenuItem.Create(ChatsMenu);
    Item.Caption := 'No saved chats';
    Item.Enabled := False;
    ChatsMenu.Items.Add(Item);
  end;
  ChatsMenu.Items.Add(NewLine);
  Item := TMenuItem.Create(ChatsMenu);
  Item.Action := aDeleteChat;
  ChatsMenu.Items.Add(Item);
  Item := TMenuItem.Create(ChatsMenu);
  Item.Action := aChatsFolder;
  ChatsMenu.Items.Add(Item);
  P := MainBar.ClientToScreen(Point(ChatsButton.Left, ChatsButton.Top + ChatsButton.Height));
  ChatsMenu.Popup(P.X, P.Y);
end;

procedure TAiChatWindow.aChatsUpdate(Sender: TObject);
begin
  aChats.Enabled := (FSession = nil) or not FSession.Busy;
end;

procedure TAiChatWindow.aDeleteChatExecute(Sender: TObject);
begin
  if FChatFile = '' then Exit;
  if MessageBox(Handle, 'Delete this chat? Its file is deleted, and a new chat starts.', 'AI Assistant',
    MB_YESNO or MB_ICONQUESTION) <> IDYES then Exit;
  DeleteChat(FChatFile);
  FChatFile := '';
  aNewChat.Execute;
end;

procedure TAiChatWindow.aDeleteChatUpdate(Sender: TObject);
begin
  aDeleteChat.Enabled := (FChatFile <> '') and ((FSession = nil) or not FSession.Busy);
end;

procedure TAiChatWindow.aChatsFolderExecute(Sender: TObject);
begin
  ForceDirectories(ChatFolder);
  ShellExecute(Handle, 'open', PChar(ChatFolder), nil, nil, SW_SHOWNORMAL);
end;

procedure TAiChatWindow.aChangesExecute(Sender: TObject);
begin
  if (FSession = nil) or FSession.Busy then Exit;
  TAiChangesDialog.Execute(FSession.Checkpoints, FSession.Files, RevertChanges);
end;

procedure TAiChatWindow.aChangesUpdate(Sender: TObject);
begin
  aChanges.Enabled := (FSession <> nil) and not FSession.Busy and (FSession.Files <> nil) and
    (FSession.Checkpoints.Count > 0);
end;

function PutBackFile(const FileName: string; C: TAiCheckpoint; out Problem: string): Boolean;
var
  E: IOTASourceEditor;
  G: IOTAProjectGroup;
  P: IOTAProject;
  I, K: Integer;
  L, Failed: TStringList;
begin
  Result := False;
  Problem := '';
  if C.Existed then
  begin
    E := FindSourceEditor(FileName);
    if (E = nil) and not FileExists(FileName) then
    begin
      if ExtractFilePath(FileName) <> '' then ForceDirectories(ExtractFilePath(FileName));
      WriteFileBytes(FileName, EncodeText(C.Before, feAnsi));
      Result := True;
      Exit;
    end;
    if E = nil then E := OpenSourceEditor(FileName);
    if E = nil then
    begin
      Problem := 'it cannot be opened in the editor';
      Exit;
    end;
    ReplaceText(E, 0, Length(EditorText(E)), Utf8ToIde(C.Before));
    Result := True;
    Exit;
  end;
  { a file the assistant made }
  G := ProjectGroup;
  if G <> nil then
    for I := 0 to G.ProjectCount - 1 do
    begin
      P := G.Projects[I];
      for K := 0 to P.GetModuleCount - 1 do
        if SameText(P.GetModule(K).FileName, FileName) then
        begin
          P.RemoveFile(FileName);
          Break;
        end;
    end;
  if not CloseModuleOf(FileName) then
  begin
    Problem := 'it could not be closed in the IDE';
    Exit;
  end;
  L := TStringList.Create;
  Failed := TStringList.Create;
  try
    L.Add(FileName);
    if FileExists(FileName) then DeleteFiles(L, True, Failed);
    if Failed.Count > 0 then Problem := 'it could not be deleted'
    else Result := True;
  finally
    Failed.Free;
    L.Free;
  end;
end;

{ the call that undoes the change C made through the tools (a form's, an option's), outside the session; False
  with Problem (an IDE string) }
function TAiChatWindow.UndoChange(C: TAiCheckpoint; out Problem: string): Boolean;
begin
  Result := FSession.Tools.RunDirect(C.UndoTool, C.UndoInput, nil, Problem);
end;

{ the Changes dialog's Revert: the change Change made through the tools, else FileName, else every change from
  FromTurn on - the changes of forms and options undone, the newest first, then the files put back; the
  checkpoints of what was put back dropped, the assistant told with the next message, the chat saved }
function TAiChatWindow.RevertChanges(FromTurn: Integer; const FileName: string; Change: TAiCheckpoint): Boolean;
var
  Files, Done, Undone: TStringList;
  Others: TList;
  I: Integer;
  C: TAiCheckpoint;
  Problem, Note, Failures: string;
begin
  Result := False;
  if (FSession = nil) or FSession.Busy then Exit;
  Files := TStringList.Create;
  Done := TStringList.Create;
  Undone := TStringList.Create;
  Others := TList.Create;
  try
    if Change <> nil then Others.Add(Change)
    else if FileName <> '' then Files.Add(FileName)
    else
    begin
      FSession.Checkpoints.OthersFrom(FromTurn, Others);
      FSession.Checkpoints.FilesFrom(FromTurn, Files);
    end;
    Failures := '';
    for I := Others.Count - 1 downto 0 do
    begin
      C := TAiCheckpoint(Others[I]);
      if not C.CanUndo then Continue;
      if UndoChange(C, Problem) then
      begin
        Undone.Add(C.Title);
        FSession.Checkpoints.Remove(C);
      end
      else Failures := Failures + #13#10 + Utf8ToIde(C.Title) + ': ' + Problem;
    end;
    for I := 0 to Files.Count - 1 do
    begin
      C := FSession.Checkpoints.FirstFrom(FromTurn, Files[I]);
      if C = nil then Continue;
      try
        if PutBackFile(Files[I], C, Problem) then Done.Add(Files[I])
        else Failures := Failures + #13#10 + Files[I] + ': ' + Problem;
      except
        on E: Exception do Failures := Failures + #13#10 + Files[I] + ': ' + E.Message;
      end;
    end;
    for I := 0 to Done.Count - 1 do FSession.Checkpoints.Forget(FromTurn, Done[I]);
    if Done.Count + Undone.Count > 0 then
    begin
      Note := 'The user put back, as it was before their message ' + IntToStr(FromTurn) + ' ("' +
        FSession.Checkpoints.TurnLabel(FromTurn) + '"), what you changed since then here:';
      for I := 0 to Undone.Count - 1 do Note := Note + #10 + '  ' + Undone[I];
      for I := 0 to Done.Count - 1 do Note := Note + #10 + '  ' + IdeToUtf8(Done[I]);
      Note := Note + #10 + 'Read them again before you change them.';
      FSession.AddNote(Note);
      Note := 'Put back as before message ' + IntToStr(FromTurn) + ':';
      for I := 0 to Undone.Count - 1 do Note := Note + ' ' + Utf8ToIde(Undone[I]) + ';';
      for I := 0 to Done.Count - 1 do Note := Note + ' ' + ExtractFileName(Done[I]) + ';';
      SetLength(Note, Length(Note) - 1);
      PutLine(Wide(IdeToUtf8(Note + '. The assistant is told with the next message.')), ckNote);
      FTranscript.ScrollToEnd;
      SaveCurrentChat;
      Result := True;
    end;
    if Failures <> '' then
      MessageBox(Handle, PChar('These changes could not be put back:' + Failures), 'AI Assistant',
        MB_OK or MB_ICONWARNING);
  finally
    Others.Free;
    Undone.Free;
    Done.Free;
    Files.Free;
  end;
end;

{ before a turn: the system prompt with the active project's instruction files as they are now
  (a change costs the prompt cache once), and a note in the transcript when the files are others
  than the chat was last told of }
procedure TAiChatWindow.UpdateInstructions;
var
  Files: TStringList;
  S: string;
  I: Integer;
begin
  Files := TStringList.Create;
  try
    S := ProjectSystemPrompt(Files);
    if S <> FSession.System then FSession.System := S;
    if Files.Text = FInstructionFiles then Exit;
    if Files.Count = 0 then
      S := 'The project has no instruction files (AGENTS.md, CLAUDE.md) any more.'
    else
    begin
      S := 'Following the project''s instructions: ' + Files[0];
      for I := 1 to Files.Count - 1 do
        S := S + ', ' + Files[I];
    end;
    { at a chat's start with no files there is nothing to say }
    if (FInstructionFiles <> '') or (Files.Count > 0) then PutLine(Wide(IdeToUtf8(S)), ckNote);
    FInstructionFiles := Files.Text;
  finally
    Files.Free;
  end;
end;

function TAiChatWindow.SendText(const Text: string): Boolean;
var
  Context: string;
begin
  Result := False;
  if Trim(Text) = '' then Exit;
  NeedSession;
  if FSession.Busy or not ReadyToSend then Exit;
  FCompletion.Hide;
  if FChatHeader.Title = '' then
  begin
    FChatHeader.Title := TruncateUtf8(Trim(IdeToUtf8(Text)), 200);
    if ActiveProject <> nil then FChatHeader.Project := ActiveProject.FileName;
    FChatHeader.Created := Now;
  end;
  PutLine('You', ckYou);
  Put(Wide(IdeToUtf8(Text)) + #13, ckBody);
  { what goes with the message: the IDE's state, a command's prompt, the files named with @ (their notes under
    the message), the mode }
  Context := IdeContext + CommandContext(IdeToUtf8(Text)) + MentionContext(Text);
  if FAskMode then Context := Context + #10 + AskModeNote;
  FTranscript.ScrollToEnd;
  FWorking := True;
  UpdateInfo;
  FSession.Send(IdeToUtf8(Text), Context, FPictures);
  Result := True;
end;

procedure TAiChatWindow.AddPicture(const Image: TAiImage);
begin
  FPictures.AddImage(Image.Mime, Image.Data, ImageText(Image));
  PutLine(Wide(IdeToUtf8(Format('Picture attached (%d x %d): it goes with your next message.',
    [Image.Width, Image.Height]))), ckNote);
  FTranscript.ScrollToEnd;
end;

procedure TAiChatWindow.FreePictures;
begin
  FPictures.DeleteFrom(0);
end;

{ the clipboard's picture attached; False when it holds text or no picture (the box pastes as ever) }
function TAiChatWindow.PastePicture: Boolean;
var
  B: TBitmap;
  Image: TAiImage;
  Problem: string;
begin
  Result := False;
  if not Clipboard.HasFormat(CF_BITMAP) or Clipboard.HasFormat(CF_TEXT) then Exit;
  Result := True;
  B := TBitmap.Create;
  try
    try
      B.Assign(Clipboard);
      if BitmapImage(B, Image, Problem) then AddPicture(Image)
      else PutLine(Wide(IdeToUtf8('The picture could not be attached: ' + Problem)), ckNote);
    except
      on E: Exception do PutLine(Wide(IdeToUtf8('The picture could not be attached: ' + E.Message)), ckNote);
    end;
  finally
    B.Free;
  end;
end;

function DragQueryFileW(Drop: THandle; Index: UINT; FileName: PWideChar; Size: UINT): UINT; stdcall;
  external 'shell32.dll' name 'DragQueryFileW';

{ files dropped on the input box: pictures attached, any other file named with @ at the caret }
procedure TAiChatWindow.DropFiles(Drop: THandle);
var
  I, N: Integer;
  Buf: array[0..1023] of WideChar;
  F, Problem, Names: string;
  Image: TAiImage;
begin
  Names := '';
  try
    N := DragQueryFileW(Drop, $FFFFFFFF, nil, 0);
    for I := 0 to N - 1 do
    begin
      if DragQueryFileW(Drop, I, Buf, Length(Buf)) = 0 then Continue;
      F := WideToCodePage(PWideChar(@Buf[0]), CP_ACP);
      if IsImageFile(F) then
      begin
        if FileImage(F, Image, Problem) then AddPicture(Image)
        else PutLine(Wide(IdeToUtf8('Not attached: ' + Problem)), ckNote);
      end
      else Names := Names + '@' + MentionWord(DisplayPath(F)) + ' ';
    end;
  finally
    DragFinish(Drop);
  end;
  if Names <> '' then
  begin
    Input.SelText := Names;
    if Input.CanFocus then Input.SetFocus;
  end;
end;

{ the slash command Name (without the slash) sent as a message, as if typed }function TAiChatWindow.RunCommand(const Name: string): Boolean;
begin
  Result := False;
  if (FSession <> nil) and FSession.Busy then
  begin
    MessageBox(Handle, 'The assistant is still working on the last message.', 'AI Assistant',
      MB_OK or MB_ICONINFORMATION);
    Exit;
  end;
  Result := SendText('/' + Name);
end;

{ the slash commands for the active project, read again }
procedure TAiChatWindow.ReadCommands;
var
  P: IOTAProject;
  F: string;
begin
  P := ActiveProject;
  if P <> nil then F := P.FileName else F := '';
  ListCommands(F, FCommands);
end;

{ the prompt of the command a message begins with (Utf8), as its context (AiPrompt.CommandContext), with a
  note in the transcript; '' when it begins with none }
function TAiChatWindow.CommandContext(const Utf8: string): string;
var
  Note: string;
begin
  Result := '';
  if not KitStartsWith(TrimLeft(Utf8), '/') then Exit;
  ReadCommands;
  Result := AiPrompt.CommandContext(FCommands, Utf8, Note);
  if Note <> '' then PutUtf8Line(Note, ckNote);
end;

{ the files the message Text names with @ as its context (AiPrompt.MentionContext), a note in the
  transcript for each }
function TAiChatWindow.MentionContext(const Text: string): string;
var
  Notes: TStringList;
  I: Integer;
begin
  Notes := TStringList.Create;
  try
    Result := AiPrompt.MentionContext(Text, Notes);
    for I := 0 to Notes.Count - 1 do PutUtf8Line(Notes[I], ckNote);
  finally
    Notes.Free;
  end;
end;

{ the input box's list: the commands whose names begin with Word after '/'; after '@' the files whose names hold
  Word - those that begin with it first -, each put in by its name, or by its path when two have that name }
procedure TAiChatWindow.FillCompletion(Trigger: Char; const Word: string; Values, Shown: TStrings);
var
  I, K, Same: Integer;
  C: TAiCommand;
  Files, LaterValues, LaterShown: TStringList;
  Name, Value, Folder: string;
begin
  if Trigger = '/' then
  begin
    if (Word = '') or (FCommands.Count = 0) then ReadCommands;
    for I := 0 to FCommands.Count - 1 do
    begin
      C := TAiCommand(FCommands[I]);
      if not SameText(Copy(C.Name, 1, Length(Word)), Word) then Continue;
      Values.Add(C.Name);
      Shown.Add('/' + C.Name + '   ' + Utf8ToIde(C.Description));
    end;
    Exit;
  end;
  Files := TStringList.Create;
  LaterValues := TStringList.Create;
  LaterShown := TStringList.Create;
  try
    MentionFiles(Files);
    for I := 0 to Files.Count - 1 do
    begin
      Name := ExtractFileName(Files[I]);
      if (Word <> '') and (Pos(LowerCase(Word), LowerCase(Name)) = 0) then Continue;
      Same := 0;
      for K := 0 to Files.Count - 1 do
        if SameText(ExtractFileName(Files[K]), Name) then Inc(Same);
      if Same > 1 then Value := MentionWord(DisplayPath(Files[I])) else Value := MentionWord(Name);
      { the folder after the name, where it is not the project's }
      Folder := ExtractFilePath(DisplayPath(Files[I]));
      if Folder <> '' then Folder := '   ' + Folder;
      if SameText(Copy(Name, 1, Length(Word)), Word) then
      begin
        Values.Add(Value);
        Shown.Add(Name + Folder);
      end
      else
      begin
        LaterValues.Add(Value);
        LaterShown.Add(Name + Folder);
      end;
    end;
    Values.AddStrings(LaterValues);
    Shown.AddStrings(LaterShown);
    while Values.Count > MaxMentionChoices do
    begin
      Values.Delete(Values.Count - 1);
      Shown.Delete(Shown.Count - 1);
    end;
  finally
    LaterShown.Free;
    LaterValues.Free;
    Files.Free;
  end;
end;

procedure TAiChatWindow.SetAskMode(Value: Boolean);
begin
  if Value = FAskMode then Exit;
  FAskMode := Value;
  if Value then
    PutLine('Ask mode: from now on the assistant only reads, explains and plans; it changes nothing.', ckNote)
  else
    PutLine('Agent mode: the assistant may change code again, each change shown to you first.', ckNote);
  FTranscript.ScrollToEnd;
  UpdateInfo;
end;

procedure TAiChatWindow.aAskModeExecute(Sender: TObject);
begin
  SetAskMode(not FAskMode);
end;

procedure TAiChatWindow.aAskModeUpdate(Sender: TObject);
begin
  aAskMode.Checked := FAskMode;
  aAskMode.Enabled := (FSession = nil) or not FSession.Busy;
end;

{ Ask mode left and the assistant told to carry out what it proposed }
procedure TAiChatWindow.aGoAheadExecute(Sender: TObject);
begin
  SetAskMode(False);
  SendText('Go ahead: carry out what you proposed.');
end;

procedure TAiChatWindow.aGoAheadUpdate(Sender: TObject);
begin
  aGoAhead.Enabled := FAskMode and (FSession <> nil) and not FSession.Busy and (FSession.LastResult = atrDone);
end;

{ the user's messages with words of their own under Edit and Resend, the newest first; none while the assistant
  works }
procedure TAiChatWindow.TranscriptMenuPopup(Sender: TObject);
var
  I, N, P: Integer;
  C: TAiConversation;
  S: string;
  Item: TMenuItem;
begin
  miEditResend.Clear;
  N := 0;
  if (FSession <> nil) and not FSession.Busy then
  begin
    C := FSession.Conversation;
    for I := C.Count - 1 downto 0 do
    begin
      if C[I].Role <> arUser then Continue;
      S := Trim(TypedText(C[I]));
      if S = '' then Continue;
      P := Pos(#10, S);
      if P > 0 then S := Copy(S, 1, P - 1) + ' ...';
      if Length(S) > 60 then S := TruncateUtf8(S, 60) + '...';
      Item := TMenuItem.Create(miEditResend);
      Item.Caption := StringReplace(Utf8ToIde(S), '&', '&&', [rfReplaceAll]);
      Item.Tag := I;
      Item.OnClick := EditItemClick;
      miEditResend.Add(Item);
      Inc(N);
      if N >= MaxEditListed then Break;
    end;
  end;
  miEditResend.Enabled := N > 0;
end;

procedure TAiChatWindow.EditItemClick(Sender: TObject);
begin
  GoOnFrom(TMenuItem(Sender).Tag);
end;

procedure TAiChatWindow.aForkChatExecute(Sender: TObject);
begin
  GoOnFrom(-1);
end;

procedure TAiChatWindow.aForkChatUpdate(Sender: TObject);
begin
  aForkChat.Enabled := (FSession <> nil) and not FSession.Busy and (FSession.Conversation.Count > 0);
end;

{ a new chat that goes on from before the user's message at Index - the message in the input box to change, its
  pictures attached again, what the assistant changed from it on (files, forms, options) put back if the user wants
  (else the assistant is told it stays) - or, for -1, from the whole chat; the chat of before stays saved. A message
  the user wrote after a turn that stopped in the middle (Stop, the pause after the tool rounds, the cost limit, an
  error) shares the message of the tool results before it (TAiSession.Send): only the user's part of it goes, from
  the first block after the tools' results and pictures. Its turn is the number of the user's typed blocks up to it,
  one a message sent (a message that took two after a failed request has two) }
procedure TAiChatWindow.GoOnFrom(Index: Integer);
var
  C: TAiConversation;
  M: TAiMessage;
  Header: TAiChatHeader;
  Mode: Boolean;
  Text, Note: string;
  Turn, I, K, Cut, Undoable: Integer;
  Files: TStringList;
  Others: TList;
  Pics: TAiMessage;
begin
  if (FSession = nil) or FSession.Busy then Exit;
  C := FSession.Conversation;
  if Index >= C.Count then Exit;
  SaveCurrentChat;
  Header := FChatHeader;
  Mode := FAskMode;
  Text := '';
  Files := TStringList.Create;
  Others := TList.Create;
  Pics := TAiMessage.Create(arUser);
  try
    if Index >= 0 then
    begin
      M := C[Index];
      Text := TypedText(M);
      { where the user's part begins, and its turn }
      Cut := 0;
      I := 0;
      while (I < M.Count) and not IsTyped(M[I]) do
      begin
        if M[I].Kind in [abToolResult, abImage] then Cut := I + 1;
        Inc(I);
      end;
      Turn := 1;
      for I := 0 to Index - 1 do
        if C[I].Role = arUser then
          for K := 0 to C[I].Count - 1 do
            if IsTyped(C[I][K]) then Inc(Turn);
      FSession.Checkpoints.FilesFrom(Turn, Files);
      FSession.Checkpoints.OthersFrom(Turn, Others);
      Undoable := 0;
      for I := 0 to Others.Count - 1 do
        if TAiCheckpoint(Others[I]).CanUndo then Inc(Undoable);
      if Files.Count + Undoable > 0 then
        case MessageBox(Handle, PChar(Format('From that message on the assistant changed %d file(s) and made %d ' +
          'other change(s) that can be put back (forms, options). Put them back as they were before it?'#13#10#13#10 +
          'No keeps them as they are now, and the assistant is told so.', [Files.Count, Undoable])), 'AI Assistant',
          MB_YESNOCANCEL or MB_ICONQUESTION) of
          IDCANCEL: Exit;
          IDYES:
            begin
              RevertChanges(Turn, '', nil);
              { what could not be put back stays }
              FSession.Checkpoints.FilesFrom(Turn, Files);
              Others.Clear;
              FSession.Checkpoints.OthersFrom(Turn, Others);
            end;
        end;
      for I := Cut to M.Count - 1 do
        if M[I].Kind = abImage then Pics.AddImage(M[I].Name, M[I].Text, M[I].Summary);
      if Cut = 0 then C.Truncate(Index)
      else
      begin
        C.Truncate(Index + 1);
        M.DeleteFrom(Cut);
      end;
      FSession.Checkpoints.Truncate(Turn);
      { a chat that goes on from its first message is named by the message sent then }
      if Index = 0 then Header.Title := '';
    end;
    FSession.Reloaded;
    ClearChat;
    FChatHeader := Header;
    FChatHeader.Created := Now;
    FAskMode := Mode;
    RenderConversation;
    if Files.Count + Others.Count > 0 then
    begin
      Note := 'In an earlier version of this chat you made these changes after this point; they stay as they are now:';
      for I := 0 to Files.Count - 1 do Note := Note + #10'  ' + IdeToUtf8(Files[I]);
      for I := 0 to Others.Count - 1 do Note := Note + #10'  ' + TAiCheckpoint(Others[I]).Title;
      FSession.AddNote(Note + #10'Read them again before you change them.');
    end;
    for I := 0 to Pics.Count - 1 do FPictures.AddImage(Pics[I].Name, Pics[I].Text, Pics[I].Summary);
    if Index >= 0 then
    begin
      Input.Text := NormalizeNewLines(Utf8ToIde(Text), #13#10);
      Input.SelStart := Input.GetTextLen;
      PutLine('Change your message and send it: a new chat goes on from here. The chat as it was stays in Chats.',
        ckNote);
      if FPictures.Count > 0 then PutLine(Format('%d picture(s) attached again.', [FPictures.Count]), ckNote);
      if Input.CanFocus then Input.SetFocus;
    end
    else
    begin
      PutLine('A copy of the chat goes on from here. The chat as it was stays in Chats.', ckNote);
      SaveCurrentChat;
    end;
  finally
    Pics.Free;
    Others.Free;
    Files.Free;
  end;
  FTranscript.ScrollToEnd;
  UpdateInfo;
end;

procedure TAiChatWindow.aFixErrorsExecute(Sender: TObject);
begin
  RunCommand(CmdFixErrors);
end;

procedure TAiChatWindow.aFixErrorsUpdate(Sender: TObject);
begin
  aFixErrors.Enabled := ((FSession = nil) or not FSession.Busy) and (ActiveProject <> nil);
end;

procedure TAiChatWindow.aSendExecute(Sender: TObject);
var
  T: string;
begin
  { the text stays in the box when it could not be sent (no API key ...) }
  T := Input.Text;
  if SendText(T) then Input.Clear;
end;

procedure TAiChatWindow.aSendUpdate(Sender: TObject);
begin
  aSend.Enabled := ((FSession = nil) or not FSession.Busy) and (Input.GetTextLen > 0);
end;

procedure TAiChatWindow.aStopExecute(Sender: TObject);
begin
  if FSession <> nil then FSession.Cancel;
end;

procedure TAiChatWindow.aStopUpdate(Sender: TObject);
begin
  aStop.Enabled := (FSession <> nil) and FSession.Busy;
end;

procedure TAiChatWindow.aContinueExecute(Sender: TObject);
begin
  if (FSession = nil) or not FSession.CanRetry then Exit;
  { past the cost limit: as much again }
  if FSession.LastResult = atrCostLimit then Inc(FCostRaises);
  if not ReadyToSend then Exit;
  FWorking := True;
  UpdateInfo;
  FSession.Retry;
end;

procedure TAiChatWindow.aContinueUpdate(Sender: TObject);
begin
  aContinue.Enabled := (FSession <> nil) and FSession.CanRetry and
    (FSession.LastResult in [atrError, atrCancelled, atrLimit, atrCostLimit, atrRefused]);
end;

procedure TAiChatWindow.aNewChatExecute(Sender: TObject);
begin
  if (FSession <> nil) and FSession.Busy then Exit;
  if FSession <> nil then FSession.Clear;
  ClearChat;
  UpdateInfo;
end;

procedure TAiChatWindow.aNewChatUpdate(Sender: TObject);
begin
  aNewChat.Enabled := (FSession = nil) or not FSession.Busy;
end;

procedure TAiChatWindow.aSettingsExecute(Sender: TObject);
var
  Was: string;
  EditList: Boolean;
begin
  Was := CurrentProvider.Id;
  if not TAiSettingsDialog.Execute(HarnessSettings, EditList) then Exit;
  FillProviders;
  if not SameText(SelectedProvider.Id, Was) then ProviderChanged
  else UpdateInfo;
  if EditList then EditProviderList;
end;

{ the user's list of providers in the IDE's editor, made from the one the assistant came with when
  there is none; a save applies it (AiCatalog's watch) }
procedure TAiChatWindow.EditProviderList;
begin
  MakeProviderFile;
  if not KitOpenFile(ProviderFile) then
    MessageBox(Handle, PChar('The list of providers could not be opened: ' + ProviderFile), 'AI Assistant',
      MB_OK or MB_ICONWARNING);
end;

procedure TAiChatWindow.aCopyExecute(Sender: TObject);
begin
  FTranscript.CopyToClipboard;
end;

procedure TAiChatWindow.aCopyUpdate(Sender: TObject);
begin
  aCopy.Enabled := (FTranscript <> nil) and FTranscript.HandleAllocated and FTranscript.HasSelection;
end;

procedure TAiChatWindow.aSelectAllExecute(Sender: TObject);
begin
  FTranscript.SelectAll;
end;

procedure TAiChatWindow.InputChange(Sender: TObject);
begin
  FCompletion.Changed;
end;

{ a click moved the caret: the list follows the word there }
procedure TAiChatWindow.InputClick(Sender: TObject);
begin
  FCompletion.Changed;
end;

{ Enter sends; Ctrl+Enter puts a line break in (the edit control's own Ctrl+Enter is a bare #10), Shift+Enter is
  the memo's own line break }
procedure TAiChatWindow.InputKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  K: Word;
begin
  FEatReturn := False;
  { the list of commands or files first: Enter chooses there }
  { a picture on the clipboard goes with the next message; text is pasted as ever }
  if (((Key = Ord('V')) and (Shift = [ssCtrl])) or ((Key = VK_INSERT) and (Shift = [ssShift]))) and PastePicture then
  begin
    Key := 0;
    Exit;
  end;
  K := Key;
  if FCompletion.KeyDown(Key, Shift) then
  begin
    FEatReturn := K = VK_RETURN;
    Exit;
  end;
  ChatKeyDown(Sender, Key, Shift);
  if Key <> VK_RETURN then Exit;
  if Shift = [ssCtrl] then
  begin
    FEatReturn := True;
    Key := 0;
    Input.SelText := #13#10;
  end
  else if Shift * [ssShift, ssCtrl, ssAlt] = [] then
  begin
    FEatReturn := True;
    Key := 0;
    aSend.Update;
    if aSend.Enabled then aSend.Execute;
  end;
end;

{ the character of an Enter handled in InputKeyDown: #13, or #10 with Ctrl }
procedure TAiChatWindow.InputKeyPress(Sender: TObject; var Key: Char);
begin
  if ((Key = #13) or (Key = #10)) and FEatReturn then Key := #0;
  FEatReturn := False;
end;

end.