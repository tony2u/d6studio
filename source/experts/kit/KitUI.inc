{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

{ The look of the IDE experts' windows (source\experts\kit: the AI harness's unit AiUI, the Git expert's
  GitUI), after D6 Studio's views: the view's ground clBtnFace with
  its tool bar inside the content's flat 1 px frame in clBtnShadow, tool buttons with a square box
  in a tint of the accent colour, the IDE's fonts and icons, the status line at the foot of D6
  Studio's view. D6 Studio's own routines (SdUI) are in its EXE and the experts also load in Delphi$16's IDE, so they are written here again for them.
  - TKitWindowHook: a control's window procedure taken over, given back when the hook goes;
  - KitFlatToolBar: a tool bar drawn as D6 Studio's; KitLayoutBarLabel: a label in its row;
    KitCommandIcons: the commands' images - the IDE's, else glyphs of the icon font;
    KitGlyphIcons: the glyphs alone;
  - KitFlatFrame, KitPaintFrame: the flat 1 px frame of a window with WS_BORDER; KitFlatEdit;
    KitFrameBar: the row of a view's tool bar inside the view's frame; KitSplitGap: the gap between
    two sections inside that frame;
  - KitListRange: a list box's horizontal range, kept when the list gets a new window;
  - the IDE's fonts: KitIdeFont, KitCodeFont (the editor's), KitUseIdeFont (a form in them);
  - the IDE's icons: KitIdeImages, KitIdeActionImage (by the names of Delphi's actions);
  - KitGlyphImages: an image list from glyphs of Segoe Fluent Icons / Segoe MDL2 Assets;
  - KitCueText: a hint text in an empty memo;
  - KitViewStatus: a line in the status line of D6 Studio's view;
  - KitDrawDiffLine: a line of a diff, on the ground of its kind;
  - KitFindMenuItem: a menu's item by its name, in any submenu;
  - KitNewAction: an expert's action in the IDE's action list; TKitLocalMenu: an expert's items in
    the IDE's local menus (the code editor's of every edit window, the Messages view's);
  - TKitRichView: Rich Edit 4.1 (Msftedit.dll), read only, Unicode text appended in formats, links in it.
  The unit (interface: uses Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms,
  StdCtrls, ComCtrls, ImgList, CommCtrl, RichEdit, Menus, ActnList; implementation: uses ExtCtrls,
  TypInfo, Themes, ToolsAPI and the expert's text unit of KitText.inc) includes this file in its interface with
  KIT_INTERFACE defined and again in its implementation. }

{$IFDEF KIT_INTERFACE}

const
  { TKitRichView to itself: the end followed once a new size has settled }
  KitFollowEndMessage = WM_APP + $4B1;
  { a TPanel's Tag in a .dfm: the panel lies on an edit's ground (clWindow), and RAD Studio's theme gives it and the
    tool bars on it the edit's colour, not the style's panel colour (KitThemeForm) }
  KitEditGround = $4B4547;

