{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11StatusBar;

{ TW11StatusBar: the panels at the foot of a window in the Windows 11 look
  (Notepad's status bar): a line above it, the panels' text in the caption
  style, thin dividers between them.

  Panels (TW11StatusPanel) are of three styles:
    spText      Icon and Text, aligned in the panel;
    spProgress  a TW11ProgressBar the status bar makes and places in the panel
                (Position, Max, Indeterminate are handed to it) - the bar's own
                drawing, not a copy of it;
    spControl   Control, any control placed on the status bar (a slider for the
                zoom, a combo box), centred in the panel at its own height.
  A panel is Width pixels wide (at 96 DPI), or as wide as its content
  (AutoSize), or shares what is left with the other Spring panels.
  SimplePanel shows SimpleText alone across the bar.

  Descendants: PaintPanel (a panel's look), PanelContentWidth (what AutoSize
  measures), LayoutPanels (where the panels go), PanelClick. }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, W11Paint, W11Theme, W11Visuals, W11Controls,
  W11Containers, W11Range;

type
  TW11StatusBar = class;

  TW11StatusPanelStyle = (spText, spProgress, spControl);

  TW11StatusPanel = class(TCollectionItem)
  private
    FStyle: TW11StatusPanelStyle;
    FText: string;
    FIcon: TW11Icon;
    FAlignment: TAlignment;
    FWidth: Integer;
    FAutoSize: Boolean;
    FSpring: Boolean;
    FHint: string;
    FControl: TControl;
    FPosition: Integer;
    FMax: Integer;
    FIndeterminate: Boolean;
    FProgress: TW11ProgressBar;
    FRect: TRect;
    procedure SetStyle(Value: TW11StatusPanelStyle);
    procedure SetText(const Value: string);
    procedure SetIcon(Value: TW11Icon);
    procedure SetAlignment(Value: TAlignment);
    procedure SetWidth(Value: Integer);
    procedure SetAutoSize(Value: Boolean);
    procedure SetSpring(Value: Boolean);
    procedure SetControl(Value: TControl);
    procedure SetPosition(Value: Integer);
    procedure SetMax(Value: Integer);
    procedure SetIndeterminate(Value: Boolean);
    { Makes or frees the progress bar of spProgress and hands it the values. }
    procedure UpdateProgress;
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(Collection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    function StatusBar: TW11StatusBar;
    { The panel's rectangle in the status bar's client area. }
    property BoundsRect: TRect read FRect;
    { The progress bar of an spProgress panel, nil otherwise. }
    property ProgressBar: TW11ProgressBar read FProgress;
  published
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    { As wide as its content (text and icon), Width ignored. }
    property AutoSize: Boolean read FAutoSize write SetAutoSize default False;
    { The control an spControl panel holds: a control placed on the status bar. }
    property Control: TControl read FControl write SetControl;
    property Hint: string read FHint write FHint;
    property Icon: TW11Icon read FIcon write SetIcon default icoNone;
    property Indeterminate: Boolean read FIndeterminate write SetIndeterminate default False;
    property Max: Integer read FMax write SetMax default 100;
    property Position: Integer read FPosition write SetPosition default 0;
    { Shares the room the other panels leave with the other Spring panels. }
    property Spring: Boolean read FSpring write SetSpring default False;
    property Style: TW11StatusPanelStyle read FStyle write SetStyle default spText;
    property Text: string read FText write SetText;
    { Pixels at 96 DPI. }
    property Width: Integer read FWidth write SetWidth default 100;
  end;

  TW11StatusPanels = class(TOwnedCollection)
  private
    function GetItem(Index: Integer): TW11StatusPanel;
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    function Add: TW11StatusPanel;
    property Items[Index: Integer]: TW11StatusPanel read GetItem; default;
  end;

  TW11StatusPanelEvent = procedure(Sender: TObject; Panel: TW11StatusPanel) of object;

  TW11StatusBar = class(TW11CustomPanel)
  private
    FPanels: TW11StatusPanels;
    FSimplePanel: Boolean;
    FSimpleText: string;
    FShowSeparators: Boolean;
    FShowTopLine: Boolean;
    FLayingOut: Boolean;
    FOnPanelClick: TW11StatusPanelEvent;
    procedure SetPanels(Value: TW11StatusPanels);
    procedure SetSimplePanel(Value: Boolean);
    procedure SetSimpleText(const Value: string);
    procedure SetShowSeparators(Value: Boolean);
    procedure SetShowTopLine(Value: Boolean);
    procedure CMHintShow(var Msg: TCMHintShow); message CM_HINTSHOW;
  protected
    procedure AlignControls(AControl: TControl; var Rect: TRect); override;
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Resize; override;
    procedure ScaleMetrics(M, D: Integer); override;
    procedure PaintSurface(P: TW11Painter); override;
    procedure PaintContent(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    { Places the panels from left to right (BoundsRect) and moves their
      progress bars and controls into them. }
    procedure LayoutPanels; virtual;
    { The width AutoSize gives Panel: its icon and text with the padding. }
    function PanelContentWidth(Panel: TW11StatusPanel): Integer; virtual;
    { Draws an spText panel (an spProgress / spControl panel's content is a
      control of its own); State is its hover / press state when OnPanelClick
      is set. }
    procedure PaintPanel(P: TW11Painter; Panel: TW11StatusPanel; const R: TRect; State: TW11State); virtual;
    { Panel was clicked: OnPanelClick. }
    procedure PanelClick(Panel: TW11StatusPanel); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property Align default alBottom;
    property Height default 32;
    property Panels: TW11StatusPanels read FPanels write SetPanels;
    property ShowSeparators: Boolean read FShowSeparators write SetShowSeparators default True;
    property ShowTopLine: Boolean read FShowTopLine write SetShowTopLine default True;
    { SimpleText alone across the bar; the panels and their controls hidden. }
    property SimplePanel: Boolean read FSimplePanel write SetSimplePanel default False;
    property SimpleText: string read FSimpleText write SetSimpleText;
    property SystemFont;
    property OnPanelClick: TW11StatusPanelEvent read FOnPanelClick write FOnPanelClick;
  end;

implementation

uses SysUtils;

const
  { the panels' padding at their sides, and the room of a divider, at 96 DPI }
  PanelPadding = 12;

{ ---- TW11StatusPanel ---- }

constructor TW11StatusPanel.Create(Collection: TCollection);
begin
  FWidth := 100;
  FMax := 100;
  inherited Create(Collection);
end;

destructor TW11StatusPanel.Destroy;
begin
  FProgress.Free;
  FProgress := nil;
  inherited Destroy;
end;

procedure TW11StatusPanel.Assign(Source: TPersistent);
var
  S: TW11StatusPanel;
begin
  if Source is TW11StatusPanel then
  begin
    S := TW11StatusPanel(Source);
    FText := S.FText;
    FIcon := S.FIcon;
    FAlignment := S.FAlignment;
    FWidth := S.FWidth;
    FAutoSize := S.FAutoSize;
    FSpring := S.FSpring;
    FHint := S.FHint;
    FPosition := S.FPosition;
    FMax := S.FMax;
    FIndeterminate := S.FIndeterminate;
    FControl := S.FControl;
    SetStyle(S.FStyle);
  end
  else
    inherited Assign(Source);
end;

function TW11StatusPanel.GetDisplayName: string;
begin
  Result := FText;
  if Result = '' then Result := inherited GetDisplayName;
end;

function TW11StatusPanel.StatusBar: TW11StatusBar;
begin
  Result := TW11StatusBar(TW11StatusPanels(Collection).Owner);
end;

procedure TW11StatusPanel.UpdateProgress;
var
  Bar: TW11StatusBar;
begin
  Bar := StatusBar;
  if (FStyle = spProgress) and (Bar <> nil) and not (csDestroying in Bar.ComponentState) then
  begin
    if FProgress = nil then
    begin
      { owned by the status bar, so the form file never holds it }
      FProgress := TW11ProgressBar.Create(Bar);
      FProgress.Parent := Bar;
    end;
    FProgress.Max := FMax;
    FProgress.Position := FPosition;
    FProgress.Indeterminate := FIndeterminate;
  end
  else
  begin
    FProgress.Free;
    FProgress := nil;
  end;
  Changed(False);
end;

procedure TW11StatusPanel.SetStyle(Value: TW11StatusPanelStyle);
begin
  FStyle := Value;
  UpdateProgress;
end;

procedure TW11StatusPanel.SetText(const Value: string);
begin
  FText := Value;
  Changed(False);
end;

procedure TW11StatusPanel.SetIcon(Value: TW11Icon);
begin
  FIcon := Value;
  Changed(False);
end;

procedure TW11StatusPanel.SetAlignment(Value: TAlignment);
begin
  FAlignment := Value;
  Changed(False);
end;

procedure TW11StatusPanel.SetWidth(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FWidth := Value;
  Changed(False);
end;

procedure TW11StatusPanel.SetAutoSize(Value: Boolean);
begin
  FAutoSize := Value;
  Changed(False);
end;

procedure TW11StatusPanel.SetSpring(Value: Boolean);
begin
  FSpring := Value;
  Changed(False);
end;

procedure TW11StatusPanel.SetControl(Value: TControl);
var
  Bar: TW11StatusBar;
begin
  Bar := StatusBar;
  if Value = Bar then Value := nil;
  FControl := Value;
  if (Value <> nil) and (Bar <> nil) then
    Value.FreeNotification(Bar);
  Changed(False);
end;

procedure TW11StatusPanel.SetPosition(Value: Integer);
begin
  FPosition := Value;
  if FProgress <> nil then FProgress.Position := Value;
end;

procedure TW11StatusPanel.SetMax(Value: Integer);
begin
  FMax := Value;
  if FProgress <> nil then FProgress.Max := Value;
end;

procedure TW11StatusPanel.SetIndeterminate(Value: Boolean);
begin
  FIndeterminate := Value;
  if FProgress <> nil then FProgress.Indeterminate := Value;
end;

{ ---- TW11StatusPanels ---- }

function TW11StatusPanels.Add: TW11StatusPanel;
begin
  Result := TW11StatusPanel(inherited Add);
end;

function TW11StatusPanels.GetItem(Index: Integer): TW11StatusPanel;
begin
  Result := TW11StatusPanel(inherited Items[Index]);
end;

procedure TW11StatusPanels.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TW11StatusBar then
    TW11StatusBar(Owner).LayoutPanels;
end;

{ ---- TW11StatusBar ---- }

constructor TW11StatusBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FPanels := TW11StatusPanels.Create(Self, TW11StatusPanel);
  FShowSeparators := True;
  FShowTopLine := True;
  ShowHint := True;
  Align := alBottom;
  Height := 32;
end;

destructor TW11StatusBar.Destroy;
var
  Panels: TW11StatusPanels;
begin
  { nil first: the progress bars freed with their panels notify the status bar }
  Panels := FPanels;
  FPanels := nil;
  Panels.Free;
  inherited Destroy;
end;

procedure TW11StatusBar.Loaded;
var
  I: Integer;
begin
  inherited Loaded;
  for I := 0 to FPanels.Count - 1 do
    FPanels[I].UpdateProgress;
  LayoutPanels;
end;

procedure TW11StatusBar.Notification(AComponent: TComponent; Operation: TOperation);
var
  I: Integer;
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (FPanels <> nil) then
    for I := 0 to FPanels.Count - 1 do
    begin
      if FPanels[I].FControl = AComponent then
        FPanels[I].FControl := nil;
      if FPanels[I].FProgress = AComponent then
        FPanels[I].FProgress := nil;
    end;
end;

procedure TW11StatusBar.SetPanels(Value: TW11StatusPanels);
begin
  FPanels.Assign(Value);
end;

procedure TW11StatusBar.SetSimplePanel(Value: Boolean);
begin
  FSimplePanel := Value;
  LayoutPanels;
end;

procedure TW11StatusBar.SetSimpleText(const Value: string);
begin
  FSimpleText := Value;
  Invalidate;
end;

procedure TW11StatusBar.SetShowSeparators(Value: Boolean);
begin
  FShowSeparators := Value;
  Invalidate;
end;

procedure TW11StatusBar.SetShowTopLine(Value: Boolean);
begin
  FShowTopLine := Value;
  Invalidate;
end;

procedure TW11StatusBar.Resize;
begin
  inherited Resize;
  LayoutPanels;
end;

procedure TW11StatusBar.ScaleMetrics(M, D: Integer);
begin
  inherited ScaleMetrics(M, D);
  LayoutPanels;
end;

procedure TW11StatusBar.AlignControls(AControl: TControl; var Rect: TRect);
begin
  inherited AlignControls(AControl, Rect);
  { the panels' controls go into their panels after the VCL aligned the others }
  if not FLayingOut then LayoutPanels;
end;

function TW11StatusBar.PanelContentWidth(Panel: TW11StatusPanel): Integer;
begin
  Result := W11TextExtent(W11Wide(Panel.Text), TextFont(txCaption)).cx + 2 * Scale(PanelPadding);
  if Panel.Icon <> icoNone then
    Inc(Result, Scale(20));
end;

procedure TW11StatusBar.LayoutPanels;
var
  I, X, Fixed, Springs, Room, Share, W, H: Integer;
  Panel: TW11StatusPanel;
  C: TControl;
  R: TRect;
begin
  if (FPanels = nil) or FLayingOut or (csDestroying in ComponentState) then Exit;
  FLayingOut := True;
  try
    Fixed := 0;
    Springs := 0;
    for I := 0 to FPanels.Count - 1 do
    begin
      Panel := FPanels[I];
      if Panel.Spring then
        Inc(Springs)
      else if Panel.AutoSize and (Panel.Style = spText) then
        Inc(Fixed, PanelContentWidth(Panel))
      else
        Inc(Fixed, Scale(Panel.Width));
    end;
    Room := ClientWidth - Fixed;
    if Room < 0 then Room := 0;
    X := 0;
    for I := 0 to FPanels.Count - 1 do
    begin
      Panel := FPanels[I];
      if Panel.Spring then
      begin
        Share := Room div Springs;
        Dec(Room, Share);
        Dec(Springs);
        W := Share;
      end
      else if Panel.AutoSize and (Panel.Style = spText) then
        W := PanelContentWidth(Panel)
      else
        W := Scale(Panel.Width);
      Panel.FRect := Classes.Rect(X, 0, X + W, ClientHeight);
      Inc(X, W);
      { what the panel holds, inside its padding }
      R := Panel.FRect;
      InflateRect(R, -Scale(PanelPadding), 0);
      C := nil;
      case Panel.Style of
        spProgress: C := Panel.FProgress;
        spControl: C := Panel.FControl;
      end;
      if (Panel.FProgress <> nil) and (Panel.FProgress <> C) then
        Panel.FProgress.Visible := False;
      if (C <> nil) and (C.Parent = Self) then
      begin
        C.Visible := not FSimplePanel and (R.Right > R.Left);
        if C = Panel.FProgress then H := Scale(8) else H := C.Height;
        if H > ClientHeight then H := ClientHeight;
        C.SetBounds(R.Left, (ClientHeight - H) div 2, R.Right - R.Left, H);
      end;
    end;
  finally
    FLayingOut := False;
  end;
  Invalidate;
end;

procedure TW11StatusBar.PaintSurface(P: TW11Painter);
begin
  if FShowTopLine then
    P.FillRect(Classes.Rect(0, 0, ClientWidth, Scale(1)), Palette.Divider);
end;

procedure TW11StatusBar.PaintPanel(P: TW11Painter; Panel: TW11StatusPanel; const R: TRect; State: TW11State);
const
  Aligns: array[TAlignment] of TW11HAlign = (whLeft, whRight, whCenter);
var
  T, G: TRect;
  Color: TW11Color;
  W: Integer;
begin
  if State in [wsHover, wsPressed] then
  begin
    G := R;
    InflateRect(G, -Scale(2), -Scale(4));
    P.FillRoundRect(G, CornerRadius, W11ButtonColors(Palette^, bkSubtle, State).Fill);
  end;
  Color := W11TextColor(Palette^, BodyState);
  T := R;
  InflateRect(T, -Scale(PanelPadding), 0);
  if Panel.Icon <> icoNone then
  begin
    { the icon goes before the text, where the alignment puts the text }
    W := W11TextExtent(W11Wide(Panel.Text), TextFont(txCaption)).cx + Scale(20);
    case Panel.Alignment of
      taRightJustify: if T.Right - W > T.Left then T.Left := T.Right - W;
      taCenter: if W < T.Right - T.Left then T.Left := (T.Left + T.Right - W) div 2;
    end;
    P.Glyph(Panel.Icon, Classes.Rect(T.Left, T.Top, T.Left + Scale(14), T.Bottom), Scale(12), Color);
    Inc(T.Left, Scale(20));
    P.Text(W11Wide(Panel.Text), T, TextFont(txCaption), Color, whLeft, wvCenter, [wtEllipsis]);
  end
  else
    P.Text(W11Wide(Panel.Text), T, TextFont(txCaption), Color, Aligns[Panel.Alignment], wvCenter, [wtEllipsis]);
end;

procedure TW11StatusBar.PaintContent(P: TW11Painter);
var
  I, X, Top, Bottom: Integer;
  Panel: TW11StatusPanel;
  S: TW11State;
  R: TRect;
begin
  if FSimplePanel then
  begin
    R := ClientRect;
    InflateRect(R, -Scale(PanelPadding), 0);
    P.Text(W11Wide(FSimpleText), R, TextFont(txCaption), W11TextColor(Palette^, BodyState), whLeft, wvCenter,
      [wtEllipsis]);
    Exit;
  end;
  Top := (ClientHeight - Scale(16)) div 2;
  Bottom := Top + Scale(16);
  for I := 0 to FPanels.Count - 1 do
  begin
    Panel := FPanels[I];
    if Panel.Style = spText then
    begin
      if Assigned(FOnPanelClick) then S := PartState(MakePart(I, 0)) else S := wsRest;
      PaintPanel(P, Panel, Panel.FRect, S);
    end;
    { a divider after every panel but the last }
    if FShowSeparators and (I < FPanels.Count - 1) and (Panel.FRect.Right > Panel.FRect.Left) then
    begin
      X := Panel.FRect.Right;
      P.FillRect(Classes.Rect(X, Top, X + Scale(1), Bottom), Palette.Divider);
    end;
  end;
end;

function TW11StatusBar.PartAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  Result := W11NoPart;
  if FSimplePanel then Exit;
  for I := 0 to FPanels.Count - 1 do
    if PtInRect(FPanels[I].FRect, Point(X, Y)) then
    begin
      Result := MakePart(I, 0);
      Exit;
    end;
end;

procedure TW11StatusBar.PartClick(Part: Integer);
begin
  if (PartIndex(Part) >= 0) and (PartIndex(Part) < FPanels.Count) then
    PanelClick(FPanels[PartIndex(Part)]);
end;

procedure TW11StatusBar.PanelClick(Panel: TW11StatusPanel);
begin
  if Assigned(FOnPanelClick) then FOnPanelClick(Self, Panel);
end;

procedure TW11StatusBar.CMHintShow(var Msg: TCMHintShow);
var
  I: Integer;
begin
  I := PartIndex(PartAt(Msg.HintInfo.CursorPos.X, Msg.HintInfo.CursorPos.Y));
  if (I >= 0) and (FPanels[I].Hint <> '') then
  begin
    Msg.HintInfo.HintStr := FPanels[I].Hint;
    Msg.HintInfo.CursorRect := FPanels[I].FRect;
  end
  else
    inherited;
end;

end.
