{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Split;

{ Panes that share a room: TW11Splitter and TW11ListDetailsView.

  Class tree, and what to override in a descendant:

    TW11Control (W11Controls)
    +- TW11Splitter          a grip between two aligned controls: dragged, it
    |                        resizes the control on the side its Align names
    |                        (the control before it), live, never below
    |                        MinSize nor leaving less than MinSize beside.
    |                        At rest a thin divider line; under the mouse and
    |                        while dragged a thicker line in the accent colour.
    |                        Override FindControl (which control it resizes),
    |                        AcceptSize (refuse or change a size; OnCanResize),
    |                        Moved (OnMoved) or PaintContent.
    +- TW11CustomPanel (W11Containers)
       +- TW11ListDetailsView  a list at the left (a TW11ListView it makes:
                             Items, Pictures, ItemIndex are the list's), a
                             splitter, and the chosen item's details at the
                             right: the item's Page (a control placed on the
                             view, as the navigation view's pages), else
                             Details, which OnSelectionChanged fills. Narrower
                             than CompactWidth it shows one pane at a time:
                             the list, and after a click on an item its
                             details under a bar with a back button.
                             Override CreateList (a list view of one's own),
                             CurrentDetails, UpdateDetails, SelectionChanged,
                             PaintBackBar.

  The splitter works with any parent that keeps its children's sizes - the
  VCL's alignment, a TW11DockPanel - as it only changes the neighbour's Width
  or Height. }

interface

uses Windows, Messages, Classes, Graphics, Controls, W11Paint, W11Theme, W11Visuals, W11Controls,
  W11Containers, W11Navigation, W11Collections;

type
  TW11SplitterCanResizeEvent = procedure(Sender: TObject; var NewSize: Integer;
    var Accept: Boolean) of object;

  TW11Splitter = class(TW11Control)
  private
    FMinSize: Integer;
    FControl: TControl;
    FDragging: Boolean;
    FDownPos: TPoint;
    FStartSize: Integer;
    FOnMoved: TNotifyEvent;
    FOnCanResize: TW11SplitterCanResizeEvent;
    procedure SetMinSize(Value: Integer);
    procedure WMCaptureChanged(var Msg: TMessage); message WM_CAPTURECHANGED;
    procedure EndDrag;
    function PaneSize(C: TControl): Integer;
    function FreeRoom: Integer;
  protected
    procedure RequestAlign; override;
    procedure ScaleMetrics(M, D: Integer); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure PaintContent(P: TW11Painter); override;
    function PartState(Part: Integer): TW11State; override;
    { The control the splitter resizes: the nearest visible sibling on the side
      its Align names (left of an alLeft splitter, above an alTop one ...)
      that faces it; nil when there is none. }
    function FindControl: TControl; virtual;
    { NewSize is about to be given to the control: True to accept it (it may
      be changed). OnCanResize by default. }
    function AcceptSize(var NewSize: Integer): Boolean; virtual;
    { A drag ended with a new size: OnMoved. }
    procedure Moved; virtual;
    { True for a splitter between a left and a right pane (alLeft, alRight). }
    function SplitsWidth: Boolean;
  public
    constructor Create(AOwner: TComponent); override;
    { True while the splitter is dragged. }
    property Resizing: Boolean read FDragging;
  published
    property Align default alLeft;
    { The smallest size of the resized control and of the room left beside it,
      in pixels (30 at 96 DPI). }
    property MinSize: Integer read FMinSize write SetMinSize default 30;
    property OnCanResize: TW11SplitterCanResizeEvent read FOnCanResize write FOnCanResize;
    property OnMoved: TNotifyEvent read FOnMoved write FOnMoved;
  end;

  TW11ListDetailsView = class(TW11CustomPanel)
  private
    FList: TW11ListView;
    FSplitter: TW11Splitter;
    FDetails: TControl;
    FListPaneWidth: Integer;
    FCompactWidth: Integer;
    FCompact: Boolean;
    FShowingDetails: Boolean;
    FUpdating: Boolean;
    FOnSelectionChanged: TNotifyEvent;
    function GetItems: TW11Items;
    procedure SetItems(Value: TW11Items);
    function GetPictures: TW11Pictures;
    procedure SetPictures(Value: TW11Pictures);
    function GetItemIndex: Integer;
    procedure SetItemIndex(Value: Integer);
    function GetEmptyText: string;
    procedure SetEmptyText(const Value: string);
    procedure SetDetails(Value: TControl);
    procedure SetListPaneWidth(Value: Integer);
    procedure SetCompactWidth(Value: Integer);
    procedure ListChange(Sender: TObject);
    procedure ListItemClick(Sender: TObject; Item: TW11Item);
    procedure SplitterMoved(Sender: TObject);
    function BackPart: Integer;
  protected
    procedure Loaded; override;
    procedure Resize; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure AlignControls(AControl: TControl; var Rect: TRect); override;
    procedure ScaleMetrics(M, D: Integer); override;
    function ContentInsets: TRect; override;
    procedure PaintContent(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;

    { ---- for descendants ---- }

    { Makes the list (a TW11ListView by default): a descendant returns a list
      view of its own (rows of its own painting). }
    function CreateList: TW11ListView; virtual;
    { The control shown as the details: the selected item's Page, else
      Details. }
    function CurrentDetails: TControl; virtual;
    { Shows the current details and hides the other items' pages; lays the
      panes out again. }
    procedure UpdateDetails; virtual;
    { The selection changed: OnSelectionChanged. }
    procedure SelectionChanged; virtual;
    { The bar above the details in compact mode, in R: the back button
      (BackRect) and the item's caption. }
    procedure PaintBackBar(P: TW11Painter; const R: TRect); virtual;
    { The bar's rectangle and its back button's, in compact mode while the
      details show (empty otherwise). }
    function BackBarRect: TRect;
    function BackRect: TRect;
    { Arranges the list, the splitter and the details for the width. }
    procedure UpdateMode;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { From the details back to the list (compact mode). }
    procedure GoBack;
    { Shows the details pane (in compact mode in place of the list). }
    procedure ShowDetailsPane;
    { The selected item; nil when none. }
    function SelectedItem: TW11Item;
    { True while the view is narrower than CompactWidth. }
    property Compact: Boolean read FCompact;
    { True while the details show in place of the list (compact mode). }
    property ShowingDetails: Boolean read FShowingDetails;
    { The list and the splitter, for what the view does not publish. }
    property List: TW11ListView read FList;
    property Splitter: TW11Splitter read FSplitter;
  published
    { Below this width (pixels at 96 DPI) one pane shows at a time; 0: never. }
    property CompactWidth: Integer read FCompactWidth write SetCompactWidth default 640;
    { The control shown for an item without a Page; fill it in OnSelectionChanged. }
    property Details: TControl read FDetails write SetDetails;
    property EmptyText: string read GetEmptyText write SetEmptyText;
    property ItemIndex: Integer read GetItemIndex write SetItemIndex default -1;
    { The list's items; an item's Page is shown as its details. }
    property Items: TW11Items read GetItems write SetItems;
    { The list pane's width in pixels at 96 DPI; the splitter changes it. }
    property ListPaneWidth: Integer read FListPaneWidth write SetListPaneWidth default 280;
    property Padding;
    property Pictures: TW11Pictures read GetPictures write SetPictures;
    property SystemFont;
    property TabOrder;
    property OnSelectionChanged: TNotifyEvent read FOnSelectionChanged write FOnSelectionChanged;
  end;

implementation

uses SysUtils, W11Compat;

type
  TWinControlAccess = class(TWinControl);

{ ---- TW11Splitter ---- }

constructor TW11Splitter.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle - [csSetCaption, csAcceptsControls];
  TabStop := False;
  FMinSize := 30;
  Width := 8;
  Height := 100;
  Align := alLeft;
end;

function TW11Splitter.SplitsWidth: Boolean;
begin
  Result := not (Align in [alTop, alBottom]);
end;

procedure TW11Splitter.RequestAlign;
begin
  inherited RequestAlign;
  if SplitsWidth then
    Cursor := crSizeWE
  else
    Cursor := crSizeNS;
end;

procedure TW11Splitter.SetMinSize(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FMinSize := Value;
end;

procedure TW11Splitter.ScaleMetrics(M, D: Integer);
begin
  FMinSize := ScaleDpiValue(FMinSize, M, D);
  inherited ScaleMetrics(M, D);
end;

function TW11Splitter.PaneSize(C: TControl): Integer;
begin
  if SplitsWidth then Result := C.Width else Result := C.Height;
end;

function TW11Splitter.FindControl: TControl;
var
  I, Best, Edge: Integer;
  C: TControl;
  R: TRect;
  Faces: Boolean;
begin
  Result := nil;
  if Parent = nil then Exit;
  Best := 0;
  for I := 0 to Parent.ControlCount - 1 do
  begin
    C := Parent.Controls[I];
    if (C = Self) or not C.Visible then Continue;
    R := C.BoundsRect;
    { it must face the splitter across its length }
    if SplitsWidth then
      Faces := (R.Top < Top + Height) and (Top < R.Bottom)
    else
      Faces := (R.Left < Left + Width) and (Left < R.Right);
    if not Faces then Continue;
    { the nearest edge on the splitter's side wins }
    case Align of
      alRight:
        begin
          Edge := R.Left;
          if (Edge < Left + Width) or ((Result <> nil) and (Edge >= Best)) then Continue;
        end;
      alTop:
        begin
          Edge := R.Bottom;
          if (Edge > Top) or ((Result <> nil) and (Edge <= Best)) then Continue;
        end;
      alBottom:
        begin
          Edge := R.Top;
          if (Edge < Top + Height) or ((Result <> nil) and (Edge >= Best)) then Continue;
        end;
    else
      begin
        Edge := R.Right;
        if (Edge > Left) or ((Result <> nil) and (Edge <= Best)) then Continue;
      end;
    end;
    Best := Edge;
    Result := C;
  end;
end;

function TW11Splitter.FreeRoom: Integer;
var
  R: TRect;
  I: Integer;
  C: TControl;
begin
  { the parent's room along the split less every control docked along it: what
    the filling pane (or the empty room) has }
  R := Parent.ClientRect;
  TWinControlAccess(Parent).AdjustClientRect(R);
  if SplitsWidth then Result := R.Right - R.Left else Result := R.Bottom - R.Top;
  for I := 0 to Parent.ControlCount - 1 do
  begin
    C := Parent.Controls[I];
    if not C.Visible then Continue;
    if SplitsWidth and (C.Align in [alLeft, alRight]) then
      Dec(Result, C.Width)
    else if not SplitsWidth and (C.Align in [alTop, alBottom]) then
      Dec(Result, C.Height);
  end;
end;

function TW11Splitter.AcceptSize(var NewSize: Integer): Boolean;
begin
  Result := True;
  if Assigned(FOnCanResize) then
    FOnCanResize(Self, NewSize, Result);
end;

procedure TW11Splitter.Moved;
begin
  if Assigned(FOnMoved) then
    FOnMoved(Self);
end;

procedure TW11Splitter.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if (Button <> mbLeft) or not Enabled then Exit;
  FControl := FindControl;
  if FControl = nil then Exit;
  FDownPos := ClientToScreen(Point(X, Y));
  FStartSize := PaneSize(FControl);
  FDragging := True;
  Invalidate;
end;

procedure TW11Splitter.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  Pt: TPoint;
  Delta, NewSize, MaxSize: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  if not FDragging or (FControl = nil) then Exit;
  Pt := ClientToScreen(Point(X, Y));
  if SplitsWidth then Delta := Pt.X - FDownPos.X else Delta := Pt.Y - FDownPos.Y;
  if Align in [alRight, alBottom] then Delta := -Delta;
  NewSize := FStartSize + Delta;
  { grow only into the room beyond MinSize, shrink not below MinSize (nor below
    the size it had, when that was smaller already) }
  MaxSize := PaneSize(FControl) + FreeRoom - FMinSize;
  if MaxSize < PaneSize(FControl) then MaxSize := PaneSize(FControl);
  if NewSize > MaxSize then NewSize := MaxSize;
  if FStartSize < FMinSize then
  begin
    if NewSize < FStartSize then NewSize := FStartSize;
  end
  else if NewSize < FMinSize then
    NewSize := FMinSize;
  if (NewSize = PaneSize(FControl)) or not AcceptSize(NewSize) then Exit;
  if SplitsWidth then
    FControl.Width := NewSize
  else
    FControl.Height := NewSize;
  Parent.Update;
end;

procedure TW11Splitter.EndDrag;
begin
  if not FDragging then Exit;
  FDragging := False;
  Invalidate;
  if (FControl <> nil) and (PaneSize(FControl) <> FStartSize) then
    Moved;
  FControl := nil;
end;

procedure TW11Splitter.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button = mbLeft then
    EndDrag;
end;

procedure TW11Splitter.WMCaptureChanged(var Msg: TMessage);
begin
  inherited;
  EndDrag;
end;

function TW11Splitter.PartState(Part: Integer): TW11State;
begin
  Result := inherited PartState(Part);
  if FDragging and (Result <> wsDisabled) then
    Result := wsPressed;
end;

procedure TW11Splitter.PaintContent(P: TW11Painter);
var
  S: TW11State;
  T, C: Integer;
  Color: TW11Color;
  R: TRect;
begin
  S := BodyState;
  if S in [wsHover, wsPressed] then
  begin
    T := Scale(3);
    if S = wsPressed then Color := Palette.AccentSecondary else Color := Palette.Accent;
  end
  else
  begin
    T := 1;
    Color := Palette.Divider;
  end;
  if SplitsWidth then
  begin
    C := (ClientWidth - T) div 2;
    R := Rect(C, 0, C + T, ClientHeight);
  end
  else
  begin
    C := (ClientHeight - T) div 2;
    R := Rect(0, C, ClientWidth, C + T);
  end;
  P.FillRoundRect(R, T / 2, Color);
end;

{ ---- TW11ListDetailsView ---- }

constructor TW11ListDetailsView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csAcceptsControls] - [csSetCaption];
  TabStop := False;
  FListPaneWidth := 280;
  FCompactWidth := 640;
  FList := CreateList;
  FList.Parent := Self;
  FList.Align := alLeft;
  FList.Width := FListPaneWidth;
  FList.OnChange := ListChange;
  FList.OnItemClick := ListItemClick;
  FSplitter := TW11Splitter.Create(Self);
  FSplitter.Parent := Self;
  FSplitter.Align := alLeft;
  FSplitter.Left := FListPaneWidth;
  FSplitter.MinSize := 160;
  FSplitter.OnMoved := SplitterMoved;
  Width := 720;
  Height := 400;
end;

destructor TW11ListDetailsView.Destroy;
begin
  if FList <> nil then
  begin
    FList.OnChange := nil;
    FList.OnItemClick := nil;
  end;
  inherited Destroy;
end;

function TW11ListDetailsView.CreateList: TW11ListView;
begin
  Result := TW11ListView.Create(Self);
end;

function TW11ListDetailsView.GetItems: TW11Items;
begin
  Result := FList.Items;
end;

procedure TW11ListDetailsView.SetItems(Value: TW11Items);
begin
  FList.Items := Value;
end;

function TW11ListDetailsView.GetPictures: TW11Pictures;
begin
  Result := FList.Pictures;
end;

procedure TW11ListDetailsView.SetPictures(Value: TW11Pictures);
begin
  FList.Pictures := Value;
end;

function TW11ListDetailsView.GetItemIndex: Integer;
begin
  Result := FList.ItemIndex;
end;

procedure TW11ListDetailsView.SetItemIndex(Value: Integer);
begin
  FList.ItemIndex := Value;
end;

function TW11ListDetailsView.GetEmptyText: string;
begin
  Result := FList.EmptyText;
end;

procedure TW11ListDetailsView.SetEmptyText(const Value: string);
begin
  FList.EmptyText := Value;
end;

procedure TW11ListDetailsView.SetDetails(Value: TControl);
begin
  if Value = FDetails then Exit;
  FDetails := Value;
  if Value <> nil then
    Value.FreeNotification(Self);
  UpdateDetails;
end;

procedure TW11ListDetailsView.SetListPaneWidth(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FListPaneWidth := Value;
  UpdateMode;
end;

procedure TW11ListDetailsView.SetCompactWidth(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FCompactWidth := Value;
  UpdateMode;
end;

procedure TW11ListDetailsView.ScaleMetrics(M, D: Integer);
begin
  FListPaneWidth := ScaleDpiValue(FListPaneWidth, M, D);
  FCompactWidth := ScaleDpiValue(FCompactWidth, M, D);
  inherited ScaleMetrics(M, D);
  UpdateMode;
end;

procedure TW11ListDetailsView.Notification(AComponent: TComponent; Operation: TOperation);
var
  I: Integer;
begin
  inherited Notification(AComponent, Operation);
  if Operation <> opRemove then Exit;
  if AComponent = FDetails then
    FDetails := nil;
  if (FList <> nil) and not (csDestroying in ComponentState) then
    for I := 0 to FList.Items.Count - 1 do
      if FList.Items[I].Page = AComponent then
        FList.Items[I].Page := nil;
end;

procedure TW11ListDetailsView.Loaded;
begin
  inherited Loaded;
  UpdateMode;
end;

procedure TW11ListDetailsView.Resize;
begin
  inherited Resize;
  UpdateMode;
end;

function TW11ListDetailsView.SelectedItem: TW11Item;
begin
  if (FList.ItemIndex >= 0) and (FList.ItemIndex < FList.Items.Count) then
    Result := FList.Items[FList.ItemIndex]
  else
    Result := nil;
end;

function TW11ListDetailsView.CurrentDetails: TControl;
var
  Item: TW11Item;
begin
  Item := SelectedItem;
  if (Item <> nil) and (Item.Page <> nil) then
    Result := Item.Page
  else
    Result := FDetails;
end;

procedure TW11ListDetailsView.UpdateMode;
var
  WantCompact, DetailsShown: Boolean;
  Cur: TControl;
begin
  if FUpdating or (FList = nil) or (csLoading in ComponentState) or (csDestroying in ComponentState) then
    Exit;
  FUpdating := True;
  DisableAlign;
  try
    WantCompact := (FCompactWidth > 0) and (Width < FCompactWidth);
    if not WantCompact then FShowingDetails := False;
    FCompact := WantCompact;
    if FCompact then
    begin
      FList.Visible := not FShowingDetails;
      FList.Align := alClient;
    end
    else
    begin
      FList.Align := alLeft;
      FList.Width := FListPaneWidth;
      FList.Visible := True;
    end;
    FSplitter.Visible := not FCompact;
    FSplitter.Left := FList.Left + FList.Width;
    DetailsShown := not FCompact or FShowingDetails;
    Cur := CurrentDetails;
    if Cur <> nil then
      Cur.Visible := DetailsShown;
  finally
    EnableAlign;
    FUpdating := False;
  end;
  Realign;
  Invalidate;
end;

procedure TW11ListDetailsView.UpdateDetails;
var
  I: Integer;
  Cur, Pg: TControl;
begin
  if (FList = nil) or (csLoading in ComponentState) or (csDestroying in ComponentState) then Exit;
  Cur := CurrentDetails;
  for I := 0 to FList.Items.Count - 1 do
  begin
    Pg := FList.Items[I].Page;
    if Pg = nil then Continue;
    Pg.FreeNotification(Self);
    if Pg <> Cur then
      Pg.Visible := False;
  end;
  if (FDetails <> nil) and (FDetails <> Cur) then
    FDetails.Visible := False;
  if Cur <> nil then
    Cur.BringToFront;
  UpdateMode;
end;

procedure TW11ListDetailsView.SelectionChanged;
begin
  if Assigned(FOnSelectionChanged) then
    FOnSelectionChanged(Self);
end;

procedure TW11ListDetailsView.ListChange(Sender: TObject);
begin
  UpdateDetails;
  SelectionChanged;
end;

procedure TW11ListDetailsView.ListItemClick(Sender: TObject; Item: TW11Item);
begin
  if FCompact then
    ShowDetailsPane;
end;

procedure TW11ListDetailsView.SplitterMoved(Sender: TObject);
begin
  FListPaneWidth := FList.Width;
end;

procedure TW11ListDetailsView.ShowDetailsPane;
begin
  FShowingDetails := FCompact;
  UpdateMode;
end;

procedure TW11ListDetailsView.GoBack;
begin
  if not FShowingDetails then Exit;
  FShowingDetails := False;
  UpdateMode;
  if FList.CanFocus then
    FList.SetFocus;
end;

function TW11ListDetailsView.ContentInsets: TRect;
begin
  Result := inherited ContentInsets;
  if FCompact and FShowingDetails then
    Inc(Result.Top, Scale(44));
end;

function TW11ListDetailsView.BackBarRect: TRect;
var
  CR: TRect;
begin
  if not (FCompact and FShowingDetails) then
  begin
    Result := Rect(0, 0, 0, 0);
    Exit;
  end;
  CR := ContentRect;
  Result := Rect(CR.Left, CR.Top - Scale(44), CR.Right, CR.Top);
end;

function TW11ListDetailsView.BackRect: TRect;
var
  B: TRect;
begin
  B := BackBarRect;
  if IsRectEmpty(B) then
    Result := B
  else
    Result := Rect(B.Left + Scale(4), B.Top + Scale(4), B.Left + Scale(40), B.Top + Scale(40));
end;

function TW11ListDetailsView.BackPart: Integer;
begin
  Result := MakePart(-1, 1);
end;

procedure TW11ListDetailsView.AlignControls(AControl: TControl; var Rect: TRect);
var
  Cur: TControl;
begin
  inherited AlignControls(AControl, Rect);
  { the details take the room the list and the splitter leave, unless they
    align themselves }
  Cur := CurrentDetails;
  if (Cur <> nil) and Cur.Visible and (Cur.Parent = Self) and (Cur.Align = alNone) then
    if (Cur.Left <> Rect.Left) or (Cur.Top <> Rect.Top) or (Cur.Width <> Rect.Right - Rect.Left) or
      (Cur.Height <> Rect.Bottom - Rect.Top) then
      Cur.SetBounds(Rect.Left, Rect.Top, Rect.Right - Rect.Left, Rect.Bottom - Rect.Top);
end;

function TW11ListDetailsView.PartAt(X, Y: Integer): Integer;
begin
  if PtInRect(BackRect, Point(X, Y)) then
    Result := BackPart
  else
    Result := inherited PartAt(X, Y);
end;

procedure TW11ListDetailsView.PartClick(Part: Integer);
begin
  if Part = BackPart then
    GoBack
  else
    inherited PartClick(Part);
end;

procedure TW11ListDetailsView.PaintBackBar(P: TW11Painter; const R: TRect);
var
  B: TRect;
  Item: TW11Item;
begin
  B := BackRect;
  W11DrawGlyphButton(P, B, icoBack, Scale(16), PartState(BackPart), Palette^, Dpi);
  Item := SelectedItem;
  if Item <> nil then
    P.Text(W11Wide(Item.Caption), Rect(B.Right + Scale(8), R.Top, R.Right - Scale(8), R.Bottom),
      TextFont(txBodyStrong), Palette.TextPrimary, whLeft, wvCenter, [wtEllipsis]);
end;

procedure TW11ListDetailsView.PaintContent(P: TW11Painter);
var
  R: TRect;
begin
  inherited PaintContent(P);
  R := BackBarRect;
  if not IsRectEmpty(R) then
    PaintBackBar(P, R);
end;

end.
