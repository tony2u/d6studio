{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdFlameGraph;

{ D6 Studio's profiler - the flame graph: a profile's call tree (TSdProfile.CallTree) as bars, the
  outermost routines at the top, each routine's callees in the row under it; a bar as wide as its
  share of the samples of the bar it is focused on. A routine with source in warm colours, one
  without (the packages', the system's) in grey-blue, each routine always in the same shade.

  A click chooses a bar (OnSelect), a double click focuses on it - it takes the whole width, its
  callers above it stay across the whole width, lighter -, a double click on such a caller or
  Backspace goes back to it, Esc to the whole tree; Enter opens the chosen routine's code (OnOpen).
  The pointer resting on a bar shows its routine, its samples and their milliseconds. The rows
  scroll vertically (TSdScrollControl); the width always fits. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, SdUI, SdProfile;

type
  TSdFlameGraph = class(TSdScrollControl)
  private
    FProfile: TSdProfile;
    FRoot: TProfNode;                  // the tree shown (not owned)
    FFocus: TProfNode;                 // the bar across the whole width
    FSelected: TProfNode;
    FRowH: Integer;
    FWheel: Integer;
    FOnSelect: TNotifyEvent;
    FOnOpen: TNotifyEvent;
    function Depth(N: TProfNode): Integer;
    function MaxDepth(N: TProfNode): Integer;
    function NodeAt(X, Y: Integer): TProfNode;
    function BarRect(N: TProfNode): TRect;
    function BarColor(N: TProfNode): TColor;
    function NodeText(N: TProfNode): string;
    procedure CMHintShow(var Message: TCMHintShow); message CM_HINTSHOW;
    procedure CMFontChanged(var Message: TMessage); message CM_FONTCHANGED;
    procedure WMGetDlgCode(var Message: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    function ContentSize: TPoint; override;
    function LineSize: Integer; override;
    procedure PaintBuffer(C: TCanvas); override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure DblClick; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    { the call tree Root of Profile (nil: none); the view keeps both }
    procedure ShowTree(Profile: TSdProfile; Root: TProfNode);
    { focus on N (nil: the whole tree) }
    procedure FocusOn(N: TProfNode);
    property Selected: TProfNode read FSelected;
    property Focus: TProfNode read FFocus;
    property PopupMenu;
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
    property OnOpen: TNotifyEvent read FOnOpen write FOnOpen;
  end;

implementation

uses
  SdHash;

constructor TSdFlameGraph.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Buffered := True;
  RedrawWhole := True;
  TabStop := True;
  ShowHint := True;
  Hint := ' ';
  Color := clWindow;
  FRowH := 20;
end;

procedure TSdFlameGraph.CMFontChanged(var Message: TMessage);
begin
  inherited;
  Canvas.Font := Font;
  FRowH := Canvas.TextHeight('Wg') + 6;
  UpdateScrollBars;
  Invalidate;
end;

procedure TSdFlameGraph.WMGetDlgCode(var Message: TWMGetDlgCode);
begin
  Message.Result := DLGC_WANTARROWS or DLGC_WANTCHARS;
end;

procedure TSdFlameGraph.ShowTree(Profile: TSdProfile; Root: TProfNode);
begin
  FProfile := Profile;
  FRoot := Root;
  FFocus := Root;
  FSelected := nil;
  FOrigin := Point(0, 0);
  UpdateScrollBars;
  Invalidate;
end;

procedure TSdFlameGraph.FocusOn(N: TProfNode);
begin
  if N = nil then N := FRoot;
  FFocus := N;
  UpdateScrollBars;
  Invalidate;
end;

function TSdFlameGraph.Depth(N: TProfNode): Integer;
begin
  Result := 0;
  while (N <> nil) and (N <> FRoot) do
  begin
    Inc(Result);
    N := N.Parent;
  end;
end;

function TSdFlameGraph.MaxDepth(N: TProfNode): Integer;
var
  I, D: Integer;
begin
  Result := 0;
  if N = nil then Exit;
  for I := 0 to N.Count - 1 do
  begin
    D := MaxDepth(N.Child[I]) + 1;
    if D > Result then Result := D;
  end;
end;

function TSdFlameGraph.ContentSize: TPoint;
begin
  Result.X := 0;
  if FFocus = nil then Result.Y := 0
  else Result.Y := (Depth(FFocus) + MaxDepth(FFocus)) * FRowH;
end;

function TSdFlameGraph.LineSize: Integer;
begin
  Result := FRowH;
end;

procedure TSdFlameGraph.Resize;
begin
  inherited;
  UpdateScrollBars;
  Invalidate;
end;

{ a bar in the client's coordinates: its row by its depth (the root's children the first row), its
  extent by its share of the focus's samples; a caller of the focus across the whole width; empty
  when it lies outside the focus }
function TSdFlameGraph.BarRect(N: TProfNode): TRect;
var
  Path: TList;
  P: TProfNode;
  I, K: Integer;
  L, W: Double;
begin
  Result := Rect(0, 0, 0, 0);
  if (N = nil) or (N = FRoot) or (FFocus = nil) or (FFocus.Total = 0) then Exit;
  Result.Top := (Depth(N) - 1) * FRowH - FOrigin.Y;
  Result.Bottom := Result.Top + FRowH - 1;
  { a caller of the focus (or the focus itself): the whole width }
  P := FFocus;
  while (P <> nil) and (P <> FRoot) do
  begin
    if P = N then
    begin
      Result.Left := 0;
      Result.Right := ClientWidth;
      Exit;
    end;
    P := P.Parent;
  end;
  { below the focus: the left edge by the siblings before it on each level down from the focus }
  Path := TList.Create;
  try
    P := N;
    while (P <> nil) and (P <> FFocus) do
    begin
      Path.Insert(0, P);
      P := P.Parent;
    end;
    if P = nil then
    begin
      Result := Rect(0, 0, 0, 0);
      Exit;
    end;
    L := 0;
    P := FFocus;
    for I := 0 to Path.Count - 1 do
    begin
      for K := 0 to P.Count - 1 do
      begin
        if P.Child[K] = Path[I] then Break;
        L := L + P.Child[K].Total;
      end;
      P := TProfNode(Path[I]);
    end;
    W := ClientWidth / FFocus.Total;
    Result.Left := Round(L * W);
    Result.Right := Round((L + N.Total) * W) - 1;
  finally
    Path.Free;
  end;
end;

function TSdFlameGraph.NodeAt(X, Y: Integer): TProfNode;

  function Search(N: TProfNode): TProfNode;
  var
    I: Integer;
    R: TRect;
  begin
    Result := nil;
    for I := 0 to N.Count - 1 do
    begin
      R := BarRect(N.Child[I]);
      if (R.Right < R.Left) or (X < R.Left) or (X > R.Right) then Continue;
      if (Y >= R.Top) and (Y <= R.Bottom) then
      begin
        Result := N.Child[I];
        Exit;
      end;
      if Y > R.Bottom then
      begin
        Result := Search(N.Child[I]);
        if Result <> nil then Exit;
      end;
    end;
  end;

var
  P: TProfNode;
  R: TRect;
begin
  Result := nil;
  if FFocus = nil then Exit;
  { the callers of the focus, across the whole width }
  P := FFocus;
  while (P <> nil) and (P <> FRoot) do
  begin
    R := BarRect(P);
    if (Y >= R.Top) and (Y <= R.Bottom) then
    begin
      Result := P;
      Exit;
    end;
    P := P.Parent;
  end;
  Result := Search(FFocus);
end;

function TSdFlameGraph.BarColor(N: TProfNode): TColor;
var
  H: Cardinal;
  R: PProfRoutine;
begin
  R := FProfile.Routines[N.Routine];
  H := TextHash(R^.Name);
  if R^.FileName <> '' then
    { warm: red to yellow }
    Result := RGB(225 + H mod 30, 90 + (H shr 8) mod 130, 40 + (H shr 16) mod 40)
  else
    { the code without source: grey-blue }
    Result := RGB(150 + H mod 30, 170 + (H shr 8) mod 30, 200 + (H shr 16) mod 30);
end;

function TSdFlameGraph.NodeText(N: TProfNode): string;
begin
  Result := FProfile.Routines[N.Routine]^.Name;
end;

procedure TSdFlameGraph.PaintBuffer(C: TCanvas);
var
  Clip: TRect;

  procedure Bar(N: TProfNode; Faded: Boolean);
  var
    R, T: TRect;
    S: string;
    Col: TColor;
  begin
    R := BarRect(N);
    if (R.Right < R.Left) or (R.Bottom < 0) or (R.Top > Clip.Bottom) then Exit;
    Col := BarColor(N);
    if Faded then Col := UIBlend(Col, clWindow, 45);
    C.Brush.Color := Col;
    C.FillRect(R);
    if N = FSelected then
    begin
      C.Brush.Color := clHighlight;
      C.FrameRect(R);
      InflateRect(R, -1, -1);
      C.FrameRect(R);
      InflateRect(R, 1, 1);
    end;
    if R.Right - R.Left > 24 then
    begin
      T := R;
      InflateRect(T, -3, 0);
      S := NodeText(N);
      C.Brush.Style := bsClear;
      C.Font.Color := clBlack;
      DrawText(C.Handle, PChar(S), Length(S), T, DT_SINGLELINE or DT_VCENTER or DT_END_ELLIPSIS or DT_NOPREFIX);
      C.Brush.Style := bsSolid;
    end;
  end;

  procedure Below(N: TProfNode);
  var
    I: Integer;
    R: TRect;
  begin
    for I := 0 to N.Count - 1 do
    begin
      R := BarRect(N.Child[I]);
      if R.Right - R.Left < 1 then Continue;          // too narrow to draw, and its callees too
      Bar(N.Child[I], False);
      if R.Top <= Clip.Bottom then Below(N.Child[I]);
    end;
  end;

var
  P: TProfNode;
  S: string;
begin
  Clip := ClientRect;
  C.Font := Font;
  C.Brush.Color := clWindow;
  C.FillRect(Clip);
  if (FFocus = nil) or (FProfile = nil) or (FRoot.Total = 0) then
  begin
    S := 'No profile';
    C.Font.Color := clGrayText;
    DrawText(C.Handle, PChar(S), Length(S), Clip, DT_SINGLELINE or DT_CENTER or DT_VCENTER or DT_NOPREFIX);
    Exit;
  end;
  P := FFocus;
  while (P <> nil) and (P <> FRoot) do
  begin
    Bar(P, P <> FFocus);
    P := P.Parent;
  end;
  Below(FFocus);
end;

procedure TSdFlameGraph.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  N: TProfNode;
begin
  inherited;
  if CanFocus then SetFocus;
  if Button <> mbLeft then
  begin
    N := NodeAt(X, Y);
    if N = nil then Exit;
  end
  else
    N := NodeAt(X, Y);
  if N <> FSelected then
  begin
    FSelected := N;
    Invalidate;
    if Assigned(FOnSelect) then FOnSelect(Self);
  end;
end;

procedure TSdFlameGraph.DblClick;
begin
  inherited;
  if FSelected <> nil then FocusOn(FSelected);
end;

procedure TSdFlameGraph.KeyDown(var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_RETURN:
      if (FSelected <> nil) and Assigned(FOnOpen) then FOnOpen(Self);
    VK_BACK:
      if (FFocus <> nil) and (FFocus <> FRoot) then FocusOn(FFocus.Parent);
    VK_ESCAPE:
      FocusOn(nil);
    VK_UP: ScrollTo(0, FOrigin.Y - FRowH);
    VK_DOWN: ScrollTo(0, FOrigin.Y + FRowH);
  else
    inherited;
    Exit;
  end;
  Key := 0;
end;

function TSdFlameGraph.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
var
  N: Integer;
begin
  Result := True;
  N := UIWheelSteps(FWheel, WheelDelta, 3);
  if N <> 0 then ScrollTo(0, FOrigin.Y - N * FRowH);
end;

procedure TSdFlameGraph.CMHintShow(var Message: TCMHintShow);
var
  N: TProfNode;
  R: PProfRoutine;
begin
  Message.Result := 1;
  with Message.HintInfo^ do
  begin
    N := NodeAt(CursorPos.X, CursorPos.Y);
    if (N = nil) or (FProfile = nil) then Exit;
    R := FProfile.Routines[N.Routine];
    HintStr := R^.Name + #13#10 + 'Total: ' + FProfile.ShareText(N.Total) + #13#10 + 'Self: ' +
      FProfile.ShareText(N.Self);
    if R^.Module <> '' then HintStr := HintStr + #13#10 + R^.Module;
    CursorRect := BarRect(N);
    Message.Result := 0;
  end;
end;

end.
