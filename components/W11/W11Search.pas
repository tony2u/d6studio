{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Search;

{ TW11SearchBox: the search field of a Windows 11 program - in its title bar,
  over a list. An auto-suggest box (TW11CustomAutoSuggestBox) that

    - takes the focus from anywhere in its form with ShortCut (Ctrl+E by
      default), its text selected; the shortcut shows at the field's right
      while the field is empty and has not the focus (ShowShortCut). The
      key is caught in Application.OnShortCut, before the form's own
      shortcuts: while the form is active it wins over a menu item or an
      action with the same keys;
    - clears its text with Esc (when the suggestions are closed);
    - submits the best suggestion on Enter when none is marked
      (SubmitFirstMatch): the one equal to the text, else the first that
      matches it, else the text alone (index -1). }

interface

uses Windows, Messages, Classes, Controls, Forms, AppEvnts, W11Paint, W11Theme, W11Controls, W11Edits;

type
  TW11SearchBox = class(TW11CustomAutoSuggestBox)
  private
    FShortCut: TShortCut;
    FShowShortCut: Boolean;
    FSubmitFirstMatch: Boolean;
    FAppEvents: TApplicationEvents;
    procedure SetShortCut(Value: TShortCut);
    procedure SetShowShortCut(Value: Boolean);
    procedure AppShortCut(var Msg: TWMKey; var Handled: Boolean);
  protected
    procedure UpdateEdit; override;
    procedure PaintContent(P: TW11Painter); override;
    procedure EditKeyDown(var Key: Word; Shift: TShiftState); override;
    procedure Submit(SuggestionIndex: Integer); override;
    { The index in Suggestions of the best match of Text: the one equal to it (ignoring case),
      else the first that Matches it; -1 for none. }
    function BestMatch: Integer; virtual;
    { True when the shortcut shows now: ShowShortCut, a ShortCut, the field empty and not
      typed in. }
    function ShortCutShown: Boolean;
    { Where the shortcut shows, at the field's right before the query button. }
    function ShortCutRect: TRect;
  public
    constructor Create(AOwner: TComponent); override;
    { Gives the field the focus and selects its text. }
    procedure Activate;
  published
    property AutoFilter;
    property Header;
    property MaxLength;
    property PlaceholderText;
    property QueryIcon;
    { Gives the field the focus while its form is active (0: none), before the form's own
      shortcuts of the same keys. }
    property ShortCut: TShortCut read FShortCut write SetShortCut default 16453;
    property ShowShortCut: Boolean read FShowShortCut write SetShowShortCut default True;
    property SubmitFirstMatch: Boolean read FSubmitFirstMatch write FSubmitFirstMatch default True;
    property Suggestions;
    property SystemFont;
    property TabOrder;
    property Text;
    property OnChange;
    property OnQuerySubmitted;
    property OnSuggestionChosen;
    property OnTextChanged;
  end;

implementation

uses SysUtils, Menus;

{ ---- TW11SearchBox ---- }

constructor TW11SearchBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 320;
  FShortCut := Menus.ShortCut(Ord('E'), [ssCtrl]);
  FShowShortCut := True;
  FSubmitFirstMatch := True;
  PlaceholderText := 'Search';
  if not (csDesigning in ComponentState) then
  begin
    FAppEvents := TApplicationEvents.Create(Self);
    FAppEvents.OnShortCut := AppShortCut;
  end;
end;

procedure TW11SearchBox.SetShortCut(Value: TShortCut);
begin
  FShortCut := Value;
  UpdateEdit;
end;

procedure TW11SearchBox.SetShowShortCut(Value: Boolean);
begin
  FShowShortCut := Value;
  UpdateEdit;
end;

procedure TW11SearchBox.Activate;
begin
  if not CanFocus then Exit;
  SetFocus;
  SelectAll;
end;

procedure TW11SearchBox.AppShortCut(var Msg: TWMKey; var Handled: Boolean);
var
  Form: TCustomForm;
begin
  if Handled or (FShortCut = 0) or
    (Menus.ShortCut(Msg.CharCode, KeyDataToShiftState(Msg.KeyData)) <> FShortCut) then Exit;
  Form := GetParentForm(Self);
  if (Form <> nil) and (Form = Screen.ActiveCustomForm) and CanFocus then
  begin
    Handled := True;
    Activate;
  end;
end;

function TW11SearchBox.ShortCutShown: Boolean;
begin
  Result := FShowShortCut and (FShortCut <> 0) and (Text = '') and not EditFocused;
end;

function TW11SearchBox.ShortCutRect: TRect;
var
  F: TRect;
  Right, W: Integer;
begin
  F := FieldRect;
  Right := F.Right - Scale(8);
  if ButtonVisible(1) then
    Right := ButtonRect(1).Left - Scale(2);
  W := W11TextExtent(W11Wide(ShortCutToText(FShortCut)), TextFont(txCaption)).cx + Scale(12);
  Result := Rect(Right - W, F.Top + Scale(7), Right, F.Bottom - Scale(7));
end;

procedure TW11SearchBox.UpdateEdit;
var
  R: TRect;
begin
  inherited UpdateEdit;
  { the edit leaves room for the shortcut }
  if (Edit <> nil) and HandleAllocated and not (csDestroying in ComponentState) and ShortCutShown then
  begin
    R := ShortCutRect;
    if Edit.Left + Edit.Width > R.Left - Scale(4) then
      Edit.Width := R.Left - Scale(4) - Edit.Left;
  end;
end;

procedure TW11SearchBox.PaintContent(P: TW11Painter);
var
  R: TRect;
begin
  inherited PaintContent(P);
  if not ShortCutShown then Exit;
  { the shortcut as a key cap }
  R := ShortCutRect;
  P.FillRoundRect(R, Scale(4), Palette.SubtleFillSecondary);
  P.Text(W11Wide(ShortCutToText(FShortCut)), R, TextFont(txCaption), Palette.TextSecondary, whCenter, wvCenter, []);
end;

procedure TW11SearchBox.EditKeyDown(var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_ESCAPE) and not ListOpen and (Text <> '') then
  begin
    Text := '';
    Key := 0;
  end
  else
    inherited EditKeyDown(Key, Shift);
end;

function TW11SearchBox.BestMatch: Integer;
var
  I: Integer;
begin
  Result := -1;
  if Text = '' then Exit;
  for I := 0 to Suggestions.Count - 1 do
    if AnsiCompareText(Suggestions[I], Text) = 0 then
    begin
      Result := I;
      Exit;
    end;
  for I := 0 to Suggestions.Count - 1 do
    if Matches(Suggestions[I], Text) then
    begin
      Result := I;
      Exit;
    end;
end;

procedure TW11SearchBox.Submit(SuggestionIndex: Integer);
begin
  if (SuggestionIndex < 0) and FSubmitFirstMatch then
  begin
    SuggestionIndex := BestMatch;
    if SuggestionIndex >= 0 then
      SetTextQuietly(Suggestions[SuggestionIndex]);
  end;
  inherited Submit(SuggestionIndex);
end;

end.
