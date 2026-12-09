{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Tokens;

{ Tokens: TW11TokenizingTextBox, the Windows Community Toolkit's
  TokenizingTextBox - a text box that turns what is typed into chips (tags,
  recipients).

  Class tree, and what to override in a descendant:

    TW11AutoSuggestBox       (W11Edits) a text box with suggestions; its
    |                        submitted text is where a token comes from.
    +- TW11TokenizingTextBox the tokens as chips (a caption and a remove
                             button) in rows that wrap, the inner edit after
                             the last one; Enter, the TokenDelimiter or a
                             chosen suggestion makes a token of the text; the
                             suggestions leave out the tokens there are. The
                             control grows in height with its rows. Override
                             PaintToken for chips of another look, TokenWidth
                             for their size, AddToken / RemoveToken to check or
                             change what goes in.

  Keys: Backspace or Left at the start of the text selects the last chip; with
  a chip selected, Left and Right move between the chips (Right past the last
  goes back to the text) and Backspace or Delete removes it. }

interface

uses Windows, Messages, Classes, Graphics, Controls, W11Paint, W11Theme, W11Visuals, W11Controls,
  W11Edits;

type
  TW11TokenAddingEvent = procedure(Sender: TObject; var Token: string; var Allow: Boolean) of object;
  TW11TokenEvent = procedure(Sender: TObject; const Token: string) of object;

  TW11TokenizingTextBox = class(TW11AutoSuggestBox)
  private
    FTokens: TStrings;
    FRects: array of TRect;
    FEditRect: TRect;
    FSelected: Integer;
    FMaxTokens: Integer;
    FTokenDelimiter: Char;
    FLayingOut: Boolean;
    FOnTokenAdding: TW11TokenAddingEvent;
    FOnTokenRemoved: TW11TokenEvent;
    procedure SetTokens(Value: TStrings);
    procedure TokensChanged(Sender: TObject);
    procedure SetSelected(Value: Integer);
  protected
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure PaintContent(P: TW11Painter); override;
    function PartAt(X, Y: Integer): Integer; override;
    procedure PartClick(Part: Integer); override;
    function ButtonCount: Integer; override;
    procedure UpdateEdit; override;
    function PlaceholderShown: Boolean; override;
    procedure EditKeyDown(var Key: Word; Shift: TShiftState); override;
    procedure EditKeyPress(var Key: Char); override;
    procedure EditFocusChanged; override;
    function Matches(const Suggestion, Text: string): Boolean; override;
    procedure Submit(SuggestionIndex: Integer); override;

    { ---- for descendants ---- }

    { Lays the chips out in rows inside the field, the edit after them, and
      makes the control as high as its rows. }
    procedure LayoutTokens; virtual;
    { A chip's width for its text. }
    function TokenWidth(Index: Integer): Integer; virtual;
    { The rectangle of chip Index and of its remove button. }
    function TokenRect(Index: Integer): TRect;
    function RemoveRect(Index: Integer): TRect;
    { Draws chip Index in R: State for the chip, RemoveState for its button. }
    procedure PaintToken(P: TW11Painter; Index: Integer; const R: TRect; State, RemoveState: TW11State;
      Selected: Boolean); virtual;
    { The chip the keyboard selected, -1 for none. }
    property Selected: Integer read FSelected write SetSelected;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Adds Token (OnTokenAdding may change or refuse it); False when it was not
      added. }
    function AddToken(const Token: string): Boolean; virtual;
    procedure RemoveToken(Index: Integer); virtual;
  published
    property MaxTokens: Integer read FMaxTokens write FMaxTokens default 0;
    property QueryIcon default icoNone;
    { The character that makes a token of the text typed before it. }
    property TokenDelimiter: Char read FTokenDelimiter write FTokenDelimiter default ',';
    property Tokens: TStrings read FTokens write SetTokens;
    property OnTokenAdding: TW11TokenAddingEvent read FOnTokenAdding write FOnTokenAdding;
    property OnTokenRemoved: TW11TokenEvent read FOnTokenRemoved write FOnTokenRemoved;
  end;

implementation

uses SysUtils;

constructor TW11TokenizingTextBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTokens := TStringList.Create;
  TStringList(FTokens).OnChange := TokensChanged;
  FSelected := -1;
  FTokenDelimiter := ',';
  QueryIcon := icoNone;
  Width := 320;
end;

destructor TW11TokenizingTextBox.Destroy;
begin
  TStringList(FTokens).OnChange := nil;
  FTokens.Free;
  inherited Destroy;
end;

procedure TW11TokenizingTextBox.SetTokens(Value: TStrings);
begin
  FTokens.Assign(Value);
end;

procedure TW11TokenizingTextBox.TokensChanged(Sender: TObject);
begin
  if FSelected >= FTokens.Count then
    FSelected := FTokens.Count - 1;
  UpdateEdit;
end;

procedure TW11TokenizingTextBox.SetSelected(Value: Integer);
begin
  if (Value < -1) or (Value >= FTokens.Count) then Value := -1;
  if Value = FSelected then Exit;
  FSelected := Value;
  Invalidate;
end;

function TW11TokenizingTextBox.ButtonCount: Integer;
begin
  { the chips have their own remove buttons: no clear or query button }
  Result := 0;
end;

function TW11TokenizingTextBox.TokenWidth(Index: Integer): Integer;
begin
  Result := W11TextExtent(W11Wide(FTokens[Index]), TextFont(txBody)).cx + Scale(10 + 28);
end;

function TW11TokenizingTextBox.TokenRect(Index: Integer): TRect;
begin
  if (Index >= 0) and (Index < Length(FRects)) then
    Result := FRects[Index]
  else
    Result := Rect(0, 0, 0, 0);
end;

function TW11TokenizingTextBox.RemoveRect(Index: Integer): TRect;
var
  R: TRect;
begin
  R := TokenRect(Index);
  Result := Rect(R.Right - Scale(26), R.Top + Scale(2), R.Right - Scale(2), R.Bottom - Scale(2));
end;

procedure TW11TokenizingTextBox.LayoutTokens;
var
  F: TRect;
  I, X, Y, W, RowH, ChipH, Pad, Gap, EditMin, Bottom, Need: Integer;
begin
  { without a window nothing can be measured }
  if FLayingOut or not HandleAllocated then Exit;
  FLayingOut := True;
  try
    F := FieldRect;
    Pad := Scale(4);
    Gap := Scale(4);
    ChipH := Scale(24);
    RowH := ChipH + Gap;
    EditMin := Scale(80);
    X := F.Left + Pad + Scale(2);
    Y := F.Top + Pad;
    SetLength(FRects, FTokens.Count);
    for I := 0 to FTokens.Count - 1 do
    begin
      W := TokenWidth(I);
      if W > F.Right - F.Left - 2 * Pad then W := F.Right - F.Left - 2 * Pad;
      if (X + W > F.Right - Pad) and (X > F.Left + Pad + Scale(2)) then
      begin
        X := F.Left + Pad + Scale(2);
        Inc(Y, RowH);
      end;
      FRects[I] := Rect(X, Y, X + W, Y + ChipH);
      Inc(X, W + Gap);
    end;
    { the text after the last chip, or on a row of its own when too little is left }
    if (FTokens.Count > 0) and (F.Right - Pad - X < EditMin) then
    begin
      X := F.Left + Pad + Scale(2);
      Inc(Y, RowH);
    end;
    if FTokens.Count = 0 then
      X := F.Left + Scale(11);
    FEditRect := Rect(X, Y, F.Right - Pad - Scale(4), Y + ChipH);
    { as high as the rows }
    Bottom := Y + ChipH + Pad;
    Need := Height - ClientHeight + Bottom;
    if Need < F.Top + Scale(32) then Need := F.Top + Scale(32);
    if Need <> Height then
      Height := Need;
  finally
    FLayingOut := False;
  end;
end;

procedure TW11TokenizingTextBox.UpdateEdit;
var
  H: Integer;
begin
  inherited UpdateEdit;
  if not HandleAllocated or (Edit = nil) then Exit;
  LayoutTokens;
  H := Edit.Height;
  Edit.SetBounds(FEditRect.Left, (FEditRect.Top + FEditRect.Bottom - H) div 2, FEditRect.Right - FEditRect.Left, H);
end;

function TW11TokenizingTextBox.PlaceholderShown: Boolean;
begin
  { the chips stand for the text: the placeholder only while there is none }
  Result := FTokens.Count = 0;
end;

function TW11TokenizingTextBox.PartAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to FTokens.Count - 1 do
    if PtInRect(TokenRect(I), Point(X, Y)) then
    begin
      if PtInRect(RemoveRect(I), Point(X, Y)) then
        Result := MakePart(I, 1)
      else
        Result := MakePart(I, 0);
      Exit;
    end;
  Result := inherited PartAt(X, Y);
end;

procedure TW11TokenizingTextBox.PartClick(Part: Integer);
begin
  if PartIndex(Part) >= 0 then
  begin
    if PartSub(Part) = 1 then
      RemoveToken(PartIndex(Part))
    else
      Selected := PartIndex(Part);
  end
  else
    inherited PartClick(Part);
end;

procedure TW11TokenizingTextBox.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  { a click on a chip keeps the keyboard in the field }
  if (Button = mbLeft) and (PartIndex(PressedPart) >= 0) and Edit.CanFocus then
    Edit.SetFocus;
end;

function TW11TokenizingTextBox.AddToken(const Token: string): Boolean;
var
  S: string;
  Allow: Boolean;
begin
  Result := False;
  S := Trim(Token);
  if (S = '') or ((FMaxTokens > 0) and (FTokens.Count >= FMaxTokens)) then Exit;
  Allow := True;
  if Assigned(FOnTokenAdding) then
    FOnTokenAdding(Self, S, Allow);
  if not Allow or (S = '') then Exit;
  FTokens.Add(S);
  DoChange;
  Result := True;
end;

procedure TW11TokenizingTextBox.RemoveToken(Index: Integer);
var
  S: string;
begin
  if (Index < 0) or (Index >= FTokens.Count) then Exit;
  S := FTokens[Index];
  FTokens.Delete(Index);
  if Assigned(FOnTokenRemoved) then
    FOnTokenRemoved(Self, S);
  DoChange;
end;

function TW11TokenizingTextBox.Matches(const Suggestion, Text: string): Boolean;
begin
  { what is a token already is not suggested again }
  Result := inherited Matches(Suggestion, Text) and (FTokens.IndexOf(Suggestion) < 0);
end;

procedure TW11TokenizingTextBox.Submit(SuggestionIndex: Integer);
var
  S: string;
begin
  S := Text;
  inherited Submit(SuggestionIndex);
  if AddToken(S) then
    Text := '';
end;

procedure TW11TokenizingTextBox.EditKeyPress(var Key: Char);
begin
  if (FTokenDelimiter <> #0) and (Key = FTokenDelimiter) then
  begin
    Submit(-1);
    Key := #0;
  end
  else
    inherited EditKeyPress(Key);
end;

procedure TW11TokenizingTextBox.EditKeyDown(var Key: Word; Shift: TShiftState);
var
  AtStart: Boolean;
begin
  if FSelected >= 0 then
  begin
    case Key of
      VK_LEFT: if FSelected > 0 then Selected := FSelected - 1;
      VK_RIGHT: Selected := FSelected + 1;
      VK_BACK:
        begin
          RemoveToken(FSelected);
          Selected := FSelected - 1;
        end;
      VK_DELETE: RemoveToken(FSelected);
      VK_ESCAPE, VK_HOME, VK_END: Selected := -1;
    else
      { typing goes on in the text }
      Selected := -1;
      inherited EditKeyDown(Key, Shift);
      Exit;
    end;
    Key := 0;
    Exit;
  end;
  AtStart := (Edit.SelStart = 0) and (Edit.SelLength = 0);
  if AtStart and (Key in [VK_BACK, VK_LEFT]) and (FTokens.Count > 0) then
  begin
    Selected := FTokens.Count - 1;
    Key := 0;
    Exit;
  end;
  inherited EditKeyDown(Key, Shift);
end;

procedure TW11TokenizingTextBox.EditFocusChanged;
begin
  if not EditFocused then
    FSelected := -1;
  inherited EditFocusChanged;
end;

procedure TW11TokenizingTextBox.PaintToken(P: TW11Painter; Index: Integer; const R: TRect;
  State, RemoveState: TW11State; Selected: Boolean);
var
  C: TW11FrameColors;
begin
  C := W11DrawChip(P, R, W11Wide(FTokens[Index]), icoNone, State, Selected, CornerRadius, Palette^,
    TextFont(txBody), Scale(10), R.Right - RemoveRect(Index).Left, Dpi);
  if Selected then
    P.Glyph(icoCancel, RemoveRect(Index), Scale(10), C.Text)
  else
    W11DrawGlyphButton(P, RemoveRect(Index), icoCancel, Scale(10), RemoveState, Palette^, Dpi);
end;

procedure TW11TokenizingTextBox.PaintContent(P: TW11Painter);
var
  I: Integer;
begin
  inherited PaintContent(P);
  if Length(FRects) <> FTokens.Count then
    LayoutTokens;
  for I := 0 to FTokens.Count - 1 do
    PaintToken(P, I, TokenRect(I), PartState(MakePart(I, 0)), PartState(MakePart(I, 1)), I = FSelected);
end;

end.
