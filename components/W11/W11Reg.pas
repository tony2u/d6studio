{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Reg;

{ The design-time part of the Windows 11 components: their four palette pages
  by role (W11 Input, W11 Collections, W11 Status, W11 Layout), the Icon
  property editor (a list of the icons by name, each drawn
  in the list; a hexadecimal code is taken too), the items editor of every
  control with an Items collection (the navigation view, the tab view, the list,
  grid and flip views ...; the main collection of the others - the timeline's, the property grid's, the charts' series ...), and the expander's Expand / Collapse.

  A package of one's own with controls derived from these registers them the
  same way, and gets the editors for its TW11Icon properties and its
  TW11CustomItemsControl descendants with no more code. }

interface

procedure Register;

implementation

uses Windows, SysUtils, Classes, TypInfo, Graphics, Controls, DesignIntf, DesignEditors, VCLEditors, ColnEdit,
  W11Paint, W11Theme, W11Visuals, W11Controls, W11Buttons, W11Text, W11Range, W11Edits, W11Search, W11Sample, W11Lists,
  W11Navigation, W11Containers, W11Window, W11Menus, W11Status, W11Pickers, W11Collections, W11Layout,
  W11Dialogs, W11Charts, W11Color, W11Tokens, W11Flyouts, W11Shell, W11Panels, W11Media, W11DataGrid, W11TextInput,
  W11DateRange, W11Paging, W11StatusBar, W11Split, W11Commands, W11Glyphs, W11Adaptive, W11FontPicker, W11Masked,
  W11Duration, W11TreeList, W11Timeline, W11PropertyGrid, W11Accordion, W11Feedback, W11Metrics, W11Toasts;

type
  { TW11Icon: the icons of W11IconNames by name, drawn in the drop-down list. }
  TW11IconProperty = class(TIntegerProperty, ICustomPropertyListDrawing)
  public
    function GetAttributes: TPropertyAttributes; override;
    function GetValue: string; override;
    procedure SetValue(const Value: string); override;
    procedure GetValues(Proc: TGetStrProc); override;
    procedure ListMeasureWidth(const Value: string; ACanvas: TCanvas; var AWidth: Integer);
    procedure ListMeasureHeight(const Value: string; ACanvas: TCanvas; var AHeight: Integer);
    procedure ListDrawValue(const Value: string; ACanvas: TCanvas; const ARect: TRect;
      ASelected: Boolean);
  end;

  { A component's main collection - its published Items, Properties, Columns, Series, Panels, Tabs,
    Buttons, Tasks or States, the first it has - in the collection editor (a double click); Add Item
    too for TW11Items. }
  TW11ItemsEditor = class(TComponentEditor)
  public
    procedure ExecuteVerb(Index: Integer); override;
    function GetVerb(Index: Integer): string; override;
    function GetVerbCount: Integer; override;
    procedure Edit; override;
  end;

  TW11ExpanderEditor = class(TComponentEditor)
  public
    procedure ExecuteVerb(Index: Integer); override;
    function GetVerb(Index: Integer): string; override;
    function GetVerbCount: Integer; override;
  end;


{ ---- TW11IconProperty ---- }

function TW11IconProperty.GetAttributes: TPropertyAttributes;
begin
  Result := [paValueList, paMultiSelect, paRevertable];
end;

function TW11IconProperty.GetValue: string;
begin
  Result := W11IconName(TW11Icon(GetOrdValue));
end;

procedure TW11IconProperty.SetValue(const Value: string);
var
  Code: Integer;
begin
  Code := W11IconByName(Value);
  if Code < 0 then
    raise EPropertyError.CreateFmt('"%s" is not an icon name nor a hexadecimal code (E710)', [Value]);
  SetOrdValue(Code);
end;

procedure TW11IconProperty.GetValues(Proc: TGetStrProc);
var
  I: Integer;
begin
  for I := Low(W11IconNames) to High(W11IconNames) do
    Proc(W11IconNames[I].Name);
end;

procedure TW11IconProperty.ListMeasureWidth(const Value: string; ACanvas: TCanvas; var AWidth: Integer);
begin
  AWidth := AWidth + ACanvas.TextHeight('M') + 6;
end;

procedure TW11IconProperty.ListMeasureHeight(const Value: string; ACanvas: TCanvas; var AHeight: Integer);
begin
  if AHeight < ACanvas.TextHeight('M') + 6 then
    AHeight := ACanvas.TextHeight('M') + 6;
end;

procedure TW11IconProperty.ListDrawValue(const Value: string; ACanvas: TCanvas; const ARect: TRect;
  ASelected: Boolean);
var
  Code, H: Integer;
  Glyph: WideChar;
  F, Old: HFONT;
  R: TRect;
begin
  ACanvas.FillRect(ARect);
  H := ARect.Bottom - ARect.Top;
  Code := W11IconByName(Value);
  if Code > 0 then
  begin
    { the glyph in the icon font, then the name }
    F := CreateFont(-(H - 4), 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, 0, 0, ANTIALIASED_QUALITY, 0,
      PChar(W11IconFontName));
    Old := SelectObject(ACanvas.Handle, F);
    SetBkMode(ACanvas.Handle, TRANSPARENT);
    Glyph := WideChar(Code);
    R := Rect(ARect.Left + 2, ARect.Top, ARect.Left + H + 2, ARect.Bottom);
    DrawTextW(ACanvas.Handle, @Glyph, 1, R, DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);
    SelectObject(ACanvas.Handle, Old);
    DeleteObject(F);
  end;
  ACanvas.TextOut(ARect.Left + H + 6, ARect.Top + (H - ACanvas.TextHeight(Value)) div 2, Value);
end;

const
  { the names a component's main collection may have, in the order they are looked for }
  CollectionNames: array[0..8] of string = ('Items', 'Properties', 'Columns', 'Series', 'Panels', 'Tabs',
    'Buttons', 'Tasks', 'States');

{ The component's main published collection and its name; nil for none. }
function CollectionOf(Component: TComponent; out Name: string): TCollection;
var
  I: Integer;
  Info: PPropInfo;
  O: TObject;
begin
  Result := nil;
  for I := 0 to High(CollectionNames) do
  begin
    Info := GetPropInfo(Component, CollectionNames[I]);
    if (Info <> nil) and (Info^.PropType^.Kind = tkClass) then
    begin
      O := GetObjectProp(Component, Info);
      if O is TCollection then
      begin
        Name := CollectionNames[I];
        Result := TCollection(O);
        Exit;
      end;
    end;
  end;
end;

{ ---- TW11ItemsEditor ---- }

function TW11ItemsEditor.GetVerbCount: Integer;
var
  Name: string;
begin
  if CollectionOf(Component, Name) is TW11Items then Result := 2 else Result := 1;
end;

function TW11ItemsEditor.GetVerb(Index: Integer): string;
var
  Name: string;
begin
  if Index = 0 then
  begin
    CollectionOf(Component, Name);
    Result := Name + ' Editor...';
  end
  else
    Result := 'Add Item';
end;

procedure TW11ItemsEditor.ExecuteVerb(Index: Integer);
var
  C: TCollection;
  Name: string;
  Item: TW11Item;
begin
  C := CollectionOf(Component, Name);
  if C = nil then Exit;
  if Index = 0 then
    ShowCollectionEditor(Designer, Component, C, Name)
  else if C is TW11Items then
  begin
    Item := TW11Items(C).Add;
    Item.Caption := 'Item' + IntToStr(C.Count);
    Designer.Modified;
  end;
end;

procedure TW11ItemsEditor.Edit;
begin
  ExecuteVerb(0);
end;

{ ---- TW11ExpanderEditor ---- }

function TW11ExpanderEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TW11ExpanderEditor.GetVerb(Index: Integer): string;
begin
  if TW11Expander(Component).Expanded then
    Result := 'Collapse'
  else
    Result := 'Expand';
end;

procedure TW11ExpanderEditor.ExecuteVerb(Index: Integer);
begin
  with TW11Expander(Component) do
    Expanded := not Expanded;
  Designer.Modified;
end;

procedure Register;
begin
  { what the user enters: buttons, checks, ranges, colours, text, dates }
  RegisterComponents('W11 Input', [TW11Button, TW11DropDownButton, TW11SplitButton, TW11ToggleButton,
    TW11CheckBox, TW11RadioButton, TW11RadioButtons, TW11ToggleSwitch, TW11Slider, TW11RangeSelector,
    TW11RatingControl, TW11ColorPicker, TW11ColorPickerButton, TW11TextBlock, TW11TextBox, TW11PasswordBox,
    TW11NumberBox, TW11TextArea, TW11AutoSuggestBox, TW11SearchBox, TW11TokenizingTextBox, TW11ComboBox, TW11EditableComboBox,
    TW11HotkeyBox, TW11CalendarView, TW11CalendarDatePicker, TW11DateRangePicker, TW11TimePicker, TW11DropArea,
    TW11FontPicker, TW11MaskedTextBox, TW11DurationPicker, TW11ColorSwatches, TW11SampleChip]);
  { items shown and chosen, and the ways around a program }
  RegisterComponents('W11 Collections', [TW11ListView, TW11GridView, TW11FlipView, TW11TreeView, TW11DataGrid,
    TW11NavigationView, TW11TabView, TW11BreadcrumbBar, TW11SelectorBar, TW11Segmented, TW11PipsPager,
    TW11CommandBar, TW11MenuBar, TW11PopupMenu, TW11Pager, TW11ChipGroup, TW11TabbedCommandBar, TW11CommandPalette,
    TW11TreeList, TW11PropertyGrid, TW11Timeline]);
  { what the program tells: progress, messages, dialogs, figures }
  RegisterComponents('W11 Status', [TW11ProgressBar, TW11ProgressRing, TW11InfoBar, TW11InfoBadge,
    TW11PersonPicture, TW11Skeleton, TW11Notification, TW11SystemNotification, TW11ContentDialog, TW11TeachingTip, TW11Flyout, TW11Chart,
    TW11Sparkline, TW11RadialGauge, TW11Stepper, TW11StatusBar, TW11BusyOverlay, TW11EmptyState, TW11MetricTile,
    TW11HeatMap]);
  { the window and what holds the controls }
  RegisterComponents('W11 Layout', [TW11Window, TW11TitleBar, TW11Theme, TW11TaskbarProgress, TW11TrayIcon,
    TW11Card, TW11Expander, TW11SettingsCard, TW11SettingsExpander, TW11ScrollViewer, TW11SplitView, TW11Divider,
    TW11StackPanel, TW11WrapPanel, TW11UniformGrid, TW11Grid, TW11HeaderedContent, TW11Viewbox, TW11ShadowPanel,
    TW11Image, TW11DockPanel, TW11Splitter, TW11ListDetailsView, TW11Accordion, TW11JumpList, TW11ThumbnailButtons,
    TW11GlyphImageList, TW11AdaptiveTrigger]);
  RegisterPropertyEditor(TypeInfo(TW11Icon), nil, '', TW11IconProperty);
  RegisterComponentEditor(TW11CustomItemsControl, TW11ItemsEditor);
  RegisterComponentEditor(TW11CustomListView, TW11ItemsEditor);
  RegisterComponentEditor(TW11FlipView, TW11ItemsEditor);
  RegisterComponentEditor(TW11ListDetailsView, TW11ItemsEditor);
  RegisterComponentEditor(TW11CommandPalette, TW11ItemsEditor);
  { the components whose main collection is not TW11Items }
  RegisterComponentEditor(TW11Timeline, TW11ItemsEditor);
  RegisterComponentEditor(TW11PropertyGrid, TW11ItemsEditor);
  RegisterComponentEditor(TW11TreeList, TW11ItemsEditor);
  RegisterComponentEditor(TW11DataGrid, TW11ItemsEditor);
  RegisterComponentEditor(TW11CustomChart, TW11ItemsEditor);
  RegisterComponentEditor(TW11StatusBar, TW11ItemsEditor);
  RegisterComponentEditor(TW11TabbedCommandBar, TW11ItemsEditor);
  RegisterComponentEditor(TW11ThumbnailButtons, TW11ItemsEditor);
  RegisterComponentEditor(TW11JumpList, TW11ItemsEditor);
  RegisterComponentEditor(TW11AdaptiveTrigger, TW11ItemsEditor);
  RegisterComponentEditor(TW11SystemNotification, TW11ItemsEditor);
  RegisterComponentEditor(TW11Expander, TW11ExpanderEditor);
end;
end.
