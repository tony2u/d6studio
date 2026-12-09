{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdPaletteEngine;

{ D6 Studio - the engine behind every face of the component palette: the Components view (SdCompBar),
  the designer's palette bar (SdPaletteBar) and the palette experts reach (SdOtaPalette). One for the
  IDE, owned by the main form, made before them (they go first). It keeps once what they share:
  * the categories: the palette's pages that offer a component, in Delphi's order (Environment
    Options | Palette arranges and hides them), the Favourites first while a favourite is offered;
    the items of a category - a page's, the favourites', or all;
  * the favourites (a component's class name, a component template's caption) and the usage of the
    components - how often each was added and when last -, which the owner keeps with the settings;
  * adding an item to the form being designed (OnCanAdd, OnAdd), dropping one on it at a point (OnCanDrop,
    OnDrop), a drag from a face to the form - its press, its moves with the pointer's shape, its end - and
    the tool chosen, which the next click on the designed form places (DropTool), as Delphi's palette does.
    What is added or dropped counts as used.
  It is the one listener of the design host's palette (PaletteChanged): a face listens (AddListener) and shows the
  change - the pages, the palette's items, the favourites, the usage, the tool. }

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms, ActnList, SdDesignHost;

const
  AllComponents = 'All Components';
  FavouritesName = 'Favourites';      // the category of the favourites (a palette page of that name gives way)

  { the height of a row or button with a component's palette icon: its 24 px, 2 px above and below }
  ComponentRowHeight = 28;

type
  { pcPages: the palette changed - a listener that keeps its pages lets go of them (after every package of a batch);
    pcPalette: ... its items too, which a listener that keeps items reads again (once a batch is over, and whenever
    items were freed); the favourites, the usage, the tool chosen }
  TSdPaletteChange = (pcPages, pcPalette, pcFavourites, pcUsage, pcTool);
  TSdPaletteChangeEvent = procedure(Sender: TObject; Change: TSdPaletteChange) of object;
  TSdPaletteListeners = array of TSdPaletteChangeEvent;
  TSdPaletteCanAddEvent = procedure(Sender: TObject; var Allowed: Boolean) of object;
  { Item added to the form being designed: in the selected container, or with After beside the one added before }
  TSdPaletteAddEvent = procedure(Sender: TObject; Item: TPaletteItem; After: Boolean; var Done: Boolean) of object;
  TSdPaletteCanDropEvent = procedure(Sender: TObject; const ScreenPt: TPoint; var Accept: Boolean) of object;
  TSdPaletteDropEvent = procedure(Sender: TObject; Item: TPaletteItem; const ScreenPt: TPoint;
    var Done: Boolean) of object;

  TSdPaletteEngine = class(TComponent)
  private
    FListeners: TSdPaletteListeners;
    FFavourites: TStringList;         // sorted
    FUsed: TStringList;               // Class=count;last use
    FUsedIndex: TStringList;          // ... their class names, sorted; Objects: the line in FUsed (UsageOf)
    FUsedStale: Boolean;              // ... FUsed changed since FUsedIndex was made
    FTool: TPaletteItem;
    FPressItem: TPaletteItem;         // the item a press began on (nil: no press)
    FPressFrom: TPoint;               // ... where, on the screen
    FDragging: Boolean;               // ... it became a drag
    FOnCanAdd: TSdPaletteCanAddEvent;
    FOnAdd: TSdPaletteAddEvent;
    FOnCanDrop: TSdPaletteCanDropEvent;
    FOnDrop: TSdPaletteDropEvent;
    procedure Notify(Change: TSdPaletteChange);
    procedure FavouritesChanged(Sender: TObject);
    procedure UsedChanged(Sender: TObject);
    procedure IndexUsed;
    function GetFavourites: TStrings;
    function GetUsed: TStrings;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Event is called at every change (a face's; one listener once) until it is removed }
    procedure AddListener(Event: TSdPaletteChangeEvent);
    procedure RemoveListener(Event: TSdPaletteChangeEvent);
    { the design host's palette changed (packages, its layout): pcPages; outside a batch of packages, or with items
      freed, also pcPalette - they may be gone: no tool, no press }
    procedure PaletteChanged;

    { Into: the palette's pages that offer a component, in its order (Objects: the TPalettePage) }
    procedure GetPages(Into: TStrings);
    { Into: those pages, the Favourites first while a favourite is offered or they are Shown (the face's category);
      True when it lists the Favourites }
    function GetCategories(Into: TStrings; const Shown: string): Boolean;
    { Into: the items offered on Page, in its order }
    procedure GetPageItems(Page: TPalettePage; Into: TList);
    { Into: the items offered of a category - '' all of them, FavouritesName the favourites (a page of
      that name while there is none), else a page's -, in the palette's order }
    procedure GetItems(const Category: string; Into: TList);

    function IsFavourite(Item: TPaletteItem): Boolean;
    { one of the favourites is offered: the Favourites have components }
    function FavouriteOffered: Boolean;
    procedure ToggleFavourite(Item: TPaletteItem);
    { a face's Add to Form and Add to / Remove from Favourites for Item (nil: none chosen): named for it, Add enabled
      while it can be added (CanAdd), Favourite while there is one }
    procedure PrepareItemActions(Item: TPaletteItem; Add, Favourite: TCustomAction);
    { Component Bar's usage: how often a component was added and when last }
    function UsageOf(const ClassName: string; out Count: Integer; out Last: TDateTime): Boolean;
    procedure MarkUsed(Cls: TComponentClass);
    procedure ResetUsage;

    { Item can be added to the form being designed (a form is designed) }
    function CanAdd: Boolean;
    { Item added to it (OnAdd); True when it was }
    function Add(Item: TPaletteItem; After: Boolean = False): Boolean;
    { Item dropped on the designed form at ScreenPt (OnDrop); True when it was }
    function Drop(Item: TPaletteItem; const ScreenPt: TPoint): Boolean;
    { a drop at ScreenPt would be taken (OnCanDrop) }
    function CanDrop(const ScreenPt: TPoint): Boolean;

    { the tool chosen (nil: none - the selector) }
    procedure ChooseTool(Item: TPaletteItem);
    { the tool placed at ScreenPt, then none again unless Keep (Shift held); True when a tool was chosen }
    function DropTool(const ScreenPt: TPoint; Keep: Boolean): Boolean;

    { a drag from a face: the left button pressed on Item at ScreenPt ... }
    procedure Press(Item: TPaletteItem; const ScreenPt: TPoint);
    { ... the pointer moved with it held: a drag once it is far enough, the pointer showing whether the
      form takes a drop there; True while it drags }
    function PressMove(const ScreenPt: TPoint): Boolean;
    { ... let go: dropped where it is when it was a drag (Item then nil), else Item is the item clicked.
      The drag ends before the drop: whatever the drop does - making a component of a package can fail
      with an exception - the pointer is the normal one again }
    procedure Release(const ScreenPt: TPoint; out Clicked: TPaletteItem);
    { ... Esc, or another window took the mouse: the press ends, nothing is dropped }
    procedure CancelPress;

    property Favourites: TStrings read GetFavourites;
    property Used: TStrings read GetUsed;        // kept by the owner (the settings): Class=count;last use
    property Tool: TPaletteItem read FTool;
    property Dragging: Boolean read FDragging;
    property PressItem: TPaletteItem read FPressItem;     // the item pressed (nil: no press)
    property OnCanAdd: TSdPaletteCanAddEvent read FOnCanAdd write FOnCanAdd;
    property OnAdd: TSdPaletteAddEvent read FOnAdd write FOnAdd;
    property OnCanDrop: TSdPaletteCanDropEvent read FOnCanDrop write FOnCanDrop;
    property OnDrop: TSdPaletteDropEvent read FOnDrop write FOnDrop;
  end;

{ an item by its name: a component template's caption (a template of a component's class is not
  that component), else the class name - the menus', the favourites' }
function ItemTitle(Item: TPaletteItem): string;
{ ... as the faces show it: a component without its T (Frames for the Frames tool) }
function ItemName(Item: TPaletteItem): string;
{ a face's list of the categories: an action for each of Categories in List (those it had before freed), as
  every entry of a list that comes from data - its caption the category's, Tag its index, OnExecute the face's }
procedure MakeCategoryActions(List: TActionList; Categories: TStrings; OnExecute: TNotifyEvent);
{ A's caption Value, set only when it differs (a menu item made again for nothing) }
procedure SetActionCaption(A: TCustomAction; const Value: string);
{ a palette icon (B, as the design host keeps it - transparent; nil: none) at its own size on C, X from the left,
  centred between Top and Bottom }
procedure DrawPaletteIcon(C: TCanvas; X, Top, Bottom: Integer; B: TBitmap);
{ ... AClass's }
procedure DrawComponentIcon(C: TCanvas; X, Top, Bottom: Integer; AClass: TClass);

implementation

uses
  SdUI;

{ the numbers of the usage list: '.' as the decimal separator, whatever the user's locale
  has. D6 has no TFormatSettings, so the global DecimalSeparator is what these set for the call. }

function UsageText(const Count: Integer; const When: TDateTime): string;
var
  Old: Char;
begin
  Old := DecimalSeparator;
  DecimalSeparator := '.';
  try
    Result := Format('%d;%.6f', [Count, When]);
  finally
    DecimalSeparator := Old;
  end;
end;

function UsageTime(const Text: string): TDateTime;
var
  Old: Char;
begin
  Old := DecimalSeparator;
  DecimalSeparator := '.';
  try
    Result := StrToFloatDef(Text, 0);
  finally
    DecimalSeparator := Old;
  end;
end;

function ItemTitle(Item: TPaletteItem): string;
begin
  if Item.Caption <> '' then Result := Item.Caption else Result := Item.ComponentClass.ClassName;
end;

function ItemName(Item: TPaletteItem): string;
begin
  if Item.Caption <> '' then Result := Item.Caption else Result := ComponentDisplayName(Item.ComponentClass.ClassName);
end;

procedure SetActionCaption(A: TCustomAction; const Value: string);
begin
  if A.Caption <> Value then A.Caption := Value;
end;

procedure MakeCategoryActions(List: TActionList; Categories: TStrings; OnExecute: TNotifyEvent);
var
  I: Integer;
  A: TAction;
begin
  while List.ActionCount > 0 do List.Actions[0].Free;
  for I := 0 to Categories.Count - 1 do
  begin
    A := TAction.Create(List.Owner);
    A.Caption := UINoAccel(Categories[I]);
    A.Hint := 'Show the components of ' + Categories[I];
    A.Tag := I;
    A.OnExecute := OnExecute;
    A.ActionList := List;
  end;
end;

procedure DrawPaletteIcon(C: TCanvas; X, Top, Bottom: Integer; B: TBitmap);
begin
  if B <> nil then C.Draw(X, Top + (Bottom - Top - B.Height) div 2, B);
end;

procedure DrawComponentIcon(C: TCanvas; X, Top, Bottom: Integer; AClass: TClass);
begin
  if AClass <> nil then DrawPaletteIcon(C, X, Top, Bottom, DesignHost.ComponentBitmap(AClass));
end;

{ ---------------------------------------------------------------- TSdPaletteEngine }

constructor TSdPaletteEngine.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FFavourites := TStringList.Create;
  FFavourites.Sorted := True;
  FFavourites.Duplicates := dupIgnore;
  FFavourites.OnChange := FavouritesChanged;
  FUsed := TStringList.Create;
  FUsed.OnChange := UsedChanged;
  FUsedIndex := TStringList.Create;
  FUsedIndex.Sorted := True;
  FUsedIndex.Duplicates := dupIgnore;
  FUsedStale := True;
end;

destructor TSdPaletteEngine.Destroy;
begin
  CancelPress;
  FListeners := nil;
  FreeAndNil(FFavourites);
  FreeAndNil(FUsed);
  FreeAndNil(FUsedIndex);
  inherited Destroy;
end;

function SameEvent(const A, B: TSdPaletteChangeEvent): Boolean;
begin
  Result := (TMethod(A).Code = TMethod(B).Code) and (TMethod(A).Data = TMethod(B).Data);
end;

procedure TSdPaletteEngine.AddListener(Event: TSdPaletteChangeEvent);
var
  I: Integer;
begin
  for I := 0 to High(FListeners) do
    if SameEvent(FListeners[I], Event) then Exit;
  SetLength(FListeners, Length(FListeners) + 1);
  FListeners[High(FListeners)] := Event;
end;

procedure TSdPaletteEngine.RemoveListener(Event: TSdPaletteChangeEvent);
var
  I, K: Integer;
begin
  for I := 0 to High(FListeners) do
    if SameEvent(FListeners[I], Event) then
    begin
      for K := I to High(FListeners) - 1 do FListeners[K] := FListeners[K + 1];
      SetLength(FListeners, Length(FListeners) - 1);
      Exit;
    end;
end;

procedure TSdPaletteEngine.Notify(Change: TSdPaletteChange);
var
  I: Integer;
  L: TSdPaletteListeners;
begin
  { a copy: a listener may come or go while they are told }
  L := Copy(FListeners);
  for I := 0 to High(L) do L[I](Self, Change);
end;

procedure TSdPaletteEngine.PaletteChanged;
begin
  Notify(pcPages);
  if (DesignHost <> nil) and DesignHost.PaletteUpdating then Exit;
  CancelPress;
  ChooseTool(nil);
  Notify(pcPalette);
end;

{ ---- the categories }

procedure TSdPaletteEngine.GetPages(Into: TStrings);
var
  I: Integer;
begin
  Into.BeginUpdate;
  try
    Into.Clear;
    if DesignHost = nil then Exit;
    for I := 0 to DesignHost.PageCount - 1 do
      if DesignHost.Pages[I].AnyOffered then Into.AddObject(DesignHost.Pages[I].Name, DesignHost.Pages[I]);
  finally
    Into.EndUpdate;
  end;
end;

function TSdPaletteEngine.GetCategories(Into: TStrings; const Shown: string): Boolean;
begin
  GetPages(Into);
  Result := SameText(Shown, FavouritesName) or FavouriteOffered;
  if Result and (Into.IndexOf(FavouritesName) < 0) then Into.Insert(0, FavouritesName);
end;

procedure TSdPaletteEngine.GetPageItems(Page: TPalettePage; Into: TList);
var
  K: Integer;
  Item: TPaletteItem;
begin
  for K := 0 to Page.Items.Count - 1 do
  begin
    Item := TPaletteItem(Page.Items[K]);
    if Item.Offered and (Item.ComponentClass <> nil) then Into.Add(Item);
  end;
end;

procedure TSdPaletteEngine.GetItems(const Category: string; Into: TList);
var
  I, K, First: Integer;
  Fav: Boolean;
  Page: TPalettePage;
begin
  Into.Clear;
  if DesignHost = nil then Exit;
  Fav := SameText(Category, FavouritesName) and (FFavourites.Count > 0);
  for I := 0 to DesignHost.PageCount - 1 do
  begin
    Page := DesignHost.Pages[I];
    if (Category <> '') and not Fav and not SameText(Page.Name, Category) then Continue;
    First := Into.Count;
    GetPageItems(Page, Into);
    if Fav then
      for K := Into.Count - 1 downto First do
        if not IsFavourite(TPaletteItem(Into[K])) then Into.Delete(K);
  end;
end;

{ ---- the favourites }

function TSdPaletteEngine.GetFavourites: TStrings;
begin
  Result := FFavourites;
end;

function TSdPaletteEngine.IsFavourite(Item: TPaletteItem): Boolean;
begin
  Result := (Item <> nil) and (FFavourites.IndexOf(ItemTitle(Item)) >= 0);
end;

function TSdPaletteEngine.FavouriteOffered: Boolean;
var
  L: TList;
begin
  Result := False;
  if FFavourites.Count = 0 then Exit;
  L := TList.Create;
  try
    GetItems(FavouritesName, L);
    Result := L.Count > 0;
  finally
    L.Free;
  end;
end;

procedure TSdPaletteEngine.ToggleFavourite(Item: TPaletteItem);
var
  I: Integer;
begin
  if Item = nil then Exit;
  I := FFavourites.IndexOf(ItemTitle(Item));
  if I >= 0 then FFavourites.Delete(I) else FFavourites.Add(ItemTitle(Item));
end;

procedure TSdPaletteEngine.PrepareItemActions(Item: TPaletteItem; Add, Favourite: TCustomAction);
begin
  if IsFavourite(Item) then SetActionCaption(Favourite, 'Remove from &Favourites')
  else SetActionCaption(Favourite, 'Add to &Favourites');
  if Item = nil then SetActionCaption(Add, '&Add to Form')
  else SetActionCaption(Add, '&Add ' + UINoAccel(ItemTitle(Item)) + ' to Form');
  Add.Enabled := (Item <> nil) and CanAdd;
  Favourite.Enabled := Item <> nil;
end;

procedure TSdPaletteEngine.FavouritesChanged(Sender: TObject);
begin
  Notify(pcFavourites);
end;

{ ---- the usage }

function TSdPaletteEngine.GetUsed: TStrings;
begin
  Result := FUsed;
end;

procedure TSdPaletteEngine.UsedChanged(Sender: TObject);
begin
  FUsedStale := True;
end;

{ FUsedIndex made again: the class of each entry "Class=count;last use", and after them the names
  alone of earlier versions' lists - the first entry of a class counts, as TStrings.IndexOfName
  then TStrings.IndexOf find it }
procedure TSdPaletteEngine.IndexUsed;
var
  I, P: Integer;
begin
  FUsedIndex.Clear;
  for I := 0 to FUsed.Count - 1 do
  begin
    P := AnsiPos('=', FUsed[I]);
    if P > 0 then FUsedIndex.AddObject(Copy(FUsed[I], 1, P - 1), TObject(I));
  end;
  for I := 0 to FUsed.Count - 1 do
    if AnsiPos('=', FUsed[I]) = 0 then FUsedIndex.AddObject(FUsed[I], TObject(I));
  FUsedStale := False;
end;

function TSdPaletteEngine.UsageOf(const ClassName: string; out Count: Integer; out Last: TDateTime): Boolean;
var
  I, P: Integer;
  V: string;
begin
  Count := 0;
  Last := 0;
  if FUsedStale then IndexUsed;
  Result := FUsedIndex.Find(ClassName, I);
  if not Result then Exit;
  { the entry's value (a name alone has none) }
  V := Copy(FUsed[Integer(FUsedIndex.Objects[I])], Length(ClassName) + 2, MaxInt);
  P := Pos(';', V);
  if P = 0 then
  begin
    Count := 1;
    Exit;
  end;
  Count := StrToIntDef(Copy(V, 1, P - 1), 1);
  Last := UsageTime(Copy(V, P + 1, MaxInt));
end;

procedure TSdPaletteEngine.MarkUsed(Cls: TComponentClass);
var
  Count, I: Integer;
  Last: TDateTime;
begin
  if Cls = nil then Exit;
  UsageOf(Cls.ClassName, Count, Last);
  I := FUsed.IndexOf(Cls.ClassName);
  if I >= 0 then FUsed.Delete(I);
  FUsed.Values[Cls.ClassName] := UsageText(Count + 1, Now);
  Notify(pcUsage);
end;

procedure TSdPaletteEngine.ResetUsage;
begin
  FUsed.Clear;
  Notify(pcUsage);
end;

{ ---- adding and dropping }

function TSdPaletteEngine.CanAdd: Boolean;
begin
  Result := True;
  if Assigned(FOnCanAdd) then FOnCanAdd(Self, Result);
end;

function TSdPaletteEngine.Add(Item: TPaletteItem; After: Boolean): Boolean;
begin
  Result := False;
  if (Item = nil) or not Assigned(FOnAdd) then Exit;
  FOnAdd(Self, Item, After, Result);
  if Result then MarkUsed(Item.ComponentClass);
end;

function TSdPaletteEngine.Drop(Item: TPaletteItem; const ScreenPt: TPoint): Boolean;
begin
  Result := False;
  if (Item = nil) or not Assigned(FOnDrop) then Exit;
  FOnDrop(Self, Item, ScreenPt, Result);
  if Result then MarkUsed(Item.ComponentClass);
end;

function TSdPaletteEngine.CanDrop(const ScreenPt: TPoint): Boolean;
begin
  Result := False;
  if Assigned(FOnCanDrop) then FOnCanDrop(Self, ScreenPt, Result);
end;

{ ---- the tool }

procedure TSdPaletteEngine.ChooseTool(Item: TPaletteItem);
begin
  if Item = FTool then Exit;
  FTool := Item;
  Notify(pcTool);
end;

function TSdPaletteEngine.DropTool(const ScreenPt: TPoint; Keep: Boolean): Boolean;
var
  Item: TPaletteItem;
begin
  Item := FTool;
  Result := Item <> nil;
  if not Result then Exit;
  if not Keep then ChooseTool(nil);
  Drop(Item, ScreenPt);
end;

{ ---- a drag to the form }

procedure TSdPaletteEngine.Press(Item: TPaletteItem; const ScreenPt: TPoint);
begin
  CancelPress;
  FPressItem := Item;
  FPressFrom := ScreenPt;
end;

function TSdPaletteEngine.PressMove(const ScreenPt: TPoint): Boolean;
begin
  if (FPressItem <> nil) and not FDragging and UIDragStarted(FPressFrom, ScreenPt) then FDragging := True;
  Result := FDragging;
  if not Result then Exit;
  if CanDrop(ScreenPt) then Screen.Cursor := crDrag else Screen.Cursor := crNo;
end;

procedure TSdPaletteEngine.Release(const ScreenPt: TPoint; out Clicked: TPaletteItem);
var
  Item: TPaletteItem;
  WasDrag: Boolean;
begin
  Item := FPressItem;
  WasDrag := FDragging;
  CancelPress;
  Clicked := nil;
  if Item = nil then Exit;
  if WasDrag then Drop(Item, ScreenPt) else Clicked := Item;
end;

procedure TSdPaletteEngine.CancelPress;
begin
  if FDragging then Screen.Cursor := crDefault;
  FPressItem := nil;
  FDragging := False;
end;

end.
