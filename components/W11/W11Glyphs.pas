{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Glyphs;

{ TW11GlyphImageList: an image list of Segoe Fluent Icons glyphs, for the
  standard VCL controls that take a TImageList (TMainMenu, TPopupMenu,
  TToolBar, TListView, TTreeView, TActionList ...).

  Glyphs holds an icon a line - a name of W11IconNames ('Save', 'Copy') or a
  hexadecimal code ('E74E') -, its line number the image's index. The images are
  drawn in the theme's colours (GlyphColor) and drawn again when the theme
  changes, at Size pixels at 96 DPI and at every scale a monitor may have (125
  to 300 %) through the modernized image list's resolutions
  (ImgList.AddImageListResolution): a form that moves to another DPI shows them
  crisp, never resampled. A form file holds the glyphs' names, not their images
  (DefineProperties).

  Descendants: GlyphArgb for another colour, DrawStrip for another look of the
  glyphs (a badge, a second colour). }

interface

uses Windows, Messages, Classes, Graphics, Controls, ImgList, W11Paint, W11Theme, W11Visuals;

type
  TW11GlyphColor = (gcText, gcSecondary, gcAccent, gcCustom);

  TW11GlyphImageList = class(TCustomImageList)
  private
    FGlyphs: TStrings;
    FSize: Integer;
    FGlyphColor: TW11GlyphColor;
    FCustomColor: TColor;
    procedure GlyphsChanged(Sender: TObject);
    procedure SetGlyphs(Value: TStrings);
    procedure SetSize(Value: Integer);
    procedure SetGlyphColor(Value: TW11GlyphColor);
    procedure SetCustomColor(Value: TColor);
    procedure CMW11ThemeChanged(var Msg: TMessage); message CM_W11THEMECHANGED;
  private
    procedure SkipBitmap(Stream: TStream);
  protected
    { A form keeps no images of the list: Loaded draws them from Glyphs. The image list's Bitmap,
      which a form saved before holds, is read and dropped. }
    procedure DefineProperties(Filer: TFiler); override;
    procedure Loaded; override;
    { The glyphs' colour: the theme's text, secondary text or accent, else CustomColor. }
    function GlyphArgb: TW11Color; virtual;
    { The code of glyph Index (0: none, an empty image). }
    function GlyphCode(Index: Integer): Integer;
    { Draws every glyph, Px pixels square, side by side into P (Px * count wide). }
    procedure DrawStrip(P: TW11Painter; Px: Integer); virtual;
    { The DPI of the form the list belongs to (its owner), 96 without one. }
    function CurrentDpi: Integer;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Draws the images again: after a change of the glyphs, the size, the colour or the theme. }
    procedure Rebuild;
  published
    property Glyphs: TStrings read FGlyphs write SetGlyphs;
    { The images' side in pixels at 96 DPI. }
    property Size: Integer read FSize write SetSize default 16;
    property GlyphColor: TW11GlyphColor read FGlyphColor write SetGlyphColor default gcText;
    { The colour of gcCustom. }
    property CustomColor: TColor read FCustomColor write SetCustomColor default clBlack;
    property OnChange;
  end;

implementation

uses SysUtils, Forms;

const
  { the scales a monitor may have: the list gets its glyphs drawn at each }
  Scales: array[0..7] of Integer = (100, 125, 150, 175, 200, 225, 250, 300);

constructor TW11GlyphImageList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FGlyphs := TStringList.Create;
  TStringList(FGlyphs).OnChange := GlyphsChanged;
  FSize := 16;
  FCustomColor := clBlack;
  Masked := False;
  Width := FSize;
  Height := FSize;
  W11ThemeManager.AddClient(Self);
end;

destructor TW11GlyphImageList.Destroy;
begin
  { the forms are freed after the units' finalization: the theme manager may be gone }
  if W11ThemeManager <> nil then
    W11ThemeManager.RemoveClient(Self);
  TStringList(FGlyphs).OnChange := nil;
  FGlyphs.Free;
  inherited Destroy;
end;

type
  TFilerProc = procedure(Filer: TFiler) of object;
  { TComponent's protected DefineProperties, reachable from this unit }
  TComponentAccess = class(TComponent);

procedure TW11GlyphImageList.DefineProperties(Filer: TFiler);
var
  M: TMethod;
begin
  { TComponent's properties (the list's place on the form in the designer), not TCustomImageList's
    Bitmap: the images would be written into the form at every save, never to be used, and differ
    with the engine that drew them }
  M.Code := @TComponentAccess.DefineProperties;
  M.Data := Self;
  TFilerProc(M)(Filer);
  Filer.DefineBinaryProperty('Bitmap', SkipBitmap, nil, False);
end;

procedure TW11GlyphImageList.SkipBitmap(Stream: TStream);
begin
  { the reader has taken the data from the form: nothing of it is kept }
end;

procedure TW11GlyphImageList.Loaded;
begin
  inherited Loaded;
  Rebuild;
end;

procedure TW11GlyphImageList.GlyphsChanged(Sender: TObject);
begin
  Rebuild;
end;

procedure TW11GlyphImageList.SetGlyphs(Value: TStrings);
begin
  FGlyphs.Assign(Value);
end;

procedure TW11GlyphImageList.SetSize(Value: Integer);
begin
  if Value < 8 then Value := 8;
  FSize := Value;
  Rebuild;
end;

procedure TW11GlyphImageList.SetGlyphColor(Value: TW11GlyphColor);
begin
  FGlyphColor := Value;
  Rebuild;
end;

procedure TW11GlyphImageList.SetCustomColor(Value: TColor);
begin
  FCustomColor := Value;
  Rebuild;
end;

procedure TW11GlyphImageList.CMW11ThemeChanged(var Msg: TMessage);
begin
  Rebuild;
end;

function TW11GlyphImageList.GlyphArgb: TW11Color;
var
  Pal: PW11Palette;
begin
  Pal := W11ThemeManager.Palette;
  case FGlyphColor of
    gcSecondary: Result := Pal.TextSecondary;
    gcAccent: Result := Pal.Accent;
    gcCustom: Result := ColorToArgb(FCustomColor);
  else
    Result := Pal.TextPrimary;
  end;
end;

function TW11GlyphImageList.GlyphCode(Index: Integer): Integer;
begin
  Result := W11IconByName(Trim(FGlyphs[Index]));
  if Result < 0 then Result := 0;
end;

procedure TW11GlyphImageList.DrawStrip(P: TW11Painter; Px: Integer);
var
  I: Integer;
  Color: TW11Color;
begin
  Color := GlyphArgb;
  for I := 0 to FGlyphs.Count - 1 do
    P.Glyph(GlyphCode(I), Rect(I * Px, 0, (I + 1) * Px, Px), Px, Color);
end;

function TW11GlyphImageList.CurrentDpi: Integer;
begin
  if Owner is TControl then
    Result := GetControlDpi(TControl(Owner))
  else
    Result := Screen.PixelsPerInch;
  if Result <= 0 then Result := 96;
end;

{ The painter's pixels (premultiplied, top row first) as a 32-bit bitmap. }
function PainterBitmap(P: TW11Painter): TBitmap;
var
  Y: Integer;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.Width := P.Width;
  Result.Height := P.Height;
  for Y := 0 to P.Height - 1 do
    Move(Pointer(Cardinal(P.Bits) + Cardinal(Y * P.Width * 4))^, Result.ScanLine[Y]^, P.Width * 4);
end;

procedure TW11GlyphImageList.Rebuild;
var
  I, J, N, Px: Integer;
  P: TW11Painter;
  Strip, Cell: TBitmap;
begin
  if csLoading in ComponentState then Exit;
  N := FGlyphs.Count;
  { no resolution, no image: the size set again gives the list back to the code }
  ClearImageListResolutions(Self);
  Clear;
  Width := FSize;
  Height := FSize;
  if N = 0 then Exit;
  { the design images at Size, then the glyphs drawn at every scale as resolutions }
  for J := 0 to High(Scales) do
  begin
    Px := MulDiv(FSize, Scales[J], 100);
    P := TW11Painter.Create(Px * N, Px);
    try
      DrawStrip(P, Px);
      Strip := PainterBitmap(P);
    finally
      P.Free;
    end;
    try
      if J = 0 then
        for I := 0 to N - 1 do
        begin
          Cell := TBitmap.Create;
          try
            Cell.PixelFormat := pf32bit;
            Cell.Width := Px;
            Cell.Height := Px;
            Cell.Canvas.CopyRect(Rect(0, 0, Px, Px), Strip.Canvas, Rect(I * Px, 0, (I + 1) * Px, Px));
            Add(Cell, nil);
          finally
            Cell.Free;
          end;
        end;
      AddImageListResolution(Self, Strip);
    finally
      Strip.Free;
    end;
  end;
  { a form already at another DPI takes the set of its size at once }
  if CurrentDpi <> 96 then
    ScaleImageListForDpi(Self, CurrentDpi, 96);
end;

end.
