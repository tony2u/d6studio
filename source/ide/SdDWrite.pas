{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDWrite;

{ Text drawn as Windows draws its title bars' text: DirectWrite's natural, grey-level smoothed glyphs,
  through a Direct2D render target bound to a GDI DC. GDI's own grey-level smoothing hints stems to
  whole pixels (bolder, boxier) and GDI+ blurs them (paler); measured against a title bar, only
  DirectWrite's rendering matches.

  d2d1.dll and dwrite.dll are loaded on first use (Windows 7, and Vista with its Platform Update,
  have them); without them DWriteText answers False and the caller draws with GDI. The interfaces
  declare the Windows SDK's methods in their order (the vtable) up to the last one called; the others
  keep their slot under a name beginning with an underscore and take no parameters - never call them. }

interface

uses
  Windows, Graphics;

{ S in Color on DC's bitmap, whose R it fills with Back first: left-aligned, centred in R's height, on
  one line cut with an ellipsis, in Font's face, style and pixel height. False: Direct2D or DirectWrite
  is missing or failed - nothing drawn }
function DWriteText(DC: HDC; const R: TRect; const S: WideString; Font: TFont; Color, Back: TColor): Boolean;

implementation

const
  D2D1_FACTORY_TYPE_SINGLE_THREADED = 0;
  D2D1_RENDER_TARGET_TYPE_SOFTWARE = 1;
  D2D1_RENDER_TARGET_USAGE_NONE = 0;
  D2D1_FEATURE_LEVEL_DEFAULT = 0;
  DXGI_FORMAT_B8G8R8A8_UNORM = 87;
  D2D1_ALPHA_MODE_IGNORE = 3;
  D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE = 2;
  D2D1_DRAW_TEXT_OPTIONS_CLIP = 2;
  DWRITE_MEASURING_MODE_NATURAL = 0;
  DWRITE_FACTORY_TYPE_SHARED = 0;
  DWRITE_FONT_STYLE_NORMAL = 0;
  DWRITE_FONT_STYLE_ITALIC = 2;
  DWRITE_FONT_STRETCH_NORMAL = 5;
  DWRITE_TEXT_ALIGNMENT_LEADING = 0;
  DWRITE_PARAGRAPH_ALIGNMENT_CENTER = 2;
  DWRITE_WORD_WRAPPING_NO_WRAP = 1;
  DWRITE_TRIMMING_GRANULARITY_CHARACTER = 1;

  IID_ID2D1Factory: TGUID = '{06152247-6F50-465A-9245-118BFD3B6007}';
  IID_IDWriteFactory: TGUID = '{B859EE5A-D838-4B5B-A2E8-1ADC7D93DB48}';

type
  TD2D1ColorF = packed record
    R, G, B, A: Single;
  end;

  TD2D1RectF = packed record
    Left, Top, Right, Bottom: Single;
  end;

  TD2D1PixelFormat = packed record
    Format: Cardinal;
    AlphaMode: Cardinal;
  end;

  TD2D1RenderTargetProperties = packed record
    TargetType: Cardinal;
    PixelFormat: TD2D1PixelFormat;
    DpiX, DpiY: Single;
    Usage: Cardinal;
    MinLevel: Cardinal;
  end;

  TDWriteTrimming = packed record
    Granularity: Cardinal;
    Delimiter: Cardinal;
    DelimiterCount: Cardinal;
  end;

  ID2D1Factory = interface;
  IDWriteTextFormat = interface;
  { the ellipsis sign of a trimming: only passed on }
  IDWriteInlineObject = IUnknown;

  ID2D1Resource = interface(IUnknown)
    ['{2CD90691-12E2-11DC-9FED-001143A055F9}']
    procedure _GetFactory; stdcall;
  end;

  ID2D1Brush = interface(ID2D1Resource)
    ['{2CD906A8-12E2-11DC-9FED-001143A055F9}']
  end;

  ID2D1SolidColorBrush = interface(ID2D1Brush)
    ['{2CD906A9-12E2-11DC-9FED-001143A055F9}']
  end;

  ID2D1RenderTarget = interface(ID2D1Resource)
    ['{2CD90694-12E2-11DC-9FED-001143A055F9}']
    procedure _CreateBitmap; stdcall;
    procedure _CreateBitmapFromWicBitmap; stdcall;
    procedure _CreateSharedBitmap; stdcall;
    procedure _CreateBitmapBrush; stdcall;
    function CreateSolidColorBrush(const Color: TD2D1ColorF; BrushProperties: Pointer;
      out Brush: ID2D1SolidColorBrush): HResult; stdcall;
    procedure _CreateGradientStopCollection; stdcall;
    procedure _CreateLinearGradientBrush; stdcall;
    procedure _CreateRadialGradientBrush; stdcall;
    procedure _CreateCompatibleRenderTarget; stdcall;
    procedure _CreateLayer; stdcall;
    procedure _CreateMesh; stdcall;
    procedure _DrawLine; stdcall;
    procedure _DrawRectangle; stdcall;
    procedure _FillRectangle; stdcall;
    procedure _DrawRoundedRectangle; stdcall;
    procedure _FillRoundedRectangle; stdcall;
    procedure _DrawEllipse; stdcall;
    procedure _FillEllipse; stdcall;
    procedure _DrawGeometry; stdcall;
    procedure _FillGeometry; stdcall;
    procedure _FillMesh; stdcall;
    procedure _FillOpacityMask; stdcall;
    procedure _DrawBitmap; stdcall;
    procedure DrawText(Text: PWideChar; Length: Cardinal; const Format: IDWriteTextFormat;
      const LayoutRect: TD2D1RectF; const Brush: ID2D1Brush; Options, MeasuringMode: Cardinal); stdcall;
    procedure _DrawTextLayout; stdcall;
    procedure _DrawGlyphRun; stdcall;
    procedure _SetTransform; stdcall;
    procedure _GetTransform; stdcall;
    procedure _SetAntialiasMode; stdcall;
    procedure _GetAntialiasMode; stdcall;
    procedure SetTextAntialiasMode(Mode: Cardinal); stdcall;
    procedure _GetTextAntialiasMode; stdcall;
    procedure _SetTextRenderingParams; stdcall;
    procedure _GetTextRenderingParams; stdcall;
    procedure _SetTags; stdcall;
    procedure _GetTags; stdcall;
    procedure _PushLayer; stdcall;
    procedure _PopLayer; stdcall;
    procedure _Flush; stdcall;
    procedure _SaveDrawingState; stdcall;
    procedure _RestoreDrawingState; stdcall;
    procedure _PushAxisAlignedClip; stdcall;
    procedure _PopAxisAlignedClip; stdcall;
    procedure Clear(const Color: TD2D1ColorF); stdcall;
    procedure BeginDraw; stdcall;
    function EndDraw(Tag1, Tag2: Pointer): HResult; stdcall;
  end;

  ID2D1DCRenderTarget = interface(ID2D1RenderTarget)
    ['{1C51BC64-DE61-46FD-9899-63A5D8F03950}']
    procedure _GetPixelFormat; stdcall;
    procedure _SetDpi; stdcall;
    procedure _GetDpi; stdcall;
    procedure _GetSize; stdcall;
    procedure _GetPixelSize; stdcall;
    procedure _GetMaximumBitmapSize; stdcall;
    procedure _IsSupported; stdcall;
    function BindDC(DC: HDC; const SubRect: TRect): HResult; stdcall;
  end;

  ID2D1Factory = interface(IUnknown)
    ['{06152247-6F50-465A-9245-118BFD3B6007}']
    procedure _ReloadSystemMetrics; stdcall;
    procedure _GetDesktopDpi; stdcall;
    procedure _CreateRectangleGeometry; stdcall;
    procedure _CreateRoundedRectangleGeometry; stdcall;
    procedure _CreateEllipseGeometry; stdcall;
    procedure _CreateGeometryGroup; stdcall;
    procedure _CreateTransformedGeometry; stdcall;
    procedure _CreatePathGeometry; stdcall;
    procedure _CreateStrokeStyle; stdcall;
    procedure _CreateDrawingStateBlock; stdcall;
    procedure _CreateWicBitmapRenderTarget; stdcall;
    procedure _CreateHwndRenderTarget; stdcall;
    procedure _CreateDxgiSurfaceRenderTarget; stdcall;
    function CreateDCRenderTarget(const Properties: TD2D1RenderTargetProperties;
      out Target: ID2D1DCRenderTarget): HResult; stdcall;
  end;

  IDWriteTextFormat = interface(IUnknown)
    ['{9C906818-31D7-4FD3-A151-7C5E225DB55A}']
    function SetTextAlignment(Alignment: Cardinal): HResult; stdcall;
    function SetParagraphAlignment(Alignment: Cardinal): HResult; stdcall;
    function SetWordWrapping(Wrapping: Cardinal): HResult; stdcall;
    procedure _SetReadingDirection; stdcall;
    procedure _SetFlowDirection; stdcall;
    procedure _SetIncrementalTabStop; stdcall;
    function SetTrimming(const Trimming: TDWriteTrimming; const Sign: IDWriteInlineObject): HResult; stdcall;
  end;

  IDWriteFactory = interface(IUnknown)
    ['{B859EE5A-D838-4B5B-A2E8-1ADC7D93DB48}']
    procedure _GetSystemFontCollection; stdcall;
    procedure _CreateCustomFontCollection; stdcall;
    procedure _RegisterFontCollectionLoader; stdcall;
    procedure _UnregisterFontCollectionLoader; stdcall;
    procedure _CreateFontFileReference; stdcall;
    procedure _CreateCustomFontFileReference; stdcall;
    procedure _CreateFontFace; stdcall;
    procedure _CreateRenderingParams; stdcall;
    procedure _CreateMonitorRenderingParams; stdcall;
    procedure _CreateCustomRenderingParams; stdcall;
    procedure _RegisterFontFileLoader; stdcall;
    procedure _UnregisterFontFileLoader; stdcall;
    function CreateTextFormat(FamilyName: PWideChar; Collection: Pointer; Weight, Style, Stretch: Cardinal;
      Size: Single; LocaleName: PWideChar; out Format: IDWriteTextFormat): HResult; stdcall;
    procedure _CreateTypography; stdcall;
    procedure _GetGdiInterop; stdcall;
    procedure _CreateTextLayout; stdcall;
    procedure _CreateGdiCompatibleTextLayout; stdcall;
    function CreateEllipsisTrimmingSign(const Format: IDWriteTextFormat;
      out Sign: IDWriteInlineObject): HResult; stdcall;
  end;

  TD2D1CreateFactory = function(FactoryType: Cardinal; const IID: TGUID; Options: Pointer;
    out Factory): HResult; stdcall;
  TDWriteCreateFactory = function(FactoryType: Cardinal; const IID: TGUID; out Factory): HResult; stdcall;

var
  Tried: Boolean;
  D2DFactory: ID2D1Factory;
  DWFactory: IDWriteFactory;
  Target: ID2D1DCRenderTarget;

{ the factories and the render target, made once; False when Windows lacks them }
function Ready: Boolean;
var
  D2DLib, DWLib: HMODULE;
  CreateD2D: TD2D1CreateFactory;
  CreateDW: TDWriteCreateFactory;
  Props: TD2D1RenderTargetProperties;
begin
  if not Tried then
  begin
    Tried := True;
    D2DLib := LoadLibrary('d2d1.dll');
    DWLib := LoadLibrary('dwrite.dll');
    if (D2DLib <> 0) and (DWLib <> 0) then
    begin
      @CreateD2D := GetProcAddress(D2DLib, 'D2D1CreateFactory');
      @CreateDW := GetProcAddress(DWLib, 'DWriteCreateFactory');
      if Assigned(CreateD2D) and Assigned(CreateDW) and
        Succeeded(CreateD2D(D2D1_FACTORY_TYPE_SINGLE_THREADED, IID_ID2D1Factory, nil, D2DFactory)) and
        Succeeded(CreateDW(DWRITE_FACTORY_TYPE_SHARED, IID_IDWriteFactory, DWFactory)) then
      begin
        { pixels as device-independent pixels (96 DPI); the bitmap's own colours, its alpha left alone }
        FillChar(Props, SizeOf(Props), 0);
        Props.TargetType := D2D1_RENDER_TARGET_TYPE_SOFTWARE;
        Props.PixelFormat.Format := DXGI_FORMAT_B8G8R8A8_UNORM;
        Props.PixelFormat.AlphaMode := D2D1_ALPHA_MODE_IGNORE;
        Props.DpiX := 96;
        Props.DpiY := 96;
        Props.Usage := D2D1_RENDER_TARGET_USAGE_NONE;
        Props.MinLevel := D2D1_FEATURE_LEVEL_DEFAULT;
        if Failed(D2DFactory.CreateDCRenderTarget(Props, Target)) then Target := nil;
      end;
    end;
  end;
  Result := (Target <> nil) and (DWFactory <> nil);
end;

function ColorF(Color: TColor): TD2D1ColorF;
var
  C: COLORREF;
begin
  C := ColorToRGB(Color);
  Result.R := (C and $FF) / 255;
  Result.G := ((C shr 8) and $FF) / 255;
  Result.B := ((C shr 16) and $FF) / 255;
  Result.A := 1;
end;

function DWriteText(DC: HDC; const R: TRect; const S: WideString; Font: TFont; Color, Back: TColor): Boolean;
var
  Format: IDWriteTextFormat;
  Sign: IDWriteInlineObject;
  Trimming: TDWriteTrimming;
  Brush: ID2D1SolidColorBrush;
  Weight, Style: Cardinal;
  Layout: TD2D1RectF;
begin
  Result := False;
  if not Ready or (R.Right <= R.Left) or (R.Bottom <= R.Top) then Exit;
  if fsBold in Font.Style then Weight := 700 else Weight := 400;
  if fsItalic in Font.Style then Style := DWRITE_FONT_STYLE_ITALIC else Style := DWRITE_FONT_STYLE_NORMAL;
  { Font.Height: the em's height in pixels (negative), as DirectWrite's size }
  if Failed(DWFactory.CreateTextFormat(PWideChar(WideString(Font.Name)), nil, Weight, Style,
    DWRITE_FONT_STRETCH_NORMAL, Abs(Font.Height), '', Format)) then Exit;
  Format.SetTextAlignment(DWRITE_TEXT_ALIGNMENT_LEADING);
  Format.SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_CENTER);
  Format.SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP);
  if Succeeded(DWFactory.CreateEllipsisTrimmingSign(Format, Sign)) then
  begin
    FillChar(Trimming, SizeOf(Trimming), 0);
    Trimming.Granularity := DWRITE_TRIMMING_GRANULARITY_CHARACTER;
    Format.SetTrimming(Trimming, Sign);
  end;
  if Failed(Target.BindDC(DC, R)) then Exit;
  Target.BeginDraw;
  try
    Target.SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
    Target.Clear(ColorF(Back));
    if Succeeded(Target.CreateSolidColorBrush(ColorF(Color), nil, Brush)) then
    begin
      Layout.Left := 0;
      Layout.Top := 0;
      Layout.Right := R.Right - R.Left;
      Layout.Bottom := R.Bottom - R.Top;
      Target.DrawText(PWideChar(S), Length(S), Format, Layout, Brush, D2D1_DRAW_TEXT_OPTIONS_CLIP,
        DWRITE_MEASURING_MODE_NATURAL);
    end;
  finally
    Result := Succeeded(Target.EndDraw(nil, nil)) and (Brush <> nil);
  end;
end;

end.
