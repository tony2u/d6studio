{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdSciMinimap;

{ D6 Studio - the code editor's minimap: the text in miniature in a strip between the editor's text
  and its vertical scroll bar (Editor Options | Display | Scroll bars | Minimap).

  Every character is a cell of a few pixels in its style's colour, a line two cells high, its top and
  bottom half shaded by the kind of character (GlyphShade: a capital, a small letter, one with a descender,
  a dot ...). In the large map a printable ASCII character takes its shape from the editor's font instead
  (FontName): drawn once in black at several times the cell's size, reduced to the cell - a pixel the
  glyph covers enough the full colour, one it barely touches none -, kept per cell size and font
  (BuildGlyphs); in the normal map the shapes' pixels, as many as the shading's, would make it solid.
  The lines in view lie in the visible-area box, a darker ground than the map's - a shade darker while the pointer is on it, darker still while it is dragged. The box moves as a
  scroll bar's thumb does: the strip's height stands for the whole text - the box at its top with the
  view at the text's start, at its bottom with the view at its end, in proportion between, never faster
  than line for line -, and the rows are drawn at their size, shifted so that the box lies over the
  lines in view (ReadView: Org). With Entire the map shows the whole text instead: a
  text taller than the strip has its rows squeezed into it - each pixel row of the map shows the
  first line of the rows it covers, a glyph's two halves become one shade below two pixels -, and the
  box (at least MinBoxRows rows high) lies where the lines in view are in the whole text.
  Also drawn: the caret's line, the selections and the ranges of the indicators the editor names
  (the find matches, Error Insight's errors and warnings) - a row with an error or a warning in a band of
  its colour as well, a squeezed row when any of the lines it stands for has one. It shows display lines: folded lines are left out, a
  wrapped line takes its rows.

  Like the scroll bars (SdSciScroll) it lives in the window's non-client area: WM_NCCALCSIZE takes
  its room from the client area's right, WM_NCPAINT paints it through a DIB section in one piece,
  WM_NCHITTEST names it HTBORDER, and its presses are handled here. A press beside the box brings the
  line drawn under the pointer into the middle of the view; a press on the box only takes it. Then the
  box is dragged: the pointer's way across the strip's height is the way through the whole text. The wheel scrolls the editor (the window's own); the
  pointer over it shows the code around its line in a tip beside it. It reads
  the text, the styles, the folding and the scrolling from the Scintilla window (SciCall); the
  editor styles what it shows and is not styled yet (OnStyleTo) and makes the tip's lines
  (OnPreview: none, no tip, unless Editor Options | Display | Minimap is Enabled + preview). A change of the text or of the marks repaints it once the
  messages waiting are done (Changed); a scroll, a new caret line or selection at the editor's next
  notification (Update). }

interface

uses
  Windows, Messages, Classes, Graphics, Controls, SdUI, SdHints;

type
  { Scintilla's Sci_TextRange (SCI_GETSTYLEDTEXT, SCI_GETTEXTRANGE) }
  TSciTextRange = record
    cpMin, cpMax: Integer;
    Text: PChar;
  end;

  TSciMapSci = function(Msg: Cardinal; W: Cardinal; L: Integer): Integer of object;
  { the text up to ToPos styled }
  TSciMapStyleTo = procedure(ToPos: Integer) of object;
  { the tip's lines for the document line Line: the code around it }
  TSciMapPreview = procedure(Line: Integer; var Lines: TTipLines) of object;

  { an indicator whose ranges the map tints, and its colour; Lines: a row with any of its ranges gets a band of the
    colour too (the errors, the warnings), so that a short range or a squeezed row's later lines still show. A later
    tint goes over an earlier one: its range on top, its band instead }
  TSciMapTint = record
    Indicator: Integer;
    Color: TColor;
    Lines: Boolean;
  end;
  TSciMapTints = array of TSciMapTint;

  TSciMapColors = record
    Ground: TColor;              // the map's
    View: TColor;                // the lines in view: the box's ground
    ViewHot, ViewDown: TColor;   // ... while the pointer is on it, while it is dragged
    Line: TColor;                // the 1 px line at its left edge, beside the text
    Tip: TColor;                 // the tip's ground (the editor's)
    Caret: TColor;               // the caret's line: a band of it
    Selection, SelectionText: TColor;   // the selections' ground, their characters' colour
    Tints: TSciMapTints;
  end;

  { the map's geometry against the editor's scrolling, in display lines (rows) }
  TSciMapView = record
    R: TRect;                    // the map in window coordinates
    H: Integer;                  // ... its height (0 at least)
    Cell, LineH: Integer;        // a character's cell and a row, in pixels
    Fit, Rows: Integer;          // the rows the map holds whole, the rows it shows from Top (the first and last maybe cut)
    First, Page: Integer;        // the editor's first row in view, its rows in view
    Total: Integer;              // the rows of the text
    Last: Integer;               // the editor's last first row
    Org: Integer;                // the map's top in the text drawn at full length, in pixels (TSciMinimap.ReadView)
    Top: Integer;                // ... its first row, the top one maybe cut
    Travel, TravelRows: Integer; // the pixels the box moves through while the view goes through TravelRows first rows
    Entire: Boolean;             // the whole text squeezed into the map (TSciMinimap.Entire, more rows than Fit): Top 0
  end;

  { a hook of the editor's window procedure (TUIWindowHook: given back when the map goes) }
  TSciMinimap = class(TUIWindowHook)
  private
    FRoom: Integer;              // the width it takes from the client area (0: none, nothing shown) ...
    FTaken: Integer;             // ... as much of it as the client area had (WM_NCCALCSIZE): never over the bar
    FColors: TSciMapColors;
    FSciCall: TSciMapSci;
    FOnStyleTo: TSciMapStyleTo;
    FOnPreview: TSciMapPreview;
    FDC: HDC;                    // the picture: a DIB section in a memory DC, kept between paints
    FDib, FOldDib: HBITMAP;
    FBits: PCardinal;
    FDibW, FDibH: Integer;
    FBuf: string;                // a row's styled text
    FColOf: array of Integer;    // ... the column of each of its bytes
    FGrounds: array of Cardinal; // ... the ground of each column
    FSelected: array of Boolean; // ... the columns a selection takes (their characters in its text colour)
    { what was painted last: Update paints again when it changed }
    FFirst, FPage, FTotal, FOrg, FCaret, FSelA, FSelB, FSelN: Integer;
    FSize: TPoint;
    FDirty: Boolean;             // the text or the marks changed since
    FPosted: Boolean;            // WM_SCIMAPCHANGED is on its way
    FDown: Boolean;              // the box is dragged
    FHot: Boolean;               // the pointer is on the box
    FGrabY, FGrabFirst: Integer; // where the box was taken: the pointer's y (window coordinates), the first row in view
    FTracking: Boolean;          // TrackMouseEvent asked for WM_NCMOUSELEAVE
    FMouse: TPoint;              // the pointer, window coordinates (the last message)
    FMouseIn: Boolean;           // ... over the map
    FTip: TSdCodeTip;            // the code around the line under the pointer
    FTipLine: Integer;           // ... its document line (-1: none shown)
    FEntire: Boolean;            // the whole text in the map, not the strip that scrolls with the view
    FLarge: Boolean;             // its cells twice as big (SciMapWidth's room for it is the owner's to give)
    FFontName: string;           // the editor's font: the printable characters' shapes
    FGlyphs: array of Byte;      // ... per character GlyphFirst .. GlyphLast, its cell's pixels row by row: how much ink (0..255)
    FGlyphCell: Integer;         // ... the cell they were made for (0: none yet)
    FGlyphFont: string;          // ... and the font
    function Sci(Msg: Cardinal; W: Cardinal = 0; L: Integer = 0): Integer;
    function MapRect: TRect;
    procedure ReadView(out V: TSciMapView);
    procedure ReadMarks(out CaretRow, SelA, SelB, SelN: Integer);
    function BoxRect(const V: TSciMapView): TRect;
    function RowY(const V: TSciMapView; Row: Integer): Integer;
    function RowAt(const V: TSciMapView; Y: Integer): Integer;
    procedure ScrollTo(const V: TSciMapView; First: Integer);
    function EnsureDib(W, H: Integer): Boolean;
    procedure FreeDib;
    procedure Fill(X, Y, W, H: Integer; C: Cardinal);
    procedure Render(const V: TSciMapView; W, H: Integer);
    procedure Hover(const P: TPoint; Inside: Boolean);
    procedure Press(const P: TPoint);
    procedure Drag(const P: TPoint);
    procedure EndPress;
    procedure ShowTip(const V: TSciMapView; const P: TPoint);
    procedure SetRoom(Value: Integer);
    procedure SetEntire(Value: Boolean);
    procedure SetLarge(Value: Boolean);
    procedure SetFontName(const Value: string);
    procedure BuildGlyphs(Cell: Integer);
    procedure DrawGlyph(X, Y, RowH, Cell: Integer; Ch: Char; Fore, Ground: Cardinal);
  protected
    procedure Hook(var Message: TMessage); override;
  public
    constructor Create(AControl: TWinControl); reintroduce;
    destructor Destroy; override;
    { the scrolling, the caret's line, the selections again: painted again when they changed (or
      the text did) }
    procedure Update;
    procedure Paint;
    { the text or the marks changed: painted again once the messages waiting are done }
    procedure Changed;
    { another document in the window (or another layout): the tip goes, the map is painted again }
    procedure Reset;
    procedure HideTip;
    procedure SetColors(const C: TSciMapColors);
    { the document lines the map shows now (Entire: every line while the text is squeezed); False: it shows none }
    function ShownLines(out First, Last: Integer): Boolean;
    property Room: Integer read FRoom write SetRoom;
    { the whole text in the map (squeezed when taller than it); False: the rows at their height, the
      box moving over the map's height as a scroll bar's thumb }
    property Entire: Boolean read FEntire write SetEntire;
    { cells twice as big: the room to set with it is SciMapWidth(Dpi, True) }
    property Large: Boolean read FLarge write SetLarge;
    { the editor's font, whose shapes the printable characters take }
    property FontName: string read FFontName write SetFontName;
    property SciCall: TSciMapSci read FSciCall write FSciCall;
    property OnStyleTo: TSciMapStyleTo read FOnStyleTo write FOnStyleTo;
    property OnPreview: TSciMapPreview read FOnPreview write FOnPreview;
    { tests: the pointer at the window point X, Y as a WM_NCMOUSEMOVE puts it, without asking for
      WM_NCMOUSELEAVE (it would come at once: the real pointer is elsewhere) }
    procedure TestHover(X, Y: Integer);
    { tests: 'room=n map=l,t,r,b top=first row box=top-bottom hot=0|1 down=0|1 entire=0|1 tip=its lines' -
      window coordinates; tip SdHints' DebugText, '' while none is shown }
    function StateText: string;
  end;

{ the room the map takes at Dpi: MapColumns cells and its margins; Large: cells twice as big }
function SciMapWidth(Dpi: Integer; Large: Boolean): Integer;

{ a line's text in columns, for the map and the tip of its lines (TSciEdit.StyledRuns): the styled
  text of Len bytes from Pos into Buf (SCI_GETSTYLEDTEXT - each byte, then its style byte; Buf
  grows as needed); the editor's tab width; the column after the byte Ch at column Col - a tab to
  the next tab stop, a byte that continues a character of UTF-8 (Cont) none, any other one }
procedure SciStyledText(const Sci: TSciMapSci; Pos, Len: Integer; var Buf: string);
function SciTabWidth(const Sci: TSciMapSci): Integer;
function SciColumnAfter(Ch: Char; Col, TabW: Integer; Cont: Boolean): Integer;

implementation

uses
  SysUtils, SdSciDefs, SdSciScroll;

const
  MapColumns = 100;                       // the characters of a row the map shows
  WM_SCIMAPCHANGED = WM_APP + $1A2;       // the text or the marks changed: painted again
  CaretAlpha = 64;                        // of 256: the caret's band over the row's ground
  LineTintAlpha = 88;                     // ... a tint's band (TSciMapTint.Lines), under the caret's
  MinBoxRows = 4;                         // the squeezed map's box: its least height, in rows
  GlyphFirst = 33;                        // the characters drawn from the font: '!' ...
  GlyphLast = 126;                        // ... '~'
  GlyphSample = 12;                       // the width they are drawn at before they are reduced, at least (px)
  GlyphFloor = 40;                        // a pixel's share of ink (of 256) below this: the ground ...
  GlyphSolid = 112;                       // ... from this: the full colour; between them GlyphLow .. full
  GlyphLow = 64;

{ a character's cell at Dpi: a pixel at 96, more at higher ones (rounded) }
function MapCell(Dpi: Integer): Integer;
begin
  Result := (Dpi + 48) div 96;
  if Result < 1 then Result := 1;
end;

{ ... twice that in the large map }
function MapCellOf(Dpi: Integer; Large: Boolean): Integer;
begin
  Result := MapCell(Dpi);
  if Large then Result := 2 * Result;
end;

{ two cells of margin at the left, one at the right }
function SciMapWidth(Dpi: Integer; Large: Boolean): Integer;
begin
  Result := (MapColumns + 3) * MapCellOf(Dpi, Large);
end;

procedure SciStyledText(const Sci: TSciMapSci; Pos, Len: Integer; var Buf: string);
var
  TR: TSciTextRange;
begin
  if Len <= 0 then Exit;
  if Length(Buf) < 2 * Len + 2 then SetLength(Buf, 2 * Len + 2);
  TR.cpMin := Pos;
  TR.cpMax := Pos + Len;
  TR.Text := PChar(Buf);
  Sci(SCI_GETSTYLEDTEXT, 0, Integer(@TR));
end;

function SciTabWidth(const Sci: TSciMapSci): Integer;
begin
  Result := Sci(SCI_GETTABWIDTH, 0, 0);
  if Result < 1 then Result := 8;
end;

function SciColumnAfter(Ch: Char; Col, TabW: Integer; Cont: Boolean): Integer;
begin
  if Ch = #9 then Result := (Col div TabW + 1) * TabW
  else if Cont then Result := Col
  else Result := Col + 1;
end;

{ a colour as a pixel of a 32-bit DIB section }
function Pixel(C: TColor): Cardinal;
var
  X: COLORREF;
begin
  X := ColorToRGB(C);
  Result := (Cardinal(GetRValue(X)) shl 16) or (Cardinal(GetGValue(X)) shl 8) or Cardinal(GetBValue(X));
end;

{ A over B, A taking P of 256 }
function Mix(A, B: Cardinal; P: Integer): Cardinal;
begin
  Result := ((((A shr 16) and $FF) * Cardinal(P) + ((B shr 16) and $FF) * Cardinal(256 - P)) shr 8) shl 16 or
    ((((A shr 8) and $FF) * Cardinal(P) + ((B shr 8) and $FF) * Cardinal(256 - P)) shr 8) shl 8 or
    (((A and $FF) * Cardinal(P) + (B and $FF) * Cardinal(256 - P)) shr 8);
end;

{ how much of the text's colour the top and the bottom half of a character's cell take (of 256):
  what its glyph covers there; 0 and 0 for a blank }
procedure GlyphShade(Ch: Char; out Top, Bottom: Integer);
const
  Tall = ['A'..'Z', '0'..'9', 'b', 'd', 'f', 'h', 'k', 'l', 't', '#', '$', '%', '&', '@', '!', '?', '|'];
  Small = ['a', 'c', 'e', 'i', 'm', 'n', 'o', 'r', 's', 'u', 'v', 'w', 'x', 'z'];
  Deep = ['g', 'j', 'p', 'q', 'y'];
  Bracket = ['(', ')', '[', ']', '{', '}', '<', '>', '/', '\'];
  Stroke = ['-', '+', '=', '~', '*', '^'];
  Quote = ['''', '"', '`'];
begin
  if Ch <= ' ' then
  begin
    Top := 0;
    Bottom := 0;
  end
  else if Ch in Tall then
  begin
    Top := 150;
    Bottom := 170;
  end
  else if Ch in Small then
  begin
    Top := 60;
    Bottom := 170;
  end
  else if Ch in Deep then
  begin
    Top := 60;
    Bottom := 200;
  end
  else if Ch in Bracket then
  begin
    Top := 120;
    Bottom := 120;
  end
  else if Ch in Stroke then
  begin
    Top := 90;
    Bottom := 90;
  end
  else if Ch in Quote then
  begin
    Top := 120;
    Bottom := 0;
  end
  else if Ch in ['.', ','] then
  begin
    Top := 0;
    Bottom := 110;
  end
  else if Ch in [':', ';'] then
  begin
    Top := 80;
    Bottom := 100;
  end
  else if Ch = '_' then
  begin
    Top := 0;
    Bottom := 120;
  end
  else if Ch >= #128 then
  begin
    Top := 130;
    Bottom := 150;
  end
  else
  begin
    Top := 100;
    Bottom := 100;
  end;
end;

{ ---------------------------------------------------------------- TSciMinimap }

constructor TSciMinimap.Create(AControl: TWinControl);
begin
  inherited Create(AControl, True);
  FTipLine := -1;
  FDirty := True;
  FColors.Ground := clBtnFace;
  FColors.View := clBtnShadow;
  FColors.ViewHot := clGrayText;
  FColors.ViewDown := clBtnText;
  FColors.Line := clBtnShadow;
  FColors.Tip := clWindow;
  FColors.Caret := clBtnShadow;
  FColors.Selection := clHighlight;
  FColors.SelectionText := clHighlightText;
end;

destructor TSciMinimap.Destroy;
begin
  HideTip;
  FreeDib;
  inherited Destroy;
end;

function TSciMinimap.Sci(Msg: Cardinal; W: Cardinal; L: Integer): Integer;
begin
  if Assigned(FSciCall) then Result := FSciCall(Msg, W, L) else Result := 0;
end;

function TSciMinimap.MapRect: TRect;
var
  O, S: TPoint;
begin
  Result := Rect(0, 0, 0, 0);
  if (FTaken <= 0) or not FControl.HandleAllocated then Exit;
  O := SciClientOrigin(FControl.Handle, S);
  Result := Rect(O.X + S.X, O.Y, O.X + S.X + FTaken, O.Y + S.Y);
end;

{ The box over the lines in view moves as a scroll bar's thumb: through the map's height, less its own,
  while the view goes from the text's first row to its last first row, in proportion - at most line for
  line, so a text the map holds whole is drawn from its first row and its box moves over it row for
  row. The rows are drawn at their height from Org on, the pixel of the text at full length that lies
  at the map's top: the box's top lies on the first row in view }
procedure TSciMinimap.ReadView(out V: TSciMapView);
var
  F, BoxTop: Integer;
begin
  V.R := MapRect;
  V.H := V.R.Bottom - V.R.Top;
  if V.H < 0 then V.H := 0;
  V.Cell := MapCellOf(GetControlDpi(FControl), FLarge);
  V.LineH := 2 * V.Cell;
  V.Fit := V.H div V.LineH;
  V.First := Sci(SCI_GETFIRSTVISIBLELINE);
  V.Page := Sci(SCI_LINESONSCREEN);
  if V.Page < 1 then V.Page := 1;
  V.Total := Sci(SCI_VISIBLEFROMDOCLINE, Sci(SCI_GETLINECOUNT));
  { as the vertical scroll bar's range: the last line at the bottom, or at the top with Cursor
    beyond EOF }
  if Sci(SCI_GETENDATLASTLINE) <> 0 then V.Last := V.Total - V.Page else V.Last := V.Total - 1;
  if V.Last < 0 then V.Last := 0;
  { the whole text squeezed: row Row at Row / Total of the height }
  V.Entire := FEntire and (V.Total > V.Fit) and (V.H > 0);
  if V.Entire then
  begin
    V.Top := 0;
    V.Rows := V.Total;
    V.Org := 0;
    V.Travel := V.H;
    V.TravelRows := V.Total;
    Exit;
  end;
  { with Cursor beyond EOF the last first row lies past the text: the box goes on over the empty rows
    there, its full height kept (Render) }
  V.Travel := V.H - V.Page * V.LineH;
  if V.Travel > V.Last * V.LineH then V.Travel := V.Last * V.LineH;
  if V.Travel < 0 then V.Travel := 0;                 // a box taller than the map: it covers the map
  V.TravelRows := V.Last;
  F := V.First;
  if F > V.Last then F := V.Last;
  if V.Last > 0 then BoxTop := Integer(Int64(F) * V.Travel div V.Last) else BoxTop := 0;
  V.Org := F * V.LineH - BoxTop;
  V.Top := V.Org div V.LineH;
  V.Rows := (V.Org + V.H + V.LineH - 1) div V.LineH - V.Top;
end;

function TSciMinimap.ShownLines(out First, Last: Integer): Boolean;
var
  V: TSciMapView;
begin
  First := 0;
  Last := -1;
  Result := (FRoom > 0) and FControl.HandleAllocated;
  if not Result then Exit;
  ReadView(V);
  First := Sci(SCI_DOCLINEFROMVISIBLE, V.Top);
  Last := Sci(SCI_DOCLINEFROMVISIBLE, V.Top + V.Rows);
end;

{ the squeezed map's row at Y pixels from its top: the row at Y / H of the text }
function SqueezedRow(const V: TSciMapView; Y: Integer): Integer;
begin
  Result := Integer(Int64(Y) * V.Total div V.H);
end;

{ the caret's row; the selections: a hash of their starts and of their ends (shifts, no arithmetic
  that could overflow), their count }
procedure TSciMinimap.ReadMarks(out CaretRow, SelA, SelB, SelN: Integer);
var
  I: Integer;
begin
  CaretRow := Sci(SCI_VISIBLEFROMDOCLINE, Sci(SCI_LINEFROMPOSITION, Sci(SCI_GETCURRENTPOS)));
  SelN := Sci(SCI_GETSELECTIONS);
  SelA := 0;
  SelB := 0;
  for I := 0 to SelN - 1 do
  begin
    SelA := (SelA shl 5) xor Sci(SCI_GETSELECTIONNSTART, I);
    SelB := (SelB shl 5) xor Sci(SCI_GETSELECTIONNEND, I);
  end;
end;

{ the box over the lines in view, window coordinates (inside the map); squeezed, at least MinBoxRows
  rows high - grown around its lines, kept inside the map - so that it can be seen and taken }
function TSciMinimap.BoxRect(const V: TSciMapView): TRect;
begin
  Result := Rect(V.R.Left, RowY(V, V.First), V.R.Right, RowY(V, V.First + V.Page));
  if V.Entire and (Result.Bottom - Result.Top < MinBoxRows * V.LineH) then
  begin
    { grown around the lines it stands for }
    Result.Top := (Result.Top + Result.Bottom - MinBoxRows * V.LineH) div 2;
    Result.Bottom := Result.Top + MinBoxRows * V.LineH;
    if Result.Top < V.R.Top then OffsetRect(Result, 0, V.R.Top - Result.Top);
    if Result.Bottom > V.R.Bottom then OffsetRect(Result, 0, V.R.Bottom - Result.Bottom);
  end;
  if Result.Top < V.R.Top then Result.Top := V.R.Top;
  if Result.Bottom > V.R.Bottom then Result.Bottom := V.R.Bottom;
  if Result.Bottom < Result.Top then Result.Bottom := Result.Top;
end;

{ the window y where the row Row begins (not cut to the map); squeezed, the first pixel row that
  shows it or a row after it (RowAt's inverse) }
function TSciMinimap.RowY(const V: TSciMapView; Row: Integer): Integer;
begin
  if V.Entire then
    Result := V.R.Top + Integer((Int64(Row) * V.H + V.Total - 1) div V.Total)
  else
    Result := V.R.Top + Row * V.LineH - V.Org;
end;

function TSciMinimap.RowAt(const V: TSciMapView; Y: Integer): Integer;
begin
  if Y < V.R.Top then Y := V.R.Top;
  if V.Entire then
  begin
    if Y >= V.R.Bottom then Y := V.R.Bottom - 1;
    Result := SqueezedRow(V, Y - V.R.Top);
  end
  else
    Result := (Y - V.R.Top + V.Org) div V.LineH;
end;

procedure TSciMinimap.ScrollTo(const V: TSciMapView; First: Integer);
begin
  if First > V.Last then First := V.Last;
  if First < 0 then First := 0;
  if First <> V.First then Sci(SCI_SETFIRSTVISIBLELINE, First);
end;

function TSciMinimap.EnsureDib(W, H: Integer): Boolean;
begin
  if (FDib = 0) or (W <> FDibW) or (H <> FDibH) then
  begin
    FreeDib;
    FDib := UICreateDib32(W, H, FBits);
    if FDib <> 0 then
    begin
      FDC := CreateCompatibleDC(0);
      FOldDib := SelectObject(FDC, FDib);
      FDibW := W;
      FDibH := H;
    end;
  end;
  Result := (FDib <> 0) and (FBits <> nil);
end;

procedure TSciMinimap.FreeDib;
begin
  if FDC <> 0 then
  begin
    SelectObject(FDC, FOldDib);
    DeleteDC(FDC);
    FDC := 0;
  end;
  if FDib <> 0 then DeleteObject(FDib);
  FDib := 0;
  FBits := nil;
  FDibW := 0;
  FDibH := 0;
end;

{ a rectangle of the picture in C, cut to it }
procedure TSciMinimap.Fill(X, Y, W, H: Integer; C: Cardinal);
var
  P: PCardinal;
  I, J: Integer;
begin
  if X < 0 then
  begin
    Inc(W, X);
    X := 0;
  end;
  if Y < 0 then
  begin
    Inc(H, Y);
    Y := 0;
  end;
  if X + W > FDibW then W := FDibW - X;
  if Y + H > FDibH then H := FDibH - Y;
  if (W <= 0) or (H <= 0) then Exit;
  for J := Y to Y + H - 1 do
  begin
    P := FBits;
    Inc(P, J * FDibW + X);
    for I := 1 to W do
    begin
      P^ := C;
      Inc(P);
    end;
  end;
end;

{ the printable characters' shapes for cells Cell wide and 2 * Cell high: each drawn in black on white
  with the editor's font, made to fill a cell S times as big (S at least GlyphSample pixels wide), then
  every S x S block of it one pixel by its share of black: a stroke covers little of a pixel this small,
  so from GlyphSolid the pixel is the full colour, under GlyphFloor none, between them a ramp. Without a font of that name GDI takes a near one }
procedure TSciMinimap.BuildGlyphs(Cell: Integer);
var
  S, CellW, CellH, Count, W, G, X, Y, SX, SY, N, A: Integer;
  DC: HDC;
  Dib, OldDib: HBITMAP;
  Font, OldFont: HFONT;
  Bits, P: PCardinal;
  R: TRect;
  Ch: Char;
begin
  FGlyphCell := Cell;
  FGlyphFont := FFontName;
  FGlyphs := nil;
  if Cell <= 0 then Exit;
  S := (GlyphSample + Cell - 1) div Cell;
  CellW := Cell * S;
  CellH := 2 * CellW;
  Count := GlyphLast - GlyphFirst + 1;
  W := Count * CellW;
  Dib := UICreateDib32(W, CellH, Bits);
  if (Dib = 0) or (Bits = nil) then Exit;
  DC := CreateCompatibleDC(0);
  OldDib := SelectObject(DC, Dib);
  Font := CreateFont(CellH, CellW, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
    NONANTIALIASED_QUALITY, FIXED_PITCH or FF_MODERN, PChar(FFontName));
  OldFont := SelectObject(DC, Font);
  try
    PatBlt(DC, 0, 0, W, CellH, WHITENESS);
    SetBkMode(DC, TRANSPARENT);
    SetTextColor(DC, 0);
    for G := 0 to Count - 1 do
    begin
      Ch := Chr(GlyphFirst + G);
      R := Rect(G * CellW, 0, (G + 1) * CellW, CellH);
      ExtTextOut(DC, R.Left, 0, ETO_CLIPPED, @R, @Ch, 1, nil);
    end;
    GdiFlush;
    SetLength(FGlyphs, Count * Cell * 2 * Cell);
    for G := 0 to Count - 1 do
      for Y := 0 to 2 * Cell - 1 do
        for X := 0 to Cell - 1 do
        begin
          N := 0;
          for SY := 0 to S - 1 do
          begin
            P := Bits;
            Inc(P, (Y * S + SY) * W + G * CellW + X * S);
            for SX := 0 to S - 1 do
            begin
              if P^ and $FF < $80 then Inc(N);
              Inc(P);
            end;
          end;
          A := N * 256 div (S * S);
          if A < GlyphFloor then A := 0
          else if A >= GlyphSolid then A := 255
          else A := GlyphLow + (A - GlyphFloor) * (255 - GlyphLow) div (GlyphSolid - GlyphFloor);
          FGlyphs[(G * 2 * Cell + Y) * Cell + X] := A;
        end;
  finally
    SelectObject(DC, OldFont);
    DeleteObject(Font);
    SelectObject(DC, OldDib);
    DeleteDC(DC);
    DeleteObject(Dib);
  end;
end;

{ the shape of Ch in Fore over Ground, its cell's top left at X, Y of the picture, RowH pixels high: a
  row RowH shorter than the cell's (a squeezed map's band) takes the most ink of the cell's rows it covers }
procedure TSciMinimap.DrawGlyph(X, Y, RowH, Cell: Integer; Ch: Char; Fore, Ground: Cardinal);
var
  Base, GH, R, R0, R1, I, J, A, M: Integer;
  P: PCardinal;
begin
  GH := 2 * Cell;
  Base := (Ord(Ch) - GlyphFirst) * GH * Cell;
  if RowH > GH then RowH := GH;
  for R := 0 to RowH - 1 do
  begin
    if (Y + R < 0) or (Y + R >= FDibH) then Continue;
    R0 := R * GH div RowH;
    R1 := (R + 1) * GH div RowH;
    if R1 <= R0 then R1 := R0 + 1;
    P := FBits;
    Inc(P, (Y + R) * FDibW + X);
    for I := 0 to Cell - 1 do
    begin
      if X + I >= FDibW then Break;
      M := 0;
      for J := R0 to R1 - 1 do
      begin
        A := FGlyphs[Base + J * Cell + I];
        if A > M then M := A;
      end;
      if M > 0 then P^ := Mix(Fore, Ground, M);
      Inc(P);
    end;
  end;
end;

{ The picture of the rows V.Top .. on, W x H. Each row: its ground (the box's, the caret's band),
  the selections' and the tints' columns on it, then its characters - a row reads at most the bytes
  its columns can take, so a very long line costs no more than a short one. A wrapped line's rows
  show its bytes in equal parts. Squeezed (V.Entire), each band of pixel rows shows the first of the
  rows it covers, as high as the band: under two pixels a glyph is one shade, its halves' mean }
procedure TSciMinimap.Render(const V: TSciMapView; W, H: Integer);
var
  Ground, View, Caret, Sel, SelText: Cardinal;
  Fores: array[Byte] of Cardinal;
  Known: array[Byte] of Boolean;
  Tints: array of Cardinal;
  Row, RowEnd, Last, Y, Y2, S, Len, Cols, PadL, TabW, CaretRow, I, NSel, SelA, SelB: Integer;
  Box: TRect;
  Utf8, Wrap: Boolean;

  { the columns of the bytes A .. B of the document on this row in C (Selected: a selection's);
    past the line's end too when the range goes on beyond it (PastEnd) }
  procedure Tint(A, B: Integer; C: Cardinal; PastEnd, Selected: Boolean);
  var
    I, C0, C1: Integer;
  begin
    if A < S then A := S;
    if B > S + Len then B := S + Len;
    if A > B then Exit;
    C0 := FColOf[A - S];
    C1 := FColOf[B - S];
    if PastEnd then C1 := Cols;
    if C1 > Cols then C1 := Cols;
    for I := C0 to C1 - 1 do
    begin
      FGrounds[I] := C;
      FSelected[I] := Selected;
    end;
  end;

  { a range of the indicator Ind lies within the bytes A .. B: on at A, or the run after A ends before B
    (the indicator's runs change between off and on) }
  function HasRange(Ind, A, B: Integer): Boolean;
  var
    Q: Integer;
  begin
    Result := Sci(SCI_INDICATORVALUEAT, Ind, A) <> 0;
    if not Result then
    begin
      Q := Sci(SCI_INDICATOREND, Ind, A);
      Result := (Q > A) and (Q < B);
    end;
  end;

  { the row Row at the picture's Y, RowH pixels high; it stands for the rows up to RowEnd (the
    caret's band and the tints' bands when the caret or a range is on one of them) }
  procedure DrawRow(Row, RowEnd, Y, RowH: Integer);
  var
    D, E, N, Sub, Chunk, K, Col, I, A, B, P, Q, Top, Bottom, St, X, TopH, BottomH: Integer;
    Base, Fore: Cardinal;
    LineEnd: Boolean;
    Ch: Char;
  begin
    D := Sci(SCI_DOCLINEFROMVISIBLE, Row);
    S := Sci(SCI_POSITIONFROMLINE, D);
    E := Sci(SCI_GETLINEENDPOSITION, D);
    LineEnd := True;
    if Wrap then
    begin
      N := Sci(SCI_WRAPCOUNT, D);
      if N > 1 then
      begin
        Sub := Row - Sci(SCI_VISIBLEFROMDOCLINE, D);
        Chunk := (E - S + N - 1) div N;
        Inc(S, Sub * Chunk);
        if S > E then S := E;
        if Sub < N - 1 then
        begin
          if S + Chunk < E then E := S + Chunk;
          LineEnd := False;
        end;
      end;
    end;
    { the row's ground: the box's where the box is }
    if (Y < Box.Bottom) and (Y + RowH > Box.Top) then Base := View else Base := Ground;
    { the band of the last tint with Lines that has a range on the rows it stands for: this row's bytes, a
      squeezed band's lines up to the end of RowEnd - 1's }
    if RowEnd > Row + 1 then B := Sci(SCI_GETLINEENDPOSITION, Sci(SCI_DOCLINEFROMVISIBLE, RowEnd - 1)) else B := E;
    for I := High(Tints) downto 0 do
      if FColors.Tints[I].Lines and HasRange(FColors.Tints[I].Indicator, S, B) then
      begin
        Base := Mix(Tints[I], Base, LineTintAlpha);
        Break;
      end;
    if (CaretRow >= Row) and (CaretRow < RowEnd) then Base := Mix(Caret, Base, CaretAlpha);
    Fill(0, Y, W, RowH, Base);
    for I := 0 to Cols - 1 do
    begin
      FGrounds[I] := Base;
      FSelected[I] := False;
    end;
    { its bytes: as many as its columns can take (a tab takes several columns, a character of
      UTF-8 several bytes) }
    Len := E - S;
    if Len > 4 * Cols then Len := 4 * Cols;
    if Length(FColOf) < Len + 1 then SetLength(FColOf, Len + 1);
    SciStyledText(FSciCall, S, Len, FBuf);
    Col := 0;
    for K := 0 to Len - 1 do
    begin
      FColOf[K] := Col;
      Ch := FBuf[2 * K + 1];
      Col := SciColumnAfter(Ch, Col, TabW, Utf8 and (Byte(Ch) and $C0 = $80));
    end;
    FColOf[Len] := Col;
    { the selections; the tints' ranges }
    for I := 0 to NSel - 1 do
    begin
      A := Sci(SCI_GETSELECTIONNSTART, I);
      B := Sci(SCI_GETSELECTIONNEND, I);
      if (A < B) and (A <= E) and (B >= S) then
        Tint(A, B, Sel, LineEnd and (B > E) and (Len = E - S), True);
    end;
    for I := 0 to High(Tints) do
    begin
      P := S;
      while P < S + Len do
      begin
        Q := Sci(SCI_INDICATOREND, FColors.Tints[I].Indicator, P);
        if Q <= P then Break;
        if Sci(SCI_INDICATORVALUEAT, FColors.Tints[I].Indicator, P) <> 0 then Tint(P, Q, Tints[I], False, False);
        P := Q;
      end;
    end;
    for I := 0 to Cols - 1 do
      if FGrounds[I] <> Base then Fill(PadL + I * V.Cell, Y, V.Cell, RowH, FGrounds[I]);
    { the characters: a glyph's top and bottom half, each half the row's height }
    TopH := RowH div 2;
    BottomH := RowH - TopH;
    for K := 0 to Len - 1 do
    begin
      Col := FColOf[K];
      if Col >= Cols then Break;
      Ch := FBuf[2 * K + 1];
      if (Ch <= ' ') or (Utf8 and (Byte(Ch) and $C0 = $80)) then Continue;
      St := Byte(FBuf[2 * K + 2]);
      if not Known[St] then
      begin
        Fores[St] := Pixel(TColor(Sci(SCI_STYLEGETFORE, St)));
        Known[St] := True;
      end;
      if FSelected[Col] then Fore := SelText else Fore := Fores[St];
      X := PadL + Col * V.Cell;
      if FLarge and (Ch >= Chr(GlyphFirst)) and (Ch <= Chr(GlyphLast)) and (FGlyphs <> nil) then
      begin
        DrawGlyph(X, Y, RowH, V.Cell, Ch, Fore, FGrounds[Col]);
        Continue;
      end;
      GlyphShade(Ch, Top, Bottom);
      if TopH = 0 then
      begin
        Bottom := (Top + Bottom) div 2;
        Top := 0;
      end;
      if Top > 0 then Fill(X, Y, V.Cell, TopH, Mix(Fore, FGrounds[Col], Top));
      if Bottom > 0 then Fill(X, Y + TopH, V.Cell, BottomH, Mix(Fore, FGrounds[Col], Bottom));
    end;
  end;

begin
  if not EnsureDib(W, H) then Exit;
  if FLarge and ((FGlyphCell <> V.Cell) or (FGlyphFont <> FFontName)) then BuildGlyphs(V.Cell);
  GdiFlush;
  Ground := Pixel(FColors.Ground);
  if FDown then View := Pixel(FColors.ViewDown)
  else if FHot then View := Pixel(FColors.ViewHot)
  else View := Pixel(FColors.View);
  Caret := Pixel(FColors.Caret);
  Sel := Pixel(FColors.Selection);
  SelText := Pixel(FColors.SelectionText);
  SetLength(Tints, Length(FColors.Tints));
  for I := 0 to High(Tints) do Tints[I] := Pixel(FColors.Tints[I].Color);
  Fill(0, 0, W, H, Ground);
  ReadMarks(CaretRow, SelA, SelB, NSel);
  Box := BoxRect(V);
  OffsetRect(Box, 0, -V.R.Top);
  PadL := 2 * V.Cell;
  Cols := (W - 3 * V.Cell) div V.Cell;
  if Cols > MapColumns then Cols := MapColumns;
  Last := V.Top + V.Rows;
  if Last > V.Total then Last := V.Total;
  if (Cols > 0) and (Last > V.Top) then
  begin
    { the lexer has styled the lines in view only }
    if Assigned(FOnStyleTo) then
      FOnStyleTo(Sci(SCI_GETLINEENDPOSITION, Sci(SCI_DOCLINEFROMVISIBLE, Last - 1)));
    Utf8 := Sci(SCI_GETCODEPAGE) = SC_CP_UTF8;
    Wrap := Sci(SCI_GETWRAPMODE) <> SC_WRAP_NONE;
    TabW := SciTabWidth(FSciCall);
    FillChar(Known, SizeOf(Known), 0);
    SetLength(FGrounds, Cols);
    SetLength(FSelected, Cols);
    if V.Entire then
    begin
      { a band: the pixel rows whose first row is the same (RowAt) }
      Y := 0;
      while Y < H do
      begin
        Row := SqueezedRow(V, Y);
        Y2 := Y + 1;
        while (Y2 < H) and (SqueezedRow(V, Y2) = Row) do Inc(Y2);
        RowEnd := SqueezedRow(V, Y2);
        if RowEnd <= Row then RowEnd := Row + 1;
        DrawRow(Row, RowEnd, Y, Y2 - Y);
        Y := Y2;
      end;
    end
    else
      for Row := V.Top to Last - 1 do DrawRow(Row, Row + 1, Row * V.LineH - V.Org, V.LineH);
  end;
  { the box past the text's end - the editor scrolled beyond its last line: the rows in view there are
    empty, the box keeps its height on them }
  if not V.Entire then
  begin
    Y := Last * V.LineH - V.Org;
    if Y < Box.Top then Y := Box.Top;
    if Box.Bottom > Y then Fill(0, Y, W, Box.Bottom - Y, View);
  end;
  { the line beside the text, in the left margin: no character is drawn there (the scroll bar draws
    the one at the right) }
  Fill(0, 0, 1, H, Pixel(FColors.Line));
  FFirst := V.First;
  FPage := V.Page;
  FTotal := V.Total;
  FOrg := V.Org;
  FCaret := CaretRow;
  FSelA := SelA;
  FSelB := SelB;
  FSelN := NSel;
  FSize := Point(W, H);
  FDirty := False;
end;

procedure TSciMinimap.Paint;
var
  V: TSciMapView;
  DC: HDC;
  W: Integer;
begin
  if (FRoom <= 0) or not Assigned(FSciCall) or not FControl.HandleAllocated or
    not IsWindowVisible(FControl.Handle) then Exit;
  ReadView(V);
  W := V.R.Right - V.R.Left;
  if (W <= 0) or (V.H <= 0) then Exit;
  Render(V, W, V.H);
  if FDC = 0 then Exit;
  DC := GetWindowDC(FControl.Handle);
  try
    BitBlt(DC, V.R.Left, V.R.Top, W, V.H, FDC, 0, 0, SRCCOPY);
  finally
    ReleaseDC(FControl.Handle, DC);
  end;
end;

procedure TSciMinimap.Update;
var
  V: TSciMapView;
  CaretRow, SelA, SelB, SelN: Integer;
  Moved: Boolean;
begin
  if (FRoom <= 0) or not FControl.HandleAllocated or not IsWindowVisible(FControl.Handle) then Exit;
  ReadView(V);
  ReadMarks(CaretRow, SelA, SelB, SelN);
  Moved := (V.First <> FFirst) or (V.Org <> FOrg);
  if FDirty or Moved or (V.Page <> FPage) or (V.Total <> FTotal) or (CaretRow <> FCaret) or (SelA <> FSelA) or
    (SelB <> FSelB) or (SelN <> FSelN) or (V.R.Right - V.R.Left <> FSize.X) or (V.H <> FSize.Y) then
  begin
    Paint;
    { the text under the pointer moved: the tip shows what is there now }
    if Moved and FMouseIn and not FDown and (FTipLine >= 0) then Hover(FMouse, True);
  end;
end;

procedure TSciMinimap.Changed;
begin
  FDirty := True;
  if not FPosted and (FRoom > 0) and FControl.HandleAllocated then
  begin
    FPosted := True;
    PostMessage(FControl.Handle, WM_SCIMAPCHANGED, 0, 0);
  end;
end;

procedure TSciMinimap.Reset;
begin
  HideTip;
  FHot := False;
  Changed;
end;

procedure TSciMinimap.SetColors(const C: TSciMapColors);
begin
  FColors := C;
  Changed;
end;

procedure TSciMinimap.SetRoom(Value: Integer);
begin
  if Value < 0 then Value := 0;
  if Value = FRoom then Exit;
  FRoom := Value;
  HideTip;
  FHot := False;
  FDirty := True;
  { the client area changes: the frame is made again (WM_NCCALCSIZE) and painted }
  UIFrameChanged(FControl);
end;

procedure TSciMinimap.SetEntire(Value: Boolean);
begin
  if Value = FEntire then Exit;
  FEntire := Value;
  Reset;
end;

procedure TSciMinimap.SetLarge(Value: Boolean);
begin
  if Value = FLarge then Exit;
  FLarge := Value;
  Reset;
end;

procedure TSciMinimap.SetFontName(const Value: string);
begin
  if Value = FFontName then Exit;
  FFontName := Value;
  Changed;
end;

procedure TSciMinimap.HideTip;
begin
  FTipLine := -1;
  if (FTip <> nil) and FTip.TipShown then FTip.HideTip;
end;

procedure TSciMinimap.TestHover(X, Y: Integer);
var
  P: TPoint;
begin
  P := Point(X, Y);
  Hover(P, PtInRect(MapRect, P));
end;

function TSciMinimap.StateText: string;
var
  V: TSciMapView;
  B: TRect;
  Tip: string;
begin
  ReadView(V);
  B := BoxRect(V);
  if FTip <> nil then Tip := FTip.DebugText else Tip := '';
  Result := Format('room=%d map=%d,%d,%d,%d top=%d box=%d-%d hot=%d down=%d entire=%d tip=%s', [FRoom, V.R.Left,
    V.R.Top, V.R.Right, V.R.Bottom, V.Top, B.Top, B.Bottom, Ord(FHot), Ord(FDown), Ord(V.Entire), Tip]);
end;

{ the code around the line under the pointer, beside the map at its row; a new line under it, a new
  tip }
procedure TSciMinimap.ShowTip(const V: TSciMapView; const P: TPoint);
var
  Row, Line, Y: Integer;
  Lines: TTipLines;
  WR, A: TRect;
begin
  Row := RowAt(V, P.Y);
  if (Row >= V.Total) or not Assigned(FOnPreview) then
  begin
    HideTip;
    Exit;
  end;
  Line := Sci(SCI_DOCLINEFROMVISIBLE, Row);
  if (Line = FTipLine) and (FTip <> nil) and FTip.TipShown then Exit;
  Lines := nil;
  FOnPreview(Line, Lines);
  if Lines = nil then
  begin
    HideTip;
    Exit;
  end;
  if FTip = nil then FTip := TSdCodeTip.Create(Self);
  GetWindowRect(FControl.Handle, WR);
  Y := RowY(V, Row);
  A := Rect(WR.Left + V.R.Left, WR.Top + Y, WR.Left + V.R.Right, WR.Top + Y + V.LineH);
  FTip.ShowLinesBeside(Lines, A, Self, FColors.Tip);
  FTipLine := Line;
end;

procedure TSciMinimap.Hover(const P: TPoint; Inside: Boolean);
var
  V: TSciMapView;
  Hot: Boolean;
begin
  FMouse := P;
  FMouseIn := Inside;
  if FDown then Exit;
  Hot := False;
  if Inside then
  begin
    ReadView(V);
    Hot := PtInRect(BoxRect(V), P);
    ShowTip(V, P);
  end
  else
    HideTip;
  if Hot <> FHot then
  begin
    FHot := Hot;
    Paint;
  end;
end;

{ a press beside the box brings the line drawn under the pointer into the middle of the view, a press
  on the box only takes it; then the box is dragged from there }
procedure TSciMinimap.Press(const P: TPoint);
var
  V: TSciMapView;
begin
  HideTip;
  ReadView(V);
  if not PtInRect(BoxRect(V), P) then
  begin
    ScrollTo(V, RowAt(V, P.Y) - V.Page div 2);
    ReadView(V);
  end;
  FGrabY := P.Y;
  FGrabFirst := V.First;
  FMouse := P;
  FDown := True;
  SetCapture(FControl.Handle);
  Paint;
end;

{ the editor scrolled by the pointer's way from where the box was taken, P.Y - FGrabY (window
  coordinates), as the box moves: TravelRows first rows over Travel pixels - the map's height, less the
  box's, for the whole text -, row for row when the box cannot move (taller than the map). ScrollTo
  stops it at the text's first and last first row }
procedure TSciMinimap.Drag(const P: TPoint);
var
  V: TSciMapView;
  D: Integer;
begin
  FMouse := P;
  ReadView(V);
  D := P.Y - FGrabY;
  if V.Travel > 0 then D := MulDiv(D, V.TravelRows, V.Travel) else D := D div V.LineH;
  ScrollTo(V, FGrabFirst + D);
  Update;
end;

procedure TSciMinimap.EndPress;
begin
  if not FDown then Exit;
  FDown := False;
  FHot := False;
  Paint;
end;

procedure TSciMinimap.Hook(var Message: TMessage);
var
  R: PRect;
  P: TPoint;
begin
  case Message.Msg of
    { its room from what the client area has left (the scroll bars took theirs): a window too narrow
      for it gets a narrower map, never one over the vertical bar }
    WM_NCCALCSIZE:
      begin
        FOldProc(Message);
        R := SciNcCalcRect(Message);
        FTaken := FRoom;
        if FTaken > R^.Right - R^.Left then FTaken := R^.Right - R^.Left;
        if FTaken < 0 then FTaken := 0;
        R^.Right := R^.Right - FTaken;
        Exit;
      end;
    WM_NCPAINT:
      begin
        FOldProc(Message);
        Paint;
        Exit;
      end;
    { a new size: painted again once the batch of moves it may be part of is done (as the scroll
      bars are) }
    WM_SIZE:
      begin
        FOldProc(Message);
        Changed;
        Exit;
      end;
    WM_SCIMAPCHANGED:
      begin
        FPosted := False;
        if FDirty then Paint;
        Exit;
      end;
    WM_NCHITTEST:
      begin
        FOldProc(Message);
        if PtInRect(MapRect, SciWindowPoint(FControl.Handle, Message.LParam)) then Message.Result := HTBORDER;
        Exit;
      end;
    WM_NCLBUTTONDOWN, WM_NCLBUTTONDBLCLK:
      if Message.WParam = HTBORDER then
      begin
        P := SciWindowPoint(FControl.Handle, Message.LParam);
        if PtInRect(MapRect, P) then
        begin
          Press(P);
          Message.Result := 0;
          Exit;
        end;
      end;
    WM_NCMOUSEMOVE:
      begin
        P := SciWindowPoint(FControl.Handle, Message.LParam);
        Hover(P, PtInRect(MapRect, P));
        if FMouseIn and not FTracking then FTracking := SciTrackNcLeave(FControl.Handle);
      end;
    WM_NCMOUSELEAVE:
      begin
        FTracking := False;
        Hover(Point(0, 0), False);
      end;
    WM_MOUSEMOVE:
      if FDown then
      begin
        Drag(SciClientPoint(FControl.Handle, Message.LParam));
        Exit;
      end;
    WM_LBUTTONUP:
      if FDown then
      begin
        ReleaseCapture;               // WM_CAPTURECHANGED ends the press
        EndPress;
        Exit;
      end;
    WM_CAPTURECHANGED:
      EndPress;
    WM_KEYDOWN, WM_SYSKEYDOWN:
      HideTip;
    WM_WINDOWPOSCHANGED:
      if PWindowPos(Message.LParam)^.flags and SWP_HIDEWINDOW <> 0 then HideTip;
    WM_CONTEXTMENU:
      { the map has no menu (the editor's would open there) }
      if (Message.LParam <> -1) and PtInRect(MapRect, SciWindowPoint(FControl.Handle, Message.LParam)) then Exit;
    WM_DESTROY:
      HideTip;
  end;
  FOldProc(Message);
end;

end.