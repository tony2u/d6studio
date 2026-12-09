{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11PropertyGrid;

{ A property grid in the style of Windows' Settings: TW11PropertyGrid.

  Class tree, and what to override:

    TW11GridProperty(ies)   a property: Category, Name, Kind (text, number,
                            boolean, choice, colour, date), Value as a string
                            (numbers with '.', dates as yyyy-mm-dd, colours as
                            #RRGGBB or a VCL name), Choices, ReadOnly, Hint
                            (the description), Minimum / Maximum / Decimals.
    TW11PropertyGrid        a card holding the rows and, at its foot, the
    |                       description of the selected property. Values may
                            live elsewhere: OnGetValue reads them, OnSetValue
                            takes (or refuses) a new one, OnChange follows.
                            ValueText, PaintCategory, PaintProperty,
                            PaintValue, PaintDescription for another look;
                            CreateEditor / EditorValue for editors of one's
                            own.
    TW11PropertyList        the rows (a TW11CustomRowList): category headers
                            that collapse, the properties under them, the
                            editor in place over the selected row's value -
                            a real Windows 11 control (text box, number box,
                            combo box, colour button, date picker) made while
                            the value is edited and freed afterwards, never
                            written to the form file. A boolean is toggled in
                            place. Made by the grid; reach it through List.

  Keys: arrows, Home, End, Page Up / Down move; Left / Right close and open a
  category; Enter or F2 edit the value (Enter or Space toggle a boolean, a
  category); in the editor Enter keeps the value, Esc puts the old one back,
  leaving the editor keeps it. }

interface

uses Windows, Messages, Classes, Graphics, Controls, Forms, W11Paint, W11Theme, W11Visuals, W11Controls,
  W11Containers, W11Collections;

type
  TW11PropertyKind = (pkText, pkNumber, pkBoolean, pkChoice, pkColor, pkDate);

  TW11GridProperty = class(TCollectionItem)
  private
    FCategory: string;
    FName: string;
    FKind: TW11PropertyKind;
    FValue: string;
    FChoices: TStrings;
    FReadOnly: Boolean;
    FHint: string;
    FMinimum, FMaximum: Double;
    FDecimals: Integer;
    FTag: Integer;
    procedure SetCategory(const Value: string);
    procedure SetName(const Value: string);
    procedure SetKind(Value: TW11PropertyKind);
    procedure SetValue(const Value: string);
    procedure SetChoices(Value: TStrings);
    procedure SetReadOnly(Value: Boolean);
    procedure ChoicesChanged(Sender: TObject);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(Collection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
  published
    { The group the property is listed under; empty: before the groups, without a header. }
    property Category: string read FCategory write SetCategory;
    property Name: string read FName write SetName;
    property Kind: TW11PropertyKind read FKind write SetKind default pkText;
    { The value as text: numbers with '.', booleans True / False, dates yyyy-mm-dd, colours #RRGGBB
      or a VCL name (clNavy); a choice is one of Choices. }
    property Value: string read FValue write SetValue;
    { The entries of a choice. }
    property Choices: TStrings read FChoices write SetChoices;
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;
    { The description shown at the grid's foot while the property is selected. }
    property Hint: string read FHint write FHint;
    { A number's bounds (equal: none) and decimals. }
    property Minimum: Double read FMinimum write FMinimum;
    property Maximum: Double read FMaximum write FMaximum;
    property Decimals: Integer read FDecimals write FDecimals default 0;
    property Tag: Integer read FTag write FTag default 0;
  end;

  TW11GridProperties = class(TOwnedCollection)
  private
    function GetItem(Index: Integer): TW11GridProperty;
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    function Add: TW11GridProperty;
    { The property called Name (ignoring case), nil when there is none. }
    function Find(const Name: string): TW11GridProperty;
    property Items[Index: Integer]: TW11GridProperty read GetItem; default;
  end;

  TW11PropertyGrid = class;

  TW11PropertyRowKind = (prCategory, prProperty);

  TW11PropertyRow = record
    Kind: TW11PropertyRowKind;
    Category: string;
    Prop: TW11GridProperty;
  end;

  TW11PropertyList = class(TW11CustomRowList)
  private
    FGrid: TW11PropertyGrid;
    FRows: array of TW11PropertyRow;
    FCollapsed: TStringList;
    FEditor: TW11Control;
    FEditProp: TW11GridProperty;
    FEditOriginal: string;
    FLastFocus: Integer;
    procedure EditorChanged(Sender: TObject);
    procedure PostEnd(Commit: Boolean);
    procedure CMChildKey(var Msg: TMessage); message CM_CHILDKEY;
    procedure CMFocusChanged(var Msg: TCMFocusChanged); message CM_FOCUSCHANGED;
    procedure WMEndEdit(var Msg: TMessage); message WM_APP + $0711;
  protected
    function RowCount: Integer; override;
    function RowSelected(Row: Integer): Boolean; override;
    function RowSubPartAt(Row, X, Y: Integer): Integer; override;
    procedure PaintRow(P: TW11Painter; Row: Integer; const R: TRect); override;
    procedure RowClick(Row, Sub: Integer); override;
    procedure RowDblClick(Row: Integer); override;
    procedure RowActivate(Row: Integer); override;
    procedure FocusRow(Row: Integer; Shift: TShiftState); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { Builds the rows from the grid's properties (categories in the order they first appear),
      the focus kept on the same category or property. }
    procedure BuildRows;
    { Puts the editor over the value of its row (after a scroll, a resize). }
    procedure PlaceEditor;
    { The rectangle of a property row's value. }
    function ValueRect(const R: TRect): TRect;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Invalidate; override;
    { The row's category, or its property (nil for a category row). }
    function RowInfo(Row: Integer): TW11PropertyRow;
    { The row of Prop, -1 when it is hidden or absent. }
    function RowOf(Prop: TW11GridProperty): Integer;
    function IsCollapsed(const Category: string): Boolean;
    procedure SetCollapsed(const Category: string; Value: Boolean);
    property Grid: TW11PropertyGrid read FGrid;
    property Editor: TW11Control read FEditor;
  end;

  TW11PropertyEvent = procedure(Sender: TObject; Prop: TW11GridProperty) of object;
  TW11PropertyGetEvent = procedure(Sender: TObject; Prop: TW11GridProperty; var Value: string) of object;
  TW11PropertySetEvent = procedure(Sender: TObject; Prop: TW11GridProperty; const Value: string;
    var Accept: Boolean) of object;

  TW11PropertyGrid = class(TW11Card)
  private
    FProperties: TW11GridProperties;
    FList: TW11PropertyList;
    FNameWidth: Integer;
    FShowDescription: Boolean;
    FDescriptionHeight: Integer;
    FOnChange: TW11PropertyEvent;
    FOnGetValue: TW11PropertyGetEvent;
    FOnSetValue: TW11PropertySetEvent;
    FOnSelectionChanged: TNotifyEvent;
    procedure SetProperties(Value: TW11GridProperties);
    procedure SetNameWidth(Value: Integer);
    procedure SetShowDescription(Value: Boolean);
    procedure SetDescriptionHeight(Value: Integer);
    function GetSelected: TW11GridProperty;
    procedure SetSelected(Value: TW11GridProperty);
    function GetValues(const Name: string): string;
    procedure SetValues(const Name, Value: string);
    function GetEmptyText: string;
    procedure SetEmptyText(const Value: string);
  protected
    procedure Loaded; override;
    function ContentInsets: TRect; override;
    procedure PaintContent(P: TW11Painter); override;

    { ---- for descendants ---- }

    { The properties changed: the rows are built again. }
    procedure PropertiesChanged; virtual;
    { The text a value shows (a number in the user's format, a date in the short date, a colour's
      name). }
    function ValueText(Prop: TW11GridProperty): WideString; virtual;
    { The x of the boundary between names and values in a row R. }
    function NameEdge(const R: TRect): Integer; virtual;
    { A category's header row: its chevron and its name. }
    procedure PaintCategory(P: TW11Painter; const Category: string; const R: TRect; Expanded: Boolean;
      State: TW11State); virtual;
    { A property's row: its name, then PaintValue in the value's rectangle. }
    procedure PaintProperty(P: TW11Painter; Prop: TW11GridProperty; const R: TRect; State: TW11State); virtual;
    procedure PaintValue(P: TW11Painter; Prop: TW11GridProperty; const R: TRect; State: TW11State); virtual;
    { The description of the selected property in R (the foot of the grid). }
    procedure PaintDescription(P: TW11Painter; const R: TRect); virtual;
    { Makes and fills the editor of Prop (owned and parented by the list), nil for none (a
      boolean is toggled in place). A drop-down editor that changes as one picks (OnChange,
      OnColorChanged) is given the list's handler, so the value follows at once. }
    function CreateEditor(Prop: TW11GridProperty): TW11Control; virtual;
    { The value an editor holds, as the property's text. }
    function EditorValue(Prop: TW11GridProperty; Editor: TW11Control): string; virtual;
    { A value changed: OnChange. }
    procedure DoChange(Prop: TW11GridProperty); virtual;
    { The selected row changed: the description follows, OnSelectionChanged. }
    procedure SelectionChanged; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure SetFocus; override;
    { The value of Prop: its Value, or what OnGetValue gives. }
    function GetValue(Prop: TW11GridProperty): string;
    { Gives Prop a new value (OnSetValue may refuse it); True when it was taken. }
    function SetValue(Prop: TW11GridProperty; const Value: string): Boolean;
    { Edits the selected property's value; False when it cannot be edited. }
    function BeginEdit: Boolean;
    { Ends the editing, keeping the editor's value (Commit) or putting the old one back. }
    procedure EndEdit(Commit: Boolean);
    function Editing: Boolean;
    procedure ExpandAll;
    procedure CollapseAll;
    property List: TW11PropertyList read FList;
    property Selected: TW11GridProperty read GetSelected write SetSelected;
    { The values by the properties' names. }
    property Values[const Name: string]: string read GetValues write SetValues;
  published
    { The width of the names' column in pixels at 96 DPI; 0: two fifths of the row. }
    property NameWidth: Integer read FNameWidth write SetNameWidth default 0;
    property DescriptionHeight: Integer read FDescriptionHeight write SetDescriptionHeight default 72;
    property EmptyText: string read GetEmptyText write SetEmptyText;
    property Properties: TW11GridProperties read FProperties write SetProperties;
    property ShowDescription: Boolean read FShowDescription write SetShowDescription default True;
    property SystemFont;
    property TabOrder;
    property OnChange: TW11PropertyEvent read FOnChange write FOnChange;
    property OnGetValue: TW11PropertyGetEvent read FOnGetValue write FOnGetValue;
    property OnSelectionChanged: TNotifyEvent read FOnSelectionChanged write FOnSelectionChanged;
    property OnSetValue: TW11PropertySetEvent read FOnSetValue write FOnSetValue;
  end;

implementation

uses SysUtils, StdCtrls, W11Compat, W11Edits, W11Lists, W11Pickers, W11Color;

const
  WM_W11ENDEDIT = WM_APP + $0711;
  SubValue = 1;

{ '.' as the decimal separator, whatever the user's locale: the numbers kept as text.
  Delphi 6's SysUtils has no TFormatSettings, so the text is converted both ways here. }
function TextToNumber(const S: string): Double;
var
  T: string;
begin
  T := Trim(S);
  if DecimalSeparator <> '.' then T := StringReplace(T, '.', DecimalSeparator, [rfReplaceAll]);
  Result := StrToFloatDef(T, 0);
end;

function NumberToText(V: Double): string;
begin
  Result := FloatToStr(V);
  if DecimalSeparator <> '.' then
    Result := StringReplace(Result, DecimalSeparator, '.', [rfReplaceAll]);
end;

function TextToBool(const S: string): Boolean;
begin
  Result := SameText(Trim(S), 'True') or (Trim(S) = '1');
end;

const
  BoolTexts: array[Boolean] of string = ('False', 'True');

{ yyyy-mm-dd to a date; 0 when it is not one. }
function TextToDate(const S: string): TDateTime;
var
  Y, M, D: Integer;
begin
  Result := 0;
  if Length(Trim(S)) < 10 then Exit;
  Y := StrToIntDef(Copy(Trim(S), 1, 4), 0);
  M := StrToIntDef(Copy(Trim(S), 6, 2), 0);
  D := StrToIntDef(Copy(Trim(S), 9, 2), 0);
  if not TryEncodeDate(Y, M, D, Result) then Result := 0;
end;

function DateToText(D: TDateTime): string;
begin
  if D = 0 then Result := '' else Result := FormatDateTime('yyyy"-"mm"-"dd', D);
end;

function ColorToText(C: TColor): string;
var
  V: Longint;
begin
  V := ColorToRGB(C);
  Result := Format('#%.2X%.2X%.2X', [GetRValue(V), GetGValue(V), GetBValue(V)]);
end;

{ ---- TW11GridProperty ---- }

constructor TW11GridProperty.Create(Collection: TCollection);
begin
  FChoices := TStringList.Create;
  TStringList(FChoices).OnChange := ChoicesChanged;
  inherited Create(Collection);
end;

destructor TW11GridProperty.Destroy;
begin
  TStringList(FChoices).OnChange := nil;
  inherited Destroy;
  FChoices.Free;
end;

procedure TW11GridProperty.Assign(Source: TPersistent);
var
  S: TW11GridProperty;
begin
  if Source is TW11GridProperty then
  begin
    S := TW11GridProperty(Source);
    FCategory := S.FCategory;
    FName := S.FName;
    FKind := S.FKind;
    FValue := S.FValue;
    FChoices.Assign(S.FChoices);
    FReadOnly := S.FReadOnly;
    FHint := S.FHint;
    FMinimum := S.FMinimum;
    FMaximum := S.FMaximum;
    FDecimals := S.FDecimals;
    FTag := S.FTag;
    Changed(True);
  end
  else
    inherited Assign(Source);
end;

function TW11GridProperty.GetDisplayName: string;
begin
  Result := FName;
  if Result = '' then Result := inherited GetDisplayName;
end;

procedure TW11GridProperty.SetCategory(const Value: string);
begin
  FCategory := Value;
  Changed(True);
end;

procedure TW11GridProperty.SetName(const Value: string);
begin
  FName := Value;
  Changed(False);
end;

procedure TW11GridProperty.SetKind(Value: TW11PropertyKind);
begin
  FKind := Value;
  Changed(False);
end;

procedure TW11GridProperty.SetValue(const Value: string);
begin
  FValue := Value;
  Changed(False);
end;

procedure TW11GridProperty.SetChoices(Value: TStrings);
begin
  FChoices.Assign(Value);
end;

procedure TW11GridProperty.SetReadOnly(Value: Boolean);
begin
  FReadOnly := Value;
  Changed(False);
end;

procedure TW11GridProperty.ChoicesChanged(Sender: TObject);
begin
  Changed(False);
end;

{ ---- TW11GridProperties ---- }

function TW11GridProperties.Add: TW11GridProperty;
begin
  Result := TW11GridProperty(inherited Add);
end;

function TW11GridProperties.GetItem(Index: Integer): TW11GridProperty;
begin
  Result := TW11GridProperty(inherited GetItem(Index));
end;

function TW11GridProperties.Find(const Name: string): TW11GridProperty;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if AnsiCompareText(Items[I].Name, Name) = 0 then
    begin
      Result := Items[I];
      Exit;
    end;
  Result := nil;
end;

procedure TW11GridProperties.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TW11PropertyGrid then
  begin
    { a property's own change repaints; anything else (added, removed, moved, its category) builds
      the rows again }
    if Item = nil then
      TW11PropertyGrid(Owner).PropertiesChanged
    else if TW11PropertyGrid(Owner).List <> nil then
      TW11PropertyGrid(Owner).List.InvalidateRows;
  end;
end;

{ ---- TW11PropertyList ---- }

constructor TW11PropertyList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCollapsed := TStringList.Create;
  FCollapsed.Sorted := True;
  FCollapsed.CaseSensitive := False;
  FCollapsed.Duplicates := dupIgnore;
  FLastFocus := -1;
end;

destructor TW11PropertyList.Destroy;
begin
  FEditor := nil;
  FCollapsed.Free;
  inherited Destroy;
end;

function TW11PropertyList.RowCount: Integer;
begin
  Result := Length(FRows);
end;

function TW11PropertyList.RowInfo(Row: Integer): TW11PropertyRow;
begin
  Result := FRows[Row];
end;

function TW11PropertyList.RowOf(Prop: TW11GridProperty): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FRows) do
    if (FRows[I].Kind = prProperty) and (FRows[I].Prop = Prop) then
    begin
      Result := I;
      Exit;
    end;
  Result := -1;
end;

function TW11PropertyList.IsCollapsed(const Category: string): Boolean;
begin
  Result := FCollapsed.IndexOf(Category) >= 0;
end;

procedure TW11PropertyList.SetCollapsed(const Category: string; Value: Boolean);
var
  I: Integer;
begin
  if Value = IsCollapsed(Category) then Exit;
  if Value then
    FCollapsed.Add(Category)
  else
  begin
    I := FCollapsed.IndexOf(Category);
    if I >= 0 then FCollapsed.Delete(I);
  end;
  BuildRows;
end;

procedure TW11PropertyList.BuildRows;
var
  Cats: TStringList;
  Props: TW11GridProperties;
  I, J, N: Integer;
  Keep: TW11PropertyRow;
  HadFocus: Boolean;
begin
  if FGrid = nil then Exit;
  if FEditor <> nil then FGrid.EndEdit(True);
  Keep.Kind := prCategory;
  Keep.Category := '';
  Keep.Prop := nil;
  HadFocus := (FocusedRow >= 0) and (FocusedRow < Length(FRows));
  if HadFocus then Keep := FRows[FocusedRow];
  Props := FGrid.Properties;
  Cats := TStringList.Create;
  try
    { the categories in the order they first appear, the empty one first and without a header }
    for I := 0 to Props.Count - 1 do
      if Cats.IndexOf(Props[I].Category) < 0 then
        if Props[I].Category = '' then Cats.Insert(0, '') else Cats.Add(Props[I].Category);
    N := 0;
    SetLength(FRows, Props.Count + Cats.Count);
    for J := 0 to Cats.Count - 1 do
    begin
      if Cats[J] <> '' then
      begin
        FRows[N].Kind := prCategory;
        FRows[N].Category := Cats[J];
        FRows[N].Prop := nil;
        Inc(N);
        if IsCollapsed(Cats[J]) then Continue;
      end;
      for I := 0 to Props.Count - 1 do
        if Props[I].Category = Cats[J] then
        begin
          FRows[N].Kind := prProperty;
          FRows[N].Category := Cats[J];
          FRows[N].Prop := Props[I];
          Inc(N);
        end;
    end;
    SetLength(FRows, N);
  finally
    Cats.Free;
  end;
  RowsChanged;
  { the focus stays on what it was on: the same property, or its category when it closed }
  if HadFocus then
    for I := 0 to High(FRows) do
      if ((Keep.Kind = prProperty) and (FRows[I].Prop = Keep.Prop)) or
        ((FRows[I].Kind = prCategory) and (FRows[I].Category = Keep.Category)) then
      begin
        inherited FocusRow(I, []);
        if (Keep.Kind = prCategory) or (FRows[I].Prop = Keep.Prop) then Break;
      end;
  FLastFocus := FocusedRow;
end;

function TW11PropertyList.RowSelected(Row: Integer): Boolean;
begin
  Result := Row = FocusedRow;
end;

function TW11PropertyList.ValueRect(const R: TRect): TRect;
begin
  Result := Rect(FGrid.NameEdge(R), R.Top, R.Right - Scale(16), R.Bottom);
end;

function TW11PropertyList.RowSubPartAt(Row, X, Y: Integer): Integer;
begin
  Result := 0;
  if (FRows[Row].Kind = prProperty) and (X >= ValueRect(RowRect(Row)).Left) then
    Result := SubValue;
end;

procedure TW11PropertyList.PaintRow(P: TW11Painter; Row: Integer; const R: TRect);
begin
  if FRows[Row].Kind = prCategory then
    FGrid.PaintCategory(P, FRows[Row].Category, R, not IsCollapsed(FRows[Row].Category), RowState(Row))
  else
    FGrid.PaintProperty(P, FRows[Row].Prop, R, RowState(Row));
end;

procedure TW11PropertyList.FocusRow(Row: Integer; Shift: TShiftState);
begin
  if (FEditor <> nil) and (Row <> FocusedRow) then FGrid.EndEdit(True);
  inherited FocusRow(Row, Shift);
  if FocusedRow <> FLastFocus then
  begin
    FLastFocus := FocusedRow;
    FGrid.SelectionChanged;
  end;
end;

procedure TW11PropertyList.RowClick(Row, Sub: Integer);
var
  Prop: TW11GridProperty;
begin
  if (FEditor <> nil) and (FEditProp <> FRows[Row].Prop) then FGrid.EndEdit(True);
  if FocusedRow <> FLastFocus then
  begin
    FLastFocus := FocusedRow;
    FGrid.SelectionChanged;
  end;
  InvalidateRows;
  if FRows[Row].Kind = prCategory then
  begin
    SetCollapsed(FRows[Row].Category, not IsCollapsed(FRows[Row].Category));
    Exit;
  end;
  Prop := FRows[Row].Prop;
  if (Sub <> SubValue) or Prop.ReadOnly then Exit;
  { a click on the value: a boolean flips, the others are edited }
  if Prop.Kind = pkBoolean then
    FGrid.SetValue(Prop, BoolTexts[not TextToBool(FGrid.GetValue(Prop))])
  else if FEditor = nil then
    FGrid.BeginEdit;
end;

procedure TW11PropertyList.RowDblClick(Row: Integer);
begin
  if (FRows[Row].Kind = prProperty) and (FEditor = nil) and (FRows[Row].Prop.Kind <> pkBoolean) then
    FGrid.BeginEdit;
end;

procedure TW11PropertyList.RowActivate(Row: Integer);
var
  Prop: TW11GridProperty;
begin
  if FRows[Row].Kind = prCategory then
    SetCollapsed(FRows[Row].Category, not IsCollapsed(FRows[Row].Category))
  else
  begin
    Prop := FRows[Row].Prop;
    if Prop.ReadOnly then Exit;
    if Prop.Kind = pkBoolean then
      FGrid.SetValue(Prop, BoolTexts[not TextToBool(FGrid.GetValue(Prop))])
    else
      FGrid.BeginEdit;
  end;
end;

procedure TW11PropertyList.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if (FocusedRow >= 0) and (FocusedRow < Length(FRows)) then
    case Key of
      VK_LEFT, VK_RIGHT:
        if FRows[FocusedRow].Kind = prCategory then
        begin
          SetCollapsed(FRows[FocusedRow].Category, Key = VK_LEFT);
          Key := 0;
        end;
      VK_F2:
        begin
          FGrid.BeginEdit;
          Key := 0;
        end;
    end;
  if Key <> 0 then
    inherited KeyDown(Key, Shift);
end;

procedure TW11PropertyList.Invalidate;
begin
  inherited Invalidate;
  { a scroll repaints: the editor follows its row }
  if FEditor <> nil then PlaceEditor;
end;

procedure TW11PropertyList.PlaceEditor;
var
  Row, H: Integer;
  R, V: TRect;
begin
  Row := RowOf(FEditProp);
  if (FEditor = nil) or (Row < 0) then Exit;
  R := RowRect(Row);
  V := ValueRect(R);
  H := Scale(32);
  V := Rect(V.Left - Scale(11), (R.Top + R.Bottom - H) div 2, V.Right + Scale(4), (R.Top + R.Bottom - H) div 2 + H);
  if (FEditor.Left <> V.Left) or (FEditor.Top <> V.Top) or (FEditor.Width <> V.Right - V.Left) or
    (FEditor.Height <> H) then
    FEditor.SetBounds(V.Left, V.Top, V.Right - V.Left, H);
end;

procedure TW11PropertyList.EditorChanged(Sender: TObject);
begin
  if (FEditor <> nil) and (Sender = FEditor) then
    FGrid.SetValue(FEditProp, FGrid.EditorValue(FEditProp, FEditor));
end;

procedure TW11PropertyList.PostEnd(Commit: Boolean);
begin
  if HandleAllocated then
    PostMessage(Handle, WM_W11ENDEDIT, Ord(Commit), 0);
end;

procedure TW11PropertyList.WMEndEdit(var Msg: TMessage);
begin
  if FEditor <> nil then
    FGrid.EndEdit(Msg.WParam <> 0);
end;

procedure TW11PropertyList.CMChildKey(var Msg: TMessage);
begin
  if FEditor <> nil then
    case Msg.WParam of
      VK_ESCAPE:
        { Esc closes an open drop-down first; then it puts the old value back }
        if not ((FEditor is TW11CustomDropDownField) and TW11CustomDropDownField(FEditor).DroppedDown) then
        begin
          PostEnd(False);
          Msg.Result := 1;
          Exit;
        end;
      VK_RETURN:
        { the editor reads Enter first (a number box takes the typed value); an open drop-down takes it
          for its choice, a closed one ends the edit instead of opening again }
        if not (FEditor is TW11CustomDropDownField) then
          PostEnd(True)
        else if not TW11CustomDropDownField(FEditor).DroppedDown then
        begin
          PostEnd(True);
          Msg.Result := 1;
          Exit;
        end;
    end;
  inherited;
end;

procedure TW11PropertyList.CMFocusChanged(var Msg: TCMFocusChanged);
begin
  inherited;
  { the focus left the editor: the value is kept }
  if (FEditor <> nil) and (Msg.Sender <> nil) and (Msg.Sender <> FEditor) and
    not FEditor.ContainsControl(Msg.Sender) then
    PostEnd(True);
end;

{ ---- TW11PropertyGrid ---- }

constructor TW11PropertyGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle - [csAcceptsControls];
  FProperties := TW11GridProperties.Create(Self, TW11GridProperty);
  FShowDescription := True;
  FDescriptionHeight := 72;
  FList := TW11PropertyList.Create(Self);
  FList.FGrid := Self;
  FList.Align := alClient;
  FList.Parent := Self;
  Width := 420;
  Height := 360;
end;

destructor TW11PropertyGrid.Destroy;
begin
  if FList <> nil then FList.FGrid := nil;
  FProperties.Free;
  FProperties := nil;
  inherited Destroy;
end;

procedure TW11PropertyGrid.Loaded;
begin
  inherited Loaded;
  PropertiesChanged;
end;

procedure TW11PropertyGrid.SetFocus;
begin
  if FList.CanFocus then FList.SetFocus else inherited SetFocus;
end;

procedure TW11PropertyGrid.SetProperties(Value: TW11GridProperties);
begin
  FProperties.Assign(Value);
end;

procedure TW11PropertyGrid.PropertiesChanged;
begin
  if (FList <> nil) and (FProperties <> nil) and not (csLoading in ComponentState) then
    FList.BuildRows;
end;

procedure TW11PropertyGrid.SetNameWidth(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FNameWidth := Value;
  FList.InvalidateRows;
end;

procedure TW11PropertyGrid.SetShowDescription(Value: Boolean);
begin
  FShowDescription := Value;
  Realign;
  Invalidate;
end;

procedure TW11PropertyGrid.SetDescriptionHeight(Value: Integer);
begin
  if Value < 24 then Value := 24;
  FDescriptionHeight := Value;
  Realign;
  Invalidate;
end;

function TW11PropertyGrid.GetEmptyText: string;
begin
  Result := FList.EmptyText;
end;

procedure TW11PropertyGrid.SetEmptyText(const Value: string);
begin
  FList.EmptyText := Value;
end;

function TW11PropertyGrid.ContentInsets: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if FShowDescription then Result.Bottom := Scale(FDescriptionHeight);
end;

function TW11PropertyGrid.GetSelected: TW11GridProperty;
begin
  Result := nil;
  if (FList.FocusedRow >= 0) and (FList.FocusedRow < FList.RowCount) then
    Result := FList.RowInfo(FList.FocusedRow).Prop;
end;

procedure TW11PropertyGrid.SetSelected(Value: TW11GridProperty);
var
  Row: Integer;
begin
  if Value = nil then Exit;
  { a property in a closed category: its category opens }
  if FList.IsCollapsed(Value.Category) then FList.SetCollapsed(Value.Category, False);
  Row := FList.RowOf(Value);
  if Row >= 0 then FList.FocusRow(Row, []);
end;

function TW11PropertyGrid.GetValues(const Name: string): string;
var
  Prop: TW11GridProperty;
begin
  Prop := FProperties.Find(Name);
  if Prop = nil then Result := '' else Result := GetValue(Prop);
end;

procedure TW11PropertyGrid.SetValues(const Name, Value: string);
var
  Prop: TW11GridProperty;
begin
  Prop := FProperties.Find(Name);
  if Prop <> nil then SetValue(Prop, Value);
end;

function TW11PropertyGrid.GetValue(Prop: TW11GridProperty): string;
begin
  Result := Prop.Value;
  if Assigned(FOnGetValue) then FOnGetValue(Self, Prop, Result);
end;

function TW11PropertyGrid.SetValue(Prop: TW11GridProperty; const Value: string): Boolean;
begin
  if Value = GetValue(Prop) then
  begin
    Result := True;
    Exit;
  end;
  Result := True;
  if Assigned(FOnSetValue) then FOnSetValue(Self, Prop, Value, Result);
  if not Result then Exit;
  { the field directly: the collection's notice would build the rows again }
  Prop.FValue := Value;
  FList.InvalidateRows;
  DoChange(Prop);
end;

procedure TW11PropertyGrid.DoChange(Prop: TW11GridProperty);
begin
  if Assigned(FOnChange) then FOnChange(Self, Prop);
end;

procedure TW11PropertyGrid.SelectionChanged;
begin
  Invalidate;
  if Assigned(FOnSelectionChanged) then FOnSelectionChanged(Self);
end;

function TW11PropertyGrid.Editing: Boolean;
begin
  Result := FList.FEditor <> nil;
end;

function TW11PropertyGrid.BeginEdit: Boolean;
var
  Prop: TW11GridProperty;
  Ed: TW11Control;
begin
  Result := False;
  Prop := Selected;
  if (Prop = nil) or Prop.ReadOnly or (Prop.Kind = pkBoolean) or (csDesigning in ComponentState) then Exit;
  if FList.FEditor <> nil then
  begin
    Result := FList.FEditProp = Prop;
    if Result then Exit;
    EndEdit(True);
  end;
  Ed := CreateEditor(Prop);
  if Ed = nil then Exit;
  FList.FEditProp := Prop;
  FList.FEditOriginal := GetValue(Prop);
  FList.FEditor := Ed;
  Ed.Parent := FList;
  FList.PlaceEditor;
  if Ed.CanFocus then Ed.SetFocus;
  { a drop-down shows its choices at once }
  if Ed is TW11CustomDropDownField then TW11CustomDropDownField(Ed).DropDown;
  Result := True;
end;

procedure TW11PropertyGrid.EndEdit(Commit: Boolean);
var
  Ed: TW11Control;
  Prop: TW11GridProperty;
begin
  Ed := FList.FEditor;
  if Ed = nil then Exit;
  Prop := FList.FEditProp;
  FList.FEditor := nil;
  FList.FEditProp := nil;
  if Commit then
  begin
    if not SetValue(Prop, EditorValue(Prop, Ed)) then
      SetValue(Prop, FList.FEditOriginal);
  end
  else
    SetValue(Prop, FList.FEditOriginal);
  { the keyboard goes back to the rows before the editor goes }
  if (Screen.ActiveControl = Ed) or Ed.ContainsControl(Screen.ActiveControl) then
    if FList.CanFocus then FList.SetFocus;
  Ed.Free;
  FList.InvalidateRows;
end;

procedure TW11PropertyGrid.ExpandAll;
begin
  FList.FCollapsed.Clear;
  FList.BuildRows;
end;

procedure TW11PropertyGrid.CollapseAll;
var
  I: Integer;
begin
  for I := 0 to FProperties.Count - 1 do
    if FProperties[I].Category <> '' then FList.FCollapsed.Add(FProperties[I].Category);
  FList.BuildRows;
end;

function TW11PropertyGrid.CreateEditor(Prop: TW11GridProperty): TW11Control;
var
  V: string;
  NB: TW11NumberBox;
  CB: TW11ComboBox;
  CP: TW11ColorPickerButton;
  DP: TW11CalendarDatePicker;
  TB: TW11TextBox;
begin
  V := GetValue(Prop);
  case Prop.Kind of
    pkText:
      begin
        TB := TW11TextBox.Create(FList);
        TB.Text := V;
        Result := TB;
      end;
    pkNumber:
      begin
        NB := TW11NumberBox.Create(FList);
        NB.Decimals := Prop.Decimals;
        if Prop.Maximum > Prop.Minimum then
        begin
          NB.Minimum := Prop.Minimum;
          NB.Maximum := Prop.Maximum;
        end;
        NB.Value := TextToNumber(V);
        Result := NB;
      end;
    pkChoice:
      begin
        CB := TW11ComboBox.Create(FList);
        CB.Items.Assign(Prop.Choices);
        CB.ItemIndex := Prop.Choices.IndexOf(V);
        CB.OnChange := FList.EditorChanged;
        Result := CB;
      end;
    pkColor:
      begin
        CP := TW11ColorPickerButton.Create(FList);
        CP.Color := W11ParseColor(V);
        CP.OnColorChanged := FList.EditorChanged;
        Result := CP;
      end;
    pkDate:
      begin
        DP := TW11CalendarDatePicker.Create(FList);
        DP.Date := TextToDate(V);
        DP.OnChange := FList.EditorChanged;
        Result := DP;
      end;
  else
    Result := nil;
  end;
end;

function TW11PropertyGrid.EditorValue(Prop: TW11GridProperty; Editor: TW11Control): string;
begin
  if Editor is TW11TextBox then
    Result := TW11TextBox(Editor).Text
  else if Editor is TW11NumberBox then
    Result := NumberToText(TW11NumberBox(Editor).Value)
  else if Editor is TW11ComboBox then
    Result := TW11ComboBox(Editor).Text
  else if Editor is TW11ColorPickerButton then
    Result := ColorToText(TW11ColorPickerButton(Editor).Color)
  else if Editor is TW11CalendarDatePicker then
    Result := DateToText(TW11CalendarDatePicker(Editor).Date)
  else
    Result := GetValue(Prop);
end;

function TW11PropertyGrid.ValueText(Prop: TW11GridProperty): WideString;
var
  V: string;
  D: TDateTime;
begin
  V := GetValue(Prop);
  case Prop.Kind of
    pkNumber:
      if Prop.Decimals > 0 then
        Result := W11Wide(FloatToStrF(TextToNumber(V), ffFixed, 15, Prop.Decimals))
      else
        Result := W11Wide(FloatToStr(TextToNumber(V)));
    pkDate:
      begin
        D := TextToDate(V);
        if D = 0 then Result := '' else Result := W11FormatDate(D, DATE_SHORTDATE, '');
      end;
    pkColor:
      if (Length(V) > 2) and SameText(Copy(V, 1, 2), 'cl') then
        Result := W11Wide(Copy(V, 3, MaxInt))
      else
        Result := W11Wide(V);
  else
    Result := W11Wide(V);
  end;
end;

function TW11PropertyGrid.NameEdge(const R: TRect): Integer;
begin
  if FNameWidth > 0 then
    Result := R.Left + Scale(FNameWidth)
  else
    Result := R.Left + (R.Right - R.Left) * 2 div 5;
end;

procedure TW11PropertyGrid.PaintCategory(P: TW11Painter; const Category: string; const R: TRect;
  Expanded: Boolean; State: TW11State);
var
  Chevron: TW11Icon;
begin
  if Expanded then Chevron := icoChevronDown else Chevron := icoChevronRight;
  P.Glyph(Chevron, Rect(R.Left + Scale(6), R.Top, R.Left + Scale(26), R.Bottom), Scale(10), Palette.TextSecondary);
  P.Text(W11Wide(Category), Rect(R.Left + Scale(32), R.Top, R.Right - Scale(16), R.Bottom), TextFont(txBodyStrong),
    W11TextColor(Palette^, State), whLeft, wvCenter, [wtEllipsis]);
end;

procedure TW11PropertyGrid.PaintProperty(P: TW11Painter; Prop: TW11GridProperty; const R: TRect;
  State: TW11State);
var
  X, Edge: Integer;
begin
  { under a category header the names are indented past its chevron }
  if Prop.Category <> '' then X := R.Left + Scale(32) else X := R.Left + Scale(12);
  Edge := NameEdge(R);
  P.Text(W11Wide(Prop.Name), Rect(X, R.Top, Edge - Scale(8), R.Bottom), TextFont(txBody),
    W11TextColor(Palette^, State), whLeft, wvCenter, [wtEllipsis]);
  PaintValue(P, Prop, Rect(Edge, R.Top, R.Right - Scale(16), R.Bottom), State);
end;

procedure TW11PropertyGrid.PaintValue(P: TW11Painter; Prop: TW11GridProperty; const R: TRect; State: TW11State);
var
  Pal: PW11Palette;
  Color: TW11Color;
  T, B, S: TRect;
  CY: Integer;
  Check: TCheckBoxState;
begin
  Pal := Palette;
  if Prop.ReadOnly or (State = wsDisabled) then Color := Pal.TextSecondary else Color := Pal.TextPrimary;
  T := R;
  CY := (R.Top + R.Bottom) div 2;
  case Prop.Kind of
    pkBoolean:
      begin
        if TextToBool(GetValue(Prop)) then Check := cbChecked else Check := cbUnchecked;
        if Prop.ReadOnly then State := wsDisabled;
        B := Rect(R.Left, CY - Scale(10), R.Left + Scale(20), CY + Scale(10));
        W11DrawCheckBox(P, B, Check, State, 1, Pal^, Dpi);
        Exit;
      end;
    pkColor:
      begin
        S := Rect(R.Left, CY - Scale(9), R.Left + Scale(18), CY + Scale(9));
        P.FillRoundRect(S, ScaleF(4), ColorToArgb(W11ParseColor(GetValue(Prop))));
        P.StrokeRoundRect(S, ScaleF(4), 1, Pal.ControlStrongStroke);
        T.Left := S.Right + Scale(10);
      end;
    pkChoice, pkDate:
      if not Prop.ReadOnly then
      begin
        { the drop-down's glyph at the right, as the editor will show it }
        if Prop.Kind = pkChoice then
          P.Glyph(icoChevronDown, Rect(R.Right - Scale(24), R.Top, R.Right, R.Bottom), Scale(12), Pal.TextSecondary)
        else
          P.Glyph(icoCalendar, Rect(R.Right - Scale(24), R.Top, R.Right, R.Bottom), Scale(12), Pal.TextSecondary);
        T.Right := R.Right - Scale(28);
      end;
  end;
  P.Text(ValueText(Prop), T, TextFont(txBody), Color, whLeft, wvCenter, [wtEllipsis]);
end;

procedure TW11PropertyGrid.PaintDescription(P: TW11Painter; const R: TRect);
var
  Prop: TW11GridProperty;
  F: TW11FontSpec;
  Y: Integer;
begin
  P.Line(R.Left + Scale(12), R.Top + 0.5, R.Right - Scale(12), R.Top + 0.5, 1, Palette.Divider);
  Prop := Selected;
  if Prop = nil then Exit;
  F := TextFont(txBodyStrong);
  Y := R.Top + Scale(10);
  P.Text(W11Wide(Prop.Name), Rect(R.Left + Scale(16), Y, R.Right - Scale(16), Y + F.Height + Scale(6)), F,
    Palette.TextPrimary, whLeft, wvTop, [wtEllipsis]);
  Inc(Y, F.Height + Scale(6));
  P.Text(W11Wide(Prop.Hint), Rect(R.Left + Scale(16), Y, R.Right - Scale(16), R.Bottom - Scale(6)),
    TextFont(txBody), Palette.TextSecondary, whLeft, wvTop, [wtWrap, wtEllipsis]);
end;

procedure TW11PropertyGrid.PaintContent(P: TW11Painter);
begin
  inherited PaintContent(P);
  if FShowDescription then
    PaintDescription(P, Rect(0, ClientHeight - Scale(FDescriptionHeight), ClientWidth, ClientHeight));
end;

end.
