{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11FontPicker;

{ A font picker: TW11FontPicker, and W11InstalledFonts.

  Class tree, and what to override:

    TW11CustomDropDownField (W11Lists)
    +- TW11FontPicker      a field that drops the installed fonts, each name
                           drawn in its own face; typing while the field has
                           the focus filters them (the typed text shows in the
                           field), the arrows move, Enter takes one, Esc
                           closes. The value shows in its own face too.
                           Matches for another filter, FontSampleSpec for
                           another sample size, FillFonts for another list
                           (the printer's fonts, a short list of one's own).
    TW11PopupList (W11Lists)
    +- TW11FontList        the drop-down list: a row's text drawn in the font
                           it names (ItemFont).

  The field is a drop-down field rather than a text field with suggestions:
  its list must be a list of its own kind (the names in their faces), which
  the drop-down field makes in CreateFlyout, and the filter is the typed text,
  kept by the field. }

interface

uses Windows, Messages, Classes, Graphics, Controls, W11Paint, W11Theme, W11Visuals, W11Controls, W11Lists;

type
  { The list of a font picker: each row's text in the font it names. }
  TW11FontList = class(TW11PopupList)
  protected
    { The font row Index is drawn in: its name, at the body text's size. }
    function ItemFont(Index: Integer): TW11FontSpec; override;
  end;

  TW11FontPicker = class(TW11CustomDropDownField)
  private
    FFontName: string;
    FFilter: string;
    FTyping: Boolean;
    FShown: TStringList;
    FDropDownCount: Integer;
    FOnChange: TNotifyEvent;
    procedure SetFontName(const Value: string);
    procedure ListSelect(Sender: TObject; Index: Integer);
    procedure ApplyFilter;
  protected
    function CreateFlyout: TW11PopupWindow; override;
    procedure PrepareFlyout(AFlyout: TW11PopupWindow); override;
    function FlyoutSize: TSize; override;
    procedure PaintFieldContent(P: TW11Painter; const R: TRect); override;
    procedure FlyoutKeyDown(var Key: Word; Shift: TShiftState); override;
    procedure FlyoutWheel(WheelDelta: Integer; MousePos: TPoint); override;
    procedure FieldKeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    { The fonts the list offers, in order: W11InstalledFonts by default. }
    procedure FillFonts(List: TStrings); virtual;
    { True when FontName passes the typed Filter: it contains it, ignoring case. }
    function Matches(const FontName, Filter: string): Boolean; virtual;
    { The font the field shows FontName in. }
    function FontSampleSpec(const FontName: string): TW11FontSpec; virtual;
    { FontName changed: OnChange. }
    procedure Change; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { What has been typed to filter the list ('' while not filtering). }
    property Filter: string read FFilter;
  published
    property DropDownCount: Integer read FDropDownCount write FDropDownCount default 12;
    property FontName: string read FFontName write SetFontName;
    property Header;
    property PlaceholderText;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnKeyDown;
  end;

{ The font families of the screen, sorted, without the vertical (@) ones; read once. }
function W11InstalledFonts: TStrings;

{ True when the font FontName has glyphs for its own name (False for a symbol font: Segoe Fluent
  Icons, Wingdings), so a list may show the name in its face; measured once per name. }
function W11FontDrawsName(const FontName: string): Boolean;

implementation

uses SysUtils, Utf8Mode;

var
  InstalledFonts: TStringList;
  NameChecks: TStringList;   { a name's object: 1 draws its name, 2 does not }

const
  GGI_MARK_NONEXISTING_GLYPHS = 1;

function GetGlyphIndicesW(DC: HDC; Str: PWideChar; Count: Integer; Indices: PWord; Flags: DWORD): DWORD;
  stdcall; external gdi32 name 'GetGlyphIndicesW';

function W11FontDrawsName(const FontName: string): Boolean;
var
  I: Integer;
  W: WideString;
  LF: TLogFontW;
  F, Old: HFONT;
  DC: HDC;
  Glyphs: array of Word;
  J: Integer;
begin
  if NameChecks = nil then
  begin
    NameChecks := TStringList.Create;
    NameChecks.Sorted := True;
  end;
  I := NameChecks.IndexOf(FontName);
  if I >= 0 then
  begin
    Result := Integer(NameChecks.Objects[I]) = 1;
    Exit;
  end;
  Result := True;
  W := CodePageToWide(FontName, CP_ACP);
  if W <> '' then
  begin
    FillChar(LF, SizeOf(LF), 0);
    LF.lfHeight := -16;
    LF.lfCharSet := DEFAULT_CHARSET;
    Move(PWideChar(W)^, LF.lfFaceName, Length(W) * 2 * Ord(Length(W) < 32));
    F := CreateFontIndirectW(LF);
    DC := GetDC(0);
    Old := SelectObject(DC, F);
    try
      SetLength(Glyphs, Length(W));
      if GetGlyphIndicesW(DC, PWideChar(W), Length(W), @Glyphs[0], GGI_MARK_NONEXISTING_GLYPHS) <> GDI_ERROR then
        for J := 0 to High(Glyphs) do
          if (W[J + 1] <> ' ') and (Glyphs[J] = $FFFF) then
          begin
            Result := False;
            Break;
          end;
    finally
      SelectObject(DC, Old);
      ReleaseDC(0, DC);
      DeleteObject(F);
    end;
  end;
  NameChecks.AddObject(FontName, TObject(2 - Ord(Result)));
end;

function EnumFamily(const LogFont: TEnumLogFontExW; Metric: Pointer; FontType: Integer;
  Data: LPARAM): Integer; stdcall;
var
  Name: string;
begin
  Result := 1;
  if LogFont.elfLogFont.lfFaceName[0] = '@' then Exit;
  Name := WideToCodePage(PWideChar(@LogFont.elfLogFont.lfFaceName[0]), CP_ACP);
  if (Name <> '') and (TStringList(Data).IndexOf(Name) < 0) then
    TStringList(Data).Add(Name);
end;

function W11InstalledFonts: TStrings;
var
  LF: TLogFontW;
  DC: HDC;
begin
  if InstalledFonts = nil then
  begin
    InstalledFonts := TStringList.Create;
    InstalledFonts.Sorted := True;
    InstalledFonts.Duplicates := dupIgnore;
    FillChar(LF, SizeOf(LF), 0);
    LF.lfCharSet := DEFAULT_CHARSET;
    DC := GetDC(0);
    try
      EnumFontFamiliesExW(DC, LF, @EnumFamily, LPARAM(InstalledFonts), 0);
    finally
      ReleaseDC(0, DC);
    end;
  end;
  Result := InstalledFonts;
end;

{ ---- TW11FontList ---- }

function TW11FontList.ItemFont(Index: Integer): TW11FontSpec;
var
  Name: string;
begin
  Name := WideToCodePage(Items[Index].Text, CP_ACP);
  { a symbol font's name in the body font, as Windows' font lists show it }
  if W11FontDrawsName(Name) then
    Result := W11FontSpec(Name, TextFont(txBody).Height + 1, FW_NORMAL)
  else
    Result := TextFont(txBody);
end;

{ ---- TW11FontPicker ---- }

constructor TW11FontPicker.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FShown := TStringList.Create;
  FDropDownCount := 12;
  Width := 260;
end;

destructor TW11FontPicker.Destroy;
begin
  FShown.Free;
  inherited Destroy;
end;

procedure TW11FontPicker.SetFontName(const Value: string);
begin
  if Value = FFontName then Exit;
  FFontName := Value;
  Invalidate;
  if not (csLoading in ComponentState) then
    Change;
end;

procedure TW11FontPicker.Change;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TW11FontPicker.FillFonts(List: TStrings);
begin
  List.Assign(W11InstalledFonts);
end;

function TW11FontPicker.Matches(const FontName, Filter: string): Boolean;
begin
  Result := (Filter = '') or (Pos(AnsiUpperCase(Filter), AnsiUpperCase(FontName)) > 0);
end;

function TW11FontPicker.FontSampleSpec(const FontName: string): TW11FontSpec;
begin
  if W11FontDrawsName(FontName) then
    Result := W11FontSpec(FontName, TextFont(txBody).Height, FW_NORMAL)
  else
    Result := TextFont(txBody);
end;

function TW11FontPicker.CreateFlyout: TW11PopupWindow;
var
  List: TW11FontList;
begin
  List := TW11FontList.Create(Self);
  List.OnSelect := ListSelect;
  Result := List;
end;

procedure TW11FontPicker.PrepareFlyout(AFlyout: TW11PopupWindow);
var
  List: TW11FontList;
  All: TStringList;
  I: Integer;
begin
  { a click opens the whole list; typing opens it filtered }
  if not FTyping then FFilter := '';
  List := TW11FontList(AFlyout);
  List.MaxVisible := FDropDownCount;
  List.Clear;
  FShown.Clear;
  All := TStringList.Create;
  try
    FillFonts(All);
    for I := 0 to All.Count - 1 do
      if Matches(All[I], FFilter) then
      begin
        FShown.Add(All[I]);
        List.AddItem(W11Wide(All[I]));
      end;
  finally
    All.Free;
  end;
  if FShown.Count = 0 then
    List.AddItem(W11Wide(FFilter), icoNone, 0, False);
  I := FShown.IndexOf(FFontName);
  if (I < 0) and (FFilter <> '') and (FShown.Count > 0) then I := 0;
  List.Select(I);
end;

function TW11FontPicker.FlyoutSize: TSize;
var
  F: TRect;
begin
  F := FieldRect;
  Result.cx := TW11FontList(Flyout).ContentWidth + Scale(16);
  if Result.cx < F.Right - F.Left then Result.cx := F.Right - F.Left;
  Result.cy := TW11FontList(Flyout).ContentHeight;
end;

procedure TW11FontPicker.ApplyFilter;
begin
  FTyping := True;
  try
    if DroppedDown then
    begin
      { the list refilled in place, its height following }
      PrepareFlyout(Flyout);
      Flyout.Height := TW11FontList(Flyout).ContentHeight;
      Flyout.Invalidate;
    end
    else
      DropDown;
  finally
    FTyping := False;
  end;
  Invalidate;
end;

procedure TW11FontPicker.ListSelect(Sender: TObject; Index: Integer);
begin
  FFilter := '';
  if (Index >= 0) and (Index < FShown.Count) then
    FontName := FShown[Index];
  Invalidate;
end;

procedure TW11FontPicker.KeyPress(var Key: Char);
begin
  inherited KeyPress(Key);
  if Key = #8 then
  begin
    if FFilter <> '' then
    begin
      SetLength(FFilter, Length(FFilter) - 1);
      ApplyFilter;
    end;
    Key := #0;
  end
  else if (Key >= ' ') and not ((Key = ' ') and (FFilter = '')) then
  begin
    { a space alone opens the list (KeyDown); inside a filter it is part of a name }
    FFilter := FFilter + Key;
    ApplyFilter;
    Key := #0;
  end;
end;

procedure TW11FontPicker.FlyoutKeyDown(var Key: Word; Shift: TShiftState);
var
  List: TW11FontList;
begin
  List := TW11FontList(Flyout);
  case Key of
    VK_UP: List.MoveHot(-1);
    VK_DOWN: List.MoveHot(1);
    VK_PRIOR: List.MoveHot(-FDropDownCount);
    VK_NEXT: List.MoveHot(FDropDownCount);
    VK_RETURN: List.ChooseHot;
    VK_ESCAPE, VK_F4:
      begin
        FFilter := '';
        CloseUp;
        Invalidate;
      end;
  else
    Exit;
  end;
  Key := 0;
end;

procedure TW11FontPicker.FlyoutWheel(WheelDelta: Integer; MousePos: TPoint);
begin
  if WheelDelta > 0 then TW11FontList(Flyout).Scroll(-3) else TW11FontList(Flyout).Scroll(3);
end;

procedure TW11FontPicker.FieldKeyDown(var Key: Word; Shift: TShiftState);
var
  I: Integer;
  All: TStringList;
begin
  { the arrows step through the fonts with the list closed, as the combo box does }
  if not (Key in [VK_UP, VK_DOWN]) then Exit;
  All := TStringList.Create;
  try
    FillFonts(All);
    I := All.IndexOf(FFontName);
    if Key = VK_UP then Dec(I) else Inc(I);
    if (I >= 0) and (I < All.Count) then
      FontName := All[I];
  finally
    All.Free;
  end;
  Key := 0;
end;

procedure TW11FontPicker.PaintFieldContent(P: TW11Painter; const R: TRect);
begin
  if (FFilter <> '') and DroppedDown then
    { what is typed, with a caret after it }
    P.Text(W11Wide(FFilter + '|'), R, TextFont(txBody), W11TextColor(Palette^, BodyState), whLeft, wvCenter,
      [wtEllipsis])
  else if FFontName = '' then
    PaintFieldText(P, R, '')
  else
    P.Text(W11Wide(FFontName), R, FontSampleSpec(FFontName), W11TextColor(Palette^, BodyState), whLeft,
      wvCenter, [wtEllipsis]);
end;

initialization

finalization
  FreeAndNil(InstalledFonts);
  FreeAndNil(NameChecks);
end.
