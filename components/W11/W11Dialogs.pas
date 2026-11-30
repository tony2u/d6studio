{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Dialogs;

{ Dialogs, tips and tooltips of Windows 11: TW11ContentDialog (and
  W11MessageDialog), TW11TeachingTip, TW11HintWindow.

  Class tree, and what to override in a descendant:

    TW11ContentDialog      the component: Title, Text or Content, up to three
    |                      buttons, Execute. CreateDialogForm makes the window;
    |                      DoPrimaryClick / DoSecondaryClick / DoOpened /
    |                      DoClosed raise the events.
    TW11DialogForm         the dialog's window: a borderless form, rounded, with
    |                      a shadow, modal over the owner dimmed by the smoke
    |                      colour (TW11SmokeForm). Its Surface (TW11DialogSurface)
    |                      holds the title, the content and the button band;
    |                      LayoutDialog places them (override it for another
    |                      layout).
    TW11TeachingTip        the component: Target, Title, Subtitle, Icon, the
    |                      buttons, PreferredPlacement; Show / Hide.
    TW11TeachingTipWindow  its flyout (a TW11PopupWindow): the body and the tail
                           as one shape with a soft shadow, drawn with per-pixel
                           alpha (a layered window). LayoutTip measures the body,
                           PaintTip draws what it holds.
    TW11HintWindow         Windows 11 tooltips for the whole program:
                           W11UseStyledHints(True) makes the VCL use it.

  The content dialog's window is a form, so that the keyboard works in its
  content as in any dialog: Tab moves through the content's controls and the
  buttons, Enter presses the default button, Esc closes it. }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, W11Paint, W11Theme, W11Visuals,
  W11Controls, W11Text, W11Buttons, W11Containers;

type
  { The result of a content dialog: closed (the close button, Esc), or one of
    its two buttons. }
  TW11DialogResult = (drNone, drPrimary, drSecondary);

  { The button Enter presses; it shows as an accent button. }
  TW11DialogButton = (dbNone, dbPrimary, dbSecondary, dbClose);

  TW11DialogButtonEvent = procedure(Sender: TObject; var Cancel: Boolean) of object;

  TW11ContentDialog = class;

  { The ground of the content dialog: the body a step lighter than the theme's
    background (SolidBackgroundTertiary), the band of the buttons under it in the
    background colour, as WinUI 3 layers them. }
  TW11DialogSurface = class(TW11CustomPanel)
  private
    FBandHeight: Integer;
    procedure SetBandHeight(Value: Integer);
  protected
    procedure PaintSurface(P: TW11Painter); override;
    procedure ThemeChanged(ModeChanged: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    { The height of the button band at the bottom, in pixels. }
    property BandHeight: Integer read FBandHeight write SetBandHeight;
  end;

  { The window of a content dialog, made by TW11ContentDialog.Execute. }
  TW11DialogForm = class(TW11OwnedForm)
  private
    FDialog: TW11ContentDialog;
    FSurface: TW11DialogSurface;
    FTitleBlock: TW11TextBlock;
    FTextBlock: TW11TextBlock;
    FButtons: array[TW11DialogResult] of TW11Button;
    procedure ButtonClick(Sender: TObject);
    procedure FormShow(Sender: TObject);
  protected
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { Makes the title, the text and the buttons. }
    procedure BuildDialog; virtual;
    { Sizes the dialog for its content and places everything, at the
      surface's DPI (WinUI's metrics: 24 px padding, 12 px between title and
      content, the buttons 32 px high and equally wide, 8 px apart). }
    procedure LayoutDialog; virtual;
    { The button of a result (drNone: the close button), nil when not shown. }
    function Button(Kind: TW11DialogResult): TW11Button;
  public
    constructor CreateFor(ADialog: TW11ContentDialog; AOwnerForm: TCustomForm); virtual;
    property Dialog: TW11ContentDialog read FDialog;
    property Surface: TW11DialogSurface read FSurface;
  end;

  TW11DialogFormClass = class of TW11DialogForm;

  TW11ContentDialog = class(TComponent)
  private
    FTitle: string;
    FText: string;
    FContent: TControl;
    FPrimaryButtonText: string;
    FSecondaryButtonText: string;
    FCloseButtonText: string;
    FDefaultButton: TW11DialogButton;
    FIsPrimaryButtonEnabled: Boolean;
    FForm: TW11DialogForm;
    FOnPrimaryButtonClick: TW11DialogButtonEvent;
    FOnSecondaryButtonClick: TW11DialogButtonEvent;
    FOnOpened: TNotifyEvent;
    FOnClosed: TNotifyEvent;
    procedure SetContent(Value: TControl);
    procedure SetIsPrimaryButtonEnabled(Value: Boolean);
  protected
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { The form the dialog shows over: the owner, else the active form. }
    function OwnerForm: TCustomForm; virtual;
    { The class of the dialog's window. }
    function DialogFormClass: TW11DialogFormClass; virtual;
    { The primary / secondary button was clicked: the event; Cancel keeps the
      dialog open. }
    procedure DoPrimaryClick(var Cancel: Boolean); virtual;
    procedure DoSecondaryClick(var Cancel: Boolean); virtual;
    procedure DoOpened; virtual;
    procedure DoClosed; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    { Shows the dialog, modal, and returns how it was closed. }
    function Execute: TW11DialogResult; virtual;
    { Closes the dialog while it shows, with Result. }
    procedure Hide(Result: TW11DialogResult = drNone);
    { The window while the dialog shows, else nil. }
    property Form: TW11DialogForm read FForm;
  published
    property CloseButtonText: string read FCloseButtonText write FCloseButtonText;
    { A control designed on the form (a card, a panel): hidden at run time, it
      shows in the dialog under the title and goes back afterwards. }
    property Content: TControl read FContent write SetContent;
    property DefaultButton: TW11DialogButton read FDefaultButton write FDefaultButton default dbNone;
    property IsPrimaryButtonEnabled: Boolean read FIsPrimaryButtonEnabled write SetIsPrimaryButtonEnabled
      default True;
    property PrimaryButtonText: string read FPrimaryButtonText write FPrimaryButtonText;
    property SecondaryButtonText: string read FSecondaryButtonText write FSecondaryButtonText;
    { The message, shown when there is no Content. }
    property Text: string read FText write FText;
    property Title: string read FTitle write FTitle;
    property OnClosed: TNotifyEvent read FOnClosed write FOnClosed;
    property OnOpened: TNotifyEvent read FOnOpened write FOnOpened;
    property OnPrimaryButtonClick: TW11DialogButtonEvent read FOnPrimaryButtonClick write FOnPrimaryButtonClick;
    property OnSecondaryButtonClick: TW11DialogButtonEvent read FOnSecondaryButtonClick
      write FOnSecondaryButtonClick;
  end;

  { Where a teaching tip goes from its target: the side that fits (in the
    order top, bottom, right, left), or that side first. }
  TW11TipPlacement = (tipAuto, tipTop, tipBottom, tipLeft, tipRight);

  TW11TeachingTip = class;

  TW11TeachingTipWindow = class(TW11PopupWindow)
  private
    FTip: TW11TeachingTip;
    FSide: TW11TipPlacement;      { the side of the target it is on; tipAuto: no target, no tail }
    FBody: TRect;                 { in the window }
    FTail: TPoint;                { the tail's point, in the window }
    FTitleRect, FSubtitleRect, FIconRect, FActionRect, FCloseRect, FCloseGlyphRect: TRect;
    procedure Render(P: TW11Painter);
    procedure Present;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure Paint; override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    { Measures the body and places what it holds (FBody at 0, 0); returns the
      body's size. }
    function LayoutTip: TSize; virtual;
    { Draws the body's content: icon, title, subtitle, buttons. }
    procedure PaintTip(P: TW11Painter); virtual;
    { The shadow round the body. }
    procedure PaintShadow(P: TW11Painter); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    procedure Invalidate; override;
    { Places the tip by its target and shows it. }
    procedure ShowTip;
    property Tip: TW11TeachingTip read FTip;
    property Side: TW11TipPlacement read FSide;
  end;

  TW11TeachingTip = class(TComponent)
  private
    FTarget: TControl;
    FTitle: string;
    FSubtitle: string;
    FIcon: TW11Icon;
    FActionButtonText: string;
    FCloseButtonText: string;
    FPreferredPlacement: TW11TipPlacement;
    FIsLightDismissEnabled: Boolean;
    FWindow: TW11TeachingTipWindow;
    FOnActionButtonClick: TNotifyEvent;
    FOnCloseButtonClick: TNotifyEvent;
    FOnClosed: TNotifyEvent;
    procedure SetTarget(Value: TControl);
    function GetIsOpen: Boolean;
    procedure SetIsOpen(Value: Boolean);
    procedure WindowClosed(Sender: TObject);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { The action / close button was clicked: the event (the close button then
      hides the tip). }
    procedure DoActionClick; virtual;
    procedure DoCloseClick; virtual;
    procedure DoClosed; virtual;
  public
    procedure Show;
    procedure Hide;
    { The flyout, made when the tip first shows. }
    property Window: TW11TeachingTipWindow read FWindow;
  published
    property ActionButtonText: string read FActionButtonText write FActionButtonText;
    { The close button's caption; empty: a close glyph at the top right. }
    property CloseButtonText: string read FCloseButtonText write FCloseButtonText;
    property Icon: TW11Icon read FIcon write FIcon default icoNone;
    property IsLightDismissEnabled: Boolean read FIsLightDismissEnabled write FIsLightDismissEnabled
      default False;
    property IsOpen: Boolean read GetIsOpen write SetIsOpen stored False;
    property PreferredPlacement: TW11TipPlacement read FPreferredPlacement write FPreferredPlacement
      default tipAuto;
    property Subtitle: string read FSubtitle write FSubtitle;
    property Target: TControl read FTarget write SetTarget;
    property Title: string read FTitle write FTitle;
    property OnActionButtonClick: TNotifyEvent read FOnActionButtonClick write FOnActionButtonClick;
    property OnCloseButtonClick: TNotifyEvent read FOnCloseButtonClick write FOnCloseButtonClick;
    property OnClosed: TNotifyEvent read FOnClosed write FOnClosed;
  end;

  { A Windows 11 tooltip: a small rounded flyout in the theme's colours, the
    text in the Caption style, wrapped at 320 px, at the DPI of the monitor it
    shows on. }
  TW11HintWindow = class(THintWindow)
  private
    FDpi: Integer;
    function S(Value: Integer): Integer;
    function HintFont: TW11FontSpec;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure CreateWnd; override;
    procedure NCPaint(DC: HDC); override;
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    function CalcHintRect(MaxWidth: Integer; const AHint: string; AData: Pointer): TRect; override;
    procedure ActivateHint(Rect: TRect; const AHint: string); override;
  end;

{ Builds and runs a content dialog with a message and up to three buttons over
  Owner (nil: the active form); the primary button is the default one. }
function W11MessageDialog(Owner: TCustomForm; const Title, Text, PrimaryText: string;
  const SecondaryText: string = ''; const CloseText: string = 'Close'): TW11DialogResult;

{ Makes the program's tooltips Windows 11 tooltips (Forms.HintWindowClass), or
  gives the class of before back. }
procedure W11UseStyledHints(Enable: Boolean);

implementation

uses SysUtils, DwmApi, ShellScaling, W11Gdip;

type
  { The smoke over the owner while a content dialog shows: a layered window
    in the smoke colour over the owner's client area, owned by the owner. }
  TW11SmokeForm = class(TForm)
  private
    FOwnerWnd: HWND;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
  public
    constructor CreateOver(AOwnerForm: TCustomForm);
  end;

{ ---- TW11SmokeForm ---- }

constructor TW11SmokeForm.CreateOver(AOwnerForm: TCustomForm);
var
  R: TRect;
  Smoke: TW11Color;
begin
  CreateNew(nil);
  FOwnerWnd := AOwnerForm.Handle;
  BorderStyle := bsNone;
  Smoke := W11ThemeManager.Palette.Smoke;
  Color := ArgbToColor(Smoke);
  AlphaBlend := True;
  AlphaBlendValue := ArgbAlpha(Smoke);
  Windows.GetClientRect(FOwnerWnd, R);
  MapWindowPoints(FOwnerWnd, 0, R, 2);
  BoundsRect := R;
  HandleNeeded;
  SetWindowPos(Handle, 0, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, SWP_NOACTIVATE or
    SWP_SHOWWINDOW or SWP_NOZORDER);
end;

procedure TW11SmokeForm.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  Params.WndParent := FOwnerWnd;
  Params.ExStyle := Params.ExStyle or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE;
end;

{ ---- TW11DialogSurface ---- }

constructor TW11DialogSurface.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Align := alClient;
end;

procedure TW11DialogSurface.SetBandHeight(Value: Integer);
begin
  FBandHeight := Value;
  Invalidate;
end;

procedure TW11DialogSurface.ThemeChanged(ModeChanged: Boolean);
begin
  { VCL controls in the content take the body's colour (ParentColor) }
  Color := ArgbToColor(Palette.SolidBackgroundTertiary);
  inherited ThemeChanged(ModeChanged);
end;

procedure TW11DialogSurface.PaintSurface(P: TW11Painter);
var
  Band: Integer;
begin
  Band := ClientHeight - FBandHeight;
  P.FillRect(Rect(0, 0, ClientWidth, Band), Palette.SolidBackgroundTertiary);
  P.FillRect(Rect(0, Band, ClientWidth, ClientHeight), Palette.SolidBackground);
  P.Line(0, Band + 0.5, ClientWidth, Band + 0.5, 1, Palette.CardStroke);
end;

{ ---- TW11DialogForm ---- }

constructor TW11DialogForm.CreateFor(ADialog: TW11ContentDialog; AOwnerForm: TCustomForm);
begin
  CreateOwned(AOwnerForm);
  FDialog := ADialog;
  OnShow := FormShow;
  FSurface := TW11DialogSurface.Create(Self);
  FSurface.Parent := Self;
  FSurface.ThemeChanged(False);
  BuildDialog;
end;

procedure TW11DialogForm.BuildDialog;
var
  R: TW11DialogResult;
  Text: string;
begin
  if FDialog.Title <> '' then
  begin
    FTitleBlock := TW11TextBlock.Create(Self);
    FTitleBlock.TextStyle := txSubtitle;
    FTitleBlock.WordWrap := True;
    FTitleBlock.Caption := FDialog.Title;
    FTitleBlock.Parent := FSurface;
  end;
  if (FDialog.Content = nil) and (FDialog.Text <> '') then
  begin
    FTextBlock := TW11TextBlock.Create(Self);
    FTextBlock.WordWrap := True;
    FTextBlock.Caption := FDialog.Text;
    FTextBlock.Parent := FSurface;
  end;
  for R := Low(R) to High(R) do
  begin
    case R of
      drPrimary: Text := FDialog.PrimaryButtonText;
      drSecondary: Text := FDialog.SecondaryButtonText;
    else
      Text := FDialog.CloseButtonText;
    end;
    if Text = '' then Continue;
    FButtons[R] := TW11Button.Create(Self);
    FButtons[R].Caption := Text;
    FButtons[R].Tag := Ord(R);
    FButtons[R].OnClick := ButtonClick;
    FButtons[R].Parent := FSurface;
  end;
  if FButtons[drPrimary] <> nil then
    FButtons[drPrimary].Enabled := FDialog.IsPrimaryButtonEnabled;
  case FDialog.DefaultButton of
    dbPrimary: R := drPrimary;
    dbSecondary: R := drSecondary;
    dbClose: R := drNone;
  else
    Exit;
  end;
  if FButtons[R] <> nil then
  begin
    FButtons[R].Kind := bkAccent;
    FButtons[R].Default := True;
  end;
end;

function TW11DialogForm.Button(Kind: TW11DialogResult): TW11Button;
begin
  Result := FButtons[Kind];
end;

procedure TW11DialogForm.LayoutDialog;
var
  Pad, Gap, Band, W, Y, TextW, N, BW, X, Avail: Integer;
  R: TW11DialogResult;
  Content: TControl;
begin
  Pad := FSurface.Scale(24);
  Gap := FSurface.Scale(12);
  Band := FSurface.Scale(80);
  Content := FDialog.Content;
  { the width: the content's, or the text's on one line, between 320 and 548 px }
  if Content <> nil then
  begin
    W := Content.Width + 2 * Pad;
    if W < FSurface.Scale(320) then W := FSurface.Scale(320);
  end
  else
  begin
    W := 0;
    if FTextBlock <> nil then
      W := W11TextExtent(W11Wide(FTextBlock.Caption), FSurface.TextFont(txBody)).cx + 2 * Pad;
    if FTitleBlock <> nil then
    begin
      TextW := W11TextExtent(W11Wide(FTitleBlock.Caption), FSurface.TextFont(txSubtitle)).cx + 2 * Pad;
      if TextW > W then W := TextW;
    end;
    if W < FSurface.Scale(320) then W := FSurface.Scale(320);
    if W > FSurface.Scale(548) then W := FSurface.Scale(548);
  end;
  TextW := W - 2 * Pad;
  Y := Pad;
  if FTitleBlock <> nil then
  begin
    FTitleBlock.SetBounds(Pad, Y, TextW,
      W11TextExtent(W11Wide(FTitleBlock.Caption), FSurface.TextFont(txSubtitle), TextW).cy);
    Inc(Y, FTitleBlock.Height + Gap);
  end;
  if Content <> nil then
  begin
    Content.SetBounds(Pad, Y, Content.Width, Content.Height);
    Inc(Y, Content.Height);
  end
  else if FTextBlock <> nil then
  begin
    FTextBlock.SetBounds(Pad, Y, TextW, W11TextExtent(W11Wide(FTextBlock.Caption), FSurface.TextFont(txBody),
      TextW).cy);
    Inc(Y, FTextBlock.Height);
  end
  else if FTitleBlock <> nil then
    Dec(Y, Gap);
  Inc(Y, Pad);
  FSurface.BandHeight := Band;
  ClientWidth := W;
  ClientHeight := Y + Band;
  { the buttons: equally wide across the band; one alone takes its right half }
  N := 0;
  for R := Low(R) to High(R) do
    if FButtons[R] <> nil then Inc(N);
  if N = 0 then Exit;
  Avail := W - 2 * Pad;
  if N = 1 then
    BW := (Avail - FSurface.Scale(8)) div 2
  else
    BW := (Avail - (N - 1) * FSurface.Scale(8)) div N;
  X := Pad + Avail - (N * BW + (N - 1) * FSurface.Scale(8));
  for R := drPrimary to drSecondary do
    if FButtons[R] <> nil then
    begin
      FButtons[R].SetBounds(X, Y + Pad, BW, FSurface.Scale(32));
      Inc(X, BW + FSurface.Scale(8));
    end;
  if FButtons[drNone] <> nil then
    FButtons[drNone].SetBounds(X, Y + Pad, BW, FSurface.Scale(32));
  { the order of Tab: the content, then the buttons from the left }
  if Content is TWinControl then
    TWinControl(Content).TabOrder := 0;
end;

procedure TW11DialogForm.FormShow(Sender: TObject);
var
  List: TList;
  I: Integer;
begin
  { the first focusable control of the content, else the default button }
  if FDialog.Content is TWinControl then
  begin
    List := TList.Create;
    try
      TWinControl(FDialog.Content).GetTabOrderList(List);
      for I := 0 to List.Count - 1 do
        if TWinControl(List[I]).CanFocus and TWinControl(List[I]).TabStop then
        begin
          TWinControl(List[I]).SetFocus;
          FDialog.DoOpened;
          Exit;
        end;
    finally
      List.Free;
    end;
  end;
  case FDialog.DefaultButton of
    dbPrimary: if (FButtons[drPrimary] <> nil) and FButtons[drPrimary].CanFocus then FButtons[drPrimary].SetFocus;
    dbSecondary: if FButtons[drSecondary] <> nil then FButtons[drSecondary].SetFocus;
    dbClose: if FButtons[drNone] <> nil then FButtons[drNone].SetFocus;
  end;
  FDialog.DoOpened;
end;

procedure TW11DialogForm.ButtonClick(Sender: TObject);
var
  Cancel: Boolean;
begin
  Cancel := False;
  case TW11DialogResult(TComponent(Sender).Tag) of
    drPrimary:
      begin
        FDialog.DoPrimaryClick(Cancel);
        if not Cancel then ModalResult := mrYes;
      end;
    drSecondary:
      begin
        FDialog.DoSecondaryClick(Cancel);
        if not Cancel then ModalResult := mrNo;
      end;
  else
    ModalResult := mrCancel;
  end;
end;

procedure TW11DialogForm.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if (Key = VK_ESCAPE) and (Shift = []) then
  begin
    ModalResult := mrCancel;
    Key := 0;
  end;
end;

{ ---- TW11ContentDialog ---- }

constructor TW11ContentDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FIsPrimaryButtonEnabled := True;
end;

procedure TW11ContentDialog.Loaded;
begin
  inherited Loaded;
  if (FContent <> nil) and not (csDesigning in ComponentState) then
    FContent.Visible := False;
end;

procedure TW11ContentDialog.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FContent) then
    FContent := nil;
end;

procedure TW11ContentDialog.SetContent(Value: TControl);
begin
  if Value = FContent then Exit;
  FContent := Value;
  if Value <> nil then
    Value.FreeNotification(Self);
end;

procedure TW11ContentDialog.SetIsPrimaryButtonEnabled(Value: Boolean);
begin
  FIsPrimaryButtonEnabled := Value;
  if (FForm <> nil) and (FForm.Button(drPrimary) <> nil) then
    FForm.Button(drPrimary).Enabled := Value;
end;

function TW11ContentDialog.OwnerForm: TCustomForm;
begin
  if Owner is TCustomForm then
    Result := TCustomForm(Owner)
  else
    Result := Screen.ActiveCustomForm;
end;

function TW11ContentDialog.DialogFormClass: TW11DialogFormClass;
begin
  Result := TW11DialogForm;
end;

procedure TW11ContentDialog.DoPrimaryClick(var Cancel: Boolean);
begin
  if Assigned(FOnPrimaryButtonClick) then
    FOnPrimaryButtonClick(Self, Cancel);
end;

procedure TW11ContentDialog.DoSecondaryClick(var Cancel: Boolean);
begin
  if Assigned(FOnSecondaryButtonClick) then
    FOnSecondaryButtonClick(Self, Cancel);
end;

procedure TW11ContentDialog.DoOpened;
begin
  if Assigned(FOnOpened) then
    FOnOpened(Self);
end;

procedure TW11ContentDialog.DoClosed;
begin
  if Assigned(FOnClosed) then
    FOnClosed(Self);
end;

procedure TW11ContentDialog.Hide(Result: TW11DialogResult);
const
  Results: array[TW11DialogResult] of TModalResult = (mrCancel, mrYes, mrNo);
begin
  if FForm <> nil then
    FForm.ModalResult := Results[Result];
end;

function TW11ContentDialog.Execute: TW11DialogResult;
var
  Host: TCustomForm;
  Smoke: TW11SmokeForm;
  Loan: TW11ContentLoan;
  OR_: TRect;
begin
  Result := drNone;
  if FForm <> nil then Exit;
  Host := OwnerForm;
  Smoke := nil;
  Loan := TW11ContentLoan.Create;
  FForm := DialogFormClass.CreateFor(Self, Host);
  try
    Loan.Lend(FContent, FForm.Surface);
    try
      FForm.LayoutDialog;
      { centred on the owner }
      if Host <> nil then
      begin
        GetWindowRect(Host.Handle, OR_);
        FForm.Left := (OR_.Left + OR_.Right - FForm.Width) div 2;
        FForm.Top := (OR_.Top + OR_.Bottom - FForm.Height) div 2;
        Smoke := TW11SmokeForm.CreateOver(Host);
      end
      else
        FForm.Position := poScreenCenter;
      case FForm.ShowModal of
        mrYes: Result := drPrimary;
        mrNo: Result := drSecondary;
      end;
    finally
      Smoke.Free;
      Loan.Free;
    end;
  finally
    FreeAndNil(FForm);
  end;
  DoClosed;
end;

function W11MessageDialog(Owner: TCustomForm; const Title, Text, PrimaryText: string;
  const SecondaryText: string; const CloseText: string): TW11DialogResult;
var
  D: TW11ContentDialog;
begin
  D := TW11ContentDialog.Create(Owner);
  try
    D.Title := Title;
    D.Text := Text;
    D.PrimaryButtonText := PrimaryText;
    D.SecondaryButtonText := SecondaryText;
    D.CloseButtonText := CloseText;
    if PrimaryText <> '' then
      D.DefaultButton := dbPrimary
    else
      D.DefaultButton := dbClose;
    Result := D.Execute;
  finally
    D.Free;
  end;
end;

{ ---- the teaching tip's shape ---- }

const
  PartAction = 1;
  PartCloseText = 2;
  PartCloseGlyph = 3;

{ The body (a rounded rectangle) and the tail on its Side as one path, filled
  in Fill and outlined in Stroke, antialiased, on the painter's bitmap. }
procedure PaintTipShape(P: TW11Painter; const Body: TRect; Radius: Single; Side: TW11TipPlacement;
  const Tail: TPoint; HalfBase: Single; Fill, Stroke: TW11Color);
var
  Bmp: TGpBitmap;
  G: TGpGraphics;
  Path: TGpPath;
  Brush: TGpBrush;
  Pen: TGpPen;
  L, T, R, B, D: Single;
begin
  if not GdipReady or (P.Bits = nil) then Exit;
  if GdipCreateBitmapFromScan0(P.Width, P.Height, P.Width * 4, PixelFormat32bppPARGB, P.Bits, Bmp) <> GpOk then
    Exit;
  try
    if GdipGetImageGraphicsContext(Bmp, G) <> GpOk then Exit;
    try
      GdipSetSmoothingMode(G, SmoothingModeAntiAlias);
      GdipSetPixelOffsetMode(G, PixelOffsetModeHalf);
      L := Body.Left + 0.5;
      T := Body.Top + 0.5;
      R := Body.Right - 0.5;
      B := Body.Bottom - 0.5;
      D := Radius * 2;
      if GdipCreatePath(FillModeAlternate, Path) <> GpOk then Exit;
      try
        GdipAddPathArc(Path, L, T, D, D, 180, 90);
        if Side = tipBottom then
        begin
          { the tip below its target: the tail up from the top edge }
          GdipAddPathLine(Path, Tail.X - HalfBase, T, Tail.X, Tail.Y);
          GdipAddPathLine(Path, Tail.X, Tail.Y, Tail.X + HalfBase, T);
        end;
        GdipAddPathArc(Path, R - D, T, D, D, 270, 90);
        if Side = tipLeft then
        begin
          GdipAddPathLine(Path, R, Tail.Y - HalfBase, Tail.X, Tail.Y);
          GdipAddPathLine(Path, Tail.X, Tail.Y, R, Tail.Y + HalfBase);
        end;
        GdipAddPathArc(Path, R - D, B - D, D, D, 0, 90);
        if Side = tipTop then
        begin
          GdipAddPathLine(Path, Tail.X + HalfBase, B, Tail.X, Tail.Y);
          GdipAddPathLine(Path, Tail.X, Tail.Y, Tail.X - HalfBase, B);
        end;
        GdipAddPathArc(Path, L, B - D, D, D, 90, 90);
        if Side = tipRight then
        begin
          GdipAddPathLine(Path, L, Tail.Y + HalfBase, Tail.X, Tail.Y);
          GdipAddPathLine(Path, Tail.X, Tail.Y, L, Tail.Y - HalfBase);
        end;
        GdipClosePathFigure(Path);
        if GdipCreateSolidFill(Fill, Brush) = GpOk then
        begin
          GdipFillPath(G, Brush, Path);
          GdipDeleteBrush(Brush);
        end;
        if GdipCreatePen1(Stroke, 1, UnitPixel, Pen) = GpOk then
        begin
          GdipDrawPath(G, Pen, Path);
          GdipDeletePen(Pen);
        end;
      finally
        GdipDeletePath(Path);
      end;
    finally
      GdipDeleteGraphics(G);
    end;
  finally
    GdipDisposeImage(Bmp);
  end;
end;

{ ---- TW11TeachingTipWindow ---- }

constructor TW11TeachingTipWindow.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  if AOwner is TW11TeachingTip then
    FTip := TW11TeachingTip(AOwner);
  CaptureMouse := False;
end;

procedure TW11TeachingTipWindow.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  { per-pixel alpha (UpdateLayeredWindow): the tail and the shadow need it }
  Params.ExStyle := Params.ExStyle or WS_EX_LAYERED;
  Params.WindowClass.Style := Params.WindowClass.Style and not CS_DROPSHADOW;
end;

function TW11TeachingTipWindow.LayoutTip: TSize;
var
  Pad, W, TextW, X, Y, TitleH, SubH, BtnW, IconW: Integer;
  HasAction, HasClose: Boolean;
begin
  Pad := Scale(12);
  W := Scale(320);
  if FTip.Icon <> 0 then IconW := Scale(32) else IconW := 0;
  TextW := W - 2 * Pad - IconW;
  if FTip.CloseButtonText = '' then
    Dec(TextW, Scale(28));
  X := Pad + IconW;
  Y := Pad;
  FIconRect := Rect(Pad, Pad, Pad + Scale(20), Pad + Scale(20));
  TitleH := 0;
  if FTip.Title <> '' then
    TitleH := W11TextExtent(W11Wide(FTip.Title), TextFont(txBodyStrong), TextW).cy;
  FTitleRect := Rect(X, Y, X + TextW, Y + TitleH);
  Inc(Y, TitleH);
  SubH := 0;
  if FTip.Subtitle <> '' then
  begin
    if TitleH > 0 then Inc(Y, Scale(4));
    SubH := W11TextExtent(W11Wide(FTip.Subtitle), TextFont(txBody), TextW).cy;
  end;
  FSubtitleRect := Rect(X, Y, X + TextW, Y + SubH);
  Inc(Y, SubH);
  if Y < Pad + Scale(20) then Y := Pad + Scale(20);
  if FTip.CloseButtonText = '' then
    FCloseGlyphRect := Rect(W - Pad - Scale(28) + Scale(4), Pad - Scale(4), W - Pad + Scale(4), Pad + Scale(24))
  else
    FCloseGlyphRect := Rect(0, 0, 0, 0);
  HasAction := FTip.ActionButtonText <> '';
  HasClose := FTip.CloseButtonText <> '';
  FActionRect := Rect(0, 0, 0, 0);
  FCloseRect := Rect(0, 0, 0, 0);
  if HasAction or HasClose then
  begin
    Inc(Y, Scale(16));
    if HasAction and HasClose then
      BtnW := (W - 2 * Pad - Scale(8)) div 2
    else
      BtnW := W - 2 * Pad;
    X := Pad;
    if HasAction then
    begin
      FActionRect := Rect(X, Y, X + BtnW, Y + Scale(32));
      Inc(X, BtnW + Scale(8));
    end;
    if HasClose then
      FCloseRect := Rect(X, Y, X + BtnW, Y + Scale(32));
    Inc(Y, Scale(32));
  end;
  Result.cx := W;
  Result.cy := Y + Pad;
end;

procedure TW11TeachingTipWindow.ShowTip;
var
  Size: TSize;
  M, Depth, Gap, WinW, WinH, WinX, WinY, I: Integer;
  TR, Area, BodyScreen: TRect;
  Order: array[0..3] of TW11TipPlacement;
  Center: TPoint;

  procedure Place(Side: TW11TipPlacement);
  begin
    FSide := Side;
    case Side of
      tipTop, tipBottom:
        begin
          WinW := Size.cx + 2 * M;
          WinH := Size.cy + Depth + 2 * M;
          WinX := (TR.Left + TR.Right) div 2 - WinW div 2;
          if Side = tipTop then
            WinY := TR.Top - Gap - (M + Size.cy + Depth)
          else
            WinY := TR.Bottom + Gap - M;
        end;
      tipLeft, tipRight:
        begin
          WinW := Size.cx + Depth + 2 * M;
          WinH := Size.cy + 2 * M;
          WinY := (TR.Top + TR.Bottom) div 2 - WinH div 2;
          if Side = tipLeft then
            WinX := TR.Left - Gap - (M + Size.cx + Depth)
          else
            WinX := TR.Right + Gap - M;
        end;
    else
      begin
        WinW := Size.cx + 2 * M;
        WinH := Size.cy + 2 * M;
        WinX := Center.X - WinW div 2;
        WinY := Center.Y - WinH div 2;
      end;
    end;
    FBody := Rect(M, M, M + Size.cx, M + Size.cy);
    if Side = tipBottom then OffsetRect(FBody, 0, Depth);
    if Side = tipRight then OffsetRect(FBody, Depth, 0);
    BodyScreen := FBody;
    OffsetRect(BodyScreen, WinX, WinY);
  end;

  function Fits: Boolean;
  begin
    Result := (BodyScreen.Left >= Area.Left) and (BodyScreen.Top >= Area.Top) and
      (BodyScreen.Right <= Area.Right) and (BodyScreen.Bottom <= Area.Bottom);
  end;

var
  Form: TCustomForm;
  Ref: TControl;
  Shift: Integer;
begin
  if FTip.Target <> nil then Ref := FTip.Target else Ref := TControl(FTip.Owner);
  if not (Ref is TControl) then Exit;
  Form := GetParentForm(Ref);
  if (Form = nil) and (Ref is TCustomForm) then Form := TCustomForm(Ref);
  if Form = nil then Exit;
  if Parent <> Form then Parent := Form;
  CaptureMouse := FTip.IsLightDismissEnabled;
  Size := LayoutTip;
  M := Scale(16);
  Depth := Scale(8);
  Gap := Scale(4);
  if FTip.Target <> nil then
  begin
    TR.TopLeft := FTip.Target.ClientToScreen(Point(0, 0));
    TR.BottomRight := FTip.Target.ClientToScreen(Point(FTip.Target.Width, FTip.Target.Height));
    Area := MonitorWorkAreaAt(Point((TR.Left + TR.Right) div 2, (TR.Top + TR.Bottom) div 2));
    Order[0] := tipTop; Order[1] := tipBottom; Order[2] := tipRight; Order[3] := tipLeft;
    if FTip.PreferredPlacement <> tipAuto then
    begin
      for I := 0 to 3 do
        if Order[I] = FTip.PreferredPlacement then
        begin
          Order[I] := Order[0];
          Order[0] := FTip.PreferredPlacement;
          Break;
        end;
    end;
    I := 0;
    repeat
      Place(Order[I]);
      Inc(I);
    until Fits or (I > 3);
    if not Fits then Place(Order[0]);
    { slid along its side into the work area; the tail keeps pointing at the target }
    if FSide in [tipTop, tipBottom] then
    begin
      Shift := 0;
      if BodyScreen.Left < Area.Left then Shift := Area.Left - BodyScreen.Left
      else if BodyScreen.Right > Area.Right then Shift := Area.Right - BodyScreen.Right;
      Inc(WinX, Shift);
      FTail.X := (TR.Left + TR.Right) div 2 - WinX;
      if FTail.X < FBody.Left + Scale(20) then FTail.X := FBody.Left + Scale(20);
      if FTail.X > FBody.Right - Scale(20) then FTail.X := FBody.Right - Scale(20);
      if FSide = tipTop then FTail.Y := FBody.Bottom + Depth else FTail.Y := FBody.Top - Depth;
    end
    else
    begin
      Shift := 0;
      if BodyScreen.Top < Area.Top then Shift := Area.Top - BodyScreen.Top
      else if BodyScreen.Bottom > Area.Bottom then Shift := Area.Bottom - BodyScreen.Bottom;
      Inc(WinY, Shift);
      FTail.Y := (TR.Top + TR.Bottom) div 2 - WinY;
      if FTail.Y < FBody.Top + Scale(20) then FTail.Y := FBody.Top + Scale(20);
      if FTail.Y > FBody.Bottom - Scale(20) then FTail.Y := FBody.Bottom - Scale(20);
      if FSide = tipLeft then FTail.X := FBody.Right + Depth else FTail.X := FBody.Left - Depth;
    end;
  end
  else
  begin
    { no target: the middle of the form, no tail }
    TR := Form.BoundsRect;
    Center := Point((TR.Left + TR.Right) div 2, (TR.Top + TR.Bottom) div 2);
    Place(tipAuto);
  end;
  { the layout is relative to the body: move it to its place in the window }
  OffsetRect(FIconRect, FBody.Left, FBody.Top);
  OffsetRect(FTitleRect, FBody.Left, FBody.Top);
  OffsetRect(FSubtitleRect, FBody.Left, FBody.Top);
  OffsetRect(FActionRect, FBody.Left, FBody.Top);
  OffsetRect(FCloseRect, FBody.Left, FBody.Top);
  OffsetRect(FCloseGlyphRect, FBody.Left, FBody.Top);
  ShowAt(WinX, WinY, WinW, WinH);
  Present;
end;

procedure TW11TeachingTipWindow.PaintShadow(P: TW11Painter);
var
  I, N: Integer;
  R: TRect;
begin
  { a soft shadow: rings of falling opacity round the body, a little lower }
  N := Scale(12);
  for I := N downto 1 do
  begin
    R := FBody;
    InflateRect(R, I, I);
    OffsetRect(R, 0, Scale(2));
    P.FillRoundRect(R, ScaleF(8) + I, Argb(Round(28 * Sqr(1 - I / (N + 1)) / 3), 0, 0, 0));
  end;
end;

procedure TW11TeachingTipWindow.PaintTip(P: TW11Painter);
var
  Pal: PW11Palette;
  C: TW11FrameColors;
begin
  Pal := Palette;
  if FTip.Icon <> 0 then
    P.Glyph(FTip.Icon, FIconRect, Scale(20), Pal.TextPrimary);
  if FTip.Title <> '' then
    P.Text(W11Wide(FTip.Title), FTitleRect, TextFont(txBodyStrong), Pal.TextPrimary, whLeft, wvTop, [wtWrap]);
  if FTip.Subtitle <> '' then
    P.Text(W11Wide(FTip.Subtitle), FSubtitleRect, TextFont(txBody), Pal.TextPrimary, whLeft, wvTop, [wtWrap]);
  if not IsRectEmpty(FActionRect) then
  begin
    C := W11ButtonColors(Pal^, bkAccent, PartState(MakePart(-1, PartAction)));
    W11DrawFrame(P, FActionRect, CornerRadius / 2, C);
    P.Text(W11Wide(FTip.ActionButtonText), FActionRect, TextFont(txBody), C.Text, whCenter, wvCenter, [wtEllipsis]);
  end;
  if not IsRectEmpty(FCloseRect) then
  begin
    C := W11ButtonColors(Pal^, bkStandard, PartState(MakePart(-1, PartCloseText)));
    W11DrawFrame(P, FCloseRect, CornerRadius / 2, C);
    P.Text(W11Wide(FTip.CloseButtonText), FCloseRect, TextFont(txBody), C.Text, whCenter, wvCenter, [wtEllipsis]);
  end;
  if not IsRectEmpty(FCloseGlyphRect) then
    W11DrawGlyphButton(P, FCloseGlyphRect, icoCancel, Scale(12), PartState(MakePart(-1, PartCloseGlyph)),
      Pal^, Dpi);
end;

procedure TW11TeachingTipWindow.Render(P: TW11Painter);
begin
  P.Clear(0);
  PaintShadow(P);
  PaintTipShape(P, FBody, ScaleF(8), FSide, FTail, ScaleF(10), Palette.Flyout, Palette.FlyoutStroke);
  PaintTip(P);
end;

{ Puts the picture on the screen with its alpha (UpdateLayeredWindow). }
procedure TW11TeachingTipWindow.Present;
var
  P: TW11Painter;
  Size: TSize;
  Src, Pos: TPoint;
  Blend: TBlendFunction;
  R: TRect;
  ScreenDC: HDC;
begin
  if not HandleAllocated or not Open then Exit;
  P := TW11Painter.Create(ClientWidth, ClientHeight);
  try
    Render(P);
    GdiFlush;
    GetWindowRect(Handle, R);
    Pos := R.TopLeft;
    Size.cx := ClientWidth;
    Size.cy := ClientHeight;
    Src := Point(0, 0);
    Blend.BlendOp := AC_SRC_OVER;
    Blend.BlendFlags := 0;
    Blend.SourceConstantAlpha := 255;
    Blend.AlphaFormat := AC_SRC_ALPHA;
    ScreenDC := GetDC(0);
    try
      UpdateLayeredWindow(Handle, ScreenDC, @Pos, @Size, P.DC, @Src, 0, @Blend, ULW_ALPHA);
    finally
      ReleaseDC(0, ScreenDC);
    end;
  finally
    P.Free;
  end;
end;

procedure TW11TeachingTipWindow.Invalidate;
begin
  { a layered window shows what UpdateLayeredWindow gave it, not what it paints }
  if HandleAllocated and Open then
    Present
  else
    inherited Invalidate;
end;

procedure TW11TeachingTipWindow.Paint;
var
  P: TW11Painter;
begin
  { WM_PRINT (a picture of the window) paints into the DC it is given }
  P := TW11Painter.Create(ClientWidth, ClientHeight);
  try
    Render(P);
    P.Draw(Canvas.Handle, 0, 0);
  finally
    P.Free;
  end;
end;

function TW11TeachingTipWindow.PartAt(X, Y: Integer): Integer;
var
  Pt: TPoint;
begin
  Pt := Point(X, Y);
  if PtInRect(FActionRect, Pt) then Result := MakePart(-1, PartAction)
  else if PtInRect(FCloseRect, Pt) then Result := MakePart(-1, PartCloseText)
  else if PtInRect(FCloseGlyphRect, Pt) then Result := MakePart(-1, PartCloseGlyph)
  else if PtInRect(FBody, Pt) then Result := W11BodyPart
  else Result := W11NoPart;
end;

procedure TW11TeachingTipWindow.PartClick(Part: Integer);
begin
  case PartSub(Part) of
    PartAction: if PartIndex(Part) = -1 then FTip.DoActionClick;
    PartCloseText, PartCloseGlyph: if PartIndex(Part) = -1 then FTip.DoCloseClick;
  end;
end;

{ ---- TW11TeachingTip ---- }

procedure TW11TeachingTip.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation = opRemove then
  begin
    if AComponent = FTarget then
    begin
      Hide;
      FTarget := nil;
    end;
    if AComponent = FWindow then
      FWindow := nil;
  end;
end;

procedure TW11TeachingTip.SetTarget(Value: TControl);
begin
  if Value = FTarget then Exit;
  FTarget := Value;
  if Value <> nil then
    Value.FreeNotification(Self);
end;

function TW11TeachingTip.GetIsOpen: Boolean;
begin
  Result := (FWindow <> nil) and FWindow.Open;
end;

procedure TW11TeachingTip.SetIsOpen(Value: Boolean);
begin
  if Value then Show else Hide;
end;

procedure TW11TeachingTip.Show;
begin
  if csDesigning in ComponentState then Exit;
  if FWindow = nil then
  begin
    FWindow := TW11TeachingTipWindow.Create(Self);
    FWindow.OnClose := WindowClosed;
  end;
  if FWindow.Open then FWindow.CloseUp;
  FWindow.ShowTip;
end;

procedure TW11TeachingTip.Hide;
begin
  if (FWindow <> nil) and FWindow.Open then
    FWindow.CloseUp;
end;

procedure TW11TeachingTip.WindowClosed(Sender: TObject);
begin
  DoClosed;
end;

procedure TW11TeachingTip.DoActionClick;
begin
  if Assigned(FOnActionButtonClick) then
    FOnActionButtonClick(Self);
end;

procedure TW11TeachingTip.DoCloseClick;
begin
  if Assigned(FOnCloseButtonClick) then
    FOnCloseButtonClick(Self);
  Hide;
end;

procedure TW11TeachingTip.DoClosed;
begin
  if Assigned(FOnClosed) then
    FOnClosed(Self);
end;

{ ---- TW11HintWindow ---- }

constructor TW11HintWindow.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FDpi := Screen.PixelsPerInch;
end;

function TW11HintWindow.S(Value: Integer): Integer;
begin
  Result := MulDiv(Value, FDpi, 96);
end;

function TW11HintWindow.HintFont: TW11FontSpec;
begin
  Result := W11TextStyleFont(txCaption, FDpi);
end;

procedure TW11HintWindow.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  { no frame of Windows': the rounded flyout is drawn }
  Params.Style := Params.Style and not WS_BORDER;
end;

procedure TW11HintWindow.CreateWnd;
begin
  inherited CreateWnd;
  SetWindowCornerPreference(Handle, DWMWCP_ROUNDSMALL);
end;

procedure TW11HintWindow.NCPaint(DC: HDC);
begin
end;

function TW11HintWindow.CalcHintRect(MaxWidth: Integer; const AHint: string; AData: Pointer): TRect;
var
  Ext: TSize;
  Pt: TPoint;
begin
  { the hint shows by the cursor: the DPI of its monitor (GetCursorPos itself: Mouse.CursorPos
    raises where the cursor cannot be read, on a desktop without input) }
  if GetCursorPos(Pt) then
    FDpi := GetDpiForPoint(Pt);
  if MaxWidth > S(320) then MaxWidth := S(320);
  Ext := W11TextExtent(W11Wide(AHint), HintFont, MaxWidth - 2 * S(8));
  Result := Rect(0, 0, Ext.cx + 2 * S(8) + 1, Ext.cy + S(5) + S(7));
end;

procedure TW11HintWindow.ActivateHint(Rect: TRect; const AHint: string);
begin
  FDpi := GetDpiForPoint(Rect.TopLeft);
  { THintWindow makes the rectangle 4 px taller for its own frame }
  Dec(Rect.Bottom, 4);
  inherited ActivateHint(Rect, AHint);
end;

procedure TW11HintWindow.Paint;
var
  P: TW11Painter;
  Pal: PW11Palette;
begin
  Pal := W11ThemeManager.Palette;
  P := TW11Painter.Create(ClientWidth, ClientHeight);
  try
    P.Clear(Pal.Flyout);
    P.StrokeRoundRect(ClientRect, MulDiv(4, FDpi, 96), 1, Pal.FlyoutStroke);
    P.Text(W11Wide(Caption), Rect(S(8), S(5), ClientWidth - S(8), ClientHeight - S(7)), HintFont,
      Pal.TextPrimary, whLeft, wvTop, [wtWrap]);
    P.Draw(Canvas.Handle, 0, 0);
  finally
    P.Free;
  end;
end;

var
  SavedHintClass: THintWindowClass;

procedure W11UseStyledHints(Enable: Boolean);
begin
  if Enable then
  begin
    if HintWindowClass = TW11HintWindow then Exit;
    SavedHintClass := HintWindowClass;
    HintWindowClass := TW11HintWindow;
  end
  else if HintWindowClass = TW11HintWindow then
  begin
    if SavedHintClass = nil then SavedHintClass := THintWindow;
    HintWindowClass := SavedHintClass;
  end;
end;

end.
