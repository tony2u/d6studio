{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11TextInput;

{ More text input: TW11TextArea and TW11HotkeyBox.

  Both are TW11CustomEditHost descendants (W11Edits), so the header, the
  input frame with its accent edge, the glyph buttons, the colours of the
  inner edit and the focus are the text box's:

    TW11CustomEditHost
    +- TW11TextArea     WinUI's TextBox with AcceptsReturn: several lines,
    |                   word wrap, Windows 11's overlay scroll bar
    |                   (TW11ScrollBar) beside the text, the placeholder drawn
    |                   while it is empty, Lines as a TStrings that reads and
    |                   writes the text.
    +- TW11HotkeyBox    a shortcut recorder: while it has the focus a key
                        combination pressed becomes its ShortCut, shown as key
                        caps (Ctrl, Alt, Shift, the key); the modifiers held
                        show at once. Backspace or Delete alone clear it; Tab,
                        Esc and Enter alone do what they do in a dialog; with
                        Ctrl or Alt they are recorded too.

  The inner edit is the host's TW11InnerEdit; each control gives it a class of
  its own that adds no fields (the window style of several lines, the keys of
  the recorder), set before its window is made.

  Descendants: TW11TextArea - PaintPlaceholder (the empty text's look),
  TextRect (where the text lies in the field); TW11HotkeyBox - KeyCaps (the
  texts of the caps), PaintKeyCap (one cap), Accepts (which keys are
  recorded). }

interface

uses Windows, Messages, SysUtils, Classes, Graphics, Controls, Menus, W11Paint, W11Theme, W11Visuals,
  W11Controls, W11Scroll, W11Edits;

type
  TW11TextArea = class;

  { The lines of a TW11TextArea: a TStrings over its text. Between BeginUpdate
    and EndUpdate the changes are kept and written once. }
  TW11TextAreaLines = class(TStrings)
  private
    FArea: TW11TextArea;
    FCache: TStringList;
    FUpdating: Boolean;
    procedure Load;
    procedure Store;
  protected
    function Get(Index: Integer): string; override;
    function GetCount: Integer; override;
    procedure Put(Index: Integer; const S: string); override;
    function GetTextStr: string; override;
    procedure SetTextStr(const Value: string); override;
    procedure SetUpdateState(Updating: Boolean); override;
  public
    constructor Create(AArea: TW11TextArea);
    destructor Destroy; override;
    procedure Clear; override;
    procedure Delete(Index: Integer); override;
    procedure Insert(Index: Integer; const S: string); override;
  end;

  TW11TextArea = class(TW11CustomEditHost)
  private
    FLines: TW11TextAreaLines;
    FWordWrap: Boolean;
    FBar: TW11ScrollBar;
    FLineHeight: Integer;
    FDesignText: string;
    function GetLines: TStrings;
    procedure SetLines(Value: TStrings);
    procedure SetWordWrap(Value: Boolean);
    function GetAreaText: string;
    procedure SetAreaText(const Value: string);
    procedure BarChange(Sender: TObject);
    procedure MeasureLine;
  protected
    function InnerEditClass: TW11InnerEditClass; override;
    procedure UpdateEdit; override;
    procedure EditChanged; override;
    function PlaceholderShown: Boolean; override;
    procedure PaintContent(P: TW11Painter); override;
    { Where the text lies in the field: the inner edit's bounds, with room for
      the scroll bar at the right. }
    function TextRect: TRect; virtual;
    { Draws Placeholder in R of P, which shows the empty text (the inner edit's
      client area at run time, the field in the designer). }
    procedure PaintPlaceholder(P: TW11Painter; const R: TRect; const Placeholder: WideString); virtual;
    { Shows the scroll bar for the edit's lines and its first visible line. }
    procedure SyncScrollBar;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { The text, lines separated by CR LF. }
    property Text: string read GetAreaText write SetAreaText;
    property ScrollBar: TW11ScrollBar read FBar;
  published
    property Header;
    property Lines: TStrings read GetLines write SetLines;
    property MaxLength;
    property PlaceholderText;
    property ReadOnly;
    property SystemFont;
    property TabOrder;
    { Lines wrap at the right edge (no horizontal scrolling). }
    property WordWrap: Boolean read FWordWrap write SetWordWrap default True;
    property OnChange;
  end;

  { A key cap's text and whether it is a modifier. }
  TW11KeyCap = record
    Text: WideString;
    Modifier: Boolean;
  end;
  TW11KeyCaps = array of TW11KeyCap;

  TW11HotkeyBox = class(TW11CustomEditHost)
  private
    FShortCut: TShortCut;
    FHeld: TShiftState;
    procedure SetShortCut(Value: TShortCut);
  protected
    function InnerEditClass: TW11InnerEditClass; override;
    procedure UpdateEdit; override;
    procedure EditFocusChanged; override;
    function PlaceholderShown: Boolean; override;
    procedure PaintContent(P: TW11Painter); override;
    function ButtonCount: Integer; override;
    function ButtonVisible(I: Integer): Boolean; override;
    function ButtonIcon(I: Integer): TW11Icon; override;
    procedure ButtonClick(I: Integer); override;
    { A key pressed while the box has the focus; True when it was used (the
      key goes no further: no menu, no action, no dialog key). Records Key with
      Shift, clears the shortcut (Backspace, Delete alone), or leaves Tab, Esc
      and Enter alone to the form. }
    function KeyPressed(Key: Word; Shift: TShiftState): Boolean; virtual;
    { A key let go: the held modifiers shown again. }
    procedure KeyReleased; virtual;
    { True when Key with Shift becomes the shortcut. }
    function Accepts(Key: Word; Shift: TShiftState): Boolean; virtual;
    { The caps of ShortCut, or of the modifiers Held while nothing else is
      pressed: Ctrl, Alt, Shift, then the key's name. }
    function KeyCaps(Value: TShortCut; Held: TShiftState): TW11KeyCaps; virtual;
    { The width a cap needs. }
    function KeyCapWidth(P: TW11Painter; const Cap: TW11KeyCap): Integer; virtual;
    { Draws one cap in R. }
    procedure PaintKeyCap(P: TW11Painter; const R: TRect; const Cap: TW11KeyCap); virtual;
    { The modifiers held now (the keyboard's state). }
    function HeldModifiers: TShiftState;
  public
    constructor Create(AOwner: TComponent); override;
    { The shortcut's text as menus show it ('Ctrl+Shift+S'); empty for none. }
    function ShortCutText: string;
  published
    property Header;
    property PlaceholderText;
    { The key combination; 0 for none. }
    property ShortCut: TShortCut read FShortCut write SetShortCut default 0;
    property SystemFont;
    property TabOrder;
    property OnChange;
  end;

implementation

uses Forms, W11Compat;

type
  { The inner edit of a text area: several lines. }
  TW11AreaEdit = class(TW11InnerEdit)
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure WndProc(var Msg: TMessage); override;
  public
    procedure Rebuild;
  end;

  { The inner edit of a hotkey box: every key goes to the box. }
  TW11KeyEdit = class(TW11InnerEdit)
  protected
    procedure WndProc(var Msg: TMessage); override;
  end;

  { the protected members of an inner edit and of the hosts }
  TW11EditAccess = class(TW11InnerEdit);
  TW11AreaAccess = class(TW11TextArea);
  TW11HotkeyAccess = class(TW11HotkeyBox);

const
  DefaultHotkeyPlaceholder = 'Press a shortcut';
  CN_SYSKEYUP = CN_BASE + WM_SYSKEYUP;

{ Text without the line break TStrings.Text puts after the last line. }
function WithoutLastBreak(const S: string): string;
begin
  Result := S;
  if (Length(Result) >= 2) and (Copy(Result, Length(Result) - 1, 2) = #13#10) then
    SetLength(Result, Length(Result) - 2)
  else if (Result <> '') and CharInSet(Result[Length(Result)], [#10, #13]) then
    SetLength(Result, Length(Result) - 1);
end;

{ ---- TW11AreaEdit ---- }

procedure TW11AreaEdit.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  Params.Style := (Params.Style or ES_MULTILINE or ES_WANTRETURN or ES_AUTOVSCROLL) and
    not (WS_HSCROLL or WS_VSCROLL);
  if TW11TextArea(Host).WordWrap then
    Params.Style := Params.Style and not ES_AUTOHSCROLL;
end;

procedure TW11AreaEdit.Rebuild;
begin
  if HandleAllocated then
    RecreateWnd;
end;

procedure TW11AreaEdit.WndProc(var Msg: TMessage);
var
  Area: TW11AreaAccess;
  DC: HDC;
  P: TW11Painter;
  R: TRect;
begin
  inherited WndProc(Msg);
  Area := TW11AreaAccess(Host);
  case Msg.Msg of
    WM_PAINT:
      { a multi-line EDIT has no cue banner: the placeholder is drawn over the empty edit }
      if (GetWindowTextLength(Handle) = 0) and (Area.PlaceholderText <> '') and (Msg.WParam = 0) then
      begin
        R := ClientRect;
        if (R.Right <= R.Left) or (R.Bottom <= R.Top) then Exit;
        HideCaret(Handle);
        DC := GetDC(Handle);
        P := TW11Painter.Create(R.Right, R.Bottom);
        try
          P.Clear(ColorToArgb(Color));
          SendMessage(Handle, EM_GETRECT, 0, LPARAM(@R));
          Area.PaintPlaceholder(P, R, W11Wide(Area.PlaceholderText));
          P.Draw(DC, 0, 0);
        finally
          P.Free;
          ReleaseDC(Handle, DC);
          ShowCaret(Handle);
        end;
      end;
    WM_KEYDOWN, WM_KEYUP, WM_CHAR, WM_MOUSEWHEEL, WM_LBUTTONUP, WM_SIZE, WM_SETTEXT, EM_LINESCROLL,
    EM_SCROLLCARET, EM_REPLACESEL, WM_VSCROLL, WM_CUT, WM_PASTE, WM_CLEAR, WM_UNDO:
      Area.SyncScrollBar;
    WM_MOUSEMOVE:
      if Msg.WParam and MK_LBUTTON <> 0 then
        Area.SyncScrollBar;
  end;
end;

{ ---- TW11KeyEdit ---- }

procedure TW11KeyEdit.WndProc(var Msg: TMessage);
var
  Box: TW11HotkeyAccess;
begin
  Box := TW11HotkeyAccess(Host);
  case Msg.Msg of
    CN_KEYDOWN, CN_SYSKEYDOWN:
      if Box.KeyPressed(TWMKey(Msg).CharCode, KeyDataToShiftState(TWMKey(Msg).KeyData)) then
      begin
        Msg.Result := 1;
        Exit;
      end;
    CN_KEYUP, CN_SYSKEYUP:
      begin
        Box.KeyReleased;
        { the Alt key let go would open the form's menu }
        Msg.Result := 1;
        Exit;
      end;
    WM_CHAR, WM_SYSCHAR:
      Exit;
  end;
  inherited WndProc(Msg);
end;

{ ---- TW11TextAreaLines ---- }

constructor TW11TextAreaLines.Create(AArea: TW11TextArea);
begin
  inherited Create;
  FArea := AArea;
  FCache := TStringList.Create;
end;

destructor TW11TextAreaLines.Destroy;
begin
  FCache.Free;
  inherited Destroy;
end;

procedure TW11TextAreaLines.Load;
begin
  if not FUpdating then
    FCache.Text := FArea.Text;
end;

procedure TW11TextAreaLines.Store;
begin
  if not FUpdating then
    FArea.Text := WithoutLastBreak(FCache.Text);
end;

procedure TW11TextAreaLines.SetUpdateState(Updating: Boolean);
begin
  if Updating then
  begin
    Load;
    FUpdating := True;
  end
  else
  begin
    FUpdating := False;
    Store;
  end;
end;

function TW11TextAreaLines.Get(Index: Integer): string;
begin
  Load;
  Result := FCache[Index];
end;

function TW11TextAreaLines.GetCount: Integer;
begin
  Load;
  Result := FCache.Count;
end;

procedure TW11TextAreaLines.Put(Index: Integer; const S: string);
begin
  Load;
  FCache[Index] := S;
  Store;
end;

function TW11TextAreaLines.GetTextStr: string;
begin
  Load;
  Result := FCache.Text;
end;

procedure TW11TextAreaLines.SetTextStr(const Value: string);
begin
  FCache.Text := Value;
  Store;
end;

procedure TW11TextAreaLines.Clear;
begin
  FCache.Clear;
  Store;
end;

procedure TW11TextAreaLines.Delete(Index: Integer);
begin
  Load;
  FCache.Delete(Index);
  Store;
end;

procedure TW11TextAreaLines.Insert(Index: Integer; const S: string);
begin
  Load;
  FCache.Insert(Index, S);
  Store;
end;

{ ---- TW11TextArea ---- }

function TW11TextArea.InnerEditClass: TW11InnerEditClass;
begin
  Result := TW11AreaEdit;
end;

constructor TW11TextArea.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FWordWrap := True;
  FLines := TW11TextAreaLines.Create(Self);
  FBar := TW11ScrollBar.Create(Self);
  FBar.Visible := False;
  FBar.SmallChange := 1;
  FBar.OnChange := BarChange;
  FBar.Parent := Self;
  Width := 300;
  Height := 120;
end;

destructor TW11TextArea.Destroy;
begin
  FLines.Free;
  inherited Destroy;
end;

function TW11TextArea.GetLines: TStrings;
begin
  Result := FLines;
end;

procedure TW11TextArea.SetLines(Value: TStrings);
begin
  FLines.Assign(Value);
end;

function TW11TextArea.GetAreaText: string;
begin
  if csDesigning in ComponentState then
    Result := FDesignText
  else
    Result := Edit.Text;
end;

procedure TW11TextArea.SetAreaText(const Value: string);
begin
  { in the designer the inner edit stays empty: the host draws the text, top-aligned }
  if csDesigning in ComponentState then
  begin
    FDesignText := Value;
    Invalidate;
  end
  else
    Edit.Text := Value;
end;

procedure TW11TextArea.SetWordWrap(Value: Boolean);
begin
  if Value = FWordWrap then Exit;
  FWordWrap := Value;
  TW11AreaEdit(Edit).Rebuild;
  Invalidate;
end;

function TW11TextArea.PlaceholderShown: Boolean;
begin
  { EM_SETCUEBANNER takes no multi-line edit: PaintPlaceholder draws it }
  Result := False;
end;

function TW11TextArea.TextRect: TRect;
var
  F: TRect;
begin
  F := FieldRect;
  Result := Rect(F.Left + Scale(11), F.Top + Scale(6), F.Right - Scale(4) - MulDiv(12, Dpi, 96),
    F.Bottom - Scale(8));
  if Result.Right < Result.Left then Result.Right := Result.Left;
  if Result.Bottom < Result.Top then Result.Bottom := Result.Top;
end;

procedure TW11TextArea.MeasureLine;
var
  DC: HDC;
  Old: HFONT;
  TM: TTextMetric;
begin
  FLineHeight := TextFont(txBody).Height * 4 div 3;
  if not Edit.HandleAllocated then Exit;
  DC := GetDC(Edit.Handle);
  try
    Old := SelectObject(DC, TW11AreaEdit(Edit).Font.Handle);
    if GetTextMetrics(DC, TM) then
      FLineHeight := TM.tmHeight;
    SelectObject(DC, Old);
  finally
    ReleaseDC(Edit.Handle, DC);
  end;
end;

procedure TW11TextArea.UpdateEdit;
var
  R, F: TRect;
  BW: Integer;
begin
  inherited UpdateEdit;
  if (Edit = nil) or (csDestroying in ComponentState) or not HandleAllocated then Exit;
  R := TextRect;
  Edit.SetBounds(R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top);
  MeasureLine;
  F := FieldRect;
  BW := MulDiv(12, Dpi, 96);
  FBar.SetBounds(F.Right - Scale(2) - BW, F.Top + Scale(3), BW, F.Bottom - F.Top - Scale(6));
  SyncScrollBar;
end;

procedure TW11TextArea.SyncScrollBar;
var
  Count, First, Shown: Integer;
begin
  if (FBar = nil) or (csDesigning in ComponentState) or (csDestroying in ComponentState) or
    not Edit.HandleAllocated then
    Exit;
  Count := SendMessage(Edit.Handle, EM_GETLINECOUNT, 0, 0);
  First := SendMessage(Edit.Handle, EM_GETFIRSTVISIBLELINE, 0, 0);
  if FLineHeight > 0 then Shown := Edit.ClientHeight div FLineHeight else Shown := Count;
  if Shown < 1 then Shown := 1;
  FBar.Visible := Count > Shown;
  if FBar.Visible then
  begin
    FBar.Max := Count;
    FBar.PageSize := Shown;
    FBar.Position := First;
    FBar.BringToFront;
  end;
end;

procedure TW11TextArea.BarChange(Sender: TObject);
begin
  if Edit.HandleAllocated then
    SendMessage(Edit.Handle, EM_LINESCROLL, 0, FBar.Position - SendMessage(Edit.Handle, EM_GETFIRSTVISIBLELINE, 0, 0));
end;

procedure TW11TextArea.EditChanged;
begin
  SyncScrollBar;
  inherited EditChanged;
end;

procedure TW11TextArea.PaintPlaceholder(P: TW11Painter; const R: TRect; const Placeholder: WideString);
begin
  P.Text(Placeholder, R, TextFont(txBody), Palette.TextSecondary, whLeft, wvTop, [wtWrap]);
end;

procedure TW11TextArea.PaintContent(P: TW11Painter);
var
  R: TRect;
begin
  inherited PaintContent(P);
  if Edit.Visible then Exit;
  { the designer: the text (or the placeholder) where the inner edit would show it }
  R := TextRect;
  P.Save;
  try
    P.ClipRect(R);
    if FDesignText <> '' then
      P.Text(W11Wide(FDesignText), R, TextFont(txBody), W11InputColors(Palette^, FieldState, False).Text,
        whLeft, wvTop, [wtWrap])
    else if PlaceholderText <> '' then
      PaintPlaceholder(P, R, W11Wide(PlaceholderText));
  finally
    P.Restore;
  end;
end;

{ ---- TW11HotkeyBox ---- }

function TW11HotkeyBox.InnerEditClass: TW11InnerEditClass;
begin
  Result := TW11KeyEdit;
end;

constructor TW11HotkeyBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  PlaceholderText := DefaultHotkeyPlaceholder;
  Width := 240;
end;

procedure TW11HotkeyBox.SetShortCut(Value: TShortCut);
begin
  if Value = FShortCut then Exit;
  FShortCut := Value;
  UpdateEdit;
  if not (csLoading in ComponentState) then
    DoChange;
end;

function TW11HotkeyBox.ShortCutText: string;
begin
  if FShortCut = 0 then
    Result := ''
  else
    Result := Menus.ShortCutToText(FShortCut);
end;

function TW11HotkeyBox.PlaceholderShown: Boolean;
begin
  { the box draws its caps or its placeholder itself }
  Result := False;
end;

procedure TW11HotkeyBox.UpdateEdit;
var
  F: TRect;
begin
  inherited UpdateEdit;
  if (Edit = nil) or (csDestroying in ComponentState) or not HandleAllocated then Exit;
  { the inner edit only takes the focus and the keys: it shows nothing }
  F := FieldRect;
  Edit.SetBounds(F.Left, F.Top, 0, 0);
end;

procedure TW11HotkeyBox.EditFocusChanged;
begin
  FHeld := [];
  inherited EditFocusChanged;
end;

function TW11HotkeyBox.HeldModifiers: TShiftState;
begin
  Result := [];
  if GetKeyState(VK_CONTROL) < 0 then Include(Result, ssCtrl);
  if GetKeyState(VK_MENU) < 0 then Include(Result, ssAlt);
  if GetKeyState(VK_SHIFT) < 0 then Include(Result, ssShift);
end;

function TW11HotkeyBox.Accepts(Key: Word; Shift: TShiftState): Boolean;
begin
  if Shift * [ssCtrl, ssAlt] <> [] then
    Result := True
  else
    { alone (or with Shift) these keep their meaning in a dialog }
    Result := not (Key in [VK_TAB, VK_ESCAPE, VK_RETURN]);
end;

function TW11HotkeyBox.KeyPressed(Key: Word; Shift: TShiftState): Boolean;
begin
  Result := True;
  Shift := Shift * [ssShift, ssCtrl, ssAlt];
  case Key of
    VK_SHIFT, VK_CONTROL, VK_MENU, VK_LWIN, VK_RWIN:
      begin
        FHeld := Shift;
        Invalidate;
        Exit;
      end;
  end;
  if (Shift = []) and (Key in [VK_BACK, VK_DELETE]) then
  begin
    FHeld := [];
    SetShortCut(0);
    Invalidate;
  end
  else if Accepts(Key, Shift) then
  begin
    FHeld := [];
    SetShortCut(Menus.ShortCut(Key, Shift));
    Invalidate;
  end
  else
  begin
    FHeld := [];
    Invalidate;
    Result := False;
  end;
end;

procedure TW11HotkeyBox.KeyReleased;
begin
  FHeld := HeldModifiers;
  Invalidate;
end;

function TW11HotkeyBox.KeyCaps(Value: TShortCut; Held: TShiftState): TW11KeyCaps;
var
  N: Integer;
  Shift: TShiftState;
  Key: Word;

  procedure Add(const S: WideString; Modifier: Boolean);
  begin
    SetLength(Result, N + 1);
    Result[N].Text := S;
    Result[N].Modifier := Modifier;
    Inc(N);
  end;

begin
  N := 0;
  Result := nil;
  if Held <> [] then
  begin
    Shift := Held;
    Key := 0;
  end
  else
  begin
    if Value = 0 then Exit;
    Menus.ShortCutToKey(Value, Key, Shift);
  end;
  if ssCtrl in Shift then Add('Ctrl', True);
  if ssAlt in Shift then Add('Alt', True);
  if ssShift in Shift then Add('Shift', True);
  if Key <> 0 then
    Add(W11Wide(Menus.ShortCutToText(Menus.ShortCut(Key, []))), False);
end;

function TW11HotkeyBox.KeyCapWidth(P: TW11Painter; const Cap: TW11KeyCap): Integer;
begin
  Result := P.TextSize(Cap.Text, TextFont(txBody)).cx + Scale(16);
  if Result < Scale(32) then Result := Scale(32);
end;

procedure TW11HotkeyBox.PaintKeyCap(P: TW11Painter; const R: TRect; const Cap: TW11KeyCap);
var
  C: TW11FrameColors;
begin
  if Cap.Modifier or not Enabled then
    C := W11ButtonColors(Palette^, bkStandard, FieldState)
  else
    C := W11ButtonColors(Palette^, bkAccent, FieldState);
  W11DrawFrame(P, R, CornerRadius, C);
  P.Text(Cap.Text, R, TextFont(txBody), C.Text, whCenter, wvCenter, []);
end;

procedure TW11HotkeyBox.PaintContent(P: TW11Painter);
var
  F, R: TRect;
  Caps: TW11KeyCaps;
  I, X, W, Right: Integer;
  Held: TShiftState;
begin
  inherited PaintContent(P);
  F := FieldRect;
  Right := F.Right - Scale(8);
  for I := 0 to ButtonCount - 1 do
    if ButtonVisible(I) and (ButtonRect(I).Left < Right) then
      Right := ButtonRect(I).Left;
  if EditFocused then Held := FHeld else Held := [];
  Caps := KeyCaps(FShortCut, Held);
  if Caps = nil then
  begin
    P.Text(W11Wide(PlaceholderText), Rect(F.Left + Scale(11), F.Top, Right, F.Bottom), TextFont(txBody),
      Palette.TextSecondary, whLeft, wvCenter, [wtEllipsis]);
    Exit;
  end;
  P.Save;
  try
    P.ClipRect(Rect(F.Left, F.Top, Right, F.Bottom));
    X := F.Left + Scale(6);
    for I := 0 to High(Caps) do
    begin
      W := KeyCapWidth(P, Caps[I]);
      R := Rect(X, F.Top + Scale(4), X + W, F.Bottom - Scale(4));
      PaintKeyCap(P, R, Caps[I]);
      Inc(X, W + Scale(4));
    end;
  finally
    P.Restore;
  end;
end;

function TW11HotkeyBox.ButtonCount: Integer;
begin
  Result := 1;
end;

function TW11HotkeyBox.ButtonVisible(I: Integer): Boolean;
begin
  Result := FShortCut <> 0;
end;

function TW11HotkeyBox.ButtonIcon(I: Integer): TW11Icon;
begin
  Result := icoCancel;
end;

procedure TW11HotkeyBox.ButtonClick(I: Integer);
begin
  SetShortCut(0);
  Invalidate;
  SetFocus;
end;

end.
