{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Text;

{ TW11TextBlock: text in a style of the Windows 11 type ramp (Caption, Body,
  Subtitle, Title, Display ...), in a colour of the theme. Use it instead of
  TLabel on a form with a backdrop: a TLabel is drawn with GDI, which leaves its
  pixels transparent there.

  Descendants: TW11CustomTextBlock keeps the properties protected; override
  TextColor for colours of one's own. }

interface

uses Windows, Messages, Classes, Graphics, Controls, StdCtrls, W11Paint, W11Theme, W11Visuals,
  W11Controls;

type
  { The theme's text colours. }
  TW11TextColor = (tcPrimary, tcSecondary, tcTertiary, tcDisabled, tcAccent, tcOnAccent);

  TW11CustomTextBlock = class(TW11Control)
  private
    FTextStyle: TW11TextStyle;
    FForeground: TW11TextColor;
    FAlignment: TAlignment;
    FLayout: TTextLayout;
    FWordWrap: Boolean;
    procedure SetTextStyle(Value: TW11TextStyle);
    procedure SetForeground(Value: TW11TextColor);
    procedure SetAlignment(Value: TAlignment);
    procedure SetLayout(Value: TTextLayout);
    procedure SetWordWrap(Value: Boolean);
    procedure CMTextChanged(var Msg: TMessage); message CM_TEXTCHANGED;
  protected
    function CanAutoSize(var NewWidth, NewHeight: Integer): Boolean; override;
    procedure PaintContent(P: TW11Painter); override;
    { The colour the text is drawn in: Foreground's, disabled when the control
      is. }
    function TextColor: TW11Color; virtual;
    property TextStyle: TW11TextStyle read FTextStyle write SetTextStyle default txBody;
    property Foreground: TW11TextColor read FForeground write SetForeground default tcPrimary;
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    property Layout: TTextLayout read FLayout write SetLayout default tlTop;
    property WordWrap: Boolean read FWordWrap write SetWordWrap default False;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TW11TextBlock = class(TW11CustomTextBlock)
  published
    property Alignment;
    property AutoSize;
    property Caption;
    property Font;
    property Foreground;
    property Layout;
    property SystemFont;
    property TextStyle;
    property WordWrap;
    property OnClick;
    property OnDblClick;
  end;

implementation

constructor TW11CustomTextBlock.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csSetCaption];
  FTextStyle := txBody;
  Width := 120;
  Height := 20;
  TabStop := False;
end;

procedure TW11CustomTextBlock.SetTextStyle(Value: TW11TextStyle);
begin
  if Value = FTextStyle then Exit;
  FTextStyle := Value;
  AdjustSize;
  Invalidate;
end;

procedure TW11CustomTextBlock.SetForeground(Value: TW11TextColor);
begin
  FForeground := Value;
  Invalidate;
end;

procedure TW11CustomTextBlock.SetAlignment(Value: TAlignment);
begin
  FAlignment := Value;
  Invalidate;
end;

procedure TW11CustomTextBlock.SetLayout(Value: TTextLayout);
begin
  FLayout := Value;
  Invalidate;
end;

procedure TW11CustomTextBlock.SetWordWrap(Value: Boolean);
begin
  if Value = FWordWrap then Exit;
  FWordWrap := Value;
  AdjustSize;
  Invalidate;
end;

procedure TW11CustomTextBlock.CMTextChanged(var Msg: TMessage);
begin
  inherited;
  AdjustSize;
end;

function TW11CustomTextBlock.CanAutoSize(var NewWidth, NewHeight: Integer): Boolean;
var
  S: TSize;
begin
  Result := True;
  if FWordWrap then
  begin
    S := W11TextExtent(CaptionW, TextFont(FTextStyle), NewWidth);
    NewHeight := S.cy;
  end
  else
  begin
    S := W11TextExtent(CaptionW, TextFont(FTextStyle));
    NewWidth := S.cx + 1;
    NewHeight := S.cy;
  end;
end;

function TW11CustomTextBlock.TextColor: TW11Color;
var
  P: PW11Palette;
begin
  P := Palette;
  if not Enabled then
    Result := P.TextDisabled
  else
    case FForeground of
      tcSecondary: Result := P.TextSecondary;
      tcTertiary: Result := P.TextTertiary;
      tcDisabled: Result := P.TextDisabled;
      tcAccent: Result := P.AccentText;
      tcOnAccent: Result := P.TextOnAccent;
    else
      Result := P.TextPrimary;
    end;
end;

procedure TW11CustomTextBlock.PaintContent(P: TW11Painter);
const
  H: array[TAlignment] of TW11HAlign = (whLeft, whRight, whCenter);
  V: array[TTextLayout] of TW11VAlign = (wvTop, wvCenter, wvBottom);
var
  Flags: TW11TextFlags;
begin
  Flags := [wtEllipsis];
  if FWordWrap then
    Include(Flags, wtWrap);
  P.Text(CaptionW, ClientRect, TextFont(FTextStyle), TextColor, H[FAlignment], V[FLayout], Flags);
end;

end.
