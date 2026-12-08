{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Media;

{ Pictures and shadows: TW11Image and TW11ShadowPanel.

  Class tree, and what to override in a descendant:

    TW11Image          a picture (any TGraphic of a TPicture) in a stretch
                       mode, aligned, with rounded corners; drawn through the
                       painter's FillGraphic. Override ImageRect for another
                       placement.
    TW11Card (W11Containers)
    +- TW11ShadowPanel a card that casts a soft shadow inside its own bounds:
                       the card lies inset by the shadow's room (ContentInsets),
                       its children on the card. The blurred shadow is made
                       once per size and kept; override PaintShadow for another
                       shadow. }

interface

uses Windows, Messages, Classes, Graphics, Controls, W11Paint, W11Theme, W11Visuals, W11Controls,
  W11Containers;

type
  TW11ImageStretch = (isNone, isFill, isUniform, isUniformToFill);
  TW11ImageHAlign = (ihLeft, ihCenter, ihRight);
  TW11ImageVAlign = (ivTop, ivCenter, ivBottom);

  TW11Image = class(TW11Control)
  private
    FPicture: TPicture;
    FStretch: TW11ImageStretch;
    FRadius: Integer;
    FHorzAlign: TW11ImageHAlign;
    FVertAlign: TW11ImageVAlign;
    procedure SetPicture(Value: TPicture);
    procedure SetStretch(Value: TW11ImageStretch);
    procedure SetRadius(Value: Integer);
    procedure SetHorzAlign(Value: TW11ImageHAlign);
    procedure SetVertAlign(Value: TW11ImageVAlign);
    procedure PictureChanged(Sender: TObject);
  protected
    procedure PaintContent(P: TW11Painter); override;
    procedure ScaleMetrics(M, D: Integer); override;
    { Where the picture goes: the client area (fill, uniform to fill), the
      picture's own size or its largest uniform fit, aligned. }
    function ImageRect: TRect; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property HorzAlign: TW11ImageHAlign read FHorzAlign write SetHorzAlign default ihCenter;
    property Picture: TPicture read FPicture write SetPicture;
    { The corner radius in pixels (0: square). }
    property Radius: Integer read FRadius write SetRadius default 0;
    property Stretch: TW11ImageStretch read FStretch write SetStretch default isUniform;
    property VertAlign: TW11ImageVAlign read FVertAlign write SetVertAlign default ivCenter;
    property OnClick;
    property OnDblClick;
  end;

  TW11ShadowPanel = class(TW11Card)
  private
    FBlurRadius: Integer;
    FOffsetX: Integer;
    FOffsetY: Integer;
    FShadowColor: TColor;
    FShadowOpacity: Byte;
    FCache: array of Cardinal;
    FCacheKey: string;
    procedure SetInt(Index, Value: Integer);
    procedure SetShadowColor(Value: TColor);
    procedure SetShadowOpacity(Value: Byte);
  protected
    function ContentInsets: TRect; override;
    procedure ScaleMetrics(M, D: Integer); override;
    procedure ThemeChanged(ModeChanged: Boolean); override;
    procedure PaintSurface(P: TW11Painter); override;
    { The card's rectangle: the client area less the shadow's room. }
    function CardRect: TRect;
    { The room the shadow takes at each side. }
    function ShadowMargin: Integer;
    { The shadow's opacity: ShadowOpacity, else the theme's (stronger in dark). }
    function EffectiveOpacity: Byte; virtual;
    { Draws the shadow of the card at R. }
    procedure PaintShadow(P: TW11Painter; const R: TRect); virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    { The blur's reach in pixels (16 at 96 DPI). }
    property BlurRadius: Integer index 0 read FBlurRadius write SetInt default 16;
    property OffsetX: Integer index 1 read FOffsetX write SetInt default 0;
    property OffsetY: Integer index 2 read FOffsetY write SetInt default 4;
    property ShadowColor: TColor read FShadowColor write SetShadowColor default clBlack;
    { 0: the theme's (a light shadow in light mode, a deeper one in dark). }
    property ShadowOpacity: Byte read FShadowOpacity write SetShadowOpacity default 0;
    { An opaque card by default: a translucent one shows its shadow through it. }
    property Surface default sfSolid;
  end;

implementation

uses SysUtils, W11Compat;

{ ---- helpers that work on a painter's pixels ---- }


{ ---- TW11Image ---- }

constructor TW11Image.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FPicture := TPicture.Create;
  FPicture.OnChange := PictureChanged;
  FStretch := isUniform;
  FHorzAlign := ihCenter;
  FVertAlign := ivCenter;
  TabStop := False;
  Width := 160;
  Height := 120;
end;

destructor TW11Image.Destroy;
begin
  FPicture.Free;
  inherited Destroy;
end;

procedure TW11Image.SetPicture(Value: TPicture);
begin
  FPicture.Assign(Value);
end;

procedure TW11Image.PictureChanged(Sender: TObject);
begin
  Invalidate;
end;

procedure TW11Image.SetStretch(Value: TW11ImageStretch);
begin
  FStretch := Value;
  Invalidate;
end;

procedure TW11Image.SetRadius(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FRadius := Value;
  Invalidate;
end;

procedure TW11Image.SetHorzAlign(Value: TW11ImageHAlign);
begin
  FHorzAlign := Value;
  Invalidate;
end;

procedure TW11Image.SetVertAlign(Value: TW11ImageVAlign);
begin
  FVertAlign := Value;
  Invalidate;
end;

procedure TW11Image.ScaleMetrics(M, D: Integer);
begin
  inherited ScaleMetrics(M, D);
  FRadius := ScaleDpiValue(FRadius, M, D);
end;

function TW11Image.ImageRect: TRect;
var
  G: TGraphic;
  W, H, X, Y: Integer;
  S: Double;
begin
  Result := ClientRect;
  G := FPicture.Graphic;
  if (G = nil) or G.Empty or (FStretch in [isFill, isUniformToFill]) then Exit;
  W := G.Width;
  H := G.Height;
  if (W <= 0) or (H <= 0) then Exit;
  if FStretch = isUniform then
  begin
    S := ClientWidth / W;
    if ClientHeight / H < S then S := ClientHeight / H;
    W := Round(W * S);
    H := Round(H * S);
  end;
  case FHorzAlign of
    ihLeft: X := 0;
    ihRight: X := ClientWidth - W;
  else
    X := (ClientWidth - W) div 2;
  end;
  case FVertAlign of
    ivTop: Y := 0;
    ivBottom: Y := ClientHeight - H;
  else
    Y := (ClientHeight - H) div 2;
  end;
  Result := Rect(X, Y, X + W, Y + H);
end;

procedure TW11Image.PaintContent(P: TW11Painter);
var
  G: TGraphic;
  R: TRect;
  Scaled: TBitmap;
begin
  G := FPicture.Graphic;
  if (G = nil) or G.Empty then
  begin
    { the designer shows where the picture goes }
    if csDesigning in ComponentState then
    begin
      P.StrokeRoundRect(ClientRect, ScaleF(4), 1, Palette.ControlStrongStroke);
      P.Glyph(icoPhoto, ClientRect, Scale(24), Palette.TextTertiary);
    end;
    Exit;
  end;
  R := ImageRect;
  if FStretch <> isFill then
    { the rectangle has the picture's shape, or the picture is to cover it }
    P.FillGraphic(G, R, False, FRadius)
  else
  begin
    { FillGraphic keeps the picture's shape: a copy of the client's shape first }
    Scaled := TBitmap.Create;
    try
      Scaled.PixelFormat := pf24bit;
      Scaled.Width := R.Right - R.Left;
      Scaled.Height := R.Bottom - R.Top;
      SetStretchBltMode(Scaled.Canvas.Handle, HALFTONE);
      Scaled.Canvas.StretchDraw(Rect(0, 0, Scaled.Width, Scaled.Height), G);
      P.FillGraphic(Scaled, R, False, FRadius);
    finally
      Scaled.Free;
    end;
  end;
end;

{ ---- TW11ShadowPanel ---- }

constructor TW11ShadowPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FBlurRadius := 16;
  FOffsetY := 4;
  FShadowColor := clBlack;
  Surface := sfSolid;
  Width := 280;
  Height := 180;
end;

procedure TW11ShadowPanel.SetInt(Index, Value: Integer);
begin
  case Index of
    0: if Value < 0 then FBlurRadius := 0 else FBlurRadius := Value;
    1: FOffsetX := Value;
  else
    FOffsetY := Value;
  end;
  Realign;
  InvalidateTree;
end;

procedure TW11ShadowPanel.SetShadowColor(Value: TColor);
begin
  FShadowColor := Value;
  InvalidateTree;
end;

procedure TW11ShadowPanel.SetShadowOpacity(Value: Byte);
begin
  FShadowOpacity := Value;
  InvalidateTree;
end;

procedure TW11ShadowPanel.ScaleMetrics(M, D: Integer);
begin
  FBlurRadius := ScaleDpiValue(FBlurRadius, M, D);
  FOffsetX := ScaleDpiValue(FOffsetX, M, D);
  FOffsetY := ScaleDpiValue(FOffsetY, M, D);
  inherited ScaleMetrics(M, D);
end;

procedure TW11ShadowPanel.ThemeChanged(ModeChanged: Boolean);
begin
  inherited ThemeChanged(ModeChanged);
  if ModeChanged then
    InvalidateTree;
end;

function TW11ShadowPanel.ShadowMargin: Integer;
begin
  Result := FBlurRadius + Abs(FOffsetX);
  if FBlurRadius + Abs(FOffsetY) > Result then Result := FBlurRadius + Abs(FOffsetY);
end;

function TW11ShadowPanel.ContentInsets: TRect;
var
  M: Integer;
begin
  Result := inherited ContentInsets;
  M := ShadowMargin;
  Inc(Result.Left, M);
  Inc(Result.Top, M);
  Inc(Result.Right, M);
  Inc(Result.Bottom, M);
end;

function TW11ShadowPanel.CardRect: TRect;
begin
  Result := ClientRect;
  InflateRect(Result, -ShadowMargin, -ShadowMargin);
end;

function TW11ShadowPanel.EffectiveOpacity: Byte;
begin
  if FShadowOpacity <> 0 then
    Result := FShadowOpacity
  else if Palette.Dark then
    Result := $A0
  else
    Result := $48;
end;

procedure TW11ShadowPanel.PaintShadow(P: TW11Painter; const R: TRect);
var
  W, H, I, Blur: Integer;
  Key: string;
  Mask: TW11Painter;
  Alpha: array of Byte;
  Src: PCardinal;
  A: Cardinal;
  Color: TW11Color;
  Opacity: Byte;
begin
  W := ClientWidth;
  H := ClientHeight;
  if (W <= 0) or (H <= 0) then Exit;
  Opacity := EffectiveOpacity;
  Color := ColorToArgb(FShadowColor);
  Blur := FBlurRadius div 2;
  Key := Format('%d,%d,%d,%d,%d,%d,%d,%d,%d,%d', [W, H, R.Left, R.Top, R.Right, R.Bottom, Blur,
    Round(CornerRadius), Integer(Color), Opacity]);
  if Key <> FCacheKey then
  begin
    { the card's shape as an alpha mask, moved by the offset, blurred three times
      (close to a Gaussian), coloured and premultiplied }
    Mask := TW11Painter.Create(W, H);
    try
      Mask.FillRoundRect(Rect(R.Left + FOffsetX, R.Top + FOffsetY, R.Right + FOffsetX, R.Bottom + FOffsetY),
        CornerRadius, $FF000000);
      GdiFlush;
      SetLength(Alpha, W * H);
      Src := Mask.Bits;
      for I := 0 to W * H - 1 do
      begin
        Alpha[I] := Src^ shr 24;
        Inc(Src);
      end;
    finally
      Mask.Free;
    end;
    for I := 1 to 3 do
      W11BoxBlur(Alpha, W, H, Blur div 2 + 1);
    SetLength(FCache, W * H);
    for I := 0 to W * H - 1 do
    begin
      A := Cardinal(Alpha[I]) * Opacity div 255;
      FCache[I] := (A shl 24) or ((((Color shr 16) and $FF) * A div 255) shl 16) or
        ((((Color shr 8) and $FF) * A div 255) shl 8) or ((Color and $FF) * A div 255);
    end;
    FCacheKey := Key;
  end;
  P.DrawPixels(0, 0, W, H, FCache);
end;

procedure TW11ShadowPanel.PaintSurface(P: TW11Painter);
var
  R: TRect;
begin
  R := CardRect;
  PaintShadow(P, R);
  PaintCardAt(P, R);
end;

end.
