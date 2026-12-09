{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdInsight;

{ D6 Studio - IDE Insight (View | IDE Insight, Ctrl+.): one box that finds what the IDE has -
  commands, files, Options pages and their settings, components, desktops - by a part of its name. A pop-up at the top
  of the main window: the search box over a list in groups, one per kind, each group's entries in
  this order: those chosen before (the newest first), those whose name starts with the text, those
  that hold it further on (or match its mask with * and ?). Up, Down, Page Up and Page Down move in
  the list; Enter or a click takes the entry, Esc or a click outside the pop-up closes it. Without a
  text the list shows the entries chosen before under one heading, Recently Used, newest first, each
  with its kind at the right; Delete takes the selected one off it, and its last row, Clear Recently
  Used, empties it.
  The caller makes the entries and does what the one chosen stands for (TAppBuilder.ShowInsight). Go to
  Symbol (Search | Go to Symbol, TAppBuilder.GotoSymbol) is the same pop-up over the project's symbols,
  matched by TSdNameFilter.Score - CamelCase, the best match first -, with its own list of entries
  chosen before. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ImgList;

type
  TInsightKind = (ikCommand, ikFile, ikOption, ikSetting, ikComponent, ikDesktop, ikSymbol);

  { one thing to find }
  TInsightEntry = class
  public
    Kind: TInsightKind;
    Name: string;             // what the text is matched with, and the row's text
    Detail: string;           // in grey after the name: a menu's path, a folder, a section
    Shortcut: string;         // at the row's right (a symbol's: its file and line)
    ImageIndex: Integer;      // its icon in the images (-1: none) ...
    ComponentClass: TClass;   // ... or a component's palette icon
    Key: string;              // what identifies it among the entries chosen before
    { for the caller: what the entry stands for }
    Data: TObject;
    Tag: Integer;
    Text: string;
    constructor Create(AKind: TInsightKind; const AName, ADetail, AKey: string);
  end;

  TInsightForm = class(TForm)
    edSearch: TEdit;
    lbItems: TListBox;
    procedure FormCreate(Sender: TObject);
    procedure edSearchChange(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormKeyPress(Sender: TObject; var Key: Char);
    procedure lbItemsDrawItem(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
    procedure lbItemsMeasureItem(Control: TWinControl; Index: Integer; var Height: Integer);
    procedure lbItemsMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
  private
    FEntries: TList;              // of TInsightEntry, the caller's
    FImages: TCustomImageList;
    FRecent: TStrings;            // the keys of the entries chosen before, newest first
    FSection: string;             // ... their section of the settings
    FChosen: TInsightEntry;
    FRecentMode: Boolean;         // no text: the list is the entries chosen before
    FClearEntry: TInsightEntry;   // the row that empties them, the list's last in that mode
    FMaxHeight: Integer;          // the client height as designed: the most the list makes it
    FListFrame: Integer;          // the list's border, top and bottom
    FListGap: Integer;            // the margin under the list
    procedure Refill;
    procedure FitHeight;
    procedure TakePicks(From, Picks: TStringList);
    procedure FillRecent;
    procedure ForgetRow(Index: Integer);
    procedure RecentChanged;
    procedure MoveSelection(Delta: Integer);
    procedure ChooseRow(Index: Integer);
    procedure WMNCPaint(var Message: TWMNCPaint); message WM_NCPAINT;
    procedure WMActivate(var Message: TWMActivate); message WM_ACTIVATE;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
  public
    destructor Destroy; override;
    { the entry chosen among Entries (nil: none) - Images the icons of their ImageIndex, Recent the
      keys of those chosen before, newest first, from which the keys taken off in the pop-up (Delete,
      Clear Recently Used) are deleted - and the settings' list Section with them, at once; Cue the
      search box's grey text; the pop-up at the top of Owner, centred }
    class function Execute(Owner: TCustomForm; Entries: TList; Images: TCustomImageList;
      Recent: TStrings; const Section, Cue: string): TInsightEntry;
  end;

{ a new entry, added to Entries (a list of TInsightEntry) }
function AddInsightEntry(Entries: TList; Kind: TInsightKind; const Name, Detail, Key: string): TInsightEntry;
{ Entries and their entries freed }
procedure FreeInsightEntries(Entries: TList);

const
  { the settings' section of the entries chosen before, and how many it keeps }
  InsightSection = 'IDE Insight';
  GotoSymbolSection = 'Go to Symbol';
  InsightRecentMax = 50;
  { the search box's grey text }
  InsightCue = 'Search commands, files, options, settings, components and desktops';
  GotoSymbolCue = 'Go to a type, routine, method, constant or variable of the project group';

var
  InsightForm: TInsightForm;

implementation

uses
  SdUI, SdCompBar, SdPaletteEngine, SdIcons, SdSettings;

{$R *.dfm}

const
  KindCaptions: array[TInsightKind] of string = ('Commands', 'Files', 'Options', 'Settings', 'Components',
    'Desktops', 'Symbols');
  { an entry's kind at the right of its row among the entries chosen before }
  KindNames: array[TInsightKind] of string = ('Command', 'File', 'Option', 'Setting', 'Component', 'Desktop',
    'Symbol');
  RecentCaption = 'Recently Used';
  { the most entries of a kind the list shows }
  MaxPerKind = 50;
  { the icon column: as wide as a component's palette icon }
  IconColumn = 24;
  IconLeft = 6;
  TextLeft = IconLeft + IconColumn + 8;

var
  { a pop-up is shown: the main window's shortcuts still reach it (Ctrl+T, Ctrl+. typed into it), and
    they open no second one over it }
  PopupShown: Boolean;

constructor TInsightEntry.Create(AKind: TInsightKind; const AName, ADetail, AKey: string);
begin
  inherited Create;
  Kind := AKind;
  Name := AName;
  Detail := ADetail;
  Key := AKey;
  ImageIndex := -1;
end;

function AddInsightEntry(Entries: TList; Kind: TInsightKind; const Name, Detail, Key: string): TInsightEntry;
begin
  Result := TInsightEntry.Create(Kind, Name, Detail, Key);
  Entries.Add(Result);
end;

procedure FreeInsightEntries(Entries: TList);
var
  I: Integer;
begin
  if Entries = nil then Exit;
  for I := 0 to Entries.Count - 1 do TObject(Entries[I]).Free;
  Entries.Free;
end;

{ ---------------------------------------------------------------- the pop-up }

procedure TInsightForm.FormCreate(Sender: TObject);
begin
  UIPrepareForm(Self);
  if UILayoutPass then Exit;
  { its rows fit its width (cut with an ellipsis): no horizontal range, and the row heights are its own }
  UINoListTracking(lbItems);
end;

destructor TInsightForm.Destroy;
begin
  FClearEntry.Free;
  inherited;
end;

{ another window took the activation - a click outside the pop-up, on the IDE or another program: the pop-up
  goes, as a menu does }
procedure TInsightForm.WMActivate(var Message: TWMActivate);
begin
  inherited;
  if (Message.Active = WA_INACTIVE) and (ModalResult = mrNone) then ModalResult := mrCancel;
end;

procedure TInsightForm.CreateParams(var Params: TCreateParams);
begin
  inherited;
  Params.Style := Params.Style or WS_BORDER;
  Params.WindowClass.Style := Params.WindowClass.Style or CS_DROPSHADOW;
end;

procedure TInsightForm.WMNCPaint(var Message: TWMNCPaint);
begin
  inherited;
  UIPaintFrameBorder(Handle);
end;

{ the list for the text: a heading (no object) over each kind's entries - those chosen before
  first, newest first, then what the list dialogs' filter keeps (FillFiltered: the names the text
  begins, then those it is in; the symbols' by FillFuzzy, the best match first); without a text those
  chosen before alone (FillRecent) }
procedure TInsightForm.Refill;
var
  K: TInsightKind;
  All, Found, Picks: TStringList;
  E: TInsightEntry;
  I, Start: Integer;

  procedure Add(E: TObject);
  begin
    if lbItems.Items.Count - Start < MaxPerKind then lbItems.Items.AddObject(TInsightEntry(E).Name, E);
  end;

begin
  FRecentMode := Trim(edSearch.Text) = '';
  All := TStringList.Create;
  Found := TStringList.Create;
  Picks := TStringList.Create;
  lbItems.Items.BeginUpdate;
  try
    lbItems.Items.Clear;
    if FRecentMode then FillRecent
    else for K := Low(K) to High(K) do
    begin
      All.Clear;
      for I := 0 to FEntries.Count - 1 do
      begin
        E := TInsightEntry(FEntries[I]);
        if E.Kind = K then All.AddObject(E.Name, E);
      end;
      if K = ikSymbol then FillFuzzy(edSearch.Text, All, Found) else FillFiltered(edSearch.Text, All, Found);
      TakePicks(Found, Picks);
      if Picks.Count + Found.Count = 0 then Continue;
      lbItems.Items.Add(KindCaptions[K]);
      Start := lbItems.Items.Count;
      for I := 0 to Picks.Count - 1 do Add(Picks.Objects[I]);
      for I := 0 to Found.Count - 1 do Add(Found.Objects[I]);
    end;
  finally
    lbItems.Items.EndUpdate;
    Picks.Free;
    Found.Free;
    All.Free;
  end;
  FitHeight;
  { the first entry; a heading is never chosen }
  if lbItems.Items.Count > 1 then lbItems.ItemIndex := 1 else lbItems.ItemIndex := -1;
end;

{ the pop-up as high as its rows need, up to its designed height (the list scrolls beyond it); no
  rows: the search box alone, the list hidden }
procedure TInsightForm.FitHeight;
var
  I, H, Rows: Integer;
begin
  Rows := 0;
  { the rows' heights as the list has them (the list's padding included) }
  for I := 0 to lbItems.Items.Count - 1 do
  begin
    Inc(Rows, lbItems.Perform(LB_GETITEMHEIGHT, I, 0));
    if Rows > FMaxHeight then Break;
  end;
  if Rows = 0 then
  begin
    lbItems.Visible := False;
    ClientHeight := 2 * edSearch.Top + edSearch.Height;
    Exit;
  end;
  H := lbItems.Top + FListFrame + Rows + FListGap;
  if H > FMaxHeight then H := FMaxHeight;
  ClientHeight := H;
  lbItems.Height := H - lbItems.Top - FListGap;
  lbItems.Visible := True;
end;

{ the entries of From chosen before, moved into Picks, newest first }
procedure TInsightForm.TakePicks(From, Picks: TStringList);
var
  I, R: Integer;
begin
  Picks.Clear;
  for I := From.Count - 1 downto 0 do
  begin
    R := FRecent.IndexOf(TInsightEntry(From.Objects[I]).Key);
    if R >= 0 then
    begin
      Picks.AddObject(Format('%.4d', [R]), From.Objects[I]);
      From.Delete(I);
    end;
  end;
  Picks.Sort;
end;

{ the entries chosen before that are there now, newest first, every kind under one heading, then the
  row that empties them; nothing when there are none }
procedure TInsightForm.FillRecent;
var
  All, Picks: TStringList;
  I: Integer;
begin
  All := TStringList.Create;
  Picks := TStringList.Create;
  try
    for I := 0 to FEntries.Count - 1 do All.AddObject('', TObject(FEntries[I]));
    TakePicks(All, Picks);
    if Picks.Count = 0 then Exit;
    lbItems.Items.Add(RecentCaption);
    for I := 0 to Picks.Count - 1 do
      lbItems.Items.AddObject(TInsightEntry(Picks.Objects[I]).Name, Picks.Objects[I]);
    lbItems.Items.AddObject(FClearEntry.Name, FClearEntry);
  finally
    Picks.Free;
    All.Free;
  end;
end;

{ a row's entry taken off those chosen before (Delete); the selection stays at its place, on the last
  of them when it was the last }
procedure TInsightForm.ForgetRow(Index: Integer);
var
  E: TInsightEntry;
  R: Integer;
begin
  if (Index < 0) or (Index >= lbItems.Items.Count) then Exit;
  E := TInsightEntry(lbItems.Items.Objects[Index]);
  if (E = nil) or (E = FClearEntry) then Exit;
  R := FRecent.IndexOf(E.Key);
  if R < 0 then Exit;
  FRecent.Delete(R);
  RecentChanged;
  { the rows: the heading, the entries, Clear Recently Used }
  if Index > lbItems.Items.Count - 2 then Index := lbItems.Items.Count - 2;
  if Index >= 1 then lbItems.ItemIndex := Index;
end;

{ the entries chosen before changed in the pop-up: into the settings at once - the IDE may close (and
  save them) while the pop-up is still open, before Execute returns - and the list again }
procedure TInsightForm.RecentChanged;
begin
  SetRecent(FSection, FRecent);
  Refill;
end;

procedure TInsightForm.edSearchChange(Sender: TObject);
begin
  Refill;
end;

{ Delta rows on, past the headings (in Delta's direction, else back) }
procedure TInsightForm.MoveSelection(Delta: Integer);
var
  I, Step: Integer;
begin
  if lbItems.Items.Count = 0 then Exit;
  I := lbItems.ItemIndex + Delta;
  if I < 0 then I := 0;
  if I > lbItems.Items.Count - 1 then I := lbItems.Items.Count - 1;
  if Delta < 0 then Step := -1 else Step := 1;
  while (I >= 0) and (I < lbItems.Items.Count) and (lbItems.Items.Objects[I] = nil) do Inc(I, Step);
  if (I < 0) or (I >= lbItems.Items.Count) then
  begin
    { only headings that way: the nearest entry the other way }
    I := lbItems.ItemIndex;
    if I < 0 then Exit;
  end;
  lbItems.ItemIndex := I;
end;

{ the keys of the pop-up wherever its keyboard is (KeyPreview): the search box or the list }
procedure TInsightForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  Page: Integer;
begin
  Page := lbItems.ClientHeight div lbItems.ItemHeight;
  case Key of
    VK_UP: MoveSelection(-1);
    VK_DOWN: MoveSelection(1);
    VK_PRIOR: MoveSelection(-Page);
    VK_NEXT: MoveSelection(Page);
    VK_RETURN: ChooseRow(lbItems.ItemIndex);
    VK_ESCAPE: ModalResult := mrCancel;
    { the search box is empty then: Delete has nothing to do there }
    VK_DELETE: if FRecentMode then ForgetRow(lbItems.ItemIndex) else Exit;
  else
    Exit;
  end;
  Key := 0;
end;

{ Enter and Esc are the keys' commands: no beep of the edit }
procedure TInsightForm.FormKeyPress(Sender: TObject; var Key: Char);
begin
  if Key in [#13, #27] then Key := #0;
end;

procedure TInsightForm.ChooseRow(Index: Integer);
begin
  if (Index < 0) or (Index >= lbItems.Items.Count) or (lbItems.Items.Objects[Index] = nil) then Exit;
  if lbItems.Items.Objects[Index] = FClearEntry then
  begin
    { the pop-up stays, empty, for a search }
    FRecent.Clear;
    RecentChanged;
    Exit;
  end;
  FChosen := TInsightEntry(lbItems.Items.Objects[Index]);
  ModalResult := mrOk;
end;

procedure TInsightForm.lbItemsMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if Button = mbLeft then ChooseRow(lbItems.ItemAtPos(Point(X, Y), True));
end;

procedure TInsightForm.lbItemsMeasureItem(Control: TWinControl; Index: Integer; var Height: Integer);
var
  E: TInsightEntry;
begin
  E := TInsightEntry(lbItems.Items.Objects[Index]);
  if E = nil then Height := UITextHeight + 10
  else if E.ComponentClass <> nil then Height := ComponentRowHeight
  else Height := UITextHeight + 8;
end;

{ a heading: its kind in grey, bold; an entry: its icon, its name, the detail in grey after it, the
  shortcut at the right - among the entries chosen before, its kind at the right and the shortcut before it }
procedure TInsightForm.lbItemsDrawItem(Control: TWinControl; Index: Integer; Rect: TRect;
  State: TOwnerDrawState);
const
  Line = DT_LEFT or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX or DT_END_ELLIPSIS;
var
  C: TCanvas;
  E: TInsightEntry;
  R: TRect;
  Fore, Grey: TColor;
  W: Integer;

  { S in grey at the right of what is left of the row, which then ends 16 px before it }
  procedure RightText(const S: string);
  var
    T: TRect;
  begin
    W := UITextWidth(C.Handle, S);
    T := Classes.Rect(R.Right - W, R.Top, R.Right, R.Bottom);
    UIText(C.Handle, S, T, Line, Grey);
    R.Right := T.Left - 16;
  end;

begin
  C := lbItems.Canvas;
  E := TInsightEntry(lbItems.Items.Objects[Index]);
  if E = nil then
  begin
    C.Brush.Color := lbItems.Color;
    C.FillRect(Rect);
    C.Font.Style := [fsBold];
    R := Classes.Rect(Rect.Left + IconLeft, Rect.Top + 4, Rect.Right - 8, Rect.Bottom);
    UIText(C.Handle, lbItems.Items[Index], R, Line, clGrayText);
    C.Font.Style := [];
    Exit;
  end;
  if odSelected in State then
  begin
    Fore := clHighlightText;
    Grey := clHighlightText;
  end
  else
  begin
    Fore := clWindowText;
    Grey := clGrayText;
  end;
  C.FillRect(Rect);
  if E.ComponentClass <> nil then
    DrawComponentIcon(C, Rect.Left + IconLeft, Rect.Top, Rect.Bottom, E.ComponentClass)
  else if (E.ImageIndex >= 0) and (FImages <> nil) then
    FImages.Draw(C, Rect.Left + IconLeft + (IconColumn - FImages.Width) div 2,
      Rect.Top + (Rect.Bottom - Rect.Top - FImages.Height) div 2, E.ImageIndex);
  R := Classes.Rect(Rect.Left + TextLeft, Rect.Top, Rect.Right - 8, Rect.Bottom);
  if FRecentMode and (E <> FClearEntry) then RightText(KindNames[E.Kind]);
  if E.Shortcut <> '' then RightText(E.Shortcut);
  W := UITextWidth(C.Handle, E.Name);
  UIText(C.Handle, E.Name, R, Line, Fore);
  if (E.Detail <> '') and (R.Left + W + 12 < R.Right) then
  begin
    R.Left := R.Left + W + 12;
    UIText(C.Handle, E.Detail, R, Line, Grey);
  end;
end;

class function TInsightForm.Execute(Owner: TCustomForm; Entries: TList; Images: TCustomImageList;
  Recent: TStrings; const Section, Cue: string): TInsightEntry;
var
  F: TInsightForm;
  P: TPoint;
begin
  Result := nil;
  if PopupShown then Exit;
  PopupShown := True;
  F := nil;
  try
    F := TInsightForm.Create(Owner);
    F.FEntries := Entries;
    F.FImages := Images;
    F.FRecent := Recent;
    F.FSection := Section;
    { the window's title, which no caption shows: the command's name, as the section's }
    F.Caption := Section;
    UICueBanner(F.edSearch, Cue, True);
    F.FClearEntry := TInsightEntry.Create(ikCommand, 'Clear Recently Used', 'Delete removes the selected entry', '');
    F.FClearEntry.ImageIndex := IconIndex(iiDelete);
    F.FMaxHeight := F.ClientHeight;
    F.FListFrame := F.lbItems.Height - F.lbItems.ClientHeight;
    F.FListGap := F.ClientHeight - F.lbItems.Top - F.lbItems.Height;
    P := Owner.ClientToScreen(Point(0, 0));
    F.Left := P.X + (Owner.ClientWidth - F.Width) div 2;
    F.Top := P.Y + 8;
    F.Refill;
    { not modal: the IDE's windows stay enabled, so that a click on them takes the activation from the
      pop-up (WMActivate); the messages are the IDE's own loop's until an entry is taken or it closes }
    F.Show;
    while (F.ModalResult = mrNone) and F.Visible and not Application.Terminated do Application.HandleMessage;
    if F.ModalResult = mrOk then Result := F.FChosen;
    { closed by a key: the keyboard back to the window it came from }
    if GetActiveWindow = F.Handle then SetActiveWindow(Owner.Handle);
  finally
    F.Free;
    PopupShown := False;
  end;
end;

end.