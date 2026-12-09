{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Flyouts;

{ Flyouts and in-app notifications: TW11Flyout and TW11Notification.

  Class tree, and what to override in a descendant:

    TW11Flyout             WinUI's Flyout: Content (a control designed on the
    |                      form) shown in a flyout beside Target; light dismiss
    |                      (a click outside, Esc). FlyoutFormClass makes the
    |                      window; PlaceFlyout puts it beside the target;
    |                      DoOpening / DoOpened / DoClosed raise the events.
    TW11FlyoutForm         the flyout's window: a borderless form owned by the
    |                      target's form, rounded, with a shadow - a form, so
    |                      that the content's edits take the keyboard. Its
    |                      Surface (TW11FlyoutSurface) paints the flyout's
    |                      colours and border.
    TW11Notification       in-app notifications (toasts) for a form: Show
    |                      makes a TW11NotificationBar at a corner of the
    |                      form's client area, sliding in; several stack, the
    |                      newest at the corner; each closes itself after
    |                      Duration. CreateBar makes a bar (override it for a
    |                      bar of one's own), LayoutBars stacks them.
    TW11NotificationBar    one notification: a TW11InfoBar (title, message,
                           severity, action, close button) on the flyout's
                           opaque ground, with an icon of its own when Icon is
                           set; it waits while the mouse is over it.

  The notification bars are child windows of the form, in front of the other
  controls; the flyout's window is a separate form. }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, ExtCtrls, W11Paint, W11Theme, W11Visuals,
  W11Controls, W11Containers;

const
  { Posted to a flyout's window that lost the activation: its flyout hides. }
  CM_W11FLYOUTDISMISS = CM_BASE + $0722;

type
  { Where a flyout goes from its target: the side that fits (in the order
    bottom, top, right, left), that side, or centred on the target's form. }
  TW11FlyoutPlacement = (fpAuto, fpTop, fpBottom, fpLeft, fpRight, fpFull);

  { The ground of a flyout: the flyout colour, its border with rounded corners. }
  TW11FlyoutSurface = class(TW11CustomPanel)
  protected
    procedure PaintSurface(P: TW11Painter); override;
    procedure ThemeChanged(ModeChanged: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TW11Flyout = class;

  TW11FlyoutForm = class(TW11OwnedForm)
  private
    FFlyout: TW11Flyout;
    FSurface: TW11FlyoutSurface;
    procedure WMActivate(var Msg: TWMActivate); message WM_ACTIVATE;
    procedure CMW11FlyoutDismiss(var Msg: TMessage); message CM_W11FLYOUTDISMISS;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { The padding round the content, in pixels at the surface's DPI. }
    function ContentPadding: Integer; virtual;
  public
    constructor CreateFor(AFlyout: TW11Flyout; AOwnerForm: TCustomForm); virtual;
    { Sizes the window for the content in the surface. }
    procedure FitContent(Content: TControl); virtual;
    { Gives the focus to the content's first control that takes it. }
    procedure FocusContent(Content: TControl);
    property Flyout: TW11Flyout read FFlyout;
    property Surface: TW11FlyoutSurface read FSurface;
  end;

  TW11FlyoutFormClass = class of TW11FlyoutForm;

  TW11Flyout = class(TComponent)
  private
    FContent: TControl;
    FTarget: TControl;
    FPlacement: TW11FlyoutPlacement;
    FIsLightDismissEnabled: Boolean;
    FForm: TW11FlyoutForm;
    FLoan: TW11ContentLoan;
    FClosing: Boolean;
    FOnOpening: TNotifyEvent;
    FOnOpened: TNotifyEvent;
    FOnClosed: TNotifyEvent;
    procedure SetContent(Value: TControl);
    procedure SetTarget(Value: TControl);
    function GetIsOpen: Boolean;
  protected
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { The class of the flyout's window. }
    function FlyoutFormClass: TW11FlyoutFormClass; virtual;
    { Puts the window beside the target (screen rectangle TargetRect) by
      Placement, inside the work area of the target's monitor. }
    procedure PlaceFlyout(AForm: TW11FlyoutForm; const TargetRect: TRect); virtual;
    procedure DoOpening; virtual;
    procedure DoOpened; virtual;
    procedure DoClosed; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Shows the flyout beside Target (the published Target when nil). }
    procedure ShowAt(ATarget: TControl = nil);
    procedure Hide;
    { The window while the flyout shows, else nil. }
    property Form: TW11FlyoutForm read FForm;
    property IsOpen: Boolean read GetIsOpen;
  published
    { A control designed on the form (a card with controls): hidden at run
      time, it shows in the flyout and goes back afterwards. }
    property Content: TControl read FContent write SetContent;
    { A click outside the flyout or Esc closes it. }
    property IsLightDismissEnabled: Boolean read FIsLightDismissEnabled write FIsLightDismissEnabled default True;
    property Placement: TW11FlyoutPlacement read FPlacement write FPlacement default fpAuto;
    property Target: TControl read FTarget write SetTarget;
    property OnClosed: TNotifyEvent read FOnClosed write FOnClosed;
    property OnOpened: TNotifyEvent read FOnOpened write FOnOpened;
    property OnOpening: TNotifyEvent read FOnOpening write FOnOpening;
  end;

  { The corner of the form's client area the notifications stack at. }
  TW11NotificationPosition = (npTopRight, npTopLeft, npTopCenter, npBottomRight, npBottomLeft,
    npBottomCenter);

  TW11Notification = class;

  TW11NotificationBar = class(TW11InfoBar)
  private
    FNotification: TW11Notification;
    FIcon: TW11Icon;
    FDuration: Cardinal;
    FTimer: TTimer;
    FSlide: TW11Animation;
    FTarget: TPoint;
    FClosing: Boolean;
    procedure TimerFired(Sender: TObject);
    procedure SlideStep(Sender: TObject);
    procedure CMMouseEnter(var Msg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var Msg: TMessage); message CM_MOUSELEAVE;
    procedure CMRelease(var Msg: TMessage); message CM_RELEASE;
  protected
    procedure PaintSurface(P: TW11Painter); override;
    procedure PartClick(Part: Integer); override;
    procedure SeverityColors(out Fill, IconColor: TW11Color; out Icon: TW11Icon); override;
    { The offset the bar slides from, at Slide = 1 (off its edge of the form). }
    function SlideOffset: TPoint; virtual;
    { Puts the bar at its target, moved by the slide. }
    procedure ApplyPosition;
  public
    constructor Create(AOwner: TComponent); override;
    { Slides the bar in, starting its timer. }
    procedure Open;
    { Slides the bar out and frees it. }
    procedure Dismiss;
    { The place it rests at (the form's client coordinates). }
    procedure MoveTo(const Target: TPoint);
    property Closing: Boolean read FClosing;
    { The component that showed the bar. }
    property Notifier: TW11Notification read FNotification;
  end;

  TW11NotificationEvent = procedure(Sender: TObject; Bar: TW11NotificationBar) of object;

  TW11Notification = class(TComponent)
  private
    FTitle: string;
    FMessage: string;
    FSeverity: TW11InfoSeverity;
    FIcon: TW11Icon;
    FActionCaption: string;
    FDuration: Cardinal;
    FPosition: TW11NotificationPosition;
    FMaxVisible: Integer;
    FBarWidth: Integer;
    FBars: TList;
    FOnAction: TW11NotificationEvent;
    FOnClosed: TW11NotificationEvent;
    procedure BarAction(Sender: TObject);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { The form the notifications show on: the owner, else the active form. }
    function HostForm: TCustomForm; virtual;
    { Makes a bar with the component's settings (override for a bar of one's own). }
    function CreateBar: TW11NotificationBar; virtual;
    { Stacks the open bars at Position, the newest at the corner. }
    procedure LayoutBars; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Shows a notification with the component's Title, Severity, Icon and
      action, and AMessage (Message when empty). }
    function Show(const AMessage: string = ''): TW11NotificationBar;
    { Shows one with a title, a message and a severity of its own. }
    function ShowNotice(const ATitle, AMessage: string; ASeverity: TW11InfoSeverity): TW11NotificationBar;
    procedure CloseAll;
    { The bars that show, the newest last. }
    function BarCount: Integer;
    function Bar(Index: Integer): TW11NotificationBar;
  published
    property ActionCaption: string read FActionCaption write FActionCaption;
    { The width of a bar at 96 DPI. }
    property BarWidth: Integer read FBarWidth write FBarWidth default 400;
    { How long a notification shows, in milliseconds; 0: until it is closed. }
    property Duration: Cardinal read FDuration write FDuration default 5000;
    { An icon instead of the severity's. }
    property Icon: TW11Icon read FIcon write FIcon default icoNone;
    { The most bars at once; the oldest closes for a new one. }
    property MaxVisible: Integer read FMaxVisible write FMaxVisible default 4;
    property Message: string read FMessage write FMessage;
    property Position: TW11NotificationPosition read FPosition write FPosition default npBottomRight;
    property Severity: TW11InfoSeverity read FSeverity write FSeverity default isInformational;
    property Title: string read FTitle write FTitle;
    { The action button of a bar was clicked. }
    property OnAction: TW11NotificationEvent read FOnAction write FOnAction;
    { A bar closed (by itself, its close button or CloseAll). }
    property OnClosed: TW11NotificationEvent read FOnClosed write FOnClosed;
  end;

implementation

uses SysUtils, DwmApi, W11Compat;

{ ---- TW11FlyoutSurface ---- }

constructor TW11FlyoutSurface.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Align := alClient;
end;

procedure TW11FlyoutSurface.ThemeChanged(ModeChanged: Boolean);
begin
  { VCL controls in the content take the flyout's colour (ParentColor) }
  Color := ArgbToColor(Palette.Flyout);
  inherited ThemeChanged(ModeChanged);
end;

procedure TW11FlyoutSurface.PaintSurface(P: TW11Painter);
begin
  P.Clear(Palette.Flyout);
  P.StrokeRoundRect(ClientRect, ScaleF(8), 1, Palette.FlyoutStroke);
end;

{ ---- TW11FlyoutForm ---- }

constructor TW11FlyoutForm.CreateFor(AFlyout: TW11Flyout; AOwnerForm: TCustomForm);
begin
  CreateOwned(AOwnerForm);
  FFlyout := AFlyout;
  FSurface := TW11FlyoutSurface.Create(Self);
  FSurface.Parent := Self;
  FSurface.ThemeChanged(False);
end;

procedure TW11FlyoutForm.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  { no task-bar button of its own }
  Params.ExStyle := Params.ExStyle or WS_EX_TOOLWINDOW;
end;

function TW11FlyoutForm.ContentPadding: Integer;
begin
  Result := FSurface.Scale(16);
end;

procedure TW11FlyoutForm.FitContent(Content: TControl);
var
  Pad: Integer;
begin
  Pad := ContentPadding;
  if Content = nil then
  begin
    ClientWidth := FSurface.Scale(120);
    ClientHeight := FSurface.Scale(48);
    Exit;
  end;
  Content.SetBounds(Pad, Pad, Content.Width, Content.Height);
  ClientWidth := Content.Width + 2 * Pad;
  ClientHeight := Content.Height + 2 * Pad;
end;

procedure TW11FlyoutForm.FocusContent(Content: TControl);
var
  List: TList;
  I: Integer;
begin
  if not (Content is TWinControl) then Exit;
  List := TList.Create;
  try
    TWinControl(Content).GetTabOrderList(List);
    for I := 0 to List.Count - 1 do
      if TWinControl(List[I]).CanFocus and TWinControl(List[I]).TabStop then
      begin
        TWinControl(List[I]).SetFocus;
        Exit;
      end;
  finally
    List.Free;
  end;
end;

procedure TW11FlyoutForm.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if (Key = VK_ESCAPE) and (Shift = []) and FFlyout.IsLightDismissEnabled then
  begin
    Key := 0;
    FFlyout.Hide;
  end;
end;

procedure TW11FlyoutForm.WMActivate(var Msg: TWMActivate);
begin
  inherited;
  if Msg.Active <> WA_INACTIVE then
  begin
    { the owner keeps the look of the active window, as under a WinUI flyout }
    if (FOwnerForm <> nil) and FOwnerForm.HandleAllocated then
      SendMessage(FOwnerForm.Handle, WM_NCACTIVATE, 1, 0);
  end
  else if FFlyout.IsLightDismissEnabled then
    { a click outside: closed once the activation has passed }
    PostMessage(Handle, CM_W11FLYOUTDISMISS, 0, 0);
end;

procedure TW11FlyoutForm.CMW11FlyoutDismiss(var Msg: TMessage);
begin
  if FFlyout.Form = Self then
    FFlyout.Hide;
end;

{ ---- TW11Flyout ---- }

constructor TW11Flyout.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FIsLightDismissEnabled := True;
  FLoan := TW11ContentLoan.Create;
end;

destructor TW11Flyout.Destroy;
begin
  Hide;
  FLoan.Free;
  inherited Destroy;
end;

procedure TW11Flyout.Loaded;
begin
  inherited Loaded;
  if (FContent <> nil) and not (csDesigning in ComponentState) then
    FContent.Visible := False;
end;

procedure TW11Flyout.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation <> opRemove then Exit;
  if AComponent = FContent then FContent := nil;
  if AComponent = FTarget then FTarget := nil;
  if AComponent = FForm then FForm := nil;
end;

procedure TW11Flyout.SetContent(Value: TControl);
begin
  FContent := Value;
  if Value <> nil then Value.FreeNotification(Self);
end;

procedure TW11Flyout.SetTarget(Value: TControl);
begin
  FTarget := Value;
  if Value <> nil then Value.FreeNotification(Self);
end;

function TW11Flyout.GetIsOpen: Boolean;
begin
  Result := FForm <> nil;
end;

function TW11Flyout.FlyoutFormClass: TW11FlyoutFormClass;
begin
  Result := TW11FlyoutForm;
end;

procedure TW11Flyout.PlaceFlyout(AForm: TW11FlyoutForm; const TargetRect: TRect);
var
  Work, R, Host: TRect;
  W, H, Gap: Integer;
  Side: TW11FlyoutPlacement;
  Order: array[0..3] of TW11FlyoutPlacement;
  I: Integer;

  function RectFor(S: TW11FlyoutPlacement): TRect;
  var
    CX, CY: Integer;
  begin
    CX := (TargetRect.Left + TargetRect.Right - W) div 2;
    CY := (TargetRect.Top + TargetRect.Bottom - H) div 2;
    case S of
      fpTop: Result := Rect(CX, TargetRect.Top - Gap - H, CX + W, TargetRect.Top - Gap);
      fpLeft: Result := Rect(TargetRect.Left - Gap - W, CY, TargetRect.Left - Gap, CY + H);
      fpRight: Result := Rect(TargetRect.Right + Gap, CY, TargetRect.Right + Gap + W, CY + H);
    else
      Result := Rect(CX, TargetRect.Bottom + Gap, CX + W, TargetRect.Bottom + Gap + H);
    end;
  end;

  function Fits(const A: TRect): Boolean;
  begin
    Result := (A.Left >= Work.Left) and (A.Top >= Work.Top) and (A.Right <= Work.Right) and
      (A.Bottom <= Work.Bottom);
  end;

begin
  W := AForm.Width;
  H := AForm.Height;
  Gap := AForm.Surface.Scale(4);
  Work := MonitorWorkAreaAt(Point((TargetRect.Left + TargetRect.Right) div 2,
    (TargetRect.Top + TargetRect.Bottom) div 2));
  if FPlacement = fpFull then
  begin
    { centred on the target's form }
    Host := TargetRect;
    if (FTarget <> nil) and (GetParentForm(FTarget) <> nil) then
      GetWindowRect(GetParentForm(FTarget).Handle, Host);
    R := Rect((Host.Left + Host.Right - W) div 2, (Host.Top + Host.Bottom - H) div 2, 0, 0);
    R.Right := R.Left + W;
    R.Bottom := R.Top + H;
  end
  else
  begin
    Order[0] := fpBottom; Order[1] := fpTop; Order[2] := fpRight; Order[3] := fpLeft;
    if FPlacement <> fpAuto then
    begin
      { the side asked for first, then the others in their order }
      for I := 0 to 3 do
        if Order[I] = FPlacement then
        begin
          Order[I] := Order[0];
          Order[0] := FPlacement;
          Break;
        end;
    end;
    Side := Order[0];
    for I := 0 to 3 do
      if Fits(RectFor(Order[I])) then
      begin
        Side := Order[I];
        Break;
      end;
    R := RectFor(Side);
  end;
  { slid into the work area }
  if R.Right > Work.Right then OffsetRect(R, Work.Right - R.Right, 0);
  if R.Bottom > Work.Bottom then OffsetRect(R, 0, Work.Bottom - R.Bottom);
  if R.Left < Work.Left then OffsetRect(R, Work.Left - R.Left, 0);
  if R.Top < Work.Top then OffsetRect(R, 0, Work.Top - R.Top);
  AForm.SetBounds(R.Left, R.Top, W, H);
end;

procedure TW11Flyout.DoOpening;
begin
  if Assigned(FOnOpening) then FOnOpening(Self);
end;

procedure TW11Flyout.DoOpened;
begin
  if Assigned(FOnOpened) then FOnOpened(Self);
end;

procedure TW11Flyout.DoClosed;
begin
  if Assigned(FOnClosed) then FOnClosed(Self);
end;

procedure TW11Flyout.ShowAt(ATarget: TControl);
var
  Host: TCustomForm;
  R: TRect;
begin
  if ATarget <> nil then Target := ATarget;
  Hide;
  DoOpening;
  Host := nil;
  if FTarget <> nil then Host := GetParentForm(FTarget);
  if (Host = nil) and (Owner is TCustomForm) then Host := TCustomForm(Owner);
  if Host = nil then Host := Screen.ActiveCustomForm;
  FForm := FlyoutFormClass.CreateFor(Self, Host);
  FForm.FreeNotification(Self);
  FLoan.Lend(FContent, FForm.Surface);
  FForm.FitContent(FContent);
  if (FTarget <> nil) and ((not (FTarget is TWinControl)) or TWinControl(FTarget).HandleAllocated) then
  begin
    R.TopLeft := FTarget.ClientToScreen(Point(0, 0));
    R.BottomRight := FTarget.ClientToScreen(Point(FTarget.Width, FTarget.Height));
  end
  else if Host <> nil then
    GetWindowRect(Host.Handle, R)
  else
    R := Rect(0, 0, Screen.Width, Screen.Height);
  PlaceFlyout(FForm, R);
  FForm.Show;
  FForm.FocusContent(FContent);
  DoOpened;
end;

procedure TW11Flyout.Hide;
var
  F: TW11FlyoutForm;
begin
  if (FForm = nil) or FClosing then Exit;
  FClosing := True;
  try
    F := FForm;
    FForm := nil;
    F.Hide;
    FLoan.GiveBack;
    F.Release;
  finally
    FClosing := False;
  end;
  DoClosed;
end;

{ ---- TW11NotificationBar ---- }

constructor TW11NotificationBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Visible := False;
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.OnTimer := TimerFired;
  FSlide := TW11Animation.Create(Self);
  FSlide.Jump(1);
  FSlide.OnStep := SlideStep;
end;

procedure TW11NotificationBar.PaintSurface(P: TW11Painter);
begin
  { the flyout's opaque ground under the severity's tint: the bar floats over the content }
  P.FillRoundRect(ClientRect, CornerRadius, Palette.Flyout);
end;

procedure TW11NotificationBar.SeverityColors(out Fill, IconColor: TW11Color; out Icon: TW11Icon);
begin
  inherited SeverityColors(Fill, IconColor, Icon);
  if FIcon <> icoNone then
    Icon := FIcon;
end;

procedure TW11NotificationBar.PartClick(Part: Integer);
begin
  { the close button slides the bar out instead of hiding it at once }
  if Part = MakePart(-1, 2) then
    Dismiss
  else
    inherited PartClick(Part);
end;

function TW11NotificationBar.SlideOffset: TPoint;
var
  Pos: TW11NotificationPosition;
begin
  if FNotification <> nil then Pos := FNotification.Position else Pos := npBottomRight;
  Result := Point(0, 0);
  case Pos of
    npTopRight, npBottomRight: Result.X := Width + Scale(32);
    npTopLeft, npBottomLeft: Result.X := -(Width + Scale(32));
    npTopCenter: Result.Y := -(Height + Scale(32));
  else
    Result.Y := Height + Scale(32);
  end;
end;

procedure TW11NotificationBar.ApplyPosition;
var
  O: TPoint;
begin
  O := SlideOffset;
  SetBounds(FTarget.X + Round(O.X * FSlide.Value), FTarget.Y + Round(O.Y * FSlide.Value), Width, Height);
end;

procedure TW11NotificationBar.MoveTo(const Target: TPoint);
begin
  FTarget := Target;
  ApplyPosition;
end;

procedure TW11NotificationBar.Open;
begin
  ApplyPosition;
  Visible := True;
  BringToFront;
  FSlide.AnimateTo(0, 250);
  if FDuration > 0 then
  begin
    FTimer.Interval := FDuration;
    FTimer.Enabled := True;
  end;
end;

procedure TW11NotificationBar.Dismiss;
begin
  if FClosing then Exit;
  FClosing := True;
  FTimer.Enabled := False;
  FSlide.AnimateTo(1, 200);
  if not FSlide.Running then
    SlideStep(nil);
end;

procedure TW11NotificationBar.SlideStep(Sender: TObject);
begin
  ApplyPosition;
  { slid out: freed once the animation's step has returned }
  if FClosing and not FSlide.Running and HandleAllocated then
    PostMessage(Handle, CM_RELEASE, 0, 0);
end;

procedure TW11NotificationBar.CMRelease(var Msg: TMessage);
begin
  Free;
end;

procedure TW11NotificationBar.TimerFired(Sender: TObject);
begin
  Dismiss;
end;

procedure TW11NotificationBar.CMMouseEnter(var Msg: TMessage);
begin
  inherited;
  { a notification under the mouse waits }
  FTimer.Enabled := False;
end;

procedure TW11NotificationBar.CMMouseLeave(var Msg: TMessage);
begin
  inherited;
  if (FDuration > 0) and not FClosing then
  begin
    FTimer.Enabled := False;
    FTimer.Enabled := True;
  end;
end;

{ ---- TW11Notification ---- }

constructor TW11Notification.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FBars := TList.Create;
  FDuration := 5000;
  FPosition := npBottomRight;
  FMaxVisible := 4;
  FBarWidth := 400;
end;

destructor TW11Notification.Destroy;
begin
  FreeAndNil(FBars);
  inherited Destroy;
end;

procedure TW11Notification.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (FBars <> nil) and (FBars.IndexOf(AComponent) >= 0) then
  begin
    FBars.Remove(AComponent);
    if Assigned(FOnClosed) and not (csDestroying in ComponentState) then
      FOnClosed(Self, TW11NotificationBar(AComponent));
    if not (csDestroying in ComponentState) then
      LayoutBars;
  end;
end;

function TW11Notification.HostForm: TCustomForm;
begin
  if Owner is TCustomForm then
    Result := TCustomForm(Owner)
  else
    Result := Screen.ActiveCustomForm;
end;

function TW11Notification.CreateBar: TW11NotificationBar;
var
  Form: TCustomForm;
begin
  Form := HostForm;
  Result := TW11NotificationBar.Create(Self);
  Result.FNotification := Self;
  Result.Parent := Form;
  Result.Title := FTitle;
  Result.Severity := FSeverity;
  Result.FIcon := FIcon;
  Result.ActionCaption := FActionCaption;
  Result.OnAction := BarAction;
  Result.FDuration := FDuration;
  Result.SetBounds(0, 0, ScaleForDpi(FBarWidth, Form), ScaleForDpi(52, Form));
  case FPosition of
    npTopRight: Result.Anchors := [akTop, akRight];
    npTopLeft: Result.Anchors := [akTop, akLeft];
    npBottomRight: Result.Anchors := [akRight, akBottom];
    npBottomLeft: Result.Anchors := [akLeft, akBottom];
  else
    Result.Anchors := [];
  end;
end;

procedure TW11Notification.BarAction(Sender: TObject);
begin
  if Assigned(FOnAction) then
    FOnAction(Self, TW11NotificationBar(Sender));
end;

function TW11Notification.ShowNotice(const ATitle, AMessage: string;
  ASeverity: TW11InfoSeverity): TW11NotificationBar;
var
  I, Open: Integer;
  Form: TCustomForm;
begin
  Result := nil;
  Form := HostForm;
  if (Form = nil) or not Form.HandleAllocated then Exit;
  { the oldest give way when there are too many }
  Open := 0;
  for I := 0 to FBars.Count - 1 do
    if not TW11NotificationBar(FBars[I]).Closing then Inc(Open);
  I := 0;
  while (Open >= FMaxVisible) and (I < FBars.Count) do
  begin
    if not TW11NotificationBar(FBars[I]).Closing then
    begin
      TW11NotificationBar(FBars[I]).Dismiss;
      Dec(Open);
    end;
    Inc(I);
  end;
  Result := CreateBar;
  Result.Title := ATitle;
  Result.Message := AMessage;
  Result.Severity := ASeverity;
  FBars.Add(Result);
  LayoutBars;
  Result.Open;
end;

function TW11Notification.Show(const AMessage: string): TW11NotificationBar;
var
  M: string;
begin
  M := AMessage;
  if M = '' then M := FMessage;
  Result := ShowNotice(FTitle, M, FSeverity);
end;

procedure TW11Notification.LayoutBars;
var
  Form: TCustomForm;
  I, Margin, Gap, Y, X, CW, CH: Integer;
  B: TW11NotificationBar;
  Top: Boolean;
begin
  Form := HostForm;
  if (Form = nil) or not Form.HandleAllocated then Exit;
  Margin := ScaleForDpi(16, Form);
  Gap := ScaleForDpi(8, Form);
  CW := Form.ClientWidth;
  CH := Form.ClientHeight;
  Top := FPosition in [npTopRight, npTopLeft, npTopCenter];
  if Top then Y := Margin else Y := CH - Margin;
  { the newest at the corner, the older ones further in }
  for I := FBars.Count - 1 downto 0 do
  begin
    B := TW11NotificationBar(FBars[I]);
    case FPosition of
      npTopLeft, npBottomLeft: X := Margin;
      npTopCenter, npBottomCenter: X := (CW - B.Width) div 2;
    else
      X := CW - Margin - B.Width;
    end;
    if Top then
    begin
      B.MoveTo(Point(X, Y));
      Inc(Y, B.Height + Gap);
    end
    else
    begin
      B.MoveTo(Point(X, Y - B.Height));
      Dec(Y, B.Height + Gap);
    end;
  end;
end;

procedure TW11Notification.CloseAll;
var
  I: Integer;
begin
  for I := FBars.Count - 1 downto 0 do
    TW11NotificationBar(FBars[I]).Dismiss;
end;

function TW11Notification.BarCount: Integer;
begin
  Result := FBars.Count;
end;

function TW11Notification.Bar(Index: Integer): TW11NotificationBar;
begin
  Result := TW11NotificationBar(FBars[Index]);
end;

end.
