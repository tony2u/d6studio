{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Visuals;

{ The pieces Windows 11's controls are made of, drawn without a control: the
  colours of a button kind in a state, the elevated frame, the focus visual, the
  small glyph buttons inside controls (a text box's clear button, an info bar's
  close button), the check mark and the check box, badges, and the icons of
  Segoe Fluent Icons by name.

  Every control of the package draws through these routines, and a control of
  one's own should too: it then looks like the others and follows the theme. }

interface

uses Windows, Classes, StdCtrls, W11Paint, W11Theme;

type
  { The visual state of a control or of a part of it. }
  TW11State = (wsRest, wsHover, wsPressed, wsDisabled);

  { The kinds of buttons of WinUI 3: Button, the accent button, a subtle
    (transparent) button and HyperlinkButton. }
  TW11ButtonKind = (bkStandard, bkAccent, bkSubtle, bkHyperlink);

  { The colours of a framed control: its fill, its border (Stroke all round,
    StrokeBottom along the bottom edge: the elevation) and its text. }
  TW11FrameColors = record
    Fill, Stroke, StrokeBottom, Text: TW11Color;
  end;

  { A glyph of Segoe Fluent Icons (Segoe MDL2 Assets before Windows 11): a code
    point of its private use area. 0 is no icon. }
  TW11Icon = type Word;

  TW11IconName = record
    Name: string;
    Code: TW11Icon;
  end;

const
  { Frequently used icons. W11IconNames lists them by name. }
  icoNone = 0;
  icoGlobalNav = $E700;   icoChevronDown = $E70D; icoChevronUp = $E70E;
  icoChevronLeft = $E76B; icoChevronRight = $E76C; icoEdit = $E70F;
  icoAdd = $E710;         icoCancel = $E711;      icoMore = $E712;
  icoSettings = $E713;    icoMail = $E715;        icoPeople = $E716;
  icoPin = $E718;         icoFilter = $E71C;      icoZoom = $E71E;
  icoLink = $E71B;        icoSearch = $E721;      icoCamera = $E722;
  icoAttach = $E723;      icoSend = $E724;        icoForward = $E72A;
  icoBack = $E72B;        icoRefresh = $E72C;     icoShare = $E72D;
  icoLock = $E72E;        icoFavorite = $E734;    icoFavoriteFill = $E735;
  icoRemove = $E738;      icoCheckMark = $E73E;   icoFullScreen = $E740;
  icoPrint = $E749;       icoUp = $E74A;          icoDown = $E74B;
  icoDelete = $E74D;      icoSave = $E74E;        icoMute = $E74F;
  icoCloud = $E753;       icoVolume = $E767;      icoPlay = $E768;
  icoPause = $E769;       icoStop = $E71A;        icoEmoji = $E76E;
  icoGlobe = $E774;       icoContact = $E77B;     icoPaste = $E77F;
  icoError = $E783;       icoUnlock = $E785;      icoCalendar = $E787;
  icoColor = $E790;       icoRedo = $E7A6;        icoUndo = $E7A7;
  icoView = $E7B3;        icoWarning = $E7BA;     icoFlag = $E7C1;
  icoHome = $E80F;        icoLocation = $E81D;    icoDocument = $E8A5;
  icoFolder = $E8B7;      icoMessage = $E8BD;     icoCut = $E8C6;
  icoCopy = $E8C8;        icoSort = $E8CB;        icoFont = $E8D2;
  icoMusic = $E8D6;       icoOpenFile = $E8E5;    icoTag = $E8EC;
  icoLibrary = $E8F1;     icoList = $E8FD;        icoClear = $E894;
  icoSync = $E895;        icoDownload = $E896;    icoHelp = $E897;
  icoUpload = $E898;      icoAccount = $E910;     icoClock = $E917;
  icoMinimize = $E921;    icoMaximize = $E922;    icoRestore = $E923;
  icoCompleted = $E930;   icoCode = $E943;        icoInfo = $E946;
  icoShield = $EA18;      icoErrorBadge = $EA39;  icoLightbulb = $EA80;
  icoBug = $EBE8;         icoClose = $E8BB;       icoBrightness = $E706;
  icoQuietHours = $E708;  icoPhoto = $E91B;       icoVideo = $E714;
  icoPhone = $E717;       icoWifi = $E701;        icoAccept = $E8FB;
  icoCheckboxFill = $E73B; icoInfoSolid = $F167;  icoBluetooth = $E702;
  { the status marks of InfoBar, drawn on a filled circle (icoStatusCircle) }
  icoStatusCircle = $F136; icoStatusInfo = $F13F;  icoStatusSuccess = $F13E;
  icoStatusWarning = $F13C; icoStatusError = $F13D;

  W11IconNames: array[0..99] of TW11IconName = (
    (Name: 'Accept'; Code: icoAccept), (Name: 'Account'; Code: icoAccount),
    (Name: 'Add'; Code: icoAdd), (Name: 'Attach'; Code: icoAttach),
    (Name: 'Back'; Code: icoBack), (Name: 'Brightness'; Code: icoBrightness),
    (Name: 'Bug'; Code: icoBug), (Name: 'Calendar'; Code: icoCalendar),
    (Name: 'Camera'; Code: icoCamera), (Name: 'Cancel'; Code: icoCancel),
    (Name: 'CheckMark'; Code: icoCheckMark), (Name: 'ChevronDown'; Code: icoChevronDown),
    (Name: 'ChevronLeft'; Code: icoChevronLeft), (Name: 'ChevronRight'; Code: icoChevronRight),
    (Name: 'ChevronUp'; Code: icoChevronUp), (Name: 'Clear'; Code: icoClear),
    (Name: 'Clock'; Code: icoClock), (Name: 'Close'; Code: icoClose),
    (Name: 'Cloud'; Code: icoCloud), (Name: 'Code'; Code: icoCode),
    (Name: 'Color'; Code: icoColor), (Name: 'Completed'; Code: icoCompleted),
    (Name: 'Contact'; Code: icoContact), (Name: 'Copy'; Code: icoCopy),
    (Name: 'Cut'; Code: icoCut), (Name: 'Delete'; Code: icoDelete),
    (Name: 'Document'; Code: icoDocument), (Name: 'Down'; Code: icoDown),
    (Name: 'Download'; Code: icoDownload), (Name: 'Edit'; Code: icoEdit),
    (Name: 'Emoji'; Code: icoEmoji), (Name: 'Error'; Code: icoError),
    (Name: 'ErrorBadge'; Code: icoErrorBadge), (Name: 'StatusError'; Code: icoStatusError),
    (Name: 'Favorite'; Code: icoFavorite), (Name: 'FavoriteFill'; Code: icoFavoriteFill),
    (Name: 'Filter'; Code: icoFilter), (Name: 'Flag'; Code: icoFlag),
    (Name: 'Folder'; Code: icoFolder), (Name: 'Font'; Code: icoFont),
    (Name: 'Forward'; Code: icoForward), (Name: 'FullScreen'; Code: icoFullScreen),
    (Name: 'Globe'; Code: icoGlobe), (Name: 'GlobalNav'; Code: icoGlobalNav),
    (Name: 'Help'; Code: icoHelp), (Name: 'Home'; Code: icoHome),
    (Name: 'Info'; Code: icoInfo), (Name: 'InfoSolid'; Code: icoInfoSolid),
    (Name: 'Library'; Code: icoLibrary), (Name: 'Lightbulb'; Code: icoLightbulb),
    (Name: 'Link'; Code: icoLink), (Name: 'List'; Code: icoList),
    (Name: 'Location'; Code: icoLocation), (Name: 'Lock'; Code: icoLock),
    (Name: 'Mail'; Code: icoMail), (Name: 'Maximize'; Code: icoMaximize),
    (Name: 'Message'; Code: icoMessage), (Name: 'Minimize'; Code: icoMinimize),
    (Name: 'More'; Code: icoMore), (Name: 'Music'; Code: icoMusic),
    (Name: 'Mute'; Code: icoMute), (Name: 'OpenFile'; Code: icoOpenFile),
    (Name: 'Paste'; Code: icoPaste), (Name: 'Pause'; Code: icoPause),
    (Name: 'People'; Code: icoPeople), (Name: 'Phone'; Code: icoPhone),
    (Name: 'Photo'; Code: icoPhoto), (Name: 'Pin'; Code: icoPin),
    (Name: 'Play'; Code: icoPlay), (Name: 'Print'; Code: icoPrint),
    (Name: 'QuietHours'; Code: icoQuietHours), (Name: 'Redo'; Code: icoRedo),
    (Name: 'Refresh'; Code: icoRefresh), (Name: 'Remove'; Code: icoRemove),
    (Name: 'Restore'; Code: icoRestore), (Name: 'Save'; Code: icoSave),
    (Name: 'Search'; Code: icoSearch), (Name: 'Send'; Code: icoSend),
    (Name: 'Settings'; Code: icoSettings), (Name: 'Share'; Code: icoShare),
    (Name: 'Shield'; Code: icoShield), (Name: 'Sort'; Code: icoSort),
    (Name: 'Stop'; Code: icoStop), (Name: 'StatusSuccess'; Code: icoStatusSuccess),
    (Name: 'Sync'; Code: icoSync), (Name: 'Tag'; Code: icoTag),
    (Name: 'Undo'; Code: icoUndo), (Name: 'Unlock'; Code: icoUnlock),
    (Name: 'Up'; Code: icoUp), (Name: 'Upload'; Code: icoUpload),
    (Name: 'Video'; Code: icoVideo), (Name: 'View'; Code: icoView),
    (Name: 'Volume'; Code: icoVolume), (Name: 'Warning'; Code: icoWarning),
    (Name: 'StatusWarning'; Code: icoStatusWarning), (Name: 'Wifi'; Code: icoWifi),
    (Name: 'Zoom'; Code: icoZoom), (Name: 'CheckboxFill'; Code: icoCheckboxFill),
    (Name: 'Bluetooth'; Code: icoBluetooth), (Name: 'None'; Code: icoNone));

{ The colours of a button of Kind in State. }
function W11ButtonColors(const P: TW11Palette; Kind: TW11ButtonKind; State: TW11State): TW11FrameColors;

{ The colours of an input field (TextBox, NumberBox, ComboBox) in State;
  Focused gives the white / dark fill of a field being typed in. }
function W11InputColors(const P: TW11Palette; State: TW11State; Focused: Boolean): TW11FrameColors;

{ A framed control's ground: R filled with C.Fill, its border C.Stroke with
  C.StrokeBottom along the bottom edge, corners of Radius pixels. }
procedure W11DrawFrame(Painter: TW11Painter; const R: TRect; Radius: Single; const C: TW11FrameColors);

{ The focus visual of WinUI 3 on R's edge: a 2 px outer and a 1 px inner ring. }
procedure W11DrawFocus(Painter: TW11Painter; const R: TRect; Radius: Single; const P: TW11Palette;
  Dpi: Integer);

{ A small subtle button inside a control (clear, close, spin, chevron): its
  hover / press ground and Icon in the middle, Size pixels high. }
procedure W11DrawGlyphButton(Painter: TW11Painter; const R: TRect; Icon: TW11Icon; Size: Integer;
  State: TW11State; const P: TW11Palette; Dpi: Integer);

{ The check mark of a check box in R, Width pixels thick, Progress 0..1 of its
  stroke drawn (for the check's animation; 1 is all of it). }
procedure W11DrawCheckMark(Painter: TW11Painter; const R: TRect; Width, Progress: Single; Color: TW11Color);

{ A check box's indicator in R: unchecked, checked (the check mark drawn to Progress, 0..1) or grayed (a
  dash), in the visual state Visual. TW11CheckBox and the list view's check boxes draw with it. }
procedure W11DrawCheckBox(Painter: TW11Painter; const R: TRect; Check: TCheckBoxState; Visual: TW11State;
  Progress: Single; const P: TW11Palette; Dpi: Integer);

{ A radio button's indicator in R: Progress 0 unchecked .. 1 checked (the dot grows), in the visual
  state Visual. TW11RadioButton and TW11RadioButtons draw with it. }
procedure W11DrawRadio(Painter: TW11Painter; const R: TRect; Progress: Single; Visual: TW11State;
  const P: TW11Palette; Dpi: Integer);

{ The colour of text in State: primary, or disabled. }
function W11TextColor(const P: TW11Palette; State: TW11State): TW11Color;

{ White or black text, whichever reads better on the opaque colour Ground. }
function W11TextOnColor(Ground: TW11Color): TW11Color;

const
  { Badge values: none, a dot; 1 and more are counts. }
  W11BadgeNone = -1;
  W11BadgeDot = 0;

{ The size of a badge of Value (WinUI 3's InfoBadge): a 6 px dot, or a pill
  16 px high holding the count (99+ above 99). }
function W11BadgeSize(Value, Dpi: Integer): TSize;

{ A badge of Value centred on (CX, CY), in Fill with its count in TextColor;
  nothing for W11BadgeNone. Returns its rectangle. }
function W11DrawBadge(Painter: TW11Painter; CX, CY, Value: Integer; Fill, TextColor: TW11Color;
  Dpi: Integer): TRect;

{ The code of an icon name of W11IconNames (case-insensitive), or of a
  hexadecimal number ('E710', '$E710'); -1 when neither. }
function W11IconByName(const Name: string): Integer;
{ The name of Icon in W11IconNames, else its code as '$E710'. }
function W11IconName(Icon: TW11Icon): string;

{ A checkerboard in R (rounded by Radius), the ground under translucent colours. }
procedure W11DrawChecker(P: TW11Painter; const R: TRect; Radius: Single; Dpi: Integer);

{ A chip in R: a standard button's frame, the accent's when Chosen, an optional icon at the left and
  Caption, LeftPad and RightPad pixels from its edges (what lies at the right - a remove button -
  is the caller's). Returns the colours used, for what the caller adds. The token box's chips and
  the chip group's. }
function W11DrawChip(P: TW11Painter; const R: TRect; const Caption: WideString; Icon: TW11Icon;
  State: TW11State; Chosen: Boolean; Radius: Single; const Pal: TW11Palette; const Font: TW11FontSpec;
  LeftPad, RightPad, Dpi: Integer): TW11FrameColors;

{ The accent pill that marks a selection, centred on (CX, CY): 16 x 3 px at 96 DPI, upright at the
  side of a row (Vertical) or lying under an item. }
function W11PillRect(CX, CY: Single; Vertical: Boolean; Dpi: Integer): TRect;
procedure W11DrawPill(P: TW11Painter; CX, CY: Single; Vertical: Boolean; Color: TW11Color; Dpi: Integer);

implementation

uses SysUtils;

function W11ButtonColors(const P: TW11Palette; Kind: TW11ButtonKind; State: TW11State): TW11FrameColors;
begin
  with Result do
    case Kind of
      bkAccent:
        begin
          case State of
            wsHover: Fill := P.AccentSecondary;
            wsPressed: Fill := P.AccentTertiary;
            wsDisabled: Fill := P.AccentDisabled;
          else
            Fill := P.Accent;
          end;
          if State in [wsPressed, wsDisabled] then
          begin
            Stroke := 0;
            StrokeBottom := 0;
          end
          else
          begin
            Stroke := $14FFFFFF;
            StrokeBottom := $66000000;
          end;
          case State of
            wsPressed: Text := P.TextOnAccentSecondary;
            wsDisabled: Text := P.TextOnAccentDisabled;
          else
            Text := P.TextOnAccent;
          end;
        end;
      bkSubtle, bkHyperlink:
        begin
          case State of
            wsHover: Fill := P.SubtleFillSecondary;
            wsPressed: Fill := P.SubtleFillTertiary;
          else
            Fill := 0;
          end;
          Stroke := 0;
          StrokeBottom := 0;
          if State = wsDisabled then
            Text := P.TextDisabled
          else if Kind = bkHyperlink then
            if State = wsPressed then
              Text := P.AccentTextSecondary
            else
              Text := P.AccentText
          else if State = wsPressed then
            Text := P.TextSecondary
          else
            Text := P.TextPrimary;
        end;
    else
      begin
        case State of
          wsHover: Fill := P.ControlFillSecondary;
          wsPressed: Fill := P.ControlFillTertiary;
          wsDisabled: Fill := P.ControlFillDisabled;
        else
          Fill := P.ControlFill;
        end;
        Stroke := P.ControlStroke;
        if State in [wsPressed, wsDisabled] then
          StrokeBottom := P.ControlStroke
        else
          StrokeBottom := P.ControlStrokeSecondary;
        case State of
          wsPressed: Text := P.TextSecondary;
          wsDisabled: Text := P.TextDisabled;
        else
          Text := P.TextPrimary;
        end;
      end;
    end;
end;

function W11InputColors(const P: TW11Palette; State: TW11State; Focused: Boolean): TW11FrameColors;
begin
  with Result do
  begin
    if State = wsDisabled then
      Fill := P.ControlFillDisabled
    else if Focused then
      Fill := P.ControlFillInputActive
    else if State = wsHover then
      Fill := P.ControlFillSecondary
    else
      Fill := P.ControlFill;
    Stroke := P.ControlStroke;
    if State = wsDisabled then
      StrokeBottom := P.ControlStroke
    else if Focused then
      StrokeBottom := P.Accent
    else
      StrokeBottom := P.ControlStrongStroke;
    Text := W11TextColor(P, State);
  end;
end;

procedure W11DrawFrame(Painter: TW11Painter; const R: TRect; Radius: Single; const C: TW11FrameColors);
begin
  Painter.FillRoundRect(R, Radius, C.Fill);
  Painter.StrokeRoundRect(R, Radius, 1, C.Stroke);
  if (C.StrokeBottom <> C.Stroke) and (ArgbAlpha(C.StrokeBottom) <> 0) then
  begin
    { the bottom edge: the border once more over the frame's lowest pixel row }
    Painter.Save;
    try
      Painter.ClipRect(Rect(R.Left, R.Bottom - 1, R.Right, R.Bottom));
      Painter.StrokeRoundRect(R, Radius, 1, C.StrokeBottom);
    finally
      Painter.Restore;
    end;
  end;
end;

procedure W11DrawFocus(Painter: TW11Painter; const R: TRect; Radius: Single; const P: TW11Palette;
  Dpi: Integer);
var
  Outer, Inner: Single;
  RI: TRect;
begin
  Outer := 2 * Dpi / 96;
  Inner := Dpi / 96;
  Painter.StrokeRoundRect(R, Radius + Outer, Outer, P.FocusStrokeOuter);
  RI := R;
  InflateRect(RI, -Round(Outer), -Round(Outer));
  Painter.StrokeRoundRect(RI, Radius, Inner, P.FocusStrokeInner);
end;

procedure W11DrawGlyphButton(Painter: TW11Painter; const R: TRect; Icon: TW11Icon; Size: Integer;
  State: TW11State; const P: TW11Palette; Dpi: Integer);
var
  C: TW11FrameColors;
  Color: TW11Color;
begin
  C := W11ButtonColors(P, bkSubtle, State);
  Painter.FillRoundRect(R, 4 * Dpi / 96, C.Fill);
  if State = wsDisabled then
    Color := P.TextDisabled
  else if State = wsPressed then
    Color := P.TextTertiary
  else
    Color := P.TextSecondary;
  Painter.Glyph(Icon, R, Size, Color);
end;

procedure W11DrawCheckMark(Painter: TW11Painter; const R: TRect; Width, Progress: Single; Color: TW11Color);
var
  Pts: array[0..2] of TW11PointF;
  W, H, L1, L2, T: Single;
  N: Integer;
begin
  W := R.Right - R.Left;
  H := R.Bottom - R.Top;
  { the check of Segoe Fluent Icons' CheckMark, as two strokes }
  Pts[0].X := R.Left + W * 0.18; Pts[0].Y := R.Top + H * 0.52;
  Pts[1].X := R.Left + W * 0.40; Pts[1].Y := R.Top + H * 0.74;
  Pts[2].X := R.Left + W * 0.82; Pts[2].Y := R.Top + H * 0.28;
  if Progress >= 1 then
    N := 3
  else
  begin
    L1 := Sqrt(Sqr(Pts[1].X - Pts[0].X) + Sqr(Pts[1].Y - Pts[0].Y));
    L2 := Sqrt(Sqr(Pts[2].X - Pts[1].X) + Sqr(Pts[2].Y - Pts[1].Y));
    T := Progress * (L1 + L2);
    if T <= 0 then Exit;
    if T <= L1 then
    begin
      Pts[1].X := Pts[0].X + (Pts[1].X - Pts[0].X) * T / L1;
      Pts[1].Y := Pts[0].Y + (Pts[1].Y - Pts[0].Y) * T / L1;
      N := 2;
    end
    else
    begin
      T := (T - L1) / L2;
      Pts[2].X := Pts[1].X + (Pts[2].X - Pts[1].X) * T;
      Pts[2].Y := Pts[1].Y + (Pts[2].Y - Pts[1].Y) * T;
      N := 3;
    end;
  end;
  Painter.Polyline(Slice(Pts, N), Width, Color);
end;

procedure W11DrawCheckBox(Painter: TW11Painter; const R: TRect; Check: TCheckBoxState; Visual: TW11State;
  Progress: Single; const P: TW11Palette; Dpi: Integer);
var
  Fill: TW11Color;
  C: TW11FrameColors;
  M: TRect;
  Radius: Single;
begin
  Radius := 4 * Dpi / 96;
  if Check = cbUnchecked then
  begin
    case Visual of
      wsHover: Fill := P.ControlAltFillTertiary;
      wsPressed: Fill := P.ControlAltFillQuarternary;
    else
      Fill := P.ControlAltFillSecondary;
    end;
    Painter.FillRoundRect(R, Radius, Fill);
    if Visual = wsDisabled then
      Painter.StrokeRoundRect(R, Radius, 1, P.ControlStrongStrokeDisabled)
    else
      Painter.StrokeRoundRect(R, Radius, 1, P.ControlStrongStroke);
    Exit;
  end;
  C := W11ButtonColors(P, bkAccent, Visual);
  Painter.FillRoundRect(R, Radius, C.Fill);
  M := R;
  InflateRect(M, -MulDiv(4, Dpi, 96), -MulDiv(4, Dpi, 96));
  if Check = cbGrayed then
    Painter.Line(M.Left + Dpi / 96, (M.Top + M.Bottom) / 2, M.Right - Dpi / 96, (M.Top + M.Bottom) / 2,
      1.5 * Dpi / 96, C.Text)
  else
    W11DrawCheckMark(Painter, M, 1.5 * Dpi / 96, Progress, C.Text);
end;

procedure W11DrawRadio(Painter: TW11Painter; const R: TRect; Progress: Single; Visual: TW11State;
  const P: TW11Palette; Dpi: Integer);
var
  C: TW11FrameColors;
  Fill: TW11Color;
  CX, CY, Dot: Single;
begin
  CX := (R.Left + R.Right) / 2;
  CY := (R.Top + R.Bottom) / 2;
  if Progress = 0 then
  begin
    case Visual of
      wsHover: Fill := P.ControlAltFillTertiary;
      wsPressed: Fill := P.ControlAltFillQuarternary;
    else
      Fill := P.ControlAltFillSecondary;
    end;
    Painter.FillEllipse(R, Fill);
    if Visual = wsDisabled then
      Painter.StrokeEllipse(R, 1, P.ControlStrongStrokeDisabled)
    else
      Painter.StrokeEllipse(R, 1, P.ControlStrongStroke);
    if Visual = wsPressed then
      Painter.FillEllipseF(CX, CY, 5 * Dpi / 96, P.ControlSolidFill);
    Exit;
  end;
  C := W11ButtonColors(P, bkAccent, Visual);
  Painter.FillEllipse(R, C.Fill);
  case Visual of
    wsHover: Dot := 7;
    wsPressed: Dot := 5;
  else
    Dot := 6;
  end;
  { the dot grows from nothing while the check animation plays }
  Painter.FillEllipseF(CX, CY, Dot * Dpi / 96 * Progress, C.Text);
end;

function W11TextColor(const P: TW11Palette; State: TW11State): TW11Color;
begin
  if State = wsDisabled then
    Result := P.TextDisabled
  else
    Result := P.TextPrimary;
end;

function BadgeText(Value: Integer): WideString;
begin
  if Value > 99 then
    Result := '99+'
  else
    Result := IntToStr(Value);
end;

function BadgeFont(Dpi: Integer): TW11FontSpec;
begin
  Result := W11FontSpec(W11TextFontName, MulDiv(11, Dpi, 96), FW_SEMIBOLD);
end;

function W11BadgeSize(Value, Dpi: Integer): TSize;
begin
  if Value < 0 then
  begin
    Result.cx := 0;
    Result.cy := 0;
  end
  else if Value = W11BadgeDot then
  begin
    Result.cx := MulDiv(6, Dpi, 96);
    Result.cy := Result.cx;
  end
  else
  begin
    Result.cy := MulDiv(16, Dpi, 96);
    Result.cx := W11TextExtent(BadgeText(Value), BadgeFont(Dpi)).cx + MulDiv(8, Dpi, 96);
    if Result.cx < Result.cy then Result.cx := Result.cy;
  end;
end;

function W11DrawBadge(Painter: TW11Painter; CX, CY, Value: Integer; Fill, TextColor: TW11Color;
  Dpi: Integer): TRect;
var
  S: TSize;
begin
  S := W11BadgeSize(Value, Dpi);
  Result := Rect(CX - S.cx div 2, CY - S.cy div 2, CX - S.cx div 2 + S.cx, CY - S.cy div 2 + S.cy);
  if Value < 0 then Exit;
  Painter.FillRoundRect(Result, S.cy / 2, Fill);
  if Value > 0 then
    Painter.Text(BadgeText(Value), Result, BadgeFont(Dpi), TextColor, whCenter, wvCenter, []);
end;

function W11TextOnColor(Ground: TW11Color): TW11Color;
begin
  { the perceived brightness of the ground, 0 .. 255 }
  if ((Ground shr 16) and $FF) * 299 + ((Ground shr 8) and $FF) * 587 + (Ground and $FF) * 114 < 140000 then
    Result := $FFFFFFFF
  else
    Result := $E4000000;
end;

function W11IconByName(const Name: string): Integer;
var
  I: Integer;
  S: string;
begin
  for I := Low(W11IconNames) to High(W11IconNames) do
    if AnsiSameText(W11IconNames[I].Name, Name) then
    begin
      Result := W11IconNames[I].Code;
      Exit;
    end;
  S := Trim(Name);
  if (S <> '') and (S[1] = '$') then
    Delete(S, 1, 1);
  Result := StrToIntDef('$' + S, -1);
  if (S = '') or (Result > $FFFF) then
    Result := -1;
end;

function W11IconName(Icon: TW11Icon): string;
var
  I: Integer;
begin
  for I := Low(W11IconNames) to High(W11IconNames) do
    if W11IconNames[I].Code = Icon then
    begin
      Result := W11IconNames[I].Name;
      Exit;
    end;
  Result := '$' + IntToHex(Icon, 4);
end;

procedure W11DrawChecker(P: TW11Painter; const R: TRect; Radius: Single; Dpi: Integer);
var
  X, Y, Cell, Row: Integer;
begin
  Cell := MulDiv(4, Dpi, 96);
  if Cell < 2 then Cell := 2;
  P.Save;
  try
    P.ClipRoundRect(R, Radius);
    P.FillRect(R, $FFFFFFFF);
    Row := 0;
    Y := R.Top;
    while Y < R.Bottom do
    begin
      X := R.Left + (Row and 1) * Cell;
      while X < R.Right do
      begin
        P.FillRect(Rect(X, Y, X + Cell, Y + Cell), $FFCCCCCC);
        Inc(X, Cell * 2);
      end;
      Inc(Y, Cell);
      Inc(Row);
    end;
  finally
    P.Restore;
  end;
end;

function W11DrawChip(P: TW11Painter; const R: TRect; const Caption: WideString; Icon: TW11Icon;
  State: TW11State; Chosen: Boolean; Radius: Single; const Pal: TW11Palette; const Font: TW11FontSpec;
  LeftPad, RightPad, Dpi: Integer): TW11FrameColors;
var
  T: TRect;
begin
  if Chosen then
    Result := W11ButtonColors(Pal, bkAccent, State)
  else
    Result := W11ButtonColors(Pal, bkStandard, State);
  W11DrawFrame(P, R, Radius, Result);
  T := Rect(R.Left + LeftPad, R.Top, R.Right - RightPad, R.Bottom);
  if Icon <> icoNone then
  begin
    P.Glyph(Icon, Rect(T.Left, R.Top, T.Left + MulDiv(16, Dpi, 96), R.Bottom), MulDiv(14, Dpi, 96), Result.Text);
    Inc(T.Left, MulDiv(24, Dpi, 96));
  end;
  P.Text(Caption, T, Font, Result.Text, whLeft, wvCenter, [wtEllipsis]);
end;

function W11PillRect(CX, CY: Single; Vertical: Boolean; Dpi: Integer): TRect;
var
  L, T: Integer;
begin
  L := MulDiv(16, Dpi, 96);
  T := MulDiv(3, Dpi, 96);
  if Vertical then
    Result := Rect(Round(CX - T / 2), Round(CY - L / 2), Round(CX - T / 2) + T, Round(CY - L / 2) + L)
  else
    Result := Rect(Round(CX - L / 2), Round(CY - T / 2), Round(CX - L / 2) + L, Round(CY - T / 2) + T);
end;

procedure W11DrawPill(P: TW11Painter; CX, CY: Single; Vertical: Boolean; Color: TW11Color; Dpi: Integer);
begin
  P.FillRoundRect(W11PillRect(CX, CY, Vertical, Dpi), 1.5 * Dpi / 96, Color);
end;

end.