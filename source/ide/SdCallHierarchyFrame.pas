{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdCallHierarchyFrame;

{ D6 Studio - the Call Hierarchy view (Search | Call Hierarchy, Shift+Ctrl+Alt+H): a routine or method
  and, as a tree opened level by level, the routines that call it and those that call them (Callers), or
  the routines it calls and those they call (Callees). The other side lists the calls of the chosen node:
  "(line) text", each with the Go to Line icon. A double click or Enter goes to the routine, or to the call.
  The data is code insight's (SdCallHierarchy: the places Code Lens counts); a level is looked for when it
  is opened, in the project group's units (OnGetFiles). A routine that calls itself through the nodes above
  it is not opened again. A frame inherited from the split view's (SdCallHierarchyFrame.dfm: the trees, the
  tool bar - the dock places it -, the menu), made by the main form (CreatePanes), which gives it its icons
  and carries out its commands. }

interface

uses
  Windows, SysUtils, Classes, Controls, Forms, ComCtrls, ToolWin, Menus, ActnList,
  SdIcons, SdSplitViewFrame, SdCodeInsight, SdCodeExplorer, SdCallHierarchy, SdBrowserFrame;

type
  TSdCallHierarchy = class(TSdSplitView)
    CallTree: TTreeView;
    SiteTree: TTreeView;
    Bar: TToolBar;
    tbCallers: TToolButton;
    tbCallees: TToolButton;
    tbSep1: TToolButton;
    tbRefresh: TToolButton;
    MenuActions: TActionList;
    aChGoto: TAction;
    aChGotoCall: TAction;
    aChCallers: TAction;
    aChCallees: TAction;
    aChRefresh: TAction;
    aChDetails: TAction;
    CallPopup: TPopupMenu;
    pmCh1: TMenuItem;
    pmCh2: TMenuItem;
    pmCh3: TMenuItem;
    pmCh4: TMenuItem;
    pmCh5: TMenuItem;
    pmCh6: TMenuItem;
    pmCh7: TMenuItem;
    pmCh8: TMenuItem;
    procedure CallTreeExpanding(Sender: TObject; Node: TTreeNode; var AllowExpansion: Boolean);
    procedure CallTreeChange(Sender: TObject; Node: TTreeNode);
    procedure CallTreeDeletion(Sender: TObject; Node: TTreeNode);
  private
    FCI: TCodeInsight;
    FCallees: Boolean;
    FFilling: Boolean;
    FOnGoto: TBrowseGotoEvent;
    FOnGetFiles: TBrowseFilesEvent;
    function NewSearch: TCallSearch;
    function AddNode(Parent: TTreeNode; C: TCallNode): TTreeNode;
    procedure FillLevel(N: TTreeNode);
    procedure FillSites;
    procedure SetRoot(C: TCallNode);
    function FindRoot(const FileName, Source: string; Pos: Integer): Boolean;
    procedure SetCallees(Value: Boolean);
    function RootNode: TCallNode;
    function ChosenNode: TCallNode;
    function Target(V: TWinControl; Call: Boolean; out FileName: string; out Line, Col: Integer): Boolean;
    procedure Go(V: TWinControl; Call: Boolean);
  protected
    procedure DrawHeader(const R: TRect); override;
    procedure DetailsChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    { the hierarchy of the routine at Pos of a file's text (the one named there, else the one around
      it); False: there is none - the view stays as it was }
    function ShowAt(const FileName, Source: string; Pos: Integer): Boolean;
    { the hierarchy made again from its routine, as the files are now (TCallSearch.Again: it is found by
      its name where the text moved it) }
    procedure Rebuild;
    procedure Clear;
    function CanGoto: Boolean;
    function CanGotoCall: Boolean;
    procedure GotoSelected;          { the routine, or the call chosen on the other side }
    procedure Choose; override;      { Enter, a double click: GotoSelected }
    procedure GotoCall;              { the chosen routine's first call }
    function HasRoot: Boolean;
    function DebugText: string;      // test mode: direction|root|the tree's nodes|the calls
    property CodeInsight: TCodeInsight read FCI write FCI;
    { Callees: the routines it calls; else the routines that call it }
    property Callees: Boolean read FCallees write SetCallees;
    property OnGoto: TBrowseGotoEvent read FOnGoto write FOnGoto;
    property OnGetFiles: TBrowseFilesEvent read FOnGetFiles write FOnGetFiles;
  end;

implementation

uses
  SdUI;

{$R *.dfm}

const
  RecursiveText = ' (recursive)';

constructor TSdCallHierarchy.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Split := 550;
  AddSide(CallTree, True);
  AddSide(SiteTree, False);
  FLast := CallTree;
end;

{ the line above the calls: the chosen routine }
procedure TSdCallHierarchy.DrawHeader(const R: TRect);
var
  C: TCallNode;
begin
  C := ChosenNode;
  if C <> nil then DrawHeaderLine(R, IconList, IconIndex(KindIcon(C.Kind)), C.Caption);
end;

procedure TSdCallHierarchy.DetailsChanged;
begin
  FillSites;
end;

{ a search of the project group's files (OnGetFiles), for one level }
function TSdCallHierarchy.NewSearch: TCallSearch;
var
  Files: TStringList;
begin
  Files := TStringList.Create;
  if Assigned(FOnGetFiles) then FOnGetFiles(Self, Files);
  Result := TCallSearch.Create(FCI, Files, True);
end;

{ C's node under Parent (it owns C): it can be opened while C's calls can be followed and C is not one
  of the nodes above it }
function TSdCallHierarchy.AddNode(Parent: TTreeNode; C: TCallNode): TTreeNode;
var
  P: TTreeNode;
  Again: Boolean;
begin
  Again := False;
  P := Parent;
  while (P <> nil) and not Again do
  begin
    Again := TCallNode(P.Data).Id = C.Id;
    P := P.Parent;
  end;
  if Again then Result := CallTree.Items.AddChildObject(Parent, C.Caption + RecursiveText, C)
  else Result := CallTree.Items.AddChildObject(Parent, C.Caption, C);
  SetTreeIcon(Result, KindIcon(C.Kind));
  Result.HasChildren := C.CanExpand and not Again;
end;

{ the level under N: its callers, or the routines it calls }
procedure TSdCallHierarchy.FillLevel(N: TTreeNode);
var
  Search: TCallSearch;
  L: TList;
  I: Integer;
  Old: TCursor;
begin
  if (FCI = nil) or (N.Data = nil) then Exit;
  Old := Screen.Cursor;
  Screen.Cursor := crHourGlass;
  L := TList.Create;
  Search := NewSearch;
  try
    if FCallees then Search.Callees(TCallNode(N.Data), L) else Search.Callers(TCallNode(N.Data), L);
    CallTree.Items.BeginUpdate;
    try
      for I := 0 to L.Count - 1 do
      begin
        AddNode(N, TCallNode(L[I]));
        L[I] := nil;
      end;
    finally
      CallTree.Items.EndUpdate;
    end;
    if N.Count = 0 then N.HasChildren := False;
  finally
    for I := 0 to L.Count - 1 do TObject(L[I]).Free;
    L.Free;
    Search.Free;
    Screen.Cursor := Old;
  end;
end;

procedure TSdCallHierarchy.CallTreeExpanding(Sender: TObject; Node: TTreeNode; var AllowExpansion: Boolean);
begin
  if Node.Count = 0 then FillLevel(Node);
  AllowExpansion := Node.Count > 0;
end;

procedure TSdCallHierarchy.CallTreeDeletion(Sender: TObject; Node: TTreeNode);
begin
  TObject(Node.Data).Free;
  Node.Data := nil;
end;

procedure TSdCallHierarchy.CallTreeChange(Sender: TObject; Node: TTreeNode);
begin
  if FFilling then Exit;
  FillSites;
  InvalidateHeader;
end;

{ the calls of the chosen node: "(line) text" }
procedure TSdCallHierarchy.FillSites;
var
  C: TCallNode;
  I: Integer;
  P: TCIPlace;
  N: TTreeNode;
begin
  SiteTree.Items.BeginUpdate;
  try
    SiteTree.Items.Clear;
    C := ChosenNode;
    if (C <> nil) and Details then
      for I := 0 to C.Sites.Count - 1 do
      begin
        P := TCIPlace(C.Sites[I]);
        N := SiteTree.Items.AddChildObject(nil, '(' + IntToStr(P.Line) + ') ' + P.LineText, P);
        SetTreeIcon(N, iiGotoLine);
      end;
  finally
    SiteTree.Items.EndUpdate;
  end;
end;

{ C the root (the tree owns it), its first level shown }
procedure TSdCallHierarchy.SetRoot(C: TCallNode);
begin
  Clear;
  FFilling := True;
  try
    CallTree.Items.BeginUpdate;
    try
      CallTree.Selected := AddNode(nil, C);
    finally
      CallTree.Items.EndUpdate;
    end;
  finally
    FFilling := False;
  end;
  CallTree.Selected.Expand(False);
  FillSites;
  InvalidateHeader;
  FLast := CallTree;
end;

{ the root of a search: from the text at Pos (FileName set), else again from the root shown }
function TSdCallHierarchy.FindRoot(const FileName, Source: string; Pos: Integer): Boolean;
var
  Search: TCallSearch;
  C: TCallNode;
  Old: TCursor;
begin
  Result := False;
  if FCI = nil then Exit;
  Old := Screen.Cursor;
  Screen.Cursor := crHourGlass;
  Search := NewSearch;
  try
    if FileName <> '' then C := Search.Root(FileName, Source, Pos)
    else if RootNode <> nil then C := Search.Again(RootNode)
    else C := nil;
    if C = nil then Exit;
    SetRoot(C);
    Result := True;
  finally
    Search.Free;
    Screen.Cursor := Old;
  end;
end;

function TSdCallHierarchy.ShowAt(const FileName, Source: string; Pos: Integer): Boolean;
begin
  Result := (FileName <> '') and FindRoot(FileName, Source, Pos);
end;

procedure TSdCallHierarchy.Rebuild;
begin
  FindRoot('', '', 0);
end;

procedure TSdCallHierarchy.Clear;
begin
  FFilling := True;
  try
    SiteTree.Items.Clear;
    CallTree.Items.Clear;
  finally
    FFilling := False;
  end;
  InvalidateHeader;
end;

procedure TSdCallHierarchy.SetCallees(Value: Boolean);
var
  N: TTreeNode;
begin
  if Value = FCallees then Exit;
  FCallees := Value;
  { the root's levels again, the other way }
  N := CallTree.Items.GetFirstNode;
  if N = nil then Exit;
  FFilling := True;
  try
    CallTree.Items.BeginUpdate;
    try
      N.Collapse(True);
      N.DeleteChildren;
      N.HasChildren := TCallNode(N.Data).CanExpand;
      CallTree.Selected := N;
    finally
      CallTree.Items.EndUpdate;
    end;
  finally
    FFilling := False;
  end;
  N.Expand(False);
  FillSites;
  InvalidateHeader;
end;

function TSdCallHierarchy.RootNode: TCallNode;
begin
  if CallTree.Items.GetFirstNode <> nil then Result := TCallNode(CallTree.Items.GetFirstNode.Data)
  else Result := nil;
end;

function TSdCallHierarchy.HasRoot: Boolean;
begin
  Result := RootNode <> nil;
end;

function TSdCallHierarchy.ChosenNode: TCallNode;
begin
  if CallTree.Selected <> nil then Result := TCallNode(CallTree.Selected.Data) else Result := nil;
end;

{ where a command of V goes: the chosen routine (Call: its first call), else the chosen call }
function TSdCallHierarchy.Target(V: TWinControl; Call: Boolean; out FileName: string; out Line, Col: Integer): Boolean;
var
  C: TCallNode;
  P: TCIPlace;
begin
  FileName := '';
  Line := 0;
  Col := 0;
  P := nil;
  if V = SiteTree then
  begin
    if SiteTree.Selected <> nil then P := TCIPlace(SiteTree.Selected.Data);
  end
  else
  begin
    C := ChosenNode;
    if C <> nil then
      if Call then
      begin
        if C.Sites.Count > 0 then P := TCIPlace(C.Sites[0]);
      end
      else
      begin
        FileName := C.FileName;
        Line := C.Line;
        Col := C.Col;
      end;
  end;
  if P <> nil then
  begin
    FileName := P.FileName;
    Line := P.Line;
    Col := P.Col;
  end;
  Result := (FileName <> '') and (Line > 0);
end;

procedure TSdCallHierarchy.Go(V: TWinControl; Call: Boolean);
var
  F: string;
  L, C: Integer;
begin
  if Target(V, Call, F, L, C) and Assigned(FOnGoto) then FOnGoto(Self, F, L, C);
end;

function TSdCallHierarchy.CanGoto: Boolean;
var
  F: string;
  L, C: Integer;
begin
  Result := Target(FLast, False, F, L, C);
end;

function TSdCallHierarchy.CanGotoCall: Boolean;
var
  F: string;
  L, C: Integer;
begin
  Result := Target(CallTree, True, F, L, C);
end;

procedure TSdCallHierarchy.GotoSelected;
begin
  Go(FLast, False);
end;

procedure TSdCallHierarchy.GotoCall;
begin
  Go(CallTree, True);
end;

procedure TSdCallHierarchy.Choose;
begin
  GotoSelected;
end;

function TSdCallHierarchy.DebugText: string;
begin
  if FCallees then Result := 'callees|' else Result := 'callers|';
  if RootNode <> nil then Result := Result + RootNode.Name;
  Result := Result + '|' + UITreeText(CallTree, MaxInt) + '|' + UITreeText(SiteTree, MaxInt);
end;

end.