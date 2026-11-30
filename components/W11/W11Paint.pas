{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Paint;

{ The Windows 11 controls' painter: a 32-bit premultiplied bitmap the size of
  what is painted, drawn on with GDI+ (antialiased shapes, grayscale antialiased
  text, so that every pixel carries a correct alpha and the result can go onto a
  window whose client area shows a DWM backdrop), then copied to the window's
  DC. Colours are ARGB (TW11Color). Also the fonts: the Windows 11 text and
  icon fonts, with fallbacks for older systems, and text measured without a
  painter. }

interface

uses Windows, Classes, Graphics, ImgList, W11Gdip;

type
  TW11Color = TArgb;

  TW11HAlign = (whLeft, whCenter, whRight);
  TW11VAlign = (wvTop, wvCenter, wvBottom);
  TW11TextFlag = (wtWrap, wtEllipsis);
  TW11TextFlags = set of TW11TextFlag;

  TW11PointF = record
    X, Y: Single;
  end;

  { A font as the painter takes it: a face, a pixel height and a weight. }
  TW11FontSpec = record
    Name: string;
    Height: Integer;      { pixels, positive }
    Weight: Integer;      { FW_NORMAL, FW_SEMIBOLD ... }
    Italic: Boolean;
  end;

  TW11Painter = class
  private
    FWidth, FHeight: Integer;
    FDC: HDC;
    FBitmap: HBITMAP;
    FOldBitmap: HBITMAP;
    FBits: Pointer;
    FGpBitmap: TGpBitmap;
    FGraphics: TGpGraphics;
    FFormat: TGpStringFormat;
    FFontSpec: TW11FontSpec;
    FFont: TGpFont;
    FOriginX, FOriginY: Integer;
    FStates: array of Cardinal;
    FCanvas: TCanvas;
    function CanvasFor: TCanvas;
    procedure ReleaseGraphics;
    function Brush(Color: TW11Color): TGpBrush;
    function Pen(Color: TW11Color; Width: Single): TGpPen;
    function RoundRectPath(const R: TRect; Inset, RTL, RTR, RBR, RBL: Single): TGpPath;
    function SelectFont(const Spec: TW11FontSpec): Boolean;
    procedure PrepareFormat(HAlign: TW11HAlign; VAlign: TW11VAlign; Flags: TW11TextFlags);
  public
    constructor Create(AWidth, AHeight: Integer);
    destructor Destroy; override;
    { The point of the bitmap that is (0, 0) of what is drawn next. }
    procedure SetOrigin(X, Y: Integer);
    { Moves the origin by (DX, DY). }
    procedure MoveOrigin(DX, DY: Integer);
    { Save keeps the origin and the clip; Restore brings back the last kept. }
    procedure Save;
    procedure Restore;
    procedure Clear(Color: TW11Color);
    procedure ClipRect(const R: TRect);
    procedure ClipRoundRect(const R: TRect; Radius: Single);
    { Removes every clip, also those of before the last Save. }
    procedure ResetClip;
    procedure FillRect(const R: TRect; Color: TW11Color);
    procedure FillRoundRect(const R: TRect; Radius: Single; Color: TW11Color); overload;
    procedure FillRoundRect(const R: TRect; RTL, RTR, RBR, RBL: Single; Color: TW11Color); overload;
    { A stroke inside R: its outer edge lies on R's edges. }
    procedure StrokeRoundRect(const R: TRect; Radius, Width: Single; Color: TW11Color); overload;
    procedure StrokeRoundRect(const R: TRect; RTL, RTR, RBR, RBL, Width: Single; Color: TW11Color); overload;
    { The same border dashed: dashes of Dash pixels, Gap apart (a drop zone's frame). }
    procedure StrokeDashedRoundRect(const R: TRect; Radius, Width, Dash, Gap: Single; Color: TW11Color);
    procedure FillEllipse(const R: TRect; Color: TW11Color);
    procedure FillEllipseF(CX, CY, Radius: Single; Color: TW11Color);
    procedure StrokeEllipse(const R: TRect; Width: Single; Color: TW11Color);
    procedure StrokeArc(const R: TRect; StartAngle, SweepAngle, Width: Single; Color: TW11Color);
    procedure Line(X1, Y1, X2, Y2, Width: Single; Color: TW11Color);
    procedure Polyline(const Points: array of TW11PointF; Width: Single; Color: TW11Color);
    procedure FillPolygon(const Points: array of TW11PointF; Color: TW11Color);
    { A ring sector round (CX, CY) between RInner and ROuter (RInner 0: a pie slice), from StartAngle
      over SweepAngle degrees (0 at three o'clock, clockwise as GDI+): pie and donut slices, filled
      gauge bands. }
    procedure FillSector(CX, CY, ROuter, RInner, StartAngle, SweepAngle: Single; Color: TW11Color);
    procedure Text(const S: WideString; const R: TRect; const Font: TW11FontSpec; Color: TW11Color;
      HAlign: TW11HAlign = whLeft; VAlign: TW11VAlign = wvCenter; Flags: TW11TextFlags = [wtEllipsis]);
    function TextSize(const S: WideString; const Font: TW11FontSpec; MaxWidth: Integer = 0): TSize;
    { Image Index of Images at (X, Y), greyed when not Enabled. }
    procedure DrawImage(Images: TCustomImageList; Index, X, Y: Integer; Enabled: Boolean = True);
    { Graphic (a bitmap, an icon, a metafile ...) scaled to cover R and cut to an
      ellipse in R (Round) or to R's rounded rectangle of Radius; antialiased edges. }
    procedure FillGraphic(Graphic: TGraphic; const R: TRect; Round: Boolean; Radius: Single = 0);
    { Icon (an HICON with an alpha channel) stretched into R. }
    procedure DrawIcon(Icon: HICON; const R: TRect);
    { A glyph of the icon font, centred in R, Size pixels high. }
    procedure Glyph(Code: Word; const R: TRect; Size: Integer; Color: TW11Color);
    { The pixel at (X, Y) of the bitmap, premultiplied. }
    function Pixel(X, Y: Integer): TW11Color;
    { Blends the opaque colour Argb (its alpha ignored) with Coverage 0..1 over the pixel at (X, Y)
      of the origin's coordinates: for gradients written pixel by pixel (the colour spectrum). }
    procedure BlendPixel(X, Y: Integer; Argb: TW11Color; Coverage: Single);
    { Pixels (premultiplied ARGB, W x H, top row first) drawn over the bitmap at (X, Y) of the
      origin's coordinates: for pictures made pixel by pixel (a blurred shadow). }
    procedure DrawPixels(X, Y, W, H: Integer; const Pixels: array of Cardinal);
    { Composes every pixel over the opaque colour Ground, as DWM composes a window over its backdrop:
      the bitmap becomes opaque; the painter cannot draw with GDI+ after it. A W11 control's ground,
      handed to a standard control in a pass of the backdrop composer (W11Compose), is flattened over
      the pass's black or white. }
    procedure Flatten(Ground: TW11Color);
    { The bitmap holds a drawing over black, OverWhite the same drawing over white, both made with
      GDI, which writes no alpha: every pixel gets the alpha their difference gives - opaque where
      they agree, as transparent as they differ - and keeps its colour over black, which is its
      premultiplied colour. OverWhite has the same size; neither painter can draw with GDI+ after it. }
    procedure TakeAlpha(OverWhite: TW11Painter);
    { Copies the bitmap to DC at (X, Y); the painter cannot draw after it. }
    procedure Draw(DC: HDC; X, Y: Integer);
    { The bitmap's size in pixels. }
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
    property OriginX: Integer read FOriginX;
    property OriginY: Integer read FOriginY;
    { The memory DC that holds the bitmap, for GDI drawing of one's own (GDI leaves the alpha of
      what it draws at 0: make it opaque afterwards, or draw only on an opaque bitmap). }
    property DC: HDC read FDC;
    { The bitmap's pixels: Width * Height premultiplied ARGB values, top row first. }
    property Bits: Pointer read FBits;
  end;

{ ARGB colours }
function Argb(A, R, G, B: Byte): TW11Color;
function HexArgb(Value: Cardinal): TW11Color;
function ColorToArgb(Color: TColor; Alpha: Byte = 255): TW11Color;
function ArgbToColor(Color: TW11Color): TColor;
function ArgbAlpha(Color: TW11Color): Byte;
function ArgbWithAlpha(Color: TW11Color; Alpha: Byte): TW11Color;
{ Color with its alpha multiplied by Opacity / 255. }
function ArgbFade(Color: TW11Color; Opacity: Byte): TW11Color;
{ The colour between A (T = 0) and B (T = 1), every channel. }
function ArgbBlend(A, B: TW11Color; T: Single): TW11Color;
{ Top drawn over Bottom: an opaque colour when Bottom is opaque. }
function ArgbOver(Top, Bottom: TW11Color): TW11Color;
{ A premultiplied pixel (a painter's) drawn over Bottom. }
function ArgbOverPremultiplied(Pixel, Bottom: TW11Color): TW11Color;

{ Fonts }
function W11TextFontName: string;
function W11DisplayFontName: string;
function W11IconFontName: string;
function W11FontSpec(const Name: string; Height, Weight: Integer): TW11FontSpec;
function W11FontSpecOf(Font: TFont): TW11FontSpec;
{ S's extent in Font, wrapped at MaxWidth when MaxWidth > 0. }
function W11TextExtent(const S: WideString; const Font: TW11FontSpec; MaxWidth: Integer = 0): TSize;

{ How much of the pixel centred on (PX, PY) lies inside R rounded by Radius (0..1): the coverage
  for BlendPixel. }
function W11RoundRectCoverage(PX, PY: Single; const R: TRect; Radius: Single): Single;

{ A box blur of Radius over the W x H bytes of A (an alpha mask), along rows then columns. }
procedure W11BoxBlur(var A: array of Byte; W, H, Radius: Integer);

{ An ANSI string of the program (UTF-8 in UTF-8 mode) as UTF-16. }
function W11Wide(const S: string): WideString;

implementation

uses SysUtils, Utf8Mode, Math;

{ ---- colours ---- }

function Argb(A, R, G, B: Byte): TW11Color;
begin
  Result := (Cardinal(A) shl 24) or (Cardinal(R) shl 16) or (Cardinal(G) shl 8) or B;
end;

function HexArgb(Value: Cardinal): TW11Color;
begin
  Result := Value;
end;

function ColorToArgb(Color: TColor; Alpha: Byte): TW11Color;
var
  C: Longint;
begin
  C := ColorToRGB(Color);
  Result := Argb(Alpha, GetRValue(C), GetGValue(C), GetBValue(C));
end;

function ArgbToColor(Color: TW11Color): TColor;
begin
  Result := RGB((Color shr 16) and $FF, (Color shr 8) and $FF, Color and $FF);
end;

function ArgbAlpha(Color: TW11Color): Byte;
begin
  Result := Color shr 24;
end;

function ArgbWithAlpha(Color: TW11Color; Alpha: Byte): TW11Color;
begin
  Result := (Color and $00FFFFFF) or (Cardinal(Alpha) shl 24);
end;

function ArgbFade(Color: TW11Color; Opacity: Byte): TW11Color;
begin
  Result := ArgbWithAlpha(Color, (ArgbAlpha(Color) * Opacity + 127) div 255);
end;

function ArgbBlend(A, B: TW11Color; T: Single): TW11Color;

  function Mix(Shift: Integer): Cardinal;
  var
    X, Y: Integer;
  begin
    X := (A shr Shift) and $FF;
    Y := (B shr Shift) and $FF;
    Result := Cardinal(Round(X + (Y - X) * T)) and $FF;
  end;

begin
  if T <= 0 then
    Result := A
  else if T >= 1 then
    Result := B
  else
    Result := (Mix(24) shl 24) or (Mix(16) shl 16) or (Mix(8) shl 8) or Mix(0);
end;

function ArgbOver(Top, Bottom: TW11Color): TW11Color;
var
  TA, BA, OA: Integer;

  function Channel(Shift: Integer): Cardinal;
  var
    TC, BC: Integer;
  begin
    TC := (Top shr Shift) and $FF;
    BC := (Bottom shr Shift) and $FF;
    Result := Cardinal((TC * TA * 255 + BC * BA * (255 - TA)) div (OA * 255)) and $FF;
  end;

begin
  TA := ArgbAlpha(Top);
  BA := ArgbAlpha(Bottom);
  OA := TA + BA * (255 - TA) div 255;
  if OA = 0 then
    Result := 0
  else
    Result := (Cardinal(OA) shl 24) or (Channel(16) shl 16) or (Channel(8) shl 8) or Channel(0);
end;

function ArgbOverPremultiplied(Pixel, Bottom: TW11Color): TW11Color;
var
  A: Integer;

  function Channel(Shift: Integer): Cardinal;
  begin
    Result := ((Pixel shr Shift) and $FF) + ((Bottom shr Shift) and $FF) * Cardinal(255 - A) div 255;
    if Result > 255 then Result := 255;
  end;

begin
  A := ArgbAlpha(Pixel);
  Result := (Cardinal(ArgbAlpha(Bottom)) shl 24) or (Channel(16) shl 16) or (Channel(8) shl 8) or Channel(0);
end;

{ ---- fonts ---- }

var
  TextFontName, DisplayFontName, IconFontName: string;

function FontInstalled(const Name: string): Boolean;
var
  DC: HDC;
  F, Old: HFONT;
  Face: array[0..LF_FACESIZE] of Char;
begin
  DC := GetDC(0);
  try
    F := CreateFont(-12, 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, 0, 0, 0, 0, PChar(Name));
    Old := SelectObject(DC, F);
    GetTextFace(DC, SizeOf(Face), Face);
    SelectObject(DC, Old);
    DeleteObject(F);
  finally
    ReleaseDC(0, DC);
  end;
  { GetTextFace gives the full name of a face whose name was cut at 31 characters }
  Result := AnsiSameText(Copy(Face, 1, Length(Name)), Name);
end;

function PickFont(var Cache: string; const Preferred, Fallback: string): string;
begin
  if Cache = '' then
    if FontInstalled(Preferred) then
      Cache := Preferred
    else
      Cache := Fallback;
  Result := Cache;
end;

function W11TextFontName: string;
begin
  Result := PickFont(TextFontName, 'Segoe UI Variable Text', 'Segoe UI');
end;

function W11DisplayFontName: string;
begin
  Result := PickFont(DisplayFontName, 'Segoe UI Variable Display', 'Segoe UI');
end;

function W11IconFontName: string;
begin
  Result := PickFont(IconFontName, 'Segoe Fluent Icons', 'Segoe MDL2 Assets');
end;

function W11FontSpec(const Name: string; Height, Weight: Integer): TW11FontSpec;
begin
  Result.Name := Name;
  Result.Height := Height;
  Result.Weight := Weight;
  Result.Italic := False;
end;

function W11FontSpecOf(Font: TFont): TW11FontSpec;
begin
  Result.Name := Font.Name;
  Result.Height := Abs(Font.Height);
  if fsBold in Font.Style then
    Result.Weight := FW_BOLD
  else
    Result.Weight := FW_NORMAL;
  Result.Italic := fsItalic in Font.Style;
end;

function SameSpec(const A, B: TW11FontSpec): Boolean;
begin
  Result := (A.Height = B.Height) and (A.Weight = B.Weight) and (A.Italic = B.Italic) and
    (A.Name = B.Name);
end;

var
  SemiboldFaces: TStringList;

{ The face of Name's semibold weight ('Segoe UI Semibold', 'Segoe UI Variable
  Text Semibold'), or '' when Windows has none. }
function SemiboldFace(const Name: string): string;
var
  I: Integer;
begin
  if SemiboldFaces = nil then
    SemiboldFaces := TStringList.Create;
  I := SemiboldFaces.IndexOfName(Name);
  if I < 0 then
  begin
    { a face name has 31 characters at most: 'Segoe UI Variable Display Semib' }
    Result := Copy(Name + ' Semibold', 1, LF_FACESIZE - 1);
    if not FontInstalled(Result) then
      Result := '';
    SemiboldFaces.Add(Name + '=' + Result);
  end
  else
    Result := SemiboldFaces.Values[Name];
end;

var
  Measurer: TW11Painter;

function W11TextExtent(const S: WideString; const Font: TW11FontSpec; MaxWidth: Integer): TSize;
begin
  if Measurer = nil then
    Measurer := TW11Painter.Create(1, 1);
  Result := Measurer.TextSize(S, Font, MaxWidth);
end;

function W11Wide(const S: string): WideString;
begin
  Result := CodePageToWide(S, CP_ACP);
end;

{ ---- TW11Painter ---- }

constructor TW11Painter.Create(AWidth, AHeight: Integer);
var
  Info: TBitmapInfo;
  Generic: TGpStringFormat;
begin
  inherited Create;
  if AWidth < 1 then AWidth := 1;
  if AHeight < 1 then AHeight := 1;
  FWidth := AWidth;
  FHeight := AHeight;
  FillChar(Info, SizeOf(Info), 0);
  Info.bmiHeader.biSize := SizeOf(Info.bmiHeader);
  Info.bmiHeader.biWidth := AWidth;
  Info.bmiHeader.biHeight := -AHeight;
  Info.bmiHeader.biPlanes := 1;
  Info.bmiHeader.biBitCount := 32;
  Info.bmiHeader.biCompression := BI_RGB;
  FDC := CreateCompatibleDC(0);
  FBitmap := CreateDIBSection(FDC, Info, DIB_RGB_COLORS, FBits, 0, 0);
  if FBitmap = 0 then Exit;
  FOldBitmap := SelectObject(FDC, FBitmap);
  if not GdipReady then Exit;
  if GdipCreateBitmapFromScan0(AWidth, AHeight, AWidth * 4, PixelFormat32bppPARGB, FBits,
    FGpBitmap) <> GpOk then Exit;
  if GdipGetImageGraphicsContext(FGpBitmap, FGraphics) <> GpOk then
  begin
    FGraphics := nil;
    Exit;
  end;
  GdipSetSmoothingMode(FGraphics, SmoothingModeAntiAlias);
  GdipSetPixelOffsetMode(FGraphics, PixelOffsetModeHalf);
  GdipSetTextRenderingHint(FGraphics, TextRenderingHintAntiAliasGridFit);
  if GdipStringFormatGetGenericTypographic(Generic) = GpOk then
    GdipCloneStringFormat(Generic, FFormat);
end;

destructor TW11Painter.Destroy;
begin
  if FCanvas <> nil then
  begin
    FCanvas.Handle := 0;
    FCanvas.Free;
  end;
  ReleaseGraphics;
  if FBitmap <> 0 then
  begin
    SelectObject(FDC, FOldBitmap);
    DeleteObject(FBitmap);
  end;
  DeleteDC(FDC);
  inherited Destroy;
end;

procedure TW11Painter.ReleaseGraphics;
begin
  if FFont <> nil then GdipDeleteFont(FFont);
  FFont := nil;
  if FFormat <> nil then GdipDeleteStringFormat(FFormat);
  FFormat := nil;
  if FGraphics <> nil then GdipDeleteGraphics(FGraphics);
  FGraphics := nil;
  if FGpBitmap <> nil then GdipDisposeImage(FGpBitmap);
  FGpBitmap := nil;
end;

procedure TW11Painter.SetOrigin(X, Y: Integer);
begin
  FOriginX := X;
  FOriginY := Y;
  if FGraphics = nil then Exit;
  GdipResetWorldTransform(FGraphics);
  GdipTranslateWorldTransform(FGraphics, X, Y, MatrixOrderAppend);
end;

procedure TW11Painter.MoveOrigin(DX, DY: Integer);
begin
  SetOrigin(FOriginX + DX, FOriginY + DY);
end;

procedure TW11Painter.Save;
var
  N: Integer;
begin
  N := Length(FStates);
  SetLength(FStates, N + 3);
  FStates[N] := Cardinal(FOriginX);
  FStates[N + 1] := Cardinal(FOriginY);
  FStates[N + 2] := 0;
  if FGraphics <> nil then
    GdipSaveGraphics(FGraphics, FStates[N + 2]);
end;

procedure TW11Painter.Restore;
var
  N: Integer;
begin
  N := Length(FStates) - 3;
  if N < 0 then Exit;
  if FGraphics <> nil then
    GdipRestoreGraphics(FGraphics, FStates[N + 2]);
  FOriginX := Integer(FStates[N]);
  FOriginY := Integer(FStates[N + 1]);
  SetLength(FStates, N);
end;

function TW11Painter.Brush(Color: TW11Color): TGpBrush;
begin
  if GdipCreateSolidFill(Color, Result) <> GpOk then
    Result := nil;
end;

function TW11Painter.Pen(Color: TW11Color; Width: Single): TGpPen;
begin
  if GdipCreatePen1(Color, Width, UnitPixel, Result) <> GpOk then
    Result := nil;
end;

procedure TW11Painter.Clear(Color: TW11Color);
begin
  if FGraphics <> nil then
    GdipGraphicsClear(FGraphics, Color);
end;

procedure TW11Painter.ClipRect(const R: TRect);
begin
  if FGraphics <> nil then
    GdipSetClipRect(FGraphics, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, CombineModeIntersect);
end;

procedure TW11Painter.ClipRoundRect(const R: TRect; Radius: Single);
var
  P: TGpPath;
begin
  P := RoundRectPath(R, 0, Radius, Radius, Radius, Radius);
  if P = nil then Exit;
  GdipSetClipPath(FGraphics, P, CombineModeIntersect);
  GdipDeletePath(P);
end;

procedure TW11Painter.ResetClip;
begin
  if FGraphics <> nil then
    GdipResetClip(FGraphics);
end;

procedure TW11Painter.FillRect(const R: TRect; Color: TW11Color);
var
  B: TGpBrush;
begin
  if (FGraphics = nil) or (Color shr 24 = 0) then Exit;
  B := Brush(Color);
  GdipFillRectangle(FGraphics, B, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top);
  GdipDeleteBrush(B);
end;

{ A rectangle with rounded corners, R inset by Inset on every side; a radius of
  0 is a square corner. }
function TW11Painter.RoundRectPath(const R: TRect; Inset, RTL, RTR, RBR, RBL: Single): TGpPath;
var
  X, Y, W, H, M: Single;

  procedure Corner(CX, CY, Radius, Start: Single);
  begin
    if Radius > 0 then
      GdipAddPathArc(Result, CX, CY, Radius * 2, Radius * 2, Start, 90)
    else
      GdipAddPathLine(Result, CX, CY, CX, CY);
  end;

begin
  Result := nil;
  if FGraphics = nil then Exit;
  X := R.Left + Inset;
  Y := R.Top + Inset;
  W := R.Right - R.Left - 2 * Inset;
  H := R.Bottom - R.Top - 2 * Inset;
  if (W <= 0) or (H <= 0) then Exit;
  M := W / 2;
  if H / 2 < M then M := H / 2;
  if RTL > M then RTL := M;
  if RTR > M then RTR := M;
  if RBR > M then RBR := M;
  if RBL > M then RBL := M;
  if GdipCreatePath(FillModeAlternate, Result) <> GpOk then
  begin
    Result := nil;
    Exit;
  end;
  if RTL > 0 then Corner(X, Y, RTL, 180) else Corner(X, Y, 0, 0);
  if RTR > 0 then Corner(X + W - 2 * RTR, Y, RTR, 270) else Corner(X + W, Y, 0, 0);
  if RBR > 0 then Corner(X + W - 2 * RBR, Y + H - 2 * RBR, RBR, 0) else Corner(X + W, Y + H, 0, 0);
  if RBL > 0 then Corner(X, Y + H - 2 * RBL, RBL, 90) else Corner(X, Y + H, 0, 0);
  GdipClosePathFigure(Result);
end;

procedure TW11Painter.FillRoundRect(const R: TRect; Radius: Single; Color: TW11Color);
begin
  FillRoundRect(R, Radius, Radius, Radius, Radius, Color);
end;

procedure TW11Painter.FillRoundRect(const R: TRect; RTL, RTR, RBR, RBL: Single; Color: TW11Color);
var
  P: TGpPath;
  B: TGpBrush;
begin
  if Color shr 24 = 0 then Exit;
  P := RoundRectPath(R, 0, RTL, RTR, RBR, RBL);
  if P = nil then Exit;
  B := Brush(Color);
  GdipFillPath(FGraphics, B, P);
  GdipDeleteBrush(B);
  GdipDeletePath(P);
end;

procedure TW11Painter.StrokeDashedRoundRect(const R: TRect; Radius, Width, Dash, Gap: Single; Color: TW11Color);
var
  P: TGpPath;
  Pn: TGpPen;
  H: Single;
  Pattern: array[0..1] of Single;
begin
  if (Color shr 24 = 0) or (Width <= 0) then Exit;
  H := Width / 2;
  P := RoundRectPath(R, H, Radius - H, Radius - H, Radius - H, Radius - H);
  if P = nil then Exit;
  Pn := Pen(Color, Width);
  { GDI+ measures the pattern in pen widths }
  Pattern[0] := Dash / Width;
  Pattern[1] := Gap / Width;
  GdipSetPenDashArray(Pn, @Pattern[0], 2);
  GdipDrawPath(FGraphics, Pn, P);
  GdipDeletePen(Pn);
  GdipDeletePath(P);
end;

procedure TW11Painter.StrokeRoundRect(const R: TRect; Radius, Width: Single; Color: TW11Color);
begin
  StrokeRoundRect(R, Radius, Radius, Radius, Radius, Width, Color);
end;

procedure TW11Painter.StrokeRoundRect(const R: TRect; RTL, RTR, RBR, RBL, Width: Single;
  Color: TW11Color);
var
  P: TGpPath;
  Pn: TGpPen;
  H: Single;
begin
  if Color shr 24 = 0 then Exit;
  H := Width / 2;
  P := RoundRectPath(R, H, RTL - H, RTR - H, RBR - H, RBL - H);
  if P = nil then Exit;
  Pn := Pen(Color, Width);
  GdipDrawPath(FGraphics, Pn, P);
  GdipDeletePen(Pn);
  GdipDeletePath(P);
end;

procedure TW11Painter.FillEllipse(const R: TRect; Color: TW11Color);
var
  B: TGpBrush;
begin
  if (FGraphics = nil) or (Color shr 24 = 0) then Exit;
  B := Brush(Color);
  GdipFillEllipse(FGraphics, B, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top);
  GdipDeleteBrush(B);
end;

procedure TW11Painter.FillEllipseF(CX, CY, Radius: Single; Color: TW11Color);
var
  B: TGpBrush;
begin
  if (FGraphics = nil) or (Color shr 24 = 0) or (Radius <= 0) then Exit;
  B := Brush(Color);
  GdipFillEllipse(FGraphics, B, CX - Radius, CY - Radius, Radius * 2, Radius * 2);
  GdipDeleteBrush(B);
end;

procedure TW11Painter.StrokeEllipse(const R: TRect; Width: Single; Color: TW11Color);
var
  Pn: TGpPen;
  H: Single;
begin
  if (FGraphics = nil) or (Color shr 24 = 0) then Exit;
  H := Width / 2;
  Pn := Pen(Color, Width);
  GdipDrawEllipse(FGraphics, Pn, R.Left + H, R.Top + H, R.Right - R.Left - Width, R.Bottom - R.Top - Width);
  GdipDeletePen(Pn);
end;

procedure TW11Painter.StrokeArc(const R: TRect; StartAngle, SweepAngle, Width: Single; Color: TW11Color);
var
  Pn: TGpPen;
  H: Single;
begin
  if (FGraphics = nil) or (Color shr 24 = 0) or (SweepAngle = 0) then Exit;
  H := Width / 2;
  Pn := Pen(Color, Width);
  GdipSetPenStartCap(Pn, LineCapRound);
  GdipSetPenEndCap(Pn, LineCapRound);
  GdipDrawArc(FGraphics, Pn, R.Left + H, R.Top + H, R.Right - R.Left - Width, R.Bottom - R.Top - Width,
    StartAngle, SweepAngle);
  GdipDeletePen(Pn);
end;

procedure TW11Painter.Line(X1, Y1, X2, Y2, Width: Single; Color: TW11Color);
var
  Pn: TGpPen;
begin
  if (FGraphics = nil) or (Color shr 24 = 0) then Exit;
  Pn := Pen(Color, Width);
  GdipDrawLine(FGraphics, Pn, X1, Y1, X2, Y2);
  GdipDeletePen(Pn);
end;

procedure TW11Painter.Polyline(const Points: array of TW11PointF; Width: Single; Color: TW11Color);
var
  Pn: TGpPen;
begin
  if (FGraphics = nil) or (Color shr 24 = 0) or (Length(Points) < 2) then Exit;
  Pn := Pen(Color, Width);
  GdipSetPenStartCap(Pn, LineCapRound);
  GdipSetPenEndCap(Pn, LineCapRound);
  GdipDrawLines(FGraphics, Pn, @Points[0], Length(Points));
  GdipDeletePen(Pn);
end;

procedure TW11Painter.FillPolygon(const Points: array of TW11PointF; Color: TW11Color);
var
  B: TGpBrush;
begin
  if (FGraphics = nil) or (Color shr 24 = 0) or (Length(Points) < 3) then Exit;
  B := Brush(Color);
  GdipFillPolygon(FGraphics, B, @Points[0], Length(Points), FillModeAlternate);
  GdipDeleteBrush(B);
end;

procedure TW11Painter.FillSector(CX, CY, ROuter, RInner, StartAngle, SweepAngle: Single; Color: TW11Color);
var
  Pts: array of TW11PointF;
  N, I, K: Integer;
  A: Single;
begin
  if (SweepAngle = 0) or (ROuter <= 0) then Exit;
  { a point every 3 degrees or so, at least two per side }
  N := Ceil(Abs(SweepAngle) / 3) + 1;
  if N < 2 then N := 2;
  if RInner > 0 then SetLength(Pts, N * 2) else SetLength(Pts, N + 1);
  for I := 0 to N - 1 do
  begin
    A := (StartAngle + SweepAngle * I / (N - 1)) * Pi / 180;
    Pts[I].X := CX + ROuter * Cos(A);
    Pts[I].Y := CY + ROuter * Sin(A);
  end;
  if RInner > 0 then
    for I := 0 to N - 1 do
    begin
      K := N - 1 - I;
      A := (StartAngle + SweepAngle * K / (N - 1)) * Pi / 180;
      Pts[N + I].X := CX + RInner * Cos(A);
      Pts[N + I].Y := CY + RInner * Sin(A);
    end
  else
  begin
    Pts[N].X := CX;
    Pts[N].Y := CY;
  end;
  FillPolygon(Pts, Color);
end;

function TW11Painter.SelectFont(const Spec: TW11FontSpec): Boolean;
var
  LF: TLogFontA;
  DC: HDC;
begin
  Result := False;
  if FGraphics = nil then Exit;
  if (FFont <> nil) and SameSpec(Spec, FFontSpec) then
  begin
    Result := True;
    Exit;
  end;
  if FFont <> nil then GdipDeleteFont(FFont);
  FFont := nil;
  FillChar(LF, SizeOf(LF), 0);
  LF.lfHeight := -Spec.Height;
  LF.lfWeight := Spec.Weight;
  LF.lfItalic := Ord(Spec.Italic);
  LF.lfCharSet := DEFAULT_CHARSET;
  LF.lfQuality := ANTIALIASED_QUALITY;
  if (Spec.Weight > FW_MEDIUM) and (Spec.Weight < FW_BOLD) and (SemiboldFace(Spec.Name) <> '') then
  begin
    { GDI+ knows regular and bold only: a semibold face is a family of its own }
    StrPLCopy(LF.lfFaceName, SemiboldFace(Spec.Name), LF_FACESIZE - 1);
    LF.lfWeight := FW_NORMAL;
  end
  else
    StrPLCopy(LF.lfFaceName, Spec.Name, LF_FACESIZE - 1);
  DC := GetDC(0);
  try
    if GdipCreateFontFromLogfontA(DC, @LF, FFont) <> GpOk then
    begin
      { not a TrueType face (MS Sans Serif ...): the Windows 11 text font }
      StrPLCopy(LF.lfFaceName, 'Segoe UI', LF_FACESIZE - 1);
      if GdipCreateFontFromLogfontA(DC, @LF, FFont) <> GpOk then
        FFont := nil;
    end;
  finally
    ReleaseDC(0, DC);
  end;
  FFontSpec := Spec;
  Result := FFont <> nil;
end;

procedure TW11Painter.PrepareFormat(HAlign: TW11HAlign; VAlign: TW11VAlign; Flags: TW11TextFlags);
const
  H: array[TW11HAlign] of Integer = (StringAlignmentNear, StringAlignmentCenter, StringAlignmentFar);
  V: array[TW11VAlign] of Integer = (StringAlignmentNear, StringAlignmentCenter, StringAlignmentFar);
var
  F: Integer;
begin
  GdipSetStringFormatAlign(FFormat, H[HAlign]);
  GdipSetStringFormatLineAlign(FFormat, V[VAlign]);
  if wtEllipsis in Flags then
    GdipSetStringFormatTrimming(FFormat, StringTrimmingEllipsisCharacter)
  else
    GdipSetStringFormatTrimming(FFormat, StringTrimmingNone);
  F := StringFormatFlagsMeasureTrailingSpaces;
  if not (wtWrap in Flags) then
    F := F or StringFormatFlagsNoWrap;
  GdipSetStringFormatFlags(FFormat, F);
end;

procedure TW11Painter.Text(const S: WideString; const R: TRect; const Font: TW11FontSpec;
  Color: TW11Color; HAlign: TW11HAlign; VAlign: TW11VAlign; Flags: TW11TextFlags);
var
  Layout: TGpRectF;
  B: TGpBrush;
begin
  if (S = '') or (FFormat = nil) or (Color shr 24 = 0) or not SelectFont(Font) then Exit;
  PrepareFormat(HAlign, VAlign, Flags);
  Layout.X := R.Left;
  Layout.Y := R.Top;
  Layout.Width := R.Right - R.Left;
  Layout.Height := R.Bottom - R.Top;
  B := Brush(Color);
  GdipDrawString(FGraphics, PWideChar(S), Length(S), FFont, Layout, FFormat, B);
  GdipDeleteBrush(B);
end;

function TW11Painter.TextSize(const S: WideString; const Font: TW11FontSpec; MaxWidth: Integer): TSize;
var
  Layout, Box: TGpRectF;
  Flags: TW11TextFlags;
begin
  Result.cx := 0;
  Result.cy := Font.Height;
  if (FFormat = nil) or not SelectFont(Font) then Exit;
  if MaxWidth > 0 then Flags := [wtWrap] else Flags := [];
  PrepareFormat(whLeft, wvTop, Flags);
  Layout.X := 0;
  Layout.Y := 0;
  Layout.Width := MaxWidth;
  Layout.Height := 0;
  FillChar(Box, SizeOf(Box), 0);
  if S = '' then
    GdipMeasureString(FGraphics, 'X', 1, FFont, Layout, FFormat, Box, nil, nil)
  else
    GdipMeasureString(FGraphics, PWideChar(S), Length(S), FFont, Layout, FFormat, Box, nil, nil);
  if S <> '' then
    Result.cx := Trunc(Box.Width + 0.999);
  Result.cy := Trunc(Box.Height + 0.999);
end;

procedure TW11Painter.Glyph(Code: Word; const R: TRect; Size: Integer; Color: TW11Color);
var
  S: WideString;
  B: TRect;
  CX, CY, Half: Integer;
begin
  if Code = 0 then Exit;
  SetLength(S, 1);
  S[1] := WideChar(Code);
  { GDI+ cuts a string at its layout box, and a glyph's advance can be wider than Size (the folder):
    the glyph is centred on R's centre in a box of at least twice its size }
  CX := (R.Left + R.Right) div 2;
  CY := (R.Top + R.Bottom) div 2;
  Half := Size;
  if (R.Right - R.Left) div 2 > Half then Half := (R.Right - R.Left) div 2;
  if (R.Bottom - R.Top) div 2 > Half then Half := (R.Bottom - R.Top) div 2;
  B := Rect(CX - Half, CY - Half, CX - Half + 2 * Half + (R.Right - R.Left) mod 2,
    CY - Half + 2 * Half + (R.Bottom - R.Top) mod 2);
  Text(S, B, W11FontSpec(W11IconFontName, Size, FW_NORMAL), Color, whCenter, wvCenter, []);
end;

procedure TW11Painter.DrawImage(Images: TCustomImageList; Index, X, Y: Integer; Enabled: Boolean);
begin
  if (Images = nil) or (Index < 0) or (Index >= Images.Count) then Exit;
  GdiFlush;
  Images.Draw(Self.CanvasFor, FOriginX + X, FOriginY + Y, Index, Enabled);
end;

function TW11Painter.CanvasFor: TCanvas;
begin
  if FCanvas = nil then
  begin
    FCanvas := TCanvas.Create;
    FCanvas.Handle := FDC;
  end;
  Result := FCanvas;
end;

procedure TW11Painter.FillGraphic(Graphic: TGraphic; const R: TRect; Round: Boolean; Radius: Single);
var
  Bmp: TBitmap;
  Img: TGpBitmap;
  Brush: TGpBrush;
  Path: TGpPath;
  W, H: Integer;
  S: Single;
begin
  if (FGraphics = nil) or (Graphic = nil) or Graphic.Empty then Exit;
  W := R.Right - R.Left;
  H := R.Bottom - R.Top;
  if (W <= 0) or (H <= 0) then Exit;
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.Width := Graphic.Width;
    Bmp.Height := Graphic.Height;
    Bmp.Canvas.Draw(0, 0, Graphic);
    if GdipCreateBitmapFromScan0(Bmp.Width, Bmp.Height, -Bmp.Width * 4, PixelFormat32bppRGB,
      Bmp.ScanLine[0], Img) <> GpOk then Exit;
    try
      if GdipCreateTexture(Img, WrapModeClamp, Brush) <> GpOk then Exit;
      try
        { cover R: the larger of the two scales, centred }
        S := W / Bmp.Width;
        if H / Bmp.Height > S then S := H / Bmp.Height;
        GdipScaleTextureTransform(Brush, S, S, MatrixOrderAppend);
        GdipTranslateTextureTransform(Brush, R.Left + (W - Bmp.Width * S) / 2, R.Top + (H - Bmp.Height * S) / 2,
          MatrixOrderAppend);
        if Round then
          GdipFillEllipse(FGraphics, Brush, R.Left, R.Top, W, H)
        else
        begin
          Path := RoundRectPath(R, 0, Radius, Radius, Radius, Radius);
          if Path <> nil then
          begin
            GdipFillPath(FGraphics, Brush, Path);
            GdipDeletePath(Path);
          end;
        end;
      finally
        GdipDeleteBrush(Brush);
      end;
    finally
      GdipDisposeImage(Img);
    end;
  finally
    Bmp.Free;
  end;
end;

procedure TW11Painter.DrawIcon(Icon: HICON; const R: TRect);
begin
  if Icon = 0 then Exit;
  { DrawIconEx blends an icon with an alpha channel into the premultiplied pixels }
  DrawIconEx(FDC, FOriginX + R.Left, FOriginY + R.Top, Icon, R.Right - R.Left, R.Bottom - R.Top, 0, 0,
    DI_NORMAL);
end;

function TW11Painter.Pixel(X, Y: Integer): TW11Color;
begin
  Result := 0;
  if (FBits = nil) or (X < 0) or (Y < 0) or (X >= FWidth) or (Y >= FHeight) then Exit;
  GdiFlush;
  Result := PCardinal(Cardinal(FBits) + Cardinal((Y * FWidth + X) * 4))^;
end;

{ Blends the opaque colour Argb (its alpha ignored) with Coverage 0..1 over the
  painter's pixel at (X, Y) of the drawing's coordinates. }
procedure TW11Painter.BlendPixel(X, Y: Integer; Argb: TW11Color; Coverage: Single);
var
  BX, BY, K: Integer;
  Px: PCardinal;
  D: Cardinal;

  function Mix(Shift: Integer): Cardinal;
  begin
    Result := ((((Argb shr Shift) and $FF) * Cardinal(K)) + ((D shr Shift) and $FF) * Cardinal(255 - K)) div 255;
  end;

begin
  BX := FOriginX + X;
  BY := FOriginY + Y;
  if (FBits = nil) or (BX < 0) or (BY < 0) or (BX >= FWidth) or (BY >= FHeight) then Exit;
  K := Round(Coverage * 255);
  if K <= 0 then Exit;
  Px := PCardinal(Cardinal(FBits) + Cardinal((BY * FWidth + BX) * 4));
  if K >= 255 then
    Px^ := $FF000000 or (Argb and $00FFFFFF)
  else
  begin
    D := Px^;
    Px^ := ((Cardinal(K) * 255 + (D shr 24) * Cardinal(255 - K)) div 255) shl 24 or (Mix(16) shl 16) or
      (Mix(8) shl 8) or Mix(0);
  end;
end;

{ How much of the pixel centred on (PX, PY) lies inside R rounded by Radius. }
function W11RoundRectCoverage(PX, PY: Single; const R: TRect; Radius: Single): Single;
var
  HW, HH, QX, QY, D: Single;
begin
  HW := (R.Right - R.Left) / 2;
  HH := (R.Bottom - R.Top) / 2;
  if Radius > HW then Radius := HW;
  if Radius > HH then Radius := HH;
  QX := Abs(PX - (R.Left + HW)) - (HW - Radius);
  QY := Abs(PY - (R.Top + HH)) - (HH - Radius);
  D := Sqrt(Sqr(Max(QX, 0)) + Sqr(Max(QY, 0))) + Min(Max(QX, QY), 0) - Radius;
  Result := 0.5 - D;
  if Result < 0 then Result := 0;
  if Result > 1 then Result := 1;
end;

{ Pixels (premultiplied ARGB, W x H, top row first) drawn over the painter's
  bitmap at (X, Y) of the painter's origin. }
procedure TW11Painter.DrawPixels(X, Y, W, H: Integer; const Pixels: array of Cardinal);
var
  Row, Col, DX, DY, SA: Integer;
  Src, Dst: Cardinal;
  D: PCardinal;

  function Channel(Shift: Integer): Cardinal;
  begin
    Result := ((Src shr Shift) and $FF) + ((Dst shr Shift) and $FF) * Cardinal(255 - SA) div 255;
    if Result > 255 then Result := 255;
  end;

begin
  if (FBits = nil) or (Length(Pixels) < W * H) then Exit;
  GdiFlush;
  for Row := 0 to H - 1 do
  begin
    DY := FOriginY + Y + Row;
    if (DY < 0) or (DY >= FHeight) then Continue;
    for Col := 0 to W - 1 do
    begin
      DX := FOriginX + X + Col;
      if (DX < 0) or (DX >= FWidth) then Continue;
      Src := Pixels[Row * W + Col];
      SA := Src shr 24;
      if SA = 0 then Continue;
      D := PCardinal(Cardinal(FBits) + Cardinal((DY * FWidth + DX) * 4));
      Dst := D^;
      D^ := (Channel(24) shl 24) or (Channel(16) shl 16) or (Channel(8) shl 8) or Channel(0);
    end;
  end;
end;

{ A box blur of Radius over the W x H bytes of A, along rows then columns. }
procedure W11BoxBlur(var A: array of Byte; W, H, Radius: Integer);
var
  Tmp: array of Byte;
  X, Y, I, Sum, N: Integer;
begin
  if Radius < 1 then Exit;
  SetLength(Tmp, W * H);
  N := 2 * Radius + 1;
  for Y := 0 to H - 1 do
  begin
    Sum := 0;
    for I := -Radius to Radius do
      if (I >= 0) and (I < W) then Inc(Sum, A[Y * W + I]);
    for X := 0 to W - 1 do
    begin
      Tmp[Y * W + X] := Sum div N;
      if X + Radius + 1 < W then Inc(Sum, A[Y * W + X + Radius + 1]);
      if X - Radius >= 0 then Dec(Sum, A[Y * W + X - Radius]);
    end;
  end;
  for X := 0 to W - 1 do
  begin
    Sum := 0;
    for I := -Radius to Radius do
      if (I >= 0) and (I < H) then Inc(Sum, Tmp[I * W + X]);
    for Y := 0 to H - 1 do
    begin
      A[Y * W + X] := Sum div N;
      if Y + Radius + 1 < H then Inc(Sum, Tmp[(Y + Radius + 1) * W + X]);
      if Y - Radius >= 0 then Dec(Sum, Tmp[(Y - Radius) * W + X]);
    end;
  end;
end;

procedure TW11Painter.Flatten(Ground: TW11Color);
var
  I: Integer;
  P: PCardinal;
  C, K: Cardinal;

  function Channel(Shift: Integer): Cardinal;
  begin
    Result := ((C shr Shift) and $FF) + ((Ground shr Shift) and $FF) * K div 255;
    if Result > 255 then Result := 255;
  end;

begin
  if FBits = nil then Exit;
  ReleaseGraphics;
  GdiFlush;
  P := FBits;
  for I := 0 to FWidth * FHeight - 1 do
  begin
    C := P^;
    K := 255 - C shr 24;
    P^ := $FF000000 or Channel(16) shl 16 or Channel(8) shl 8 or Channel(0);
    Inc(P);
  end;
end;

procedure TW11Painter.TakeAlpha(OverWhite: TW11Painter);
var
  I, D, DG, DB, A, R, G, B: Integer;
  PB, PW: PCardinal;
  CB, CW: Cardinal;
begin
  if (FBits = nil) or (OverWhite = nil) or (OverWhite.FBits = nil) or (OverWhite.FWidth <> FWidth) or
    (OverWhite.FHeight <> FHeight) then Exit;
  ReleaseGraphics;
  OverWhite.ReleaseGraphics;
  GdiFlush;
  PB := FBits;
  PW := OverWhite.FBits;
  for I := 0 to FWidth * FHeight - 1 do
  begin
    CB := PB^;
    CW := PW^;
    R := (CB shr 16) and $FF;
    G := (CB shr 8) and $FF;
    B := CB and $FF;
    { the largest difference of the three channels (ClearType's differ): what shows of the ground }
    D := Integer((CW shr 16) and $FF) - R;
    DG := Integer((CW shr 8) and $FF) - G;
    DB := Integer(CW and $FF) - B;
    if DG > D then D := DG;
    if DB > D then D := DB;
    if D < 0 then D := 0 else if D > 255 then D := 255;
    A := 255 - D;
    if R > A then R := A;
    if G > A then G := A;
    if B > A then B := A;
    PB^ := Cardinal(A) shl 24 or Cardinal(R) shl 16 or Cardinal(G) shl 8 or Cardinal(B);
    Inc(PB);
    Inc(PW);
  end;
end;

procedure TW11Painter.Draw(DC: HDC; X, Y: Integer);
begin
  ReleaseGraphics;
  GdiFlush;
  BitBlt(DC, X, Y, FWidth, FHeight, FDC, 0, 0, SRCCOPY);
end;

initialization

finalization
  FreeAndNil(Measurer);
  FreeAndNil(SemiboldFaces);
end.
