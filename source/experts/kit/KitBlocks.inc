{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

{ A view of blocks of rich text that the experts fill as things happen (the AI harness's transcript: its unit
  AiBlocks), painted by itself with GDI - standard VCL only, so that it works in Delphi 6's IDE, D6 Studio and RAD
  Studio's IDEs alike:
  - TKitLayout: paragraphs of runs - each run in one of the view's fonts (its own, the code editor's, sizes of them),
    a tone and a ground resolved in the theme's colours when it is painted, a link -, wrapped at words (or at any
    character: code), a list item's lines hung after its mark; laid out again only where it changed;
  - TKitBlock: a block of the view - a header and a body (TKitLayout each), buttons, children, in a style (plain, a
    card, a code box with a header band, an alert, a row that opens and closes with a glyph of its state), actions
    that show while the pointer is over it;
  - TKitBlockView: the blocks one under the other, scrolled; text selected with the mouse across them and copied
    (Ctrl+C, Ctrl+A); links clicked; the view follows the end while it is there, and a TKitNewTextBox says so when
    text came below the reader's place; a strip at its foot while work goes on (a spinner, what goes on, the time).
  Every text is in the code editor's font (KitCodeFont, again at D6 Studio's notice KitEditorOptionsMessage), the view's own
  giving only its DPI; the colours are the theme's when painted (KitColor, KitBlend, KitDiffColors), so a change
  of RAD Studio's theme only paints it again. Sizes are design pixels of Segoe UI 9, scaled by the text's height.
  The unit (interface: uses Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, ExtCtrls and the expert's
  UI unit of KitUI.inc; implementation: nothing more) includes this file in its interface with KIT_INTERFACE defined
  and again in its implementation. }

{$IFDEF KIT_INTERFACE}

