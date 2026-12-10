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
  The unit (interface: uses Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms,
  StdCtrls, ComCtrls, ImgList, CommCtrl, Menus, ActnList; implementation: uses ExtCtrls,
  TypInfo, Themes, ToolsAPI and the expert's text unit of KitText.inc) includes this file in its interface with
  KIT_INTERFACE defined and again in its implementation. }

{$IFDEF KIT_INTERFACE}

const
  { a TPanel's Tag in a .dfm: the panel lies on an edit's ground (clWindow), and RAD Studio's theme gives it and the
    tool bars on it the edit's colour, not the style's panel colour (KitThemeForm) }
  KitEditGround = $4B4547;

type
  TKitWindowHook = class(TComponent)
  private
    FControl: TWinControl;
    FOldProc: TWndMethod;
    procedure HookMessage(var Message: TMessage);
  protected
    procedure Hook(var Message: TMessage); virtual;
    procedure CallOld(var Message: TMessage);
  public
    constructor Create(AControl: TWinControl); reintroduce;
    destructor Destroy; override;
    property Control: TWinControl read FControl;
  end;

  { a view's own status line, drawn exactly as D6 Studio's view status line (its UIDrawViewStatus): the face colour, a
    flat 1 px line at its left, right and bottom in D6 Studio (the view's frame round it; other IDEs' views have no
    frame), as high as the font's text and 6 px, the
    text 4 px in from its sides in the line's font, shortened in its middle where it is too long - in the IDE's colours
    whatever colours the window is painted in (KitSchemeOf), in every IDE. In D6 Studio the dock's own strip, which shows
    text alone, stays empty for the view (KitViewStatus). At its right, links that run actions (AddLink): each its
    action's caption in the line's text colour, grey while the action is disabled, a grey dot (KitDot) between two; under the pointer
    underlined and the hand, no hint; a click runs the action; a hidden action left out. The actions are updated
    as the VCL updates a control's (InitiateAction, when the application is idle). Made in code (alBottom) }
  TKitStatusLine = class(TCustomControl)
  private
    FText: string;
    FTextHint: string;
    FActions: TList;
    FShown: string;             // what the links were measured for: each action's caption, state and visibility
    FHot: Integer;              // the link under the pointer, -1 none
    FLowerCaseLinks: Boolean;
    FTextHeight: Integer;       // the font's cell (Fit)
    FCapTop, FCapHeight: Integer; // its ink above the baseline (KitCapMetrics; Fit)
    function TextTop: Integer;
    function LinkWidth(I: Integer): Integer;
    function LinkBounds(I: Integer; out R: TRect): Boolean;
    function LinksLeft: Integer;
    function LinkAt(X: Integer): Integer;
    procedure SetHot(I: Integer);
    procedure SetTextHint(const Value: string);
    procedure SetLowerCaseLinks(Value: Boolean);
    function LinkCaption(A: TCustomAction): string;
    procedure PaintBuffer(DC: HDC; const R: TRect);
    procedure WMEraseBkgnd(var Message: TWMEraseBkgnd); message WM_ERASEBKGND;
    procedure BaseWndProc(var Message: TMessage);
    procedure WMSetCursor(var Message: TWMSetCursor); message WM_SETCURSOR;
    procedure CMMouseLeave(var Message: TMessage); message CM_MOUSELEAVE;
    procedure CMFontChanged(var Message: TMessage); message CM_FONTCHANGED;
  protected
    procedure Paint; override;
    procedure WndProc(var Message: TMessage); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure InitiateAction; override;
    { as high as the font's text and 6 px - a pixel more where the text's capitals would lie a pixel nearer one line
      than the other (again when the font changes) }
    procedure Fit;
    { S as the line's text, the dock's strip emptied }
    procedure Show(const S: string);
    { Action's link at the line's right, after those before it }
    procedure AddLink(Action: TCustomAction);
    { Action's link (client coordinates); False while it is not shown }
    function LinkRect(Action: TBasicAction; out R: TRect): Boolean;
    { Menu dropped under Action's link (a link's action that offers choices); the line its PopupComponent }
    procedure DropMenu(Menu: TPopupMenu; Action: TBasicAction);
    property Text: string read FText write Show;
    { the hint over the text (not over a link) }
    property TextHint: string read FTextHint write SetTextHint;
    { the links' captions shown in lower case (ASCII letters; the actions keep theirs) }
    property LowerCaseLinks: Boolean read FLowerCaseLinks write SetLowerCaseLinks;
  end;

  { a control's painting into a buffer's DC (KitBufferedPaint): R its client rectangle }
  TKitPaintProc = procedure(DC: HDC; const R: TRect) of object;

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
{ the brightness (0..255) of the colour R G B }
function KitLuminance(R, G, B: Integer): Integer;
{ RAD Studio's theme gives the views a dark ground (its icons in IntelliJ's dark variants); False in an IDE without themes;
  while the kit paints in a scheme (below), the scheme's }
function KitDarkTheme: Boolean;

type
  { colours an expert paints a window of its own in instead of the IDE's (the AI harness's schemes). The expert makes
    and keeps them and names the one a control lies in (KitSchemeOfProc); while the kit paints a control in one
    (KitEnterScheme, KitSchemeMessage: its window hooks, KitSplitGap, the expert's own controls), KitColor maps the
    system colours through it, KitDarkTheme is its Dark, KitDiffColors its diff's colours, KitViewCodeFont its code font }
  TKitScheme = class
  public
    { C mapped: True when C is a system colour the scheme has, Mapped its colour }
    function MapColor(C: TColor; out Mapped: TColor): Boolean; virtual; abstract;
    { a dark ground: the icons' dark variants (KitDarkTheme) }
    function Dark: Boolean; virtual; abstract;
    { the ground of a diff's line of the kind (KitDiffRemoved, KitDiffAdded) and its mark's colour; False: the kit's }
    function DiffColors(Kind: Integer; out Ground, MarkColor: TColor): Boolean; virtual; abstract;
    { the code font of what lies in it: Name and Size changed where it has one of its own }
    procedure CodeFont(var Name: string; var Size: Integer); virtual; abstract;
    { the colour the scheme gave Control's own Color (a tool bar's ground: RAD Studio's IDE themes a form again as it
      starts, which sets a tool bar's Color to its style's); False when it gave it none }
    function ControlColor(Control: TControl; out Color: TColor): Boolean; virtual; abstract;
  end;

var
  { the scheme Control is painted in: set by an expert while it paints windows in schemes, nil otherwise - no control
    has one then, and the kit's painting asks no more }
  KitSchemeOfProc: function(Control: TControl): TKitScheme = nil;
  { Form took RAD Studio's theme again (KitThemeForm): an expert's schemes over controls of Form given again over it }
  KitThemeAppliedProc: procedure(Form: TCustomForm) = nil;

{ the scheme Control is painted in (KitSchemeOfProc); nil - the IDE's colours - where there is none }
function KitSchemeOf(Control: TControl): TKitScheme;
{ the code font Control shows: its scheme's (TKitScheme.CodeFont), else the code editor's (KitCodeFont) - what the
  kit's controls in the code font take when they are made and at D6 Studio's notice (KitSendEditorOptions) }
procedure KitViewCodeFont(Control: TControl; out Name: string; out Size: Integer);
{ the scheme of Control (nil: none) the one the kit paints in, until KitLeaveScheme is given the result back }
function KitEnterScheme(Control: TControl): TKitScheme;
procedure KitLeaveScheme(Saved: TKitScheme);
{ the scheme the kit paints in now (KitEnterScheme); nil: the IDE's colours }
function KitPaintScheme: TKitScheme;
{ Proc given Message - in the scheme of Control while the message paints it (WM_PAINT, WM_NCPAINT, WM_ERASEBKGND,
  WM_PRINTCLIENT, WM_NCACTIVATE, CM_COLORCHANGED, a custom draw's CN_NOTIFY); the other messages - clicks, commands
  that may open a dialog - outside it }
procedure KitSchemeMessage(Control: TControl; var Message: TMessage; Proc: TWndMethod);
{ C's window hook of the class HookClass (owned by C); nil when it has none }
function KitFindHook(C: TWinControl; HookClass: TClass): TKitWindowHook;
{ Paint draws R (a control's client rectangle) into a bitmap's DC, then the bitmap goes onto DC at once: a paint
  without flicker (with WM_ERASEBKGND answered, nothing erased first). The kit's controls that paint themselves use it }
procedure KitBufferedPaint(DC: HDC; const R: TRect; Paint: TKitPaintProc);
{ a view's status line (TKitStatusLine) at the foot of Form, under its other bottom-aligned controls, owned by it }
function KitNewStatusLine(Form: TWinControl): TKitStatusLine;
{ text in the colour of an error, the theme's }
function KitErrorColor: TColor;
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
  sections - (KitFlatFrame) and the gaps between the sections (KitSplitGap). The whole frame in D6 Studio only: in
  other IDEs, whose dock frames the view itself, Body has no border and two lines are left - the row's bottom under
  the tool bar and the top of the status line (KitNewStatusLine) }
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
{ S's size in Font as DrawText lays it out on one line with Flags, on the screen's DC (a control may have no window
  yet); KitTextHeight the font's line height }
function KitTextExtent(Font: TFont; const S: string; Flags: UINT): TSize;
function KitTextHeight(Font: TFont): Integer;
{ the ink above the baseline of the font selected into DC - the higher of a capital's and an ascender's, from the hinted
  outlines of H and h; without outlines, the ascent below the internal leading: CapTop its top below the cell's top,
  CapHeight from there down to the baseline. Text centred by it looks centred: the internal leading holds no ink, and
  the descent holds ink only for a few letters }
procedure KitCapMetrics(DC: HDC; out CapTop, CapHeight: Integer);
{ the top of a line's cell whose ink above the baseline (KitCapMetrics' CapTop, CapHeight) lies in the middle of Top ..
  Bottom }
function KitCapsTextTop(Top, Bottom, CapTop, CapHeight: Integer): Integer;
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
{ the notice sent to Wnd and every window in it (a window whose code font changed: its controls take it again) }
procedure KitSendEditorOptions(Wnd: HWND);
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
  IDE, comctl32 5). Scope: the control the images are shown on - made in its scheme (KitSchemeOf: its dark variants,
  its face), again when RAD Studio's theme changes; nil: the IDE's colours. Opacity: percent of each pixel's. False
  when there is no such resource or it lacks a cell }
function KitBitmapImages(Images: TCustomImageList; const ResName: string; const Cells: array of Integer;
  Grey: Boolean; Scope: TControl = nil; Opacity: Integer = 100): Boolean;
{ the commands' images from the bitmap resource ResName: the actions' ImageIndex in the .dfm index
  Cells (Images and DisabledImages are filled); without the resource, Bars show captions. BarImages and
  BarDisabledImages (both or neither): the own images of the bars that lie in a scheme (KitSchemeOf), made in it - the
  other bars, the actions and Menus keep Images, in the IDE's colours }
procedure KitBitmapIcons(Actions: TCustomActionList; const Bars: array of TToolBar;
  const Menus: array of TMenu; const ResName: string; const Cells: array of Integer;
  Images, DisabledImages: TCustomImageList; BarImages: TCustomImageList = nil;
  BarDisabledImages: TCustomImageList = nil);
{ the cell Cell of the expert's bitmap resource ResName (as KitBitmapImages reads it) added to the
  IDE's image list, which its main menu, tool bars and action list show: its index there for an
  action's ImageIndex, -1 without the list, the resource or the cell. Through
  INTAServices.AddMasked under Ident, so that the expert loaded again gets the index it had (an
  image list keeps what was added to it). Where comctl32 6 blends alpha (D6 Studio) a 32-bit bitmap
  with the image's straight alpha, which D6 Studio's list keeps; else (Delphi 6's IDE) its colours
  blended onto clBtnFace, the pixels the image hardly covers clFuchsia, the mask colour. RAD Studio 11
  and later: INTAServices.AddImage under Ident, a 32-bit bitmap with straight alpha - an image AddMasked
  gave its image collection while the packages load came out blank there }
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
{ Menu at Control's client point X, Y (Control its PopupComponent) }
procedure KitPopupAt(Menu: TPopupMenu; Control: TControl; X, Y: Integer);
{ Menu below its tool button Button (its PopupComponent), as a drop-down button's arrow shows it }
procedure KitDropMenu(Menu: TPopupMenu; Button: TToolButton);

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

var
  { the scheme the kit paints in now (KitEnterScheme); nil: the IDE's colours }
  SchemeNow: TKitScheme;

{ ---------------------------------------------------------------- RAD Studio's theme }

{$IFDEF UNICODE}
type
  { an image list made from a bitmap resource (KitBitmapImages), made again when the theme changes - in the scheme of
    Scope (nil: none) }
  TKitIconSet = class
  public
    Images: TCustomImageList;
    ResName: string;
    Cells: array of Integer;
    Grey: Boolean;
    Scope: TControl;
    Opacity: Integer;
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
      if (TKitIconSet(IconSets[I]).Images = AComponent) or (TKitIconSet(IconSets[I]).Scope = AComponent) then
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
{ Images to be made again from ResName's Cells when the theme changes, in Scope's scheme }
procedure RememberIconSet(Images: TCustomImageList; const ResName: string; const Cells: array of Integer;
  Grey: Boolean; Scope: TControl; Opacity: Integer);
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
  S.Scope := Scope;
  S.Opacity := Opacity;
  if Scope <> nil then Scope.FreeNotification(KitThemedForms);
end;
{$ENDIF}

function KitSchemeOf(Control: TControl): TKitScheme;
begin
  if Assigned(KitSchemeOfProc) then Result := KitSchemeOfProc(Control) else Result := nil;
end;

procedure KitViewCodeFont(Control: TControl; out Name: string; out Size: Integer);
var
  S: TKitScheme;
begin
  KitCodeFont(Name, Size);
  S := KitSchemeOf(Control);
  if S <> nil then S.CodeFont(Name, Size);
end;

function KitEnterScheme(Control: TControl): TKitScheme;
begin
  Result := SchemeNow;
  SchemeNow := KitSchemeOf(Control);
end;

procedure KitLeaveScheme(Saved: TKitScheme);
begin
  SchemeNow := Saved;
end;

function KitPaintScheme: TKitScheme;
begin
  Result := SchemeNow;
end;

{ Message paints its window (KitSchemeMessage) }
function PaintMessage(const Message: TMessage): Boolean;
begin
  case Message.Msg of
    WM_PAINT, WM_NCPAINT, WM_ERASEBKGND, WM_PRINTCLIENT, WM_NCACTIVATE, CM_COLORCHANGED: Result := True;
    CN_NOTIFY: Result := TWMNotify(Message).NMHdr^.code = NM_CUSTOMDRAW;
  else
    Result := False;
  end;
end;

procedure KitBufferedPaint(DC: HDC; const R: TRect; Paint: TKitPaintProc);
var
  MemDC: HDC;
  Bmp: HBITMAP;
  Old: HGDIOBJ;
begin
  if (R.Right <= R.Left) or (R.Bottom <= R.Top) then Exit;
  MemDC := CreateCompatibleDC(DC);
  Bmp := CreateCompatibleBitmap(DC, R.Right, R.Bottom);
  Old := SelectObject(MemDC, Bmp);
  try
    Paint(MemDC, R);
    BitBlt(DC, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, MemDC, R.Left, R.Top, SRCCOPY);
  finally
    SelectObject(MemDC, Old);
    DeleteObject(Bmp);
    DeleteDC(MemDC);
  end;
end;

procedure KitSchemeMessage(Control: TControl; var Message: TMessage; Proc: TWndMethod);
var
  Saved: TKitScheme;
begin
  if not Assigned(KitSchemeOfProc) or not PaintMessage(Message) then
  begin
    Proc(Message);
    Exit;
  end;
  Saved := KitEnterScheme(Control);
  try
    Proc(Message);
  finally
    KitLeaveScheme(Saved);
  end;
end;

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
  if (SchemeNow <> nil) and SchemeNow.MapColor(C, Result) then Exit;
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
  if SchemeNow <> nil then
  begin
    Result := SchemeNow.Dark;
    Exit;
  end;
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
  { the controls in a scheme take its colours again over what the theme gave them }
  if Assigned(KitThemeAppliedProc) then KitThemeAppliedProc(Form);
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
  { the forms first: a scheme that follows the IDE's theme chooses again, and the icons shown in it take its choice }
  for I := 0 to ThemedForms.Forms.Count - 1 do ApplyKitTheme(TS, TCustomForm(ThemedForms.Forms[I]));
  for I := 0 to ThemedForms.IconSets.Count - 1 do
    with TKitIconSet(ThemedForms.IconSets[I]) do KitBitmapImages(Images, ResName, Cells, Grey, Scope, Opacity);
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

function KitBlend(A, B: TColor; Percent: Integer): TColor;
var
  CA, CB: COLORREF;
begin
  CA := KitRGB(A);
  CB := KitRGB(B);
  Result := RGB((GetRValue(CA) * Percent + GetRValue(CB) * (100 - Percent)) div 100,
    (GetGValue(CA) * Percent + GetGValue(CB) * (100 - Percent)) div 100,
    (GetBValue(CA) * Percent + GetBValue(CB) * (100 - Percent)) div 100);
end;

function KitAccent: TColor;
begin
  if SchemeNow <> nil then Result := KitInk(KitColor(clHotLight))
  else Result := KitInk(KitBlend(clHighlight, clWindowText, 80));
end;

function KitErrorColor: TColor;
begin
  Result := KitBlend(clRed, clWindowText, 75);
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
  FControl.WindowProc := HookMessage;
end;

{ the hook's handling, in the control's scheme while the message paints it }
procedure TKitWindowHook.HookMessage(var Message: TMessage);
begin
  KitSchemeMessage(FControl, Message, Hook);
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

function KitFindHook(C: TWinControl; HookClass: TClass): TKitWindowHook;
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

{ what a flat bar paints under its buttons: in a scheme the colour the scheme gives it - RAD Studio's IDE themes a form
  again as it starts, which sets a tool bar's Color to its style's -; else its Color, on a panel of KitEditGround the
  edit's colour of RAD Studio's theme as it is now }
function BarGround(Bar: TToolBar): TColor;
var
  S: TKitScheme;
begin
  S := KitSchemeOf(Bar);
  if (S <> nil) and S.ControlColor(Bar, Result) then Exit;
  Result := Bar.Color;
  {$IFDEF UNICODE}
  if OnEditGround(Bar) and (SchemeNow = nil) then Result := EditGroundColor;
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
  if KitFindHook(Bar, TToolBarLook) = nil then TToolBarLook.Create(Bar);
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

{ the frame is the view's, round whatever lies in it: in the IDE's colours, as the frame of the bar's row it continues
  (KitFrameBar), also round a control in a scheme (KitSchemeOf) }
procedure TFrameLook.Hook(var Message: TMessage);
var
  Saved: TKitScheme;
begin
  CallOld(Message);
  if Message.Msg <> WM_NCPAINT then Exit;
  Saved := KitEnterScheme(nil);
  try
    KitPaintFrame(Control.Handle);
  finally
    KitLeaveScheme(Saved);
  end;
end;

procedure KitFlatFrame(Control: TWinControl);
begin
  if KitFindHook(Control, TFrameLook) = nil then TFrameLook.Create(Control);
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
  H := TListRange(KitFindHook(List, TListRange));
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
  if KitFindHook(Control, TEditFrameLook) = nil then TEditFrameLook.Create(Control);
  if Control.HandleAllocated then
    RedrawWindow(Control.Handle, nil, 0, RDW_INVALIDATE or RDW_FRAME);
end;

{ ---------------------------------------------------------------- a tool bar's row inside the frame }

const
  BarSpace = 2;           // above and beside what the row holds, inside the frame's lines

{ the line under the bar as the row's own bottom: outside D6 Studio, where the control under the row has no frame (1);
  in D6 Studio that control's frame is the line (0) }
function BarBottomLine: Integer;
begin
  if KitInD7Studio then Result := 0 else Result := 1;
end;

type
  TBarFrameLook = class(TKitWindowHook)
  protected
    procedure Hook(var Message: TMessage); override;
  end;

{ the frame's top and sides over the row's window and the space inside them in its colour; the bottom is open, the
  frame of the control under the row continues it. Outside D6 Studio the IDE's dock frames the view: the top and the
  sides in the row's colour, and the line under the bar is the row's own bottom (BarBottomLine) }
procedure PaintBarFrame(C: TWinControl);
var
  DC: HDC;
  R: TRect;
  Line: TColor;
  Bottom: Integer;
begin
  if not C.HandleAllocated then Exit;
  GetWindowRect(C.Handle, R);
  OffsetRect(R, -R.Left, -R.Top);
  Bottom := R.Bottom - BarBottomLine;
  DC := GetWindowDC(C.Handle);
  try
    ExcludeClipRect(DC, R.Left + 1 + BarSpace, R.Top + 1 + BarSpace, R.Right - 1 - BarSpace, Bottom);
    if KitInD7Studio then Line := clBtnShadow else Line := TControlAccess(C).Color;
    KitFillRect(DC, Rect(R.Left, R.Top, R.Right, R.Top + 1), Line);
    KitFillRect(DC, Rect(R.Left, R.Top + 1, R.Left + 1, Bottom), Line);
    KitFillRect(DC, Rect(R.Right - 1, R.Top + 1, R.Right, Bottom), Line);
    KitFillRect(DC, Rect(R.Left + 1, R.Top + 1, R.Right - 1, Bottom), TControlAccess(C).Color);
    if Bottom < R.Bottom then KitFillRect(DC, Rect(R.Left, Bottom, R.Right, R.Bottom), clBtnShadow);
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
          Dec(Bottom, BarBottomLine);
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
  if KitFindHook(Row, TBarFrameLook) <> nil then Exit;
  Bar.Top := 0;
  TBarFrameLook.Create(Row);
  KitFrameChanged(Row);
  Row.Height := Bar.Height + 2 + 1 + BarSpace + BarBottomLine;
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
  Saved: TKitScheme;
begin
  C := TGraphicControl(Sender);
  DC := TGraphicControlAccess(C).Canvas.Handle;
  R := C.ClientRect;
  Saved := KitEnterScheme(C);
  try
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
  finally
    KitLeaveScheme(Saved);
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
  { outside D6 Studio the IDE's dock frames the view: Body without its border; the bar's row and the status line draw
    the line under the bar and the line over the status line }
  if KitInD7Studio then KitFlatFrame(Body)
  else if IsPublishedProp(Body, 'BorderStyle') then SetOrdProp(Body, 'BorderStyle', Ord(bsNone));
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
  Root: TKitScheme;
  Given: TColor;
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
      Root := KitSchemeOf(Bar);
      { a bar in a scheme: in the colour the scheme gave it; a bar on a panel of KitEditGround: in the edit's colour }
      if (Root <> nil) and Root.ControlColor(Bar, Given) then
        Want := ColorToRGB(Given)
      else if OnEditGround(Bar) then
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

function KitTextExtent(Font: TFont; const S: string; Flags: UINT): TSize;
var
  DC: HDC;
  Old: HGDIOBJ;
  R: TRect;
begin
  DC := GetDC(0);
  Old := SelectObject(DC, Font.Handle);
  try
    R := Rect(0, 0, 0, 0);
    DrawText(DC, PChar(S), Length(S), R, DT_CALCRECT or DT_SINGLELINE or Flags);
    Result.cx := R.Right - R.Left;
    Result.cy := R.Bottom - R.Top;
  finally
    SelectObject(DC, Old);
    ReleaseDC(0, DC);
  end;
end;

function KitTextHeight(Font: TFont): Integer;
begin
  Result := KitTextExtent(Font, 'Ag', 0).cy;
end;

procedure KitCapMetrics(DC: HDC; out CapTop, CapHeight: Integer);
var
  TM: TTextMetric;
  GM: TGlyphMetrics;
  Mat: TMat2;
begin
  GetTextMetrics(DC, TM);
  FillChar(Mat, SizeOf(Mat), 0);
  Mat.eM11.value := 1;
  Mat.eM22.value := 1;
  CapTop := TM.tmInternalLeading;
  if GetGlyphOutlineW(DC, Ord('H'), GGO_METRICS, GM, 0, nil, Mat) <> GDI_ERROR then
    CapTop := TM.tmAscent - GM.gmptGlyphOrigin.Y;
  if (GetGlyphOutlineW(DC, Ord('h'), GGO_METRICS, GM, 0, nil, Mat) <> GDI_ERROR) and
    (TM.tmAscent - GM.gmptGlyphOrigin.Y < CapTop) then
    CapTop := TM.tmAscent - GM.gmptGlyphOrigin.Y;
  if (CapTop < 0) or (CapTop >= TM.tmAscent) then CapTop := TM.tmInternalLeading;
  CapHeight := TM.tmAscent - CapTop;
end;

function KitCapsTextTop(Top, Bottom, CapTop, CapHeight: Integer): Integer;
begin
  Result := Top + (Bottom - Top - CapHeight) div 2 - CapTop;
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
  KitSendEditorOptions(Wnd);
  Result := True;
end;

procedure KitSendEditorOptions(Wnd: HWND);
begin
  SendMessage(Wnd, KitEditorOptionsMessage, 0, 0);
  EnumChildWindows(Wnd, @NotifyChildWindow, 0);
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
  for I := 0 to FControls.Count - 1 do
  begin
    KitViewCodeFont(TControl(FControls[I]), Name, Size);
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
    { the controls' font heights of the design, before ScaleBy changes them }
    for I := 0 to Form.ComponentCount - 1 do
    begin
      C := Form.Components[I];
      if C is TControl then Heights.Add(Pointer(TControlAccess(C).Font.Height)) else Heights.Add(nil);
    end;
    H := KitTextHeight(Ide);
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
        KitViewCodeFont(TControl(C), CodeName, CodeSize);
        F.Name := CodeName;
        F.Size := CodeSize;
        Follow := TCodeFontFollow(KitFindHook(Form, TCodeFontFollow));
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
  (Mapped), greyed for a disabled image (Grey; Dark: on a dark ground), at Opacity percent of its alpha }
function CellPixel(P, Ground: Cardinal; Mapped, Grey, Dark, Alpha: Boolean; Opacity: Integer): Cardinal;
var
  Cover: Cardinal;
begin
  Cover := P shr 24;
  if Mapped then P := DarkIconPixel(P);
  if Grey then P := GreyPixel(P, Dark);
  if Opacity < 100 then P := P and $00FFFFFF or (Cardinal((P shr 24) * Cardinal(Opacity) div 100) shl 24);
  Result := ListPixel(P shr 24, Cover, (P shr 16) and $FF, (P shr 8) and $FF, P and $FF, Ground, Alpha);
end;

function KitBitmapImages(Images: TCustomImageList; const ResName: string; const Cells: array of Integer;
  Grey: Boolean; Scope: TControl; Opacity: Integer): Boolean;
var
  Pixels: TKitCellPixels;
  N, I, J: Integer;
  Alpha: Boolean;
  List: HIMAGELIST;
  Bmp: HBITMAP;
  Bits: PCardinal;
  Ground: Cardinal;
  Dark, Mapped: Boolean;
  Saved: TKitScheme;
begin
  Saved := KitEnterScheme(Scope);
  try
    Dark := KitDarkTheme;
    Ground := KitRGB(clBtnFace);
  finally
    KitLeaveScheme(Saved);
  end;
  N := ThemeCells(ResName, Dark, Pixels, Mapped);
  Result := N > 0;
  for I := 0 to High(Cells) do
    if (Cells[I] < 0) or (Cells[I] >= N) then Result := False;
  if not Result then Exit;
  Alpha := ListAlpha;
  {$IFDEF UNICODE}
  RememberIconSet(Images, ResName, Cells, Grey, Scope, Opacity);
  {$ENDIF}
  List := NewIconList(Length(Cells), Alpha);
  for I := 0 to High(Cells) do
  begin
    Bmp := KitNewDib(16, 16, Bits);
    for J := 0 to 255 do
    begin
      Bits^ := CellPixel(Pixels[Cells[I] * 256 + J], Ground, Mapped, Grey, Dark, Alpha, Opacity);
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
    {$IFDEF UNICODE}{$IF Declared(INTAServices280)}
    { RAD Studio 11 and later keep the IDE's images in an image collection behind a TVirtualImageList: an image
      AddMasked gives it while the packages load comes out blank or another image's, AddImage keeps it (straight
      alpha, the transparent pixels at alpha 0) }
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
          if P shr 24 = 0 then Row^ := 0
          else Row^ := CellPixel(P, 0, Mapped, False, False, True, 100);
          Inc(Row);
        end;
      end;
      Bmp.AlphaFormat := afDefined;
      Result := S.AddImage(Ident, [Bmp]);
    finally
      Bmp.Free;
    end;
    Exit;
    {$IFEND}{$ENDIF}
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
          else Row^ := CellPixel(P, Ground, Mapped, False, False, Alpha, 100);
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
  H := TCueHook(KitFindHook(Edit, TCueHook));
  if H = nil then H := TCueHook.Create(Edit);
  H.FCue := Cue;
  H.FEmpty := Edit.GetTextLen = 0;
  Edit.Invalidate;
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
  if KitFindHook(Form, TEscapeCancel) = nil then TEscapeCancel.Create(Form);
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
  Images, DisabledImages: TCustomImageList; BarImages: TCustomImageList;
  BarDisabledImages: TCustomImageList);
var
  I: Integer;
  Scope: TToolBar;
begin
  if KitBitmapImages(Images, ResName, Cells, False) then
  begin
    KitBitmapImages(DisabledImages, ResName, Cells, True);
    SetCommandImages(Actions, Bars, Menus, Images, DisabledImages);
    { the bars that lie in a scheme get their own, made in it (the first such bar's); an action shows the bar's image of
      its ImageIndex }
    Scope := nil;
    for I := High(Bars) downto 0 do
      if KitSchemeOf(Bars[I]) <> nil then Scope := Bars[I];
    if (BarImages <> nil) and (BarDisabledImages <> nil) and (Scope <> nil) then
    begin
      KitBitmapImages(BarImages, ResName, Cells, False, Scope);
      KitBitmapImages(BarDisabledImages, ResName, Cells, True, Scope);
      for I := 0 to High(Bars) do
        if KitSchemeOf(Bars[I]) <> nil then
        begin
          Bars[I].Images := BarImages;
          Bars[I].DisabledImages := BarDisabledImages;
        end;
    end;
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

{ ---------------------------------------------------------------- TKitStatusLine }

const
  StatusInset = 4;            // the text and the links from the line's sides (inside its lines)

constructor TKitStatusLine.Create(AOwner: TComponent);
begin
  inherited;
  { csActionClient: the VCL's idle update calls InitiateAction only for a control so marked (TCustomForm.UpdateActions),
    which updates the links' actions - their captions follow the mode and the effort chosen }
  ControlStyle := ControlStyle + [csOpaque, csActionClient] - [csSetCaption];
  FActions := TList.Create;
  FHot := -1;
  ParentFont := True;
  ShowHint := True;
  Fit;
end;

destructor TKitStatusLine.Destroy;
begin
  FActions.Free;
  inherited;
end;

{ painted in the IDE's colours, outside any scheme: D6 Studio's line }
procedure TKitStatusLine.WndProc(var Message: TMessage);
var
  Saved: TKitScheme;
begin
  Saved := KitEnterScheme(nil);
  try
    BaseWndProc(Message);
  finally
    KitLeaveScheme(Saved);
  end;
end;

procedure TKitStatusLine.BaseWndProc(var Message: TMessage);
begin
  inherited WndProc(Message);
end;

procedure TKitStatusLine.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (FActions <> nil) and (FActions.IndexOf(AComponent) >= 0) then
  begin
    FActions.Remove(AComponent);
    FHot := -1;
    FShown := '';
  end;
end;

procedure TKitStatusLine.Fit;
var
  DC: HDC;
  Old: HGDIOBJ;
  Inner: Integer;
begin
  FTextHeight := KitTextHeight(Font);
  DC := GetDC(0);
  Old := SelectObject(DC, Font.Handle);
  try
    KitCapMetrics(DC, FCapTop, FCapHeight);
  finally
    SelectObject(DC, Old);
    ReleaseDC(0, DC);
  end;
  { the room between the line's own line and the other side: the text and 5 px, even round the capitals }
  Inner := FTextHeight + 5;
  if Odd(Inner - FCapHeight) then Inc(Inner);
  if Height <> Inner + 1 then Height := Inner + 1;
end;

{ the top of the text's cell, its capitals in the middle of the room the line's frame line leaves: in D6 Studio the
  line at its bottom, elsewhere the line at its top }
function TKitStatusLine.TextTop: Integer;
begin
  if KitInD7Studio then Result := KitCapsTextTop(0, ClientHeight - 1, FCapTop, FCapHeight)
  else Result := KitCapsTextTop(1, ClientHeight, FCapTop, FCapHeight);
end;

{ an action's caption as its link shows it }
function TKitStatusLine.LinkCaption(A: TCustomAction): string;
begin
  if FLowerCaseLinks then Result := LowerCase(A.Caption) else Result := A.Caption;
end;

procedure TKitStatusLine.SetLowerCaseLinks(Value: Boolean);
begin
  if Value = FLowerCaseLinks then Exit;
  FLowerCaseLinks := Value;
  Invalidate;
end;

procedure TKitStatusLine.SetTextHint(const Value: string);
begin
  FTextHint := Value;
  if FHot < 0 then Hint := Value;
end;

procedure TKitStatusLine.Show(const S: string);
var
  F: TCustomForm;
begin
  FText := S;
  { the links' states and captions may have changed with the text (a turn begun or ended): their actions updated now,
    not only at the VCL's next idle update of the form, and the line painted again }
  InitiateAction;
  Invalidate;
  F := GetParentForm(Self);
  if F <> nil then KitViewStatus(F, '');
end;

procedure TKitStatusLine.AddLink(Action: TCustomAction);
begin
  FActions.Add(Action);
  Action.FreeNotification(Self);
  FShown := '';
  InitiateAction;
  Invalidate;
end;

{ the actions as the VCL updates a control's: their captions, states and visibility; painted again when one of them
  changed }
procedure TKitStatusLine.InitiateAction;
var
  I: Integer;
  A: TCustomAction;
  S: string;
begin
  inherited;
  S := '';
  for I := 0 to FActions.Count - 1 do
  begin
    A := TCustomAction(FActions[I]);
    A.Update;
    S := S + A.Caption + #1 + IntToStr(Ord(A.Enabled)) + IntToStr(Ord(A.Visible)) + #2;
  end;
  if S = FShown then Exit;
  FShown := S;
  Invalidate;
end;

{ link I's width as its caption is now (a caption set in code changes without the action's update); 0 while hidden }
function TKitStatusLine.LinkWidth(I: Integer): Integer;
var
  A: TCustomAction;
begin
  A := TCustomAction(FActions[I]);
  if A.Visible then Result := KitTextExtent(Font, LinkCaption(A), 0).cx else Result := 0;
end;

{ link I's place (client coordinates), the links ending StatusInset from the right line with KitDot between two;
  False while it is hidden }
function TKitStatusLine.LinkBounds(I: Integer; out R: TRect): Boolean;
var
  J, X, Sep, W: Integer;
  Placed: Boolean;            // a shown link lies right of X: a separator before the next
begin
  Result := False;
  if (I < 0) or (I >= FActions.Count) or (LinkWidth(I) = 0) then Exit;
  Sep := KitTextExtent(Font, KitDot, DT_NOPREFIX).cx;
  X := ClientWidth - 1 - StatusInset;
  Placed := False;
  for J := FActions.Count - 1 downto I do
  begin
    W := LinkWidth(J);
    if W = 0 then Continue;
    if Placed then Dec(X, Sep);
    Dec(X, W);
    Placed := True;
  end;
  R := Rect(X, 0, X + LinkWidth(I), ClientHeight - 1);
  Result := True;
end;

function TKitStatusLine.LinkRect(Action: TBasicAction; out R: TRect): Boolean;
begin
  Result := LinkBounds(FActions.IndexOf(Action), R);
end;

{ where the links begin: the first shown one's left edge; the line's right edge (inside) without links }
function TKitStatusLine.LinksLeft: Integer;
var
  I: Integer;
  R: TRect;
begin
  Result := ClientWidth - 1 - StatusInset;
  for I := 0 to FActions.Count - 1 do
    if LinkBounds(I, R) then
    begin
      Result := R.Left;
      Exit;
    end;
end;

function TKitStatusLine.LinkAt(X: Integer): Integer;
var
  R: TRect;
begin
  for Result := 0 to FActions.Count - 1 do
    if LinkBounds(Result, R) and (X >= R.Left) and (X < R.Right) then Exit;
  Result := -1;
end;

{ the link under the pointer: underlined, its action's hint the line's (the text's own elsewhere) }
procedure TKitStatusLine.SetHot(I: Integer);
begin
  if I = FHot then Exit;
  FHot := I;
  { a link shows no hint; the text its own }
  if I >= 0 then Hint := '' else Hint := FTextHint;
  Application.CancelHint;
  Invalidate;
end;

{ D6 Studio's view status line (UIDrawViewStatus), through a bitmap (KitBufferedPaint): the face, the lines at the left,
  right and bottom, the text 4 px in, shortened in its middle (DT_PATH_ELLIPSIS) up to the links; the links at the right }
procedure TKitStatusLine.Paint;
begin
  KitBufferedPaint(Canvas.Handle, ClientRect, PaintBuffer);
end;

procedure TKitStatusLine.WMEraseBkgnd(var Message: TWMEraseBkgnd);
begin
  Message.Result := 1;
end;

procedure TKitStatusLine.PaintBuffer(DC: HDC; const R: TRect);
var
  T, L: TRect;
  I: Integer;
  A: TCustomAction;
  First: Boolean;
  Under: TFont;
  Old: HGDIOBJ;

  { S across T in the line's font (underlined: Underline) and Color, selected into the DC itself - DrawText draws with
    what the DC has, not with what the canvas holds -, its capitals in the middle of the line (TextTop) }
  procedure Put(const S: string; Color: TColor; Underline: Boolean; Flags: UINT);
  begin
    if Underline then SelectObject(DC, Under.Handle) else SelectObject(DC, Font.Handle);
    SetTextColor(DC, KitRGB(Color));
    T.Top := TextTop;
    T.Bottom := T.Top + FTextHeight;
    DrawText(DC, PChar(S), Length(S), T, DT_SINGLELINE or Flags);
  end;

begin
  KitFillRect(DC, R, clBtnFace);
  { the view's frame round the line in D6 Studio (its top is the frame of the control above); elsewhere the IDE's dock
    frames the view, and the line has its top edge alone, the line between it and what lies above it }
  if KitInD7Studio then
  begin
    KitFillRect(DC, Rect(R.Left, R.Top, R.Left + 1, R.Bottom), clBtnShadow);
    KitFillRect(DC, Rect(R.Right - 1, R.Top, R.Right, R.Bottom), clBtnShadow);
    KitFillRect(DC, Rect(R.Left, R.Bottom - 1, R.Right, R.Bottom), clBtnShadow);
  end
  else
    KitFillRect(DC, Rect(R.Left, R.Top, R.Right, R.Top + 1), clBtnShadow);
  SetBkMode(DC, TRANSPARENT);
  Under := TFont.Create;
  Old := SelectObject(DC, Font.Handle);
  try
    Under.Assign(Font);
    Under.Style := Under.Style + [fsUnderline];
    T := Rect(R.Left + StatusInset, R.Top, LinksLeft - StatusInset, R.Bottom - 1);
    Put(FText, clBtnText, False, DT_LEFT or DT_NOPREFIX or DT_PATH_ELLIPSIS);
    First := True;
    for I := 0 to FActions.Count - 1 do
    begin
      if not LinkBounds(I, L) then Continue;
      A := TCustomAction(FActions[I]);
      { the separator in the gap before a link but the first }
      if not First then
      begin
        T := Rect(T.Right, L.Top, L.Left, L.Bottom);
        Put(KitDot, clGrayText, False, DT_NOPREFIX);
      end;
      First := False;
      T := L;
      { a link in the line's text colour, underlined under the pointer }
      if A.Enabled then Put(LinkCaption(A), clBtnText, I = FHot, 0)
      else Put(LinkCaption(A), clGrayText, False, 0);
    end;
  finally
    SelectObject(DC, Old);
    Under.Free;
  end;
end;

procedure TKitStatusLine.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  SetHot(LinkAt(X));
end;

procedure TKitStatusLine.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
  A: TCustomAction;
begin
  inherited;
  I := LinkAt(X);
  if (Button <> mbLeft) or (I < 0) then Exit;
  A := TCustomAction(FActions[I]);
  A.Update;
  if A.Enabled then A.Execute;
end;

{ the hand over a link that can run }
procedure TKitStatusLine.WMSetCursor(var Message: TWMSetCursor);
begin
  if (Message.HitTest = HTCLIENT) and (FHot >= 0) and TCustomAction(FActions[FHot]).Enabled then
  begin
    Windows.SetCursor(Screen.Cursors[crHandPoint]);
    Message.Result := 1;
  end
  else inherited;
end;

procedure TKitStatusLine.CMMouseLeave(var Message: TMessage);
begin
  inherited;
  SetHot(-1);
end;

procedure TKitStatusLine.CMFontChanged(var Message: TMessage);
begin
  inherited;
  Fit;
  Invalidate;
end;
function KitNewStatusLine(Form: TWinControl): TKitStatusLine;
begin
  Result := TKitStatusLine.Create(Form);
  { below the bottom-aligned controls there: the VCL lays them out by where they lie }
  Result.Top := Form.ClientHeight;
  Result.Align := alBottom;
  Result.Parent := Form;
end;

procedure TKitStatusLine.DropMenu(Menu: TPopupMenu; Action: TBasicAction);
var
  R: TRect;
begin
  if not LinkRect(Action, R) then Exit;
  KitPopupAt(Menu, Self, R.Left, R.Bottom);
  { the menu's loop takes the mouse, and the line gets no CM_MOUSELEAVE: the link is no longer hot once the menu has
    closed - a move over it makes it hot again }
  SetHot(-1);
end;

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
  { a scheme's grounds are strong (a terminal's diff): the marks in the text's colour on them }
  if (SchemeNow <> nil) and SchemeNow.DiffColors(Kind, Ground, MarkColor) then Exit;
  case Kind of
    KitDiffRemoved:
      begin
        Ground := KitBlend(clRed, clWindow, 12);
        MarkColor := KitErrorColor;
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

procedure KitPopupAt(Menu: TPopupMenu; Control: TControl; X, Y: Integer);
var
  P: TPoint;
begin
  P := Control.ClientToScreen(Point(X, Y));
  Menu.PopupComponent := Control;
  Menu.Popup(P.X, P.Y);
end;

procedure KitDropMenu(Menu: TPopupMenu; Button: TToolButton);
begin
  KitPopupAt(Menu, Button, 0, Button.Height);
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
  FreeAndNil(CodeFontWatch);
  {$IFDEF UNICODE}
  if (ThemeNotifier >= 0) and (BorlandIDEServices <> nil) and
    Supports(BorlandIDEServices, IOTAIDEThemingServices) then
    (BorlandIDEServices as IOTAIDEThemingServices).RemoveNotifier(ThemeNotifier);
  FreeAndNil(ThemedForms);
  {$ENDIF}

{$ENDIF}
