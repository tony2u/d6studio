{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiCompletion;

{ A list of choices over a memo while a word of it is typed that begins with a trigger character -
  the chat's input box: '/' at the start of the message (the slash commands), '@' after a space or at
  the start of a line (a file). The owner fills the list for the word typed so far (OnFill: the text
  each choice puts in and what the list shows of it); Up and Down move in it, Enter or a click puts the
  choice in place of the word, Esc closes it, and so do the keys that move the caret out of the word (a click in
  the memo looks at the word there again: the owner calls Changed). Tab is no key of the list: a memo that takes no
  tabs never gets it. The list is a list box on the memo's form, over the
  memo's top edge, in the memo's font and the views' flat frame; its rows as wide as the form lets
  them be, its horizontal range its own (KitListRange: D6 Studio would give a list box a scroll bar of
  its rows' widths). }

interface

{$I ..\kit\KitCompiler.inc}

uses
  Windows, Messages, SysUtils, Classes, Controls, StdCtrls, Forms;

type
  { Trigger: '/' or '@'; Word: what follows it up to the caret; Values: what each choice puts in place
    of Word (the trigger stays); Shown: what the list shows of it (as many) - a tab before a second column, which the
    list lines up }
  TAiCompletionFill = procedure(Trigger: Char; const Word: string; Values, Shown: TStrings) of object;

  TAiCompletionList = class
  private
    FMemo: TMemo;
    FList: TListBox;
    FValues: TStringList;
    FTrigger: Char;
    FStart: Integer;          // the trigger's offset in the memo's text (0-based, as SelStart)
    FOnFill: TAiCompletionFill;
    function FindWord(out Trigger: Char; out Start: Integer; out Word: string): Boolean;
    procedure ListMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure Place;
  public
    constructor Create(AMemo: TMemo; AParent: TWinControl);
    destructor Destroy; override;
    { after the memo's text or caret changed: the list shown and filled for the word at the caret, else
      hidden }
    procedure Changed;
    { the memo's OnKeyDown first: True when the list took the key (Key is 0 then) }
    function KeyDown(var Key: Word; Shift: TShiftState): Boolean;
    procedure Hide;
    function Visible: Boolean;
    { the choice put in place of the word, with a space after it }
    procedure Accept;
    property OnFill: TAiCompletionFill read FOnFill write FOnFill;
  end;

{ each row's text after a tab in one column, after the first column's longest text (the list's font is the code
  editor's, whose characters are equally wide) }
procedure AlignColumns(Rows: TStrings);

implementation

uses
  AiUI;

const
  { the rows the list shows at most }
  MaxRows = 8;
  { the spaces between the first column's longest text and the second column }
  ColumnGap = 3;

procedure AlignColumns(Rows: TStrings);
var
  I, P, Most: Integer;
  S: string;
begin
  Most := 0;
  for I := 0 to Rows.Count - 1 do
  begin
    P := Pos(#9, Rows[I]);
    if P - 1 > Most then Most := P - 1;
  end;
  if Most = 0 then Exit;
  Rows.BeginUpdate;
  try
    for I := 0 to Rows.Count - 1 do
    begin
      S := Rows[I];
      P := Pos(#9, S);
      if P > 0 then Rows[I] := Copy(S, 1, P - 1) + StringOfChar(' ', Most - (P - 1) + ColumnGap) + Copy(S, P + 1, MaxInt);
    end;
  finally
    Rows.EndUpdate;
  end;
end;

constructor TAiCompletionList.Create(AMemo: TMemo; AParent: TWinControl);
begin
  inherited Create;
  FMemo := AMemo;
  FValues := TStringList.Create;
  FList := TListBox.Create(AMemo.Owner);
  FList.Visible := False;
  FList.TabStop := False;
  FList.Ctl3D := False;
  FList.Parent := AParent;
  KitFlatFrame(FList);
  KitListRange(FList, 0);
  FList.Font := AMemo.Font;
  FList.OnMouseUp := ListMouseUp;
end;

destructor TAiCompletionList.Destroy;
begin
  FValues.Free;
  inherited;
end;

function TAiCompletionList.Visible: Boolean;
begin
  Result := FList.Visible;
end;

procedure TAiCompletionList.Hide;
begin
  FList.Visible := False;
end;

{ the word that ends at the caret and begins with a trigger: '/' as the text's first character, '@'
  at a line's start or after white space; a word holds no white space }
function TAiCompletionList.FindWord(out Trigger: Char; out Start: Integer; out Word: string): Boolean;
var
  Text: string;
  Caret, P: Integer;
begin
  Result := False;
  Text := FMemo.Text;
  Caret := FMemo.SelStart;
  if (FMemo.SelLength > 0) or (Caret > Length(Text)) then Exit;
  P := Caret;
  while (P > 0) and not (Text[P] in [#0..' ', '@', '/']) do Dec(P);
  if P = 0 then Exit;
  Trigger := Text[P];
  if Trigger = '/' then
  begin
    if Trim(Copy(Text, 1, P - 1)) <> '' then Exit;
  end
  else if Trigger = '@' then
  begin
    if (P > 1) and not (Text[P - 1] in [#0..' ']) then Exit;
  end
  else Exit;
  Start := P - 1;
  Word := Copy(Text, P + 1, Caret - P);
  Result := True;
end;

procedure TAiCompletionList.Changed;
var
  Trigger: Char;
  Start: Integer;
  Word: string;
  Shown: TStringList;
begin
  if not Assigned(FOnFill) or not FMemo.Focused or not FindWord(Trigger, Start, Word) then
  begin
    Hide;
    Exit;
  end;
  FTrigger := Trigger;
  FStart := Start;
  FValues.Clear;
  Shown := TStringList.Create;
  try
    FOnFill(Trigger, Word, FValues, Shown);
    if FValues.Count = 0 then
    begin
      Hide;
      Exit;
    end;
    FList.Items.BeginUpdate;
    try
      FList.Items.Assign(Shown);
    finally
      FList.Items.EndUpdate;
    end;
  finally
    Shown.Free;
  end;
  AlignColumns(FList.Items);
  FList.ItemIndex := 0;
  { the memo's font of now: the editor's font may have changed }
  FList.Font := FMemo.Font;
  Place;
  FList.Visible := True;
  FList.BringToFront;
end;

{ over the top edge of the memo's parent (the input box's panel), as wide as its longest row (at least 240 px, at most to the parent's right edge),
  as high as its rows (the list's own height of a row: D6 Studio pads them) }
procedure TAiCompletionList.Place;
var
  P: TPoint;
  I, W, Rows, H, Most: Integer;
  C: TControlCanvas;
begin
  P := FList.Parent.ScreenToClient(FMemo.ClientToScreen(Point(0, 0)));
  P.Y := FList.Parent.ScreenToClient(FMemo.Parent.ClientToScreen(Point(0, 0))).Y;
  C := TControlCanvas.Create;
  try
    C.Control := FMemo;
    C.Font := FList.Font;
    W := 240;
    for I := 0 to FList.Items.Count - 1 do
      if C.TextWidth(FList.Items[I]) + 24 > W then W := C.TextWidth(FList.Items[I]) + 24;
  finally
    C.Free;
  end;
  Most := FList.Parent.ClientWidth - P.X - 4;
  if W > Most then W := Most;
  Rows := FList.Items.Count;
  if Rows > MaxRows then Rows := MaxRows;
  H := Rows * FList.Perform(LB_GETITEMHEIGHT, 0, 0) + 2;
  FList.SetBounds(P.X, P.Y - H, W, H);
  { no horizontal scroll bar: a row longer than the list is cut }
  KitListRange(FList, 0);
end;

function TAiCompletionList.KeyDown(var Key: Word; Shift: TShiftState): Boolean;
var
  I: Integer;
begin
  Result := False;
  if not Visible or (Shift * [ssCtrl, ssAlt] <> []) then Exit;
  Result := True;
  case Key of
    VK_ESCAPE: Hide;
    VK_RETURN: Accept;
    VK_LEFT, VK_RIGHT, VK_HOME, VK_END:
      begin
        Hide;
        Result := False;
      end;
    VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT:
      begin
        I := FList.ItemIndex;
        case Key of
          VK_UP: Dec(I);
          VK_DOWN: Inc(I);
          VK_PRIOR: Dec(I, MaxRows);
          VK_NEXT: Inc(I, MaxRows);
        end;
        if I < 0 then I := 0;
        if I >= FList.Items.Count then I := FList.Items.Count - 1;
        FList.ItemIndex := I;
      end;
  else
    Result := False;
  end;
  if Result then Key := 0;
end;

{ the whole word goes - what follows the caret up to white space too }
procedure TAiCompletionList.Accept;
var
  Trigger: Char;
  Start, E: Integer;
  Word, Text: string;
begin
  if not Visible or (FList.ItemIndex < 0) then Exit;
  Hide;
  if not FindWord(Trigger, Start, Word) or (Trigger <> FTrigger) or (Start <> FStart) then Exit;
  Text := FMemo.Text;
  E := Start + 1 + Length(Word);
  while (E < Length(Text)) and not (Text[E + 1] in [#0..' ']) do Inc(E);
  FMemo.SelStart := Start + 1;
  FMemo.SelLength := E - Start - 1;
  FMemo.SelText := FValues[FList.ItemIndex] + ' ';
end;

procedure TAiCompletionList.ListMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
begin
  if Button <> mbLeft then Exit;
  I := FList.ItemAtPos(Point(X, Y), True);
  if I < 0 then Exit;
  FList.ItemIndex := I;
  { the memo keeps the caret (the list takes no focus away for long): the word is found there again }
  if FMemo.CanFocus then FMemo.SetFocus;
  Accept;
end;

end.
