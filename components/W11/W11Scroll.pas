{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Scroll;

{ Scrolling the Windows 11 way: TW11ScrollBar and TW11Scroller.

  TW11ScrollBar is WinUI 3's scroll bar: a thin line while the mouse is away,
  a track with a thumb and arrows when it comes near (animated). It is a child
  window that paints its parent's ground under it: a control that paints what
  scrolls in PaintSurface (the list view, the tree view) shows through it, as
  WinUI's overlay bar does.

  TW11Scroller is what a scrolling control composes: it owns the vertical bar,
  keeps the offset (scrolled smoothly by a TW11Animation of the control), takes
  the wheel, and calls the control's OnScroll handler at every step. A control
  of one's own scrolls with it like this:

    constructor TMyList.Create(AOwner: TComponent);
    begin
      inherited Create(AOwner);
      FScroller := TW11Scroller.Create(Self, ScrollerScrolled);
    end;

    procedure TMyList.Resize;              // and whenever the content changes
    begin
      inherited Resize;
      FScroller.Update(ContentHeight);
    end;

    function TMyList.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean;
    begin
      Result := FScroller.Wheel(WheelDelta);
    end;

    procedure TMyList.ScrollerScrolled(Sender: TObject);
    begin
      Invalidate;                           // the bar follows: it shows the list under it
    end;

  and paints its content moved up by FScroller.Offset. }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, W11Paint, W11Theme, W11Visuals,
  W11Controls;

type
  TW11ScrollBar = class(TW11Control)
  private
    FKind: TScrollBarKind;
    FMax: Integer;
    FPageSize: Integer;
    FPosition: Integer;
    FSmallChange: Integer;
    FDragOffset: Integer;
    FExpand: TW11Animation;
    FOnChange: TNotifyEvent;
    procedure SetKind(Value: TScrollBarKind);
    procedure SetMax(Value: Integer);
    procedure SetPageSize(Value: Integer);
  protected
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure HotPartChanged(OldPart, NewPart: Integer); override;
    procedure PaintContent(P: TW11Painter); override;
    function ShowsParentSurface: Boolean; override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    { The length of the track (between the arrows) and the thumb's place in it. }
    function TrackRect: TRect;
    function ThumbRect: TRect;
    { The largest position: Max - PageSize. }
    function MaxPosition: Integer;
    { Along the bar: Y for a vertical bar, X for a horizontal one. }
    function Along(X, Y: Integer): Integer;
    procedure Changed; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetPosition(Value: Integer);
    property Position: Integer read FPosition write SetPosition;
  published
    property Kind: TScrollBarKind read FKind write SetKind default sbVertical;
    { The size of the content and of the part shown, in pixels. }
    property Max: Integer read FMax write SetMax default 100;
    property PageSize: Integer read FPageSize write SetPageSize default 10;
    { The step of the arrows, in pixels. }
    property SmallChange: Integer read FSmallChange write FSmallChange default 48;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  TW11Scroller = class
  private
    FOwner: TW11Control;
    FBar: TW11ScrollBar;
    FAnim: TW11Animation;
    FOffset: Integer;
    FContent: Integer;
    FViewport: Integer;
    FOnScroll: TNotifyEvent;
    FSyncing: Boolean;
    procedure BarChange(Sender: TObject);
    procedure AnimStep(Sender: TObject);
    procedure SetOffset(Value: Integer);
  public
    { Scrolls AOwner; OnScroll is called at every step of a scroll. }
    constructor Create(AOwner: TW11Control; OnScroll: TNotifyEvent);
    { The content is ContentSize pixels high, the owner's client height shown
      (or Viewport, when given): the bar shows when they differ, at the owner's
      right edge from Top down (a band of the owner: the navigation view's
      items between its header and footer), and the offset stays in range. }
    procedure Update(ContentSize: Integer; Viewport: Integer = -1; Top: Integer = 0);
    { Scrolls to Offset (animated, unless Animate is False). }
    procedure ScrollTo(Offset: Integer; Animate: Boolean = True);
    procedure ScrollBy(Delta: Integer; Animate: Boolean = True);
    { The wheel: three lines of 16 px a notch (WheelDelta as WM_MOUSEWHEEL
      gives it). True when it scrolled. }
    function Wheel(WheelDelta: Integer): Boolean;
    { Scrolls as little as needed to show Top .. Bottom of the content. }
    procedure EnsureVisible(Top, Bottom: Integer; Animate: Boolean = True);
    { The largest offset. }
    function MaxOffset: Integer;
    { The width the bar takes at the right (for content that must not lie under it). }
    function BarWidth: Integer;
    { The content's offset: the pixels scrolled away at the top. }
    property Offset: Integer read FOffset;
    property ContentSize: Integer read FContent;
    property Bar: TW11ScrollBar read FBar;
  end;

implementation

uses W11Compat;

const
  PartLineUp = 1;
  PartLineDown = 2;
  PartPageUp = 3;
  PartPageDown = 4;
  PartThumb = 5;

{ ---- TW11ScrollBar ---- }

constructor TW11ScrollBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FKind := sbVertical;
  FMax := 100;
  FPageSize := 10;
  FSmallChange := 48;
  FExpand := TW11Animation.Create(Self);
  TabStop := False;
  Width := 12;
  Height := 120;
end;

procedure TW11ScrollBar.SetKind(Value: TScrollBarKind);
begin
  FKind := Value;
  Invalidate;
end;

procedure TW11ScrollBar.SetMax(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FMax := Value;
  SetPosition(FPosition);
  Invalidate;
end;

procedure TW11ScrollBar.SetPageSize(Value: Integer);
begin
  if Value < 1 then Value := 1;
  FPageSize := Value;
  SetPosition(FPosition);
  Invalidate;
end;

function TW11ScrollBar.MaxPosition: Integer;
begin
  Result := FMax - FPageSize;
  if Result < 0 then Result := 0;
end;

procedure TW11ScrollBar.SetPosition(Value: Integer);
begin
  if Value > MaxPosition then Value := MaxPosition;
  if Value < 0 then Value := 0;
  if Value = FPosition then Exit;
  FPosition := Value;
  Invalidate;
end;

procedure TW11ScrollBar.Changed;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

function TW11ScrollBar.Along(X, Y: Integer): Integer;
begin
  if FKind = sbVertical then Result := Y else Result := X;
end;

function TW11ScrollBar.TrackRect: TRect;
var
  A: Integer;
begin
  A := Scale(12);
  if FKind = sbVertical then
    Result := Rect(0, A, ClientWidth, ClientHeight - A)
  else
    Result := Rect(A, 0, ClientWidth - A, ClientHeight);
end;

function TW11ScrollBar.ThumbRect: TRect;
var
  T: TRect;
  Len, Size, Pos: Integer;
begin
  T := TrackRect;
  if FKind = sbVertical then Len := T.Bottom - T.Top else Len := T.Right - T.Left;
  if FMax <= 0 then Size := Len else Size := MulDiv(Len, FPageSize, FMax);
  if Size < Scale(24) then Size := Scale(24);
  if Size > Len then Size := Len;
  if MaxPosition = 0 then Pos := 0 else Pos := MulDiv(Len - Size, FPosition, MaxPosition);
  if FKind = sbVertical then
    Result := Rect(T.Left, T.Top + Pos, T.Right, T.Top + Pos + Size)
  else
    Result := Rect(T.Left + Pos, T.Top, T.Left + Pos + Size, T.Bottom);
end;

function TW11ScrollBar.PartAt(X, Y: Integer): Integer;
var
  T, Th: TRect;
  A: Integer;
begin
  Result := W11NoPart;
  if not PtInRect(ClientRect, Point(X, Y)) then Exit;
  T := TrackRect;
  Th := ThumbRect;
  A := Along(X, Y);
  if A < Along(T.Left, T.Top) then Result := MakePart(-1, PartLineUp)
  else if A >= Along(T.Right, T.Bottom) then Result := MakePart(-1, PartLineDown)
  else if A < Along(Th.Left, Th.Top) then Result := MakePart(-1, PartPageUp)
  else if A >= Along(Th.Right, Th.Bottom) then Result := MakePart(-1, PartPageDown)
  else Result := MakePart(-1, PartThumb);
end;

procedure TW11ScrollBar.PartClick(Part: Integer);
begin
  case PartSub(Part) of
    PartLineUp: SetPosition(FPosition - FSmallChange);
    PartLineDown: SetPosition(FPosition + FSmallChange);
    PartPageUp: SetPosition(FPosition - FPageSize);
    PartPageDown: SetPosition(FPosition + FPageSize);
  else
    Exit;
  end;
  Changed;
end;

procedure TW11ScrollBar.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Th: TRect;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if PressedPart = MakePart(-1, PartThumb) then
  begin
    Th := ThumbRect;
    FDragOffset := Along(X, Y) - Along(Th.Left, Th.Top);
  end;
end;

procedure TW11ScrollBar.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  T, Th: TRect;
  Len, Size: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  if (PressedPart <> MakePart(-1, PartThumb)) or not (ssLeft in Shift) then Exit;
  T := TrackRect;
  Th := ThumbRect;
  if FKind = sbVertical then
  begin
    Len := T.Bottom - T.Top;
    Size := Th.Bottom - Th.Top;
  end
  else
  begin
    Len := T.Right - T.Left;
    Size := Th.Right - Th.Left;
  end;
  if Len > Size then
  begin
    SetPosition(MulDiv(Along(X, Y) - FDragOffset - Along(T.Left, T.Top), MaxPosition, Len - Size));
    Changed;
  end;
end;

procedure TW11ScrollBar.HotPartChanged(OldPart, NewPart: Integer);
begin
  { the bar opens while the mouse is over it, and stays open while its thumb is dragged }
  if (NewPart <> W11NoPart) or (PressedPart <> W11NoPart) then
    FExpand.AnimateTo(1, 100)
  else
    FExpand.AnimateTo(0, 250);
  inherited HotPartChanged(OldPart, NewPart);
end;

function TW11ScrollBar.ShowsParentSurface: Boolean;
begin
  Result := True;
end;

procedure TW11ScrollBar.PaintContent(P: TW11Painter);
var
  Pal: PW11Palette;
  E: Single;
  Th, R: TRect;
  W, X: Single;
  Up, Down: TW11Icon;
begin
  if FMax <= FPageSize then Exit;
  Pal := Palette;
  E := FExpand.Value;
  Th := ThumbRect;
  if E > 0 then
  begin
    { open: the track's ground and the arrows, faded in }
    P.FillRoundRect(ClientRect, ScaleF(6), ArgbFade(Pal.Flyout, Round(230 * E)));
    if FKind = sbVertical then
    begin
      Up := icoChevronUp;
      Down := icoChevronDown;
      P.Glyph(Up, Rect(0, 0, ClientWidth, Scale(12)), Scale(8), ArgbFade(Pal.TextSecondary, Round(255 * E)));
      P.Glyph(Down, Rect(0, ClientHeight - Scale(12), ClientWidth, ClientHeight), Scale(8),
        ArgbFade(Pal.TextSecondary, Round(255 * E)));
    end
    else
    begin
      P.Glyph(icoChevronLeft, Rect(0, 0, Scale(12), ClientHeight), Scale(8),
        ArgbFade(Pal.TextSecondary, Round(255 * E)));
      P.Glyph(icoChevronRight, Rect(ClientWidth - Scale(12), 0, ClientWidth, ClientHeight), Scale(8),
        ArgbFade(Pal.TextSecondary, Round(255 * E)));
    end;
  end;
  { the thumb: a 2 px line at the far edge, 6 px wide in the middle when open }
  W := ScaleF(2) + ScaleF(4) * E;
  if FKind = sbVertical then
  begin
    X := ClientWidth - ScaleF(4) + ((ClientWidth - ScaleF(6)) / 2 - (ClientWidth - ScaleF(4))) * E;
    R := Rect(Round(X), Th.Top, Round(X + W), Th.Bottom);
  end
  else
  begin
    X := ClientHeight - ScaleF(4) + ((ClientHeight - ScaleF(6)) / 2 - (ClientHeight - ScaleF(4))) * E;
    R := Rect(Th.Left, Round(X), Th.Right, Round(X + W));
  end;
  P.FillRoundRect(R, W / 2, Pal.ControlStrongFill);
end;

{ ---- TW11Scroller ---- }

constructor TW11Scroller.Create(AOwner: TW11Control; OnScroll: TNotifyEvent);
begin
  inherited Create;
  FOwner := AOwner;
  FOnScroll := OnScroll;
  FBar := TW11ScrollBar.Create(AOwner);
  FBar.Visible := False;
  FBar.Parent := AOwner;
  FBar.OnChange := BarChange;
  FAnim := TW11Animation.Create(AOwner);
  FAnim.OnStep := AnimStep;
end;

function TW11Scroller.BarWidth: Integer;
begin
  Result := MulDiv(12, GetControlDpi(FOwner), 96);
end;

function TW11Scroller.MaxOffset: Integer;
begin
  Result := FContent - FViewport;
  if Result < 0 then Result := 0;
end;

procedure TW11Scroller.Update(ContentSize: Integer; Viewport: Integer; Top: Integer);
begin
  if Viewport < 0 then Viewport := FOwner.ClientHeight;
  FContent := ContentSize;
  FViewport := Viewport;
  FBar.Visible := ContentSize > Viewport;
  if FBar.Visible then
  begin
    FBar.SetBounds(FOwner.ClientWidth - BarWidth, Top, BarWidth, Viewport);
    FBar.BringToFront;
  end;
  FSyncing := True;
  try
    FBar.Max := ContentSize;
    FBar.PageSize := Viewport;
  finally
    FSyncing := False;
  end;
  if FOffset > MaxOffset then
    ScrollTo(MaxOffset, False);
end;

procedure TW11Scroller.SetOffset(Value: Integer);
begin
  if Value > MaxOffset then Value := MaxOffset;
  if Value < 0 then Value := 0;
  if Value = FOffset then Exit;
  FOffset := Value;
  FSyncing := True;
  try
    FBar.Position := Value;
  finally
    FSyncing := False;
  end;
  if Assigned(FOnScroll) then
    FOnScroll(FOwner);
end;

procedure TW11Scroller.ScrollTo(Offset: Integer; Animate: Boolean);
begin
  if Offset > MaxOffset then Offset := MaxOffset;
  if Offset < 0 then Offset := 0;
  if Animate then
  begin
    FAnim.Jump(FOffset);
    FAnim.AnimateTo(Offset, 150);
    if not FAnim.Running then
      SetOffset(Offset);
  end
  else
  begin
    FAnim.Jump(Offset);
    SetOffset(Offset);
  end;
end;

procedure TW11Scroller.ScrollBy(Delta: Integer; Animate: Boolean);
var
  Base: Integer;
begin
  { successive notches add up while an animation runs }
  if FAnim.Running then Base := Round(FAnim.Target) else Base := FOffset;
  ScrollTo(Base + Delta, Animate);
end;

function TW11Scroller.Wheel(WheelDelta: Integer): Boolean;
begin
  Result := MaxOffset > 0;
  if Result then
    ScrollBy(-MulDiv(WheelDelta, 3 * MulDiv(16, GetControlDpi(FOwner), 96), WHEEL_DELTA));
end;

procedure TW11Scroller.EnsureVisible(Top, Bottom: Integer; Animate: Boolean);
begin
  if Top < FOffset then
    ScrollTo(Top, Animate)
  else if Bottom > FOffset + FViewport then
    ScrollTo(Bottom - FViewport, Animate);
end;

procedure TW11Scroller.BarChange(Sender: TObject);
begin
  if not FSyncing then
    ScrollTo(FBar.Position, False);
end;

procedure TW11Scroller.AnimStep(Sender: TObject);
begin
  SetOffset(Round(FAnim.Value));
end;

end.
