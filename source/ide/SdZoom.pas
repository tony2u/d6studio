{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdZoom;

{ D6 Studio - the views that zoom: the code editor, the form designer, the Diagram tab, the image,
  text and hex editors of the resources. One interface for all of them (ISdZoomView): View | Zoom
  and the zoom bar on the page bar (ZoomBar of SdMain.dfm: its commands), the wheel and the status
  bar use it. The wheel zooms with the key of Environment Options | Preferences | Zoom key held
  ([UI] ZoomKey): Ctrl, Ctrl+Shift, Alt or none; without it the wheel scrolls. The editors' zoom is
  one for every editor (EditorZoom). A picture at a zoom (ZoomPixels) and the pointer at it
  (TSdZoomCursors, ChooseCursorAgain): the form designer's and the Diagram tab's. }

interface

uses
  Windows, Classes, Controls;

type
  TSdZoomLevels = array of Integer;

  { a view that zooms; percentages: 100 the view's own size }
  ISdZoomView = interface
    ['{5B0D7A3C-9E21-4F6B-8C47-2A1D6E9F3B58}']
    function ZoomPercent: Integer;                 // the zoom shown
    function CanZoom(Delta: Integer): Boolean;     // a step in (1) or out (-1) can be taken
    { Delta steps in (> 0) or out; AtPoint: the place at At (screen) stays where it is - the wheel -,
      else the middle of the view }
    procedure ZoomStep(Delta: Integer; AtPoint: Boolean; const At: TPoint);
    procedure ZoomTo(Percent: Integer);            // the nearest zoom the view has; the middle stays
    function CanZoomFit: Boolean;                  // the view can show the whole of itself
    procedure ZoomFit;
  end;

  TSdWheelZoomKey = (wzCtrl, wzCtrlShift, wzAlt, wzNone);

const
  WheelZoomKeyNames: array[TSdWheelZoomKey] of string = ('Ctrl + wheel', 'Ctrl+Shift + wheel',
    'Alt + wheel', 'None (the wheel scrolls)');
  WheelZoomKeyKeys: array[TSdWheelZoomKey] of string = ('Ctrl', 'CtrlShift', 'Alt', 'None');
  { the zoom levels of the form designer, the Diagram tab and the hex editor: the multiples of this,
    per cent (ZoomPercentStep) }
  ZoomStepPercent = 5;

var
  { the key that makes the wheel zoom (LoadWheelZoomKey) }
  WheelZoomKey: TSdWheelZoomKey = wzCtrl;
  { a view's zoom changed by itself (the wheel, a command of its own): the zoom bar and the status
    bar follow (the main form) }
  OnZoomChanged: TNotifyEvent = nil;
  { the editors' zoom changed: every editor takes it (the main form: TSciEdit.ApplyZoom) }
  OnEditorZoom: TNotifyEvent = nil;

{ the wheel zooms with the keys of Shift (a mouse message's; Alt from the keyboard): the zoom key
  held and no other of Ctrl, Shift and Alt - and no mouse button: a turn of the wheel while a
  button is down (a selection dragged) never zooms }
function WheelZooms(Shift: TShiftState): Boolean;
{ ... with the keys of a WM_MOUSEWHEEL (MK_CONTROL, MK_SHIFT, the buttons; Alt from the keyboard) }
function WheelZoomsKeys(Keys: Integer): Boolean;
{ a view zoomed by the wheel: with Alt as the zoom key, the Alt released afterwards must not open
  the menu bar - TakeZoomAlt says so once }
procedure WheelZoomed;
function TakeZoomAlt: Boolean;
{ the wheel with the zoom key held (Zooms: WheelZooms / WheelZoomsKeys said so): View a step per
  whole notch, the place at the screen point At staying where it is - parts of notches add up in
  Acc (UIWheelSteps). True when the wheel zooms, also while a turn is short of a notch }
function ZoomByWheel(const View: ISdZoomView; var Acc: Integer; Zooms: Boolean; WheelDelta: Integer;
  const At: TPoint): Boolean;
{ a step in (Delta > 0) or out from Current stays within Lowest .. Highest }
function CanStepZoom(Current, Delta, Lowest, Highest: Integer): Boolean;
{ Sender's zoom changed (OnZoomChanged) }
procedure ZoomChanged(Sender: TObject);
{ the key of [UI] ZoomKey ('' and unknown names: Ctrl) }
function WheelZoomKeyOf(const Key: string): TSdWheelZoomKey;
procedure LoadWheelZoomKey;
{ the level Delta steps in or out from Current among Levels: a zoom between two levels steps to the
  next one in that direction; the first and the last level are the ends }
function ZoomLevelStep(const Levels: TSdZoomLevels; Current, Delta: Integer): Integer;
{ the zoom Delta steps in (> 0) or out from Current among the multiples of ZoomStepPercent - a
  zoom between two of them (a fitted one) steps to the next one in that direction -, kept within
  Lowest .. Highest }
function ZoomPercentStep(Current, Delta, Lowest, Highest: Integer): Integer;
function ZoomText(Percent: Integer): string;      // '100 %'
{ the code editors' zoom: one for every editor - the files' pages, a text resource's -, kept in the
  settings (Editor Options' Zoom: Scintilla's points added to the font size, -10 .. 20) }
function EditorZoom: ISdZoomView;

{ a picture and the pointer at a zoom: the form designer's and the Diagram tab's }
type
  TZoomPixels = array[0..MaxInt div 8] of Cardinal;
  PZoomPixels = ^TZoomPixels;
  TZoomBlendFunc = function(A, B, W: Cardinal): Cardinal;

  TZoomedCursor = record
    Src, Zoomed: HCURSOR;     // Zoomed 0: the cursor stays as it is (ZoomCursor)
  end;
  TZoomedCursors = array of TZoomedCursor;

  { the pointers a view shows at its zoom - over all of it or a part, its WM_SETCURSOR says - each
    made once per cursor and zoom: area averages of its pixels, in and out, the busy (animated)
    cursors kept as they are }
  TSdZoomCursors = class
  private
    FList: TZoomedCursors;
    FZoom: Integer;
  public
    destructor Destroy; override;
    { Src at Zoom (not 100) shown, set once - set by the window's own WM_SETCURSOR and then replaced,
      the pointer flashed at its own size at every move }
    procedure Show(Src: HCURSOR; Zoom: Integer);
  end;

{ two 32-bit pixels mixed, W / 256 of B }
function ZoomBlend(A, B, W: Cardinal): Cardinal;
{ a zoom above 100 % of the SrcW x SrcH pixels Src: W x H pixels of the zoomed picture from X0, Y0
  on into Dst, rows DstW apart, an area average (Blend: ZoomBlend, or with alpha) }
procedure ZoomPixels(Src: PZoomPixels; SrcW, SrcH, Zoom, X0, Y0, W, H: Integer; Dst: PZoomPixels;
  DstW: Integer; Blend: TZoomBlendFunc);
{ the pointer of the window under the mouse, where it is Within or a window on it, chosen again -
  after a zoom: Windows asks for it only when the mouse moves }
procedure ChooseCursorAgain(Within: HWND);

implementation

uses
  Messages, SysUtils, Math, SdUI, SdSettings, SdEditorOptions;

const
  EditorZoomMin = -10;            // Scintilla's range of points
  EditorZoomMax = 20;

var
  AltZoomed: Boolean;

function WheelZooms(Shift: TShiftState): Boolean;
var
  Keys: TShiftState;
begin
  Result := False;
  if Shift * [ssLeft, ssRight, ssMiddle] <> [] then Exit;
  Keys := Shift * [ssCtrl, ssShift, ssAlt];
  case WheelZoomKey of
    wzCtrl: Result := Keys = [ssCtrl];
    wzCtrlShift: Result := Keys = [ssCtrl, ssShift];
    wzAlt: Result := Keys = [ssAlt];
  else
    Result := False;
  end;
end;

function WheelZoomsKeys(Keys: Integer): Boolean;
const
  MK_XBUTTON1 = $20;
  MK_XBUTTON2 = $40;
var
  Shift: TShiftState;
begin
  Result := False;
  if Keys and (MK_LBUTTON or MK_RBUTTON or MK_MBUTTON or MK_XBUTTON1 or MK_XBUTTON2) <> 0 then Exit;
  Shift := [];
  if Keys and MK_CONTROL <> 0 then Include(Shift, ssCtrl);
  if Keys and MK_SHIFT <> 0 then Include(Shift, ssShift);
  if GetKeyState(VK_MENU) < 0 then Include(Shift, ssAlt);
  Result := WheelZooms(Shift);
end;

procedure WheelZoomed;
begin
  if WheelZoomKey = wzAlt then AltZoomed := True;
end;

function TakeZoomAlt: Boolean;
begin
  Result := AltZoomed;
  AltZoomed := False;
end;

function ZoomByWheel(const View: ISdZoomView; var Acc: Integer; Zooms: Boolean; WheelDelta: Integer;
  const At: TPoint): Boolean;
var
  N: Integer;
begin
  Result := Zooms;
  if not Zooms or (View = nil) then Exit;
  N := UIWheelSteps(Acc, WheelDelta, 1);
  if N = 0 then Exit;
  View.ZoomStep(N, True, At);
  WheelZoomed;
end;

function CanStepZoom(Current, Delta, Lowest, Highest: Integer): Boolean;
begin
  if Delta > 0 then Result := Current < Highest else Result := Current > Lowest;
end;

procedure ZoomChanged(Sender: TObject);
begin
  if Assigned(OnZoomChanged) then OnZoomChanged(Sender);
end;

function WheelZoomKeyOf(const Key: string): TSdWheelZoomKey;
var
  K: TSdWheelZoomKey;
begin
  Result := wzCtrl;
  for K := Low(TSdWheelZoomKey) to High(TSdWheelZoomKey) do
    if SameText(Key, WheelZoomKeyKeys[K]) then Result := K;
end;

procedure LoadWheelZoomKey;
begin
  if Settings <> nil then WheelZoomKey := WheelZoomKeyOf(Settings.ReadString('UI', 'ZoomKey', ''));
end;

function ZoomLevelStep(const Levels: TSdZoomLevels; Current, Delta: Integer): Integer;
var
  I: Integer;
begin
  Result := Current;
  if Length(Levels) = 0 then Exit;
  while Delta > 0 do
  begin
    I := 0;
    while (I <= High(Levels)) and (Levels[I] <= Result) do Inc(I);
    if I > High(Levels) then Break;
    Result := Levels[I];
    Dec(Delta);
  end;
  while Delta < 0 do
  begin
    I := High(Levels);
    while (I >= 0) and (Levels[I] >= Result) do Dec(I);
    if I < 0 then Break;
    Result := Levels[I];
    Inc(Delta);
  end;
end;

function ZoomPercentStep(Current, Delta, Lowest, Highest: Integer): Integer;
begin
  Result := Current;
  while Delta > 0 do
  begin
    Result := (Result div ZoomStepPercent + 1) * ZoomStepPercent;
    Dec(Delta);
  end;
  while Delta < 0 do
  begin
    Result := ((Result + ZoomStepPercent - 1) div ZoomStepPercent - 1) * ZoomStepPercent;
    Inc(Delta);
  end;
  if Result < Lowest then Result := Lowest;
  if Result > Highest then Result := Highest;
end;

function ZoomText(Percent: Integer): string;
begin
  Result := IntToStr(Percent) + ' %';
end;

{ ---------------------------------------------------------------- a zoomed picture and pointer }

type
  TZoomTaps = array of Integer;

{ two 32-bit pixels mixed, W / 256 of B: red and blue in one product, green in another }
function ZoomBlend(A, B, W: Cardinal): Cardinal;
begin
  Result := ((((A and $FF00FF) * (256 - W) + (B and $FF00FF) * W) shr 8) and $FF00FF) or
    ((((A and $FF00) * (256 - W) + (B and $FF00) * W) shr 8) and $FF00);
end;

{ for N pixels of the zoomed picture from D0 on, along a side of Limit pixels: the picture's pixel
  each begins in (Idx) and the part of it, in 256ths, that lies in the next one (Wt; 0: none) - above
  100 % a zoomed pixel covers at most two }
procedure ZoomTaps(D0, N, Limit, Zoom: Integer; var Idx, Wt: TZoomTaps);
var
  K, D, S, E: Integer;
begin
  SetLength(Idx, N);
  SetLength(Wt, N);
  for K := 0 to N - 1 do
  begin
    D := D0 + K;
    S := D * 100 div Zoom;
    E := (D + 1) * 100 - (S + 1) * Zoom;   // the part in the next pixel, in hundredths of a zoomed pixel
    Idx[K] := S;
    if (E > 0) and (S + 1 < Limit) then Wt[K] := E * 256 div 100 else Wt[K] := 0;
  end;
end;

{ the same with their alpha too (premultiplied pixels: a cursor's) }
function ZoomBlendAlpha(A, B, W: Cardinal): Cardinal;
begin
  Result := ZoomBlend(A, B, W) or ((((A shr 24) * (256 - W) + (B shr 24) * W) shr 8) shl 24);
end;

{ a zoom above 100 % of the SrcW x SrcH pixels Src: W x H pixels of the zoomed picture from X0, Y0
  on into Dst, rows DstW apart. Each zoomed pixel takes the colours of the pixels it covers by the
  part of it each covers - an area average: the pixels stay sharp and only where two meet does a
  zoomed pixel mix them (Blend), where HALFTONE blurred every edge by a pixel; a whole multiple
  copies them. The parts follow the pixel's place in the zoomed picture, so a part of it made alone
  is the same as made whole. Each row of Src it needs is scaled across once, then two such rows are
  mixed down per row of Dst. }
procedure ZoomPixels(Src: PZoomPixels; SrcW, SrcH, Zoom, X0, Y0, W, H: Integer; Dst: PZoomPixels;
  DstW: Integer; Blend: TZoomBlendFunc);
var
  J, K, R, A, Wt: Integer;
  XI, XW, YI, YW: TZoomTaps;
  Rows: array[0..1] of array of Cardinal;
  Tags: array[0..1] of Integer;
  Ra, Rb, D: PZoomPixels;

  { the row Row of Src scaled across into Rows[Slot] }
  procedure ScaleRow(Row, Slot: Integer);
  var
    K: Integer;
    S, D: PZoomPixels;
  begin
    S := @Src[Row * SrcW];
    D := @Rows[Slot][0];
    for K := 0 to W - 1 do
      if XW[K] = 0 then D[K] := S[XI[K]]
      else D[K] := Blend(S[XI[K]], S[XI[K] + 1], XW[K]);
    Tags[Slot] := Row;
  end;

begin
  ZoomTaps(X0, W, SrcW, Zoom, XI, XW);
  ZoomTaps(Y0, H, SrcH, Zoom, YI, YW);
  SetLength(Rows[0], W);
  SetLength(Rows[1], W);
  Tags[0] := -1;
  Tags[1] := -1;
  A := 0;
  for J := 0 to H - 1 do
  begin
    R := YI[J];
    if Tags[A] <> R then
      if Tags[1 - A] = R then A := 1 - A else ScaleRow(R, A);
    Ra := @Rows[A][0];
    D := @Dst[J * DstW];
    Wt := YW[J];
    if Wt = 0 then
      Move(Ra^, D^, W * SizeOf(Cardinal))
    else
    begin
      if Tags[1 - A] <> R + 1 then ScaleRow(R + 1, 1 - A);
      Rb := @Rows[1 - A][0];
      for K := 0 to W - 1 do D[K] := Blend(Ra[K], Rb[K], Wt);
    end;
  end;
end;

{ below 100 %: the first and the last of a side's Side pixels that the zoomed pixel D covers }
function CoverFirst(D, Zoom: Integer): Integer;
begin
  Result := D * 100 div Zoom;
end;

function CoverLast(D, Side, Zoom: Integer): Integer;
begin
  Result := Min(Side - 1, ((D + 1) * 100 - 1) div Zoom);
end;

{ a zoom below 100 % of the SrcW x SrcH pixels Src into the W x H pixels Dst: each the average of
  the pixels it covers by the part of it each covers, their alpha too (premultiplied: a cursor's) }
procedure ShrinkPixels(Src: PZoomPixels; SrcW, SrcH, Zoom: Integer; Dst: PZoomPixels; W, H: Integer);
var
  X, Y, SX, SY, WY, Wt, Total, K: Integer;
  Sum: array[0..3] of Integer;
  C: Cardinal;
begin
  for Y := 0 to H - 1 do
    for X := 0 to W - 1 do
    begin
      FillChar(Sum, SizeOf(Sum), 0);
      Total := 0;
      { in hundredths of a zoomed pixel: the source pixel S lies on S * Zoom .. (S + 1) * Zoom }
      for SY := CoverFirst(Y, Zoom) to CoverLast(Y, SrcH, Zoom) do
      begin
        WY := Min((SY + 1) * Zoom, (Y + 1) * 100) - Max(SY * Zoom, Y * 100);
        for SX := CoverFirst(X, Zoom) to CoverLast(X, SrcW, Zoom) do
        begin
          Wt := WY * (Min((SX + 1) * Zoom, (X + 1) * 100) - Max(SX * Zoom, X * 100));
          C := Src[SY * SrcW + SX];
          for K := 0 to 3 do Inc(Sum[K], Integer(C shr (K * 8) and $FF) * Wt);
          Inc(Total, Wt);
        end;
      end;
      C := 0;
      if Total > 0 then
        for K := 0 to 3 do C := C or (Cardinal((Sum[K] + Total div 2) div Total) shl (K * 8));
      Dst[Y * W + X] := C;
    end;
end;

{ the cursor Cur at Zoom (not 100 %; at most 256 px, at least 1), its hot spot on the middle of the
  pixels its own became: an area average of its pixels (ZoomPixels' above 100 %, ShrinkPixels'
  below), or - a black and white cursor that inverts the
  screen somewhere (its AND and XOR bits both set) - its bits taken from the nearest pixel, so it
  still inverts; 0 where it stays as it is: an animated cursor (the busy ones), a coloured one that
  inverts, one that cannot be read }
function ZoomCursor(Cur: HCURSOR; Zoom: Integer): HCURSOR;
var
  Info: TIconInfo;
  BM: Windows.TBitmap;
  BI: TBitmapInfo;
  DC: HDC;
  W, H, W2, H2, X, Y, I, Al, RowBytes: Integer;
  Mono, HasAlpha, Inverts, AndOn, XorOn: Boolean;
  SX, SY, Cls, K: Integer;
  Mask, Color, Pix, Big: array of Cardinal;
  C, AndBit, XorBit: Cardinal;
  MaskBits: array of Byte;
  Bits: PCardinal;
  Ii: TIconInfo;

  { the first and last pixel of the cursor's (W or H long) side that the zoomed one's D2 takes its
    bits from: above 100 % the one its middle lies on, below every one it covers }
  function First(D2, Side: Integer): Integer;
  begin
    if Zoom < 100 then Result := CoverFirst(D2, Zoom)
    else Result := Min(Side - 1, (2 * D2 + 1) * 100 div (2 * Zoom));
  end;

  function Last(D2, Side: Integer): Integer;
  begin
    if Zoom < 100 then Result := CoverLast(D2, Side, Zoom)
    else Result := First(D2, Side);
  end;

  procedure SetBit(Y, X: Integer);
  begin
    MaskBits[Y * RowBytes + X shr 3] := MaskBits[Y * RowBytes + X shr 3] or ($80 shr (X and 7));
  end;

  { the channel in the low byte of V of a pixel of alpha Al premultiplied }
  function Premultiplied(V: Cardinal; Al: Integer): Cardinal;
  begin
    Result := (V and $FF) * Cardinal(Al) div 255;
  end;

  { a premultiplied channel (the low byte of V) of a pixel of alpha Al back to straight }
  function Straight(V: Cardinal; Al: Integer): Cardinal;
  begin
    Result := (V and $FF) * 255 div Cardinal(Al);
    if Result > 255 then Result := 255;
  end;

  function ReadBits(Bmp: HBITMAP; BH: Integer; var Into: array of Cardinal): Boolean;
  begin
    FillChar(BI, SizeOf(BI), 0);
    BI.bmiHeader.biSize := SizeOf(TBitmapInfoHeader);
    BI.bmiHeader.biWidth := W;
    BI.bmiHeader.biHeight := -BH;
    BI.bmiHeader.biPlanes := 1;
    BI.bmiHeader.biBitCount := 32;
    BI.bmiHeader.biCompression := BI_RGB;
    Result := GetDIBits(DC, Bmp, 0, BH, @Into[0], BI, DIB_RGB_COLORS) = BH;
  end;

begin
  Result := 0;
  if (Cur = 0) or (Cur = LoadCursor(0, IDC_WAIT)) or (Cur = LoadCursor(0, IDC_APPSTARTING)) then Exit;
  if not GetIconInfo(Cur, Info) then Exit;
  DC := CreateCompatibleDC(0);
  try
    if GetObject(Info.hbmMask, SizeOf(BM), @BM) = 0 then Exit;
    Mono := Info.hbmColor = 0;
    W := BM.bmWidth;
    H := BM.bmHeight;
    if Mono then H := H div 2;
    if (W <= 0) or (H <= 0) then Exit;
    if Max(W, H) * Zoom div 100 > 256 then Zoom := 25600 div Max(W, H);
    if Zoom = 100 then Exit;
    { the pixels, premultiplied: a black and white cursor's from its AND and XOR bits, a coloured one's
      from its alpha, else from its mask }
    SetLength(Pix, W * H);
    W2 := Max(1, W * Zoom div 100);
    H2 := Max(1, H * Zoom div 100);
    RowBytes := (W2 + 15) div 16 * 2;
    FillChar(Ii, SizeOf(Ii), 0);
    Ii.fIcon := False;
    Ii.xHotspot := Min(W2 - 1, (2 * Integer(Info.xHotspot) + 1) * Zoom div 200);
    Ii.yHotspot := Min(H2 - 1, (2 * Integer(Info.yHotspot) + 1) * Zoom div 200);
    if Mono then
    begin
      SetLength(Mask, W * H * 2);
      if not ReadBits(Info.hbmMask, H * 2, Mask) then Exit;
      Inverts := False;
      for I := 0 to W * H - 1 do
      begin
        AndBit := Mask[I] and $FFFFFF;
        XorBit := Mask[W * H + I] and $FFFFFF;
        if AndBit = 0 then Pix[I] := $FF000000 or XorBit
        else if XorBit = 0 then Pix[I] := 0
        else Inverts := True;
      end;
      { its AND bits over its XOR bits: each pixel the strongest of those it takes them from -
        inverted, black, white, transparent - so a line one pixel wide stays when it shrinks }
      if Inverts then
      begin
        SetLength(MaskBits, RowBytes * H2 * 2);
        FillChar(MaskBits[0], Length(MaskBits), 0);
        for Y := 0 to H2 - 1 do
          for X := 0 to W2 - 1 do
          begin
            Cls := 0;
            for SY := First(Y, H) to Last(Y, H) do
              for SX := First(X, W) to Last(X, W) do
              begin
                AndOn := Mask[SY * W + SX] and $FFFFFF <> 0;
                XorOn := Mask[W * H + SY * W + SX] and $FFFFFF <> 0;
                if AndOn and XorOn then K := 3          // inverted
                else if AndOn then K := 0               // transparent
                else if XorOn then K := 1               // white
                else K := 2;                            // black
                if K > Cls then Cls := K;
              end;
            if Cls in [0, 3] then SetBit(Y, X);         // AND
            if Cls in [1, 3] then SetBit(H2 + Y, X);    // XOR
          end;
        Ii.hbmMask := CreateBitmap(W2, H2 * 2, 1, 1, @MaskBits[0]);
        if Ii.hbmMask <> 0 then
        begin
          Result := CreateIconIndirect(Ii);
          DeleteObject(Ii.hbmMask);
        end;
        Exit;
      end;
    end
    else
    begin
      SetLength(Color, W * H);
      SetLength(Mask, W * H);
      if not ReadBits(Info.hbmColor, H, Color) or not ReadBits(Info.hbmMask, H, Mask) then Exit;
      HasAlpha := False;
      for I := 0 to W * H - 1 do
        if Color[I] shr 24 <> 0 then
        begin
          HasAlpha := True;
          Break;
        end;
      for I := 0 to W * H - 1 do
      begin
        C := Color[I];
        if HasAlpha then
        begin
          Al := C shr 24;
          Pix[I] := (Cardinal(Al) shl 24) or (Premultiplied(C shr 16, Al) shl 16) or
            (Premultiplied(C shr 8, Al) shl 8) or Premultiplied(C, Al);
        end
        else if Mask[I] and $FFFFFF = 0 then Pix[I] := $FF000000 or (C and $FFFFFF)
        else if C and $FFFFFF = 0 then Pix[I] := 0
        else Exit;
      end;
    end;
    SetLength(Big, W2 * H2);
    if Zoom > 100 then ZoomPixels(@Pix[0], W, H, Zoom, 0, 0, W2, H2, @Big[0], W2, ZoomBlendAlpha)
    else ShrinkPixels(@Pix[0], W, H, Zoom, @Big[0], W2, H2);
    { back to straight alpha, and the mask: set where nothing shows }
    SetLength(MaskBits, RowBytes * H2);
    FillChar(MaskBits[0], Length(MaskBits), 0);
    for Y := 0 to H2 - 1 do
      for X := 0 to W2 - 1 do
      begin
        C := Big[Y * W2 + X];
        Al := C shr 24;
        if Al = 0 then
        begin
          Big[Y * W2 + X] := 0;
          SetBit(Y, X);
        end
        else if Al < 255 then
          Big[Y * W2 + X] := (C and $FF000000) or (Straight(C shr 16, Al) shl 16) or
            (Straight(C shr 8, Al) shl 8) or Straight(C, Al);
      end;
    Ii.hbmColor := UICreateDib32(W2, H2, Bits);
    Ii.hbmMask := CreateBitmap(W2, H2, 1, 1, @MaskBits[0]);
    if (Ii.hbmColor <> 0) and (Ii.hbmMask <> 0) then
    begin
      Move(Big[0], Bits^, W2 * H2 * SizeOf(Cardinal));
      GdiFlush;
      Result := CreateIconIndirect(Ii);
    end;
    if Ii.hbmColor <> 0 then DeleteObject(Ii.hbmColor);
    if Ii.hbmMask <> 0 then DeleteObject(Ii.hbmMask);
  finally
    DeleteDC(DC);
    if Info.hbmMask <> 0 then DeleteObject(Info.hbmMask);
    if Info.hbmColor <> 0 then DeleteObject(Info.hbmColor);
  end;
end;

{ the zoomed cursors of List given back - one still shown first replaced by its own }
procedure DestroyZoomedCursors(const List: TZoomedCursors);
var
  I: Integer;
  Cur: HCURSOR;
begin
  Cur := Windows.GetCursor;
  for I := 0 to Length(List) - 1 do
    if List[I].Zoomed <> 0 then
    begin
      if List[I].Zoomed = Cur then Windows.SetCursor(List[I].Src);
      DestroyCursor(List[I].Zoomed);
    end;
end;

destructor TSdZoomCursors.Destroy;
begin
  DestroyZoomedCursors(FList);
  inherited Destroy;
end;

{ Src at Zoom shown, set once: each cursor made at a zoom once (FList; at most 32 kept), one
  that stays as it is too; those of another zoom given back after the new one is shown }
procedure TSdZoomCursors.Show(Src: HCURSOR; Zoom: Integer);
var
  Cur: HCURSOR;
  I, N: Integer;
  Found: Boolean;
  Old: TZoomedCursors;
begin
  Old := nil;
  if (FZoom <> Zoom) or (Length(FList) >= 32) then
  begin
    Old := FList;
    FList := nil;
    FZoom := Zoom;
  end;
  Cur := 0;
  Found := False;
  N := Length(FList);
  for I := 0 to N - 1 do
    if FList[I].Src = Src then
    begin
      Cur := FList[I].Zoomed;
      Found := True;
      Break;
    end;
  if not Found then   // not made yet at this zoom
  begin
    Cur := ZoomCursor(Src, Zoom);
    SetLength(FList, N + 1);
    FList[N].Src := Src;
    FList[N].Zoomed := Cur;
  end;
  if Cur = 0 then Cur := Src;
  if Windows.GetCursor <> Cur then Windows.SetCursor(Cur);
  DestroyZoomedCursors(Old);
end;

{ the pointer of the window under the mouse, where it is Within or a window on it, chosen again:
  Windows asks for it only when the mouse moves - after a zoom the old one stayed until then }
procedure ChooseCursorAgain(Within: HWND);
var
  P: TPoint;
  W: HWND;
  Hit: LRESULT;
begin
  if (Within = 0) or not GetCursorPos(P) then Exit;
  W := WindowFromPoint(P);
  if (W = 0) or ((W <> Within) and not IsChild(Within, W)) then Exit;
  Hit := SendMessage(W, WM_NCHITTEST, 0, MakeLParam(Word(P.X), Word(P.Y)));
  SendMessage(W, WM_SETCURSOR, W, MakeLParam(Word(Hit), WM_MOUSEMOVE));
end;

{ ---------------------------------------------------------------- the editors' zoom }

type
  { one for every editor: no reference counting (a global object) }
  TSdEditorZoom = class(TObject, IInterface, ISdZoomView)
  private
    function FontSize: Integer;
    function PercentOf(Points: Integer): Integer;
    procedure SetPoints(Points: Integer);
  protected
    function QueryInterface(const IID: TGUID; out Obj): HResult; stdcall;
    function _AddRef: Integer; stdcall;
    function _Release: Integer; stdcall;
  public
    function ZoomPercent: Integer;
    function CanZoom(Delta: Integer): Boolean;
    procedure ZoomStep(Delta: Integer; AtPoint: Boolean; const At: TPoint);
    procedure ZoomTo(Percent: Integer);
    function CanZoomFit: Boolean;
    procedure ZoomFit;
  end;

var
  TheEditorZoom: TSdEditorZoom;

function EditorZoom: ISdZoomView;
begin
  if TheEditorZoom = nil then TheEditorZoom := TSdEditorZoom.Create;
  Result := TheEditorZoom;
end;

function TSdEditorZoom.QueryInterface(const IID: TGUID; out Obj): HResult;
begin
  if GetInterface(IID, Obj) then Result := S_OK else Result := E_NOINTERFACE;
end;

function TSdEditorZoom._AddRef: Integer;
begin
  Result := -1;
end;

function TSdEditorZoom._Release: Integer;
begin
  Result := -1;
end;

function TSdEditorZoom.FontSize: Integer;
begin
  Result := EditorOptions.FontSize;
  if Result <= 0 then Result := 10;
end;

{ the font's size with Points added, against the font's size }
function TSdEditorZoom.PercentOf(Points: Integer): Integer;
begin
  Result := Round((FontSize + Points) * 100 / FontSize);
end;

procedure TSdEditorZoom.SetPoints(Points: Integer);
begin
  if Points < EditorZoomMin then Points := EditorZoomMin;
  if Points > EditorZoomMax then Points := EditorZoomMax;
  if Points = EditorOptions.Zoom then Exit;
  EditorOptions.Zoom := Points;
  if Assigned(OnEditorZoom) then OnEditorZoom(nil);
  ZoomChanged(nil);
end;

function TSdEditorZoom.ZoomPercent: Integer;
begin
  Result := PercentOf(EditorOptions.Zoom);
end;

function TSdEditorZoom.CanZoom(Delta: Integer): Boolean;
begin
  Result := CanStepZoom(EditorOptions.Zoom, Delta, EditorZoomMin, EditorZoomMax);
end;

{ a point a step, as Scintilla's own zoom }
procedure TSdEditorZoom.ZoomStep(Delta: Integer; AtPoint: Boolean; const At: TPoint);
begin
  SetPoints(EditorOptions.Zoom + Delta);
end;

procedure TSdEditorZoom.ZoomTo(Percent: Integer);
begin
  SetPoints(Round(FontSize * (Percent - 100) / 100));
end;

function TSdEditorZoom.CanZoomFit: Boolean;
begin
  Result := False;
end;

procedure TSdEditorZoom.ZoomFit;
begin
end;

initialization

finalization
  FreeAndNil(TheEditorZoom);
end.