type
  TKitWindowHook = class(TComponent)
  private
    FControl: TWinControl;
    FOldProc: TWndMethod;
  protected
    procedure Hook(var Message: TMessage); virtual;
    procedure CallOld(var Message: TMessage);
  public
    constructor Create(AControl: TWinControl); reintroduce;
    destructor Destroy; override;
    property Control: TWinControl read FControl;
  end;

  { how text is appended to a TKitRichView }
  TKitTextFormat = record
    Color: TColor;          // clDefault: clWindowText
    Back: TColor;           // clNone: the view's ground
    Bold, Italic: Boolean;
    Mono: Boolean;          // the code font (Consolas)
    SizeDelta: Integer;     // points more or less than the view's font
    Indent: Integer;        // pixels, the paragraph's left edge
    SpaceBefore: Integer;   // pixels before the paragraph
  end;

  { the box a TKitRichView shows over its foot while text came below the reader's place: the
    tool buttons' accent box (strong under the pointer), a down arrow and the caption in the accent
    colour; the view owns it, its parent is the view's }
  TKitNewTextBox = class(TCustomControl)
  private
    FHot: Boolean;
    FGround: TColor;
    procedure WMEraseBkgnd(var Message: TWMEraseBkgnd); message WM_ERASEBKGND;
    procedure WMMouseWheel(var Message: TMessage); message WM_MOUSEWHEEL;
    procedure CMMouseEnter(var Message: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var Message: TMessage); message CM_MOUSELEAVE;
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    { the size of the caption in the font }
    procedure FitSize;
    { the box for View, in View's parent: View's font, ACaption, on AGround, its size for the caption }
    procedure Prepare(View: TControl; const ACaption: string; AGround: TColor);
    { centred over View's client area, its foot a third of its height above Bottom (View's client coordinates) }
    procedure PlaceOver(View: TControl; Bottom: Integer);
    { the ground it lies on (its owner's colour; a TKitRichView's own is taken as it is) }
    property Ground: TColor read FGround write FGround;
    property OnClick;
  end;

  { text appended (AddText): its characters, whether it is in the code font (Mono) and its size against that font's,
    its colours as they were given - the code font and the theme's colours are applied to it again when they change }
  TKitTextRun = record
    Start, Stop: Integer;
    SizeDelta: Integer;
    Mono: Boolean;
    Color, Back: TColor;
  end;

  { text of a TKitRichView that opens something when it is clicked (AddLink): its characters and what it opens }
  TKitLink = record
    Start, Stop: Integer;
    Target: string;
  end;

  TKitLinkEvent = procedure(Sender: TObject; const Target: string) of object;
  { a TKitRichView's step that formats its text again (the code font, the colours) }
  TKitReformatStep = procedure of object;

  TKitRichView = class(TWinControl)
  private
    FPadding: TRect;
    FLastChar: WideChar;      // the last character appended: #13 or #0 start a paragraph
    FCodeFontName: string;
    FCodeFontSize: Integer;
    FRuns: array of TKitTextRun;
    FRunCount: Integer;
    FCodeRunsStale: Boolean;  // the code font changed without a window: the runs take it in CreateWnd
    FSaved: {$IFDEF UNICODE}RawByteString{$ELSE}string{$ENDIF};  // the text as RTF while the window is made again
    FSavedBottom: Boolean;    // the reader's place while the text is laid out again (SavePlace): the bottom,
    FSavedTop: Integer;       // else the character at the top of the text rectangle
    FSavedTopY: Integer;      // and its line's top, from the rectangle's top (0 or less)
    FBehind: Boolean;         // text came below the reader's place since the view was last at the bottom
    FChanging: Boolean;       // AddText, Clear, CreateWnd or SetCodeFont change the text and set the place
    FEndPending: Boolean;     // at the end, to be scrolled there once the size settles (WMSize)
    FEndPosted: Boolean;      // ... KM_FOLLOWEND is on its way
    FNewTextCaption: string;
    FNewTextBox: TKitNewTextBox;
    FFramed: Boolean;
    FLinks: array of TKitLink;  // sorted by Start, none overlapping
    FLinkCount: Integer;
    FDownLink: Integer;         // the link the left button went down on, -1: none
    FOnLinkClick: TKitLinkEvent;
    function LinkIndex(CharIndex: Integer): Integer;
    function LinkAt(X, Y: Integer): Integer;
    function GetLink(Index: Integer): TKitLink;
    procedure WMSetCursor(var Message: TWMSetCursor); message WM_SETCURSOR;
    procedure WMLButtonDown(var Message: TWMLButtonDown); message WM_LBUTTONDOWN;
    procedure WMLButtonUp(var Message: TWMLButtonUp); message WM_LBUTTONUP;
    procedure WMSize(var Message: TWMSize); message WM_SIZE;
    procedure WMEraseBkgnd(var Message: TWMEraseBkgnd); message WM_ERASEBKGND;
    procedure WMNCPaint(var Message: TWMNCPaint); message WM_NCPAINT;
    procedure WMPaint(var Message: TWMPaint); message WM_PAINT;
    procedure WMWindowPosChanged(var Message: TWMWindowPosChanged); message WM_WINDOWPOSCHANGED;
    procedure CMColorChanged(var Message: TMessage); message CM_COLORCHANGED;
    procedure CMFontChanged(var Message: TMessage); message CM_FONTCHANGED;
    procedure ApplyPadding;
    procedure ApplyColor;
    function AtBottom: Boolean;
    procedure LayOutAll;
    procedure SavePlace;
    procedure RestorePlace;
    function BeginChange(Freeze: Boolean): Boolean;
    procedure EndChange(Frozen: Boolean; FromY: Integer);
    procedure KMFollowEnd(var Message: TMessage); message KitFollowEndMessage;
    procedure SetBehind(Value: Boolean);
    procedure FitNewTextBox;
    procedure MoveNewTextBox;
    procedure NewTextBoxClick(Sender: TObject);
    procedure AddRun(Start, Stop: Integer; const Fmt: TKitTextFormat);
    procedure FormatRange(Start, Stop: Integer; const CF: TCharFormat2W);
    procedure SetRunColors(var CF: TCharFormat2W; Color, Back: TColor);
    procedure FormatCodeRuns;
    procedure FormatColors;
    procedure Reformat(Step: TKitReformatStep);
    procedure SetCodeFontName(const Value: string);
    procedure SetCodeFontSize(Value: Integer);
    procedure SetFramed(Value: Boolean);
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure CreateWnd; override;
    procedure DestroyWnd; override;
    procedure WndProc(var Message: TMessage); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    { Text (UTF-16, line ends #13) at the end, in Fmt; the view stays at the bottom when it was
      there, else where it was, and a selection stays selected }
    procedure AddText(const Text: WideString; const Fmt: TKitTextFormat);
    { the text from Start up to Stop (character indexes, TextLength's count) made a link to Target: in the accent
      colour and underlined, the hand pointer over it, a click on it - no text selected by it - gives Target to
      OnLinkClick. The text is there already; a link over another one is not made }
    procedure AddLink(Start, Stop: Integer; const Target: string);
    { the target of the link over the character CharIndex; '' where there is none }
    function LinkTarget(CharIndex: Integer): string;
    procedure Clear;
    procedure CopyToClipboard;
    procedure SelectAll;
    function TextLength: Integer;
    function HasSelection: Boolean;
    procedure ScrollToEnd;
    { the font of Mono text, the text there included (its sizes keep their SizeDelta), the reader's
      place kept. The view takes the editor's (KitCodeFont) when D6 Studio's notice comes
      (KitEditorOptionsMessage) and when its window is made (a window that did not exist missed it) }
    procedure SetCodeFont(const Name: string; Size: Integer);
    property CodeFontName: string read FCodeFontName write SetCodeFontName;
    property CodeFontSize: Integer read FCodeFontSize write SetCodeFontSize;
    { text came below the reader's place, and the view has not been at the bottom since }
    property Behind: Boolean read FBehind;
    { the caption of the box (TKitNewTextBox) over the view's foot while Behind; a click on it goes
      to the end, from where the view follows the text again. '': no box }
    property NewTextCaption: string read FNewTextCaption write FNewTextCaption;
    { the flat 1 px frame of the views round the text (True); False: none, the view a section inside a frame
      that holds it (KitFlatFrame on its parent) }
    property Framed: Boolean read FFramed write SetFramed;
    property LinkCount: Integer read FLinkCount;
    { the links in the order of the text }
    property Links[Index: Integer]: TKitLink read GetLink;
    property OnLinkClick: TKitLinkEvent read FOnLinkClick write FOnLinkClick;
  published
    property Align;
    property Anchors;
    property Color default clWindow;
    property Font;
    property ParentFont;
    property PopupMenu;
    property TabOrder;
    property TabStop default True;
    property Visible;
  end;

{ RAD Studio's IDE theme (light, dark ...) over the experts' forms; Delphi 6's IDE and D6 Studio have none, and these
  change nothing there. KitThemed: RAD Studio's theming is on; KitColor: C as the theme paints it (a system colour
  mapped, any other as it is) - a canvas's colours take it, as a canvas maps no system colour itself; KitRGB: its
  RGB, as ColorToRGB; KitThemeForm: the form's class registered with the theming services and the theme applied (its
  controls' colours, the lines of its TShapes), again on a change of the theme while it is open. KitUseIdeFont calls
  it: every expert's form is themed }
function KitThemed: Boolean;
function KitColor(C: TColor): TColor;
function KitRGB(C: TColor): Longint;
procedure KitThemeForm(Form: TCustomForm);

function KitBlend(A, B: TColor; Percent: Integer): TColor;   // Percent of A, the rest of B
{ C in the colours of the theme now: a blend KitBlend made (under another theme too) blended again; any other colour
  as it is }
function KitThemeColor(C: TColor): TColor;
{ the brightness (0..255) of the colour R G B }
function KitLuminance(R, G, B: Integer): Integer;
{ RAD Studio's theme gives the views a dark ground (its icons in IntelliJ's dark variants); False in an IDE without themes }
function KitDarkTheme: Boolean;
{ a DIB section of 32 bits, Width x Height, top-down, and its pixels }
function KitNewDib(Width, Height: Integer; out Bits: PCardinal): HBITMAP;
function KitAccent: TColor;                                   // text in the accent colour (KitInk's)
{ C for text or a mark on the window's ground; where the theme makes it too pale there (RAD Studio's light theme's
  highlight), Windows' link colour, else the text colour }
function KitInk(C: TColor): TColor;
{ R of DC filled with Color in the theme's colours (KitRGB) }
procedure KitFillRect(DC: HDC; const R: TRect; Color: TColor);
{ R's outline, 1 px, in Color (the theme's) }
procedure KitFrameRect(DC: HDC; const R: TRect; Color: TColor);
{ the accent box of D6 Studio's tool buttons in R, on Ground: light under the pointer, Strong when pressed or checked }
procedure KitDrawAccent(DC: HDC; const R: TRect; Ground: TColor; Strong: Boolean);
{ lines through Pts in Color (the theme's), Width pixels wide }
procedure KitDrawLines(DC: HDC; Pts: array of TPoint; Color: TColor; Width: Integer);
{ a chevron in the square of side S at X, Y: right (closed) or down (open, a drop-down's) }
procedure KitDrawChevron(DC: HDC; X, Y, S: Integer; Down: Boolean; Color: TColor; Width: Integer);
function KitFormat(Color: TColor): TKitTextFormat;             // a plain format of that colour

{ Bar drawn in D6 Studio's style: no erase, double-buffered, the box of a button under the
  pointer, pressed or checked; the bar draws the image (TBSTYLE_TRANSPARENT on comctl32 5, which
  would otherwise draw it on the button face over that box) }
procedure KitFlatToolBar(Bar: TToolBar);

{ Control, a window with WS_BORDER, framed by the flat 1 px line of D6 Studio's views (a TPanel
  has WS_BORDER with BorderStyle bsSingle and Ctl3D False) }
procedure KitFlatFrame(Control: TWinControl);
{ the flat frame over Windows' own black one of a WS_BORDER window, after its WM_NCPAINT }
procedure KitPaintFrame(Wnd: HWND);
{ an edit or a combo box framed by the same flat line instead of the theme's frame (D6 Studio's
  UIFlatBorder) }
procedure KitFlatEdit(Control: TWinControl);
{ Row, the panel at a view's top that holds its tool bar Bar, inside the view's frame as D6 Studio's view bars are:
  the frame's top and sides and 2 px above and beside what it holds, in its colour, are its non-client area; Bar at
  the row's top and the row 2 px higher than Bar - 2 px below the buttons as above them, as D6 Studio's bars -, what
  else it holds no higher than Bar (KitLayoutBarLabel); the control under it, along the whole width (KitFlatFrame),
  gives the line between them. Once: after the form is laid out for the UI font (KitUseIdeFont) }
procedure KitFrameBar(Row: TWinControl; Bar: TControl);
{ Control, a TSplitter or a TPaintBox between two sections of a view inside its one frame (the sections without
  frames of their own), drawn as D6 Studio's gap between a view's two sides: the face colour between two flat 1 px
  lines along its long sides (top and bottom; left and right when it is aligned left or right) }
procedure KitSplitGap(Control: TControl);
{ a view in D6 Studio's look, once (InitLook, after KitUseIdeFont): its tool bar Bar flat (KitFlatToolBar) in the row
  Row inside the view's frame (KitFrameBar), the frame round Body - the control under the row, which holds the
  sections - (KitFlatFrame) and the gaps between the sections (KitSplitGap) }
procedure KitFrameView(Row: TWinControl; Bar: TToolBar; Body: TWinControl; const Gaps: array of TControl);
{ the size Form's .dfm gives it (Width and Height, else ClientWidth and ClientHeight), at Form's DPI in RAD Studio; False
  when it has no .dfm or none of them }
function KitDesignSize(Form: TCustomForm; out Width, Height: Integer): Boolean;
{ RAD Studio: a view it has no place saved for comes floating in the screen's top-left corner at 209 x 121 (its
  desktop's default): the view at its designed size, centred on the IDE's main window. A place RAD Studio saved, and
  every view in Delphi 6's IDE and D6 Studio, stay as they are. KitFrameView calls it }
procedure KitPlaceNewView(Form: TCustomForm);
{ Width x Height centred on the IDE's main window, inside its monitor's work area (smaller where it does not fit) }
function KitCentredOnIde(Width, Height: Integer): TRect;
{ what of Form does not follow RAD Studio's theme now - its style (StyleName) another theme's, a tool bar not in the
  theme's colour -, one line each; '' when it all does, and in an IDE without themes }
function KitThemeMisses(Form: TCustomForm): string;

{ List's horizontal range Width pixels (LB_SETHORIZONTALEXTENT), set now and again whenever the list
  gets a new window: the VCL makes a control's window again when the control, or a form that holds
  it, gets another parent (a view docked or floated), and a new list box has no range }
procedure KitListRange(List: TCustomListBox; Width: Integer);

{ the IDE's UI font: its main window's (D6 Studio's UI font, Delphi 6's own) }
procedure KitIdeFont(Font: TFont);
{ the font of the IDE's code editor (IOTAEditOptions); Consolas 10 when it cannot be read }
procedure KitCodeFont(out Name: string; out Size: Integer);
{ the notice D6 Studio sends every window of the IDE when options were applied
  (RegisterWindowMessage('D6Studio.EditorOptionsChanged')); Delphi 6's and RAD Studio's IDEs send none: there the kit
  sends it itself when it sees the editor's font change, while a form of KitUseIdeFont's is open }

function KitEditorOptionsMessage: UINT;
{ the IDE is D6 Studio (its title begins with its name: 'D6 Studio - Project1' once a project is open) }
function KitInD7Studio: Boolean;
{ Msg is that notice (never WM_NULL, also when the message could not be registered) }
function KitIsEditorOptionsMessage(Msg: UINT): Boolean;
{ Form, designed in Segoe UI 9 (a text height of DesignTextHeight) with its code in Consolas, in
  the IDE's fonts: laid out again for the UI font's text height (ScaleBy), its controls in Segoe UI
  in the UI font (their sizes in proportion), those in Consolas in the editor's font - again at
  each KitEditorOptionsMessage }
procedure KitUseIdeFont(Form: TCustomForm; DesignTextHeight: Integer = 15);

{ the IDE's image list (INTAServices), nil without one }
function KitIdeImages: TCustomImageList;
{ the image of the IDE's action Name (Delphi's names: 'EditCopyCommand' ...), -1 without one }
function KitIdeActionImage(const Name: string): Integer;

{ the icon font of this Windows ('' when there is none) }
function KitIconFont: string;
{ Images (16 x 16) made of the icon font's glyphs Codes, in Color - for a ground of Ground where
  comctl32 is older than 6 and draws no alpha (Delphi 6's IDE); False without an icon font }
function KitGlyphImages(Images: TCustomImageList; const Codes: array of Word; Color: TColor;
  Ground: TColor = clBtnFace): Boolean;

{ Edit shows Cue in clGrayText while it is empty: a memo drawn by a hook - its OnChange must repaint it (Invalidate) -,
  a single-line edit by Windows (EM_SETCUEBANNER, also while it has the focus) }
procedure KitCueText(Edit: TCustomEdit; const Cue: string);

{ the width of W in C's font }
function KitTextWidthW(C: TCanvas; const W: WideString): Integer;
{ W on the clipboard as Unicode text (Wnd: the clipboard's owner); False when the clipboard could not be opened }
function KitSetClipboardText(Wnd: HWND; const W: WideString): Boolean;
{ S as a menu item's or a button's caption: an ampersand in it shown, not taken as the accelerator's mark }
function KitMenuCaption(const S: string): string;

const
  { the code editor's font where the IDE names none, and in place of a bitmap font }
  DesignCodeFont = 'Consolas';

{ a dialog in the IDE's font (KitUseIdeFont); its edits and combo boxes keep the theme's frame, which
  shows the focus, as the IDE's own dialogs do (KitFlatEdit is for the views' boxes); its flat lines in
  cl3DLight in clBtnShadow while Windows' high contrast is on; Esc in a multi-line memo of a modal one
  presses its Cancel button, as in any other control; centred on the IDE's main window, or on that window's
  monitor when the window is smaller than the dialog (Delphi 6's main window is a bar) }
procedure KitPrepareDialog(Form: TCustomForm);
{ a section of a dialog: its heading in the accent colour, its flat rule from 8 px after the heading
  to where the rule ends in the .dfm }
procedure KitSection(Heading: TLabel; Rule: TControl);

{ Lbl in the row of Bar (their parent), between the bar's end (8 px after it) and 6 px before the
  row's right edge, as high as the buttons: Full; Short where Full does not fit; then its end cut
  with an ellipsis. Its hint: Hint, else the whole of Full }
procedure KitLayoutBarLabel(Lbl: TLabel; Bar: TToolBar; const Full, Short: string; const Hint: string = '');

{ the commands' images. The actions' ImageIndex in the .dfm index IdeActions and Glyphs: the
  commands show the IDE's own images of its actions IdeActions (Delphi's names, so they follow the
  IDE's icon set; '' a command without an image, '?' before a name the IDE may lack); when the IDE
  lacks one that is needed, every command shows its glyph of the icon font instead (GlyphImages and
  GlyphDisabledImages are filled); without an icon font, Bars show captions. Bars and Menus get the
  images }
procedure KitCommandIcons(Actions: TCustomActionList; const Bars: array of TToolBar;
  const Menus: array of TMenu; const IdeActions: array of string; const Glyphs: array of Word;
  GlyphImages, GlyphDisabledImages: TCustomImageList);
{ the commands' images from the icon font alone: the actions' ImageIndex in the .dfm index Glyphs
  (GlyphImages and GlyphDisabledImages are filled); without an icon font, Bars show captions }
procedure KitGlyphIcons(Actions: TCustomActionList; const Bars: array of TToolBar;
  const Menus: array of TMenu; const Glyphs: array of Word; GlyphImages, GlyphDisabledImages: TCustomImageList);
{ Images (16 x 16) of the cells Cells of the expert's bitmap resource ResName (RCDATA: a 32-bit bitmap
  with straight alpha, one row of 16 x 16 cells - the images in the order of their
  recipes); Grey: greyed as Visual Studio greys a disabled image. With
  alpha where comctl32 6 blends it (D6 Studio), else blended onto clBtnFace and masked (Delphi 6's
  IDE, comctl32 5). False when there is no such resource or it lacks a cell }
function KitBitmapImages(Images: TCustomImageList; const ResName: string; const Cells: array of Integer;
  Grey: Boolean): Boolean;
{ the commands' images from the bitmap resource ResName: the actions' ImageIndex in the .dfm index
  Cells (Images and DisabledImages are filled); without the resource, Bars show captions }
procedure KitBitmapIcons(Actions: TCustomActionList; const Bars: array of TToolBar;
  const Menus: array of TMenu; const ResName: string; const Cells: array of Integer;
  Images, DisabledImages: TCustomImageList);
{ the cell Cell of the expert's bitmap resource ResName (as KitBitmapImages reads it) added to the
  IDE's image list, which its main menu, tool bars and action list show: its index there for an
  action's ImageIndex, -1 without the list, the resource or the cell. Through
  INTAServices.AddMasked under Ident, so that the expert loaded again gets the index it had (an
  image list keeps what was added to it). Where comctl32 6 blends alpha (D6 Studio) a 32-bit bitmap
  with the image's straight alpha, which D6 Studio's list keeps; else (Delphi 6's IDE) its colours
  blended onto clBtnFace, the pixels the image hardly covers clFuchsia, the mask colour }
function KitIdeImage(const ResName: string; Cell: Integer; const Ident: string): Integer;

{ S in the status line of D6 Studio's view that holds Form, whose parent answers the registered
  message D6Studio.ExpertViewStatus (SdOtaViews); '' takes the line away. False where the parent
  does not answer (Delphi 6's dock sites, a floating form): the form shows a line of its own there }
function KitViewStatus(Form: TCustomForm; const S: string): Boolean;

{ a view that shows Shown in place of Hidden keeps the keyboard: when it is in Hidden (or in one of
  its children) it goes to Shown, which is visible already - once Hidden is hidden, the VCL would
  give it to the form }
procedure KitPassKeyboard(Hidden, Shown: TWinControl);

const
  { the kinds of the lines of a diff }
  KitDiffSame = 0;
  KitDiffRemoved = 1;
  KitDiffAdded = 2;

{ the ground of a line of a diff of the kind (context: clWindow) and the colour of its mark }
procedure KitDiffColors(Kind: Integer; out Ground, MarkColor: TColor);
{ a line of a diff in R of C (in its font): the ground of its kind, its mark (' ', '-', '+')
  centred in the first MarkWidth pixels and the text after them - grey when it is context }
procedure KitDrawDiffLine(C: TCanvas; const R: TRect; Kind: Integer; const Text: WideString;
  MarkWidth: Integer);

{ the item of Items called Name, in any submenu (the IDE's main menu: experts find their places by
  Delphi's names); nil when there is none }
function KitFindMenuItem(Items: TMenuItem; const Name: string): TMenuItem;
{ Menu below its tool button Button (its PopupComponent), as a drop-down button's arrow shows it }
procedure KitDropMenu(Menu: TPopupMenu; Button: TToolButton);
{ the height of Bar's buttons as the tool bar makes them (its window made): the highest; ButtonHeight without buttons.
  A row sized by it does not cut them where a form laid out for a small UI font (Delphi 6's) made the row lower }
function KitToolButtonsHeight(Bar: TToolBar): Integer;

{ an expert's action in the IDE's action list (INTAServices.ActionList), which its menus and the IDE's
  key and tool bar customizing show: AName its component name, ImageIndex in the IDE's image list
  (KitIdeImage; -1: none); the caller frees it }
function KitNewAction(const ACaption, AName, Category: string; ImageIndex: Integer;
  Handler, Update: TNotifyEvent): TAction;

type
  { An expert's items at the end of the IDE's local menus of a name: the TPopupMenu components called
    so in any form (the code editor's EditorLocalMenu of every edit window, the Messages view's
    MsgViewPopupMenu ...). With a caption they are a submenu of it, else items of their own after a
    separator. Put there at once, when a file is opened (an IDE notifier: it may bring an edit window)
    and when a window comes (a timer counts the forms: Delphi 6's View | New Edit Window opens one and
    no file), taken away when the object goes. Each item is owned
    by its menu, so it goes with a window that goes first; forms being designed are left alone (the
    items would be saved into their form file). }
  TKitLocalMenu = class
  private
    FMenuNames: TStringList;
    FName: string;
    FCaption: string;
    FImage: Integer;
    FActions: TList;
    FTimer: TComponent;
    FFormCount: Integer;
    FNotifier: Integer;
    procedure TimerTick(Sender: TObject);
    procedure Remove;
  public
    { MenuNames: the popup menus' component names; AName: the components' names (AName, AName + 'Sep',
      AName + 'N'); ACaption '': no submenu; AImage: the submenu's image in the IDE's image list }
    constructor Create(const MenuNames: array of string; const AName, ACaption: string; AImage: Integer);
    destructor Destroy; override;
    { an item of A (nil: a separator), in this order; then Install }
    procedure Add(A: TAction);
    { the items in every such menu that has none yet }
    procedure Install;
  end;

  { An expert's buttons at the end of the IDE's standard tool bar (INTAServices.ToolBar[sStandardToolBar]),
    after a separator of their own, owned by the object and freed with it. A button the IDE frees first -
    its Customize drags it off or moves it, it fills the bar again - takes itself out of its owner. An
    action without a hint gets its caption as one, the tool tip of its button. In D6 Studio only: Delphi 6's
    IDE streams every button of its tool bars into its registry key when it closes and makes them again at
    its start, before the packages load - an expert's button came back blank (its action has no owner to
    name it by), the expert added its own again, and unloading the package hit the IDE's own handling of the
    bar; there the commands stay in the menus. }
  TKitToolButtons = class(TComponent)
  public
    constructor Create(const Actions: array of TCustomAction); reintroduce;
  end;

{$ELSE}

{ ---------------------------------------------------------------- colours }

{ ---------------------------------------------------------------- RAD Studio's theme }

{$IFDEF UNICODE}
type
  { an image list made from a bitmap resource (KitBitmapImages), made again when the theme changes }
  TKitIconSet = class
  public
    Images: TCustomImageList;
    ResName: string;
    Cells: array of Integer;
    Grey: Boolean;
  end;

  { the forms themed (KitThemeForm) and the image lists of the icons, forgotten as they go }
  TKitThemedForms = class(TComponent)
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    Forms: TList;
    IconSets: TList;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

  { the theme changed: the open forms themed again }
  TKitThemeNotifier = class(TNotifierObject, INTAIDEThemingServicesNotifier)
  public
    procedure ChangingTheme;
    procedure ChangedTheme;
  end;

var
  ThemedForms: TKitThemedForms;
  ThemeNotifier: Integer = -1;

function ThemingServices(out TS: IOTAIDEThemingServices): Boolean;
begin
  Result := (BorlandIDEServices <> nil) and Supports(BorlandIDEServices, IOTAIDEThemingServices, TS) and
    TS.IDEThemingEnabled;
end;

constructor TKitThemedForms.Create(AOwner: TComponent);
begin
  inherited;
  Forms := TList.Create;
  IconSets := TList.Create;
end;

destructor TKitThemedForms.Destroy;
var
  I: Integer;
begin
  Forms.Free;
  if IconSets <> nil then
    for I := 0 to IconSets.Count - 1 do TObject(IconSets[I]).Free;
  IconSets.Free;
  inherited;
end;

procedure TKitThemedForms.Notification(AComponent: TComponent; Operation: TOperation);
var
  I: Integer;
begin
  inherited;
  if Operation <> opRemove then Exit;
  if Forms <> nil then Forms.Remove(AComponent);
  if IconSets <> nil then
    for I := IconSets.Count - 1 downto 0 do
      if TKitIconSet(IconSets[I]).Images = AComponent then
      begin
        TObject(IconSets[I]).Free;
        IconSets.Delete(I);
      end;
end;

function KitThemedForms: TKitThemedForms;
begin
  if ThemedForms = nil then ThemedForms := TKitThemedForms.Create(nil);
  Result := ThemedForms;
end;
{$ENDIF}

{ IntelliJ's colours of its light icons and of their dark variants, as its *_dark.svg files have them }
const
  DarkIconColors: array[0..23, 0..1] of Cardinal = (
    ($6C707E, $CED0D6), ($3574F0, $548AF7), ($EBECF0, $43454A), ($DB3B4B, $DB5C5C), ($208A3C, $57965C),
    ($EDF3FF, $25324D), ($F2FCF3, $253627), ($E66D17, $C77D55), ($FFF7F7, $402929), ($E55765, $DB5C5C),
    ($FFAF0F, $F2C55C), ($A8ADBD, $868A91), ($FFF4EB, $45322B), ($E7EFFD, $25324D), ($834DF0, $B589EC),
    ($4682FA, $548AF7), ($55A76A, $57965C), ($369650, $57965C), ($818594, $9DA0A8), ($C27D04, $D6AE58),
    ($FAF5FF, $2F2936), ($FFFAEB, $3D3223), ($313547, $F0F1F2), ($C9CCD6, $5A5D63));

{ a pixel of an icon (straight alpha, $AARRGGBB) in the colour IntelliJ's dark variant gives it: the nearest colour of
  the table when it lies near (a colour blended or rounded on its way into the bitmap), else as it is }
function DarkIconPixel(P: Cardinal): Cardinal;
var
  I, Best, D, BestD: Integer;
  C: Cardinal;
begin
  Best := -1;
  BestD := 25;
  for I := 0 to High(DarkIconColors) do
  begin
    C := DarkIconColors[I, 0];
    D := Abs(Integer((P shr 16) and $FF) - Integer((C shr 16) and $FF)) +
      Abs(Integer((P shr 8) and $FF) - Integer((C shr 8) and $FF)) + Abs(Integer(P and $FF) - Integer(C and $FF));
    if D < BestD then
    begin
      Best := I;
      BestD := D;
    end;
  end;
  if Best < 0 then Result := P
  else Result := P and $FF000000 or DarkIconColors[Best, 1];
end;

{$IFDEF UNICODE}
{ Images to be made again from ResName's Cells when the theme changes }
procedure RememberIconSet(Images: TCustomImageList; const ResName: string; const Cells: array of Integer;
  Grey: Boolean);
var
  I: Integer;
  S: TKitIconSet;
begin
  S := nil;
  for I := 0 to KitThemedForms.IconSets.Count - 1 do
    if TKitIconSet(KitThemedForms.IconSets[I]).Images = Images then S := KitThemedForms.IconSets[I];
  if S = nil then
  begin
    S := TKitIconSet.Create;
    S.Images := Images;
    KitThemedForms.IconSets.Add(S);
    Images.FreeNotification(KitThemedForms);
  end;
  S.ResName := ResName;
  SetLength(S.Cells, Length(Cells));
  for I := 0 to High(Cells) do S.Cells[I] := Cells[I];
  S.Grey := Grey;
end;
{$ENDIF}

function KitThemed: Boolean;
{$IFDEF UNICODE}
var
  TS: IOTAIDEThemingServices;
{$ENDIF}
begin
  {$IFDEF UNICODE}
  Result := ThemingServices(TS);
  {$ELSE}
  Result := False;
  {$ENDIF}
end;

function KitColor(C: TColor): TColor;
{$IFDEF UNICODE}
var
  TS: IOTAIDEThemingServices;
{$ENDIF}
begin
  Result := C;
  {$IFDEF UNICODE}
  if ThemingServices(TS) and (TS.StyleServices <> nil) then Result := TS.StyleServices.GetSystemColor(C);
  {$ENDIF}
end;

function KitRGB(C: TColor): Longint;
begin
  Result := ColorToRGB(KitColor(C));
end;

function KitLuminance(R, G, B: Integer): Integer;
begin
  Result := (30 * R + 59 * G + 11 * B) div 100;
end;

function KitDarkTheme: Boolean;
var
  C: Longint;
begin
  Result := KitThemed;
  if Result then
  begin
    C := KitRGB(clBtnFace);
    Result := KitLuminance(GetRValue(C), GetGValue(C), GetBValue(C)) < 128;
  end;
end;

{$IFDEF UNICODE}
{ the theme over Form: the style of the IDE's theme (its StyleName: ApplyTheme sets it when a form is made, not when the
  theme changes), its controls (ApplyTheme), the lines of its shapes (a TShape paints with its canvas: its system
  colours kept in its Tag, mapped each time), the panels that pad an edit in the edit's colour and the controls of the
  kit that keep a colour of their own (CM_SYSCOLORCHANGE), then all of it painted again }
{ C lies on a panel the AI harness's composer marks with the Tag KitEditGround: the edit's colour }
function OnEditGround(C: TControl): Boolean;
begin
  Result := (C.Parent is TPanel) and (C.Parent.Tag = KitEditGround);
end;

{ the edit's colour in the theme now; the window's colour while the theme has no style }
function EditGroundColor: TColor;
var
  TS: IOTAIDEThemingServices;
begin
  if ThemingServices(TS) and (TS.StyleServices <> nil) then Result := TS.StyleServices.GetStyleColor(scEdit)
  else Result := clWindow;
end;

procedure ApplyKitTheme(TS: IOTAIDEThemingServices; Form: TCustomForm);
var
  I: Integer;
  S: TShape;
  P: TPanel;
  Bar: TToolBar;
begin
  if (TS.StyleServices <> nil) and IsPublishedProp(Form, 'StyleName') then
    SetStrProp(Form, 'StyleName', TS.StyleServices.Name);
  { a tool bar as before any theme: ApplyTheme gives it a gradient in its theme's colours (DrawingStyle,
    GradientStartColor ...) and its Color, values which it leaves when the theme changes }
  for I := 0 to Form.ComponentCount - 1 do
    if Form.Components[I] is TToolBar then
    begin
      TToolBar(Form.Components[I]).DrawingStyle := ComCtrls.dsNormal;
      TToolBar(Form.Components[I]).Color := clBtnFace;
    end;
  TS.ApplyTheme(Form);
  for I := 0 to Form.ComponentCount - 1 do
    if Form.Components[I] is TShape then
    begin
      S := TShape(Form.Components[I]);
      if S.Tag = 0 then S.Tag := NativeInt(S.Pen.Color) xor $40000000;
      S.Pen.Color := KitColor(TColor(S.Tag xor $40000000));
    end
    else if Form.Components[I] is TPanel then
    begin
      { a panel round one edit filling it, BorderWidth its padding, and a panel whose Tag is KitEditGround (the AI
        harness's composer round its input box): in the edit's colour - styled, it would paint the style's panel
        colour, a band round the edit }
      P := TPanel(Form.Components[I]);
      if ((P.BorderWidth > 0) and (P.ControlCount = 1) and (P.Controls[0] is TCustomEdit) and
        (P.Controls[0].Align = alClient)) or (P.Tag = KitEditGround) then
      begin
        P.StyleElements := P.StyleElements - [seClient];
        P.Color := EditGroundColor;
      end;
    end
    else if (Form.Components[I] is TToolBar) and OnEditGround(TToolBar(Form.Components[I])) then
    begin
      { a tool bar on a panel of KitEditGround: the edit's colour too - the window's while the theme has no style yet
        (the IDE starting with the view open); KitFlatToolBar's bars paint the theme's as it is when they paint }
      Bar := TToolBar(Form.Components[I]);
      Bar.StyleElements := Bar.StyleElements - [seClient];
      Bar.Color := EditGroundColor;
    end;
  { the controls' style hooks take the form's style again }
  Form.Perform(CM_STYLECHANGED, 0, 0);
  Form.Perform(CM_SYSCOLORCHANGE, 0, 0);
  if Form.HandleAllocated then
    RedrawWindow(Form.Handle, nil, 0, RDW_INVALIDATE or RDW_ERASE or RDW_FRAME or RDW_ALLCHILDREN);
end;

procedure TKitThemeNotifier.ChangingTheme;
begin
end;

procedure TKitThemeNotifier.ChangedTheme;
var
  TS: IOTAIDEThemingServices;
  I: Integer;
begin
  if (ThemedForms = nil) or not ThemingServices(TS) then Exit;
  for I := 0 to ThemedForms.IconSets.Count - 1 do
    with TKitIconSet(ThemedForms.IconSets[I]) do KitBitmapImages(Images, ResName, Cells, Grey);
  for I := 0 to ThemedForms.Forms.Count - 1 do ApplyKitTheme(TS, TCustomForm(ThemedForms.Forms[I]));
end;
{$ENDIF}

procedure KitThemeForm(Form: TCustomForm);
{$IFDEF UNICODE}
var
  TS: IOTAIDEThemingServices;
{$ENDIF}
begin
  {$IFDEF UNICODE}
  if (Form = nil) or not ThemingServices(TS) then Exit;
  TS.RegisterFormClass(TCustomFormClass(Form.ClassType));
  if KitThemedForms.Forms.IndexOf(Form) < 0 then
  begin
    ThemedForms.Forms.Add(Form);
    Form.FreeNotification(ThemedForms);
  end;
  if ThemeNotifier < 0 then ThemeNotifier := TS.AddNotifier(TKitThemeNotifier.Create);
  ApplyKitTheme(TS, Form);
  {$ENDIF}
end;
type
  { a colour KitBlend made and what it made it of }
  TKitBlendOf = record
    Color, A, B: TColor;
    Percent: Integer;
  end;

var
  { every blend made, under each theme: a few for each colour of the experts' }
  Blends: array of TKitBlendOf;
  BlendCount: Integer;

function KitBlend(A, B: TColor; Percent: Integer): TColor;
var
  CA, CB: COLORREF;
  I: Integer;
begin
  CA := KitRGB(A);
  CB := KitRGB(B);
  Result := RGB((GetRValue(CA) * Percent + GetRValue(CB) * (100 - Percent)) div 100,
    (GetGValue(CA) * Percent + GetGValue(CB) * (100 - Percent)) div 100,
    (GetBValue(CA) * Percent + GetBValue(CB) * (100 - Percent)) div 100);
  for I := 0 to BlendCount - 1 do
    if (Blends[I].Color = Result) and (Blends[I].A = A) and (Blends[I].B = B) and (Blends[I].Percent = Percent) then
      Exit;
  if BlendCount = Length(Blends) then SetLength(Blends, BlendCount * 2 + 16);
  Blends[BlendCount].Color := Result;
  Blends[BlendCount].A := A;
  Blends[BlendCount].B := B;
  Blends[BlendCount].Percent := Percent;
  Inc(BlendCount);
end;

function KitThemeColor(C: TColor): TColor;
var
  I: Integer;
begin
  Result := C;
  for I := 0 to BlendCount - 1 do
    if Blends[I].Color = C then
    begin
      Result := KitBlend(Blends[I].A, Blends[I].B, Blends[I].Percent);
      Exit;
    end;
end;

function KitAccent: TColor;
begin
  Result := KitInk(KitBlend(clHighlight, clWindowText, 80));
end;

const
  MinInkContrast = 3.0;   // WCAG's contrast ratio of large text and of marks

{ WCAG's relative luminance of the colour C (an RGB value) }
function RelativeLuminance(C: Longint): Double;

  function Channel(V: Integer): Double;
  begin
    Result := V / 255;
    if Result <= 0.03928 then Result := Result / 12.92 else Result := Exp(2.4 * Ln((Result + 0.055) / 1.055));
  end;

begin
  Result := 0.2126 * Channel(GetRValue(C)) + 0.7152 * Channel(GetGValue(C)) + 0.0722 * Channel(GetBValue(C));
end;

{ C stands out from the window's ground in the theme now }
function Readable(C: TColor): Boolean;
var
  A, B: Double;
begin
  A := RelativeLuminance(KitRGB(C));
  B := RelativeLuminance(KitRGB(clWindow));
  if A < B then Result := (B + 0.05) / (A + 0.05) >= MinInkContrast
  else Result := (A + 0.05) / (B + 0.05) >= MinInkContrast;
end;

function KitInk(C: TColor): TColor;
begin
  if Readable(C) then Result := C
  else if Readable(clHotLight) then Result := clHotLight
  else Result := clWindowText;
end;

function KitFormat(Color: TColor): TKitTextFormat;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Color := Color;
  Result.Back := clNone;
end;

procedure KitFillRect(DC: HDC; const R: TRect; Color: TColor);
var
  B: HBRUSH;
begin
  B := CreateSolidBrush(KitRGB(Color));
  Windows.FillRect(DC, R, B);
  DeleteObject(B);
end;

procedure KitFrameRect(DC: HDC; const R: TRect; Color: TColor);
var
  B: HBRUSH;
begin
  B := CreateSolidBrush(KitRGB(Color));
  FrameRect(DC, R, B);
  DeleteObject(B);
end;

{ ---------------------------------------------------------------- TKitWindowHook }

constructor TKitWindowHook.Create(AControl: TWinControl);
begin
  inherited Create(AControl);
  FControl := AControl;
  FOldProc := FControl.WindowProc;
  FControl.WindowProc := Hook;
end;

destructor TKitWindowHook.Destroy;
begin
  if Assigned(FOldProc) then FControl.WindowProc := FOldProc;
  inherited;
end;

procedure TKitWindowHook.CallOld(var Message: TMessage);
begin
  FOldProc(Message);
end;

procedure TKitWindowHook.Hook(var Message: TMessage);
begin
  FOldProc(Message);
end;

function FindHook(C: TWinControl; HookClass: TClass): TKitWindowHook;
var
  I: Integer;
begin
  for I := 0 to C.ComponentCount - 1 do
    if C.Components[I].ClassType = HookClass then
    begin
      Result := TKitWindowHook(C.Components[I]);
      Exit;
    end;
  Result := nil;
end;

{ ---------------------------------------------------------------- tool bars }

const
  TBSTYLE_EX_DOUBLEBUFFER = $00000080;
  { the rectangle of a drop-down button's arrow (comctl32 6; not in Delphi 6's CommCtrl) }
  TB_GETITEMDROPDOWNRECT = WM_USER + 103;

  { comctl32 6: no button background (not in Delphi 6's CommCtrl, which has TBCDRF_NOEDGES and
    TBCDRF_NOOFFSET; $00020000 is TBCDRF_HILITEHOTTRACK, with which comctl32 5 fills a hot button
    black) }
  TBCDRF_NOBACKGROUND = $00400000;

type
  TToolBarLook = class(TKitWindowHook)
  private
    function DrawCaption(DC: HDC; const R: TRect; Command: Integer; State: UINT): Boolean;
  protected
    procedure Hook(var Message: TMessage); override;
  end;

{ the accent box of D6 Studio's tool buttons: square, a tint of the accent colour on Ground (light
  under the pointer, Strong when pressed or checked) in a 1 px edge of the accent colour darkened }
procedure KitDrawAccent(DC: HDC; const R: TRect; Ground: TColor; Strong: Boolean);
const
  Tint: array[Boolean] of Integer = (12, 25);
begin
  KitFillRect(DC, R, KitBlend(clHighlight, clBtnText, 70));
  KitFillRect(DC, Rect(R.Left + 1, R.Top + 1, R.Right - 1, R.Bottom - 1), KitBlend(clHighlight, Ground, Tint[Strong]));
end;

procedure KitDrawLines(DC: HDC; Pts: array of TPoint; Color: TColor; Width: Integer);
var
  Pen, OldPen: HPEN;
begin
  Pen := CreatePen(PS_SOLID, Width, KitRGB(Color));
  OldPen := SelectObject(DC, Pen);
  Polyline(DC, Pts[0], Length(Pts));
  SelectObject(DC, OldPen);
  DeleteObject(Pen);
end;

procedure KitDrawChevron(DC: HDC; X, Y, S: Integer; Down: Boolean; Color: TColor; Width: Integer);
var
  C, H: Integer;
begin
  C := S div 2;
  H := S div 5;
  if H < 2 then H := 2;
  if Down then
    KitDrawLines(DC, [Point(X + C - H * 2, Y + C - H), Point(X + C, Y + C + H), Point(X + C + H * 2 + 1, Y + C - H - 1)],
      Color, Width)
  else
    KitDrawLines(DC, [Point(X + C - H, Y + C - H * 2), Point(X + C + H, Y + C), Point(X + C - H - 1, Y + C + H * 2 + 1)],
      Color, Width);
end;

{ the caption of the button whose command is Command, centred in R in the bar's font, a drop-down's arrow a chevron
  beside it: clGrayText when disabled; the accelerator underlined only while the keyboard cues show. False - the tool
  bar's own drawing - for no such button, an item with an image or without text }
function TToolBarLook.DrawCaption(DC: HDC; const R: TRect; Command: Integer; State: UINT): Boolean;
const
  CDIS_SHOWKEYBOARDCUES = $0200;
var
  Bar: TToolBar;
  Info: TTBButtonInfoW;
  Buf: array[0..255] of WideChar;
  InfoA: TTBButtonInfoA;
  BufA: array[0..511] of AnsiChar;
  Text: WideString;
  RR, DropRect: TRect;
  Flags: UINT;
  OldFont: HGDIOBJ;
  Color: TColor;
  H, Index: Integer;
  TM: TTextMetric;
begin
  Result := False;
  Bar := TToolBar(Control);
  { the item as the tool bar has it, by the command id the custom draw gives - its text, image and style: the VCL's
    buttons may not be matched to the items yet while the bar is made (a first start) }
  FillChar(Info, SizeOf(Info), 0);
  FillChar(Buf, SizeOf(Buf), 0);
  Info.cbSize := SizeOf(Info);
  Info.dwMask := TBIF_IMAGE or TBIF_STYLE or TBIF_TEXT;
  Info.pszText := @Buf[0];
  Info.cchText := Length(Buf) - 1;
  Index := Bar.Perform(TB_GETBUTTONINFOW, Command, LPARAM(@Info));
  if Index < 0 then Exit;
  { an item with an image: the tool bar's own drawing }
  if (Bar.Images <> nil) and (Info.iImage >= 0) then Exit;
  Text := PWideChar(@Buf[0]);
  { comctl32 5 (Delphi 6's IDE) gives an ANSI bar's text only in its code page }
  if Text = '' then
  begin
    FillChar(InfoA, SizeOf(InfoA), 0);
    FillChar(BufA, SizeOf(BufA), 0);
    InfoA.cbSize := SizeOf(InfoA);
    InfoA.dwMask := TBIF_TEXT;
    InfoA.pszText := @BufA[0];
    InfoA.cchText := Length(BufA) - 1;
    if Bar.Perform(TB_GETBUTTONINFOA, Command, LPARAM(@InfoA)) >= 0 then
      Text := CodePageToWide(string(PAnsiChar(@BufA[0])), CP_ACP);
  end;
  { no text found: the tool bar's own drawing, never an empty button }
  if Text = '' then Exit;
  RR := R;
  if State and CDIS_DISABLED <> 0 then Color := clGrayText else Color := clBtnText;
  { a drop-down button: its caption left of the arrow's part (the tool bar's own, comctl32 6; else as wide as the text
    is high), the arrow a chevron there - the default drawing, skipped, would have drawn it }
  { the DC of the item's custom draw has the system font: the bar's own is chosen }
  OldFont := SelectObject(DC, Bar.Font.Handle);
  if Info.fsStyle and TBSTYLE_DROPDOWN <> 0 then
  begin
    if (GetComCtlVersion < ComCtlVersionIE6) or (Bar.Perform(TB_GETITEMDROPDOWNRECT, Index, LPARAM(@DropRect)) = 0) then
    begin
      GetTextMetrics(DC, TM);
      DropRect := Rect(R.Right - TM.tmHeight, R.Top, R.Right, R.Bottom);
    end;
    RR.Right := DropRect.Left;
    H := (DropRect.Right - DropRect.Left) * 2 div 3;
    KitDrawChevron(DC, DropRect.Left + (DropRect.Right - DropRect.Left - H) div 2,
      R.Top + (R.Bottom - R.Top - H) div 2, H, True, Color, 1);
  end;
  SetBkMode(DC, TRANSPARENT);
  SetTextColor(DC, KitRGB(Color));
  Flags := DT_CENTER or DT_VCENTER or DT_SINGLELINE;
  if State and CDIS_SHOWKEYBOARDCUES = 0 then Flags := Flags or DT_HIDEPREFIX;
  DrawTextW(DC, PWideChar(Text), Length(Text), RR, Flags);
  SelectObject(DC, OldFont);
  Result := True;
end;

{ what a flat bar paints under its buttons: its Color; on a panel of KitEditGround the edit's colour of RAD Studio's theme
  as it is now }
function BarGround(Bar: TToolBar): TColor;
begin
  Result := Bar.Color;
  {$IFDEF UNICODE}
  if OnEditGround(Bar) then Result := EditGroundColor;
  {$ENDIF}
end;

procedure TToolBarLook.Hook(var Message: TMessage);
var
  CD: PNMTBCustomDraw;
  S: UINT;
  Ground: TColor;
begin
  case Message.Msg of
    TB_SETEXTENDEDSTYLE:
      Message.LParam := Message.LParam or TBSTYLE_EX_DOUBLEBUFFER;
    WM_ERASEBKGND:
      begin
        Message.Result := 1;
        Exit;
      end;
  end;
  if (Message.Msg = CN_NOTIFY) and (TWMNotify(Message).NMHdr^.code = NM_CUSTOMDRAW) then
  begin
    CD := PNMTBCustomDraw(TWMNotify(Message).NMHdr);
    case CD^.nmcd.dwDrawStage of
      CDDS_PREPAINT:
        begin
          KitFillRect(CD^.nmcd.hdc, CD^.nmcd.rc, BarGround(TToolBar(Control)));
          Message.Result := CDRF_NOTIFYITEMDRAW;
        end;
      CDDS_ITEMPREPAINT:
        begin
          S := CD^.nmcd.uItemState;
          Ground := BarGround(TToolBar(Control));
          if S and CDIS_DISABLED = 0 then
            if S and (CDIS_SELECTED or CDIS_CHECKED) <> 0 then KitDrawAccent(CD^.nmcd.hdc, CD^.nmcd.rc, Ground, True)
            else if S and CDIS_HOT <> 0 then KitDrawAccent(CD^.nmcd.hdc, CD^.nmcd.rc, Ground, False);
          Message.Result := CDRF_DODEFAULT or TBCDRF_NOBACKGROUND or TBCDRF_NOEDGES or TBCDRF_NOOFFSET;
          { a caption without an image is drawn here, centred in its button: the tool bar draws a disabled one etched
            and 2 px further right and down, so it moved as the button was enabled and disabled - also on a bar with
            images, whose buttons are then as high as an icon's (the AI harness's composer) }
          if TToolBar(Control).ShowCaptions and
            DrawCaption(CD^.nmcd.hdc, CD^.nmcd.rc, Integer(CD^.nmcd.dwItemSpec), S) then
            Message.Result := CDRF_SKIPDEFAULT;
        end;
    else
      Message.Result := CDRF_DODEFAULT;
    end;
    Exit;
  end;
  CallOld(Message);
end;

procedure KitFlatToolBar(Bar: TToolBar);
begin
  if FindHook(Bar, TToolBarLook) = nil then TToolBarLook.Create(Bar);
  { comctl32 5 (Delphi 6's IDE) draws a flat bar's image on a square of the button face, over the box
    of a button under the pointer, unless the bar is TBSTYLE_TRANSPARENT; comctl32 6 needs no such style
    (TBCDRF_NOBACKGROUND) }
  if GetComCtlVersion < ComCtlVersionIE6 then Bar.Transparent := True;
  if Bar.HandleAllocated then
  begin
    Bar.Perform(TB_SETEXTENDEDSTYLE, 0, Bar.Perform(TB_GETEXTENDEDSTYLE, 0, 0));
    Bar.Invalidate;
  end;
end;

{ ---------------------------------------------------------------- flat frames }

type
  TFrameLook = class(TKitWindowHook)
  protected
    procedure Hook(var Message: TMessage); override;
  end;

{ a control's non-client area calculated again (WM_NCCALCSIZE) and painted, at once if it has a window }
procedure KitFrameChanged(Control: TWinControl);
begin
  if Control.HandleAllocated then
    SetWindowPos(Control.Handle, 0, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or
      SWP_NOACTIVATE or SWP_FRAMECHANGED);
end;

procedure KitPaintFrame(Wnd: HWND);
var
  DC: HDC;
  R: TRect;
begin
  DC := GetWindowDC(Wnd);
  try
    GetWindowRect(Wnd, R);
    OffsetRect(R, -R.Left, -R.Top);
    KitFrameRect(DC, R, clBtnShadow);
  finally
    ReleaseDC(Wnd, DC);
  end;
end;

procedure TFrameLook.Hook(var Message: TMessage);
begin
  CallOld(Message);
  if Message.Msg = WM_NCPAINT then KitPaintFrame(Control.Handle);
end;

procedure KitFlatFrame(Control: TWinControl);
begin
  if FindHook(Control, TFrameLook) = nil then TFrameLook.Create(Control);
  KitFrameChanged(Control);
end;

{ ---------------------------------------------------------------- list ranges }

type
  TListRange = class(TKitWindowHook)
  private
    FWidth: Integer;
  protected
    procedure Hook(var Message: TMessage); override;
  end;

{ the list box makes its state in WM_CREATE: the range after it }
procedure TListRange.Hook(var Message: TMessage);
begin
  CallOld(Message);
  if Message.Msg = WM_CREATE then SendMessage(Control.Handle, LB_SETHORIZONTALEXTENT, FWidth, 0);
end;

procedure KitListRange(List: TCustomListBox; Width: Integer);
var
  H: TListRange;
begin
  H := TListRange(FindHook(List, TListRange));
  if H = nil then H := TListRange.Create(List);
  H.FWidth := Width;
  if List.HandleAllocated then SendMessage(List.Handle, LB_SETHORIZONTALEXTENT, Width, 0);
end;

{ the flat line over the theme's frame. A combo box draws its frame in its client area: after
  WM_PAINT, with the theme's rounded corners inside it filled as the face next to them. An edit's
  frame is its client edge, 2 px of non-client area: after WM_NCPAINT, the outer line the border
  and the inner one the edit's colour }
type
  TControlAccess = class(TControl);

  TEditFrameLook = class(TKitWindowHook)
  protected
    procedure Hook(var Message: TMessage); override;
  end;

procedure TEditFrameLook.Hook(var Message: TMessage);

  procedure PaintCombo(DC: HDC);
  var
    W, H: Integer;
  begin
    W := Control.Width;
    H := Control.Height;
    KitFrameRect(DC, Rect(0, 0, W, H), clBtnShadow);
    SetPixel(DC, 1, 1, GetPixel(DC, 2, 1));
    SetPixel(DC, W - 2, 1, GetPixel(DC, W - 3, 1));
    SetPixel(DC, 1, H - 2, GetPixel(DC, 2, H - 2));
    SetPixel(DC, W - 2, H - 2, GetPixel(DC, W - 3, H - 2));
  end;

var
  DC: HDC;
  R: TRect;
begin
  CallOld(Message);
  if not Control.HandleAllocated then Exit;
  if Control is TCustomComboBox then
  begin
    if Message.Msg <> WM_PAINT then Exit;
    if Message.WParam <> 0 then
      PaintCombo(HDC(Message.WParam))
    else
    begin
      DC := GetDC(Control.Handle);
      try
        PaintCombo(DC);
      finally
        ReleaseDC(Control.Handle, DC);
      end;
    end;
  end
  else if (Message.Msg = WM_NCPAINT) or (Message.Msg = WM_NCACTIVATE) then
  begin
    DC := GetWindowDC(Control.Handle);
    try
      R := Rect(0, 0, Control.Width, Control.Height);
      KitFrameRect(DC, R, clBtnShadow);
      InflateRect(R, -1, -1);
      KitFrameRect(DC, R, TControlAccess(Control).Color);
    finally
      ReleaseDC(Control.Handle, DC);
    end;
  end;
end;

procedure KitFlatEdit(Control: TWinControl);
begin
  if FindHook(Control, TEditFrameLook) = nil then TEditFrameLook.Create(Control);
  if Control.HandleAllocated then
    RedrawWindow(Control.Handle, nil, 0, RDW_INVALIDATE or RDW_FRAME);
end;

{ ---------------------------------------------------------------- a tool bar's row inside the frame }

const
  BarSpace = 2;           // above and beside what the row holds, inside the frame's lines

type
  TBarFrameLook = class(TKitWindowHook)
  protected
    procedure Hook(var Message: TMessage); override;
  end;

{ the frame's top and sides over the row's window and the space inside them in its colour; the bottom is open }
procedure PaintBarFrame(C: TWinControl);
var
  DC: HDC;
  R: TRect;
begin
  if not C.HandleAllocated then Exit;
  GetWindowRect(C.Handle, R);
  OffsetRect(R, -R.Left, -R.Top);
  DC := GetWindowDC(C.Handle);
  try
    ExcludeClipRect(DC, R.Left + 1 + BarSpace, R.Top + 1 + BarSpace, R.Right - 1 - BarSpace, R.Bottom);
    KitFillRect(DC, Rect(R.Left, R.Top, R.Right, R.Top + 1), clBtnShadow);
    KitFillRect(DC, Rect(R.Left, R.Top + 1, R.Left + 1, R.Bottom), clBtnShadow);
    KitFillRect(DC, Rect(R.Right - 1, R.Top + 1, R.Right, R.Bottom), clBtnShadow);
    KitFillRect(DC, Rect(R.Left + 1, R.Top + 1, R.Right - 1, R.Bottom), TControlAccess(C).Color);
  finally
    ReleaseDC(C.Handle, DC);
  end;
end;

procedure TBarFrameLook.Hook(var Message: TMessage);
begin
  case Message.Msg of
    WM_NCCALCSIZE:
      begin
        CallOld(Message);
        with TWMNCCalcSize(Message).CalcSize_Params^.rgrc[0] do
        begin
          Inc(Left, 1 + BarSpace);
          Inc(Top, 1 + BarSpace);
          Dec(Right, 1 + BarSpace);
        end;
      end;
    WM_NCPAINT:
      begin
        PaintBarFrame(Control);
        Message.Result := 0;
      end;
    CM_COLORCHANGED:
      begin
        CallOld(Message);
        PaintBarFrame(Control);
      end;
  else
    CallOld(Message);
  end;
end;

procedure KitFrameBar(Row: TWinControl; Bar: TControl);
begin
  if FindHook(Row, TBarFrameLook) <> nil then Exit;
  Bar.Top := 0;
  TBarFrameLook.Create(Row);
  KitFrameChanged(Row);
  Row.Height := Bar.Height + 2 + 1 + BarSpace;
end;

{ ---------------------------------------------------------------- the gap between two sections }

type
  TGraphicControlAccess = class(TGraphicControl);

  { the gap's painter, owned by the control it paints (its OnPaint) }
  TSplitGapLook = class(TComponent)
  public
    procedure Paint(Sender: TObject);
  end;

procedure TSplitGapLook.Paint(Sender: TObject);
var
  C: TGraphicControl;
  DC: HDC;
  R: TRect;
begin
  C := TGraphicControl(Sender);
  DC := TGraphicControlAccess(C).Canvas.Handle;
  R := C.ClientRect;
  KitFillRect(DC, R, clBtnFace);
  if C.Align in [alLeft, alRight] then
  begin
    KitFillRect(DC, Rect(R.Left, R.Top, R.Left + 1, R.Bottom), clBtnShadow);
    KitFillRect(DC, Rect(R.Right - 1, R.Top, R.Right, R.Bottom), clBtnShadow);
  end
  else
  begin
    KitFillRect(DC, Rect(R.Left, R.Top, R.Right, R.Top + 1), clBtnShadow);
    KitFillRect(DC, Rect(R.Left, R.Bottom - 1, R.Right, R.Bottom), clBtnShadow);
  end;
end;

procedure KitSplitGap(Control: TControl);
var
  Look: TSplitGapLook;
begin
  Look := TSplitGapLook.Create(Control);
  if Control is TSplitter then TSplitter(Control).OnPaint := Look.Paint
  else if Control is TPaintBox then TPaintBox(Control).OnPaint := Look.Paint
  else Look.Free;
  Control.Invalidate;
end;

procedure KitFrameView(Row: TWinControl; Bar: TToolBar; Body: TWinControl; const Gaps: array of TControl);
var
  I: Integer;
begin
  KitFlatToolBar(Bar);
  KitFrameBar(Row, Bar);
  KitFlatFrame(Body);
  for I := 0 to High(Gaps) do KitSplitGap(Gaps[I]);
  KitPlaceNewView(GetParentForm(Row));
end;

function KitThemeMisses(Form: TCustomForm): string;
{$IFDEF UNICODE}
var
  TS: IOTAIDEThemingServices;
  I: Integer;
  Bar: TToolBar;
  Face, Want: Longint;
{$ENDIF}
begin
  Result := '';
  {$IFDEF UNICODE}
  if (Form = nil) or not ThemingServices(TS) or (TS.StyleServices = nil) then Exit;
  if IsPublishedProp(Form, 'StyleName') and (GetStrProp(Form, 'StyleName') <> TS.StyleServices.Name) then
    Result := Result + Format('its style %s, not %s'#10, [GetStrProp(Form, 'StyleName'), TS.StyleServices.Name]);
  Face := KitRGB(clBtnFace);
  for I := 0 to Form.ComponentCount - 1 do
    if Form.Components[I] is TToolBar then
    begin
      Bar := TToolBar(Form.Components[I]);
      { a bar on a panel of KitEditGround: in the edit's colour }
      if OnEditGround(Bar) then
        Want := ColorToRGB(EditGroundColor)
      else Want := Face;
      if ((Bar.DrawingStyle = ComCtrls.dsGradient) and ((ColorToRGB(Bar.GradientStartColor) <> Want) or
        (ColorToRGB(Bar.GradientEndColor) <> Want))) or (KitRGB(Bar.Color) <> Want) then
        Result := Result + Format('the tool bar %s not in %.6x'#10, [Bar.Name, Want]);
    end;
  {$ENDIF}
end;

function KitDesignSize(Form: TCustomForm; out Width, Height: Integer): Boolean;
var
  Res: TResourceStream;
  Text: TMemoryStream;
  A: AnsiString;
  L: TStringList;
  I, P, CW, CH: Integer;
  S, Name: string;
  {$IFDEF UNICODE}
  PPI: Integer;
  {$ENDIF}
begin
  Result := False;
  Width := 0;
  Height := 0;
  CW := 0;
  CH := 0;
  {$IFDEF UNICODE}
  PPI := 96;
  {$ENDIF}
  if Form = nil then Exit;
  { the form's .dfm: a resource of its class's name in its class's module }
  Name := Form.ClassName;
  if FindResource(FindClassHInstance(Form.ClassType), PChar(Name), RT_RCDATA) = 0 then Exit;
  Res := TResourceStream.Create(FindClassHInstance(Form.ClassType), Name, RT_RCDATA);
  Text := TMemoryStream.Create;
  L := TStringList.Create;
  try
    ObjectBinaryToText(Res, Text);
    SetString(A, PAnsiChar(Text.Memory), Text.Size);
    L.Text := string(A);
    { the root's own properties: up to its first child }
    for I := 1 to L.Count - 1 do
    begin
      S := Trim(L[I]);
      if (Pos('object ', S) = 1) or (Pos('inherited ', S) = 1) or (Pos('inline ', S) = 1) then Break;
      P := Pos(' = ', S);
      if P = 0 then Continue;
      Name := Copy(S, 1, P - 1);
      if Name = 'Width' then Width := StrToIntDef(Copy(S, P + 3, MaxInt), 0)
      else if Name = 'Height' then Height := StrToIntDef(Copy(S, P + 3, MaxInt), 0)
      else if Name = 'ClientWidth' then CW := StrToIntDef(Copy(S, P + 3, MaxInt), 0)
      else if Name = 'ClientHeight' then CH := StrToIntDef(Copy(S, P + 3, MaxInt), 0)
      {$IFDEF UNICODE}
      else if Name = 'PixelsPerInch' then PPI := StrToIntDef(Copy(S, P + 3, MaxInt), 96)
      {$ENDIF};
    end;
  finally
    L.Free;
    Text.Free;
    Res.Free;
  end;
  if Width <= 0 then Width := CW;
  if Height <= 0 then Height := CH;
  Result := (Width > 0) and (Height > 0);
  {$IFDEF UNICODE}
  if Result and (PPI > 0) then
  begin
    Width := MulDiv(Width, Form.CurrentPPI, PPI);
    Height := MulDiv(Height, Form.CurrentPPI, PPI);
  end;
  {$ENDIF}
end;

function KitCentredOnIde(Width, Height: Integer): TRect;
var
  Main: TForm;
  Area: TRect;
begin
  Main := Application.MainForm;
  if Main = nil then
  begin
    Result := Rect(0, 0, Width, Height);
    Exit;
  end;
  Area := Screen.MonitorFromRect(Main.BoundsRect).WorkareaRect;
  if Width > Area.Right - Area.Left then Width := Area.Right - Area.Left;
  if Height > Area.Bottom - Area.Top then Height := Area.Bottom - Area.Top;
  Result.Left := Main.Left + (Main.Width - Width) div 2;
  Result.Top := Main.Top + (Main.Height - Height) div 2;
  if Result.Left > Area.Right - Width then Result.Left := Area.Right - Width;
  if Result.Left < Area.Left then Result.Left := Area.Left;
  if Result.Top > Area.Bottom - Height then Result.Top := Area.Bottom - Height;
  if Result.Top < Area.Top then Result.Top := Area.Top;
  Result.Right := Result.Left + Width;
  Result.Bottom := Result.Top + Height;
end;

procedure KitPlaceNewView(Form: TCustomForm);
{$IFDEF UNICODE}
var
  W, H: Integer;
{$ENDIF}
begin
  {$IFDEF UNICODE}
  if (Form = nil) or not Form.Floating or not KitDesignSize(Form, W, H) then Exit;
  { RAD Studio's default (209 x 121), never a size the user made: smaller than the view in both directions, less than
    half of it in one }
  if (Form.Width >= W) or (Form.Height >= H) or ((Form.Width * 2 >= W) and (Form.Height * 2 >= H)) then Exit;
  Form.BoundsRect := KitCentredOnIde(W, H);
  {$ENDIF}
end;

{ ---------------------------------------------------------------- the IDE's fonts }

const
  DesignFontName = 'Segoe UI';
  DesignFontHeight = -12;

procedure KitIdeFont(Font: TFont);
begin
  if (Application.MainForm = nil) or (Application.MainForm.Font.Name = '') then Exit;
  Font.Name := Application.MainForm.Font.Name;
  Font.Charset := Application.MainForm.Font.Charset;
  Font.Height := Application.MainForm.Font.Height;
end;

procedure KitCodeFont(out Name: string; out Size: Integer);
var
  ES: IOTAEditorServices;
  EO: IOTAEditOptions;
begin
  Name := DesignCodeFont;
  Size := 10;
  try
    if Supports(BorlandIDEServices, IOTAEditorServices, ES) then
    begin
      EO := ES.EditOptions;
      if (EO <> nil) and (EO.FontName <> '') and (EO.FontSize > 0) then
      begin
        Name := EO.FontName;
        Size := EO.FontSize;
      end;
    end;
  except
    { an IDE without edit options: the default }
  end;
end;

function TextHeightOf(Font: TFont): Integer;
var
  DC: HDC;
  Old: HGDIOBJ;
  TM: TTextMetric;
begin
  DC := GetDC(0);
  try
    Old := SelectObject(DC, Font.Handle);
    GetTextMetrics(DC, TM);
    SelectObject(DC, Old);
    Result := TM.tmHeight;
  finally
    ReleaseDC(0, DC);
  end;
end;

{ a message of D6 Studio's, registered when first needed (Msg keeps it) }
function RegisteredMessage(var Msg: UINT; const Name: string): UINT;
begin
  if Msg = 0 then Msg := RegisterWindowMessage(PChar(Name));
  Result := Msg;
end;

var
  EditorOptionsMessage: UINT;

function KitEditorOptionsMessage: UINT;
begin
  Result := RegisteredMessage(EditorOptionsMessage, 'D6Studio.EditorOptionsChanged');
end;

function KitIsEditorOptionsMessage(Msg: UINT): Boolean;
begin
  Result := (Msg <> 0) and (Msg = KitEditorOptionsMessage);
end;

function KitInD7Studio: Boolean;
begin
  Result := Pos('D6 Studio', Application.Title) = 1;
end;

const
  CodeFontCheck = 1000;   // ms between two looks at the editor's font

type
  { in an IDE that sends no notice when its options are applied (Delphi 6's, RAD Studio's): the editor's font looked
    at every CodeFontCheck ms, a change sent as D6 Studio's notice to every window of the IDE's thread, which the
    kit's forms and views follow already }
  TCodeFontWatch = class
  private
    FTimer: TTimer;
    FName: string;
    FSize: Integer;
    procedure Tick(Sender: TObject);
  public
    constructor Create;
    destructor Destroy; override;
  end;

var
  CodeFontWatch: TCodeFontWatch;

function NotifyChildWindow(Wnd: HWND; Data: LPARAM): BOOL; stdcall;
begin
  SendMessage(Wnd, KitEditorOptionsMessage, 0, 0);
  Result := True;
end;

function NotifyThreadWindow(Wnd: HWND; Data: LPARAM): BOOL; stdcall;
begin
  SendMessage(Wnd, KitEditorOptionsMessage, 0, 0);
  EnumChildWindows(Wnd, @NotifyChildWindow, 0);
  Result := True;
end;

constructor TCodeFontWatch.Create;
begin
  inherited Create;
  KitCodeFont(FName, FSize);
  FTimer := TTimer.Create(nil);
  FTimer.Interval := CodeFontCheck;
  FTimer.OnTimer := Tick;
end;

destructor TCodeFontWatch.Destroy;
begin
  FTimer.Free;
  inherited;
end;

procedure TCodeFontWatch.Tick(Sender: TObject);
var
  Name: string;
  Size: Integer;
begin
  KitCodeFont(Name, Size);
  if (Name = FName) and (Size = FSize) then Exit;
  FName := Name;
  FSize := Size;
  EnumThreadWindows(GetCurrentThreadId, @NotifyThreadWindow, 0);
end;

{ the watch, once, where the IDE sends no notice of its own }
procedure WatchCodeFont;
begin
  if (CodeFontWatch = nil) and not KitInD7Studio then CodeFontWatch := TCodeFontWatch.Create;
end;

type
  { a form's controls in the editor's font (KitUseIdeFont), given its font again when D6 Studio's
    notice comes and when the form's window is made (a window that did not exist missed the notice);
    a control that goes leaves the list }
  TCodeFontFollow = class(TKitWindowHook)
  private
    FControls: TList;
    procedure Apply;
  protected
    procedure Hook(var Message: TMessage); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    destructor Destroy; override;
    procedure Add(C: TControl);
  end;

destructor TCodeFontFollow.Destroy;
begin
  FControls.Free;
  inherited;
end;

procedure TCodeFontFollow.Add(C: TControl);
begin
  if FControls = nil then FControls := TList.Create;
  if FControls.IndexOf(C) >= 0 then Exit;
  FControls.Add(C);
  C.FreeNotification(Self);
end;

procedure TCodeFontFollow.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (FControls <> nil) then FControls.Remove(AComponent);
end;

procedure TCodeFontFollow.Apply;
var
  Name: string;
  Size, I: Integer;
  F: TFont;
begin
  if FControls = nil then Exit;
  KitCodeFont(Name, Size);
  for I := 0 to FControls.Count - 1 do
  begin
    F := TControlAccess(FControls[I]).Font;
    if (F.Name <> Name) or (F.Size <> Size) then
    begin
      F.Name := Name;
      F.Size := Size;
    end;
  end;
end;

{ the notice: the fonts before the form's own handling, which may measure with them }
procedure TCodeFontFollow.Hook(var Message: TMessage);
begin
  if KitIsEditorOptionsMessage(Message.Msg) then Apply;
  CallOld(Message);
  if Message.Msg = WM_CREATE then Apply;
end;

procedure KitUseIdeFont(Form: TCustomForm; DesignTextHeight: Integer);
var
  Ide: TFont;
  CodeName: string;
  CodeSize, I, H: Integer;
  C: TComponent;
  F: TFont;
  Heights: TList;
  Follow: TCodeFontFollow;
begin
  Ide := TFont.Create;
  Heights := TList.Create;
  try
    Ide.Assign(TControlAccess(Form).Font);
    KitIdeFont(Ide);
    KitCodeFont(CodeName, CodeSize);
    { the controls' font heights of the design, before ScaleBy changes them }
    for I := 0 to Form.ComponentCount - 1 do
    begin
      C := Form.Components[I];
      if C is TControl then Heights.Add(Pointer(TControlAccess(C).Font.Height)) else Heights.Add(nil);
    end;
    H := TextHeightOf(Ide);
    if (H > 0) and (H <> DesignTextHeight) then Form.ScaleBy(H, DesignTextHeight);
    TControlAccess(Form).Font.Name := Ide.Name;
    TControlAccess(Form).Font.Charset := Ide.Charset;
    TControlAccess(Form).Font.Height := Ide.Height;
    for I := 0 to Form.ComponentCount - 1 do
    begin
      C := Form.Components[I];
      if not (C is TControl) or TControlAccess(C).ParentFont then Continue;
      F := TControlAccess(C).Font;
      if SameText(F.Name, DesignCodeFont) then
      begin
        F.Name := CodeName;
        F.Size := CodeSize;
        Follow := TCodeFontFollow(FindHook(Form, TCodeFontFollow));
        if Follow = nil then Follow := TCodeFontFollow.Create(Form);
        Follow.Add(TControl(C));
      end
      else if SameText(F.Name, DesignFontName) then
      begin
        F.Name := Ide.Name;
        F.Charset := Ide.Charset;
        F.Height := MulDiv(Integer(Heights[I]), Ide.Height, DesignFontHeight);
      end;
    end;
  finally
    Heights.Free;
    Ide.Free;
  end;
  KitThemeForm(Form);
  WatchCodeFont;
end;

{ ---------------------------------------------------------------- the IDE's icons }

function KitIdeImages: TCustomImageList;
var
  S: INTAServices;
begin
  Result := nil;
  try
    if Supports(BorlandIDEServices, INTAServices, S) then Result := S.ImageList;
  except
    Result := nil;
  end;
end;

function KitIdeActionImage(const Name: string): Integer;
var
  S: INTAServices;
  L: TCustomActionList;
  I: Integer;
begin
  Result := -1;
  try
    if not Supports(BorlandIDEServices, INTAServices, S) then Exit;
    L := S.ActionList;
    if L = nil then Exit;
    for I := 0 to L.ActionCount - 1 do
      if SameText(L.Actions[I].Name, Name) and (L.Actions[I] is TCustomAction) then
      begin
        Result := TCustomAction(L.Actions[I]).ImageIndex;
        Exit;
      end;
  except
    Result := -1;
  end;
end;

{ ---------------------------------------------------------------- glyph images }

var
  IconFontName: string;
  IconFontKnown: Boolean;

function KitIconFont: string;
begin
  if not IconFontKnown then
  begin
    IconFontKnown := True;
    if Screen.Fonts.IndexOf('Segoe Fluent Icons') >= 0 then IconFontName := 'Segoe Fluent Icons'
    else if Screen.Fonts.IndexOf('Segoe MDL2 Assets') >= 0 then IconFontName := 'Segoe MDL2 Assets'
    else IconFontName := '';
  end;
  Result := IconFontName;
end;

const
  { an image list without alpha: the pixels of this colour are transparent (ImageList_AddMasked) }
  GlyphKey = $00FF00FF;
  { ... and the pixels a glyph covers less than this (of 255) }
  GlyphKeyCoverage = 48;

{ comctl32 6 (a manifest asks for it: D6 Studio) blends an image list's alpha; Delphi 6's IDE runs on
  comctl32 5, which draws none (transparent pixels came out black) }
function ListAlpha: Boolean;
begin
  Result := GetComCtlVersion >= ComCtlVersionIE6;
end;

{ a 16 x 16 image list for Count images: 32 bits with alpha, else 24 with a mask }
function NewIconList(Count: Integer; Alpha: Boolean): HIMAGELIST;
begin
  if Alpha then Result := ImageList_Create(16, 16, ILC_COLOR32, Count, 1)
  else Result := ImageList_Create(16, 16, ILC_COLOR24 or ILC_MASK, Count, 1);
end;

{ Bmp (of ListPixel's pixels) added to List, then freed }
procedure AddIconBitmap(List: HIMAGELIST; Bmp: HBITMAP; Alpha: Boolean);
begin
  if Alpha then ImageList_Add(List, Bmp, 0) else ImageList_AddMasked(List, Bmp, GlyphKey);
  DeleteObject(Bmp);
end;

function KitNewDib(Width, Height: Integer; out Bits: PCardinal): HBITMAP;
var
  BI: TBitmapInfo;
begin
  FillChar(BI, SizeOf(BI), 0);
  BI.bmiHeader.biSize := SizeOf(BI.bmiHeader);
  BI.bmiHeader.biWidth := Width;
  BI.bmiHeader.biHeight := -Height;
  BI.bmiHeader.biPlanes := 1;
  BI.bmiHeader.biBitCount := 32;
  BI.bmiHeader.biCompression := BI_RGB;
  Result := CreateDIBSection(0, BI, DIB_RGB_COLORS, Pointer(Bits), 0, 0);
end;

{ a pixel of the colour R G B of alpha A (of 255) as an image list takes it: with its alpha straight -
  comctl32 6's image list multiplies by the alpha itself as it draws (as D6 Studio's SdIcons measured: a
  pixel premultiplied here came out multiplied twice, every soft edge too dark); else opaque, blended onto
  Ground (an RGB colour), and GlyphKey where the image hardly covers it (Cover: its alpha before a
  disabled image's was made fainter - the mask keeps its shape) }
function ListPixel(A, Cover, R, G, B, Ground: Cardinal; Alpha: Boolean): Cardinal;
begin
  if Alpha then
    Result := A shl 24 or R shl 16 or G shl 8 or B
  else if Cover < GlyphKeyCoverage then
    Result := GlyphKey
  else
    Result := ((R * A + GetRValue(Ground) * (255 - A)) div 255) shl 16 or
      ((G * A + GetGValue(Ground) * (255 - A)) div 255) shl 8 or
      ((B * A + GetBValue(Ground) * (255 - A)) div 255);
end;

{ a 16 x 16 glyph in Color (ListPixel's pixels for Ground and Alpha), drawn white on black in grey
  anti-aliasing: the green channel is its coverage }
function GlyphBitmap(Font: HFONT; Code: Word; Color, Ground: TColor; Alpha: Boolean): HBITMAP;
var
  Bits, P: PCardinal;
  DC: HDC;
  Old: HGDIOBJ;
  R: TRect;
  W: WideChar;
  I: Integer;
  C, G: Cardinal;
begin
  DC := CreateCompatibleDC(0);
  Result := KitNewDib(16, 16, Bits);
  Old := SelectObject(DC, Result);
  SelectObject(DC, Font);
  FillChar(Bits^, 16 * 16 * 4, 0);
  SetBkMode(DC, TRANSPARENT);
  SetTextColor(DC, $FFFFFF);
  R := Rect(0, 0, 16, 16);
  W := WideChar(Code);
  DrawTextW(DC, @W, 1, R, DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX or DT_NOCLIP);
  GdiFlush;
  C := KitRGB(Color);
  G := KitRGB(Ground);
  P := Bits;
  for I := 1 to 16 * 16 do
  begin
    P^ := ListPixel((P^ shr 8) and $FF, (P^ shr 8) and $FF, GetRValue(C), GetGValue(C), GetBValue(C), G, Alpha);
    Inc(P);
  end;
  SelectObject(DC, Old);
  DeleteDC(DC);
end;

function KitGlyphImages(Images: TCustomImageList; const Codes: array of Word; Color, Ground: TColor): Boolean;
var
  Name: string;
  LF: TLogFont;
  Font: HFONT;
  List: HIMAGELIST;
  I: Integer;
  Alpha: Boolean;
begin
  Name := KitIconFont;
  Result := Name <> '';
  if not Result then Exit;
  FillChar(LF, SizeOf(LF), 0);
  LF.lfHeight := -16;
  LF.lfWeight := FW_NORMAL;
  LF.lfCharSet := DEFAULT_CHARSET;
  LF.lfQuality := ANTIALIASED_QUALITY;
  StrPLCopy(LF.lfFaceName, Name, LF_FACESIZE - 1);
  Font := CreateFontIndirect(LF);
  Alpha := ListAlpha;
  List := NewIconList(Length(Codes), Alpha);
  for I := 0 to High(Codes) do AddIconBitmap(List, GlyphBitmap(Font, Codes[I], Color, Ground, Alpha), Alpha);
  DeleteObject(Font);
  Images.Handle := List;
end;

{ ---------------------------------------------------------------- bitmap images }

type
  { pixels of 16 x 16 cells: B G R A (straight alpha) per pixel, 256 per cell, each top-down }
  TKitCellPixels = array of Cardinal;

{ the cells of the module's bitmap resource ResName (RCDATA): their number, 0 when there is no such
  bitmap - 32 bits, BI_RGB, 16 pixels high, a width of whole cells }
function ResourceCells(const ResName: string; out Pixels: TKitCellPixels): Integer;
var
  Res: HRSRC;
  P: PAnsiChar;
  Info: PBitmapInfoHeader;
  Row: PCardinal;
  N, X, Y, I: Integer;
begin
  Result := 0;
  Pixels := nil;
  Res := FindResource(HInstance, PChar(ResName), RT_RCDATA);
  if Res = 0 then Exit;
  P := LockResource(LoadResource(HInstance, Res));
  if (P = nil) or (SizeofResource(HInstance, Res) < SizeOf(TBitmapFileHeader) + SizeOf(TBitmapInfoHeader)) then Exit;
  Info := PBitmapInfoHeader(P + SizeOf(TBitmapFileHeader));
  if (Info.biBitCount <> 32) or (Info.biCompression <> BI_RGB) or (Info.biHeight <> 16) or
    (Info.biWidth <= 0) or (Info.biWidth mod 16 <> 0) or
    (Integer(SizeofResource(HInstance, Res)) < Integer(PBitmapFileHeader(P).bfOffBits) + Info.biWidth * 16 * 4) then Exit;
  N := Info.biWidth div 16;
  SetLength(Pixels, 256 * N);
  for Y := 0 to 15 do
  begin
    { bottom-up: the file's first row is the cells' last }
    Row := PCardinal(P + PBitmapFileHeader(P).bfOffBits + (15 - Y) * Info.biWidth * 4);
    for I := 0 to N - 1 do
      for X := 0 to 15 do
      begin
        Pixels[I * 256 + Y * 16 + X] := Row^;
        Inc(Row);
      end;
  end;
  Result := N;
end;

{ a pixel (straight alpha, $AARRGGBB) of a disabled image as Visual Studio greys it - its
  ImageThemingUtilities.GrayscaleDIBits with ImageLibrary.DefaultGrayscaleBiasColor #40FFFFFF, as D6
  Studio's SdUI.UIGreyPixel: the luminance 0.30 R + 0.59 G + 0.11 B in every channel, a quarter of
  the alpha; on a dark ground (Dark) half of it, which a quarter would all but hide }
function GreyPixel(P: Cardinal; Dark: Boolean): Cardinal;
var
  L: Cardinal;
begin
  L := (30 * ((P shr 16) and $FF) + 59 * ((P shr 8) and $FF) + 11 * (P and $FF)) * 255 div 25600;
  if Dark then Result := ((P shr 24) div 2) shl 24
  else Result := ((P shr 24) div 4) shl 24;
  Result := Result or L shl 16 or L shl 8 or L;
end;

{ the cells of the icons of the theme: in a dark theme the resource ResName + 'DARK' (the icons drawn from IntelliJ's
  dark variants) when the module has it with as many cells; else ResName's, Mapped True when
  their pixels are to be recoloured for a dark theme (DarkIconPixel) }
function ThemeCells(const ResName: string; Dark: Boolean; out Pixels: TKitCellPixels; out Mapped: Boolean): Integer;
var
  DarkPixels: TKitCellPixels;
begin
  Result := ResourceCells(ResName, Pixels);
  Mapped := Dark;
  if Dark and (Result > 0) and (ResourceCells(ResName + 'DARK', DarkPixels) = Result) then
  begin
    Pixels := DarkPixels;
    Mapped := False;
  end;
end;

{ a pixel of a cell (straight alpha, $AARRGGBB) as an image list takes it (ListPixel): recoloured for a dark theme
  (Mapped), greyed for a disabled image (Grey; Dark: on a dark ground) }
function CellPixel(P, Ground: Cardinal; Mapped, Grey, Dark, Alpha: Boolean): Cardinal;
var
  Cover: Cardinal;
begin
  Cover := P shr 24;
  if Mapped then P := DarkIconPixel(P);
  if Grey then P := GreyPixel(P, Dark);
  Result := ListPixel(P shr 24, Cover, (P shr 16) and $FF, (P shr 8) and $FF, P and $FF, Ground, Alpha);
end;

function KitBitmapImages(Images: TCustomImageList; const ResName: string; const Cells: array of Integer;
  Grey: Boolean): Boolean;
var
  Pixels: TKitCellPixels;
  N, I, J: Integer;
  Alpha: Boolean;
  List: HIMAGELIST;
  Bmp: HBITMAP;
  Bits: PCardinal;
  Ground: Cardinal;
  Dark, Mapped: Boolean;
begin
  Dark := KitDarkTheme;
  N := ThemeCells(ResName, Dark, Pixels, Mapped);
  Result := N > 0;
  for I := 0 to High(Cells) do
    if (Cells[I] < 0) or (Cells[I] >= N) then Result := False;
  if not Result then Exit;
  Alpha := ListAlpha;
  Ground := KitRGB(clBtnFace);
  {$IFDEF UNICODE}
  RememberIconSet(Images, ResName, Cells, Grey);
  {$ENDIF}
  List := NewIconList(Length(Cells), Alpha);
  for I := 0 to High(Cells) do
  begin
    Bmp := KitNewDib(16, 16, Bits);
    for J := 0 to 255 do
    begin
      Bits^ := CellPixel(Pixels[Cells[I] * 256 + J], Ground, Mapped, Grey, Dark, Alpha);
      Inc(Bits);
    end;
    AddIconBitmap(List, Bmp, Alpha);
  end;
  Images.Handle := List;
end;

function KitIdeImage(const ResName: string; Cell: Integer; const Ident: string): Integer;
var
  S: INTAServices;
  Pixels: TKitCellPixels;
  Bmp: TBitmap;
  Alpha: Boolean;
  Ground, P: Cardinal;
  Row: PCardinal;
  X, Y: Integer;
  Mapped: Boolean;
begin
  Result := -1;
  if (Cell < 0) or (Cell >= ThemeCells(ResName, KitDarkTheme, Pixels, Mapped)) then Exit;
  try
    if not Supports(BorlandIDEServices, INTAServices, S) or (S.ImageList = nil) then Exit;
    Alpha := ListAlpha;
    Ground := KitRGB(clBtnFace);
    Bmp := TBitmap.Create;
    try
      Bmp.PixelFormat := pf32bit;
      Bmp.Width := 16;
      Bmp.Height := 16;
      for Y := 0 to 15 do
      begin
        Row := Bmp.ScanLine[Y];
        for X := 0 to 15 do
        begin
          P := Pixels[Cell * 256 + Y * 16 + X];
          if P shr 24 = 0 then Row^ := GlyphKey
          else Row^ := CellPixel(P, Ground, Mapped, False, False, Alpha);
          Inc(Row);
        end;
      end;
      Result := S.AddMasked(Bmp, clFuchsia, Ident);
    finally
      Bmp.Free;
    end;
  except
    Result := -1;
  end;
end;

{ ---------------------------------------------------------------- cue text }

type
  TCueHook = class(TKitWindowHook)
  private
    FCue: string;
    FEmpty: Boolean;
  protected
    procedure Hook(var Message: TMessage); override;
  end;

{ the cue is drawn over the edit's own painting while the text is empty; the box is repainted only
  when it becomes empty or stops being empty - a repaint at every change erases the whole edit and
  flickers while typing. A memo's WM_SETTEXT sends no EN_CHANGE, hence both }
procedure TCueHook.Hook(var Message: TMessage);
var
  DC: HDC;
  R: TRect;
  OldFont: HGDIOBJ;
  Empty: Boolean;
begin
  CallOld(Message);
  if ((Message.Msg = CN_COMMAND) and (TWMCommand(Message).NotifyCode = EN_CHANGE)) or
    (Message.Msg = WM_SETTEXT) then
  begin
    Empty := GetWindowTextLength(Control.Handle) = 0;
    if Empty <> FEmpty then
    begin
      FEmpty := Empty;
      Control.Invalidate;
    end;
  end
  else if (Message.Msg = WM_PAINT) and (GetWindowTextLength(Control.Handle) = 0) then
  begin
    Control.Perform(EM_GETRECT, 0, LPARAM(@R));
    DC := GetDC(Control.Handle);
    try
      OldFont := SelectObject(DC, TCustomMemo(Control).Perform(WM_GETFONT, 0, 0));
      SetBkMode(DC, TRANSPARENT);
      SetTextColor(DC, KitRGB(clGrayText));
      DrawText(DC, PChar(FCue), Length(FCue), R, DT_LEFT or DT_TOP or DT_NOPREFIX or DT_WORDBREAK);
      SelectObject(DC, OldFont);
    finally
      ReleaseDC(Control.Handle, DC);
    end;
  end;
end;

procedure KitCueText(Edit: TCustomEdit; const Cue: string);
const
  EM_SETCUEBANNER = $1501;
var
  H: TCueHook;
  W: WideString;
begin
  if not (Edit is TCustomMemo) then
  begin
    W := Cue;
    SendMessageW(Edit.Handle, EM_SETCUEBANNER, 1, LPARAM(PWideChar(W)));
    Exit;
  end;
  H := TCueHook(FindHook(Edit, TCueHook));
  if H = nil then H := TCueHook.Create(Edit);
  H.FCue := Cue;
  H.FEmpty := Edit.GetTextLen = 0;
  Edit.Invalidate;
end;

{ ---------------------------------------------------------------- TKitNewTextBox }

const
  GlyphDown = $E74B;           // Down of Segoe Fluent Icons and Segoe MDL2 Assets
  ArrowDown = $2193;           // the down arrow of the text fonts, without an icon font

constructor TKitNewTextBox.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := [csOpaque, csClickEvents, csCaptureMouse];
  DoubleBuffered := True;
  Cursor := crHandPoint;
  TabStop := False;
  Visible := False;
  FGround := clWindow;
end;

{ 8 px, the arrow in a square of the text's height, 4 px, the caption, 10 px; the text's height
  and 4 px above and below it }
procedure TKitNewTextBox.FitSize;
var
  H: Integer;
begin
  Canvas.Font := Font;
  H := Canvas.TextHeight('Ag');
  SetBounds(Left, Top, 8 + H + 4 + Canvas.TextWidth(Caption) + 10, H + 8);
end;

type
  TKitControlAccess = class(TControl);   // a control's Font

procedure TKitNewTextBox.Prepare(View: TControl; const ACaption: string; AGround: TColor);
begin
  if View.Parent = nil then Exit;
  if Parent <> View.Parent then Parent := View.Parent;
  Font := TKitControlAccess(View).Font;
  Caption := ACaption;
  FGround := AGround;
  FitSize;
end;

procedure TKitNewTextBox.PlaceOver(View: TControl; Bottom: Integer);
var
  P: TPoint;
begin
  if Parent = nil then Exit;
  P := Parent.ScreenToClient(View.ClientOrigin);
  SetBounds(P.X + (View.ClientWidth - Width) div 2, P.Y + Bottom - Height - Height div 3, Width, Height);
end;

procedure TKitNewTextBox.Paint;
var
  R: TRect;
  H, Y: Integer;
  Code: Word;
  W: WideChar;
  Ground: TColor;
begin
  R := ClientRect;
  if Owner is TKitRichView then Ground := TKitRichView(Owner).Color else Ground := FGround;
  KitDrawAccent(Canvas.Handle, R, Ground, FHot);
  Canvas.Font := Font;
  H := Canvas.TextHeight('Ag');
  Y := (R.Bottom - H) div 2;
  SetBkMode(Canvas.Handle, TRANSPARENT);
  if KitIconFont <> '' then
  begin
    Canvas.Font.Name := KitIconFont;
    Canvas.Font.Height := -(H * 4 div 5);
    Code := GlyphDown;
  end
  else Code := ArrowDown;
  Canvas.Font.Color := KitAccent;
  W := WideChar(Code);
  R := Rect(8, Y, 8 + H, Y + H);
  DrawTextW(Canvas.Handle, @W, 1, R, DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);
  Canvas.Font := Font;
  Canvas.Font.Color := KitAccent;
  R := Rect(8 + H + 4, 0, ClientWidth, ClientHeight);
  DrawText(Canvas.Handle, PChar(Caption), Length(Caption), R, DT_LEFT or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);
end;

procedure TKitNewTextBox.WMEraseBkgnd(var Message: TWMEraseBkgnd);
begin
  Message.Result := 1;
end;

{ the wheel over the box scrolls the view under it }
procedure TKitNewTextBox.WMMouseWheel(var Message: TMessage);
begin
  if Owner is TWinControl then
    Message.Result := TWinControl(Owner).Perform(WM_MOUSEWHEEL, Message.WParam, Message.LParam);
end;

procedure TKitNewTextBox.CMMouseEnter(var Message: TMessage);
begin
  inherited;
  FHot := True;
  Invalidate;
end;

procedure TKitNewTextBox.CMMouseLeave(var Message: TMessage);
begin
  inherited;
  FHot := False;
  Invalidate;
end;

{ ---------------------------------------------------------------- TKitRichView }

const
  EM_SETTEXTEX = WM_USER + 97;
  ST_KEEPUNDO = 1;
  ST_SELECTION = 2;
  EM_GETSCROLLPOS_ = WM_USER + 221;
  EM_SETSCROLLPOS_ = WM_USER + 222;
  EM_SETTYPOGRAPHYOPTIONS = WM_USER + 202;
  TO_ADVANCEDTYPOGRAPHY = 1;
  CP_UNICODE = 1200;
  TwipsPerPixel = 15;        // 1440 / 96

type
  TSetTextEx = record
    flags: DWORD;
    codepage: UINT;
  end;

var
  MsftEdit: HMODULE;

constructor TKitRichView.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := ControlStyle - [csSetCaption] + [csOpaque];
  { its own ground, not its parent's (a view's clBtnFace) }
  ParentColor := False;
  Color := clWindow;
  TabStop := True;
  Width := 200;
  Height := 150;
  FPadding := Rect(10, 6, 6, 6);
  FFramed := True;
  FCodeFontName := DesignCodeFont;
  FCodeFontSize := 10;
  FDownLink := -1;
end;

procedure TKitRichView.CreateParams(var Params: TCreateParams);
begin
  if MsftEdit = 0 then MsftEdit := LoadLibrary('Msftedit.dll');
  inherited;
  CreateSubClass(Params, 'RICHEDIT50W');
  Params.Style := Params.Style or WS_VSCROLL or ES_MULTILINE or ES_READONLY or ES_NOHIDESEL;
  { WS_BORDER: the flat frame of the views (WMNCPaint) }
  if FFramed then Params.Style := Params.Style or WS_BORDER;
  Params.ExStyle := Params.ExStyle and not WS_EX_CLIENTEDGE;
  Params.WindowClass.style := Params.WindowClass.style and not (CS_HREDRAW or CS_VREDRAW);
end;

{ the text kept as RTF while the window is made again (the dock moves the view to another parent):
  streamed out before the window goes, in after the new one is made }
type
  PRtfBuffer = ^TRtfBuffer;
  TRtfBuffer = record
    Data: {$IFDEF UNICODE}RawByteString{$ELSE}string{$ENDIF};    // RTF: bytes
    Pos: Integer;            // read so far (streaming in)
  end;

function RtfOut(dwCookie: LPARAM; pbBuff: PByte; cb: Longint; var pcb: Longint): Longint; stdcall;
var
  B: PRtfBuffer;
  L: Integer;
begin
  B := PRtfBuffer(dwCookie);
  L := Length(B^.Data);
  SetLength(B^.Data, L + cb);
  if cb > 0 then Move(pbBuff^, PAnsiChar(Pointer(B^.Data))[L], cb);
  pcb := cb;
  Result := 0;
end;

function RtfIn(dwCookie: LPARAM; pbBuff: PByte; cb: Longint; var pcb: Longint): Longint; stdcall;
var
  B: PRtfBuffer;
  N: Integer;
begin
  B := PRtfBuffer(dwCookie);
  N := Length(B^.Data) - B^.Pos;
  if N > cb then N := cb;
  if N > 0 then Move(PAnsiChar(Pointer(B^.Data))[B^.Pos], pbBuff^, N);
  Inc(B^.Pos, N);
  pcb := N;
  Result := 0;
end;

{ the reader's place before the text is laid out again (a new window, another code font): at the
  bottom, else the character at the top of the text rectangle and its line's top from there }
procedure TKitRichView.SavePlace;
var
  R: TRect;
  P: TPoint;
begin
  FSavedBottom := FEndPending or AtBottom;
  Perform(EM_GETRECT, 0, LPARAM(@R));
  P := R.TopLeft;
  FSavedTop := Perform(EM_CHARFROMPOS, 0, LPARAM(@P));
  P.X := 0;
  P.Y := 0;
  Perform(EM_POSFROMCHAR, LPARAM(@P), FSavedTop);
  FSavedTopY := P.Y - R.Top;
end;

{ ... and after: the bottom (the view follows on), else that character at the same height }
procedure TKitRichView.RestorePlace;
var
  R: TRect;
  P, S: TPoint;
begin
  if FSavedBottom then
  begin
    ScrollToEnd;
    Exit;
  end;
  LayOutAll;
  Perform(EM_GETRECT, 0, LPARAM(@R));
  Perform(EM_GETSCROLLPOS_, 0, LPARAM(@S));
  P.X := 0;
  P.Y := 0;
  Perform(EM_POSFROMCHAR, LPARAM(@P), FSavedTop);
  S.X := 0;
  Inc(S.Y, P.Y - R.Top - FSavedTopY);
  Perform(EM_SETSCROLLPOS_, 0, LPARAM(@S));
end;

{ A change of the text or its layout (AddText, Clear, CreateWnd, SetCodeFont) sets the place itself:
  FChanging keeps WMSize and the Behind check out. With Freeze, a visible window, Rich Edit's drawing
  is off and the caret erased (a caret hidden while the drawing is off leaves its image); EndChange
  then draws the client from FromY down and the frame (the scroll bar). A hidden window is left as
  it is: WM_SETREDRAW would make it visible. }
function TKitRichView.BeginChange(Freeze: Boolean): Boolean;
begin
  FChanging := True;
  Result := Freeze and IsWindowVisible(Handle);
  if Result then
  begin
    HideCaret(Handle);
    Perform(WM_SETREDRAW, 0, 0);
  end;
end;

procedure TKitRichView.EndChange(Frozen: Boolean; FromY: Integer);
var
  R: TRect;
begin
  FChanging := False;
  if not Frozen then Exit;
  Perform(WM_SETREDRAW, 1, 0);
  R := ClientRect;
  if FromY > R.Top then R.Top := FromY;
  if R.Top < R.Bottom then InvalidateRect(Handle, @R, False);
  Perform(WM_NCPAINT, 1, 0);
  ShowCaret(Handle);
end;

{ The reader's place comes back with the text (SavePlace in DestroyWnd), and Behind (the new text
  box) as it was. The code takes the editor's font as it is now: the notice of a change does not
  reach a window that did not exist. The window may be made in another size; WMSize keeps the place
  then. }
procedure TKitRichView.CreateWnd;
var
  B: TRtfBuffer;
  ES: TEditStream;
  Name: string;
  Size: Integer;
begin
  BeginChange(False);
  try
    inherited;
    { Rich Edit adds a sunken client edge to WS_BORDER as it is made (a 3 px frame): the flat 1 px
      border alone stays }
    if GetWindowLong(Handle, GWL_EXSTYLE) and WS_EX_CLIENTEDGE <> 0 then
    begin
      SetWindowLong(Handle, GWL_EXSTYLE, GetWindowLong(Handle, GWL_EXSTYLE) and not WS_EX_CLIENTEDGE);
      KitFrameChanged(Self);
    end;
    Perform(EM_SETTYPOGRAPHYOPTIONS, TO_ADVANCEDTYPOGRAPHY, TO_ADVANCEDTYPOGRAPHY);
    Perform(EM_SETEVENTMASK, 0, 0);
    Perform(EM_SETUNDOLIMIT, 0, 0);
    ApplyColor;
    ApplyPadding;
    KitCodeFont(Name, Size);
    if (Name <> FCodeFontName) or (Size <> FCodeFontSize) then
    begin
      FCodeFontName := Name;
      FCodeFontSize := Size;
      if FRunCount > 0 then FCodeRunsStale := True;
    end;
    if FSaved <> '' then
    begin
      B.Data := FSaved;
      B.Pos := 0;
      FSaved := '';
      ES.dwCookie := LPARAM(@B);
      ES.dwError := 0;
      ES.pfnCallback := @RtfIn;
      Perform(EM_STREAMIN, SF_RTF, LPARAM(@ES));
      if FCodeRunsStale then FormatCodeRuns;
      FCodeRunsStale := False;
      RestorePlace;
    end;
  finally
    EndChange(False, 0);
  end;
end;

procedure TKitRichView.DestroyWnd;
var
  B: TRtfBuffer;
  ES: TEditStream;
begin
  { a KitFollowEndMessage on its way goes with the window (FEndPending stays: SavePlace takes it) }
  FEndPosted := False;
  if TextLength > 0 then
  begin
    SavePlace;
    B.Data := '';
    B.Pos := 0;
    ES.dwCookie := LPARAM(@B);
    ES.dwError := 0;
    ES.pfnCallback := @RtfOut;
    Perform(EM_STREAMOUT, SF_RTF, LPARAM(@ES));
    FSaved := B.Data;
  end;
  inherited;
end;

procedure TKitRichView.WMNCPaint(var Message: TWMNCPaint);
begin
  inherited;
  if FFramed then KitPaintFrame(Handle);
end;

{ the window made again with the style: its text kept as RTF (DestroyWnd / CreateWnd) }
procedure TKitRichView.SetFramed(Value: Boolean);
begin
  if Value = FFramed then Exit;
  FFramed := Value;
  if HandleAllocated then RecreateWnd;
end;

{ Rich Edit scrolls and draws again only its own rectangle (EM_GETRECT: the padding's inside, 1 px
  wider than what EM_SETRECT gave on the left, top and right), so after a scroll the padding above
  and below it kept the pixels of the place before; a full repaint draws the line its bottom cuts
  into the padding, in some states a line of another place. The padding is therefore taken out of
  what Rich Edit draws and filled with the view's ground: the text ends at the padding. }
procedure TKitRichView.WMPaint(var Message: TWMPaint);
var
  R: TRect;
  Bands: array[0..1] of TRect;
  Fill: array[0..1] of Boolean;
  Rgn: HRGN;
  DC: HDC;
  Brush: HBRUSH;
  I: Integer;
begin
  Fill[0] := False;
  Fill[1] := False;
  if Message.DC = 0 then
  begin
    Perform(EM_GETRECT, 0, LPARAM(@R));
    Bands[0] := Rect(0, 0, ClientWidth, R.Top);
    Bands[1] := Rect(0, R.Bottom, ClientWidth, ClientHeight);
    Rgn := CreateRectRgn(0, 0, 0, 0);
    try
      if GetUpdateRgn(Handle, Rgn, False) <> NULLREGION then
        for I := 0 to 1 do
          if not IsRectEmpty(Bands[I]) and RectInRegion(Rgn, Bands[I]) then
          begin
            ValidateRect(Handle, @Bands[I]);
            Fill[I] := True;
          end;
    finally
      DeleteObject(Rgn);
    end;
  end;
  inherited;
  if Fill[0] or Fill[1] then
  begin
    DC := GetDC(Handle);
    Brush := CreateSolidBrush(KitRGB(Color));
    try
      for I := 0 to 1 do
        if Fill[I] then FillRect(DC, Bands[I], Brush);
    finally
      DeleteObject(Brush);
      ReleaseDC(Handle, DC);
    end;
  end;
end;

procedure TKitRichView.ApplyColor;
begin
  if HandleAllocated then Perform(EM_SETBKGNDCOLOR, 0, KitRGB(Color));
end;

procedure TKitRichView.ApplyPadding;
var
  R: TRect;
begin
  if not HandleAllocated then Exit;
  R := ClientRect;
  Inc(R.Left, FPadding.Left);
  Inc(R.Top, FPadding.Top);
  Dec(R.Right, FPadding.Right);
  Dec(R.Bottom, FPadding.Bottom);
  if R.Right <= R.Left then R.Right := R.Left + 1;
  if R.Bottom <= R.Top then R.Bottom := R.Top + 1;
  Perform(EM_SETRECT, 0, LPARAM(@R));
end;

{ Rich Edit keeps the top line when a new width wraps the text again: a view at the bottom is taken
  there again once the size has settled (KMFollowEnd, posted once for the sizes of one change). Not
  while AddText, Clear, CreateWnd or SetCodeFont change the text: Rich Edit sends WM_SIZE from inside
  them as its scroll bar comes or goes, and they set the place themselves }
procedure TKitRichView.WMSize(var Message: TWMSize);
begin
  if not FChanging and (TextLength > 0) and (FEndPending or AtBottom) then
  begin
    FEndPending := True;
    if not FEndPosted then FEndPosted := PostMessage(Handle, KitFollowEndMessage, 0, 0);
  end;
  inherited;
  ApplyPadding;
end;

{ The end of a view whose size changed while it was there. A view too small for its padding has no
  room to lay the text out in (ApplyPadding's 1 px rectangle): the end waits for a size with room.
  Going there can bring or take away the scroll bar, which wraps the text again: then once more. }
procedure TKitRichView.KMFollowEnd(var Message: TMessage);
var
  R: TRect;
begin
  FEndPosted := False;
  if not FEndPending then Exit;
  R := ClientRect;
  if (R.Right - R.Left <= FPadding.Left + FPadding.Right) or
    (R.Bottom - R.Top <= FPadding.Top + FPadding.Bottom) then Exit;
  BeginChange(False);
  try
    ScrollToEnd;
    if not AtBottom then ScrollToEnd;
  finally
    EndChange(False, 0);
  end;
end;

procedure TKitRichView.WMEraseBkgnd(var Message: TWMEraseBkgnd);
begin
  { Rich Edit paints its whole client area itself }
  Message.Result := 1;
end;

procedure TKitRichView.CMColorChanged(var Message: TMessage);
begin
  inherited;
  ApplyColor;
end;

procedure TKitRichView.CMFontChanged(var Message: TMessage);
begin
  inherited;
  Invalidate;
  { the box is in the view's font }
  if (FNewTextBox <> nil) and FNewTextBox.Visible then
  begin
    FitNewTextBox;
    MoveNewTextBox;
  end;
end;

function TKitRichView.TextLength: Integer;
var
  G: TGetTextLengthEx;
begin
  Result := 0;
  if not HandleAllocated then Exit;
  G.flags := GTL_NUMCHARS or GTL_PRECISE;
  G.codepage := CP_UNICODE;
  Result := Perform(EM_GETTEXTLENGTHEX, LPARAM(@G), 0);
end;

function TKitRichView.HasSelection: Boolean;
var
  R: TCharRange;
begin
  Perform(EM_EXGETSEL, 0, LPARAM(@R));
  Result := R.cpMax > R.cpMin;
end;

{ Rich Edit hides its scroll bar when the text fits (WS_VSCROLL goes) and keeps the old range in
  it: no scroll bar is the bottom }
function TKitRichView.AtBottom: Boolean;
var
  SI: TScrollInfo;
begin
  SI.cbSize := SizeOf(SI);
  SI.fMask := SIF_ALL;
  if (GetWindowLong(Handle, GWL_STYLE) and WS_VSCROLL = 0) or not GetScrollInfo(Handle, SB_VERT, SI) or
    (SI.nMax <= 0) or (Integer(SI.nPage) > SI.nMax) then
    Result := True
  else
    Result := SI.nPos + Integer(SI.nPage) >= SI.nMax - 2;
end;

{ Rich Edit lays text out as far as it shows it and the rest later (streamed in, after the width
  changed): the bottom of a view not laid out to its end is short of the end }
procedure TKitRichView.LayOutAll;
begin
  Perform(EM_GETLINECOUNT, 0, 0);
end;

procedure TKitRichView.ScrollToEnd;
begin
  if not HandleAllocated then Exit;
  FEndPending := False;
  LayOutAll;
  Perform(WM_VSCROLL, SB_BOTTOM, 0);
end;

{ the text appended from Start to Stop in Fmt, joined to the run before it when they meet in one format }
procedure TKitRichView.AddRun(Start, Stop: Integer; const Fmt: TKitTextFormat);
begin
  if Stop <= Start then Exit;
  if (FRunCount > 0) and (FRuns[FRunCount - 1].Stop = Start) and (FRuns[FRunCount - 1].Mono = Fmt.Mono) and
    (FRuns[FRunCount - 1].SizeDelta = Fmt.SizeDelta) and (FRuns[FRunCount - 1].Color = Fmt.Color) and
    (FRuns[FRunCount - 1].Back = Fmt.Back) then
  begin
    FRuns[FRunCount - 1].Stop := Stop;
    Exit;
  end;
  if FRunCount = Length(FRuns) then SetLength(FRuns, FRunCount * 2 + 16);
  FRuns[FRunCount].Start := Start;
  FRuns[FRunCount].Stop := Stop;
  FRuns[FRunCount].SizeDelta := Fmt.SizeDelta;
  FRuns[FRunCount].Mono := Fmt.Mono;
  FRuns[FRunCount].Color := Fmt.Color;
  FRuns[FRunCount].Back := Fmt.Back;
  Inc(FRunCount);
end;

{ the characters from Start to Stop in CF (what its mask names); the selection is the caller's to keep }
procedure TKitRichView.FormatRange(Start, Stop: Integer; const CF: TCharFormat2W);
var
  Sel: TCharRange;
begin
  Sel.cpMin := Start;
  Sel.cpMax := Stop;
  Perform(EM_EXSETSEL, 0, LPARAM(@Sel));
  Perform(EM_SETCHARFORMAT, SCF_SELECTION, LPARAM(@CF));
end;

{ a format's colours in CF, in the theme's colours now: Color (clDefault: the view's font's), Back (clNone: the view's
  ground) }
procedure TKitRichView.SetRunColors(var CF: TCharFormat2W; Color, Back: TColor);
begin
  CF.dwMask := CF.dwMask or CFM_COLOR or CFM_BACKCOLOR;
  if Color = clDefault then Color := Font.Color;
  CF.crTextColor := KitRGB(KitThemeColor(Color));
  if Back = clNone then CF.dwEffects := CF.dwEffects or CFE_AUTOBACKCOLOR
  else CF.crBackColor := KitRGB(KitThemeColor(Back));
end;

{ a link's format in CF: the accent colour, underlined }
procedure LinkFormat(var CF: TCharFormat2W);
begin
  FillChar(CF, SizeOf(CF), 0);
  CF.cbSize := SizeOf(CF);
  CF.dwMask := CFM_COLOR or CFM_UNDERLINE;
  CF.dwEffects := CFE_UNDERLINE;
  CF.crTextColor := KitRGB(KitAccent);
end;

{ a character format's face and size: Name, Size points (CFM_FACE, CFM_SIZE, CFM_CHARSET in its mask) }
procedure SetCharFace(var CF: TCharFormat2W; const Name: string; Size: Integer);
begin
  StringToWideChar(Name, CF.szFaceName, LF_FACESIZE);
  CF.yHeight := Size * 20;
  CF.bCharSet := DEFAULT_CHARSET;
end;

{ the code runs in the code font, each in its size; the selection kept }
procedure TKitRichView.FormatCodeRuns;
var
  I: Integer;
  OldSel: TCharRange;
  CF: TCharFormat2W;
begin
  Perform(EM_EXGETSEL, 0, LPARAM(@OldSel));
  FillChar(CF, SizeOf(CF), 0);
  CF.cbSize := SizeOf(CF);
  CF.dwMask := CFM_FACE or CFM_SIZE or CFM_CHARSET;
  for I := 0 to FRunCount - 1 do
    if FRuns[I].Mono then
    begin
      SetCharFace(CF, FCodeFontName, FCodeFontSize + FRuns[I].SizeDelta);
      FormatRange(FRuns[I].Start, FRuns[I].Stop, CF);
    end;
  Perform(EM_EXSETSEL, 0, LPARAM(@OldSel));
end;

{ the runs and the links in the theme's colours now (it changed: KitThemeForm); the selection kept }
procedure TKitRichView.FormatColors;
var
  I: Integer;
  OldSel: TCharRange;
  CF: TCharFormat2W;
begin
  Perform(EM_EXGETSEL, 0, LPARAM(@OldSel));
  for I := 0 to FRunCount - 1 do
  begin
    FillChar(CF, SizeOf(CF), 0);
    CF.cbSize := SizeOf(CF);
    SetRunColors(CF, FRuns[I].Color, FRuns[I].Back);
    FormatRange(FRuns[I].Start, FRuns[I].Stop, CF);
  end;
  LinkFormat(CF);
  for I := 0 to FLinkCount - 1 do FormatRange(FLinks[I].Start, FLinks[I].Stop, CF);
  Perform(EM_EXSETSEL, 0, LPARAM(@OldSel));
end;

{ the text there formatted again by Step and laid out again with the drawing off, then drawn once at the reader's
  place }
procedure TKitRichView.Reformat(Step: TKitReformatStep);
var
  Frozen: Boolean;
begin
  SavePlace;
  Frozen := BeginChange(True);
  try
    Step;
    RestorePlace;
  finally
    EndChange(Frozen, 0);
  end;
end;

{ The text there is laid out again in the new font: with the drawing off, then drawn once at the
  reader's place. Without a window (made again) the runs take the font in CreateWnd }
procedure TKitRichView.SetCodeFont(const Name: string; Size: Integer);
begin
  if (Name = FCodeFontName) and (Size = FCodeFontSize) then Exit;
  FCodeFontName := Name;
  FCodeFontSize := Size;
  if FRunCount = 0 then Exit;
  if not HandleAllocated then
  begin
    FCodeRunsStale := True;
    Exit;
  end;
  Reformat(FormatCodeRuns);
end;

procedure TKitRichView.SetCodeFontName(const Value: string);
begin
  SetCodeFont(Value, FCodeFontSize);
end;

procedure TKitRichView.SetCodeFontSize(Value: Integer);
begin
  SetCodeFont(FCodeFontName, Value);
end;

procedure TKitRichView.WndProc(var Message: TMessage);
var
  Name: string;
  Size: Integer;
begin
  { D6 Studio applied its options: the code in the editor's font as it is now }
  if KitIsEditorOptionsMessage(Message.Msg) then
  begin
    KitCodeFont(Name, Size);
    SetCodeFont(Name, Size);
  end;
  inherited WndProc(Message);
  { RAD Studio's theme changed (KitThemeForm): its ground and its text's colours again }
  if (Message.Msg = CM_SYSCOLORCHANGE) and HandleAllocated then
  begin
    ApplyColor;
    if FRunCount + FLinkCount > 0 then Reformat(FormatColors);
  end;
  { at the bottom again (scrolled there, Ctrl+End, the box clicked, the text cleared): nothing new
    below the reader's place any more. Not while the text and the place change (FChanging), nor while
    the window goes. The check is two calls, while the box shows only }
  if FBehind and not FChanging and (WindowHandle <> 0) and not (csDestroying in ComponentState) and
    (Message.Msg <> WM_DESTROY) and (Message.Msg <> WM_NCDESTROY) and AtBottom then
    SetBehind(False);
end;

procedure TKitRichView.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (AComponent = FNewTextBox) then FNewTextBox := nil;
end;

procedure TKitRichView.SetBehind(Value: Boolean);
begin
  if FBehind = Value then Exit;
  FBehind := Value;
  if Value then
  begin
    if (FNewTextCaption = '') or (Parent = nil) then Exit;
    if FNewTextBox = nil then
    begin
      FNewTextBox := TKitNewTextBox.Create(Self);
      FNewTextBox.OnClick := NewTextBoxClick;
    end;
    FitNewTextBox;
    MoveNewTextBox;
    FNewTextBox.BringToFront;
    FNewTextBox.Visible := True;
  end
  else if FNewTextBox <> nil then
    FNewTextBox.Visible := False;
end;

{ the box in the view's parent, in the view's font, its size for the caption }
procedure TKitRichView.FitNewTextBox;
begin
  if FNewTextBox <> nil then FNewTextBox.Prepare(Self, FNewTextCaption, Color);
end;

{ the box centred over the view's text, above its foot by a third of its height and the padding }
procedure TKitRichView.MoveNewTextBox;
begin
  if (FNewTextBox = nil) or not HandleAllocated or (csDestroying in ComponentState) then Exit;
  FNewTextBox.PlaceOver(Self, ClientHeight - FPadding.Bottom);
end;

procedure TKitRichView.NewTextBoxClick(Sender: TObject);
begin
  ScrollToEnd;
end;

{ the box goes with the view (the window's size, the view's place in it) }
procedure TKitRichView.WMWindowPosChanged(var Message: TWMWindowPosChanged);
begin
  inherited;
  if (FNewTextBox <> nil) and FNewTextBox.Visible then MoveNewTextBox;
end;

procedure TKitRichView.AddText(const Text: WideString; const Fmt: TKitTextFormat);
var
  Bottom, Frozen: Boolean;
  OldSel, Sel: TCharRange;
  Pos, EndPos: TPoint;
  CF: TCharFormat2W;
  PF: TParaFormat2;
  ST: TSetTextEx;
  N, Len: Integer;
begin
  if Text = '' then Exit;
  HandleNeeded;
  { at the bottom, or at the end once a new size has settled (WMSize) }
  Bottom := FEndPending or AtBottom;
  N := TextLength;
  { Away from the bottom, Rich Edit scrolls to the insertion point at the end and draws the view
    there, then draws it again where it was when the place is restored: a flash of the end of the
    text for every piece appended. Its drawing is off meanwhile (BeginChange); afterwards only the
    lines from the old end down are drawn again (below the view: none) and the scroll bar.
    EM_POSFROMCHAR gives the top of a character's line, also on a line of mixed sizes. }
  EndPos.X := 0;
  EndPos.Y := 0;
  if not Bottom then Perform(EM_POSFROMCHAR, LPARAM(@EndPos), N);
  Frozen := BeginChange(not Bottom);
  try
    Perform(EM_GETSCROLLPOS_, 0, LPARAM(@Pos));
    Perform(EM_EXGETSEL, 0, LPARAM(@OldSel));
    Sel.cpMin := N;
    Sel.cpMax := N;
    Perform(EM_EXSETSEL, 0, LPARAM(@Sel));
    { the format of the insertion point: the text inserted takes it - not underlined, which the insertion point
      after a link (AddLink) would be }
    FillChar(CF, SizeOf(CF), 0);
    CF.cbSize := SizeOf(CF);
    CF.dwMask := CFM_BOLD or CFM_ITALIC or CFM_UNDERLINE or CFM_FACE or CFM_SIZE or CFM_CHARSET;
    SetRunColors(CF, Fmt.Color, Fmt.Back);
    if Fmt.Bold then CF.dwEffects := CF.dwEffects or CFE_BOLD;
    if Fmt.Italic then CF.dwEffects := CF.dwEffects or CFE_ITALIC;
    if Fmt.Mono then SetCharFace(CF, FCodeFontName, FCodeFontSize + Fmt.SizeDelta)
    else SetCharFace(CF, Font.Name, Font.Size + Fmt.SizeDelta);
    Perform(EM_SETCHARFORMAT, SCF_SELECTION, LPARAM(@CF));
    { the paragraph's format is its first text's: a mark or inline code later in the line keeps it }
    if (N = 0) or (FLastChar = #13) then
    begin
      FillChar(PF, SizeOf(PF), 0);
      PF.cbSize := SizeOf(PF);
      PF.dwMask := PFM_STARTINDENT or PFM_SPACEBEFORE;
      PF.dxStartIndent := Fmt.Indent * TwipsPerPixel;
      PF.dySpaceBefore := Fmt.SpaceBefore * TwipsPerPixel;
      Perform(EM_SETPARAFORMAT, 0, LPARAM(@PF));
    end;
    FLastChar := Text[Length(Text)];
    ST.flags := ST_SELECTION;
    ST.codepage := CP_UNICODE;
    Perform(EM_SETTEXTEX, LPARAM(@ST), LPARAM(PWideChar(Text)));
    Len := TextLength;
    AddRun(N, Len, Fmt);
    { the reader's selection and place }
    if OldSel.cpMax > OldSel.cpMin then Perform(EM_EXSETSEL, 0, LPARAM(@OldSel))
    else
    begin
      Sel.cpMin := Len;
      Sel.cpMax := Len;
      Perform(EM_EXSETSEL, 0, LPARAM(@Sel));
    end;
    if Bottom then ScrollToEnd
    else Perform(EM_SETSCROLLPOS_, 0, LPARAM(@Pos));
  finally
    EndChange(Frozen, EndPos.Y);
  end;
  if not Bottom then SetBehind(True);
end;

procedure TKitRichView.Clear;
var
  ST: TSetTextEx;
  W: WideChar;
begin
  FLastChar := #0;
  FSaved := '';
  FRunCount := 0;
  FCodeRunsStale := False;
  FLinkCount := 0;
  FDownLink := -1;
  FEndPending := False;
  SetBehind(False);
  if not HandleAllocated then Exit;
  W := #0;
  ST.flags := 0;
  ST.codepage := CP_UNICODE;
  BeginChange(False);
  try
    Perform(EM_SETTEXTEX, LPARAM(@ST), LPARAM(@W));
  finally
    EndChange(False, 0);
  end;
end;

procedure TKitRichView.CopyToClipboard;
begin
  if HandleAllocated then Perform(WM_COPY, 0, 0);
end;

procedure TKitRichView.SelectAll;
var
  Sel: TCharRange;
begin
  if not HandleAllocated then Exit;
  Sel.cpMin := 0;
  Sel.cpMax := -1;
  Perform(EM_EXSETSEL, 0, LPARAM(@Sel));
end;

{ the link over the character CharIndex (a binary search of the sorted links); -1 where there is none }
function TKitRichView.LinkIndex(CharIndex: Integer): Integer;
var
  Lo, Hi, Mid: Integer;
begin
  Lo := 0;
  Hi := FLinkCount - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if CharIndex < FLinks[Mid].Start then Hi := Mid - 1
    else if CharIndex >= FLinks[Mid].Stop then Lo := Mid + 1
    else
    begin
      Result := Mid;
      Exit;
    end;
  end;
  Result := -1;
end;

function TKitRichView.GetLink(Index: Integer): TKitLink;
begin
  if (Index < 0) or (Index >= FLinkCount) then raise EListError.CreateFmt('There is no link %d.', [Index]);
  Result := FLinks[Index];
end;

function TKitRichView.LinkTarget(CharIndex: Integer): string;
var
  I: Integer;
begin
  I := LinkIndex(CharIndex);
  if I >= 0 then Result := FLinks[I].Target else Result := '';
end;

{ The link under the point X, Y of the client area; -1 where there is none. EM_CHARFROMPOS gives the character
  boundary nearest the point: left of that character's left edge the point is over the character before it, on the
  same line - else it lies left of the line's text. Above the character's line (a paragraph's space before it) it is
  over no character; right of a line's text it is over the line's end, which no link takes in. }
function TKitRichView.LinkAt(X, Y: Integer): Integer;
var
  P, Q: TPoint;
  C, Line: Integer;
begin
  Result := -1;
  if (FLinkCount = 0) or not HandleAllocated then Exit;
  P := Point(X, Y);
  C := Perform(EM_CHARFROMPOS, 0, LPARAM(@P));
  if C < 0 then Exit;
  Q := Point(0, 0);
  Perform(EM_POSFROMCHAR, LPARAM(@Q), C);
  if X < Q.X then
  begin
    if C = 0 then Exit;
    Line := Perform(EM_EXLINEFROMCHAR, 0, C);
    Dec(C);
    if Perform(EM_EXLINEFROMCHAR, 0, C) <> Line then Exit;
    Perform(EM_POSFROMCHAR, LPARAM(@Q), C);
  end;
  if Y < Q.Y then Exit;
  Result := LinkIndex(C);
end;

{ The text is formatted with the drawing off, the reader's selection and place kept, and drawn again from the link's
  line down }
procedure TKitRichView.AddLink(Start, Stop: Integer; const Target: string);
var
  I, J: Integer;
  Frozen: Boolean;
  OldSel: TCharRange;
  Pos, Top: TPoint;
  CF: TCharFormat2W;
begin
  if (Stop <= Start) or (Target = '') or not HandleAllocated then Exit;
  { its place in the sorted list; not over another link }
  I := FLinkCount;
  while (I > 0) and (FLinks[I - 1].Start >= Start) do Dec(I);
  if (I > 0) and (FLinks[I - 1].Stop > Start) then Exit;
  if (I < FLinkCount) and (FLinks[I].Start < Stop) then Exit;
  if FLinkCount = Length(FLinks) then SetLength(FLinks, FLinkCount * 2 + 16);
  { the records from I on one place up, one by one (Target is a counted string) }
  for J := FLinkCount downto I + 1 do FLinks[J] := FLinks[J - 1];
  Inc(FLinkCount);
  FLinks[I].Start := Start;
  FLinks[I].Stop := Stop;
  FLinks[I].Target := Target;
  Top := Point(0, 0);
  Perform(EM_POSFROMCHAR, LPARAM(@Top), Start);
  Frozen := BeginChange(True);
  try
    Perform(EM_GETSCROLLPOS_, 0, LPARAM(@Pos));
    Perform(EM_EXGETSEL, 0, LPARAM(@OldSel));
    LinkFormat(CF);
    FormatRange(Start, Stop, CF);
    Perform(EM_EXSETSEL, 0, LPARAM(@OldSel));
    Perform(EM_SETSCROLLPOS_, 0, LPARAM(@Pos));
  finally
    EndChange(Frozen, Top.Y);
  end;
end;

{ the hand over a link; the position is the message's (GetMessagePos) }
procedure TKitRichView.WMSetCursor(var Message: TWMSetCursor);
var
  MP: DWORD;
  P: TPoint;
begin
  if (Message.HitTest = HTCLIENT) and (FLinkCount > 0) then
  begin
    MP := GetMessagePos;
    P := ScreenToClient(Point(SmallInt(LoWord(MP)), SmallInt(HiWord(MP))));
    if LinkAt(P.X, P.Y) >= 0 then
    begin
      Windows.SetCursor(Screen.Cursors[crHandPoint]);
      Message.Result := 1;
      Exit;
    end;
  end;
  inherited;
end;

procedure TKitRichView.WMLButtonDown(var Message: TWMLButtonDown);
begin
  FDownLink := -1;
  if Message.Keys and (MK_SHIFT or MK_CONTROL) = 0 then FDownLink := LinkAt(Message.XPos, Message.YPos);
  inherited;
end;

{ a click on a link - up over the link it went down on, no text selected meanwhile - after Rich Edit has taken the
  button's release (and its capture) }
procedure TKitRichView.WMLButtonUp(var Message: TWMLButtonUp);
var
  Link: Integer;
  Target: string;
begin
  Link := FDownLink;
  FDownLink := -1;
  inherited;
  if (Link >= 0) and (Link < FLinkCount) and (LinkAt(Message.XPos, Message.YPos) = Link) and not HasSelection and
    Assigned(FOnLinkClick) then
  begin
    Target := FLinks[Link].Target;
    FOnLinkClick(Self, Target);
  end;
end;

function KitTextWidthW(C: TCanvas; const W: WideString): Integer;
var
  Size: TSize;
begin
  Result := 0;
  if W = '' then Exit;
  if GetTextExtentPoint32W(C.Handle, PWideChar(W), Length(W), Size) then Result := Size.cx;
end;

function KitMenuCaption(const S: string): string;
begin
  Result := StringReplace(S, '&', '&&', [rfReplaceAll]);
end;

function KitSetClipboardText(Wnd: HWND; const W: WideString): Boolean;
var
  H: HGLOBAL;
  P: Pointer;
  N: Integer;
begin
  Result := OpenClipboard(Wnd);
  if not Result then Exit;
  try
    EmptyClipboard;
    N := (Length(W) + 1) * SizeOf(WideChar);
    H := GlobalAlloc(GMEM_MOVEABLE, N);
    if H = 0 then Exit;
    P := GlobalLock(H);
    if Length(W) > 0 then Move(W[1], P^, Length(W) * SizeOf(WideChar));
    PWideChar(P)[Length(W)] := #0;
    GlobalUnlock(H);
    SetClipboardData(CF_UNICODETEXT, H);
  finally
    CloseClipboard;
  end;
end;

{ A modal dialog's Esc pressed in a control that keeps Esc for itself (DLGC_WANTALLKEYS: a multi-line memo) goes to
  the dialog as it does from any other control - its Cancel button. CM_CHILDKEY reaches the form before the control
  acts on the key; a dialog without such a button leaves the key to the control. }
type
  TEscapeCancel = class(TKitWindowHook)
  protected
    procedure Hook(var Message: TMessage); override;
  end;

procedure TEscapeCancel.Hook(var Message: TMessage);
var
  Child: TWinControl;
begin
  if (Message.Msg = CM_CHILDKEY) and (Message.WParam = VK_ESCAPE) and
    (fsModal in TCustomForm(Control).FormState) then
  begin
    Child := TWinControl(Message.LParam);
    if (Child <> nil) and (Child.Perform(WM_GETDLGCODE, 0, 0) and DLGC_WANTALLKEYS <> 0) and
      (Control.Perform(CM_DIALOGKEY, VK_ESCAPE, 0) <> 0) then
    begin
      Message.Result := 1;
      Exit;
    end;
  end;
  CallOld(Message);
end;

type
  TKitFormAccess = class(TCustomForm);

{ a dialog centred on a form (poMainFormCenter, poOwnerFormCenter) that is smaller than it - Delphi 6's main window
  is a bar across the top of the screen, and the VCL would put the dialog at the screen's top edge - is centred on
  that form's monitor's work area instead }
procedure KitPlaceDialog(Form: TCustomForm);
var
  Center: TCustomForm;
  M: TMonitor;
  R: TRect;
begin
  if not (TKitFormAccess(Form).Position in [poMainFormCenter, poOwnerFormCenter]) then Exit;
  Center := Application.MainForm;
  if (TKitFormAccess(Form).Position = poOwnerFormCenter) and (Form.Owner is TCustomForm) then
    Center := TCustomForm(Form.Owner);
  if (Center = nil) or (Center = Form) or not Center.HandleAllocated then Exit;
  if (Center.Width >= Form.Width) and (Center.Height >= Form.Height) then Exit;
  M := Screen.MonitorFromWindow(Center.Handle, mdNearest);
  if M = nil then Exit;
  R := M.WorkareaRect;
  TKitFormAccess(Form).Position := poDesigned;
  Form.SetBounds(R.Left + (R.Right - R.Left - Form.Width) div 2, R.Top + (R.Bottom - R.Top - Form.Height) div 2,
    Form.Width, Form.Height);
end;

procedure KitPrepareDialog(Form: TCustomForm);
var
  HC: THighContrast;
  I: Integer;
  S: TShape;
begin
  KitUseIdeFont(Form);
  KitPlaceDialog(Form);
  if FindHook(Form, TEscapeCancel) = nil then TEscapeCancel.Create(Form);
  { the line above the band of the buttons is cl3DLight; in high contrast cl3DLight may be the
    face's own colour and the line would vanish: clBtnShadow then, as the IDE's own dialogs }
  FillChar(HC, SizeOf(HC), 0);
  HC.cbSize := SizeOf(HC);
  if SystemParametersInfo(SPI_GETHIGHCONTRAST, SizeOf(HC), @HC, 0) and
    (HC.dwFlags and HCF_HIGHCONTRASTON <> 0) then
    for I := 0 to Form.ComponentCount - 1 do
      if Form.Components[I] is TShape then
      begin
        S := TShape(Form.Components[I]);
        if S.Pen.Color = cl3DLight then S.Pen.Color := clBtnShadow;
        if S.Brush.Color = cl3DLight then S.Brush.Color := clBtnShadow;
      end;
end;

procedure KitSection(Heading: TLabel; Rule: TControl);
var
  Right: Integer;
begin
  Heading.Font.Color := KitAccent;
  Right := Rule.Left + Rule.Width;
  Rule.Left := Heading.Left + Heading.Width + 8;
  Rule.Width := Right - Rule.Left;
end;

{ ---------------------------------------------------------------- a label in a tool bar's row }

procedure KitLayoutBarLabel(Lbl: TLabel; Bar: TToolBar; const Full, Short: string; const Hint: string);
var
  L, R, W: Integer;
  S: string;
begin
  L := Bar.Left + Bar.Width + 8;
  R := Lbl.Parent.ClientWidth - 6;
  W := R - L;
  if W < 0 then W := 0;
  Lbl.SetBounds(L, Bar.Top, W, Bar.Height);
  Lbl.Canvas.Font := Lbl.Font;
  S := Full;
  if (Lbl.Canvas.TextWidth(S) > W) and (Short <> '') then S := Short;
  if Lbl.Canvas.TextWidth(S) > W then
  begin
    while (S <> '') and (Lbl.Canvas.TextWidth(S + '...') > W) do S := DropLastChar(S);
    if S <> '' then S := S + '...';
  end;
  Lbl.Caption := S;
  if Hint <> '' then Lbl.Hint := Hint else Lbl.Hint := Full;
end;

{ ---------------------------------------------------------------- the commands' images }

{ Bars, Menus and Actions with Images (nil: Bars show captions) }
procedure SetCommandImages(Actions: TCustomActionList; const Bars: array of TToolBar;
  const Menus: array of TMenu; Images, Disabled: TCustomImageList);
var
  I: Integer;
begin
  Actions.Images := Images;
  for I := 0 to High(Bars) do
  begin
    Bars[I].Images := Images;
    Bars[I].DisabledImages := Disabled;
    if Images = nil then
    begin
      Bars[I].ShowCaptions := True;
      Bars[I].List := True;
    end;
  end;
  for I := 0 to High(Menus) do Menus[I].Images := Images;
end;

procedure KitGlyphIcons(Actions: TCustomActionList; const Bars: array of TToolBar;
  const Menus: array of TMenu; const Glyphs: array of Word; GlyphImages, GlyphDisabledImages: TCustomImageList);
begin
  if KitGlyphImages(GlyphImages, Glyphs, KitBlend(clBtnText, clBtnFace, 85)) then
  begin
    KitGlyphImages(GlyphDisabledImages, Glyphs, KitBlend(clGrayText, clBtnFace, 60));
    SetCommandImages(Actions, Bars, Menus, GlyphImages, GlyphDisabledImages);
  end
  else
    SetCommandImages(Actions, Bars, Menus, nil, nil);
end;

procedure KitBitmapIcons(Actions: TCustomActionList; const Bars: array of TToolBar;
  const Menus: array of TMenu; const ResName: string; const Cells: array of Integer;
  Images, DisabledImages: TCustomImageList);
begin
  if KitBitmapImages(Images, ResName, Cells, False) then
  begin
    KitBitmapImages(DisabledImages, ResName, Cells, True);
    SetCommandImages(Actions, Bars, Menus, Images, DisabledImages);
  end
  else
    SetCommandImages(Actions, Bars, Menus, nil, nil);
end;

procedure KitCommandIcons(Actions: TCustomActionList; const Bars: array of TToolBar;
  const Menus: array of TMenu; const IdeActions: array of string; const Glyphs: array of Word;
  GlyphImages, GlyphDisabledImages: TCustomImageList);
var
  Ide: TCustomImageList;
  Map: array of Integer;
  I: Integer;
  Name: string;
  Optional, Found: Boolean;
  A: TBasicAction;
begin
  Ide := KitIdeImages;
  Found := Ide <> nil;
  SetLength(Map, Length(IdeActions));
  for I := 0 to High(IdeActions) do
  begin
    Name := IdeActions[I];
    Optional := (Name <> '') and (Name[1] = '?');
    if Optional then Delete(Name, 1, 1);
    if Name = '' then Map[I] := -1 else Map[I] := KitIdeActionImage(Name);
    if (Map[I] < 0) and (Name <> '') and not Optional then Found := False;
  end;
  if not Found then
  begin
    KitGlyphIcons(Actions, Bars, Menus, Glyphs, GlyphImages, GlyphDisabledImages);
    Exit;
  end;
  for I := 0 to Actions.ActionCount - 1 do
  begin
    A := Actions.Actions[I];
    if (A is TCustomAction) and (TCustomAction(A).ImageIndex >= 0) and (TCustomAction(A).ImageIndex <= High(Map)) then
      TCustomAction(A).ImageIndex := Map[TCustomAction(A).ImageIndex];
  end;
  SetCommandImages(Actions, Bars, Menus, Ide, nil);
end;

{ ---------------------------------------------------------------- the view's status line }

var
  ExpertStatusMessage: UINT;

function KitViewStatus(Form: TCustomForm; const S: string): Boolean;
var
  W: WideString;
begin
  RegisteredMessage(ExpertStatusMessage, 'D6Studio.ExpertViewStatus');
  W := CodePageToWide(S, CP_ACP);
  if W = '' then
    Result := (Form.Parent <> nil) and Form.Parent.HandleAllocated and
      (SendMessage(Form.Parent.Handle, ExpertStatusMessage, 0, 0) <> 0)
  else
    Result := (Form.Parent <> nil) and Form.Parent.HandleAllocated and
      (SendMessage(Form.Parent.Handle, ExpertStatusMessage, 1, LPARAM(PWideChar(W))) <> 0);
end;

{ ---------------------------------------------------------------- the keyboard }

procedure KitPassKeyboard(Hidden, Shown: TWinControl);
var
  A: TWinControl;
begin
  A := Screen.ActiveControl;
  if (Hidden = nil) or (Shown = nil) or (Hidden = Shown) or (A = nil) then Exit;
  if ((A = Hidden) or Hidden.ContainsControl(A)) and Shown.CanFocus then Shown.SetFocus;
end;

{ ---------------------------------------------------------------- diff lines }

procedure KitDiffColors(Kind: Integer; out Ground, MarkColor: TColor);
begin
  case Kind of
    KitDiffRemoved:
      begin
        Ground := KitBlend(clRed, clWindow, 12);
        MarkColor := KitBlend(clRed, clWindowText, 75);
      end;
    KitDiffAdded:
      begin
        Ground := KitBlend(clGreen, clWindow, 14);
        MarkColor := KitBlend(clGreen, clWindowText, 80);
      end;
  else
    Ground := KitColor(clWindow);
    MarkColor := KitColor(clGrayText);
  end;
end;

procedure KitDrawDiffLine(C: TCanvas; const R: TRect; Kind: Integer; const Text: WideString;
  MarkWidth: Integer);
const
  Marks: array[KitDiffSame..KitDiffAdded] of WideChar = (' ', '-', '+');
var
  Ground, MarkColor: TColor;
  Mark: WideChar;
  RR: TRect;
begin
  KitDiffColors(Kind, Ground, MarkColor);
  C.Brush.Color := Ground;
  C.FillRect(R);
  SetBkMode(C.Handle, TRANSPARENT);
  if (Kind >= KitDiffSame) and (Kind <= KitDiffAdded) then Mark := Marks[Kind] else Mark := ' ';
  RR := R;
  RR.Right := RR.Left + MarkWidth;
  C.Font.Color := MarkColor;
  DrawTextW(C.Handle, @Mark, 1, RR, DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);
  RR := R;
  Inc(RR.Left, MarkWidth);
  if Kind = KitDiffSame then C.Font.Color := KitColor(clGrayText) else C.Font.Color := KitColor(clWindowText);
  if Text <> '' then
    DrawTextW(C.Handle, PWideChar(Text), Length(Text), RR, DT_LEFT or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);
end;

{ ---------------------------------------------------------------- menus }

function KitToolButtonsHeight(Bar: TToolBar): Integer;
var
  I: Integer;
  R: TRect;
begin
  Bar.HandleNeeded;
  Result := 0;
  { the tool bar's own rectangles: the VCL's buttons may not have taken a size it changed }
  for I := 0 to Bar.ButtonCount - 1 do
    if (Bar.Buttons[I].Style <> tbsSeparator) and (Bar.Perform(TB_GETITEMRECT, I, LPARAM(@R)) <> 0) and
      (R.Bottom - R.Top > Result) then Result := R.Bottom - R.Top;
  if Result = 0 then Result := Bar.ButtonHeight;
end;

procedure KitDropMenu(Menu: TPopupMenu; Button: TToolButton);
var
  P: TPoint;
begin
  P := Button.ClientToScreen(Point(0, Button.Height));
  Menu.PopupComponent := Button;
  Menu.Popup(P.X, P.Y);
end;

function KitFindMenuItem(Items: TMenuItem; const Name: string): TMenuItem;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to Items.Count - 1 do
  begin
    if SameText(Items[I].Name, Name) then Result := Items[I]
    else Result := KitFindMenuItem(Items[I], Name);
    if Result <> nil then Exit;
  end;
end;

function KitNewAction(const ACaption, AName, Category: string; ImageIndex: Integer;
  Handler, Update: TNotifyEvent): TAction;
begin
  Result := TAction.Create(nil);
  Result.Name := AName;
  Result.Caption := ACaption;
  Result.ImageIndex := ImageIndex;
  Result.Category := Category;
  Result.OnExecute := Handler;
  Result.OnUpdate := Update;
  Result.ActionList := (BorlandIDEServices as INTAServices).ActionList;
end;

const
  { ms between the looks for new windows of a TKitLocalMenu }
  KitLocalMenuCheck = 1000;

type
  { a file opened: a TKitLocalMenu installed at once }
  TKitLocalMenuNotifier = class(TNotifierObject, IOTAIDENotifier)
  private
    FMenu: TKitLocalMenu;
  public
    procedure FileNotification(NotifyCode: TOTAFileNotification; const FileName: string; var Cancel: Boolean);
    procedure BeforeCompile(const Project: IOTAProject; var Cancel: Boolean); overload;
    procedure AfterCompile(Succeeded: Boolean); overload;
  end;

procedure TKitLocalMenuNotifier.FileNotification(NotifyCode: TOTAFileNotification; const FileName: string;
  var Cancel: Boolean);
begin
  if (NotifyCode = ofnFileOpened) and (FMenu <> nil) then FMenu.Install;
end;

procedure TKitLocalMenuNotifier.BeforeCompile(const Project: IOTAProject; var Cancel: Boolean);
begin
end;

procedure TKitLocalMenuNotifier.AfterCompile(Succeeded: Boolean);
begin
end;

constructor TKitLocalMenu.Create(const MenuNames: array of string; const AName, ACaption: string; AImage: Integer);
var
  I: Integer;
  T: TTimer;
  N: TKitLocalMenuNotifier;
begin
  inherited Create;
  FNotifier := -1;
  FMenuNames := TStringList.Create;
  for I := Low(MenuNames) to High(MenuNames) do FMenuNames.Add(MenuNames[I]);
  FName := AName;
  FCaption := ACaption;
  FImage := AImage;
  FActions := TList.Create;
  T := TTimer.Create(nil);
  T.Interval := KitLocalMenuCheck;
  T.OnTimer := TimerTick;
  FTimer := T;
  N := TKitLocalMenuNotifier.Create;
  N.FMenu := Self;
  FNotifier := (BorlandIDEServices as IOTAServices).AddNotifier(N);
end;

destructor TKitLocalMenu.Destroy;
begin
  if FNotifier >= 0 then (BorlandIDEServices as IOTAServices).RemoveNotifier(FNotifier);
  FreeAndNil(FTimer);
  Remove;
  FActions.Free;
  FMenuNames.Free;
  inherited;
end;

procedure TKitLocalMenu.Add(A: TAction);
begin
  FActions.Add(A);
end;

procedure TKitLocalMenu.Install;
var
  I, K, N: Integer;
  M: TComponent;
  Menu: TPopupMenu;
  Parent, Item: TMenuItem;
begin
  FFormCount := Screen.FormCount;
  for I := 0 to Screen.FormCount - 1 do
  begin
    if csDesigning in Screen.Forms[I].ComponentState then Continue;
    for K := 0 to FMenuNames.Count - 1 do
    begin
      M := Screen.Forms[I].FindComponent(FMenuNames[K]);
      if not (M is TPopupMenu) then Continue;
      Menu := TPopupMenu(M);
      { there already: RAD Studio's code editor takes the separator out of its menu and keeps the items }
      if (Menu.FindComponent(FName + 'Sep') <> nil) or (Menu.FindComponent(FName) <> nil) or
        (Menu.FindComponent(FName + '0') <> nil) then Continue;
      Item := TMenuItem.Create(Menu);
      Item.Name := FName + 'Sep';
      Item.Caption := '-';
      Menu.Items.Add(Item);
      Parent := Menu.Items;
      if FCaption <> '' then
      begin
        Parent := TMenuItem.Create(Menu);
        Parent.Name := FName;
        Parent.Caption := FCaption;
        Parent.ImageIndex := FImage;
        Menu.Items.Add(Parent);
      end;
      for N := 0 to FActions.Count - 1 do
      begin
        Item := TMenuItem.Create(Menu);
        Item.Name := FName + IntToStr(N);
        if FActions[N] = nil then Item.Caption := '-' else Item.Action := TAction(FActions[N]);
        Parent.Add(Item);
      end;
    end;
  end;
end;

{ a window came or went (Delphi 6's View | New Edit Window opens a window and no file) }
procedure TKitLocalMenu.TimerTick(Sender: TObject);
begin
  if Screen.FormCount <> FFormCount then Install;
end;

procedure TKitLocalMenu.Remove;
var
  I, K, N: Integer;
  M: TComponent;
begin
  for I := 0 to Screen.FormCount - 1 do
    for K := 0 to FMenuNames.Count - 1 do
    begin
      M := Screen.Forms[I].FindComponent(FMenuNames[K]);
      if not (M is TPopupMenu) then Continue;
      for N := FActions.Count - 1 downto 0 do M.FindComponent(FName + IntToStr(N)).Free;
      M.FindComponent(FName).Free;
      M.FindComponent(FName + 'Sep').Free;
    end;
end;

{ ---------------------------------------------------------------- tool bar }

{ C on Bar after its last control: a tool bar orders a new button by its position, so C goes to the
  last row's top, right of that row's last control }
procedure KitAddAtEnd(Bar: TToolBar; C: TControl);
var
  I, X, Y: Integer;
  B: TControl;
begin
  X := 0;
  Y := 0;
  for I := 0 to Bar.ControlCount - 1 do
  begin
    B := Bar.Controls[I];
    if B.Top > Y then
    begin
      Y := B.Top;
      X := 0;
    end;
    if (B.Top = Y) and (B.Left + B.Width > X) then X := B.Left + B.Width;
  end;
  C.SetBounds(X, Y, C.Width, C.Height);
  C.Parent := Bar;
end;

constructor TKitToolButtons.Create(const Actions: array of TCustomAction);
var
  Bar: TToolBar;
  B: TToolButton;
  I: Integer;
begin
  inherited Create(nil);
  { D6 Studio's title, with the project's name after it once one is open ('D6 Studio - Project1':
    a package loaded later, rebuilt or installed, sees that) }
  if not KitInD7Studio then Exit;

  Bar := (BorlandIDEServices as INTAServices).ToolBar[sStandardToolBar];
  if Bar = nil then Exit;
  for I := -1 to High(Actions) do
  begin
    B := TToolButton.Create(Self);
    if I < 0 then
    begin
      B.Style := tbsSeparator;
      B.Width := 8;
    end;
    KitAddAtEnd(Bar, B);
    if I >= 0 then
    begin
      if Actions[I].Hint = '' then Actions[I].Hint := StripHotkey(Actions[I].Caption);
      B.Action := Actions[I];
    end;
  end;
end;

initialization

finalization
  { the windows of the class are gone with the package's forms }
  if MsftEdit <> 0 then FreeLibrary(MsftEdit);
  FreeAndNil(CodeFontWatch);
  {$IFDEF UNICODE}
  if (ThemeNotifier >= 0) and (BorlandIDEServices <> nil) and
    Supports(BorlandIDEServices, IOTAIDEThemingServices) then
    (BorlandIDEServices as IOTAIDEThemingServices).RemoveNotifier(ThemeNotifier);
  FreeAndNil(ThemedForms);
  {$ENDIF}

{$ENDIF}
