{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiUI;

{ The look of the AI harness's windows, after D6 Studio's views: flat frames and tool bars, the
  IDE's fonts, IntelliJ's images, the view's status line - ..\kit\KitUI.inc, shared with the other experts (the
  transcript is AiBlocks'). The harness's own: the chat window painted in colours of its own (AiSetScheme: a dark or a light one,
  ColourScheme) through the kit's schemes (TKitScheme), the colours of its roles, a font chosen as in D6 Studio's
  Options, a bar's buttons faded until pointed at, the diff lists of its dialogs. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ComCtrls, ImgList, CommCtrl,
  Menus, ActnList;

{$DEFINE KIT_INTERFACE}
{$I ..\kit\KitUI.inc}
{$UNDEF KIT_INTERFACE}

type
  { the colours a window of the harness is painted in instead of the IDE's (AiSetScheme): what the kit paints there in
    one of these system colours is painted in the scheme's, and so are the harness's roles' colours }
  TAiScheme = record
    Dark: Boolean;                  // a dark ground: the icons' dark variants (KitDarkTheme)
    Window, WindowText: TColor;     // clWindow, clWindowText
    Face, FaceText: TColor;         // clBtnFace, clBtnText
    GrayText: TColor;               // clGrayText
    Highlight, HighlightText: TColor;
    Shadow, Light: TColor;          // clBtnShadow; cl3DLight and clBtnHighlight
    Accent: TColor;                 // KitAccent, clHotLight
    Error, Ok, Ask: TColor;         // AiErrorColor, AiOkColor, AiAskColor
    Removed, Added: TColor;         // the grounds of a diff's lines (KitDiffColors)
    Card, CardText: TColor;         // a card's ground (the user's messages: TAiBlockView's ksCard) and text, no frame;
                                    // clNone: the view's own, framed
    InlineCode: TColor;             // inline code's text, without a ground of its own; clNone: on its shaded ground
    CodeFontName: string;           // the code font of the window (KitViewCodeFont); '': the code editor's name
    CodeFontSize: Integer;          // ... 0: the code editor's size
  end;
  PAiScheme = ^TAiScheme;

{ Root and the controls in it painted in Scheme, again when it is called again (a control made since included) and
  when RAD Studio's theme changes, which the scheme does not follow: the controls' own colours (Color, Font.Color, a TShape's pen
  and brush) that are system colours mapped through it - the ones they had before the first call kept -, RAD Studio's
  style kept off their ground and text; and while the kit paints a control in it (KitEnterScheme: its window hooks,
  TAiBlockView, TAiNewTextBox, KitSplitGap), KitColor maps the system colours through it. Exclude: controls left in the
  IDE's colours, with what lies in them (a view's tool bar). Popup menus stay the IDE's }
procedure AiSetScheme(Root: TWinControl; const Scheme: TAiScheme; const Exclude: array of TControl);
{ the scheme the kit paints in now when it is one of AiSetScheme's (KitPaintScheme): its colours; nil otherwise }
function AiPaintScheme: PAiScheme;
{ text in the colours of an error, a success, a question to the user (the scheme's, else of the theme) }
function AiErrorColor: TColor;
function AiOkColor: TColor;
function AiAskColor: TColor;
{ a font chosen in two boxes, as in D6 Studio's Options: Name - (Default), then the screen's fonts -, Size - (Default),
  then Sizes; the first entry of each the default ('' / 0: what the caller takes then). AiShowFontChoice shows a name and
  a size (one not listed added in its place), AiFontChoiceName and AiFontChoiceSize read them back }
procedure AiFillFontChoice(Name, Size: TComboBox; const Sizes: array of Integer);
procedure AiShowFontChoice(Name, Size: TComboBox; const FontName: string; FontSize: Integer);
function AiFontChoiceName(Name: TComboBox): string;
function AiFontChoiceSize(Size: TComboBox): Integer;
{ Bar's buttons faded until they are pointed at: their images at Opacity percent (Faded, made from ResName's Cells in the
  bar's scheme), the images they had as the hot ones; after KitBitmapIcons, which gave them those }
procedure AiFadeBarImages(Bar: TToolBar; Faded: TCustomImageList; const ResName: string; const Cells: array of Integer;
  Opacity: Integer);
{ the height of Bar's buttons as the tool bar makes them (its window made): the highest; ButtonHeight without buttons.
  A row sized by it does not cut them where a form laid out for a small UI font (Delphi 6's) made the row lower }
function AiToolButtonsHeight(Bar: TToolBar): Integer;
{ Bar see-through over Under, a sibling it lies on (above it in the Z order): its ground is Under's - the brush Under's
  parent gives it (WM_CTLCOLOREDIT) - with what Under shows there painted on it (WM_PRINTCLIENT), painted again after
  whatever may draw in Under - text typed or composed, scrolled, selected, focus. Under's own drawing leaves the bar
  alone (WS_CLIPSIBLINGS). After KitFlatToolBar }
procedure AiSeeThroughBar(Bar: TToolBar; Under: TWinControl);

{ the harness's own: the diff lists of its dialogs, an owner-drawn list box of lines whose kinds
  (KitDiffSame, KitDiffRemoved, KitDiffAdded) are the items' objects - AiChats.DiffTexts makes
  them. ShowDiffLines puts them in, with the range of the widest; DrawDiffItem is OnDrawItem's }
procedure ShowDiffLines(List: TListBox; Lines: TStrings);
procedure DrawDiffItem(List: TListBox; Index: Integer; const Rect: TRect; State: TOwnerDrawState);
{ a diff list made ready: its rows as high as its font's lines }
procedure PrepareDiffList(List: TListBox);
{ Before and After (IDE strings) compared into the list (AiChats.DiffTexts: Context lines around the
  changes, -1 all), and the lines removed and added }
procedure ShowDiff(List: TListBox; const Before, After: string; Context: Integer; out Removed, Added: Integer);

const
  { the values of the setting Colours (AiHost.ColoursName): the light scheme's, the dark one's }
  ColoursValues: array[Boolean] of string = ('Light', 'Dark');
  { the sizes the conversation's font is offered in (Settings), after (Default) }
  ConversationFontSizes: array[0..10] of Integer = (8, 9, 10, 11, 12, 13, 14, 16, 18, 20, 24);

{ the dark scheme (Dark): a terminal's black ground and grey text, orange for the accent and the selection, its own
  colours of a success, an error, a question and a diff's lines; else the light one, Windows' default light colours
  with the kit's roles made of them; the conversation in the font FontName and FontSize ('' / 0: the code
  editor's name / size) }
function ColourScheme(Dark: Boolean; const FontName: string; FontSize: Integer): TAiScheme;
{ the setting Colours: the light scheme unless it says Dark }
function ColoursDark(const Value: string): Boolean;

implementation

uses
  IniFiles, ExtCtrls, TypInfo, Themes, ToolsAPI, AiText, AiChats;

const
  DiffMarkWidth = 18;          // the column of the marks, before the text
  DiffTabSize = 4;

procedure ShowDiffLines(List: TListBox; Lines: TStrings);
var
  I, W, Widest: Integer;
  S: string;
begin
  List.Items.BeginUpdate;
  try
    List.Items.Clear;
    for I := 0 to Lines.Count - 1 do
    begin
      S := Lines[I];
      if Pos(#9, S) > 0 then S := StringReplace(S, #9, StringOfChar(' ', DiffTabSize), [rfReplaceAll]);
      List.Items.AddObject(S, Lines.Objects[I]);
    end;
  finally
    List.Items.EndUpdate;
  end;
  { the horizontal range: the widest line }
  List.Canvas.Font := List.Font;
  Widest := 0;
  for I := 0 to List.Items.Count - 1 do
  begin
    W := KitTextWidthW(List.Canvas, Utf8ToWide(IdeToUtf8(List.Items[I])));
    if W > Widest then Widest := W;
  end;
  KitListRange(List, DiffMarkWidth + Widest + 8);
end;

procedure PrepareDiffList(List: TListBox);
begin
  List.Canvas.Font := List.Font;
  List.ItemHeight := List.Canvas.TextHeight('Ag') + 3;
end;

procedure ShowDiff(List: TListBox; const Before, After: string; Context: Integer; out Removed, Added: Integer);
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    DiffTexts(Before, After, Context, L, Removed, Added);
    ShowDiffLines(List, L);
  finally
    L.Free;
  end;
end;

procedure DrawDiffItem(List: TListBox; Index: Integer; const Rect: TRect; State: TOwnerDrawState);
begin
  { the lines are not chosen: no selection colour }
  KitDrawDiffLine(List.Canvas, Rect, Integer(List.Items.Objects[Index]), Utf8ToWide(IdeToUtf8(List.Items[Index])),
    DiffMarkWidth);
  { the list box draws a focus rectangle after this (XOR): drawn here first, it cancels out }
  if odFocused in State then DrawFocusRect(List.Canvas.Handle, Rect);
end;

function ColourScheme(Dark: Boolean; const FontName: string; FontSize: Integer): TAiScheme;
const
  DarkAccent = $5777D7;       // an orange, RGB 215, 119, 87
begin
  Result.CodeFontName := FontName;
  Result.CodeFontSize := FontSize;
  Result.Dark := Dark;
  Result.Highlight := DarkAccent;
  Result.HighlightText := $FFFFFF;
  Result.Accent := DarkAccent;
  if Dark then
  begin
    Result.Window := $0C0C0C;       // a terminal's ground and text
    Result.WindowText := $CCCCCC;
    Result.Face := $1F1F1F;
    Result.FaceText := $CCCCCC;
    Result.GrayText := $999999;
    Result.Shadow := $505050;
    Result.Light := $3A3A3A;
    Result.Error := $806BFF;        // RGB 255, 107, 128
    Result.Ok := $65BA4E;           // RGB 78, 186, 101
    Result.Ask := $F9B9B1;          // RGB 177, 185, 249
    Result.Removed := $36297A;      // RGB 122, 41, 54
    Result.Added := $2B5C22;        // RGB 34, 92, 43
    Result.Card := $373737;         // the user's message: its ground and text (RGB 55, 55, 55; white)
    Result.CardText := $FFFFFF;
    Result.InlineCode := $F9B9B1;   // inline code in the suggestions' blue-violet (RGB 177, 185, 249)
  end
  else
  begin
    { Windows' default light colours, as the window showed them in the IDE's colours: the system colours, and the roles
      the kit makes of them - the accent 80 % of the selection over the text, an error 75 % red over the text, a success
      80 % green over the grey text, a diff's lines 12 % red and 14 % green over the window; the user's message framed
      and inline code on its shaded ground (clNone) }
    Result.Highlight := $D77800;    // RGB 0, 120, 215
    Result.Accent := $AC6000;       // RGB 0, 96, 172
    Result.Window := $FFFFFF;
    Result.WindowText := $000000;
    Result.Face := $F0F0F0;
    Result.FaceText := $000000;
    Result.GrayText := $6D6D6D;
    Result.Shadow := $A0A0A0;
    Result.Light := $E3E3E3;
    Result.Error := $0000BF;        // RGB 191, 0, 0
    Result.Ok := $157C15;           // RGB 21, 124, 21
    Result.Ask := $AC6000;          // the accent
    Result.Removed := $E0E0FF;      // RGB 255, 224, 224
    Result.Added := $DBEDDB;        // RGB 219, 237, 219
    Result.Card := clNone;
    Result.CardText := clNone;
    Result.InlineCode := clNone;
  end;
end;

function ColoursDark(const Value: string): Boolean;
begin
  Result := SameText(Value, ColoursValues[True]);
end;

{ ---------------------------------------------------------------- schemes }

type
  TAiControlAccess = class(TControl);

  { a control's own colours before its root's scheme first changed them }
  TAiKeptColors = record
    Control: TControl;
    Color, FontColor, PenColor, BrushColor: TColor;
  end;

  TAiSchemeRoot = class;

  { a root's scheme as the kit paints in it }
  TAiSchemeColors = class(TKitScheme)
  public
    Root: TAiSchemeRoot;
    Scheme: TAiScheme;
    function MapColor(C: TColor; out Mapped: TColor): Boolean; override;
    function Dark: Boolean; override;
    function DiffColors(Kind: Integer; out Ground, MarkColor: TColor): Boolean; override;
    procedure CodeFont(var Name: string; var Size: Integer); override;
    function ControlColor(Control: TControl; out Color: TColor): Boolean; override;
  end;

  { a root painted in a scheme (AiSetScheme), owned by it and in SchemeRoots while it is there }
  TAiSchemeRoot = class(TKitWindowHook)
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    Colors: TAiSchemeColors;
    Excluded: TList;          // the controls left in the IDE's colours, with what lies in them
    Kept: array of TAiKeptColors;
    KeptCount: Integer;
    destructor Destroy; override;
    function Excludes(C: TControl): Boolean;
    procedure Apply;
    { the colour Apply gave C (its own colour before the scheme, mapped); False when C is none of the root's }
    function ColorOf(C: TControl; out Color: TColor): Boolean;
  end;

var
  { the roots painted in a scheme }
  SchemeRoots: TList;

function TAiSchemeColors.MapColor(C: TColor; out Mapped: TColor): Boolean;
begin
  Result := True;
  case C of
    clWindow: Mapped := Scheme.Window;
    clWindowText: Mapped := Scheme.WindowText;
    clBtnFace: Mapped := Scheme.Face;
    clBtnText: Mapped := Scheme.FaceText;
    clGrayText: Mapped := Scheme.GrayText;
    clHighlight: Mapped := Scheme.Highlight;
    clHighlightText: Mapped := Scheme.HighlightText;
    clBtnShadow: Mapped := Scheme.Shadow;
    cl3DLight, clBtnHighlight: Mapped := Scheme.Light;
    clHotLight: Mapped := Scheme.Accent;
  else
    Result := False;
  end;
end;

function TAiSchemeColors.Dark: Boolean;
begin
  Result := Scheme.Dark;
end;

{ a scheme's grounds are strong (a terminal's diff): the marks in the text's colour on them }
function TAiSchemeColors.DiffColors(Kind: Integer; out Ground, MarkColor: TColor): Boolean;
begin
  Result := (Kind = KitDiffRemoved) or (Kind = KitDiffAdded);
  if not Result then Exit;
  if Kind = KitDiffRemoved then Ground := Scheme.Removed else Ground := Scheme.Added;
  MarkColor := Scheme.WindowText;
end;

procedure TAiSchemeColors.CodeFont(var Name: string; var Size: Integer);
begin
  if Scheme.CodeFontName <> '' then Name := Scheme.CodeFontName;
  if Scheme.CodeFontSize > 0 then Size := Scheme.CodeFontSize;
end;

function TAiSchemeColors.ControlColor(Control: TControl; out Color: TColor): Boolean;
begin
  Result := Root.ColorOf(Control, Color);
end;

{ the root in a scheme that Control lies in; nil where there is none }
function SchemeRootOf(Control: TControl): TAiSchemeRoot;
var
  I: Integer;
begin
  Result := nil;
  if (SchemeRoots = nil) or (SchemeRoots.Count = 0) then Exit;
  while Control <> nil do
  begin
    for I := 0 to SchemeRoots.Count - 1 do
    begin
      { a control a root leaves out, and what lies in it: the IDE's colours }
      if TAiSchemeRoot(SchemeRoots[I]).Excludes(Control) then Exit;
      if TAiSchemeRoot(SchemeRoots[I]).Control = Control then
      begin
        Result := SchemeRoots[I];
        Exit;
      end;
    end;
    Control := Control.Parent;
  end;
end;

{ the kit's KitSchemeOfProc while there are roots }
function SchemeOf(Control: TControl): TKitScheme;
var
  R: TAiSchemeRoot;
begin
  R := SchemeRootOf(Control);
  if R = nil then Result := nil else Result := R.Colors;
end;

{ the kit's KitThemeAppliedProc while there are roots: the roots of Form take their colours again over the theme's }
procedure SchemesThemeApplied(Form: TCustomForm);
var
  I: Integer;
begin
  if SchemeRoots = nil then Exit;
  for I := 0 to SchemeRoots.Count - 1 do
    if (TAiSchemeRoot(SchemeRoots[I]).Control = Form) or Form.ContainsControl(TAiSchemeRoot(SchemeRoots[I]).Control) then
      TAiSchemeRoot(SchemeRoots[I]).Apply;
end;

destructor TAiSchemeRoot.Destroy;
begin
  if SchemeRoots <> nil then
  begin
    SchemeRoots.Remove(Self);
    if SchemeRoots.Count = 0 then
    begin
      FreeAndNil(SchemeRoots);
      KitSchemeOfProc := nil;
      KitThemeAppliedProc := nil;
    end;
  end;
  FreeAndNil(Excluded);
  FreeAndNil(Colors);
  inherited;
end;

function TAiSchemeRoot.Excludes(C: TControl): Boolean;
begin
  Result := (Excluded <> nil) and (Excluded.IndexOf(C) >= 0);
end;

procedure TAiSchemeRoot.Notification(AComponent: TComponent; Operation: TOperation);
var
  I: Integer;
begin
  inherited;
  if Operation <> opRemove then Exit;
  if Excluded <> nil then Excluded.Remove(AComponent);
  for I := KeptCount - 1 downto 0 do
    if Kept[I].Control = AComponent then
    begin
      Kept[I] := Kept[KeptCount - 1];
      Dec(KeptCount);
    end;
end;

procedure TAiSchemeRoot.Apply;

  function Map(C: TColor): TColor;
  begin
    if not Colors.MapColor(C, Result) then Result := C;
  end;

  { C's colours as they were before the scheme changed them, kept the first time }
  function KeptOf(C: TControl): Integer;
  begin
    for Result := 0 to KeptCount - 1 do
      if Kept[Result].Control = C then Exit;
    if KeptCount = Length(Kept) then SetLength(Kept, KeptCount * 2 + 16);
    Result := KeptCount;
    FillChar(Kept[Result], SizeOf(Kept[Result]), 0);
    Kept[Result].Control := C;
    Kept[Result].Color := TAiControlAccess(C).Color;
    Kept[Result].FontColor := TAiControlAccess(C).Font.Color;
    if C is TShape then
    begin
      Kept[Result].PenColor := TShape(C).Pen.Color;
      Kept[Result].BrushColor := TShape(C).Brush.Color;
    end;
    C.FreeNotification(Self);
    Inc(KeptCount);
  end;

  { a colour a control takes from its parent is left to it; a control left out keeps its colours, with what lies in it -
    the ones it would take from its parent, which the scheme maps, its own (its own colours as they were: the IDE's),
    so that what lies in it takes those }
  procedure Walk(C: TControl);
  var
    I, K: Integer;
  begin
    K := KeptOf(C);
    if Excludes(C) then
    begin
      if TAiControlAccess(C).ParentColor then TAiControlAccess(C).Color := Kept[K].Color;
      if TAiControlAccess(C).ParentFont then TAiControlAccess(C).Font.Color := Kept[K].FontColor;
      Exit;
    end;
    if (C = Control) or not TAiControlAccess(C).ParentColor then TAiControlAccess(C).Color := Map(Kept[K].Color);
    if (C = Control) or not TAiControlAccess(C).ParentFont then TAiControlAccess(C).Font.Color := Map(Kept[K].FontColor);
    if C is TShape then
    begin
      TShape(C).Pen.Color := Map(Kept[K].PenColor);
      TShape(C).Brush.Color := Map(Kept[K].BrushColor);
    end;
    {$IFDEF UNICODE}
    C.StyleElements := C.StyleElements - [seClient, seFont];
    {$ENDIF}
    if C is TWinControl then
      for I := 0 to TWinControl(C).ControlCount - 1 do Walk(TWinControl(C).Controls[I]);
  end;

  { every control's colours kept before any is changed: a child takes its parent's as the parent changes }
  procedure Keep(C: TControl);
  var
    I: Integer;
  begin
    KeptOf(C);
    if C is TWinControl then
      for I := 0 to TWinControl(C).ControlCount - 1 do Keep(TWinControl(C).Controls[I]);
  end;

begin
  Keep(Control);
  Walk(Control);
end;

function TAiSchemeRoot.ColorOf(C: TControl; out Color: TColor): Boolean;
var
  I: Integer;
begin
  for I := 0 to KeptCount - 1 do
    if Kept[I].Control = C then
    begin
      if not Colors.MapColor(Kept[I].Color, Color) then Color := Kept[I].Color;
      Result := True;
      Exit;
    end;
  Result := False;
end;

procedure AiSetScheme(Root: TWinControl; const Scheme: TAiScheme; const Exclude: array of TControl);
var
  R: TAiSchemeRoot;
  I: Integer;
begin
  R := TAiSchemeRoot(KitFindHook(Root, TAiSchemeRoot));
  if R = nil then
  begin
    R := TAiSchemeRoot.Create(Root);
    R.Excluded := TList.Create;
    R.Colors := TAiSchemeColors.Create;
    R.Colors.Root := R;
    if SchemeRoots = nil then SchemeRoots := TList.Create;
    SchemeRoots.Add(R);
    KitSchemeOfProc := SchemeOf;
    KitThemeAppliedProc := SchemesThemeApplied;
  end;
  R.Colors.Scheme := Scheme;
  R.Excluded.Clear;
  for I := 0 to High(Exclude) do
  begin
    R.Excluded.Add(Exclude[I]);
    Exclude[I].FreeNotification(R);
  end;
  R.Apply;
  if Root.HandleAllocated then
  begin
    { the scheme's code font: the notice the kit's controls in the code font take it again at (KitViewCodeFont) }
    KitSendEditorOptions(Root.Handle);
    RedrawWindow(Root.Handle, nil, 0, RDW_INVALIDATE or RDW_ERASE or RDW_FRAME or RDW_ALLCHILDREN);
  end;
end;

function AiPaintScheme: PAiScheme;
var
  S: TKitScheme;
begin
  S := KitPaintScheme;
  if S is TAiSchemeColors then Result := @TAiSchemeColors(S).Scheme else Result := nil;
end;

function AiErrorColor: TColor;
begin
  if AiPaintScheme <> nil then Result := AiPaintScheme^.Error else Result := KitErrorColor;
end;

function AiOkColor: TColor;
begin
  if AiPaintScheme <> nil then Result := AiPaintScheme^.Ok else Result := KitBlend(clGreen, clGrayText, 80);
end;

function AiAskColor: TColor;
begin
  if AiPaintScheme <> nil then Result := AiPaintScheme^.Ask else Result := KitAccent;
end;

{ ---------------------------------------------------------------- a font chosen }

const
  FontChoiceDefault = '(Default)';

procedure AiFillFontChoice(Name, Size: TComboBox; const Sizes: array of Integer);
var
  I: Integer;
begin
  Name.Items.BeginUpdate;
  try
    Name.Items.Clear;
    Name.Items.Add(FontChoiceDefault);
    for I := 0 to Screen.Fonts.Count - 1 do        // not the vertical '@' fonts
      if (Screen.Fonts[I] <> '') and (Screen.Fonts[I][1] <> '@') then Name.Items.Add(Screen.Fonts[I]);
  finally
    Name.Items.EndUpdate;
  end;
  Size.Items.Clear;
  Size.Items.Add(FontChoiceDefault);
  for I := Low(Sizes) to High(Sizes) do Size.Items.Add(IntToStr(Sizes[I]));
end;

procedure AiShowFontChoice(Name, Size: TComboBox; const FontName: string; FontSize: Integer);
var
  I: Integer;
begin
  I := Name.Items.IndexOf(FontName);
  if (I < 0) and (FontName <> '') then
  begin
    I := 1;
    while (I < Name.Items.Count) and (AnsiCompareText(Name.Items[I], FontName) < 0) do Inc(I);
    Name.Items.Insert(I, FontName);
  end;
  if I < 0 then I := 0;
  Name.ItemIndex := I;
  I := Size.Items.IndexOf(IntToStr(FontSize));
  if (I < 0) and (FontSize > 0) then
  begin
    I := 1;
    while (I < Size.Items.Count) and (StrToIntDef(Size.Items[I], 0) < FontSize) do Inc(I);
    Size.Items.Insert(I, IntToStr(FontSize));
  end;
  if I < 0 then I := 0;
  Size.ItemIndex := I;
end;

function AiFontChoiceName(Name: TComboBox): string;
begin
  if Name.ItemIndex > 0 then Result := Name.Items[Name.ItemIndex] else Result := '';
end;

function AiFontChoiceSize(Size: TComboBox): Integer;
begin
  if Size.ItemIndex > 0 then Result := StrToIntDef(Size.Items[Size.ItemIndex], 0) else Result := 0;
end;

{ ---------------------------------------------------------------- tool bars }

procedure AiFadeBarImages(Bar: TToolBar; Faded: TCustomImageList; const ResName: string; const Cells: array of Integer;
  Opacity: Integer);
begin
  if (Bar.Images = nil) or (Bar.Images = Faded) or not KitBitmapImages(Faded, ResName, Cells, False, Bar, Opacity) then
    Exit;
  Bar.HotImages := Bar.Images;
  Bar.Images := Faded;
end;

function AiToolButtonsHeight(Bar: TToolBar): Integer;
var
  I: Integer;
  R: TRect;
begin
  Bar.HandleNeeded;
  Result := 0;
  { the tool bar's own rectangles: the VCL's buttons may not have taken a size it changed }
  for I := 0 to Bar.ButtonCount - 1 do
    if (Bar.Buttons[I].Style <> tbsSeparator) and (Bar.Perform(TB_GETITEMRECT, I, LPARAM(@R)) <> 0) and
      (R.Bottom - R.Top > Result) then Result := R.Bottom - R.Top;
  if Result = 0 then Result := Bar.ButtonHeight;
end;

{ ---------------------------------------------------------------- a see-through tool bar }

type
  { the bar's side: before the kit's look (TToolBarLook) fills its ground, Under's ground and picture there }
  TSeeThroughBar = class(TKitWindowHook)
  private
    FUnder: TWinControl;
  protected
    procedure Hook(var Message: TMessage); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  end;

  { Under's side: the bar painted again after a message that may have drawn in Under - its own drawing, typed text
    too, leaves the bar's place out }
  TSeeThroughUnder = class(TKitWindowHook)
  private
    FBar: TToolBar;
  protected
    procedure Hook(var Message: TMessage); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  end;

procedure TSeeThroughBar.Hook(var Message: TMessage);
var
  CD: PNMTBCustomDraw;
  DC: HDC;
begin
  if (Message.Msg = CN_NOTIFY) and (TWMNotify(Message).NMHdr^.code = NM_CUSTOMDRAW) and (FUnder <> nil) and
    (FUnder.Parent <> nil) and FUnder.HandleAllocated then
  begin
    CD := PNMTBCustomDraw(TWMNotify(Message).NMHdr);
    if CD^.nmcd.dwDrawStage = CDDS_PREPAINT then
    begin
      DC := CD^.nmcd.hdc;
      SaveDC(DC);
      try
        { the edit's brush and colours, asked of its parent as the edit asks them }
        FillRect(DC, CD^.nmcd.rc, HBRUSH(SendMessage(FUnder.Parent.Handle, WM_CTLCOLOREDIT, WPARAM(DC),
          LPARAM(FUnder.Handle))));
        { Under's client origin where it lies under the bar }
        OffsetViewportOrgEx(DC, FUnder.Left - Control.Left, FUnder.Top - Control.Top, nil);
        FUnder.Perform(WM_PRINTCLIENT, WPARAM(DC), PRF_CLIENT);
      finally
        RestoreDC(DC, -1);
      end;
      { the buttons' stages as the kit's look draws them }
      Message.Result := CDRF_NOTIFYITEMDRAW;
      Exit;
    end;
  end;
  CallOld(Message);
end;

procedure TSeeThroughBar.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (AComponent = FUnder) then FUnder := nil;
end;

procedure TSeeThroughUnder.Hook(var Message: TMessage);
begin
  CallOld(Message);
  if (FBar = nil) or not FBar.HandleAllocated then Exit;
  case Message.Msg of
    WM_PAINT, WM_CHAR, WM_KEYDOWN, WM_KEYUP, WM_LBUTTONDOWN, WM_LBUTTONUP, WM_LBUTTONDBLCLK, WM_VSCROLL, WM_HSCROLL,
    WM_MOUSEWHEEL, WM_SETTEXT, WM_PASTE, WM_CUT, WM_CLEAR, WM_UNDO, WM_SETFOCUS, WM_KILLFOCUS, WM_SIZE, WM_SETFONT,
    WM_IME_COMPOSITION, WM_IME_ENDCOMPOSITION, EM_REPLACESEL, EM_SETSEL, EM_UNDO, EM_SCROLL, EM_LINESCROLL,
    EM_SCROLLCARET:
      InvalidateRect(FBar.Handle, nil, False);
    { a selection dragged, scrolled by the edit's timer while it holds the mouse }
    WM_MOUSEMOVE, WM_TIMER:
      if GetCapture = Control.Handle then InvalidateRect(FBar.Handle, nil, False);
  end;
end;

procedure TSeeThroughUnder.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (AComponent = FBar) then FBar := nil;
end;

procedure AiSeeThroughBar(Bar: TToolBar; Under: TWinControl);
var
  B: TSeeThroughBar;
  U: TSeeThroughUnder;
begin
  if KitFindHook(Bar, TSeeThroughBar) <> nil then Exit;
  B := TSeeThroughBar.Create(Bar);
  B.FUnder := Under;
  Under.FreeNotification(B);
  U := TSeeThroughUnder.Create(Under);
  U.FBar := Bar;
  Bar.FreeNotification(U);
  if Bar.HandleAllocated then Bar.Invalidate;
end;

{$I ..\kit\KitUI.inc}

end.