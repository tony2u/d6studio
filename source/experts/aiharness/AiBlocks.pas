{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiBlocks;

{ The AI harness's view of blocks of rich text that it fills as things happen (the chat's transcript, the agent's task
  list), painted by itself with GDI - standard VCL only, so that it works in Delphi 6's IDE, D6 Studio and RAD Studio's
  IDEs alike:
  - TAiLayout: paragraphs of runs - each run in one of the view's fonts (its own, the code editor's, sizes of them),
    a tone and a ground resolved in the theme's colours when it is painted, a link -, wrapped at words (or at any
    character: code), a list item's lines hung after its mark; laid out again only where it changed;
  - TAiViewBlock: a block of the view - a header and a body (TAiLayout each), buttons, children, in a style (plain, a
    card, a code box with a header band, an alert, a row that opens and closes with a glyph of its state), actions
    that show while the pointer is over it;
  - TAiBlockView: the blocks one under the other, scrolled (TAiScrollBar); text selected with the mouse across them and
    copied (Ctrl+C, Ctrl+A); links clicked; the view follows the end while it is there, and a TAiNewTextBox says so when
    text came below the reader's place; a strip at its foot while work goes on (a spinner, what goes on, the time).
  Every text is in the code editor's font (KitCodeFont, again at D6 Studio's notice KitEditorOptionsMessage), the view's own
  giving only its DPI; the colours are the theme's when painted (KitColor, KitBlend, KitDiffColors) - or the scheme's of
  the window it lies in (AiSetScheme) -, so a change of RAD Studio's theme only paints it again. With Markers, a
  terminal's marks instead of the glyphs. Sizes are design pixels of Segoe UI 9, scaled by the text's height. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, ExtCtrls, AiUI;