type
  TKitFont = (kfText, kfBold, kfItalic, kfCode, kfHeading, kfSmall, kfTitle);
  TKitTone = (ktText, ktGrey, ktAccent, ktError, ktOk, ktLight);
  TKitGround = (kgNone, kgCode, kgRemoved, kgAdded, kgCard, kgHeader);

  TKitRun = record
    Text: WideString;
    Font: TKitFont;
    Tone: TKitTone;
    Ground: TKitGround;
    Link: Integer;            // the index of its target in the layout's Links; -1 none
  end;
  TKitRuns = array of TKitRun;

  { a piece of a run on one line: the run, its characters (0-based Start), where it begins in the paragraph (Pos), its
    place and width }
  TKitFrag = record
    Run, Start, Len, Pos, X, W: Integer;
  end;

  { a line of a paragraph: its top from the paragraph's, height, ascent, its pieces First .. First + Count - 1 }
  TKitLine = record
    Top, Height, Ascent, First, Count: Integer;
  end;

  TKitPara = class
  public
    Runs: TKitRuns;
    RunCount: Integer;
    Indent: Integer;          // design pixels from the layout's left edge
    SpaceBefore: Integer;     // design pixels above it
    Ground: TKitGround;       // behind the whole width of its lines
    CharWrap: Boolean;        // wrapped at any character (code), else at words
    { laid out (TKitLayout.Measure) }
    Frags: array of TKitFrag;
    FragCount: Integer;
    Lines: array of TKitLine;
    LineCount: Integer;
    Top, Height: Integer;     // from the layout's top, SpaceBefore included in Top
    Start: Integer;           // its first character's offset in the layout's text
    Stale: Boolean;
    function Len: Integer;
    function Text: WideString;
    { where run I begins in the paragraph }
    function RunPos(I: Integer): Integer;
  end;

  TKitBlockView = class;

  { paragraphs of rich text, laid out for a width; its text's offsets count each paragraph's characters and one for the
    break after it }
  TKitLayout = class
  private
    FView: TKitBlockView;
    FParas: TList;
    FLinks: TStringList;
    FWidth: Integer;
    FHeight: Integer;
    FMarks: array of TPoint;  // the characters a find marked: X from, Y up to (offsets)
    function GetPara(I: Integer): TKitPara;
    function GetParaCount: Integer;
    procedure LayPara(P: TKitPara; Width: Integer);
    procedure Number;
    function ParaAtY(Y: Integer): Integer;
    function PosInFrag(P: TKitPara; const F: TKitFrag; X: Integer): Integer;
    function XOfPos(P: TKitPara; const F: TKitFrag; Pos: Integer): Integer;
  public
    constructor Create(AView: TKitBlockView);
    destructor Destroy; override;
    procedure Clear;
    { a new paragraph after the last }
    function NewPara(Indent: Integer = 0; Ground: TKitGround = kgNone; CharWrap: Boolean = False): TKitPara;
    { text at the end of the last paragraph (a new one when there is none); a #13 in it ends the paragraph, and the
      text after it begins one in the same indent, ground and wrapping; #10 is left out. Link: its target ('' none) }
    procedure Add(const Text: WideString; Font: TKitFont = kfText; Tone: TKitTone = ktText;
      Ground: TKitGround = kgNone; const Link: string = '');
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
    property Paras[I: Integer]: TKitPara read GetPara;
    property ParaCount: Integer read GetParaCount;
    property Height: Integer read FHeight;
    { the links' targets, in the order they were made }
    property Links: TStringList read FLinks;
    property View: TKitBlockView read FView;
  end;

  { ksPlain: the header and body as they are; ksCard: a shaded card round them (a message); ksCode: a frame with a band
    on top holding the header and the buttons, the body on the code's ground; ksAlert: a red bar at the left on a tint
    (an error); ksRow: a line that opens and closes - a chevron when there is something to open, the glyph, the header
    -, the body and the children under it while it is open }
  TKitBlockStyle = (ksPlain, ksCard, ksCode, ksAlert, ksRow);
  TKitGlyph = (kyNone, kyRunning, kyOk, kyFailed, kyPending, kyAsk);
  { where the buttons lie: a row after the body, a column after it, the row when they fit on one line and else the column
    (kbAuto), or (ksCode) in the header band }
  TKitButtonPlace = (kbRow, kbColumn, kbAuto);

  TKitButton = record
    Caption: WideString;
    Id: Integer;
    Primary: Boolean;
    R: TRect;                 // laid out: relative to the block (actions: to the view's client area)
  end;

  TKitBlock = class
  private
    FView: TKitBlockView;
    FParent: TKitBlock;
    FStyle: TKitBlockStyle;
    FHeader, FBody: TKitLayout;
    FChildren: TList;
    FButtons: array of TKitButton;
    FActions: array of TKitButton;
    FGlyph: TKitGlyph;
    FExpanded: Boolean;
    FBodyFramed: Boolean;
    FButtonPlace: TKitButtonPlace;
    FSpaceBefore: Integer;
    FMeasured: Boolean;
    FWidth: Integer;
    { laid out, relative to the block }
    FTop, FHeight: Integer;
    FHeadX, FHeadY, FRowH: Integer;
    FBodyX, FBodyY: Integer;
    FBox: TRect;              // the body's frame (BodyFramed), the code band ...
    FChildX: Integer;
    FCells: TList;            // a table's cells (TKitLayout, owned), row by row
    FColumns: Integer;        // its columns (0: no table)
    FHeaderRows: Integer;
    FCellRects: array of TRect;   // laid out: each cell's text, relative to the block
    FColX: array of Integer;  // the table's vertical lines and horizontal ones, relative to the block
    FRowY: array of Integer;
    function GetChild(I: Integer): TKitBlock;
    function GetChildCount: Integer;
    function GetButtonCount: Integer;
    procedure SetExpanded(Value: Boolean);
    procedure SetGlyph(Value: TKitGlyph);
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
  public
    Tag: Integer;
    Data: string;
    Started: Cardinal;        // GetTickCount when it began (the owner's)
    constructor Create(AView: TKitBlockView; AParent: TKitBlock; AStyle: TKitBlockStyle);
    destructor Destroy; override;
    function Header: TKitLayout;
    function Body: TKitLayout;
    function HasHeader: Boolean;
    function HasBody: Boolean;
    function AddChild(AStyle: TKitBlockStyle): TKitBlock;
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
    function AddCell: TKitLayout;
    function CellCount: Integer;
    function Cell(I: Integer): TKitLayout;
    property Columns: Integer read FColumns;
    property HeaderRows: Integer read FHeaderRows write FHeaderRows;
    { its texts: the header, the body, a table's cells (nil where it has none) }
    function LayoutCount: Integer;
    function Layout(I: Integer): TKitLayout;
    { a command shown at the block's top right while the pointer is over it (a block of the view's own, not a child) }
    procedure AddAction(const Caption: WideString; Id: Integer);
    procedure ClearActions;
    { it has something to open: a body or children }
    function CanToggle: Boolean;
    { its text changed: laid out again (with the view) }
    procedure Changed;
    property View: TKitBlockView read FView;
    property Parent: TKitBlock read FParent;
    property Style: TKitBlockStyle read FStyle;
    property Glyph: TKitGlyph read FGlyph write SetGlyph;
    property Expanded: Boolean read FExpanded write SetExpanded;
    property BodyFramed: Boolean read FBodyFramed write FBodyFramed;
    property ButtonPlace: TKitButtonPlace read FButtonPlace write FButtonPlace;
    { design pixels above it (the view's blocks; children: their own gap) }
    property SpaceBefore: Integer read FSpaceBefore write FSpaceBefore;
    property Children[I: Integer]: TKitBlock read GetChild;
    property ChildCount: Integer read GetChildCount;
    property ButtonCount: Integer read GetButtonCount;
    property Top: Integer read FTop;
    property Height: Integer read FHeight;
  end;

  TKitBlockEvent = procedure(Sender: TObject; Block: TKitBlock; Id: Integer) of object;
  TKitLinkClickEvent = procedure(Sender: TObject; const Target: string) of object;

  { a place in the text: a layout shown and an offset in it }
  TKitTextPoint = record
    Layout: TKitLayout;
    Pos: Integer;
  end;

  { a layout as it is shown: where, in the content's coordinates }
  TKitPart = class
  public
    Layout: TKitLayout;
    Block: TKitBlock;
    X, Y: Integer;
  end;

  TKitHitArea = (khNone, khText, khLink, khButton, khToggle, khAction, khNewText);

  TKitHit = record
    Area: TKitHitArea;
    Block: TKitBlock;
    Part: TKitPart;
    Index: Integer;           // the link's or the button's
  end;

  TKitBlockView = class(TCustomControl)
  private
    FBlocks: TList;
    FParts: TList;
    FTopLine: Boolean;
    FEvenMargins: Boolean;
    FPartsStale: Boolean;
    FFonts: array[TKitFont] of HFONT;
    FHeights: array[TKitFont] of Integer;
    FAscents: array[TKitFont] of Integer;
    FCapTops: array[TKitFont] of Integer;     // the top of a line's ink below the cell's top (capitals, ascenders)
    FCapHeights: array[TKitFont] of Integer;  // from there down to the baseline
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
    FNewTextBox: TKitNewTextBox;
    FNewTextCaption: string;
    FSelA, FSelB: TKitTextPoint;
    FSelecting: Boolean;
    FMatches: TList;          // a find's matches (TKitMatch, owned), in the blocks' order
    FFindIndex: Integer;      // the current one; -1 none
    FDown: TKitHit;
    FDownPt: TPoint;
    FMoved: Boolean;
    FHot: TKitHit;
    FHover: TKitBlock;
    FWorking: Boolean;
    FWorkText: WideString;
    FWorkHint: WideString;
    FWorkStart: Cardinal;
    FSpin: Integer;
    FTimer: TTimer;
    FOnButton: TKitBlockEvent;
    FOnAction: TKitBlockEvent;
    FOnLinkClick: TKitLinkClickEvent;
    FOnContentResize: TNotifyEvent;
    procedure MakeFonts;
    procedure FontsChanged;
    function IsHot(Area: TKitHitArea; Block: TKitBlock; Index: Integer; out Down: Boolean): Boolean;
    procedure FreeFonts;
    procedure WMEraseBkgnd(var Message: TWMEraseBkgnd); message WM_ERASEBKGND;
    procedure WMVScroll(var Message: TWMVScroll); message WM_VSCROLL;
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
    function HitAt(X, Y: Integer): TKitHit;
    function BlockHit(B: TKitBlock; BX, BY, X, Y: Integer; var Hit: TKitHit): Boolean;
    function PartIndex(L: TKitLayout): Integer;
    function PointAt(X, Y: Integer): TKitTextPoint;
    function SelOrdered(out A, B: TKitTextPoint): Boolean;
    procedure SelRange(L: TKitLayout; out SelFrom, SelTo: Integer);
    procedure SetBehind(Value: Boolean);
    procedure MoveNewTextBox;
    procedure NewTextBoxClick(Sender: TObject);
    procedure PaintActions(DC: HDC);
    procedure LayActions;
    procedure PaintWork(DC: HDC);
    function BlockOrigin(B: TKitBlock; out X, Y: Integer): Boolean;
    function ContentWidth: Integer;
    function FindLink(I: Integer; out Layout: TKitLayout; out Index: Integer): Integer;
    procedure ClearSelection;
    procedure ForgetPointer;
    function ScrollBy(Code, Line: Integer): Boolean;
    procedure ForgetMatches;
    procedure ShowMatch(I: Integer);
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
    function FontHeight(F: TKitFont): Integer;
    function ChipHeight: Integer;
    function CapsBoxHeight(F: TKitFont; Pad: Integer): Integer;
    function CapsTextTop(const R: TRect; F: TKitFont): Integer;
    function TextShift: Integer;
    { the font F selected into DC (the view's measuring DC when DC is 0); the DC used }
    function UseFont(DC: HDC; F: TKitFont): HDC;
    { a block at the end; Remove frees one }
    function Add(AStyle: TKitBlockStyle): TKitBlock;
    procedure Remove(Block: TKitBlock);
    procedure Clear;
    function BlockCount: Integer;
    function GetBlock(I: Integer): TKitBlock;
    function LastBlock: TKitBlock;
    { changes between BeginUpdate and EndUpdate are laid out once, at the end }
    procedure BeginUpdate;
    procedure EndUpdate;
    procedure BlockChanged(Block: TKitBlock);
    procedure ScrollToEnd;
    { scrolled so that B (a block of the view's, laid out) begins at the top }
    procedure ScrollToBlock(B: TKitBlock);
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
    function BlockRect(B: TKitBlock; out R: TRect): Boolean;
    property Blocks[I: Integer]: TKitBlock read GetBlock;
    property Behind: Boolean read FBehind;
    property Working: Boolean read FWorking;
    property NewTextCaption: string read FNewTextCaption write FNewTextCaption;
    { the box that says text came below the reader's place (nil until it first shows) }
    property NewTextBox: TKitNewTextBox read FNewTextBox;
    property WorkHint: WideString read FWorkHint write FWorkHint;
    property CodeFontName: string read FCodeFontName;
    property CodeFontSize: Integer read FCodeFontSize;
    property OnButton: TKitBlockEvent read FOnButton write FOnButton;
    property OnAction: TKitBlockEvent read FOnAction write FOnAction;
    property OnLinkClick: TKitLinkClickEvent read FOnLinkClick write FOnLinkClick;
    { the height of what it shows, its margins included; OnContentResize: it changed (a view sized to it) }
    property ContentHeight: Integer read FContentH;
    { the height of what it shows when its client area is AClientWidth wide (a size chosen for it); its layout stays }
    function ContentHeightAt(AClientWidth: Integer): Integer;
    { a line along its top edge, in the frames' colour: a view under another one, which ends there }
    property TopLine: Boolean read FTopLine write FTopLine;
    { as much room under what it shows as above it (a view as high as what it shows), not the room to read on }
    property EvenMargins: Boolean read FEvenMargins write FEvenMargins;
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

{$ELSE}

{ ---------------------------------------------------------------- sizes and colours }

const
  BlockGap = 8;               // between the view's blocks
  MarginX = 12;               // the view's text from its sides
  MarginTop = 10;
  MarginBottom = 14;
  CardPadX = 10;
  CardPadY = 7;
  TextLineGap = 3;            // below each line of a paragraph that wraps at words
  ScrollLine = 16;            // a line of the scroll bar's steps, the wheel's and the keys' (three, two of them)
  RowToggleW = 16;            // a row's chevron
  RowGlyphW = 18;             // a row's glyph
  ChildIndent = 16;
  BoxPad = 6;                 // inside a framed body
  ChipPadX = 16;
  ChipGap = 6;
  WorkStripH = 26;

{ the colours of a tone and of a ground, the theme's now }
function ToneColor(T: TKitTone): TColor;
begin
  case T of
    ktGrey: Result := KitColor(clGrayText);
    ktAccent: Result := KitAccent;
    ktError: Result := KitBlend(clRed, clWindowText, 75);
    ktOk: Result := KitBlend(clGreen, clGrayText, 80);
    ktLight: Result := KitColor(clHighlightText);
  else
    Result := KitColor(clWindowText);
  end;
end;

function GroundColor(G: TKitGround): TColor;
var
  Mark: TColor;
begin
  case G of
    kgCode: Result := KitBlend(clWindowText, clWindow, 6);
    kgCard: Result := KitBlend(clWindowText, clWindow, 4);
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

{ the glyph of a state in the square of side S at X, Y; Spin: the spinner's step }
procedure DrawGlyph(DC: HDC; G: TKitGlyph; X, Y, S, Spin: Integer; W: Integer);
var
  C, R, I, D, Step: Integer;
  A: Double;
  Col, Head: TColor;
begin
  C := S div 2;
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

{ ---------------------------------------------------------------- TKitPara }

function TKitPara.Len: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to RunCount - 1 do Inc(Result, Length(Runs[I].Text));
end;

function TKitPara.Text: WideString;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to RunCount - 1 do Result := Result + Runs[I].Text;
end;

function TKitPara.RunPos(I: Integer): Integer;
var
  K: Integer;
begin
  Result := 0;
  for K := 0 to I - 1 do Inc(Result, Length(Runs[K].Text));
end;

{ ---------------------------------------------------------------- TKitLayout }

constructor TKitLayout.Create(AView: TKitBlockView);
begin
  inherited Create;
  FView := AView;
  FParas := TList.Create;
  FLinks := TStringList.Create;
  FWidth := -1;
end;

destructor TKitLayout.Destroy;
begin
  Clear;
  FParas.Free;
  FLinks.Free;
  inherited;
end;

procedure TKitLayout.Clear;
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

function TKitLayout.GetPara(I: Integer): TKitPara;
begin
  Result := TKitPara(FParas[I]);
end;

function TKitLayout.GetParaCount: Integer;
begin
  Result := FParas.Count;
end;

function TKitLayout.IsEmpty: Boolean;
begin
  Result := (FParas.Count = 0) or ((FParas.Count = 1) and (Paras[0].Len = 0));
end;

function TKitLayout.NewPara(Indent: Integer; Ground: TKitGround; CharWrap: Boolean): TKitPara;
begin
  Result := TKitPara.Create;
  Result.Indent := Indent;
  Result.Ground := Ground;
  Result.CharWrap := CharWrap;
  Result.Stale := True;
  FParas.Add(Result);
end;

procedure TKitLayout.Add(const Text: WideString; Font: TKitFont; Tone: TKitTone; Ground: TKitGround;
  const Link: string);
var
  P: TKitPara;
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

procedure TKitLayout.AddLink(Para, Start, Len: Integer; const Target: string);
var
  P: TKitPara;
  I, RS, RE, A, B, L: Integer;
  NewRuns: TKitRuns;
  N: Integer;
  Src: TKitRun;

  procedure Push(const R: TKitRun; const S: WideString; ALink: Integer);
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

procedure TKitLayout.LayPara(P: TKitPara; Width: Integer);
var
  DC: HDC;
  Left, Hang, X, I, Pos, J, K, Len, Fit, W, RunStart: Integer;
  S: WideString;
  Font: TKitFont;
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
    Inc(P.Height, P.Lines[I].Height);
  end;
  P.Stale := False;
end;

{ the paragraphs' offsets and tops }
procedure TKitLayout.Number;
var
  I, Off, Y: Integer;
  P: TKitPara;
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

function TKitLayout.Measure(Width: Integer): Integer;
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

function TKitLayout.XOfPos(P: TKitPara; const F: TKitFrag; Pos: Integer): Integer;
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

procedure TKitLayout.Paint(DC: HDC; X, Y, BandLeft, BandRight: Integer; const Clip: TRect; SelFrom, SelTo: Integer);
var
  I, L, K, N, M, Top, Base, A, B, FontTop: Integer;
  P: TKitPara;
  F: TKitFrag;
  Run: TKitRun;
  Col: TColor;
  Ln: TKitLine;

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
        { inline code: its own ground round the text }
        if (Run.Ground <> kgNone) and (Run.Ground <> P.Ground) then
          KitFillRect(DC, Rect(X + F.X - FView.Px(2), FontTop - FView.Px(1), X + F.X + F.W + FView.Px(2),
            FontTop + FView.FHeights[Run.Font] + FView.Px(1)), GroundColor(Run.Ground));
        Col := ToneColor(Run.Tone);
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

function TKitLayout.ParaAtY(Y: Integer): Integer;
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

function TKitLayout.PosInFrag(P: TKitPara; const F: TKitFrag; X: Integer): Integer;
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

function TKitLayout.PosAt(X, Y: Integer): Integer;
var
  I, L, K: Integer;
  P: TKitPara;
  Ln: TKitLine;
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

function TKitLayout.LinkAt(X, Y: Integer): Integer;
var
  I, L, K: Integer;
  P: TKitPara;
  Ln: TKitLine;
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

function TKitLayout.LinkRect(I: Integer; out R: TRect): Boolean;
var
  N, L, K: Integer;
  P: TKitPara;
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

function TKitLayout.TextLength: Integer;
begin
  if FParas.Count = 0 then Result := 0
  else
  begin
    Number;
    Result := Paras[FParas.Count - 1].Start + Paras[FParas.Count - 1].Len;
  end;
end;

function TKitLayout.TextOf(From, Upto: Integer): WideString;
var
  I, A, B: Integer;
  P: TKitPara;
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

function TKitLayout.Text: WideString;
begin
  Result := TextOf(0, TextLength);
end;

function TKitLayout.FlatText: WideString;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to FParas.Count - 1 do Result := Result + Paras[I].Text + #13;
end;

function TKitLayout.PosTop(Pos: Integer): Integer;
var
  I, L: Integer;
  P: TKitPara;
  Ln: TKitLine;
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

function TKitLayout.NaturalWidth: Integer;
var
  I, L: Integer;
  P: TKitPara;
  Ln: TKitLine;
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

procedure TKitLayout.AddMark(From, Upto: Integer);
begin
  SetLength(FMarks, Length(FMarks) + 1);
  FMarks[High(FMarks)] := Point(From, Upto);
end;

procedure TKitLayout.ClearMarks;
begin
  FMarks := nil;
end;

{ ---------------------------------------------------------------- TKitBlock }

constructor TKitBlock.Create(AView: TKitBlockView; AParent: TKitBlock; AStyle: TKitBlockStyle);
begin
  inherited Create;
  FView := AView;
  FParent := AParent;
  FStyle := AStyle;
  FExpanded := AStyle <> ksRow;
  if AParent = nil then FSpaceBefore := BlockGap else FSpaceBefore := 2;
end;

destructor TKitBlock.Destroy;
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

procedure TKitBlock.MakeTable(Columns: Integer);
begin
  if Columns < 1 then Columns := 1;
  FColumns := Columns;
  if FCells = nil then FCells := TList.Create;
end;

function TKitBlock.AddCell: TKitLayout;
begin
  Result := TKitLayout.Create(FView);
  FCells.Add(Result);
  FMeasured := False;
end;

function TKitBlock.CellCount: Integer;
begin
  if FCells = nil then Result := 0 else Result := FCells.Count;
end;

function TKitBlock.Cell(I: Integer): TKitLayout;
begin
  Result := TKitLayout(FCells[I]);
end;

function TKitBlock.LayoutCount: Integer;
begin
  Result := 2 + CellCount;
end;

function TKitBlock.Layout(I: Integer): TKitLayout;
begin
  case I of
    0: Result := FHeader;
    1: Result := FBody;
  else
    Result := Cell(I - 2);
  end;
end;

function TKitBlock.TableShown: Boolean;
begin
  Result := (FColumns > 0) and (CellCount > 0) and ((FStyle <> ksRow) or FExpanded);
end;

{ the table laid out at X, Y within MaxW: each column as wide as its widest cell's text, the wide ones narrowed in
  proportion when they do not fit; each row as high as its highest cell; its height }
function TKitBlock.LayTable(X, Y, MaxW: Integer): Integer;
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
      { the text moved down as a card's is (TextShift): a line's capitals in the middle of the padding }
      FCellRects[I] := Rect(Left, FRowY[R] + 1 + PadY + FView.TextShift, FColX[C + 1] - PadX, 0);
    end;
    FRowY[R + 1] := FRowY[R] + H + PadY * 2 + 1;
    for C := 0 to FColumns - 1 do
      if R * FColumns + C < CellCount then FCellRects[R * FColumns + C].Bottom := FRowY[R + 1] - PadY;
  end;
  Result := FRowY[Rows] - Y + 1;
end;

{ the table: the header's ground, the lines between the cells and round them, the cells' text (a selection's too) }
procedure TKitBlock.PaintTable(DC: HDC; OX, OY: Integer; const Clip: TRect);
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

function TKitBlock.Header: TKitLayout;
begin
  if FHeader = nil then FHeader := TKitLayout.Create(FView);
  Result := FHeader;
end;

function TKitBlock.Body: TKitLayout;
begin
  if FBody = nil then FBody := TKitLayout.Create(FView);
  Result := FBody;
end;

function TKitBlock.HasHeader: Boolean;
begin
  Result := (FHeader <> nil) and not FHeader.IsEmpty;
end;

function TKitBlock.HasBody: Boolean;
begin
  Result := (FBody <> nil) and not FBody.IsEmpty;
end;

function TKitBlock.AddChild(AStyle: TKitBlockStyle): TKitBlock;
begin
  if FChildren = nil then FChildren := TList.Create;
  Result := TKitBlock.Create(FView, Self, AStyle);
  FChildren.Add(Result);
  Changed;
end;

function TKitBlock.GetChild(I: Integer): TKitBlock;
begin
  Result := TKitBlock(FChildren[I]);
end;

function TKitBlock.GetChildCount: Integer;
begin
  if FChildren = nil then Result := 0 else Result := FChildren.Count;
end;

function TKitBlock.GetButtonCount: Integer;
begin
  Result := Length(FButtons);
end;

procedure TKitBlock.AddButton(const Caption: WideString; Id: Integer; Primary: Boolean);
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

procedure TKitBlock.ClearButtons;
begin
  if Length(FButtons) = 0 then Exit;
  SetLength(FButtons, 0);
  Changed;
end;

function TKitBlock.ButtonRect(I: Integer): TRect;
begin
  if (I >= 0) and (I <= High(FButtons)) then Result := FButtons[I].R else Result := Rect(0, 0, 0, 0);
end;

function TKitBlock.ButtonCaption(I: Integer): WideString;
begin
  if (I >= 0) and (I <= High(FButtons)) then Result := FButtons[I].Caption else Result := '';
end;

procedure TKitBlock.AddAction(const Caption: WideString; Id: Integer);
var
  N: Integer;
begin
  N := Length(FActions);
  SetLength(FActions, N + 1);
  FActions[N].Caption := Caption;
  FActions[N].Id := Id;
end;

procedure TKitBlock.ClearActions;
begin
  SetLength(FActions, 0);
end;

function TKitBlock.CanToggle: Boolean;
begin
  Result := (FStyle = ksRow) and (HasBody or (ChildCount > 0));
end;

procedure TKitBlock.Changed;
var
  B: TKitBlock;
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
function TKitBlock.BodyLeft: Integer;
begin
  Result := FBodyX;
  if FBodyFramed then Inc(Result, FView.Px(BoxPad));
end;

{ the block, its texts and its children measured and laid out again at the next layout (other fonts) }
procedure TKitBlock.Remeasure;
var
  I: Integer;
begin
  FMeasured := False;
  if FHeader <> nil then FHeader.FWidth := -1;
  if FBody <> nil then FBody.FWidth := -1;
  for I := 0 to ChildCount - 1 do Children[I].Remeasure;
end;

procedure TKitBlock.SetExpanded(Value: Boolean);
begin
  if Value = FExpanded then Exit;
  FExpanded := Value;
  Changed;
end;

procedure TKitBlock.SetGlyph(Value: TKitGlyph);
begin
  if Value = FGlyph then Exit;
  FGlyph := Value;
  if FView <> nil then FView.Invalidate;
end;

function TKitBlock.BodyShown: Boolean;
begin
  Result := HasBody and ((FStyle <> ksRow) or FExpanded);
end;

function TKitBlock.ChildrenShown: Boolean;
begin
  Result := (ChildCount > 0) and ((FStyle <> ksRow) or FExpanded);
end;

{ the space inside the block's chrome round what it holds; a card's and an alert's text moved down by TextShift, the
  box as high }
function TKitBlock.Inset: TRect;
begin
  case FStyle of
    ksCard: Result := Rect(FView.Px(CardPadX), FView.Px(CardPadY), FView.Px(CardPadX), FView.Px(CardPadY));
    ksAlert: Result := Rect(FView.Px(12), FView.Px(6), FView.Px(8), FView.Px(6));
    ksCode: Result := Rect(FView.Px(8), 0, FView.Px(8), FView.Px(6));
  else
    Result := Rect(0, 0, 0, 0);
  end;
  if FStyle in [ksCard, ksAlert] then
  begin
    Inc(Result.Top, FView.TextShift);
    Dec(Result.Bottom, FView.TextShift);
  end;
end;

{ the buttons from X, Y on within MaxW, in a row (wrapped) or a column; the height they take }
function TKitBlock.LayButtons(X, Y, MaxW: Integer): Integer;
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
function LayRightToLeft(View: TKitBlockView; var Buttons: array of TKitButton; Right, Top, Bottom: Integer): Integer;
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

function TKitBlock.Measure(Width: Integer): Integer;
var
  In_: TRect;
  Y, X, W, I, BandH, Rx, BodyW: Integer;
  C: TKitBlock;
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
        FHeadX := FView.Px(8);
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
  if FStyle = ksCode then FBox := Rect(0, 0, Width, Y);
  FHeight := Y;
  FMeasured := True;
  Result := FHeight;
end;

procedure DrawChip(DC: HDC; View: TKitBlockView; const R: TRect; const Caption: WideString; Font: TKitFont;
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
procedure DrawSmallButton(DC: HDC; View: TKitBlockView; const R: TRect; const Caption: WideString; Ground: TColor;
  Hot, Down: Boolean);
begin
  if Hot then KitDrawAccent(DC, R, Ground, Down);
  View.UseFont(DC, kfSmall);
  SetBkMode(DC, TRANSPARENT);
  DrawTextAt(DC, R.Left + View.Px(6), View.CapsTextTop(R, kfSmall), Caption, 1, Length(Caption), ToneColor(ktGrey));
end;

procedure TKitBlock.Paint(DC: HDC; OX, OY: Integer; const Clip: TRect);
var
  R: TRect;
  I, From, Upto, S, GY: Integer;
  C: TKitBlock;
  Hot, Down: Boolean;
begin
  if (OY > Clip.Bottom) or (OY + FHeight < Clip.Top) then Exit;
  R := Rect(OX, OY, OX + FWidth, OY + FHeight);
  case FStyle of
    ksCard:
      begin
        KitFillRect(DC, R, GroundColor(kgCard));
        KitFrameRect(DC, R, KitBlend(clBtnShadow, clWindow, 70));
      end;
    ksAlert:
      begin
        KitFillRect(DC, R, KitBlend(clRed, clWindow, 7));
        KitFillRect(DC, Rect(R.Left, R.Top, R.Left + FView.Px(3), R.Bottom), ToneColor(ktError));
      end;
    ksCode:
      begin
        KitFillRect(DC, R, GroundColor(kgCode));
        KitFillRect(DC, Rect(R.Left, R.Top, R.Right, R.Top + FRowH), GroundColor(kgHeader));
        KitFrameRect(DC, R, LineColor);
      end;
    ksRow:
      begin
        S := FView.FontHeight(kfText);
        GY := OY + FHeadY + FView.Px(3) div 2;
        if CanToggle then KitDrawChevron(DC, OX, GY, S, FExpanded, ToneColor(ktGrey), FView.Px(1));
        DrawGlyph(DC, FGlyph, OX + FView.Px(RowToggleW), GY, S, FView.FSpin, FView.Px(2));
      end;
  end;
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

{ ---------------------------------------------------------------- TKitBlockView }

constructor TKitBlockView.Create(AOwner: TComponent);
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
end;

destructor TKitBlockView.Destroy;
var
  I: Integer;
begin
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

procedure TKitBlockView.CreateParams(var Params: TCreateParams);
begin
  inherited;
  Params.Style := Params.Style or WS_VSCROLL;
  Params.WindowClass.style := Params.WindowClass.style and not (CS_HREDRAW or CS_VREDRAW);
end;

{ a new window takes the editor's font as it is now: the notice of a change does not reach a window that did not
  exist }
procedure TKitBlockView.CreateWnd;
var
  Name: string;
  Size: Integer;
begin
  inherited;
  KitCodeFont(Name, Size);
  SetCodeFont(Name, Size);
  UpdateScrollBar;
end;

procedure TKitBlockView.FreeFonts;
var
  F: TKitFont;
begin
  if FDC <> 0 then SelectObject(FDC, GetStockObject(SYSTEM_FONT));
  for F := Low(TKitFont) to High(TKitFont) do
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
procedure TKitBlockView.MakeFonts;
var
  LF, Base: TLogFont;
  F: TKitFont;
  Ppi: Integer;
  TM: TTextMetric;
  GM: TGlyphMetrics;
  Mat: TMat2;
  Old: HGDIOBJ;
  Probe: HFONT;
begin
  FreeFonts;
  FillChar(Mat, SizeOf(Mat), 0);
  Mat.eM11.value := 1;
  Mat.eM22.value := 1;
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
  for F := Low(TKitFont) to High(TKitFont) do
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
    { the top of a line's ink: the higher of a capital's and an ascender's, from the hinted outlines of H and h;
      without an outline, the ascent below the internal leading }
    FCapTops[F] := TM.tmInternalLeading;
    if GetGlyphOutlineW(FDC, Ord('H'), GGO_METRICS, GM, 0, nil, Mat) <> GDI_ERROR then
      FCapTops[F] := TM.tmAscent - GM.gmptGlyphOrigin.Y;
    if (GetGlyphOutlineW(FDC, Ord('h'), GGO_METRICS, GM, 0, nil, Mat) <> GDI_ERROR) and
      (TM.tmAscent - GM.gmptGlyphOrigin.Y < FCapTops[F]) then
      FCapTops[F] := TM.tmAscent - GM.gmptGlyphOrigin.Y;
    if (FCapTops[F] < 0) or (FCapTops[F] >= TM.tmAscent) then FCapTops[F] := TM.tmInternalLeading;
    FCapHeights[F] := TM.tmAscent - FCapTops[F];
    SelectObject(FDC, Old);
  end;
  FUnit := FHeights[kfText];
  if FUnit < 8 then FUnit := 16;
  FFontsMade := True;
end;

function TKitBlockView.Px(N: Integer): Integer;
begin
  if not FFontsMade then MakeFonts;
  Result := MulDiv(N, FUnit, 16);
  if (N > 0) and (Result < 1) then Result := 1;
end;

function TKitBlockView.FontHeight(F: TKitFont): Integer;
begin
  if not FFontsMade then MakeFonts;
  Result := FHeights[F];
end;

{ A chip's height: its text's cell and 5 px above and below it, as CapsBoxHeight }
function TKitBlockView.ChipHeight: Integer;
begin
  Result := CapsBoxHeight(kfText, Px(10));
end;

{ the height of a box round a line of F: its cell and Pad, less the pixel that would leave the capitals one pixel
  nearer one edge than the other }
function TKitBlockView.CapsBoxHeight(F: TKitFont; Pad: Integer): Integer;
begin
  if not FFontsMade then MakeFonts;
  Result := FCapHeights[F] + ((FHeights[F] + Pad - FCapHeights[F]) div 2) * 2;
end;

{ the top of a line of F with its ink above the baseline - capitals, ascenders - centred in R, not its cell: the
  internal leading holds no ink, and the descent below the baseline holds ink only for a few letters }
function TKitBlockView.CapsTextTop(const R: TRect; F: TKitFont): Integer;
begin
  if not FFontsMade then MakeFonts;
  Result := R.Top + (R.Bottom - R.Top - FCapHeights[F]) div 2 - FCapTops[F];
end;

{ text in a box with equal padding: the lines' capitals one pixel or two below their cell's top, the descent and
  TextLineGap below their baseline - this much lower, and the capitals of one line lie in the middle }
function TKitBlockView.TextShift: Integer;
begin
  if not FFontsMade then MakeFonts;
  Result := (FHeights[kfText] - FAscents[kfText] + Px(TextLineGap) - FCapTops[kfText] + 1) div 2;
  if Result < 0 then Result := 0;
end;

function TKitBlockView.UseFont(DC: HDC; F: TKitFont): HDC;
begin
  if not FFontsMade then MakeFonts;
  if DC = 0 then DC := FDC;
  SelectObject(DC, FFonts[F]);
  Result := DC;
end;

procedure TKitBlockView.SetCodeFont(const Name: string; Size: Integer);
begin
  if (Name = FCodeFontName) and (Size = FCodeFontSize) and FFontsMade then Exit;
  FCodeFontName := Name;
  FCodeFontSize := Size;
  FontsChanged;
end;

procedure TKitBlockView.CMFontChanged(var Message: TMessage);
begin
  inherited;
  FontsChanged;
end;

{ the pointer is over item Index of Area (Block's; nil: the hovered block's actions), Down: pressed there too }
function TKitBlockView.IsHot(Area: TKitHitArea; Block: TKitBlock; Index: Integer; out Down: Boolean): Boolean;
begin
  Result := (FHot.Area = Area) and (FHot.Index = Index) and ((Block = nil) or (FHot.Block = Block));
  Down := Result and (FDown.Area = Area) and (FDown.Index = Index) and ((Block = nil) or (FDown.Block = Block));
end;

{ the fonts made again and every block, child and text laid out in them, once }
procedure TKitBlockView.FontsChanged;
var
  I: Integer;
begin
  MakeFonts;
  FLaidWidth := -1;
  for I := 0 to FBlocks.Count - 1 do Blocks[I].Remeasure;
  Relayout;
end;

procedure TKitBlockView.WndProc(var Message: TMessage);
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
  { RAD Studio's theme changed: the colours are the theme's when painted }
  if (Message.Msg = CM_SYSCOLORCHANGE) and HandleAllocated then Invalidate;
end;

function TKitBlockView.Add(AStyle: TKitBlockStyle): TKitBlock;
begin
  Result := TKitBlock.Create(Self, nil, AStyle);
  FBlocks.Add(Result);
  BlockChanged(Result);
end;

procedure TKitBlockView.Remove(Block: TKitBlock);
begin
  if FBlocks.Remove(Block) < 0 then Exit;
  ForgetMatches;
  if FHover = Block then FHover := nil;
  ForgetPointer;
  Block.Free;
  FPartsStale := True;
  Relayout;
end;

procedure TKitBlockView.Clear;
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
  TKitMatch = class
  public
    Block: TKitBlock;
    Layout: TKitLayout;
    Pos, Len: Integer;
  end;

{ the matches forgotten (their blocks may be gone: their marks are cleared by the next find, which walks the blocks) }
procedure TKitBlockView.ForgetMatches;
var
  I: Integer;
begin
  for I := 0 to FMatches.Count - 1 do TObject(FMatches[I]).Free;
  FMatches.Clear;
  FFindIndex := -1;
end;

function TKitBlockView.FindCount: Integer;
begin
  Result := FMatches.Count;
end;

{ every block's marks cleared, folded ones' too }
procedure ClearBlockMarks(B: TKitBlock);
var
  I: Integer;
begin
  for I := 0 to B.LayoutCount - 1 do
    if B.Layout(I) <> nil then B.Layout(I).ClearMarks;
  for I := 0 to B.ChildCount - 1 do ClearBlockMarks(B.Children[I]);
end;

procedure TKitBlockView.EndFind;
var
  I: Integer;
begin
  ForgetMatches;
  for I := 0 to FBlocks.Count - 1 do ClearBlockMarks(Blocks[I]);
  Invalidate;
end;

procedure TKitBlockView.Find(const Text: WideString; Step: Integer);
var
  OldLayout: TKitLayout;
  OldPos, I, N: Integer;
  Wanted: WideString;

  procedure Look(B: TKitBlock; L: TKitLayout);
  var
    S: WideString;
    P, From: Integer;
    M: TKitMatch;
  begin
    if L = nil then Exit;
    S := WideUpperCase(L.FlatText);
    From := 0;
    repeat
      P := Pos(Wanted, Copy(S, From + 1, MaxInt));
      if P = 0 then Break;
      M := TKitMatch.Create;
      M.Block := B;
      M.Layout := L;
      M.Pos := From + P - 1;
      M.Len := Length(Wanted);
      FMatches.Add(M);
      L.AddMark(M.Pos, M.Pos + M.Len);
      From := M.Pos + M.Len;
    until False;
  end;

  procedure Walk(B: TKitBlock);
  var
    K: Integer;
  begin
    for K := 0 to B.LayoutCount - 1 do Look(B, B.Layout(K));
    for K := 0 to B.ChildCount - 1 do Walk(B.Children[K]);
  end;

  { the top of the first block (or its row shown) at the match, in the content's coordinates }
  function MatchTop(M: TKitMatch): Integer;
  var
    B: TKitBlock;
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
    OldLayout := TKitMatch(FMatches[FFindIndex]).Layout;
    OldPos := TKitMatch(FMatches[FFindIndex]).Pos;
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
      if (TKitMatch(FMatches[I]).Layout = OldLayout) and (TKitMatch(FMatches[I]).Pos = OldPos) then
      begin
        FFindIndex := (I + Step + N) mod N;
        Break;
      end;
  if FFindIndex < 0 then
  begin
    { the first from the view's top on, else the first }
    FFindIndex := 0;
    for I := 0 to N - 1 do
      if MatchTop(TKitMatch(FMatches[I])) >= FScrollY then
      begin
        FFindIndex := I;
        Break;
      end;
  end;
  ShowMatch(FFindIndex);
end;

{ match I selected: the rows round it opened, scrolled into view a third from the top when it is out of it }
procedure TKitBlockView.ShowMatch(I: Integer);
var
  M: TKitMatch;
  B: TKitBlock;
  K, Y: Integer;
begin
  M := TKitMatch(FMatches[I]);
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
  Y := TKitPart(FParts[K]).Y + M.Layout.PosTop(M.Pos);
  if (Y < FScrollY) or (Y + FontHeight(kfText) > FScrollY + ViewHeight) then SetScroll(Y - ViewHeight div 3);
  Invalidate;
end;

procedure TKitBlockView.ClearSelection;
begin
  FSelA.Layout := nil;
  FSelB.Layout := nil;
end;

{ what the pointer was over, pressed and selected: gone with the blocks it was in }
procedure TKitBlockView.ForgetPointer;
begin
  FHot.Area := khNone;
  FDown.Area := khNone;
  ClearSelection;
end;

function TKitBlockView.BlockCount: Integer;
begin
  Result := FBlocks.Count;
end;

function TKitBlockView.GetBlock(I: Integer): TKitBlock;
begin
  Result := TKitBlock(FBlocks[I]);
end;

function TKitBlockView.LastBlock: TKitBlock;
begin
  if FBlocks.Count = 0 then Result := nil else Result := Blocks[FBlocks.Count - 1];
end;

procedure TKitBlockView.BeginUpdate;
begin
  Inc(FUpdating);
end;

procedure TKitBlockView.EndUpdate;
begin
  if FUpdating > 0 then Dec(FUpdating);
  if FUpdating = 0 then Relayout;
end;

procedure TKitBlockView.BlockChanged(Block: TKitBlock);
begin
  FPartsStale := True;
  if FUpdating = 0 then Relayout;
end;

function TKitBlockView.ContentWidth: Integer;
begin
  Result := ClientWidth - Px(MarginX) * 2;
  if Result < Px(40) then Result := Px(40);
end;

function TKitBlockView.WorkHeight: Integer;
begin
  if FWorking then Result := Px(WorkStripH) else Result := 0;
end;

function TKitBlockView.ViewHeight: Integer;
begin
  Result := ClientHeight - WorkHeight;
  if Result < 0 then Result := 0;
end;

function TKitBlockView.MaxScroll: Integer;
begin
  Result := FContentH - ViewHeight;
  if Result < 0 then Result := 0;
end;

function TKitBlockView.AtEnd: Boolean;
begin
  Result := FScrollY >= MaxScroll - 2;
end;

{ the blocks measured for the width (those that changed, all of them for another width), placed one under the other;
  the view at the end while it follows it, else where it was - and the new text box when text came below }
{ the blocks measured for the content width W, one under the other (Place: their tops set); the height of them all,
  the margins included }
function TKitBlockView.LayBlocks(W: Integer; Place: Boolean): Integer;
var
  I: Integer;
  B: TKitBlock;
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

procedure TKitBlockView.Relayout;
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

function TKitBlockView.ContentHeightAt(AClientWidth: Integer): Integer;
var
  W: Integer;
begin
  W := AClientWidth - Px(MarginX) * 2;
  if W < Px(40) then W := Px(40);
  Result := LayBlocks(W, False);
  { the blocks measured again for the width they are shown at }
  if W <> FLaidWidth then Relayout;
end;

procedure TKitBlockView.UpdateScrollBar;
var
  SI: TScrollInfo;
begin
  if not HandleAllocated then Exit;
  FillChar(SI, SizeOf(SI), 0);
  SI.cbSize := SizeOf(SI);
  SI.fMask := SIF_RANGE or SIF_PAGE or SIF_POS;
  SI.nMin := 0;
  SI.nMax := FContentH - 1;
  SI.nPage := ViewHeight;
  SI.nPos := FScrollY;
  SetScrollInfo(Handle, SB_VERT, SI, True);
end;

procedure TKitBlockView.SetScroll(Y: Integer);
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

procedure TKitBlockView.ScrollToBlock(B: TKitBlock);
var
  X, Y: Integer;
begin
  if BlockOrigin(B, X, Y) then SetScroll(FScrollY + Y);
end;

procedure TKitBlockView.ScrollToEnd;
begin
  FFollow := True;
  SetScroll(MaxScroll);
  SetBehind(False);
end;

{ a step of the scroll bar's (Code: SB_LINEUP .. SB_BOTTOM), a line Line pixels; False: no such step }
function TKitBlockView.ScrollBy(Code, Line: Integer): Boolean;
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

procedure TKitBlockView.WMVScroll(var Message: TWMVScroll);
var
  SI: TScrollInfo;
begin
  case Message.ScrollCode of
    SB_LINEUP .. SB_PAGEDOWN, SB_TOP, SB_BOTTOM: ScrollBy(Message.ScrollCode, Px(ScrollLine) * 3);
    SB_THUMBTRACK, SB_THUMBPOSITION:
      begin
        FillChar(SI, SizeOf(SI), 0);
        SI.cbSize := SizeOf(SI);
        SI.fMask := SIF_TRACKPOS;
        GetScrollInfo(Handle, SB_VERT, SI);
        SetScroll(SI.nTrackPos);
      end;
  end;
end;

procedure TKitBlockView.WMMouseWheel(var Message: TMessage);
var
  Delta: Integer;
begin
  Delta := SmallInt(HiWord(Message.WParam));
  SetScroll(FScrollY - MulDiv(Delta, Px(ScrollLine) * 3, 120));
  Message.Result := 1;
end;

procedure TKitBlockView.WMSize(var Message: TWMSize);
begin
  inherited;
  { the reader at the end stays there; elsewhere the same place from the top }
  Relayout;
  MoveNewTextBox;
end;

procedure TKitBlockView.WMWindowPosChanged(var Message: TWMWindowPosChanged);
begin
  inherited;
  if (FNewTextBox <> nil) and FNewTextBox.Visible then MoveNewTextBox;
end;

procedure TKitBlockView.WMEraseBkgnd(var Message: TWMEraseBkgnd);
begin
  Message.Result := 1;
end;

procedure TKitBlockView.WMGetDlgCode(var Message: TWMGetDlgCode);
begin
  Message.Result := DLGC_WANTARROWS;
end;

{ the blocks shown into a bitmap, then onto the window at once: no flicker }
procedure TKitBlockView.Paint;
var
  DC, MemDC: HDC;
  Bmp: HBITMAP;
  OldBmp: HGDIOBJ;
  R, Clip: TRect;
  I, OY, X: Integer;
  B: TKitBlock;
begin
  if not FFontsMade then MakeFonts;
  DC := Canvas.Handle;
  R := ClientRect;
  if (R.Right <= 0) or (R.Bottom <= 0) then Exit;
  MemDC := CreateCompatibleDC(DC);
  Bmp := CreateCompatibleBitmap(DC, R.Right, R.Bottom);
  OldBmp := SelectObject(MemDC, Bmp);
  try
    KitFillRect(MemDC, R, Color);
    Clip := Rect(0, 0, R.Right, ViewHeight);
    IntersectClipRect(MemDC, 0, 0, R.Right, ViewHeight);
    X := Px(MarginX);
    OY := -FScrollY;
    for I := 0 to FBlocks.Count - 1 do
    begin
      B := Blocks[I];
      if OY + B.FTop > Clip.Bottom then Break;
      if OY + B.FTop + B.FHeight < Clip.Top then Continue;
      B.Paint(MemDC, X, OY + B.FTop, Clip);
    end;
    PaintActions(MemDC);
    SelectClipRgn(MemDC, 0);
    if FTopLine then KitFillRect(MemDC, Rect(0, 0, R.Right, 1), LineColor);
    PaintWork(MemDC);
    BitBlt(DC, 0, 0, R.Right, R.Bottom, MemDC, 0, 0, SRCCOPY);
  finally
    SelectObject(MemDC, OldBmp);
    DeleteObject(Bmp);
    DeleteDC(MemDC);
  end;
end;

{ the actions of the block under the pointer, at its top right, over it }
procedure TKitBlockView.LayActions;
var
  Y, H, BX, BY: Integer;
  B: TKitBlock;
begin
  B := FHover;
  if (B = nil) or (Length(B.FActions) = 0) then Exit;
  if not BlockOrigin(B, BX, BY) then Exit;
  H := CapsBoxHeight(kfSmall, Px(6));
  Y := BY - H div 2;
  if Y < Px(2) then Y := Px(2);
  LayRightToLeft(Self, B.FActions, BX + B.FWidth - Px(4), Y, Y + H);
end;

procedure TKitBlockView.PaintActions(DC: HDC);
var
  I: Integer;
  B: TKitBlock;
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
procedure TKitBlockView.PaintWork(DC: HDC);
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
  G := FontHeight(kfText);
  X := Px(MarginX);
  Y := R.Top + (R.Bottom - R.Top - G) div 2;
  DrawGlyph(DC, kyRunning, X, Y, G, FSpin, 1);
  Inc(X, G + Px(8));
  UseFont(DC, kfText);
  SetBkMode(DC, TRANSPARENT);
  T := FWorkText;
  DrawTextAt(DC, X, Y, T, 1, Length(T), ToneColor(ktText));
  Inc(X, TextSize(DC, T, 1, Length(T)));
  Secs := (GetTickCount - FWorkStart) div 1000;
  T := WideString(' ') + WideChar($00B7) + WideString(' ' + IntToStr(Secs) + ' s');
  if FWorkHint <> '' then T := T + WideString(' ') + WideChar($00B7) + WideString(' ') + FWorkHint;
  DrawTextAt(DC, X, Y, T, 1, Length(T), ToneColor(ktGrey));
end;

procedure TKitBlockView.StartWork(const Text: WideString);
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

procedure TKitBlockView.SetWorkText(const Text: WideString);
begin
  if Text = FWorkText then Exit;
  FWorkText := Text;
  if FWorking then InvalidateRect(Handle, nil, False);
end;

procedure TKitBlockView.StopWork;
begin
  if not FWorking then Exit;
  FWorking := False;
  FTimer.Enabled := False;
  Relayout;
end;

procedure TKitBlockView.TimerTick(Sender: TObject);
begin
  FSpin := (FSpin + 1) and 7;
  if HandleAllocated then InvalidateRect(Handle, nil, False);
end;

{ ---------------------------------------------------------------- the new text box }

procedure TKitBlockView.SetBehind(Value: Boolean);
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
    FNewTextBox.Prepare(Self, FNewTextCaption, Color);
    MoveNewTextBox;
    FNewTextBox.BringToFront;
    FNewTextBox.Visible := True;
  end
  else if FNewTextBox <> nil then FNewTextBox.Visible := False;
end;

{ the box centred over the view, above its foot (and the work strip); placed before it shows too - a box shown where
  it was made lay in the parent's top left corner }
procedure TKitBlockView.MoveNewTextBox;
begin
  if (FNewTextBox = nil) or not HandleAllocated or (csDestroying in ComponentState) then Exit;
  FNewTextBox.PlaceOver(Self, ViewHeight - Px(8));
end;

procedure TKitBlockView.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (AComponent = FNewTextBox) then FNewTextBox := nil;
end;

procedure TKitBlockView.NewTextBoxClick(Sender: TObject);
begin
  ScrollToEnd;
  if CanFocus then SetFocus;
end;

{ ---------------------------------------------------------------- the parts shown, selection, hits }

function TopOf(B: TKitBlock): TKitBlock;
begin
  Result := B;
  while Result.FParent <> nil do Result := Result.FParent;
end;

function TKitBlockView.BlockOrigin(B: TKitBlock; out X, Y: Integer): Boolean;
var
  P: TKitBlock;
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

function TKitBlockView.BlockRect(B: TKitBlock; out R: TRect): Boolean;
var
  X, Y: Integer;
begin
  Result := BlockOrigin(B, X, Y);
  if Result then R := Rect(X, Y, X + B.FWidth, Y + B.FHeight);
end;

{ the layouts shown, in their order, with their places in the content }
procedure TKitBlockView.BuildParts;
var
  I: Integer;

  procedure AddPart(L: TKitLayout; B: TKitBlock; X, Y: Integer);
  var
    P: TKitPart;
  begin
    P := TKitPart.Create;
    P.Layout := L;
    P.Block := B;
    P.X := X;
    P.Y := Y;
    FParts.Add(P);
  end;

  procedure Walk(B: TKitBlock; X, Y: Integer);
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

function TKitBlockView.PartIndex(L: TKitLayout): Integer;
var
  I: Integer;
begin
  for I := 0 to FParts.Count - 1 do
    if TKitPart(FParts[I]).Layout = L then
    begin
      Result := I;
      Exit;
    end;
  Result := -1;
end;

{ the text point nearest the client point X, Y: in the last part that begins above it }
function TKitBlockView.PointAt(X, Y: Integer): TKitTextPoint;
var
  I, CY: Integer;
  P: TKitPart;
begin
  BuildParts;
  Result.Layout := nil;
  Result.Pos := 0;
  if FParts.Count = 0 then Exit;
  CY := Y + FScrollY;
  P := TKitPart(FParts[0]);
  if CY < P.Y then
  begin
    Result.Layout := P.Layout;
    Result.Pos := 0;
    Exit;
  end;
  for I := 0 to FParts.Count - 1 do
    if TKitPart(FParts[I]).Y <= CY then P := TKitPart(FParts[I]);
  Result.Layout := P.Layout;
  if CY >= P.Y + P.Layout.Height then Result.Pos := P.Layout.TextLength
  else Result.Pos := P.Layout.PosAt(X - P.X, CY - P.Y);
end;

function TKitBlockView.SelOrdered(out A, B: TKitTextPoint): Boolean;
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

procedure TKitBlockView.SelRange(L: TKitLayout; out SelFrom, SelTo: Integer);
var
  A, B: TKitTextPoint;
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

function TKitBlockView.HasSelection: Boolean;
var
  A, B: TKitTextPoint;
begin
  Result := SelOrdered(A, B);
end;

function TKitBlockView.SelectedText: WideString;
var
  A, B: TKitTextPoint;
  I, IA, IB, From, Upto: Integer;
  L: TKitLayout;
  S: WideString;
begin
  Result := '';
  if not SelOrdered(A, B) then Exit;
  IA := PartIndex(A.Layout);
  IB := PartIndex(B.Layout);
  for I := IA to IB do
  begin
    L := TKitPart(FParts[I]).Layout;
    if I = IA then From := A.Pos else From := 0;
    if I = IB then Upto := B.Pos else Upto := L.TextLength;
    S := L.TextOf(From, Upto);
    if (Result <> '') and (S <> '') and (Copy(Result, Length(Result) - 1, 2) <> #13#10) then
      Result := Result + #13#10;
    Result := Result + S;
  end;
end;

procedure TKitBlockView.CopyToClipboard;
var
  S: WideString;
begin
  S := SelectedText;
  if S <> '' then KitSetClipboardText(Handle, S);
end;

procedure TKitBlockView.SelectAll;
begin
  BuildParts;
  if FParts.Count = 0 then Exit;
  FSelA.Layout := TKitPart(FParts[0]).Layout;
  FSelA.Pos := 0;
  FSelB.Layout := TKitPart(FParts[FParts.Count - 1]).Layout;
  FSelB.Pos := FSelB.Layout.TextLength;
  Invalidate;
end;

{ what lies under a block's point (BX, BY: the block's client origin) }
function TKitBlockView.BlockHit(B: TKitBlock; BX, BY, X, Y: Integer; var Hit: TKitHit): Boolean;
var
  I, RX, RY, L: Integer;
  C: TKitBlock;

  function InLayout(Layout: TKitLayout; LX, LY: Integer): Boolean;
  var
    K: Integer;
  begin
    Result := (Layout <> nil) and (X >= LX) and (Y >= LY) and (Y < LY + Layout.Height);
    if not Result then Exit;
    BuildParts;
    Hit.Block := B;
    Hit.Part := nil;
    K := PartIndex(Layout);
    if K >= 0 then Hit.Part := TKitPart(FParts[K]);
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

function TKitBlockView.HitAt(X, Y: Integer): TKitHit;
var
  I: Integer;
  B: TKitBlock;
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

procedure TKitBlockView.WMSetCursor(var Message: TWMSetCursor);
var
  MP: DWORD;
  P: TPoint;
  H: TKitHit;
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
  case H.Area of
    khLink, khButton, khToggle, khAction: C := IDC_HAND;
    khText: C := IDC_IBEAM;
  else
    C := IDC_ARROW;
  end;
  Windows.SetCursor(LoadCursor(0, C));
  Message.Result := 1;
end;

procedure TKitBlockView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  T: TKitTextPoint;
begin
  inherited;
  if CanFocus and not Focused then SetFocus;
  if Button <> mbLeft then Exit;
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

procedure TKitBlockView.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  H: TKitHit;
  B: TKitBlock;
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

procedure TKitBlockView.CMMouseLeave(var Message: TMessage);
begin
  inherited;
  if (FHover <> nil) or (FHot.Area <> khNone) then
  begin
    FHover := nil;
    FHot.Area := khNone;
    Invalidate;
  end;
end;

procedure TKitBlockView.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  H: TKitHit;
  D: TKitHit;
begin
  inherited;
  if Button <> mbLeft then Exit;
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

procedure TKitBlockView.KeyDown(var Key: Word; Shift: TShiftState);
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
function TKitBlockView.FindLink(I: Integer; out Layout: TKitLayout; out Index: Integer): Integer;
var
  N: Integer;

  procedure FromLayout(L: TKitLayout);
  begin
    if L = nil then Exit;
    if (I >= N) and (I < N + L.Links.Count) then
    begin
      Layout := L;
      Index := I - N;
    end;
    Inc(N, L.Links.Count);
  end;

  procedure Walk(B: TKitBlock);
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

function TKitBlockView.LinkCount: Integer;
var
  L: TKitLayout;
  K: Integer;
begin
  Result := FindLink(-1, L, K);
end;

function TKitBlockView.LinkTarget(I: Integer): string;
var
  L: TKitLayout;
  K: Integer;
begin
  FindLink(I, L, K);
  if L <> nil then Result := L.Links[K] else Result := '';
end;

function TKitBlockView.LinkPoint(I: Integer; out P: TPoint): Boolean;
var
  L: TKitLayout;
  K, Index: Integer;
  Part: TKitPart;
  R: TRect;
begin
  Result := False;
  FindLink(I, L, Index);
  if L = nil then Exit;
  BuildParts;
  K := PartIndex(L);
  if K < 0 then Exit;
  Part := TKitPart(FParts[K]);
  if not Part.Layout.LinkRect(Index, R) then Exit;
  P := Point(Part.X + R.Left + 2, Part.Y + R.Top + (R.Bottom - R.Top) div 2 - FScrollY);
  Result := True;
end;

{$ENDIF}
