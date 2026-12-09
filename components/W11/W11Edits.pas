{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Edits;

{ Text fields: TW11TextBox, TW11PasswordBox, TW11NumberBox, TW11AutoSuggestBox.

  Class tree:

    TW11InnerEdit          the EDIT control a field types into: no border, the
                           field's colours, its pixels made opaque when it lies
                           on a DWM backdrop (GDI writes no alpha).
    TW11CustomEditHost     the field (a TW11HeaderedControl: an optional Header
    |                      above it), the frame of an input (its bottom edge the accent colour while it
    |                      is typed in), the inner edit, and glyph buttons at
    |                      the right. A descendant tells how many buttons it
    |                      has, which show, their icons and what a click does
    |                      (ButtonCount, ButtonVisible, ButtonIcon,
    |                      ButtonClick); EditKeyDown sees the keys first.
    +- TW11TextBox         a clear button while it has text and the focus.
    +- TW11PasswordBox     the characters hidden; a reveal button.
    +- TW11NumberBox       a number between Minimum and Maximum: up / down
    |                      buttons, the arrow keys, the wheel; checked and
    |                      formatted when the field is left.
    +- TW11AutoSuggestBox  suggestions in a flyout list (TW11PopupList) as the
                           user types; Matches filters them, UpdateList shows
                           them, Submit sends the query.

  In the designer the inner edit is hidden and the host draws the text. }

interface

uses Windows, Messages, Classes, Graphics, Controls, StdCtrls, W11Paint, W11Theme, W11Visuals,
  W11Controls, W11Lists;

type
  TW11CustomEditHost = class;

  TW11InnerEdit = class(TCustomEdit)
  private
    FHost: TW11CustomEditHost;
    procedure WMPaint(var Msg: TWMPaint); message WM_PAINT;
    procedure WMSetFocus(var Msg: TWMSetFocus); message WM_SETFOCUS;
    procedure WMKillFocus(var Msg: TWMKillFocus); message WM_KILLFOCUS;
    procedure WMNCHitTest(var Msg: TWMNCHitTest); message WM_NCHITTEST;
  protected
    procedure CreateWnd; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    procedure Change; override;
  public
    constructor Create(AHost: TW11CustomEditHost); reintroduce; virtual;
    property Host: TW11CustomEditHost read FHost;
  end;

  TW11InnerEditClass = class of TW11InnerEdit;

  TW11CustomEditHost = class(TW11HeaderedControl)
  private
    FEdit: TW11InnerEdit;
    FPlaceholderText: string;
    FOnChange: TNotifyEvent;
    procedure SetPlaceholderText(const Value: string);
    function GetReadOnly: Boolean;
    procedure SetReadOnly(Value: Boolean);
    function GetMaxLength: Integer;
    procedure SetMaxLength(Value: Integer);
    procedure CMEnabledChanged(var Msg: TMessage); message CM_ENABLEDCHANGED;
  protected
    procedure CreateWnd; override;
    procedure Loaded; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure ThemeChanged(ModeChanged: Boolean); override;
    procedure ScaleMetrics(M, D: Integer); override;
    procedure HeaderChanged; override;
    function GetText: string;
    procedure SetText(const Value: string);
    procedure PaintContent(P: TW11Painter); override;
    procedure PaintFocus(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;

    { ---- for descendants ---- }

    { The number of glyph buttons at the field's right (none by default). }
    function ButtonCount: Integer; virtual;
    { True when button I shows now. }
    function ButtonVisible(I: Integer): Boolean; virtual;
    function ButtonIcon(I: Integer): TW11Icon; virtual;
    procedure ButtonClick(I: Integer); virtual;
    { The rectangle of button I (empty when hidden). }
    function ButtonRect(I: Integer): TRect;
    { A key in the inner edit, before it handles it; Key := 0 eats it. }
    procedure EditKeyDown(var Key: Word; Shift: TShiftState); virtual;
    { A character typed in the inner edit; Key := #0 eats it. }
    procedure EditKeyPress(var Key: Char); virtual;
    { The inner edit's text changed: DoChange by default. }
    procedure EditChanged; virtual;
    { OnChange. }
    procedure DoChange; virtual;
    { The inner edit got or lost the focus. }
    procedure EditFocusChanged; virtual;
    { The inner edit's window was made (again): what is sent to the window goes here. UpdateEdit by
      default. }
    procedure EditCreated; virtual;
    { The class of the inner edit, made by the constructor: a descendant of TW11InnerEdit changes
      its window (CreateParams: a multi-line edit) or its messages (WndProc: every key). }
    function InnerEditClass: TW11InnerEditClass; virtual;
    { Places the inner edit and gives it the theme's colours and font. }
    procedure UpdateEdit; virtual;
    { True when the empty field shows PlaceholderText (True by default): a descendant whose field
      shows something else while its edit is empty (the token box's chips) returns False, and
      UpdateEdit is called again when the answer changes. }
    function PlaceholderShown: Boolean; virtual;
    { Gives the inner edit the field's colours over the ground under it (opaque: an EDIT has
      no alpha); called by UpdateEdit and at every paint, so that a ground that changed
      afterwards (the form's colour after a theme change) is followed. }
    procedure UpdateEditColors;
    { True while the inner edit has the focus. }
    function EditFocused: Boolean;
    property Edit: TW11InnerEdit read FEdit;
    { Shown in the empty field. }
    property PlaceholderText: string read FPlaceholderText write SetPlaceholderText;
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly default False;
    property MaxLength: Integer read GetMaxLength write SetMaxLength default 0;
    property Text: string read GetText write SetText;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetFocus; override;
    function Focused: Boolean; override;
    procedure SelectAll;
  end;

  TW11TextBox = class(TW11CustomEditHost)
  protected
    function ButtonCount: Integer; override;
    function ButtonVisible(I: Integer): Boolean; override;
    function ButtonIcon(I: Integer): TW11Icon; override;
    procedure ButtonClick(I: Integer); override;
    procedure EditChanged; override;
  published
    property Header;
    property MaxLength;
    property PlaceholderText;
    property ReadOnly;
    property SystemFont;
    property TabOrder;
    property Text;
    property OnChange;
  end;

  TW11PasswordBox = class(TW11CustomEditHost)
  private
    FRevealed: Boolean;
    procedure ApplyPasswordChar;
  protected
    procedure EditCreated; override;
    function ButtonCount: Integer; override;
    function ButtonVisible(I: Integer): Boolean; override;
    function ButtonIcon(I: Integer): TW11Icon; override;
    procedure ButtonClick(I: Integer); override;
    procedure EditChanged; override;
  published
    property Header;
    property MaxLength;
    { The password. }
    property Password: string read GetText write SetText;
    property PlaceholderText;
    property SystemFont;
    property TabOrder;
    property OnChange;
  end;

  TW11NumberBox = class(TW11CustomEditHost)
  private
    FValue, FMinimum, FMaximum, FSmallChange: Double;
    FDecimals: Integer;
    FUpdating: Boolean;
    procedure SetValue(Value: Double);
    procedure SetMinimum(Value: Double);
    procedure SetMaximum(Value: Double);
    procedure SetDecimals(Value: Integer);
    procedure ShowValue;
  protected
    procedure Loaded; override;
    procedure DoExit; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    function ButtonCount: Integer; override;
    function ButtonIcon(I: Integer): TW11Icon; override;
    procedure ButtonClick(I: Integer); override;
    procedure EditKeyDown(var Key: Word; Shift: TShiftState); override;
    procedure EditKeyPress(var Key: Char); override;
    procedure EditFocusChanged; override;
    procedure EditChanged; override;
    { Reads the field: the value it holds clamped, else the last value. }
    procedure Commit; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    { Value + Delta, clamped. }
    procedure StepBy(Delta: Double);
  published
    property Decimals: Integer read FDecimals write SetDecimals default 0;
    property Header;
    property Maximum: Double read FMaximum write SetMaximum;
    property Minimum: Double read FMinimum write SetMinimum;
    property PlaceholderText;
    property SmallChange: Double read FSmallChange write FSmallChange;
    property SystemFont;
    property TabOrder;
    property Value: Double read FValue write SetValue;
    property OnChange;
  end;

  TW11SuggestEvent = procedure(Sender: TObject; const QueryText: string; SuggestionIndex: Integer) of object;

  { A text field with a list of strings under it that follows what is typed:
    the base of the suggest box and the editable combo box. Its Suggestions are
    shown under it (filtered by what is typed when AutoFilter, else as
    OnTextChanged leaves them), chosen with the arrows and Enter or a click;
    Enter or the query button submit the text (Submit). Descendants say when the
    list opens (ListWanted), which entry it marks (ListSelection) and what
    matches (Matches), and publish what they need. }
  TW11CustomAutoSuggestBox = class(TW11CustomEditHost)
  private
    FSuggestions: TStrings;
    FAutoFilter: Boolean;
    FQueryIcon: TW11Icon;
    FList: TW11PopupList;
    FShown: array of Integer;
    FSetting: Boolean;
    FOnTextChanged: TNotifyEvent;
    FOnQuerySubmitted: TW11SuggestEvent;
    FOnSuggestionChosen: TW11SuggestEvent;
    procedure SetSuggestions(Value: TStrings);
    procedure ListSelect(Sender: TObject; Index: Integer);
  protected
    function ButtonCount: Integer; override;
    function ButtonVisible(I: Integer): Boolean; override;
    function ButtonIcon(I: Integer): TW11Icon; override;
    procedure ButtonClick(I: Integer); override;
    procedure EditChanged; override;
    procedure EditKeyDown(var Key: Word; Shift: TShiftState); override;
    procedure EditFocusChanged; override;
    { Whether Suggestion matches Text when AutoFilter: it contains it, ignoring case. }
    function Matches(const Suggestion, Text: string): Boolean; virtual;
    { Whether the list may open now (it needs entries that match, and the focus): while the
      field has text, by default. }
    function ListWanted: Boolean; virtual;
    { The index in Suggestions the open list marks; -1 (default) for none. }
    function ListSelection: Integer; virtual;
    { Shows the suggestions that match (all when not AutoFilter); hides the list when none. }
    procedure UpdateList; virtual;
    procedure Submit(SuggestionIndex: Integer); virtual;
    { Text set by the program: the caret at its end, the list left as it is. }
    procedure SetTextQuietly(const S: string);
    { True while the list is open. }
    function ListOpen: Boolean;
    property AutoFilter: Boolean read FAutoFilter write FAutoFilter default True;
    { The icon of the query button at the right; none: no button. }
    property QueryIcon: TW11Icon read FQueryIcon write FQueryIcon default icoSearch;
    property Suggestions: TStrings read FSuggestions write SetSuggestions;
    property OnQuerySubmitted: TW11SuggestEvent read FOnQuerySubmitted write FOnQuerySubmitted;
    property OnSuggestionChosen: TW11SuggestEvent read FOnSuggestionChosen write FOnSuggestionChosen;
    { The user typed: fill Suggestions here when AutoFilter is off. }
    property OnTextChanged: TNotifyEvent read FOnTextChanged write FOnTextChanged;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure CloseSuggestions;
  end;

  { WinUI's AutoSuggestBox: a text box that suggests as the user types; Enter or
    the query button submit the text (OnQuerySubmitted, with the index of the
    chosen suggestion or -1). }
  TW11AutoSuggestBox = class(TW11CustomAutoSuggestBox)
  published
    property AutoFilter;
    property Header;
    property MaxLength;
    property PlaceholderText;
    property QueryIcon;
    property Suggestions;
    property SystemFont;
    property TabOrder;
    property Text;
    property OnChange;
    property OnQuerySubmitted;
    property OnSuggestionChosen;
    property OnTextChanged;
  end;

  { WinUI's editable ComboBox: a text field whose chevron (Alt+Down, F4) drops
    every item; typing filters them (AutoFilter) and the text may be any value.
    ItemIndex is the item whose text is Text, ignoring case, -1 for another text;
    Enter submits the text (OnTextSubmitted). }
  TW11EditableComboBox = class(TW11CustomAutoSuggestBox)
  private
    FShowAll: Boolean;
    FItemIndex: Integer;
    FOnTextSubmitted: TW11SuggestEvent;
    function GetItems: TStrings;
    procedure SetItems(Value: TStrings);
    procedure SetItemIndex(Value: Integer);
  protected
    function ButtonVisible(I: Integer): Boolean; override;
    procedure ButtonClick(I: Integer); override;
    procedure EditChanged; override;
    procedure EditKeyDown(var Key: Word; Shift: TShiftState); override;
    function Matches(const Suggestion, Text: string): Boolean; override;
    function ListWanted: Boolean; override;
    function ListSelection: Integer; override;
    procedure Submit(SuggestionIndex: Integer); override;
    { ItemIndex follows Text. }
    procedure SyncItemIndex; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    { Drops every item. }
    procedure DropDown;
  published
    property AutoFilter;
    property Header;
    property ItemIndex: Integer read FItemIndex write SetItemIndex default -1;
    property Items: TStrings read GetItems write SetItems;
    property MaxLength;
    property PlaceholderText;
    property SystemFont;
    property TabOrder;
    property Text;
    property OnChange;
    property OnTextSubmitted: TW11SuggestEvent read FOnTextSubmitted write FOnTextSubmitted;
  end;
implementation

uses SysUtils, Forms, UxTheme, W11Compat;

const
  EM_SETCUEBANNER = $1501;

{ ---- TW11InnerEdit ---- }

constructor TW11InnerEdit.Create(AHost: TW11CustomEditHost);
begin
  inherited Create(AHost);
  FHost := AHost;
  BorderStyle := bsNone;
  AutoSize := False;
  ParentFont := False;
  ParentColor := False;
  TabStop := True;
end;

{ On a DWM backdrop the edit is drawn into a buffer whose pixels are then made
  opaque: GDI leaves the alpha of what it draws at 0, which DWM would show as
  the backdrop. }
procedure TW11InnerEdit.WMPaint(var Msg: TWMPaint);
var
  PS: TPaintStruct;
  DC, BufDC: HDC;
  Buf: HPAINTBUFFER;
  R: TRect;
begin
  if (Msg.DC <> 0) or not FHost.OnBackdrop then
  begin
    inherited;
    Exit;
  end;
  DC := BeginPaint(Handle, PS);
  try
    R := ClientRect;
    BufDC := 0;
    Buf := BeginBufferedPaint(DC, R, BPBF_TOPDOWNDIB, nil, BufDC);
    if Buf = 0 then
      Perform(WM_PRINTCLIENT, WPARAM(DC), PRF_CLIENT or PRF_ERASEBKGND)
    else
    begin
      Perform(WM_PRINTCLIENT, WPARAM(BufDC), PRF_CLIENT or PRF_ERASEBKGND);
      BufferedPaintSetAlpha(Buf, nil, 255);
      EndBufferedPaint(Buf, True);
    end;
  finally
    EndPaint(Handle, PS);
  end;
end;

procedure TW11InnerEdit.CreateWnd;
begin
  inherited CreateWnd;
  FHost.EditCreated;
end;

procedure TW11InnerEdit.WMSetFocus(var Msg: TWMSetFocus);
begin
  inherited;
  FHost.EditFocusChanged;
end;

procedure TW11InnerEdit.WMKillFocus(var Msg: TWMKillFocus);
begin
  inherited;
  FHost.EditFocusChanged;
end;

procedure TW11InnerEdit.WMNCHitTest(var Msg: TWMNCHitTest);
begin
  inherited;
  { the designer selects the host }
  if csDesigning in FHost.ComponentState then
    Msg.Result := HTTRANSPARENT;
end;

procedure TW11InnerEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  FHost.EditKeyDown(Key, Shift);
  if Key <> 0 then
    inherited KeyDown(Key, Shift);
end;

procedure TW11InnerEdit.KeyPress(var Key: Char);
begin
  FHost.EditKeyPress(Key);
  if Key <> #0 then
    inherited KeyPress(Key);
end;

procedure TW11InnerEdit.Change;
begin
  inherited Change;
  FHost.EditChanged;
end;

{ ---- TW11CustomEditHost ---- }

constructor TW11CustomEditHost.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 200;
  Height := 32;
  TabStop := False;
  FEdit := InnerEditClass.Create(Self);
  FEdit.Parent := Self;
  FEdit.Visible := not (csDesigning in ComponentState);
end;

procedure TW11CustomEditHost.CreateWnd;
begin
  inherited CreateWnd;
  UpdateEdit;
end;

procedure TW11CustomEditHost.Loaded;
begin
  inherited Loaded;
  UpdateEdit;
end;

procedure TW11CustomEditHost.Resize;
begin
  inherited Resize;
  UpdateEdit;
end;

procedure TW11CustomEditHost.ScaleMetrics(M, D: Integer);
begin
  inherited ScaleMetrics(M, D);
  UpdateEdit;
end;

procedure TW11CustomEditHost.ThemeChanged(ModeChanged: Boolean);
begin
  inherited ThemeChanged(ModeChanged);
  UpdateEdit;
end;

procedure TW11CustomEditHost.CMEnabledChanged(var Msg: TMessage);
begin
  inherited;
  FEdit.Enabled := Enabled;
  UpdateEdit;
end;

function TW11CustomEditHost.ButtonRect(I: Integer): TRect;
var
  F: TRect;
  J, X, W: Integer;
begin
  F := FieldRect;
  W := Scale(30);
  X := F.Right - Scale(4);
  for J := ButtonCount - 1 downto I do
    if ButtonVisible(J) then
    begin
      if J = I then
      begin
        Result := Rect(X - W, F.Top + Scale(4), X, F.Bottom - Scale(4));
        Exit;
      end;
      Dec(X, W);
    end;
  Result := Rect(0, 0, 0, 0);
end;

procedure TW11CustomEditHost.UpdateEdit;
var
  F: TRect;
  I, Right, H: Integer;
  Spec: TW11FontSpec;
  W: WideString;
begin
  { without a window yet nothing can be measured (the client rectangle needs one): CreateWnd
    comes back here }
  if (FEdit = nil) or (csDestroying in ComponentState) or not HandleAllocated then Exit;
  F := FieldRect;
  Right := F.Right - Scale(8);
  for I := 0 to ButtonCount - 1 do
    if ButtonVisible(I) and (ButtonRect(I).Left < Right) then
      Right := ButtonRect(I).Left;
  Spec := TextFont(txBody);
  FEdit.Font.Name := Spec.Name;
  FEdit.Font.Height := -Spec.Height;
  UpdateEditColors;
  H := Spec.Height * 4 div 3 + 2;
  FEdit.SetBounds(F.Left + Scale(11), (F.Top + F.Bottom - H) div 2, Right - F.Left - Scale(11), H);
  if FEdit.HandleAllocated then
  begin
    if PlaceholderShown then
      W := W11Wide(FPlaceholderText)
    else
      W := '';
    SendMessageW(FEdit.Handle, EM_SETCUEBANNER, 1, LPARAM(PWideChar(W)));
  end;
  Invalidate;
end;

function TW11CustomEditHost.InnerEditClass: TW11InnerEditClass;
begin
  Result := TW11InnerEdit;
end;

function TW11CustomEditHost.PlaceholderShown: Boolean;
begin
  Result := True;
end;

procedure TW11CustomEditHost.UpdateEditColors;
var
  F: TRect;
  C: TW11FrameColors;
  Fill: TW11Color;
  Back, Fore: TColor;
begin
  if (FEdit = nil) or (csDestroying in ComponentState) or not HandleAllocated then Exit;
  F := FieldRect;
  C := W11InputColors(Palette^, FieldState, EditFocused);
  Fill := ArgbOver(C.Fill, GroundColorAt((F.Left + F.Right) div 2, (F.Top + F.Bottom) div 2));
  Back := ArgbToColor(Fill);
  Fore := ArgbToColor(ArgbOver(C.Text, Fill));
  if FEdit.Color <> Back then FEdit.Color := Back;
  if FEdit.Font.Color <> Fore then FEdit.Font.Color := Fore;
end;

function TW11CustomEditHost.EditFocused: Boolean;
begin
  Result := (FEdit <> nil) and FEdit.Focused;
end;

function TW11CustomEditHost.Focused: Boolean;
begin
  Result := EditFocused;
end;

procedure TW11CustomEditHost.SetFocus;
begin
  if FEdit.CanFocus then
    FEdit.SetFocus
  else
    inherited SetFocus;
end;

procedure TW11CustomEditHost.SelectAll;
begin
  FEdit.SelectAll;
end;

function TW11CustomEditHost.GetText: string;
begin
  Result := FEdit.Text;
end;

procedure TW11CustomEditHost.SetText(const Value: string);
begin
  FEdit.Text := Value;
  Invalidate;
end;

procedure TW11CustomEditHost.HeaderChanged;
begin
  UpdateEdit;
end;

procedure TW11CustomEditHost.SetPlaceholderText(const Value: string);
begin
  FPlaceholderText := Value;
  UpdateEdit;
end;

function TW11CustomEditHost.GetReadOnly: Boolean;
begin
  Result := FEdit.ReadOnly;
end;

procedure TW11CustomEditHost.SetReadOnly(Value: Boolean);
begin
  FEdit.ReadOnly := Value;
  UpdateEdit;
end;

function TW11CustomEditHost.GetMaxLength: Integer;
begin
  Result := FEdit.MaxLength;
end;

procedure TW11CustomEditHost.SetMaxLength(Value: Integer);
begin
  FEdit.MaxLength := Value;
end;

procedure TW11CustomEditHost.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if (Button = mbLeft) and (PressedPart = W11BodyPart) and FEdit.CanFocus then
    FEdit.SetFocus;
end;

function TW11CustomEditHost.PartAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to ButtonCount - 1 do
    if ButtonVisible(I) and PtInRect(ButtonRect(I), Point(X, Y)) then
    begin
      Result := MakePart(-1, I + 1);
      Exit;
    end;
  if PtInRect(FieldRect, Point(X, Y)) then
    Result := W11BodyPart
  else
    Result := W11NoPart;
end;

procedure TW11CustomEditHost.PartClick(Part: Integer);
begin
  if (PartIndex(Part) = -1) and (PartSub(Part) > 0) then
    ButtonClick(PartSub(Part) - 1)
  else
    inherited PartClick(Part);
end;

function TW11CustomEditHost.ButtonCount: Integer;
begin
  Result := 0;
end;

function TW11CustomEditHost.ButtonVisible(I: Integer): Boolean;
begin
  Result := True;
end;

function TW11CustomEditHost.ButtonIcon(I: Integer): TW11Icon;
begin
  Result := icoNone;
end;

procedure TW11CustomEditHost.ButtonClick(I: Integer);
begin
end;

procedure TW11CustomEditHost.EditKeyDown(var Key: Word; Shift: TShiftState);
begin
end;

procedure TW11CustomEditHost.EditKeyPress(var Key: Char);
begin
end;

procedure TW11CustomEditHost.EditChanged;
begin
  DoChange;
end;

procedure TW11CustomEditHost.DoChange;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;


procedure TW11CustomEditHost.EditFocusChanged;
begin
  UpdateEdit;
end;

procedure TW11CustomEditHost.EditCreated;
begin
  UpdateEdit;
end;

procedure TW11CustomEditHost.PaintContent(P: TW11Painter);
var
  F, R: TRect;
  C: TW11FrameColors;
  I: Integer;
  S: string;
  Color: TW11Color;
begin
  UpdateEditColors;
  PaintHeader(P);
  F := FieldRect;
  C := W11InputColors(Palette^, FieldState, EditFocused);
  W11DrawFrame(P, F, CornerRadius, C);
  if EditFocused then
    P.FillRoundRect(Rect(F.Left, F.Bottom - Scale(2), F.Right, F.Bottom), 0, 0, CornerRadius,
      CornerRadius, C.StrokeBottom);
  for I := 0 to ButtonCount - 1 do
    if ButtonVisible(I) then
      W11DrawGlyphButton(P, ButtonRect(I), ButtonIcon(I), Scale(12), PartState(MakePart(-1, I + 1)),
        Palette^, Dpi);
  if not FEdit.Visible then
  begin
    { the designer: the host shows the text itself }
    S := FEdit.Text;
    Color := C.Text;
    if (S = '') and PlaceholderShown then
    begin
      S := FPlaceholderText;
      Color := Palette.TextSecondary;
    end;
    { where the edit lies at run time (UpdateEdit: clear of the buttons and of what a descendant
      draws beside the text), else the whole field }
    if FEdit.Width > 0 then
      R := Rect(FEdit.Left, F.Top, FEdit.Left + FEdit.Width, F.Bottom)
    else
      R := Rect(F.Left + Scale(11), F.Top, F.Right - Scale(8), F.Bottom);
    P.Text(W11Wide(S), R, TextFont(txBody), Color, whLeft, wvCenter, [wtEllipsis]);
  end;
end;

procedure TW11CustomEditHost.PaintFocus(P: TW11Painter);
begin
  { the accent edge shows the focus }
end;

{ ---- TW11TextBox ---- }

function TW11TextBox.ButtonCount: Integer;
begin
  Result := 1;
end;

function TW11TextBox.ButtonVisible(I: Integer): Boolean;
begin
  Result := EditFocused and (Text <> '') and not ReadOnly;
end;

function TW11TextBox.ButtonIcon(I: Integer): TW11Icon;
begin
  Result := icoCancel;
end;

procedure TW11TextBox.ButtonClick(I: Integer);
begin
  Text := '';
  SetFocus;
end;

procedure TW11TextBox.EditChanged;
begin
  UpdateEdit;
  inherited EditChanged;
end;

{ ---- TW11PasswordBox ---- }

procedure TW11PasswordBox.EditCreated;
begin
  inherited EditCreated;
  ApplyPasswordChar;
end;

procedure TW11PasswordBox.ApplyPasswordChar;
begin
  if not Edit.HandleAllocated then Exit;
  { a black circle (U+25CF), which no ANSI code page of UTF-8 mode can give PasswordChar }
  if FRevealed then
    SendMessageW(Edit.Handle, EM_SETPASSWORDCHAR, 0, 0)
  else
    SendMessageW(Edit.Handle, EM_SETPASSWORDCHAR, $25CF, 0);
  Edit.Invalidate;
end;

function TW11PasswordBox.ButtonCount: Integer;
begin
  Result := 1;
end;

function TW11PasswordBox.ButtonVisible(I: Integer): Boolean;
begin
  Result := EditFocused and (Text <> '');
end;

function TW11PasswordBox.ButtonIcon(I: Integer): TW11Icon;
begin
  Result := icoView;
end;

procedure TW11PasswordBox.ButtonClick(I: Integer);
begin
  FRevealed := not FRevealed;
  ApplyPasswordChar;
  SetFocus;
end;

procedure TW11PasswordBox.EditChanged;
begin
  UpdateEdit;
  inherited EditChanged;
end;

{ ---- TW11NumberBox ---- }

constructor TW11NumberBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FMaximum := 100;
  FSmallChange := 1;
  ShowValue;
end;

procedure TW11NumberBox.Loaded;
begin
  inherited Loaded;
  ShowValue;
end;

procedure TW11NumberBox.ShowValue;
begin
  FUpdating := True;
  try
    Text := FloatToStrF(FValue, ffFixed, 18, FDecimals);
  finally
    FUpdating := False;
  end;
end;

procedure TW11NumberBox.SetValue(Value: Double);
begin
  if not (csLoading in ComponentState) then
  begin
    if Value < FMinimum then Value := FMinimum;
    if Value > FMaximum then Value := FMaximum;
  end;
  if Value <> FValue then
  begin
    FValue := Value;
    if not (csLoading in ComponentState) then
      DoChange;
  end;
  if not (csLoading in ComponentState) then
    ShowValue;
end;

procedure TW11NumberBox.SetMinimum(Value: Double);
begin
  FMinimum := Value;
  if FMaximum < Value then FMaximum := Value;
  SetValue(FValue);
end;

procedure TW11NumberBox.SetMaximum(Value: Double);
begin
  FMaximum := Value;
  if FMinimum > Value then FMinimum := Value;
  SetValue(FValue);
end;

procedure TW11NumberBox.SetDecimals(Value: Integer);
begin
  if Value < 0 then Value := 0;
  if Value > 15 then Value := 15;
  FDecimals := Value;
  ShowValue;
end;

procedure TW11NumberBox.StepBy(Delta: Double);
begin
  Commit;
  Value := FValue + Delta;
end;

procedure TW11NumberBox.Commit;
var
  D: Double;
begin
  if FUpdating then Exit;
  if TryStrToFloat(Trim(Text), D) then
    Value := D
  else
    ShowValue;
end;

procedure TW11NumberBox.EditChanged;
begin
  { OnChange comes with a new Value, not with every key }
end;

procedure TW11NumberBox.DoExit;
begin
  Commit;
  inherited DoExit;
end;

procedure TW11NumberBox.EditFocusChanged;
begin
  if not EditFocused then
    Commit;
  inherited EditFocusChanged;
end;

function TW11NumberBox.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
  if not Result and EditFocused then
  begin
    if WheelDelta > 0 then StepBy(FSmallChange) else StepBy(-FSmallChange);
    Result := True;
  end;
end;

function TW11NumberBox.ButtonCount: Integer;
begin
  Result := 2;
end;

function TW11NumberBox.ButtonIcon(I: Integer): TW11Icon;
begin
  if I = 0 then Result := icoChevronUp else Result := icoChevronDown;
end;

procedure TW11NumberBox.ButtonClick(I: Integer);
begin
  if I = 0 then StepBy(FSmallChange) else StepBy(-FSmallChange);
  SetFocus;
end;

procedure TW11NumberBox.EditKeyDown(var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_UP: StepBy(FSmallChange);
    VK_DOWN: StepBy(-FSmallChange);
    VK_PRIOR: StepBy(FSmallChange * 10);
    VK_NEXT: StepBy(-FSmallChange * 10);
    VK_RETURN: Commit;
  else
    Exit;
  end;
  Key := 0;
end;

procedure TW11NumberBox.EditKeyPress(var Key: Char);
begin
  if not (CharInSet(Key, [#8, '0'..'9', '-', '+', 'e', 'E']) or (Key = DecimalSeparator)) and (Key >= ' ') then
    Key := #0;
end;

{ ---- TW11AutoSuggestBox ---- }

constructor TW11CustomAutoSuggestBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSuggestions := TStringList.Create;
  FAutoFilter := True;
  FQueryIcon := icoSearch;
end;

destructor TW11CustomAutoSuggestBox.Destroy;
begin
  FSuggestions.Free;
  inherited Destroy;
end;

procedure TW11CustomAutoSuggestBox.SetSuggestions(Value: TStrings);
begin
  FSuggestions.Assign(Value);
end;

function TW11CustomAutoSuggestBox.ButtonCount: Integer;
begin
  Result := 2;
end;

function TW11CustomAutoSuggestBox.ButtonVisible(I: Integer): Boolean;
begin
  if I = 0 then
    Result := EditFocused and (Text <> '')
  else
    Result := FQueryIcon <> icoNone;
end;

function TW11CustomAutoSuggestBox.ButtonIcon(I: Integer): TW11Icon;
begin
  if I = 0 then Result := icoCancel else Result := FQueryIcon;
end;

procedure TW11CustomAutoSuggestBox.ButtonClick(I: Integer);
begin
  if I = 0 then
  begin
    Text := '';
    CloseSuggestions;
    SetFocus;
  end
  else
    Submit(-1);
end;

function TW11CustomAutoSuggestBox.Matches(const Suggestion, Text: string): Boolean;
begin
  Result := (Text = '') or (Pos(AnsiUpperCase(Text), AnsiUpperCase(Suggestion)) > 0);
end;

procedure TW11CustomAutoSuggestBox.UpdateList;
var
  I, Mark: Integer;
  R, F: TRect;
begin
  FShown := nil;
  for I := 0 to FSuggestions.Count - 1 do
    if not FAutoFilter or Matches(FSuggestions[I], Text) then
    begin
      SetLength(FShown, Length(FShown) + 1);
      FShown[High(FShown)] := I;
    end;
  if (Length(FShown) = 0) or not ListWanted or not EditFocused then
  begin
    CloseSuggestions;
    Exit;
  end;
  if FList = nil then
  begin
    FList := TW11PopupList.Create(Self);
    FList.OnSelect := ListSelect;
    { the user goes on typing: a click in the field must not close the list first }
    FList.CaptureMouse := False;
  end;
  FList.Clear;
  for I := 0 to High(FShown) do
    FList.AddItem(W11Wide(FSuggestions[FShown[I]]));
  F := FieldRect;
  R.TopLeft := ClientToScreen(F.TopLeft);
  R.BottomRight := ClientToScreen(F.BottomRight);
  { the entry to mark, as a position in the list shown }
  Mark := -1;
  for I := 0 to High(FShown) do
    if FShown[I] = ListSelection then Mark := I;
  FList.Popup(R, F.Right - F.Left, Mark);
end;

function TW11CustomAutoSuggestBox.ListWanted: Boolean;
begin
  Result := Text <> '';
end;

function TW11CustomAutoSuggestBox.ListSelection: Integer;
begin
  Result := -1;
end;

function TW11CustomAutoSuggestBox.ListOpen: Boolean;
begin
  Result := (FList <> nil) and FList.Open;
end;

procedure TW11CustomAutoSuggestBox.SetTextQuietly(const S: string);
begin
  FSetting := True;
  try
    Text := S;
    if Edit.HandleAllocated then Edit.SelStart := Length(Text);
  finally
    FSetting := False;
  end;
end;

procedure TW11CustomAutoSuggestBox.CloseSuggestions;
begin
  if (FList <> nil) and FList.Open then
    FList.CloseUp;
end;

procedure TW11CustomAutoSuggestBox.ListSelect(Sender: TObject; Index: Integer);
var
  I: Integer;
begin
  if (Index < 0) or (Index > High(FShown)) then Exit;
  I := FShown[Index];
  SetTextQuietly(FSuggestions[I]);
  if Assigned(FOnSuggestionChosen) then
    FOnSuggestionChosen(Self, Text, I);
  Submit(I);
end;

procedure TW11CustomAutoSuggestBox.Submit(SuggestionIndex: Integer);
begin
  CloseSuggestions;
  if Assigned(FOnQuerySubmitted) then
    FOnQuerySubmitted(Self, Text, SuggestionIndex);
end;

procedure TW11CustomAutoSuggestBox.EditChanged;
begin
  UpdateEdit;
  inherited EditChanged;
  if FSetting then Exit;
  { the user typed: the suggestions follow }
  if Assigned(FOnTextChanged) then
    FOnTextChanged(Self);
  UpdateList;
end;

procedure TW11CustomAutoSuggestBox.EditKeyDown(var Key: Word; Shift: TShiftState);
var
  Open: Boolean;
begin
  Open := ListOpen;
  case Key of
    VK_DOWN: if Open then FList.MoveHot(1) else UpdateList;
    VK_UP: if Open then FList.MoveHot(-1);
    VK_ESCAPE: if Open then CloseSuggestions else Exit;
    VK_RETURN:
      if Open and (FList.HotIndex >= 0) then
        FList.ChooseHot
      else
        Submit(-1);
  else
    Exit;
  end;
  Key := 0;
end;

procedure TW11CustomAutoSuggestBox.EditFocusChanged;
begin
  if not EditFocused then
    CloseSuggestions;
  inherited EditFocusChanged;
end;

{ ---- TW11EditableComboBox ---- }

constructor TW11EditableComboBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FItemIndex := -1;
  QueryIcon := icoChevronDown;
end;

function TW11EditableComboBox.GetItems: TStrings;
begin
  Result := Suggestions;
end;

procedure TW11EditableComboBox.SetItems(Value: TStrings);
begin
  Suggestions := Value;
  SyncItemIndex;
end;

procedure TW11EditableComboBox.SetItemIndex(Value: Integer);
begin
  if csLoading in ComponentState then
  begin
    FItemIndex := Value;
    Exit;
  end;
  if (Value < -1) or (Value >= Items.Count) then Value := -1;
  FItemIndex := Value;
  if Value >= 0 then
  begin
    SetTextQuietly(Items[Value]);
  end;
end;

procedure TW11EditableComboBox.SyncItemIndex;
var
  I: Integer;
begin
  FItemIndex := -1;
  for I := 0 to Items.Count - 1 do
    if AnsiCompareText(Items[I], Text) = 0 then
    begin
      FItemIndex := I;
      Break;
    end;
end;

function TW11EditableComboBox.ButtonVisible(I: Integer): Boolean;
begin
  { the chevron only; no clear button }
  Result := I = 1;
end;

procedure TW11EditableComboBox.ButtonClick(I: Integer);
begin
  if ListOpen then
    CloseSuggestions
  else
    DropDown;
end;

procedure TW11EditableComboBox.DropDown;
begin
  if csDesigning in ComponentState then Exit;
  if not EditFocused and CanFocus then SetFocus;
  FShowAll := True;
  try
    UpdateList;
  finally
    FShowAll := False;
  end;
end;

function TW11EditableComboBox.Matches(const Suggestion, Text: string): Boolean;
begin
  Result := FShowAll or inherited Matches(Suggestion, Text);
end;

function TW11EditableComboBox.ListWanted: Boolean;
begin
  Result := FShowAll or inherited ListWanted;
end;

function TW11EditableComboBox.ListSelection: Integer;
begin
  Result := FItemIndex;
end;

procedure TW11EditableComboBox.EditChanged;
begin
  SyncItemIndex;
  inherited EditChanged;
end;

procedure TW11EditableComboBox.EditKeyDown(var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_F4) or ((Key = VK_DOWN) and (ssAlt in Shift)) then
  begin
    if ListOpen then CloseSuggestions else DropDown;
    Key := 0;
  end
  else
    inherited EditKeyDown(Key, Shift);
end;

procedure TW11EditableComboBox.Submit(SuggestionIndex: Integer);
begin
  inherited Submit(SuggestionIndex);
  SyncItemIndex;
  if Assigned(FOnTextSubmitted) then
    FOnTextSubmitted(Self, Text, FItemIndex);
end;

end.