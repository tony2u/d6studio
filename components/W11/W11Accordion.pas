{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Accordion;

{ An accordion: TW11Accordion.

  Class tree, and what to override:

    TW11LayoutPanel (W11Panels)
    +- TW11Accordion     the TW11Expander controls placed on it stacked top to
                         bottom, Spacing apart and as wide as the accordion;
                         opening one closes the others (ExpandMode), each
                         expander animating as it does alone. With FillOpen
                         the open expander takes the height the closed ones
                         leave; with AutoSize the accordion's height follows
                         its expanders. Other controls placed on it stack with
                         them in their own height.
                         Arrange for another layout, ExpandedChanged to follow
                         or refuse what the user opens and closes.

  An expander tells nobody but its own OnExpandedChanged handler (which
  belongs to the program) when it opens: the accordion notices the change at
  the next layout - the first step of the expander's animation resizes it -
  and closes the others then. }

interface

uses Windows, Messages, Classes, Graphics, Controls, W11Paint, W11Theme, W11Controls, W11Containers,
  W11Panels;

type
  { emSingle: at most one open; emAtLeastOne: exactly one open once one is; emMultiple: any. }
  TW11ExpandMode = (emSingle, emAtLeastOne, emMultiple);

  TW11ExpanderEvent = procedure(Sender: TObject; Expander: TW11Expander) of object;

  TW11Accordion = class(TW11LayoutPanel)
  private
    FExpandMode: TW11ExpandMode;
    FFillOpen: Boolean;
    FSpacing: Integer;
    FKnown: TList;
    FOpen: TBits;
    FStarted: Boolean;
    FSyncing: Boolean;
    FOnExpandedChanged: TW11ExpanderEvent;
    procedure SetExpandMode(Value: TW11ExpandMode);
    procedure SetFillOpen(Value: Boolean);
    procedure SetSpacing(Value: Integer);
    function KnownIndex(E: TW11Expander): Integer;
  protected
    procedure ScaleMetrics(M, D: Integer); override;
    procedure Arrange(const R: TRect; Children: TList); override;
    function MeasureContent(Children: TList): TSize; override;

    { ---- for descendants ---- }

    { Compares the expanders' Expanded with what the accordion knew and applies ExpandMode to the
      ones that changed (ExpandedChanged for each); the first time, it only brings the expanders
      into ExpandMode (the first open one stays). }
    procedure SyncExpanders(Children: TList); virtual;
    { Expander was opened or closed (by the user or the program): OnExpandedChanged. Called after
      ExpandMode closed the others or opened it again. }
    procedure ExpandedChanged(Expander: TW11Expander); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { The expanders on the accordion, top to bottom. }
    function ExpanderCount: Integer;
    function Expanders(Index: Integer): TW11Expander;
    { Opens Expander (and, by ExpandMode, closes the others). }
    procedure Expand(Expander: TW11Expander);
    procedure CollapseAll;
  published
    property AutoSize;
    property ExpandMode: TW11ExpandMode read FExpandMode write SetExpandMode default emSingle;
    { The open expanders share the height the closed ones leave. }
    property FillOpen: Boolean read FFillOpen write SetFillOpen default False;
    { The gap between two expanders in pixels (4 at 96 DPI). }
    property Spacing: Integer read FSpacing write SetSpacing default 4;
    property OnExpandedChanged: TW11ExpanderEvent read FOnExpandedChanged write FOnExpandedChanged;
  end;

implementation

uses W11Compat;

{ ---- TW11Accordion ---- }

constructor TW11Accordion.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSpacing := 4;
  FKnown := TList.Create;
  FOpen := TBits.Create;
  Width := 400;
  Height := 240;
end;

destructor TW11Accordion.Destroy;
begin
  FOpen.Free;
  FKnown.Free;
  inherited Destroy;
end;

procedure TW11Accordion.SetExpandMode(Value: TW11ExpandMode);
begin
  FExpandMode := Value;
  { the expanders are brought into the new mode at the next layout }
  FStarted := False;
  Relayout;
end;

procedure TW11Accordion.SetFillOpen(Value: Boolean);
begin
  FFillOpen := Value;
  Relayout;
end;

procedure TW11Accordion.SetSpacing(Value: Integer);
begin
  if Value < 0 then Value := 0;
  FSpacing := Value;
  Relayout;
end;

procedure TW11Accordion.ScaleMetrics(M, D: Integer);
begin
  FSpacing := ScaleDpiValue(FSpacing, M, D);
  inherited ScaleMetrics(M, D);
end;

function TW11Accordion.ExpanderCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to ControlCount - 1 do
    if Controls[I] is TW11Expander then Inc(Result);
end;

function TW11Accordion.Expanders(Index: Integer): TW11Expander;
var
  List: TList;
  I: Integer;
begin
  Result := nil;
  List := LayoutChildren;
  try
    for I := 0 to List.Count - 1 do
      if TControl(List[I]) is TW11Expander then
      begin
        if Index = 0 then
        begin
          Result := TW11Expander(List[I]);
          Exit;
        end;
        Dec(Index);
      end;
  finally
    List.Free;
  end;
end;

procedure TW11Accordion.Expand(Expander: TW11Expander);
begin
  if (Expander <> nil) and (Expander.Parent = Self) then
    Expander.Expanded := True;
end;

procedure TW11Accordion.CollapseAll;
var
  I: Integer;
begin
  for I := 0 to ControlCount - 1 do
    if Controls[I] is TW11Expander then
      TW11Expander(Controls[I]).Expanded := False;
end;

{ The index of E in what the accordion knew, -1 when it is new. }
function TW11Accordion.KnownIndex(E: TW11Expander): Integer;
begin
  Result := FKnown.IndexOf(E);
end;

procedure TW11Accordion.ExpandedChanged(Expander: TW11Expander);
begin
  if Assigned(FOnExpandedChanged) then
    FOnExpandedChanged(Self, Expander);
end;

procedure TW11Accordion.SyncExpanders(Children: TList);
var
  Exps, Changed: TList;
  I, J, K: Integer;
  E: TW11Expander;
  AnyOpen: Boolean;
begin
  if FSyncing then Exit;
  Exps := TList.Create;
  Changed := TList.Create;
  FSyncing := True;
  try
    for I := 0 to Children.Count - 1 do
      if TControl(Children[I]) is TW11Expander then
        Exps.Add(Children[I]);
    { the design keeps the expanders as they are drawn }
    if not (csDesigning in ComponentState) then
    begin
      if not FStarted then
      begin
        { the first layout: the first open expander stays, the others close; one opens when one must }
        AnyOpen := False;
        for I := 0 to Exps.Count - 1 do
        begin
          E := TW11Expander(Exps[I]);
          if E.Expanded then
            if AnyOpen and (FExpandMode <> emMultiple) then
              E.Expanded := False
            else
              AnyOpen := True;
        end;
        if not AnyOpen and (FExpandMode = emAtLeastOne) and (Exps.Count > 0) then
          TW11Expander(Exps[0]).Expanded := True;
        FStarted := True;
      end
      else
      begin
        for I := 0 to Exps.Count - 1 do
        begin
          E := TW11Expander(Exps[I]);
          K := KnownIndex(E);
          if (K >= 0) and (FOpen[K] <> E.Expanded) then
            Changed.Add(E);
        end;
        for I := 0 to Changed.Count - 1 do
        begin
          E := TW11Expander(Changed[I]);
          if E.Expanded and (FExpandMode <> emMultiple) then
          begin
            { opened: the others close }
            for J := 0 to Exps.Count - 1 do
              if (Exps[J] <> E) and TW11Expander(Exps[J]).Expanded then
                TW11Expander(Exps[J]).Expanded := False;
          end
          else if not E.Expanded and (FExpandMode = emAtLeastOne) then
          begin
            { the last open one closed: it opens again }
            AnyOpen := False;
            for J := 0 to Exps.Count - 1 do
              if TW11Expander(Exps[J]).Expanded then AnyOpen := True;
            if not AnyOpen then E.Expanded := True;
          end;
        end;
      end;
    end;
    { what the accordion knows now }
    FKnown.Clear;
    FOpen.Size := Exps.Count;
    for I := 0 to Exps.Count - 1 do
    begin
      FKnown.Add(Exps[I]);
      FOpen[I] := TW11Expander(Exps[I]).Expanded;
    end;
  finally
    FSyncing := False;
  end;
  try
    for I := 0 to Changed.Count - 1 do
      ExpandedChanged(TW11Expander(Changed[I]));
  finally
    Changed.Free;
    Exps.Free;
  end;
end;

procedure TW11Accordion.Arrange(const R: TRect; Children: TList);
var
  I, Y, Room, OpenCount, Share, H: Integer;
  C: TControl;
  E: TW11Expander;
begin
  SyncExpanders(Children);
  Share := 0;
  if FFillOpen then
  begin
    { the height the closed expanders (at their header) and the other controls leave, shared by
      the open expanders }
    Room := R.Bottom - R.Top - FSpacing * (Children.Count - 1);
    OpenCount := 0;
    for I := 0 to Children.Count - 1 do
    begin
      C := TControl(Children[I]);
      if (C is TW11Expander) and TW11Expander(C).Expanded then
        Inc(OpenCount)
      else if C is TW11Expander then
        Dec(Room, TW11Expander(C).HeaderHeight)
      else
        Dec(Room, C.Height);
    end;
    if OpenCount > 0 then Share := Room div OpenCount;
  end;
  Y := R.Top;
  for I := 0 to Children.Count - 1 do
  begin
    C := TControl(Children[I]);
    H := C.Height;
    if (Share > 0) and (C is TW11Expander) and TW11Expander(C).Expanded then
    begin
      E := TW11Expander(C);
      if Share < E.HeaderHeight + Scale(48) then Share := E.HeaderHeight + Scale(48);
      { at rest it takes the share at once; while it animates it opens to it }
      if E.Height = E.ExpandedHeight then H := Share;
      E.ExpandedHeight := Share;
    end;
    PlaceChild(C, Rect(R.Left, Y, R.Right, Y + H));
    Inc(Y, H + FSpacing);
  end;
end;

function TW11Accordion.MeasureContent(Children: TList): TSize;
var
  I: Integer;
begin
  Result.cx := -1;
  Result.cy := 0;
  for I := 0 to Children.Count - 1 do
  begin
    Inc(Result.cy, TControl(Children[I]).Height);
    if I > 0 then Inc(Result.cy, FSpacing);
  end;
end;

end.
