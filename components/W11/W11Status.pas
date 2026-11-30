{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Status;

{ Small status pieces: TW11InfoBadge and TW11PersonPicture.

  TW11InfoBadge is WinUI 3's InfoBadge: a dot or a count in a severity's
  colour, sized to what it shows (W11BadgeSize / W11DrawBadge of W11Visuals,
  which the navigation view's items use too). TW11PersonPicture is WinUI's
  PersonPicture: a round picture, else the initials of DisplayName, else a
  contact glyph, with an optional badge.

  Descendants: override BadgeColors (InfoBadge) for colours of one's own,
  or PaintContent. }

interface

uses Windows, Messages, Classes, Graphics, Controls, W11Paint, W11Theme, W11Visuals, W11Controls;

type
  TW11BadgeSeverity = (bsAttention, bsInformational, bsSuccess, bsCaution, bsCritical);

  TW11InfoBadge = class(TW11Control)
  private
    FValue: Integer;
    FSeverity: TW11BadgeSeverity;
    procedure SetValue(Value: Integer);
    procedure SetSeverity(Value: TW11BadgeSeverity);
  protected
    function CanAutoSize(var NewWidth, NewHeight: Integer): Boolean; override;
    procedure PaintContent(P: TW11Painter); override;
    { The badge's fill and text for its severity. }
    procedure BadgeColors(out Fill, Text: TW11Color); virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property AutoSize default True;
    property Severity: TW11BadgeSeverity read FSeverity write SetSeverity default bsAttention;
    { W11BadgeDot (0) for a dot, a count above it, W11BadgeNone (-1) for nothing. }
    property Value: Integer read FValue write SetValue default W11BadgeDot;
    property OnClick;
  end;

  TW11PersonPicture = class(TW11Control)
  private
    FPicture: TPicture;
    FDisplayName: string;
    FInitials: string;
    FBadge: Integer;
    procedure SetPicture(Value: TPicture);
    procedure SetDisplayName(const Value: string);
    procedure SetInitials(const Value: string);
    procedure SetBadge(Value: Integer);
    procedure PictureChanged(Sender: TObject);
  protected
    procedure PaintContent(P: TW11Painter); override;
    { The initials shown without a picture: Initials, else the first letters
      of DisplayName's first and last words. }
    function InitialsText: string; virtual;
    { The circle the picture lies in. }
    function CircleRect: TRect;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    { A badge at the bottom right: W11BadgeNone (-1), W11BadgeDot (0) or a count. }
    property Badge: Integer read FBadge write SetBadge default W11BadgeNone;
    property DisplayName: string read FDisplayName write SetDisplayName;
    property Initials: string read FInitials write SetInitials;
    property Picture: TPicture read FPicture write SetPicture;
    property SystemFont;
    property OnClick;
  end;

implementation

uses SysUtils;

{ ---- TW11InfoBadge ---- }

constructor TW11InfoBadge.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TabStop := False;
  FValue := W11BadgeDot;
  Width := 16;
  Height := 16;
  AutoSize := True;
end;

procedure TW11InfoBadge.SetValue(Value: Integer);
begin
  if Value < W11BadgeNone then Value := W11BadgeNone;
  FValue := Value;
  AdjustSize;
  Invalidate;
end;

procedure TW11InfoBadge.SetSeverity(Value: TW11BadgeSeverity);
begin
  FSeverity := Value;
  Invalidate;
end;

function TW11InfoBadge.CanAutoSize(var NewWidth, NewHeight: Integer): Boolean;
var
  S: TSize;
begin
  Result := True;
  S := W11BadgeSize(FValue, Dpi);
  if S.cx < 1 then S.cx := 1;
  if S.cy < 1 then S.cy := 1;
  NewWidth := S.cx;
  NewHeight := S.cy;
end;

procedure TW11InfoBadge.BadgeColors(out Fill, Text: TW11Color);
var
  P: PW11Palette;
begin
  P := Palette;
  case FSeverity of
    bsInformational: Fill := P.AttentionIcon;
    bsSuccess: Fill := P.SuccessIcon;
    bsCaution: Fill := P.CautionIcon;
    bsCritical: Fill := P.CriticalIcon;
  else
    Fill := P.Accent;
  end;
  Text := W11TextOnColor(Fill);
end;

procedure TW11InfoBadge.PaintContent(P: TW11Painter);
var
  Fill, Text: TW11Color;
begin
  BadgeColors(Fill, Text);
  W11DrawBadge(P, ClientWidth div 2, ClientHeight div 2, FValue, Fill, Text, Dpi);
end;

{ ---- TW11PersonPicture ---- }

constructor TW11PersonPicture.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TabStop := False;
  FBadge := W11BadgeNone;
  FPicture := TPicture.Create;
  FPicture.OnChange := PictureChanged;
  Width := 96;
  Height := 96;
end;

destructor TW11PersonPicture.Destroy;
begin
  FPicture.Free;
  inherited Destroy;
end;

procedure TW11PersonPicture.SetPicture(Value: TPicture);
begin
  FPicture.Assign(Value);
end;

procedure TW11PersonPicture.PictureChanged(Sender: TObject);
begin
  Invalidate;
end;

procedure TW11PersonPicture.SetDisplayName(const Value: string);
begin
  FDisplayName := Value;
  Invalidate;
end;

procedure TW11PersonPicture.SetInitials(const Value: string);
begin
  FInitials := Value;
  Invalidate;
end;

procedure TW11PersonPicture.SetBadge(Value: Integer);
begin
  if Value < W11BadgeNone then Value := W11BadgeNone;
  FBadge := Value;
  Invalidate;
end;

function TW11PersonPicture.InitialsText: string;
var
  S: string;
  I: Integer;
begin
  Result := FInitials;
  if Result <> '' then Exit;
  S := Trim(FDisplayName);
  if S = '' then Exit;
  Result := AnsiUpperCase(Copy(S, 1, 1));
  I := Length(S);
  while (I > 1) and (S[I - 1] <> ' ') do
    Dec(I);
  if I > 1 then
    Result := Result + AnsiUpperCase(Copy(S, I, 1));
end;

function TW11PersonPicture.CircleRect: TRect;
var
  D: Integer;
begin
  D := ClientWidth;
  if ClientHeight < D then D := ClientHeight;
  Result := Rect((ClientWidth - D) div 2, (ClientHeight - D) div 2, (ClientWidth + D) div 2,
    (ClientHeight + D) div 2);
end;

procedure TW11PersonPicture.PaintContent(P: TW11Painter);
var
  Pal: PW11Palette;
  R: TRect;
  D: Integer;
  S: string;
  F: TW11FontSpec;
begin
  Pal := Palette;
  R := CircleRect;
  D := R.Right - R.Left;
  if (FPicture.Graphic <> nil) and not FPicture.Graphic.Empty then
    P.FillGraphic(FPicture.Graphic, R, True)
  else
  begin
    P.FillEllipse(R, Pal.ControlAltFillQuarternary);
    S := InitialsText;
    if S <> '' then
    begin
      F := TextFont(txBody);
      F.Height := D * 2 div 5;
      F.Weight := FW_SEMIBOLD;
      P.Text(W11Wide(S), R, F, Pal.TextPrimary, whCenter, wvCenter, []);
    end
    else
      P.Glyph(icoContact, R, D * 2 div 5, Pal.TextPrimary);
  end;
  if FBadge <> W11BadgeNone then
    W11DrawBadge(P, R.Right - D div 7, R.Bottom - D div 7, FBadge, Pal.Accent, Pal.TextOnAccent, Dpi);
end;

end.
