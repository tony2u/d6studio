{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Gdip;

{ The part of GDI+'s flat API (gdiplus.dll) the Windows 11 controls draw with:
  graphics on a 32-bit premultiplied bitmap, solid brushes and pens, paths, and
  text. gdiplus.dll is loaded and started on first use (GdipReady), never from a
  unit's initialization, and shut down at finalization. }

interface

uses Windows;

type
  TGpStatus = Integer;
  TGpGraphics = Pointer;
  TGpBitmap = Pointer;
  TGpBrush = Pointer;
  TGpPen = Pointer;
  TGpPath = Pointer;
  TGpFont = Pointer;
  TGpStringFormat = Pointer;
  TArgb = Cardinal;

  TGpRectF = packed record
    X, Y, Width, Height: Single;
  end;

const
  GpOk = 0;
  PixelFormat32bppPARGB = $000E200B;
  PixelFormat32bppRGB = $00022009;
  WrapModeClamp = 4;
  SmoothingModeAntiAlias = 4;
  PixelOffsetModeHalf = 4;
  TextRenderingHintAntiAliasGridFit = 3;
  TextRenderingHintAntiAlias = 4;
  UnitPixel = 2;
  FillModeAlternate = 0;
  LineCapFlat = 0;
  LineCapRound = 2;
  StringAlignmentNear = 0;
  StringAlignmentCenter = 1;
  StringAlignmentFar = 2;
  StringTrimmingNone = 0;
  StringTrimmingEllipsisCharacter = 3;
  StringFormatFlagsNoWrap = $00001000;
  StringFormatFlagsNoClip = $00004000;
  StringFormatFlagsMeasureTrailingSpaces = $00000800;
  MatrixOrderAppend = 1;
  CombineModeReplace = 0;
  CombineModeIntersect = 1;

var
  GdipCreateBitmapFromScan0: function(Width, Height, Stride, Format: Integer; Scan0: Pointer;
    out Bitmap: TGpBitmap): TGpStatus; stdcall;
  GdipGetImageGraphicsContext: function(Image: TGpBitmap; out Graphics: TGpGraphics): TGpStatus; stdcall;
  GdipDisposeImage: function(Image: TGpBitmap): TGpStatus; stdcall;
  GdipDeleteGraphics: function(Graphics: TGpGraphics): TGpStatus; stdcall;
  GdipSetSmoothingMode: function(Graphics: TGpGraphics; Mode: Integer): TGpStatus; stdcall;
  GdipSetPixelOffsetMode: function(Graphics: TGpGraphics; Mode: Integer): TGpStatus; stdcall;
  GdipSetTextRenderingHint: function(Graphics: TGpGraphics; Mode: Integer): TGpStatus; stdcall;
  GdipGraphicsClear: function(Graphics: TGpGraphics; Color: TArgb): TGpStatus; stdcall;
  GdipTranslateWorldTransform: function(Graphics: TGpGraphics; DX, DY: Single; Order: Integer): TGpStatus; stdcall;
  GdipResetWorldTransform: function(Graphics: TGpGraphics): TGpStatus; stdcall;
  GdipSetClipRect: function(Graphics: TGpGraphics; X, Y, Width, Height: Single; Mode: Integer): TGpStatus; stdcall;
  GdipSetClipPath: function(Graphics: TGpGraphics; Path: TGpPath; Mode: Integer): TGpStatus; stdcall;
  GdipResetClip: function(Graphics: TGpGraphics): TGpStatus; stdcall;
  GdipSaveGraphics: function(Graphics: TGpGraphics; out State: Cardinal): TGpStatus; stdcall;
  GdipRestoreGraphics: function(Graphics: TGpGraphics; State: Cardinal): TGpStatus; stdcall;
  GdipCreateSolidFill: function(Color: TArgb; out Brush: TGpBrush): TGpStatus; stdcall;
  GdipDeleteBrush: function(Brush: TGpBrush): TGpStatus; stdcall;
  GdipCreatePen1: function(Color: TArgb; Width: Single; AUnit: Integer; out Pen: TGpPen): TGpStatus; stdcall;
  GdipDeletePen: function(Pen: TGpPen): TGpStatus; stdcall;
  GdipSetPenStartCap: function(Pen: TGpPen; Cap: Integer): TGpStatus; stdcall;
  GdipSetPenEndCap: function(Pen: TGpPen; Cap: Integer): TGpStatus; stdcall;
  GdipSetPenDashArray: function(Pen: TGpPen; Dash: PSingle; Count: Integer): TGpStatus; stdcall;
  GdipCreatePath: function(FillMode: Integer; out Path: TGpPath): TGpStatus; stdcall;
  GdipDeletePath: function(Path: TGpPath): TGpStatus; stdcall;
  GdipAddPathArc: function(Path: TGpPath; X, Y, Width, Height, StartAngle, SweepAngle: Single): TGpStatus; stdcall;
  GdipAddPathLine: function(Path: TGpPath; X1, Y1, X2, Y2: Single): TGpStatus; stdcall;
  GdipClosePathFigure: function(Path: TGpPath): TGpStatus; stdcall;
  GdipFillPath: function(Graphics: TGpGraphics; Brush: TGpBrush; Path: TGpPath): TGpStatus; stdcall;
  GdipDrawPath: function(Graphics: TGpGraphics; Pen: TGpPen; Path: TGpPath): TGpStatus; stdcall;
  GdipFillPolygon: function(Graphics: TGpGraphics; Brush: TGpBrush; Points: Pointer; Count, FillMode: Integer): TGpStatus; stdcall;
  GdipFillRectangle: function(Graphics: TGpGraphics; Brush: TGpBrush; X, Y, Width, Height: Single): TGpStatus; stdcall;
  GdipFillEllipse: function(Graphics: TGpGraphics; Brush: TGpBrush; X, Y, Width, Height: Single): TGpStatus; stdcall;
  GdipDrawEllipse: function(Graphics: TGpGraphics; Pen: TGpPen; X, Y, Width, Height: Single): TGpStatus; stdcall;
  GdipDrawArc: function(Graphics: TGpGraphics; Pen: TGpPen; X, Y, Width, Height, StartAngle,
    SweepAngle: Single): TGpStatus; stdcall;
  GdipDrawLine: function(Graphics: TGpGraphics; Pen: TGpPen; X1, Y1, X2, Y2: Single): TGpStatus; stdcall;
  GdipDrawLines: function(Graphics: TGpGraphics; Pen: TGpPen; Points: Pointer; Count: Integer): TGpStatus; stdcall;
  GdipCreateFontFromLogfontA: function(DC: HDC; LogFont: PLogFontA; out Font: TGpFont): TGpStatus; stdcall;
  GdipCreateFontFromLogfontW: function(DC: HDC; LogFont: PLogFontW; out Font: TGpFont): TGpStatus; stdcall;
  GdipDeleteFont: function(Font: TGpFont): TGpStatus; stdcall;
  GdipStringFormatGetGenericTypographic: function(out Format: TGpStringFormat): TGpStatus; stdcall;
  GdipCloneStringFormat: function(Format: TGpStringFormat; out Clone: TGpStringFormat): TGpStatus; stdcall;
  GdipDeleteStringFormat: function(Format: TGpStringFormat): TGpStatus; stdcall;
  GdipSetStringFormatAlign: function(Format: TGpStringFormat; Align: Integer): TGpStatus; stdcall;
  GdipSetStringFormatLineAlign: function(Format: TGpStringFormat; Align: Integer): TGpStatus; stdcall;
  GdipSetStringFormatTrimming: function(Format: TGpStringFormat; Trimming: Integer): TGpStatus; stdcall;
  GdipSetStringFormatFlags: function(Format: TGpStringFormat; Flags: Integer): TGpStatus; stdcall;
  GdipCreateTexture: function(Image: TGpBitmap; WrapMode: Integer; out Texture: TGpBrush): TGpStatus; stdcall;
  GdipScaleTextureTransform: function(Brush: TGpBrush; SX, SY: Single; Order: Integer): TGpStatus; stdcall;
  GdipTranslateTextureTransform: function(Brush: TGpBrush; DX, DY: Single; Order: Integer): TGpStatus; stdcall;
  GdipDrawString: function(Graphics: TGpGraphics; Str: PWideChar; Length: Integer; Font: TGpFont;
    const LayoutRect: TGpRectF; Format: TGpStringFormat; Brush: TGpBrush): TGpStatus; stdcall;
  GdipMeasureString: function(Graphics: TGpGraphics; Str: PWideChar; Length: Integer; Font: TGpFont;
    const LayoutRect: TGpRectF; Format: TGpStringFormat; var BoundingBox: TGpRectF;
    CodepointsFitted, LinesFilled: PInteger): TGpStatus; stdcall;

{ True when gdiplus.dll is loaded, every function above bound, and GDI+ started. }
function GdipReady: Boolean;

implementation

type
  TGdiplusStartupInput = record
    GdiplusVersion: Cardinal;
    DebugEventCallback: Pointer;
    SuppressBackgroundThread: BOOL;
    SuppressExternalCodecs: BOOL;
  end;

var
  GdipLib: HMODULE = 0;
  GdipToken: ULONG = 0;
  GdipState: Integer = 0;   { 0 not tried, 1 ready, -1 failed }
  GdiplusStartup: function(out Token: ULONG; const Input: TGdiplusStartupInput;
    Output: Pointer): TGpStatus; stdcall;
  GdiplusShutdown: procedure(Token: ULONG); stdcall;

function Bind(var Proc; const Name: string): Boolean;
begin
  Pointer(Proc) := GetProcAddress(GdipLib, PChar(Name));
  Result := Pointer(Proc) <> nil;
end;

function BindAll: Boolean;
begin
  Result :=
    Bind(GdiplusStartup, 'GdiplusStartup') and Bind(GdiplusShutdown, 'GdiplusShutdown') and
    Bind(GdipCreateBitmapFromScan0, 'GdipCreateBitmapFromScan0') and
    Bind(GdipGetImageGraphicsContext, 'GdipGetImageGraphicsContext') and
    Bind(GdipDisposeImage, 'GdipDisposeImage') and Bind(GdipDeleteGraphics, 'GdipDeleteGraphics') and
    Bind(GdipSetSmoothingMode, 'GdipSetSmoothingMode') and
    Bind(GdipSetPixelOffsetMode, 'GdipSetPixelOffsetMode') and
    Bind(GdipSetTextRenderingHint, 'GdipSetTextRenderingHint') and
    Bind(GdipGraphicsClear, 'GdipGraphicsClear') and
    Bind(GdipTranslateWorldTransform, 'GdipTranslateWorldTransform') and
    Bind(GdipResetWorldTransform, 'GdipResetWorldTransform') and
    Bind(GdipSetClipRect, 'GdipSetClipRect') and Bind(GdipSetClipPath, 'GdipSetClipPath') and
    Bind(GdipResetClip, 'GdipResetClip') and
    Bind(GdipSaveGraphics, 'GdipSaveGraphics') and Bind(GdipRestoreGraphics, 'GdipRestoreGraphics') and
    Bind(GdipCreateSolidFill, 'GdipCreateSolidFill') and Bind(GdipDeleteBrush, 'GdipDeleteBrush') and
    Bind(GdipCreatePen1, 'GdipCreatePen1') and Bind(GdipDeletePen, 'GdipDeletePen') and
    Bind(GdipSetPenStartCap, 'GdipSetPenStartCap') and Bind(GdipSetPenEndCap, 'GdipSetPenEndCap') and
    Bind(GdipSetPenDashArray, 'GdipSetPenDashArray') and
    Bind(GdipCreatePath, 'GdipCreatePath') and Bind(GdipDeletePath, 'GdipDeletePath') and
    Bind(GdipAddPathArc, 'GdipAddPathArc') and Bind(GdipAddPathLine, 'GdipAddPathLine') and
    Bind(GdipClosePathFigure, 'GdipClosePathFigure') and
    Bind(GdipFillPath, 'GdipFillPath') and Bind(GdipDrawPath, 'GdipDrawPath') and
    Bind(GdipFillPolygon, 'GdipFillPolygon') and
    Bind(GdipFillRectangle, 'GdipFillRectangle') and
    Bind(GdipFillEllipse, 'GdipFillEllipse') and Bind(GdipDrawEllipse, 'GdipDrawEllipse') and
    Bind(GdipDrawArc, 'GdipDrawArc') and Bind(GdipDrawLine, 'GdipDrawLine') and
    Bind(GdipDrawLines, 'GdipDrawLines') and
    Bind(GdipCreateFontFromLogfontA, 'GdipCreateFontFromLogfontA') and
    Bind(GdipCreateFontFromLogfontW, 'GdipCreateFontFromLogfontW') and
    Bind(GdipDeleteFont, 'GdipDeleteFont') and
    Bind(GdipStringFormatGetGenericTypographic, 'GdipStringFormatGetGenericTypographic') and
    Bind(GdipCloneStringFormat, 'GdipCloneStringFormat') and
    Bind(GdipDeleteStringFormat, 'GdipDeleteStringFormat') and
    Bind(GdipSetStringFormatAlign, 'GdipSetStringFormatAlign') and
    Bind(GdipSetStringFormatLineAlign, 'GdipSetStringFormatLineAlign') and
    Bind(GdipSetStringFormatTrimming, 'GdipSetStringFormatTrimming') and
    Bind(GdipSetStringFormatFlags, 'GdipSetStringFormatFlags') and
    Bind(GdipCreateTexture, 'GdipCreateTexture') and
    Bind(GdipScaleTextureTransform, 'GdipScaleTextureTransform') and
    Bind(GdipTranslateTextureTransform, 'GdipTranslateTextureTransform') and
    Bind(GdipDrawString, 'GdipDrawString') and Bind(GdipMeasureString, 'GdipMeasureString');
end;

function GdipReady: Boolean;
var
  Input: TGdiplusStartupInput;
begin
  if GdipState = 0 then
  begin
    GdipState := -1;
    GdipLib := LoadLibrary('gdiplus.dll');
    if (GdipLib <> 0) and BindAll then
    begin
      FillChar(Input, SizeOf(Input), 0);
      Input.GdiplusVersion := 1;
      if GdiplusStartup(GdipToken, Input, nil) = GpOk then
        GdipState := 1;
    end;
  end;
  Result := GdipState = 1;
end;

initialization

finalization
  if GdipState = 1 then
    GdiplusShutdown(GdipToken);
  if GdipLib <> 0 then
    FreeLibrary(GdipLib);
  { a painter made later (a form freed after the units' finalization) draws nothing }
  GdipLib := 0;
  GdipState := -1;
end.
