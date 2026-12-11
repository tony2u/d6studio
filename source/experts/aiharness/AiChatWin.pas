{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiChatWin;

{ The harness's window: a dockable tool window of the IDE (DockForm.TDockableForm, registered
  with designide's desktop as the OTA demo's window is), laid out as a view of D6 Studio (AiUI):
  on the view's ground a tool bar - New Chat, Chats, Changes, Settings - in its own images (AiIcons.bmp:
  IntelliJ's), their captions beside them; the transcript and the input box, both in the code editor's font (Enter
  sends, Ctrl+Enter or Shift+Enter starts a new line), Attach, Stop and Send at the input box's bottom right, faded
  until the pointer is over them. The window's own status line (the kit's TKitStatusLine, in every IDE) holds the
  chat's tokens, how full the model's context window is and its estimated cost, and at its right as links the mode
  (Agent / Ask), the model (the providers: the next turn goes to the one chosen, with the whole conversation, and the
  transcript says so; not while the assistant works) and the effort, each dropping its menu. Continue, Go Ahead, Copy
  and the modes are on the transcript's menu too. Esc in the window stops the assistant while it works, as Stop. At 80% the
  transcript says so once (again only after it was below 70%). The conversation's events go into the transcript, a view of blocks (the kit's
  TAiBlockView, AiBlocks) in the code editor's font, as they stream in: the user's messages in cards with their
  actions (Copy, Edit, Retry), the answer's Markdown (AiMarkdown) - its code blocks in boxes with Copy and Insert at
  Cursor -, the reasoning folded into a line, the calls that read folded into one row that opens on them, each change
  in a row of its own opened on its lines (the result's Diff), notes and errors; while the assistant works a strip at
  its foot says what it does; after a turn that stopped short Continue, after an answer in Ask mode Go Ahead; an empty
  chat shows commands to begin with. The files they name are links that open the file
  in the IDE, at the line they give: the file a tool call works on, the places a tool's result lists (a line of them
  under its outcome) and the files the answer names that are there (AiMarkdown's NextTextPlace). Changes the assistant asks for
  are approved in TAiApproveDialog. Every chat is saved after each turn (AiChats); Chats lists the
  saved ones and reopens one - its transcript drawn again from its conversation, which goes on
  where it was. A chat is named by its first message until its model writes a title after the first answer
  (AiTitle); Rename This Chat gives it the user's own, which the model's never replace, and Regenerate Title asks
  the model again. The window follows the active project (an IDE notifier of its own): a project opened or made
  active while the assistant is idle and the message box empty brings its newest chat back (the transcript says so),
  else a new chat - Chats' Follow the Active Project turns it off -; an empty chat offers the project's chats, pinned
  ones first, above the suggestions for the selected code, and with no project the newest chats - one chosen opens its
  project too - and a new project's prompts. Chats lists the pinned chats, the active project's, then the others by
  the day they were last saved; Pin This Chat, Delete Old Chats (AiCleanChatsDlg). The window's caption carries the
  chat's title. Changes reviews the files the assistant changed (TAiChangesDialog) and puts them
  back as they were before a message: their editor buffers given the old text (an edit the IDE can
  undo), a file it made deleted, a file deleted made again; the assistant is told with the next
  message.
  The input box completes slash commands (AiCommands) and files named with @ (AiCompletion); a message
  that begins with a command sends its prompt, and every file it names with @ goes with it, read as
  read_file reads it. Ask mode (the composer's mode button, the transcript's menu) lets the assistant only read and plan - its other
  calls are not run (TAiSession.ReadOnly) - and Go Ahead leaves it with a message to carry the plan out.
  An empty chat's suggestion "Fix the project's compile errors" sends the command fix-errors, as the Messages view's menu does
  (AiWizard).
  A picture pasted into the input box (Ctrl+V, Shift+Insert) or a picture file dropped on it goes with the
  next message (AiImages); another file dropped on it is named with @. Edit and Resend (the transcript's
  menu) goes on from before one of your messages in a new chat, the message in the input box to change,
  and Fork Chat in a copy of the whole chat; the chat of before stays in Chats. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls, ComCtrls,
  ToolWin, ImgList, Menus, ActnList, Contnrs, DockForm, AiJson, AiCore, AiAgent, AiUI, AiBlocks, AiMarkdown, AiChats,
  AiCompletion, AiImages, AiHistory, AiTitle;

const
  ChatWindowSection = 'AiHarnessChat';

type
  TAiChatWindow = class(TDockableForm)
    TopBar: TPanel;
    Body: TPanel;
    MainBar: TToolBar;
    Sep0: TToolButton;
    NewChatButton: TToolButton;
    ChatsButton: TToolButton;
    Sep1: TToolButton;
    Sep2: TToolButton;
    ChangesButton: TToolButton;
    SettingsButton: TToolButton;
    Splitter: TSplitter;
    InputPanel: TPanel;
    ActionBar: TToolBar;
    AttachButton: TToolButton;
    StopButton: TToolButton;
    SendButton: TToolButton;
    Input: TMemo;
    FindPanel: TPanel;
    FindLine: TShape;
    FindCountLabel: TLabel;
    FindEdit: TEdit;
    FindBar: TToolBar;
    FindPreviousButton: TToolButton;
    FindNextButton: TToolButton;
    FindCloseButton: TToolButton;
    aFind: TAction;
    aFindPrevious: TAction;
    aFindNext: TAction;
    aFindClose: TAction;
    miFind: TMenuItem;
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
    aRenameChat: TAction;
    aRetitleChat: TAction;
    aPinChat: TAction;
    aFollowProject: TAction;
    aCleanChats: TAction;
    aAskMode: TAction;
    aMode: TAction;
    aModel: TAction;
    aEffort: TAction;
    aAgentMode: TAction;
    aAttach: TAction;
    aGoAhead: TAction;
    aForkChat: TAction;
    Icons: TImageList;
    IconsDisabled: TImageList;
    BarIcons: TImageList;
    BarIconsDisabled: TImageList;
    FadedIcons: TImageList;
    ProviderMenu: TPopupMenu;
    TranscriptMenu: TPopupMenu;
    miCopy: TMenuItem;
    miSelectAll: TMenuItem;
    miSep1: TMenuItem;
    miNewChat: TMenuItem;
    miChanges: TMenuItem;
    miContinue: TMenuItem;
    miSep2: TMenuItem;
    miAgentMode: TMenuItem;
    miAskMode: TMenuItem;
    miGoAhead: TMenuItem;
    miSep3: TMenuItem;
    miEditResend: TMenuItem;
    miForkChat: TMenuItem;
    EffortMenu: TPopupMenu;
    ModeMenu: TPopupMenu;
    miModeAgent: TMenuItem;
    miModeAsk: TMenuItem;
    ChatsMenu: TPopupMenu;
    aInputUndo: TAction;
    aInputCut: TAction;
    aInputCopy: TAction;
    aInputPaste: TAction;
    aInputDelete: TAction;
    aInputSelectAll: TAction;
    InputMenu: TPopupMenu;
    miInputUndo: TMenuItem;
    miInputSep1: TMenuItem;
    miInputCut: TMenuItem;
    miInputCopy: TMenuItem;
    miInputPaste: TMenuItem;
    miInputDelete: TMenuItem;
    miInputSep2: TMenuItem;
    miInputSelectAll: TMenuItem;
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
    procedure aRenameChatExecute(Sender: TObject);
    procedure aRetitleChatExecute(Sender: TObject);
    procedure aRetitleChatUpdate(Sender: TObject);
    procedure aPinChatExecute(Sender: TObject);
    procedure aPinChatUpdate(Sender: TObject);
    procedure aFollowProjectExecute(Sender: TObject);
    procedure aFollowProjectUpdate(Sender: TObject);
    procedure aCleanChatsExecute(Sender: TObject);
    procedure aAskModeExecute(Sender: TObject);
    procedure aAskModeUpdate(Sender: TObject);
    procedure aAgentModeExecute(Sender: TObject);
    procedure aAgentModeUpdate(Sender: TObject);
    procedure aModeExecute(Sender: TObject);
    procedure aModeUpdate(Sender: TObject);
    procedure aModelExecute(Sender: TObject);
    procedure aModelUpdate(Sender: TObject);
    procedure aEffortExecute(Sender: TObject);
    procedure aEffortUpdate(Sender: TObject);
    procedure aAttachExecute(Sender: TObject);
    procedure aAttachUpdate(Sender: TObject);
    procedure aGoAheadExecute(Sender: TObject);
    procedure aGoAheadUpdate(Sender: TObject);
    procedure aFindExecute(Sender: TObject);
    procedure aFindPreviousExecute(Sender: TObject);
    procedure aFindNextExecute(Sender: TObject);
    procedure aFindCloseExecute(Sender: TObject);
    procedure aFindMatchUpdate(Sender: TObject);
    procedure FindEditChange(Sender: TObject);
    procedure FindEditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure aForkChatExecute(Sender: TObject);
    procedure aForkChatUpdate(Sender: TObject);
    procedure TranscriptMenuPopup(Sender: TObject);
    procedure InputChange(Sender: TObject);
    procedure InputClick(Sender: TObject);
    procedure InputKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure InputKeyPress(Sender: TObject; var Key: Char);
    procedure InputEditExecute(Sender: TObject);
    procedure InputEditUpdate(Sender: TObject);
  private
    FView: TAiBlockView;         // the transcript
    FStatus: TKitStatusLine;      // the status line: the text, and the mode, model and effort as links
    FMarkdown: TAiMarkdown;
    FSession: TAiSession;
    FApprover: TAiApprover;
    FEatReturn: Boolean;
    FWorking: Boolean;
    FContextWarned: Boolean;
    FInstructionFiles: string;    // the project's instruction files the chat was last told of, a line each
    FTrustAsked: TStringList;     // the settings files asked about ('file*hash'), each once in the window's life
    FChatFile: string;            // where the chat is saved ('' until its first turn ends)
    FChatHeader: TAiChatHeader;   // its title, project and start
    FTitleThread: TAiTitleThread; // the request of a chat's title running (nil: none)
    FTitleDone: TAiTitleThread;   // ... the one that ended, freed by the next one or the window (its own OnTerminate)
    FTitleAsked: Boolean;         // ... Regenerate Title asked for it: its outcome is shown
    FIdeNotifier: Integer;        // the IDE's notifier of the window (projects opened, closed, made active; -1 none)
    FFollowed: string;            // the active project the window last followed ('' none)
    FFollowStarted: Boolean;      // ... it followed one (or none) once
    FFollowOn: Boolean;           // ... the setting FollowProject
    FRecent: TObjectList;         // the chats an empty chat offers (TAiChatInfo)
    FWelcomeMade: Boolean;        // the empty chat's offer is made ...
    FWelcomeFor: string;          // ... for this project ('' none)
    FChatPinned: Boolean;         // the chat shown is pinned
    FChatList: TObjectList;       // the saved chats the Chats menu lists (TAiChatInfo)
    FSaveFailed: Boolean;         // the transcript said once that the chat could not be saved
    FCompletion: TAiCompletionList;  // the input box's list of commands and files
    FCommands: TObjectList;       // the slash commands (TAiCommand), read when a list or a message needs them
    FAskMode: Boolean;            // the next messages in Ask mode
    FCostRaises: Integer;         // how often Continue let the chat go past its cost limit
    FPictures: TAiMessage;        // the pictures that go with the next message (its abImage blocks)
    FUnsent: TList;               // the cards of the messages sent while the assistant works, not yet taken
    FHistory: TAiInputHistory;    // the messages sent, for Up and Down in the box
    FTurnTick: Cardinal;          // when the turn began (GetTickCount)
    FTurnBase: TAiUsage;          // the session's usage then
    FRecalling: Boolean;          // the box shows a message of the history: no edit of the user's
    FAnswer: TAiViewBlock;           // the answer's text the Markdown goes into (nil: its next text begins one)
    FAnswerBreak: Boolean;        // ... a line break held back: it goes in before more text comes
    FLinked: Integer;             // ... its paragraphs whose files are links already
    FCode: TAiViewBlock;             // the code block the Markdown is in (nil: none)
    FTable: TAiViewBlock;            // the table the Markdown is in (nil: none)
    FTableRows: Integer;          // its rows so far
    FCellMd: TAiMarkdown;         // a cell's inline Markdown (bold, code) ...
    FCell: TAiLayout;            // ... into this cell
    FCellBold: Boolean;           // a header's cell
    FCodeBreak: Boolean;
    FThinking: TAiViewBlock;         // the reasoning shown as it comes
    FTurnEffort: string;          // the effort the turn runs with ('' a provider without levels)
    FInputWant: Integer;          // the input panel's height as designed, then as the splitter left it (Resize)
    FPlacingButtons: Boolean;     // PlaceInputButtons sets the bar's bounds: its own resizes then are not followed
    FTools: TAiViewBlock;            // the row of the tool calls that follow one another (nil: the next call begins one)
    FTool: TAiViewBlock;             // the running call's row
    FTurnEnd: TAiViewBlock;          // the buttons after a turn: Continue, Go Ahead
    FWelcome: TAiViewBlock;          // what an empty chat shows
    FTodos: TAiBlockView;        // the assistant's task list (update_todos), above the input box while it has one
    FChips: TAiBlockView;        // the next message's attachments, right above the input box while it has some
    FAsking: TAiViewBlock;           // the row whose change waits for the user's answer (ApproveInline)
    FAnswerId: Integer;           // ... the button chosen, 0 while none is
    FAgentRows: array of TAiViewBlock;   // the running run_agents call's agents' rows, by number (0 unused)
    FAgentTools: array of TAiViewBlock;  // ... each one's running call's row (nil: none)
    procedure ChatKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure AgentEvent(Event: TAiEvent);
    procedure EndAgents;
    procedure FreePictures;
    function ClipboardPicture: Boolean;
    function PastePicture: Boolean;
    procedure DropFiles(Drop: THandle);
    procedure EditItemClick(Sender: TObject);
    function GoOnFrom(Index: Integer): Boolean;
    function SessionBusy: Boolean;
    function CanContinue: Boolean;
    function CanGoAhead: Boolean;
    procedure BeginWork;
    function NewBlock(Style: TAiBlockStyle; const Data: string; EndText: Boolean = True): TAiViewBlock;
    procedure FillCompletion(Trigger: Char; const Word: string; Values, Shown: TStrings);
    procedure ReadCommands;
    function CommandContext(const Utf8: string): string;
    function MentionContext(const Text: string): string;
    procedure SetAskMode(Value: Boolean);
    procedure InitLook;
    procedure UpdateInstructions;
    procedure PutSettingsProblems(Problems: TStrings);
    function RecallHistory(Key: Word): Boolean;
    procedure ShowGuide;
    procedure PutMarkdown(const Utf8: string);
    procedure RunFind(Step: Integer);
    function FindKey(Key: Word): Boolean;
    procedure PutTurnStats(const Stats: TAiTurnStats; const Model: string; C: TAiConversation);
    procedure EndTurnStats(S: TAiSession);
    procedure CallUser;
    function MessageContext(const Text: string): string;
    procedure SendWhileBusy(const Text: string);
    procedure PutBackUnsent(Session: TObject);
    procedure TrustSettingsFile(Block: TAiViewBlock);
    procedure InitIcons;
    function ThinkingText: WideString;
    procedure ApplyColours;
    procedure FillProviders;
    function CurrentProvider: TAiProvider;
    function ProviderItem(P: TAiProvider): TMenuItem;
    procedure ProviderItemClick(Sender: TObject);
    procedure EffortItemClick(Sender: TObject);
    procedure ProviderChanged;
    procedure TakeSelectedProvider;
    function ReadyToSend: Boolean;
    procedure ProvidersReloaded(Sender: TObject);
    procedure EditProviderList;
    function EscapeStops: Boolean;
    procedure ShowStatus(const S: string);
    procedure CMShowingChanged(var Message: TMessage); message CM_SHOWINGCHANGED;
    procedure WMFollowProject(var Message: TMessage); message WM_APP + 1;
    procedure OpenRecentChat(Index: Integer);
    procedure UpdateCaption;
    procedure CheckContext;
    procedure NeedSession;
    procedure MarkdownRun(const Text: WideString; Style: TAiMdStyle);
    procedure MarkdownFence(Open: Boolean; const Info: WideString);
    procedure MarkdownTableRow(const Row: WideString);
    procedure CellRun(const Text: WideString; Style: TAiMdStyle);
    procedure PutText(Layout: TAiLayout; const Text: WideString; Font: TAiFont; Tone: TAiTone; Ground: TAiGround;
      var Pending: Boolean);
    procedure LinkAnswer(Final: Boolean);
    procedure EndAnswer;
    procedure PutNote(const Text: WideString);
    procedure PutNoteUtf8(const Utf8: string);
    procedure PutErrorUtf8(const Utf8: string);
    function PutUser(const Utf8: string; Index: Integer): TAiViewBlock;
    procedure BeginReasoning;
    procedure EndReasoning(Timed: Boolean);
    procedure BeginTool(Tools: TAiToolList; const Name, Detail: string; Input: TJson);
    procedure EndTool(const Summary: string; IsError: Boolean; const Output, Diff: string);
    procedure PutServerBlock(Kind: TAiBlockKind; const Name, Text, Summary: string; IsError: Boolean);
    procedure PutTurnEnd;
    procedure ShowWelcome;
    procedure HideWelcome;
    procedure InsertCode(const Code: WideString);
    procedure ShowTodos(Input: TJson);
    procedure PlaceInputButtons;
    procedure ActionBarResized(Sender: TObject);
    procedure StripResized(Sender: TObject);
    function NewStrip: TAiBlockView;
    function StripsBottom: Integer;
    procedure UpdateChips;
    procedure ChipButton(Sender: TObject; Block: TAiViewBlock; Id: Integer);
    function CanAskIn(Row: TAiViewBlock): Boolean;
    function WaitForAnswer(Row: TAiViewBlock; const Work: string): Integer;
    function ApproveInline(Tool: TAiTool; Change: TAiChangePreview; Kind: TAiApprovalKind;
      out Reason: string): TAiApproval;
    function AskInline(const Question: string; Answers: TStrings; out Answer: string; out Own: Boolean): Boolean;
    procedure ViewButton(Sender: TObject; Block: TAiViewBlock; Id: Integer);
    procedure ViewAction(Sender: TObject; Block: TAiViewBlock; Id: Integer);
    procedure TranscriptLinkClick(Sender: TObject; const Target: string);
    procedure UpdateInfo;
    procedure ClearChat;
    procedure SaveCurrentChat;
    function CanTitle: Boolean;
    procedure StartTitle(Asked: Boolean);
    procedure TitleDone(Sender: TObject);
    procedure StopTitle;
    procedure ChatItemClick(Sender: TObject);
    procedure RenderConversation;
    function UndoChange(C: TAiCheckpoint; out Problem: string): Boolean;
    function RevertChanges(FromTurn: Integer; const FileName: string; Change: TAiCheckpoint): Boolean;
    procedure SplitterMoved(Sender: TObject);
    procedure FitInputPanel;
  protected
    procedure CreateWnd; override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { sends Text (an IDE string) as the user's message - while the assistant works, to it at its next step -; False
      when it was not sent }
    function SendText(const Text: string): Boolean;
    { S (the window owns it) the chat's session in place of the one it has, which is not working (the self-test's
      scripted one) }
    procedure UseSession(S: TAiSession);
    { H (the window owns it) the history of the message box in place of the one it has (the self-test's scratch one) }
    procedure UseHistory(H: TAiInputHistory);
    { the slash command Name (without the slash) sent as a message, as if typed }
    function RunCommand(const Name: string): Boolean;
    { the project's settings files the user has not trusted yet asked about in the transcript (before each turn) }
    procedure AskSettingsTrust;
    { the saved chat FileName in place of the one shown, as Chats opens it; not while the assistant works }
    procedure OpenChat(const FileName: string);
    { the active project followed (ChatFollowsProjects), when it is another than the one followed last: its newest
      chat shown - a new chat when it has none, or with no project open -, unless the assistant works or the message
      box holds a message; the IDE's notifier posts it }
    procedure FollowProject;
    { a session's event in the transcript (the window's session's OnEvent; the self-test's session's too) }
    procedure SessionEvent(Sender: TObject; Event: TAiEvent);
    { Files (IDE strings) with the next message, as Attach and a drop give them: pictures attached, any other file
      named with @ at the caret }
    procedure AttachFiles(Files: TStrings);
    { the settings of the window's look taken again - the colour scheme, the conversation's font, the icons drawn for
      them (after Settings' OK) }
    procedure LookChanged;
    property Session: TAiSession read FSession;
    { the status line: the chat's figures, and the mode, the model and the effort as links }
    property Status: TKitStatusLine read FStatus;
    { the window's approver: it asks in the transcript (ApproveInline) }
    property Approver: TAiApprover read FApprover;
    { the assistant's task list above the input box }
    { the task list's row (Tasks, how many are done), whose children are the tasks; nil: no list }
    function FindTodosRow: TAiViewBlock;
    property Todos: TAiBlockView read FTodos;
    { the next message's attachments, above the input box }
    property Chips: TAiBlockView read FChips;
    { a picture that goes with the next message (pasted, dropped, attached), shown among its attachments }
    procedure AddPicture(const Image: TAiImage);
    property Transcript: TAiBlockView read FView;
  end;

var
  AiChatWindow: TAiChatWindow;
  { the window follows the active project (TAiChatWindow.FollowProject); the self-test turns it off }
  ChatFollowsProjects: Boolean = True;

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
  ShellAPI, Dialogs, ToolsAPI, DeskUtil, AiCodeTools, AiText, AiHost, AiCatalog, AiIde, AiPrompt, AiApproveDlg, AiSettingsDlg,
  AiChangesDlg, AiProjectTools, AiCommands, AiAgents, Clipbrd, AiRules, AiCommandTools, AiInline, AiRemote, AiTitleDlg, AiCleanChatsDlg;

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
  aiChatList = 7;                 // aiChatList: Delphi 6 refuses a name a used unit has (AiChats)
  aiChanges = 8;
  aiAssistant = 9;                // View | AI Assistant, in the IDE's image list (ChatWindowImage)
  aiFixErrors = 10;               // no command shows it now (the cell stays in the bitmap)
  aiAskMode = 11;
  aiGoAhead = 12;
  aiAttach = 13;
  aiFindPrevious = 14;
  aiFindNext = 15;
  aiFindClose = 16;

  { the commands' images (AiIcons.bmp's cells), in the order of the actions' ImageIndex in the .dfm }
  IconCells: array[0..14] of Integer = (aiNewChat, aiStop, aiContinue, aiSettings, aiSend, aiCopy,
    aiSelectAll, aiChatList, aiChanges, aiAskMode, aiGoAhead, aiAttach, aiFindPrevious, aiFindNext, aiFindClose);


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

  { the project's repository, linked after an empty chat's title }
  RepositoryUrl = 'https://github.com/tony2u/d6studio';

  { the lines of a tool's result its row shows opened, at most, and their characters at most }
  MaxResultLines = 30;
  MaxResultLineChars = 300;

  { the transcript's buttons (TAiBlockView.OnButton): a code block's, the turn's end, a change's question (Allow ...
    Edit Text; btnStopped: Stop's answer), the assistant's question (btnAnswer + an answer's index, Other), the
    suggestions of an empty chat (btnCommand + their index); its blocks' actions (OnAction) }
  btnCopyCode = 1;
  btnInsertCode = 2;
  btnContinue = 3;
  btnGoAhead = 4;
  btnAllow = 10;
  btnAllowAll = 11;
  btnDeny = 12;
  btnEditText = 13;
  btnStopped = 14;
  btnRemember = 15;
  btnTrust = 16;
  btnTrustLater = 17;
  btnOther = 19;
  { the Data of a question of trust: this, then the settings file's name }
  TrustBlockData = 'trust:';
  btnAnswer = 20;
  btnCommand = 100;
  btnRecentChat = 200;
  btnNewProject = 300;
  actCopy = 1;
  actEdit = 2;
  actRetry = 3;

  { what an empty chat offers: with no project open the newest chats at most (the pinned ones besides) and the prompts
  of a new project; with one its newest chats at most (its pinned ones besides) }
  MaxRecentChats = 5;
  MaxProjectChats = 3;
  NewProjectCaptions: array[0..2] of string = ('Create a new VCL application', 'Create a console application',
    'Create a package');
  NewProjectPrompts: array[0..2] of string = (
    'Create a new VCL application with a main form. Ask me what it is for and where to save it first.',
    'Create a new console application. Ask me what it should do and where to save it first.',
    'Create a new package. Ask me what it should contain and where to save it first.');

  { the window's name: its message boxes' title, a new chat's heading }
  AssistantTitle = 'AI Assistant';

  { what an empty chat suggests: the built-in commands (AiCommands) and their captions }
  SuggestedCommands: array[0..6] of string = ('explain', 'fix', 'review', 'document', 'tests', 'fix-errors', 'agents');
  SuggestedCaptions: array[0..6] of string = ('Explain the selected code', 'Find and fix bugs in it',
    'Review it', 'Document it', 'Write unit tests for it', 'Fix the project''s compile errors',
    'Review the project with sub-agents');

type
  { the IDE's file notifications: a project opened, closed or made active - the window follows it once the IDE is done
    (a message posted) }
  TChatIdeNotifier = class(TNotifierObject, IOTAIDENotifier)
  private
    FWindow: TAiChatWindow;
  public
    procedure FileNotification(NotifyCode: TOTAFileNotification; const FileName: string; var Cancel: Boolean);
    procedure BeforeCompile(const Project: IOTAProject; var Cancel: Boolean); overload;
    procedure AfterCompile(Succeeded: Boolean); overload;
  end;

  TChatApprover = class(TAiApprover)
  private
    FWindow: TAiChatWindow;
  public
    function Approve(Tool: TAiTool; Change: TAiChangePreview; Kind: TAiApprovalKind;
      out Reason: string): TAiApproval; override;
    function Ask(const Question: string; Answers: TStrings; out Answer: string; out Own: Boolean): Boolean; override;
  end;

  { files dropped on the input box: the window takes them (a window made again takes drops again) }
  TInputDropHook = class(TKitWindowHook)
  private
    FWindow: TAiChatWindow;
  protected
    procedure Hook(var Message: TMessage); override;
  public
    constructor Create(AControl: TWinControl);
  end;

  { the find's keys - Ctrl+F, F3, Shift+F3 - taken in a control of the window before the IDE's own commands get them }
  TFindKeysHook = class(TKitWindowHook)
  private
    FWindow: TAiChatWindow;
  protected
    procedure Hook(var Message: TMessage); override;
  end;

procedure TFindKeysHook.Hook(var Message: TMessage);
begin
  if (Message.Msg = CN_KEYDOWN) and FWindow.FindKey(TWMKey(Message).CharCode) then
  begin
    Message.Result := 1;
    Exit;
  end;
  CallOld(Message);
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

{ the answer, and in the transcript what Allow all allows from now on; Always Allow has the tool remember the call }
{ a saved chat as Chats and an empty chat list it (an IDE string): its title cut, with its project and when it was
  last saved where the list's group does not say so }
function ChatCaption(Info: TAiChatInfo; WithProject, WithDate: Boolean): string;
begin
  { cut at a character, not inside one }
  Result := Utf8ToIde(TruncateUtf8(Info.Title, 60));
  if Length(Info.Title) > 60 then Result := Result + '...';
  if Result = '' then Result := '(untitled)';
  if WithProject and (Info.Project <> '') then Result := Result + KitDot + ExtractFileName(Info.Project);
  if WithDate then Result := Result + KitDot + FormatDateTime('ddddd t', Info.Updated);
end;

{ ---------------------------------------------------------------- TChatIdeNotifier }

procedure TChatIdeNotifier.FileNotification(NotifyCode: TOTAFileNotification; const FileName: string;
  var Cancel: Boolean);
begin
  if (NotifyCode in [ofnActiveProjectChanged, ofnFileOpened, ofnFileClosing]) and (FWindow <> nil) and
    ChatFollowsProjects and FWindow.HandleAllocated then
    PostMessage(FWindow.Handle, WM_APP + 1, 0, 0);
end;

procedure TChatIdeNotifier.BeforeCompile(const Project: IOTAProject; var Cancel: Boolean);
begin
end;

procedure TChatIdeNotifier.AfterCompile(Succeeded: Boolean);
begin
end;

function TChatApprover.Approve(Tool: TAiTool; Change: TAiChangePreview; Kind: TAiApprovalKind;
  out Reason: string): TAiApproval;
begin
  if FWindow <> nil then Result := FWindow.ApproveInline(Tool, Change, Kind, Reason)
  else Result := TAiApproveDialog.Execute(Tool, Change, Kind, Reason);
  if FWindow = nil then Exit;
  if Result = aaAllowAll then
    FWindow.PutNote('All ' + ApprovalKindText(Kind) + ' are allowed without asking for the rest of this chat.')
  else if Result = aaRemember then
    FWindow.PutNoteUtf8(Tool.Remember(Change));
end;

function TChatApprover.Ask(const Question: string; Answers: TStrings; out Answer: string; out Own: Boolean): Boolean;
begin
  if FWindow <> nil then Result := FWindow.AskInline(Question, Answers, Answer, Own)
  else Result := inherited Ask(Question, Answers, Answer, Own);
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
  Result := KitIdeImage(AiIconsResource, aiAssistant, 'D6Studio.AiHarness.Assistant');
end;

{ UTF-8 as the transcript's text: UTF-16 with #13 line ends (its paragraphs) }
function Wide(const Utf8: string): WideString;
begin
  Result := Utf8ToWide(NormalizeNewLines(Utf8, #13));
end;

{ an IDE string as the transcript's text (Wide) }
function WideIde(const S: string): WideString;
begin
  Result := Wide(IdeToUtf8(S));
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

{ a count of tokens in short: 850, 18.2k, 1.2M }
function ShortCount(N: Int64): string;
begin
  if N < 1000 then Result := IntToStr(N)
  else if N < 1000000 then Result := PointNumber(N / 1000, 1) + 'k'
  else Result := PointNumber(N / 1000000, 1) + 'M';
end;

{ tokens as the status line and a turn's line say them: '1,800 in, 110 out, 2,400 cached' (Short: '1.8k in ...') }
function TokensText(InTokens, OutTokens, Cached: Int64; Short: Boolean): string;
begin
  if Short then
    Result := Format('%s in, %s out, %s cached', [ShortCount(InTokens), ShortCount(OutTokens), ShortCount(Cached)])
  else
    Result := Format('%s in, %s out, %s cached', [Thousands(InTokens), Thousands(OutTokens), Thousands(Cached)]);
end;

{ a rough cost as the status line says it: '$0.06' }
function CostText(Cost: Double): string;
begin
  Result := '$' + DollarText(Cost);
end;

{ a turn's length: 42 s, 2 min 5 s }
function DurationText(Seconds: Integer): string;
begin
  if Seconds < 60 then Result := Format('%d s', [Seconds])
  else Result := Format('%d min %d s', [Seconds div 60, Seconds mod 60]);
end;

{ the line under a turn's last answer: its time and tokens - as the status line says them: in, out, cached -, its
  model when it is another than ModelBefore's }
function TurnStatsText(const Stats: TAiTurnStats; const Model, ModelBefore: string): string;
begin
  Result := DurationText(Stats.Seconds) + KitDot + TokensText(Stats.InTokens, Stats.OutTokens, Stats.CachedTokens, True);
  if (Model <> '') and (Model <> ModelBefore) then Result := Result + KitDot + Model;
end;

{ the model of C's first answer ('' none) }
function FirstModel(C: TAiConversation): string;
var
  I: Integer;
begin
  for I := 0 to C.Count - 1 do
    if (C[I].Role = arAssistant) and (C[I].Model <> '') then
    begin
      Result := C[I].Model;
      Exit;
    end;
  Result := '';
end;

{ C's last answer (nil none) }
function LastAnswerOf(C: TAiConversation): TAiMessage;
var
  I: Integer;
begin
  for I := C.Count - 1 downto 0 do
    if C[I].Role = arAssistant then
    begin
      Result := C[I];
      Exit;
    end;
  Result := nil;
end;

{ how full the model's context window is, in percent (the window known) }
function ContextPercent(S: TAiSession): Int64;
begin
  Result := S.ContextTokens * 100 div S.ContextWindow;
end;

{ ---------------------------------------------------------------- TAiChatWindow }

constructor TAiChatWindow.Create(AOwner: TComponent);
var
  N: TChatIdeNotifier;
begin
  inherited;
  { before OnCreate (OldCreateOrder is False): TDockableForm.FormCreate reads Dockable from this
    section of DeskUtil.IDEIniFile }
  DeskSection := ChatWindowSection;
  AutoSave := True;
  FApprover := TChatApprover.Create;
  TChatApprover(FApprover).FWindow := Self;
  FChatList := TObjectList.Create(True);
  FRecent := TObjectList.Create(True);
  FFollowOn := HarnessSettings.ReadBool(FollowProjectName, True);
  FIdeNotifier := -1;
  FCommands := TObjectList.Create(True);
  FTrustAsked := TStringList.Create;
  FPictures := TAiMessage.Create(arUser);
  FUnsent := TList.Create;
  FHistory := TAiInputHistory.Create(HistoryFile);
  FMarkdown := TAiMarkdown.Create;
  FCellMd := TAiMarkdown.Create;
  FCellMd.OnRun := CellRun;
  FMarkdown.OnRun := MarkdownRun;
  FMarkdown.OnFence := MarkdownFence;
  FMarkdown.OnTableRow := MarkdownTableRow;
  InitLook;
  UpdateInfo;
  AddProvidersListener(ProvidersReloaded);
  WatchProviderFile;
  N := TChatIdeNotifier.Create;
  N.FWindow := Self;
  FIdeNotifier := (BorlandIDEServices as IOTAServices).AddNotifier(N);
end;

destructor TAiChatWindow.Destroy;
begin
  RemoveProvidersListener(ProvidersReloaded);
  if FIdeNotifier >= 0 then (BorlandIDEServices as IOTAServices).RemoveNotifier(FIdeNotifier);
  StopTitle;
  FreeAndNil(FTitleDone);
  FreeAndNil(FRecent);
  FreeAndNil(FSession);
  FreeAndNil(FApprover);
  FreeAndNil(FMarkdown);
  FreeAndNil(FCellMd);
  FreeAndNil(FChatList);
  FreeAndNil(FCompletion);
  FreeAndNil(FCommands);
  FreeAndNil(FTrustAsked);
  FreeAndNil(FPictures);
  FreeAndNil(FUnsent);
  FreeAndNil(FHistory);
  inherited;
end;

{ the colour scheme - first, while the controls have the colours of the .dfm, which the scheme keeps -, the IDE's
  fonts (the form laid out for the UI font), the transcript and the task list (not standard controls: made here, not in
  the .dfm) with a terminal's marks, the icons, the tool bars' look, the status line, the providers, the input's
  hint; the colours again for the controls made here }
procedure TAiChatWindow.InitLook;
begin
  { the status line at the foot - made first: the colours leave it out - with the mode, the model and the effort as
    links }
  FStatus := KitNewStatusLine(Self);
  FStatus.LowerCaseLinks := True;
  FStatus.AddLink(aMode);
  FStatus.AddLink(aModel);
  FStatus.AddLink(aEffort);
  ApplyColours;
  KitUseIdeFont(Self);
  FView := TAiBlockView.Create(Self);
  FView.Markers := True;
  FView.Align := alClient;
  FView.PopupMenu := TranscriptMenu;
  FView.NewTextCaption := 'New lines';
  FView.OnLinkClick := TranscriptLinkClick;
  FView.OnButton := ViewButton;
  FView.OnAction := ViewAction;
  FView.OnKeyDown := ChatKeyDown;
  FView.Parent := Body;
  { the task list: a view of the same kind, between the transcript and the splitter while there is a list }
  FTodos := NewStrip;
  { the attachments: one more, under the task list, right above the splitter }
  FChips := NewStrip;
  FChips.OnButton := ChipButton;
  InitIcons;
  { the bar does not wrap (Wrapable False): laid out for a smaller UI font (Delphi 6's), the form
    makes it narrower than its buttons, which would wrap into rows the top bar hides }
  KitFrameView(TopBar, MainBar, Body, [Splitter]);
  { Attach, Stop and Send over the input box's bottom right corner, the box's text seen through them }
  KitFlatToolBar(ActionBar);
  AiSeeThroughBar(ActionBar, Input);
  PlaceInputButtons;
  ActionBar.OnResize := ActionBarResized;
  { the message box half as high as the .dfm lays it out (FitInputPanel: never under two lines) }
  FInputWant := InputPanel.Height - Input.Height div 2;
  Splitter.OnMoved := SplitterMoved;
  FitInputPanel;
  FillProviders;
  KitCueText(Input, 'Ask the assistant about your code; / for a command, @ for a file');
  FCompletion := TAiCompletionList.Create(Input, Body);
  FCompletion.OnFill := FillCompletion;
  TInputDropHook.Create(Input).FWindow := Self;
  TFindKeysHook.Create(Input).FWindow := Self;
  TFindKeysHook.Create(FView).FWindow := Self;
  TFindKeysHook.Create(FindEdit).FWindow := Self;
  KitFlatToolBar(FindBar);
  ApplyColours;
  ShowWelcome;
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

{ what the composer's model button shows of P: the model its settings give it, else its name }
function ModelText(P: TAiProvider): string;
begin
  if P = nil then
  begin
    Result := 'No provider';
    Exit;
  end;
  Result := P.ModelSetting(HarnessSettings);
  if Result = '' then Result := P.DisplayName;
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
    Item.Caption := KitMenuCaption(ProviderText(AiProvider(I)));
    Item.Tag := KitNativeInt(AiProvider(I));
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
  if SessionBusy then
  begin
    UpdateInfo;
    Exit;
  end;
  B := NewBackend;
  try
    S := 'Provider: ' + ProviderText(B.Provider);
    PutNote(WideIde(S));
    if not B.Ready(Problem) then PutNoteUtf8(Problem);
  finally
    { the session owns the backend from here on }
    if FSession <> nil then FSession.SetBackend(B) else B.Free;
  end;
  FView.ScrollToEnd;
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
    PutErrorUtf8(Problem);
    Exit;
  end;
  ApplySessionSettings(FSession, FCostRaises + 1);
  FSession.ReadOnly := FAskMode;
  UpdateInstructions;
  AskSettingsTrust;
end;

{ what is wrong in the settings files, each said once in the transcript }
procedure TAiChatWindow.PutSettingsProblems(Problems: TStrings);
var
  I: Integer;
begin
  for I := 0 to Problems.Count - 1 do
    if FTrustAsked.IndexOf(Problems[I]) < 0 then
    begin
      FTrustAsked.Add(Problems[I]);
      PutErrorUtf8('A settings file was not taken as it is: ' + IdeToUtf8(Problems[I]) + '.');
    end;
end;

{ before a turn: the project's own tools as the settings files give them now, what is wrong in those files, and each
  of the project's files that would let the assistant run commands without asking, runs hooks or adds tools, and that
  the user has not trusted as it is now, asked about once in the transcript - Trust This File or Not Now; until it is
  trusted its allow list, hooks and tools are left out (AiRules) }
procedure TAiChatWindow.AskSettingsTrust;
var
  Rules: TAiRules;
  ProjectFile, F, Key: string;
  I: Integer;
  B: TAiViewBlock;
begin
  Rules := TAiRules.Create;
  try
    LoadProjectRules(Rules, '', ProjectFile);
    if FSession <> nil then UpdateProjectTools(FSession.Tools, Rules.Problems);
    PutSettingsProblems(Rules.Problems);
    for I := 0 to Rules.Untrusted.Count - 1 do
    begin
      F := Rules.Untrusted[I];
      Key := F + '*' + SettingsFileHash(F);
      if FTrustAsked.IndexOf(Key) >= 0 then Continue;
      FTrustAsked.Add(Key);
      EndAnswer;
      B := FView.Add(ksPlain);
      B.Data := TrustBlockData + F;
      B.Body.Add(Wide('The project''s settings file ' + IdeToUtf8(F) + ' would let the assistant do this without ' +
        'asking:'), kfText, ktText);
      B.Body.Add(#13);
      B.Body.Add(Wide(StringReplace(TrimRight(SettingsSummary(F)), #10, #13, [rfReplaceAll])), kfCode, ktText);
      B.Body.Add(#13);
      B.Body.Add('It came with the project: until you trust it as it is now, its commands are asked about, its ' +
        'hooks do not run and its tools are left out.', kfItalic, ktGrey);
      B.AddButton('Trust This File', btnTrust, True);
      B.AddButton('Not Now', btnTrustLater);
      B.Changed;
    end;
  finally
    Rules.Free;
  end;
end;

{ Trust This File: the file as it is now trusted (AiHost's TrustedSettings) }
procedure TAiChatWindow.TrustSettingsFile(Block: TAiViewBlock);
var
  F: string;
begin
  F := Copy(Block.Data, Length(TrustBlockData) + 1, MaxInt);
  TrustSettings(F, True);
  Block.ClearButtons;
  Block.Changed;
  PutNoteUtf8('Trusted: ' + IdeToUtf8(F) + '. Its allow list and hooks apply from now on, its tools from your next message, until it changes.');
end;

{ the provider catalog changed: the providers, their models and what the chat's backend knows }
procedure TAiChatWindow.ProvidersReloaded(Sender: TObject);
begin
  FillProviders;
  TakeSelectedProvider;
  UpdateInfo;
end;

{ A run as its control runs it: its state updated first, run only when enabled; True when it ran }
function RunAction(A: TAction): Boolean;
begin
  A.Update;
  Result := A.Enabled;
  if Result then A.Execute;
end;

{ Esc stops the assistant while it works, as Stop does; True when it did }
function TAiChatWindow.EscapeStops: Boolean;
begin
  Result := RunAction(aStop);
end;

{ the keys of the transcript and of the input box }
procedure TAiChatWindow.ChatKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_ESCAPE) and (Shift = []) and EscapeStops then Key := 0;
end;

{ the commands in the window's own images (not the IDE's): the bars' in the window's colours, the menus' in the IDE's;
  without the resource, captions }
procedure TAiChatWindow.InitIcons;
begin
  KitBitmapIcons(Actions, [MainBar, ActionBar, FindBar], [TranscriptMenu, ProviderMenu, ChatsMenu, ModeMenu], AiIconsResource, IconCells, Icons,
    IconsDisabled, BarIcons, BarIconsDisabled);
  { Attach, Stop and Send in the input box: faded until the pointer is over them }
  AiFadeBarImages(ActionBar, FadedIcons, AiIconsResource, IconCells, 45);
end;

{ the window in the dark or the light colours as the setting Colours chooses (light by default), the controls made since included (the bars'
  icons follow a change: InitIcons), the conversation and the input box in the font of the settings FontName and
  FontSize (JetBrains Mono 9 by default, else Consolas); the tool bar at the top and the status line keep the IDE's }
procedure TAiChatWindow.ApplyColours;
var
  Name: string;
  Size: Integer;
begin
  ReadConversationFont(HarnessSettings, Name, Size);
  { the size box's (Default): 9, not the code editor's size }
  if Size <= 0 then Size := ConversationFontSize;
  AiSetScheme(Self, ColourScheme(ColoursDark(HarnessSettings.ReadString(ColoursName, '')), Name, Size),
    [TopBar, FStatus]);
end;

procedure TAiChatWindow.LookChanged;
begin
  ApplyColours;
  InitIcons;
end;

procedure TAiChatWindow.NeedSession;
begin
  if FSession = nil then UseSession(NewSession);
end;

procedure TAiChatWindow.UseHistory(H: TAiInputHistory);
begin
  FHistory.Free;
  FHistory := H;
end;

procedure TAiChatWindow.UseSession(S: TAiSession);
begin
  FreeAndNil(FSession);
  FSession := S;
  FSession.OnEvent := SessionEvent;
  FSession.Approver := FApprover;
end;

{ ---------------------------------------------------------------- the transcript's blocks }

{ S with its tabs as four spaces each }
function TabsToSpaces(const S: WideString): WideString;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    if S[I] = #9 then Result := Result + '    ' else Result := Result + S[I];
end;

{ a note: grey and italic; notes that follow one another are one block }
procedure TAiChatWindow.PutNote(const Text: WideString);
var
  B: TAiViewBlock;
begin
  if Text = '' then Exit;
  EndAnswer;
  B := FView.LastBlock;
  if (B = nil) or (B.Data <> 'note') then
  begin
    B := FView.Add(ksPlain);
    B.Data := 'note';
  end
  else B.Body.Add(#13);
  B.Body.Add(Text, kfItalic, ktGrey);
  B.Changed;
end;

procedure TAiChatWindow.PutNoteUtf8(const Utf8: string);
begin
  PutNote(Wide(Utf8));
end;

{ an error: a block of its own, in red beside a red bar }
procedure TAiChatWindow.PutErrorUtf8(const Utf8: string);
var
  B: TAiViewBlock;
begin
  if Utf8 = '' then Exit;
  EndAnswer;
  B := FView.Add(ksAlert);
  B.Data := 'error';
  B.Body.Add(Wide(Utf8), kfText, ktError);
  B.Changed;
end;

{ the user's message (UTF-8) in a card, with its actions; Index: its message in the conversation (Edit and Resend,
  Retry) }
function TAiChatWindow.PutUser(const Utf8: string; Index: Integer): TAiViewBlock;
begin
  Result := NewBlock(ksCard, 'user');
  Result.Tag := Index;
  Result.Marker := kmPrompt;
  Result.SpaceBefore := 16;
  Result.Body.Add(Wide(Utf8));
  Result.AddAction('Copy', actCopy);
  Result.AddAction('Edit', actEdit);
  Result.AddAction('Retry', actRetry);
  Result.Changed;
end;

{ Text at the end of Layout, a line break at its end held back (Pending) until more text comes: a paragraph's text
  never ends in an empty paragraph }
procedure TAiChatWindow.PutText(Layout: TAiLayout; const Text: WideString; Font: TAiFont; Tone: TAiTone;
  Ground: TAiGround; var Pending: Boolean);
var
  S: WideString;
begin
  S := Text;
  if S = '' then Exit;
  if Pending then
  begin
    S := #13 + S;
    Pending := False;
  end;
  if S[Length(S)] = #13 then
  begin
    SetLength(S, Length(S) - 1);
    Pending := True;
  end;
  Layout.Add(S, Font, Tone, Ground);
end;

{ 'Thinking', with the turn's effort where the provider has levels and one is chosen: 'Thinking with high effort' }
function TAiChatWindow.ThinkingText: WideString;
begin
  Result := 'Thinking';
  if (FTurnEffort <> '') and not SameText(FTurnEffort, 'default') then
    Result := Result + WideString(' with ' + FTurnEffort + ' effort');
end;

{ the reasoning as it comes: a row that opens on it, grey and italic }
procedure TAiChatWindow.BeginReasoning;
begin
  FThinking := NewBlock(ksRow, 'thinking');
  FThinking.Started := GetTickCount;
  FThinking.Header.Add(ThinkingText, kfText, ktGrey);
  FThinking.Changed;
end;

{ ... and how long it took (Timed), else only that it was there }
procedure TAiChatWindow.EndReasoning(Timed: Boolean);
var
  Secs: Cardinal;
begin
  if FThinking = nil then Exit;
  FThinking.Header.Clear;
  if Timed then
  begin
    Secs := (GetTickCount - FThinking.Started + 500) div 1000;
    if Secs < 1 then Secs := 1;
    FThinking.Header.Add(WideString(Format('Thought for %d s', [Secs])), kfText, ktGrey);
  end
  else FThinking.Header.Add('Thought', kfText, ktGrey);
  FThinking.Changed;
  FThinking := nil;
end;

{ what a tool's name says it does, for the row of the calls that follow one another: 0 it reads, 1 it searches, 2 it
  lists, 3 anything else }
const
  ToolKinds = 6;

function ToolKind(const Name: string): Integer;
begin
  if KitStartsWith(Name, 'read_') then Result := 0
  else if KitStartsWith(Name, 'search_') or KitStartsWith(Name, 'find_') then Result := 1
  else if KitStartsWith(Name, 'list_') then Result := 2
  else if Name = 'web_search' then Result := 4
  else if Name = 'fetch_url' then Result := 5
  else Result := 3;
end;

{ the row of calls Row as one line - Read 3 files, searched twice, ran 1 tool - and its glyph: running while one runs,
  failed when one failed }
procedure SetToolsHeader(Row: TAiViewBlock);
const
  One: array[0..ToolKinds - 1] of string = ('read 1 file', 'searched once', 'listed once', 'ran 1 tool',
    'searched the web once', 'read 1 web page');
  Many: array[0..ToolKinds - 1] of string = ('read %d files', 'searched %d times', 'listed %d times', 'ran %d tools',
    'searched the web %d times', 'read %d web pages');
var
  Counts: array[0..ToolKinds - 1] of Integer;
  I: Integer;
  S: string;
  Running, Failed: Boolean;
begin
  for I := 0 to ToolKinds - 1 do Counts[I] := 0;
  Running := False;
  Failed := False;
  for I := 0 to Row.ChildCount - 1 do
  begin
    Inc(Counts[ToolKind(Row.Children[I].Data)]);
    case Row.Children[I].Glyph of
      kyRunning: Running := True;
      kyFailed: Failed := True;
    end;
  end;
  S := '';
  for I := 0 to ToolKinds - 1 do
    if Counts[I] > 0 then
    begin
      if S <> '' then S := S + ', ';
      if Counts[I] = 1 then S := S + One[I] else S := S + Format(Many[I], [Counts[I]]);
    end;
  if S <> '' then S := UpperCase(Copy(S, 1, 1)) + Copy(S, 2, MaxInt);
  Row.Header.Clear;
  Row.Header.Add(WideString(S), kfText, ktGrey);
  if Running then Row.Glyph := kyRunning
  else if Failed then Row.Glyph := kyFailed
  else Row.Glyph := kyOk;
  Row.Changed;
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

{ Row as a tool call's while it runs: its glyph, its line - the tool, what it works on (Detail), its file a link (Input's) }
procedure PutCallLine(Row: TAiViewBlock; const Name, Detail: string; Input: TJson);
var
  FileName, Shown: WideString;
  Target: string;
  P: Integer;
begin
  Row.Data := Name;
  Row.Glyph := kyRunning;
  ToolPlace(Input, FileName, Target);
  Row.Header.Add(Wide(Name), kfText, ktText);
  if Detail = '' then Exit;
  Shown := FirstLine(Wide(Detail), 120);
  Row.Header.Add('  ', kfText, ktGrey);
  P := 0;
  if (FileName <> '') and (Target <> '') then P := Pos(FileName, Shown);
  if P > 0 then
  begin
    Row.Header.Add(Copy(Shown, 1, P - 1), kfText, ktGrey);
    Row.Header.Add(FileName, kfText, ktAccent, kgNone, Target);
    Row.Header.Add(Copy(Shown, P + Length(FileName), MaxInt), kfText, ktGrey);
  end
  else Row.Header.Add(Shown, kfText, ktGrey);
end;

{ A tool call: a change (asked first) as a row of its own, open to show its diff when it is made; the calls that only
  read in one row, Read 3 files ..., that opens on them (Tools: the session's, which tell them apart). Its line: the
  tool, what it works on - its file a link -, and once it ended its outcome }
procedure TAiChatWindow.BeginTool(Tools: TAiToolList; const Name, Detail: string; Input: TJson);
var
  Tool: TAiTool;
  IsChange: Boolean;
  Row: TAiViewBlock;
begin
  EndAnswer;
  HideWelcome;
  if FThinking <> nil then EndReasoning(True);
  IsChange := False;
  Tool := nil;
  if Tools <> nil then Tool := Tools.Find(Name);
  if (Tool <> nil) and (Input <> nil) then
    try
      IsChange := Tool.AsksFirst(Input);
    except
      IsChange := False;
    end;
  { run_agents, open on its agents' rows, and ask_user, open on its question: rows of their own too }
  if (Name = RunAgentsToolName) or (Name = AskToolName) then IsChange := True;
  if IsChange then
  begin
    FTools := nil;
    Row := FView.Add(ksRow);
  end
  else
  begin
    if (FTools = nil) or (FView.LastBlock <> FTools) then
    begin
      FTools := FView.Add(ksRow);
      FTools.Data := 'tools';
    end;
    Row := FTools.AddChild(ksRow);
  end;
  PutCallLine(Row, Name, Detail, Input);
  Row.Expanded := IsChange;
  FTool := Row;
  if Name = TodoToolName then ShowTodos(Input);
  if Row.Parent <> nil then SetToolsHeader(Row.Parent);
  Row.Changed;
  FView.SetWorkText(Wide('Running ' + Name));
end;

{ One line of links under a tool's line: the places the lines of its result begin with (Name(12): ... - search hits,
  references, diagnostics, compiler messages), each once, as Name(12) - the first MaxPlacesShown files that are
  there -, then how many more there are }
procedure AddResultPlaces(L: TAiLayout; const Output: string);
var
  Lines, Seen: TStringList;
  Place: TAiTextPlace;
  Files, Labels: array[0..MaxPlacesShown - 1] of string;
  Shown, Tried, More, I: Integer;
  F, Key: string;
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
      Labels[Shown] := FileNamePart(WideToUtf8(Place.Name)) + '(' + IntToStr(Place.Line) + ')';
      Inc(Shown);
    end;
  finally
    Seen.Free;
    Lines.Free;
  end;
  if Shown = 0 then Exit;
  L.Add(#13);
  for I := 0 to Shown - 1 do
  begin
    if I > 0 then L.Add('  ', kfSmall, ktGrey);
    L.Add(Utf8ToWide(Labels[I]), kfSmall, ktAccent, kgNone, Files[I]);
  end;
  if More > 0 then L.Add(WideString(Format('  ... and %d more', [More])), kfSmall, ktGrey);
end;

{ a line of code in Row's framed body, on Ground: Mark ('' none) in MarkTone before Text in Tone }
procedure AddCodeLine(Row: TAiViewBlock; Ground: TAiGround; const Mark: WideString; MarkTone: TAiTone;
  const Text: WideString; Tone: TAiTone);
begin
  Row.Body.NewPara(0, Ground, True);
  if Mark <> '' then Row.Body.Add(Mark, kfCode, MarkTone);
  if Text <> '' then Row.Body.Add(Text, kfCode, Tone);
end;

{ a change's lines (AiChats.ChangeDiffText) as Row's body, on their grounds, and with Counts (a change made) their counts
  on its line }
procedure PutDiff(Row: TAiViewBlock; const Diff: string; Counts: Boolean);
var
  L: TStringList;
  I, Added, Removed: Integer;
  S: string;
  Text: WideString;
begin
  L := TStringList.Create;
  try
    L.Text := Diff;
    Added := 0;
    Removed := 0;
    Row.BodyFramed := True;
    for I := 1 to L.Count - 1 do
    begin
      S := L[I];
      if S = '' then Continue;
      Text := TabsToSpaces(Utf8ToWide(Copy(S, 2, MaxInt)));
      case S[1] of
        '+':
          begin
            Inc(Added);
            AddCodeLine(Row, kgAdded, '+ ', ktOk, Text, ktText);
          end;
        '-':
          begin
            Inc(Removed);
            AddCodeLine(Row, kgRemoved, '- ', ktError, Text, ktText);
          end;
        '@':
          if Text = '' then AddCodeLine(Row, kgNone, '', ktGrey, '  ...', ktGrey)
          else AddCodeLine(Row, kgNone, '', ktGrey, WideString('  ... ' + Copy(S, 2, MaxInt) + ' more lines'), ktGrey);
      else
        AddCodeLine(Row, kgNone, '', ktGrey, '  ' + Text, ktGrey);
      end;
    end;
    if Counts and (Added > 0) then Row.Header.Add(WideString('  +' + IntToStr(Added)), kfText, ktOk);
    if Counts and (Removed > 0) then Row.Header.Add(WideString('  ') + WideChar($2212) + WideString(IntToStr(Removed)), kfText,
      ktError);
  finally
    L.Free;
  end;
end;

{ the first lines of a tool's result as Row's body, in the code's font }
procedure PutResult(Row: TAiViewBlock; const Output: string);
var
  L: TStringList;
  I: Integer;
  S: WideString;
begin
  L := TStringList.Create;
  try
    L.Text := Output;
    Row.BodyFramed := True;
    for I := 0 to L.Count - 1 do
    begin
      if I = MaxResultLines then
      begin
        AddCodeLine(Row, kgNone, '', ktGrey, WideString(Format('... %d more lines', [L.Count - I])), ktGrey);
        Break;
      end;
      S := TabsToSpaces(Utf8ToWide(L[I]));
      if Length(S) > MaxResultLineChars then S := Copy(S, 1, MaxResultLineChars) + '...';
      AddCodeLine(Row, kgNone, '', ktGrey, S, ktGrey);
    end;
  finally
    L.Free;
  end;
end;

{ Row's outcome on its line after a dot - Text (UTF-16) grey, or red with its glyph a failure's when IsError -, its glyph
  a success's otherwise }
procedure PutOutcome(Row: TAiViewBlock; const Text: WideString; IsError: Boolean);
var
  Tone: TAiTone;
begin
  if IsError then
  begin
    Row.Glyph := kyFailed;
    Tone := ktError;
  end
  else
  begin
    Row.Glyph := kyOk;
    Tone := ktGrey;
  end;
  Row.Header.Add(WideString('  ') + WideChar($00B7) + WideString('  ') + Text, kfText, Tone);
end;

{ Row of a call that ended (the chat's or a sub-agent's): its outcome (UTF-8 Summary), what the approval showed gone -
  the change made open on its lines, else the result's first lines folded under it, the places it lists linked }
procedure FinishCall(Row: TAiViewBlock; const Summary: string; IsError: Boolean; const Output, Diff: string);
begin
  PutOutcome(Row, FirstLine(Wide(Summary), 200), IsError);
  Row.Body.Clear;
  Row.ClearButtons;
  if Diff <> '' then PutDiff(Row, Diff, True)
  { run_agents with its agents' rows: they show the reports }
  else if (Row.Data = RunAgentsToolName) and (Row.ChildCount > 0) then Row.Expanded := True
  else
  begin
    Row.Expanded := False;
    if Output <> '' then PutResult(Row, Output);
  end;
  AddResultPlaces(Row.Header, Output);
  Row.Changed;
end;

{ the running call's outcome (UTF-8 Summary; Output: its result's text, Diff: the change it made) }
{ a call of a tool the provider runs itself (web_search) as the harness's own calls are shown: its row begun - and
  ended at once when the call is its own result (Summary) -, or the open row ended by its result (Text: its lines) }
procedure TAiChatWindow.PutServerBlock(Kind: TAiBlockKind; const Name, Text, Summary: string; IsError: Boolean);
begin
  if Kind = abServerCall then
  begin
    BeginTool(nil, Name, Text, nil);
    if Summary <> '' then EndTool(Summary, IsError, '', '');
  end
  else
    EndTool(Summary, IsError, Text, '');
end;

procedure TAiChatWindow.EndTool(const Summary: string; IsError: Boolean; const Output, Diff: string);
var
  Row: TAiViewBlock;
begin
  Row := FTool;
  FTool := nil;
  if Row = nil then Exit;
  FinishCall(Row, Summary, IsError, Output, Diff);
  if Row.Parent <> nil then SetToolsHeader(Row.Parent);
  FView.SetWorkText('Working');
end;

{ after a turn: Continue when it stopped short, Go Ahead after an answer in Ask mode }
procedure TAiChatWindow.PutTurnEnd;
begin
  if FTurnEnd <> nil then FView.Remove(FTurnEnd);
  FTurnEnd := nil;
  if FSession = nil then Exit;
  if CanContinue then
  begin
    FTurnEnd := FView.Add(ksPlain);
    FTurnEnd.AddButton('Continue', btnContinue, True);
  end
  else if CanGoAhead then
  begin
    FTurnEnd := FView.Add(ksPlain);
    FTurnEnd.AddButton('Go Ahead', btnGoAhead, True);
  end;
end;

{ an empty chat: the assistant, the project and the provider, what to do, and commands to begin with }
procedure TAiChatWindow.ShowWelcome;
var
  I: Integer;
  S, Project: string;
  P: TAiProvider;
begin
  if ActiveProject <> nil then Project := KitProjectFile(ActiveProject) else Project := '';
  if FWelcome = nil then
  begin
    FWelcome := FView.Add(ksPlain);
    FWelcome.Data := 'welcome';
    FWelcome.ButtonPlace := kbColumn;
    FWelcomeMade := False;
  end;
  { the offer made again only when it changes: the status line shows the welcome again at every update }
  if not FWelcomeMade or not SameText(Project, FWelcomeFor) then
  begin
    FWelcomeMade := True;
    FWelcomeFor := Project;
    FWelcome.ClearButtons;
    ListChats(FRecent);
    if Project <> '' then
    begin
      { the project's chats, pinned ones first, then what to do with the selected code }
      PickChats(FRecent, Project, MaxProjectChats);
      for I := 0 to FRecent.Count - 1 do
        FWelcome.AddButton(WideIde(ChatCaption(TAiChatInfo(FRecent[I]), False, True)), btnRecentChat + I);
      for I := 0 to High(SuggestedCommands) do FWelcome.AddButton(WideString(SuggestedCaptions[I]), btnCommand + I);
    end
    else
    begin
      PickChats(FRecent, '', MaxRecentChats);
      for I := 0 to FRecent.Count - 1 do
        FWelcome.AddButton(WideIde(ChatCaption(TAiChatInfo(FRecent[I]), True, True)), btnRecentChat + I);
      for I := 0 to High(NewProjectCaptions) do FWelcome.AddButton(WideString(NewProjectCaptions[I]), btnNewProject + I);
    end;
  end;
  P := CurrentProvider;
  if P <> nil then S := ProviderText(P) else S := 'No provider';
  if ActiveProject <> nil then S := ExtractFileName(KitProjectFile(ActiveProject)) + KitDot + S;
  FWelcome.Header.Clear;
  FWelcome.Header.Add(AssistantTitle, kfTitle, ktText);
  FWelcome.Header.Add('   ', kfSmall, ktGrey);
  FWelcome.Header.Add(RepositoryUrl, kfSmall, ktAccent, kgNone, RepositoryUrl);
  FWelcome.Header.Add(#13 + WideIde(S), kfText, ktGrey);
  FWelcome.Body.Clear;
  if Project = '' then
    FWelcome.Body.Add('No project is open. Go on with a recent chat - its project opens with it -, have a new ' +
      'project made, or ask anything about Delphi. Enter sends, Shift+Enter starts a new line.', kfText, ktGrey)
  else
    FWelcome.Body.Add('Ask about your code or have it changed: every change is shown to you first. Type / for a ' +
      'command and @ to attach a file; Enter sends, Shift+Enter starts a new line. For larger work it can hand ' +
      'independent tasks to up to four sub-agents that work at the same time.', kfText, ktGrey);
  FWelcome.Changed;
end;

procedure TAiChatWindow.HideWelcome;
begin
  if FWelcome = nil then Exit;
  FView.Remove(FWelcome);
  FWelcome := nil;
end;

function TAiChatWindow.FindTodosRow: TAiViewBlock;
begin
  Result := nil;
  if (FTodos.BlockCount > 0) and (FTodos.Blocks[0].ChildCount > 0) then Result := FTodos.Blocks[0].Children[0];
end;

{ The assistant's task list (update_todos' Input) above the input box, under a line: a card with a row - Tasks, how
  many are done - that opens on the tasks, each with the glyph of its state, when the user opens it; a list the
  assistant updates stays as the user left it, and closes once all are done. Not shown without tasks }
procedure TAiChatWindow.ShowTodos(Input: TJson);
var
  L, T: TJson;
  Card, Row, Item: TAiViewBlock;
  I, Total, Done: Integer;
  S: string;
  Open: Boolean;
begin
  if Input = nil then Exit;
  L := Input.Arr('todos');
  if L = nil then Exit;
  { open only when the user opened it: a list the assistant updates keeps that }
  Card := FindTodosRow;
  Open := (Card <> nil) and Card.Expanded;
  FTodos.BeginUpdate;
  try
    FTodos.Clear;
    Card := FTodos.Add(ksCard);
    Card.Data := 'todos';
    Row := Card.AddChild(ksRow);
    for I := 0 to L.Count - 1 do
    begin
      T := L.Item(I);
      if not T.IsObject then Continue;
      S := T.Str('status');
      Item := Row.AddChild(ksRow);
      Item.Data := S;
      if S = TodoCompleted then
      begin
        Item.Glyph := kyOk;
        Item.Header.Add(Wide(T.Str('content')), kfText, ktGrey);
      end
      else
      begin
        if S = TodoInProgress then Item.Glyph := kyRunning else Item.Glyph := kyPending;
        Item.Header.Add(Wide(T.Str('content')), kfText, ktText);
      end;
    end;
    Row.Header.Add('Tasks', kfBold, ktText);
    Row.Header.Add(WideString('  ' + TodoProgress(Input)), kfText, ktGrey);
    CountTodos(Input, Total, Done);
    Row.Expanded := Open and (Done < Total);
  finally
    FTodos.EndUpdate;
  end;
  { above the splitter, which sizes the input box (and the attachments): the bottom-aligned controls lie in the order of
    their bottom edges }
  if not FTodos.Visible then FTodos.Top := StripsBottom - FTodos.Height - 1;
  FTodos.Visible := Total > 0;
  StripResized(FTodos);
end;

{ a strip above the input box (the task list, the attachments): a view of blocks of the transcript's kind, hidden
  until it shows something, as high as it shows (StripResized) }
function TAiChatWindow.NewStrip: TAiBlockView;
begin
  Result := TAiBlockView.Create(Self);
  Result.Visible := False;
  Result.Align := alBottom;
  Result.Height := 40;
  Result.TopLine := True;
  Result.EvenMargins := True;
  Result.Markers := True;
  Result.OnContentResize := StripResized;
  Result.OnKeyDown := ChatKeyDown;
  Result.Parent := Body;
end;

{ where a strip shown above the input box goes: above the attachments when they show, else above the splitter }
function TAiChatWindow.StripsBottom: Integer;
begin
  if FChips.Visible then Result := FChips.Top else Result := Splitter.Top;
end;

{ a picture's chip: 'Picture 640 x 480' }
function PictureChip(B: TAiBlock): string;
begin
  Result := StringReplace(B.Summary, 'a picture, ', 'Picture ', []);
end;

{ a size in bytes in short: 512 bytes, 12 KB, 1.2 MB }
function SizeText(Bytes: Int64): string;
begin
  if Bytes < 1024 then Result := Format('%d bytes', [Bytes])
  else if Bytes < 1024 * 1024 then Result := Format('%d KB', [(Bytes + 512) div 1024])
  else Result := PointNumber(Bytes / (1024 * 1024), 1) + ' MB';
end;

{ a file's chip: its name and size (an IDE string) }
function FileChip(const F: string): string;
var
  SR: TSearchRec;
begin
  Result := ExtractFileName(F);
  if FindFirst(F, faAnyFile and not faDirectory, SR) = 0 then
  begin
    Result := Result + KitDot + SizeText(SR.Size);
    FindClose(SR);
  end;
end;

const
  { the chips' ids: a picture's, a file's, each plus its index }
  ChipPicture = 1;
  ChipFile = 1000;

{ the next message's attachments as chips above the input box - its pictures, the files it names with @ (AiPrompt.
  ListMentions) -, each with its x, which takes it away (ChipButton); hidden without any }
procedure TAiChatWindow.UpdateChips;
var
  Names, Files: TStringList;
  B: TAiViewBlock;
  I: Integer;
begin
  Names := TStringList.Create;
  Files := TStringList.Create;
  try
    ListMentions(Input.Text, Names, Files);
    FChips.BeginUpdate;
    try
      FChips.Clear;
      if FPictures.Count + Files.Count > 0 then
      begin
        B := FChips.Add(ksPlain);
        B.Data := 'attachments';
        for I := 0 to FPictures.Count - 1 do
          B.AddButton(Wide(PictureChip(FPictures[I])) + '  ' + WideChar($D7), ChipPicture + I);
        for I := 0 to Files.Count - 1 do B.AddButton(WideIde(FileChip(Files[I])) + '  ' + WideChar($D7), ChipFile + I);
      end;
    finally
      FChips.EndUpdate;
    end;
    if not FChips.Visible and (FChips.BlockCount > 0) then FChips.Top := Splitter.Top - FChips.Height - 1;
    FChips.Visible := FChips.BlockCount > 0;
    StripResized(FChips);
  finally
    Files.Free;
    Names.Free;
  end;
end;

{ a chip's x: its picture taken away, or its file's @ name taken out of the message (with a space after it) }
procedure TAiChatWindow.ChipButton(Sender: TObject; Block: TAiViewBlock; Id: Integer);
var
  Names, Files: TStringList;
  At, Len: Integer;
  S: string;
begin
  if Id >= ChipFile then
  begin
    Names := TStringList.Create;
    Files := TStringList.Create;
    try
      S := Input.Text;
      ListMentions(S, Names, Files);
      if Id - ChipFile >= Names.Count then Exit;
      At := Integer(Names.Objects[Id - ChipFile]);
      Len := Length(Names[Id - ChipFile]) + 1;
      if (At < Length(S)) and (S[At + 1] = '"') then Inc(Len, 2);
      if (At + Len <= Length(S)) and (S[At + Len] = ' ') then Inc(Len);
      Input.SelStart := At - 1;
      Input.SelLength := Len;
      Input.SelText := '';
    finally
      Files.Free;
      Names.Free;
    end;
  end
  else if Id - ChipPicture < FPictures.Count then
  begin
    FPictures.Delete(Id - ChipPicture);
    UpdateChips;
  end;
  if Input.CanFocus then Input.SetFocus;
end;

{ Attach, Stop and Send over the input box's bottom right corner, as far from the panel's edges as the box (its
  BorderWidth), on top of it: the text runs under them and shows through them (AiSeeThroughBar). The bar as high as its buttons - the form laid out for a
  smaller UI font (Delphi 6's) makes it lower, not the buttons -; its anchors keep it in the corner }
procedure TAiChatWindow.PlaceInputButtons;
var
  H: Integer;
begin
  if FPlacingButtons then Exit;
  FPlacingButtons := True;
  try
    H := AiToolButtonsHeight(ActionBar);
    ActionBar.SetBounds(InputPanel.ClientWidth - InputPanel.BorderWidth - ActionBar.Width,
      InputPanel.ClientHeight - InputPanel.BorderWidth - H, ActionBar.Width, H);
    ActionBar.BringToFront;
  finally
    FPlacingButtons := False;
  end;
end;

{ the bar's size changed by itself - an auto-sized bar keeps its left edge, so wider buttons (an IDE that evens its
  tool buttons' cells after the window is made, D6 Studio) would push it past the corner: placed again }
procedure TAiChatWindow.ActionBarResized(Sender: TObject);
begin
  PlaceInputButtons;
end;

{ a strip above the input box (the task list, the attachments) as high as it shows, at most a third of the window's
  body; its bottom edge stays, so that it stays where it is among them (the bottom-aligned controls lie in the order
  of their edges) }
procedure TAiChatWindow.StripResized(Sender: TObject);
var
  V: TAiBlockView;
  H: Integer;
begin
  V := TAiBlockView(Sender);
  H := V.ContentHeight;
  if H > Body.ClientHeight div 3 then H := Body.ClientHeight div 3;
  if (H > 0) and (V.Height <> H) then V.SetBounds(V.Left, V.Top + V.Height - H, V.Width, H);
end;

{ Row (a call's) can ask the user in the transcript: it is there, shown, and no other row waits for an answer }
function TAiChatWindow.CanAskIn(Row: TAiViewBlock): Boolean;
begin
  Result := (Row <> nil) and (FAsking = nil) and Showing;
end;

{ Row, with its buttons, waits for one of them to be clicked (ViewButton), as a modal dialog waits; the work strip says
  Work meanwhile. Stop, the window going or the IDE closing answer btnStopped. The button's id }
function TAiChatWindow.WaitForAnswer(Row: TAiViewBlock; const Work: string): Integer;
begin
  Row.Glyph := kyAsk;
  Row.Expanded := True;
  Row.Changed;
  FView.SetWorkText(Wide(Work));
  FView.ScrollToEnd;
  CallUser;
  FAsking := Row;
  FAnswerId := 0;
  try
    while FAnswerId = 0 do
    begin
      Application.HandleMessage;
      if Application.Terminated or (csDestroying in ComponentState) then FAnswerId := btnStopped;
    end;
  finally
    FAsking := nil;
  end;
  Row.ClearButtons;
  Row.Glyph := kyRunning;
  FView.SetWorkText('Working');
  Result := FAnswerId;
end;

{ The assistant's question (ask_user) in the row of its call: the question, a button per answer (the recommended one
  first) - side by side when they fit on one line, else one under the other (kbAuto) - and Other, which takes the input box's text as the user's own answer (the box emptied). False: the window
  cannot ask (the call's row is not shown, another question waits) or the user stopped }
function TAiChatWindow.AskInline(const Question: string; Answers: TStrings; out Answer: string;
  out Own: Boolean): Boolean;
var
  Row: TAiViewBlock;
  I, Id: Integer;
begin
  Answer := '';
  Own := False;
  Result := False;
  Row := FTool;
  if not CanAskIn(Row) then Exit;
  Row.Body.Clear;
  Row.BodyFramed := False;
  Row.Body.Add(Wide(Question), kfText, ktText);
  Row.Body.Add(#13);
  Row.Body.Add('Or write an answer of your own in the message box and click Other.', kfItalic, ktGrey);
  Row.ButtonPlace := kbAuto;
  for I := 0 to Answers.Count - 1 do Row.AddButton(Wide(Answers[I]), btnAnswer + I, I = 0);
  Row.AddButton('Other', btnOther);
  Id := WaitForAnswer(Row, 'Waiting for your answer');
  Row.ButtonPlace := kbRow;
  if (Id >= btnAnswer) and (Id < btnAnswer + Answers.Count) then
  begin
    Answer := Answers[Id - btnAnswer];
    Result := True;
  end
  else if Id = btnOther then
  begin
    Answer := IdeToUtf8(Trim(Input.Text));
    Input.Clear;
    Own := True;
    Result := True;
  end;
end;

{ A change asked for in the transcript, in the row of its call: what it will do - its lines, else what the action does
  and its notes - and Allow, Allow all of its kind, Deny and, where its text can be changed, Edit Text... (the approval
  dialog, which has it). The answer is waited for here, as a modal dialog waits; Stop, the window going or the IDE
  closing deny it. A text in the input box when Deny is chosen goes to the model as the reason, and the box is
  emptied. Without the call's row (a session the window does not show) the dialog asks }
function TAiChatWindow.ApproveInline(Tool: TAiTool; Change: TAiChangePreview; Kind: TAiApprovalKind;
  out Reason: string): TAiApproval;
var
  Row: TAiViewBlock;
begin
  Reason := '';
  { a sub-agent's call asks in its row, under the agent's }
  if (FApprover.Agent > 0) and (FApprover.Agent < Length(FAgentTools)) then Row := FAgentTools[FApprover.Agent]
  else Row := FTool;
  if not CanAskIn(Row) then
  begin
    FView.SetWorkText('Waiting for your approval');
    Result := TAiApproveDialog.Execute(Tool, Change, Kind, Reason);
    FView.SetWorkText('Working');
    Exit;
  end;
  Row.Body.Clear;
  if Change.Diff <> '' then PutDiff(Row, Change.Diff, False)
  else
  begin
    Row.BodyFramed := False;
    if Change.Before <> '' then Row.Body.Add(WideIde(Change.Before), kfText, ktText);
    if Change.After <> '' then
    begin
      if not Row.Body.IsEmpty then Row.Body.Add(#13);
      Row.Body.Add(WideIde(Change.After), kfText, ktText);
    end;
  end;
  if Change.Notes <> '' then
  begin
    if not Row.Body.IsEmpty then Row.Body.Add(#13);
    Row.Body.Add(WideIde(Change.Notes), kfItalic, ktGrey);
  end;
  Row.AddButton('Allow', btnAllow, True);
  if Change.RememberText <> '' then Row.AddButton(Wide(Change.RememberText), btnRemember);
  Row.AddButton(Wide('Allow All ' + ApprovalKindText(Kind)), btnAllowAll);
  Row.AddButton('Deny', btnDeny);
  if Change.EditName <> '' then Row.AddButton('Edit Text...', btnEditText);
  case WaitForAnswer(Row, 'Waiting for your approval') of
    btnAllow: Result := aaAllow;
    btnRemember: Result := aaRemember;
    btnAllowAll: Result := aaAllowAll;
    btnEditText: Result := TAiApproveDialog.Execute(Tool, Change, Kind, Reason);
  else
    Result := aaDeny;
    if Trim(Input.Text) <> '' then
    begin
      Reason := IdeToUtf8(Trim(Input.Text));
      Input.Clear;
    end;
  end;
end;

{ a code block's text in the code editor: in place of its selection, else at its cursor (an edit it can undo) }
procedure TAiChatWindow.InsertCode(const Code: WideString);
var
  V: IOTAEditView;
  StartPos, EndPos: Integer;
  Sel, Text: string;
begin
  V := TopView;
  if V = nil then
  begin
    PutNote('There is no file open in the code editor to insert the code into.');
    Exit;
  end;
  Text := Utf8ToIde(WideToUtf8(Code));
  if not SelectionOf(V, StartPos, EndPos, Sel) then
  begin
    StartPos := CursorOffset(V);
    EndPos := StartPos;
  end;
  ReplaceText(V.Buffer, StartPos, EndPos, Text);
  V.Paint;
end;

procedure TAiChatWindow.ViewButton(Sender: TObject; Block: TAiViewBlock; Id: Integer);
begin
  { the answer to the row that waits (WaitForAnswer): Other only with an answer in the input box }
  if Block = FAsking then
  begin
    if (Id = btnOther) and (Trim(Input.Text) = '') then
    begin
      if Input.CanFocus then Input.SetFocus;
    end
    else FAnswerId := Id;
    Exit;
  end;
  case Id of
    btnCopyCode: KitSetClipboardText(FView.Handle, Block.Body.Text);
    btnInsertCode: InsertCode(Block.Body.Text);
    btnContinue: RunAction(aContinue);
    btnGoAhead: RunAction(aGoAhead);
    btnTrust: TrustSettingsFile(Block);
    btnTrustLater:
      begin
        Block.ClearButtons;
        Block.Changed;
      end;
  else
    if (Id >= btnNewProject) and (Id - btnNewProject <= High(NewProjectPrompts)) then
      SendText(NewProjectPrompts[Id - btnNewProject])
    else if (Id >= btnRecentChat) and (Id - btnRecentChat < FRecent.Count) then OpenRecentChat(Id - btnRecentChat)
    else if (Id >= btnCommand) and (Id - btnCommand <= High(SuggestedCommands)) then
      RunCommand(SuggestedCommands[Id - btnCommand]);
  end;
end;

{ a message's actions: Copy its text; Edit (Edit and Resend from it) and Retry (the same, sent again at once) - not
  while the assistant works }
procedure TAiChatWindow.ViewAction(Sender: TObject; Block: TAiViewBlock; Id: Integer);
begin
  if Id = actCopy then
  begin
    KitSetClipboardText(FView.Handle, Block.Body.Text);
    Exit;
  end;
  if (FSession = nil) or FSession.Busy or (Block.Data <> 'user') then Exit;
  if GoOnFrom(Block.Tag) and (Id = actRetry) and (Trim(Input.Text) <> '') then aSendExecute(nil);
end;

{ a link clicked: a web page in the browser; a file shown in the editor at its line - another file (a form's) opened as
  the IDE opens it }
procedure TAiChatWindow.TranscriptLinkClick(Sender: TObject; const Target: string);
var
  Parts: TStringList;
  F: string;
  Line, Column: Integer;
begin
  { a web page: in the browser }
  if KitStartsWith(Target, 'https://') or KitStartsWith(Target, 'http://') then
  begin
    ShellExecute(Handle, 'open', PChar(Target), nil, nil, SW_SHOWNORMAL);
    Exit;
  end;
  Parts := TStringList.Create;
  try
    AiSplitFields(Target, #9, Parts);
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

{ The answer's paragraphs, their files made links: those that are done - with Final the last one too, which may still
  grow while the answer streams in }
procedure TAiChatWindow.LinkAnswer(Final: Boolean);
var
  Last, I, From: Integer;
  Place: TAiTextPlace;
  F: string;
  S: WideString;
begin
  if FAnswer = nil then Exit;
  Last := FAnswer.Body.ParaCount - 1;
  if not Final and not FAnswerBreak then Dec(Last);
  for I := FLinked to Last do
  begin
    S := FAnswer.Body.Paras[I].Text;
    From := 1;
    while NextTextPlace(S, From, Place) do
    begin
      F := PlaceFile(Place.Name);
      if F <> '' then FAnswer.Body.AddLink(I, Place.Start - 1, Place.Len, PlaceTarget(F, Place.Line, Place.Column));
    end;
  end;
  if Last + 1 > FLinked then FLinked := Last + 1;
end;

{ the answer's text ends here (a tool, a note, the turn's end): its files linked, the next text begins a block }
procedure TAiChatWindow.EndAnswer;
begin
  if FAnswer <> nil then
  begin
    LinkAnswer(True);
    FAnswer.Changed;
  end;
  FAnswer := nil;
  FAnswerBreak := False;
  FCode := nil;
  FCodeBreak := False;
  FTable := nil;
end;

{ the mark of B, an answer's text, code block or table just added at the transcript's end: the dot where the answer begins with it,
  only the mark's column after the answer's text, code or table }
function AnswerMarker(B: TAiViewBlock): TAiMarker;
var
  V: TAiBlockView;
  P: TAiViewBlock;
begin
  Result := kmBullet;
  V := B.View;
  if (V.BlockCount < 2) or (V.LastBlock <> B) then Exit;
  P := V.Blocks[V.BlockCount - 2];
  if (P.Data = 'answer') or (P.Data = 'code') or (P.Data = 'table') then Result := kmBlank;
end;

{ The answer's Markdown as it streams in: its text in a block of the answer's own, a code block in one with its
  language and Copy / Insert at Cursor }
procedure TAiChatWindow.MarkdownRun(const Text: WideString; Style: TAiMdStyle);
var
  N: Integer;
begin
  { text after a table ends it; the empty lines round one begin no block }
  if FTable <> nil then
  begin
    FTable := nil;
    if Trim(Text) = '' then Exit;
  end;
  if Style = msBlock then
  begin
    if FCode = nil then MarkdownFence(True, '');
    PutText(FCode.Body, Text, kfCode, ktText, kgNone, FCodeBreak);
    FCode.Changed;
    Exit;
  end;
  if FAnswer = nil then
  begin
    FAnswer := NewBlock(ksPlain, 'answer', False);
    FAnswer.Marker := AnswerMarker(FAnswer);
    FAnswer.AddAction('Copy', actCopy);
    FAnswerBreak := False;
    FLinked := 0;
  end;
  N := FAnswer.Body.ParaCount;
  case Style of
    msBold: PutText(FAnswer.Body, Text, kfBold, ktText, kgNone, FAnswerBreak);
    msCode: PutText(FAnswer.Body, Text, kfCode, ktText, kgCode, FAnswerBreak);
    msHeading:
      begin
        PutText(FAnswer.Body, Text, kfHeading, ktText, kgNone, FAnswerBreak);
        { a heading that begins a paragraph: room above it }
        if (FAnswer.Body.ParaCount > N) or (N = 0) then
          FAnswer.Body.Paras[FAnswer.Body.ParaCount - 1].SpaceBefore := 8;
      end;
  else
    PutText(FAnswer.Body, Text, kfText, ktText, kgNone, FAnswerBreak);
  end;
  LinkAnswer(False);
  FAnswer.Changed;
end;

{ a table's row of the answer: the first begins a table block of its own (the text before it ends), as many columns as
  it has cells - its header, in bold -; the row under the header rules it off; a cell's bold and code as the answer's }
procedure TAiChatWindow.MarkdownTableRow(const Row: WideString);
var
  Cells: TWideCells;
  IsRule: Boolean;
  I: Integer;
begin
  TableCells(Row, Cells, IsRule);
  if FTable = nil then
  begin
    EndAnswer;
    FTable := NewBlock(ksPlain, 'table');
    FTable.Marker := AnswerMarker(FTable);
    FTable.MakeTable(Length(Cells));
    FTableRows := 0;
  end;
  if IsRule then
  begin
    FTable.HeaderRows := FTableRows;
    Exit;
  end;
  FCellBold := FTableRows = 0;
  for I := 0 to FTable.Columns - 1 do
  begin
    FCell := FTable.AddCell;
    if I <= High(Cells) then
    begin
      FCellMd.Add(Cells[I]);
      FCellMd.Finish;
    end;
  end;
  FCell := nil;
  Inc(FTableRows);
  FTable.Changed;
end;

{ a cell's run: bold, code on its ground, else text (bold in the header) }
procedure TAiChatWindow.CellRun(const Text: WideString; Style: TAiMdStyle);
begin
  if FCell = nil then Exit;
  case Style of
    msBold, msHeading: FCell.Add(Text, kfBold, ktText);
    msCode, msBlock: FCell.Add(Text, kfCode, ktText, kgCode);
  else
    if FCellBold then FCell.Add(Text, kfBold, ktText) else FCell.Add(Text, kfText, ktText);
  end;
end;

{ a fenced code block of the answer opens - the text before it ends - or closes }
procedure TAiChatWindow.MarkdownFence(Open: Boolean; const Info: WideString);
begin
  FTable := nil;
  if not Open then
  begin
    FCode := nil;
    FCodeBreak := False;
    Exit;
  end;
  FCode := NewBlock(ksCode, 'code');
  { in the answer's column, as its text and tables }
  FCode.Marker := AnswerMarker(FCode);
  if Info <> '' then FCode.Header.Add(Info, kfSmall, ktGrey) else FCode.Header.Add('code', kfSmall, ktGrey);
  FCode.AddButton('Copy', btnCopyCode);
  FCode.AddButton('Insert at Cursor', btnInsertCode);
  FCode.Body.NewPara(0, kgNone, True);
  FCodeBreak := False;
  FCode.Changed;
end;

{ the window's state shown: the chat's provider checked in its menu, the composer's buttons, the status line }
procedure TAiChatWindow.UpdateInfo;
var
  S, E, ModelHint: string;
  U: TAiUsage;
  Cost: Double;
  I: Integer;
  Item: TMenuItem;
begin
  { the chat's provider checked in the menu (it cannot change while the assistant works), named in the model's hint }
  Item := ProviderItem(CurrentProvider);
  for I := 0 to ProviderMenu.Items.Count - 1 do
    if ProviderMenu.Items[I].Tag <> 0 then ProviderMenu.Items[I].Checked := ProviderMenu.Items[I] = Item;
  if Item <> nil then
    ModelHint := 'The next message goes to ' + ProviderText(CurrentProvider) + '. Click to choose another provider; ' +
      'Settings chooses the model and the API key.'
  else ModelHint := 'No AI provider is registered.';
  { Stop is always there beside Send, enabled while the assistant works (aStopUpdate) - a message sent then goes to it
    at its next step -; the effort shows for a provider with levels. Set here, where the provider changes: the VCL
    updates an action only for a control that is visible, so a hidden one would never come back from its own OnUpdate }
  aEffort.Visible := ProviderEffort(CurrentProvider) <> '';
  { the composer's model button: the model (the provider where it names none), the whole in its hint }
  E := ModelText(CurrentProvider);
  aModel.Caption := KitMenuCaption(E);
  aModel.Hint := ModelHint;
  { the mode is its link's, at the line's right, not the text's }
  if FWorking then S := 'Working ...' else S := 'Ready';
  Cost := -1;
  if FSession <> nil then
  begin
    U := FSession.TotalUsage;
    if UsageTokens(U) > 0 then
    begin
      S := S + KitDot + TokensText(U.InputTokens, U.OutputTokens, U.CacheReadTokens + U.CacheWriteTokens, False);
      Cost := FSession.Backend.EstimateCost(U);
    end;
    FStatus.TextHint := Format('Tokens of this chat: %s in, %s out, %s read from the cache, %s written to it',
      [Thousands(U.InputTokens), Thousands(U.OutputTokens), Thousands(U.CacheReadTokens), Thousands(U.CacheWriteTokens)]);
    if U.SideTokens > 0 then
      FStatus.TextHint := FStatus.TextHint + Format('; the sub-agents'' model: %s tokens, %s (in the cost)',
        [Thousands(U.SideTokens), CostText(U.SideCost)]);
    if FSession.ContextTokens > 0 then
    begin
      if FSession.ContextWindow > 0 then
      begin
        { '12% ctx'; the hint names the context window }
        S := S + KitDot + Format('%d%% ctx', [ContextPercent(FSession)]);
        FStatus.TextHint := FStatus.TextHint + Format('; the model''s context window: %s of %s tokens',
          [Thousands(FSession.ContextTokens), Thousands(FSession.ContextWindow)]);
      end
      else
        S := S + KitDot + Thousands(FSession.ContextTokens) + ' ctx';
    end;
    { the cost last }
    if Cost >= 0 then S := S + KitDot + CostText(Cost);
  end;
  { an empty chat shows the provider of its next message }
  if FWelcome <> nil then ShowWelcome;
  if (FSession = nil) or (FSession.TotalUsage.InputTokens = 0) then FStatus.TextHint := '';
  UpdateCaption;

  ShowStatus(S);
end;

{ the window's caption: its name, and the title of the chat shown when it has one (cut) }
procedure TAiChatWindow.UpdateCaption;
var
  S: string;
begin
  S := AssistantTitle;
  if FChatHeader.Title <> '' then
  begin
    S := S + ' - ' + Utf8ToIde(TruncateUtf8(FChatHeader.Title, 60));
    if Length(FChatHeader.Title) > 60 then S := S + '...';
  end;
  if Caption <> S then Caption := S;
end;

{ S in the window's own status line, in every IDE (the kit's TKitStatusLine) }
procedure TAiChatWindow.ShowStatus(const S: string);
begin
  if FStatus <> nil then FStatus.Show(S);
end;

{ the input box at most a third of the window (a view docked low), the splitter moves it within }
procedure TAiChatWindow.Resize;
begin
  inherited;
  FitInputPanel;
end;

{ the input panel as high as it should be (FInputWant), at most a third of the window - but never less than two lines of
  text nor its buttons, which win over both; nor more than it wants: a window that grows again gives the height back }
procedure TAiChatWindow.FitInputPanel;
var
  H, Least: Integer;
begin
  if (InputPanel = nil) or (FInputWant <= 0) then Exit;
  Least := 2 * KitTextHeight(Input.Font) + 8;
  if Least < ActionBar.Height then Least := ActionBar.Height;
  Inc(Least, 2 * InputPanel.BorderWidth);
  H := ClientHeight div 3;
  if H > FInputWant then H := FInputWant;
  { the least last: a form laid out for a smaller UI font (Delphi 6's) wants less than two lines of the box's own font }
  if H < Least then H := Least;
  if InputPanel.Height <> H then InputPanel.Height := H;
end;

{ the splitter moved by the user: the height the panel keeps from now on }
procedure TAiChatWindow.SplitterMoved(Sender: TObject);
begin
  FInputWant := InputPanel.Height;
end;

{ a new window: in a new parent, which may show the status line (ShowStatus) }
procedure TAiChatWindow.CreateWnd;
begin
  inherited;
  { after InitLook: not while the .dfm is read }
  if FStatus <> nil then PlaceInputButtons;
  { not while the .dfm is read (its handle is made for the text height): InitLook comes after }
  if FView <> nil then UpdateInfo;
end;

procedure TAiChatWindow.CMShowingChanged(var Message: TMessage);
begin
  inherited;
  if Showing then
  begin
    UpdateInfo;
    FollowProject;
  end;
end;

procedure TAiChatWindow.WMFollowProject(var Message: TMessage);
begin
  FollowProject;
end;

procedure TAiChatWindow.FollowProject;
var
  P, F: string;
begin
  if not ChatFollowsProjects or not FFollowOn then Exit;
  if ActiveProject <> nil then P := KitProjectFile(ActiveProject) else P := '';
  if FFollowStarted and SameText(P, FFollowed) then Exit;
  FFollowStarted := True;
  FFollowed := P;
  { not while the assistant works or the user writes; the chat shown about the project stays }
  if SessionBusy or (Trim(Input.Text) <> '') or (FPictures.Count > 0) then Exit;
  if (FChatFile <> '') and SameText(FChatHeader.Project, P) then Exit;
  F := LastChatOf(P);
  if F <> '' then
  begin
    OpenChat(F);
    if SameText(F, FChatFile) then
      PutNote(WideIde('The window follows the active project: this is the last chat of ' + ExtractFileName(P) + '.'));
  end
  else if (FChatFile <> '') or ((FSession <> nil) and (FSession.Conversation.Count > 0)) then aNewChat.Execute
  else
  begin
    { the empty chat's offer of the project, or of none }
    HideWelcome;
    ShowWelcome;
  end;
end;

{ the chat FRecent[Index] an empty chat offers, its project opened first when another is open or none: the window
  does not follow that project then (the chat is its) }
procedure TAiChatWindow.OpenRecentChat(Index: Integer);
var
  F, Project: string;
begin
  { ClearChat lists the chats again }
  F := TAiChatInfo(FRecent[Index]).FileName;
  Project := TAiChatInfo(FRecent[Index]).Project;
  if (Project <> '') and FileExists(Project) and
    not ((ActiveProject <> nil) and SameText(KitProjectFile(ActiveProject), Project)) then
  begin
    FFollowStarted := True;
    FFollowed := Project;
    (BorlandIDEServices as IOTAActionServices).OpenProject(Project, True);
  end;
  OpenChat(F);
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
  PutNote(S);
end;

{ a call's input as its event carries it (JSON, UTF-8; the caller frees it), nil when there is none or it is no JSON }
function EventInput(const Data: string): TJson;
begin
  Result := nil;
  if Data <> '' then
    try
      Result := TJson.Parse(Data);
    except
      Result := nil;
    end;
end;

{ An event of a sub-agent of the running run_agents call (Event.Agent): its row under the call's, open while it works,
  its calls under it as the chat's are shown (PutCallLine, FinishCall) - a change with its lines, asked about there -,
  its end with its answer as the row's text. Its text and reasoning are not shown: only its answer reaches the chat }
procedure TAiChatWindow.AgentEvent(Event: TAiEvent);
var
  Agent, Row: TAiViewBlock;
  Input: TJson;
  N: Integer;
begin
  N := Event.Agent;
  if Event.Kind = aeAgentStarted then
  begin
    if FTool = nil then Exit;
    if Length(FAgentRows) <= N then
    begin
      SetLength(FAgentRows, N + 1);
      SetLength(FAgentTools, N + 1);
    end;
    Agent := FTool.AddChild(ksRow);
    Agent.Data := 'agent';
    Agent.Tag := N;
    Agent.Glyph := kyRunning;
    Agent.Expanded := True;
    Agent.Header.Add(Wide(Event.Text), kfBold, ktText);
    FAgentRows[N] := Agent;
    FAgentTools[N] := nil;
    FTool.Expanded := True;
    FTool.Changed;
    Exit;
  end;
  if (N >= Length(FAgentRows)) or (FAgentRows[N] = nil) then Exit;
  Agent := FAgentRows[N];
  case Event.Kind of
    { the chat's total holds the agent's tokens already (TAiSession.AddChildUsage) }
    aeUsage: UpdateInfo;
    aeToolStarted:
      begin
        Row := Agent.AddChild(ksRow);
        Input := EventInput(Event.Data);
        try
          PutCallLine(Row, Event.Text, Event.Detail, Input);
        finally
          Input.Free;
        end;
        FAgentTools[N] := Row;
        Row.Changed;
      end;
    aeToolFinished:
      if FAgentTools[N] <> nil then
      begin
        FinishCall(FAgentTools[N], Event.Text, Event.IsError, Event.Data, Event.Diff);
        FAgentTools[N] := nil;
      end;
    aeAgentFinished:
      begin
        PutOutcome(Agent, Wide(Event.Text), Event.IsError);
        Agent.Body.Clear;
        if Event.Data <> '' then PutResult(Agent, Event.Data);
        Agent.Expanded := False;
        Agent.Changed;
        FAgentRows[N] := nil;
        FAgentTools[N] := nil;
      end;
  end;
end;

{ the turn ended: an agent row still working (the assistant was stopped) shows that it stopped }
procedure TAiChatWindow.EndAgents;
var
  I: Integer;
begin
  for I := 1 to High(FAgentRows) do
    if FAgentRows[I] <> nil then
    begin
      PutOutcome(FAgentRows[I], 'stopped', True);
      FAgentRows[I].Changed;
      if (FAgentTools[I] <> nil) and (FAgentTools[I].Glyph in [kyRunning, kyAsk]) then FAgentTools[I].Glyph := kyFailed;
    end;
  SetLength(FAgentRows, 0);
  SetLength(FAgentTools, 0);
end;
procedure TAiChatWindow.SessionEvent(Sender: TObject; Event: TAiEvent);
var
  Input: TJson;
begin
  if Event.Agent > 0 then
  begin
    AgentEvent(Event);
    Exit;
  end;
  case Event.Kind of
    aeTurnStarted:
      begin
        if FTurnEnd <> nil then FView.Remove(FTurnEnd);
        FTurnEnd := nil;
        FTools := nil;
        FTurnTick := GetTickCount;
        if Sender is TAiSession then FTurnBase := TAiSession(Sender).TotalUsage;
        FTurnEffort := ProviderEffort(CurrentProvider);
        BeginWork;
      end;
    aeBlockStarted:
      case Event.BlockKind of
        abReasoning:
          begin
            BeginReasoning;
            FView.SetWorkText(ThinkingText);
          end;
        abText:
          begin
            EndAnswer;
            FMarkdown.Reset;
            FView.SetWorkText('Writing');
          end;
        abSummary:
          begin
            PutNote('Summarizing the conversation to fit the context window ...');
            FView.SetWorkText('Summarizing the conversation');
          end;
      end;
    aeDelta:
      if Event.BlockKind = abText then FMarkdown.Add(Wide(Event.Text))
      else if (Event.BlockKind = abReasoning) and (FThinking <> nil) then
      begin
        FThinking.Body.Add(Wide(Event.Text), kfItalic, ktGrey);
        FThinking.Changed;
      end;
    aeBlockFinished:
      if Event.BlockKind = abText then
      begin
        FMarkdown.Finish;
        EndAnswer;
      end
      else if Event.BlockKind = abReasoning then EndReasoning(True)
      else if Event.BlockKind = abSummary then
      begin
        if Event.IsError then PutNote('The conversation could not be summarized; it goes on as it is.')
        else PutNote('The conversation was summarized: the assistant goes on from the summary.');
      end
      else if Event.BlockKind in [abServerCall, abServerResult] then
        PutServerBlock(Event.BlockKind, Event.Text, Event.Detail, Event.Data, Event.IsError);
    aeToolStarted:
      begin
        Input := EventInput(Event.Data);
        try
          if Sender is TAiSession then BeginTool(TAiSession(Sender).Tools, Event.Text, Event.Detail, Input)
          else BeginTool(nil, Event.Text, Event.Detail, Input);
        finally
          Input.Free;
        end;
      end;
    aeToolFinished:
      EndTool(Event.Text, Event.IsError, Event.Data, Event.Diff);
    aeStatus:
      PutNote(FirstLine(Wide(Event.Text), 300));
    aeUsage:
      begin
        UpdateInfo;
        CheckContext;
      end;
    aeError:
      PutErrorUtf8(Event.Text);
    aeUserText:
      if FUnsent.Count > 0 then
      begin
        { the message's card now stands for its place in the conversation (Edit, Retry) }
        TAiViewBlock(FUnsent[0]).Tag := StrToIntDef(Event.Text, -1);
        FUnsent.Delete(0);
      end;
    aeTurnFinished:
      begin
        FWorking := False;
        CallUser;
        PutBackUnsent(Sender);
        EndAgents;
        EndAnswer;
        EndReasoning(True);
        FView.StopWork;
        if Sender is TAiSession then EndTurnStats(TAiSession(Sender));
        PutTurnEnd;
        { a chat begun with no project open is the chat of the project the assistant opened }
        if (FChatHeader.Project = '') and (ActiveProject <> nil) then
          FChatHeader.Project := KitProjectFile(ActiveProject);
        SaveCurrentChat;
        { the chat named by its model after its first answer (again after a later one while that failed) }
        if FChatHeader.TitleBy = tbMessage then StartTitle(False);
        UpdateInfo;
      end;
  end;
end;

{ the turn of S ended: what it took - its time, tokens (its sub-agents' too) and cost - kept with its last answer
  and shown under it; nothing when it made no request }
procedure TAiChatWindow.EndTurnStats(S: TAiSession);
var
  U: TAiUsage;
  M: TAiMessage;
  Stats: TAiTurnStats;
begin
  U := UsageSince(S.TotalUsage, FTurnBase);
  M := LastAnswerOf(S.Conversation);
  if (M = nil) or (UsageTokens(U) + U.SideTokens = 0) then Exit;
  Stats.Seconds := (GetTickCount - FTurnTick + 500) div 1000;
  if Stats.Seconds < 1 then Stats.Seconds := 1;
  Stats.InTokens := U.InputTokens + U.SideTokens;
  Stats.CachedTokens := U.CacheReadTokens + U.CacheWriteTokens;
  Stats.OutTokens := U.OutputTokens;
  Stats.Cost := S.Backend.EstimateCost(U);
  M.Turn := Stats;
  PutTurnStats(Stats, M.Model, S.Conversation);
end;

{ the line of a turn's figures in grey small text, its model named when another than the chat's first answer's }
procedure TAiChatWindow.PutTurnStats(const Stats: TAiTurnStats; const Model: string; C: TAiConversation);
var
  B: TAiViewBlock;
begin
  B := NewBlock(ksPlain, 'turn');
  B.Body.Add(WideIde(TurnStatsText(Stats, Model, FirstModel(C))), kfSmall, ktGrey);
  B.Changed;
end;

{ the turn of Session (the event's sender) ended before it took the messages sent meanwhile: their cards go, their
  words back into the box }
procedure TAiChatWindow.PutBackUnsent(Session: TObject);
var
  S: string;
  I: Integer;
begin
  if Session is TAiSession then S := TAiSession(Session).TakeUnsent else S := '';
  for I := 0 to FUnsent.Count - 1 do FView.Remove(TAiViewBlock(FUnsent[I]));
  FUnsent.Clear;
  if S = '' then Exit;
  S := Utf8ToIde(NormalizeNewLines(S, #13#10));
  if Input.GetTextLen > 0 then Input.Text := S + #13#10 + Input.Text else Input.Text := S;
  PutNote('The assistant stopped before it read your message: it is back in the message box.');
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
        PutNoteUtf8('The chat could not be saved: ' + IdeToUtf8(E.Message));
      end;
  end;
end;

{ the chat shown can be named by its model: it is saved, and its session speaks to a provider (not a script's) }
function TAiChatWindow.CanTitle: Boolean;
begin
  Result := (FChatFile <> '') and (FSession <> nil) and (FSession.Backend is TAiRemoteBackend) and
    (FSession.Backend.Provider <> nil);
end;

{ the chat shown named by its model in a request of its own (AiTitle), on the chat's provider and model; Asked
  (Regenerate Title): its outcome shown, else it comes without a word }
procedure TAiChatWindow.StartTitle(Asked: Boolean);
var
  Problem: string;
begin
  if not CanTitle or (FTitleThread <> nil) then Exit;
  FreeAndNil(FTitleDone);
  FTitleAsked := Asked;
  FTitleThread := NewTitleThread(FSession.Backend.Provider, HarnessSettings, FSession.Backend.ModelName,
    FSession.Conversation, FChatFile, TitleDone, Problem);
  if FTitleThread = nil then
  begin
    if Asked then PutNoteUtf8('The chat''s title could not be written: ' + Problem);
  end
  else if Asked then ShowStatus('Writing the chat''s title ...');
end;

{ the title's request ended (its OnTerminate): the title into the chat's file - the chat may no longer be the one shown
  - and its header when it is; a title the user gave since is kept, but Regenerate Title replaces it }
procedure TAiChatWindow.TitleDone(Sender: TObject);
var
  T: TAiTitleThread;
  Shown: Boolean;
begin
  T := TAiTitleThread(Sender);
  if T = FTitleThread then FTitleThread := nil;
  if (FTitleDone <> nil) and (FTitleDone <> T) then FreeAndNil(FTitleDone);
  FTitleDone := T;
  Shown := SameText(T.ChatFile, FChatFile);
  if T.Title <> '' then
  begin
    if Shown and (FTitleAsked or (FChatHeader.TitleBy <> tbUser)) then
    begin
      FChatHeader.Title := T.Title;
      FChatHeader.TitleBy := tbModel;
      UpdateCaption;
    end;
    RetitleChat(T.ChatFile, T.Title, tbModel, not FTitleAsked);
    if FTitleAsked and Shown then ShowStatus('The chat''s title: ' + Utf8ToIde(T.Title));
  end
  else if FTitleAsked and Shown then PutNoteUtf8('The chat''s title could not be written: ' + T.Problem);
  FTitleAsked := False;
end;

{ the title's request running ended and dropped (the window goes, the user named the chat) }
procedure TAiChatWindow.StopTitle;
begin
  if FTitleThread <> nil then
  begin
    FTitleThread.OnTerminate := nil;
    FTitleThread.Cancel;
    FTitleThread.WaitFor;
    FreeAndNil(FTitleThread);
  end;
end;

{ the window as for a new chat: no transcript, no file; the session's conversation as it is }
procedure TAiChatWindow.ClearChat;
begin
  FView.Clear;
  FindPanel.Visible := False;
  FMarkdown.Reset;
  FAnswer := nil;
  FAnswerBreak := False;
  FCode := nil;
  FCodeBreak := False;
  FThinking := nil;
  FTools := nil;
  FTool := nil;
  FTurnEnd := nil;
  FWelcome := nil;
  FTodos.Clear;
  FTodos.Visible := False;
  FContextWarned := False;
  { the new transcript says again which instruction files the assistant follows }
  FInstructionFiles := '';
  FChatFile := '';
  FChatHeader.Created := 0;
  FChatHeader.Title := '';
  FChatHeader.TitleBy := tbMessage;
  FChatHeader.Project := '';
  FChatHeader.Provider := '';
  FChatHeader.Model := '';
  FChatHeader.AskMode := False;
  FChatPinned := False;
  FSaveFailed := False;
  FAskMode := False;
  FCostRaises := 0;
  FCompletion.Hide;
  FreePictures;
  ShowWelcome;
end;

{ a block of the words the user typed: a text block that is no context the harness added - one a message sent
  (TAiSession.Send), and so one a turn }
{ the transcript of a conversation read back: the user's own words (not the IDE's state the harness added), the
  answers, the reasoning shown, the tools with their outcomes and the summaries }
procedure TAiChatWindow.RenderConversation;
var
  C: TAiConversation;
  M: TAiMessage;
  B, R: TAiBlock;
  I, K, J: Integer;
  Text, Detail: string;
  Tool: TAiTool;
begin
  C := FSession.Conversation;
  FView.BeginUpdate;
  try
    for I := 0 to C.Count - 1 do
    begin
      M := C[I];
      if M.Role = arUser then
      begin
        Text := TypedText(M);
        if Text <> '' then PutUser(Text, I);
        for K := 0 to M.Count - 1 do
          if (M[K].Kind = abText) and M[K].IsContext and KitStartsWith(M[K].Text, BuildCheckOpen) then
            PutNote('The changes did not compile: the assistant got the errors.')
          else if (M[K].Kind = abText) and M[K].IsContext and KitStartsWith(M[K].Text, HookCheckOpen) then
            PutNote('The project''s afterTurn hook failed: the assistant got its output.')
          else if M[K].Kind = abImage then PutNoteUtf8('Picture: ' + M[K].Summary);
        Continue;
      end;
      for K := 0 to M.Count - 1 do
      begin
        B := M[K];
        case B.Kind of
          abReasoning:
            if B.Text <> '' then
            begin
              BeginReasoning;
              FThinking.Body.Add(Wide(B.Text), kfItalic, ktGrey);
              EndReasoning(False);
            end;
          abText:
            PutMarkdown(B.Text);
          abSummary:
            PutNote('The conversation was summarized here: the assistant went on from the summary.');
          abServerCall, abServerResult:
            PutServerBlock(B.Kind, B.Name, B.Text, B.Summary, B.IsError);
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
              BeginTool(FSession.Tools, B.Name, Detail, B.Input);
              { its result: in the next user message }
              R := nil;
              if (I + 1 < C.Count) and (C[I + 1].Role = arUser) then
                for J := 0 to C[I + 1].Count - 1 do
                  if (C[I + 1][J].Kind = abToolResult) and (C[I + 1][J].Id = B.Id) then R := C[I + 1][J];
              if R <> nil then EndTool(ResultSummary(R.Summary, R.Text, R.IsError), R.IsError, R.Text, R.Diff)
              else EndTool('not run', True, '', '');
            end;
        end;
      end;
      if M.Turn.Seconds > 0 then PutTurnStats(M.Turn, M.Model, C);
    end;
  finally
    FView.EndUpdate;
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
      PutErrorUtf8(IdeToUtf8(E.Message));
      UpdateInfo;
      Exit;
    end;
  end;
  FSession.Reloaded;
  FChatFile := FileName;
  FChatPinned := ChatPinned(FileName);
  FChatHeader := Header;
  FAskMode := Header.AskMode;
  RenderConversation;
  S := 'This chat of ' + FormatDateTime('ddddd t', Header.Created) + ' goes on from here';
  if (Header.Provider <> '') and not SameText(Header.Provider, FSession.Backend.Provider.Id) then
    S := S + ', with ' + ProviderText(FSession.Backend.Provider) + ' (it was held with ' + Header.Provider + ' ' +
      KitMiddleDot + ' ' + Header.Model + ')';
  PutNote(WideIde(S + '.'));
  FView.ScrollToEnd;
  UpdateInfo;
end;

procedure TAiChatWindow.ChatItemClick(Sender: TObject);
var
  I: Integer;
begin
  I := TMenuItem(Sender).Tag;
  if (I >= 0) and (I < FChatList.Count) then OpenChat(TAiChatInfo(FChatList[I]).FileName);
end;

{ the saved chats under the button - the pinned ones, the active project's, then the others by the day they were last
  saved, the newest first in each, at most MaxChatsListed -, the one shown checked; then the commands of the chat shown
  and of the list }
procedure TAiChatWindow.aChatsExecute(Sender: TObject);
var
  I, Listed: Integer;
  Item: TMenuItem;
  Info: TAiChatInfo;
  Project: string;
  Age, Last: TAiChatAge;
  Started: Boolean;

  { a group's heading, after a line when something comes before it }
  procedure Heading(const S: string);
  begin
    if ChatsMenu.Items.Count > 0 then ChatsMenu.Items.Add(NewLine);
    Item := TMenuItem.Create(ChatsMenu);
    Item.Caption := KitMenuCaption(S);
    Item.Enabled := False;
    ChatsMenu.Items.Add(Item);
  end;

  procedure AddChat(Index: Integer; WithProject, WithDate: Boolean);
  begin
    Info := TAiChatInfo(FChatList[Index]);
    Item := TMenuItem.Create(ChatsMenu);
    Item.Caption := KitMenuCaption(ChatCaption(Info, WithProject, WithDate));
    Item.Tag := Index;
    Item.RadioItem := True;
    Item.Checked := SameText(Info.FileName, FChatFile);
    Item.OnClick := ChatItemClick;
    ChatsMenu.Items.Add(Item);
    Inc(Listed);
  end;

  procedure AddAction(A: TAction);
  begin
    Item := TMenuItem.Create(ChatsMenu);
    Item.Action := A;
    ChatsMenu.Items.Add(Item);
  end;

begin
  ListChats(FChatList);
  ChatsMenu.Items.Clear;
  Listed := 0;
  if ActiveProject <> nil then Project := KitProjectFile(ActiveProject) else Project := '';
  { the pinned chats }
  Started := False;
  for I := 0 to FChatList.Count - 1 do
    if TAiChatInfo(FChatList[I]).Pinned and (Listed < MaxChatsListed) then
    begin
      if not Started then Heading('Pinned');
      Started := True;
      AddChat(I, True, True);
    end;
  { the active project's }
  Started := False;
  if Project <> '' then
    for I := 0 to FChatList.Count - 1 do
    begin
      Info := TAiChatInfo(FChatList[I]);
      if not Info.Pinned and SameText(Info.Project, Project) and (Listed < MaxChatsListed) then
      begin
        if not Started then Heading(ExtractFileName(Project));
        Started := True;
        AddChat(I, False, True);
      end;
    end;
  { the others by the day they were last saved (the list is the newest first) }
  Started := False;
  Last := caToday;
  for I := 0 to FChatList.Count - 1 do
  begin
    Info := TAiChatInfo(FChatList[I]);
    if Info.Pinned or ((Project <> '') and SameText(Info.Project, Project)) or (Listed >= MaxChatsListed) then Continue;
    Age := ChatAgeOf(Info.Updated, Now);
    if not Started or (Age <> Last) then Heading(ChatAgeText(Age));
    Started := True;
    Last := Age;
    AddChat(I, True, Age = caOlder);
  end;
  if ChatsMenu.Items.Count = 0 then
  begin
    Item := TMenuItem.Create(ChatsMenu);
    Item.Caption := 'No saved chats';
    Item.Enabled := False;
    ChatsMenu.Items.Add(Item);
  end;
  { the chat shown's commands, then the list's }
  ChatsMenu.Items.Add(NewLine);
  AddAction(aRenameChat);
  AddAction(aRetitleChat);
  AddAction(aPinChat);
  AddAction(aDeleteChat);
  ChatsMenu.Items.Add(NewLine);
  AddAction(aFollowProject);
  AddAction(aCleanChats);
  AddAction(aChatsFolder);
  KitDropMenu(ChatsMenu, ChatsButton);
end;

procedure TAiChatWindow.aChatsUpdate(Sender: TObject);
begin
  aChats.Enabled := not SessionBusy;
end;

procedure TAiChatWindow.aDeleteChatExecute(Sender: TObject);
begin
  if FChatFile = '' then Exit;
  if MessageBox(Handle, 'Delete this chat? Its file is deleted, and a new chat starts.', AssistantTitle,
    MB_YESNO or MB_ICONQUESTION) <> IDYES then Exit;
  DeleteChat(FChatFile);
  FChatFile := '';
  aNewChat.Execute;
end;

{ Delete This Chat's and Rename This Chat's: a saved chat shown }
procedure TAiChatWindow.aDeleteChatUpdate(Sender: TObject);
begin
  TAction(Sender).Enabled := (FChatFile <> '') and not SessionBusy;
end;

procedure TAiChatWindow.aRenameChatExecute(Sender: TObject);
var
  S: string;
begin
  if FChatFile = '' then Exit;
  S := FChatHeader.Title;
  if not TAiTitleDialog.Execute(S) then Exit;
  FChatHeader.Title := S;
  FChatHeader.TitleBy := tbUser;
  RetitleChat(FChatFile, S, tbUser);
  UpdateCaption;
  { a title of the model's asked before comes too late }
  StopTitle;
end;

procedure TAiChatWindow.aRetitleChatExecute(Sender: TObject);
begin
  StartTitle(True);
end;

procedure TAiChatWindow.aRetitleChatUpdate(Sender: TObject);
begin
  aRetitleChat.Enabled := CanTitle and (FTitleThread = nil);
end;

procedure TAiChatWindow.aPinChatExecute(Sender: TObject);
begin
  if FChatFile = '' then Exit;
  FChatPinned := not FChatPinned;
  SetChatPinned(FChatFile, FChatPinned);
end;

procedure TAiChatWindow.aPinChatUpdate(Sender: TObject);
begin
  aPinChat.Enabled := FChatFile <> '';
  aPinChat.Checked := FChatPinned and (FChatFile <> '');
end;

{ following the active project on or off (kept in the settings); turned on, it follows the project open now }
procedure TAiChatWindow.aFollowProjectExecute(Sender: TObject);
begin
  FFollowOn := not FFollowOn;
  HarnessSettings.WriteBool(FollowProjectName, FFollowOn);
  if FFollowOn then
  begin
    FFollowStarted := False;
    FollowProject;
  end;
end;

procedure TAiChatWindow.aFollowProjectUpdate(Sender: TObject);
begin
  aFollowProject.Checked := FFollowOn;
end;

procedure TAiChatWindow.aCleanChatsExecute(Sender: TObject);
var
  Files: TStringList;
begin
  Files := TStringList.Create;
  try
    if not TAiCleanChatsDialog.Execute(FChatFile, Files) then Exit;
    DeleteChats(Files);
    ShowStatus(Format('%d chat(s) deleted.', [Files.Count]));
  finally
    Files.Free;
  end;
  { an empty chat offers what is left }
  if FWelcome <> nil then
  begin
    FWelcomeMade := False;
    ShowWelcome;
  end;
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
      PutNote(WideIde(Note + '. The assistant is told with the next message.'));
      FView.ScrollToEnd;
      SaveCurrentChat;
      Result := True;
    end;
    if Failures <> '' then
      MessageBox(Handle, PChar('These changes could not be put back:' + Failures), AssistantTitle,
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
    if (FInstructionFiles <> '') or (Files.Count > 0) then PutNote(WideIde(S));
    FInstructionFiles := Files.Text;
  finally
    Files.Free;
  end;
end;

{ what goes with a message of the user's: the IDE's state, a command's prompt, the files named with @ (their notes under
  the message), the mode }
function TAiChatWindow.MessageContext(const Text: string): string;
begin
  Result := IdeContext + CommandContext(IdeToUtf8(Text)) + MentionContext(Text);
  if FAskMode then Result := Result + #10 + AskModeNote;
end;

{ Utf8 (Markdown) as an answer of its own in the transcript, formatted }
procedure TAiChatWindow.PutMarkdown(const Utf8: string);
begin
  EndAnswer;
  FMarkdown.Reset;
  FMarkdown.Add(Wide(Utf8));
  FMarkdown.Finish;
  EndAnswer;
end;

{ /help alone: the assistant's guide in the transcript, as an answer is formatted, from its top - no message sent, no
  model's work; /help with a question sends it with the guide (the command's prompt) }
procedure TAiChatWindow.ShowGuide;
var
  Note: TAiViewBlock;
  G: string;
begin
  FCompletion.Hide;
  G := HelpGuide;
  if G = '' then
  begin
    PutErrorUtf8('This build of the assistant has no guide.');
    Exit;
  end;
  PutNote('The assistant''s guide. Ask about it with /help and your question: the assistant answers from it.');
  Note := FView.LastBlock;
  PutMarkdown(G);
  FView.ScrollToBlock(Note);
end;

{ a message while the assistant works: shown at once, given to it at its next step (aeUserText), put back into the box
  when the turn ends before (aeTurnFinished) }
procedure TAiChatWindow.SendWhileBusy(const Text: string);
begin
  FCompletion.Hide;
  FUnsent.Add(PutUser(IdeToUtf8(Text), -1));
  FSession.SendWhileBusy(IdeToUtf8(Text), MessageContext(Text));
  FView.ScrollToEnd;
end;

function TAiChatWindow.SendText(const Text: string): Boolean;
var
  Card: TAiViewBlock;
begin
  Result := False;
  if Trim(Text) = '' then Exit;
  { /help alone: the guide, nothing sent }
  if SameText(Trim(Text), '/' + CmdHelp) then
  begin
    FHistory.Add(IdeToUtf8(Trim(Text)));
    ShowGuide;
    Result := True;
    Exit;
  end;
  NeedSession;
  if FSession.Busy then
  begin
    FHistory.Add(IdeToUtf8(Text));
    SendWhileBusy(Text);
    Result := True;
    Exit;
  end;
  if not ReadyToSend then Exit;
  FHistory.Add(IdeToUtf8(Text));
  FCompletion.Hide;
  if FChatHeader.Title = '' then
  begin
    FChatHeader.Title := TruncateUtf8(Trim(IdeToUtf8(Text)), 200);
    FChatHeader.TitleBy := tbMessage;
    if ActiveProject <> nil then FChatHeader.Project := KitProjectFile(ActiveProject);
    FChatHeader.Created := Now;
  end;
  Card := PutUser(IdeToUtf8(Text), -1);
  FView.ScrollToEnd;
  BeginWork;
  FSession.Send(IdeToUtf8(Text), MessageContext(Text), FPictures);
  UpdateChips;
  { the message the words went into (a stopped turn's message of results takes them) }
  Card.Tag := FSession.Conversation.Count - 1;
  Result := True;
end;

procedure TAiChatWindow.AddPicture(const Image: TAiImage);
begin
  FPictures.AddImage(Image.Mime, Image.Data, ImageText(Image));
  UpdateChips;
end;

procedure TAiChatWindow.FreePictures;
begin
  FPictures.DeleteFrom(0);
  UpdateChips;
end;

{ the clipboard holds a picture and no text: a paste attaches it }
function TAiChatWindow.ClipboardPicture: Boolean;
begin
  Result := Clipboard.HasFormat(CF_BITMAP) and not Clipboard.HasFormat(CF_TEXT);
end;

{ the clipboard's picture attached; False when it holds text or no picture (the box pastes as ever) }
function TAiChatWindow.PastePicture: Boolean;
var
  B: TBitmap;
  Image: TAiImage;
  Problem: string;
begin
  Result := ClipboardPicture;
  if not Result then Exit;
  B := TBitmap.Create;
  try
    try
      B.Assign(Clipboard);
      if BitmapImage(B, Image, Problem) then AddPicture(Image)
      else PutNote(WideIde('The picture could not be attached: ' + Problem));
    except
      on E: Exception do PutNote(WideIde('The picture could not be attached: ' + E.Message));
    end;
  finally
    B.Free;
  end;
end;

{ the input box's menu - Undo, Cut, Copy, Paste, Delete, Select All, as the edit control's own -: Paste attaches a
  picture alone on the clipboard, else pastes text }
procedure TAiChatWindow.InputEditExecute(Sender: TObject);
begin
  if Sender = aInputUndo then Input.Undo
  else if Sender = aInputCut then Input.CutToClipboard
  else if Sender = aInputCopy then Input.CopyToClipboard
  else if Sender = aInputPaste then
  begin
    if not PastePicture then Input.PasteFromClipboard;
  end
  else if Sender = aInputDelete then Input.ClearSelection
  else if Sender = aInputSelectAll then Input.SelectAll;
end;

procedure TAiChatWindow.InputEditUpdate(Sender: TObject);
var
  E: Boolean;
begin
  if Sender = aInputCopy then E := Input.SelLength > 0
  else if Sender = aInputSelectAll then E := Input.GetTextLen > 0
  else if Input.ReadOnly then E := False
  else if Sender = aInputUndo then E := Input.CanUndo
  else if Sender = aInputPaste then E := Clipboard.HasFormat(CF_TEXT) or ClipboardPicture
  else E := Input.SelLength > 0;                      // Cut, Delete
  (Sender as TAction).Enabled := E;
end;

{ files dropped on the input box: AttachFiles }
procedure TAiChatWindow.DropFiles(Drop: THandle);
var
  I, N: Integer;
  Buf: array[0..1023] of WideChar;
  L: TStringList;
begin
  L := TStringList.Create;
  try
    try
      N := DragQueryFileW(Drop, $FFFFFFFF, nil, 0);
      for I := 0 to N - 1 do
        if DragQueryFileW(Drop, I, Buf, Length(Buf)) > 0 then L.Add(WideToCodePage(PWideChar(@Buf[0]), CP_ACP));
    finally
      DragFinish(Drop);
    end;
    AttachFiles(L);
  finally
    L.Free;
  end;
end;

{ Files (IDE strings) with the next message: pictures attached, any other file named with @ at the caret }
procedure TAiChatWindow.AttachFiles(Files: TStrings);
var
  I: Integer;
  F, Problem, Names: string;
  Image: TAiImage;
begin
  Names := '';
  for I := 0 to Files.Count - 1 do
  begin
    F := Files[I];
    if IsImageFile(F) then
    begin
      if FileImage(F, Image, Problem) then AddPicture(Image)
      else PutNote(WideIde('Not attached: ' + Problem));
    end
    else Names := Names + '@' + MentionWord(DisplayPath(F)) + ' ';
  end;
  if Names <> '' then
  begin
    Input.SelText := Names;
    if Input.CanFocus then Input.SetFocus;
  end;
end;

{ the slash command Name (without the slash) sent as a message, as if typed }
function TAiChatWindow.RunCommand(const Name: string): Boolean;
begin
  Result := False;
  if SessionBusy then
  begin
    MessageBox(Handle, 'The assistant is still working on the last message.', AssistantTitle,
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
  if P <> nil then F := KitProjectFile(P) else F := '';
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
  if Note <> '' then PutNoteUtf8(Note);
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
    for I := 0 to Notes.Count - 1 do PutNoteUtf8(Notes[I]);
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
      Shown.Add('/' + C.Name + #9 + Utf8ToIde(C.Description));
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
      if Folder <> '' then Folder := #9 + Folder;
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
    PutNote('Ask mode: from now on the assistant only reads, explains and plans; it changes nothing.')
  else
    PutNote('Agent mode: the assistant may change code again, each change shown to you first.');
  FView.ScrollToEnd;
  UpdateInfo;
end;

procedure TAiChatWindow.aAskModeExecute(Sender: TObject);
begin
  SetAskMode(True);
end;

procedure TAiChatWindow.aAgentModeExecute(Sender: TObject);
begin
  SetAskMode(False);
end;

procedure TAiChatWindow.aAgentModeUpdate(Sender: TObject);
begin
  aAgentMode.Checked := not FAskMode;
  aAgentMode.Enabled := not SessionBusy;
end;

{ the composer's mode button: the mode of the next messages, its menu Agent and Ask }
procedure TAiChatWindow.aModeExecute(Sender: TObject);
begin
  FStatus.DropMenu(ModeMenu, aMode);
end;

procedure TAiChatWindow.aModeUpdate(Sender: TObject);
begin
  if FAskMode then aMode.Caption := 'Ask' else aMode.Caption := 'Agent';
  aMode.Enabled := not SessionBusy;
end;

{ the composer's model button: the provider menu under it - not while the assistant works }
procedure TAiChatWindow.aModelExecute(Sender: TObject);
begin
  if not FWorking then FStatus.DropMenu(ProviderMenu, aModel);
end;

procedure TAiChatWindow.aModelUpdate(Sender: TObject);
begin
  aModel.Enabled := not FWorking;
end;

{ the composer's effort button: the levels the provider of the next message offers, the one its settings give checked;
  hidden for a provider without levels }
procedure TAiChatWindow.aEffortExecute(Sender: TObject);
var
  P: TAiProvider;
  L: TStringList;
  I: Integer;
  Item: TMenuItem;
  Current: string;
begin
  P := CurrentProvider;
  if (P = nil) or FWorking then Exit;
  Current := P.EffortSetting(HarnessSettings);
  EffortMenu.Items.Clear;
  L := TStringList.Create;
  try
    P.BackendClass.ListEfforts(L);
    for I := 0 to L.Count - 1 do
    begin
      Item := TMenuItem.Create(EffortMenu);
      Item.Caption := KitMenuCaption(L[I]);
      Item.Hint := L[I];
      Item.RadioItem := True;
      Item.GroupIndex := 1;
      Item.Checked := SameText(L[I], Current);
      Item.OnClick := EffortItemClick;
      EffortMenu.Items.Add(Item);
    end;
  finally
    L.Free;
  end;
  FStatus.DropMenu(EffortMenu, aEffort);
end;

procedure TAiChatWindow.aEffortUpdate(Sender: TObject);
var
  E: string;
begin
  E := ProviderEffort(CurrentProvider);
  aEffort.Enabled := not FWorking;
  { the level alone; its hint says what it is }
  if E <> '' then aEffort.Caption := KitMenuCaption(E);
end;

{ an effort chosen: the provider's setting, as Settings' Effort, which the next request reads }
procedure TAiChatWindow.EffortItemClick(Sender: TObject);
var
  P: TAiProvider;
begin
  P := CurrentProvider;
  if (P = nil) or FWorking then Exit;
  HarnessSettings.WriteString(P.Id + '.Effort', TMenuItem(Sender).Hint);
  UpdateInfo;
end;

{ files chosen to go with the next message: AttachFiles, as dropped ones }
procedure TAiChatWindow.aAttachExecute(Sender: TObject);
var
  D: TOpenDialog;
begin
  D := TOpenDialog.Create(Self);
  try
    D.Title := 'Attach Files';
    D.Filter := 'Pictures and files (*.*)|*.*|Pictures (*.png;*.jpg;*.jpeg;*.gif;*.bmp)|*.png;*.jpg;*.jpeg;*.gif;*.bmp';
    D.Options := [ofAllowMultiSelect, ofFileMustExist, ofPathMustExist, ofEnableSizing];
    if (ActiveProject <> nil) then D.InitialDir := ExtractFilePath(KitProjectFile(ActiveProject));
    if D.Execute then AttachFiles(D.Files);
  finally
    D.Free;
  end;
end;

procedure TAiChatWindow.aAttachUpdate(Sender: TObject);
begin
  aAttach.Enabled := Input.Enabled;
end;

procedure TAiChatWindow.aAskModeUpdate(Sender: TObject);
begin
  aAskMode.Checked := FAskMode;
  aAskMode.Enabled := not SessionBusy;
end;

{ Ask mode left and the assistant told to carry out what it proposed }
procedure TAiChatWindow.aGoAheadExecute(Sender: TObject);
begin
  SetAskMode(False);
  SendText('Go ahead: carry out what you proposed.');
end;

procedure TAiChatWindow.aGoAheadUpdate(Sender: TObject);
begin
  aGoAhead.Enabled := CanGoAhead and not SessionBusy;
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
      S := ShortLine(S, 63);
      Item := TMenuItem.Create(miEditResend);
      Item.Caption := KitMenuCaption(Utf8ToIde(S));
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

{ a block of the transcript's own after what it shows (Data: what it is) - the answer's text ended first (EndText),
  the welcome gone; the next tool call begins a row of its own }
function TAiChatWindow.NewBlock(Style: TAiBlockStyle; const Data: string; EndText: Boolean): TAiViewBlock;
begin
  if EndText then EndAnswer;
  HideWelcome;
  FTools := nil;
  Result := FView.Add(Style);
  Result.Data := Data;
end;

{ the turn stopped short and can go on (Continue): an error, Stop, the tool rounds' or the cost limit, a refusal }
function TAiChatWindow.CanContinue: Boolean;
begin
  Result := (FSession <> nil) and FSession.CanRetry and
    (FSession.LastResult in [atrError, atrCancelled, atrLimit, atrCostLimit, atrRefused]);
end;

{ an answer in Ask mode that the assistant can carry out (Go Ahead) }
function TAiChatWindow.CanGoAhead: Boolean;
begin
  Result := FAskMode and (FSession <> nil) and (FSession.LastResult = atrDone);
end;

{ a turn begins: the work strip at the transcript's foot, Stop in Send's place }
procedure TAiChatWindow.BeginWork;
begin
  if not FView.Working then FView.StartWork('Working');
  if FWorking then Exit;
  FWorking := True;
  UpdateInfo;
end;

{ the chat's session is working on a turn }
function TAiChatWindow.SessionBusy: Boolean;
begin
  Result := (FSession <> nil) and FSession.Busy;
end;

{ a new chat that goes on from before the user's message at Index - the message in the input box to change, its
  pictures attached again, what the assistant changed from it on (files, forms, options) put back if the user wants
  (else the assistant is told it stays) - or, for -1, from the whole chat; the chat of before stays saved. A message
  the user wrote after a turn that stopped in the middle (Stop, the pause after the tool rounds, the cost limit, an
  error) shares the message of the tool results before it (TAiSession.Send): only the user's part of it goes, from
  the first block after the tools' results and pictures. Its turn is the number of the user's typed blocks up to it,
  one a message sent (a message that took two after a failed request has two) }
function TAiChatWindow.GoOnFrom(Index: Integer): Boolean;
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
  Result := False;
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
          'No keeps them as they are now, and the assistant is told so.', [Files.Count, Undoable])), AssistantTitle,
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
      if Index = 0 then
      begin
        Header.Title := '';
        Header.TitleBy := tbMessage;
      end;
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
      PutNote('Change your message and send it: a new chat goes on from here. The chat as it was stays in Chats.');
      if FPictures.Count > 0 then PutNote(Format('%d picture(s) attached again.', [FPictures.Count]));
      if Input.CanFocus then Input.SetFocus;
    end
    else
    begin
      PutNote('A copy of the chat goes on from here. The chat as it was stays in Chats.');
      SaveCurrentChat;
    end;
    Result := True;
  finally
    Pics.Free;
    Others.Free;
    Files.Free;
  end;
  FView.ScrollToEnd;
  UpdateInfo;
end;

procedure TAiChatWindow.aSendExecute(Sender: TObject);
var
  T: string;
begin
  { the text stays in the box when it could not be sent (no API key ...) }
  T := Input.Text;
  if SendText(T) then Input.Clear;
end;

{ while a question or a change waits in the transcript, the box holds an answer of the user's own (Other) }
procedure TAiChatWindow.aSendUpdate(Sender: TObject);
begin
  aSend.Enabled := (FAsking = nil) and (Input.GetTextLen > 0);
end;

procedure TAiChatWindow.aStopExecute(Sender: TObject);
begin
  if FAsking <> nil then FAnswerId := btnStopped;
  if FSession <> nil then FSession.Cancel;
end;

procedure TAiChatWindow.aStopUpdate(Sender: TObject);
begin
  aStop.Enabled := SessionBusy;
end;

procedure TAiChatWindow.aContinueExecute(Sender: TObject);
begin
  if (FSession = nil) or not FSession.CanRetry then Exit;
  { past the cost limit: as much again }
  if FSession.LastResult = atrCostLimit then Inc(FCostRaises);
  if not ReadyToSend then Exit;
  BeginWork;
  FSession.Retry;
end;

procedure TAiChatWindow.aContinueUpdate(Sender: TObject);
begin
  aContinue.Enabled := CanContinue;
end;

procedure TAiChatWindow.aNewChatExecute(Sender: TObject);
begin
  if SessionBusy then Exit;
  if FSession <> nil then FSession.Clear;
  ClearChat;
  UpdateInfo;
end;

procedure TAiChatWindow.aNewChatUpdate(Sender: TObject);
begin
  aNewChat.Enabled := not SessionBusy;
end;

procedure TAiChatWindow.aSettingsExecute(Sender: TObject);
var
  Was, Chosen: string;
  EditList: Boolean;
begin
  Was := '';
  if CurrentProvider <> nil then Was := CurrentProvider.Id;
  if not TAiSettingsDialog.Execute(HarnessSettings, EditList) then Exit;
  UpdateInlineCompletion;
  LookChanged;
  FillProviders;
  Chosen := '';
  if SelectedProvider <> nil then Chosen := SelectedProvider.Id;
  if not SameText(Chosen, Was) then ProviderChanged
  else UpdateInfo;
  if EditList then EditProviderList;
end;

{ the user's list of providers in the IDE's editor, made from the one the assistant came with when
  there is none; a save applies it (AiCatalog's watch) }
procedure TAiChatWindow.EditProviderList;
begin
  MakeProviderFile;
  if not KitOpenFile(ProviderFile) then
    MessageBox(Handle, PChar('The list of providers could not be opened: ' + ProviderFile), AssistantTitle,
      MB_OK or MB_ICONWARNING);
end;

procedure TAiChatWindow.aCopyExecute(Sender: TObject);
begin
  FView.CopyToClipboard;
end;

procedure TAiChatWindow.aCopyUpdate(Sender: TObject);
begin
  aCopy.Enabled := (FView <> nil) and FView.HasSelection;
end;

procedure TAiChatWindow.aSelectAllExecute(Sender: TObject);
begin
  FView.SelectAll;
end;

{ Ctrl+F shows the find bar, F3 and Shift+F3 go to the next and the previous match; True when Key was one of them }
function TAiChatWindow.FindKey(Key: Word): Boolean;
var
  Ctrl, Shift: Boolean;
begin
  Ctrl := GetKeyState(VK_CONTROL) < 0;
  Shift := GetKeyState(VK_SHIFT) < 0;
  Result := True;
  if (Key = Ord('F')) and Ctrl and not Shift and (GetKeyState(VK_MENU) >= 0) then aFind.Execute
  else if (Key = VK_F3) and not Ctrl and FindPanel.Visible then RunFind(Ord(not Shift) * 2 - 1)
  else Result := False;
end;

{ the find bar over the transcript, the selected text of one line to look for, else what was there }
procedure TAiChatWindow.aFindExecute(Sender: TObject);
var
  S: WideString;
begin
  S := FView.SelectedText;
  if (S <> '') and (Pos(WideString(#13), S) = 0) and (Length(S) <= 100) then FindEdit.Text := Utf8ToIde(WideToUtf8(S));
  { the box as far from the bar's top and its line as from its left edge, whatever its font made its height - known once
    its window is made, which sizes it -; the count and the buttons centred on it }
  FindPanel.Visible := True;
  FindEdit.HandleNeeded;
  FindEdit.Top := FindEdit.Left;
  FindPanel.Height := FindEdit.Height + FindEdit.Left * 2 + FindLine.Height;
  FindCountLabel.Top := FindEdit.Top + (FindEdit.Height - FindCountLabel.Height) div 2;
  FindBar.Top := FindEdit.Top + (FindEdit.Height - FindBar.Height) div 2;
  if FindEdit.CanFocus then FindEdit.SetFocus;
  FindEdit.SelectAll;
  RunFind(0);
end;

{ the find of the bar's text: Step 0 from the transcript's top on, 1 the next match, -1 the one before; its count
  beside it }
procedure TAiChatWindow.RunFind(Step: Integer);
begin
  FView.Find(WideIde(FindEdit.Text), Step);
  if FindEdit.Text = '' then FindCountLabel.Caption := ''
  else if FView.FindCount = 0 then FindCountLabel.Caption := 'No matches'
  else FindCountLabel.Caption := Format('%d of %d', [FView.FindIndex + 1, FView.FindCount]);
  { the bar's buttons after the count }
  FindBar.Left := FindCountLabel.Left + FindCountLabel.Width + 8;
end;

procedure TAiChatWindow.FindEditChange(Sender: TObject);
begin
  RunFind(0);
end;

{ Enter: the next match, Shift+Enter the one before; Esc closes the bar }
procedure TAiChatWindow.FindEditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    RunFind(Ord(not (ssShift in Shift)) * 2 - 1);
    Key := 0;
  end
  else if Key = VK_ESCAPE then
  begin
    aFindClose.Execute;
    Key := 0;
  end;
end;

procedure TAiChatWindow.aFindPreviousExecute(Sender: TObject);
begin
  RunFind(-1);
end;

procedure TAiChatWindow.aFindNextExecute(Sender: TObject);
begin
  RunFind(1);
end;

procedure TAiChatWindow.aFindMatchUpdate(Sender: TObject);
begin
  TAction(Sender).Enabled := FView.FindCount > 0;
end;

{ the find bar closed, its marks gone, the keyboard back in the input box }
procedure TAiChatWindow.aFindCloseExecute(Sender: TObject);
begin
  FindPanel.Visible := False;
  FView.EndFind;
  if Input.CanFocus then Input.SetFocus;
end;

procedure TAiChatWindow.InputChange(Sender: TObject);
begin
  { the user's edit ends a walk through the history }
  if not FRecalling then FHistory.Reset;
  FCompletion.Changed;
  UpdateChips;
end;

{ Up on the box's first line: the message sent before the one shown - the text typed comes back after the newest -;
  Down on its last line: the one after it. True when the box shows another text }
function TAiChatWindow.RecallHistory(Key: Word): Boolean;
var
  Line, Lines: Integer;
  T: string;
begin
  Result := False;
  Line := SendMessage(Input.Handle, EM_LINEFROMCHAR, WPARAM(-1), 0);
  Lines := SendMessage(Input.Handle, EM_GETLINECOUNT, 0, 0);
  if (Key = VK_UP) and (Line = 0) then Result := FHistory.Older(IdeToUtf8(Input.Text), T)
  else if (Key = VK_DOWN) and (Line = Lines - 1) then Result := FHistory.Newer(T);
  if not Result then Exit;
  FRecalling := True;
  try
    Input.Text := Utf8ToIde(NormalizeNewLines(T, #13#10));
    Input.SelStart := Input.GetTextLen;
  finally
    FRecalling := False;
  end;
end;

{ the user is wanted - an answer waits, or a turn ended - while the IDE is not the active application: the IDE's
  button on the taskbar flashes until it is, with a sound when Settings ask for it }
procedure TAiChatWindow.CallUser;
var
  Info: TFlashWInfo;
  W, Owner: HWND;
begin
  if Application.Active then Exit;
  { the window of the taskbar's button: the main form's last owner (Delphi 6's Application window, else itself) }
  if Application.MainForm <> nil then W := Application.MainForm.Handle else W := Application.Handle;
  Owner := GetWindow(W, GW_OWNER);
  while Owner <> 0 do
  begin
    W := Owner;
    Owner := GetWindow(W, GW_OWNER);
  end;
  FillChar(Info, SizeOf(Info), 0);
  Info.cbSize := SizeOf(Info);
  Info.hwnd := W;
  Info.dwFlags := FLASHW_TRAY or FLASHW_TIMERNOFG;
  FlashWindowEx(Info);
  if SoundWhenNeededSetting then MessageBeep(MB_ICONASTERISK);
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
  { Shift+Insert is the box's Paste as its menu's Ctrl+V is (the menu takes Ctrl+V before the IDE's Edit | Paste,
    which a picture alone on the clipboard leaves disabled) }
  if (Key = VK_INSERT) and (Shift = [ssShift]) then
  begin
    aInputPaste.Execute;
    Key := 0;
    Exit;
  end;
  { the list of commands or files first: Enter chooses there }
  K := Key;
  if FCompletion.KeyDown(Key, Shift) then
  begin
    FEatReturn := K = VK_RETURN;
    Exit;
  end;
  ChatKeyDown(Sender, Key, Shift);
  if (Shift = []) and RecallHistory(Key) then
  begin
    Key := 0;
    Exit;
  end;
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
    RunAction(aSend);
  end;
end;

{ the character of an Enter handled in InputKeyDown: #13, or #10 with Ctrl }
procedure TAiChatWindow.InputKeyPress(Sender: TObject; var Key: Char);
begin
  if ((Key = #13) or (Key = #10)) and FEatReturn then Key := #0;
  FEatReturn := False;
end;

end.