type
  { the box a TAiBlockView shows over its foot while text came below the reader's place: the
    tool buttons' accent box (strong under the pointer), a down arrow and the caption in the accent
    colour; the view owns it, its parent is the view's }
  TAiNewTextBox = class(TCustomControl)
  private
    FHot: Boolean;
    FGround: TColor;
    procedure WMEraseBkgnd(var Message: TWMEraseBkgnd); message WM_ERASEBKGND;
    procedure WMMouseWheel(var Message: TMessage); message WM_MOUSEWHEEL;
    procedure CMMouseEnter(var Message: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var Message: TMessage); message CM_MOUSELEAVE;
    procedure BaseWndProc(var Message: TMessage);
  protected
    procedure Paint; override;
    procedure WndProc(var Message: TMessage); override;
  public
    constructor Create(AOwner: TComponent); override;
    { the size of the caption in the font }
    procedure FitSize;
    { the box for View, in View's parent: View's font, ACaption, on AGround, its size for the caption }
    procedure Prepare(View: TControl; const ACaption: string; AGround: TColor);
    { centred over View's client area, its foot a third of its height above Bottom (View's client coordinates) }
    procedure PlaceOver(View: TControl; Bottom: Integer);
    { the ground it lies on (its owner's colour) }
    property Ground: TColor read FGround write FGround;
    property OnClick;
  end;

  TAiScrollEvent = procedure(Sender: TObject; Pos: Integer) of object;

  { a slim vertical scroll bar that a control draws in its own client area, without a window of its own: a thumb in a
    column at the control's right edge, in the colours the control is painted in (clWindowText on clWindow through
    KitBlend: the theme's, a scheme's), thin, and wider while the pointer is over the column or drags it; a drag moves
    it, a click above or below it pages. The control gives it its column and range (SetBounds, SetRange), paints it
    after its content (Paint) and gives it the mouse first (MouseDown, MouseMove, MouseUp: True when it took it;
    MouseLeave); OnScroll asks the control to scroll to a place, which the control clamps and gives back (SetRange).
    Hidden while everything fits }
  TAiScrollBar = class
  private
    FControl: TControl;
    FTop, FBottom, FWidth: Integer;
    FRange, FPage, FPos: Integer;
    FHot, FDragging: Boolean;
    FDragY, FDragPos: Integer;
    FOnScroll: TAiScrollEvent;
    function Column: TRect;
    function Thumb(out R: TRect): Boolean;
    procedure SetHot(Value: Boolean);
    procedure Redraw;
    procedure ScrollTo(Pos: Integer);
  public
    constructor Create(AControl: TControl);
    { the column: Top to Bottom of the control's client area, Width pixels at its right edge }
    procedure SetBounds(Top, Bottom, Width: Integer);
    { what scrolls (Range), how much of it shows (Page) and the place shown (Pos), in the same units }
    procedure SetRange(Range, Page, Pos: Integer);
    procedure Paint(DC: HDC);
    { the point lies in the column while there is something to scroll }
    function Contains(X, Y: Integer): Boolean;
    function MouseDown(X, Y: Integer): Boolean;
    function MouseMove(X, Y: Integer): Boolean;
    function MouseUp: Boolean;
    procedure MouseLeave;
    property Dragging: Boolean read FDragging;
    property OnScroll: TAiScrollEvent read FOnScroll write FOnScroll;
  end;

  TAiFont = (kfText, kfBold, kfItalic, kfCode, kfHeading, kfSmall, kfTitle);
  TAiTone = (ktText, ktGrey, ktAccent, ktError, ktOk, ktLight);
  TAiGround = (kgNone, kgCode, kgRemoved, kgAdded, kgCard, kgHeader);

  TAiRun = record
    Text: WideString;
    Font: TAiFont;
    Tone: TAiTone;
    Ground: TAiGround;
    Link: Integer;            // the index of its target in the layout's Links; -1 none
  end;
  TAiRuns = array of TAiRun;

  { a piece of a run on one line: the run, its characters (0-based Start), where it begins in the paragraph (Pos), its
    place and width }
  TAiFrag = record
    Run, Start, Len, Pos, X, W: Integer;
  end;

  { a line of a paragraph: its top from the paragraph's, height, its baseline below its top (Ascent: the capitals of its
    largest font in its middle), its pieces First .. First + Count - 1 }
  TAiLine = record
    Top, Height, Ascent, First, Count: Integer;
  end;

  TAiPara = class
  public
    Runs: TAiRuns;
    RunCount: Integer;
    Indent: Integer;          // design pixels from the layout's left edge
    SpaceBefore: Integer;     // design pixels above it
    Ground: TAiGround;       // behind the whole width of its lines
    CharWrap: Boolean;        // wrapped at any character (code), else at words
    { laid out (TAiLayout.Measure) }
    Frags: array of TAiFrag;
    FragCount: Integer;
    Lines: array of TAiLine;
    LineCount: Integer;
    Top, Height: Integer;     // from the layout's top, SpaceBefore included in Top
    Start: Integer;           // its first character's offset in the layout's text
    Stale: Boolean;
    function Len: Integer;
    function Text: WideString;
    { where run I begins in the paragraph }
    function RunPos(I: Integer): Integer;
  end;

  TAiBlockView = class;

  { paragraphs of rich text, laid out for a width; its text's offsets count each paragraph's characters and one for the
    break after it }
  TAiLayout = class
  private
    FView: TAiBlockView;
    FParas: TList;
    FLinks: TStringList;
    FWidth: Integer;
    FHeight: Integer;
    FMarks: array of TPoint;  // the characters a find marked: X from, Y up to (offsets)
    function GetPara(I: Integer): TAiPara;
    function GetParaCount: Integer;
    procedure LayPara(P: TAiPara; Width: Integer);
    procedure Number;
    function ParaAtY(Y: Integer): Integer;
    function PosInFrag(P: TAiPara; const F: TAiFrag; X: Integer): Integer;
    function XOfPos(P: TAiPara; const F: TAiFrag; Pos: Integer): Integer;
  public
    constructor Create(AView: TAiBlockView);
    destructor Destroy; override;
    procedure Clear;
    { a new paragraph after the last }
    function NewPara(Indent: Integer = 0; Ground: TAiGround = kgNone; CharWrap: Boolean = False): TAiPara;
    { text at the end of the last paragraph (a new one when there is none); a #13 in it ends the paragraph, and the
      text after it begins one in the same indent, ground and wrapping; #10 is left out. Link: its target ('' none) }
    procedure Add(const Text: WideString; Font: TAiFont = kfText; Tone: TAiTone = ktText;
      Ground: TAiGround = kgNone; const Link: string = '');
    { the characters Start .. Start + Len - 1 (0-based) of paragraph Para made a link to Target, in the accent colour
      (the runs split there); nothing over another link }
    procedure AddLink(Para, Start, Len: Integer; const Target: string);
    { the height for Width pixels, the paragraphs laid out again where they changed (all of them for another width) }
    function Measure(Width: Integer): Integer;
    { painted at X, Y; BandLeft / BandRight: how far the grounds of the paragraphs reach; SelFrom .. SelTo: the
      characters selected (SelTo <= SelFrom: none) }
    procedure Paint(DC: HDC; X, Y, BandLeft, BandRight: Integer; const Clip: TRect; SelFrom, SelTo: Integer);
    { the character offset nearest the point (relative to the layout), and the link there (-1: none) }
    function PosAt(X, Y: Integer): Integer;
    function LinkAt(X, Y: Integer): Integer;
    { the first piece of link I (relative to the layout); False when it is not laid out }
    function LinkRect(I: Integer; out R: TRect): Boolean;
    function TextLength: Integer;
    { the text from From up to Upto (offsets), paragraphs ended by #13#10 }
    function TextOf(From, Upto: Integer): WideString;
    function Text: WideString;
    { its text with one character (#13) for each break, so that an index in it less one is the offset }
    function FlatText: WideString;
    { the top of the line that holds the offset Pos (relative to the layout; laid out) }
    function PosTop(Pos: Integer): Integer;
    { the width its text takes unwrapped (laid out again for its width afterwards) }
    function NaturalWidth: Integer;
    { the characters From .. Upto - 1 marked (a find's match), or no more marks }
    procedure AddMark(From, Upto: Integer);
    procedure ClearMarks;
    function IsEmpty: Boolean;
    { the middle of its first line, where its capitals lie, from its top (laid out); -1 without a line }
    function FirstLineMiddle: Integer;
    property Paras[I: Integer]: TAiPara read GetPara;
    property ParaCount: Integer read GetParaCount;
    property Height: Integer read FHeight;
    { the links' targets, in the order they were made }
    property Links: TStringList read FLinks;
    property View: TAiBlockView read FView;
  end;

  { ksPlain: the header and body as they are; ksCard: a shaded card round them (a message); ksCode: a frame with a band
    on top holding the header and the buttons, the body on the code's ground; ksAlert: a red bar at the left on a tint
    (an error); ksRow: a line that opens and closes - a chevron when there is something to open, the glyph, the header
    -, the body and the children under it while it is open }
  TAiBlockStyle = (ksPlain, ksCard, ksCode, ksAlert, ksRow);
  TAiGlyph = (kyNone, kyRunning, kyOk, kyFailed, kyPending, kyAsk);
  { a plain block's or a card's mark left of its text while the view shows marks (TAiBlockView.Markers): a dot in the
    text's colour (an answer), a grey > (the user's message), or only the mark's column (the rest of an answer). A plain
    block's column is the rows' glyph column - its mark under their dots, its text in line with theirs -, a card's lies
    inside its padding }
  TAiMarker = (kmNone, kmBullet, kmPrompt, kmBlank);
  { where the buttons lie: a row after the body, a column after it, the row when they fit on one line and else the column
    (kbAuto), or (ksCode) in the header band }
  TAiButtonPlace = (kbRow, kbColumn, kbAuto);

  TAiButton = record
    Caption: WideString;
    Id: Integer;
    Primary: Boolean;
    R: TRect;                 // laid out: relative to the block (actions: to the view's client area)
  end;

  TAiViewBlock = class
  private
    FView: TAiBlockView;
    FParent: TAiViewBlock;
    FStyle: TAiBlockStyle;
    FHeader, FBody: TAiLayout;
    FChildren: TList;
    FButtons: array of TAiButton;
    FActions: array of TAiButton;
    FGlyph: TAiGlyph;
    FMarker: TAiMarker;
    FExpanded: Boolean;
    FBodyFramed: Boolean;
    FButtonPlace: TAiButtonPlace;
    FSpaceBefore: Integer;
    FMeasured: Boolean;
    FWidth: Integer;
    { laid out, relative to the block }
    FTop, FHeight: Integer;
    FHeadX, FHeadY, FRowH: Integer;
    FBodyX, FBodyY: Integer;
    FBox: TRect;              // the body's frame (BodyFramed), the code band ...
    FChildX: Integer;
    FCells: TList;            // a table's cells (TAiLayout, owned), row by row
    FColumns: Integer;        // its columns (0: no table)
    FHeaderRows: Integer;
    FCellRects: array of TRect;   // laid out: each cell's text, relative to the block
    FColX: array of Integer;  // the table's vertical lines and horizontal ones, relative to the block
    FRowY: array of Integer;
    function GetChild(I: Integer): TAiViewBlock;
    function GetChildCount: Integer;
    function GetButtonCount: Integer;
    procedure SetExpanded(Value: Boolean);
    procedure SetGlyph(Value: TAiGlyph);
    function Inset: TRect;
    function Measure(Width: Integer): Integer;
    procedure Paint(DC: HDC; OX, OY: Integer; const Clip: TRect);
    function BodyShown: Boolean;
    function ChildrenShown: Boolean;
    function LayButtons(X, Y, MaxW: Integer): Integer;
    function LayTable(X, Y, MaxW: Integer): Integer;
    procedure PaintTable(DC: HDC; OX, OY: Integer; const Clip: TRect);
    function TableShown: Boolean;
    procedure Remeasure;
    function BodyLeft: Integer;
    function MarkerShown: Boolean;
    procedure SetMarker(Value: TAiMarker);
    procedure PaintMarks(DC: HDC; OX, OY: Integer);
    function MarkMiddle(L: TAiLayout; Y: Integer): Integer;
  public
    Tag: Integer;
    Data: string;
    Started: Cardinal;        // GetTickCount when it began (the owner's)
    constructor Create(AView: TAiBlockView; AParent: TAiViewBlock; AStyle: TAiBlockStyle);
    destructor Destroy; override;
    function Header: TAiLayout;
    function Body: TAiLayout;
    function HasHeader: Boolean;
    function HasBody: Boolean;
    function AddChild(AStyle: TAiBlockStyle): TAiViewBlock;
    procedure AddButton(const Caption: WideString; Id: Integer; Primary: Boolean = False);
    procedure ClearButtons;
    { button I's rectangle as laid out, relative to the block }
    function ButtonRect(I: Integer): TRect;
    { the caption of the button I ('' none) }
    function ButtonCaption(I: Integer): WideString;
    { a table under the body: Columns columns, its cells added row by row (AddCell: the next cell's text), the first
      HeaderRows rows its header - shaded, ruled off -; its columns as wide as their text, narrowed to fit the view,
      the cells' text wrapped. A cell is text as a body is: selected, copied, found }
    procedure MakeTable(Columns: Integer);
    function AddCell: TAiLayout;
    function CellCount: Integer;
    function Cell(I: Integer): TAiLayout;
    property Columns: Integer read FColumns;
    property HeaderRows: Integer read FHeaderRows write FHeaderRows;
    { its texts: the header, the body, a table's cells (nil where it has none) }
    function LayoutCount: Integer;
    function Layout(I: Integer): TAiLayout;
    { a command shown at the block's top right while the pointer is over it (a block of the view's own, not a child) }
    procedure AddAction(const Caption: WideString; Id: Integer);
    procedure ClearActions;
    { it has something to open: a body or children }
    function CanToggle: Boolean;
    { its text changed: laid out again (with the view) }
    procedure Changed;
    property View: TAiBlockView read FView;
    property Parent: TAiViewBlock read FParent;
    property Style: TAiBlockStyle read FStyle;
    property Glyph: TAiGlyph read FGlyph write SetGlyph;
    { its mark (ksPlain, ksCard) while the view shows marks }
    property Marker: TAiMarker read FMarker write SetMarker;
    property Expanded: Boolean read FExpanded write SetExpanded;
    property BodyFramed: Boolean read FBodyFramed write FBodyFramed;
    property ButtonPlace: TAiButtonPlace read FButtonPlace write FButtonPlace;
    { design pixels above it (the view's blocks; children: their own gap) }
    property SpaceBefore: Integer read FSpaceBefore write FSpaceBefore;
    property Children[I: Integer]: TAiViewBlock read GetChild;
    property ChildCount: Integer read GetChildCount;
    property ButtonCount: Integer read GetButtonCount;
    property Top: Integer read FTop;
    property Height: Integer read FHeight;
  end;

  TAiBlockEvent = procedure(Sender: TObject; Block: TAiViewBlock; Id: Integer) of object;
  TAiLinkClickEvent = procedure(Sender: TObject; const Target: string) of object;

  { a place in the text: a layout shown and an offset in it }
  TAiTextPoint = record
    Layout: TAiLayout;
    Pos: Integer;
  end;

  { a layout as it is shown: where, in the content's coordinates }
  TAiPart = class
  public
    Layout: TAiLayout;
    Block: TAiViewBlock;
    X, Y: Integer;
  end;

  TAiHitArea = (khNone, khText, khLink, khButton, khToggle, khAction, khNewText);

  TAiHit = record
    Area: TAiHitArea;
    Block: TAiViewBlock;
    Part: TAiPart;
    Index: Integer;           // the link's or the button's
  end;

  TAiBlockView = class(TCustomControl)
  private
    FBlocks: TList;
    FParts: TList;
    FTopLine: Boolean;
    FEvenMargins: Boolean;
    FMarkers: Boolean;
    FPartsStale: Boolean;
    FFonts: array[TAiFont] of HFONT;
    FHeights: array[TAiFont] of Integer;
    FAscents: array[TAiFont] of Integer;
    FCapTops: array[TAiFont] of Integer;     // the top of a line's ink below the cell's top (capitals, ascenders)
    FCapHeights: array[TAiFont] of Integer;  // from there down to the baseline
    FFontsMade: Boolean;
    FDC: HDC;
    FCodeFontName: string;
    FCodeFontSize: Integer;
    FUnit: Integer;
    FScrollY: Integer;
    FContentH: Integer;
    FLaidWidth: Integer;
    FUpdating: Integer;
    FFollow: Boolean;
    FBehind: Boolean;
    FNewTextBox: TAiNewTextBox;
    FNewTextCaption: string;
    FSelA, FSelB: TAiTextPoint;
    FSelecting: Boolean;
    FMatches: TList;          // a find's matches (TAiMatch, owned), in the blocks' order
    FFindIndex: Integer;      // the current one; -1 none
    FDown: TAiHit;
    FDownPt: TPoint;
    FMoved: Boolean;
    FHot: TAiHit;
    FHover: TAiViewBlock;
    FWorking: Boolean;
    FWorkText: WideString;
    FWorkHint: WideString;
    FWorkStart: Cardinal;
    FSpin: Integer;
    FTimer: TTimer;
    FBar: TAiScrollBar;
    FOnButton: TAiBlockEvent;
    FOnAction: TAiBlockEvent;
    FOnLinkClick: TAiLinkClickEvent;
    FOnContentResize: TNotifyEvent;
    procedure MakeFonts;
    procedure FontsChanged;
    procedure LayOutAgain;
    function IsHot(Area: TAiHitArea; Block: TAiViewBlock; Index: Integer; out Down: Boolean): Boolean;
    procedure FreeFonts;
    procedure WMEraseBkgnd(var Message: TWMEraseBkgnd); message WM_ERASEBKGND;
    procedure BarScroll(Sender: TObject; Pos: Integer);
    procedure WMMouseWheel(var Message: TMessage); message WM_MOUSEWHEEL;
    procedure WMSize(var Message: TWMSize); message WM_SIZE;
    procedure WMSetCursor(var Message: TWMSetCursor); message WM_SETCURSOR;
    procedure WMGetDlgCode(var Message: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure WMWindowPosChanged(var Message: TWMWindowPosChanged); message WM_WINDOWPOSCHANGED;
    procedure CMFontChanged(var Message: TMessage); message CM_FONTCHANGED;
    procedure CMMouseLeave(var Message: TMessage); message CM_MOUSELEAVE;
    procedure TimerTick(Sender: TObject);
    procedure Relayout;
    function LayBlocks(W: Integer; Place: Boolean): Integer;
    procedure BuildParts;
    function ViewHeight: Integer;
    function WorkHeight: Integer;
    function MaxScroll: Integer;
    procedure SetScroll(Y: Integer);
    procedure UpdateScrollBar;
    function HitAt(X, Y: Integer): TAiHit;
    function BlockHit(B: TAiViewBlock; BX, BY, X, Y: Integer; var Hit: TAiHit): Boolean;
    function PartIndex(L: TAiLayout): Integer;
    function PointAt(X, Y: Integer): TAiTextPoint;
    function SelOrdered(out A, B: TAiTextPoint): Boolean;
    procedure SelRange(L: TAiLayout; out SelFrom, SelTo: Integer);
    procedure SetBehind(Value: Boolean);
    procedure MoveNewTextBox;
    procedure NewTextBoxClick(Sender: TObject);
    procedure PaintActions(DC: HDC);
    procedure LayActions;
    procedure PaintWork(DC: HDC);
    function BlockOrigin(B: TAiViewBlock; out X, Y: Integer): Boolean;
    function ContentWidth: Integer;
    function FindLink(I: Integer; out Layout: TAiLayout; out Index: Integer): Integer;
    procedure ClearSelection;
    procedure ForgetPointer;
    function ScrollBy(Code, Line: Integer): Boolean;
    procedure ForgetMatches;
    procedure ShowMatch(I: Integer);
    procedure BaseWndProc(var Message: TMessage);
    procedure SetMarkers(Value: Boolean);
    procedure PaintBuffer(DC: HDC; const R: TRect);
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure CreateWnd; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Paint; override;
    procedure WndProc(var Message: TMessage); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { pixels for design pixels of Segoe UI 9 }
    function Px(N: Integer): Integer;
    function FontHeight(F: TAiFont): Integer;
    function ChipHeight: Integer;
    function CapsBoxHeight(F: TAiFont; Pad: Integer): Integer;
    function CapsTextTop(const R: TRect; F: TAiFont): Integer;
    { the font F selected into DC (the view's measuring DC when DC is 0); the DC used }
    function UseFont(DC: HDC; F: TAiFont): HDC;
    { a block at the end; Remove frees one }
    function Add(AStyle: TAiBlockStyle): TAiViewBlock;
    procedure Remove(Block: TAiViewBlock);
    procedure Clear;
    function BlockCount: Integer;
    function GetBlock(I: Integer): TAiViewBlock;
    function LastBlock: TAiViewBlock;
    { changes between BeginUpdate and EndUpdate are laid out once, at the end }
    procedure BeginUpdate;
    procedure EndUpdate;
    procedure BlockChanged(Block: TAiViewBlock);
    procedure ScrollToEnd;
    { scrolled so that B (a block of the view's, laid out) begins at the top }
    procedure ScrollToBlock(B: TAiViewBlock);
    function AtEnd: Boolean;
    procedure CopyToClipboard;
    procedure SelectAll;
    { find: Text's occurrences (any case) in every block's header and body, a folded row's too, marked; Step 0 the
      first from the top of the view on (a new text), 1 the next, -1 the one before, round the end; the current one
      selected, the rows round it opened, scrolled into view. FindCount the occurrences, FindIndex the current's (-1
      none). EndFind takes the marks away }
    procedure Find(const Text: WideString; Step: Integer);
    procedure EndFind;
    function FindCount: Integer;
    property FindIndex: Integer read FFindIndex;
    function HasSelection: Boolean;
    function SelectedText: WideString;
    { the code editor's font for kfCode, again the code laid out }
    procedure SetCodeFont(const Name: string; Size: Integer);
    { the strip at the foot while work goes on: a spinner, Text, the seconds since StartWork and WorkHint }
    procedure StartWork(const Text: WideString);
    procedure SetWorkText(const Text: WideString);
    procedure StopWork;
    { every link of the blocks, shown or not, in the blocks' order: its target and, when it is shown, a point in it
      (client coordinates) }
    function LinkCount: Integer;
    function LinkTarget(I: Integer): string;
    function LinkPoint(I: Integer; out P: TPoint): Boolean;
    { the client rectangle of a block shown, False when it is not }
    function BlockRect(B: TAiViewBlock; out R: TRect): Boolean;
    property Blocks[I: Integer]: TAiViewBlock read GetBlock;
    property Behind: Boolean read FBehind;
    property Working: Boolean read FWorking;
    property NewTextCaption: string read FNewTextCaption write FNewTextCaption;
    { the box that says text came below the reader's place (nil until it first shows) }
    property NewTextBox: TAiNewTextBox read FNewTextBox;
    property WorkHint: WideString read FWorkHint write FWorkHint;
    property CodeFontName: string read FCodeFontName;
    property CodeFontSize: Integer read FCodeFontSize;
    property OnButton: TAiBlockEvent read FOnButton write FOnButton;
    property OnAction: TAiBlockEvent read FOnAction write FOnAction;
    property OnLinkClick: TAiLinkClickEvent read FOnLinkClick write FOnLinkClick;
    { the height of what it shows, its margins included; OnContentResize: it changed (a view sized to it) }
    property ContentHeight: Integer read FContentH;
    { the height of what it shows when its client area is AClientWidth wide (a size chosen for it); its layout stays }
    function ContentHeightAt(AClientWidth: Integer): Integer;
    { a line along its top edge, in the frames' colour: a view under another one, which ends there }
    property TopLine: Boolean read FTopLine write FTopLine;
    { as much room under what it shows as above it (a view as high as what it shows), not the room to read on }
    property EvenMargins: Boolean read FEvenMargins write FEvenMargins;
    { a terminal's marks (Claude Code's): a row's state a dot - blinking while it runs, the colour of a success, an
      error, a question -, a corner before an open row's result, the blocks' marks (TAiViewBlock.Marker), the work strip's
      text in the accent colour; False: the glyphs (a spinner, a check, a cross) and no marks }
    property Markers: Boolean read FMarkers write SetMarkers;
    property OnContentResize: TNotifyEvent read FOnContentResize write FOnContentResize;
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
    property OnKeyDown;
  end;

implementation

{ ---------------------------------------------------------------- TAiNewTextBox }

const
  GlyphDown = $E74B;           // Down of Segoe Fluent Icons and Segoe MDL2 Assets
  ArrowDown = $2193;           // the down arrow of the text fonts, without an icon font

constructor TAiNewTextBox.Create(AOwner: TComponent);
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
procedure TAiNewTextBox.FitSize;
var
  H: Integer;
begin
  Canvas.Font := Font;
  H := Canvas.TextHeight('Ag');
  SetBounds(Left, Top, 8 + H + 4 + Canvas.TextWidth(Caption) + 10, H + 8);
end;

type
  TBoxControlAccess = class(TControl);   // a control's Font

procedure TAiNewTextBox.Prepare(View: TControl; const ACaption: string; AGround: TColor);
begin
  if View.Parent = nil then Exit;
  if Parent <> View.Parent then Parent := View.Parent;
  Font := TBoxControlAccess(View).Font;
  Caption := ACaption;
  FGround := AGround;
  FitSize;
end;

procedure TAiNewTextBox.PlaceOver(View: TControl; Bottom: Integer);
var
  P: TPoint;
begin
  if Parent = nil then Exit;
  P := Parent.ScreenToClient(View.ClientOrigin);
  SetBounds(P.X + (View.ClientWidth - Width) div 2, P.Y + Bottom - Height - Height div 3, Width, Height);
end;

{ painted in its view's scheme (AiSetScheme) }
procedure TAiNewTextBox.WndProc(var Message: TMessage);
begin
  KitSchemeMessage(Self, Message, BaseWndProc);
end;

procedure TAiNewTextBox.BaseWndProc(var Message: TMessage);
begin
  inherited WndProc(Message);
end;

procedure TAiNewTextBox.Paint;
var
  R: TRect;
  H, Y: Integer;
  Code: Word;
  W: WideChar;
  Ground: TColor;
begin
  R := ClientRect;
  Ground := FGround;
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

procedure TAiNewTextBox.WMEraseBkgnd(var Message: TWMEraseBkgnd);
begin
  Message.Result := 1;
end;

{ the wheel over the box scrolls the view under it }
procedure TAiNewTextBox.WMMouseWheel(var Message: TMessage);
begin
  if Owner is TWinControl then
    Message.Result := TWinControl(Owner).Perform(WM_MOUSEWHEEL, Message.WParam, Message.LParam);
end;

procedure TAiNewTextBox.CMMouseEnter(var Message: TMessage);
begin
  inherited;
  FHot := True;
  Invalidate;
end;

procedure TAiNewTextBox.CMMouseLeave(var Message: TMessage);
begin
  inherited;
  FHot := False;
  Invalidate;
end;

{ ---------------------------------------------------------------- TAiScrollBar }

constructor TAiScrollBar.Create(AControl: TControl);
begin
  inherited Create;
  FControl := AControl;
end;

function TAiScrollBar.Column: TRect;
begin
  Result := Rect(FControl.ClientWidth - FWidth, FTop, FControl.ClientWidth, FBottom);
end;

{ the thumb: as high as the part shown is of the whole (at least two columns' widths), as far down as the place shown;
  thin, wide while hot or dragged, a sixth of the column from its right edge }
function TAiScrollBar.Thumb(out R: TRect): Boolean;
var
  H, TH, Gap, W, T: Integer;
begin
  H := FBottom - FTop;
  Result := (FRange > FPage) and (H > 0) and (FWidth > 0);
  if not Result then Exit;
  TH := MulDiv(H, FPage, FRange);
  if TH < FWidth * 2 then TH := FWidth * 2;
  if TH > H then TH := H;
  T := FTop + MulDiv(H - TH, FPos, FRange - FPage);
  Gap := FWidth div 6;
  if FHot or FDragging then W := FWidth - Gap * 2 else W := FWidth div 2 - Gap;
  R := Rect(FControl.ClientWidth - Gap - W, T, FControl.ClientWidth - Gap, T + TH);
end;

procedure TAiScrollBar.Redraw;
var
  R: TRect;
begin
  if (FControl is TWinControl) and TWinControl(FControl).HandleAllocated then
  begin
    R := Column;
    InvalidateRect(TWinControl(FControl).Handle, @R, False);
  end;
end;

procedure TAiScrollBar.SetHot(Value: Boolean);
begin
  if Value = FHot then Exit;
  FHot := Value;
  Redraw;
end;

procedure TAiScrollBar.ScrollTo(Pos: Integer);
begin
  if Assigned(FOnScroll) then FOnScroll(Self, Pos);
end;

procedure TAiScrollBar.SetBounds(Top, Bottom, Width: Integer);
begin
  FTop := Top;
  FBottom := Bottom;
  FWidth := Width;
end;

procedure TAiScrollBar.SetRange(Range, Page, Pos: Integer);
begin
  if (Range = FRange) and (Page = FPage) and (Pos = FPos) then Exit;
  FRange := Range;
  FPage := Page;
  FPos := Pos;
  Redraw;
end;

procedure TAiScrollBar.Paint(DC: HDC);
var
  R: TRect;
  C: TColor;
  Pen, OldPen: HPEN;
  Brush, OldBrush: HBRUSH;
begin
  if not Thumb(R) then Exit;
  if FDragging then C := KitBlend(clWindowText, clWindow, 55)
  else if FHot then C := KitBlend(clWindowText, clWindow, 45)
  else C := KitBlend(clWindowText, clWindow, 30);
  Pen := CreatePen(PS_SOLID, 1, KitRGB(C));
  Brush := CreateSolidBrush(KitRGB(C));
  OldPen := SelectObject(DC, Pen);
  OldBrush := SelectObject(DC, Brush);
  RoundRect(DC, R.Left, R.Top, R.Right, R.Bottom, R.Right - R.Left, R.Right - R.Left);
  SelectObject(DC, OldBrush);
  SelectObject(DC, OldPen);
  DeleteObject(Brush);
  DeleteObject(Pen);
end;

function TAiScrollBar.Contains(X, Y: Integer): Boolean;
begin
  Result := (FRange > FPage) and PtInRect(Column, Point(X, Y));
end;

function TAiScrollBar.MouseDown(X, Y: Integer): Boolean;
var
  R: TRect;
begin
  Result := Contains(X, Y) and Thumb(R);
  if not Result then Exit;
  if Y < R.Top then ScrollTo(FPos - FPage)
  else if Y >= R.Bottom then ScrollTo(FPos + FPage)
  else
  begin
    FDragging := True;
    FDragY := Y;
    FDragPos := FPos;
    Redraw;
  end;
end;

function TAiScrollBar.MouseMove(X, Y: Integer): Boolean;
var
  R: TRect;
  Span: Integer;
begin
  if FDragging then
  begin
    Result := True;
    if not Thumb(R) then Exit;
    Span := FBottom - FTop - (R.Bottom - R.Top);
    if Span > 0 then ScrollTo(FDragPos + MulDiv(Y - FDragY, FRange - FPage, Span));
    Exit;
  end;
  SetHot(Contains(X, Y));
  Result := FHot;
end;

function TAiScrollBar.MouseUp: Boolean;
begin
  Result := FDragging;
  if not Result then Exit;
  FDragging := False;
  Redraw;
end;

procedure TAiScrollBar.MouseLeave;
begin
  if not FDragging then SetHot(False);
end;

{ ---------------------------------------------------------------- sizes and colours }

const
  BlockGap = 8;               // between the view's blocks
  MarginX = 12;               // the view's text from its sides
  MarginTop = 10;
  MarginBottom = 14;
  CardPadX = 10;
  CardPadY = 7;
  TextLineGap = 3;            // below each line of a paragraph that wraps at words
  ScrollLine = 16;            // a line of the wheel's steps and the keys' (three, two of them)
  ScrollBarW = 10;            // the scroll bar's column (TAiScrollBar), inside the right margin
  RowToggleW = 16;            // a row's chevron
  RowGlyphW = 18;             // a row's glyph
  ChildIndent = 16;
  BoxPad = 6;                 // inside a framed body
  ChipPadX = 16;
  ChipGap = 6;
  WorkStripH = 26;

var
  { a card is being painted (TAiViewBlock.Paint): the text in its scheme's card text }
  CardNow: Boolean;

{ the colours of a tone and of a ground, the theme's now - a scheme's card ground and text where it gives them }
function ToneColor(T: TAiTone): TColor;
var
  S: PAiScheme;
begin
  S := AiPaintScheme;
  if CardNow and (T = ktText) and (S <> nil) and (S^.CardText <> clNone) then
  begin
    Result := S^.CardText;
    Exit;
  end;
  case T of
    ktGrey: Result := KitColor(clGrayText);
    ktAccent: Result := KitAccent;
    ktError: Result := AiErrorColor;
    ktOk: Result := AiOkColor;
    ktLight: Result := KitColor(clHighlightText);
  else
    Result := KitColor(clWindowText);
  end;
end;

function GroundColor(G: TAiGround): TColor;
var
  Mark: TColor;
begin
  case G of
    kgCode: Result := KitBlend(clWindowText, clWindow, 6);
    kgCard:
      if (AiPaintScheme <> nil) and (AiPaintScheme^.Card <> clNone) then Result := AiPaintScheme^.Card
      else Result := KitBlend(clWindowText, clWindow, 4);
    kgHeader: Result := KitBlend(clWindowText, clWindow, 9);
    kgRemoved: KitDiffColors(KitDiffRemoved, Result, Mark);
    kgAdded: KitDiffColors(KitDiffAdded, Result, Mark);
  else
    Result := KitColor(clWindow);
  end;
end;

function LineColor: TColor;
begin
  Result := KitColor(clBtnShadow);
end;

{ the line over the work strip: lighter than the frames }
function PartLineColor: TColor;
begin
  Result := KitBlend(clBtnShadow, clWindow, 60);
end;

function TextSize(DC: HDC; const S: WideString; Start, Len: Integer): Integer;
var
  Sz: TSize;
begin
  Result := 0;
  if Len <= 0 then Exit;
  if GetTextExtentPoint32W(DC, @S[Start], Len, Sz) then Result := Sz.cx;
end;

{ how many characters of S from Start (1-based) on fit into MaxW }
function FitChars(DC: HDC; const S: WideString; Start, Len, MaxW: Integer): Integer;
var
  Fit: Integer;
  Sz: TSize;
begin
  Result := 0;
  if (Len <= 0) or (MaxW <= 0) then Exit;
  Fit := 0;
  if GetTextExtentExPointW(DC, @S[Start], Len, MaxW, @Fit, nil, Sz) then Result := Fit;
end;

{ S without the spaces at its end }
function TrimRightW(const S: WideString): WideString;
var
  N: Integer;
begin
  N := Length(S);
  while (N > 0) and (S[N] = ' ') do Dec(N);
  Result := Copy(S, 1, N);
end;

procedure DrawTextAt(DC: HDC; X, Y: Integer; const S: WideString; Start, Len: Integer; Color: TColor);
begin
  if Len <= 0 then Exit;
  SetTextColor(DC, KitRGB(Color));
  ExtTextOutW(DC, X, Y, 0, nil, @S[Start], Len, nil);
end;

{ ---------------------------------------------------------------- glyphs }

procedure DrawDot(DC: HDC; CX, CY, R: Integer; Color: TColor; Filled: Boolean; W: Integer);
var
  Pen, OldPen: HPEN;
  Brush, OldBrush: HBRUSH;
begin
  Pen := CreatePen(PS_SOLID, W, KitRGB(Color));
  if Filled then Brush := CreateSolidBrush(KitRGB(Color)) else Brush := GetStockObject(NULL_BRUSH);
  OldPen := SelectObject(DC, Pen);
  OldBrush := SelectObject(DC, Brush);
  Ellipse(DC, CX - R, CY - R, CX + R + 1, CY + R + 1);
  SelectObject(DC, OldBrush);
  SelectObject(DC, OldPen);
  DeleteObject(Pen);
  if Filled then DeleteObject(Brush);
end;

{ the glyph of a state in the square of side S at X, Y; Spin: the spinner's step. Marks: a terminal's - a dot in the
  state's colour, blinking with Spin while it runs; a pending one stays a ring }
procedure DrawGlyph(DC: HDC; G: TAiGlyph; X, Y, S, Spin: Integer; W: Integer; Marks: Boolean = False);
var
  C, R, I, D, Step: Integer;
  A: Double;
  Col, Head: TColor;
begin
  C := S div 2;
  if Marks and (G in [kyRunning, kyOk, kyFailed, kyAsk]) then
  begin
    case G of
      kyRunning: if Spin and 4 = 0 then Col := ToneColor(ktText) else Col := ToneColor(ktGrey);
      kyOk: Col := AiOkColor;
      kyFailed: Col := AiErrorColor;
    else
      Col := AiAskColor;
    end;
    DrawDot(DC, X + C, Y + C, S div 5, Col, True, 1);
    Exit;
  end;
  case G of
    kyRunning:
      begin
        R := S * 3 div 8;
        D := S div 10;
        if D < 1 then D := 1;
        { the leading dot in the highlight, or what stands out when the theme's highlight is pale; the others fade }
        Head := KitInk(clHighlight);
        for I := 0 to 7 do
        begin
          A := (I * 45 - 90) * Pi / 180;
          Step := (I - Spin) and 7;
          Col := KitBlend(Head, clWindow, 100 - Step * 11);
          DrawDot(DC, X + C + Round(Cos(A) * R), Y + C + Round(Sin(A) * R), D, Col, True, 1);
        end;
      end;
    kyOk:
      KitDrawLines(DC, [Point(X + C - S div 4, Y + C), Point(X + C - S div 12, Y + C + S div 6),
        Point(X + C + S div 4 + 1, Y + C - S div 5 - 1)], ToneColor(ktOk), W);
    kyFailed:
      begin
        R := S div 5;
        Col := ToneColor(ktError);
        KitDrawLines(DC, [Point(X + C - R, Y + C - R), Point(X + C + R + 1, Y + C + R + 1)], Col, W);
        KitDrawLines(DC, [Point(X + C + R, Y + C - R), Point(X + C - R - 1, Y + C + R + 1)], Col, W);
      end;
    kyPending:
      DrawDot(DC, X + C, Y + C, S div 5, ToneColor(ktGrey), False, W);
    kyAsk:
      DrawDot(DC, X + C, Y + C, S div 6, KitAccent, True, 1);
  end;
end;

{ ---------------------------------------------------------------- TAiPara }

function TAiPara.Len: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to RunCount - 1 do Inc(Result, Length(Runs[I].Text));
end;

function TAiPara.Text: WideString;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to RunCount - 1 do Result := Result + Runs[I].Text;
end;

function TAiPara.RunPos(I: Integer): Integer;
var
  K: Integer;
begin
  Result := 0;
  for K := 0 to I - 1 do Inc(Result, Length(Runs[K].Text));
end;

{ ---------------------------------------------------------------- TAiLayout }

constructor TAiLayout.Create(AView: TAiBlockView);
begin
  inherited Create;
  FView := AView;
  FParas := TList.Create;
  FLinks := TStringList.Create;
  FWidth := -1;
end;

destructor TAiLayout.Destroy;
begin
  Clear;
  FParas.Free;
  FLinks.Free;
  inherited;
end;

procedure TAiLayout.Clear;
var
  I: Integer;
begin
  for I := 0 to FParas.Count - 1 do TObject(FParas[I]).Free;
  FParas.Clear;
  FLinks.Clear;
  ClearMarks;
  FHeight := 0;
  FWidth := -1;
end;

function TAiLayout.GetPara(I: Integer): TAiPara;
begin
  Result := TAiPara(FParas[I]);
end;

function TAiLayout.GetParaCount: Integer;
begin
  Result := FParas.Count;
end;

function TAiLayout.IsEmpty: Boolean;
begin
  Result := (FParas.Count = 0) or ((FParas.Count = 1) and (Paras[0].Len = 0));
end;

function TAiLayout.FirstLineMiddle: Integer;
var
  P: TAiPara;
begin
  Result := -1;
  if FParas.Count = 0 then Exit;
  P := Paras[0];
  if P.LineCount > 0 then Result := P.Top + P.Lines[0].Top + P.Lines[0].Height div 2;
end;

function TAiLayout.NewPara(Indent: Integer; Ground: TAiGround; CharWrap: Boolean): TAiPara;
begin
  Result := TAiPara.Create;
  Result.Indent := Indent;
  Result.Ground := Ground;
  Result.CharWrap := CharWrap;
  Result.Stale := True;
  FParas.Add(Result);
end;

procedure TAiLayout.Add(const Text: WideString; Font: TAiFont; Tone: TAiTone; Ground: TAiGround;
  const Link: string);
var
  P: TAiPara;
  I, Start: Integer;
  LinkIndex: Integer;

  procedure Put(const S: WideString);
  var
    N: Integer;
  begin
    if S = '' then Exit;
    N := P.RunCount;
    { joined to the run before it in the same look }
    if (N > 0) and (P.Runs[N - 1].Font = Font) and (P.Runs[N - 1].Tone = Tone) and (P.Runs[N - 1].Ground = Ground) and
      (P.Runs[N - 1].Link = LinkIndex) and (LinkIndex < 0) then
    begin
      P.Runs[N - 1].Text := P.Runs[N - 1].Text + S;
      Exit;
    end;
    if N = Length(P.Runs) then SetLength(P.Runs, N * 2 + 4);
    P.Runs[N].Text := S;
    P.Runs[N].Font := Font;
    P.Runs[N].Tone := Tone;
    P.Runs[N].Ground := Ground;
    P.Runs[N].Link := LinkIndex;
    P.RunCount := N + 1;
  end;

begin
  if Text = '' then Exit;
  LinkIndex := -1;
  if Link <> '' then LinkIndex := FLinks.Add(Link);
  if FParas.Count = 0 then NewPara;
  P := Paras[FParas.Count - 1];
  P.Stale := True;
  Start := 1;
  for I := 1 to Length(Text) do
    if (Text[I] = #13) or (Text[I] = #10) then
    begin
      Put(Copy(Text, Start, I - Start));
      Start := I + 1;
      if Text[I] = #13 then
        P := NewPara(P.Indent, P.Ground, P.CharWrap);
    end;
  if Start <= Length(Text) then Put(Copy(Text, Start, MaxInt));
end;

procedure TAiLayout.AddLink(Para, Start, Len: Integer; const Target: string);
var
  P: TAiPara;
  I, RS, RE, A, B, L: Integer;
  NewRuns: TAiRuns;
  N: Integer;
  Src: TAiRun;

  procedure Push(const R: TAiRun; const S: WideString; ALink: Integer);
  begin
    if S = '' then Exit;
    if N = Length(NewRuns) then SetLength(NewRuns, N * 2 + 4);
    NewRuns[N] := R;
    NewRuns[N].Text := S;
    NewRuns[N].Link := ALink;
    if ALink >= 0 then NewRuns[N].Tone := ktAccent;
    Inc(N);
  end;

begin
  if (Para < 0) or (Para >= FParas.Count) or (Len <= 0) or (Target = '') then Exit;
  P := Paras[Para];
  { not over another link }
  RS := 0;
  for I := 0 to P.RunCount - 1 do
  begin
    RE := RS + Length(P.Runs[I].Text);
    if (P.Runs[I].Link >= 0) and (RS < Start + Len) and (RE > Start) then Exit;
    RS := RE;
  end;
  L := FLinks.Add(Target);
  N := 0;
  RS := 0;
  for I := 0 to P.RunCount - 1 do
  begin
    Src := P.Runs[I];
    RE := RS + Length(Src.Text);
    if (RE <= Start) or (RS >= Start + Len) then Push(Src, Src.Text, Src.Link)
    else
    begin
      A := Start - RS;
      if A < 0 then A := 0;
      B := Start + Len - RS;
      if B > Length(Src.Text) then B := Length(Src.Text);
      Push(Src, Copy(Src.Text, 1, A), Src.Link);
      Push(Src, Copy(Src.Text, A + 1, B - A), L);
      Push(Src, Copy(Src.Text, B + 1, MaxInt), Src.Link);
    end;
    RS := RE;
  end;
  P.Runs := NewRuns;
  P.RunCount := N;
  P.Stale := True;
end;

{ a paragraph whose text begins with a list's mark (spaces, then a bullet (U+2022) or a number and '.' or ')', then a space): its
  lines after the first begin where its text does }
function HangChars(const S: WideString): Integer;
var
  I: Integer;
begin
  Result := 0;
  I := 1;
  while (I <= Length(S)) and (S[I] = ' ') do Inc(I);
  if I > Length(S) then Exit;
  if S[I] = WideChar($2022) then Inc(I)
  else if (S[I] >= '0') and (S[I] <= '9') then
  begin
    while (I <= Length(S)) and (S[I] >= '0') and (S[I] <= '9') do Inc(I);
    if (I > Length(S)) or ((S[I] <> '.') and (S[I] <> ')')) then Exit;
    Inc(I);
  end
  else Exit;
  if (I > Length(S)) or (S[I] <> ' ') then Exit;
  Result := I;
end;

{ the font that sets line I of P: of its pieces' fonts, the one with the largest ascent }
function LineFont(View: TAiBlockView; P: TAiPara; I: Integer): TAiFont;
var
  K: Integer;
  F: TAiFont;
begin
  Result := P.Runs[P.Frags[P.Lines[I].First].Run].Font;
  for K := P.Lines[I].First + 1 to P.Lines[I].First + P.Lines[I].Count - 1 do
  begin
    F := P.Runs[P.Frags[K].Run].Font;
    if View.FAscents[F] > View.FAscents[Result] then Result := F;
  end;
end;

procedure TAiLayout.LayPara(P: TAiPara; Width: Integer);
var
  DC: HDC;
  Left, Hang, X, I, Pos, J, K, Len, Fit, W, RunStart: Integer;
  S: WideString;
  Font: TAiFont;
  Cur: Integer;

  procedure NewLine;
  begin
    if P.LineCount = Length(P.Lines) then SetLength(P.Lines, P.LineCount * 2 + 4);
    Cur := P.LineCount;
    P.Lines[Cur].First := P.FragCount;
    P.Lines[Cur].Count := 0;
    P.Lines[Cur].Height := 0;
    P.Lines[Cur].Ascent := 0;
    Inc(P.LineCount);
    if Cur = 0 then X := Left else X := Hang;
  end;

  procedure AddFrag(Run, Start, Count, FragW: Integer);
  var
    N: Integer;
  begin
    if Count <= 0 then Exit;
    N := P.FragCount;
    { joined to the piece before it on its line }
    if (P.Lines[Cur].Count > 0) and (P.Frags[N - 1].Run = Run) and (P.Frags[N - 1].Start + P.Frags[N - 1].Len = Start) then
      begin
        Inc(P.Frags[N - 1].Len, Count);
        Inc(P.Frags[N - 1].W, FragW);
      end
    else
    begin
      if N = Length(P.Frags) then SetLength(P.Frags, N * 2 + 8);
      P.Frags[N].Run := Run;
      P.Frags[N].Start := Start;
      P.Frags[N].Len := Count;
      P.Frags[N].Pos := RunStart + Start;
      P.Frags[N].X := X;
      P.Frags[N].W := FragW;
      Inc(P.FragCount);
      Inc(P.Lines[Cur].Count);
    end;
    if FView.FHeights[Font] > P.Lines[Cur].Height then P.Lines[Cur].Height := FView.FHeights[Font];
    if FView.FAscents[Font] > P.Lines[Cur].Ascent then P.Lines[Cur].Ascent := FView.FAscents[Font];
    Inc(X, FragW);
  end;

  { the characters of run Run from Pos up to Upto (not with it) broken at characters: as many on each line as fit, a
    line's first one even when it does not }
  procedure BreakChars(Run, Upto: Integer);
  begin
    while Pos < Upto do
    begin
      Fit := FitChars(DC, S, Pos, Upto - Pos, Width - X);
      if Fit = 0 then
        if P.Lines[Cur].Count > 0 then
        begin
          NewLine;
          Continue;
        end
        else Fit := 1;
      AddFrag(Run, Pos - 1, Fit, TextSize(DC, S, Pos, Fit));
      Inc(Pos, Fit);
      if Pos < Upto then NewLine;
    end;
  end;

begin
  P.FragCount := 0;
  P.LineCount := 0;
  Left := FView.Px(P.Indent);
  Hang := Left;
  Cur := -1;
  if P.RunCount > 0 then
  begin
    K := HangChars(P.Runs[0].Text);
    if (K > 0) and not P.CharWrap then
    begin
      DC := FView.UseFont(0, P.Runs[0].Font);
      Hang := Left + TextSize(DC, P.Runs[0].Text, 1, K);
    end;
  end;
  NewLine;
  RunStart := 0;
  for I := 0 to P.RunCount - 1 do
  begin
    S := P.Runs[I].Text;
    Font := P.Runs[I].Font;
    DC := FView.UseFont(0, Font);
    Len := Length(S);
    Pos := 1;
    if P.CharWrap then BreakChars(I, Len + 1)
    else
      while Pos <= Len do
      begin
        J := Pos;
        while (J <= Len) and (S[J] <> ' ') do Inc(J);
        K := J;
        while (K <= Len) and (S[K] = ' ') do Inc(K);
        W := TextSize(DC, S, Pos, J - Pos);
        if (J > Pos) and (X + W > Width) and (P.Lines[Cur].Count > 0) then NewLine;
        if (J > Pos) and (X + W > Width) then
        begin
          { a word longer than the line: broken at its characters }
          BreakChars(I, J);
          AddFrag(I, J - 1, K - J, TextSize(DC, S, J, K - J));
        end
        else AddFrag(I, Pos - 1, K - Pos, TextSize(DC, S, Pos, K - Pos));
        Pos := K;
      end;
    Inc(RunStart, Len);
  end;
  { the lines' places; an empty paragraph: a blank line of text, half high, a line of code whole }
  P.Height := 0;
  for I := 0 to P.LineCount - 1 do
  begin
    if P.Lines[I].Height = 0 then
    begin
      if P.RunCount > 0 then Font := P.Runs[0].Font
      else if P.CharWrap then Font := kfCode
      else Font := kfText;
      P.Lines[I].Height := FView.FHeights[Font];
      P.Lines[I].Ascent := FView.FAscents[Font];
      if (P.LineCount = 1) and not P.CharWrap then P.Lines[I].Height := P.Lines[I].Height div 2;
    end;
    P.Lines[I].Top := P.Height;
    if P.CharWrap then Inc(P.Lines[I].Height, FView.Px(1))
    else Inc(P.Lines[I].Height, FView.Px(TextLineGap));
    { the baseline where its largest font's capitals lie in the middle of the line - the gap below a line and the
      font's descent shared out above and below them: the line's text in the middle of its selection, a mark beside
      it on its middle (FirstLineMiddle) }
    if P.Lines[I].Count > 0 then
      P.Lines[I].Ascent := P.Lines[I].Height div 2 + (FView.FCapHeights[LineFont(FView, P, I)] + 1) div 2;
    Inc(P.Height, P.Lines[I].Height);
  end;
  P.Stale := False;
end;

{ the paragraphs' offsets and tops }
procedure TAiLayout.Number;
var
  I, Off, Y: Integer;
  P: TAiPara;
begin
  Off := 0;
  Y := 0;
  for I := 0 to FParas.Count - 1 do
  begin
    P := Paras[I];
    P.Start := Off;
    Inc(Off, P.Len + 1);
    if I > 0 then Inc(Y, FView.Px(P.SpaceBefore));
    P.Top := Y;
    Inc(Y, P.Height);
  end;
  FHeight := Y;
end;

function TAiLayout.Measure(Width: Integer): Integer;
var
  I: Integer;
  All: Boolean;
begin
  if Width < 1 then Width := 1;
  All := Width <> FWidth;
  FWidth := Width;
  for I := 0 to FParas.Count - 1 do
    if All or Paras[I].Stale then LayPara(Paras[I], Width);
  Number;
  Result := FHeight;
end;

function TAiLayout.XOfPos(P: TAiPara; const F: TAiFrag; Pos: Integer): Integer;
var
  DC: HDC;
begin
  if Pos <= 0 then
  begin
    Result := F.X;
    Exit;
  end;
  if Pos > F.Len then Pos := F.Len;
  DC := FView.UseFont(0, P.Runs[F.Run].Font);
  Result := F.X + TextSize(DC, P.Runs[F.Run].Text, F.Start + 1, Pos);
end;

procedure TAiLayout.Paint(DC: HDC; X, Y, BandLeft, BandRight: Integer; const Clip: TRect; SelFrom, SelTo: Integer);
var
  I, L, K, N, M, Top, Base, A, B, FontTop: Integer;
  P: TAiPara;
  F: TAiFrag;
  Run: TAiRun;
  Col: TColor;
  Ln: TAiLine;

  { the characters From .. Upto - 1 of the piece F on Ground, its text drawn again over it in TextColor }
  procedure Over(From, Upto: Integer; Ground, TextColor: TColor);
  var
    X1, X2: Integer;
    R: TRect;
  begin
    if (Upto <= From) or (From >= B) or (Upto <= A) then Exit;
    if From > A then X1 := XOfPos(P, F, From - A) else X1 := F.X;
    if Upto < B then X2 := XOfPos(P, F, Upto - A) else X2 := F.X + F.W;
    R := Rect(X + X1, Top, X + X2, Top + Ln.Height);
    KitFillRect(DC, R, Ground);
    SetTextColor(DC, KitRGB(TextColor));
    ExtTextOutW(DC, X + F.X, FontTop, ETO_CLIPPED, @R, @Run.Text[F.Start + 1], F.Len, nil);
  end;

begin
  SetBkMode(DC, TRANSPARENT);
  for I := 0 to FParas.Count - 1 do
  begin
    P := Paras[I];
    if (Y + P.Top > Clip.Bottom) then Break;
    if (Y + P.Top + P.Height < Clip.Top) then Continue;
    if P.Ground <> kgNone then
      KitFillRect(DC, Rect(BandLeft, Y + P.Top, BandRight, Y + P.Top + P.Height), GroundColor(P.Ground));
    for L := 0 to P.LineCount - 1 do
    begin
      Ln := P.Lines[L];
      Top := Y + P.Top + Ln.Top;
      if (Top > Clip.Bottom) or (Top + Ln.Height < Clip.Top) then Continue;
      Base := Top + Ln.Ascent;
      for K := Ln.First to Ln.First + Ln.Count - 1 do
      begin
        F := P.Frags[K];
        Run := P.Runs[F.Run];
        FView.UseFont(DC, Run.Font);
        FontTop := Base - FView.FAscents[Run.Font];
        { inline code: its own ground round the text - or, in a scheme that gives it, its colour alone }
        Col := ToneColor(Run.Tone);
        if (Run.Ground = kgCode) and (AiPaintScheme <> nil) and (AiPaintScheme^.InlineCode <> clNone) then
          Col := AiPaintScheme^.InlineCode
        else if (Run.Ground <> kgNone) and (Run.Ground <> P.Ground) then
          KitFillRect(DC, Rect(X + F.X - FView.Px(2), FontTop - FView.Px(1), X + F.X + F.W + FView.Px(2),
            FontTop + FView.FHeights[Run.Font] + FView.Px(1)), GroundColor(Run.Ground));
        DrawTextAt(DC, X + F.X, FontTop, Run.Text, F.Start + 1, F.Len, Col);
        if Run.Link >= 0 then
        begin
          { the link's underline under its text, not its spaces after it }
          N := F.Len;
          while (N > 0) and (Run.Text[F.Start + N] = ' ') do Dec(N);
          KitFillRect(DC, Rect(X + F.X, Base + 1, X + F.X + TextSize(DC, Run.Text, F.Start + 1, N), Base + 2), Col);
        end;
        { a find's marks, then the selected characters over it }
        A := P.Start + F.Pos;
        B := A + F.Len;
        for M := 0 to High(FMarks) do Over(FMarks[M].X, FMarks[M].Y, KitBlend(clHighlight, clWindow, 25), Col);
        Over(SelFrom, SelTo, clHighlight, clHighlightText);
      end;
    end;
  end;
end;

function TAiLayout.ParaAtY(Y: Integer): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to FParas.Count - 1 do
  begin
    Result := I;
    if Y < Paras[I].Top + Paras[I].Height then Exit;
  end;
end;

function TAiLayout.PosInFrag(P: TAiPara; const F: TAiFrag; X: Integer): Integer;
var
  DC: HDC;
  Dx: array of Integer;
  Fit, I, Prev: Integer;
  Sz: TSize;
begin
  Result := 0;
  if (F.Len <= 0) or (X <= F.X) then Exit;
  DC := FView.UseFont(0, P.Runs[F.Run].Font);
  SetLength(Dx, F.Len);
  Fit := 0;
  if not GetTextExtentExPointW(DC, @P.Runs[F.Run].Text[F.Start + 1], F.Len, MaxInt, @Fit, @Dx[0], Sz) then Exit;
  Prev := 0;
  for I := 0 to F.Len - 1 do
  begin
    if X - F.X < (Prev + Dx[I]) div 2 then
    begin
      Result := I;
      Exit;
    end;
    Prev := Dx[I];
  end;
  Result := F.Len;
end;

function TAiLayout.PosAt(X, Y: Integer): Integer;
var
  I, L, K: Integer;
  P: TAiPara;
  Ln: TAiLine;
begin
  Result := 0;
  I := ParaAtY(Y);
  if I < 0 then Exit;
  P := Paras[I];
  if Y < P.Top then
  begin
    Result := P.Start;
    Exit;
  end;
  if P.LineCount = 0 then
  begin
    Result := P.Start;
    Exit;
  end;
  L := P.LineCount - 1;
  for K := 0 to P.LineCount - 1 do
    if Y < P.Top + P.Lines[K].Top + P.Lines[K].Height then
    begin
      L := K;
      Break;
    end;
  if Y >= P.Top + P.Height then L := P.LineCount - 1;
  Ln := P.Lines[L];
  if Ln.Count = 0 then
  begin
    Result := P.Start;
    Exit;
  end;
  for K := Ln.First to Ln.First + Ln.Count - 1 do
    if X < P.Frags[K].X + P.Frags[K].W then
    begin
      Result := P.Start + P.Frags[K].Pos + PosInFrag(P, P.Frags[K], X);
      Exit;
    end;
  K := Ln.First + Ln.Count - 1;
  Result := P.Start + P.Frags[K].Pos + P.Frags[K].Len;
  { past a wrapped line's end: before its trailing space, on that line }
  if (L < P.LineCount - 1) and (Result > P.Start) then Dec(Result);
end;

function TAiLayout.LinkAt(X, Y: Integer): Integer;
var
  I, L, K: Integer;
  P: TAiPara;
  Ln: TAiLine;
begin
  Result := -1;
  I := ParaAtY(Y);
  if I < 0 then Exit;
  P := Paras[I];
  if (Y < P.Top) or (Y >= P.Top + P.Height) then Exit;
  for L := 0 to P.LineCount - 1 do
  begin
    Ln := P.Lines[L];
    if (Y < P.Top + Ln.Top) or (Y >= P.Top + Ln.Top + Ln.Height) then Continue;
    for K := Ln.First to Ln.First + Ln.Count - 1 do
      if (X >= P.Frags[K].X) and (X < P.Frags[K].X + P.Frags[K].W) then
      begin
        Result := P.Runs[P.Frags[K].Run].Link;
        Exit;
      end;
  end;
end;

function TAiLayout.LinkRect(I: Integer; out R: TRect): Boolean;
var
  N, L, K: Integer;
  P: TAiPara;
begin
  Result := False;
  for N := 0 to FParas.Count - 1 do
  begin
    P := Paras[N];
    for L := 0 to P.LineCount - 1 do
      for K := P.Lines[L].First to P.Lines[L].First + P.Lines[L].Count - 1 do
        if P.Runs[P.Frags[K].Run].Link = I then
        begin
          R := Rect(P.Frags[K].X, P.Top + P.Lines[L].Top, P.Frags[K].X + P.Frags[K].W,
            P.Top + P.Lines[L].Top + P.Lines[L].Height);
          Result := True;
          Exit;
        end;
  end;
end;

function TAiLayout.TextLength: Integer;
begin
  if FParas.Count = 0 then Result := 0
  else
  begin
    Number;
    Result := Paras[FParas.Count - 1].Start + Paras[FParas.Count - 1].Len;
  end;
end;

function TAiLayout.TextOf(From, Upto: Integer): WideString;
var
  I, A, B: Integer;
  P: TAiPara;
  S: WideString;
begin
  Result := '';
  Number;
  for I := 0 to FParas.Count - 1 do
  begin
    P := Paras[I];
    if P.Start + P.Len < From then Continue;
    if P.Start > Upto then Break;
    if P.Start + P.Len + 1 <= From then Continue;
    A := From - P.Start;
    if A < 0 then A := 0;
    B := Upto - P.Start;
    S := P.Text;
    if B > Length(S) then B := Length(S);
    if B > A then Result := Result + Copy(S, A + 1, B - A);
    { the break after it, when the range goes past it }
    if Upto > P.Start + P.Len then Result := Result + #13#10;
  end;
end;

function TAiLayout.Text: WideString;
begin
  Result := TextOf(0, TextLength);
end;

function TAiLayout.FlatText: WideString;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to FParas.Count - 1 do Result := Result + Paras[I].Text + #13;
end;

function TAiLayout.PosTop(Pos: Integer): Integer;
var
  I, L: Integer;
  P: TAiPara;
  Ln: TAiLine;
begin
  Result := 0;
  Number;
  for I := 0 to FParas.Count - 1 do
  begin
    P := Paras[I];
    if Pos > P.Start + P.Len then Continue;
    Result := P.Top;
    for L := 0 to P.LineCount - 1 do
    begin
      Ln := P.Lines[L];
      if (Ln.Count > 0) and (Pos - P.Start < P.Frags[Ln.First + Ln.Count - 1].Pos +
        P.Frags[Ln.First + Ln.Count - 1].Len) then
      begin
        Result := P.Top + Ln.Top;
        Exit;
      end;
    end;
    Exit;
  end;
end;

function TAiLayout.NaturalWidth: Integer;
var
  I, L: Integer;
  P: TAiPara;
  Ln: TAiLine;
begin
  Result := 0;
  Measure(MaxInt div 4);
  for I := 0 to FParas.Count - 1 do
  begin
    P := Paras[I];
    for L := 0 to P.LineCount - 1 do
    begin
      Ln := P.Lines[L];
      if Ln.Count = 0 then Continue;
      with P.Frags[Ln.First + Ln.Count - 1] do
        if X + W > Result then Result := X + W;
    end;
  end;
end;

procedure TAiLayout.AddMark(From, Upto: Integer);
begin
  SetLength(FMarks, Length(FMarks) + 1);
  FMarks[High(FMarks)] := Point(From, Upto);
end;

procedure TAiLayout.ClearMarks;
begin
  FMarks := nil;
end;

{ ---------------------------------------------------------------- TAiViewBlock }

constructor TAiViewBlock.Create(AView: TAiBlockView; AParent: TAiViewBlock; AStyle: TAiBlockStyle);
begin
  inherited Create;
  FView := AView;
  FParent := AParent;
  FStyle := AStyle;
  FExpanded := AStyle <> ksRow;
  if AParent = nil then FSpaceBefore := BlockGap else FSpaceBefore := 2;
end;

destructor TAiViewBlock.Destroy;
var
  I: Integer;
begin
  if FChildren <> nil then
    for I := 0 to FChildren.Count - 1 do TObject(FChildren[I]).Free;
  FChildren.Free;
  FHeader.Free;
  FBody.Free;
  if FCells <> nil then
    for I := 0 to FCells.Count - 1 do TObject(FCells[I]).Free;
  FCells.Free;
  inherited;
end;

procedure TAiViewBlock.MakeTable(Columns: Integer);
begin
  if Columns < 1 then Columns := 1;
  FColumns := Columns;
  if FCells = nil then FCells := TList.Create;
end;

function TAiViewBlock.AddCell: TAiLayout;
begin
  Result := TAiLayout.Create(FView);
  FCells.Add(Result);
  FMeasured := False;
end;

function TAiViewBlock.CellCount: Integer;
begin
  if FCells = nil then Result := 0 else Result := FCells.Count;
end;

function TAiViewBlock.Cell(I: Integer): TAiLayout;
begin
  Result := TAiLayout(FCells[I]);
end;

function TAiViewBlock.LayoutCount: Integer;
begin
  Result := 2 + CellCount;
end;

function TAiViewBlock.Layout(I: Integer): TAiLayout;
begin
  case I of
    0: Result := FHeader;
    1: Result := FBody;
  else
    Result := Cell(I - 2);
  end;
end;

function TAiViewBlock.TableShown: Boolean;
begin
  Result := (FColumns > 0) and (CellCount > 0) and ((FStyle <> ksRow) or FExpanded);
end;

{ the table laid out at X, Y within MaxW: each column as wide as its widest cell's text, the wide ones narrowed in
  proportion when they do not fit; each row as high as its highest cell; its height }
function TAiViewBlock.LayTable(X, Y, MaxW: Integer): Integer;
var
  Rows, R, C, I, PadX, PadY, Total, Fair, Fixed, WideSum, Left, H, CellH: Integer;
  Natural, Widths: array of Integer;
begin
  Rows := (CellCount + FColumns - 1) div FColumns;
  PadX := FView.Px(6);
  PadY := FView.Px(3);
  SetLength(Natural, FColumns);
  SetLength(Widths, FColumns);
  for C := 0 to FColumns - 1 do Natural[C] := FView.Px(24);
  for I := 0 to CellCount - 1 do
  begin
    C := I mod FColumns;
    H := Cell(I).NaturalWidth + PadX * 2 + 1;
    if H > Natural[C] then Natural[C] := H;
  end;
  Total := 0;
  for C := 0 to FColumns - 1 do Inc(Total, Natural[C]);
  for C := 0 to FColumns - 1 do Widths[C] := Natural[C];
  if Total > MaxW then
  begin
    { the columns narrower than a fair share keep their width; the others share what is left }
    Fair := MaxW div FColumns;
    Fixed := 0;
    WideSum := 0;
    for C := 0 to FColumns - 1 do
      if Natural[C] <= Fair then Inc(Fixed, Natural[C]) else Inc(WideSum, Natural[C]);
    for C := 0 to FColumns - 1 do
      if (Natural[C] > Fair) and (WideSum > 0) then
      begin
        Widths[C] := Int64(MaxW - Fixed) * Natural[C] div WideSum;
        if Widths[C] < FView.Px(24) then Widths[C] := FView.Px(24);
      end;
  end;
  SetLength(FColX, FColumns + 1);
  FColX[0] := X;
  for C := 0 to FColumns - 1 do FColX[C + 1] := FColX[C] + Widths[C];
  SetLength(FRowY, Rows + 1);
  SetLength(FCellRects, CellCount);
  FRowY[0] := Y;
  for R := 0 to Rows - 1 do
  begin
    H := FView.FontHeight(kfText);
    for C := 0 to FColumns - 1 do
    begin
      I := R * FColumns + C;
      if I >= CellCount then Break;
      Left := FColX[C] + 1 + PadX;
      CellH := Cell(I).Measure(FColX[C + 1] - Left - PadX);
      if CellH > H then H := CellH;
      FCellRects[I] := Rect(Left, FRowY[R] + 1 + PadY, FColX[C + 1] - PadX, 0);
    end;
    FRowY[R + 1] := FRowY[R] + H + PadY * 2 + 1;
    for C := 0 to FColumns - 1 do
      if R * FColumns + C < CellCount then FCellRects[R * FColumns + C].Bottom := FRowY[R + 1] - PadY;
  end;
  Result := FRowY[Rows] - Y + 1;
end;

{ the table: the header's ground, the lines between the cells and round them, the cells' text (a selection's too) }
procedure TAiViewBlock.PaintTable(DC: HDC; OX, OY: Integer; const Clip: TRect);
var
  I, From, Upto, Last: Integer;
  R: TRect;
begin
  Last := High(FRowY);
  if (FHeaderRows > 0) and (FHeaderRows <= Last) then
    KitFillRect(DC, Rect(OX + FColX[0], OY + FRowY[0], OX + FColX[High(FColX)], OY + FRowY[FHeaderRows]),
      GroundColor(kgHeader));
  for I := 0 to High(FColX) do
    KitFillRect(DC, Rect(OX + FColX[I], OY + FRowY[0], OX + FColX[I] + 1, OY + FRowY[Last] + 1), LineColor);
  for I := 0 to Last do
    KitFillRect(DC, Rect(OX + FColX[0], OY + FRowY[I], OX + FColX[High(FColX)] + 1, OY + FRowY[I] + 1), LineColor);
  for I := 0 to CellCount - 1 do
  begin
    R := FCellRects[I];
    OffsetRect(R, OX, OY);
    if (R.Top > Clip.Bottom) or (R.Bottom < Clip.Top) then Continue;
    FView.SelRange(Cell(I), From, Upto);
    Cell(I).Paint(DC, R.Left, R.Top, R.Left, R.Right, Clip, From, Upto);
  end;
end;

function TAiViewBlock.Header: TAiLayout;
begin
  if FHeader = nil then FHeader := TAiLayout.Create(FView);
  Result := FHeader;
end;

function TAiViewBlock.Body: TAiLayout;
begin
  if FBody = nil then FBody := TAiLayout.Create(FView);
  Result := FBody;
end;

function TAiViewBlock.HasHeader: Boolean;
begin
  Result := (FHeader <> nil) and not FHeader.IsEmpty;
end;

function TAiViewBlock.HasBody: Boolean;
begin
  Result := (FBody <> nil) and not FBody.IsEmpty;
end;

function TAiViewBlock.AddChild(AStyle: TAiBlockStyle): TAiViewBlock;
begin
  if FChildren = nil then FChildren := TList.Create;
  Result := TAiViewBlock.Create(FView, Self, AStyle);
  FChildren.Add(Result);
  Changed;
end;

function TAiViewBlock.GetChild(I: Integer): TAiViewBlock;
begin
  Result := TAiViewBlock(FChildren[I]);
end;

function TAiViewBlock.GetChildCount: Integer;
begin
  if FChildren = nil then Result := 0 else Result := FChildren.Count;
end;

function TAiViewBlock.GetButtonCount: Integer;
begin
  Result := Length(FButtons);
end;

procedure TAiViewBlock.AddButton(const Caption: WideString; Id: Integer; Primary: Boolean);
var
  N: Integer;
begin
  N := Length(FButtons);
  SetLength(FButtons, N + 1);
  FButtons[N].Caption := Caption;
  FButtons[N].Id := Id;
  FButtons[N].Primary := Primary;
  Changed;
end;

procedure TAiViewBlock.ClearButtons;
begin
  if Length(FButtons) = 0 then Exit;
  SetLength(FButtons, 0);
  Changed;
end;

function TAiViewBlock.ButtonRect(I: Integer): TRect;
begin
  if (I >= 0) and (I <= High(FButtons)) then Result := FButtons[I].R else Result := Rect(0, 0, 0, 0);
end;

function TAiViewBlock.ButtonCaption(I: Integer): WideString;
begin
  if (I >= 0) and (I <= High(FButtons)) then Result := FButtons[I].Caption else Result := '';
end;

procedure TAiViewBlock.AddAction(const Caption: WideString; Id: Integer);
var
  N: Integer;
begin
  N := Length(FActions);
  SetLength(FActions, N + 1);
  FActions[N].Caption := Caption;
  FActions[N].Id := Id;
end;

procedure TAiViewBlock.ClearActions;
begin
  SetLength(FActions, 0);
end;

function TAiViewBlock.CanToggle: Boolean;
begin
  Result := (FStyle = ksRow) and (HasBody or (ChildCount > 0));
end;

procedure TAiViewBlock.Changed;
var
  B: TAiViewBlock;
begin
  B := Self;
  while B <> nil do
  begin
    B.FMeasured := False;
    B := B.FParent;
  end;
  if FView <> nil then FView.BlockChanged(Self);
end;

{ where the body's text begins, relative to the block: inside its frame when it has one }
function TAiViewBlock.BodyLeft: Integer;
begin
  Result := FBodyX;
  if FBodyFramed then Inc(Result, FView.Px(BoxPad));
end;

{ the block, its texts and its children measured and laid out again at the next layout (other fonts) }
procedure TAiViewBlock.Remeasure;
var
  I: Integer;
begin
  FMeasured := False;
  if FHeader <> nil then FHeader.FWidth := -1;
  if FBody <> nil then FBody.FWidth := -1;
  for I := 0 to ChildCount - 1 do Children[I].Remeasure;
end;

procedure TAiViewBlock.SetExpanded(Value: Boolean);
begin
  if Value = FExpanded then Exit;
  FExpanded := Value;
  Changed;
end;

procedure TAiViewBlock.SetGlyph(Value: TAiGlyph);
begin
  if Value = FGlyph then Exit;
  FGlyph := Value;
  if FView <> nil then FView.Invalidate;
end;

function TAiViewBlock.MarkerShown: Boolean;
begin
  Result := (FMarker <> kmNone) and (FStyle in [ksPlain, ksCard, ksCode]) and (FView <> nil) and FView.FMarkers;
end;

procedure TAiViewBlock.SetMarker(Value: TAiMarker);
begin
  if Value = FMarker then Exit;
  FMarker := Value;
  Changed;
end;

{ the view's marks (Markers) on the block at OX, OY: a row's corner before its result's first line - under its state's
  dot -, a plain block's or a card's mark before its first line }
{ where a mark beside L's first line has its middle, L laid out at Y: the line's middle; without a line, half a line
  below Y }
function TAiViewBlock.MarkMiddle(L: TAiLayout; Y: Integer): Integer;
var
  M: Integer;
begin
  M := -1;
  if L <> nil then M := L.FirstLineMiddle;
  if M >= 0 then Result := Y + M
  else Result := Y + FView.FontHeight(kfText) div 2;
end;

procedure TAiViewBlock.PaintMarks(DC: HDC; OX, OY: Integer);
var
  S, X, Y, Top: Integer;
begin
  if not FView.FMarkers then Exit;
  S := FView.FontHeight(kfText);
  if (FStyle = ksRow) and BodyShown then
  begin
    if FBodyFramed then Top := OY + FBox.Top else Top := OY + FBodyY;
    X := OX + FView.Px(RowToggleW) + S div 2;
    Y := MarkMiddle(FBody, OY + FBodyY);
    KitDrawLines(DC, [Point(X, Top), Point(X, Y), Point(X + FView.Px(8), Y)], ToneColor(ktGrey), FView.Px(1));
  end
  else if MarkerShown and (FMarker <> kmBlank) then
  begin
    { before the text; a code block's before its box }
    if FStyle = ksCode then X := OX + FBox.Left - FView.Px(RowGlyphW) else X := OX + Inset.Left - FView.Px(RowGlyphW);
    if HasHeader then Y := MarkMiddle(FHeader, OY + FHeadY) else Y := MarkMiddle(FBody, OY + FBodyY);
    if FMarker = kmBullet then DrawDot(DC, X + S div 2, Y, S div 5, ToneColor(ktText), True, 1)
    else KitDrawChevron(DC, X, Y - S div 2, S, False, ToneColor(ktGrey), FView.Px(1));
  end;
end;

function TAiViewBlock.BodyShown: Boolean;
begin
  Result := HasBody and ((FStyle <> ksRow) or FExpanded);
end;

function TAiViewBlock.ChildrenShown: Boolean;
begin
  Result := (ChildCount > 0) and ((FStyle <> ksRow) or FExpanded);
end;

{ the space inside the block's chrome round what it holds (each line's capitals lie in its middle: equal padding
  centres them) }
function TAiViewBlock.Inset: TRect;
begin
  case FStyle of
    ksCard: Result := Rect(FView.Px(CardPadX), FView.Px(CardPadY), FView.Px(CardPadX), FView.Px(CardPadY));
    ksAlert: Result := Rect(FView.Px(12), FView.Px(6), FView.Px(8), FView.Px(6));
    ksCode: Result := Rect(FView.Px(8), 0, FView.Px(8), FView.Px(6));
  else
    Result := Rect(0, 0, 0, 0);
  end;
  { the mark's column before the text (TAiMarker) - a code block's before its box (Measure: FBox) }
  if MarkerShown then
    if FStyle in [ksPlain, ksCode] then Inc(Result.Left, FView.Px(RowToggleW + RowGlyphW))
    else Inc(Result.Left, FView.Px(RowGlyphW));
end;

{ the buttons from X, Y on within MaxW, in a row (wrapped) or a column; the height they take }
function TAiViewBlock.LayButtons(X, Y, MaxW: Integer): Integer;
var
  I, BX, BY, W, H, Widest, Total: Integer;
  DC: HDC;
  Column: Boolean;
begin
  Result := 0;
  if Length(FButtons) = 0 then Exit;
  DC := FView.UseFont(0, kfText);
  { the chips, ChipGap apart }
  H := FView.ChipHeight;
  BX := X;
  BY := Y;
  Widest := 0;
  Total := 0;
  { each chip's width (kept in its rectangle until it is placed), the widest's for a column, all of them in a row }
  for I := 0 to High(FButtons) do
  begin
    W := TextSize(DC, FButtons[I].Caption, 1, Length(FButtons[I].Caption)) + FView.Px(ChipPadX) * 2;
    FButtons[I].R := Rect(0, 0, W, 0);
    if W > Widest then Widest := W;
    if I > 0 then Inc(Total, FView.Px(ChipGap));
    Inc(Total, W);
  end;
  Column := (FButtonPlace = kbColumn) or ((FButtonPlace = kbAuto) and (Total > MaxW));
  for I := 0 to High(FButtons) do
  begin
    W := FButtons[I].R.Right;
    if Column then
    begin
      FButtons[I].R := Rect(X, BY, X + Widest, BY + H);
      Inc(BY, H + FView.Px(ChipGap));
    end
    else
    begin
      if (BX > X) and (BX + W > X + MaxW) then
      begin
        BX := X;
        Inc(BY, H + FView.Px(ChipGap));
      end;
      FButtons[I].R := Rect(BX, BY, BX + W, BY + H);
      Inc(BX, W + FView.Px(ChipGap));
    end;
  end;
  if Column then Result := BY - Y - FView.Px(ChipGap)
  else Result := BY + H - Y;
end;

{ Buttons laid out as small buttons from Right to the left, Top to Bottom high, 2 px apart; the left edge of the last }
function LayRightToLeft(View: TAiBlockView; var Buttons: array of TAiButton; Right, Top, Bottom: Integer): Integer;
var
  I, W: Integer;
  DC: HDC;
begin
  DC := View.UseFont(0, kfSmall);
  Result := Right;
  for I := High(Buttons) downto 0 do
  begin
    W := TextSize(DC, Buttons[I].Caption, 1, Length(Buttons[I].Caption)) + View.Px(12);
    Buttons[I].R := Rect(Result - W, Top, Result, Bottom);
    Dec(Result, W + View.Px(2));
  end;
end;

function TAiViewBlock.Measure(Width: Integer): Integer;
var
  In_: TRect;
  Y, X, W, I, BandH, Rx, BodyW: Integer;
  C: TAiViewBlock;
begin
  if FMeasured and (FWidth = Width) then
  begin
    Result := FHeight;
    Exit;
  end;
  FWidth := Width;
  In_ := Inset;
  X := In_.Left;
  W := Width - In_.Left - In_.Right;
  if W < 1 then W := 1;
  Y := In_.Top;
  FRowH := 0;
  case FStyle of
    ksRow:
      begin
        FHeadX := FView.Px(RowToggleW) + FView.Px(RowGlyphW);
        FHeadY := FView.Px(2);
        FRowH := FView.FontHeight(kfText) + FView.Px(4);
        if HasHeader then
        begin
          Header.Measure(W - FHeadX);
          if Header.Height + FView.Px(4) > FRowH then FRowH := Header.Height + FView.Px(4);
        end;
        Y := FRowH;
        FBodyX := FHeadX;
        FChildX := FView.Px(ChildIndent);
      end;
    ksCode:
      begin
        { the band: the header at its left, the buttons at its right }
        { the frame's top line, then the band's ground }
        BandH := 1 + FView.CapsBoxHeight(kfSmall, FView.Px(10) - 1);
        Rx := LayRightToLeft(FView, FButtons, Width - FView.Px(6), 1 + FView.Px(3), BandH - FView.Px(3));
        FHeadX := X;
        FHeadY := FView.CapsTextTop(Rect(0, 1, 0, BandH), kfSmall);
        if HasHeader then Header.Measure(Rx - FHeadX);
        FRowH := BandH;
        Y := BandH + FView.Px(6);
        FBodyX := X;
        FChildX := X;
      end;
  else
    begin
      FHeadX := X;
      FHeadY := Y;
      if HasHeader then
      begin
        Header.Measure(W);
        Inc(Y, Header.Height);
        if HasBody or (Length(FButtons) > 0) then Inc(Y, FView.Px(4));
      end;
      FBodyX := X;
      FChildX := X;
    end;
  end;
  BodyW := Width - FBodyX - In_.Right;
  if FBodyFramed then Dec(BodyW, FView.Px(BoxPad) * 2);
  if BodyW < 1 then BodyW := 1;
  if BodyShown then
  begin
    if FBodyFramed then
    begin
      Inc(Y, FView.Px(2));
      FBox := Rect(FBodyX, Y, Width - In_.Right, 0);
      Inc(Y, FView.Px(BoxPad));
      FBodyY := Y;
      Inc(Y, Body.Measure(BodyW) + FView.Px(BoxPad));
      FBox.Bottom := Y;
      Inc(Y, FView.Px(2));
    end
    else
    begin
      FBodyY := Y;
      Inc(Y, Body.Measure(BodyW));
    end;
  end;
  if TableShown then
  begin
    if BodyShown and not Body.IsEmpty then Inc(Y, FView.Px(6));
    Inc(Y, LayTable(FBodyX, Y, Width - FBodyX - In_.Right));
  end;
  if (FStyle <> ksCode) and (Length(FButtons) > 0) then
  begin
    if BodyShown then Inc(Y, FView.Px(8));
    Inc(Y, LayButtons(FBodyX, Y, Width - FBodyX - In_.Right));
  end;
  if ChildrenShown then
    for I := 0 to ChildCount - 1 do
    begin
      C := Children[I];
      Inc(Y, FView.Px(C.FSpaceBefore));
      C.FTop := Y;
      Inc(Y, C.Measure(Width - FChildX));
    end;
  Inc(Y, In_.Bottom);
  { a code block's box: after the mark's column (Inset), its text 8 px inside it }
  if FStyle = ksCode then FBox := Rect(In_.Left - FView.Px(8), 0, Width, Y);
  FHeight := Y;
  FMeasured := True;
  Result := FHeight;
end;

procedure DrawChip(DC: HDC; View: TAiBlockView; const R: TRect; const Caption: WideString; Font: TAiFont;
  Primary, Hot, Down: Boolean);
var
  Ground, Text: TColor;
  W, TX, TY: Integer;
begin
  if Primary then
  begin
    if Hot then Ground := KitBlend(clHighlight, clWindowText, 85) else Ground := KitColor(clHighlight);
    KitFillRect(DC, R, Ground);
    Text := ToneColor(ktLight);
  end
  else
  begin
    if Hot or Down then KitDrawAccent(DC, R, clWindow, Down)
    else
    begin
      KitFillRect(DC, R, clWindow);
      KitFrameRect(DC, R, LineColor);
    end;
    Text := ToneColor(ktText);
  end;
  View.UseFont(DC, Font);
  W := TextSize(DC, Caption, 1, Length(Caption));
  TX := R.Left + (R.Right - R.Left - W) div 2;
  TY := View.CapsTextTop(R, Font);
  SetBkMode(DC, TRANSPARENT);
  DrawTextAt(DC, TX, TY, Caption, 1, Length(Caption), Text);
end;

{ a small button of grey text (a code block's band, the actions over a block) on Ground: its accent box while the
  pointer is over it }
procedure DrawSmallButton(DC: HDC; View: TAiBlockView; const R: TRect; const Caption: WideString; Ground: TColor;
  Hot, Down: Boolean);
begin
  if Hot then KitDrawAccent(DC, R, Ground, Down);
  View.UseFont(DC, kfSmall);
  SetBkMode(DC, TRANSPARENT);
  DrawTextAt(DC, R.Left + View.Px(6), View.CapsTextTop(R, kfSmall), Caption, 1, Length(Caption), ToneColor(ktGrey));
end;

procedure TAiViewBlock.Paint(DC: HDC; OX, OY: Integer; const Clip: TRect);
var
  R: TRect;
  I, From, Upto, S, GY: Integer;
  C: TAiViewBlock;
  Hot, Down: Boolean;
begin
  if (OY > Clip.Bottom) or (OY + FHeight < Clip.Top) then Exit;
  R := Rect(OX, OY, OX + FWidth, OY + FHeight);
  case FStyle of
    ksCard:
      begin
        KitFillRect(DC, R, GroundColor(kgCard));
        { a scheme's card is a band of its ground, unframed }
        if (AiPaintScheme = nil) or (AiPaintScheme^.Card = clNone) then
          KitFrameRect(DC, R, KitBlend(clBtnShadow, clWindow, 70));
      end;
    ksAlert:
      begin
        KitFillRect(DC, R, KitBlend(clRed, clWindow, 7));
        KitFillRect(DC, Rect(R.Left, R.Top, R.Left + FView.Px(3), R.Bottom), ToneColor(ktError));
      end;
    ksCode:
      begin
        R.Left := OX + FBox.Left;
        KitFillRect(DC, R, GroundColor(kgCode));
        KitFillRect(DC, Rect(R.Left, R.Top, R.Right, R.Top + FRowH), GroundColor(kgHeader));
        KitFrameRect(DC, R, LineColor);
      end;
    ksRow:
      begin
        S := FView.FontHeight(kfText);
        { the chevron and the glyph in the square of a line's height, on the header's first line's middle }
        GY := MarkMiddle(FHeader, OY + FHeadY) - S div 2;
        if CanToggle then KitDrawChevron(DC, OX, GY, S, FExpanded, ToneColor(ktGrey), FView.Px(1));
        DrawGlyph(DC, FGlyph, OX + FView.Px(RowToggleW), GY, S, FView.FSpin, FView.Px(2), FView.FMarkers);
      end;
  end;
  { a card's text in its scheme's card text (ToneColor) }
  CardNow := FStyle = ksCard;
  if HasHeader then
  begin
    FView.SelRange(FHeader, From, Upto);
    FHeader.Paint(DC, OX + FHeadX, OY + FHeadY, OX, OX + FWidth, Clip, From, Upto);
  end;
  if BodyShown then
  begin
    if FBodyFramed then
    begin
      KitFillRect(DC, Rect(OX + FBox.Left, OY + FBox.Top, OX + FBox.Right, OY + FBox.Bottom), GroundColor(kgCode));
      KitFrameRect(DC, Rect(OX + FBox.Left, OY + FBox.Top, OX + FBox.Right, OY + FBox.Bottom), LineColor);
    end;
    FView.SelRange(FBody, From, Upto);
    if FBodyFramed then
      FBody.Paint(DC, OX + BodyLeft, OY + FBodyY, OX + FBox.Left + 1, OX + FBox.Right - 1, Clip, From, Upto)
    else
      FBody.Paint(DC, OX + BodyLeft, OY + FBodyY, OX + FBodyX, OX + FWidth - Inset.Right, Clip, From, Upto);
  end;
  if TableShown then PaintTable(DC, OX, OY, Clip);
  CardNow := False;
  PaintMarks(DC, OX, OY);
  for I := 0 to High(FButtons) do
  begin
    Hot := FView.IsHot(khButton, Self, I, Down);
    R := FButtons[I].R;
    OffsetRect(R, OX, OY);
    if FStyle = ksCode then DrawSmallButton(DC, FView, R, FButtons[I].Caption, GroundColor(kgHeader), Hot, Down)
    else DrawChip(DC, FView, R, FButtons[I].Caption, kfText, FButtons[I].Primary, Hot, Down);
  end;
  if ChildrenShown then
    for I := 0 to ChildCount - 1 do
    begin
      C := Children[I];
      C.Paint(DC, OX + FChildX, OY + C.FTop, Clip);
    end;
end;

{ ---------------------------------------------------------------- TAiBlockView }

constructor TAiBlockView.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := ControlStyle - [csSetCaption] + [csOpaque, csCaptureMouse, csClickEvents];
  ParentColor := False;
  Color := clWindow;
  TabStop := True;
  Width := 200;
  Height := 150;
  FBlocks := TList.Create;
  FParts := TList.Create;
  FMatches := TList.Create;
  FFindIndex := -1;
  FFollow := True;
  FCodeFontName := DesignCodeFont;
  FCodeFontSize := 10;
  FWorkHint := 'Esc to stop';
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 90;
  FTimer.OnTimer := TimerTick;
  FBar := TAiScrollBar.Create(Self);
  FBar.OnScroll := BarScroll;
end;

destructor TAiBlockView.Destroy;
var
  I: Integer;
begin
  FBar.Free;
  for I := 0 to FParts.Count - 1 do TObject(FParts[I]).Free;
  FParts.Free;
  ForgetMatches;
  FMatches.Free;
  for I := 0 to FBlocks.Count - 1 do TObject(FBlocks[I]).Free;
  FBlocks.Free;
  FreeFonts;
  if FDC <> 0 then DeleteDC(FDC);
  inherited;
end;

procedure TAiBlockView.CreateParams(var Params: TCreateParams);
begin
  inherited;
  Params.WindowClass.style := Params.WindowClass.style and not (CS_HREDRAW or CS_VREDRAW);
end;

{ a new window takes the editor's font as it is now: the notice of a change does not reach a window that did not
  exist }
procedure TAiBlockView.CreateWnd;
var
  Name: string;
  Size: Integer;
begin
  inherited;
  KitViewCodeFont(Self, Name, Size);
  SetCodeFont(Name, Size);
  UpdateScrollBar;
end;

procedure TAiBlockView.FreeFonts;
var
  F: TAiFont;
begin
  if FDC <> 0 then SelectObject(FDC, GetStockObject(SYSTEM_FONT));
  for F := Low(TAiFont) to High(TAiFont) do
    if FFonts[F] <> 0 then
    begin
      DeleteObject(FFonts[F]);
      FFonts[F] := 0;
    end;
  FFontsMade := False;
end;

{ The fonts: all of them the code editor's - its name and size (KitCodeFont), at the view's font's pixels per inch
  (the monitor's DPI) -, bold, italic, larger or smaller. A bitmap font has no bullets, arrows or dashes, and GDI
  substitutes none: Consolas in its place }
procedure TAiBlockView.MakeFonts;
var
  LF, Base: TLogFont;
  F: TAiFont;
  Ppi: Integer;
  TM: TTextMetric;
  Old: HGDIOBJ;
  Probe: HFONT;
begin
  FreeFonts;
  if FDC = 0 then FDC := CreateCompatibleDC(0);
  FillChar(Base, SizeOf(Base), 0);
  GetObject(Font.Handle, SizeOf(Base), @Base);
  if (Base.lfHeight <> 0) and (Font.Size <> 0) then Ppi := MulDiv(Abs(Base.lfHeight), 72, Abs(Font.Size))
  else Ppi := 96;
  Base.lfHeight := -MulDiv(FCodeFontSize, Ppi, 72);
  Base.lfWeight := FW_NORMAL;
  Base.lfItalic := 0;
  Base.lfUnderline := 0;
  Base.lfStrikeOut := 0;
  Base.lfCharSet := DEFAULT_CHARSET;
  Base.lfPitchAndFamily := FIXED_PITCH or FF_MODERN;
  Base.lfQuality := DEFAULT_QUALITY;
  StrPLCopy(Base.lfFaceName, FCodeFontName, High(Base.lfFaceName));
  Probe := CreateFontIndirect(Base);
  Old := SelectObject(FDC, Probe);
  GetTextMetrics(FDC, TM);
  SelectObject(FDC, Old);
  DeleteObject(Probe);
  if TM.tmPitchAndFamily and TMPF_TRUETYPE = 0 then StrPLCopy(Base.lfFaceName, DesignCodeFont, High(Base.lfFaceName));
  for F := Low(TAiFont) to High(TAiFont) do
  begin
    LF := Base;
    case F of
      kfBold: LF.lfWeight := FW_BOLD;
      kfItalic: LF.lfItalic := 1;
      kfHeading:
        begin
          LF.lfWeight := FW_BOLD;
          LF.lfHeight := MulDiv(Base.lfHeight, 115, 100);
        end;
      kfSmall: LF.lfHeight := MulDiv(Base.lfHeight, 90, 100);
      kfTitle:
        begin
          LF.lfWeight := FW_BOLD;
          LF.lfHeight := MulDiv(Base.lfHeight, 150, 100);
        end;
    end;
    FFonts[F] := CreateFontIndirect(LF);
    Old := SelectObject(FDC, FFonts[F]);
    GetTextMetrics(FDC, TM);
    FHeights[F] := TM.tmHeight;
    FAscents[F] := TM.tmAscent;
    KitCapMetrics(FDC, FCapTops[F], FCapHeights[F]);
    SelectObject(FDC, Old);
  end;
  FUnit := FHeights[kfText];
  if FUnit < 8 then FUnit := 16;
  FFontsMade := True;
end;

function TAiBlockView.Px(N: Integer): Integer;
begin
  if not FFontsMade then MakeFonts;
  Result := MulDiv(N, FUnit, 16);
  if (N > 0) and (Result < 1) then Result := 1;
end;

function TAiBlockView.FontHeight(F: TAiFont): Integer;
begin
  if not FFontsMade then MakeFonts;
  Result := FHeights[F];
end;

{ A chip's height: its text's cell and 5 px above and below it, as CapsBoxHeight }
function TAiBlockView.ChipHeight: Integer;
begin
  Result := CapsBoxHeight(kfText, Px(10));
end;

{ the height of a box round a line of F: its cell and Pad, less the pixel that would leave the capitals one pixel
  nearer one edge than the other }
function TAiBlockView.CapsBoxHeight(F: TAiFont; Pad: Integer): Integer;
begin
  if not FFontsMade then MakeFonts;
  Result := FCapHeights[F] + ((FHeights[F] + Pad - FCapHeights[F]) div 2) * 2;
end;

{ the top of a line of F with its ink above the baseline - capitals, ascenders - centred in R, not its cell: the
  internal leading holds no ink, and the descent below the baseline holds ink only for a few letters }
function TAiBlockView.CapsTextTop(const R: TRect; F: TAiFont): Integer;
begin
  if not FFontsMade then MakeFonts;
  Result := KitCapsTextTop(R.Top, R.Bottom, FCapTops[F], FCapHeights[F]);
end;


function TAiBlockView.UseFont(DC: HDC; F: TAiFont): HDC;
begin
  if not FFontsMade then MakeFonts;
  if DC = 0 then DC := FDC;
  SelectObject(DC, FFonts[F]);
  Result := DC;
end;

procedure TAiBlockView.SetCodeFont(const Name: string; Size: Integer);
begin
  if (Name = FCodeFontName) and (Size = FCodeFontSize) and FFontsMade then Exit;
  FCodeFontName := Name;
  FCodeFontSize := Size;
  FontsChanged;
end;

procedure TAiBlockView.CMFontChanged(var Message: TMessage);
begin
  inherited;
  FontsChanged;
end;

{ the pointer is over item Index of Area (Block's; nil: the hovered block's actions), Down: pressed there too }
function TAiBlockView.IsHot(Area: TAiHitArea; Block: TAiViewBlock; Index: Integer; out Down: Boolean): Boolean;
begin
  Result := (FHot.Area = Area) and (FHot.Index = Index) and ((Block = nil) or (FHot.Block = Block));
  Down := Result and (FDown.Area = Area) and (FDown.Index = Index) and ((Block = nil) or (FDown.Block = Block));
end;

{ the fonts made again and every block, child and text laid out in them, once }
procedure TAiBlockView.FontsChanged;
begin
  MakeFonts;
  LayOutAgain;
end;

{ every block, child and text laid out again, once }
procedure TAiBlockView.LayOutAgain;
var
  I: Integer;
begin
  FLaidWidth := -1;
  for I := 0 to FBlocks.Count - 1 do Blocks[I].Remeasure;
  Relayout;
end;

{ painted in its root's scheme (AiSetScheme) }
procedure TAiBlockView.WndProc(var Message: TMessage);
begin
  KitSchemeMessage(Self, Message, BaseWndProc);
end;

procedure TAiBlockView.BaseWndProc(var Message: TMessage);
var
  Name: string;
  Size: Integer;
begin
  { D6 Studio applied its options: the code in the editor's font as it is now }
  if KitIsEditorOptionsMessage(Message.Msg) then
  begin
    KitViewCodeFont(Self, Name, Size);
    SetCodeFont(Name, Size);
  end;
  inherited WndProc(Message);
  { RAD Studio's theme changed: the colours are the theme's when painted }
  if (Message.Msg = CM_SYSCOLORCHANGE) and HandleAllocated then Invalidate;
end;

function TAiBlockView.Add(AStyle: TAiBlockStyle): TAiViewBlock;
begin
  Result := TAiViewBlock.Create(Self, nil, AStyle);
  FBlocks.Add(Result);
  BlockChanged(Result);
end;

procedure TAiBlockView.Remove(Block: TAiViewBlock);
begin
  if FBlocks.Remove(Block) < 0 then Exit;
  ForgetMatches;
  if FHover = Block then FHover := nil;
  ForgetPointer;
  Block.Free;
  FPartsStale := True;
  Relayout;
end;

procedure TAiBlockView.Clear;
var
  I: Integer;
begin
  ForgetMatches;
  for I := 0 to FBlocks.Count - 1 do TObject(FBlocks[I]).Free;
  FBlocks.Clear;
  FHover := nil;
  ForgetPointer;
  FScrollY := 0;
  FFollow := True;
  SetBehind(False);
  FPartsStale := True;
  Relayout;
end;

type
  { an occurrence of a find's text: in Layout (Block's header or body), from Pos, Len characters }
  TAiMatch = class
  public
    Block: TAiViewBlock;
    Layout: TAiLayout;
    Pos, Len: Integer;
  end;

{ the matches forgotten (their blocks may be gone: their marks are cleared by the next find, which walks the blocks) }
procedure TAiBlockView.ForgetMatches;
var
  I: Integer;
begin
  for I := 0 to FMatches.Count - 1 do TObject(FMatches[I]).Free;
  FMatches.Clear;
  FFindIndex := -1;
end;

function TAiBlockView.FindCount: Integer;
begin
  Result := FMatches.Count;
end;

{ every block's marks cleared, folded ones' too }
procedure ClearBlockMarks(B: TAiViewBlock);
var
  I: Integer;
begin
  for I := 0 to B.LayoutCount - 1 do
    if B.Layout(I) <> nil then B.Layout(I).ClearMarks;
  for I := 0 to B.ChildCount - 1 do ClearBlockMarks(B.Children[I]);
end;

procedure TAiBlockView.EndFind;
var
  I: Integer;
begin
  ForgetMatches;
  for I := 0 to FBlocks.Count - 1 do ClearBlockMarks(Blocks[I]);
  Invalidate;
end;

procedure TAiBlockView.Find(const Text: WideString; Step: Integer);
var
  OldLayout: TAiLayout;
  OldPos, I, N: Integer;
  Wanted: WideString;

  procedure Look(B: TAiViewBlock; L: TAiLayout);
  var
    S: WideString;
    P, From: Integer;
    M: TAiMatch;
  begin
    if L = nil then Exit;
    S := WideUpperCase(L.FlatText);
    From := 0;
    repeat
      P := Pos(Wanted, Copy(S, From + 1, MaxInt));
      if P = 0 then Break;
      M := TAiMatch.Create;
      M.Block := B;
      M.Layout := L;
      M.Pos := From + P - 1;
      M.Len := Length(Wanted);
      FMatches.Add(M);
      L.AddMark(M.Pos, M.Pos + M.Len);
      From := M.Pos + M.Len;
    until False;
  end;

  procedure Walk(B: TAiViewBlock);
  var
    K: Integer;
  begin
    for K := 0 to B.LayoutCount - 1 do Look(B, B.Layout(K));
    for K := 0 to B.ChildCount - 1 do Walk(B.Children[K]);
  end;

  { the top of the first block (or its row shown) at the match, in the content's coordinates }
  function MatchTop(M: TAiMatch): Integer;
  var
    B: TAiViewBlock;
    X: Integer;
  begin
    B := M.Block;
    while (B.FParent <> nil) and not B.FParent.ChildrenShown do B := B.FParent;
    if BlockOrigin(B, X, Result) then Inc(Result, FScrollY) else Result := 0;
  end;

begin
  OldLayout := nil;
  OldPos := 0;
  if (FFindIndex >= 0) and (FFindIndex < FMatches.Count) then
  begin
    OldLayout := TAiMatch(FMatches[FFindIndex]).Layout;
    OldPos := TAiMatch(FMatches[FFindIndex]).Pos;
  end;
  EndFind;
  Wanted := WideUpperCase(Text);
  if Wanted = '' then Exit;
  for I := 0 to FBlocks.Count - 1 do Walk(Blocks[I]);
  N := FMatches.Count;
  if N = 0 then Exit;
  FFindIndex := -1;
  if (Step <> 0) and (OldLayout <> nil) then
    for I := 0 to N - 1 do
      if (TAiMatch(FMatches[I]).Layout = OldLayout) and (TAiMatch(FMatches[I]).Pos = OldPos) then
      begin
        FFindIndex := (I + Step + N) mod N;
        Break;
      end;
  if FFindIndex < 0 then
  begin
    { the first from the view's top on, else the first }
    FFindIndex := 0;
    for I := 0 to N - 1 do
      if MatchTop(TAiMatch(FMatches[I])) >= FScrollY then
      begin
        FFindIndex := I;
        Break;
      end;
  end;
  ShowMatch(FFindIndex);
end;

{ match I selected: the rows round it opened, scrolled into view a third from the top when it is out of it }
procedure TAiBlockView.ShowMatch(I: Integer);
var
  M: TAiMatch;
  B: TAiViewBlock;
  K, Y: Integer;
begin
  M := TAiMatch(FMatches[I]);
  BeginUpdate;
  try
    if M.Layout = M.Block.FBody then M.Block.Expanded := True;
    B := M.Block.FParent;
    while B <> nil do
    begin
      B.Expanded := True;
      B := B.FParent;
    end;
  finally
    EndUpdate;
  end;
  BuildParts;
  K := PartIndex(M.Layout);
  if K < 0 then Exit;
  FSelA.Layout := M.Layout;
  FSelA.Pos := M.Pos;
  FSelB.Layout := M.Layout;
  FSelB.Pos := M.Pos + M.Len;
  Y := TAiPart(FParts[K]).Y + M.Layout.PosTop(M.Pos);
  if (Y < FScrollY) or (Y + FontHeight(kfText) > FScrollY + ViewHeight) then SetScroll(Y - ViewHeight div 3);
  Invalidate;
end;

procedure TAiBlockView.ClearSelection;
begin
  FSelA.Layout := nil;
  FSelB.Layout := nil;
end;

{ what the pointer was over, pressed and selected: gone with the blocks it was in }
procedure TAiBlockView.ForgetPointer;
begin
  FHot.Area := khNone;
  FDown.Area := khNone;
  ClearSelection;
end;

function TAiBlockView.BlockCount: Integer;
begin
  Result := FBlocks.Count;
end;

function TAiBlockView.GetBlock(I: Integer): TAiViewBlock;
begin
  Result := TAiViewBlock(FBlocks[I]);
end;

function TAiBlockView.LastBlock: TAiViewBlock;
begin
  if FBlocks.Count = 0 then Result := nil else Result := Blocks[FBlocks.Count - 1];
end;

procedure TAiBlockView.BeginUpdate;
begin
  Inc(FUpdating);
end;

procedure TAiBlockView.EndUpdate;
begin
  if FUpdating > 0 then Dec(FUpdating);
  if FUpdating = 0 then Relayout;
end;

procedure TAiBlockView.BlockChanged(Block: TAiViewBlock);
begin
  FPartsStale := True;
  if FUpdating = 0 then Relayout;
end;

function TAiBlockView.ContentWidth: Integer;
begin
  Result := ClientWidth - Px(MarginX) * 2;
  if Result < Px(40) then Result := Px(40);
end;

function TAiBlockView.WorkHeight: Integer;
begin
  if FWorking then Result := Px(WorkStripH) else Result := 0;
end;

function TAiBlockView.ViewHeight: Integer;
begin
  Result := ClientHeight - WorkHeight;
  if Result < 0 then Result := 0;
end;

function TAiBlockView.MaxScroll: Integer;
begin
  Result := FContentH - ViewHeight;
  if Result < 0 then Result := 0;
end;

function TAiBlockView.AtEnd: Boolean;
begin
  Result := FScrollY >= MaxScroll - 2;
end;

{ the blocks measured for the width (those that changed, all of them for another width), placed one under the other;
  the view at the end while it follows it, else where it was - and the new text box when text came below }
{ the blocks measured for the content width W, one under the other (Place: their tops set); the height of them all,
  the margins included }
function TAiBlockView.LayBlocks(W: Integer; Place: Boolean): Integer;
var
  I: Integer;
  B: TAiViewBlock;
begin
  { under the top line }
  Result := Px(MarginTop) + Ord(FTopLine);
  for I := 0 to FBlocks.Count - 1 do
  begin
    B := Blocks[I];
    if I > 0 then Inc(Result, Px(B.FSpaceBefore));
    if Place then B.FTop := Result;
    Inc(Result, B.Measure(W));
  end;
  if FEvenMargins then Inc(Result, Px(MarginTop)) else Inc(Result, Px(MarginBottom));
end;

procedure TAiBlockView.Relayout;
var
  I, W, OldH: Integer;
begin
  if FUpdating > 0 then Exit;
  W := ContentWidth;
  OldH := FContentH;
  if W <> FLaidWidth then
    for I := 0 to FBlocks.Count - 1 do Blocks[I].FMeasured := False;
  FContentH := LayBlocks(W, True);
  FLaidWidth := W;
  FPartsStale := True;
  if FFollow then FScrollY := MaxScroll
  else
  begin
    if FScrollY > MaxScroll then FScrollY := MaxScroll;
    if FContentH > OldH then SetBehind(True);
  end;
  if AtEnd then
  begin
    FFollow := True;
    SetBehind(False);
  end;
  UpdateScrollBar;
  Invalidate;
  if (FContentH <> OldH) and Assigned(FOnContentResize) then FOnContentResize(Self);
end;

function TAiBlockView.ContentHeightAt(AClientWidth: Integer): Integer;
var
  W: Integer;
begin
  W := AClientWidth - Px(MarginX) * 2;
  if W < Px(40) then W := Px(40);
  Result := LayBlocks(W, False);
  { the blocks measured again for the width they are shown at }
  if W <> FLaidWidth then Relayout;
end;

{ the scroll bar in the right margin, beside the blocks shown (not the work strip) }
procedure TAiBlockView.UpdateScrollBar;
begin
  FBar.SetBounds(0, ViewHeight, Px(ScrollBarW));
  FBar.SetRange(FContentH, ViewHeight, FScrollY);
end;

procedure TAiBlockView.BarScroll(Sender: TObject; Pos: Integer);
begin
  SetScroll(Pos);
end;

procedure TAiBlockView.SetScroll(Y: Integer);
begin
  if Y > MaxScroll then Y := MaxScroll;
  if Y < 0 then Y := 0;
  FFollow := Y >= MaxScroll - 2;
  if FFollow then SetBehind(False);
  if Y = FScrollY then Exit;
  FScrollY := Y;
  FHover := nil;
  UpdateScrollBar;
  Invalidate;
end;

procedure TAiBlockView.ScrollToBlock(B: TAiViewBlock);
var
  X, Y: Integer;
begin
  if BlockOrigin(B, X, Y) then SetScroll(FScrollY + Y);
end;

procedure TAiBlockView.ScrollToEnd;
begin
  FFollow := True;
  SetScroll(MaxScroll);
  SetBehind(False);
end;

{ a step of the scroll bar's (Code: SB_LINEUP .. SB_BOTTOM), a line Line pixels; False: no such step }
function TAiBlockView.ScrollBy(Code, Line: Integer): Boolean;
begin
  Result := True;
  case Code of
    SB_LINEUP: SetScroll(FScrollY - Line);
    SB_LINEDOWN: SetScroll(FScrollY + Line);
    SB_PAGEUP: SetScroll(FScrollY - ViewHeight + Line);
    SB_PAGEDOWN: SetScroll(FScrollY + ViewHeight - Line);
    SB_TOP: SetScroll(0);
    SB_BOTTOM: ScrollToEnd;
  else
    Result := False;
  end;
end;

procedure TAiBlockView.WMMouseWheel(var Message: TMessage);
var
  Delta: Integer;
begin
  Delta := SmallInt(HiWord(Message.WParam));
  SetScroll(FScrollY - MulDiv(Delta, Px(ScrollLine) * 3, 120));
  Message.Result := 1;
end;

procedure TAiBlockView.WMSize(var Message: TWMSize);
begin
  inherited;
  { the reader at the end stays there; elsewhere the same place from the top }
  Relayout;
  MoveNewTextBox;
end;

procedure TAiBlockView.WMWindowPosChanged(var Message: TWMWindowPosChanged);
begin
  inherited;
  if (FNewTextBox <> nil) and FNewTextBox.Visible then MoveNewTextBox;
end;

procedure TAiBlockView.WMEraseBkgnd(var Message: TWMEraseBkgnd);
begin
  Message.Result := 1;
end;

procedure TAiBlockView.WMGetDlgCode(var Message: TWMGetDlgCode);
begin
  Message.Result := DLGC_WANTARROWS;
end;

{ the blocks shown into a bitmap, then onto the window at once: no flicker (KitBufferedPaint) }
procedure TAiBlockView.Paint;
begin
  if not FFontsMade then MakeFonts;
  KitBufferedPaint(Canvas.Handle, ClientRect, PaintBuffer);
end;

procedure TAiBlockView.PaintBuffer(DC: HDC; const R: TRect);
var
  Clip: TRect;
  I, OY, X: Integer;
  B: TAiViewBlock;
begin
  KitFillRect(DC, R, Color);
  Clip := Rect(0, 0, R.Right, ViewHeight);
  IntersectClipRect(DC, 0, 0, R.Right, ViewHeight);
  X := Px(MarginX);
  OY := -FScrollY;
  for I := 0 to FBlocks.Count - 1 do
  begin
    B := Blocks[I];
    if OY + B.FTop > Clip.Bottom then Break;
    if OY + B.FTop + B.FHeight < Clip.Top then Continue;
    B.Paint(DC, X, OY + B.FTop, Clip);
  end;
  PaintActions(DC);
  FBar.Paint(DC);
  SelectClipRgn(DC, 0);
  if FTopLine then KitFillRect(DC, Rect(0, 0, R.Right, 1), LineColor);
  PaintWork(DC);
end;
{ the actions of the block under the pointer, at its top right, over it }
procedure TAiBlockView.LayActions;
var
  Y, H, BX, BY: Integer;
  B: TAiViewBlock;
begin
  B := FHover;
  if (B = nil) or (Length(B.FActions) = 0) then Exit;
  if not BlockOrigin(B, BX, BY) then Exit;
  H := CapsBoxHeight(kfSmall, Px(6));
  Y := BY - H div 2;
  if Y < Px(2) then Y := Px(2);
  LayRightToLeft(Self, B.FActions, BX + B.FWidth - Px(4), Y, Y + H);
end;

procedure TAiBlockView.PaintActions(DC: HDC);
var
  I: Integer;
  B: TAiViewBlock;
  R: TRect;
  Hot, Down: Boolean;
begin
  B := FHover;
  if (B = nil) or (Length(B.FActions) = 0) then Exit;
  LayActions;
  R := B.FActions[0].R;
  R.Right := B.FActions[High(B.FActions)].R.Right;
  InflateRect(R, Px(2), Px(2));
  KitFillRect(DC, R, clWindow);
  KitFrameRect(DC, R, LineColor);
  for I := 0 to High(B.FActions) do
  begin
    Hot := IsHot(khAction, nil, I, Down);
    DrawSmallButton(DC, Self, B.FActions[I].R, B.FActions[I].Caption, clWindow, Hot, Down);
  end;
end;

{ the work strip: a line, the spinner, what goes on, the seconds and the hint }
procedure TAiBlockView.PaintWork(DC: HDC);
var
  R: TRect;
  G, X, Y: Integer;
  T: WideString;
  Secs: Cardinal;
begin
  if not FWorking then Exit;
  R := Rect(0, ViewHeight, ClientWidth, ClientHeight);
  KitFillRect(DC, R, clWindow);
  KitFillRect(DC, Rect(R.Left, R.Top, R.Right, R.Top + 1), PartLineColor);
  { below the line: the spinner and the text's capitals in its middle }
  Inc(R.Top);
  G := FontHeight(kfText);
  X := Px(MarginX);
  DrawGlyph(DC, kyRunning, X, R.Top + (R.Bottom - R.Top - G) div 2, G, FSpin, 1);
  Y := CapsTextTop(R, kfText);
  Inc(X, G + Px(8));
  UseFont(DC, kfText);
  SetBkMode(DC, TRANSPARENT);
  T := FWorkText;
  if FMarkers then DrawTextAt(DC, X, Y, T, 1, Length(T), ToneColor(ktAccent))
  else DrawTextAt(DC, X, Y, T, 1, Length(T), ToneColor(ktText));
  Inc(X, TextSize(DC, T, 1, Length(T)));
  Secs := (GetTickCount - FWorkStart) div 1000;
  T := WideString(' ') + WideChar($00B7) + WideString(' ' + IntToStr(Secs) + ' s');
  if FWorkHint <> '' then T := T + WideString(' ') + WideChar($00B7) + WideString(' ') + FWorkHint;
  DrawTextAt(DC, X, Y, T, 1, Length(T), ToneColor(ktGrey));
end;

procedure TAiBlockView.StartWork(const Text: WideString);
var
  WasEnd: Boolean;
begin
  WasEnd := AtEnd;
  FWorkText := Text;
  FWorkStart := GetTickCount;
  FWorking := True;
  FTimer.Enabled := True;
  Relayout;
  if WasEnd then ScrollToEnd;
end;

procedure TAiBlockView.SetWorkText(const Text: WideString);
begin
  if Text = FWorkText then Exit;
  FWorkText := Text;
  if FWorking then InvalidateRect(Handle, nil, False);
end;

procedure TAiBlockView.StopWork;
begin
  if not FWorking then Exit;
  FWorking := False;
  FTimer.Enabled := False;
  Relayout;
end;

procedure TAiBlockView.SetMarkers(Value: Boolean);
begin
  if Value = FMarkers then Exit;
  FMarkers := Value;
  { a view without its window yet (no parent: its client width would need one) is laid out when it gets one }
  if HandleAllocated then LayOutAgain;
end;

procedure TAiBlockView.TimerTick(Sender: TObject);
begin
  FSpin := (FSpin + 1) and 7;
  if HandleAllocated then InvalidateRect(Handle, nil, False);
end;

{ ---------------------------------------------------------------- the new text box }

procedure TAiBlockView.SetBehind(Value: Boolean);
begin
  if FBehind = Value then Exit;
  FBehind := Value;
  if Value then
  begin
    if (FNewTextCaption = '') or (Parent = nil) then Exit;
    if FNewTextBox = nil then
    begin
      FNewTextBox := TAiNewTextBox.Create(Self);
      FNewTextBox.OnClick := NewTextBoxClick;
    end;
    FNewTextBox.Prepare(Self, FNewTextCaption, Color);
    MoveNewTextBox;
    FNewTextBox.BringToFront;
    FNewTextBox.Visible := True;
  end
  else if FNewTextBox <> nil then FNewTextBox.Visible := False;
end;

{ the box centred over the view, above its foot (and the work strip); placed before it shows too - a box shown where
  it was made lay in the parent's top left corner }
procedure TAiBlockView.MoveNewTextBox;
begin
  if (FNewTextBox = nil) or not HandleAllocated or (csDestroying in ComponentState) then Exit;
  FNewTextBox.PlaceOver(Self, ViewHeight - Px(8));
end;

procedure TAiBlockView.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (AComponent = FNewTextBox) then FNewTextBox := nil;
end;

procedure TAiBlockView.NewTextBoxClick(Sender: TObject);
begin
  ScrollToEnd;
  if CanFocus then SetFocus;
end;

{ ---------------------------------------------------------------- the parts shown, selection, hits }

function TopOf(B: TAiViewBlock): TAiViewBlock;
begin
  Result := B;
  while Result.FParent <> nil do Result := Result.FParent;
end;

function TAiBlockView.BlockOrigin(B: TAiViewBlock; out X, Y: Integer): Boolean;
var
  P: TAiViewBlock;
begin
  Result := False;
  X := 0;
  Y := 0;
  P := B;
  while P <> nil do
  begin
    Inc(Y, P.FTop);
    if P.FParent <> nil then
    begin
      if not P.FParent.ChildrenShown then Exit;
      Inc(X, P.FParent.FChildX);
    end;
    P := P.FParent;
  end;
  Inc(X, Px(MarginX));
  Dec(Y, FScrollY);
  Result := FBlocks.IndexOf(TopOf(B)) >= 0;
end;

function TAiBlockView.BlockRect(B: TAiViewBlock; out R: TRect): Boolean;
var
  X, Y: Integer;
begin
  Result := BlockOrigin(B, X, Y);
  if Result then R := Rect(X, Y, X + B.FWidth, Y + B.FHeight);
end;

{ the layouts shown, in their order, with their places in the content }
procedure TAiBlockView.BuildParts;
var
  I: Integer;

  procedure AddPart(L: TAiLayout; B: TAiViewBlock; X, Y: Integer);
  var
    P: TAiPart;
  begin
    P := TAiPart.Create;
    P.Layout := L;
    P.Block := B;
    P.X := X;
    P.Y := Y;
    FParts.Add(P);
  end;

  procedure Walk(B: TAiViewBlock; X, Y: Integer);
  var
    K: Integer;
  begin
    if B.HasHeader then AddPart(B.FHeader, B, X + B.FHeadX, Y + B.FHeadY);
    if B.BodyShown then AddPart(B.FBody, B, X + B.BodyLeft, Y + B.FBodyY);
    if B.TableShown then
      for K := 0 to B.CellCount - 1 do AddPart(B.Cell(K), B, X + B.FCellRects[K].Left, Y + B.FCellRects[K].Top);
    if B.ChildrenShown then
      for K := 0 to B.ChildCount - 1 do Walk(B.Children[K], X + B.FChildX, Y + B.Children[K].FTop);
  end;

begin
  if not FPartsStale then Exit;
  for I := 0 to FParts.Count - 1 do TObject(FParts[I]).Free;
  FParts.Clear;
  for I := 0 to FBlocks.Count - 1 do Walk(Blocks[I], Px(MarginX), Blocks[I].FTop);
  FPartsStale := False;
  { a selection in a layout no longer shown goes }
  if (FSelA.Layout <> nil) and ((PartIndex(FSelA.Layout) < 0) or (PartIndex(FSelB.Layout) < 0)) then
    ClearSelection;
end;

function TAiBlockView.PartIndex(L: TAiLayout): Integer;
var
  I: Integer;
begin
  for I := 0 to FParts.Count - 1 do
    if TAiPart(FParts[I]).Layout = L then
    begin
      Result := I;
      Exit;
    end;
  Result := -1;
end;

{ the text point nearest the client point X, Y: in the last part that begins above it }
function TAiBlockView.PointAt(X, Y: Integer): TAiTextPoint;
var
  I, CY: Integer;
  P: TAiPart;
begin
  BuildParts;
  Result.Layout := nil;
  Result.Pos := 0;
  if FParts.Count = 0 then Exit;
  CY := Y + FScrollY;
  P := TAiPart(FParts[0]);
  if CY < P.Y then
  begin
    Result.Layout := P.Layout;
    Result.Pos := 0;
    Exit;
  end;
  for I := 0 to FParts.Count - 1 do
    if TAiPart(FParts[I]).Y <= CY then P := TAiPart(FParts[I]);
  Result.Layout := P.Layout;
  if CY >= P.Y + P.Layout.Height then Result.Pos := P.Layout.TextLength
  else Result.Pos := P.Layout.PosAt(X - P.X, CY - P.Y);
end;

function TAiBlockView.SelOrdered(out A, B: TAiTextPoint): Boolean;
var
  IA, IB: Integer;
begin
  Result := False;
  if (FSelA.Layout = nil) or (FSelB.Layout = nil) then Exit;
  BuildParts;
  IA := PartIndex(FSelA.Layout);
  IB := PartIndex(FSelB.Layout);
  if (IA < 0) or (IB < 0) then Exit;
  if (IA < IB) or ((IA = IB) and (FSelA.Pos <= FSelB.Pos)) then
  begin
    A := FSelA;
    B := FSelB;
  end
  else
  begin
    A := FSelB;
    B := FSelA;
  end;
  Result := (IA <> IB) or (A.Pos <> B.Pos);
end;

procedure TAiBlockView.SelRange(L: TAiLayout; out SelFrom, SelTo: Integer);
var
  A, B: TAiTextPoint;
  I, IA, IB: Integer;
begin
  SelFrom := 0;
  SelTo := 0;
  if not SelOrdered(A, B) then Exit;
  I := PartIndex(L);
  IA := PartIndex(A.Layout);
  IB := PartIndex(B.Layout);
  if (I < IA) or (I > IB) then Exit;
  if I = IA then SelFrom := A.Pos else SelFrom := 0;
  if I = IB then SelTo := B.Pos else SelTo := MaxInt;
end;

function TAiBlockView.HasSelection: Boolean;
var
  A, B: TAiTextPoint;
begin
  Result := SelOrdered(A, B);
end;

function TAiBlockView.SelectedText: WideString;
var
  A, B: TAiTextPoint;
  I, IA, IB, From, Upto: Integer;
  L: TAiLayout;
  S: WideString;
begin
  Result := '';
  if not SelOrdered(A, B) then Exit;
  IA := PartIndex(A.Layout);
  IB := PartIndex(B.Layout);
  for I := IA to IB do
  begin
    L := TAiPart(FParts[I]).Layout;
    if I = IA then From := A.Pos else From := 0;
    if I = IB then Upto := B.Pos else Upto := L.TextLength;
    S := L.TextOf(From, Upto);
    if (Result <> '') and (S <> '') and (Copy(Result, Length(Result) - 1, 2) <> #13#10) then
      Result := Result + #13#10;
    Result := Result + S;
  end;
end;

procedure TAiBlockView.CopyToClipboard;
var
  S: WideString;
begin
  S := SelectedText;
  if S <> '' then KitSetClipboardText(Handle, S);
end;

procedure TAiBlockView.SelectAll;
begin
  BuildParts;
  if FParts.Count = 0 then Exit;
  FSelA.Layout := TAiPart(FParts[0]).Layout;
  FSelA.Pos := 0;
  FSelB.Layout := TAiPart(FParts[FParts.Count - 1]).Layout;
  FSelB.Pos := FSelB.Layout.TextLength;
  Invalidate;
end;

{ what lies under a block's point (BX, BY: the block's client origin) }
function TAiBlockView.BlockHit(B: TAiViewBlock; BX, BY, X, Y: Integer; var Hit: TAiHit): Boolean;
var
  I, RX, RY, L: Integer;
  C: TAiViewBlock;

  function InLayout(Layout: TAiLayout; LX, LY: Integer): Boolean;
  var
    K: Integer;
  begin
    Result := (Layout <> nil) and (X >= LX) and (Y >= LY) and (Y < LY + Layout.Height);
    if not Result then Exit;
    BuildParts;
    Hit.Block := B;
    Hit.Part := nil;
    K := PartIndex(Layout);
    if K >= 0 then Hit.Part := TAiPart(FParts[K]);
    L := Layout.LinkAt(X - LX, Y - LY);
    if L >= 0 then
    begin
      Hit.Area := khLink;
      Hit.Index := L;
    end
    else Hit.Area := khText;
  end;

begin
  Result := False;
  if (Y < BY) or (Y >= BY + B.FHeight) then Exit;
  Result := True;
  Hit.Block := B;
  Hit.Area := khNone;
  RX := X - BX;
  RY := Y - BY;
  for I := 0 to High(B.FButtons) do
    if PtInRect(B.FButtons[I].R, Point(RX, RY)) then
    begin
      Hit.Area := khButton;
      Hit.Index := I;
      Exit;
    end;
  if B.ChildrenShown then
    for I := 0 to B.ChildCount - 1 do
    begin
      C := B.Children[I];
      if BlockHit(C, BX + B.FChildX, BY + C.FTop, X, Y, Hit) and (Hit.Area <> khNone) then Exit;
      Hit.Block := B;
      Hit.Area := khNone;
    end;
  if B.HasHeader and InLayout(B.FHeader, BX + B.FHeadX, BY + B.FHeadY) then
  begin
    { a row's header opens and closes it, but its links and a drag }
    if B.CanToggle and (Hit.Area = khText) then Hit.Area := khToggle;
    Exit;
  end;
  if B.BodyShown and InLayout(B.FBody, BX + B.BodyLeft, BY + B.FBodyY) then Exit;
  if B.TableShown then
    for I := 0 to B.CellCount - 1 do
      if (RX >= B.FCellRects[I].Left) and (RX < B.FCellRects[I].Right) and
        InLayout(B.Cell(I), BX + B.FCellRects[I].Left, BY + B.FCellRects[I].Top) then Exit;
  if B.CanToggle and (RY < B.FRowH) then
  begin
    Hit.Area := khToggle;
    Exit;
  end;
end;

function TAiBlockView.HitAt(X, Y: Integer): TAiHit;
var
  I: Integer;
  B: TAiViewBlock;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Area := khNone;
  if Y >= ViewHeight then Exit;
  if FHover <> nil then
  begin
    LayActions;
    for I := 0 to High(FHover.FActions) do
      if PtInRect(FHover.FActions[I].R, Point(X, Y)) then
      begin
        Result.Area := khAction;
        Result.Block := FHover;
        Result.Index := I;
        Exit;
      end;
  end;
  for I := 0 to FBlocks.Count - 1 do
  begin
    B := Blocks[I];
    if BlockHit(B, Px(MarginX), B.FTop - FScrollY, X, Y, Result) then Exit;
  end;
end;

procedure TAiBlockView.WMSetCursor(var Message: TWMSetCursor);
var
  MP: DWORD;
  P: TPoint;
  H: TAiHit;
  C: PChar;
begin
  if Message.HitTest <> HTCLIENT then
  begin
    inherited;
    Exit;
  end;
  MP := GetMessagePos;
  P := ScreenToClient(Point(SmallInt(LoWord(MP)), SmallInt(HiWord(MP))));
  H := HitAt(P.X, P.Y);
  if FBar.Contains(P.X, P.Y) or FBar.Dragging then H.Area := khNone;
  case H.Area of
    khLink, khButton, khToggle, khAction: C := IDC_HAND;
    khText: C := IDC_IBEAM;
  else
    C := IDC_ARROW;
  end;
  Windows.SetCursor(LoadCursor(0, C));
  Message.Result := 1;
end;

procedure TAiBlockView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  T: TAiTextPoint;
begin
  inherited;
  if CanFocus and not Focused then SetFocus;
  if Button <> mbLeft then Exit;
  if FBar.MouseDown(X, Y) then Exit;
  FDown := HitAt(X, Y);
  FDownPt := Point(X, Y);
  FMoved := False;
  if FDown.Area in [khButton, khAction] then
  begin
    Invalidate;
    Exit;
  end;
  T := PointAt(X, Y);
  if ssShift in Shift then
  begin
    if FSelA.Layout = nil then FSelA := T;
    FSelB := T;
  end
  else
  begin
    FSelA := T;
    FSelB := T;
  end;
  FSelecting := True;
  Invalidate;
end;

procedure TAiBlockView.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  H: TAiHit;
  B: TAiViewBlock;
  I: Integer;
begin
  inherited;
  if FSelecting and (ssLeft in Shift) then
  begin
    if (Abs(X - FDownPt.X) > 3) or (Abs(Y - FDownPt.Y) > 3) then FMoved := True;
    if not FMoved then Exit;
    if Y < 0 then SetScroll(FScrollY - Px(ScrollLine))
    else if Y > ViewHeight then SetScroll(FScrollY + Px(ScrollLine));
    FSelB := PointAt(X, Y);
    Invalidate;
    Exit;
  end;
  H := HitAt(X, Y);
  { over the scroll bar, or dragging its thumb: nothing under the pointer besides it }
  if FBar.MouseMove(X, Y) then H.Area := khNone;
  { the block of the view's own under the pointer shows its actions }
  B := nil;
  for I := 0 to FBlocks.Count - 1 do
    if (Y + FScrollY >= Blocks[I].FTop - Px(BlockGap)) and (Y + FScrollY < Blocks[I].FTop + Blocks[I].FHeight) then
      B := Blocks[I];
  if (H.Area = khAction) then B := FHover;
  if (B <> nil) and (Length(B.FActions) = 0) then B := nil;
  if (B <> FHover) or (H.Area <> FHot.Area) or (H.Block <> FHot.Block) or (H.Index <> FHot.Index) then
  begin
    FHover := B;
    FHot := H;
    Invalidate;
  end;
end;

procedure TAiBlockView.CMMouseLeave(var Message: TMessage);
begin
  inherited;
  FBar.MouseLeave;
  if (FHover <> nil) or (FHot.Area <> khNone) then
  begin
    FHover := nil;
    FHot.Area := khNone;
    Invalidate;
  end;
end;

procedure TAiBlockView.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  H: TAiHit;
  D: TAiHit;
begin
  inherited;
  if Button <> mbLeft then Exit;
  if FBar.MouseUp then Exit;
  D := FDown;
  FDown.Area := khNone;
  FSelecting := False;
  H := HitAt(X, Y);
  if FMoved then Exit;
  case D.Area of
    khButton:
      if (H.Area = khButton) and (H.Block = D.Block) and (H.Index = D.Index) and Assigned(FOnButton) then
        FOnButton(Self, D.Block, D.Block.FButtons[D.Index].Id);
    khAction:
      if (H.Area = khAction) and (H.Index = D.Index) and (D.Block <> nil) and Assigned(FOnAction) then
        FOnAction(Self, D.Block, D.Block.FActions[D.Index].Id);
    khToggle:
      if (H.Area = khToggle) and (H.Block = D.Block) then
      begin
        ClearSelection;
        D.Block.Expanded := not D.Block.Expanded;
      end;
    khLink:
      if (H.Area = khLink) and (H.Block = D.Block) and (H.Index = D.Index) and (H.Part <> nil) and
        Assigned(FOnLinkClick) then
      begin
        ClearSelection;
        FOnLinkClick(Self, H.Part.Layout.Links[H.Index]);
      end;
  end;
  Invalidate;
end;

procedure TAiBlockView.KeyDown(var Key: Word; Shift: TShiftState);
var
  Code: Integer;
begin
  inherited;
  Code := -1;
  if Shift = [ssCtrl] then
    case Key of
      Ord('C'), VK_INSERT: CopyToClipboard;
      Ord('A'): SelectAll;
      VK_HOME: Code := SB_TOP;
      VK_END: Code := SB_BOTTOM;
    else
      Exit;
    end
  else if Shift = [] then
    case Key of
      VK_UP: Code := SB_LINEUP;
      VK_DOWN: Code := SB_LINEDOWN;
      VK_PRIOR: Code := SB_PAGEUP;
      VK_NEXT: Code := SB_PAGEDOWN;
      VK_HOME: Code := SB_TOP;
      VK_END: Code := SB_BOTTOM;
    else
      Exit;
    end
  else Exit;
  if Code >= 0 then ScrollBy(Code, Px(ScrollLine) * 2);
  Key := 0;
end;

{ ---------------------------------------------------------------- links }

{ the links of the blocks' texts in order: Layout and Index of link I (nil: I is no link's); their number }
function TAiBlockView.FindLink(I: Integer; out Layout: TAiLayout; out Index: Integer): Integer;
var
  N: Integer;

  procedure FromLayout(L: TAiLayout);
  begin
    if L = nil then Exit;
    if (I >= N) and (I < N + L.Links.Count) then
    begin
      Layout := L;
      Index := I - N;
    end;
    Inc(N, L.Links.Count);
  end;

  procedure Walk(B: TAiViewBlock);
  var
    K: Integer;
  begin
    FromLayout(B.FHeader);
    FromLayout(B.FBody);
    for K := 0 to B.ChildCount - 1 do Walk(B.Children[K]);
  end;

var
  K: Integer;
begin
  Layout := nil;
  Index := -1;
  N := 0;
  for K := 0 to FBlocks.Count - 1 do Walk(Blocks[K]);
  Result := N;
end;

function TAiBlockView.LinkCount: Integer;
var
  L: TAiLayout;
  K: Integer;
begin
  Result := FindLink(-1, L, K);
end;

function TAiBlockView.LinkTarget(I: Integer): string;
var
  L: TAiLayout;
  K: Integer;
begin
  FindLink(I, L, K);
  if L <> nil then Result := L.Links[K] else Result := '';
end;

function TAiBlockView.LinkPoint(I: Integer; out P: TPoint): Boolean;
var
  L: TAiLayout;
  K, Index: Integer;
  Part: TAiPart;
  R: TRect;
begin
  Result := False;
  FindLink(I, L, Index);
  if L = nil then Exit;
  BuildParts;
  K := PartIndex(L);
  if K < 0 then Exit;
  Part := TAiPart(FParts[K]);
  if not Part.Layout.LinkRect(Index, R) then Exit;
  P := Point(Part.X + R.Left + 2, Part.Y + R.Top + (R.Bottom - R.Top) div 2 - FScrollY);
  Result := True;
end;


end.
