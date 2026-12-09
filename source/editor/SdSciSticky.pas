{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdSciSticky;

{ D6 Studio - the code editor's sticky scroll (Editor Options | Display | Sticky scroll): the first
  lines of the scopes around the first line in view - a section, a class, a routine, a statement
  block - that have scrolled out at the top stay drawn over the top of the text, outer ones first.

  The strip is a window of its own beside the editor's window, above it in the Z order and over the
  top of its client area (Show: its lines, its place); the editor's window clips it away
  (WS_CLIPSIBLINGS), so Scintilla's painting and scrolling never draw over it. It never changes the
  editor's size: the text does not move when lines come and go. A line is drawn as the editor draws
  it: the margins in their colours with the line's number, the text in its styles' colours at the
  editor's font, size and zoom, from where Scintilla would put the line's start (its horizontal
  scrolling too). It reads the margins, the styles and the metrics from the Scintilla window
  (SciCall) and a line's styled text from the editor (OnRuns). The line under the pointer is
  highlighted; a click on it goes there (OnLineClick); the wheel scrolls the editor. Which lines it
  shows is the editor's business (TSciEdit.StickyLines). }

interface

uses
  Windows, Messages, Classes, Graphics, Controls, SdUI, SdHints;

type
  TSciStickySci = function(Msg: Cardinal; W: Cardinal; L: Integer): Integer of object;
  { the styled runs of the document line Line, its first MaxChars columns }
  TSciStickyRuns = function(Line, MaxChars: Integer): TTipRuns of object;
  TSciStickyLineEvent = procedure(Line: Integer) of object;
  { document lines, the outer scope's first }
  TSciStickyLines = array of Integer;

  TSciSticky = class(TSdControl)
  private
    FEditor: TWinControl;        // the Scintilla window it lies over
    FSciCall: TSciStickySci;
    FOnRuns: TSciStickyRuns;
    FOnLineClick: TSciStickyLineEvent;
    FLines: TSciStickyLines;     // the lines shown, a row each
    FLineH: Integer;             // a row: the editor's line height
    FHot: Integer;               // the row under the pointer (-1: none)
    FFonts: array[Boolean, Boolean] of TFont;   // [Bold, Italic] at the editor's font, size and zoom
    FFontKey: string;            // ... the face, height and DPI they were made for
    function Sci(Msg: Cardinal; W: Cardinal = 0; L: Integer = 0): Integer;
    function RowAt(Y: Integer): Integer;
    function CodeFont(Code: Boolean; Style: TFontStyles): TFont;
    procedure FreeFonts;
    procedure SetHot(Row: Integer);
    procedure PaintRow(DC: HDC; Row: Integer; Ground, Fore: TColor);
    procedure CMMouseLeave(var Message: TMessage); message CM_MOUSELEAVE;
  protected
    procedure WndProc(var Message: TMessage); override;
    procedure PaintBuffer(C: TCanvas); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { ALines over the top of Editor's client area (none: hidden); Repaint: what the lines show may
      have changed (the text, the scrolling sideways, the styles), not only which lines they are }
    procedure Show(const ALines: TSciStickyLines; Repaint: Boolean);
    property Editor: TWinControl read FEditor write FEditor;
    property Lines: TSciStickyLines read FLines;
    property SciCall: TSciStickySci read FSciCall write FSciCall;
    property OnRuns: TSciStickyRuns read FOnRuns write FOnRuns;
    property OnLineClick: TSciStickyLineEvent read FOnLineClick write FOnLineClick;
  end;

implementation

uses
  SysUtils, Math, SdSciDefs;

const
  NumberPad = 3;                 // the line number's room on its right, as Scintilla's number margin has it
  StickyMaxChars = 1000;         // the columns of a line drawn at most

constructor TSciSticky.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Buffered := True;
  FHot := -1;
  Visible := False;
  ControlStyle := ControlStyle - [csCaptureMouse] + [csOpaque];
end;

destructor TSciSticky.Destroy;
begin
  FreeFonts;
  inherited Destroy;
end;

function TSciSticky.Sci(Msg: Cardinal; W: Cardinal; L: Integer): Integer;
begin
  if Assigned(FSciCall) then Result := FSciCall(Msg, W, L) else Result := 0;
end;

procedure TSciSticky.FreeFonts;
var
  B, I: Boolean;
begin
  for B := False to True do
    for I := False to True do
    begin
      FFonts[B, I].Free;
      FFonts[B, I] := nil;
    end;
end;

{ the editor's font as Scintilla makes it: its default style's face and size, the zoom added, at the
  window's DPI (TTipFontOf: every run is code) }
function TSciSticky.CodeFont(Code: Boolean; Style: TFontStyles): TFont;
var
  Face: string;
  Size, H: Integer;
  B, I: Boolean;
begin
  SetLength(Face, 256);
  FillChar(Face[1], 256, 0);
  Sci(SCI_STYLEGETFONT, STYLE_DEFAULT, Integer(PChar(Face)));
  Face := PChar(Face);
  Size := Max(2, Sci(SCI_STYLEGETSIZE, STYLE_DEFAULT) + Sci(SCI_GETZOOM));
  if FEditor <> nil then H := -MulDiv(Size, GetControlDpi(FEditor), 72) else H := -MulDiv(Size, 96, 72);
  if Face + '|' + IntToStr(H) <> FFontKey then
  begin
    FreeFonts;
    FFontKey := Face + '|' + IntToStr(H);
  end;
  B := fsBold in Style;
  I := fsItalic in Style;
  Result := FFonts[B, I];
  if Result <> nil then Exit;
  Result := TFont.Create;
  Result.Name := Face;
  Result.Height := H;
  Result.Charset := DEFAULT_CHARSET;
  Result.Style := Style * [fsBold, fsItalic];
  FFonts[B, I] := Result;
end;

procedure TSciSticky.Show(const ALines: TSciStickyLines; Repaint: Boolean);
var
  R: TRect;
  I: Integer;
  Same: Boolean;
begin
  Same := Length(ALines) = Length(FLines);
  if Same then
    for I := 0 to High(ALines) do
      if ALines[I] <> FLines[I] then
      begin
        Same := False;
        Break;
      end;
  FLines := Copy(ALines, 0, Length(ALines));
  { nothing to show, or no editor to show it over: hidden }
  if (FLines = nil) or (FEditor = nil) or not FEditor.HandleAllocated or not FEditor.Visible or
    (FEditor.Parent = nil) then
  begin
    FLines := nil;
    SetHot(-1);
    Visible := False;
    Exit;
  end;
  FLineH := Max(1, Sci(SCI_TEXTHEIGHT, 0));
  Windows.GetClientRect(FEditor.Handle, R);
  if Parent <> FEditor.Parent then Parent := FEditor.Parent;
  if FHot >= Length(FLines) then FHot := -1;
  SetBounds(FEditor.Left, FEditor.Top, R.Right, Min(Length(FLines) * FLineH, R.Bottom));
  if not Visible then
  begin
    BringToFront;
    Visible := True;
  end
  else if not Same or Repaint then
    Invalidate;
end;

function TSciSticky.RowAt(Y: Integer): Integer;
begin
  if (FLineH <= 0) or (Y < 0) then Result := -1 else Result := Y div FLineH;
  if Result >= Length(FLines) then Result := -1;
end;

procedure TSciSticky.SetHot(Row: Integer);
begin
  if Row = FHot then Exit;
  FHot := Row;
  if HandleAllocated then Invalidate;
end;

procedure TSciSticky.PaintBuffer(C: TCanvas);
var
  DC: HDC;
  I: Integer;
  Ground, Fore: TColor;
  R: TRect;
begin
  DC := C.Handle;
  R := ClientRect;
  Ground := TColor(Sci(SCI_STYLEGETBACK, STYLE_DEFAULT));
  Fore := TColor(Sci(SCI_STYLEGETFORE, STYLE_DEFAULT));
  C.Brush.Color := Ground;
  C.FillRect(R);
  for I := 0 to High(FLines) do PaintRow(DC, I, Ground, Fore);
  { a line under the strip, between it and the text that scrolls }
  C.Brush.Color := UIBlend(Fore, Ground, 25);
  C.FillRect(Rect(0, R.Bottom - 1, R.Right, R.Bottom));
end;

{ a row as the editor draws its line: the margins (their colours, the line's number), the text in its
  styles from where Scintilla puts the line's start; Ground and Fore: the text's ground and colour }
procedure TSciSticky.PaintRow(DC: HDC; Row: Integer; Ground, Fore: TColor);
var
  Line, Y, M, X, W, Kind, Gutter: Integer;
  Back: TColor;
  RowR, R: TRect;
  Runs: TTipRuns;
  Old: HGDIOBJ;
begin
  Line := FLines[Row];
  Y := Row * FLineH;
  RowR := Rect(0, Y, ClientWidth, Y + FLineH);
  { the margins }
  X := 0;
  for M := 0 to Sci(SCI_GETMARGINS) - 1 do
  begin
    W := Sci(SCI_GETMARGINWIDTHN, M);
    if W <= 0 then Continue;
    Kind := Sci(SCI_GETMARGINTYPEN, M);
    case Kind of
      SC_MARGIN_COLOUR: Back := TColor(Sci(SCI_GETMARGINBACKN, M));
      SC_MARGIN_BACK: Back := Ground;
      SC_MARGIN_FORE: Back := Fore;
    else
      Back := TColor(Sci(SCI_STYLEGETBACK, STYLE_LINENUMBER));
    end;
    R := Rect(X, Y, X + W, Y + FLineH);
    UIFill(DC, R, Back);
    if Kind in [SC_MARGIN_NUMBER, SC_MARGIN_TEXT, SC_MARGIN_RTEXT] then
    begin
      Old := SelectObject(DC, CodeFont(True, []).Handle);
      Dec(R.Right, NumberPad);
      UIText(DC, IntToStr(Line + 1), R, DT_SINGLELINE or DT_VCENTER or DT_RIGHT or DT_NOPREFIX,
        TColor(Sci(SCI_STYLEGETFORE, STYLE_LINENUMBER)));
      SelectObject(DC, Old);
    end;
    Inc(X, W);
  end;
  Gutter := X;
  { the text: from where the line starts in the view, cut at the margins }
  R := Rect(Gutter, Y, RowR.Right, RowR.Bottom);
  if Row = FHot then UIFill(DC, R, UIBlend(Fore, Ground, 8)) else UIFill(DC, R, Ground);
  if not Assigned(FOnRuns) then Exit;
  Runs := FOnRuns(Line, StickyMaxChars);
  X := Sci(SCI_POINTXFROMPOSITION, 0, Sci(SCI_POSITIONFROMLINE, Line));
  IntersectClipRect(DC, R.Left, R.Top, R.Right, R.Bottom);
  try
    DrawRunsCut(DC, Runs, X, Rect(X, R.Top, R.Right, R.Bottom), CodeFont);
  finally
    SelectClipRgn(DC, 0);
  end;
end;

procedure TSciSticky.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  SetHot(RowAt(Y));
end;

procedure TSciSticky.CMMouseLeave(var Message: TMessage);
begin
  inherited;
  SetHot(-1);
end;

procedure TSciSticky.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Row: Integer;
begin
  inherited MouseDown(Button, Shift, X, Y);
  Row := RowAt(Y);
  if (Button = mbLeft) and (Row >= 0) and Assigned(FOnLineClick) then FOnLineClick(FLines[Row]);
end;

{ the wheels over the strip scroll (or zoom) the editor, as over its text }
procedure TSciSticky.WndProc(var Message: TMessage);
begin
  if ((Message.Msg = WM_MOUSEWHEEL) or (Message.Msg = WM_MOUSEHWHEEL)) and (FEditor <> nil) and
    FEditor.HandleAllocated then
    Message.Result := SendMessage(FEditor.Handle, Message.Msg, Message.WParam, Message.LParam)
  else
    inherited WndProc(Message);
end;

end.