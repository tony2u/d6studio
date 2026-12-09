{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Masked;

{ A text box with an input mask: TW11MaskedTextBox.

  The mask (EditMask) is a string of slots:

    0   a digit, required        9   a digit, optional
    L   a letter, required       l   a letter, optional
    A   a letter or digit, required
    a   a letter or digit, optional
    \x  the character x itself (\0 is a literal 0)
    any other character          shown as it is (a literal: - ( ) . / : and spaces)

  so '(000) 000-0000' is a phone number, '00/00/0000' a date, 'LL00 LLL' a
  postal code. The field shows the literals and PromptChar for every slot not
  filled; typing fills the next slot that takes the character (a literal typed
  where it stands just moves past it), Backspace and Delete empty slots and
  keep the literals, a paste fills slots from the caret. Letters are A - Z and
  a - z.

  Class tree, and what to override:

    TW11CustomEditHost (W11Edits)
    +- TW11MaskedTextBox  Accepts for other slot kinds' characters, Slots
                          to read the parsed mask; the inner edit
                          (TW11MaskEdit, its InnerEditClass) routes paste and
                          cut here (PasteText, CutSelection). }

interface

uses Windows, Messages, Classes, Graphics, Controls, W11Paint, W11Theme, W11Visuals, W11Controls, W11Edits;

type
  TW11MaskSlotKind = (mkLiteral, mkDigit, mkLetter, mkAlphaNumeric);

  TW11MaskSlot = record
    Kind: TW11MaskSlotKind;
    Required: Boolean;
    Literal: Char;   { a literal's character }
    Value: Char;     { an editable slot's character, #0 while empty }
  end;
  TW11MaskSlots = array of TW11MaskSlot;

  TW11MaskedTextBox = class(TW11CustomEditHost)
  private
    FEditMask: string;
    FPromptChar: Char;
    FSlots: TW11MaskSlots;
    FSetting: Boolean;
    procedure SetEditMask(const Value: string);
    procedure SetPromptChar(Value: Char);
    function GetValue: string;
    procedure SetValue(const Value: string);
    function GetTextWithLiterals: string;
    function GetIsComplete: Boolean;
    function NextEditable(From: Integer): Integer;
    function PrevEditable(From: Integer): Integer;
    procedure ClearRange(First, Last: Integer);
    procedure Render(Caret: Integer; Notify: Boolean = True);
    procedure TypeChar(C: Char);
    procedure ReadBack;
  protected
    procedure Loaded; override;
    function InnerEditClass: TW11InnerEditClass; override;
    procedure EditKeyDown(var Key: Word; Shift: TShiftState); override;
    procedure EditKeyPress(var Key: Char); override;
    procedure EditChanged; override;
    procedure EditFocusChanged; override;
    function PlaceholderShown: Boolean; override;
    { True when slot kind Kind takes C. }
    function Accepts(Kind: TW11MaskSlotKind; C: Char): Boolean; virtual;
    { The text shown: the literals, the values, PromptChar for the empty slots. }
    function DisplayText: string;
    { Fills slots from the caret with the characters of S they take (a paste). }
    procedure PasteText(const S: string);
    { Copies the selection to the clipboard and empties its slots. }
    procedure CutSelection;
    { The parsed mask. }
    property Slots: TW11MaskSlots read FSlots;
  public
    constructor Create(AOwner: TComponent); override;
    { The text as shown, the empty slots as spaces: '(555) 123-    '. }
    property TextWithLiterals: string read GetTextWithLiterals;
    { True when every required slot is filled. }
    property IsComplete: Boolean read GetIsComplete;
  published
    property EditMask: string read FEditMask write SetEditMask;
    property Header;
    { Shown in the empty slots. }
    property PromptChar: Char read FPromptChar write SetPromptChar default '_';
    property PlaceholderText;
    property ReadOnly;
    property SystemFont;
    property TabOrder;
    { The characters typed into the slots, without the literals ('5551234567'); without a mask,
      the field's text. Set it to fill the slots in order (or, when it has the mask's length and
      its literals, slot by slot). }
    property Text: string read GetValue write SetValue;
    property OnChange;
  end;

  { The inner edit of a masked text box: a paste or a cut, from the keys or the edit's menu,
    goes to the box. }
  TW11MaskEdit = class(TW11InnerEdit)
  protected
    procedure WndProc(var Msg: TMessage); override;
  public
    constructor Create(AHost: TW11CustomEditHost); override;
  end;

implementation

uses SysUtils, Clipbrd, W11Compat;

type
  TW11MaskedAccess = class(TW11MaskedTextBox);

{ ---- TW11MaskEdit ---- }

constructor TW11MaskEdit.Create(AHost: TW11CustomEditHost);
begin
  inherited Create(AHost);
  { the caret goes to the first empty slot when the field takes the focus }
  AutoSelect := False;
end;

procedure TW11MaskEdit.WndProc(var Msg: TMessage);
var
  Box: TW11MaskedAccess;
begin
  Box := TW11MaskedAccess(Host);
  { the edit's constructor sends messages before it knows its host }
  if (Box <> nil) and (Box.EditMask <> '') then
    case Msg.Msg of
      WM_PASTE:
        begin
          if not ReadOnly then Box.PasteText(Clipboard.AsText);
          Exit;
        end;
      WM_CUT:
        begin
          Box.CutSelection;
          Exit;
        end;
      WM_CLEAR:
        begin
          if not ReadOnly then Box.ClearRange(SelStart, SelStart + SelLength - 1);
          Exit;
        end;
      WM_UNDO, EM_UNDO:
        Exit;
    end;
  inherited WndProc(Msg);
end;

{ ---- TW11MaskedTextBox ---- }

constructor TW11MaskedTextBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FPromptChar := '_';
end;

function TW11MaskedTextBox.InnerEditClass: TW11InnerEditClass;
begin
  Result := TW11MaskEdit;
end;

procedure TW11MaskedTextBox.Loaded;
begin
  inherited Loaded;
  Render(0, False);
end;

function TW11MaskedTextBox.PlaceholderShown: Boolean;
begin
  { with a mask the field always shows its literals and prompts }
  Result := FEditMask = '';
end;

function TW11MaskedTextBox.Accepts(Kind: TW11MaskSlotKind; C: Char): Boolean;
begin
  case Kind of
    mkDigit: Result := CharInSet(C, ['0'..'9']);
    mkLetter: Result := CharInSet(C, ['A'..'Z', 'a'..'z']);
    mkAlphaNumeric: Result := CharInSet(C, ['0'..'9', 'A'..'Z', 'a'..'z']);
  else
    Result := False;
  end;
end;

procedure TW11MaskedTextBox.SetEditMask(const Value: string);
var
  Old: string;
  I, N: Integer;
  C: Char;
begin
  Old := GetValue;
  FEditMask := Value;
  FSlots := nil;
  I := 1;
  while I <= Length(Value) do
  begin
    N := Length(FSlots);
    SetLength(FSlots, N + 1);
    FSlots[N].Value := #0;
    FSlots[N].Required := False;
    C := Value[I];
    case C of
      '0', '9': FSlots[N].Kind := mkDigit;
      'L', 'l': FSlots[N].Kind := mkLetter;
      'A', 'a': FSlots[N].Kind := mkAlphaNumeric;
    else
      FSlots[N].Kind := mkLiteral;
      if (C = '\') and (I < Length(Value)) then
      begin
        Inc(I);
        C := Value[I];
      end;
      FSlots[N].Literal := C;
    end;
    if FSlots[N].Kind <> mkLiteral then
      FSlots[N].Required := CharInSet(C, ['0', 'L', 'A']);
    Inc(I);
  end;
  if csLoading in ComponentState then Exit;
  if FEditMask <> '' then
    SetValue(Old)
  else
  begin
    FSetting := True;
    try
      Edit.Text := Old;
    finally
      FSetting := False;
    end;
  end;
end;

procedure TW11MaskedTextBox.SetPromptChar(Value: Char);
begin
  if Value < ' ' then Value := ' ';
  FPromptChar := Value;
  Render(Edit.SelStart);
end;

function TW11MaskedTextBox.DisplayText: string;
var
  I: Integer;
begin
  SetLength(Result, Length(FSlots));
  for I := 0 to High(FSlots) do
    if FSlots[I].Kind = mkLiteral then
      Result[I + 1] := FSlots[I].Literal
    else if FSlots[I].Value <> #0 then
      Result[I + 1] := FSlots[I].Value
    else
      Result[I + 1] := FPromptChar;
end;

function TW11MaskedTextBox.GetValue: string;
var
  I: Integer;
begin
  if FEditMask = '' then
  begin
    Result := Edit.Text;
    Exit;
  end;
  Result := '';
  for I := 0 to High(FSlots) do
    if (FSlots[I].Kind <> mkLiteral) and (FSlots[I].Value <> #0) then
      Result := Result + FSlots[I].Value;
end;

procedure TW11MaskedTextBox.SetValue(const Value: string);
var
  I, J: Integer;
  Positional: Boolean;
begin
  if FEditMask = '' then
  begin
    Edit.Text := Value;
    Exit;
  end;
  { the mask's length with its literals in place: slot by slot; else the characters in order }
  Positional := Length(Value) = Length(FSlots);
  if Positional then
    for I := 0 to High(FSlots) do
      if (FSlots[I].Kind = mkLiteral) and (Value[I + 1] <> FSlots[I].Literal) then
        Positional := False;
  for I := 0 to High(FSlots) do
    FSlots[I].Value := #0;
  if Positional then
  begin
    for I := 0 to High(FSlots) do
      if (FSlots[I].Kind <> mkLiteral) and Accepts(FSlots[I].Kind, Value[I + 1]) then
        FSlots[I].Value := Value[I + 1];
  end
  else
  begin
    J := NextEditable(0);
    for I := 1 to Length(Value) do
      if (J >= 0) and Accepts(FSlots[J].Kind, Value[I]) then
      begin
        FSlots[J].Value := Value[I];
        J := NextEditable(J + 1);
      end;
  end;
  Render(0);
end;

function TW11MaskedTextBox.GetTextWithLiterals: string;
var
  I: Integer;
begin
  Result := DisplayText;
  for I := 0 to High(FSlots) do
    if (FSlots[I].Kind <> mkLiteral) and (FSlots[I].Value = #0) then
      Result[I + 1] := ' ';
end;

function TW11MaskedTextBox.GetIsComplete: Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to High(FSlots) do
    if FSlots[I].Required and (FSlots[I].Value = #0) then
    begin
      Result := False;
      Exit;
    end;
end;

function TW11MaskedTextBox.NextEditable(From: Integer): Integer;
begin
  Result := From;
  while (Result <= High(FSlots)) and (FSlots[Result].Kind = mkLiteral) do
    Inc(Result);
  if Result > High(FSlots) then Result := -1;
end;

function TW11MaskedTextBox.PrevEditable(From: Integer): Integer;
begin
  Result := From;
  if Result > High(FSlots) then Result := High(FSlots);
  while (Result >= 0) and (FSlots[Result].Kind = mkLiteral) do
    Dec(Result);
end;

procedure TW11MaskedTextBox.Render(Caret: Integer; Notify: Boolean);
begin
  if FEditMask = '' then Exit;
  FSetting := True;
  try
    if Edit.Text <> DisplayText then
      Edit.Text := DisplayText;
    if Caret < 0 then Caret := 0;
    if Caret > Length(FSlots) then Caret := Length(FSlots);
    if Edit.HandleAllocated then
    begin
      Edit.SelStart := Caret;
      Edit.SelLength := 0;
    end;
  finally
    FSetting := False;
  end;
  if Notify and not (csLoading in ComponentState) then
    DoChange;
end;

procedure TW11MaskedTextBox.ClearRange(First, Last: Integer);
var
  I: Integer;
begin
  if First < 0 then First := 0;
  for I := First to Last do
    if (I <= High(FSlots)) and (FSlots[I].Kind <> mkLiteral) then
      FSlots[I].Value := #0;
  Render(First);
end;

procedure TW11MaskedTextBox.TypeChar(C: Char);
var
  P, Q: Integer;
begin
  P := Edit.SelStart;
  if Edit.SelLength > 0 then
  begin
    ClearRange(P, P + Edit.SelLength - 1);
    P := Edit.SelStart;
  end;
  { a literal typed where it stands moves past it }
  if (P <= High(FSlots)) and (FSlots[P].Kind = mkLiteral) and (FSlots[P].Literal = C) then
  begin
    Render(P + 1);
    Exit;
  end;
  { the next slot that takes C; an optional slot that does not is left empty }
  Q := NextEditable(P);
  while (Q >= 0) and not Accepts(FSlots[Q].Kind, C) and not FSlots[Q].Required do
    Q := NextEditable(Q + 1);
  if (Q < 0) or not Accepts(FSlots[Q].Kind, C) then
  begin
    MessageBeep(MB_OK);
    Exit;
  end;
  FSlots[Q].Value := C;
  { the caret after it, past the literals that follow }
  P := NextEditable(Q + 1);
  if P < 0 then P := Length(FSlots);
  Render(P);
end;

procedure TW11MaskedTextBox.PasteText(const S: string);
var
  I: Integer;
begin
  if Edit.SelLength > 0 then
    ClearRange(Edit.SelStart, Edit.SelStart + Edit.SelLength - 1);
  for I := 1 to Length(S) do
    if S[I] >= ' ' then
      TypeChar(S[I]);
end;

procedure TW11MaskedTextBox.CutSelection;
begin
  if Edit.SelLength = 0 then Exit;
  Clipboard.AsText := Edit.SelText;
  if not ReadOnly then
    ClearRange(Edit.SelStart, Edit.SelStart + Edit.SelLength - 1);
end;

procedure TW11MaskedTextBox.EditKeyPress(var Key: Char);
var
  P: Integer;
begin
  inherited EditKeyPress(Key);
  if (FEditMask = '') or (Key = #0) then Exit;
  if ReadOnly then
  begin
    if Key <> ^C then Key := #0;
    Exit;
  end;
  case Key of
    #8:
      if Edit.SelLength > 0 then
        ClearRange(Edit.SelStart, Edit.SelStart + Edit.SelLength - 1)
      else
      begin
        P := PrevEditable(Edit.SelStart - 1);
        if P >= 0 then ClearRange(P, P);
      end;
    ^V: PasteText(Clipboard.AsText);
    ^X: CutSelection;
    ^C: Exit;
    #32..#255: TypeChar(Key);
  else
    Exit;
  end;
  Key := #0;
end;

procedure TW11MaskedTextBox.EditKeyDown(var Key: Word; Shift: TShiftState);
var
  P: Integer;
begin
  inherited EditKeyDown(Key, Shift);
  if (FEditMask = '') or (Key <> VK_DELETE) then Exit;
  if not ReadOnly then
    if ssShift in Shift then
      CutSelection
    else if Edit.SelLength > 0 then
      ClearRange(Edit.SelStart, Edit.SelStart + Edit.SelLength - 1)
    else
    begin
      P := NextEditable(Edit.SelStart);
      if P >= 0 then
      begin
        FSlots[P].Value := #0;
        Render(Edit.SelStart);
      end;
    end;
  Key := 0;
end;

procedure TW11MaskedTextBox.ReadBack;
var
  S: string;
  I: Integer;
begin
  { the edit changed by another way (an IME, a drop): its characters read back into the slots }
  S := Edit.Text;
  for I := 0 to High(FSlots) do
    if FSlots[I].Kind <> mkLiteral then
      if (I < Length(S)) and Accepts(FSlots[I].Kind, S[I + 1]) then
        FSlots[I].Value := S[I + 1]
      else
        FSlots[I].Value := #0;
  Render(Edit.SelStart);
end;

procedure TW11MaskedTextBox.EditChanged;
begin
  if FSetting then Exit;
  if (FEditMask <> '') and (Edit.Text <> DisplayText) then
    ReadBack
  else
    inherited EditChanged;
end;

procedure TW11MaskedTextBox.EditFocusChanged;
var
  P: Integer;
begin
  inherited EditFocusChanged;
  if (FEditMask = '') or not EditFocused or not Edit.HandleAllocated then Exit;
  { the caret at the first empty slot }
  P := 0;
  while (P <= High(FSlots)) and ((FSlots[P].Kind = mkLiteral) or (FSlots[P].Value <> #0)) do
    Inc(P);
  Edit.SelStart := P;
  Edit.SelLength := 0;
end;

end.
