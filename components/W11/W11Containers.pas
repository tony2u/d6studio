{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Containers;

{ Surfaces and containers: TW11Card, TW11Expander, and TW11InfoBar.

  Class tree:

    TW11Padding            the space between a container's edges and its
                           children (scaled with the DPI).
    TW11CustomPanel        a TW11Control that holds controls: Padding, and
    |                      ContentRect - the client area its children are
    |                      aligned in. Override ContentInsets to keep room of
    |                      one's own (the expander's header); the children paint
    |                      the container's PaintSurface under them.
    +- TW11Card            a rounded surface: a card, a layer, the solid
    |                      background of a page (Surface).
    +- TW11Expander        a header (icon, caption, description, chevron) that
                           opens and closes the content under it, animated.
    TW11InfoBar            a message bar: a severity (its colour and icon), a
                           title, a message, an action button, a close button.
    W11DrawSettingsHeader  the icon, header and description of the expander's
                           and the settings cards' headers (W11Layout). }

interface

uses Windows, Messages, Classes, Graphics, Controls, W11Paint, W11Theme, W11Visuals, W11Controls;

type
  TW11Padding = class(TPersistent)
  private
    FLeft, FTop, FRight, FBottom: Integer;
    FOnChange: TNotifyEvent;
    procedure SetValue(Index, Value: Integer);
  protected
    procedure Changed; virtual;
  public
    constructor Create(ALeft, ATop, ARight, ABottom: Integer);
    procedure Assign(Source: TPersistent); override;
    { Every side scaled by M / D. }
    procedure Scale(M, D: Integer);
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    property Left: Integer index 0 read FLeft write SetValue default 0;
    property Top: Integer index 1 read FTop write SetValue default 0;
    property Right: Integer index 2 read FRight write SetValue default 0;
    property Bottom: Integer index 3 read FBottom write SetValue default 0;
  end;

  TW11CustomPanel = class(TW11Control)
  private
    FPadding: TW11Padding;
    procedure SetPadding(Value: TW11Padding);
    procedure PaddingChanged(Sender: TObject);
  protected
    procedure AdjustClientRect(var Rect: TRect); override;
    procedure ScaleMetrics(M, D: Integer); override;
    { Room the container keeps at its edges besides Padding (none by default). }
    function ContentInsets: TRect; virtual;
    { The area the children are aligned in. }
    function ContentRect: TRect;
    property Padding: TW11Padding read FPadding write SetPadding;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

  { The surfaces of Windows 11: a card, a card of the second level, a layer
    (the content area beside a navigation pane), the solid background of a
    page, or none. }
  TW11Surface = (sfCard, sfCardSecondary, sfLayer, sfSolid, sfTransparent);

  TW11Card = class(TW11CustomPanel)
  private
    FSurface: TW11Surface;
    FRadius: Integer;
    FShowBorder: Boolean;
    procedure SetSurface(Value: TW11Surface);
    procedure SetRadius(Value: Integer);
    procedure SetShowBorder(Value: Boolean);
  protected
    procedure ScaleMetrics(M, D: Integer); override;
    procedure PaintSurface(P: TW11Painter); override;
    function CornerRadius: Single; override;
    { The fill of Surface. }
    function SurfaceColor: TW11Color; virtual;
    { The card - its fill and, with ShowBorder, its stroke - in R: PaintSurface gives the client
      rectangle, a descendant that draws more round the card (a shadow) a smaller one. }
    procedure PaintCardAt(P: TW11Painter; const R: TRect);
  public
    constructor Create(AOwner: TComponent); override;
  published
    property Padding;
    { The corner radius in pixels (8 at 96 DPI; 0: square). }
    property Radius: Integer read FRadius write SetRadius default 8;
    property ShowBorder: Boolean read FShowBorder write SetShowBorder default True;
    property Surface: TW11Surface read FSurface write SetSurface default sfCard;
    property OnClick;
  end;

  TW11Expander = class(TW11CustomPanel)
  private
    FExpanded: Boolean;
    FHeaderHeight: Integer;
    FExpandedHeight: Integer;
    FDescription: string;
    FIcon: TW11Icon;
    FAnim: TW11Animation;
    FOnExpandedChanged: TNotifyEvent;
    procedure SetExpanded(Value: Boolean);
    procedure SetHeaderHeight(Value: Integer);
    procedure SetDescription(const Value: string);
    procedure SetIcon(Value: TW11Icon);
    procedure AnimStep(Sender: TObject);
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure Loaded; override;
    procedure Resize; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure ScaleMetrics(M, D: Integer); override;
    function ContentInsets: TRect; override;
    procedure PaintSurface(P: TW11Painter); override;
    procedure PaintContent(P: TW11Painter); override;
    function FocusRect: TRect; override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    { The header's rectangle. }
    function HeaderRect: TRect;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property Caption;
    property Description: string read FDescription write SetDescription;
    property Expanded: Boolean read FExpanded write SetExpanded default False;
    { The height when open; kept when the open expander is resized. }
    property ExpandedHeight: Integer read FExpandedHeight write FExpandedHeight default 160;
    property HeaderHeight: Integer read FHeaderHeight write SetHeaderHeight default 64;
    property Icon: TW11Icon read FIcon write SetIcon default icoNone;
    property Padding;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnExpandedChanged: TNotifyEvent read FOnExpandedChanged write FOnExpandedChanged;
  end;

  TW11InfoSeverity = (isInformational, isSuccess, isWarning, isError);

  TW11InfoBar = class(TW11Control)
  private
    FSeverity: TW11InfoSeverity;
    FTitle: string;
    FMessage: string;
    FClosable: Boolean;
    FActionCaption: string;
    FOnAction: TNotifyEvent;
    FOnClose: TNotifyEvent;
    procedure SetSeverity(Value: TW11InfoSeverity);
    procedure SetTitle(const Value: string);
    procedure SetMessage(const Value: string);
    procedure SetClosable(Value: Boolean);
    procedure SetActionCaption(const Value: string);
  protected
    procedure PaintContent(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    function CloseRect: TRect;
    function ActionRect: TRect;
    { The severity's colours: the bar's fill and the icon's circle. }
    procedure SeverityColors(out Fill, IconColor: TW11Color; out Icon: TW11Icon); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    { Hides the bar: OnClose. }
    procedure Close;
  published
    property ActionCaption: string read FActionCaption write SetActionCaption;
    property Closable: Boolean read FClosable write SetClosable default True;
    property Message: string read FMessage write SetMessage;
    property Severity: TW11InfoSeverity read FSeverity write SetSeverity default isInformational;
    property SystemFont;
    property Title: string read FTitle write SetTitle;
    property OnAction: TNotifyEvent read FOnAction write FOnAction;
    property OnClose: TNotifyEvent read FOnClose write FOnClose;
  end;

{ A settings header in R of Control: the icon (20 px, none when 0) at R's left,
  the header in the body style and the description under it in the caption
  style (wrapped), centred as a block; colours of State. }
procedure W11DrawSettingsHeader(Control: TW11Control; P: TW11Painter; const R: TRect; Icon: TW11Icon;
  const Header, Description: WideString; State: TW11State);

{ A severity's colours in Pal - the ground of a message of it (Fill), its icon's colour - and its icon:
  the info bar's, the timeline's markers. }
procedure W11SeverityColors(const Pal: TW11Palette; Severity: TW11InfoSeverity; out Fill, IconColor: TW11Color;
  out Icon: TW11Icon);

implementation

uses W11Compat;

type
  TW11HeaderAccess = class(TW11Control);

{ ---- the settings header ---- }

procedure W11DrawSettingsHeader(Control: TW11Control; P: TW11Painter; const R: TRect; Icon: TW11Icon;
  const Header, Description: WideString; State: TW11State);
var
  C: TW11HeaderAccess;
  Pal: PW11Palette;
  X, W, HH, DH, Gap, Top: Integer;
  HF, DF: TW11FontSpec;
  Desc: TW11Color;
begin
  C := TW11HeaderAccess(Control);
  Pal := C.Palette;
  X := R.Left;
  if Icon <> 0 then
  begin
    P.Glyph(Icon, Rect(X, R.Top, X + C.Scale(20), R.Bottom), C.Scale(20), W11TextColor(Pal^, State));
    Inc(X, C.Scale(36));
  end;
  W := R.Right - X;
  if W <= 0 then Exit;
  HF := C.TextFont(txBody);
  DF := C.TextFont(txCaption);
  HH := W11TextExtent(Header, HF).cy;
  if Description <> '' then
  begin
    DH := W11TextExtent(Description, DF, W).cy;
    Gap := C.Scale(2);
  end
  else
  begin
    DH := 0;
    Gap := 0;
  end;
  { the header and the description as one block, centred; the description cut when the row is short }
  if HH + Gap + DH > R.Bottom - R.Top then
    DH := R.Bottom - R.Top - HH - Gap;
  Top := (R.Top + R.Bottom - HH - Gap - DH) div 2;
  P.Text(Header, Rect(X, Top, R.Right, Top + HH), HF, W11TextColor(Pal^, State), whLeft, wvTop, [wtEllipsis]);
  if DH > 0 then
  begin
    if State = wsDisabled then Desc := Pal.TextDisabled else Desc := Pal.TextSecondary;
    P.Text(Description, Rect(X, Top + HH + Gap, R.Right, Top + HH + Gap + DH), DF, Desc, whLeft, wvTop,
      [wtWrap, wtEllipsis]);
  end;
end;

{ ---- TW11Padding ---- }

constructor TW11Padding.Create(ALeft, ATop, ARight, ABottom: Integer);
begin
  inherited Create;
  FLeft := ALeft;
  FTop := ATop;
  FRight := ARight;
  FBottom := ABottom;
end;

procedure TW11Padding.Assign(Source: TPersistent);
begin
  if Source is TW11Padding then
  begin
    FLeft := TW11Padding(Source).Left;
    FTop := TW11Padding(Source).Top;
    FRight := TW11Padding(Source).Right;
    FBottom := TW11Padding(Source).Bottom;
    Changed;
  end
  else
    inherited Assign(Source);
end;

procedure TW11Padding.SetValue(Index, Value: Integer);
begin
  case Index of
    0: FLeft := Value;
    1: FTop := Value;
    2: FRight := Value;
  else
    FBottom := Value;
  end;
  Changed;
end;

procedure TW11Padding.Scale(M, D: Integer);
begin
  FLeft := ScaleDpiValue(FLeft, M, D);
  FTop := ScaleDpiValue(FTop, M, D);
  FRight := ScaleDpiValue(FRight, M, D);
  FBottom := ScaleDpiValue(FBottom, M, D);
  Changed;
end;

procedure TW11Padding.Changed;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

{ ---- TW11CustomPanel ---- }

constructor TW11CustomPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csAcceptsControls] - [csSetCaption];
  FPadding := TW11Padding.Create(0, 0, 0, 0);
  FPadding.OnChange := PaddingChanged;
  Width := 240;
  Height := 160;
  TabStop := False;
end;

destructor TW11CustomPanel.Destroy;
begin
  FPadding.Free;
  inherited Destroy;
end;

procedure TW11CustomPanel.SetPadding(Value: TW11Padding);
begin
  FPadding.Assign(Value);
end;

procedure TW11CustomPanel.PaddingChanged(Sender: TObject);
begin
  Realign;
  Invalidate;
end;

function TW11CustomPanel.ContentInsets: TRect;
begin
  Result := Rect(0, 0, 0, 0);
end;

function TW11CustomPanel.ContentRect: TRect;
var
  I: TRect;
begin
  I := ContentInsets;
  Result := Rect(I.Left + FPadding.Left, I.Top + FPadding.Top, ClientWidth - I.Right - FPadding.Right,
    ClientHeight - I.Bottom - FPadding.Bottom);
end;

procedure TW11CustomPanel.AdjustClientRect(var Rect: TRect);
begin
  inherited AdjustClientRect(Rect);
  Rect := ContentRect;
end;

procedure TW11CustomPanel.ScaleMetrics(M, D: Integer);
begin
  inherited ScaleMetrics(M, D);
  FPadding.Scale(M, D);
end;

{ ---- TW11Card ---- }

constructor TW11Card.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FRadius := 8;
  FShowBorder := True;
end;

procedure TW11Card.ScaleMetrics(M, D: Integer);
begin
  inherited ScaleMetrics(M, D);
  FRadius := ScaleDpiValue(FRadius, M, D);
end;

procedure TW11Card.SetSurface(Value: TW11Surface);
begin
  FSurface := Value;
  InvalidateTree;
end;

procedure TW11Card.SetRadius(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FRadius := Value;
  InvalidateTree;
end;

procedure TW11Card.SetShowBorder(Value: Boolean);
begin
  FShowBorder := Value;
  Invalidate;
end;

function TW11Card.CornerRadius: Single;
begin
  Result := FRadius;
end;

function TW11Card.SurfaceColor: TW11Color;
var
  P: PW11Palette;
begin
  P := Palette;
  case FSurface of
    sfCardSecondary: Result := P.CardBackgroundSecondary;
    sfLayer: Result := P.LayerFill;
    sfSolid: Result := P.SolidBackgroundTertiary;
    sfTransparent: Result := 0;
  else
    Result := P.CardBackground;
  end;
end;

procedure TW11Card.PaintCardAt(P: TW11Painter; const R: TRect);
begin
  P.FillRoundRect(R, CornerRadius, SurfaceColor);
  if FShowBorder and (FSurface <> sfTransparent) then
    P.StrokeRoundRect(R, CornerRadius, 1, Palette.CardStroke);
end;

procedure TW11Card.PaintSurface(P: TW11Painter);
begin
  PaintCardAt(P, ClientRect);
end;

{ ---- TW11Expander ---- }

constructor TW11Expander.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csSetCaption];
  FHeaderHeight := 64;
  FExpandedHeight := 160;
  FAnim := TW11Animation.Create(Self);
  FAnim.OnStep := AnimStep;
  Width := 400;
  Height := FHeaderHeight;
  TabStop := True;
end;

procedure TW11Expander.Loaded;
begin
  inherited Loaded;
  FAnim.Jump(Ord(FExpanded));
  AnimStep(nil);
end;

procedure TW11Expander.ScaleMetrics(M, D: Integer);
begin
  inherited ScaleMetrics(M, D);
  FHeaderHeight := ScaleDpiValue(FHeaderHeight, M, D);
  FExpandedHeight := ScaleDpiValue(FExpandedHeight, M, D);
end;

procedure TW11Expander.Resize;
begin
  inherited Resize;
  { the user's height of the open expander is the one it opens to }
  if FExpanded and not FAnim.Running and not (csLoading in ComponentState) and
    (Height > FHeaderHeight) then
    FExpandedHeight := Height;
end;

procedure TW11Expander.AnimStep(Sender: TObject);
begin
  if csLoading in ComponentState then Exit;
  Height := FHeaderHeight + Round((FExpandedHeight - FHeaderHeight) * FAnim.Value);
end;

procedure TW11Expander.SetExpanded(Value: Boolean);
begin
  if Value = FExpanded then Exit;
  FExpanded := Value;
  if csLoading in ComponentState then Exit;
  FAnim.AnimateTo(Ord(Value), 250, weEaseInOut);
  AnimStep(nil);
  Invalidate;
  if Assigned(FOnExpandedChanged) then
    FOnExpandedChanged(Self);
end;

procedure TW11Expander.SetHeaderHeight(Value: Integer);
begin
  FHeaderHeight := Value;
  Realign;
  AnimStep(nil);
end;

procedure TW11Expander.SetDescription(const Value: string);
begin
  FDescription := Value;
  Invalidate;
end;

procedure TW11Expander.SetIcon(Value: TW11Icon);
begin
  FIcon := Value;
  Invalidate;
end;

procedure TW11Expander.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  Msg.Result := Msg.Result or DLGC_WANTCHARS;
end;

procedure TW11Expander.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if Key in [VK_SPACE, VK_RETURN] then
  begin
    Expanded := not Expanded;
    Key := 0;
  end;
end;

function TW11Expander.ContentInsets: TRect;
begin
  Result := Rect(0, FHeaderHeight, 0, 0);
end;

function TW11Expander.HeaderRect: TRect;
begin
  Result := Rect(0, 0, ClientWidth, FHeaderHeight);
end;

function TW11Expander.FocusRect: TRect;
begin
  Result := HeaderRect;
end;

function TW11Expander.PartAt(X, Y: Integer): Integer;
begin
  if PtInRect(HeaderRect, Point(X, Y)) then
    Result := MakePart(-1, 1)
  else
    Result := W11NoPart;
end;

procedure TW11Expander.PartClick(Part: Integer);
begin
  if Part = MakePart(-1, 1) then
    Expanded := not Expanded;
end;

procedure TW11Expander.PaintSurface(P: TW11Painter);
var
  Pal: PW11Palette;
  H: TRect;
  R: Single;
  Open: Boolean;
  Fill: TW11Color;
begin
  Pal := Palette;
  R := CornerRadius;
  H := HeaderRect;
  Open := ClientHeight > H.Bottom;
  if Open then
  begin
    { the content under the header }
    P.FillRoundRect(ClientRect, R, Pal.CardBackgroundSecondary);
    P.StrokeRoundRect(ClientRect, R, 1, Pal.CardStroke);
  end;
  case PartState(MakePart(-1, 1)) of
    wsHover: Fill := Pal.ControlFillSecondary;
    wsPressed: Fill := Pal.ControlFillTertiary;
  else
    Fill := Pal.CardBackground;
  end;
  if Open then
  begin
    P.FillRoundRect(H, R, R, 0, 0, Fill);
    P.StrokeRoundRect(H, R, R, 0, 0, 1, Pal.CardStroke);
  end
  else
  begin
    P.FillRoundRect(H, R, Fill);
    P.StrokeRoundRect(H, R, 1, Pal.CardStroke);
  end;
end;

procedure TW11Expander.PaintContent(P: TW11Painter);
var
  Pal: PW11Palette;
  H, B: TRect;
  CY: Integer;
  S: TW11State;
  Chevron: TW11Icon;
begin
  Pal := Palette;
  H := HeaderRect;
  S := PartState(MakePart(-1, 1));
  CY := (H.Top + H.Bottom) div 2;
  W11DrawSettingsHeader(Self, P, Rect(Scale(16), H.Top + Scale(8), H.Right - Scale(56), H.Bottom - Scale(8)), FIcon,
    CaptionW, W11Wide(FDescription), S);
  if FExpanded then Chevron := icoChevronUp else Chevron := icoChevronDown;
  B := Rect(H.Right - Scale(48), CY - Scale(16), H.Right - Scale(16), CY + Scale(16));
  W11DrawGlyphButton(P, B, Chevron, Scale(12), S, Pal^, Dpi);
end;

{ ---- TW11InfoBar ---- }

constructor TW11InfoBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FClosable := True;
  Width := 480;
  Height := 48;
  TabStop := False;
end;

procedure TW11InfoBar.SetSeverity(Value: TW11InfoSeverity);
begin
  FSeverity := Value;
  Invalidate;
end;

procedure TW11InfoBar.SetTitle(const Value: string);
begin
  FTitle := Value;
  Invalidate;
end;

procedure TW11InfoBar.SetMessage(const Value: string);
begin
  FMessage := Value;
  Invalidate;
end;

procedure TW11InfoBar.SetClosable(Value: Boolean);
begin
  FClosable := Value;
  Invalidate;
end;

procedure TW11InfoBar.SetActionCaption(const Value: string);
begin
  FActionCaption := Value;
  Invalidate;
end;

procedure TW11InfoBar.Close;
begin
  Visible := False;
  if Assigned(FOnClose) then
    FOnClose(Self);
end;

function TW11InfoBar.CloseRect: TRect;
var
  CY: Integer;
begin
  if not FClosable then
  begin
    Result := Rect(ClientWidth - Scale(8), 0, ClientWidth - Scale(8), 0);
    Exit;
  end;
  CY := ClientHeight div 2;
  Result := Rect(ClientWidth - Scale(44), CY - Scale(16), ClientWidth - Scale(12), CY + Scale(16));
end;

function TW11InfoBar.ActionRect: TRect;
var
  W, CY: Integer;
begin
  if FActionCaption = '' then
  begin
    Result := Rect(CloseRect.Left, 0, CloseRect.Left, 0);
    Exit;
  end;
  W := W11TextExtent(W11Wide(FActionCaption), TextFont(txBody)).cx + Scale(24);
  CY := ClientHeight div 2;
  Result := Rect(CloseRect.Left - Scale(8) - W, CY - Scale(16), CloseRect.Left - Scale(8), CY + Scale(16));
end;

function TW11InfoBar.PartAt(X, Y: Integer): Integer;
begin
  if (FActionCaption <> '') and PtInRect(ActionRect, Point(X, Y)) then
    Result := MakePart(-1, 1)
  else if FClosable and PtInRect(CloseRect, Point(X, Y)) then
    Result := MakePart(-1, 2)
  else
    Result := W11NoPart;
end;

procedure TW11InfoBar.PartClick(Part: Integer);
begin
  if Part = MakePart(-1, 1) then
  begin
    if Assigned(FOnAction) then
      FOnAction(Self);
  end
  else if Part = MakePart(-1, 2) then
    Close;
end;

procedure W11SeverityColors(const Pal: TW11Palette; Severity: TW11InfoSeverity; out Fill, IconColor: TW11Color;
  out Icon: TW11Icon);
begin
  case Severity of
    isSuccess:
      begin Fill := Pal.SuccessBackground; IconColor := Pal.SuccessIcon; Icon := icoStatusSuccess; end;
    isWarning:
      begin Fill := Pal.CautionBackground; IconColor := Pal.CautionIcon; Icon := icoStatusWarning; end;
    isError:
      begin Fill := Pal.CriticalBackground; IconColor := Pal.CriticalIcon; Icon := icoStatusError; end;
  else
    begin Fill := Pal.AttentionBackground; IconColor := Pal.AttentionIcon; Icon := icoStatusInfo; end;
  end;
end;

procedure TW11InfoBar.SeverityColors(out Fill, IconColor: TW11Color; out Icon: TW11Icon);
begin
  W11SeverityColors(Palette^, FSeverity, Fill, IconColor, Icon);
end;

procedure TW11InfoBar.PaintContent(P: TW11Painter);
var
  Pal: PW11Palette;
  Fill, IconColor: TW11Color;
  Icon: TW11Icon;
  X, CY, TitleW, Right: Integer;
  IR, AR: TRect;
  C: TW11FrameColors;
begin
  Pal := Palette;
  SeverityColors(Fill, IconColor, Icon);
  P.FillRoundRect(ClientRect, CornerRadius, Fill);
  P.StrokeRoundRect(ClientRect, CornerRadius, 1, Pal.CardStroke);
  CY := ClientHeight div 2;
  X := Scale(16);
  IR := Rect(X, CY - Scale(8), X + Scale(16), CY + Scale(8));
  P.FillEllipse(IR, IconColor);
  P.Glyph(Icon, IR, Scale(16), Pal.TextOnAccent);
  Inc(X, Scale(32));
  Right := ActionRect.Left - Scale(8);
  TitleW := 0;
  if FTitle <> '' then
  begin
    TitleW := W11TextExtent(W11Wide(FTitle), TextFont(txBodyStrong)).cx;
    P.Text(W11Wide(FTitle), Rect(X, 0, Right, ClientHeight), TextFont(txBodyStrong), Pal.TextPrimary,
      whLeft, wvCenter, [wtEllipsis]);
    Inc(TitleW, Scale(12));
  end;
  if X + TitleW < Right then
    P.Text(W11Wide(FMessage), Rect(X + TitleW, 0, Right, ClientHeight), TextFont(txBody), Pal.TextPrimary,
      whLeft, wvCenter, [wtEllipsis]);
  if FActionCaption <> '' then
  begin
    AR := ActionRect;
    C := W11ButtonColors(Pal^, bkStandard, PartState(MakePart(-1, 1)));
    W11DrawFrame(P, AR, CornerRadius, C);
    P.Text(W11Wide(FActionCaption), AR, TextFont(txBody), C.Text, whCenter, wvCenter, [wtEllipsis]);
  end;
  if FClosable then
    W11DrawGlyphButton(P, CloseRect, icoCancel, Scale(12), PartState(MakePart(-1, 2)), Pal^, Dpi);
end;

end.
