{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Color;

{ Choosing a colour: TW11ColorPicker and TW11ColorPickerButton.

  Class tree, and what to override in a descendant:

    TW11ColorCore          the picker itself, without a window: the colour as
                           hue, saturation and value (and alpha), the spectrum
                           (a saturation / value square, or a hue ring around
                           it), the hue and alpha sliders and the preview -
                           their layout, painting, hit testing, dragging and
                           keys. A host control owns one and hands it its
                           rectangle, its parts and its mouse and keys: the
                           picker and the button's flyout are such hosts, so
                           the spectrum exists once. Override PaintThumb for
                           other thumbs, PaintPreview for another preview.
    TW11ColorPicker        a picker on the form (TW11Control): the core on top,
                           the colour's fields under it - a hex box, the RGB or
                           HSV channels in number boxes, a combo box choosing
                           the model.
    TW11ColorFlyout        the core in a flyout (TW11PopupWindow), the colour's
                           hex text under it.
    TW11ColorPickerButton  a field (TW11CustomDropDownField) with a swatch and
                           the colour's name that drops the flyout.

  The spectrum and the sliders are written pixel by pixel into the painter's
  bitmap, their edges antialiased by coverage; the thumbs are drawn with the
  painter. W11RGBToHSV / W11HSVToRGB convert colours for code of one's own. }

interface

uses Windows, Messages, Classes, Graphics, Controls, W11Paint, W11Theme, W11Visuals, W11Controls,
  W11Edits, W11Lists;

type
  TW11ColorSpectrumShape = (csBox, csRing);
  TW11ColorModel = (cmRGB, cmHSV);

  TW11ColorCore = class
  private
    FHost: TW11Control;
    FH, FS, FV: Double;
    FAlpha: Byte;
    FPrevious: TColor;
    FShape: TW11ColorSpectrumShape;
    FAlphaEnabled: Boolean;
    FPreviewVisible: Boolean;
    FDragPart: Integer;
    FOnChange: TNotifyEvent;
    function GetColor: TColor;
    procedure SetColor(Value: TColor);
    procedure SetAlpha(Value: Byte);
    procedure SetShape(Value: TW11ColorSpectrumShape);
    procedure SetAlphaEnabled(Value: Boolean);
    procedure SetPreviewVisible(Value: Boolean);
    procedure SetFromPoint(const R: TRect; Part, X, Y: Integer);
  protected
    { The value changed: the host repaints, OnChange. }
    procedure Changed; virtual;
    { The parts laid out in the host's rectangle R. }
    function Scale(Value: Integer): Integer;
    function SpectrumRect(const R: TRect): TRect;
    { The saturation / value square: the spectrum itself (csBox) or inside the
      hue ring (csRing). }
    function SquareRect(const R: TRect): TRect;
    function RingWidth(const R: TRect): Integer;
    function PreviewRect(const R: TRect): TRect;
    { The rows of the sliders under the spectrum: the hue's (csBox only) and the
      alpha's (IsAlphaEnabled); empty when not shown. }
    function HueRowRect(const R: TRect): TRect;
    function AlphaRowRect(const R: TRect): TRect;
    { A slider's track in its row. }
    function TrackRect(const Row: TRect): TRect;
    { Draws a thumb centred on (X, Y) showing Color (opaque). }
    procedure PaintThumb(P: TW11Painter; X, Y: Single; Color: TW11Color; Ring: Boolean); virtual;
    { Draws the preview: the colour above, the previous colour below. }
    procedure PaintPreview(P: TW11Painter; const R: TRect); virtual;
  public
    constructor Create(AHost: TW11Control);
    { Paints the core into R of the host. }
    procedure Paint(P: TW11Painter; const R: TRect);
    { The part at (X, Y): the square MakePart(-1, 1), the ring (-1, 2), the hue
      slider (-1, 3), the alpha slider (-1, 4); W11NoPart elsewhere. }
    function PartAt(const R: TRect; X, Y: Integer): Integer;
    { The host's mouse: a press on a part sets the value under it and drags it
      until the release. }
    procedure MouseDown(const R: TRect; Part, X, Y: Integer);
    procedure MouseMove(const R: TRect; X, Y: Integer);
    procedure MouseUp;
    { Arrows: saturation and value; Page Up / Down: the hue; with Shift by five
      steps. True when Key was one. }
    function KeyDown(var Key: Word; Shift: TShiftState): Boolean;
    { The height R needs at Width for a square spectrum and the sliders. }
    function HeightFor(Width: Integer): Integer;
    procedure SetHSV(H, S, V: Double);
    property Color: TColor read GetColor write SetColor;
    property Alpha: Byte read FAlpha write SetAlpha;
    property Hue: Double read FH;
    property Saturation: Double read FS;
    property Value: Double read FV;
    { Shown in the preview's lower half. }
    property PreviousColor: TColor read FPrevious write FPrevious;
    property Shape: TW11ColorSpectrumShape read FShape write SetShape;
    property AlphaEnabled: Boolean read FAlphaEnabled write SetAlphaEnabled;
    property PreviewVisible: Boolean read FPreviewVisible write SetPreviewVisible;
    property Host: TW11Control read FHost;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  TW11ColorPicker = class(TW11Control)
  private
    FCore: TW11ColorCore;
    FHexBox: TW11TextBox;
    FModelBox: TW11ComboBox;
    FChannels: array[0..3] of TW11NumberBox;
    FColorModel: TW11ColorModel;
    FHexVisible: Boolean;
    FChannelsVisible: Boolean;
    FUpdating: Boolean;
    FOnColorChanged: TNotifyEvent;
    function GetColor: TColor;
    procedure SetColor(Value: TColor);
    function GetAlpha: Byte;
    procedure SetAlpha(Value: Byte);
    function GetShape: TW11ColorSpectrumShape;
    procedure SetShape(Value: TW11ColorSpectrumShape);
    function GetAlphaEnabled: Boolean;
    procedure SetAlphaEnabled(Value: Boolean);
    function GetPreviewVisible: Boolean;
    procedure SetPreviewVisible(Value: Boolean);
    procedure SetColorModel(Value: TW11ColorModel);
    procedure SetHexVisible(Value: Boolean);
    procedure SetChannelsVisible(Value: Boolean);
    procedure CoreChange(Sender: TObject);
    procedure HexChange(Sender: TObject);
    procedure ModelChange(Sender: TObject);
    procedure ChannelChange(Sender: TObject);
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure CreateWnd; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure PaintContent(P: TW11Painter); override;
    function FocusRect: TRect; override;
    function PartAt(X, Y: Integer): Integer; override;
    { The core's rectangle: the top of the client area, as high as the core needs and the fields
      leave. }
    function CoreRect: TRect; virtual;
    { The height the fields take under the core. }
    function FieldsHeight: Integer; virtual;
    { The channels' number boxes in a row: as many as are 100 px wide at 96 DPI. }
    function ChannelColumns: Integer; virtual;
    { Places the fields and shows those asked for. }
    procedure LayoutFields; virtual;
    { Writes the colour into the fields. }
    procedure UpdateFields; virtual;
    { The colour changed: OnColorChanged. }
    procedure ColorChanged; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    property Core: TW11ColorCore read FCore;
  published
    property Alpha: Byte read GetAlpha write SetAlpha default 255;
    property Color: TColor read GetColor write SetColor default clWhite;
    property ColorModel: TW11ColorModel read FColorModel write SetColorModel default cmRGB;
    property ColorSpectrumShape: TW11ColorSpectrumShape read GetShape write SetShape default csBox;
    property IsAlphaEnabled: Boolean read GetAlphaEnabled write SetAlphaEnabled default False;
    property IsColorChannelTextInputVisible: Boolean read FChannelsVisible write SetChannelsVisible default True;
    property IsColorPreviewVisible: Boolean read GetPreviewVisible write SetPreviewVisible default True;
    property IsHexInputVisible: Boolean read FHexVisible write SetHexVisible default True;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnColorChanged: TNotifyEvent read FOnColorChanged write FOnColorChanged;
  end;

  TW11ColorFlyout = class(TW11PopupWindow)
  private
    FCore: TW11ColorCore;
  protected
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure PaintContent(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    { The core's rectangle: the client area inset, above the hex text. }
    function CoreRect: TRect;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { The flyout's size for a core Width pixels wide. }
    function SizeFor(Width: Integer): TSize;
    property Core: TW11ColorCore read FCore;
  end;

  TW11ColorPickerButton = class(TW11CustomDropDownField)
  private
    FColor: TColor;
    FAlpha: Byte;
    FAlphaEnabled: Boolean;
    FShape: TW11ColorSpectrumShape;
    FOnColorChanged: TNotifyEvent;
    procedure SetColor(Value: TColor);
    procedure SetAlpha(Value: Byte);
    procedure FlyoutChange(Sender: TObject);
  protected
    function CreateFlyout: TW11PopupWindow; override;
    procedure PrepareFlyout(AFlyout: TW11PopupWindow); override;
    function FlyoutSize: TSize; override;
    procedure FlyoutKeyDown(var Key: Word; Shift: TShiftState); override;
    procedure PaintFieldContent(P: TW11Painter; const R: TRect); override;
    { The colour's name: its VCL name without "cl" (Red, Navy ...), else #RRGGBB. }
    function ColorText: WideString; virtual;
    { The colour changed: OnColorChanged. }
    procedure ColorChanged; virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property Alpha: Byte read FAlpha write SetAlpha default 255;
    property Color: TColor read FColor write SetColor default clWhite;
    property ColorSpectrumShape: TW11ColorSpectrumShape read FShape write FShape default csBox;
    property Header;
    property IsAlphaEnabled: Boolean read FAlphaEnabled write FAlphaEnabled default False;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnColorChanged: TNotifyEvent read FOnColorChanged write FOnColorChanged;
  end;

  { A grid of preset colours, the chosen one ringed, and a + at the end that opens the colour flyout
    for a colour of one's own: kept in CustomColors after the presets, chosen. Colors holds a colour
    a line - '#RRGGBB', a VCL name ('clNavy') or a number -, empty for Windows' 48 accent colours.
    The cells wrap at the control's width and AutoSize fits its height to their rows.

    Descendants: CellRect for another arrangement, PaintSwatch / PaintCustomButton for another look,
    OpenCustom for another way to pick a custom colour. }
  TW11ColorSwatches = class(TW11Control)
  private
    FColors, FCustomColors: TStrings;
    FValues: array of TColor;
    FColor: TColor;
    FFocus: Integer;
    FCellSize, FSpacing: Integer;
    FShowCustomButton: Boolean;
    FFlyout: TW11ColorFlyout;
    FPicked: Boolean;
    FOnChange: TNotifyEvent;
    procedure ListChanged(Sender: TObject);
    procedure SetColors(Value: TStrings);
    procedure SetCustomColors(Value: TStrings);
    procedure SetColor(Value: TColor);
    procedure SetInt(Index, Value: Integer);
    procedure SetShowCustomButton(Value: Boolean);
    procedure FlyoutChange(Sender: TObject);
    procedure FlyoutClosed(Sender: TObject);
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure WMKillFocus(var Msg: TWMKillFocus); message WM_KILLFOCUS;
  protected
    function CanAutoSize(var NewWidth, NewHeight: Integer): Boolean; override;
    procedure Resize; override;
    procedure ScaleMetrics(M, D: Integer); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure PaintContent(P: TW11Painter); override;
    procedure PaintFocus(P: TW11Painter); override;
    { The cells in a line: the swatches, then the + when ShowCustomButton. }
    function ColumnCount: Integer;
    function CellCount: Integer;
    { Cell Index's rectangle (the + is the last cell). }
    function CellRect(Index: Integer): TRect; virtual;
    { Draws swatch Index (its colour SwatchColor) in R, ringed when Chosen. }
    procedure PaintSwatch(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State; Chosen: Boolean); virtual;
    procedure PaintCustomButton(P: TW11Painter; const R: TRect; State: TW11State); virtual;
    { Opens the colour flyout under the +. }
    procedure OpenCustom; virtual;
    { The colour changed: OnChange. }
    procedure Changed; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { The presets and the custom colours, in their order. }
    function SwatchCount: Integer;
    function SwatchColor(Index: Integer): TColor;
    { The swatch of Value, -1 when none has it. }
    function IndexOfColor(Value: TColor): Integer;
  published
    property AutoSize default True;
    { A swatch's side and the gap between them, in pixels at 96 DPI. }
    property CellSize: Integer index 0 read FCellSize write SetInt default 32;
    property Spacing: Integer index 1 read FSpacing write SetInt default 4;
    { The chosen colour; clNone for none. }
    property Color: TColor read FColor write SetColor default clNone;
    property Colors: TStrings read FColors write SetColors;
    property CustomColors: TStrings read FCustomColors write SetCustomColors;
    property ShowCustomButton: Boolean read FShowCustomButton write SetShowCustomButton default True;
    property TabOrder;
    property TabStop default True;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

{ Colour conversions: H 0..360, S and V 0..1. }
procedure W11RGBToHSV(Color: TColor; out H, S, V: Double);
function W11HSVToRGB(H, S, V: Double): TColor;

{ A colour of a swatch list: '#RRGGBB', a VCL name ('clNavy') or a number; clNone when it is none. }
function W11ParseColor(const S: string): TColor;

implementation

uses SysUtils, Math, Forms, W11Compat;

const
  PartSquare = 1;
  PartRing = 2;
  PartHue = 3;
  PartAlpha = 4;

{ ---- colours ---- }

procedure W11RGBToHSV(Color: TColor; out H, S, V: Double);
var
  C: Longint;
  R, G, B, Mx, Mn, D: Double;
begin
  C := ColorToRGB(Color);
  R := GetRValue(C) / 255;
  G := GetGValue(C) / 255;
  B := GetBValue(C) / 255;
  Mx := Max(R, Max(G, B));
  Mn := Min(R, Min(G, B));
  D := Mx - Mn;
  V := Mx;
  if Mx > 0 then S := D / Mx else S := 0;
  if D = 0 then
    H := 0
  else if Mx = R then
    H := 60 * (G - B) / D
  else if Mx = G then
    H := 60 * ((B - R) / D + 2)
  else
    H := 60 * ((R - G) / D + 4);
  if H < 0 then H := H + 360;
end;

function W11HSVToRGB(H, S, V: Double): TColor;
var
  C, X, M, R, G, B: Double;
  Sector: Integer;
begin
  while H >= 360 do H := H - 360;
  while H < 0 do H := H + 360;
  C := V * S;
  Sector := Trunc(H / 60);
  X := C * (1 - Abs(Frac(H / 120) * 2 - 1));
  M := V - C;
  case Sector of
    0: begin R := C; G := X; B := 0; end;
    1: begin R := X; G := C; B := 0; end;
    2: begin R := 0; G := C; B := X; end;
    3: begin R := 0; G := X; B := C; end;
    4: begin R := X; G := 0; B := C; end;
  else
    begin R := C; G := 0; B := X; end;
  end;
  Result := RGB(Round((R + M) * 255), Round((G + M) * 255), Round((B + M) * 255));
end;

{ ---- pixels ---- }


{ ---- TW11ColorCore ---- }

constructor TW11ColorCore.Create(AHost: TW11Control);
begin
  inherited Create;
  FHost := AHost;
  FAlpha := 255;
  FV := 1;
  FPrevious := clWhite;
  FPreviewVisible := True;
  FDragPart := W11NoPart;
end;

function TW11ColorCore.Scale(Value: Integer): Integer;
begin
  Result := MulDiv(Value, GetControlDpi(FHost), 96);
end;

procedure TW11ColorCore.Changed;
begin
  FHost.Invalidate;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

function TW11ColorCore.GetColor: TColor;
begin
  Result := W11HSVToRGB(FH, FS, FV);
end;

procedure TW11ColorCore.SetColor(Value: TColor);
var
  H, S, V: Double;
begin
  W11RGBToHSV(Value, H, S, V);
  { a grey has no hue of its own: the hue stays where it was }
  if S = 0 then H := FH;
  if (H = FH) and (S = FS) and (V = FV) then Exit;
  FH := H;
  FS := S;
  FV := V;
  Changed;
end;

procedure TW11ColorCore.SetHSV(H, S, V: Double);
begin
  while H >= 360 do H := H - 360;
  while H < 0 do H := H + 360;
  S := Max(0, Min(1, S));
  V := Max(0, Min(1, V));
  if (H = FH) and (S = FS) and (V = FV) then Exit;
  FH := H;
  FS := S;
  FV := V;
  Changed;
end;

procedure TW11ColorCore.SetAlpha(Value: Byte);
begin
  if Value = FAlpha then Exit;
  FAlpha := Value;
  Changed;
end;

procedure TW11ColorCore.SetShape(Value: TW11ColorSpectrumShape);
begin
  FShape := Value;
  FHost.Invalidate;
end;

procedure TW11ColorCore.SetAlphaEnabled(Value: Boolean);
begin
  FAlphaEnabled := Value;
  FHost.Invalidate;
end;

procedure TW11ColorCore.SetPreviewVisible(Value: Boolean);
begin
  FPreviewVisible := Value;
  FHost.Invalidate;
end;

function TW11ColorCore.HeightFor(Width: Integer): Integer;
var
  Side: Integer;
begin
  Side := Width;
  if FPreviewVisible then
    Dec(Side, Scale(40 + 12));
  Result := Side + Scale(32) * (Ord(FShape = csBox) + Ord(FAlphaEnabled));
end;

function TW11ColorCore.SpectrumRect(const R: TRect): TRect;
var
  Side, Rows: Integer;
begin
  Rows := Ord(FShape = csBox) + Ord(FAlphaEnabled);
  Side := R.Right - R.Left;
  if FPreviewVisible then
    Dec(Side, Scale(40 + 12));
  Side := Min(Side, R.Bottom - R.Top - Scale(32) * Rows);
  if Side < Scale(40) then Side := Scale(40);
  Result := Rect(R.Left, R.Top, R.Left + Side, R.Top + Side);
end;

function TW11ColorCore.RingWidth(const R: TRect): Integer;
begin
  Result := Max(Scale(14), (SpectrumRect(R).Right - SpectrumRect(R).Left) * 14 div 100);
end;

function TW11ColorCore.SquareRect(const R: TRect): TRect;
var
  S: TRect;
  Inner, Side, CX, CY: Integer;
begin
  S := SpectrumRect(R);
  if FShape = csBox then
  begin
    Result := S;
    Exit;
  end;
  { inside the ring: the square inscribed in its inner circle, with a margin }
  Inner := (S.Right - S.Left) div 2 - RingWidth(R) - Scale(6);
  Side := Round(Inner * Sqrt(2));
  CX := (S.Left + S.Right) div 2;
  CY := (S.Top + S.Bottom) div 2;
  Result := Rect(CX - Side div 2, CY - Side div 2, CX - Side div 2 + Side, CY - Side div 2 + Side);
end;

function TW11ColorCore.PreviewRect(const R: TRect): TRect;
var
  S: TRect;
begin
  S := SpectrumRect(R);
  if FPreviewVisible then
    Result := Rect(S.Right + Scale(12), S.Top, S.Right + Scale(52), S.Bottom)
  else
    Result := Rect(0, 0, 0, 0);
end;

function TW11ColorCore.HueRowRect(const R: TRect): TRect;
var
  S: TRect;
begin
  S := SpectrumRect(R);
  if FShape = csBox then
    Result := Rect(R.Left, S.Bottom, R.Right, S.Bottom + Scale(32))
  else
    Result := Rect(0, 0, 0, 0);
end;

function TW11ColorCore.AlphaRowRect(const R: TRect): TRect;
var
  Top: Integer;
begin
  if not FAlphaEnabled then
  begin
    Result := Rect(0, 0, 0, 0);
    Exit;
  end;
  Top := SpectrumRect(R).Bottom;
  if FShape = csBox then Inc(Top, Scale(32));
  Result := Rect(R.Left, Top, R.Right, Top + Scale(32));
end;

function TW11ColorCore.TrackRect(const Row: TRect): TRect;
var
  CY: Integer;
begin
  CY := (Row.Top + Row.Bottom) div 2;
  Result := Rect(Row.Left + Scale(10), CY - Scale(6), Row.Right - Scale(10), CY + Scale(6));
end;

function TW11ColorCore.PartAt(const R: TRect; X, Y: Integer): Integer;
var
  S: TRect;
  CX, CY, D, Outer: Single;
begin
  Result := W11NoPart;
  if PtInRect(SquareRect(R), Point(X, Y)) then
    Result := MakePart(-1, PartSquare)
  else if FShape = csRing then
  begin
    S := SpectrumRect(R);
    CX := (S.Left + S.Right) / 2;
    CY := (S.Top + S.Bottom) / 2;
    Outer := (S.Right - S.Left) / 2;
    D := Sqrt(Sqr(X - CX) + Sqr(Y - CY));
    if (D <= Outer) and (D >= Outer - RingWidth(R) - Scale(4)) then
      Result := MakePart(-1, PartRing);
  end;
  if Result <> W11NoPart then Exit;
  if PtInRect(HueRowRect(R), Point(X, Y)) then
    Result := MakePart(-1, PartHue)
  else if PtInRect(AlphaRowRect(R), Point(X, Y)) then
    Result := MakePart(-1, PartAlpha);
end;

procedure TW11ColorCore.SetFromPoint(const R: TRect; Part, X, Y: Integer);
var
  Q, T, S: TRect;
  A: Double;
begin
  case PartSub(Part) of
    PartSquare:
      begin
        Q := SquareRect(R);
        SetHSV(FH, (X - Q.Left) / Max(1, Q.Right - Q.Left - 1), 1 - (Y - Q.Top) / Max(1, Q.Bottom - Q.Top - 1));
      end;
    PartRing:
      begin
        S := SpectrumRect(R);
        { the hue from the top, clockwise }
        A := RadToDeg(ArcTan2(X - (S.Left + S.Right) / 2, -(Y - (S.Top + S.Bottom) / 2)));
        SetHSV(A, FS, FV);
      end;
    PartHue:
      begin
        T := TrackRect(HueRowRect(R));
        SetHSV(Max(0, Min(359.9, (X - T.Left) / Max(1, T.Right - T.Left) * 360)), FS, FV);
      end;
    PartAlpha:
      begin
        T := TrackRect(AlphaRowRect(R));
        SetAlpha(Round(Max(0, Min(1, (X - T.Left) / Max(1, T.Right - T.Left))) * 255));
      end;
  end;
end;

procedure TW11ColorCore.MouseDown(const R: TRect; Part, X, Y: Integer);
begin
  if (PartIndex(Part) <> -1) or (PartSub(Part) < PartSquare) or (PartSub(Part) > PartAlpha) then Exit;
  FDragPart := Part;
  SetFromPoint(R, Part, X, Y);
end;

procedure TW11ColorCore.MouseMove(const R: TRect; X, Y: Integer);
begin
  if FDragPart <> W11NoPart then
    SetFromPoint(R, FDragPart, X, Y);
end;

procedure TW11ColorCore.MouseUp;
begin
  FDragPart := W11NoPart;
end;

function TW11ColorCore.KeyDown(var Key: Word; Shift: TShiftState): Boolean;
var
  Step: Double;
begin
  Result := True;
  if ssShift in Shift then Step := 0.05 else Step := 0.01;
  case Key of
    VK_LEFT: SetHSV(FH, FS - Step, FV);
    VK_RIGHT: SetHSV(FH, FS + Step, FV);
    VK_UP: SetHSV(FH, FS, FV + Step);
    VK_DOWN: SetHSV(FH, FS, FV - Step);
    VK_PRIOR: SetHSV(FH + Step * 360, FS, FV);
    VK_NEXT: SetHSV(FH - Step * 360, FS, FV);
  else
    Result := False;
  end;
end;

procedure TW11ColorCore.PaintThumb(P: TW11Painter; X, Y: Single; Color: TW11Color; Ring: Boolean);
var
  R: Single;
begin
  R := Scale(10);
  if Ring then
  begin
    { a white ring with dark edges inside and out: it reads on any colour }
    P.FillEllipseF(X, Y, R, $66000000);
    P.FillEllipseF(X, Y, R - 1, $FFFFFFFF);
    P.FillEllipseF(X, Y, R - Scale(3), $66000000);
    P.FillEllipseF(X, Y, R - Scale(3) - 1, Color);
  end
  else
  begin
    P.FillEllipseF(X, Y, R, W11ThemeManager.Palette.ControlSolidFill);
    P.StrokeEllipse(Rect(Round(X - R), Round(Y - R), Round(X + R), Round(Y + R)), 1, W11ThemeManager.Palette.ControlStroke);
    P.FillEllipseF(X, Y, R - Scale(4), Color);
  end;
end;

procedure TW11ColorCore.PaintPreview(P: TW11Painter; const R: TRect);
var
  Top, Bottom: TRect;
  Radius: Single;
begin
  Radius := Scale(4);
  W11DrawChecker(P, R, Radius, GetControlDpi(FHost));
  Top := R;
  Top.Bottom := (R.Top + R.Bottom) div 2;
  Bottom := R;
  Bottom.Top := Top.Bottom;
  P.FillRoundRect(Top, Radius, Radius, 0, 0, ColorToArgb(Color, FAlpha));
  P.FillRoundRect(Bottom, 0, 0, Radius, Radius, ColorToArgb(FPrevious));
  P.StrokeRoundRect(R, Radius, 1, W11ThemeManager.Palette.ControlStroke);
end;

procedure TW11ColorCore.Paint(P: TW11Painter; const R: TRect);
var
  S, Q, T: TRect;
  X, Y, W, H: Integer;
  CX, CY, Outer, Inner, D, A, Cov: Single;
  Hue: TW11Color;
begin
  S := SpectrumRect(R);
  Q := SquareRect(R);
  W := Q.Right - Q.Left;
  H := Q.Bottom - Q.Top;
  { the pixels go straight into the bitmap: what GDI drew must be there first }
  GdiFlush;
  for Y := Q.Top to Q.Bottom - 1 do
    for X := Q.Left to Q.Right - 1 do
      P.BlendPixel(X, Y, ColorToArgb(W11HSVToRGB(FH, (X - Q.Left) / Max(1, W - 1),
        1 - (Y - Q.Top) / Max(1, H - 1))), W11RoundRectCoverage(X + 0.5, Y + 0.5, Q, Scale(4)));
  P.StrokeRoundRect(Q, Scale(4), 1, W11ThemeManager.Palette.ControlStroke);
  if FShape = csRing then
  begin
    CX := (S.Left + S.Right) / 2;
    CY := (S.Top + S.Bottom) / 2;
    Outer := (S.Right - S.Left) / 2;
    Inner := Outer - RingWidth(R);
    for Y := S.Top to S.Bottom - 1 do
      for X := S.Left to S.Right - 1 do
      begin
        D := Sqrt(Sqr(X + 0.5 - CX) + Sqr(Y + 0.5 - CY));
        Cov := Min(D - Inner, Outer - D) + 0.5;
        if Cov <= 0 then Continue;
        if Cov > 1 then Cov := 1;
        A := RadToDeg(ArcTan2(X + 0.5 - CX, -(Y + 0.5 - CY)));
        P.BlendPixel(X, Y, ColorToArgb(W11HSVToRGB(A, 1, 1)), Cov);
      end;
    A := DegToRad(FH);
    D := Outer - RingWidth(R) / 2;
    PaintThumb(P, CX + D * Sin(A), CY - D * Cos(A), ColorToArgb(W11HSVToRGB(FH, 1, 1)), True);
  end;
  PaintThumb(P, Q.Left + FS * (W - 1), Q.Top + (1 - FV) * (H - 1), ColorToArgb(Color), True);
  Hue := ColorToArgb(W11HSVToRGB(FH, 1, 1));
  if FShape = csBox then
  begin
    T := TrackRect(HueRowRect(R));
    for Y := T.Top to T.Bottom - 1 do
      for X := T.Left to T.Right - 1 do
        P.BlendPixel(X, Y, ColorToArgb(W11HSVToRGB((X - T.Left) / Max(1, T.Right - T.Left) * 360, 1, 1)),
          W11RoundRectCoverage(X + 0.5, Y + 0.5, T, (T.Bottom - T.Top) / 2));
    PaintThumb(P, T.Left + FH / 360 * (T.Right - T.Left), (T.Top + T.Bottom) / 2, Hue, False);
  end;
  if FAlphaEnabled then
  begin
    T := TrackRect(AlphaRowRect(R));
    W11DrawChecker(P, T, (T.Bottom - T.Top) / 2, GetControlDpi(FHost));
    GdiFlush;
    for Y := T.Top to T.Bottom - 1 do
      for X := T.Left to T.Right - 1 do
        P.BlendPixel(X, Y, ColorToArgb(Color), W11RoundRectCoverage(X + 0.5, Y + 0.5, T, (T.Bottom - T.Top) / 2) *
          (X - T.Left) / Max(1, T.Right - T.Left - 1));
    P.StrokeRoundRect(T, (T.Bottom - T.Top) / 2, 1, W11ThemeManager.Palette.ControlStroke);
    PaintThumb(P, T.Left + FAlpha / 255 * (T.Right - T.Left), (T.Top + T.Bottom) / 2,
      ColorToArgb(Color), False);
  end;
  if FPreviewVisible then
    PaintPreview(P, PreviewRect(R));
end;

{ ---- TW11ColorPicker ---- }

const
  ChannelNames: array[TW11ColorModel, 0..3] of string = (('Red', 'Green', 'Blue', 'Alpha'),
    ('Hue', 'Saturation', 'Value', 'Alpha'));
  ChannelMax: array[TW11ColorModel, 0..3] of Integer = ((255, 255, 255, 100), (359, 100, 100, 100));

constructor TW11ColorPicker.Create(AOwner: TComponent);
var
  I: Integer;
begin
  inherited Create(AOwner);
  FCore := TW11ColorCore.Create(Self);
  FCore.OnChange := CoreChange;
  FCore.Color := clWhite;
  FHexVisible := True;
  FChannelsVisible := True;
  TabStop := True;
  Width := 320;
  Height := 480;
  { the fields: made by the picker, not written into the form; hidden in the designer }
  FModelBox := TW11ComboBox.Create(Self);
  FModelBox.Items.Text := 'RGB'#13#10'HSV';
  FModelBox.ItemIndex := 0;
  FModelBox.OnChange := ModelChange;
  FModelBox.Parent := Self;
  FHexBox := TW11TextBox.Create(Self);
  FHexBox.MaxLength := 9;
  FHexBox.PlaceholderText := '#RRGGBB';
  FHexBox.OnChange := HexChange;
  FHexBox.Parent := Self;
  for I := 0 to 3 do
  begin
    FChannels[I] := TW11NumberBox.Create(Self);
    FChannels[I].OnChange := ChannelChange;
    FChannels[I].Parent := Self;
  end;
  UpdateFields;
end;

destructor TW11ColorPicker.Destroy;
begin
  FCore.Free;
  inherited Destroy;
end;

procedure TW11ColorPicker.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  Msg.Result := Msg.Result or DLGC_WANTARROWS;
end;

function TW11ColorPicker.ChannelColumns: Integer;
var
  N: Integer;
begin
  N := 3 + Ord(FCore.AlphaEnabled);
  Result := (Width + Scale(8)) div Scale(100 + 8);
  if Result > N then Result := N;
  if Result < 1 then Result := 1;
end;

function TW11ColorPicker.FieldsHeight: Integer;
var
  N: Integer;
begin
  Result := 0;
  if FHexVisible or FChannelsVisible then
    Inc(Result, Scale(12 + 32));
  if FChannelsVisible then
  begin
    N := 3 + Ord(FCore.AlphaEnabled);
    Inc(Result, Scale(8 + 60) * ((N + ChannelColumns - 1) div ChannelColumns));
  end;
end;

function TW11ColorPicker.CoreRect: TRect;
var
  H: Integer;
begin
  H := FCore.HeightFor(Width);
  if H > Height - FieldsHeight then H := Height - FieldsHeight;
  Result := Rect(0, 0, Width, H);
end;

procedure TW11ColorPicker.LayoutFields;
var
  Top, I, N, W, Gap, Cols: Integer;
  Design: Boolean;
begin
  { without a window nothing can be measured: CreateWnd comes back here }
  if not HandleAllocated then Exit;
  Design := csDesigning in ComponentState;
  Top := CoreRect.Bottom + Scale(12);
  Gap := Scale(8);
  FModelBox.Visible := FChannelsVisible and not Design;
  FHexBox.Visible := FHexVisible and not Design;
  if FChannelsVisible then
    FModelBox.SetBounds(0, Top, Scale(96), Scale(32));
  if FHexVisible then
    if FChannelsVisible then
      FHexBox.SetBounds(Scale(96) + Gap, Top, ClientWidth - Scale(96) - Gap, Scale(32))
    else
      FHexBox.SetBounds(0, Top, ClientWidth, Scale(32));
  { the channels in rows of ChannelColumns }
  N := 3 + Ord(FCore.AlphaEnabled);
  Cols := ChannelColumns;
  W := (ClientWidth - Gap * (Cols - 1)) div Cols;
  for I := 0 to 3 do
  begin
    FChannels[I].Visible := FChannelsVisible and (I < N) and not Design;
    if I < N then
      FChannels[I].SetBounds((I mod Cols) * (W + Gap), Top + Scale(32) + Gap + (I div Cols) * Scale(60 + 8),
        W, Scale(60));
  end;
end;

procedure TW11ColorPicker.UpdateFields;
var
  I: Integer;
  V: array[0..3] of Double;
  C: Longint;
begin
  FUpdating := True;
  try
    C := ColorToRGB(FCore.Color);
    if FCore.AlphaEnabled then
      FHexBox.Text := Format('#%.2X%.2X%.2X%.2X', [FCore.Alpha, GetRValue(C), GetGValue(C), GetBValue(C)])
    else
      FHexBox.Text := Format('#%.2X%.2X%.2X', [GetRValue(C), GetGValue(C), GetBValue(C)]);
    if FColorModel = cmRGB then
    begin
      V[0] := GetRValue(C);
      V[1] := GetGValue(C);
      V[2] := GetBValue(C);
    end
    else
    begin
      V[0] := Round(FCore.Hue) mod 360;
      V[1] := Round(FCore.Saturation * 100);
      V[2] := Round(FCore.Value * 100);
    end;
    V[3] := Round(FCore.Alpha * 100 / 255);
    for I := 0 to 3 do
    begin
      FChannels[I].Header := ChannelNames[FColorModel, I];
      FChannels[I].Maximum := ChannelMax[FColorModel, I];
      FChannels[I].Value := V[I];
    end;
  finally
    FUpdating := False;
  end;
end;

procedure TW11ColorPicker.CoreChange(Sender: TObject);
begin
  if not FUpdating then
    UpdateFields;
  ColorChanged;
end;

procedure TW11ColorPicker.ColorChanged;
begin
  if Assigned(FOnColorChanged) then
    FOnColorChanged(Self);
end;

procedure TW11ColorPicker.HexChange(Sender: TObject);
var
  S: string;
  N: Integer;
begin
  if FUpdating then Exit;
  S := Trim(FHexBox.Text);
  if (S <> '') and (S[1] = '#') then Delete(S, 1, 1);
  { taken once it is a whole colour: 6 digits, or 8 with the alpha first }
  if ((Length(S) <> 6) and (Length(S) <> 8)) or not TryStrToInt('$' + S, N) then Exit;
  FUpdating := True;
  try
    if Length(S) = 8 then
      FCore.Alpha := Cardinal(N) shr 24;
    FCore.Color := RGB((N shr 16) and $FF, (N shr 8) and $FF, N and $FF);
  finally
    FUpdating := False;
  end;
  UpdateFields;
end;

procedure TW11ColorPicker.ChannelChange(Sender: TObject);
var
  V: array[0..3] of Double;
  I: Integer;
begin
  if FUpdating then Exit;
  for I := 0 to 3 do
    V[I] := FChannels[I].Value;
  FUpdating := True;
  try
    if FColorModel = cmRGB then
      FCore.Color := RGB(Round(V[0]), Round(V[1]), Round(V[2]))
    else
      FCore.SetHSV(V[0], V[1] / 100, V[2] / 100);
    FCore.Alpha := Round(V[3] * 255 / 100);
  finally
    FUpdating := False;
  end;
  UpdateFields;
end;

procedure TW11ColorPicker.ModelChange(Sender: TObject);
begin
  if FModelBox.ItemIndex >= 0 then
    SetColorModel(TW11ColorModel(FModelBox.ItemIndex));
end;

procedure TW11ColorPicker.CreateWnd;
begin
  inherited CreateWnd;
  LayoutFields;
end;

procedure TW11ColorPicker.Resize;
begin
  inherited Resize;
  LayoutFields;
end;

function TW11ColorPicker.GetColor: TColor;
begin
  Result := FCore.Color;
end;

procedure TW11ColorPicker.SetColor(Value: TColor);
begin
  FCore.Color := Value;
  FCore.PreviousColor := Value;
end;

function TW11ColorPicker.GetAlpha: Byte;
begin
  Result := FCore.Alpha;
end;

procedure TW11ColorPicker.SetAlpha(Value: Byte);
begin
  FCore.Alpha := Value;
end;

function TW11ColorPicker.GetShape: TW11ColorSpectrumShape;
begin
  Result := FCore.Shape;
end;

procedure TW11ColorPicker.SetShape(Value: TW11ColorSpectrumShape);
begin
  FCore.Shape := Value;
end;

function TW11ColorPicker.GetAlphaEnabled: Boolean;
begin
  Result := FCore.AlphaEnabled;
end;

procedure TW11ColorPicker.SetAlphaEnabled(Value: Boolean);
begin
  FCore.AlphaEnabled := Value;
  LayoutFields;
  UpdateFields;
end;

function TW11ColorPicker.GetPreviewVisible: Boolean;
begin
  Result := FCore.PreviewVisible;
end;

procedure TW11ColorPicker.SetPreviewVisible(Value: Boolean);
begin
  FCore.PreviewVisible := Value;
end;

procedure TW11ColorPicker.SetColorModel(Value: TW11ColorModel);
begin
  FColorModel := Value;
  FModelBox.ItemIndex := Ord(Value);
  UpdateFields;
end;

procedure TW11ColorPicker.SetHexVisible(Value: Boolean);
begin
  FHexVisible := Value;
  LayoutFields;
  Invalidate;
end;

procedure TW11ColorPicker.SetChannelsVisible(Value: Boolean);
begin
  FChannelsVisible := Value;
  LayoutFields;
  Invalidate;
end;

function TW11ColorPicker.PartAt(X, Y: Integer): Integer;
begin
  Result := FCore.PartAt(CoreRect, X, Y);
end;

procedure TW11ColorPicker.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Button = mbLeft then
    FCore.MouseDown(CoreRect, PressedPart, X, Y);
end;

procedure TW11ColorPicker.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if ssLeft in Shift then
    FCore.MouseMove(CoreRect, X, Y);
end;

procedure TW11ColorPicker.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FCore.MouseUp;
  inherited MouseUp(Button, Shift, X, Y);
end;

procedure TW11ColorPicker.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if FCore.KeyDown(Key, Shift) then
    Key := 0;
end;

function TW11ColorPicker.FocusRect: TRect;
begin
  Result := FCore.SquareRect(CoreRect);
  InflateRect(Result, Scale(3), Scale(3));
end;

procedure TW11ColorPicker.PaintContent(P: TW11Painter);
begin
  FCore.Paint(P, CoreRect);
end;

{ ---- TW11ColorFlyout ---- }

constructor TW11ColorFlyout.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCore := TW11ColorCore.Create(Self);
end;

destructor TW11ColorFlyout.Destroy;
begin
  FCore.Free;
  inherited Destroy;
end;

function TW11ColorFlyout.CoreRect: TRect;
begin
  Result := Rect(Scale(12), Scale(12), ClientWidth - Scale(12), ClientHeight - Scale(44));
end;

function TW11ColorFlyout.SizeFor(Width: Integer): TSize;
begin
  Result.cx := Width + Scale(24);
  Result.cy := FCore.HeightFor(Width) + Scale(12 + 44);
end;

function TW11ColorFlyout.PartAt(X, Y: Integer): Integer;
begin
  Result := FCore.PartAt(CoreRect, X, Y);
end;

procedure TW11ColorFlyout.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Open and (Button = mbLeft) then
    FCore.MouseDown(CoreRect, PressedPart, X, Y);
end;

procedure TW11ColorFlyout.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if ssLeft in Shift then
    FCore.MouseMove(CoreRect, X, Y);
end;

procedure TW11ColorFlyout.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FCore.MouseUp;
  inherited MouseUp(Button, Shift, X, Y);
end;

procedure TW11ColorFlyout.PaintContent(P: TW11Painter);
var
  C: Longint;
  S: string;
begin
  FCore.Paint(P, CoreRect);
  C := ColorToRGB(FCore.Color);
  if FCore.AlphaEnabled then
    S := Format('#%.2X%.2X%.2X%.2X', [FCore.Alpha, GetRValue(C), GetGValue(C), GetBValue(C)])
  else
    S := Format('#%.2X%.2X%.2X', [GetRValue(C), GetGValue(C), GetBValue(C)]);
  P.Text(W11Wide(S), Rect(Scale(12), ClientHeight - Scale(44), ClientWidth - Scale(12), ClientHeight - Scale(8)),
    TextFont(txBody), Palette.TextSecondary, whCenter, wvCenter, []);
end;

{ ---- TW11ColorPickerButton ---- }

constructor TW11ColorPickerButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FColor := clWhite;
  FAlpha := 255;
  Width := 200;
end;

procedure TW11ColorPickerButton.SetColor(Value: TColor);
begin
  if Value = FColor then Exit;
  FColor := Value;
  Invalidate;
  if not (csLoading in ComponentState) then
    ColorChanged;
end;

procedure TW11ColorPickerButton.SetAlpha(Value: Byte);
begin
  if Value = FAlpha then Exit;
  FAlpha := Value;
  Invalidate;
  if not (csLoading in ComponentState) then
    ColorChanged;
end;

procedure TW11ColorPickerButton.ColorChanged;
begin
  if Assigned(FOnColorChanged) then
    FOnColorChanged(Self);
end;

function TW11ColorPickerButton.CreateFlyout: TW11PopupWindow;
begin
  Result := TW11ColorFlyout.Create(Self);
  TW11ColorFlyout(Result).Core.OnChange := FlyoutChange;
end;

procedure TW11ColorPickerButton.PrepareFlyout(AFlyout: TW11PopupWindow);
var
  C: TW11ColorCore;
begin
  C := TW11ColorFlyout(AFlyout).Core;
  C.OnChange := nil;
  try
    C.Shape := FShape;
    C.AlphaEnabled := FAlphaEnabled;
    C.Color := FColor;
    C.Alpha := FAlpha;
    C.PreviousColor := FColor;
  finally
    C.OnChange := FlyoutChange;
  end;
end;

function TW11ColorPickerButton.FlyoutSize: TSize;
begin
  Result := TW11ColorFlyout(Flyout).SizeFor(Scale(280));
end;

procedure TW11ColorPickerButton.FlyoutChange(Sender: TObject);
var
  C: TW11ColorCore;
begin
  { the colour follows the flyout as it changes }
  C := TW11ColorFlyout(Flyout).Core;
  FColor := C.Color;
  FAlpha := C.Alpha;
  Invalidate;
  ColorChanged;
end;

procedure TW11ColorPickerButton.FlyoutKeyDown(var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    CloseUp;
    Key := 0;
  end
  else if TW11ColorFlyout(Flyout).Core.KeyDown(Key, Shift) then
    Key := 0
  else
    inherited FlyoutKeyDown(Key, Shift);
end;

function TW11ColorPickerButton.ColorText: WideString;
var
  S: string;
  C: Longint;
begin
  if ColorToIdent(FColor, S) and (Copy(S, 1, 2) = 'cl') then
    Result := W11Wide(Copy(S, 3, MaxInt))
  else
  begin
    C := ColorToRGB(FColor);
    Result := W11Wide(Format('#%.2X%.2X%.2X', [GetRValue(C), GetGValue(C), GetBValue(C)]));
  end;
end;

procedure TW11ColorPickerButton.PaintFieldContent(P: TW11Painter; const R: TRect);
var
  S: TRect;
  CY: Integer;
begin
  CY := (R.Top + R.Bottom) div 2;
  S := Rect(R.Left, CY - Scale(9), R.Left + Scale(18), CY + Scale(9));
  if FAlpha < 255 then
    W11DrawChecker(P, S, ScaleF(4), Dpi);
  P.FillRoundRect(S, ScaleF(4), ColorToArgb(FColor, FAlpha));
  P.StrokeRoundRect(S, ScaleF(4), 1, Palette.ControlStrongStroke);
  PaintFieldText(P, Rect(S.Right + Scale(10), R.Top, R.Right, R.Bottom), ColorText);
end;

{ ---- TW11ColorSwatches ---- }

const
  { Windows' accent colours, as Settings shows them }
  AccentSwatches: array[0..47] of TColor = (
    $0000B9FF, $00008CFF, $000C63F7, $001050CA, $00013BDA, $006969EF,
    $003834D1, $004343FF, $005648E7, $002311E8, $005E00EA, $005200C3,
    $008C00E3, $007700BF, $00B339C2, $0089009A, $00D77800, $00B16300,
    $00D88C8E, $00D6696B, $00B86487, $00A94D74, $00C246B1, $00981788,
    $00BC9900, $009A7D2D, $00C3B700, $00878303, $0094B200, $00748501,
    $006ACC00, $003E8910, $0074757A, $00585A5D, $008A7668, $006B5C51,
    $00737C56, $00606848, $00058249, $00107C10, $00767676, $00484A4C,
    $007E7969, $0059544A, $00647C64, $00545E52, $00457584, $005F737E);

function W11ParseColor(const S: string): TColor;
var
  T: string;
  V: Integer;
begin
  Result := clNone;
  T := Trim(S);
  if T = '' then Exit;
  if T[1] = '#' then
  begin
    if (Length(T) = 7) and TryStrToInt('$' + Copy(T, 2, 6), V) then
      Result := RGB((V shr 16) and $FF, (V shr 8) and $FF, V and $FF);
  end
  else if not IdentToColor(T, Longint(Result)) then
    if TryStrToInt(T, V) then Result := V;
end;

constructor TW11ColorSwatches.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FColors := TStringList.Create;
  TStringList(FColors).OnChange := ListChanged;
  FCustomColors := TStringList.Create;
  TStringList(FCustomColors).OnChange := ListChanged;
  FColor := clNone;
  FFocus := 0;
  FCellSize := 32;
  FSpacing := 4;
  FShowCustomButton := True;
  TabStop := True;
  Width := 288;
  Height := 112;
  AutoSize := True;
  ListChanged(nil);
end;

destructor TW11ColorSwatches.Destroy;
begin
  TStringList(FColors).OnChange := nil;
  TStringList(FCustomColors).OnChange := nil;
  FColors.Free;
  FCustomColors.Free;
  inherited Destroy;
end;

procedure TW11ColorSwatches.ListChanged(Sender: TObject);
var
  I, N: Integer;
  C: TColor;
begin
  { the presets (Windows' when Colors is empty), then the custom colours }
  N := 0;
  SetLength(FValues, FColors.Count + Length(AccentSwatches) + FCustomColors.Count);
  if FColors.Count = 0 then
    for I := 0 to High(AccentSwatches) do
    begin
      FValues[N] := AccentSwatches[I];
      Inc(N);
    end
  else
    for I := 0 to FColors.Count - 1 do
    begin
      C := W11ParseColor(FColors[I]);
      if C <> clNone then
      begin
        FValues[N] := C;
        Inc(N);
      end;
    end;
  for I := 0 to FCustomColors.Count - 1 do
  begin
    C := W11ParseColor(FCustomColors[I]);
    if C <> clNone then
    begin
      FValues[N] := C;
      Inc(N);
    end;
  end;
  SetLength(FValues, N);
  if FFocus >= CellCount then FFocus := CellCount - 1;
  AdjustSize;
  Invalidate;
end;

procedure TW11ColorSwatches.SetColors(Value: TStrings);
begin
  FColors.Assign(Value);
end;

procedure TW11ColorSwatches.SetCustomColors(Value: TStrings);
begin
  FCustomColors.Assign(Value);
end;

procedure TW11ColorSwatches.SetColor(Value: TColor);
begin
  if Value = FColor then Exit;
  FColor := Value;
  if IndexOfColor(Value) >= 0 then FFocus := IndexOfColor(Value);
  Invalidate;
  if not (csLoading in ComponentState) then
    Changed;
end;

procedure TW11ColorSwatches.SetInt(Index, Value: Integer);
begin
  if Value < 0 then Value := 0;
  case Index of
    0: begin if Value < 8 then Value := 8; FCellSize := Value; end;
    1: FSpacing := Value;
  end;
  AdjustSize;
  Invalidate;
end;

procedure TW11ColorSwatches.SetShowCustomButton(Value: Boolean);
begin
  FShowCustomButton := Value;
  ListChanged(nil);
end;

procedure TW11ColorSwatches.Changed;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

function TW11ColorSwatches.SwatchCount: Integer;
begin
  Result := Length(FValues);
end;

function TW11ColorSwatches.SwatchColor(Index: Integer): TColor;
begin
  Result := FValues[Index];
end;

function TW11ColorSwatches.IndexOfColor(Value: TColor): Integer;
var
  I: Integer;
begin
  Result := -1;
  if Value = clNone then Exit;
  for I := 0 to High(FValues) do
    if ColorToRGB(FValues[I]) = ColorToRGB(Value) then
    begin
      Result := I;
      Exit;
    end;
end;

function TW11ColorSwatches.CellCount: Integer;
begin
  Result := Length(FValues) + Ord(FShowCustomButton);
end;

function TW11ColorSwatches.ColumnCount: Integer;
begin
  { room round the cells for the ring of the chosen one }
  Result := (ClientWidth - 2 * Scale(4) + Scale(FSpacing)) div (Scale(FCellSize) + Scale(FSpacing));
  if Result < 1 then Result := 1;
end;

function TW11ColorSwatches.CellRect(Index: Integer): TRect;
var
  C, Pitch: Integer;
begin
  C := ColumnCount;
  Pitch := Scale(FCellSize) + Scale(FSpacing);
  Result.Left := Scale(4) + (Index mod C) * Pitch;
  Result.Top := Scale(4) + (Index div C) * Pitch;
  Result.Right := Result.Left + Scale(FCellSize);
  Result.Bottom := Result.Top + Scale(FCellSize);
end;

function TW11ColorSwatches.CanAutoSize(var NewWidth, NewHeight: Integer): Boolean;
var
  Rows: Integer;
begin
  Result := True;
  Rows := (CellCount + ColumnCount - 1) div ColumnCount;
  if Rows < 1 then Rows := 1;
  NewHeight := 2 * Scale(4) + Rows * Scale(FCellSize) + (Rows - 1) * Scale(FSpacing);
end;

procedure TW11ColorSwatches.Resize;
begin
  inherited Resize;
  AdjustSize;
end;

procedure TW11ColorSwatches.ScaleMetrics(M, D: Integer);
begin
  inherited ScaleMetrics(M, D);
  AdjustSize;
end;

function TW11ColorSwatches.PartAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  Result := W11NoPart;
  for I := 0 to CellCount - 1 do
    if PtInRect(CellRect(I), Point(X, Y)) then
    begin
      Result := MakePart(I, 0);
      Exit;
    end;
end;

procedure TW11ColorSwatches.PartClick(Part: Integer);
var
  I: Integer;
begin
  I := PartIndex(Part);
  if (I < 0) or (I >= CellCount) then Exit;
  FFocus := I;
  if I < SwatchCount then
    Color := SwatchColor(I)
  else
    OpenCustom;
  Invalidate;
end;

procedure TW11ColorSwatches.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  Msg.Result := Msg.Result or DLGC_WANTARROWS;
  if (FFlyout <> nil) and FFlyout.Open then
    Msg.Result := Msg.Result or DLGC_WANTALLKEYS;
end;

procedure TW11ColorSwatches.WMKillFocus(var Msg: TWMKillFocus);
begin
  if (FFlyout <> nil) and FFlyout.Open then FFlyout.CloseUp;
  inherited;
end;

procedure TW11ColorSwatches.KeyDown(var Key: Word; Shift: TShiftState);
var
  I: Integer;
begin
  inherited KeyDown(Key, Shift);
  if (FFlyout <> nil) and FFlyout.Open then
  begin
    { the keys go to the open flyout; Enter and Esc close it }
    if Key in [VK_RETURN, VK_ESCAPE] then
      FFlyout.CloseUp
    else if not FFlyout.Core.KeyDown(Key, Shift) then
      Exit;
    Key := 0;
    Exit;
  end;
  I := FFocus;
  case Key of
    VK_LEFT: Dec(I);
    VK_RIGHT: Inc(I);
    VK_UP: Dec(I, ColumnCount);
    VK_DOWN: Inc(I, ColumnCount);
    VK_HOME: I := 0;
    VK_END: I := CellCount - 1;
    VK_RETURN, VK_SPACE:
      begin
        PartClick(MakePart(FFocus, 0));
        Key := 0;
        Exit;
      end;
  else
    Exit;
  end;
  Key := 0;
  if (I < 0) or (I >= CellCount) then Exit;
  FFocus := I;
  { the arrows choose, as in a radio group; the + only takes the focus }
  if I < SwatchCount then Color := SwatchColor(I);
  Invalidate;
end;

procedure TW11ColorSwatches.OpenCustom;
var
  R: TRect;
  S: TSize;
  Pt: TPoint;
  C: TColor;
begin
  if csDesigning in ComponentState then Exit;
  if FFlyout = nil then
  begin
    FFlyout := TW11ColorFlyout.Create(Self);
    FFlyout.Parent := GetParentForm(Self);
    FFlyout.OnClose := FlyoutClosed;
  end;
  if FColor = clNone then C := clWhite else C := FColor;
  FFlyout.Core.OnChange := nil;
  FFlyout.Core.Color := C;
  FFlyout.Core.PreviousColor := C;
  FFlyout.Core.OnChange := FlyoutChange;
  FPicked := False;
  S := FFlyout.SizeFor(Scale(280));
  R := CellRect(CellCount - 1);
  R.TopLeft := ClientToScreen(R.TopLeft);
  R.BottomRight := ClientToScreen(R.BottomRight);
  Pt := DropDownListPos(R, R.Left, S.cx, S.cy);
  FFlyout.ShowAt(Pt.X, Pt.Y, S.cx, S.cy);
end;

procedure TW11ColorSwatches.FlyoutChange(Sender: TObject);
begin
  { the colour follows the flyout as it changes }
  FPicked := True;
  FColor := FFlyout.Core.Color;
  Invalidate;
  Changed;
end;

procedure TW11ColorSwatches.FlyoutClosed(Sender: TObject);
var
  C: TColor;
begin
  if not FPicked then Exit;
  FPicked := False;
  { a new colour joins the custom ones, chosen }
  if IndexOfColor(FColor) < 0 then
  begin
    C := ColorToRGB(FColor);
    FCustomColors.Add(Format('#%.2X%.2X%.2X', [GetRValue(C), GetGValue(C), GetBValue(C)]));
  end;
  FFocus := IndexOfColor(FColor);
  Invalidate;
end;

procedure TW11ColorSwatches.PaintSwatch(P: TW11Painter; Index: Integer; const R: TRect; State: TW11State;
  Chosen: Boolean);
var
  Pal: PW11Palette;
  O: TRect;
begin
  Pal := Palette;
  P.FillRoundRect(R, ScaleF(4), ColorToArgb(SwatchColor(Index)));
  P.StrokeRoundRect(R, ScaleF(4), 1, Pal.CardStroke);
  O := R;
  InflateRect(O, Scale(3), Scale(3));
  if Chosen then
    P.StrokeRoundRect(O, ScaleF(6), ScaleF(2), Pal.TextPrimary)
  else if State in [wsHover, wsPressed] then
    P.StrokeRoundRect(O, ScaleF(6), ScaleF(2), Pal.ControlStrongStroke);
end;

procedure TW11ColorSwatches.PaintCustomButton(P: TW11Painter; const R: TRect; State: TW11State);
var
  C: TW11FrameColors;
begin
  C := W11ButtonColors(Palette^, bkStandard, State);
  W11DrawFrame(P, R, ScaleF(4), C);
  P.Glyph(icoAdd, R, Scale(14), C.Text);
end;

procedure TW11ColorSwatches.PaintContent(P: TW11Painter);
var
  I, Chosen: Integer;
begin
  Chosen := IndexOfColor(FColor);
  for I := 0 to SwatchCount - 1 do
    PaintSwatch(P, I, CellRect(I), PartState(MakePart(I, 0)), I = Chosen);
  if FShowCustomButton then
    PaintCustomButton(P, CellRect(CellCount - 1), PartState(MakePart(CellCount - 1, 0)));
end;

procedure TW11ColorSwatches.PaintFocus(P: TW11Painter);
var
  R: TRect;
begin
  if (FFocus < 0) or (FFocus >= CellCount) then Exit;
  R := CellRect(FFocus);
  InflateRect(R, Scale(3), Scale(3));
  W11DrawFocus(P, R, ScaleF(6), Palette^, Dpi);
end;

end.