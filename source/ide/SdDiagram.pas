{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDiagram;

{ D6 Studio - the Diagram tab of a Pascal page, beside Code and Design: boxes in layers, each below
  the boxes it links to, joined by lines that end in an arrow head at those. A box has a head (an
  icon, its name, the box that opens and closes it) and, while it is open, its members in
  compartments; a box of something outside (Foreign) is its name alone, in grey. A layer that is
  wider than the view goes on in a row below; every box starts closed. Zoom: the diagram is laid out
  again for the zoom (font, sizes and gaps scaled, lines 1 px) - the rows wrap at the window's width,
  so zoomed out a row holds more boxes, zoomed in fewer. Two pictures are built on it: the unit's
  classes, interfaces and records (ShowStructure: TCodeInsight.GetStructure's - a line to the
  ancestor and, dashed, to the interfaces a class implements, ending in a hollow triangle, UML's) and
  the units' uses (ShowUnits: SdUnitGraph's - a line to each unit a unit uses, dashed through the
  implementation's clause, in red through a circular reference, ending in an open arrow head). Both
  build their boxes through BeginBoxes ... EndBoxes. A double click or Enter on a box or a member
  goes to its declaration (OnGoto). Painted in one pass into a buffer, never erased. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, SdUI, SdCodeInsight, SdIcons, SdZoom, SdUnitGraph;

type
  { where a box or member is declared: FileName ('' the page's own file), Line, Col (1-based) }
  TSdDiagramGotoEvent = procedure(Sender: TObject; const FileName: string; Line, Col: Integer) of object;
  { the head of the lines at the boxes they link to: UML's hollow triangle (inheritance), an open
    arrow head (a dependency) }
  TSdDiagramArrow = (daTriangle, daArrow);

  TSdDiagramView = class(TSdScrollControl, ISdZoomView)
  private
    FBoxes: TList;            // TDiagramBox (owned), in the order they were added
    FOrder: TList;            // the boxes as laid out: by layer, then left to right (the keyboard's order)
    FEmptyText: string;       // what an empty diagram says ('': nothing)
    FArrow: TSdDiagramArrow;
    FLanes: Boolean;          // lines up and along, round the boxes through lanes (else straight, behind them)
    FSize: TPoint;            // the diagram's extent (at the zoom)
    FSel: TObject;            // the selected box (TDiagramBox), nil none
    FSelMember: Integer;      // ... its member, -1 the box itself
    FPrevSel: TObject;        // the box selected before a click chose another one (LinkPair)
    FKeepView: Boolean;       // BeginBoxes ... EndBoxes: what was shown stays
    FKeepOpen: TStringList;   // ... the open boxes' names
    FKeepBox, FKeepMember: string;   // ... the selection's
    FZoom: Integer;           // percent
    FWheelZoom: Integer;      // parts of wheel notches with the zoom key (UIWheelSteps)
    FCursors: TSdZoomCursors; // the pointer at the zoom
    FFitting: Boolean;        // ZoomFit tries zooms: the pointer is chosen once, at its end
    FFont, FBoldFont: TFont;  // Font at the zoom
    FIcon: Integer;           // the icons' size at the zoom
    FRowH, FHeadH: Integer;
    FLayoutWidth: Integer;    // the window width the boxes were laid out for
    FMaxLayer: Integer;       // the boxes' last layer (Measure)
    FTopSpace: Integer;       // the height of the controls aligned at the top (TopBarsHeight)
    FIconCache: array[TSdIcon] of HICON;   // PaintIcon at a zoom: IconList's icons made once (0: not yet)
    FIconCacheList: THandle;               // ... while IconList has this handle
    FPaintBuf: TBitmap;       // Paint draws on it (UIBufferDC), then copies the client to the screen
    FOnGoto: TSdDiagramGotoEvent;
    function S(V: Integer): Integer;
    function ExpandSize: Integer;
    procedure ClearBoxes;
    procedure NumberBoxes;
    procedure Layout;
    procedure Measure;
    procedure Arrange;
    procedure FreeIconCache;
    procedure LayoutKeeping(Box: TObject; const At: TPoint; OldZoom: Integer);
    function BoxNear(const P: TPoint): TObject;
    function Middle: TPoint;
    function Place(WrapRight, MaxLayer: Integer): Integer;
    function Route(Rows: Integer): Integer;
    procedure SetZoom(Value: Integer; const Anchor: TPoint);
    procedure StepZoom(Delta: Integer; const Anchor: TPoint);
    procedure SetOpen(Box: TObject; Value: Boolean);
    procedure ScrollBy(DX, DY: Integer);
    procedure HitTest(X, Y: Integer; out Box: TObject; out Member: Integer; out OnButton: Boolean);
    procedure Select(Box: TObject; Member: Integer);
    procedure MakeVisible;
    procedure GotoSelected;
    procedure MoveSelection(Delta: Integer);
    function ButtonRect(Box: TObject): TRect;
    function LinkEnd(Base: TObject): Integer;
    procedure PaintIcon(DC: HDC; Icon: TSdIcon; X, Y: Integer);
    procedure PaintBox(DC: HDC; Box: TObject);
    procedure PaintLinks(DC: HDC; Pass: Integer; const View: TRect);
    function TopBarsHeight: Integer;
    procedure PaintControlsGround(DC: HDC);
    procedure WMGetDlgCode(var Message: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure WMLButtonDblClk(var Message: TWMLButtonDblClk); message WM_LBUTTONDBLCLK;
    procedure WMSetFocus(var Message: TWMSetFocus); message WM_SETFOCUS;
    procedure WMKillFocus(var Message: TWMKillFocus); message WM_KILLFOCUS;
    procedure WMSetCursor(var Message: TWMSetCursor); message WM_SETCURSOR;
    procedure CMFontChanged(var Message: TMessage); message CM_FONTCHANGED;
    procedure PointerAgain;
  protected
    function ContentSize: TPoint; override;      // FSize
    function LineSize: Integer; override;        // a row
    procedure EraseGround(DC: HDC); override;
    procedure CreateParams(var Params: TCreateParams); override;
    procedure AlignControls(AControl: TControl; var Rect: TRect); override;
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { The boxes made anew: BeginBoxes, then AddBox for each (its index the result), AddMember to its
      compartments (0, 1, 2 from the top; a box's members in the order of their compartments), AddLink
      from a box to each it links to (the line's arrow head at Base; Dashed, Marked - in red), and
      EndBoxes lays them out. KeepView: the same picture again - the open boxes, the selection (by
      their names), the zoom and the scroll positions stay; else it starts closed at 100 %, at the top.
      Lanes: the lines run up and along, a line to a base further up than the row above round the boxes
      through a lane at the left edge (few, long lines: a class hierarchy); else each goes straight from
      its box to its base, behind the boxes it passes (many: the units' uses). The chosen box's lines are
      drawn over the others, in the selection's colour }
    procedure BeginBoxes(KeepView: Boolean; Arrow: TSdDiagramArrow; Lanes: Boolean; const EmptyText: string);
    function AddBox(const AName, AKind: string; AIcon: TSdIcon; Foreign: Boolean; const AFileName: string;
      Line, Col: Integer; Marked: Boolean = False): Integer;
    procedure AddMember(Box: Integer; Compartment: Integer; const ACaption, APlain: string; AIcon: TSdIcon;
      const AFileName: string; Line, Col: Integer);
    procedure AddLink(Box, Base: Integer; Dashed: Boolean; Marked: Boolean = False);
    procedure EndBoxes;
    { the unit's classes, interfaces and records (TCodeInsight.GetStructure; the caller keeps it) }
    procedure ShowStructure(Root: TCIStructNode; const AUnitName: string; KeepView: Boolean);
    { the units' uses (SdUnitGraph): a project's file (Focus.IsProject) - every unit of the project
      and the units it uses; a unit - Focus, the units it uses and those that use it. Foreign: the
      units the graph does not follow (Delphi's) as boxes of their names, else left out }
    procedure ShowUnits(Graph: TUnitGraph; Focus: TUnitNode; Foreign, KeepView: Boolean);
    { the two boxes a command about a link of the box clicked last asks for: that box and the member
      chosen in it (its plain text); else the box chosen before it and that box. False: none }
    function LinkPair(out FromName, ToName: string): Boolean;
    { the Diagram tab's tool bar (the main form's actions): every box open or closed; a step of
      the zoom, the view's middle staying where it is; Reset - 100 %, every box closed, the top }
    procedure ExpandAll(Value: Boolean);
    procedure ZoomIn;
    procedure ZoomOut;
    procedure ResetView;
    function CanExpand: Boolean;      // a closed box has members
    function CanCollapse: Boolean;    // a box is open
    function CanZoomIn: Boolean;
    function CanZoomOut: Boolean;
    { ISdZoomView: the zoom bar, View | Zoom; steps of 5 % (SdZoom), Fit the whole diagram in view }
    function ZoomPercent: Integer;
    function CanZoom(Delta: Integer): Boolean;
    procedure ZoomStep(Delta: Integer; AtPoint: Boolean; const At: TPoint);
    procedure ZoomTo(Percent: Integer);
    function CanZoomFit: Boolean;
    procedure ZoomFit;
    { test mode: count|selected|scroll x,y|size w x h|zoom|open boxes; Boxes: one line per box,
      name|kind|open|left,top,right,bottom (client)|its box's middle x,y|links (~ dashed, ! marked)|member@top,...; }
    function StateText: string;
    procedure BoxesText(List: TStrings);
    property Zoom: Integer read FZoom;
    property PopupMenu;
    property OnGoto: TSdDiagramGotoEvent read FOnGoto write FOnGoto;
  end;

implementation

uses
  Math, CommCtrl, SdCodeExplorer, SdProject;

const
  { the sizes at 100 % (S scales them) }
  Margin = 16;                // around the diagram
  ColGap = 24;                // between two boxes of a row
  RowGap = 60;                // between two rows: the lines run there
  BusTop = 8;                 // the first line above a row ...
  BusStep = 5;                // ... and the next ones (one per base the row's boxes have)
  BusCount = 5;
  BelowTop = 6;               // the first line below a row, under the arrow heads ...
  BelowCount = 3;             // ... and the next ones, BusStep apart
  LaneStep = 6;               // the lanes at the left edge, for lines that pass rows
  LaneGap = 6;                // between the last lane and the boxes
  MinBoxWidth = 120;
  MaxBoxWidth = 420;
  Pad = 6;                    // the text's distance from a box's edge
  IconGap = 4;                // between an icon and its text
  CompPad = 3;                // above and below the rows of a compartment
  ArrowLen = 8;               // the arrow head at a base's box
  ArrowHalf = 5;
  BoxSize = 9;                // the box that opens and closes a box
  DashOn = 4;                 // the dashes of a dashed line (1 px at every zoom)
  DashOff = 3;
  FadePercent = 30;           // the other lines' colour while a box is chosen (straight lines: many of them)
  MinZoom = 5;                // SdZoom's steps of 5 %; a fitted zoom may lie between them
  MaxZoom = 400;

type
  TDiagramControl = class(TControl);    // its protected Color

  { the line from a box to one of its bases (TSdDiagramView.Route) }
  TRoute = record
    Bus: Integer;             // the y of its stretch above the box's row
    Long: Boolean;            // the base is not in the row just above: through a lane
    Lane: Integer;            // ... the lane's x
    Below: Integer;           // ... the y of its stretch below the base's row
  end;

  TDiagramMember = class
  public
    Caption, Plain: string;
    Icon: TSdIcon;
    Comp: Integer;            // its compartment
    FileName: string;         // where it is declared ('': the page's file)
    Line, Col: Integer;
    Top: Integer;             // relative to its box
  end;

  TDiagramBox = class
  public
    Name: string;
    Kind: string;             // what it is, for the tests' text
    Icon: TSdIcon;
    Foreign: Boolean;         // of something outside: its name alone, in grey
    Marked: Boolean;          // its border in red
    FileName: string;         // where it is declared ('': the page's file)
    Line, Col: Integer;
    Open: Boolean;            // its members are shown
    BaseBoxes: TList;         // the boxes it links to, in the order of AddLink
    Dashed, LinkMarked: array of Boolean;   // ... each line's look
    Routes: array of TRoute;  // ... the line to each of them
    Row: Integer;             // the row it stands in
    Members: TList;           // TDiagramMember (owned)
    Seps: array of Integer;   // the lines above the compartments, relative to the box
    Layer: Integer;           // -1 not known yet, -2 being found (a cycle)
    Seq: Integer;             // the order of first appearance
    Want: Integer;            // the left edge it would like: centred under its bases
    R: TRect;                 // in the diagram's coordinates
    constructor Create;
    destructor Destroy; override;
    function HasButton: Boolean;
    function Shown: Boolean;  // its members are in view
    function Center: Integer;
  end;

constructor TDiagramBox.Create;
begin
  inherited Create;
  BaseBoxes := TList.Create;
  Members := TList.Create;
  Layer := -1;
end;

destructor TDiagramBox.Destroy;
var
  I: Integer;
begin
  for I := 0 to Members.Count - 1 do TObject(Members[I]).Free;
  Members.Free;
  BaseBoxes.Free;
  inherited;
end;

function TDiagramBox.HasButton: Boolean;
begin
  Result := not Foreign and (Members.Count > 0);
end;

function TDiagramBox.Shown: Boolean;
begin
  Result := Open and (Members.Count > 0);
end;

function TDiagramBox.Center: Integer;
begin
  Result := (R.Left + R.Right) div 2;
end;

function LayerOf(B: TDiagramBox): Integer;
var
  I: Integer;
begin
  if B.Layer = -2 then
  begin
    Result := 0;
    Exit;
  end;
  if B.Layer < 0 then
  begin
    B.Layer := -2;
    Result := 0;
    for I := 0 to B.BaseBoxes.Count - 1 do
      Result := Max(Result, LayerOf(TDiagramBox(B.BaseBoxes[I])) + 1);
    B.Layer := Result;
  end;
  Result := B.Layer;
end;

function CompareWant(A, B: Pointer): Integer;
begin
  Result := TDiagramBox(A).Want - TDiagramBox(B).Want;
  if Result = 0 then Result := TDiagramBox(A).Seq - TDiagramBox(B).Seq;
end;

{ a class member's compartment: 0 fields, 1 methods, 2 properties }
function Compartment(Kind: TCIKind): Integer;
begin
  case Kind of
    ckProcedure, ckFunction, ckConstructor, ckDestructor: Result := 1;
    ckProperty: Result := 2;
  else
    Result := 0;
  end;
end;

function KindName(Kind: TCIKind): string;
begin
  case Kind of
    ckClass: Result := 'class';
    ckInterface: Result := 'interface';
    ckRecord: Result := 'record';
  else
    Result := 'other';
  end;
end;

{ a line along x (Vertical: along y) from A to B (either order), dashed or not }
procedure EdgeLine(DC: HDC; Vertical: Boolean; Fixed, A, B: Integer; Color: TColor; Dashed: Boolean);
var
  P, E: Integer;
begin
  if A > B then
  begin
    P := A;
    A := B;
    B := P;
  end;
  Inc(B);
  P := A;
  while P < B do
  begin
    if Dashed then E := Min(P + DashOn, B) else E := B;
    if Vertical then UIVLine(DC, Fixed, P, E, Color) else UIHLine(DC, P, E, Fixed, Color);
    P := E + DashOff;
  end;
end;

{ ---------------------------------------------------------------- TSdDiagramView }

constructor TSdDiagramView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle - [csAcceptsControls, csSetCaption] + [csOpaque];
  TabStop := True;
  InitIcons;
  FBoxes := TList.Create;
  FOrder := TList.Create;
  FKeepOpen := TStringList.Create;
  FFont := TFont.Create;
  FBoldFont := TFont.Create;
  FZoom := 100;
  FSelMember := -1;
  FCursors := TSdZoomCursors.Create;
end;

destructor TSdDiagramView.Destroy;
begin
  ClearBoxes;
  FreeIconCache;
  FreeAndNil(FPaintBuf);
  FreeAndNil(FOrder);
  FreeAndNil(FBoxes);
  FreeAndNil(FKeepOpen);
  FreeAndNil(FBoldFont);
  FreeAndNil(FFont);
  FreeAndNil(FCursors);
  inherited;
end;

{ a resize lays the boxes out again and repaints all of it (Resize): no CS_HREDRAW/CS_VREDRAW,
  nothing erased. No border: the page's frame is around it and its bar (SdPageBar); the controls
  on it are not painted over }
procedure TSdDiagramView.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  Params.Style := Params.Style or WS_CLIPCHILDREN;
end;

{ the controls aligned at the top lie over the diagram: the boxes start below them, and scroll
  under them }
function TSdDiagramView.TopBarsHeight: Integer;
var
  I: Integer;
  C: TControl;
begin
  Result := 0;
  for I := 0 to ControlCount - 1 do
  begin
    C := Controls[I];
    if C.Visible and (C.Align = alTop) then Result := Max(Result, C.Top + C.Height);
  end;
end;

procedure TSdDiagramView.AlignControls(AControl: TControl; var Rect: TRect);
begin
  inherited AlignControls(AControl, Rect);
  if TopBarsHeight = FTopSpace then Exit;
  FTopSpace := TopBarsHeight;
  if FBoxes.Count > 0 then Layout;
  UpdateScrollBars;
  Invalidate;
end;

{ a flat tool bar on the diagram takes its ground from its parent (DrawThemeParentBackground:
  WM_ERASEBKGND, then WM_PRINTCLIENT into the bar's DC): the controls' own colour under them }
procedure TSdDiagramView.PaintControlsGround(DC: HDC);
var
  I: Integer;
  C: TControl;
begin
  for I := 0 to ControlCount - 1 do
  begin
    C := Controls[I];
    if C.Visible then UIFill(DC, C.BoundsRect, TDiagramControl(C).Color);
  end;
end;

{ a size at the zoom }
function TSdDiagramView.S(V: Integer): Integer;
begin
  Result := Max(1, MulDiv(V, FZoom, 100));
end;

function TSdDiagramView.ExpandSize: Integer;
begin
  Result := Max(7, S(BoxSize)) or 1;      // a plus to see also when zoomed out
end;

procedure TSdDiagramView.ClearBoxes;
var
  I: Integer;
begin
  if FBoxes = nil then Exit;
  for I := 0 to FBoxes.Count - 1 do TObject(FBoxes[I]).Free;
  FBoxes.Clear;
  FOrder.Clear;
  FSel := nil;
  FPrevSel := nil;
  FSelMember := -1;
end;

{ --- the boxes made --- }

procedure TSdDiagramView.BeginBoxes(KeepView: Boolean; Arrow: TSdDiagramArrow; Lanes: Boolean; const EmptyText: string);
var
  I: Integer;
  B: TDiagramBox;
begin
  FKeepView := KeepView;
  FKeepOpen.Clear;
  FKeepBox := '';
  FKeepMember := '';
  if KeepView then
  begin
    for I := 0 to FBoxes.Count - 1 do
      if TDiagramBox(FBoxes[I]).Open then FKeepOpen.Add(TDiagramBox(FBoxes[I]).Name);
    if FSel <> nil then
    begin
      B := TDiagramBox(FSel);
      FKeepBox := B.Name;
      if FSelMember >= 0 then FKeepMember := TDiagramMember(B.Members[FSelMember]).Caption;
    end;
  end
  else
  begin
    FZoom := 100;
    PointerAgain;
  end;
  ClearBoxes;
  FArrow := Arrow;
  FLanes := Lanes;
  FEmptyText := EmptyText;
end;

function TSdDiagramView.AddBox(const AName, AKind: string; AIcon: TSdIcon; Foreign: Boolean; const AFileName: string;
  Line, Col: Integer; Marked: Boolean): Integer;
var
  B: TDiagramBox;
begin
  B := TDiagramBox.Create;
  Result := FBoxes.Add(B);
  B.Name := AName;
  B.Kind := AKind;
  B.Icon := AIcon;
  B.Foreign := Foreign;
  B.Marked := Marked;
  B.FileName := AFileName;
  B.Line := Line;
  B.Col := Col;
  B.Open := FKeepOpen.IndexOf(AName) >= 0;
end;

procedure TSdDiagramView.AddMember(Box: Integer; Compartment: Integer; const ACaption, APlain: string; AIcon: TSdIcon;
  const AFileName: string; Line, Col: Integer);
var
  M: TDiagramMember;
begin
  M := TDiagramMember.Create;
  TDiagramBox(FBoxes[Box]).Members.Add(M);
  M.Caption := ACaption;
  M.Plain := APlain;
  M.Icon := AIcon;
  M.Comp := Compartment;
  M.FileName := AFileName;
  M.Line := Line;
  M.Col := Col;
end;

procedure TSdDiagramView.AddLink(Box, Base: Integer; Dashed, Marked: Boolean);
var
  B: TDiagramBox;
  N: Integer;
begin
  if Box = Base then Exit;
  B := TDiagramBox(FBoxes[Box]);
  B.BaseBoxes.Add(FBoxes[Base]);
  N := B.BaseBoxes.Count;
  SetLength(B.Dashed, N);
  SetLength(B.LinkMarked, N);
  B.Dashed[N - 1] := Dashed;
  B.LinkMarked[N - 1] := Marked;
end;

{ the order in which the boxes first appear: each box after the boxes of something outside it links
  to, those of the others where they were added (CompareWant's ties) }
procedure TSdDiagramView.NumberBoxes;
var
  I, K, Seq: Integer;
  B, Base: TDiagramBox;
begin
  for I := 0 to FBoxes.Count - 1 do TDiagramBox(FBoxes[I]).Seq := -1;
  Seq := 0;
  for I := 0 to FBoxes.Count - 1 do
  begin
    B := TDiagramBox(FBoxes[I]);
    if B.Foreign then Continue;
    for K := 0 to B.BaseBoxes.Count - 1 do
    begin
      Base := TDiagramBox(B.BaseBoxes[K]);
      if Base.Foreign and (Base.Seq < 0) then
      begin
        Base.Seq := Seq;
        Inc(Seq);
      end;
    end;
    B.Seq := Seq;
    Inc(Seq);
  end;
  for I := 0 to FBoxes.Count - 1 do
    if TDiagramBox(FBoxes[I]).Seq < 0 then
    begin
      TDiagramBox(FBoxes[I]).Seq := Seq;
      Inc(Seq);
    end;
end;

procedure TSdDiagramView.EndBoxes;
var
  I, J: Integer;
  B: TDiagramBox;
begin
  NumberBoxes;
  Layout;
  if not FKeepView then FOrigin := Point(0, 0);
  if FKeepBox <> '' then
    for I := 0 to FOrder.Count - 1 do
    begin
      B := TDiagramBox(FOrder[I]);
      if B.Name <> FKeepBox then Continue;
      FSel := B;
      if B.Shown then
        for J := 0 to B.Members.Count - 1 do
          if TDiagramMember(B.Members[J]).Caption = FKeepMember then
          begin
            FSelMember := J;
            Break;
          end;
      Break;
    end;
  FKeepOpen.Clear;
  UpdateScrollBars;
  Invalidate;
end;

{ the classes, interfaces and records of the structure's categories (Classes, Types ...), each with
  its members by compartment in the order of the source; a line to each base - its ancestor first,
  then its interfaces (a class's dashed) -, a base declared in another unit a box of its name }
procedure TSdDiagramView.ShowStructure(Root: TCIStructNode; const AUnitName: string; KeepView: Boolean);
var
  Nodes: TList;
  I, J, K, C, Box, Base: Integer;
  N: TCIStructNode;
  Bases: TStringList;
  Name: string;

  function BoxOf(const AName: string): Integer;
  var
    Q: Integer;
  begin
    for Q := 0 to FBoxes.Count - 1 do
      if SameText(TDiagramBox(FBoxes[Q]).Name, AName) then
      begin
        Result := Q;
        Exit;
      end;
    Result := -1;
  end;

begin
  BeginBoxes(KeepView, daTriangle, True, '');
  if AUnitName <> '' then FEmptyText := 'There are no classes, interfaces or records in ' + AUnitName + '.';
  Nodes := TList.Create;
  Bases := TStringList.Create;
  try
    if Root <> nil then
      for I := 0 to Root.Count - 1 do
        for J := 0 to Root[I].Count - 1 do
          if Root[I][J].Kind in [ckClass, ckInterface, ckRecord] then Nodes.Add(Root[I][J]);
    for I := 0 to Nodes.Count - 1 do
    begin
      N := TCIStructNode(Nodes[I]);
      if N.Plain <> '' then Name := N.Plain else Name := N.Caption;
      Box := AddBox(Name, KindName(N.Kind), KindIcon(N.Kind), False, '', N.Line, N.Col);
      for C := 0 to 2 do
        for K := 0 to N.Count - 1 do
          if Compartment(N[K].Kind) = C then
          begin
            if N[K].Plain <> '' then Name := N[K].Plain else Name := N[K].Caption;
            AddMember(Box, C, N[K].Caption, Name, KindIcon(N[K].Kind), '', N[K].Line, N[K].Col);
          end;
    end;
    for I := 0 to Nodes.Count - 1 do
    begin
      N := TCIStructNode(Nodes[I]);
      Bases.CommaText := N.Ancestors;
      for K := 0 to Bases.Count - 1 do
      begin
        Name := Bases[K];
        { Unit1.TFoo within Unit1 is TFoo }
        J := LastDelimiter('.', Name);
        if (J > 0) and SameText(Copy(Name, 1, J - 1), AUnitName) then Name := Copy(Name, J + 1, MaxInt);
        Base := BoxOf(Name);
        if Base < 0 then Base := AddBox(Name, KindName(ckUnknown), iiUnit, True, '', 0, 0);
        AddLink(I, Base, (K > 0) and (N.Kind = ckClass));
      end;
    end;
  finally
    Bases.Free;
    Nodes.Free;
  end;
  EndBoxes;
end;

{ the units shown: a project's - every unit it reaches, a line for each use between them -, else Focus
  and its neighbours, a line for each of Focus's uses and for each use of Focus, Focus chosen when
  nothing else is; a box each, its uses as two compartments (the interface's, the implementation's) }
procedure TSdDiagramView.ShowUnits(Graph: TUnitGraph; Focus: TUnitNode; Foreign, KeepView: Boolean);
var
  Shown, Roots, Reached: TList;
  BoxIdx: TStringList;
  I, K, Box: Integer;
  N: TUnitNode;
  U: TUnitUse;
  Kind: string;
  Icon: TSdIcon;

  procedure Take(Node: TUnitNode);
  begin
    if (Node <> nil) and (Shown.IndexOf(Node) < 0) and (Foreign or Node.Followed or Node.IsProject) then
      Shown.Add(Node);
  end;

begin
  BeginBoxes(KeepView, daArrow, False, '');
  if (Focus <> nil) and Focus.IsProject then FEmptyText := Format('%s has no units.', [Focus.Name])
  else if Focus <> nil then FEmptyText := Format('%s uses no unit, and no unit of the project uses it.', [Focus.Name]);
  Shown := TList.Create;
  Roots := TList.Create;
  Reached := TList.Create;
  BoxIdx := TStringList.Create;
  try
    if (Graph <> nil) and (Focus <> nil) then
    begin
      { what Focus reaches, its uses found }
      Roots.Add(Focus);
      Graph.Reach(Roots, nil, nil, Reached);
      if Focus.IsProject then
        for I := 0 to Reached.Count - 1 do Take(TUnitNode(Reached[I]))
      else
      begin
        Take(Focus);
        for K := 0 to Focus.UsesList.Count - 1 do Take(TUnitUse(Focus.UsesList[K]).Target);
        for I := 0 to Graph.Count - 1 do
          for K := 0 to Graph[I].UsesList.Count - 1 do
            if TUnitUse(Graph[I].UsesList[K]).Target = Focus then Take(Graph[I]);
      end;
      { alone, a unit shows nothing to say }
      if Shown.Count = 1 then Shown.Clear;
    end;
    for I := 0 to Shown.Count - 1 do
    begin
      N := TUnitNode(Shown[I]);
      if N.IsProject then
      begin
        if IsPackageFile(N.FileName) then Kind := 'package' else Kind := 'program';
        Icon := iiProject;
      end
      else
      begin
        Kind := 'unit';
        Icon := iiUnit;
      end;
      Box := AddBox(N.Name, Kind, Icon, not (N.Followed or N.IsProject), N.FileName, 1, 1, N.Cyclic);
      BoxIdx.AddObject(N.Name, TObject(Box));
      if not N.Followed then Continue;
      for K := 0 to N.UsesList.Count - 1 do
      begin
        U := TUnitUse(N.UsesList[K]);
        AddMember(Box, Ord(U.Impl), U.Name, U.Name, iiUses, N.FileName, U.Line, U.Col);
      end;
    end;
    BoxIdx.Sorted := True;
    for I := 0 to Shown.Count - 1 do
    begin
      N := TUnitNode(Shown[I]);
      for K := 0 to N.UsesList.Count - 1 do
      begin
        U := TUnitUse(N.UsesList[K]);
        if (U.Target <> nil) and (Focus.IsProject or (N = Focus) or (U.Target = Focus)) and
          BoxIdx.Find(U.Target.Name, Box) then
          AddLink(I, Integer(BoxIdx.Objects[Box]), U.Impl, U.Cyclic);
      end;
    end;
    if (Focus <> nil) and not Focus.IsProject and (FKeepBox = '') then FKeepBox := Focus.Name;
  finally
    BoxIdx.Free;
    Reached.Free;
    Roots.Free;
    Shown.Free;
  end;
  EndBoxes;
  MakeVisible;
end;

function TSdDiagramView.LinkPair(out FromName, ToName: string): Boolean;
var
  B: TDiagramBox;
begin
  Result := False;
  FromName := '';
  ToName := '';
  if FSel = nil then Exit;
  B := TDiagramBox(FSel);
  if FSelMember >= 0 then
  begin
    FromName := B.Name;
    ToName := TDiagramMember(B.Members[FSelMember]).Plain;
  end
  else if (FPrevSel <> nil) and (FPrevSel <> FSel) and (FBoxes.IndexOf(FPrevSel) >= 0) then
  begin
    FromName := TDiagramBox(FPrevSel).Name;
    ToName := B.Name;
  end;
  Result := (FromName <> '') and (ToName <> '');
end;
{ the boxes' sizes at the zoom and their layers (Measure), then their places and the lines between
  them for the window's width (Arrange) }
procedure TSdDiagramView.Layout;
begin
  Measure;
  Arrange;
end;

{ the boxes' sizes at the zoom and their layers (a box below all of its bases); a new width of the
  window leaves them as they are (Resize: Arrange alone) }
procedure TSdDiagramView.Measure;
var
  DC: HDC;
  OldFont: HFONT;
  TM: TTextMetric;
  I, J, L, MaxLayer, W, H: Integer;
  B: TDiagramBox;
  M: TDiagramMember;
  Layer: TList;
begin
  FFont.Assign(Font);
  FFont.Height := MulDiv(Font.Height, FZoom, 100);
  FBoldFont.Assign(FFont);
  FBoldFont.Style := [fsBold];
  FIcon := S(16);
  DC := CreateCompatibleDC(0);
  try
    OldFont := SelectObject(DC, FFont.Handle);
    GetTextMetrics(DC, TM);
    FRowH := Max(FIcon, TM.tmHeight) + S(4);
    FHeadH := Max(FIcon, TM.tmHeight) + S(8);
    { the sizes }
    for I := 0 to FBoxes.Count - 1 do
    begin
      B := TDiagramBox(FBoxes[I]);
      SelectObject(DC, FBoldFont.Handle);
      W := S(Pad) + UITextWidth(DC, B.Name) + S(Pad);
      if not B.Foreign then Inc(W, FIcon + S(IconGap));
      if B.HasButton then Inc(W, S(IconGap) + ExpandSize);
      SelectObject(DC, FFont.Handle);
      H := FHeadH;
      SetLength(B.Seps, 0);
      if B.Shown then
      begin
        L := -1;
        for J := 0 to B.Members.Count - 1 do
        begin
          M := TDiagramMember(B.Members[J]);
          if M.Comp <> L then
          begin
            if L >= 0 then Inc(H, S(CompPad));
            L := M.Comp;
            SetLength(B.Seps, Length(B.Seps) + 1);   // three at most
            B.Seps[High(B.Seps)] := H;
            Inc(H, 1 + S(CompPad));
          end;
          M.Top := H;
          Inc(H, FRowH);
          W := Max(W, S(Pad) + FIcon + S(IconGap) + UITextWidth(DC, M.Caption) + S(Pad));
        end;
        Inc(H, S(CompPad));
      end
      else if not B.Foreign and (B.Members.Count = 0) then
      begin
        { a box without members: one empty compartment, as UML draws an empty class }
        SetLength(B.Seps, 1);
        B.Seps[0] := H;
        Inc(H, 1 + 2 * S(CompPad));
      end;
      W := Min(S(MaxBoxWidth), Max(S(MinBoxWidth), W));
      B.R := Rect(0, 0, W, H);
      B.Layer := -1;
    end;
    SelectObject(DC, OldFont);
  finally
    DeleteDC(DC);
  end;
  MaxLayer := 0;
  for I := 0 to FBoxes.Count - 1 do MaxLayer := Max(MaxLayer, LayerOf(TDiagramBox(FBoxes[I])));
  { a box with neither ancestors nor descendants here comes after the hierarchy, in rows of its
    own: the hierarchy stays together at the top }
  if MaxLayer > 0 then
  begin
    Layer := TList.Create;
    try
      for I := 0 to FBoxes.Count - 1 do
      begin
        B := TDiagramBox(FBoxes[I]);
        for J := 0 to B.BaseBoxes.Count - 1 do
          if Layer.IndexOf(B.BaseBoxes[J]) < 0 then Layer.Add(B.BaseBoxes[J]);
      end;
      for I := 0 to FBoxes.Count - 1 do
      begin
        B := TDiagramBox(FBoxes[I]);
        if (B.BaseBoxes.Count = 0) and (Layer.IndexOf(B) < 0) then B.Layer := MaxLayer + 1;
      end;
      Inc(MaxLayer);
    finally
      Layer.Free;
    end;
  end;
  FMaxLayer := MaxLayer;
end;

{ the measured boxes in their places (Place) and the lines between them (Route), for the window's
  width }
procedure TSdDiagramView.Arrange;
var
  WrapRight, Pass, Shift: Integer;
begin
  FOrder.Clear;
  if HandleAllocated then FLayoutWidth := Width else FLayoutWidth := 0;
  { the rows wrap at the window's width at every zoom: zoomed out a row holds more boxes }
  if FLayoutWidth > 0 then WrapRight := FLayoutWidth - GetSystemMetrics(SM_CXVSCROLL) - S(Margin)
  else WrapRight := 800;
  { placed twice when lanes are needed: again in the width they leave }
  for Pass := 0 to 1 do
  begin
    Shift := Route(Place(WrapRight, FMaxLayer));
    { lanes that would leave less than half of the width: the rows keep it, the diagram grows wider }
    if (Shift = 0) or (Shift > WrapRight div 2) then Break;
    WrapRight := Max(S(Margin + MinBoxWidth), WrapRight - Shift);
  end;
end;

{ Layout, Box (when it is laid out) staying where it is in the window: its point under At (a
  client point) under At again, that point's offset in the box scaled from OldZoom, the zoom Box
  was laid out at, to FZoom }
procedure TSdDiagramView.LayoutKeeping(Box: TObject; const At: TPoint; OldZoom: Integer);
var
  B: TDiagramBox;
  Off: TPoint;
begin
  B := TDiagramBox(Box);
  if B <> nil then
    Off := Point(MulDiv(FOrigin.X + At.X - B.R.Left, FZoom, OldZoom),
      MulDiv(FOrigin.Y + At.Y - B.R.Top, FZoom, OldZoom));
  Layout;
  if B <> nil then FOrigin := Point(B.R.Left + Off.X - At.X, B.R.Top + Off.Y - At.Y);
  UpdateScrollBars;
  Invalidate;
end;

{ the box under P (diagram coordinates), else the nearest one; nil: no box laid out }
function TSdDiagramView.BoxNear(const P: TPoint): TObject;
var
  I, D, Best: Integer;
  R: TRect;
begin
  Result := nil;
  Best := MaxInt;
  for I := 0 to FOrder.Count - 1 do
  begin
    R := TDiagramBox(FOrder[I]).R;
    { how far P lies outside R (0: inside), each axis's distance added }
    D := Max(0, Max(R.Left - P.X, P.X - R.Right)) + Max(0, Max(R.Top - P.Y, P.Y - R.Bottom));
    if D < Best then
    begin
      Best := D;
      Result := FOrder[I];
      if D = 0 then Exit;
    end;
  end;
end;

{ the client's middle: the point a zoom without a pointer keeps }
function TSdDiagramView.Middle: TPoint;
begin
  Result := Point(ClientWidth div 2, ClientHeight div 2);
end;

{ the boxes in their places, layer after layer, each as near as it can be under the middle of its
  bases, a row full at WrapRight going on in a row below; the number of rows }
function TSdDiagramView.Place(WrapRight, MaxLayer: Integer): Integer;
var
  I, K, L, W, H, Y, X, RowTop, RowH: Integer;
  B: TDiagramBox;
  Layer: TList;
  First: Boolean;
begin
  FOrder.Clear;
  FSize := Point(0, 0);
  Y := S(Margin) + FTopSpace;
  Result := 0;
  Layer := TList.Create;
  try
    for L := 0 to MaxLayer do
    begin
      Layer.Clear;
      for I := 0 to FBoxes.Count - 1 do
      begin
        B := TDiagramBox(FBoxes[I]);
        if B.Layer <> L then Continue;
        B.Want := 0;
        if B.BaseBoxes.Count > 0 then
        begin
          for K := 0 to B.BaseBoxes.Count - 1 do Inc(B.Want, TDiagramBox(B.BaseBoxes[K]).Center);
          B.Want := B.Want div B.BaseBoxes.Count - (B.R.Right - B.R.Left) div 2;
        end;
        Layer.Add(B);
      end;
      if Layer.Count = 0 then Continue;
      Layer.Sort(CompareWant);
      X := S(Margin);
      RowTop := Y;
      RowH := 0;
      First := True;
      for I := 0 to Layer.Count - 1 do
      begin
        B := TDiagramBox(Layer[I]);
        W := B.R.Right - B.R.Left;
        H := B.R.Bottom - B.R.Top;
        X := Max(X, B.Want);
        if not First and (X + W > WrapRight) then
        begin
          RowTop := RowTop + RowH + S(RowGap);
          RowH := 0;
          Inc(Result);
          X := Max(S(Margin), B.Want);
          First := True;
        end;
        if First and (X + W > WrapRight) then X := Max(S(Margin), WrapRight - W);
        B.R := Rect(X, RowTop, X + W, RowTop + H);
        B.Row := Result;
        FOrder.Add(B);
        RowH := Max(RowH, H);
        FSize.X := Max(FSize.X, B.R.Right + S(Margin));
        Inc(X, W + S(ColGap));
        First := False;
      end;
      Y := RowTop + RowH + S(RowGap);
      Inc(Result);
    end;
    FSize.Y := Y - S(RowGap) + S(Margin);
  finally
    Layer.Free;
  end;
end;

{ The lines from each box to its bases. Up from the box's top to a line above its row (one height
  per base the row's boxes have), along it, up to the base's arrow head - when the base is in the
  row just above. A base further up is reached through a lane at the diagram's left edge, so that
  no line runs behind a box: along the line above the row to the base's lane, up the lane, along a
  line below the base's row (one height per base there) and up to the arrow head. Every line to a
  base shares its lane - they all end at its one arrow head -, and bases whose lanes' stretches do
  not meet share a lane; the boxes move right to make room for them (the result: by how much). }
function TSdDiagramView.Route(Rows: Integer): Integer;
var
  RowBottom: array of Integer;
  LaneEnd: array of Integer;
  SpanTop, SpanBottom, SpanBelow, SpanLane, Order: array of Integer;
  RowBases, LongBases: TList;
  I, J, K, N, Last, Lane, Lanes, Tmp, Q: Integer;
  B, Base: TDiagramBox;
begin
  Result := 0;
  Lanes := 0;
  SetLength(RowBottom, Rows + 1);
  for I := 0 to FOrder.Count - 1 do
  begin
    B := TDiagramBox(FOrder[I]);
    if (B.Row >= 0) and (B.Row <= Rows) then RowBottom[B.Row] := Max(RowBottom[B.Row], B.R.Bottom);
  end;
  RowBases := TList.Create;
  LongBases := TList.Create;
  try
    Last := -1;
    for I := 0 to FOrder.Count - 1 do
    begin
      B := TDiagramBox(FOrder[I]);
      if B.Row <> Last then RowBases.Clear;
      Last := B.Row;
      SetLength(B.Routes, B.BaseBoxes.Count);
      for J := 0 to B.BaseBoxes.Count - 1 do
      begin
        Base := TDiagramBox(B.BaseBoxes[J]);
        if RowBases.IndexOf(Base) < 0 then RowBases.Add(Base);
        B.Routes[J].Bus := B.R.Top - S(BusTop) - (RowBases.IndexOf(Base) mod BusCount) * S(BusStep);
        B.Routes[J].Long := FLanes and (Base.Row <> B.Row - 1);
        if not B.Routes[J].Long then Continue;
        { the line below the base's row: one height per base of that row reached so; the stretch of
          the base's lane: from there to the lowest line above a row it comes from }
        Q := LongBases.IndexOf(Base);
        if Q < 0 then
        begin
          Q := LongBases.Add(Base);
          N := 0;
          for K := 0 to Q - 1 do
            if TDiagramBox(LongBases[K]).Row = Base.Row then Inc(N);
          SetLength(SpanBelow, Q + 1);
          SetLength(SpanTop, Q + 1);
          SetLength(SpanBottom, Q + 1);
          SpanBelow[Q] := RowBottom[Max(0, Min(Rows, Base.Row))] + S(ArrowLen) + S(BelowTop) +
            (N mod BelowCount) * S(BusStep);
          SpanTop[Q] := SpanBelow[Q];
          SpanBottom[Q] := SpanBelow[Q];
        end;
        B.Routes[J].Below := SpanBelow[Q];
        SpanTop[Q] := Min(SpanTop[Q], B.Routes[J].Bus);
        SpanBottom[Q] := Max(SpanBottom[Q], B.Routes[J].Bus);
      end;
    end;
    { the lanes: the bases' stretches by their tops, each in the first lane that is free there }
    N := LongBases.Count;
    SetLength(Order, N);
    SetLength(SpanLane, N);
    for I := 0 to N - 1 do Order[I] := I;
    for I := 0 to N - 2 do
      for K := I + 1 to N - 1 do
        if SpanTop[Order[K]] < SpanTop[Order[I]] then
        begin
          Tmp := Order[I];
          Order[I] := Order[K];
          Order[K] := Tmp;
        end;
    for I := 0 to N - 1 do
    begin
      Q := Order[I];
      Lane := 0;
      while (Lane < Lanes) and (LaneEnd[Lane] + S(BusStep) > SpanTop[Q]) do Inc(Lane);
      if Lane = Lanes then
      begin
        Inc(Lanes);
        if Lanes > Length(LaneEnd) then SetLength(LaneEnd, 2 * Lanes);
      end;
      LaneEnd[Lane] := SpanBottom[Q];
      SpanLane[Q] := Lane;
    end;
    for I := 0 to FOrder.Count - 1 do
    begin
      B := TDiagramBox(FOrder[I]);
      for J := 0 to B.BaseBoxes.Count - 1 do
        if B.Routes[J].Long then
          B.Routes[J].Lane := S(Margin) + SpanLane[LongBases.IndexOf(B.BaseBoxes[J])] * S(LaneStep);
    end;
  finally
    LongBases.Free;
    RowBases.Free;
  end;
  if Lanes > 0 then
  begin
    Result := Lanes * S(LaneStep) + S(LaneGap);
    for I := 0 to FOrder.Count - 1 do OffsetRect(TDiagramBox(FOrder[I]).R, Result, 0);
    Inc(FSize.X, Result);
  end;
end;
{ --- open and closed boxes, the zoom --- }

procedure TSdDiagramView.SetOpen(Box: TObject; Value: Boolean);
var
  B: TDiagramBox;
begin
  B := TDiagramBox(Box);
  if (B = nil) or not B.HasButton or (B.Open = Value) then Exit;
  B.Open := Value;
  if (FSel = B) and not Value then FSelMember := -1;
  LayoutKeeping(B, Point(0, 0), FZoom);
end;

procedure TSdDiagramView.ExpandAll(Value: Boolean);
var
  I: Integer;
begin
  for I := 0 to FBoxes.Count - 1 do
    with TDiagramBox(FBoxes[I]) do
      if HasButton then Open := Value;
  if not Value then FSelMember := -1;
  LayoutKeeping(FSel, Point(0, 0), FZoom);
end;

function TSdDiagramView.CanExpand: Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to FBoxes.Count - 1 do
    with TDiagramBox(FBoxes[I]) do
      if HasButton and not Open then Exit;
  Result := False;
end;

function TSdDiagramView.CanCollapse: Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to FBoxes.Count - 1 do
    with TDiagramBox(FBoxes[I]) do
      if HasButton and Open then Exit;
  Result := False;
end;

{ the zoom, the boxes laid out again for it (the rows wrap at the window's width, so a box may
  go to another row); the box under Anchor (a client point) - else the nearest one - stays under
  it, the point of it at Anchor scaled with the box }
procedure TSdDiagramView.SetZoom(Value: Integer; const Anchor: TPoint);
var
  Keep: TObject;
  Old: Integer;
begin
  if Value < MinZoom then Value := MinZoom;
  if Value > MaxZoom then Value := MaxZoom;
  if Value = FZoom then Exit;
  Keep := BoxNear(Point(FOrigin.X + Anchor.X, FOrigin.Y + Anchor.Y));
  Old := FZoom;
  FZoom := Value;
  LayoutKeeping(Keep, Anchor, Old);
  if not FFitting then PointerAgain;
  ZoomChanged(Self);
end;

{ the pointer for the new zoom at once (SdZoom: Windows asks only when the mouse moves) }
procedure TSdDiagramView.PointerAgain;
begin
  if HandleAllocated then ChooseCursorAgain(Handle);
end;

{ the arrow at the zoom over all of the view (SdZoom's TSdZoomCursors); the scroll bars' and the
  controls' on it their own }
procedure TSdDiagramView.WMSetCursor(var Message: TWMSetCursor);
begin
  if (Message.CursorWnd = Handle) and (Message.HitTest = HTCLIENT) and (FZoom <> 100) then
  begin
    FCursors.Show(LoadCursor(0, IDC_ARROW), FZoom);
    Message.Result := 1;
  end
  else
    inherited;
end;

{ Delta steps of SdZoom's 5 % up (> 0) or down }
procedure TSdDiagramView.StepZoom(Delta: Integer; const Anchor: TPoint);
begin
  SetZoom(ZoomPercentStep(FZoom, Delta, MinZoom, MaxZoom), Anchor);
end;

procedure TSdDiagramView.ZoomIn;
begin
  StepZoom(1, Middle);
end;

procedure TSdDiagramView.ZoomOut;
begin
  StepZoom(-1, Middle);
end;

function TSdDiagramView.CanZoomIn: Boolean;
begin
  Result := CanZoom(1);
end;

function TSdDiagramView.CanZoomOut: Boolean;
begin
  Result := CanZoom(-1);
end;

function TSdDiagramView.ZoomPercent: Integer;
begin
  Result := FZoom;
end;

function TSdDiagramView.CanZoom(Delta: Integer): Boolean;
begin
  Result := CanStepZoom(FZoom, Delta, MinZoom, MaxZoom);
end;

procedure TSdDiagramView.ZoomStep(Delta: Integer; AtPoint: Boolean; const At: TPoint);
begin
  if AtPoint then StepZoom(Delta, ScreenToClient(At))
  else StepZoom(Delta, Middle);
end;

procedure TSdDiagramView.ZoomTo(Percent: Integer);
begin
  SetZoom(Percent, Middle);
end;

{ a diagram has a Fit (an empty one keeps its zoom) }
function TSdDiagramView.CanZoomFit: Boolean;
begin
  Result := True;
end;

{ the whole diagram in the window, the top left in view: the largest zoom at which it fits, found
  by halving the range - the rows wrap anew at each zoom, so its size does not scale with it. The
  window without scroll bars: a diagram that fits shows none }
procedure TSdDiagramView.ZoomFit;
var
  Lo, Hi, Mid, CW, CH: Integer;
begin
  if (FBoxes.Count = 0) or (FSize.X <= 0) or (FSize.Y <= 0) then Exit;
  CW := Width;
  CH := Height;                 // FSize.Y counts FTopSpace
  Lo := MinZoom;
  Hi := MaxZoom;
  FFitting := True;
  try
    while Lo < Hi do
    begin
      Mid := (Lo + Hi + 1) div 2;
      SetZoom(Mid, Point(0, 0));
      if (FSize.X <= CW) and (FSize.Y <= CH) then Lo := Mid else Hi := Mid - 1;
    end;
    SetZoom(Lo, Point(0, 0));
  finally
    FFitting := False;
  end;
  ScrollTo(0, 0);
  PointerAgain;
end;

procedure TSdDiagramView.ResetView;
var
  I: Integer;
begin
  FZoom := 100;
  for I := 0 to FBoxes.Count - 1 do TDiagramBox(FBoxes[I]).Open := False;
  FSel := nil;
  FSelMember := -1;
  FOrigin := Point(0, 0);
  Layout;
  UpdateScrollBars;
  Invalidate;
  PointerAgain;
  ZoomChanged(Self);
end;

{ --- scrolling --- }

function TSdDiagramView.ContentSize: TPoint;
begin
  Result := FSize;
end;

function TSdDiagramView.LineSize: Integer;
begin
  Result := FRowH;
end;

procedure TSdDiagramView.ScrollBy(DX, DY: Integer);
begin
  ScrollTo(FOrigin.X + DX, FOrigin.Y + DY);
end;

{ the wheel scrolls (with Shift: sideways); with the zoom key it zooms at the pointer (SdZoom) }
function TSdDiagramView.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
var
  D: Integer;
begin
  Result := True;
  if ZoomByWheel(Self, FWheelZoom, WheelZooms(Shift), WheelDelta, MousePos) then Exit;
  D := -WheelDelta * 3 * FRowH div WHEEL_DELTA;
  if ssShift in Shift then ScrollBy(D, 0) else ScrollBy(0, D);
end;

procedure TSdDiagramView.Resize;
begin
  inherited;
  { another width wraps the rows elsewhere; the boxes' sizes stay (every change of them - the
    structure, the zoom, a box opened, the font - is a whole Layout) }
  if HandleAllocated and (Width <> FLayoutWidth) and (FBoxes.Count > 0) then Arrange;
  UpdateScrollBars;
  Invalidate;
end;

{ --- the selection, the mouse and the keyboard --- }

{ the box that opens and closes B, in the diagram's coordinates }
function TSdDiagramView.ButtonRect(Box: TObject): TRect;
var
  B: TDiagramBox;
  E: Integer;
begin
  B := TDiagramBox(Box);
  E := ExpandSize;
  Result.Left := B.R.Right - S(Pad) - E;
  Result.Top := B.R.Top + (FHeadH - E) div 2;
  Result.Right := Result.Left + E;
  Result.Bottom := Result.Top + E;
end;

procedure TSdDiagramView.HitTest(X, Y: Integer; out Box: TObject; out Member: Integer; out OnButton: Boolean);
var
  I, J: Integer;
  B: TDiagramBox;
  P: TPoint;
  R: TRect;
begin
  Box := nil;
  Member := -1;
  OnButton := False;
  P := Point(X + FOrigin.X, Y + FOrigin.Y);
  for I := 0 to FOrder.Count - 1 do
  begin
    B := TDiagramBox(FOrder[I]);
    if not PtInRect(B.R, P) then Continue;
    Box := B;
    if B.HasButton then
    begin
      { the box and a few pixels around it }
      R := ButtonRect(B);
      InflateRect(R, S(3), S(3));
      OnButton := PtInRect(R, P);
    end;
    if B.Shown then
      for J := 0 to B.Members.Count - 1 do
        with TDiagramMember(B.Members[J]) do
          if (P.Y >= B.R.Top + Top) and (P.Y < B.R.Top + Top + FRowH) then Member := J;
    Exit;
  end;
end;

procedure TSdDiagramView.Select(Box: TObject; Member: Integer);
begin
  if (Box = FSel) and (Member = FSelMember) then Exit;
  FSel := Box;
  FSelMember := Member;
  Invalidate;
end;

{ the selected box, or the row of the selected member, scrolled into view }
procedure TSdDiagramView.MakeVisible;
var
  B: TDiagramBox;
  R: TRect;
  X, Y: Integer;
begin
  if FSel = nil then Exit;
  B := TDiagramBox(FSel);
  R := B.R;
  if FSelMember >= 0 then
  begin
    R.Top := B.R.Top + TDiagramMember(B.Members[FSelMember]).Top;
    R.Bottom := R.Top + FRowH;
  end;
  X := FOrigin.X;
  Y := FOrigin.Y;
  if R.Right - X > ClientWidth then X := R.Right - ClientWidth + S(Margin);
  if R.Left - X < 0 then X := R.Left - S(Margin);
  if R.Bottom - Y > ClientHeight then Y := R.Bottom - ClientHeight + S(Margin);
  if R.Top - Y < FTopSpace then Y := R.Top - FTopSpace - S(Margin);
  ScrollTo(X, Y);
end;

procedure TSdDiagramView.GotoSelected;
var
  B: TDiagramBox;
begin
  if (FSel = nil) or not Assigned(FOnGoto) then Exit;
  B := TDiagramBox(FSel);
  if B.Foreign then Exit;                       // outside: nowhere to go
  if FSelMember >= 0 then
    with TDiagramMember(B.Members[FSelMember]) do FOnGoto(Self, FileName, Line, Col)
  else
    FOnGoto(Self, B.FileName, B.Line, B.Col);
end;

{ Up / Down: the boxes in their order, an open box's members after it }
procedure TSdDiagramView.MoveSelection(Delta: Integer);
var
  Box, Member: Integer;
begin
  if FOrder.Count = 0 then Exit;
  Box := FOrder.IndexOf(FSel);
  Member := FSelMember;
  if Box < 0 then
  begin
    Box := 0;
    Member := -1;
  end
  else if Delta > 0 then
  begin
    if TDiagramBox(FOrder[Box]).Shown and (Member + 1 < TDiagramBox(FOrder[Box]).Members.Count) then Inc(Member)
    else if Box + 1 < FOrder.Count then
    begin
      Inc(Box);
      Member := -1;
    end;
  end
  else if Member >= 0 then Dec(Member)
  else if Box > 0 then
  begin
    Dec(Box);
    if TDiagramBox(FOrder[Box]).Shown then Member := TDiagramBox(FOrder[Box]).Members.Count - 1
    else Member := -1;
  end;
  Select(FOrder[Box], Member);
  MakeVisible;
end;

{ a click chooses a box or a member; on the box in a head it opens or closes that box }
procedure TSdDiagramView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Box: TObject;
  Member: Integer;
  OnButton: Boolean;
begin
  if CanFocus then SetFocus;
  HitTest(X, Y, Box, Member, OnButton);
  if (Box <> FSel) and (FSel <> nil) then FPrevSel := FSel;
  Select(Box, Member);
  if OnButton and (Button = mbLeft) then SetOpen(Box, not TDiagramBox(Box).Open);
  inherited;
end;

{ a double click comes without a position through DblClick: taken from the message. The second
  click on a box's open/close box is a click (inherited: MouseDown), not a way to the code }
procedure TSdDiagramView.WMLButtonDblClk(var Message: TWMLButtonDblClk);
var
  Box: TObject;
  Member: Integer;
  OnButton: Boolean;
begin
  HitTest(Message.XPos, Message.YPos, Box, Member, OnButton);
  inherited;
  if (Box <> nil) and not OnButton then
  begin
    Select(Box, Member);
    GotoSelected;
  end;
end;

{ Up / Down choose, Enter goes to the declaration, Right / + open the chosen box, Left / - close
  it (without a choice they scroll sideways), the page keys and Home / End scroll }
procedure TSdDiagramView.KeyDown(var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_UP: MoveSelection(-1);
    VK_DOWN: MoveSelection(1);
    VK_RETURN: GotoSelected;
    VK_RIGHT, VK_ADD:
      if FSel <> nil then SetOpen(FSel, True) else if Key = VK_RIGHT then ScrollBy(FRowH, 0);
    VK_LEFT, VK_SUBTRACT:
      if FSel <> nil then
      begin
        FSelMember := -1;
        SetOpen(FSel, False);
        Invalidate;
      end
      else if Key = VK_LEFT then ScrollBy(-FRowH, 0);
    VK_PRIOR: ScrollBy(0, -Max(FRowH, ClientHeight - FTopSpace - FRowH));
    VK_NEXT: ScrollBy(0, Max(FRowH, ClientHeight - FTopSpace - FRowH));
    VK_HOME: ScrollTo(0, 0);
    VK_END: ScrollTo(FOrigin.X, FSize.Y);
  else
    inherited;
    Exit;
  end;
  Key := 0;
end;

procedure TSdDiagramView.WMGetDlgCode(var Message: TWMGetDlgCode);
begin
  Message.Result := DLGC_WANTARROWS;
end;

procedure TSdDiagramView.WMSetFocus(var Message: TWMSetFocus);
begin
  inherited;
  Invalidate;
end;

procedure TSdDiagramView.WMKillFocus(var Message: TWMKillFocus);
begin
  inherited;
  Invalidate;
end;

procedure TSdDiagramView.CMFontChanged(var Message: TMessage);
begin
  inherited;
  if FBoxes.Count > 0 then
  begin
    Layout;
    UpdateScrollBars;
  end;
  Invalidate;
end;

{ --- painting --- }

procedure TSdDiagramView.EraseGround(DC: HDC);
begin
  PaintControlsGround(DC);
end;

{ an icon of the list at the zoom's size: at another size than the list's through an icon made of
  the list's image once (again when the list has another handle) }
procedure TSdDiagramView.PaintIcon(DC: HDC; Icon: TSdIcon; X, Y: Integer);
begin
  if FIcon = 16 then
    ImageList_Draw(IconList.Handle, IconIndex(Icon), DC, X, Y, ILD_TRANSPARENT)
  else
  begin
    if FIconCacheList <> IconList.Handle then
    begin
      FreeIconCache;
      FIconCacheList := IconList.Handle;
    end;
    if FIconCache[Icon] = 0 then
      FIconCache[Icon] := ImageList_GetIcon(IconList.Handle, IconIndex(Icon), ILD_TRANSPARENT);
    if FIconCache[Icon] <> 0 then DrawIconEx(DC, X, Y, FIconCache[Icon], FIcon, FIcon, 0, 0, DI_NORMAL);
  end;
end;

procedure TSdDiagramView.FreeIconCache;
var
  I: TSdIcon;
begin
  for I := Low(TSdIcon) to High(TSdIcon) do
    if FIconCache[I] <> 0 then
    begin
      DestroyIcon(FIconCache[I]);
      FIconCache[I] := 0;
    end;
end;

procedure TSdDiagramView.PaintBox(DC: HDC; Box: TObject);
var
  B: TDiagramBox;
  M: TDiagramMember;
  R, T, E: TRect;
  I: Integer;
  Back, Fore, Text: TColor;
  Sel, Focus: Boolean;
begin
  B := TDiagramBox(Box);
  Sel := Box = FSel;
  Focus := Focused;
  R := B.R;
  UIFill(DC, R, clWindow);
  { the head: the icon, the name, the box that opens and closes it (an ancestor of another unit:
    its name in grey, nothing else) }
  T := Rect(R.Left, R.Top, R.Right, R.Top + FHeadH);
  Back := clBtnFace;
  if B.Foreign then Fore := clGrayText else Fore := clBtnText;
  if Sel and (FSelMember < 0) then UITitleColors(Back, Fore, Focus);
  UIFill(DC, T, Back);
  if B.HasButton then
  begin
    E := ButtonRect(B);
    UIDrawExpandBox(DC, E.Left, E.Top, B.Open, E.Right - E.Left);
    T.Right := E.Left - S(IconGap);
  end
  else
    T.Right := T.Right - S(Pad);
  T.Left := T.Left + S(Pad);
  if not B.Foreign then
  begin
    PaintIcon(DC, B.Icon, T.Left, T.Top + (FHeadH - FIcon) div 2);
    T.Left := T.Left + FIcon + S(IconGap);
  end;
  SelectObject(DC, FBoldFont.Handle);
  UIText(DC, B.Name, T, DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX or DT_END_ELLIPSIS, Fore);
  SelectObject(DC, FFont.Handle);
  { the compartments }
  for I := 0 to High(B.Seps) do UIHLine(DC, R.Left, R.Right, R.Top + B.Seps[I], clBtnShadow);
  if B.Shown then
    for I := 0 to B.Members.Count - 1 do
    begin
      M := TDiagramMember(B.Members[I]);
      T := Rect(R.Left + 1, R.Top + M.Top, R.Right - 1, R.Top + M.Top + FRowH);
      Text := clWindowText;
      if Sel and (I = FSelMember) then
        if Focus then
        begin
          UIFill(DC, T, clHighlight);
          Text := clHighlightText;
        end
        else
          UIFill(DC, T, UISelectionTint(clWindow));
      PaintIcon(DC, M.Icon, R.Left + S(Pad), T.Top + (FRowH - FIcon) div 2);
      T.Left := R.Left + S(Pad) + FIcon + S(IconGap);
      T.Right := R.Right - S(Pad);
      UIText(DC, M.Caption, T, DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX or DT_END_ELLIPSIS, Text);
    end;
  { the border: the title colour around the selected box, red around a marked one }
  if Sel and (FSelMember < 0) then
  begin
    UITitleColors(Back, Fore, Focus);
    UIFrame(DC, R, Back);
  end
  else if B.Marked then
    UIFrame(DC, R, UIErrorRed)
  else
    UIDrawBorder(DC, R);
end;

{ where a line to Base ends: under its triangle, or at its box's bottom under an open arrow head }
function TSdDiagramView.LinkEnd(Base: TObject): Integer;
begin
  Result := TDiagramBox(Base).R.Bottom;
  if FArrow = daTriangle then Inc(Result, S(ArrowLen)) else Inc(Result);
end;

{ the lines from the boxes to their bases with their arrow heads - a hollow triangle (one for every
  line at a base), or an open arrow head -, in three passes: the plain lines (Pass 0), the marked ones
  in red (1), the chosen box's in the selection's colour (2) - with straight lines (many of them) the
  others fade to FadePercent of their colour while a box is chosen. With lanes a line runs up and along
  (TRoute) to the base's arrow head under its middle; without, straight between the sides of the two
  boxes that face each other - the box's top to the base's bottom, the other way round for a base
  below it (a circular reference's; right of the middles), side to side in a row -, its arrow head
  along it. A line whose bounds miss View (the part of the diagram in the window) is not drawn }
procedure TSdDiagramView.PaintLinks(DC: HDC; Pass: Integer; const View: TRect);
const
  DashStyle: array[0..1] of DWORD = (DashOn, DashOff);
var
  I, K, CX, PX, Tip, SX, SY, TX, TY: Integer;
  B, Base: TDiagramBox;
  Line: TColor;
  Pen, DashPen, OldPen: HPEN;
  Brush, OldBrush: HBRUSH;
  LB: TLogBrush;
  Pts: array[0..2] of TPoint;
  DX, DY, Len: Double;

  function PassOf(Box: TDiagramBox; K: Integer): Integer;
  begin
    if (FSel <> nil) and ((Box = FSel) or (Box.BaseBoxes[K] = FSel)) then Result := 2
    else if Box.LinkMarked[K] then Result := 1
    else Result := 0;
  end;

  { the line can reach View: every route lies within the two boxes' extent, its lane and its arrow
    head }
  function InView(Box, ABase: TDiagramBox; K: Integer): Boolean;
  var
    R: TRect;
  begin
    R.Left := Min(Box.R.Left, ABase.R.Left);
    R.Right := Max(Box.R.Right, ABase.R.Right);
    R.Top := Min(Box.R.Top, ABase.R.Top);
    R.Bottom := Max(Box.R.Bottom, ABase.R.Bottom) + S(ArrowLen);
    if FLanes and Box.Routes[K].Long then
    begin
      R.Left := Min(R.Left, Box.Routes[K].Lane);
      R.Bottom := Max(R.Bottom, Box.Routes[K].Below);
    end;
    InflateRect(R, S(ArrowHalf) + 1, S(BusTop + BusCount * BusStep));
    Result := (R.Left < View.Right) and (R.Right > View.Left) and (R.Top < View.Bottom) and (R.Bottom > View.Top);
  end;

begin
  case Pass of
    0: Line := clGrayText;
    1: Line := UIErrorRed;
  else
    Line := clHighlight;
  end;
  if (Pass < 2) and (FSel <> nil) and not FLanes then Line := UIBlend(Line, clWindow, FadePercent);
  Pen := CreatePen(PS_SOLID, 1, ColorToRGB(Line));
  LB.lbStyle := BS_SOLID;
  LB.lbColor := ColorToRGB(Line);
  LB.lbHatch := 0;
  DashPen := ExtCreatePen(PS_COSMETIC or PS_USERSTYLE, 1, LB, 2, @DashStyle);
  Brush := CreateSolidBrush(ColorToRGB(clWindow));
  OldPen := SelectObject(DC, Pen);
  OldBrush := SelectObject(DC, Brush);
  try
    for I := 0 to FOrder.Count - 1 do
    begin
      B := TDiagramBox(FOrder[I]);
      CX := B.Center;
      for K := 0 to B.BaseBoxes.Count - 1 do
      begin
        if PassOf(B, K) <> Pass then Continue;
        Base := TDiagramBox(B.BaseBoxes[K]);
        if not InView(B, Base, K) then Continue;
        PX := Base.Center;
        Tip := Base.R.Bottom;
        if FLanes then
        begin
          with B.Routes[K] do
          begin
            EdgeLine(DC, True, CX, Bus, B.R.Top - 1, Line, B.Dashed[K]);
            if Long then
            begin
              EdgeLine(DC, False, Bus, CX, Lane, Line, B.Dashed[K]);
              EdgeLine(DC, True, Lane, Below, Bus, Line, B.Dashed[K]);
              EdgeLine(DC, False, Below, Lane, PX, Line, B.Dashed[K]);
              EdgeLine(DC, True, PX, LinkEnd(Base), Below, Line, B.Dashed[K]);
            end
            else
            begin
              EdgeLine(DC, False, Bus, CX, PX, Line, B.Dashed[K]);
              EdgeLine(DC, True, PX, LinkEnd(Base), Bus, Line, B.Dashed[K]);
            end;
          end;
          Pts[0] := Point(PX - S(ArrowHalf), Tip + S(ArrowLen));
          Pts[2] := Point(PX + S(ArrowHalf), Tip + S(ArrowLen));
        end
        else
        begin
          { from the box's side that faces the base to the base's side that faces the box }
          SX := CX;
          TX := PX;
          if Base.R.Bottom <= B.R.Top then
          begin
            SY := B.R.Top - 1;
            TY := Base.R.Bottom;
          end
          else if Base.R.Top >= B.R.Bottom then
          begin
            { down, a quarter of the boxes right of their middles: apart from the lines up between them }
            SX := CX + (B.R.Right - B.R.Left) div 4;
            TX := PX + (Base.R.Right - Base.R.Left) div 4;
            SY := B.R.Bottom;
            TY := Base.R.Top - 1;
          end
          else
          begin
            SY := (B.R.Top + B.R.Bottom) div 2;
            TY := (Base.R.Top + Base.R.Bottom) div 2;
            if Base.R.Left >= B.R.Right then
            begin
              SX := B.R.Right;
              TX := Base.R.Left - 1;
            end
            else
            begin
              SX := B.R.Left - 1;
              TX := Base.R.Right;
            end;
          end;
          if B.Dashed[K] then SelectObject(DC, DashPen) else SelectObject(DC, Pen);
          MoveToEx(DC, SX, SY, nil);
          LineTo(DC, TX, TY);
          SelectObject(DC, Pen);
          { the arrow head along the line: back from the tip towards the box, out to both sides }
          DX := SX - TX;
          DY := SY - TY;
          Len := Sqrt(DX * DX + DY * DY);
          if Len < 1 then Continue;
          DX := DX / Len;
          DY := DY / Len;
          Pts[0] := Point(TX + Round(DX * S(ArrowLen) - DY * S(ArrowHalf)), TY + Round(DY * S(ArrowLen) + DX * S(ArrowHalf)));
          Pts[2] := Point(TX + Round(DX * S(ArrowLen) + DY * S(ArrowHalf)), TY + Round(DY * S(ArrowLen) - DX * S(ArrowHalf)));
          PX := TX;
          Tip := TY;
        end;
        Pts[1] := Point(PX, Tip);
        if FArrow = daTriangle then Polygon(DC, Pts, 3) else Polyline(DC, Pts, 3);
      end;
    end;
  finally
    SelectObject(DC, OldBrush);
    SelectObject(DC, OldPen);
    DeleteObject(Brush);
    DeleteObject(DashPen);
    DeleteObject(Pen);
  end;
end;
{ the whole client drawn on a kept bitmap (UIBufferDC), then the client copied to the screen in one
  piece - the client exactly: TSdControl's buffered painting copies the canvas's clip box, which a
  DC given with WM_PRINTCLIENT need not keep inside the client (the border, the scroll bars) }
procedure TSdDiagramView.Paint;
var
  DC: HDC;
  Saved, CW, CH, I: Integer;
  View, R: TRect;
begin
  DC := UIBufferDC(FPaintBuf, Self);
  CW := Max(1, ClientWidth);
  CH := Max(1, ClientHeight);
  { the bitmap is kept: the state the drawing gives its DC - the fonts selected, the background
    mode, the origin - goes again afterwards }
  Saved := SaveDC(DC);
  try
    UIFill(DC, Rect(0, 0, CW, CH), clWindow);
    SetBkMode(DC, TRANSPARENT);
    SelectObject(DC, FFont.Handle);
    if FOrder.Count = 0 then
    begin
      if FEmptyText <> '' then
      begin
        R := Rect(Margin, Margin + FTopSpace, CW - Margin, CH - Margin);
        SelectObject(DC, Font.Handle);
        UIText(DC, FEmptyText, R, DT_CENTER or DT_WORDBREAK or DT_NOPREFIX, clGrayText);
      end;
    end
    else
    begin
      SetWindowOrgEx(DC, FOrigin.X, FOrigin.Y, nil);
      View := Rect(FOrigin.X, FOrigin.Y, FOrigin.X + CW, FOrigin.Y + CH);
      { the lines first - they run behind the boxes they pass -, the marked ones over the others, the
        chosen box's over all }
      PaintLinks(DC, 0, View);
      PaintLinks(DC, 1, View);
      PaintLinks(DC, 2, View);
      for I := 0 to FOrder.Count - 1 do
        if IntersectRect(R, TDiagramBox(FOrder[I]).R, View) then PaintBox(DC, FOrder[I]);
      SetWindowOrgEx(DC, 0, 0, nil);
    end;
    PaintControlsGround(DC);
  finally
    RestoreDC(DC, Saved);
  end;
  BitBlt(Canvas.Handle, 0, 0, CW, CH, DC, 0, 0, SRCCOPY);
end;
{ --- test mode --- }

function TSdDiagramView.StateText: string;
var
  Sel: string;
  B: TDiagramBox;
  I, Open: Integer;
begin
  Sel := '';
  if FSel <> nil then
  begin
    B := TDiagramBox(FSel);
    Sel := B.Name;
    if FSelMember >= 0 then Sel := Sel + '.' + TDiagramMember(B.Members[FSelMember]).Plain;
  end;
  Open := 0;
  for I := 0 to FBoxes.Count - 1 do
    if TDiagramBox(FBoxes[I]).Open then Inc(Open);
  Result := Format('%d|%s|%d,%d|%dx%d|%d|%d', [FOrder.Count, Sel, FOrigin.X, FOrigin.Y, FSize.X, FSize.Y,
    FZoom, Open]);
end;

procedure TSdDiagramView.BoxesText(List: TStrings);
var
  I, J: Integer;
  B: TDiagramBox;
  E: TRect;
  Button, Bases, Members: string;
begin
  for I := 0 to FOrder.Count - 1 do
  begin
    B := TDiagramBox(FOrder[I]);
    Bases := '';
    for J := 0 to B.BaseBoxes.Count - 1 do
    begin
      if Bases <> '' then Bases := Bases + ',';
      if B.Dashed[J] then Bases := Bases + '~';
      if B.LinkMarked[J] then Bases := Bases + '!';
      Bases := Bases + TDiagramBox(B.BaseBoxes[J]).Name;
    end;
    Members := '';
    if B.Shown then
      for J := 0 to B.Members.Count - 1 do
        with TDiagramMember(B.Members[J]) do
          Members := Members + Format('%s@%d,', [Plain, B.R.Top + Top - FOrigin.Y]);
    Button := '';
    if B.HasButton then
    begin
      E := ButtonRect(B);
      Button := Format('%d,%d', [(E.Left + E.Right) div 2 - FOrigin.X, (E.Top + E.Bottom) div 2 - FOrigin.Y]);
    end;
    List.Add(Format('%s|%s|%d|%d,%d,%d,%d|%s|%s|%s', [B.Name, B.Kind, Ord(B.Open),
      B.R.Left - FOrigin.X, B.R.Top - FOrigin.Y, B.R.Right - FOrigin.X, B.R.Bottom - FOrigin.Y,
      Button, Bases, Members]));
  end;
end;

end.