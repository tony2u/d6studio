{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Compose;

{ The VCL's own controls on a form with a DWM backdrop: TW11BackdropComposer.

  With a backdrop (TW11Window) the form's client area is glass: Windows composes every pixel over the
  backdrop by its alpha. The Windows 11 controls write their alpha. GDI, which draws the standard
  controls - TButton, TEdit, TLabel, TCheckBox, TToolBar ... -, writes 0: their text and fills would
  come out see-through, on the form and on a card alike. The composer, which TW11Window keeps while
  its form shows a backdrop (ComposeStandardControls), gives them their alpha in one of two ways:

  * Two passes (wcPasses), for most controls. A control's WM_PAINT is answered by painting it twice
    into buffers, as TWinControl.PaintTo paints - WM_ERASEBKGND, then WM_PAINT with the buffer's DC -,
    over a black ground, then over a white one. Where it lets its parent paint, the form's erase and
    a W11 control's ground give the pass's colour (W11GroundPass), also for a control that asks with
    WM_PRINTCLIENT alone (a track bar). TW11Painter.TakeAlpha makes one picture of the two: opaque
    where they agree, as transparent as they differ, so the backdrop shows through the control's
    transparent parts as through the form. The form's own paint - its graphic controls (TLabel,
    TImage, TSpeedButton ...) and OnPaint - gets the same when it draws anything. A border or a
    scroll bar drawn with GDI in WM_NCPAINT is read back after it and its coloured pixels made opaque
    (GDI's black and the ground it did not paint cannot be told apart: black stays transparent). A
    control that draws outside WM_PAINT on input (a combo box) is repainted after the input.
  * An opaque layered window (wcLayered), for the opaque controls with square corners: an edit, a
    memo, a rich edit, a list box, a list view, a tree view. Windows composes the window whole, so
    everything it draws shows as it is - typing, the selection, the caret. So do the windows of no VCL
    control inside a control painted in passes (a combo box's edit). Windows layers a child window from
    Windows 8 on, in a program whose manifest says so (ModernMan, ModernManUtf8, D6 Studio's); refused,
    such a control is painted in passes instead (repainted after input), a rich edit - which paints into
    its own window only - left as it paints (wcAsIs).

  Every windowed control that is no Windows 11 control is composed wherever it lies - on the form, on
  a card, in a panel -, also one added later (WM_PARENTNOTIFY, CM_CONTROLLISTCHANGE); so is a Windows
  11 control that holds graphic controls (a TLabel on a card), in passes, its own ground flattened
  over the pass's colour. A control painted in passes paints twice for it.

  Extending: derive from TW11BackdropComposer - Composes to leave a control out (one that writes its
  own alpha), Layers / PaintsIntoDC / RepaintsAfterInput for how a control is composed, Render /
  PaintComposed / FixFrame for another way to paint - and return it from TW11Window.CreateComposer. }

interface

uses Windows, Messages, Classes, Controls, Forms, W11Paint, W11Controls;

type
  TW11BackdropComposer = class;

  { How a standard control is composed: painted in the two passes, made an opaque layered window,
    left as it paints (a rich edit that Windows refuses to layer). }
  TW11Composition = (wcPasses, wcLayered, wcAsIs);

  { A standard control the composer looks after: its listeners on the control's window
    (W11ListenWindow) and how it is composed. }
  TW11ComposedControl = class
  private
    FComposer: TW11BackdropComposer;
    FControl: TWinControl;
    FComposition: TW11Composition;
    FInputRepaint: Boolean;
    procedure Before(var Msg: TMessage; var Handled: Boolean);
    procedure After(var Msg: TMessage; var Handled: Boolean);
    procedure Repaint;
  public
    constructor Create(AComposer: TW11BackdropComposer; AControl: TWinControl);
    destructor Destroy; override;
    property Control: TWinControl read FControl;
    property Composition: TW11Composition read FComposition;
  end;

  TW11BackdropComposer = class(TComponent)
  private
    FForm: TCustomForm;
    FControls: TList;
    FLayered: TList;
    FExclude: TControl;
    FScanPosted: Boolean;
    procedure SetExclude(Value: TControl);
    procedure FormBefore(var Msg: TMessage; var Handled: Boolean);
    procedure FormAfter(var Msg: TMessage; var Handled: Boolean);
    function IndexOfControl(Control: TWinControl): Integer;
    procedure ScanLater;
    procedure Settle(Item: TW11ComposedControl);
    procedure LayerChildren(Control: TWinControl);
    procedure Unlayer;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;

    { ---- for descendants ---- }

    { True when Control is composed: a windowed control that is no form, a Windows 11 control only when
      it holds graphic controls (a TLabel, drawn with GDI). Override to leave out a control that writes
      its own alpha. }
    function Composes(Control: TWinControl): Boolean; virtual;
    { True when Control holds a visible graphic control other than Exclude. }
    function HoldsGraphicControls(Control: TWinControl): Boolean;
    { True when Control is better made an opaque layered window: an opaque control with square
      corners - an edit, a memo, a rich edit, a list box, a list view, a tree view. }
    function Layers(Control: TWinControl): Boolean; virtual;
    { False for a control that paints into its own window only (a rich edit): it cannot be painted in
      passes, and is left as it paints when Windows refuses to layer it. }
    function PaintsIntoDC(Control: TWinControl): Boolean; virtual;
    { True when Control, painted in passes, draws outside WM_PAINT on input - an edit, a list box, a
      combo box, a list view, a tree view -: it is repainted after it. }
    function RepaintsAfterInput(Control: TWinControl): Boolean; virtual;
    { True when the form's own paint draws anything - a visible graphic control other than Exclude,
      OnPaint -: then it is composed too. }
    function FormPaints: Boolean; virtual;
    { Answers Control's WM_PAINT: its update region painted in the two passes and written with every
      pixel's alpha. }
    procedure PaintComposed(Control: TWinControl); virtual;
    { Paints Control's client area into DC, whose (0, 0) is Origin of the client area and which is W x
      H pixels, over Pass's ground: the ground, then WM_ERASEBKGND and WM_PAINT with DC through the
      control's window procedure, as TWinControl.PaintTo does. }
    procedure Render(Control: TWinControl; DC: HDC; const Origin: TPoint; W, H: Integer;
      Pass: TW11GroundPass); virtual;
    { After Control's WM_NCPAINT: the coloured pixels of its frame made opaque. }
    procedure FixFrame(Control: TWinControl); virtual;
    { Makes Wnd an opaque layered window; False when Windows refuses (a child window before Windows 8,
      or in a program whose manifest does not say Windows 8). }
    function MakeLayered(Wnd: HWND): Boolean;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Composes Form's standard controls, and those added to it later, until Detach. }
    procedure Attach(Form: TCustomForm);
    { Gives every composed control back as it was. }
    procedure Detach;
    { Composes the controls below Parent (all of the form's when nil) that are not composed yet, and
      settles the windows of those that are (a window made again after it was layered). }
    procedure Scan(Parent: TWinControl = nil);
    property Form: TCustomForm read FForm;
    { A graphic control of the form that paints nothing (TW11Window's spacer): the form's own paint is
      not composed for it. }
    property Exclude: TControl read FExclude write SetExclude;
  end;

implementation

uses StdCtrls, ComCtrls;

const
  { posted to the form when controls were added: the composer looks for them }
  CM_W11COMPOSESCAN = CM_BASE + $0713;
  { posted to a layered control that showed: its frame painted again, once its parents show too }
  CM_W11REFRAME = CM_BASE + $0714;

type
  TFormAccess = class(TCustomForm);

{ ---- TW11ComposedControl ---- }

constructor TW11ComposedControl.Create(AComposer: TW11BackdropComposer; AControl: TWinControl);
begin
  inherited Create;
  FComposer := AComposer;
  FControl := AControl;
  { until its window is settled (TW11BackdropComposer.Settle) }
  if AComposer.Layers(AControl) then
    FComposition := wcAsIs
  else
    FComposition := wcPasses;
  FInputRepaint := AComposer.RepaintsAfterInput(AControl);
  W11ListenWindow(FControl, Before);
  W11ListenWindow(FControl, After, True);
end;

destructor TW11ComposedControl.Destroy;
begin
  W11UnlistenWindow(FControl, Before);
  W11UnlistenWindow(FControl, After);
  inherited Destroy;
end;

procedure TW11ComposedControl.Repaint;
begin
  if FControl.HandleAllocated then
    RedrawWindow(FControl.Handle, nil, 0, RDW_INVALIDATE or RDW_UPDATENOW);
end;

procedure TW11ComposedControl.Before(var Msg: TMessage; var Handled: Boolean);
begin
  if W11GroundPass <> gpNone then
  begin
    { in a pass the control paints as it does; a child that asks for its ground with WM_PRINTCLIENT
      alone (a track bar) gets this control's ground first, which the VCL's paint leaves out. The DC
      goes as the LPARAM too, cast: a Win64 handle has its high bits set, which fails a range check
      as a WPARAM taken for an LPARAM }
    if Msg.Msg = WM_PRINTCLIENT then
      FControl.Perform(WM_ERASEBKGND, Msg.WParam, LPARAM(Msg.WParam));
    Exit;
  end;
  if FComposition <> wcPasses then Exit;
  case Msg.Msg of
    WM_ERASEBKGND:
      { the control's own erase: the composed paint draws all of it, an erase would only write GDI's
        black (alpha 0) a moment before; a child's request for its ground goes on }
      if FControl.HandleAllocated and (WindowFromDC(HDC(Msg.WParam)) = FControl.Handle) then
      begin
        Msg.Result := 1;
        Handled := True;
      end;
    WM_PAINT:
      if Msg.WParam = 0 then
      begin
        FComposer.PaintComposed(FControl);
        Msg.Result := 0;
        Handled := True;
      end;
  end;
end;

procedure TW11ComposedControl.After(var Msg: TMessage; var Handled: Boolean);
begin
  if W11GroundPass <> gpNone then Exit;
  if Msg.Msg = CM_CONTROLLISTCHANGE then
  begin
    FComposer.ScanLater;
    Exit;
  end;
  { a layered window that shows - itself or a parent made visible - gets its client area painted, not
    its frame: a border would stay as the backdrop shows through it. The VCL shows a parent's controls
    before the parent: the frame is painted once all of them show }
  if (Msg.Msg = CM_SHOWINGCHANGED) and (FComposition = wcLayered) and FControl.Showing and
    FControl.HandleAllocated then
  begin
    PostMessage(FControl.Handle, CM_W11REFRAME, 0, 0);
    Exit;
  end;
  if Msg.Msg = CM_W11REFRAME then
  begin
    if FControl.HandleAllocated then
      RedrawWindow(FControl.Handle, nil, 0, RDW_INVALIDATE or RDW_FRAME);
    Exit;
  end;
  if FComposition <> wcPasses then Exit;
  case Msg.Msg of
    WM_NCPAINT:
      FComposer.FixFrame(FControl);
    WM_CHAR, WM_KEYDOWN, WM_KEYUP, WM_PASTE, WM_CUT, WM_CLEAR, WM_UNDO, WM_SETTEXT, WM_SETFOCUS,
    WM_KILLFOCUS, WM_LBUTTONDOWN, WM_LBUTTONUP, WM_LBUTTONDBLCLK, WM_IME_CHAR, WM_IME_COMPOSITION,
    EM_REPLACESEL, EM_SETSEL, EM_UNDO, LB_SETCURSEL, LB_SETSEL, CB_SETCURSEL:
      if FInputRepaint then
        Repaint;
    WM_MOUSEMOVE:
      { a selection dragged with the mouse }
      if FInputRepaint and (Msg.WParam and MK_LBUTTON <> 0) then
        Repaint;
    WM_TIMER:
      { an edit that scrolls while the mouse drags its selection out of it }
      if FInputRepaint and FControl.HandleAllocated and (GetCapture = FControl.Handle) then
        Repaint;
  end;
end;

{ ---- TW11BackdropComposer ---- }

constructor TW11BackdropComposer.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FControls := TList.Create;
  FLayered := TList.Create;
end;

destructor TW11BackdropComposer.Destroy;
begin
  Detach;
  FControls.Free;
  FControls := nil;
  FLayered.Free;
  FLayered := nil;
  inherited Destroy;
end;

procedure TW11BackdropComposer.SetExclude(Value: TControl);
begin
  if Value = FExclude then Exit;
  FExclude := Value;
  if FExclude <> nil then
    FExclude.FreeNotification(Self);
end;

procedure TW11BackdropComposer.Attach(Form: TCustomForm);
begin
  if Form = FForm then Exit;
  Detach;
  FForm := Form;
  if FForm = nil then Exit;
  FForm.FreeNotification(Self);
  W11ListenWindow(FForm, FormBefore);
  W11ListenWindow(FForm, FormAfter, True);
  Scan;
end;

procedure TW11BackdropComposer.Detach;
var
  I: Integer;
  C: TW11ComposedControl;
  Wnd: HWND;
begin
  if FForm = nil then Exit;
  W11UnlistenWindow(FForm, FormBefore);
  W11UnlistenWindow(FForm, FormAfter);
  Unlayer;
  for I := FControls.Count - 1 downto 0 do
  begin
    C := TW11ComposedControl(FControls[I]);
    if (C.Composition = wcLayered) and C.Control.HandleAllocated then
    begin
      Wnd := C.Control.Handle;
      SetWindowLong(Wnd, GWL_EXSTYLE, GetWindowLong(Wnd, GWL_EXSTYLE) and not WS_EX_LAYERED);
    end;
    C.Control.RemoveFreeNotification(Self);
    C.Free;
  end;
  FControls.Clear;
  FForm.RemoveFreeNotification(Self);
  FForm := nil;
end;

procedure TW11BackdropComposer.Notification(AComponent: TComponent; Operation: TOperation);
var
  I: Integer;
begin
  inherited Notification(AComponent, Operation);
  if (Operation <> opRemove) or (FControls = nil) then Exit;
  if AComponent = FExclude then
    FExclude := nil;
  if AComponent = FForm then
  begin
    { the form goes, and its controls with it: nothing to give back }
    for I := FControls.Count - 1 downto 0 do
      TW11ComposedControl(FControls[I]).Free;
    FControls.Clear;
    FLayered.Clear;
    FForm := nil;
  end
  else if AComponent is TWinControl then
  begin
    I := IndexOfControl(TWinControl(AComponent));
    if I >= 0 then
    begin
      TW11ComposedControl(FControls[I]).Free;
      FControls.Delete(I);
    end;
  end;
end;

function TW11BackdropComposer.IndexOfControl(Control: TWinControl): Integer;
begin
  for Result := 0 to FControls.Count - 1 do
    if TW11ComposedControl(FControls[Result]).Control = Control then Exit;
  Result := -1;
end;

function TW11BackdropComposer.Composes(Control: TWinControl): Boolean;
begin
  if Control is TW11Control then
    { it writes its alpha; the graphic controls it holds (a TLabel on a card) are drawn with GDI }
    Result := HoldsGraphicControls(Control)
  else
    { a track bar writes its ground as transparent black itself, whatever its parent paints: as it
      paints, the backdrop shows through it; in passes the black would turn opaque }
    Result := not (Control is TCustomForm) and not (Control is TTrackBar);
end;

function TW11BackdropComposer.HoldsGraphicControls(Control: TWinControl): Boolean;
var
  I: Integer;
  C: TControl;
begin
  for I := 0 to Control.ControlCount - 1 do
  begin
    C := Control.Controls[I];
    if (C is TGraphicControl) and C.Visible and (C <> FExclude) then
    begin
      Result := True;
      Exit;
    end;
  end;
  Result := False;
end;

function TW11BackdropComposer.Layers(Control: TWinControl): Boolean;
begin
  Result := (Control is TCustomEdit) or (Control is TCustomListBox) or (Control is TCustomListView) or
    (Control is TCustomTreeView);
end;

function TW11BackdropComposer.PaintsIntoDC(Control: TWinControl): Boolean;
begin
  Result := not (Control is TCustomRichEdit);
end;

function TW11BackdropComposer.RepaintsAfterInput(Control: TWinControl): Boolean;
begin
  Result := (Control is TCustomEdit) or (Control is TCustomListBox) or (Control is TCustomComboBox) or
    (Control is TCustomListView) or (Control is TCustomTreeView);
end;

function TW11BackdropComposer.FormPaints: Boolean;
begin
  Result := Assigned(TFormAccess(FForm).OnPaint) or HoldsGraphicControls(FForm);
end;

procedure TW11BackdropComposer.Scan(Parent: TWinControl);
var
  I, K: Integer;
  C: TControl;
  W: TWinControl;
  Item: TW11ComposedControl;
begin
  if FForm = nil then Exit;
  if Parent = nil then
  begin
    FScanPosted := False;
    Parent := FForm;
  end;
  for I := 0 to Parent.ControlCount - 1 do
  begin
    C := Parent.Controls[I];
    if not (C is TWinControl) then Continue;
    W := TWinControl(C);
    K := IndexOfControl(W);
    if (K < 0) and Composes(W) then
    begin
      Item := TW11ComposedControl.Create(Self, W);
      K := FControls.Add(Item);
      W.FreeNotification(Self);
      { painted before: once more, composed, the frame too }
      if W.HandleAllocated then
        RedrawWindow(W.Handle, nil, 0, RDW_INVALIDATE or RDW_ERASE or RDW_FRAME);
    end;
    if K >= 0 then
      Settle(TW11ComposedControl(FControls[K]));
    Scan(W);
  end;
end;

procedure TW11BackdropComposer.Settle(Item: TW11ComposedControl);
var
  W: TWinControl;
  Was: TW11Composition;
begin
  W := Item.Control;
  if not W.HandleAllocated then Exit;
  Was := Item.FComposition;
  if Layers(W) then
  begin
    if MakeLayered(W.Handle) then
      Item.FComposition := wcLayered
    else if PaintsIntoDC(W) then
      Item.FComposition := wcPasses
    else
      Item.FComposition := wcAsIs;
  end;
  if Item.FComposition = wcPasses then
    LayerChildren(W);
  if Item.FComposition <> Was then
    RedrawWindow(W.Handle, nil, 0, RDW_INVALIDATE or RDW_ERASE or RDW_FRAME or RDW_ALLCHILDREN);
end;

procedure TW11BackdropComposer.ScanLater;
begin
  if FScanPosted or (FForm = nil) or not FForm.HandleAllocated then Exit;
  FScanPosted := True;
  PostMessage(FForm.Handle, CM_W11COMPOSESCAN, 0, 0);
end;

function TW11BackdropComposer.MakeLayered(Wnd: HWND): Boolean;
var
  Ex: Longint;
begin
  Ex := GetWindowLong(Wnd, GWL_EXSTYLE);
  Result := Ex and WS_EX_LAYERED <> 0;
  if Result then Exit;
  SetWindowLong(Wnd, GWL_EXSTYLE, Ex or WS_EX_LAYERED);
  Result := GetWindowLong(Wnd, GWL_EXSTYLE) and WS_EX_LAYERED <> 0;
  if Result then
    SetLayeredWindowAttributes(Wnd, 0, 255, LWA_ALPHA);
end;

procedure TW11BackdropComposer.LayerChildren(Control: TWinControl);
var
  W: HWND;
begin
  W := GetWindow(Control.Handle, GW_CHILD);
  while W <> 0 do
  begin
    if (FindControl(W) = nil) and (GetWindowLong(W, GWL_EXSTYLE) and WS_EX_LAYERED = 0) and MakeLayered(W) then
      FLayered.Add(Pointer(W));
    W := GetWindow(W, GW_HWNDNEXT);
  end;
end;

procedure TW11BackdropComposer.Unlayer;
var
  I: Integer;
  W: HWND;
  Owner: TWinControl;
begin
  for I := 0 to FLayered.Count - 1 do
  begin
    W := HWND(FLayered[I]);
    { still the child of a composed control (a window's number may have gone to another one) }
    if not IsWindow(W) then Continue;
    Owner := FindControl(GetParent(W));
    if (Owner = nil) or (IndexOfControl(Owner) < 0) then Continue;
    SetWindowLong(W, GWL_EXSTYLE, GetWindowLong(W, GWL_EXSTYLE) and not WS_EX_LAYERED);
  end;
  FLayered.Clear;
end;

procedure TW11BackdropComposer.FormBefore(var Msg: TMessage; var Handled: Boolean);
begin
  case Msg.Msg of
    WM_PAINT:
      if (Msg.WParam = 0) and (W11GroundPass = gpNone) and FormPaints then
      begin
        PaintComposed(FForm);
        Msg.Result := 0;
        Handled := True;
      end;
    WM_PRINTCLIENT:
      { a child that asks for its ground with WM_PRINTCLIENT alone (a track bar): the form's ground
        first, the pass's colour, which the VCL's paint leaves out }
      if W11GroundPass <> gpNone then
        FForm.Perform(WM_ERASEBKGND, Msg.WParam, LPARAM(Msg.WParam));
    CM_W11COMPOSESCAN:
      begin
        Scan;
        Handled := True;
      end;
  end;
end;

procedure TW11BackdropComposer.FormAfter(var Msg: TMessage; var Handled: Boolean);
begin
  case Msg.Msg of
    WM_PARENTNOTIFY:
      if LoWord(Msg.WParam) = WM_CREATE then
        ScanLater;
    CM_CONTROLLISTCHANGE:
      ScanLater;
  end;
end;

procedure TW11BackdropComposer.PaintComposed(Control: TWinControl);
var
  PS: TPaintStruct;
  DC: HDC;
  R: TRect;
  Black, White: TW11Painter;
begin
  DC := BeginPaint(Control.Handle, PS);
  try
    R := PS.rcPaint;
    if (R.Right <= R.Left) or (R.Bottom <= R.Top) then Exit;
    Black := TW11Painter.Create(R.Right - R.Left, R.Bottom - R.Top);
    White := TW11Painter.Create(R.Right - R.Left, R.Bottom - R.Top);
    try
      Render(Control, Black.DC, R.TopLeft, Black.Width, Black.Height, gpBlack);
      Render(Control, White.DC, R.TopLeft, White.Width, White.Height, gpWhite);
      Black.TakeAlpha(White);
      Black.Draw(DC, R.Left, R.Top);
    finally
      White.Free;
      Black.Free;
    end;
  finally
    EndPaint(Control.Handle, PS);
  end;
end;

procedure TW11BackdropComposer.Render(Control: TWinControl; DC: HDC; const Origin: TPoint; W, H: Integer;
  Pass: TW11GroundPass);
var
  Old: TPoint;
  Ground: HBRUSH;
begin
  W11GroundPass := Pass;
  SetViewportOrgEx(DC, -Origin.X, -Origin.Y, @Old);
  try
    { what the control leaves unpainted keeps the ground: transparent, once the passes are compared }
    if Pass = gpWhite then
      Ground := GetStockObject(WHITE_BRUSH)
    else
      Ground := GetStockObject(BLACK_BRUSH);
    Windows.FillRect(DC, Rect(Origin.X, Origin.Y, Origin.X + W, Origin.Y + H), Ground);
    { the DC in both parameters: painting into memory (TWinControl.WMEraseBkgnd erases then, double
      buffered too); a Windows 11 control's paint draws its ground itself }
    if not (Control is TW11Control) then
      Control.Perform(WM_ERASEBKGND, WPARAM(DC), LPARAM(DC));
    Control.Perform(WM_PAINT, WPARAM(DC), 0);
  finally
    SetViewportOrgEx(DC, Old.X, Old.Y, nil);
    W11GroundPass := gpNone;
  end;
end;

procedure TW11BackdropComposer.FixFrame(Control: TWinControl);
var
  WR, CR: TRect;
  P0: TPoint;
  DC: HDC;
  P: TW11Painter;
  X, Y: Integer;
  Px: PCardinal;
begin
  if not Control.HandleAllocated then Exit;
  GetWindowRect(Control.Handle, WR);
  Windows.GetClientRect(Control.Handle, CR);
  P0 := Point(0, 0);
  Windows.ClientToScreen(Control.Handle, P0);
  OffsetRect(CR, P0.X - WR.Left, P0.Y - WR.Top);
  OffsetRect(WR, -WR.Left, -WR.Top);
  if EqualRect(CR, WR) or IsRectEmpty(WR) then Exit;
  DC := GetWindowDC(Control.Handle);
  if DC = 0 then Exit;
  P := TW11Painter.Create(WR.Right, WR.Bottom);
  try
    BitBlt(P.DC, 0, 0, WR.Right, WR.Bottom, DC, 0, 0, SRCCOPY);
    GdiFlush;
    for Y := 0 to WR.Bottom - 1 do
    begin
      Px := W11PixelPtr(P.Bits, Y * WR.Right);
      for X := 0 to WR.Right - 1 do
      begin
        { a pixel GDI drew in the frame: a colour without alpha }
        if (Px^ shr 24 = 0) and (Px^ and $FFFFFF <> 0) and not PtInRect(CR, Point(X, Y)) then
          Px^ := Px^ or $FF000000;
        Inc(Px);
      end;
    end;
    ExcludeClipRect(DC, CR.Left, CR.Top, CR.Right, CR.Bottom);
    P.Draw(DC, 0, 0);
  finally
    P.Free;
    ReleaseDC(Control.Handle, DC);
  end;
end;

end.
